/// Phần chữ đứng trước con trỏ, đúng như các phím vừa gõ để lại.
///
/// Ở ô văn bản, ⌫ lùi qua dấu cách về từ trước thì bộ gõ đọc lại từ ấy từ chính ô rồi gõ tiếp ("chào ", ⌫, 1 ra "cháo"). Terminal không cho đọc
/// gì, nên tới 1.15.7 từ trước đã bị quên ngay khi gõ dấu cách: phím dấu sau ⌫ ra "chào1". Sổ này nhớ các từ đã gõ xong và mọi ký tự xen giữa,
/// mất một ký tự ở mỗi ⌫; lùi tới sát một từ thì từ đó được lấy ra gõ tiếp như chưa hề có dấu cách sau nó.
///
/// Sổ còn nhớ các PHÍM đã gõ ra từng từ, thứ không đọc lại được ở đâu: gõ nhầm dấu cách giữa từ ("vie6 ") thì từ bị trả về phím thô, xoá dấu
/// cách rồi gõ nốt phải ra "việt" chứ không phải "vie6t5". Ở ô đọc được chữ, sổ chỉ là gợi ý: chỉ dùng khi chữ trong ô đúng là từ ấy.
///
/// ← / → dời con trỏ qua từng ký tự của sổ: chữ con trỏ đã lùi qua được nhớ riêng, và từ đứng trước chỗ mới của nó cũng gõ tiếp được ("lớn ", ←, 2 ra
/// "lờn").
///
/// Chỉ có chữ do chính bộ gõ thấy gõ ra. Có gì bộ gõ không biết tác dụng (⏎, ⇥, ↑, phím tắt, click, phím đi vòng, → ở cuối dòng) thì bỏ hết: từ ở
/// trước chỗ đó không bao giờ bị đụng tới.
struct TypedLine {
    struct Word: Equatable {
        let text: String
        /// Các phím đã gõ ra từ, và cài đặt lúc đó (nil: không còn biết các phím).
        let keys: String?
        let options: EngineOptions
    }

    /// Một ký tự terminal: DEL của shell xoá từng code point.
    private var line: [Unicode.Scalar] = []
    /// Các từ đã xong còn nguyên trên dòng: chỗ bắt đầu, chỗ kết thúc trong `line`.
    private var words: [(start: Int, end: Int, word: Word)] = []
    private static let limit = 400
    /// Bao nhiêu ký tự đầu dòng đã bị bỏ bớt cho gọn.
    private(set) var trimmed = 0
    /// Chữ con trỏ đã lùi qua, đang đứng SAU nó; ký tự sát con trỏ ở cuối mảng.
    private var after: [Unicode.Scalar] = []

    var isEmpty: Bool { line.isEmpty }
    var count: Int { line.count }
    /// Ký tự cuối của dòng.
    var last: Unicode.Scalar? { line.last }
    /// (Cho bài thử.)
    var text: String { String(String.UnicodeScalarView(line)) }
    /// Chữ đứng sau con trỏ, theo đúng thứ tự trên dòng.
    var ahead: String { String(String.UnicodeScalarView(after.reversed())) }

    /// Bỏ mọi thứ từ ký tự thứ `count` tới con trỏ.
    mutating func cut(to count: Int) {
        guard count < line.count else { return }
        line.removeLast(line.count - max(0, count))
        while let last = words.last, last.end > line.count { words.removeLast() }
    }

    mutating func clear() {
        line.removeAll(keepingCapacity: true)
        words.removeAll(keepingCapacity: true)
        after.removeAll(keepingCapacity: true)
        trimmed = 0
    }

    /// ← / →: con trỏ dời qua đúng một ký tự của sổ. false: ký tự ấy không phải của sổ này (hay không chắc nó chiếm một ô) — không còn biết gì.
    mutating func move(left: Bool) -> Bool {
        guard let next = left ? line.last : after.last, Self.isPlain(next) else {
            clear()
            return false
        }
        if left {
            line.removeLast()
            after.append(next)
            while let last = words.last, last.end > line.count { words.removeLast() }
        } else {
            after.removeLast()
            line.append(next)
        }
        return true
    }

    /// Một code point là một lần dời con trỏ: không phải dấu tổ hợp, ký tự nối, emoji.
    static func isPlain(_ u: Unicode.Scalar) -> Bool {
        guard u.value < 0x10000 else { return false }
        switch u.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark, .format, .control, .surrogate: return false
        default: return !u.properties.isEmojiPresentation
        }
    }

    /// Ký tự đi thẳng xuống dòng lúc không có từ nào đang gõ (dấu cách, dấu câu, chữ số).
    mutating func append(_ text: String) {
        line.append(contentsOf: text.unicodeScalars)
        trim()
    }

    /// Một từ vừa kết thúc.
    mutating func append(word text: String, keys: String?, options: EngineOptions) {
        guard !text.isEmpty else { return }
        let start = line.count
        line.append(contentsOf: text.unicodeScalars)
        words.append((start, line.count, Word(text: text, keys: keys, options: options)))
        trim()
    }

    /// ⌫ lúc không có từ nào đang gõ. false: ký tự vừa mất không phải của sổ này — không biết trước con trỏ còn gì.
    mutating func backspace() -> Bool {
        guard line.popLast() != nil else { return false }
        while let last = words.last, last.end > line.count {
            words.removeLast()
            // Từ đang hiện bằng đúng các phím của nó: mỗi ⌫ bỏ một phím, phần còn lại vẫn là các phím đã gõ.
            if last.end == line.count + 1, last.start < line.count, last.word.keys == last.word.text {
                let keys = String(last.word.text.dropLast())
                words.append((last.start, line.count, Word(text: keys, keys: keys, options: last.word.options)))
                break
            }
        }
        return true
    }

    /// Từ đứng sát trước con trỏ, và bỏ nó khỏi sổ (nơi gọi gõ tiếp nó). nil: ngay trước con trỏ không phải chữ của một từ.
    mutating func takeWord() -> Word? {
        if let last = words.last, last.end == line.count {
            words.removeLast()
            line.removeLast(last.end - last.start)
            return last.word
        }
        var start = line.count
        while start > 0, line[start - 1].properties.isAlphabetic { start -= 1 }
        guard start < line.count else { return nil }
        let text = String(String.UnicodeScalarView(line[start...]))
        line.removeLast(line.count - start)
        while let last = words.last, last.end > line.count { words.removeLast() }
        return Word(text: text, keys: nil, options: EngineOptions())
    }

    private mutating func trim() {
        guard line.count > Self.limit else { return }
        let drop = line.count - Self.limit / 2
        line.removeFirst(drop)
        trimmed += drop
        words = words.filter { $0.start >= drop }.map { ($0.start - drop, $0.end - drop, $0.word) }
    }
}
