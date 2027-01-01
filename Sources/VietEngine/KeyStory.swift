/// Các phím đã gõ vào một ô từ lúc nó còn trống trơn, và chữ ĐÚNG RA phải có ở đó: chữ của một ô thường không bao giờ chậm, sau đúng các phím ấy.
///
/// Trang còn đang tải, đứng hình, hay chưa cho biết ô là gì thì mấy lần sửa đầu có thể đi nhầm cách, mất, hay để lại rác — mỗi lúc một kiểu. Biết ra ô là gì rồi thì không cần lần lại từng lần sai:
/// so chữ đang có với chữ này rồi sửa một lần. ("khi mới load tab google docs, gõ "đẳng" thì thành "d9ẳng"" — người dùng, 29/12/2026.)
public struct KeyStory {
    /// ⌫ là U+007F. (Caps Lock: phím `[ ]` của Telex không tự mang chữ hoa như phím chữ.)
    private var keys: [(key: Character, capsLock: Bool)] = []
    /// Biết đủ mọi phím từ lúc ô trống trơn, và con trỏ luôn ở cuối.
    public private(set) var known = false
    private static let limit = 160
    public init() {}
    public var isEmpty: Bool { keys.isEmpty }
    /// Có ⌫ trong đó. (Lùi vào một từ đã trở về các phím đã gõ — "nhaft", ⌫ — thì phần còn lại nên là gì, mỗi loại ô một khác.)
    public var erases: Bool { keys.contains { $0.key == "\u{7f}" } }
    public mutating func begin() { (keys, known) = ([], true) }
    /// Một phím, một cú click không biết trang làm gì với nó.
    public mutating func lost() { (keys, known) = ([], false) }
    public mutating func typed(_ text: String, capsLock: Bool = false) {
        guard known else { return }
        keys += text.map { ($0, capsLock) }
        if keys.count > Self.limit { lost() }
    }
    public mutating func backspaced() {
        guard known else { return }
        keys.append(("\u{7f}", false))
        if keys.count > Self.limit { lost() }
    }

    /// Chữ đúng ra phải có trước con trỏ, và từ đang gõ dở ở cuối nó (`word` rỗng: không có). nil: không còn biết.
    public func outcome(options: EngineOptions) -> (text: String, word: Engine)? {
        guard known else { return nil }
        let field = IdealField(), session = Session()
        for (key, capsLock) in keys {
            session.engine.capsLock = capsLock
            let handled = session.handle(key == "\u{7f}" ? .backspace : .char(key), field, options: options, forceMarked: false)
            if !handled { field.pass(key) }
            field.now += 0.1
        }
        let text = field.text
        if !text.hasSuffix(session.engine.displayed) { session.engine.reset() }
        return (text, session.engine)
    }
}

/// Ô thường lý tưởng: phím nào cũng vào ngay, lần sửa nào cũng đúng chỗ, con trỏ luôn ở cuối.
private final class IdealField: TextClient {
    private var units: [UInt16] = []
    var now = 1.0
    var text: String { String(decoding: units, as: UTF16.self) }
    func pass(_ key: Character) {
        guard key == "\u{7f}" else { return units += Array(String(key).utf16) }
        if let last = text.last { units.removeLast(String(last).utf16.count) }
    }
    func selectedRange() -> (location: Int, length: Int)? { (units.count, 0) }
    func text(location: Int, length: Int) -> String? {
        guard location >= 0, length >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<(location + length)], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with text: String) {
        guard location >= 0, length >= 0, location + length <= units.count else { return }
        units.replaceSubrange(location..<(location + length), with: Array(text.utf16))
    }
    func insertText(_ text: String) { units += Array(text.utf16) }
    func setMarkedText(_ text: String) {}
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { replaceText(location: location, length: length, with: text) }
    func replaceComposed(location: Int, length: Int, with text: String, hidden: Bool) { replaceText(location: location, length: length, with: text) }
    func kitHit(before caret: Int) -> Int? { caret - 1 }
    func schedule(after delay: Double, _ work: @escaping () -> Void) {}
    func currentTime() -> Double { now }
}

