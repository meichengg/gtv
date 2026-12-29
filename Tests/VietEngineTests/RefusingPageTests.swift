import XCTest
@testable import VietEngine

/// Trang chặn lần thay chữ (trang luyện gõ): xoá từ cuối rồi gõ lại, bấm sang từ khác ngay sau đó, và trang cần 10–20 ms cho chính việc của nó. (Người rà độc lập của 1.22 tìm ra.)
final class RefusingPageTests: XCTestCase {
    /// A typing test: the last word of the line, begun wrongly, cleared with ⌥⌫ (or ⌘⌫, "⌃" here) and typed again. The page refuses its marks as ever, and they must still go in.
    func testTheLastWordClearedAndTypedAgain() {
        for step in [90.0, 160, 300] { for cost in [0.0005, 0.004] { for (home, clear) in [(" ", "⌥"), ("", "⌥"), ("", "⌃")] {
            for (m, start, last, word) in [(InputMethod.vni, "la", "lam2", "làm"), (.vni, "nha", "nha2", "nhà"), (.vni, "b", "ban1", "bán"), (.telex, "la", "lamf", "làm"), (.telex, "nh", "nhor", "nhỏ")] {
                var f = NewMessageAfterARestTests.field(home); f.home = home
                let room = home.count + word.count
                f.refuses = { box, coming in !box.hasPrefix(home + "đ") && box.count >= room && coming != " " && box.count + coming.count > room }
                let first = m == .vni ? "d9u7o7c5 " : "dduowcj "
                let p = NewMessageAfterARestTests.play(m, [f], first + start + clear + last + " ", guesses: true, step: step, end: 1500, cost: cost)
                XCTAssertEqual(p.fields[0].words, ["được", word], "\(m) \(start)\(clear)\(last) mỗi \(step) ms, trang \(cost), ô \(home.debugDescription)")
            }
        } } }
    }
    /// A mark was just refused and put back letter by letter; then a click on the word before (the input method is never told of it), and a tone key: it is for the word that was clicked.
    func testAClickAfterARefusal() {
        for step in [90.0, 160, 300] { for cost in [0.0005, 0.004] { for pointer in [true, false] {
            for (m, keys, at, tone, want) in [(InputMethod.vni, "cho1 lam2", 3, "3", "chỏ làm"), (.vni, "cho1 ba5 lam2", 6, "2", "chó bà làm"), (.telex, "chos lamf", 3, "r", "chỏ làm")] {
                var f = NewMessageAfterARestTests.field()
                let room = want.count
                f.refuses = { box, coming in box.count >= room && coming != " " && box.count + coming.count > room }
                let p = NewMessageAfterARestTests.play(m, [f], keys + "«\(at)»" + tone, guesses: true, step: step, end: 1500, pointer: pointer, cost: cost)
                XCTAssertEqual(p.texts[0], want, "\(keys), bấm chỗ \(at), \(tone) mỗi \(step) ms, trang \(cost), con trỏ chuột dời \(pointer)")
            }
        } } }
    }
    /// The page's own handler takes 9 to 20 ms, and the browser hears of the selection before it hears of the text. The mark is refused, and must still go in: a look made right behind the page's answer says nothing.
    func testARefusingPageThatTakesItsTime() {
        for step in [90.0, 130, 200] { for cost in [0.0005, 0.002, 0.004] { for half in [0.0, 0.004, 0.009, 0.013, 0.017, 0.02] { for quiet in [false, true] {
            for (m, keys, want) in [(InputMethod.vni, "cho1 lam2 di", "chó làm di"), (.vni, "cho1 ba nha2 di", "chó ba nhà di"), (.telex, "chos bans xong", "chó bán xong")] {
                var f = NewMessageAfterARestTests.field()
                let room = want.count - (want.hasSuffix("xong") ? 5 : 3)
                f.refuses = { box, coming in box.count >= room && coming != " " && box.count + coming.count > room }
                let p = NewMessageAfterARestTests.play(m, [f], keys, guesses: true, step: step, end: 1500, cost: cost) { $0.half = half; $0.composedLate = quiet }
                XCTAssertEqual(p.texts[0], want, "\(keys) mỗi \(step) ms, trang \(cost) + \(half), trình duyệt im \(quiet)")
            }
        } } } }
    }
}
