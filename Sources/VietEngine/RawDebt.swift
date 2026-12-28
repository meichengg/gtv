/// Ô web: các từ đã phải nằm nguyên văn trên trang ("d9a38ng") vì lúc gõ chúng trang chưa trả lời, và mọi chữ gõ tiếp ngay sau. Chuỗi đang gõ tự sửa phần
/// nó còn nợ khi có bằng chứng; chuỗi mà đứt giữa chừng (trang tự xoá trắng ô, báo cáo tới chậm cả giây) thì sổ này vẫn còn: tay đã nghỉ, trang đã báo đủ,
/// mà ngay trước con trỏ đúng là từng ấy chữ nguyên văn thì cả đoạn được sửa một lần. Chỉ sống qua các phím ra chữ và ⌫ gõ liền nhau.
struct RawDebt {
    /// Chữ trang phải đang có, và chữ ấy đáng ra phải là (các từ đã xong).
    private(set) var page = "", wanted = ""
    /// Từ mà đường gõ chính đã thôi theo dõi ở một phím ⌫: phần của nó đang nằm trên trang, và từ định gõ — gõ tiếp ở đây như lúc trang nhanh ("hoafn" ⌫ là "hòa"). Chữ gõ sau ⌫ đường gõ
    /// chính coi là từ mới, tự nó sửa hay để nguyên trên trang; tới hết từ thì hai phần được ghi sổ làm một.
    private(set) var open: (page: String, word: Engine)?
    /// Phím đang xử lý đã được từ đang dở nhận rồi (`add`).
    private var took = false
    private static let limit = 96

    var isOwed: Bool { page != wanted || open.map { $0.page != $0.word.displayed } ?? false }
    /// Chữ trang phải đang có, và chữ đáng ra phải có, khi phần từ mà đường gõ chính đang theo dõi là `word` trên trang.
    func full(_ word: String, wanted right: String) -> (page: String, wanted: String) {
        open.map { (page + $0.page + word, wanted + $0.word.displayed) } ?? (page + word, wanted + right)
    }

    /// Trang vừa nhận thêm `page`, đáng ra là `wanted`. false: đã quá dài, bỏ.
    mutating func add(page more: String, wanted right: String) -> Bool {
        if let o = open, more.count == 1, let ch = more.first, Self.inWord(ch) {
            // Phím dấu ngay sau ⌫ ("cha2o ", ⌫, 1): đường gõ chính không có từ nào để sửa, từ đang dở thì có.
            guard o.word.process(ch) != nil else { return false }
            open!.page += more
            took = true
            return true
        }
        if let o = open, let end = more.last {
            // Hết từ đang dở: `more` là phần đường gõ chính vừa kết thúc, kèm ký tự ngăn cách.
            let finished = o.word.finishWord()
            var text = finished.text
            if case let .replace(_, new) = finished.action { text = new }
            page += o.page + more
            wanted += text + String(end)
            open = nil
        } else {
            page += more
            wanted += right
        }
        return page.utf16.count <= Self.limit
    }

    /// Phần cuối `raw` trên trang vừa được sửa thành `right`.
    mutating func paid(_ raw: String, _ right: String) {
        guard page.hasSuffix(raw) else { return }
        page = page.dropLast(raw.count) + right
    }

    /// Phím chữ `ch` của từ đang dở. false: từ định gõ không nhận nó, bỏ sổ.
    mutating func typed(_ ch: Character) -> Bool {
        defer { took = false }
        return took || open == nil || open!.word.process(ch) != nil
    }

    /// ⌫. `current`: phần từ đường gõ chính đang theo dõi, đúng như trên trang TRƯỚC phím này; `keys`: các phím đã gõ ra phần ấy (nil: không biết). Gọi trước khi đường gõ chính xử lý phím;
    /// sau đó gọi `handBack`. Trả về false: không ghi tiếp được, bỏ sổ.
    mutating func backspace(current: String, keys: String?, options: EngineOptions) -> Bool {
        if open == nil {
            if current.isEmpty {
                // Lùi vào chữ đã ghi sổ: ký tự ngăn cách, hay chữ của từ trước nó. Đứng sát sau một từ thì gõ tiếp từ ấy.
                guard let gone = page.popLast(), let g = wanted.popLast(), Self.inWord(gone) == Self.inWord(g) else { return false }
                return reopen(options)
            }
            let word = Engine(options: options)
            guard let keys, keys.allSatisfy({ word.process($0) != nil }) else { return false }
            open = (current, word)
        } else {
            open!.page += current
        }
        guard let o = open, let gone = o.page.last, gone.unicodeScalars.count == 1 else { return false }
        _ = o.word.backspace()
        let left = String(o.page.dropLast())
        guard o.word.isEmpty == left.isEmpty else { return false }      // chữ định gõ đã hết mà trên trang còn phím thô: phải xoá mà không chèn gì, không làm được
        open = left.isEmpty ? nil : (left, o.word)
        return true
    }

    /// Đường gõ chính đã xử lý xong phím ⌫ ấy. `now`: phần từ nó còn theo dõi, đúng như trên trang (rỗng: nó thôi rồi); `before`: phần nó theo dõi trước phím.
    mutating func handBack(now: String, before: String) -> Bool {
        guard !now.isEmpty, let o = open else { return now.isEmpty }
        if o.page == now {
            open!.page = ""                                  // nó nhận lại cả từ
        } else if !before.isEmpty, o.page.count >= before.count - 1 {
            open!.page = String(o.page.dropLast(before.count - 1))      // nó vẫn giữ đúng phần của nó (có thể vừa sửa phần ấy trên trang)
        } else {
            return false
        }
        return true
    }

    /// Đường gõ chính nhận lại `word`, chữ đang nằm ngay trước con trỏ.
    mutating func adopted(_ word: String) -> Bool {
        guard let o = open, o.page.hasSuffix(word) else { return false }
        open!.page = String(o.page.dropLast(word.count))
        return true
    }

    /// The main path let go of the word it had taken over (`adopted`): what was typed after it is a new word to it, but not to the word that is still open here.
    mutating func released(_ word: String) { if open != nil { open!.page += word } }

    private mutating func reopen(_ options: EngineOptions) -> Bool {
        let onPage = String(page.reversed().prefix(while: Self.inWord).reversed()), right = String(wanted.reversed().prefix(while: Self.inWord).reversed())
        guard !onPage.isEmpty, !right.isEmpty else { return true }
        let word = Engine(options: options)
        guard onPage.allSatisfy(\.isASCII) && word.resume(keys: onPage, shown: right) || word.seed(right) else { return false }
        page.removeLast(onPage.count)
        wanted.removeLast(right.count)
        open = (onPage, word)
        return true
    }

    private static func inWord(_ c: Character) -> Bool { c.isLetter || c.isNumber }
}
