import XCTest
@testable import VietEngine

/// Google Docs / Slides trên macOS, theo mã nhập liệu của chính trang (đọc 26/12/2026): chữ gõ thẳng được nhận ở keypress rồi ô ẩn trở lại như cũ; chữ bộ gõ chèn kèm vùng (0, 1) thay
/// một cụm chữ đứng ngay trước con trỏ của tài liệu; ký tự điều khiển và vùng dùng riêng bị lọc. ⌫, ⏎, mũi tên: trang tự làm khi thấy keydown.
private final class DocsSim: TextClient {
    var doc: [Character] = []
    var caret = 0
    /// Gecko: keydown tới trang ngay trước lần sửa đầu tiên của bộ gõ, và một lần nữa nếu bộ gõ trả phím lại (đo ở Zen). Chromium, WebKit: lần sửa tới trước.
    let gecko: Bool
    var now = 10.0
    var garbage = 0
    let session = Session()
    var options = EngineOptions(method: .vni)
    /// Ô không nhận lần sửa nào.
    var ordinary = false
    /// Tài liệu vừa tải (Firefox, Safari): ô ẩn trống trơn, con trỏ ở đầu, tới lần đầu con trỏ của tài liệu dời đi mới có hai ký tự giữ chỗ (đo trên trang thật, 29/12/2026).
    var fresh = false
    var asked = 0
    private var inKey: Character?
    init(_ m: InputMethod, gecko: Bool) { options.method = m; self.gecko = gecko }
    var text: String { String(doc) }
    var windowEditsLeadKey: Bool { !gecko }

    private func put(_ s: String) {
        if !s.isEmpty { fresh = false }
        for u in s.unicodeScalars where u.value == 0x7f { garbage += 1 }
        let kept = s.filter { c in !c.unicodeScalars.contains { $0.value < 0x20 || (0xE000...0xF8FF).contains($0.value) } }
        doc.insert(contentsOf: kept, at: caret)
        caret += kept.count
    }
    private func drop() { if caret > 0 { doc.remove(at: caret - 1); caret -= 1 } }
    func replaceInWindow(deleting count: Int, with text: String) -> Bool {
        asked += 1
        if ordinary { return false }
        if gecko, let k = inKey { inKey = nil; page(k) }
        for _ in 0..<count { drop() }
        put(text)
        return true
    }
    func selectedRange() -> (location: Int, length: Int)? { fresh ? (0, 0) : (1, 0) }
    func text(location: Int, length: Int) -> String? { !fresh && location == 0 && length == 1 ? "\u{200B}" : nil }
    func replaceText(location: Int, length: Int, with text: String) { XCTFail("ô này không thay theo vị trí được") }
    func replaceBothWays(location: Int, length: Int, marks: String, with text: String) { XCTFail("không phải ô web thường") }
    func insertText(_ text: String) {
        XCTAssertTrue(chromium && proof == nil || fresh, "mọi chữ phải đi qua replaceInWindow")
        put(text)
    }
    func setMarkedText(_ text: String) { XCTFail("không được gạch chân") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("không được gạch chân") }
    func hasMarkedText() -> Bool { false }
    func schedule(after delay: Double, _ work: @escaping () -> Void) {}
    func currentTime() -> Double { now }
    func lateEditSafe() -> Bool { true }
    func settle() -> Bool { false }
    /// Chromium: ô web mà bộ gõ hỏi ở mỗi từ. nil: chưa có bằng chứng.
    var chromium = false, proof: Bool? = true
    var webIsWindow: Bool { chromium }
    var webHoldsText: Bool { !chromium }
    func webMayEatKeys(typedBefore: Bool) -> Bool { chromium }
    var webSwallowProven: Bool { proof == true }
    var webSwallowsNow: Bool { proof == true }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? { chromium && !atWordStart ? proof : nil }

