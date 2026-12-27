/// Bộ xử lý gõ cho một từ (âm tiết) đang gõ.
///
/// Engine không biết gì về ứng dụng: nó chỉ giữ trạng thái của từ hiện tại và trả về
/// `Action` cho biết văn bản trước con trỏ cần thay đổi thế nào.
public final class Engine {
    public var options: EngineOptions
    /// Caps Lock đang bật: phím `[ ]` của Telex không tự mang chữ hoa như phím chữ, nên phải báo riêng ("NG][IF" → "NGƯỜI", trước
    /// 1.15.7: "NGườI"). `{ }` (có ⇧) luôn ra chữ hoa, như ⇧ + phím chữ lúc Caps Lock bật trên macOS.
    public var capsLock = false
    /// Ô tự viết hoa: chữ dính số ở đó hầu như luôn là một mã ("giam20", "he2026" ở ô mã giảm giá), nên con số được nhận ra sớm hơn — xem `codeRun`.
    public var codes = false
    /// Những phím làm đổi chữ ngay ở ĐẦU từ (Telex: w → ư, [ ] { } → ơ ư Ơ Ư). Mọi phím khác ở đầu từ đều đi nguyên văn, ở cả hai
    /// kiểu gõ.
    public static let wordStartEdits: Set<Character> = ["w", "W", "[", "]", "{", "}"]
    /// Văn bản của từ hiện tại mà engine tin là đang nằm ngay trước con trỏ.
    public private(set) var displayed = ""

    private(set) var chars: [VChar] = []
    private(set) var tone: Tone = .none
    private var raw = ""            // các phím đã gõ, dùng để khôi phục (chỉ ASCII)
    private var rawValid = true     // false khi raw không còn khớp với chữ (xoá lùi chữ không do phím cuối gõ thêm)
    private var literalOnly = false // sau khi huỷ dấu / từ không hợp lệ: gõ nguyên phím
    private var restoredAt = 0      // số phím trong raw tới phím đã làm từ bị khôi phục về phím gõ (0: không có)
    private var toneUndoAt = 0      // số phím trong raw tới phím thanh gõ lặp để huỷ dấu (0: không có)
    private var hatUndo = false     // đã huỷ dấu mũ bằng phím gõ lặp (aaa, eee, ooo)
    private var toneLost = false    // thanh đã gõ bị bỏ vì chữ mang nó trở về phím (ww → w, [[ → [)
    private var rewinding = false   // ⌫ đang lùi lại từng phím đã gõ (xem `rewind`), tới khi gõ phím khác
    private var markSetAt = 0       // số phím trong raw tới phím vừa đặt mũ/móc (0: chưa có)
    private var lateUndo = false    // mũ/móc bị huỷ bởi phím lặp KHÔNG liền sau phím đã đặt nó ("keeper", "downward")
    private var strokeAt = 0        // số phím trong raw tới phím vừa gạch chữ d cuối của từ viết tắt (xem `strokeLast`)
    private var strokeUndone = false // đã trả chữ đ của từ viết tắt về d bằng phím lặp: thôi không gạch nữa
    private var toneSetAt = 0       // số phím trong raw tới phím vừa đặt thanh (0: chưa có)
    private var trial = false       // engine gõ thử trong `escapeNeeded`: phím thanh lặp không liền nhau vẫn chỉ là huỷ dấu
    private var hornedU = false     // từ nạp lại đang hiện "ươ" sau h / th / kh ("thương" đã xoá "ng"): chữ u vẫn có móc (xem `plainU`)
    private var showsKeys = false   // trên màn hình là đúng các phím đã gõ, chưa phải chữ có dấu của chúng (xem `resume(keys:)`)
    private var retouched = false   // đã ⌫ trong từ này: đang sửa nó, không phải gõ một từ tiếng Anh
    private var finished = false    // từ đã gõ xong, giờ quay lại (xem `resume(keys:)`): nó đã là tiếng Việt, không trả về phím gõ nữa

    public init(options: EngineOptions = EngineOptions()) {
        self.options = options
        chars.reserveCapacity(16)
    }

    public var isEmpty: Bool { chars.isEmpty }

    /// Mang đúng trạng thái của `other`: cùng từ, cùng các phím đã gõ, cùng cài đặt.
    func become(_ other: Engine) {
        options = other.options
        capsLock = other.capsLock
        codes = other.codes
        displayed = other.displayed
        chars = other.chars
        tone = other.tone
        raw = other.raw
        rawValid = other.rawValid
        literalOnly = other.literalOnly
        restoredAt = other.restoredAt
        toneUndoAt = other.toneUndoAt
        hatUndo = other.hatUndo
        toneLost = other.toneLost
        rewinding = other.rewinding
        markSetAt = other.markSetAt
        lateUndo = other.lateUndo
        strokeAt = other.strokeAt
        strokeUndone = other.strokeUndone
        toneSetAt = other.toneSetAt
        trial = other.trial
        hornedU = other.hornedU
        showsKeys = other.showsKeys
        retouched = other.retouched
        finished = other.finished
    }

    /// Từ hiện tại là một âm tiết tiếng Việt, hay phần đầu của một âm tiết.
    public var isSyllable: Bool { !chars.isEmpty && !literalOnly && isValid(strict: false) }

    /// Từ hiện tại chỉ còn sai vì thanh cũ không đi được với phụ âm cuối vừa gõ ("bàc" — "bàn" ⌫ rồi c): phím thanh kế tiếp sửa nó.
    public var awaitsTone: Bool { !chars.isEmpty && !literalOnly && toneBlocksCoda() }

    /// Từ hiện tại không còn bị biến đổi nữa (vừa huỷ dấu, hoặc không phải tiếng Việt và đã khôi phục):
    /// chữ cái gõ tiếp chỉ được nối thêm nguyên văn, kết thúc từ cũng không khôi phục gì.
    public var isFinal: Bool {
        literalOnly && tone == .none && !escapeRestore(decided: false) && !(hatUndo && ooTone(pending: true))
            && !strokePending() && !strokeInWord()
            && !(raw.utf8.count <= 3 && options.method == .telex && options.autoRestore && ["ww", "www"].contains(raw.lowercased()))
    }

    /// Telex: chữ đ thường nằm giữa các phụ âm ("stđ"): nguyên âm gõ sau nó cho biết đó không phải từ viết tắt ("stddef").
    private func strokeInWord() -> Bool {
        options.method != .vni && options.autoRestore && rawValid && strokeAt > 0
            && chars.contains(where: { $0.mark == .stroke && !$0.upper })
    }

    /// Từ viết tắt toàn phụ âm vừa gõ chữ d ở cuối (phím gạch kế tiếp còn biến nó thành đ: "HD" + 9), hoặc vừa gạch (phím lặp
    /// kế tiếp còn trả lại) — xem `strokeLast`.
    private func strokePending() -> Bool {
        guard chars.count >= 2, let last = chars.last, last.base == Ch.d, !chars.contains(where: { $0.isVowel }) else {
            return false
        }
        let n = raw.utf8.count
        return last.mark == .stroke ? strokeAt == n : !strokeUndone && last.rawEnd == n
    }

