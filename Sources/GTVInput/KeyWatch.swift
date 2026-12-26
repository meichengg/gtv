import AppKit
import Carbon
import CoreGraphics
import VietEngine

/// Phát hiện phím / click bộ gõ không thấy giữa hai phím, dùng chung cho mọi ô nhập liệu. Không event tap, không chặn hay
/// tạo phím, không cần quyền:
/// - `LiveInput`: phím đặc biệt (⌫, Tab, ⏎, mũi tên…) và nút chuột được nhấn mà bộ gõ không nhận — đọc trạng thái, cập
///   nhật ngay trên mọi phiên bản macOS;
/// - phím bổ trợ ⌘/⌃/⌥ (flagsChanged bộ gõ nhận): phím tắt đi vòng bộ gõ (⌘V, Ctrl+A…);
/// - sổ phím (`KeyLedger`): so số keyDown WindowServer đếm với số bộ gõ nhận — bắt được cả phím ký tự đi vòng, nhưng chỉ
///   khi bộ đếm cập nhật ngay (macOS 26). macOS 27 chỉ công bố bộ đếm mỗi 0,5 s (`counterMode == .coarse`): không dùng sổ.
final class KeyWatch {
    static let shared = KeyWatch()

    enum CounterMode: String { case exact, coarse }

    /// Bộ đếm / thời điểm sự kiện của WindowServer cập nhật ngay (`.exact`) hay chỉ ở mốc 0,5 s (`.coarse`). Chưa đủ dữ liệu
    /// để biết thì theo phiên bản macOS.
    private(set) var counterMode: CounterMode = KeyWatch.defaultCounterMode
    /// Đã đủ dữ liệu để biết `counterMode` (lúc mới đăng nhập có thể chưa có sự kiện nào).
    private var counterModeKnown = false
    /// Kết luận của lần nhận biết trước: chỉ tin khi hai lần liền nhau cùng kết luận.
    private var counterModeCandidate: CounterMode?
    private var ledger = KeyLedger()
    private var pointer = PointerWatch()
    /// ⌘/⌃/⌥ được nhấn kể từ keyDown trước (theo flagsChanged bộ gõ nhận).
    private var modifierPressed = false
    /// macOS 27: phím trước có phím / click đi vòng bộ gõ (hay khoảng không đọc). Phím dồn ra ngay sau nó (loạt phím sau lúc
    /// ứng dụng treo) có thể cũng được bấm trước lần nhấn đó: cũng báo.
    private var burstCarry = false
    /// Số lần đọc: lần kiểm tra hẹn giờ chỉ chạy nếu không có phím nào tới sau lần đọc đã hẹn nó.
    private var readings = 0
    /// Bộ đếm click lúc đọc phím gần nhất (`lateEditSafe`).
    private var clicksAtLastKey: UInt32 = 0
    /// macOS 27: số click lần đọc nút chuột đã thấy mà bộ đếm của hệ thống chưa công bố.
    /// macOS 27: click lần đọc nút chuột đã thấy và đã báo mà bộ đếm chưa công bố (`PressLog.Press.at` / `after`): lúc bộ
    /// đếm công bố chúng thì không báo lần nữa.
    private var clickCredit: [(at: Double, after: Double)] = []
    /// Click còn chờ trong sổ (theo `PressLog.Press.at`) mà bộ đếm đã công bố trước lúc phím tạo sau nó tới: lúc sổ lấy nó ra
    /// không tính là click mới công bố lần nữa.
    private var publishedPending: [Double] = []
    /// macOS 27: ô 0,5 s của click cuối đã công bố ở lần đọc trước (click thấy lần đầu ở lần đọc này mà có thể đã công bố
    /// trước đó thì không giải thích được lần công bố này).
    private var lastPublishedCell = -Double.infinity
    private var checkTimer: DispatchSourceTimer?
    /// Lần đọc trạng thái lúc xử lý phím terminal gần nhất: `LiveInput` phải đọc liên tục từ đó tới phím sau.
    private var lastTerminalRead: Double?
    /// Lúc bộ gõ nhận keyDown gần nhất (mọi ứng dụng): `Hotkey.tap` hỏi người dùng có gõ gì lúc giữ tổ hợp không.
    private(set) var lastKeyAt: Double = 0
    /// Thời điểm các keyDown (không tính phím lặp) bộ gõ đã nhận gần đây (`ChordProof`).
    private(set) var receivedKeys: [Double] = []
    /// Lần đọc gần nhất báo ngắt CHỈ vì các lần nhấn ⌫ / ← / → này (theo thứ tự) mà ứng dụng tự xử lý (Terminal của Apple; mũi tên ở iTerm2), mỗi lần
    /// xoá hay dời qua đúng một ký tự, không gì khác xen giữa: biết chính xác dòng lệnh còn gì và con trỏ ở đâu. Rỗng: không phải vậy.
    private(set) var unseenKeys: [Session.UnseenKey] = []
    /// Vì sao lần đọc gần nhất báo có ngắt (cho nhật ký sự kiện; rỗng: không có ngắt).
    private(set) var lastReason = ""
    /// Phím vừa rồi bị báo là có ngắt chỉ vì đã lâu không gõ nên thôi đọc trạng thái phím — không thấy phím, click nào cả.
    private(set) var onlyUncovered = false
    /// Các phím đặc biệt ứng dụng tự xử lý từ phím trước tới phím này, theo thứ tự.
    private(set) var passedCodes: [UInt16] = []
    /// ⇧ được nhấn từ phím trước tới phím này.
    private(set) var shiftSeen = false

