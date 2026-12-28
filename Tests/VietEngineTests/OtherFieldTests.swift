import XCTest
@testable import VietEngine

/// Một trang Chromium có nhiều ô. Trang xử lý từng phím mất `cost` giây rồi mới báo; trình duyệt tự đoán chữ vừa gõ vào bộ đệm. Cú click bộ gõ chỉ biết sau `known` giây (macOS 27: tới nửa
/// giây; điều khiển từ xa: không bao giờ). Ô chat gửi bằng nút bấm thì tự xoá trắng mà trình duyệt không được báo: chỉ có con trỏ trên màn hình dời về đầu ô.
final class ManyFieldPage: TextClient {
    let session = Session()
    var options = EngineOptions()
    private(set) var texts: [[UInt16]]
    private(set) var sent: [String] = []
    private var focus = 0, now = 50.0, freeAt = 0.0, inKey = false, plain = "", clickKnownAt: Double?
    private let cost: Double
    private var work: [(at: Double, run: () -> Void)] = [], timers: [(at: Double, n: Int, run: () -> Void)] = [], count = 0
    private var cached: [UInt16] = [], caret = 0, reported = 0, place = (x: 100.0, y: 500.0)
    private var answeredAll = false
    /// Ô không cho biết con trỏ đang ở đâu trên màn hình (ô chat trong khung nhúng của VS Code).
    var hidesCaret = false
    /// Ô tự viết hoa mọi chữ gõ vào.
    var capitals = Set<Int>()
    /// Phím tới giữa một câu hỏi (`NestedKey`).
    let nest = NestedKey()

    init(_ method: InputMethod, fields: [String], cost: Double) {
        options.method = method
        texts = fields.map { Array($0.utf16) }
        self.cost = cost
        report()
    }
    var shown: [String] { texts.map { String(decoding: $0, as: UTF16.self) } }

    private func report() { (cached, caret, reported, place) = (texts[focus], texts[focus].count, texts[focus].count, (100 + 7 * Double(texts[focus].count), 500 + 40 * Double(focus))) }
    private func post(_ run: @escaping () -> Void) { work.append((now, run)) }
    /// Trang làm xong rồi mà báo cáo của nó còn trên đường ngần ấy giây (câu trả lời cho bộ gõ thì tới trước).
    var reportDelay = 0.0
    private func tell() {
        guard reportDelay > 0 else { report(); return }
        let field = focus, text = texts[focus]
        count += 1
        timers.append((now + reportDelay, count, { [unowned self] in
            guard focus == field else { return }
            (cached, caret, reported, place) = (text, text.count, text.count, (100 + 7 * Double(text.count), 500 + 40 * Double(field)))
        }))
    }
    /// Như `InputController.cleanStained`: ô thường mà đã nhận ký tự xoá của kiểu gõ terminal; dọn lại ngay trước khi xử lý phím kế tiếp.
    func clean(to text: String) {
        let stained = shown[focus]
        replaceText(location: 0, length: stained.utf16.count, with: text)
        session.webFieldCleaned(text, from: stained)
    }
    private func advance(to end: Double, timers runs: Bool = true) {
        while true {
            let w = work.first.map { max($0.at, freeAt) + cost } ?? .infinity
            let t = runs ? timers.min { ($0.at, $0.n) < ($1.at, $1.n) } : nil
            guard min(w, t?.at ?? .infinity) <= end else { break }
            if w <= t?.at ?? .infinity { now = max(now, w); freeAt = now; work.removeFirst().run() } else if let t { now = max(now, t.at); timers.removeAll { $0.n == t.n }; nest.timer(t.run) }
        }
        now = max(now, end)
    }
    func wait(_ seconds: Double) { advance(to: now + seconds) }