    public func reset() {
        chars.removeAll(keepingCapacity: true)
        tone = .none
        raw = ""
        rawValid = true
        literalOnly = false
        restoredAt = 0
        toneUndoAt = 0
        hatUndo = false
        toneLost = false
        rewinding = false
        markSetAt = 0
        toneSetAt = 0
        hornedU = false
        lateUndo = false
        strokeAt = 0
        strokeUndone = false
        showsKeys = false
        retouched = false
        finished = false
        displayed = ""
    }

    /// Các phím đã gõ ra từ hiện tại; nil: không còn biết (từ đọc lại từ màn hình, hay đã xoá vào giữa chữ có dấu).
    public var typedKeys: String? { rawValid && !raw.isEmpty ? raw : nil }

    /// Gõ tiếp một từ đã kết thúc như chưa hề có ký tự ngăn cách sau nó: `keys` là các phím đã gõ ra nó, `shown` chữ của nó đang có trên màn
    /// hình. Trên màn hình là đúng các PHÍM (từ gõ dở bị trả về phím thô vì chưa phải tiếng Việt: "vie6 ", "d9uo7 "; từ tiếng Anh) thì chữ vẫn
    /// để nguyên như vậy khi xoá hay thêm chữ, cho tới khi các phím thành một âm tiết tiếng Việt trọn vẹn: "vie6 ", ⌫, "t5" ra "việt", còn
    /// "user ", ⌫, "s" ra "users" mà không nháy gì. false: không dựng lại được từ đó.
    @discardableResult
    public func resume(keys: String, shown: String) -> Bool {
        reset()
        guard !keys.isEmpty, keys.utf8.count <= 40 else { return false }
        for c in keys where step(c) == nil {
            reset()
            return false
        }
        if shown == keys, displayed != keys || literalOnly {
            displayed = keys
            showsKeys = true
            return true
        }
        // (Quay lại một từ đã gõ xong là để sửa nó.)
        if displayed == shown {
            (retouched, finished) = (true, true)
            return true
        }
        // Lần sửa lúc hết từ ("thửo" → "thuở").
        let e = Engine(options: options)
        e.capsLock = capsLock
        for c in keys { _ = e.step(c) }
        guard e.finishWord().text == shown else {
            reset()
            return false
        }
        displayed = shown
        (retouched, finished) = (true, true)
        return true
    }

    /// Xử lý một ký tự. Trả về nil nếu ký tự không thuộc về từ (dấu cách, dấu câu...) —
    /// khi đó nơi gọi cần `finishWord()` rồi cho phím đi qua.
    public func process(_ ch: Character) -> Action? {
        guard showsKeys else { return step(ch) }
        let old = displayed
        guard step(ch) != nil else {
            displayed = old
            return nil
        }
        // (Từ đi nguyên văn mà chữ vừa đổi: chữ d của từ viết tắt được gạch — "HD ", ⌫, 9 ra "HĐ".)
        if literalOnly ? displayed != raw : isValid(strict: true) {
            showsKeys = false
            return displayed == old + String(ch) ? .passThrough : .replace(old: old, new: displayed)
        }
        displayed = raw
        return .passThrough
    }

    private func step(_ ch: Character) -> Action? {
        guard let a = ch.asciiValue, a > 32, a < 127 else { return nil }
        let lowered = a | 0x20
        let isLetter = lowered >= 97 && lowered <= 122
        let isDigit = a >= 48 && a <= 57
        let isBracket = a == 91 || a == 93 || a == 123 || a == 125   // [ ] { }
        switch options.method {
        case .vni: guard isLetter || (isDigit && !chars.isEmpty) else { return nil }
        case .telex: guard isLetter || isBracket else { return nil }
        case .simpleTelex: guard isLetter else { return nil }
        }

        let old = displayed
        let key = isLetter ? lowered : a
        let upper = isLetter && a < 97
        rewinding = false
        raw.append(ch)

        if literalOnly {
            if strokeLast(key, upper) { return finish(old, ch) }
            guard isLetter else { raw.removeLast(); return nil }
            // "ooo" → "oo" rồi ng/c (goòng, moóc, soóc): phím thanh vẫn đặt dấu. Chỉ với ng/c: "zoooms", "booots"
            // là cách gõ tiếng Anh.
            if hatUndo, let t = telexTone(key), ooTone(pending: false) {
                switch setTone(t, key, upper) {
                case .applied, .undone: return finish(old, ch)
                case .none: break
                }
            }
            appendTyped(key, upper)
            // Telex: "stđ" + e — chữ đ thường giữa các phụ âm mà theo sau là nguyên âm thì không phải từ viết tắt ("stddef").
            if Ch.isVowel(key), strokeInWord() {
                restoreRaw()
                strokeAt = 0
                strokeUndone = true
            }
            return finish(old, ch)
        }

        if codes, !isLetter, codeRun() {
            restoreRaw()
            restoredAt = raw.utf8.count
            literalOnly = true
            return finish(old, ch)
        }
        switch transform(key, upper: upper) {
        case .applied:
            break
        case .undone:
            literalOnly = true
        case .none:
            guard isLetter else {
                // VNI: số không áp dụng được đến ngay sau một số vừa được nhận làm dấu ("i1" rồi "8", "e1" rồi "9", "a10" rồi
                // "9") — người dùng đang gõ một con số dính liền chữ (i18n, e19): trả cả từ về phím gõ, số này đi theo.
                if numberRun() {
                    restoreRaw()
                    restoredAt = raw.utf8.count
                    literalOnly = true
                    return finish(old, ch)
                }
                raw.removeLast()
                return nil
            }
            appendTyped(key, upper)
            normalizeHorn()
            // Từ đang sửa ("hỏi" ⌫ rồi c, "bàn" ⌫ rồi c): thanh cũ không đi được với phụ âm cuối mới, phím thanh kế tiếp sửa nó ("học", "bác").
            if !rawValid || retouched, toneBlocksCoda() { return finish(old, ch) }
            if !isValid(strict: false) {
                // Từ viết tắt bắt đầu bằng đ (đc, đt, đk, ĐH, ĐHQG): giữ chữ đ, không trả về "d9c" / "ddc".
                if options.autoRestore && rawValid && !finished && !strokeAbbreviation() {
                    restoreRaw()
                    restoredAt = raw.utf8.count
                }
                literalOnly = true
            }
        }
        return finish(old, ch)
    }

    /// Từ chỉ sai vì thanh huyền / hỏi / ngã đứng trước c, ch, p, t.
    private func toneBlocksCoda() -> Bool {
        guard tone == .grave || tone == .hook || tone == .tilde, !isValid(strict: false) else { return false }
        let t = tone
        tone = .none
        defer { tone = t }
        return isValid(strict: false)
    }

