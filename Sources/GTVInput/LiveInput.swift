import AppKit
import CoreGraphics
import IOKit
import VietEngine

/// Đọc liên tục (mỗi 8 ms) trạng thái phím đặc biệt, nút chuột và phím bổ trợ của WindowServer — chỉ lúc cần: đang gõ trong
/// terminal, đang giữ phím tắt đổi chế độ, vài giây sau khi đổi ứng dụng / ô nhập liệu.
///
/// Chỉ đọc bộ nhớ chung WindowServer cấp cho mọi tiến trình: không event tap, không chặn hay tạo sự kiện, không cần quyền.
/// Các trạng thái này cập nhật ngay cho mọi tiến trình, kể cả trên macOS 27 — nơi bộ đếm và thời điểm sự kiện
/// (`CGEventSourceCounterForEventType`, `…SecondsSinceLastEventType`) chỉ được công bố ở các mốc 0,5 s, thời điểm làm tròn
/// xuống, với mọi tiến trình dù có quyền Input Monitoring. Phím ký tự (chữ, số, dấu câu) thì WindowServer chỉ cho tiến trình
/// đang ở trước hay có quyền đọc: bộ gõ không đọc được. Xem `PressLog`.
///
/// Đọc ở một luồng riêng (ưu tiên cao): luồng chính có thể bận cả trăm mili giây (chờ ứng dụng trả lời InputMethodKit…) —
/// đọc trên luồng chính thì mỗi lần như vậy là một khoảng hở giả (`PressLog.covered`), phím sau bị coi là có thể đã có gì
/// xen giữa và lần sửa gửi muộn của Ghostty bị bỏ. Sổ (`PressLog`) dùng chung cho hai luồng, luôn trong khoá.
final class LiveInput {
    static let shared = LiveInput()

    /// Return, Enter, Tab, Delete, ⌦, Esc, ←, →, ↓, ↑, Home, End, PgUp, PgDn, F1–F12.
    static let watchedKeys: [CGKeyCode] = [36, 76, 48, 51, 117, 53, 123, 124, 125, 126, 115, 119, 116, 121,
                                           122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
    static let interval = 0.008
    /// Chu kỳ đọc lúc đang giữ phím tắt đổi chế độ (vài trăm mili giây): hai sự kiện HID trong một chu kỳ chỉ thấy được cái
    /// sau — đọc dày hơn để lần nhả phím bổ trợ không che mất chữ Z của ⌘⇧Z.
    static let hidInterval = 0.002

    private let queue = DispatchQueue(label: "GTV.LiveInput", qos: .userInteractive, autoreleaseFrequency: .workItem)
    /// Khoá mọi trạng thái bên dưới. Giữ khoá cả lúc đọc (vài micro giây): các lần đọc của hai luồng nối tiếp nhau đúng thứ
    /// tự thời gian.
    private let lock = NSLock()
    private var _log = PressLog()
    /// Hạn đọc: `keep` (Modes, phím tắt đổi chế độ), phím terminal (`keepTerminal`, bỏ khi rời ô nhập liệu đó), HID.
    private var until = 0.0
    private var terminalUntil = 0.0
    private var hidUntil = 0.0
    /// Hạn đọc cho một lần giữ phím bổ trợ của phím tắt mà chưa đủ tổ hợp (`trackHold`).
    private var holdUntil = 0.0
    private var timer: DispatchSourceTimer?
    /// Chu kỳ timer đang chạy.
    private var pace = 0.0
    /// Phím terminal gần nhất đã lâu hơn `terminalBrisk` giây: đọc thưa lại (`idleInterval`) — chỉ còn để biết có click hay phím đi vòng nào không,
    /// cho từ đang gõ dở (hay từ đứng trước con trỏ) sửa tiếp được sau khi dừng tay.
    private var terminalBriskUntil = 0.0
    private static let terminalBrisk = 5.0
    /// Ngắn hơn lần nhấn nhanh nhất của một phím, và hơn `PressLog.maxGap`.
    private static let idleInterval = 0.04
    private var activity: NSObjectProtocol?
    private let hid: io_service_t = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
    /// Lúc nhấn tổ hợp phím tắt đổi chế độ (`trackHID`): phím bổ trợ đang giữ, và lúc WindowServer thấy lần đổi phím bổ trợ
    /// cuối (macOS 26: tức thời).
    private var armFlags: (held: UInt64, changedAt: Double)?

    private init() {
        // Đổi ứng dụng: hạn đọc cho terminal chỉ còn đủ cho lần chốt từ lúc rời ô (deactivateServer: lần sửa gửi muộn của
        // Ghostty cần biết đã đọc liên tục) — không đọc tiếp tới 5 s sau phím cuối khi không còn gõ ở đó.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            self.terminalUntil = min(self.terminalUntil, ProcessInfo.processInfo.systemUptime + 1.5)
        }
    }