    private init() {
        rebase()
    }

    /// macOS 27 trở lên: `.coarse`. Ứng dụng build với SDK cũ thấy số phiên bản "tương thích" (macOS 26 báo 16, 27 báo 17).
    private static var defaultCounterMode: CounterMode {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return major >= 27 || (major >= 17 && major < 26) ? .coarse : .exact
    }

    private static func keyDownCount() -> UInt32 {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)
    }

    private static func secondsSinceKeyDown() -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    }

    /// macOS 27: thời điểm sự kiện công bố luôn là bội của 0,5 s (kể từ lúc khởi động); loại sự kiện chưa từng xảy ra thì
    /// giữ thời điểm tạo phiên đăng nhập. Thời điểm thật thì gần như không bao giờ trùng bội 0,5 s ở hai loại cùng lúc
    /// (`KeyLedger.eventTimesQuantized`). Gọi lại (lúc gắn vào ô nhập liệu, ở mỗi phím) cho tới khi hai lần liền nhau cùng
    /// kết luận. IME Lab ép được (`counterMode` = exact / coarse, bản Debug).
    func detectCounterMode() {
        #if DEBUG
        if let forced = UserDefaults.standard.string(forKey: "counterMode").flatMap(CounterMode.init) {
            counterMode = forced
            counterModeKnown = true
            LiveInput.shared.imitatesMarks = forced == .coarse && Self.defaultCounterMode == .exact
            return
        }
        #endif
        guard !counterModeKnown else { return }
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .mouseMoved, .leftMouseDown, .leftMouseUp,
                                    .rightMouseDown, .scrollWheel]
        var times: [Double] = []
        for type in types {
            let since = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
            // Đọc đồng hồ ngay sau mỗi lần hỏi: luồng bị chen giữa các lần hỏi không làm lệch các loại sau.
            let now = ProcessInfo.processInfo.systemUptime
            if since < 1e6 { times.append(now - since) }
        }
        guard let quantized = KeyLedger.eventTimesQuantized(times) else { return }
        let verdict: CounterMode = quantized ? .coarse : .exact
        if verdict == counterModeCandidate {
            counterMode = verdict
            counterModeKnown = true
            DebugLog.write("bộ đếm sự kiện: \(verdict.rawValue)")
        } else {
            DebugLog.write("bộ đếm sự kiện: có vẻ \(verdict.rawValue) (chờ lần sau), đang dùng \(counterMode.rawValue)")
        }
        counterModeCandidate = verdict
    }

    #if DEBUG
    /// IME Lab vừa đổi `counterMode` (ép / bỏ ép): nhận biết lại ngay.
    func reloadCounterModeForLab() {
        counterModeKnown = false
        counterModeCandidate = nil
        counterMode = Self.defaultCounterMode
        detectCounterMode()
        rebase()
    }
    #endif

    /// Bộ gõ vừa gắn vào một ô nhập liệu, hoặc vừa có click: những gì xảy ra trước đó không còn liên quan.
    func rebase() {
        detectCounterMode()
        checkTimer?.cancel()
        checkTimer = nil
        ledger.rebase(keyDownCount: Self.keyDownCount())
        modifierPressed = false
        burstCarry = false
        clickCredit = []
        publishedPending = []
        lastPublishedCell = -.infinity
        // macOS 27: click làm ô nhận focus có thể chỉ được công bố sau lúc này.
        pointer.rebase(Self.pointerCount(), at: ProcessInfo.processInfo.systemUptime,
                       quantum: counterMode == .coarse ? 0.5 : nil)
        let live = LiveInput.shared
        live.forgetPending()
        live.endTerminal()
        lastTerminalRead = nil
    }

    /// Từ phím bộ gõ nhận gần nhất tới giờ không có phím tắt (⌘/⌃/⌥ được nhấn) hay click nào: lần sửa gửi muộn của
    /// Ghostty vẫn đúng chỗ (phím thường bấm sau đó sẽ tới bộ gõ và được xử lý theo thứ tự).
    func lateEditSafe() -> Bool {
        guard !modifierPressed else { return false }
        switch counterMode {
        case .exact:
            return Self.pointerCount() == clicksAtLastKey
        case .coarse:
            // Click hệ thống mới công bố (mỗi 0,5 s) mà lần đọc nút chuột không thấy (chạm để click trên trackpad…).
            if pointer.differs(Self.pointerCount(), lastClickAt: Self.lastClickTime()) { return false }
            let since = lastTerminalRead
            return LiveInput.shared.sampled { log in
                guard let since, !log.pending.contains(where: { $0.key == nil }) else { return false }
                let hole = log.hole(since: since)
                return !CoverageRule.counts(hole: hole.length, pressed: hole.pressed, everyKeyArrives: true,
                                            sinceLastKey: ProcessInfo.processInfo.systemUptime - since)
            }
        }
    }

    /// flagsChanged bộ gõ nhận. Phím tắt có ⌘/⌃/⌥ đi vòng bộ gõ (⌘V, Ctrl+A…): sổ phím tính là lỡ ngay, không chờ.
    func noteModifiers(_ flags: NSEvent.ModifierFlags) {
        if flags.contains(.shift) { shiftSeen = true }
        if !flags.isDisjoint(with: [.command, .control, .option]) { modifierPressed = true }
    }

    /// Gọi với mọi keyDown bộ gõ nhận (cả ở chế độ E, ứng dụng loại trừ), trước khi xử lý phím: giữa phím trước
    /// mà bộ gõ thấy và phím này có phím / click nào bộ gõ không thấy không.
    /// `terminal`: ô nhập liệu của app terminal (chỉ ở đó các tín hiệu này được dùng: đọc trạng thái liên tục, hẹn kiểm tra).
    /// `throughIME`: ô mà mọi phím đặc biệt (⌫, mũi tên, ⏎) đều qua bộ gõ (ô web Chromium) — chỉ click mới đi vòng.
    /// `everyKeyArrives`: ô mà MỌI phím đều qua bộ gõ, và bộ gõ tự gửi phím vào đó (đường phím của ứng dụng winit): phím hệ
    /// thống đã đếm mà bộ gõ chưa thấy chỉ là phím còn trên đường (của người dùng, hay ⌫ bộ gõ vừa gửi) — không phải phím đi
    /// vòng, không phải lý do để ngừng sửa chữ. Chỉ click và phím tắt (⌘ / ⌃ / ⌥) mới là ngắt.
    /// `app`: ứng dụng terminal đang nhận phím (`handed`).
    func observe(_ event: NSEvent, terminal: Bool, throughIME: Bool = false, everyKeyArrives: Bool = false, app: String? = nil) -> KeyGap {
        if !counterModeKnown {
            let before = counterMode
            detectCounterMode()
            if counterMode != before { rebase() }        // sổ / mốc click lấy theo kiểu cũ: lấy lại
        }
        readings += 1
        unseenKeys = []
        onlyUncovered = false
        doubtful = []
        passedCodes = []
        defer { shiftSeen = false }
        checkTimer?.cancel()
        checkTimer = nil
        let previousStamp = lastKeyAt
        lastKeyAt = event.timestamp
        if !event.isARepeat {
            receivedKeys.append(event.timestamp)
            #if DEBUG
            LiveInput.shared.noteKeyForLab(event.timestamp)
            #endif
            if receivedKeys.count > 48 { receivedKeys.removeFirst() }
        }
        let live = LiveInput.shared
        live.endHID()                       // phím tới: InputController đã bỏ lần nhấn phím tắt đổi chế độ (nếu có)
        let previousRead = lastTerminalRead
        if terminal { live.keepTerminal(for: Self.terminalWatch) }
        if terminal, let app, LiveInput.watchedKeys.contains(event.keyCode),
           event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]) { handed[app, default: []].insert(event.keyCode) }
        let arriving = app.flatMap { handed[$0] } ?? []
        let modifier = modifierPressed
        modifierPressed = false
        let keyModifier = !event.modifierFlags.isDisjoint(with: [.command, .control, .option])
        let shortcut = modifier && !keyModifier
        let coarse = counterMode == .coarse
        // macOS 27 (không có bộ đếm tức thời để sắp thứ tự): lần nhấn được đọc thấy sớm hơn lúc ứng dụng nhận phím này quá độ
        // trễ giao phím lớn nhất thì chắc là trước nó — trừ khi phím này nằm trong loạt phím dồn ra sau lúc ứng dụng treo
        // (cách phím trước dưới 5 ms: có thể đã được bấm từ trước đó). Lần nhấn đọc thấy chưa giữ ở một lần đọc sau phím này
        // thì chắc là sau nó. Còn lại thì chưa chắc: vẫn báo, giữ lại cho phím sau.
        let burst = coarse && event.timestamp - previousStamp < 0.005
        var hole = (length: 0.0, pressed: false)
        var lostClicks = 0
        var read: Double?
        var order: (taken: [PressLog.Press], uncertain: Bool) = ([], false)
        live.sampled { log in
            // Đọc liên tục từ lần đọc ở phím terminal trước tới giờ thì mới biết chắc có gì xen giữa không (đã ngừng đọc vì lâu
            // không gõ thì lần đọc vừa rồi bắt đầu lại từ đầu).
            hole = previousRead.map { log.hole(since: $0, arriving: arriving) } ?? (0, false)
            lostClicks = log.takeLostClicks()
            read = log.lastSample
            log.keyReceived(event.keyCode, at: event.timestamp, isRepeat: event.isARepeat,
                            now: ProcessInfo.processInfo.systemUptime)
            if coarse {
                order = log.order(keyAt: event.timestamp, maxDelivery: Self.maxDelivery, burst: burst, clicksOnly: throughIME, arriving: arriving)
            }
        }
        if terminal { lastTerminalRead = read }
        passedCodes = order.taken.sorted { $0.at < $1.at }.compactMap(\.key)

        let gap: KeyGap
        switch counterMode {
        case .coarse:
            // Click mà lần đọc nút chuột không thấy (chạm để click trên trackpad, click rất nhanh): bộ đếm hệ thống công bố
            // mỗi 0,5 s — biết muộn, nhưng vẫn hơn không.
            // Click lần đọc nút chuột đã thấy (đã báo ở phím này hay phím trước) thì lúc bộ đếm công bố không báo lần nữa — báo
            // hai lần là bỏ ngang một từ đang gõ sau click (dấu rời khỏi từ).
            let takenClicks = order.taken.filter { $0.key == nil }
            // Bộ đếm công bố click theo ô 0,5 s; thời điểm click cuối đã công bố (làm tròn về đầu ô) cho biết chính xác ô nào đã
            // công bố. Đọc trước và sau bộ đếm (lần công bố có thể rơi vào giữa): "chắc đã công bố" theo lần đọc trước, "có thể
            // đã công bố" theo lần đọc sau. Click thấy được xảy ra trong (after − sai số thứ tự, at].
            let cellBefore = Self.publishedClickCell()
            var published = pointer.newClicks(Self.pointerCount(), lastClickAt: Self.lastClickTime())
            let cellAfter = Self.publishedClickCell()
            let previousCell = lastPublishedCell
            lastPublishedCell = cellAfter
            func surely(_ at: Double) -> Bool { cellBefore >= Self.cell(at) }
            func maybe(_ after: Double) -> Bool { cellAfter >= Self.cell(after - 0.02) }
            func maybeBefore(_ after: Double) -> Bool { previousCell >= Self.cell(after - 0.02) }
            // Lần công bố của click đã thấy, lần đầu thấy được ở lần đọc này (nằm trong số vừa công bố) — giải thích được.
            var explained = 0
            var kept: [(at: Double, after: Double)] = []
            for c in clickCredit {
                // Credit chỉ còn khi chưa có thể công bố ở lần đọc trước.
                if surely(c.at) { explained += 1 } else if !maybe(c.after) { kept.append(c) }   // có thể đã công bố: bỏ
            }
            clickCredit = kept
            for c in takenClicks where !publishedPending.contains(c.at) {
                // Lấy ra ở phím này (phím này báo ngắt): công bố lần đầu ở lần đọc này thì giải thích được, chưa thì thành credit.
                if surely(c.at) && !maybeBefore(c.after) {
                    explained += 1
                } else if !maybe(c.after) {
                    clickCredit.append((c.at, c.after))
                }
            }
            publishedPending.removeAll { a in takenClicks.contains { $0.at == a } }
            // Click còn chờ (đọc thấy sau hay gần lúc tạo phím này: còn xếp sau nó — phím tạo sau nó tới thì sổ lấy nó ra và báo
            // ngắt lúc đó): đã công bố thì ghi lại, không bao giờ thành credit.
            let waiting = live.withLog { log in log.pending.filter { $0.key == nil } }
            for c in waiting where !publishedPending.contains(c.at) {
                if surely(c.at) && !maybeBefore(c.after) {
                    explained += 1
                    publishedPending.append(c.at)
                } else if maybe(c.after) {
                    publishedPending.append(c.at)
                }
            }
            published -= min(published, explained)
            // Còn lại là click bộ gõ không thấy (chạm trackpad, click rất nhanh): báo ngắt ở phím này. Click đó có thể xảy ra sau
            // lúc tạo phím này (ô của nó kết thúc sau): ghi như một click chờ ở cuối ô — phím tạo sau ô đó báo ngắt.
            if published > 0, cellAfter + 0.5 + 0.02 > event.timestamp {
                let at = cellAfter + 0.5
                live.withLog { $0.notePublishedClick(at: at, after: cellAfter) }
                publishedPending.append(at)
            }
            let current = live.withLog { log in log.pending.filter { $0.key == nil }.map(\.at) }
            publishedPending.removeAll { !current.contains($0) }
            let clicked = published > 0 || lostClicks > 0
            let carried = burst && burstCarry
            let sinceLastKey = event.timestamp - previousStamp
            let uncovered = terminal && CoverageRule.counts(hole: hole.length, pressed: hole.pressed,
                                                            everyKeyArrives: everyKeyArrives || arriving.isSuperset(of: Self.lineKeys),
                                                            sinceLastKey: sinceLastKey)
            if terminal, hole.length > 0, !uncovered {
                DebugLog.event("sổ phím: việc đọc trạng thái phím hở \(Int(min(hole.length, 99) * 1000)) ms giữa hai phím cách nhau \(Int(min(sinceLastKey, 99) * 1000)) ms (bộ gõ bị khựng) — không coi là ngắt")
            }
            if shortcut {
                lastReason = "phím tắt đi vòng bộ gõ"
            } else if uncovered || clicked || !order.taken.isEmpty || order.uncertain || carried {
                lastReason = [
                    uncovered ? "đã ngừng đọc nút chuột (phím trước cách \(Int(max(0, min(sinceLastKey, 9999)) * 1000)) ms)" : nil,
                    published > 0 ? "bộ đếm click tăng \(published)" : nil,
                    lostClicks > 0 ? "click bị bỏ khỏi sổ" : nil,
                    order.taken.contains { $0.key == nil } ? "đọc thấy nút chuột được nhấn" : nil,
                    order.taken.contains { $0.key != nil } ? "phím đặc biệt đi vòng" : nil,
                    order.uncertain ? "lần nhấn chưa rõ trước hay sau phím" : nil,
                    carried ? "dồn sau phím có ngắt" : nil,
                ].compactMap { $0 }.joined(separator: ", ")
            } else {
                lastReason = ""
            }
            if shortcut {
                gap = .interrupted
            } else if uncovered || clicked || !order.taken.isEmpty || order.uncertain || carried {
                // Khoảng không đọc (lâu không gõ nên đã ngừng đọc): không biết có gì xen giữa — như có phím đi vòng. Terminal
                // cho đọc màn hình thì màn hình quyết định (từ đang gõ dở không mất vì dừng tay), terminal khác thì bỏ từ.
                gap = .bypassed
            } else if IsSecureEventInputEnabled() {
                // Secure input (ô mật khẩu, "Secure Keyboard Entry" của terminal, Ghostty lúc gặp dấu nhắc mật khẩu):
                // WindowServer đóng băng trạng thái phím của bàn phím thật — không thấy được ⌫ / mũi tên đi vòng. Nút
                // chuột thì vẫn thấy. Không phải bằng chứng: terminal cho đọc màn hình thì đối chiếu màn hình.
                gap = .unverified
            } else {
                gap = .none
            }
            burstCarry = gap == .bypassed
            onlyUncovered = gap == .bypassed && uncovered && !clicked && order.taken.isEmpty && !order.uncertain && !carried
            if gap == .bypassed, !uncovered, !clicked, !order.uncertain, !carried { noteUnseen(order.taken) }
            if gap == .bypassed, !uncovered, !clicked, order.uncertain, !carried {
                let open = live.withLog { $0.pending.filter { $0.after < event.timestamp } }
                if open.allSatisfy(\.plain) { doubtful = Self.unseen(order.taken + open) ?? [] }
                doubtAt = event.timestamp
            }
            #if DEBUG
            if terminal {
                let pending = live.log.pending.map { $0.key.map(String.init) ?? "click" }
                DebugLog.write("sổ phím (thô): \(gap)\(order.taken.isEmpty ? "" : ", lỡ \(order.taken.map { $0.key.map(String.init) ?? "click" })")\(order.uncertain ? ", chưa chắc \(pending)" : "")\(hole.length > 0 ? ", có khoảng không đọc \(Int(min(hole.length, 99) * 1000)) ms" : "")\(clicked ? ", bộ đếm click đổi" : "")\(carried ? ", dồn sau phím có phím đi vòng" : "")\(modifier ? ", có ⌘/⌃/⌥" : "")\(burst ? ", dồn" : "") phím \(event.keyCode)")
            }
            #endif
        case .exact:
            let exact = exactGap(event, modifier: modifier, keyModifier: keyModifier, quietChecks: terminal,
                                 everyKeyArrives: everyKeyArrives)
            gap = lostClicks > 0 ? .bypassed : exact        // click bỏ khỏi sổ mà chưa báo (sổ đầy)
        }
        return gap
    }

    /// Các lần nhấn vừa đọc thấy mà chưa chắc cái cuối là trước hay sau phím này (macOS 27). Ứng dụng cho thấy con trỏ đã lùi đủ bấy nhiêu thì chúng là trước: `tookDoubtful`.
    private(set) var doubtful: [Session.UnseenKey] = []
    private var doubtAt = 0.0
    func tookDoubtful() {
        let stamp = doubtAt
        LiveInput.shared.withLog { log in _ = log.take { $0.key != nil && $0.after < stamp } }
        burstCarry = false
        doubtful = []
    }

    private static func unseen(_ presses: [PressLog.Press]) -> [Session.UnseenKey]? {
        let known: [UInt16: Session.UnseenKey] = [51: .backspace, 123: .left, 124: .right]
        let keys = presses.sorted { $0.at < $1.at }.compactMap { $0.key.flatMap { known[$0] } }
        return !presses.isEmpty && keys.count == presses.count ? keys : nil
    }

    private func noteUnseen(_ taken: [PressLog.Press]) {
        guard let keys = Self.unseen(taken) else { return }
        unseenKeys = keys
        unseenAt = taken.map(\.at).max() ?? 0
        unseenSure = LiveInput.shared.withLog { $0.single(taken) }
    }
    /// Lần nhấn cuối trong `unseenKeys`.
    private(set) var unseenAt = 0.0
    /// Mỗi lần nhấn ấy chắc chắn chỉ là một lần. false: có phím được giữ (tự lặp), hay nhiều lần nhấn sát nhau đọc thành một.
    private(set) var unseenSure = true

    /// macOS 27: đầu ô 0,5 s của click cuối đã công bố (thời điểm làm tròn xuống; lệch vài micro giây do hai lần đọc đồng hồ).
    private static func publishedClickCell() -> Double {
        cell(lastClickTime() + 0.01)
    }

    private static func cell(_ t: Double) -> Double { (t / 0.5).rounded(.down) * 0.5 }

    /// Phím đặc biệt (không kèm phím bổ trợ) mà mỗi ứng dụng terminal đã đưa tới bộ gõ. Ứng dụng đưa phím nào qua InputMethodKit là do cách nó xử lý
    /// phím, không đổi theo lúc: lần nhấn một phím như vậy mà bộ gõ chưa nhận thì nó chỉ còn trên đường (ứng dụng hay máy đang khựng), không phải phím
    /// đi vòng. Ba ứng dụng đầu đo ở IME Lab; các ứng dụng khác thì biết dần lúc người dùng gõ.
    private var handed: [String: Set<UInt16>] = ["com.mitchellh.ghostty": KeyWatch.lineKeys, "com.superlogical.rex": KeyWatch.lineKeys,
                                                 "com.muxy.app": KeyWatch.lineKeys]
    /// ⌫ ← →: các phím đổi thứ đứng trước con trỏ trên dòng lệnh.
    private static let lineKeys: Set<UInt16> = [51, 123, 124]
    /// Sau phím terminal cuối còn theo dõi ngần này giây: dừng tay giữa một từ rồi gõ tiếp thì nó vẫn ra dấu.
    private static let terminalWatch = 60.0

    /// Độ trễ lớn nhất từ lúc bấm tới lúc ứng dụng nhận phím (IME Lab: 1–60 ms), cộng một chu kỳ đọc trạng thái.
    private static let maxDelivery = 0.06 + LiveInput.interval

    private func exactGap(_ event: NSEvent, modifier: Bool, keyModifier: Bool, quietChecks: Bool,
                          everyKeyArrives: Bool = false) -> KeyGap {
        let since = Self.secondsSinceKeyDown()           // trước bộ đếm
        let count = Self.keyDownCount()
        let verdict = ledger.observe(KeyReading(keyDownCount: count, timestamp: event.timestamp, keyCode: event.keyCode,
                                                isRepeat: event.isARepeat, readAt: ProcessInfo.processInfo.systemUptime,
                                                sinceLastKeyDown: since),
                                     modifierPressed: modifier, keyHasModifier: keyModifier)
        // Sắp thứ tự lần nhấn (phím đặc biệt, click) với phím này bằng bộ đếm keyDown: ứng dụng xử lý phím theo thứ tự bấm,
        // nên phím đặc biệt có số đếm (lúc thấy nó được nhấn) không vượt quá phần sổ đã xử lý xong là đã được xử lý trước
        // phím này; click thì trước phím này nếu số phím đã bấm trước nó nhỏ hơn. Lần nhấn sau phím này để lại cho phím sau
        // (sổ còn thấy nó là phím chưa thấy: "chưa biết").
        let accounted = ledger.accounted
        let (taken, clickPending) = LiveInput.shared.withLog { log -> ([PressLog.Press], Bool) in
            var take: [PressLog.Press] = []
            if var acc = accounted {
                let ordered = log.pending.sorted { self.ledger.unwrapped($0.count) < self.ledger.unwrapped($1.count) }
                // (Ô mà mọi phím đều tới bộ gõ: lần nhấn phím chưa tới chỉ là phím còn trên đường — để nguyên, lúc tới sẽ khớp.)
                for press in ordered where !everyKeyArrives && press.key != nil && self.ledger.unwrapped(press.count) <= acc {
                    take.append(press)
                    acc += 1
                }
                for press in ordered where press.key == nil && self.ledger.unwrapped(press.count) < acc {
                    take.append(press)
                }
            }
            // Click đọc thấy trước lúc tạo phím này (phím thật): theo thứ tự thì ứng dụng đã xử lý nó trước phím này — cả khi sổ
            // phím chưa có mốc (click chờ không còn hết hạn theo đồng hồ).
            for press in log.pending where press.key == nil && press.at + 0.02 < event.timestamp && !take.contains(press) {
                take.append(press)
            }
            let taken = take.isEmpty ? [] : log.take { press in take.contains(press) }
            return (taken, log.pending.contains { $0.key == nil })
        }
        let missedKeys = taken.filter { $0.key != nil }.count
        passedCodes = taken.sorted { $0.at < $1.at }.compactMap(\.key)
        let missedClick = taken.contains { $0.key == nil }
        if missedKeys > 0 { ledger.noteBypassed(missedKeys) }
        let clicks = Self.pointerCount()
        clicksAtLastKey = clicks
        // Click ngay trước lúc ứng dụng nhận phím này (thời điểm phím muộn hơn lúc bấm tới ~60 ms) có thể đã xảy ra sau
        // khi bấm phím: phím sau cũng coi là bị ngắt — trừ khi lần đọc nút chuột đã thấy nó (đã sắp thứ tự với phím này,
        // hay còn chờ báo ở phím sau). Click từ trước đó thì không.
        let pointerMoved = pointer.moved(clicks, recentClick: Self.secondsSinceClick()
                                            < ProcessInfo.processInfo.systemUptime - event.timestamp + 0.06,
                                         sampled: missedClick || clickPending)
        if quietChecks { scheduleCheck(step: 0, reading: readings, since: event.timestamp) }
        #if DEBUG
        let delivery = (ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000
        DebugLog.write("sổ phím: \(verdict)\(pointerMoved ? ", có click" : "")\(modifier ? ", có ⌘/⌃/⌥" : "")\(missedKeys > 0 ? ", lỡ \(missedKeys) phím đặc biệt" : "")\(missedClick ? ", click" : "") phím \(event.keyCode)\(event.isARepeat ? " (lặp)" : "") đếm \(count), tới sau \(String(format: "%.2f", delivery)) ms")
        #endif
        if missedKeys > 0 || missedClick || pointerMoved || (modifier && !keyModifier) {
            lastReason = [missedKeys > 0 ? "\(missedKeys) phím đặc biệt đi vòng" : nil, missedClick ? "đọc thấy nút chuột được nhấn" : nil,
                          pointerMoved ? "bộ đếm click đổi" : nil, modifier && !keyModifier ? "phím tắt đi vòng bộ gõ" : nil]
                .compactMap { $0 }.joined(separator: ", ")
        } else {
            lastReason = ""
        }
        if missedKeys > 0, !missedClick, !pointerMoved, !modifier, verdict.gap(modifierPressed: false) == .none { noteUnseen(taken) }
        if missedKeys > 0 || missedClick { return .bypassed }
        if everyKeyArrives {
            // Sổ phím không nói gì ở đây: phím đã đếm mà chưa thấy là phím còn trên đường, kể cả khi ứng dụng khựng lâu hơn
            // khoảng chờ của sổ (IME Lab 47995521744: bảng chuyển nhanh của RustCord trên máy lab lấy phím ra từng đợt cách
            // nhau 330 ms — sổ kết luận "có phím đi vòng" và từ đang gõ bị bỏ oan). Chỉ click và phím tắt là ngắt.
            return pointerMoved || (modifier && !keyModifier) ? .interrupted : .none
        }
        return pointerMoved ? .interrupted : verdict.gap(modifierPressed: modifier && !keyModifier)
    }

    /// Sau mỗi phím, kiểm tra vài lần (`KeyLedger.checkDelays`) xem có phím đi vòng bộ gõ không (còn phím đã đếm mà bộ
    /// gõ chưa thấy, lúc không có phím nào được bấm). Phím mới tới thì bỏ các lần còn lại.
    private func scheduleCheck(step: Int, reading: Int, since keyTime: Double, retry: Double? = nil, waits: Int = 0) {
        guard step < KeyLedger.checkDelays.count else { return }
        let due = retry ?? keyTime + KeyLedger.checkDelays[step] - ProcessInfo.processInfo.systemUptime
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + max(0.01, due), leeway: .milliseconds(10))
        timer.setEventHandler { [weak self] in
            guard let self, self.readings == reading else { return }
            self.checkTimer = nil
            let count = Self.keyDownCount()
            let since = Self.secondsSinceKeyDown()           // sau bộ đếm
            let result = self.ledger.check(keyDownCount: count, secondsSinceLastKeyDown: since,
                                           now: ProcessInfo.processInfo.systemUptime)
            switch result {
            case .resolved:
                #if DEBUG
                DebugLog.write("sổ phím: kiểm tra (phím cuối cách \(Int(since * 1000)) ms): có phím đi vòng bộ gõ")
                #endif
            case .wait where waits < 2:
                // vừa có phím được bấm (ở đâu đó) mà bộ gõ chưa thấy: thử lại khi đã yên
                self.scheduleCheck(step: step, reading: reading, since: keyTime,
                                   retry: max(0.02, self.ledger.quietTime - since), waits: waits + 1)
            case .wait:
                self.scheduleCheck(step: step + 1, reading: reading, since: keyTime)
            case .none:
                self.scheduleCheck(step: step + 1, reading: reading, since: keyTime)
            }
        }
        checkTimer = timer
        timer.resume()
    }

    private static func secondsSinceClick() -> Double {
        [CGEventType.leftMouseDown, .rightMouseDown, .otherMouseDown]
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? .infinity
    }

    /// Thời điểm click cuối hệ thống công bố (macOS 27: làm tròn xuống mốc 0,5 s).
    private static func lastClickTime() -> Double {
        ProcessInfo.processInfo.systemUptime - secondsSinceClick()
    }

    private static func pointerCount() -> UInt32 {
        let types: [CGEventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        return types.reduce(0) { $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1) }
    }
}