    /// Từ chưa có nguyên âm mà chữ đầu là đ: viết tắt (đc, đt, ĐH…), không phải từ tiếng Anh gõ dở.
    private func strokeAbbreviation() -> Bool {
        guard let f = chars.first, f.base == Ch.d, f.mark == .stroke else { return false }
        return !chars.contains(where: { $0.isVowel })
    }

    /// Từ viết tắt toàn phụ âm (HĐ, QĐ, NĐ-CP, HĐND, SĐT, BĐS): phím gạch (VNI 9, Telex d) ngay sau chữ d vừa gõ ở cuối từ thì
    /// gạch chữ đó. Gõ lặp ngay sau thì trả lại ("HD99" → "HD9", "HDDD" → "HDD"), rồi thôi không gạch nữa trong từ này.
    /// Chỉ gọi khi từ đang đi nguyên văn (`literalOnly`): chữ d đứng đầu từ đã có `setStroke`.
    private func strokeLast(_ key: UInt8, _ upper: Bool) -> Bool {
        guard key == (options.method == .vni ? UInt8(ascii: "9") : Ch.d), chars.count >= 2,
              let last = chars.last, last.base == Ch.d, !chars.contains(where: { $0.isVowel }) else { return false }
        let n = raw.utf8.count
        if last.mark == .stroke {
            guard strokeAt == n - 1 else { return false }
            chars[chars.count - 1].mark = .none
            chars.append(VChar(base: key, upper: upper))
            strokeUndone = true
            return true
        }
        guard !strokeUndone, last.rawEnd == n - 1 else { return false }
        chars[chars.count - 1].mark = .stroke
        strokeAt = n
        restoredAt = 0          // ⌫ sau đó xoá chữ đ như thường, không lùi lại từng phím
        return true
    }

    /// VNI: phím vừa gõ (đã nằm cuối `raw`) là số không áp dụng được, ngay trước nó là một dãy số đã được nhận làm dấu, và
    /// ngoài dãy số ở cuối ấy từ không còn số nào khác ("vie6t5" + 9 thì không: số 6 ở giữa cho thấy đang gõ tiếng Việt).
    private func numberRun() -> Bool {
        guard options.method == .vni, options.autoRestore, rawValid else { return false }
        let p = parse()
        guard p.vowelEnd > p.initEnd else { return false }
        let u = Array(raw.utf8)
        func digit(_ b: UInt8) -> Bool { b >= 48 && b <= 57 }
        guard u.count >= 3, digit(u[u.count - 2]) else { return false }
        var i = u.count - 1
        while i > 0, digit(u[i - 1]) { i -= 1 }
        return i > 0 && !u[..<i].contains(where: digit)
    }

    /// VNI, ở ô mà chữ dính số thường là mã (`codes`): phím vừa gõ là số, đến ngay sau một số vừa được nhận làm dấu, mà hai số ấy không phải một dấu mũ / móc và một thanh ("e64" của "NGUYỄN", "a26").
    /// Ở ô thường đó là bỏ dấu, đổi dấu, gõ lặp để huỷ dấu ("giam20" ra "giam", "he22" ra "he2"); ở đây thì đó là một con số.
    private func codeRun() -> Bool {
        guard options.method == .vni, options.autoRestore, rawValid, !finished else { return false }
        let run = Array(raw.utf8.reversed().prefix { (48...57).contains($0) })          // (phím vừa gõ đứng đầu)
        guard run.count >= 2, run.count < raw.utf8.count else { return false }
        func isTone(_ digit: UInt8) -> Bool { (49...53).contains(digit) }
        // (Từ mở đầu bằng d: số 9 của nó là chữ đ, đi cùng nhiều nhất một dấu mũ / móc và một thanh — họ Đặng, Đỗ, Điêu gõ mọi dấu ở cuối: "dang985", "do964".)
        let rest = run.filter { $0 != 57 }
        if raw.utf8.first.map({ $0 | 0x20 }) == UInt8(ascii: "d"), run.count - rest.count == 1, !rest.contains(48),
           rest.count < 2 || (rest.count == 2 && isTone(rest[0]) != isTone(rest[1])) { return false }
        return run.count > 2 || run[0] == 48 || isTone(run[0]) == isTone(run[1])
    }

    /// Xoá lùi một ký tự của từ hiện tại.
    public func backspace() -> Action {
        guard !chars.isEmpty else { return .passThrough }
        if showsKeys {
            let keys = String(raw.dropLast())
            if keys.isEmpty { reset() } else { resume(keys: keys, shown: keys) }
            return .passThrough
        }
        let old = displayed
        let n = raw.utf8.count
        if rewinding || (options.autoRestore && rawValid && literalOnly && restoredAt == n && n >= 2) {
            return rewind(old)
        }
        let p = parse()
        let lastIndex = chars.count - 1
        let last = chars[lastIndex]
        let toneOnLast = tone != .none && toneIndex(p) == lastIndex
        if toneOnLast { tone = .none }
        // "uơ" (thuở, huơ, khuơ) hiện chữ u không móc: xoá ơ thì còn đúng chữ u đang thấy, không thành ư.
        let u = plainU(p)
        if u >= 0, u + 1 == lastIndex { chars[u].mark = .none }
        chars.removeLast()
        if rawValid, !toneOnLast, last.mark == .none, last.rawEnd == raw.utf8.count {
            raw.removeLast()    // xoá đúng chữ phím cuối gõ thêm: raw vẫn khớp, kết thúc từ vẫn khôi phục được
        } else {
            rawValid = false
        }
        if chars.isEmpty { reset(); return .passThrough }
        let q = parse()
        if q.vowelEnd == q.initEnd { tone = .none }
        literalOnly = !isValid(strict: false)
        if !literalOnly {
            toneUndoAt = 0
            hatUndo = false
            toneLost = false
            lateUndo = false
            strokeUndone = false
        }
        strokeAt = 0
        if restoredAt > raw.utf8.count { restoredAt = 0 }
        retouched = true
        displayed = render()
        return displayed == String(old.dropLast()) ? .passThrough : .replace(old: old, new: displayed)
    }