    func selectedRange() -> (location: Int, length: Int)? { nest.ask(nil, inKey: inKey) { (caret, 0) } }
    func text(location: Int, length: Int) -> String? { nest.ask(nil, inKey: inKey) { read(location, length) } }
    private func read(_ location: Int, _ length: Int) -> String? {
        let lo = max(0, location), hi = min(cached.count, location + length)
        return lo < hi ? String(decoding: cached[lo..<hi], as: UTF16.self) : length == 0 ? "" : nil
    }
    private func guess(_ t: String) { cached.insert(contentsOf: Array(t.utf16), at: min(reported, cached.count)); caret = reported + t.utf16.count }
    private func put(_ t: String) { texts[focus].append(contentsOf: t.utf16); shape() }
    /// Mọi chữ ô đang gõ từng hiện ra cho người dùng thấy.
    var seen: [String] = []
    private func shape() { defer { seen.append(String(decoding: texts[focus], as: UTF16.self)) }; if capitals.contains(focus) { texts[focus] = Array(String(decoding: texts[focus], as: UTF16.self).uppercased().utf16) }; tell() }
    func insertText(_ t: String) { guess(t); if inKey { plain += t } else { post { [unowned self] in put(t) } } }
    func replaceText(location: Int, length: Int, with t: String) {
        post { [unowned self] in
            guard location <= texts[focus].count else { return }            // Blink bỏ lần thay nằm ngoài chữ của ô
            texts[focus].replaceSubrange(location..<min(texts[focus].count, location + length), with: Array(t.utf16)); shape()
        }
    }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { XCTFail("không được soạn chữ") }
    func setMarkedText(_ t: String) { XCTFail("không được soạn chữ") }
    func currentTime() -> Double { now }
    func schedule(after d: Double, _ run: @escaping () -> Void) { count += 1; timers.append((now + d, count, run)) }
    func settle() -> Bool {
        while let w = work.first { advance(to: max(w.at, freeAt) + cost, timers: false) }
        now += 0.0005
        answeredAll = true
        return true
    }
    var webSettledAll: Bool { answeredAll }
    var webCaretPlace: (x: Double, y: Double)? { nest.ask(nil, inKey: inKey) { hidesCaret ? nil : place } }
    var webCaretHidden: Bool { hidesCaret }

    func press(_ c: Character, after seconds: Double) { wait(seconds); press(c) }
    func typeNesting(_ keys: String, step: Double) { nest.type(keys, wait: { wait(step) }) { press($0) } }
    private func press(_ c: Character) {
        let clicked = clickKnownAt.map { now >= $0 } ?? false
        if clicked { clickKnownAt = nil }
        (inKey, plain, answeredAll) = (true, "", false)
        let back = c == "⌫", enter = c == "\n"
        let handled = session.handle(back ? .backspace : .char(enter ? "\r" : c), self, options: options, forceMarked: false, gap: clicked ? .bypassed : .none, legacy: back ? "\u{7f}" : enter ? "\r" : String(c), web: true)
        inKey = false
        if !handled, !back, !enter { guess(String(c)) }
        // (Chữ chèn trong lượt một phím không ra chữ thì trình duyệt bỏ: phím ấy được giao cho trang như thường.)
        if (back || enter), !handled { plain = "" }
        let whole = plain + (handled || back ? "" : String(c))
        if !whole.isEmpty { post { [unowned self] in put(whole) } }
        if back, !handled { post { [unowned self] in if !texts[focus].isEmpty { texts[focus].removeLast() }; tell() } }
    }
    func type(_ keys: String, step: Double) { for k in keys { press(k, after: step) } }
    func click(_ field: Int, known: Double) { post { [unowned self] in focus = field; report() }; clickKnownAt = now + known }
    /// Nút gửi: trang lấy chữ đi rồi tự xoá trắng ô bằng script.
    func send(known: Double) {
        post { [unowned self] in sent.append(String(decoding: texts[focus], as: UTF16.self)); texts[focus] = []; place = (100, place.y) }
        clickKnownAt = now + known
    }
}

