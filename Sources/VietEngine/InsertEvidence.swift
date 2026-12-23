/// Chữ đang gõ có thật sự được CHÈN ở con trỏ (một dòng lệnh, một khung soạn), hay là lệnh của chương trình (vim, less…)?
///
/// Dùng cho ô chỉ cho sửa trong lần chèn gần nhất (`TerminalStyle.lastInsert`, Tern): ở đó phần cuối của từ phải được chèn lại cùng mỗi chữ gõ thêm, tức là
/// gửi phím xoá ngay cả khi chưa có dấu nào phải sửa. Chỉ được làm vậy khi biết chắc các chữ ấy nằm trên dòng: gửi phím xoá giữa một lệnh của vim ("ciw") là
/// phá văn bản của người dùng.
///
/// Bằng chứng là con trỏ trên màn hình: chữ nào vào dòng cũng đẩy nó sang phải đúng một ô. Ở chế độ lệnh của vim phần lớn phím không dời con trỏ, dời lùi,
/// hay dời xa; vài phím ("l", "a", dấu cách…) thì cũng dời đúng một ô nên không tính là bằng chứng.
struct InsertEvidence {
    typealias Place = (x: Double, y: Double, height: Double)

    private(set) var proven = false
    /// Con trỏ lúc phím trước tới, và chữ phím ấy đưa vào (nil: phím trước không phải một chữ đi thẳng).
    private var last: Place?
    private var letter: Character?
    /// Mọi chữ từ đầu lượt gõ đều đã đẩy con trỏ đúng một ô.
    private var all = true
    /// Số chữ liền nhau như vậy, và trong đó có chữ mà ở chế độ lệnh không bao giờ đẩy con trỏ sang phải một ô.
    private var streak = 0
    private var telling = false
    /// Bề rộng một ô, đo được từ chính các chữ đã gõ.
    private(set) var cell: Double?
    /// Con trỏ lúc tay đã nghỉ sau phím cuối.
    private var resting: Place?
    private var lastKeyAt = -Double.infinity
    /// Nghỉ tay quá chừng này thì chương trình có thể đã làm việc khác: con trỏ phải còn ở đúng chỗ cũ.
    static let pause = 0.35

    /// Có gì đó bộ gõ không biết tác dụng (⏎, ⎋, mũi tên, phím tắt, click, sang ô khác).
    mutating func reset() {
        let width = cell
        self = InsertEvidence()
        cell = width
    }

    /// Gọi ở đầu mỗi phím.
    mutating func key(_ place: Place?, now: Double) {
        let paused = now - lastKeyAt > Self.pause, rested = resting
        lastKeyAt = now
        resting = nil
        let typed = letter
        letter = nil
        if proven {
            guard paused else { return }
            if let place, let rested, abs(place.x - rested.x) < 1, abs(place.y - rested.y) < 1 { return }
            reset()
            lastKeyAt = now
            last = place
            return
        }
        defer { last = place }
        guard let typed else { return }
        guard let place, let last, abs(place.y - last.y) < 0.5, (0.2...0.9).contains((place.x - last.x) / place.height) else {
            all = false
            streak = 0
            telling = false
            return
        }
        cell = place.x - last.x
        streak += 1
        if Self.telling.contains(typed) { telling = true }
        proven = telling && (all || streak >= 2)
    }

    /// Phím vừa rồi là một chữ, đi thẳng vào dòng.
    mutating func typed(_ ch: Character) { letter = ch }

    /// Tay đang nghỉ, con trỏ đứng ở `place`.
    mutating func rest(at place: Place?) { resting = place }

    /// Ở chế độ lệnh của vim các chữ này không bao giờ đẩy con trỏ sang phải đúng một ô: lệnh chờ thêm phím, xoá, sang chế độ chèn tại chỗ, lùi, lên xuống. Còn
    /// l, a, p, e, w (và dấu cách) thì có.
    private static let telling = Set("bcdfghijkmnoqrstuvxyzBCDFHJKMNOQRSTUVXYZ123456789")
}