    private func page(_ k: Character) {
        switch k {
        case "⌫": drop()
        case "←": caret = max(0, caret - 1)
        case "→": caret = min(doc.count, caret + 1)
        case "⏎": doc.insert("\n", at: caret); caret += 1
        default: put(String(k))
        }
    }
    func press(_ k: Character, gap: KeyGap = .none) {
        let key: Key
        switch k {
        case "⌫": key = .backspace
        case "←": key = .char(Session.leftArrow)
        case "→": key = .char(Session.rightArrow)
        case "⏎": key = .char("\r")
        default: key = .char(k)
        }
        let special = "⌫←→⏎".contains(k)
        inKey = special ? k : nil
        // (Như `InputController`: ô chưa trông như ô ẩn của Docs thì phím đi đường ô web ở Gecko, đường gõ trực tiếp ở WebKit.)
        let web = chromium || fresh && gecko
        if !fresh, session.webGuessFree { session.webTurnsIntoWindow() }
        session.webGuessFree = fresh && gecko
        session.webTerminalStrict = chromium || fresh && gecko
        let handled = session.handle(key, self, options: options, forceMarked: false, terminal: chromium || fresh ? nil : .window, gap: gap, legacy: k == "⏎" ? "\r" : nil,
                                     web: web, webTerminalStyle: chromium ? .window : fresh && gecko ? .inlineKeyed : nil)
        if special && !gecko || !handled { page(k) }
        inKey = nil
        now += 0.1
    }
    func type(_ keys: String) { for k in keys { press(k) } }
}

final class EditWindowTests: XCTestCase {
    func testRecognition() {
        XCTAssertTrue(EditWindow.shows(caret: 1, length: 0, head: "\u{200B}\u{200B}"))
        for (caret, length, head) in [(0, 0, "\u{200B}\u{200B}"), (2, 0, "\u{200B}\u{200B}"), (1, 1, "\u{200B}\u{200B}"), (1, 0, "\u{200B}"), (1, 0, "\u{200B}a"), (1, 0, "_"), (1, 0, "a"), (1, 0, "")] {
            XCTAssertFalse(EditWindow.shows(caret: caret, length: length, head: head), "\(caret) \(length) \(head)")
        }
        XCTAssertFalse(EditWindow.shows(caret: 1, length: 0, head: nil))
    }

    /// Chỗ của ô ẩn trên màn hình, đo trên trang thật (IME Lab 52445955047, màn hình cao 768 điểm).
    func testWhereThePageKeepsIt() {
        for (bottom, height) in [(10646.0, 17.0), (10673, 17), (10625, 17)] {
            XCTAssertTrue(EditWindow.offstage(bottom: bottom, height: height, screen: 0...768), "\(bottom)")
            for zoom in [0.5, 0.67, 0.8, 0.9, 1.1, 1.25, 1.5, 2, 3] {       // (phóng to thu nhỏ trang: khoảng cách và chiều cao đổi như nhau)
                let top = bottom + height - 10_000
                XCTAssertTrue(EditWindow.offstage(bottom: top + (10_000 - height) * zoom, height: (height * zoom).rounded(), screen: 0...768), "\(bottom) x\(zoom)")
            }
            XCTAssertTrue(EditWindow.offstage(bottom: bottom + 1440, height: height, screen: -900...2560), "màn hình thứ hai ở trên")
        }
        // Ô thường: trong màn hình, hay của một trang dài đã cuộn đi.
        for (bottom, height) in [(400.0, 17.0), (0, 0), (760, 18), (1200, 17), (3000, 17), (6000, 18), (20_000, 17), (45_000, 20), (10_646, 40), (10_646, 200), (-10_000, 17)] {
            XCTAssertFalse(EditWindow.offstage(bottom: bottom, height: height, screen: 0...768), "\(bottom) \(height)")
        }
    }