/// Bấm sang chỗ khác lúc từ đang gõ còn dở, rồi gõ ngay: mấy phím đầu từng bị tính vào từ cũ. "cu5", "D9úng" nằm nguyên phím; lần sửa từ cũ rơi vào ô mới thì mất chữ ("quả" ra "ủa", "123"
/// biến mất) hay thừa chữ ("ysdd").
final class OtherFieldTests: XCTestCase {
    private static let costs = [0.001, 0.008, 0.02], steps = [0.08, 0.13], known = [0.05, 0.3, 0.45, 1e9]

    func testFirstWordInTheNextField() {
        let rows: [(InputMethod, String, String, String, String)] = [
            (.vni, "xe", "xe", "cu5 ", "cụ "), (.vni, "d9", "đ", "ba5n o7i ", "bạn ơi "), (.vni, "cu5", "cụ", "D9u1ng ro62i ", "Đúng rồi "), (.vni, "xe", "xe", "123 ", "123 "),
            (.vni, "d9a38ng ca61p", "đẳng cấp", "Nguye64n Va8n A ", "Nguyễn Văn A "), (.telex, "ys", "ý", "dd ", "đ "), (.telex, "xe", "xe", "giaf ", "già "), (.telex, "uwcs", "ức", "quar taos ", "quả táo "),
            (.telex, "ddawngr", "đẳng", "nghieeng ", "nghiêng "), (.vni, "xin", "xin", "y1 ", "ý "),
        ]
        for (method, first, firstWant, second, secondWant) in rows {
            for old in ["", "abc xyz "] {
                for cost in Self.costs { for step in Self.steps { for known in Self.known { for after in [0.25, 0.45] {
                    let p = ManyFieldPage(method, fields: ["", old], cost: cost)
                    p.type(first, step: step); p.wait(0.5); p.click(1, known: known); p.wait(after)
                    p.type(second, step: step); p.wait(4)
                    XCTAssertEqual(p.shown, [firstWant, old + secondWant], "\(first) | \(second), trang \(cost) giây, phím \(step), biết sau \(known), gõ sau \(after)")
                } } } }
            }
        }
    }

    /// Dọn ký tự xoá lạc vào một ô thường ngay ở phím dấu của từ đang gõ: từ ấy được gõ tiếp ở chỗ mới, dù bộ đệm còn là chữ cũ. ("ức too" từng nằm lại: lần sửa tính theo chỗ cũ, rơi ra ngoài ô.)
    func testMarkKeyRightAfterTheCleaning() {
        for (m, before, word, rest, want) in [(InputMethod.telex, "uw\u{7f}\u{7f}ưcs\u{7f}\u{7f}\u{7f}ức ", "to", "oi ", "tôi "), (.telex, "uw\u{7f}\u{7f}ưcs\u{7f}\u{7f}\u{7f}ức ", "ban", "j ", "bạn "),
                                              (.vni, "u7\u{7f}\u{7f}ưc1\u{7f}\u{7f}\u{7f}ức ", "to", "6i ", "tôi "), (.vni, "u7\u{7f}\u{7f}ưc1\u{7f}\u{7f}\u{7f}ức ", "vie", "65t ", "việt ")] {
            for cost in [0.002, 0.008, 0.016] { for delay in [0.0, 0.004, 0.012, 0.03] { for step in [0.08, 0.12, 0.2] { for hidden in [false, true] {
                let p = ManyFieldPage(m, fields: [before], cost: cost)
                (p.reportDelay, p.hidesCaret) = (delay, hidden)
                p.type(word, step: step); p.wait(step)
                p.clean(to: "ức " + word)
                p.type(rest, step: step); p.wait(3)
                XCTAssertEqual(p.shown, ["ức " + want], "\(word)\(rest), mỗi phím \(cost) giây, báo sau \(delay), \(step) giây một phím, giấu con trỏ \(hidden)")
            } } } }
        }
    }