    /// Kết thúc từ (gặp dấu cách, dấu câu, Enter...). Nếu từ không phải tiếng Việt hợp lệ
    /// và bật tự khôi phục, trả về `.replace` để đưa về đúng các phím đã gõ.
    /// `text` là văn bản cuối cùng của từ.
    public func finishWord() -> (text: String, action: Action) {
        defer { reset() }
        let text = displayed
        if showsKeys {
            // Xoá bớt phím gõ nhầm rồi hết từ ("cha2ox ", ⌫⌫, dấu cách): các phím còn lại ra gì thì từ là vậy, như gõ từ đầu.
            guard !literalOnly, isValid(strict: true) else { return (text, .passThrough) }
            _ = hornOpenUo()
            let fixed = render()
            return fixed == text ? (text, .passThrough) : (fixed, .replace(old: text, new: fixed))
        }
        if !literalOnly, hornOpenUo() {
            let fixed = render()
            return (fixed, .replace(old: text, new: fixed))
        }
        if options.autoRestore, rawValid, options.method == .telex, raw.lowercased() == "www" {
            return (raw, .replace(old: text, new: raw))     // địa chỉ web: không ai gõ ba chữ w để lấy "ww"
        }
        // Không còn nguyên âm nào thì là chữ viết tắt, giữ như đang hiện — trừ khi ư do phím w tạo ra đã bị một phím w sau đó (không
        // liền kề) huỷ mất cùng thanh của nó: "rwxrwxrwx", "WSW" là chuỗi phím, không phải thoát dấu.
        let lost = (toneLost || lateUndo) && !chars.contains(where: { $0.isVowel })
        guard options.autoRestore, rawValid, !finished, !literalOnly || escapeRestore(decided: true), !chars.isEmpty,
              lost || !isValid(strict: true), raw != text else { return (text, .passThrough) }
        return (raw, .replace(old: text, new: raw))
    }

    /// Từ mà hết NGAY lúc này thì được trả về các phím đã gõ, và gần như chắc là sẽ vậy: gõ thêm gì cũng không ra tiếng Việt ("way" đang hiện "ưay"), hay các phím ấy là một từ tiếng Anh
    /// thường gặp ("user" đang hiện "ủe", còn có thể thành "uể"). Cho nơi không sửa được gì ở chính phím kết thúc từ (⏎ trong terminal của trang, ở Gecko): trả về luôn, không đợi hết từ.
    public var endsRaw: Bool {
        guard options.autoRestore, rawValid, !finished, raw != displayed else { return false }
        let now = Engine()
        now.become(self)
        guard case let .replace(_, new) = now.finishWord().action, new == raw else { return false }
        return !couldBecomeWord || Self.english.contains(raw.lowercased())
    }

    /// Thêm chữ, thêm dấu (các dấu đã đặt thì giữ) còn ra được một âm tiết không.
    private var couldBecomeWord: Bool {
        guard !literalOnly, isValid(strict: false) else { return false }
        let p = parse()
        guard p.vowelEnd > p.initEnd else { return true }
        let fin = consonants(p.vowelEnd..<chars.count)
        if foreignRime(p, ini: consonants(0..<p.initEnd), fin: fin) { return false }
        let have = Array(vowelString(p.initEnd..<p.vowelEnd, marked: true)), base = Array(vowelString(p.initEnd..<p.vowelEnd, marked: false))
        return VTable.clusters.contains { cluster, rule in
            let full = Array(cluster), bare = Array(VTable.stripMarks(cluster))
            guard fin.isEmpty ? full.count >= have.count : full.count == have.count && rule != .open else { return false }
            return have.indices.allSatisfy { bare[$0] == base[$0] && (have[$0] == base[$0] || have[$0] == full[$0]) }
        }
    }

    /// Các từ mà `couldBecomeWord` không loại được (u, i, y có thanh rồi tới e, o: "uể", "hiể", "yế"…). Không có những từ trùng với cách gõ thanh trước mũ của tiếng Việt ("ties" + "e").
    private static let english: Set<String> = [
        "use", "user", "users", "uses", "yes", "sure", "pure", "purse", "cure", "cures", "curse", "cursor", "cursors", "nurse", "nurses", "lure", "luxe", "muse", "ruse", "guest", "guests", "guru",
        "gurus", "surfer", "buyer", "buyers", "nexus", "zeus", "susan", "peru", "dude", "dues", "chief", "thief", "life", "hire", "hires", "tire", "tires", "rise", "rises", "riser", "siren",
        "mixer", "miser", "vixen", "pyre", "pyrex", "dire", "sire",
    ]

    /// Nạp lại một từ đang có sẵn trên màn hình (vd. sau khi trạng thái bị lệch) để gõ tiếp.
    /// Trả về false nếu không nhận dạng được từ đó.
    @discardableResult
    public func seed(_ word: String) -> Bool {
        reset()
        guard !word.isEmpty, word.count <= 12 else { return false }
        var toneAt = -1
        for c in word {
            if let a = c.asciiValue, (a | 0x20) >= 97, (a | 0x20) <= 122 {
                chars.append(VChar(base: a | 0x20, upper: a < 97))
            } else if options.charset != .tcvn3, let v = VTable.decompose[c] {
                // Character so theo tương đương chính tắc: chữ tổ hợp ("ê" + U+0301) cũng tra ra "ế".
                if v.tone != .none {
                    guard tone == .none else { reset(); return false }
                    tone = v.tone
                    toneAt = chars.count
                }
                chars.append(v.char)
            } else {
                reset()
                return false
            }
        }
        // "thươ", "hươ", "khươ": phần đầu của "thương", "hương", "khương" vừa bị xoá chữ cuối — từ đứng một mình thì hiện "thuơ".
        if toneAt < 0, plainU(parse()) >= 0 {
            hornedU = true
            if render() != word { hornedU = false }
        }
        if render() != word {
            // Dấu thanh đặt theo kiểu kia (hoà / hòa, thuý / thúy) hay đặt lệch trong cùng vần (qúa, tóan): vẫn là từ đó —
            // `displayed` giữ đúng chữ đang có trên màn hình, phím kế tiếp thay nó bằng chữ đặt dấu theo kiểu đang chọn.
            // Thanh nằm sau vần (từ nhiều âm tiết) thì không nhận.
            let p = parse()
            guard toneAt >= 0, toneAt < p.vowelEnd, chars[toneAt].isVowel else { reset(); return false }
        }
        displayed = word
        raw = word
        rawValid = false
        literalOnly = !isValid(strict: false)
        return true
    }

    // MARK: - Biến đổi

    private enum TResult { case applied, undone, none }
    private enum HornMode { case telexW, horn, breve }

    private func finish(_ old: String, _ ch: Character) -> Action {
        displayed = render()
        if displayed.unicodeScalars.count == old.unicodeScalars.count + 1,
           displayed.hasPrefix(old), displayed.last == ch {
            return .passThrough
        }
        return .replace(old: old, new: displayed)
    }

    /// Thêm nguyên chữ cái của phím vừa gõ (phím cuối của raw).
    private func appendTyped(_ key: UInt8, _ upper: Bool) {
        var c = VChar(base: key, upper: upper)
        c.rawEnd = raw.utf8.count
        chars.append(c)
    }