    /// Trang Docs vừa tải còn khựng ở Zen: sổ phải đúng y những gì tài liệu có (ghi từ trang thử, macOS 27.3, 29/12/2026: "dx␡␡ax␡␡8ng"), và chỗ phải sửa là phần sai.
    func testLedgerOfAPageThatIsStillLoading() {
        var l = DocsLedger()
        l.typed("d")
        XCTAssertNil(l.text)                        // (ô không trống lúc gắn vào: không biết gì)
        l.begin()
        XCTAssertFalse(l.matters)
        func bothWays(_ marks: String, _ text: String, _ length: Int, at: Int = 0) {
            l.inserted(marks + text)
            for n in [length + marks.utf16.count, 0] { l.marked("\u{200B}", over: (at, n)); XCTAssertNil(l.text); l.marked("") }
        }
        l.typed("d")
        XCTAssertFalse(l.matters)
        bothWays("x\u{7F}\u{7F}", "đ", 1)
        XCTAssertEqual(l.text, "dx\u{7F}\u{7F}")
        XCTAssertTrue(l.matters)
        l.marked("a")
        l.inserted("a")
        bothWays("x\u{7F}\u{7F}", "ả", 1)
        l.typed("8")
        XCTAssertEqual(l.text, "dx\u{7F}\u{7F}ax\u{7F}\u{7F}8")
        XCTAssertEqual(DocsLedger.fix(l.text!, to: "đẳ").map { "\($0.deleting) \($0.text)" }, "9 đẳ")
        l.typed("ng ")
        XCTAssertEqual(DocsLedger.fix(l.text!, to: "đẳng ").map { "\($0.deleting) \($0.text)" }, "12 đẳng ")
        l.inserted("\u{E000}", over: (0, 1))       // (ký tự trang lọc bỏ, thay ký tự trước con trỏ: xoá nó)
        l.backspaced()
        XCTAssertEqual(l.text, "dx\u{7F}\u{7F}ax\u{7F}\u{7F}8n")
        // Vùng thay lúc ô còn trống trơn thì không chọn được gì: chỉ chèn thêm.
        l.begin()
        l.inserted("ư", over: (0, 1))
        XCTAssertEqual(l.text, "ư")
        // Lần sửa ở từ thứ hai: vùng dọn nằm sau hai ký tự giữ chỗ, không chọn được gì ("a1 cu5" gõ dồn: "ax␡␡ cux␡␡ụ").
        l.begin()
        l.typed("a")
        bothWays("x\u{7F}\u{7F}", "á", 1)
        l.typed(" cu")
        bothWays("x\u{7F}\u{7F}", "ụ", 1, at: 3)
        XCTAssertEqual(l.text, "ax\u{7F}\u{7F} cux\u{7F}\u{7F}ụ")
        XCTAssertEqual(DocsLedger.fix(l.text!, to: "á cụ").map { "\($0.deleting) \($0.text)" }, "11 á cụ")
        l.lost()
        XCTAssertNil(l.text)
        XCTAssertNil(DocsLedger.fix("xin chào", to: "xin chào"))
        XCTAssertEqual(DocsLedger.fix("xin cha2o", to: "chào").map { "\($0.deleting) \($0.text)" }, "3 ào")         // (hai sổ không bắt đầu cùng chỗ: chỉ sửa từ cuối)
        XCTAssertEqual(DocsLedger.fix("xin d9i", to: "xin đi").map { "\($0.deleting) \($0.text)" }, "3 đi")
    }

    /// Tab vừa mở, chữ đang bôi đen: ô không có hai ký tự giữ chỗ. Ở một ô thường thì không bao giờ nhầm, và mỗi lần gắn chỉ hỏi chỗ con trỏ một lần.
    func testWatch() {
        let blanks = "\u{200B}\u{200B}"
        func head(_ text: String) -> (Int) -> String? { { n in Array(text.utf16).count >= n ? String(decoding: Array(text.utf16)[..<n], as: UTF16.self) : nil } }
        func run(gecko: Bool = true, offstage: Bool, _ states: [(Int, Int, String)]) -> (seen: [Bool], asked: Int, watch: EditWindowWatch) {
            var watch = EditWindowWatch(), asked = 0
            let seen = states.map { s in watch.look(location: s.0, length: s.1, gecko: gecko, head: head(s.2), isOffstage: { asked += 1; return offstage }) }
            return (seen, asked, watch)
        }
        // Docs vừa tải: trống, (trang chậm) còn trống sau chữ đầu và sau lần sửa đầu, rồi hai ký tự giữ chỗ.
        var r = run(offstage: true, [(0, 0, ""), (0, 0, ""), (0, 1, ""), (1, 0, ""), (0, 1, blanks), (1, 0, blanks), (0, 1, "\u{A0}"), (0, 1, blanks), (1, 0, blanks)])
        XCTAssertEqual(r.seen, Array(repeating: true, count: 9))
        XCTAssertEqual(r.asked, 1)
        // … mà chỗ của ô chưa kịp báo: như một ô trống, tới khi có hai ký tự ấy.
        r = run(offstage: false, [(0, 0, ""), (0, 0, ""), (1, 0, blanks), (0, 1, "\u{A0}"), (1, 0, blanks)])
        XCTAssertEqual(r.seen, [false, false, true, true, true])
        XCTAssertTrue(r.asked <= 3)
        // Trang vừa đưa focus vào ô, chưa kịp dời nó đi: hỏi lại ở phím sau.
        var late = EditWindowWatch(), answers = [false, true]
        XCTAssertFalse(late.look(location: 0, length: 0, gecko: true, head: { _ in nil }, isOffstage: { answers.removeFirst() }))
        XCTAssertTrue(late.look(location: 0, length: 0, gecko: true, head: { _ in nil }, isOffstage: { answers.removeFirst() }))
        XCTAssertTrue(late.look(location: 0, length: 0, gecko: true, head: { _ in nil }, isOffstage: { XCTFail("hỏi thừa"); return false }))
        // Ô thường.
        r = run(offstage: false, [(0, 0, ""), (1, 0, "d"), (2, 0, "da"), (0, 0, "da"), (0, 0, ""), (0, 1, "\u{A0}"), (1, 0, "\u{200B}"), (1, 0, "_"), (0, 1, "a")])
        XCTAssertEqual(r.seen, Array(repeating: false, count: 9))
        XCTAssertTrue(r.asked <= 3)
        r = run(offstage: true, [(0, 1, "\u{A0}x"), (0, 0, "da"), (1, 0, "d"), (0, 1, "d"), (Int.max, Int.max, "")])
        XCTAssertEqual(r.seen, Array(repeating: false, count: 5))
        XCTAssertEqual(r.asked, 0)
        // WebKit trả lời sau khi trang đã làm xong: không cần tới chỗ của ô.
        r = run(gecko: false, offstage: true, [(0, 0, ""), (0, 1, "\u{A0}"), (1, 0, blanks), (0, 1, blanks)])
        XCTAssertEqual(r.seen, [false, false, true, true])
        XCTAssertEqual(r.asked, 0)
    }