/// Chromium: trong tài liệu Google Docs có gì trước con trỏ, NẾU ô trống trơn bộ gõ vừa được gắn vào là ô nhận chữ ẩn của nó. Trang làm gì với từng thứ gửi tới thì đã biết (`EditWindow`; viết lại từ
/// mã nhập liệu của trang, và đo trên trang thật ở Helium 29/12/2026):
/// - lúc đầu ô ấy chỉ có dấu "_": vùng thay (0, 1) là ký tự ngay trước con trỏ của tài liệu, vùng khác thì trang bỏ cả lần ấy;
/// - chữ bộ gõ chèn nhiều ký tự một lần trong phím thì trang thấy phím 229, và từ đó nó phơi cả đoạn văn ra (`mirrored`): vùng thay tính từ đầu đoạn;
/// - ký tự điều khiển (trừ U+007F) và vùng dùng riêng thì trang lọc bỏ.
public struct DocsPaper {
    /// Những gì đã vào tài liệu từ lúc bộ gõ được gắn vào ô, khi trang xử lý xong mọi thứ đã gửi.
    public var text: String { String(decoding: units, as: UTF16.self) }
    private(set) var units: [UInt16] = []
    /// … trong đó đơn vị nào là chữ thường, chữ số gõ thẳng bằng phím.
    private var byKey: [Bool] = []
    /// Có chữ như vậy, không kể thứ đưa vào cuối cùng.
    var letteredBefore: Bool { byKey.dropLast().contains(true) }
    /// … trong bấy nhiêu đơn vị đầu.
    func lettered(upTo count: Int) -> Bool { byKey.prefix(max(0, count)).contains(true) }
    public private(set) var mirrored = false { didSet { if mirrored, !oldValue { opened = units.count } } }
    /// Trang phơi đoạn văn ra khi nhận chuỗi kết thúc ở đây trong `units`: lần nào nó cho thấy đoạn văn thì trong đó cũng đã có ít nhất bấy nhiêu đơn vị đầu.
    private(set) var opened = 0
    public private(set) var known = false
    /// Bộ gõ đã gửi gì đó ngoài các phím gõ thẳng.
    public private(set) var edited = false
    /// Đã có lần ô cho thấy từ đầu nó tới con trỏ chỉ có những chữ ấy.
    public var opensField = false
    /// Đoạn văn có gì trước những chữ ấy thì chỉ trang mới biết: chúng bắt đầu từ đây trong ô. nil: chưa thấy.
    public var base: Int?
    public init() {}
    /// Sổ của một dòng mới sau ⏎ ở một terminal: trang có thể vừa đưa con trỏ sang một ô THƯỜNG, chữ nào cũng phơi ra ngay từ đầu.
    public private(set) var ofLine = false
    public mutating func begin(ofLine: Bool = false) {
        self = DocsPaper()
        known = true
        mirrored = ofLine
        self.ofLine = ofLine
    }
    public mutating func lost() { self = DocsPaper() }

    static func kept(_ text: String) -> [UInt16] {
        Array(String(String.UnicodeScalarView(text.unicodeScalars.filter { !($0.value < 9 || (0x0C...0x1F).contains($0.value) || (0xE000...0xF8FF).contains($0.value)) })).utf16)
    }
    /// Các lần chèn ở con trỏ gần đây, cũ trước mới sau: trang chưa báo về thì trong bộ đệm của trình duyệt chúng là chữ đoán, chồng ngược lên nhau.
    private(set) var inserts: [String] = []
    private mutating func add(_ new: String, typed: Bool = false) {
        inserts = (inserts + [new]).suffix(16)
        let more = Self.kept(new)
        units += more
        byKey += more.map { typed && !XtermField.stays($0) }
    }
    private mutating func drop(_ count: Int) { units.removeLast(count); byKey.removeLast(count) }
    private mutating func dropCharacters(_ count: Int) { drop(units.count - String(text.dropLast(count)).utf16.count) }