    /// ⌫ ngay sau phím đã làm từ bị khôi phục về phím gõ — thường là gõ nhầm ("tiêng" + d → "tieengd"): bỏ đúng phím
    /// đó, gõ lại các phím trước nó, nên chữ đang gõ trở lại ("tiêng") để gõ tiếp như chưa gõ nhầm. Các ⌫ liền sau
    /// tiếp tục bỏ từng phím: raw luôn đúng các phím còn lại, nên từ tiếng Anh xoá vài chữ rồi gõ lại vẫn được khôi
    /// phục khi hết từ ("neesd" ⌫⌫ d → "need"), không mất chữ như khi xoá từng chữ trên "nế".
    private func rewind(_ old: String) -> Action {
        let keys = raw.dropLast()
        reset()
        for c in keys { _ = process(c) }
        if chars.isEmpty { reset() } else { (rewinding, retouched) = (true, true) }
        return displayed == String(old.dropLast()) ? .passThrough : .replace(old: old, new: displayed)
    }

    private func transform(_ key: UInt8, upper: Bool) -> TResult {
        switch options.method {
        case .telex, .simpleTelex:
            switch key {
            case UInt8(ascii: "s"): return setTone(.acute, key, upper)
            case UInt8(ascii: "f"): return setTone(.grave, key, upper)
            case UInt8(ascii: "r"): return setTone(.hook, key, upper)
            case UInt8(ascii: "x"): return setTone(.tilde, key, upper)
            case UInt8(ascii: "j"): return setTone(.dot, key, upper)
            case UInt8(ascii: "z"): return removeTone()
            case Ch.a, Ch.e, Ch.o: return setHat(key, match: key, upper)
            case Ch.w: return setHorn(key, .telexW, standalone: options.method == .telex, upper)
            case Ch.d: return setStroke(key, upper)
            case UInt8(ascii: "["): return appendHorned(Ch.o, upper: capsLock, key: key)
            case UInt8(ascii: "]"): return appendHorned(Ch.u, upper: capsLock, key: key)
            case UInt8(ascii: "{"): return appendHorned(Ch.o, upper: true, key: key)
            case UInt8(ascii: "}"): return appendHorned(Ch.u, upper: true, key: key)
            default: return .none
            }
        case .vni:
            switch key {
            case UInt8(ascii: "1"): return setTone(.acute, key, upper)
            case UInt8(ascii: "2"): return setTone(.grave, key, upper)
            case UInt8(ascii: "3"): return setTone(.hook, key, upper)
            case UInt8(ascii: "4"): return setTone(.tilde, key, upper)
            case UInt8(ascii: "5"): return setTone(.dot, key, upper)
            case UInt8(ascii: "0"): return removeTone()
            case UInt8(ascii: "6"): return setHat(key, match: nil, upper)
            case UInt8(ascii: "7"): return setHorn(key, .horn, standalone: false, upper)
            case UInt8(ascii: "8"): return setHorn(key, .breve, standalone: false, upper)
            case UInt8(ascii: "9"): return setStroke(key, upper)
            default: return .none
            }
        }
    }

    /// Telex: phím thanh s f r x j.
    private func telexTone(_ key: UInt8) -> Tone? {
        guard options.method != .vni else { return nil }
        switch key {
        case UInt8(ascii: "s"): return .acute
        case UInt8(ascii: "f"): return .grave
        case UInt8(ascii: "r"): return .hook
        case UInt8(ascii: "x"): return .tilde
        case UInt8(ascii: "j"): return .dot
        default: return nil
        }
    }

    /// Thử thay đổi; nếu từ trở nên không hợp lệ thì hoàn tác.
    private func attempt(_ change: () -> Void) -> TResult {
        let savedChars = chars, savedTone = tone
        let blocked = (!rawValid || retouched) && toneBlocksCoda()     // từ đang sửa, thanh cũ còn chờ phím thanh kế tiếp: mũ / móc vẫn đặt được
        change()
        if isValid(strict: false) || (blocked && tone == savedTone && toneBlocksCoda()),
           options.method == .vni || marksFit() { return .applied }
        chars = savedChars
        tone = savedTone
        return .none
    }

    /// Telex: mũ/móc của các nguyên âm phải nằm trong một vần có thật: "ngoe" + o không đặt mũ lên o đầu thành "ngôe"
    /// (base "oe" vẫn là phần đầu của "oeo" nhưng không vần nào có "ôe"), để o được gõ thêm: ngoèo, khoèo. VNI không
    /// cần (số không bao giờ là chữ của từ, ngoeo2 vẫn ra ngoèo), và số bị từ chối sẽ làm hết từ.
    private func marksFit() -> Bool {
        let p = parse()
        return p.vowelEnd == p.initEnd
            || VTable.markedPrefixes.contains(vowelString(p.initEnd..<p.vowelEnd, marked: true))
    }

    private func setTone(_ t: Tone, _ key: UInt8, _ upper: Bool) -> TResult {
        let p = parse()
        guard p.vowelEnd > p.initEnd else { return .none }
        if tone == t {
            tone = .none
            chars.append(VChar(base: key, upper: upper))
            toneUndoAt = raw.utf8.count
            // Lặp mà không liền sau phím đã đặt thanh (u-S-e-S, l-i-S-t-S): chữ của một từ tiếng Anh, như `noteMarkUndo`.
            if !trial, toneSetAt != raw.utf8.count - 1 { lateUndo = true }
            return .undone
        }
        let r = attempt { tone = t }
        if r == .applied { toneSetAt = raw.utf8.count }
        return r
    }

    private func removeTone() -> TResult {
        guard tone != .none else { return .none }
        tone = .none
        return .applied
    }

    private func setHat(_ key: UInt8, match: UInt8?, _ upper: Bool) -> TResult {
        let p = parse()
        var idx = -1
        var i = p.vowelEnd - 1
        while i >= p.initEnd {
            let b = chars[i].base
            let hit = match.map { b == $0 } ?? (b == Ch.a || b == Ch.e || b == Ch.o)
            if hit { idx = i; break }
            i -= 1
        }
        guard idx >= 0 else { return .none }
        if chars[idx].mark == .hat {
            chars[idx].mark = .none
            chars.append(VChar(base: key, upper: upper))
            hatUndo = true
            noteMarkUndo()
            return .undone
        }
        return noteMarkSet(attempt {
            chars[idx].mark = .hat
            // "ươ" + o -> "uô"
            if chars[idx].base == Ch.o, idx > p.initEnd, chars[idx - 1].base == Ch.u {
                chars[idx - 1].mark = .none
            }
            lastMarkWins(p, [idx])
        })
    }

    /// Bấm nhầm phím dấu rồi bấm luôn phím đúng (VNI: 6, 7, 8 nằm cạnh nhau — "nhieu76" + 2 → "nhiều"; Telex "chuaaw" → "chưa"):
    /// ngoài "ươ", không vần nào có hai nguyên âm cùng mang mũ / móc, nên phím sau thay phím trước. Chữ do phím đứng riêng tạo
    /// ra (w, [ ]) thì không đụng: "sweet" không thành "suêt".
    private func lastMarkWins(_ p: Syllable, _ kept: [Int]) {
        guard !marksFit(), !chars[p.initEnd..<p.vowelEnd].contains(where: { $0.fromKey != 0 }) else { return }
        for i in p.initEnd..<p.vowelEnd where !kept.contains(i) { chars[i].mark = .none }
    }