    /// Trang chậm (Zen, LibreWolf trên máy người dùng, 27/12/2026: trang bận 60 ms mỗi phím, tay gõ 40 ms): vùng Gecko đang nhớ là của chính lần sửa trước. Vẫn là ô ấy, và lần
    /// sửa kế tiếp không được dùng lại đúng vùng ấy.
    func testOwnEditStillPassing() {
        let blanks = "\u{200B}\u{200B}"
        for (caret, length) in [(0, 1), (1, 1), (0, 2), (0, 0), (2, 0), (1, 0)] {
            XCTAssertTrue(EditWindow.shows(caret: caret, length: length, head: blanks, seen: true), "\(caret) \(length)")
            XCTAssertEqual(EditWindow.shows(caret: caret, length: length, head: blanks, seen: false), caret == 1 && length == 0, "\(caret) \(length)")
            for head in ["\u{200B}a", "a\u{200B}", "_", "", nil] { XCTAssertFalse(EditWindow.shows(caret: caret, length: length, head: head, seen: true), "\(caret) \(length)") }
        }
        XCTAssertFalse(EditWindow.shows(caret: 2, length: 1, head: blanks, seen: true))
        XCTAssertFalse(EditWindow.shows(caret: Int.max, length: 0, head: blanks, seen: true))
        for (now, want) in [((0, 1), 1), ((1, 1), 0), ((1, 0), 0), ((0, 0), 0), ((0, 2), 0), ((Int.max, 0), 0)] {
            XCTAssertEqual(EditWindow.editStart(location: now.0, length: now.1), want, "\(now)")
            XCTAssertFalse(now == (want, 1), "\(now)")
        }
    }

    /// Các câu gõ thật, và mọi thao tác ⌫ / mũi tên / đổi dấu của bảng chung: chữ trong tài liệu đúng, không ký tự lạ.
    func testTypingInDocs() {
        let rows: [(InputMethod, String, String)] = [
            (.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "xin chao2 tieng61 viet65 tuyet65 duong972 ", "xin chào tiếng việt tuyệt đường "),
            (.vni, "cu5", "cụ"), (.vni, "A2", "À"), (.vni, "D9", "Đ"), (.vni, "to6i d9ang go4, ra61t muo71t.", "tôi đang gõ, rất mướt."),
            (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "xin user class windows ok ", "xin user class windows ok "), (.telex, "w uw tuw ", "ư ư tư "),
            (.vni, "tie61nj⌫g ", "tiếng "), (.vni, "tie61ng⌫⌫⌫e65t ", "tiệt "), (.telex, "vieejtg⌫ ", "việt "), (.vni, "lo71n ←2", "lờn "),
            (.vni, "cha2o ⌫1", "cháo"), (.vni, "cha2o⏎d9i ho5c ", "chào\nđi học "), (.vni, "hello v1 2026 ", "hello v1 2026 "),
        ]
        for gecko in [true, false] {
            for (m, keys, want) in rows {
                let t = DocsSim(m, gecko: gecko)
                t.type(keys)
                XCTAssertEqual(t.text, want, "\(m) \(keys) gecko \(gecko)")
                XCTAssertEqual(t.garbage, 0, keys)
            }
            for (name, vni, telex, want) in EditingMatrixTests.rows {
                for (m, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                    let t = DocsSim(m, gecko: gecko)
                    t.type("xin ")
                    t.type(keys)
                    XCTAssertEqual(t.text, "xin " + want, "\(name) · \(keys) gecko \(gecko)")
                    XCTAssertEqual(t.garbage, 0, name)
                }
            }
        }
    }

