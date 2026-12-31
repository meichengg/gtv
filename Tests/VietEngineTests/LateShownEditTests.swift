import XCTest
@testable import VietEngine

/// Pages that answer at once but show an edit a frame or two later, and pages that stop answering for seconds (independent review, 2026-12-31).
final class LateShownEditTests: XCTestCase {
    /// The mark was forgotten: back with ←, the mark, on again. The page answers at once, but the browser hears of the edit a little later (it draws at its next frame, or the browser is busy): the mark is in, and the key
    /// must not be put in as well.
    func testTheMarkAfterAnArrowOnAPageThatShowsItLate() {
        for step in [80.0, 130, 200] { for (cost, late) in [(0.0005, 0.001), (0.004, 0.02), (0.008, 0.014), (0.012, 0.009), (0.012, 0.012), (0.004, 0.028)] { for caret in [RestInsideAWordTests.Caret.shown, .hidden] {
            for (m, keys, want) in [(InputMethod.vni, "xin ban ←1→em ", "xin bán em "), (.vni, "d9i ←→a1 ", "đi á "), (.telex, "xin lam ←f→em ", "xin làm em ")] {
                let p = NewMessageAfterARestTests.play(m, [NewMessageAfterARestTests.field("", caret)], keys, guesses: true, step: step, end: 900, cost: cost) { $0.reportDelay = late }
                XCTAssertEqual(p.texts[0], want, "\(keys) mỗi \(step) ms, trang \(cost), báo sau \(late), con trỏ \(caret)")
            }
        } } }
    }
    /// The page stops answering for four seconds right after a ⌫, and the person types on.
    func testAPageThatHangsAfterABackspace() {
        for step in [70.0, 130] {
            let p = NewMessageAfterARestTests.play(.vni, [NewMessageAfterARestTests.field("", .hidden)], "xin chaoo⌫‖4000»⌫xin nha2 em ", guesses: true, step: step, end: 9000, cost: 0.002) { $0.bursts = true }
            XCTAssertEqual(p.texts[0], "xin chaxin nhà em ", "mỗi \(step) ms")
            XCTAssertTrue(p.blocked < 3.95, "trình duyệt đứng \(p.blocked) giây")
        }
    }
}
