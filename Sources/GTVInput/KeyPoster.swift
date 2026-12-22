import AppKit
import Carbon

/// Gửi phím ⌫ ra hệ thống (CGEvent) cho đường phím của ứng dụng winit (`KeyField`). Chỉ gửi phím: không event tap, không đọc
/// gì của ứng dụng khác. Cần người dùng tự cấp quyền gửi phím cho GTV (Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Trợ
/// năng); chưa có quyền thì `available` là false và mọi ứng dụng gõ như trước.
///
/// Phím bộ gõ gửi quay lại bộ gõ như mọi phím (ứng dụng đưa keyDown cho InputMethodKit). InputMethodKit dựng lại sự kiện chỉ
/// với mã phím, chữ, phím bổ trợ và thời điểm. Phím ⌫ bộ gõ gửi vì thế mang một bit cờ không phím thật nào có (`mark`): dấu quay về
/// được thì bộ gõ biết chắc ⌫ nào của mình, ⌫ nào của người dùng.
///
/// Chưa thấy dấu quay về bao giờ (ở ứng dụng đó) thì nhận theo thứ tự đã gửi, như tới 1.15.6. Cách ấy sai khi ứng dụng khựng đúng lúc người
/// dùng bấm ⌫: phím đó bị nhận thành ⌫ của bộ gõ, và ⌫ thừa ra chỉ được tính cho người dùng khi không còn lần sửa nào trên đường — lúc đó nó
/// xoá một chữ gõ sau ("đẳng" còn "đng": IME Lab 51125033873; bài thử `testUserBackspaceAmongOwnKeys`).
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

    /// Chỗ đưa phím vào luồng sự kiện của hệ thống. Mặc định: điểm cuối cùng trước khi sự kiện tới ứng dụng — sau mọi event
    /// tap ở tầng HID và tầng phiên của các ứng dụng khác. Mỗi event tap chặn được phím là một lượt hỏi đồng bộ sang tiến
    /// trình của nó cho TỪNG phím (máy người dùng báo chữ giật có 21 event tap, khoảng 10 cái chặn phím — bộ gõ khác, trình
    /// quản lý cửa sổ, Raycast…): phím đi từ tầng HID tới ứng dụng rời rạc, ứng dụng kịp vẽ một khung hình giữa hai phím ⌫
    /// của cùng một lần sửa — chữ co lại từng nấc rồi mới hiện chữ mới. Phím đưa vào điểm cuối thì tới ứng dụng liền một
    /// mạch, và các ứng dụng kia cũng không thấy phím ⌫ của GTV. Lần gửi không quay lại bộ gõ thì lùi một nấc (`demote`).
    enum Tap: String {
        case annotated, session, hid

        var location: CGEventTapLocation {
            switch self {
            case .annotated: return .cgAnnotatedSessionEventTap
            case .session: return .cgSessionEventTap
            case .hid: return .cghidEventTap
            }
        }
    }

    /// Dấu trên phím bộ gõ gửi: bit cờ phụ thuộc thiết bị không gán cho phím nào — ứng dụng chỉ xem các cờ ⌘ ⌃ ⌥ ⇧.
    private static let mark = CGEventFlags(rawValue: 0x200)
    /// Ứng dụng (mã) đã trả dấu về nguyên vẹn.
    private var marksArrive = Set<String>()

    private(set) var tap: Tap = UserDefaults.standard.string(forKey: "keyPostTap").flatMap(Tap.init) ?? .annotated

    /// Phím gửi ở nấc hiện tại không tới ứng dụng: lùi về nấc sớm hơn trong luồng sự kiện (chậm hơn nhưng chắc tới).
    func demote() {
        let next: Tap = tap == .annotated ? .session : .hid
        guard next != tap else { return }
        DebugLog.event("đường phím: phím gửi ở nấc \(tap.rawValue) không tới, chuyển sang nấc \(next.rawValue)")
        tap = next
    }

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
        marksArrive.removeAll()
        expected.removeAll()
    }

    /// Gửi `backspaces` phím ⌫, rồi `thenKey` (⏎) nếu có. false: không gửi được gì.
    func post(backspaces: Int, thenKey: CGKeyCode? = nil) -> Bool {
        guard available else { return false }
        let stamp = ProcessInfo.processInfo.systemUptime       // trước khi tạo phím: thời điểm của chúng không sớm hơn
        var events: [CGEvent] = []
        var entries: [Expected] = []
        func add(_ key: CGKeyCode, replayed: Bool) -> Bool {
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return false }
            down.flags = replayed ? [] : Self.mark
            up.flags = down.flags
            events += [down, up]
            entries.append(Expected(keyCode: UInt16(key), stamp: stamp, replayed: replayed))
            return true
        }
        for _ in 0..<backspaces { guard add(CGKeyCode(kVK_Delete), replayed: false) else { return false } }
        #if DEBUG
        // Lượt đo của IME Lab (`labKeyMark` = "200,200000"): mỗi phím ⌫ mang một cờ lạ, xem cờ nào quay về được tới bộ gõ (`match`).
        if let marks = UserDefaults.standard.string(forKey: "labKeyMark")?.split(separator: ",").compactMap({ UInt64($0, radix: 16) }), !marks.isEmpty {
            for (i, e) in events.enumerated() { e.flags = CGEventFlags(rawValue: marks[(i / 2) % marks.count]) }
        }
        #endif
        if let thenKey { guard add(thenKey, replayed: true) else { return false } }
        guard !events.isEmpty else { return false }
        expire()
        expected += entries
        for e in events { e.post(tap: tap.location) }
        return true
    }

    /// `event` có phải phím bộ gõ đã gửi không. Gọi với mọi keyDown bộ gõ nhận, trước khi xử lý.
    func match(_ event: NSEvent, in app: String) -> Own? {
        #if DEBUG
        if event.keyCode == UInt16(kVK_Delete), UserDefaults.standard.string(forKey: "labKeyMark") != nil {
            DebugLog.write("đo cờ: ⌫ tới, cờ \(String(event.modifierFlags.rawValue, radix: 16)), chờ \(expected.count) phím đã gửi")
        }
        #endif
        guard !expected.isEmpty else { return nil }
        expire()
        guard let first = expected.first, event.keyCode == first.keyCode,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return nil }
        if first.replayed {
            expected.removeFirst()
            return .key
        }
        if UInt64(event.modifierFlags.rawValue) & Self.mark.rawValue != 0 {
            marksArrive.insert(app)
        } else if marksArrive.contains(app) {
            return nil          // không có dấu: ⌫ của người dùng, tới lúc phím của bộ gõ còn trên đường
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