    private func noteMarkSet(_ r: TResult) -> TResult {
        if r == .applied { markSetAt = raw.utf8.count }
        return r
    }

    /// Phím lặp huỷ mũ/móc mà không liền sau phím đã đặt nó (k-e-e-p-E-r, d-o-w-n-W-ard): không ai thoát dấu kiểu đó — đó là
    /// chữ của một từ tiếng Anh. Hết từ mà không phải tiếng Việt thì trả về phím gõ (xem `escapeRestore`).
    private func noteMarkUndo() {
        if markSetAt != raw.utf8.count - 1 { lateUndo = true }
    }

    private func setHorn(_ key: UInt8, _ mode: HornMode, standalone: Bool, _ upper: Bool) -> TResult {
        let p = parse()
        let s = p.initEnd, e = p.vowelEnd
        var targets: [Int] = []
        if mode != .breve {
            var i = s
            while i + 1 < e {
                if chars[i].base == Ch.u && chars[i + 1].base == Ch.o { targets = [i, i + 1]; break }
                i += 1
            }
            if targets.isEmpty, let i = (s..<e).first(where: { chars[$0].base == Ch.u }) { targets = [i] }
        }
        if targets.isEmpty, mode != .horn, let i = (s..<e).last(where: { chars[$0].base == Ch.a }) { targets = [i] }
        if targets.isEmpty, mode != .breve, let i = (s..<e).first(where: { chars[$0].base == Ch.o }) { targets = [i] }

        if targets.isEmpty {
            guard standalone else { return .none }
            return noteMarkSet(attempt { chars.append(VChar(base: Ch.u, mark: .horn, upper: upper, fromKey: Ch.w)) })
        }

        func want(_ i: Int) -> Mark { chars[i].base == Ch.a ? .breve : .horn }
        if targets.allSatisfy({ chars[$0].mark == want($0) }) {
            // "nguwoiwf", "ngu7oi72": một phím móc cho mỗi chữ, phím thứ hai gõ sau khi bộ gõ đã tự thêm móc — gõ nhầm một chữ giữa chừng rồi ⌫ cũng vậy
            // ("truwot", ⌫, "wsc"). Tới 1.15.7 phím ấy bị coi là để bỏ móc, và cả từ ra thô.
            if targets.contains(where: { chars[$0].givenHorn }) {
                for t in targets { chars[t].givenHorn = false }
                return noteMarkSet(.applied)
            }
            let host = tone == .none ? nil : toneIndex(p)
            if targets.count == 1 && chars[targets[0]].fromKey == Ch.w {
                // "ww" -> "w"
                chars[targets[0]] = VChar(base: key, upper: chars[targets[0]].upper)
                noteMarkUndo()
            } else {
                for t in targets {
                    // Chữ do phím đứng riêng tạo ra (w, [, ]): trả lại đúng phím ấy, không để lại u/o không ai gõ.
                    let from = chars[t].fromKey
                    if from != 0 {
                        chars[t] = VChar(base: from, upper: from == Ch.w && chars[t].upper)
                    } else {
                        chars[t].mark = .none
                    }
                }
                chars.append(VChar(base: key, upper: upper))
                noteMarkUndo()
            }
            dropStaleTone(host)
            return .undone
        }
        return noteMarkSet(attempt {
            for t in targets { chars[t].mark = want(t) }
            lastMarkWins(p, targets)
        })
    }

    /// Telex `[` `]` `{` `}` → ơ ư Ơ Ư. Gõ lặp ngay sau đó thì trả về dấu ngoặc ([[ → [).
    private func appendHorned(_ base: UInt8, upper: Bool, key: UInt8) -> TResult {
        if let last = chars.last, last.fromKey == key {
            let host = tone == .none ? nil : toneIndex(parse())
            chars[chars.count - 1] = VChar(base: key)
            dropStaleTone(host)
            return .undone
        }
        return attempt { chars.append(VChar(base: base, mark: .horn, upper: upper, fromKey: key)) }
    }

    /// Sau khi trả nguyên âm về phím đã tạo ra nó (ww → w, [[ → [): thanh đặt trên chữ đó (hoặc không còn nguyên âm
    /// nào để mang thanh) thì bỏ, không để nó hiện lại trên nguyên âm gõ sau ("tws" + w + a ra "twá"). Phím thanh ấy
    /// coi như còn dấu sau lần huỷ: kết thúc từ khôi phục phím gõ ("waxwing" không thành "waing").
    private func dropStaleTone(_ host: Int?) {
        guard tone != .none else { return }
        let p = parse()
        if p.vowelEnd == p.initEnd || (host.map { $0 < chars.count && !chars[$0].isVowel } ?? false) {
            tone = .none
            toneLost = true
        }
    }

    private func setStroke(_ key: UInt8, _ upper: Bool) -> TResult {
        guard let f = chars.first, f.base == Ch.d else { return .none }
        if f.mark == .stroke {
            chars[0].mark = .none
            chars.append(VChar(base: key, upper: upper))
            return .undone
        }
        return attempt { chars[0].mark = .stroke }
    }

    /// "ưo" / "uơ" có chữ theo sau -> "ươ" (người, trường...).
    private func normalizeHorn() {
        let p = parse()
        var i = p.initEnd
        while i + 1 < p.vowelEnd {
            if chars[i].base == Ch.u && chars[i + 1].base == Ch.o && i + 2 < chars.count {
                let h1 = chars[i].mark == .horn, h2 = chars[i + 1].mark == .horn
                if h1 != h2 && chars[i + 1].mark != .hat {
                    chars[i].mark = .horn
                    chars[i + 1].mark = .horn
                    chars[h1 ? i + 1 : i].givenHorn = true
                }
                return
            }
            i += 1
        }
    }

    /// Cuối từ: "ư" + "o" không có phụ âm cuối sau h/th/kh (gõ thuwor, huwo, VNI thu7o3) → o cũng có móc: thuở,
    /// huơ, khuơ. Không làm lúc gõ o: phím w ngay sau sẽ huỷ móc ("huwowi" → hươi).
    private func hornOpenUo() -> Bool {
        let p = parse()
        guard p.vowelEnd == chars.count, p.vowelEnd - p.initEnd == 2,
              chars[p.initEnd].base == Ch.u, chars[p.initEnd].mark == .horn,
              chars[p.initEnd + 1].base == Ch.o, chars[p.initEnd + 1].mark == .none else { return false }
        let ini = consonants(0..<p.initEnd)
        guard ini == "h" || ini == "th" || ini == "kh" else { return false }
        chars[p.initEnd + 1].mark = .horn
        return true
    }

