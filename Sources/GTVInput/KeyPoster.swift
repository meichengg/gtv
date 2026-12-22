import AppKit
import Carbon

/// Gửi phím ⌫ ra hệ thống (CGEvent) cho đường phím của ứng dụng winit (`KeyField`). Chỉ gửi phím: không event tap, không đọc
/// gì của ứng dụng khác. Cần người dùng tự cấp quyền gửi phím cho GTV (Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Trợ
/// năng); chưa có quyền thì `available` là false và mọi ứng dụng gõ như trước.
///
/// Phím bộ gõ gửi quay lại bộ gõ như mọi phím (ứng dụng đưa keyDown cho InputMethodKit). InputMethodKit dựng lại sự kiện chỉ
/// với mã phím, chữ, phím bổ trợ và thời điểm. Phím ⌫ bộ gõ gửi vì thế mang một cờ mà ⌫ thật không bao giờ có (`mark`): dấu quay về được
/// thì bộ gõ biết chắc ⌫ nào của mình, ⌫ nào của người dùng.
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

    /// Dấu trên phím ⌫ bộ gõ gửi: cờ "phím của bàn phím số" — ứng dụng nhận ra ⌫ bằng mã phím và chỉ xem các cờ ⌘ ⌃ ⌥ ⇧. Đo ở RustCord thật
    /// (IME Lab 51133010422): cờ này về tới bộ gõ nguyên vẹn; các bit phụ thuộc thiết bị (0x200, 0x400, 0x1000) bị xoá trên đường; còn
    /// `maskHelp` thì KHÔNG dùng được — phím mang nó không tới bộ gõ, và lần sửa hỏng.
    private static let mark = CGEventFlags.maskNumericPad
    /// Ứng dụng (mã) đã trả dấu về nguyên vẹn.
    private var marksArrive = Set<String>()
    /// Có dấu nào từng quay về từ lúc bộ gõ khởi động không.
    private var marksWork = false
    /// Phím mang dấu không tới lần nào (bản macOS khác xử lý cờ này khác đi): thôi đánh dấu, nhớ qua các lần khởi động — như tới 1.15.6.
    private var marking = !UserDefaults.standard.bool(forKey: "keyPostUnmarked")

    private(set) var tap: Tap = UserDefaults.standard.string(forKey: "keyPostTap").flatMap(Tap.init) ?? .annotated

    /// Phím gửi ở nấc hiện tại không tới ứng dụng: lùi về nấc sớm hơn trong luồng sự kiện (chậm hơn nhưng chắc tới).
    func demote() {
        if marking, !marksWork {
            marking = false
            UserDefaults.standard.set(true, forKey: "keyPostUnmarked")
            DebugLog.event("đường phím: phím mang dấu không tới lần nào, thôi đánh dấu")
            return
        }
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
            down.flags = replayed || !marking ? [] : Self.mark
            up.flags = down.flags
            events += [down, up]
            entries.append(Expected(keyCode: UInt16(key), stamp: stamp, replayed: replayed))
            return true
        }
        for _ in 0..<backspaces { guard add(CGKeyCode(kVK_Delete), replayed: false) else { return false } }
        if let thenKey { guard add(thenKey, replayed: true) else { return false } }
        guard !events.isEmpty else { return false }
        expire()
        expected += entries
        for e in events { e.post(tap: tap.location) }
        return true
    }

    /// `event` có phải phím bộ gõ đã gửi không. Gọi với mọi keyDown bộ gõ nhận, trước khi xử lý.
    func match(_ event: NSEvent, in app: String) -> Own? {
        guard !expected.isEmpty else { return nil }
        expire()
        guard let first = expected.first, event.keyCode == first.keyCode,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return nil }
        if first.replayed {
            expected.removeFirst()
            return .key
        }
        if event.modifierFlags.contains(.numericPad) {
            marksArrive.insert(app)
            marksWork = true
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
