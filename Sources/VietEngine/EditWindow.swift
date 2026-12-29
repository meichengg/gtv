/// Ô nhận chữ ẩn của Google Docs, Google Slides trên macOS: chữ của tài liệu do trang tự vẽ, ô ấy lúc nào cũng chỉ phơi ra MỘT ký tự giữ chỗ trước con trỏ.
///
/// Trang làm vậy để bảng dấu lúc giữ phím của macOS (giữ "e" rồi chọn "é") dùng được: bộ gõ chèn chữ kèm vùng thay (0, 1) thì trang đổi vùng ấy thành "ký tự ngay trước con
/// trỏ của TÀI LIỆU" và thay nó. Chữ bộ gõ đưa vào được trang lọc: ký tự điều khiển và vùng dùng riêng (U+E000…U+F8FF) bị bỏ — thay (0, 1) bằng một ký tự như thế là xoá một ký
/// tự. Xoá mấy lần rồi thay lần cuối thì sửa được bao nhiêu ký tự trước con trỏ cũng được: chỉ InputMethodKit, không gạch chân, không phím giả. (Đọc mã nhập liệu của trang
/// 26/12/2026; đo ở Zen, LibreWolf, Firefox, Safari với trang viết lại theo mã ấy: IME Lab 51937145496. DEL thì trang KHÔNG lọc, nên cách gõ của terminal trong trang ở đây ra rác.)
///
/// Ở Gecko và WebKit ô ấy là hai ký tự không bề rộng, con trỏ ở giữa: thấy vậy là biết, và chữ của tài liệu thì không bao giờ thấy được — bộ gõ đi theo dòng đang gõ như ở một
/// terminal (`Session.handleTerminal`, kiểu `.window`).
///
/// Trang vừa tải thì ô ấy còn TRỐNG TRƠN, con trỏ ở đầu; hai ký tự giữ chỗ chỉ được đặt vào khi con trỏ của tài liệu dời đi lần đầu — tức ngay trong lúc trang xử lý chữ đầu tiên
/// (đo trên trang thật 29/12/2026, tài liệu mẫu công khai của Google: Firefox, Safari để yên 24 giây vẫn trống). Trang chưa kịp xử lý chữ ấy mà phím dấu đã tới thì chỉ còn chỗ con
/// trỏ trên màn hình là cho biết (`offstage`): trang để ô ấy cách mép trên của nó 10.000 px.
///
/// Ở Chromium nó là một EditContext chỉ có dấu "_" — ô thường mà người dùng vừa gõ "_" cũng trông như vậy, nên phải có bằng chứng (`SwallowedKeysWatch.placeholder`). Từ đầu tiên
/// được gõ như trên; hết từ thì bộ gõ đưa ký tự ngăn cách kèm `eraser`: chữ bộ gõ đưa hai ký tự trở lên trong một phím thì trang thấy phím 229, và từ đó tới khi tải lại nó phơi cả
/// đoạn văn ra như một ô thường — mọi từ trước con trỏ đều đọc được, kể cả từ có từ trước.
public enum EditWindow {
    /// Ký tự trang lọc bỏ: thay một ký tự bằng nó là xoá; đi kèm một ký tự khác thì không để lại gì.
    public static let eraser = "\u{E000}"
    static let blanks = "\u{200B}\u{200B}"
    /// Đang bôi đen chữ trong tài liệu: ô ấy chỉ có đúng một dấu cách cứng, bôi đen cả. Gõ gì vào thì trang thay phần bôi đen bằng nó rồi đặt lại hai ký tự giữ chỗ.
    public static let selected = "\u{A0}"

    /// Ô đang cho thấy đúng hai ký tự giữ chỗ ấy (con trỏ, và tối đa ba đơn vị đầu ô).
    /// `seen`: ở phím trước ô này đã là ô ấy. Trang chậm hơn tay gõ thì Gecko còn đang báo lúc giữa chừng của chính lần sửa trước — vùng thay vừa được chọn, con trỏ chưa về giữa:
    /// chữ vẫn là hai ký tự ấy thì vẫn là ô ấy. (1.16.0 tưởng đã sang ô khác nên sửa theo kiểu ô thường: "tuyeêệt".)
    public static func shows(caret: Int, length: Int, head: String?, seen: Bool = false) -> Bool {
        head == blanks && (caret == 1 && length == 0 || seen && (0...2).contains(caret) && (0...2 - caret).contains(length))
    }

