import AppKit
import Carbon

/// Gửi phím ⌫ và chữ ra hệ thống (CGEvent) cho đường phím của ứng dụng winit (`KeyField`). Chỉ gửi phím: không event tap, không
/// đọc gì của ứng dụng khác. Cần người dùng tự cấp quyền gửi phím cho GTV (Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Trợ
/// năng); chưa có quyền thì `available` là false và mọi ứng dụng gõ như trước.
///
/// Phím ⌫ bộ gõ gửi quay lại bộ gõ như mọi phím (ứng dụng đưa keyDown cho InputMethodKit). InputMethodKit dựng lại sự kiện chỉ
/// với mã phím, chữ, phím bổ trợ và thời điểm — không giữ đánh dấu riêng nào — nên bộ gõ nhận ra phím của mình theo đúng thứ
/// tự đã gửi, kèm thời điểm khi thời điểm dùng được.
final class KeyPoster {
    static let shared = KeyPoster()

    enum Own {
        case backspace
        /// Phím chữ cuối của một lần gửi.
        case text
        /// Phím chữ chưa phải cuối (chữ dài hơn một sự kiện).
        case textPart
    }

    private struct Expected {
        let keyCode: UInt16
        /// nil: phím ⌫ (InputMethodKit có thể báo "\u{8}" hay "\u{7f}").
        let text: String?
        let stamp: Double
        var last = true
    }

    /// Mã phím mang chữ: phím A (không phải phím chết, ⏎, ⇥…).
    private static let textKey: CGKeyCode = 0
    /// Chữ trong một sự kiện phím: hệ thống giữ tối đa khoảng 20 đơn vị UTF-16.
    private static let chunk = 16
    private static let limit = 2.0

    private let source = CGEventSource(stateID: .privateState)
    private var expected: [Expected] = []
    private var permission: (value: Bool, at: Double)?
    /// Thời điểm của phím bộ gõ gửi (theo InputMethodKit) có khớp lúc gửi không: chỉ dùng để phân biệt sau vài lần khớp.
    private var stampAgreements = 0
    private var stampsBroken = false
    private var stampsUsable: Bool { !stampsBroken && stampAgreements >= 3 }
    /// Số phím đã gửi / đã thấy quay lại (nhật ký).
    private(set) var posted = 0

    private init() {}

    /// Có quyền gửi phím không (hỏi lại hệ thống tối đa mỗi giây: người dùng có thể vừa cấp / gỡ quyền).
    var available: Bool {
        let now = ProcessInfo.processInfo.systemUptime
        if let p = permission, now - p.at < 1 { return p.value }
        let value = CGPreflightPostEventAccess()
        if permission?.value != value { DebugLog.event("quyền gửi phím: \(value ? "có" : "không")") }
        permission = (value, now)
        return value
    }

    /// Hỏi người dùng cấp quyền (hộp thoại của hệ thống; người dùng tự bật công tắc).
    func request() {
        permission = nil
        _ = CGRequestPostEventAccess()
    }

    var waiting: Bool {
        expire()
        return !expected.isEmpty
    }

    private func expire() {
        guard let first = expected.first, ProcessInfo.processInfo.systemUptime - first.stamp > Self.limit else { return }
        DebugLog.event("đường phím: \(expected.count) phím đã gửi không quay lại bộ gõ — thôi chờ")
        expected.removeAll()
    }

    private static func pieces(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in text {
            if !current.isEmpty, current.utf16.count + ch.utf16.count > chunk {
                out.append(current)
                current = ""
            }
            current.append(ch)
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    /// Số sự kiện phím chữ của `text` (để báo cho sổ phím: chúng có thể không qua bộ gõ).
    static func textEvents(_ text: String) -> Int { pieces(text).count }

    /// Gửi `deletes` phím ⌫ rồi `text`. false: không gửi được gì.
    /// `expectText`: chờ phím chữ quay lại bộ gõ (chưa biết chúng có đi qua bộ gõ không); đã biết là không thì không chờ.
    func post(deletes: Int, text: String, expectText: Bool) -> Bool {
        guard available else { return false }
        let stamp = ProcessInfo.processInfo.systemUptime       // trước khi tạo phím: thời điểm của chúng không sớm hơn
        var events: [CGEvent] = []
        var entries: [Expected] = []
        for _ in 0..<deletes {
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: false) else { return false }
            down.flags = []
            up.flags = []
            events += [down, up]
            entries.append(Expected(keyCode: UInt16(kVK_Delete), text: nil, stamp: stamp))
        }
        let pieces = Self.pieces(text)
        for (n, piece) in pieces.enumerated() {
            let units = Array(piece.utf16)
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: Self.textKey, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: Self.textKey, keyDown: false) else { return false }
            down.flags = []
            up.flags = []
            down.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            up.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            events += [down, up]
            if expectText {
                entries.append(Expected(keyCode: UInt16(Self.textKey), text: piece, stamp: stamp, last: n == pieces.count - 1))
            }
        }
        guard !events.isEmpty else { return false }
        expire()
        expected += entries
        posted += deletes + pieces.count
        for e in events { e.post(tap: .cghidEventTap) }
        return true
    }

    /// `event` có phải phím bộ gõ đã gửi không. Gọi với mọi keyDown bộ gõ nhận, trước khi xử lý.
    func match(_ event: NSEvent) -> Own? {
        guard !expected.isEmpty else { return nil }
        expire()
        guard !expected.isEmpty,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return nil }
        if event.keyCode == UInt16(kVK_Delete) {
            // Phím chữ của lần gửi trước xếp trước ⌫ này mà chưa thấy: nó không đi qua bộ gõ.
            guard let i = expected.firstIndex(where: { $0.text == nil }) else { return nil }
            let stamp = expected[i].stamp
            let delta = event.timestamp - stamp
            if stampsUsable, delta < -0.002 {
                return nil          // ⌫ của người dùng, bấm trước lúc gửi: nằm trước phím của bộ gõ trong hàng đợi
            }
            if !stampsBroken {
                if delta >= -0.002, delta < 1 { stampAgreements += 1 } else if stampAgreements < 3 { stampsBroken = true }
            }
            expected.removeSubrange(0...i)
            return .backspace
        }
        if let first = expected.first, let text = first.text, event.keyCode == first.keyCode, event.characters == text {
            expected.removeFirst()
            return first.last ? .text : .textPart
        }
        return nil
    }
}