    /// Ô kế tiếp tự viết hoa: tên thì ra dấu, mã giảm giá thì con số vẫn là con số.
    func testFirstWordInTheNextCapitalField() {
        for (method, second, want) in [(InputMethod.vni, "le6 va8n d9u71c ", "LÊ VĂN ĐỨC "), (.vni, "giam20 ", "GIAM20 "), (.vni, "he2026 ", "HE2026 "), (.telex, "traanf thij ", "TRẦN THỊ ")] {
            for (first, firstWant) in [("xe", "xe"), ("toi", "toi")] {
                for cost in Self.costs { for step in Self.steps { for known in Self.known { for after in [0.25, 0.45] {
                    let p = ManyFieldPage(method, fields: ["", ""], cost: cost)
                    p.capitals = [1]
                    p.type(first, step: step); p.wait(0.5); p.click(1, known: known); p.wait(after)
                    p.type(second, step: step); p.wait(4)
                    XCTAssertEqual(p.shown, [firstWant, want], "\(first) | \(second), trang \(cost) giây, phím \(step), biết sau \(known), gõ sau \(after)")
                } } } }
            }
        }
    }

    /// Tin nhắn gửi bằng nút bấm, chưa có dấu cách ở cuối: ô chat tự xoá trắng, bộ đệm của trình duyệt thì vẫn là tin cũ.
    func testNextMessageAfterTheSendButton() {
        for (method, first, firstWant, second, secondWant) in [
            (InputMethod.vni, "nghie6ng", "nghiêng", "qua3 ta1o ", "quả táo "), (.vni, "d9a38ng ca61p", "đẳng cấp", "ba5n o7i ", "bạn ơi "), (.telex, "hocj sinh gioir", "học sinh giỏi", "soos 7 ", "số 7 "),
            (.telex, "banj owi", "bạn ơi", "Haf Nooji ", "Hà Nội "),
        ] {
            // (Ô không cho biết con trỏ, Telex, chữ đầu tin mới là phím dấu của từ cũ, "giỏi" rồi "số": chưa phân biệt được. Cho phím đi thẳng thì mọi lần dừng tay trước phím dấu ở đó đều nháy.)
            for hides in second.hasPrefix("s") ? [false] : [false, true] { for cost in Self.costs { for step in Self.steps { for known in Self.known { for after in [0.3, 0.8] {
                let p = ManyFieldPage(method, fields: [""], cost: cost)
                p.hidesCaret = hides
                p.type(first, step: step); p.wait(0.5); p.send(known: known); p.wait(after)
                p.type(second, step: step); p.wait(4)
                XCTAssertEqual(p.sent, [firstWant]); XCTAssertEqual(p.shown, [secondWant], "\(first) ✉ \(second), trang \(cost) giây, phím \(step), biết sau \(known), gõ sau \(after), thấy con trỏ \(!hides)")
            } } } } }
        }
    }

    /// Vẫn ở ô ấy, chỉ dừng tay giữa từ: không mất gì, và từ không phải tiếng Việt vẫn được trả về nguyên các phím.
    func testPauseInsideAWord() {
        for (method, before, after, want) in [
            (InputMethod.vni, "tie6", "1ng vie65t ", "tiếng việt "), (.vni, "xin cha", "2o ", "xin chào "), (.telex, "as", "k ", "ask "), (.telex, "tex", "t ", "text "), (.vni, "nghie6ng", "u ", "nghie6ngu "),
            (.telex, "ddawng", "r caaps ", "đẳng cấp "), (.vni, "d9a38ng", " ca61p ", "đẳng cấp "),
            // Từ vừa trả về nguyên các phím mà ⌫ ngay: không lặp lại chữ nào.
            (.vni, "tuye65t", "o6⌫⌫user ", "tuye65tuser "), (.vni, "tie61ng", "o6⌫⌫ ", "tiếng "), (.telex, "banj", "ku⌫⌫ owi ", "bạn ơi "),
            // Phím đang giữ chờ trang trả lời mà ⌫, ⏎ tới ngay: ⌫ chỉ huỷ nó; ⏎ thì từ ấy phải xong trước.
            (.telex, "banj", "k⌫ ", "bạn "), (.vni, "tie61ng", "o⌫ vie65t ", "tiếng việt "), (.telex, "as", "k\nas ", "ask\ná "), (.vni, "nghie6ng", "u\na1 ", "nghie6ngu\ná "), (.telex, "banj", "k⌫⌫n ", "bann "),
        ] {
            for cost in Self.costs + [0.06] { for step in Self.steps { for pause in [0.31, 0.6, 0.95, 1.4] {
                let p = ManyFieldPage(method, fields: ["abc "], cost: cost)
                p.type(before, step: step); p.wait(pause); p.type(after, step: step); p.wait(4)
                XCTAssertEqual(p.shown, ["abc " + want], "\(before)…\(after), trang \(cost) giây, phím \(step), dừng \(pause)")
            } } }
        }
    }