    /// Con trỏ của một ô còn trống nằm đúng chỗ trang để ô ẩn ấy: 10.000 px phía trên mép trên của trang (Zen, Firefox, LibreWolf trên trang thật: 9.862–9.910 điểm trên mép trên màn hình).
    /// `bottom`, `height`: con trỏ trên màn hình (điểm, trục y đi lên); `screen`: mép dưới và mép trên của các màn hình — mép trên của trang ở đâu đó trong ấy. Phóng to thu nhỏ trang thì
    /// khoảng cách và chiều cao con trỏ (17 px ở cỡ chữ mặc định 16) đổi như nhau: chỉ tỉ số của chúng là nói lên điều gì.
    public static func offstage(bottom: Double, height: Double, screen: ClosedRange<Double>) -> Bool {
        guard height >= 4, height <= 120 else { return false }
        let top = bottom + height
        return top - screen.upperBound <= height * 10_000 / 14 && top - screen.lowerBound >= height * 10_000 / 22 && top - screen.upperBound > 2_000
    }

    /// Chỗ bắt đầu của vùng thay (dài 1) cho lần sửa kế tiếp ở Gecko, khi nó đang nhớ vùng chọn (`location`, `length`). Vùng thay trùng vùng ấy thì Gecko không bảo trang chọn lại,
    /// chỉ chèn chữ — mà trang thì đã qua vùng đó rồi: chữ rơi vào con trỏ, thành thừa. Với trang, chọn ký tự giữ chỗ nào cũng là "ký tự ngay trước con trỏ của tài liệu".
    public static func editStart(location: Int, length: Int) -> Int { location == 0 && length == 1 ? 1 : 0 }
}

/// Gecko: trong tài liệu có gì từ lúc bộ gõ được gắn vào một ô còn trống trơn, NẾU ô ấy hoá ra là ô nhận chữ ẩn của Google Docs, Slides. Trang vừa tải mà còn khựng thì chưa có gì cho biết
/// điều đó, và lần sửa "đúng cho cả terminal lẫn ô thường" để ký tự mồi, ký tự xoá lại trong tài liệu ("dx␡␡" — Zen, 29/12/2026). Trang làm gì với từng lần gửi thì đã biết, nên thấy ra nó
/// rồi là biết phải bỏ những gì.
public struct DocsLedger {
    private var letters: [Character] = []
    /// Số ký tự của phần đang soạn (nil: không có).
    private var composing: Int?
    private var valid = false
    /// Đã gửi gì cho ô ngoài các phím gõ thẳng.
    public private(set) var edited = false
    /// Trong ô ẩn đã có hai ký tự giữ chỗ (chỉ từ chữ đầu tiên trở đi): chỉ khi ấy một vùng thay mới chọn được gì.
    private var primed = false
    public init() {}
    public var text: String? { valid && composing == nil ? String(letters) : nil }
    /// Ô mà hoá ra là ô ấy thì tài liệu có thể đang sai: đáng xem lại ô giữa hai phím.
    public var matters: Bool { valid && edited }
    public mutating func begin() { self = DocsLedger(); valid = true }
    /// Phím không biết trang làm gì với nó.
    public mutating func lost() { valid = false }
    /// Trang lọc ký tự điều khiển và vùng dùng riêng; U+007F thì không.
    private static func kept(_ text: String) -> [Character] {
        Array(String(String.UnicodeScalarView(text.unicodeScalars.filter { !($0.value < 9 || (0x0C...0x1F).contains($0.value) || (0xE000...0xF8FF).contains($0.value)) })))
    }
    /// Ô ẩn chỉ có hai ký tự giữ chỗ: vùng thay bắt đầu quá chúng thì không chọn được gì. (Bắt đầu đúng ở cuối chúng thì có: Gecko kéo vùng ấy tới hết ô, trang thấy một vùng chứ không phải một con
    /// trỏ — đo ở Zen, 29/12/2026.)
    private mutating func clear(over range: (at: Int, length: Int)) {
        if let n = composing {
            letters.removeLast(min(n, letters.count))
            composing = nil
        } else if range.length > 0, range.at <= 2, primed, !letters.isEmpty {
            letters.removeLast()
        }
    }
    public mutating func typed(_ text: String) {
        guard valid else { return }
        letters += Self.kept(text)
        primed = true
    }
    public mutating func backspaced() { if valid, letters.popLast() == nil { valid = false } }
    /// `range`: vùng thay đi kèm (dài 0: không có) — với trang thì vùng nào chọn được gì cũng là ký tự ngay trước con trỏ của tài liệu.
    public mutating func inserted(_ text: String, over range: (at: Int, length: Int) = (0, 0)) {
        guard valid else { return }
        clear(over: range)
        letters += Self.kept(text)
        (edited, primed) = (true, true)
    }
    public mutating func marked(_ text: String, over range: (at: Int, length: Int) = (0, 0)) {
        guard valid else { return }
        clear(over: range)
        let new = Self.kept(text)
        letters += new
        composing = text.isEmpty ? nil : new.count
        (edited, primed) = (true, true)
    }