    /// Bản sao sổ lúc này.
    var log: PressLog {
        lock.lock()
        defer { lock.unlock() }
        return _log
    }

    /// Đọc liên tục ít nhất `seconds` giây nữa.
    func keep(for seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        until = max(until, ProcessInfo.processInfo.systemUptime + seconds)
        startLocked()
        paceLocked()
    }

    /// Phím terminal: đọc liên tục ít nhất `seconds` giây nữa — hạn riêng, hết khi rời ô nhập liệu (`endTerminal`).
    func keepTerminal(for seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        terminalUntil = max(terminalUntil, now + seconds)
        terminalBriskUntil = now + Self.terminalBrisk
        startLocked()
        paceLocked()
    }

    /// Rút hạn đọc cho phím terminal về tối đa `seconds` giây nữa (ô không còn gì cần theo dõi lâu hơn).
    func capTerminal(to seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        terminalUntil = min(terminalUntil, ProcessInfo.processInfo.systemUptime + seconds)
    }

    /// Bộ gõ đã rời ô terminal (gắn vào ô khác, click, đổi chế độ — sau khi đã chốt từ): không cần đọc cho nó nữa. Các hạn
    /// khác (Modes, phím tắt) vẫn giữ.
    func endTerminal() {
        lock.lock()
        defer { lock.unlock() }
        terminalUntil = 0
    }