    /// Vần "oo" chưa có dấu mũ (gõ "ooo") với phụ âm cuối ng/c, hoặc (`pending`) còn có thể thành như vậy.
    private func ooTone(pending: Bool) -> Bool {
        guard options.method != .vni else { return false }
        let p = parse()
        guard p.wellFormed, p.vowelEnd - p.initEnd == 2,
              chars[p.initEnd].base == Ch.o, chars[p.initEnd].mark == .none,
              chars[p.initEnd + 1].base == Ch.o, chars[p.initEnd + 1].mark == .none else { return false }
        let fin = consonants(p.vowelEnd..<chars.count)
        return fin == "ng" || fin == "c" || (pending && (fin.isEmpty || fin == "n"))
    }

    /// Telex: từ đã huỷ dấu bằng phím gõ lặp mà kết thúc từ vẫn khôi phục phím gõ (nếu không phải tiếng Việt):
    /// - còn mũ/móc/thanh từ trước lần huỷ ("worry" → "ưor", "cheese" → "chée"), hay thanh đã bị bỏ theo chữ mang nó
    ///   (`toneLost`): không phải chữ ai muốn gõ;
    /// - phím thanh gõ lặp rồi tới một chữ khác ("password", "possible", "message"): chữ cái đôi của tiếng Anh — trừ
    ///   khi đó là cách thoát cố ý (xem `escapeNeeded`). Gõ lặp ba ("bosss", "posssible") hay ở cuối từ ("ass") vẫn là
    ///   cố ý bỏ dấu.
    /// VNI thì không: gõ lặp số (a11 → a1) luôn là cố ý. `decided` = false: hỏi xem còn có thể khôi phục không
    /// (phím ngay sau lần huỷ chưa gõ thì chưa biết).
    private func escapeRestore(decided: Bool) -> Bool {
        guard options.autoRestore, rawValid, options.method != .vni else { return false }
        if tone != .none || toneLost || lateUndo || chars.contains(where: { $0.isVowel && $0.mark != .none }) { return true }
        guard toneUndoAt > 0 else { return false }
        let u = raw.utf8
        guard toneUndoAt < u.count else { return !decided }
        let next = u.index(u.startIndex, offsetBy: toneUndoAt)
        guard u[next] | 0x20 != u[u.index(before: next)] | 0x20 else { return false }
        return !decided || !escapeNeeded()
    }

    /// Phím thanh gõ lặp giữa từ là cách thoát cố ý khi gõ thẳng (bỏ phím lặp) không ra đúng các chữ ấy: thành tiếng
    /// Việt ("tesst": gõ "test" ra "tét"; "therre", "mosst", "zerro") hay mất chữ ("tessts": "tests" ra "tets").
    /// Khôi phục những từ đó thì chúng không còn cách nào gõ được ở chế độ V. Gõ thẳng ra đúng ("posible") thì chữ
    /// đôi là thật ("possible"). Chỉ chạy lúc hết từ, khi có phím lặp.
    private func escapeNeeded() -> Bool {
        var keys = Array(raw.utf8)
        keys.remove(at: toneUndoAt - 1)
        let single = String(decoding: keys, as: UTF8.self)
        let e = Engine(options: options)
        e.trial = true
        e.capsLock = capsLock
        for c in single { _ = e.process(c) }
        return e.finishWord().text != single
    }

    private func restoreRaw() {
        chars.removeAll(keepingCapacity: true)
        var n = 0
        for c in raw {
            let a = c.asciiValue ?? 63
            let lowered = a | 0x20
            let isLetter = lowered >= 97 && lowered <= 122
            n += 1
            var v = VChar(base: isLetter ? lowered : a, upper: isLetter && a < 97)
            v.rawEnd = n
            chars.append(v)
        }
        tone = .none
    }

    // MARK: - Phân tích âm tiết

    struct Syllable {
        var initEnd: Int     // [0, initEnd): phụ âm đầu
        var vowelEnd: Int    // [initEnd, vowelEnd): nguyên âm; phần còn lại: phụ âm cuối
        var wellFormed: Bool // không có nguyên âm nằm sau phụ âm cuối
    }

    func parse() -> Syllable {
        let n = chars.count
        var i = 0
        while i < n && !chars[i].isVowel { i += 1 }
        var initEnd = i
        if initEnd == 1 && i < n {
            let c0 = chars[0].base
            if c0 == Ch.q && chars[1].base == Ch.u {
                initEnd = 2
            } else if c0 == Ch.g && chars[1].base == Ch.i && n > 2 && chars[2].isVowel {
                initEnd = 2
            }
        }
        var j = initEnd
        while j < n && chars[j].isVowel { j += 1 }
        var k = j
        while k < n && !chars[k].isVowel { k += 1 }
        return Syllable(initEnd: initEnd, vowelEnd: j, wellFormed: k == n)
    }

    private func consonants(_ r: Range<Int>) -> String {
        var s = String.UnicodeScalarView()
        for c in chars[r] {
            s.append(c.base == Ch.d && c.mark == .stroke ? "đ" : Unicode.Scalar(c.base))
        }
        return String(s)
    }

    private func vowelString(_ r: Range<Int>, marked: Bool) -> String {
        var s = String.UnicodeScalarView()
        for c in chars[r] {
            if marked, let row = VTable.row(c.base, c.mark) {
                s.append(VTable.lower[row][0])
            } else {
                s.append(Unicode.Scalar(c.base))
            }
        }
        return String(s)
    }

