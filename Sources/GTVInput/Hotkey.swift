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

    /// Bộ gõ nhận một sự kiện đổi phím bổ trợ, còn phím bổ trợ đang giữ (`flags` khác rỗng; nhả hết: `modifiersReleased`).
    /// Trả về true nếu phím bổ trợ chính của phím tắt `hotkey` (⌘ của ⌘⇧, không phải ⇧) vừa được nhấn một mình — bắt đầu một
    /// ⌘Tab chẳng hạn (`Modes.hotkeyModifierPressed`).
    static func modifiersChanged(_ flags: NSEvent.ModifierFlags, keyCode: UInt16, hotkey: NSEvent.ModifierFlags) -> Bool {
        let all: [NSEvent.ModifierFlags] = [.command, .control, .option, .shift]
        let held = all.filter { flags.contains($0) }.count
        let pressed = modifier(keyCode).map { flags.contains($0) } ?? (keyCode != 63 && keyCode != 57)
        hold.changed(held: held, pressed: pressed, at: ProcessInfo.processInfo.systemUptime)
        // ⇧ trước thì không cần đọc trạng thái phím: phím ra chữ (chữ hoa) luôn tới bộ gõ.
        guard held == 1, pressed, !flags.contains(.shift), hotkey.isSuperset(of: flags) else { return false }
        LiveInput.shared.trackHold(for: 3)
        return true
    }

    /// Đã nhả hết phím bổ trợ — gọi SAU khi xét phím tắt (`isCleanTap` cần biết lần giữ vừa rồi).
    static func modifiersReleased() {
        hold.changed(held: 0, pressed: false, at: ProcessInfo.processInfo.systemUptime)
        LiveInput.shared.endHold()
    }

    /// Bộ gõ nhận một keyDown.
    static func keyDown() { hold.keyDown() }

    /// Lúc nhấn tổ hợp, đang giữ sẵn phím đặc biệt hay nút chuột (vd. ⇧ nhấn sau ⌘ trong lúc giữ ←): không phải nhấn "trơn".
    static var heldAtArm = false

    /// Tổ hợp phím bổ trợ được nhấn từ thời điểm `armed` (systemUptime, lúc bộ gõ nhận) có phải là nhấn-rồi-nhả "trơn"
    /// không: không có phím thường hay cú click chuột nào xen vào (vd. ⌘⇧Z, ⌘⇧4, ⌘⇧←, ⌘⇧+click).
    /// Hỏi trực tiếp hệ thống nên đúng cả với phím tắt mà ứng dụng xử lý trước khi tới bộ gõ:
    /// - phím đặc biệt (mũi tên, Tab, ⏎…) và nút chuột: trạng thái đọc liên tục từ lúc nhấn tổ hợp (`LiveInput`);
    /// - macOS 26: thời điểm sự kiện của WindowServer cho mọi phím, tính từ lúc WindowServer thấy tổ hợp được nhấn — ứng dụng
    ///   giao chậm thì chữ Z của ⌘⇧Z có thể được bấm trước lúc bộ gõ nhận tổ hợp;
    /// - macOS 27 (thời điểm sự kiện chỉ công bố mỗi 0,5 s, làm tròn): phím ký tự trên bàn phím thật qua sự kiện HID không đi
    ///   kèm đổi phím bổ trợ (`PressLog.hotkeyTapClean`).
    /// Tính cho CẢ lần giữ phím bổ trợ (`hold`), không chỉ từ lúc đủ tổ hợp: ⌘Tab rồi mới bấm ⇧ mà chưa nhả ⌘ thì lần nhả sau
    /// cùng là hết một cú chuyển ứng dụng.
    static func isCleanTap(since armed: TimeInterval) -> Bool {
        let live = LiveInput.shared
        defer { live.endHID() }
        if hold.used { return false }
        let heldSince = hold.since
        switch KeyWatch.shared.counterMode {
        case .exact:
            let complete = Settings.shared.hotkey.flags.flatMap { live.hotkeyPressedAt($0, armedAt: armed) } ?? armed
            let start = min(complete, heldSince ?? complete)
            live.sample()
            let now = ProcessInfo.processInfo.systemUptime
            if heldAtArm || live.log.touched(since: start) { return false }
            let held = now - start
            let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
            return types.allSatisfy {
                CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) >= held
            }
        case .coarse:
            let lastKeyAt = KeyWatch.shared.lastKeyAt
            let held = heldAtArm
            return live.sampled { log in
                !held && log.hotkeyTapClean(armedAt: armed, lastKeyAt: lastKeyAt, heldSince: heldSince)
            }
        }
    }

    /// Hình dạng lần nhấn phím tắt vừa xong, cho nhật ký (không có chữ nào của người dùng).
    static func tapShape(armed: TimeInterval) -> String {
        let now = ProcessInfo.processInfo.systemUptime
        func ms(_ t: Double) -> Int { Int((t * 1000).rounded()) }
        let lead = hold.since.map { "phím đầu trước \(ms(armed - $0)) ms, " } ?? ""
        let last = KeyWatch.shared.lastKeyAt
        return "\(lead)giữ \(ms(now - armed)) ms, phím cuối cách \(last > 0 ? String(ms(now - last)) : "-") ms"
    }
}