    /// Tab Docs vừa mở (người dùng báo 29/12/2026, Zen: "d9ẳng"): chữ đầu tiên vào tài liệu lúc ô còn trống, tới phím thứ hai ô mới trông như ô của Docs — từ đang gõ phải đi tiếp.
    func testFirstWordAfterLoading() {
        for gecko in [true, false] {
            for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "D9a38ng ", "Đẳng "), (.vni, "a1 o6ng ", "á ông "), (.vni, "cu5 ", "cụ "), (.vni, "xin cha2o ", "xin chào "),
                                    (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "w tuw ", "ư tư "), (.telex, "aa ", "â "), (.telex, "user class ", "user class "), (.vni, "d⌫d9i ", "đi "), (.vni, "1 cu5 ", "1 cụ "),
                                    (.vni, " d9i ", " đi "), (.vni, "d9", "đ")] {
                let t = DocsSim(m, gecko: gecko)
                t.fresh = true
                t.type(keys)
                XCTAssertEqual(t.text, want, "\(m) \(keys) gecko \(gecko)")
                XCTAssertEqual(t.garbage, 0, keys)
            }
        }
    }

    /// Click tới chỗ khác: không biết chữ trước con trỏ là gì, không xoá gì của người dùng.
    func testClickForgetsTheLine() {
        for gecko in [true, false] {
            let t = DocsSim(.vni, gecko: gecko)
            t.type("lon ban ")
            t.caret = 3
            t.press("2", gap: .interrupted)
            XCTAssertEqual(t.text, "lon2 ban ")
            t.type(" cha2o ")
            XCTAssertEqual(t.text, "lon2 chào  ban ")
        }
    }

    /// Ô không nhận lần sửa nào: phím đi nguyên văn, không mất chữ.
    func testNothingIsLostWhenTheFieldRefuses() {
        let t = DocsSim(.vni, gecko: false)
        t.ordinary = true
        t.type("d9i")
        XCTAssertEqual(t.text, "d9i")
        XCTAssertGreaterThan(t.asked, 0)
    }

    /// Chromium: cùng cách sửa, qua đường ô web có bằng chứng — không ký tự xoá nào.
    func testTypingInDocsInChromium() {
        for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "xin chao2 tieng61 cu5", "xin chào tiếng cụ"), (.vni, "tie61nj⌫g ", "tiếng "), (.vni, "tie61ng⌫⌫⌫e65t ", "tiệt "),
                                (.telex, "ddawngr caaps w tuw ", "đẳng cấp ư tư "), (.telex, "user class ", "user class "), (.vni, "lo71n ←2", "lờn "), (.vni, "D9u1ng ro62i ", "Đúng rồi ")] {
            let t = DocsSim(m, gecko: false)
            t.chromium = true
            t.session.webTerminalStrict = true
            t.type(keys)
            XCTAssertEqual(t.text, want, keys)
            XCTAssertEqual(t.garbage, 0, keys)
        }
    }

    /// Chưa có bằng chứng thì phím đi nguyên văn; có rồi thì cả đoạn được sửa giữa hai phím, cũng không ký tự xoá nào.
    func testRepairBetweenKeysInChromium() {
        let t = DocsSim(.vni, gecko: false)
        t.chromium = true
        t.proof = nil
        t.session.webTerminalStrict = true
        t.type("d9a38ng ca61")
        XCTAssertEqual(t.text, "d9a38ng ca61")
        t.proof = true
        XCTAssertNotNil(t.session.repairWebWord(t))
        XCTAssertEqual(t.text, "đẳng cấ")
        t.type("p ")
        XCTAssertEqual(t.text, "đẳng cấp ")
        XCTAssertEqual(t.garbage, 0)
    }
}