    /// strict = false: có thể là phần đầu của một âm tiết hợp lệ (đang gõ dở).
    /// strict = true: là một âm tiết tiếng Việt hoàn chỉnh.
    func isValid(strict: Bool) -> Bool {
        let p = parse()
        guard p.wellFormed else { return false }
        let n = chars.count
        if p.vowelEnd == p.initEnd {
            // Không có nguyên âm ("đ", "VN"...): không bao giờ khôi phục.
            if strict { return true }
            let ini = consonants(0..<n)
            return p.vowelEnd == n && (VTable.initialPrefixes.contains(ini) || isInformalInitial(ini) || ini == "kr")
        }
        let ini = consonants(0..<p.initEnd)
        let fin = consonants(p.vowelEnd..<n)
        // Địa danh Tây Nguyên, chỉ đúng các chữ này để không nuốt từ tiếng Anh ("hawk", "awkward", "Kris"):
        // Đắk, Lắk, Pắk (k cuối sau "ă" đứng riêng) và Krông ("kr" chỉ đi với o/ô rồi n, ng).
        if fin == "k" {
            guard ini == "đ" || ini == "l" || ini == "p", p.vowelEnd - p.initEnd == 1,
                  chars[p.initEnd].base == Ch.a, chars[p.initEnd].mark == .breve else { return false }
            return tone == .none || tone == .acute || tone == .dot
        }
        if ini == "kr" {
            guard p.vowelEnd - p.initEnd == 1, chars[p.initEnd].base == Ch.o else { return false }
            let ok = strict ? chars[p.initEnd].mark == .hat && fin == "ng"
                            : chars[p.initEnd].mark != .horn && (fin.isEmpty || fin == "n" || fin == "ng")
            guard ok else { return false }
        } else {
            guard VTable.initials.contains(ini) || isInformalInitial(ini) else { return false }
        }
        guard fin.isEmpty || VTable.finals.contains(fin) else { return false }

        let first = chars[p.initEnd].base
        if ini == "k", first == Ch.a || first == Ch.o {
            // Tên riêng viết k trước a / o, chỉ đúng các chữ này để không nuốt từ tiếng Anh ("karma", "kanji", "korea"):
            // (Bắc) Kạn, Kông (Chro), (Pa) Kô, Kơ (nia, Ho, Tu).
            guard p.vowelEnd - p.initEnd == 1 else { return false }
            let mark = chars[p.initEnd].mark
            if first == Ch.a {
                guard mark == .none, tone == .none || tone == .dot, fin.isEmpty || fin == "n" else { return false }
                return !strict || (fin == "n" && tone == .dot)
            }
            guard tone == .none else { return false }
            switch mark {
            case .horn: return fin.isEmpty
            case .hat: return fin.isEmpty || fin == "ng" || (!strict && fin == "n")
            default: return !strict && (fin.isEmpty || fin == "n" || fin == "ng")
            }
        }
        switch ini {
        case "k", "gh", "ngh": guard first == Ch.e || first == Ch.i || first == Ch.y else { return false }
        case "c": guard first != Ch.e && first != Ch.i && first != Ch.y else { return false }
        case "g", "ng": guard first != Ch.e && (ini == "g" || first != Ch.i) else { return false }
        default: break
        }

        if fin == "ch" || fin == "nh" {
            let last = chars[p.vowelEnd - 1]
            switch last.base {
            case Ch.i, Ch.y: break
            case Ch.a: guard !strict || last.mark == .none else { return false }
            case Ch.e: guard !strict || last.mark == .hat else { return false }
            default: return false
            }
        }
        if fin == "c" || fin == "ch" || fin == "p" || fin == "t" {
            guard tone == .none || tone == .acute || tone == .dot else { return false }
        }

        if strict {
            guard !foreignRime(p, ini: ini, fin: fin) else { return false }
            guard let rule = VTable.clusters[vowelString(p.initEnd..<p.vowelEnd, marked: true)] else { return false }
            return fin.isEmpty ? rule != .closed : rule != .open
        }
        let base = vowelString(p.initEnd..<p.vowelEnd, marked: false)
        return fin.isEmpty ? VTable.basePrefixes.contains(base) : VTable.baseCanClose.contains(base)
    }

    /// Vần không có trong tiếng Việt mà bảng vần (nguyên âm và phụ âm cuối xét riêng) để lọt: hết từ thì trả lại phím đã gõ.
    private func foreignRime(_ p: Syllable, ini: String, fin: String) -> Bool {
        let first = chars[p.initEnd], last = chars[p.vowelEnd - 1], count = p.vowelEnd - p.initEnd
        // "qư": Qwen, qwerty.
        if ini == "qu", chars[1].mark == .horn { return true }
        // -ing, -ic (tiếng Việt: inh, ich): things, disc, king1. "y" một mình thì không có phụ âm cuối nào (gyms), trừ quýt, quỳnh.
        let lone = last.base == Ch.y && count == 1 && ini != "qu"
        if last.base == Ch.i || lone, fin == "ng" || fin == "c" { return true }
        if lone, !fin.isEmpty { return true }
        if last.base == Ch.u, last.mark == .horn, fin == "p" { return true }
        // "oo" chỉ đi với ng, c (xoong, moóc): room1.
        if count == 2, first.base == Ch.o, last.base == Ch.o, last.mark == .none, !fin.isEmpty, fin != "ng", fin != "c" { return true }
        // Telex: w đứng ở đầu từ là ư, nhưng "Wi-Fi", "wow", "wp" không phải âm tiết nào (gõ rõ chữ u — "uwi", "uow" — thì giữ).
        if ini.isEmpty, first.fromKey == Ch.w {
            let rime = vowelString(p.initEnd..<p.vowelEnd, marked: true)
            if rime == "ưi" || (rime == "ươ" && fin.isEmpty) || (rime == "ư" && fin == "p") { return true }
        }
        return false
    }

    private func isInformalInitial(_ ini: String) -> Bool {
        VTable.informalInitials.contains(ini)
    }

    // MARK: - Hiển thị

    private func toneIndex(_ p: Syllable) -> Int? {
        let s = p.initEnd, e = p.vowelEnd, n = e - s
        if n == 0 { return nil }
        if n == 1 { return s }
        for i in s..<e where chars[i].base == Ch.o && chars[i].mark == .horn { return i }   // ươ, ơi
        for i in s..<e where chars[i].mark != .none { return i }                             // ê, â, ư...
        if e < chars.count { return e - 1 }                                                  // có phụ âm cuối
        if n >= 3 { return s + 1 }                                                           // oai, uyu
        if options.modernToneStyle {
            let b0 = chars[s].base, b1 = chars[s + 1].base
            if (b0 == Ch.o && (b1 == Ch.a || b1 == Ch.e)) || (b0 == Ch.u && b1 == Ch.y) { return s + 1 }
        }
        return s
    }

    /// thuở, huơ, khuơ: "ươ" không có phụ âm cuối sau h/th/kh hiện là "uơ" — vị trí chữ u, hoặc -1.
    private func plainU(_ p: Syllable) -> Int {
        guard !hornedU, p.vowelEnd == chars.count, p.vowelEnd - p.initEnd == 2,
              chars[p.initEnd].base == Ch.u, chars[p.initEnd].mark == .horn,
              chars[p.initEnd + 1].base == Ch.o, chars[p.initEnd + 1].mark == .horn else { return -1 }
        let ini = consonants(0..<p.initEnd)
        return ini == "h" || ini == "th" || ini == "kh" ? p.initEnd : -1
    }

    func render() -> String {
        var out = String.UnicodeScalarView()
        let p = parse()
        let toneIdx = tone == .none ? -1 : (toneIndex(p) ?? -1)
        let plainU = plainU(p)

        let charset = options.charset
        for i in chars.indices {
            let c = chars[i]
            if var row = VTable.row(c.base, c.mark) {
                if i == plainU { row = VTable.plainU }
                VTable.emitVowel(row: row, tone: i == toneIdx ? tone : .none, upper: c.upper,
                                 charset: charset, into: &out)
            } else if c.base == Ch.d && c.mark == .stroke {
                VTable.emitD(upper: c.upper, charset: charset, into: &out)
            } else {
                out.append(Unicode.Scalar(c.upper ? c.base - 32 : c.base))
            }
        }
        return String(out)
    }
}