    /// Một ký tự gõ thẳng (hay bộ gõ đưa đúng một ký tự trong phím: với trang cũng vậy).
    public mutating func typed(_ one: String) { if known { add(one, typed: true) } }
    /// Chữ bộ gõ chèn ở con trỏ. `inKey`: trong lúc xử lý một phím, nhiều hơn một ký tự.
    public mutating func inserted(_ new: String, inKey: Bool) {
        guard known else { return }
        edited = true
        add(new)
        if inKey { mirrored = true }
    }
    /// Chuỗi vừa chèn giữa hai phím đã được trình duyệt gom vào phím chen ngang: trang thấy phím 229.
    public mutating func sentInKey() { if known { mirrored = true } }
    public mutating func backspaced() { if known, !units.isEmpty { dropCharacters(1) } }
    /// Một lần thay có vùng, `location` tính từ đầu ô như trình duyệt đang thấy.
    public mutating func replaced(at location: Int, length: Int, with new: String) {
        guard known else { return }
        edited = true
        guard mirrored else {
            guard location == 0, length == 1 else {
                if location >= 0, location + length <= 1 { lost() }         // (chèn ở hai đầu dấu "_": bộ gõ không làm vậy)
                return
            }
            guard !units.isEmpty else { return }
            dropCharacters(1)
            return add(new)
        }
        // (Chưa biết chữ ấy bắt đầu ở đâu trong ô, mà phiên gõ thì đã thấy chỗ của nó và sửa: lần sửa nào cũng kết thúc ở con trỏ, tức ở cuối sổ.)
        if base == nil, !ofLine {
            guard location + length >= units.count else { return lost() }
            base = location + length - units.count
        }
        let at = location - (base ?? 0)
        guard location >= 0, at + length <= units.count else { return }                 // (trang bỏ nó)
        guard at >= 0, at + length == units.count else { return lost() }                // (chữ có sẵn, hay con trỏ dời vào giữa)
        drop(units.count - at)
        add(new)
    }
    /// Bộ gõ thay `count` ký tự trước con trỏ của tài liệu, từng ký tự một (`EditWindow`) — chỉ đúng lúc trang còn giấu chữ.
    public mutating func edited(deleting count: Int, with new: String) {
        guard known else { return }
        guard !mirrored else { return lost() }
        edited = true
        dropCharacters(count)
        add(new)
    }
}

/// Phải làm gì với một ô đã biết chắc là giữ chữ, khi biết trong đó đang có gì và đúng ra phải có gì (`SwallowedKeysWatch.docsPlan`).
public struct DocsPlan {
    /// Cả đoạn văn phơi ra (một ô thường); không thì Google Docs còn giấu chữ.
    public let shown: Bool
    /// Bộ đệm đã cho thấy đủ mọi thứ đã gửi: vùng sửa nằm gọn trong chữ trang đang có.
    public let whole: Bool
    /// Chữ đúng ra phải có từ `base` tới con trỏ, và từ đang gõ dở ở cuối nó.
    public let text: String, word: Engine
    public let base: Int
    /// Bỏ bấy nhiêu ký tự cuối (`units` đơn vị UTF-16, kể từ `at`) rồi đưa vào `new`. nil: chữ trong ô đúng rồi.
    public let edit: (deleting: Int, at: Int, units: Int, new: String)?
    /// Bộ đệm còn có thể cho thấy những gì tới khi trang làm xong lần sửa ấy, cũ trước mới sau; và các lần chèn trình duyệt có thể còn đang đoán. (Trang làm xong hết rồi thì không có.)
    public let stained: [String], inserts: [String]
}
