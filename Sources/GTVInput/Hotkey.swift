import AppKit
import CoreGraphics
import Foundation
import VietEngine

enum Hotkey {
    /// Phím bổ trợ của mã phím `keyCode` (⇧ ⌃ ⌥ ⌘ trái / phải); nil: fn / 🌐, Caps Lock, hay mã lạ.
    private static func modifier(_ keyCode: UInt16) -> NSEvent.ModifierFlags? {
        switch keyCode {
        case 56, 60: return .shift
        case 59, 62: return .control
        case 58, 61: return .option
        case 55, 54: return .command
        default: return nil
        }
    }

    /// Sự kiện đổi phím bổ trợ này là của một phím thuộc tổ hợp `hotkey` (keyCode của ⇧ ⌃ ⌥ ⌘ trái / phải). Phím bổ trợ
    /// khác (kể cả fn, Caps Lock) thì không: lần đổi đó là nhả / nhấn một phím ngoài tổ hợp. keyCode lạ (sự kiện do chương
    /// trình tạo, điều khiển từ xa) thì coi như thuộc tổ hợp, như trước.
    static func changedKeyBelongs(to hotkey: NSEvent.ModifierFlags, keyCode: UInt16) -> Bool {
        if keyCode == 63 || keyCode == 57 { return false }       // fn / 🌐, Caps Lock
        return modifier(keyCode).map { hotkey.contains($0) } ?? true
    }

    /// Lần giữ phím bổ trợ hiện tại, tính cho mọi ô nhập liệu: phím tắt chỉ là nhấn "trơn" khi CẢ lần giữ trơn
    /// (`ModifierHold`).
    private(set) static var hold = ModifierHold()
    /// Lúc gần nhất một phím có thể đã đi vòng bộ gõ: hết một lần giữ ⌘ / ⌃ / ⌥, bộ gõ vừa được gắn vào một ô. Và giá trị của nó
    /// lúc lần giữ hiện tại bắt đầu (`ChordProof.maybeBefore`).
    private static var unseenChance = -Double.infinity
    private static var unseenBeforeHold = -Double.infinity
    /// Các lần nhấn ⌘ / ⌃ / ⌥ gần đây bắt đầu một lần giữ.
    private static var commandDowns: [Double] = []
    /// Lần giữ hiện tại có ⌘ / ⌃ / ⌥.
    private static var holdHasCommand = false

    /// Lúc phím được bấm / nhả, không phải lúc ứng dụng giao sự kiện: trình duyệt đang nạp trang giao muộn cả giây, và mọi thứ
    /// đem đối chiếu (bộ đếm hệ thống, giờ các phím đã nhận, trạng thái phím bổ trợ đọc thẳng) đều theo lúc bấm. Sự kiện mang giờ
    /// lạ (0, tương lai, quá cũ — do chương trình tạo) thì lấy lúc này.
    static func time(of event: NSEvent) -> TimeInterval {
        let now = ProcessInfo.processInfo.systemUptime
        return event.timestamp > now - 30 && event.timestamp <= now ? event.timestamp : now
    }

    /// Bộ gõ vừa được gắn vào một ô: phím gõ trước đó ở ứng dụng khác có thể nó không thấy.
    static func attached() { unseenChance = ProcessInfo.processInfo.systemUptime }

    /// ⌘ / ⌃ / ⌥ được nhấn (bắt đầu một lần giữ mới) trong (`t`, `end`].
    static func commandPressed(after t: Double, before end: Double) -> Bool {
        commandDowns.contains { $0 > t && $0 <= end }
    }

    /// Phím bổ trợ chính của lần giữ này được giữ MỘT MÌNH bao lâu tính tới lúc đủ tổ hợp (`armed`); nil: lần giữ bắt đầu bằng ⇧, hay không rõ.
    static func lead(to armed: Double) -> Double? {
        guard let since = hold.since, commandDowns.last == since else { return nil }
        return armed - since
    }

    /// Tổ hợp vừa nhả lúc `t` mà chưa chắc là nhấn trơn: thứ cần để đối chiếu với bộ đếm hệ thống.
    static func proof(releasedAt t: Double, armed: Double) -> ChordProof {
        ChordProof(heldSince: hold.since ?? armed, releasedAt: t, lastUnseenChance: unseenBeforeHold)
    }

    /// Bộ gõ nhận một sự kiện đổi phím bổ trợ, còn phím bổ trợ đang giữ (`flags` khác rỗng; nhả hết: `modifiersReleased`).
    /// Trả về true nếu phím bổ trợ chính của phím tắt `hotkey` (⌘ của ⌘⇧, không phải ⇧) vừa được nhấn một mình — bắt đầu một
    /// ⌘Tab chẳng hạn (`Modes.hotkeyModifierPressed`).
    static func modifiersChanged(_ flags: NSEvent.ModifierFlags, keyCode: UInt16, hotkey: NSEvent.ModifierFlags,
                                 at stamp: TimeInterval) -> Bool {
        let all: [NSEvent.ModifierFlags] = [.command, .control, .option, .shift]
        let held = all.filter { flags.contains($0) }.count
        let pressed = modifier(keyCode).map { flags.contains($0) } ?? (keyCode != 63 && keyCode != 57)
        hold.changed(held: held, pressed: pressed, at: stamp)
        if held == 1, pressed {
            unseenBeforeHold = unseenChance
            holdHasCommand = false
            if !flags.contains(.shift) {
                commandDowns.append(stamp)
                if commandDowns.count > 8 { commandDowns.removeFirst() }
            }
        }
        if flags != [.shift] { holdHasCommand = true }
        guard held == 1, pressed, hotkey.isSuperset(of: flags) else { return false }
        // Bộ đếm hệ thống ở mốc trước lần giữ (`ChordProof`), và phím đặc biệt được nhấn từ đây. ⇧ trước thì hạn ngắn: người gõ
        // chữ hoa nhấn ⇧ suốt, và phím ra chữ lúc giữ ⇧ luôn tới bộ gõ.
        LiveInput.shared.trackHold(for: flags.contains(.shift) ? 0.5 : 3)
        return !flags.contains(.shift)
    }

