import XCTest
@testable import VietEngine

final class KeyStoryTests: XCTestCase {
    /// Chữ tính từ sổ phím đúng là chữ một ô thường có sau các phím ấy, cả từ đang gõ dở.
    func testOutcomeIsWhatAPlainFieldHolds() {
        var seed: UInt64 = 7
        func pick<T>(_ all: [T]) -> T { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return all[Int((seed >> 33) % UInt64(all.count))] }
        let words: [InputMethod: [String]] = [
            .vni: "d9a38ng ca61p tuye65t d9o61i xin chao2 lo71n cu5 tie61ng vie65t _d9i a_b v1 user hello D9 A1 o6 u7 Nguye64n 2027 a1, (o6) git".split(separator: " ").map(String.init),
            .telex: "ddawngr caaps tuyeetj xin chaof lowsn cuj tieesng _ddi a_b user class hello DD As oo w Nguyeenx aa aaa fix, (oo) push [ ]".split(separator: " ").map(String.init)]
        for round in 0..<1500 {
            let method = pick([InputMethod.vni, .telex]), field = Field()
            field.options = EngineOptions(method: method, modernToneStyle: pick([true, false]), autoRestore: pick([true, true, false]))
            var story = KeyStory(), keys = ""
            story.begin()
            for _ in 0..<pick([1, 2, 3, 5]) { keys += pick(words[method]!) + pick([" ", " ", "⌫", "⌫⌫ ", ", "]) }
            keys += pick(["", "", "d9", "dd", "as"])
            for k in keys {
                if k == "⌫" { field.backspace(); story.backspaced() } else { field.type(String(k)); story.typed(String(k)) }
            }
            let outcome = story.outcome(options: field.options)
            XCTAssertEqual(outcome?.text, field.text, "bài \(round) \(method): \(keys)")
            XCTAssertEqual(outcome?.word.displayed, field.session.engine.displayed, "bài \(round) \(method): \(keys), từ đang dở")
        }
        XCTAssertNil(KeyStory().outcome(options: EngineOptions()))
    }

    /// Google Docs ở Chromium nhận từng thứ ra sao: còn giấu chữ thì chỉ vùng (0, 1) là ký tự trước con trỏ; chữ nhiều ký tự trong một phím làm trang phơi cả đoạn văn ra.
    func testPaper() {
        var p = DocsPaper()
        p.typed("a")
        XCTAssertFalse(p.known)
        p.begin()
        for c in ["t", "o"] { p.typed(c) }
        p.replaced(at: 0, length: 1, with: "ô")
        XCTAssertEqual(p.text, "tô")
        p.replaced(at: 1, length: 1, with: "x")                 // ngoài vùng: trang bỏ cả lần ấy
        p.inserted("\u{7f}\u{7f}tốt ", inKey: false)
        XCTAssertEqual(p.text, "tô\u{7f}\u{7f}tốt ")
        XCTAssertFalse(p.mirrored)
        p.edited(deleting: 8, with: "tốt ")
        XCTAssertEqual(p.text, "tốt ")
        p.inserted(" " + EditWindow.eraser, inKey: true)        // (ký tự vùng dùng riêng thì trang lọc bỏ)
        XCTAssertEqual(p.text, "tốt  ")
        XCTAssertTrue(p.mirrored)
        p.base = 3
        p.replaced(at: 3, length: 5, with: "x")
        XCTAssertEqual(p.text, "x")
        p.backspaced()
        XCTAssertEqual(p.text, "")
        p.typed("a")
        p.replaced(at: 0, length: 1, with: "b")                 // chữ có sẵn trước đó: thôi không còn biết
        XCTAssertFalse(p.known)
    }
}
