/// Ứng dụng có còn đưa phím cho bộ gõ sau một lần đổi chế độ hay đổi nguồn gõ không.
///
/// `TISSelectInputSource` gọi từ một tiến trình nền (bộ gõ, LockIME…) đổi nguồn chung của máy trước, rồi mới nhắn cho ứng dụng đang có bàn phím tự chọn nguồn ấy và mở phiên
/// nhập của chế độ mới cho ô đang gõ. Ứng dụng bận thì đọc thấy nguồn chung đã là nguồn mới trước khi mở lời nhắn, tưởng không có gì phải làm, và bỏ luôn bước mở phiên: từ đó
/// phím đi thẳng vào ô, thanh menu vẫn hiện V mà gõ ra số, tới khi ô mất focus rồi có lại. (Đọc mã HIToolbox macOS 27.3 và đo, 27/12/2026: lần đổi đầu tiên của một ứng dụng vừa
/// mở, lúc nó bận 0,1–0,5 giây; Orca trên máy lab 3/35 lần mở.)
///
/// Ứng dụng nào mở được phiên thì báo chế độ mới lại cho bộ gõ (`setValue`). Không thấy lời báo ấy thì hỏi ô một câu — nó trả lời được là đã hết bận — chờ thêm một nhịp, rồi nhờ chính
/// ứng dụng lật sang chế độ kia và về: chọn từ bên trong nó thì không có gì để bỏ qua. Mọi lần đổi bình thường đều có lời báo trong vài mili giây: không câu hỏi, không lần lật nào.
public struct LinkWatch: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        /// Không còn gì phải làm.
        case done
        /// Hỏi ô một câu rồi xem lại sau `after` giây.
        case ask(after: Double)
        /// Nhờ ứng dụng lật sang chế độ kia rồi về, xem lại sau `after` giây.
        case flip(after: Double)
        /// Đã lật mà vẫn không có lời báo.
        case giveUp
    }
    /// Chờ lời báo đầu tiên.
    public static let patience = 0.3
    private static let afterAsk = 0.12
    private enum Phase: Sendable { case waiting, asked, flipped }
    private var mode: String?
    private var phase = Phase.waiting
    /// Chế độ ô đang gắn đã báo lần gần nhất: nguồn chung thành đúng chế độ ấy thì không có gì phải chờ (mỗi lần đổi được báo mấy lần).
    private var known: String?
    /// Mỗi lần đổi một số: lần xem lại đã hẹn cho lần đổi trước thì thôi.
    public private(set) var serial = 0

    public init() {}
    public var expecting: Bool { mode != nil }

    /// Nguồn gõ vừa thành `mode` của GTV, và ô đang gắn với bộ gõ. Trả về số của lần này để hẹn xem lại; nil: đang chờ đúng lần ấy rồi.
    public mutating func changed(to mode: String) -> Int? {
        guard mode != known, self.mode != mode else { return nil }
        serial += 1
        (self.mode, phase) = (mode, .waiting)
        return serial
    }
    /// Ứng dụng báo chế độ `mode` (`setValue`), hay bộ gõ được gắn vào một ô.
    public mutating func reported(_ mode: String) {
        known = mode
        if mode == self.mode { self.mode = nil }
    }
    /// Ô được gắn lại, hay rời ô: phiên mở lại từ đầu.
    public mutating func reattached() { (mode, known) = (nil, nil) }
    /// Có sự kiện từ ứng dụng tới bộ gõ SAU khi nó đã trả lời câu hỏi: nó vẫn đưa phím.
    public mutating func eventArrived() { if mode != nil, phase != .waiting { settle() } }
    private mutating func settle() { (known, mode) = (mode, nil) }

    public mutating func look(_ serial: Int) -> Step {
        guard mode != nil, serial == self.serial else { return .done }
        switch phase {
        case .waiting:
            phase = .asked
            return .ask(after: Self.afterAsk)
        case .asked:
            phase = .flipped
            return .flip(after: Self.patience)
        case .flipped:
            settle()
            return .giveUp
        }
    }
}

/// Các lần GTV tự lật qua chế độ kia rồi về để ứng dụng gắn lại (`LinkWatch`). Mỗi lần nó chọn chế độ kia thì ứng dụng báo lại đúng một lần, có khi rất muộn (bận thì đọc các lời nhắn cũ sau khi GTV đã
/// lật xong): lời báo ấy là của GTV. Tính nhầm nó là người dùng chọn thì chế độ nhảy sang tiếng Anh — đúng thứ lần lật này phải chữa.
public struct FlipLedger: Equatable, Sendable {
    private var other: String?
    private var at = 0.0
    /// Số lần đã chọn chế độ kia mà chưa có lời báo.
    private var owed = 0
    /// Đang ở giữa các lần chọn: hệ thống ở chế độ kia là đúng ý GTV, đừng chọn lại.
    public private(set) var busy = false

    public init() {}

    /// Sắp chọn `id` trong một lần lật; `other`: chế độ kia.
    public mutating func select(_ id: String, other: String, at now: Double) {
        if self.other != other { owed = 0 }
        (self.other, at, busy) = (other, now, true)
        if id == other { owed += 1 }
    }
    /// Lật xong: hệ thống phải về chế độ đang dùng.
    public mutating func finished() { busy = false }
    /// Chế độ được đổi thật.
    public mutating func forget() { self = FlipLedger() }

    /// Chế độ `id` vừa thấy có phải của một lần lật không. `reported`: ứng dụng báo; không thì hệ thống đang ở đó. `userActed`: người dùng vừa làm một thao tác có thể là chọn bộ gõ (chỉ hỏi khi
    /// đã quá một giây: trong một giây thì số lần còn nợ đủ để phân biệt).
    public mutating func claims(_ id: String, reported: Bool, at now: Double, userActed: () -> Bool) -> Bool {
        guard let other, id == other else { return false }
        let age = now - at
        let mine = busy || (age <= 1 ? owed > 0 || !reported : owed > 0 && age <= 30 && !userActed())
        guard mine else {
            forget()
            return false
        }
        if reported { owed = max(0, owed - 1) }
        return true
    }
}