    /// … và không chữ thô nào nháy ra trên trang rồi mới được sửa: mọi trạng thái hiện ra đều là một bước của chính từ ấy.
    func testPauseInsideAWordNeverFlashes() {
        for (method, before, after) in [
            (InputMethod.vni, "tie6", "1ng "), (.vni, "xin cha", "2o "), (.vni, "d9a38n", "g "), (.vni, "nguye", "64n "), (.vni, "tuye6", "5t "), (.telex, "tiee", "sng "), (.telex, "xin cha", "of "), (.telex, "dda", "wngr "),
            (.telex, "as", "k "), (.telex, "tex", "t "), (.telex, "uwr", "l "), (.vni, "nghie6ng", "u "), (.vni, "mu3", "a4b "),
            // Xoá vài chữ, nghĩ một chút, gõ lại; dừng ngay sau dấu câu. (Zalo, người dùng báo 28/12/2026.)
            (.vni, "nghia⌫⌫⌫", "hia4 "), (.vni, "chao ban⌫⌫⌫", "ba5n "), (.vni, "cu5⌫⌫", "cu5 "), (.telex, "vieet⌫", "etj "), (.telex, "chaof⌫⌫", "aof "), (.vni, "xin chao", ", ba5n "), (.vni, "d", "9i "), (.telex, "a", "s "),
        ] {
            // `hides`: ô không cho bộ gõ biết con trỏ đứng ở đâu trên màn hình (Zalo, khung chat trong VS Code).
            for hides in [false, true] { for cost in [0.001, 0.008] { for step in Self.steps { for pause in [0.31, 0.6, 0.95, 1.4] {
                let p = ManyFieldPage(method, fields: ["abc "], cost: cost)
                p.hidesCaret = hides
                p.type(before, step: step); p.wait(pause); p.seen = []
                p.type(after, step: step); p.wait(4)
                // Đường đi đúng: chính các phím ấy ở một ô trả lời tức thì.
                let ideal = InstantField(method, "abc ")
                var steps: Set<String> = []
                for c in before + after { ideal.press(c); steps.insert(ideal.text) }
                let raw = p.seen.filter { !steps.contains($0) }
                XCTAssertEqual(raw, [], "\(before)…\(after), trang \(cost) giây, phím \(step), dừng \(pause), giấu con trỏ \(hides)")
                XCTAssertEqual(p.shown, [ideal.text], "\(before)…\(after), trang \(cost) giây, phím \(step), dừng \(pause), giấu con trỏ \(hides)")
            } } } }
        }
    }

    /// Ô mất focus (đổi ứng dụng, đóng khung) lúc phím còn đang giữ: phím ấy phải vào ô trước.
    func testLeavingWhileAKeyIsHeld() {
        for cost in Self.costs + [0.06] {
            let p = ManyFieldPage(.telex, fields: ["abc "], cost: cost)
            p.type("as", step: 0.09); p.wait(0.6); p.press("k", after: 0.001)
            p.session.commit(p); p.wait(3)
            XCTAssertEqual(p.shown, ["abc ask"], "trang \(cost) giây")
        }
    }

