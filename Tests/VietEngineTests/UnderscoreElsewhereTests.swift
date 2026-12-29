import XCTest
@testable import VietEngine

/// Dấu "_" đứng đầu ô chỉ nói lên "đây là Google Docs" chừng nào vẫn còn ở đúng ô ấy từ lúc được gắn vào: một dòng mã, một đoạn dán mở đầu bằng "_" thì không (người rà độc lập tìm ra,
/// 30/12/2026, trước khi phát hành 1.22: terminal bị nhận nhầm là ô giữ chữ).
final class UnderscoreElsewhereTests: XCTestCase {
    /// One window (VS Code): a command, two letters typed on an editor line that starts with "_", back to the terminal.
    func testEditorLineThenTerminal() {
        for (m, keys, want) in [(InputMethod.vni, "D9a6y la2 ", "Đây là "), (.vni, "O73 nha2 ", "Ở nhà "), (.telex, "DDaay laf ", "Đây là "), (.telex, "w nhir ", "ư nhỉ ")] {
            for line in ["foo = 1", "_foo = 1"] { for ms in [75.0, 90, 140] { for keeps in [true, false] {
                let t = WtermPage(m)
                (t.xterm, t.lands, t.keepsRanges) = (true, true, keeps)
                t.type("ls⏎", ms: ms)
                t.switchToField(line)
                t.type("ab ", ms: ms)
                t.clickIntoTerminal()
                t.type("git status⏎" + keys, ms: ms)
                t.pause(1500)
                XCTAssertEqual(t.line, want, "\(line) → terminal: \(keys) \(ms) ms, keepsRanges \(keeps)")
            } } }
        }
    }
    /// Pasted into an xterm.js page: the text stays in its hidden box.
    func testPasteThenTerminal() {
        for paste in ["layout.tsx", "_layout.tsx"] { for ms in [75.0, 90, 140] {
            let t = WtermPage(.vni)
            (t.xterm, t.lands, t.keepsRanges) = (true, true, true)
            t.pasteStays(paste, byMouse: false)
            t.pause(500)
            t.type(" na2y⏎D9a6y la2 ", ms: ms)
            t.pause(1500)
            XCTAssertEqual(t.line, "Đây là ", "\(paste), \(ms) ms")
        } }
    }
    /// fx.sh: the word put back at Return is sent, and then a piece of it is sent again as another command.
    func testReturnRunsASecondCommand() {
        for line in ["foo", "_foo"] {
            let t = WtermPage(.telex)
            t.lands = true
            t.type("ls⏎")
            t.switchToField(line)
            t.type("ab ")
            t.clickIntoTerminal()
            t.type("ls -la⏎user⏎")
            t.pause(1500)
            XCTAssertEqual(t.lines, ["ls", "ls -la", "user"], line)
        }
    }
    /// A box that holds exactly "_": the character is the user's.
    func testLoneUnderscoreInABox() {
        let t = WtermPage(.vni)
        t.type("Nha2 ⏎cd ta", ms: 110)
        t.switchToField("_")
        t.accepts = { $0.isNumber }
        t.type("O7n ", ms: 75)
        t.pause(1500)
        XCTAssertTrue(t.field!.hasPrefix("_"), t.field!.debugDescription)
    }
}
