import XCTest
@testable import VietEngine

/// ← vài lần rồi bấm phím dấu, ở một ô khác ô vừa học được điều gì đó, hay ở trang tự xử lý mũi tên. (Người rà độc lập của 1.22 tìm ra; bản trước khi có `webBackAsk` cho mũi tên thì đúng.)
final class ArrowBackElsewhereTests: XCTestCase {
    /// VS Code: a chat box that tells about every edit was typed in; then an editor of the same window, which says nothing when an edit leaves the caret in place. Back with ← and a mark on the word before:
    /// the mark goes in, and the raw key too ("nhà2 ở").
    func testArrowBackInAnEditorAfterAChatBox() {
        for (m, chat, line, keys, want) in [(InputMethod.vni, "cu5 ba5n ", "nha ", "o73←←2", "nhà ở"), (.vni, "cu5 ", "// xin nha ", "o73←←2", "// xin nhà ở"), (.telex, "cuj banj ", "ban ", "aj←←←f", "bàn ạ")] {
            for step in [75.0, 110, 220] { for cost in [0.001, 0.004, 0.015] {
                let p = NewMessageAfterARestTests.play(m, [NewMessageAfterARestTests.field("", .hidden, frame: true), NewMessageAfterARestTests.field(line, .shown, editContext: true)], chat + "{400}②{350}" + keys, known: 0,
                                                       guesses: true, step: step, end: 900, cost: cost)
                XCTAssertEqual(p.texts[1], want, "\(chat)② \(keys) mỗi \(step) ms, trang \(cost)")
            } }
        }
    }
    /// One ordinary box that already holds text, on a page that needs 12 to 45 ms for a key.
    func testArrowBackInAnOrdinaryBox() {
        for (m, line, keys, want) in [(InputMethod.vni, "nha ", "o73←←2", "nhà ở"), (.vni, "ban ", "a5←←←2", "bàn ạ"), (.telex, "ban ", "aj←←←f", "bàn ạ")] {
            for step in [110.0, 180, 250] { for cost in [0.004, 0.016, 0.03] {
                let p = NewMessageAfterARestTests.play(m, [NewMessageAfterARestTests.field(line)], keys, guesses: true, step: step, end: 900, cost: cost)
                XCTAssertEqual(p.texts[0], want, "\(line)\(keys) mỗi \(step) ms, trang \(cost)")
            } }
        }
    }
    /// CodeMirror 5: ← has reached the start of what was typed, then a word, ⌫ and a mark: letters stood there twice (" ấ â1á").
    func testArrowThenBackspaceInCodeMirror() {
        for step in [90.0, 140] { for cost in [0.001, 0.004] { for arrows in ["←", "←←"] {
            var f = NewMessageAfterARestTests.field(); f.document = []; f.breaks = 1
            let p = NewMessageAfterARestTests.play(.vni, [f], "a1" + arrows + " a6y1⌫1 ", guesses: true, step: step, end: 900, cost: cost)
            XCTAssertEqual(p.texts[0].filter { $0.isLetter }.count, 2, "\(arrows) mỗi \(step) ms, trang \(cost): \(p.texts[0])")
        } } }
    }
}
