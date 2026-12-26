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
    var asked = 0
    private var inKey: Character?
    init(_ m: InputMethod, gecko: Bool) { options.method = m; self.gecko = gecko }
    var text: String { String(doc) }
    var windowEditsLeadKey: Bool { !gecko }

    private func put(_ s: String) {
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
    func selectedRange() -> (location: Int, length: Int)? { (1, 0) }
    func text(location: Int, length: Int) -> String? { location == 0 && length == 1 ? "\u{200B}" : nil }
    func replaceText(location: Int, length: Int, with text: String) { XCTFail("ô này không thay theo vị trí được") }
    func replaceBothWays(location: Int, length: Int, marks: String, with text: String) { XCTFail("không phải ô web thường") }
    func insertText(_ text: String) {
        XCTAssertTrue(chromium && proof == nil, "mọi chữ phải đi qua replaceInWindow")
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
        let handled = session.handle(key, self, options: options, forceMarked: false, terminal: chromium ? nil : .window, gap: gap, legacy: k == "⏎" ? "\r" : nil,
                                     web: chromium, webTerminalStyle: chromium ? .window : nil)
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