    /// Đã nhả hết phím bổ trợ — gọi SAU khi xét phím tắt (`tap` cần biết lần giữ vừa rồi).
    static func modifiersReleased(at stamp: TimeInterval) {
        if holdHasCommand { unseenChance = stamp }
        holdHasCommand = false
        hold.changed(held: 0, pressed: false, at: stamp)
        LiveInput.shared.endHold()
    }

    /// Bộ gõ nhận một keyDown.
    static func keyDown() { hold.keyDown() }

    /// Lúc nhấn tổ hợp, đang giữ sẵn phím đặc biệt hay nút chuột (vd. ⇧ nhấn sau ⌘ trong lúc giữ ←): không phải nhấn "trơn".
    static var heldAtArm = false

    /// Tổ hợp phím bổ trợ được nhấn đủ lúc `armed` và nhả hết lúc `released` (`time(of:)`) có phải là nhấn-rồi-nhả "trơn"
    /// không: không có phím thường hay cú click chuột nào xen vào (vd. ⌘⇧Z, ⌘⇧4, ⌘⇧←, ⌘⇧+click).
    /// Hỏi trực tiếp hệ thống nên đúng cả với phím tắt mà ứng dụng xử lý trước khi tới bộ gõ:
    /// - phím đặc biệt (mũi tên, Tab, ⏎…) và nút chuột: trạng thái đọc liên tục từ lúc nhấn tổ hợp (`LiveInput`);
    /// - macOS 26: thời điểm sự kiện của WindowServer cho mọi phím, tính từ lúc WindowServer thấy tổ hợp được nhấn — ứng dụng
    ///   giao chậm thì chữ Z của ⌘⇧Z có thể được bấm trước lúc bộ gõ nhận tổ hợp;
    /// - macOS 27 (thời điểm sự kiện chỉ công bố mỗi 0,5 s, làm tròn): phím ký tự trên bàn phím thật qua sự kiện HID không đi
    ///   kèm đổi phím bổ trợ (`PressLog.hotkeyTapClean`).
    /// - macOS 27 mà phím không tới từ bàn phím thật (điều khiển từ xa, chương trình gửi phím): đồng hồ HID không ghi từng phím —
    ///   không nói được gì ngay lúc nhả (`.unknown`): `Modes`
    ///   đối chiếu bộ đếm hệ thống ở mốc 0,5 giây kế tiếp (`ChordProof`).
    /// Tính cho CẢ lần giữ phím bổ trợ (`hold`), không chỉ từ lúc đủ tổ hợp: ⌘Tab rồi mới bấm ⇧ mà chưa nhả ⌘ thì lần nhả sau
    /// cùng là hết một cú chuyển ứng dụng.
    static func tap(since armed: TimeInterval, released: TimeInterval) -> PressLog.TapVerdict {
        let live = LiveInput.shared
        defer { live.endHID() }
        if hold.used || heldAtArm { return .dirty }
        let heldSince = hold.since
        switch KeyWatch.shared.counterMode {
        case .exact:
            let complete = Settings.shared.hotkey.flags.flatMap { live.hotkeyPressedAt($0, armedAt: armed) } ?? armed
            let start = min(complete, heldSince ?? complete)
            live.sample()
            let now = ProcessInfo.processInfo.systemUptime
            if live.log.touched(since: start) { return .dirty }
            let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
            return types.allSatisfy {
                let last = now - CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
                // (Ứng dụng giao lần nhả muộn: phím gõ sau đó không phải của lần giữ.)
                return last <= start || last > released + 0.01
            } ? .clean : .dirty
        case .coarse:
            let lastKeyAt = KeyWatch.shared.lastKeyAt
            return live.sampled { log in
                lastReason = log.tapReasons(armedAt: armed, heldSince: heldSince)
                return log.hotkeyTap(armedAt: armed, lastKeyAt: lastKeyAt, heldSince: heldSince)
            }
        }
    }

    /// Vì sao lần nhấn vừa xong không phải phím tắt (cho nhật ký). Gọi ngay sau `tap`.
    static func whyNot(since armed: TimeInterval) -> String {
        if hold.used { return "có phím tới bộ gõ lúc đang giữ" }
        if heldAtArm { return "đang giữ sẵn một phím khác" }
        return lastReason
    }
    private static var lastReason = ""

    /// Nhấn đủ tổ hợp rồi nhả hết trong chừng này giây: hầu như không kịp bấm thêm phím nào — đổi chế độ ngay, đối chiếu sau.
    static let quickTap = 0.1

    /// Hình dạng lần nhấn phím tắt vừa xong, cho nhật ký (không có chữ nào của người dùng).
    static func tapShape(armed: TimeInterval, released: TimeInterval) -> String {
        let late = ProcessInfo.processInfo.systemUptime - released
        func ms(_ t: Double) -> Int { Int((t * 1000).rounded()) }
        let lead = hold.since.map { "phím đầu trước \(ms(armed - $0)) ms, " } ?? ""
        let last = KeyWatch.shared.lastKeyAt
        return "\(lead)giữ \(ms(released - armed)) ms, phím cuối cách \(last > 0 ? String(ms(released - last)) : "-") ms"
            + (late > 0.05 ? ", ứng dụng giao muộn \(ms(late)) ms" : "")
    }
}