    /// Sửa `have` (chữ đang có) thành `want`: bỏ mấy ký tự cuối, thay bằng gì. nil: đã đúng. Hai bên không cùng bắt đầu ở một chỗ (số ký tự ngăn cách khác nhau) thì chỉ sửa từ cuối.
    public static func fix(_ have: String, to want: String) -> (deleting: Int, text: String)? {
        func separates(_ c: Character) -> Bool { c == " " || c == "\n" || (c.isPunctuation && c.isASCII) }
        var a = Array(have), b = Array(want)
        if a.filter(separates).count != b.filter(separates).count {
            a = Array(a.reversed().prefix { !separates($0) }.reversed())
            b = Array(b.reversed().prefix { !separates($0) }.reversed())
        }
        let same = zip(a, b).prefix { $0 == $1 }.count
        return same < a.count || same < b.count ? (a.count - same, String(b[same...])) : nil
    }
}

/// Gecko, WebKit: ô đang gõ có phải ô nhận chữ ẩn của Google Docs, Slides không — xem ở đầu mỗi phím. Bỏ hết khi bộ gõ được gắn lại.
public struct EditWindowWatch {
    public init() {}
    /// Phím trước đã thấy ô này là ô ấy.
    public private(set) var seen = false
    /// Từ lúc bộ gõ được gắn vào ô, nó đã có lần cho thấy đúng hai ký tự giữ chỗ.
    public private(set) var known = false
    /// Gecko: ô nằm đúng chỗ trang để ô ấy (`EditWindow.offstage`). nil: chưa hỏi. Hỏi ở phím gõ vào một ô trống; trang vừa đưa focus vào ô rồi mới dời nó đi, nên chưa phải thì hỏi lại ở hai phím sau.
    public private(set) var offstage: Bool?
    private var asked = 0

    /// `head`: `n` đơn vị đầu ô, nil nếu ô ngắn hơn thế. (Chỉ hỏi khi con trỏ đứng ở đầu ô: ô thường đang gõ dở không tốn câu nào.)
    public mutating func look(location: Int, length: Int, gecko: Bool, head: (Int) -> String?, isOffstage: () -> Bool) -> Bool {
        let before = seen
        seen = false
        if gecko, offstage != false || asked < 3 || known, location == 0 || before && location <= 2, length <= (before ? 2 : 1) {
            // Tab vừa mở: ô còn trống trơn. Đang bôi đen chữ trong tài liệu: ô chỉ có một dấu cách cứng, bôi đen. Chỗ của ô trên màn hình nói thay.
            let first = head(1), selected = first == EditWindow.selected && length == 1 && head(2) == nil
            if first == nil || selected {
                if offstage != true, asked < 3 { (offstage, asked) = (isOffstage(), asked + 1) }
                seen = offstage == true || known && selected
                if seen { return true }
            }
        }
        guard location == 1 && length == 0 || before && location <= 2 && length <= 2 else { return false }
        // (Ô chỉ có chừng ấy: vùng dài hơn thì trình duyệt không trả lời, hay trả lời ngắn hơn.)
        guard head(1) == "\u{200B}", let two = head(2), head(3) == nil else { return false }
        seen = EditWindow.shows(caret: location, length: length, head: two, seen: before)
        if seen { known = true }
        return seen
    }
}