    /// Phím tới đúng lúc bộ gõ đang hỏi trang giữa hai phím, ở mọi câu hỏi: chuỗi đang dựng lại dở mà phím ấy chen vào thì không được mất hay lặp chữ nào.
    func testKeyInsideEveryQuestionInTheNextField() {
        var runs = 0
        for (method, first, firstWant, second, secondWant) in [
            (InputMethod.vni, "xe", "xe", "cu5 ba5n ", "cụ bạn "), (.telex, "ys", "ý", "dd ddi ", "đ đi "), (.vni, "d9", "đ", "123 d9i ", "123 đi "), (.vni, "nghie6ng", "nghiêng", "qua3 a1 ", "quả á "),
        ] {
            for send in [false, true] { for step in [0.05, 0.09, 0.14] { for known in [0.45, 1e9] {
                func run(_ nest: Int, _ late: Bool, _ loses: Bool) -> ManyFieldPage {
                    let p = ManyFieldPage(method, fields: ["", "abc xyz "], cost: 0.008)
                    p.type(first, step: 0.09); p.wait(0.5)
                    if send { p.send(known: known) } else { p.click(1, known: known) }
                    p.wait(0.3)
                    (p.nest.at, p.nest.late, p.nest.loses) = (nest, late, loses)
                    p.typeNesting(second, step: step); p.wait(4)
                    return p
                }
                let want = send ? [secondWant, "abc xyz "] : [firstWant, "abc xyz " + secondWant], plain = run(0, false, false)
                XCTAssertEqual(plain.shown, want, "\(first) → \(second), nút gửi \(send), phím \(step), biết sau \(known)")
                for nest in stride(from: 1, through: plain.nest.questions, by: 1) { for (late, loses) in [(false, true), (true, true), (false, false), (true, false)] {
                    runs += 1
                    XCTAssertEqual(run(nest, late, loses).shown, want, "\(first) → \(second), nút gửi \(send), phím \(step), biết sau \(known), câu hỏi \(nest)/\(plain.nest.questions), muộn \(late), mất \(loses)")
                } }
            } } }
        }
        print("phím lồng ở ô kế tiếp: \(runs) lượt")
        XCTAssertGreaterThan(runs, 1000)
    }
}

/// Ô lý tưởng: phím nào cũng vào ngay, hỏi gì cũng đúng.
final class InstantField: TextClient {
    private var units: [UInt16], caret: Int, now = 10.0
    private let session = Session()
    private var options = EngineOptions()
    init(_ method: InputMethod, _ text: String) { units = Array(text.utf16); caret = units.count; options.method = method }
    var text: String { String(decoding: units, as: UTF16.self) }
    func selectedRange() -> (location: Int, length: Int)? { (caret, 0) }
    func text(location: Int, length: Int) -> String? { location >= 0 && location + length <= units.count ? String(decoding: units[location..<(location + length)], as: UTF16.self) : nil }
    func insertText(_ text: String) { units.insert(contentsOf: Array(text.utf16), at: caret); caret += text.utf16.count }
    func replaceText(location: Int, length: Int, with text: String) { units.replaceSubrange(location..<(location + length), with: Array(text.utf16)); caret = location + text.utf16.count }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { replaceText(location: location, length: length, with: text) }
    func setMarkedText(_ text: String) {}
    func currentTime() -> Double { now }
    func pause(_ seconds: Double) {}
    func schedule(after delay: Double, _ work: @escaping () -> Void) {}
    func press(_ c: Character) {
        now += 0.2
        let back = c == "⌫"
        guard !session.handle(back ? .backspace : .char(c), self, options: options, forceMarked: false, legacy: back ? "\u{7f}" : String(c)) else { return }
        if !back { insertText(String(c)) } else if caret > 0 { units.remove(at: caret - 1); caret -= 1 }
    }
}
