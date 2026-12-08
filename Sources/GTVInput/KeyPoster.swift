import AppKit
import Carbon

/// Gửi phím ⌫ ra hệ thống (CGEvent) cho đường phím của ứng dụng winit (`KeyField`). Chỉ gửi phím: không event tap, không đọc
/// gì của ứng dụng khác. Cần người dùng tự cấp quyền gửi phím cho GTV (Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Trợ
/// năng); chưa có quyền thì `available` là false và mọi ứng dụng gõ như trước.
///
/// Phím bộ gõ gửi quay lại bộ gõ như mọi phím (ứng dụng đưa keyDown cho InputMethodKit). InputMethodKit dựng lại sự kiện chỉ
/// với mã phím, chữ, phím bổ trợ và thời điểm — không giữ đánh dấu riêng nào — nên bộ gõ nhận ra phím của mình theo đúng thứ
/// tự đã gửi, kèm thời điểm khi thời điểm dùng được. Nhận nhầm một ⌫ của người dùng (bấm sát lúc gửi) thành ⌫ của bộ gõ
/// không làm sai chữ: ⌫ nào cũng xoá một ký tự, và `KeyField` tính theo đúng việc bộ gõ đã làm với từng phím.
final class KeyPoster {
    static let shared = KeyPoster()

    enum Own {
        case backspace
        /// Phím ⏎ gửi lại sau lần sửa (bộ gõ đã giữ ⏎ của người dùng lại).
        case key
    }

    private struct Expected {
        let keyCode: UInt16
        let stamp: Double
        /// Phím gửi lại (⏎), không phải ⌫.
        let replayed: Bool
    }

    private static let limit = 2.0

    private let source = CGEventSource(stateID: .privateState)
    private var expected: [Expected] = []
    private var permission: (value: Bool, at: Double)?
    /// Thời điểm của phím bộ gõ gửi (theo InputMethodKit) có khớp lúc gửi không: chỉ dùng để phân biệt sau vài lần khớp.
    private var stampAgreements = 0
    private var stampsBroken = false
    private var stampsUsable: Bool { !stampsBroken && stampAgreements >= 3 }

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

    /// Còn phím đã gửi mà chưa quay lại bộ gõ.
    var waiting: Bool {
        expire()
        return !expected.isEmpty
    }

    private func expire() {
        guard let first = expected.first, ProcessInfo.processInfo.systemUptime - first.stamp > Self.limit else { return }
        DebugLog.event("đường phím: \(expected.count) phím đã gửi không quay lại bộ gõ — thôi chờ")
        expected.removeAll()
    }

    /// Lần gửi gần nhất đi thẳng tới tiến trình của ứng dụng (không qua luồng sự kiện chung của hệ thống).
    private(set) var direct = false

    /// Gửi `backspaces` phím ⌫, rồi `thenKey` (⏎) nếu có. false: không gửi được gì.
    /// `pid`: tiến trình của ứng dụng đang gõ — phím được đưa thẳng vào hàng đợi sự kiện của nó, không đi qua luồng sự kiện
    /// chung (nơi mọi event tap của ứng dụng khác xét từng phím một: phím tới ứng dụng muộn và rời rạc, ứng dụng kịp vẽ một
    /// khung hình giữa chừng — chữ nháy). nil: không biết tiến trình, gửi vào luồng chung.
    func post(backspaces: Int, thenKey: CGKeyCode? = nil, pid: pid_t? = nil) -> Bool {
        guard available else { return false }
        let stamp = ProcessInfo.processInfo.systemUptime       // trước khi tạo phím: thời điểm của chúng không sớm hơn
        var events: [CGEvent] = []
        var entries: [Expected] = []
        func add(_ key: CGKeyCode, replayed: Bool) -> Bool {
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return false }
            down.flags = []
            up.flags = []
            events += [down, up]
            entries.append(Expected(keyCode: UInt16(key), stamp: stamp, replayed: replayed))
            return true
        }
        for _ in 0..<backspaces { guard add(CGKeyCode(kVK_Delete), replayed: false) else { return false } }
        if let thenKey { guard add(thenKey, replayed: true) else { return false } }
        guard !events.isEmpty else { return false }
        expire()
        expected += entries
        direct = pid != nil
        if let pid {
            for e in events { e.postToPid(pid) }
        } else {
            for e in events { e.post(tap: .cghidEventTap) }
        }
        return true
    }

    /// `event` có phải phím bộ gõ đã gửi không. Gọi với mọi keyDown bộ gõ nhận, trước khi xử lý.
    func match(_ event: NSEvent) -> Own? {
        guard !expected.isEmpty else { return nil }
        expire()
        guard let first = expected.first, event.keyCode == first.keyCode,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return nil }
        if first.replayed {
            expected.removeFirst()
            return .key
        }
        let delta = event.timestamp - first.stamp
        if stampsUsable, delta < -0.002 {
            return nil          // ⌫ của người dùng, bấm trước lúc gửi: nằm trước phím của bộ gõ trong hàng đợi
        }
        if !stampsBroken {
            if delta >= -0.002, delta < 1 { stampAgreements += 1 } else if stampAgreements < 3 { stampsBroken = true }
        }
        expected.removeFirst()
        return .backspace
    }
}