    private func startLocked() {
        guard timer == nil else { return }
        _log.repeatDelay = NSEvent.keyRepeatDelay           // cài đặt lặp phím (người dùng có thể đổi lúc nào cũng được)
        _log.repeatInterval = NSEvent.keyRepeatInterval
        sampleLocked()
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        t.setEventHandler { [weak self] in self?.tick() }
        timer = t
        pace = 0
        paceLocked()
        // Bộ gõ là tiến trình nền: không để hệ thống giãn timer (App Nap) lúc đang cần đọc đều.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
                                                         reason: "GTV: theo dõi phím đặc biệt và click lúc gõ")
        t.resume()
    }

    /// Đặt lại chu kỳ đọc theo việc đang cần.
    private func paceLocked() {
        guard let t = timer else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let interval = now < hidUntil ? Self.hidInterval
            : now < max(until, holdUntil, min(terminalUntil, terminalBriskUntil)) ? Self.interval : Self.idleInterval
        guard interval != pace else { return }
        pace = interval
        t.schedule(deadline: .now() + interval, repeating: interval,
                   leeway: interval == Self.hidInterval ? .microseconds(500) : .milliseconds(1))
    }

    /// Luồng đọc.
    private func tick() {
        lock.lock()
        defer { lock.unlock() }
        guard timer != nil else { return }
        sampleLocked()
        if ProcessInfo.processInfo.systemUptime >= max(until, terminalUntil, hidUntil, holdUntil) { stopLocked() } else { paceLocked() }
    }

    private func stopLocked() {
        timer?.cancel()
        timer = nil
        pace = 0
        if let activity {
            DispatchQueue.main.async { ProcessInfo.processInfo.endActivity(activity) }
        }
        activity = nil
    }

    /// Đọc thêm `HIDIdleTime` trong `seconds` giây tới, lúc nhấn tổ hợp phím tắt đổi chế độ (đọc nó tốn hơn, cần một lời gọi
    /// tới kernel), đọc dày hơn (`hidInterval`). Mốc lấy ngay bây giờ: các sự kiện tới lúc này (kể cả chính lần nhấn phím bổ
    /// trợ) không tính; lần nhấn trước (nếu còn trong hạn) bị bỏ. Hết khi nhả tổ hợp (`endHID`).
    func trackHID(for seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        hidUntil = now + seconds
        startLocked()
        paceLocked()
        let changedAt = ProcessInfo.processInfo.systemUptime
            - CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .flagsChanged)
        armFlags = (_log.lastFlags ?? 0, changedAt)
        _log.startHID()
        if let event = readHID() { _log.noteHID(event) }
    }

    /// Đã nhả tổ hợp phím tắt đổi chế độ (`Hotkey` đã kết luận): thôi đọc HID, timer về chu kỳ thường hoặc dừng nếu không còn
    /// hạn nào khác.
    func endHID() {
        lock.lock()
        defer { lock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        hidUntil = min(hidUntil, now)
        holdUntil = min(holdUntil, now)
        _log.endHold()
    }

    /// Phím bổ trợ đầu tiên (⌘ / ⌃ / ⌥) của một lần giữ vừa được nhấn: đọc tới khi nhả hết (`endHID`), có phím tới bộ gõ, hay
    /// hết `seconds` — để biết có phím nào (Tab của ⌘Tab…) được bấm TRƯỚC khi đủ tổ hợp phím tắt (`ModifierHold`). Chu kỳ
    /// thường (8 ms): chỉ cần biết có hay không.
    func trackHold(for seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        holdUntil = ProcessInfo.processInfo.systemUptime + seconds
        if timer == nil { startLocked() } else { sampleLocked() }
        paceLocked()
        _log.startHold()
        if let event = readHID() { _log.noteHID(event) }
    }

    /// Lúc WindowServer thấy tổ hợp `flags` được nhấn — lần nhấn đang theo dõi (`trackHID`), sớm hơn lúc bộ gõ nhận khi ứng
    /// dụng giao chậm. Chỉ đúng khi thời điểm sự kiện tức thời (macOS 26); nil nếu lúc đó phím bổ trợ đang giữ không đúng là
    /// tổ hợp (đã nhả trước lúc bộ gõ nhận) hay lần đổi đó quá xa.
    func hotkeyPressedAt(_ flags: NSEvent.ModifierFlags, armedAt: Double) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        let mask = CGEventFlags([.maskShift, .maskControl, .maskAlternate, .maskCommand]).rawValue
        guard let arm = armFlags, arm.held & mask == UInt64(flags.rawValue) & mask,
              arm.changedAt <= armedAt, armedAt - arm.changedAt < 0.5 else { return nil }
        return arm.changedAt
    }

    /// Đã nhả hết phím bổ trợ mà không có phím tắt nào: thôi đọc cho lần giữ đó. (Có tổ hợp thì `endHID`, sau khi `Hotkey`
    /// kết luận.)
    func endHold() {
        lock.lock()
        defer { lock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= hidUntil else { return }           // đang theo dõi một tổ hợp: để `endHID`
        holdUntil = min(holdUntil, now)
        _log.endHold()
    }

    /// Đọc ngay.
    func sample() {
        lock.lock()
        defer { lock.unlock() }
        sampleLocked()
    }

    /// Đọc ngay rồi chạy `body` với sổ, trong khoá: luồng đọc không chen vào giữa. `body` không được gọi lại `LiveInput`.
    func sampled<T>(_ body: (inout PressLog) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        sampleLocked()
        return body(&_log)
    }

    /// Chạy `body` với sổ, trong khoá (không đọc thêm). `body` không được gọi lại `LiveInput`.
    func withLog<T>(_ body: (inout PressLog) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&_log)
    }

    #if DEBUG
    /// IME Lab ép `counterMode` = coarse trên macOS 26 (bộ đếm cập nhật ngay).
    var imitatesMarks = false
    private var labKeys: [Double] = []
    func noteKeyForLab(_ stamp: Double) {
        lock.lock()
        defer { lock.unlock() }
        labKeys.append(stamp)
        if labKeys.count > 32 { labKeys.removeFirst() }
    }
    #endif

    private func sampleLocked() {
        let now = ProcessInfo.processInfo.systemUptime
        var held = Set<UInt16>()
        for key in Self.watchedKeys where CGEventSource.keyState(.combinedSessionState, key: key) {
            held.insert(UInt16(key))
        }
        let button = [CGMouseButton.left, .right, .center]
            .contains { CGEventSource.buttonState(.combinedSessionState, button: $0) }
        let mask: CGEventFlags = [.maskAlphaShift, .maskShift, .maskControl, .maskAlternate, .maskCommand,
                                  .maskSecondaryFn]
        let flags = CGEventSource.flagsState(.combinedSessionState).intersection(mask).rawValue
        var count = CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)
        #if DEBUG
        // macOS 27 công bố bộ đếm ĐÚNG ở mốc nửa giây; ở đây đọc một nhịp sau mốc thì có cả phím vừa bấm sau nó (IME Lab 51059055315).
        if imitatesMarks { count &-= UInt32(labKeys.filter { $0 > ChordProof.mark(before: now) }.count) }
        #endif
        // Bàn phím / chuột thật: thấy lần nhấn thật của phím đang kẹt ở trạng thái phiên (xem `PressLog.sample`).
        var physical = Set<UInt16>()
        for key in Self.watchedKeys where CGEventSource.keyState(.hidSystemState, key: key) {
            physical.insert(UInt16(key))
        }
        let physicalButton = [CGMouseButton.left, .right, .center]
            .contains { CGEventSource.buttonState(.hidSystemState, button: $0) }
        _log.sample(at: now, held: held, button: button, flags: flags, keyDownCount: count, physical: physical,
                    physicalButton: physicalButton)
        if now < max(hidUntil, holdUntil) {
            if now >= hidUntil, _log.hidActive { _log.endHID() }
            if let event = readHID() { _log.noteHID(event) }
        } else if _log.hidActive {
            _log.endHID()
        }
    }

    /// Thời điểm sự kiện HID cuối (`HIDIdleTime` của IOHIDSystem: không làm tròn, không cần quyền) — chỉ có với bàn phím /
    /// chuột thật, không có với phím do chương trình gõ hay điều khiển từ xa. Sự kiện mới mà không có đổi phím bổ trợ đi kèm
    /// là phím ký tự (hay di chuột): dùng cho phím tắt đổi chế độ (⌘⇧Z không phải ⌘⇧ "trơn"). Tính với đồng hồ đọc trước và
    /// sau lời gọi kernel (lấy điểm giữa); lời gọi bị chen lâu thì đọc lại — sai số dưới 0,25 ms.
    private func readHID() -> Double? {
        guard hid != 0 else { return nil }
        for _ in 0..<3 {
            let before = ProcessInfo.processInfo.systemUptime
            guard let value = IORegistryEntryCreateCFProperty(hid, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue(), let ns = (value as? NSNumber)?.doubleValue else { return nil }
            let after = ProcessInfo.processInfo.systemUptime
            if after - before <= 0.0005 { return (before + after) / 2 - ns / 1e9 }
        }
        return nil
    }

    /// Bỏ các lần nhấn đang chờ đối chiếu (đổi ô nhập liệu, click bộ gõ thấy…).
    func forgetPending() {
        withLog { $0.forget() }
    }

    /// Bộ gõ nhận sự kiện đổi phím bổ trợ tạo lúc `stamp`: bằng chứng thứ tự như phím (xem `PressLog.eventReceived`).
    func eventReceived(at stamp: Double) {
        withLog { $0.eventReceived(at: stamp, now: ProcessInfo.processInfo.systemUptime) }
    }

    /// Đang giữ phím đặc biệt hay nút chuột nào không (đọc ngay).
    func anyHeld() -> Bool {
        // Bàn phím / chuột thật (trạng thái HID): phím kẹt ở trạng thái của phiên (ứng dụng khác gửi phím nhấn mà không gửi
        // phím nhả) không có ở đây.
        var physical = Set<UInt16>()
        for key in Self.watchedKeys where CGEventSource.keyState(.hidSystemState, key: key) { physical.insert(UInt16(key)) }
        let button = [CGMouseButton.left, .right, .center]
            .contains { CGEventSource.buttonState(.hidSystemState, button: $0) }
        return sampled {
            $0.anyHeld(now: ProcessInfo.processInfo.systemUptime, physical: physical, physicalButton: button)
        }
    }
}
