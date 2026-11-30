import XCTest
@testable import VietEngine

/// Nhận ra terminal có lớp nhận chữ riêng (Orca) qua bộ đệm của Chromium. Các dãy trạng thái dưới đây lấy từ nhật ký IME Lab
/// 46370929074 (Orca 1.4.283 thật: mọi phím đều thấy bộ đệm "con trỏ 1, đúng ký tự vừa gõ") và từ các ô web thường.
final class ForwardingTerminalWatchTests: XCTestCase {
    /// Gõ một ký tự đi thẳng rồi xem bộ đệm ở phím kế tiếp.
    private func raw(_ w: inout ForwardingTerminalWatch, _ ch: String, shows caret: Int, _ text: String?) {
        w.note(ch, raw: true)
        w.observe(caret: caret, text: text)
    }

    func testTerminalNeverShowsMoreThanTheLastChunk() {
        var w = ForwardingTerminalWatch()
        w.observe(caret: 0, text: "")
        XCTAssertNil(w.isTerminal(caret: 0, text: "", typedBefore: false), "vừa gắn, ô rỗng, chưa gõ gì: chưa nói được")
        for ch in ["l", "s", " ", "d"] {
            raw(&w, ch, shows: 1, ch)
            XCTAssertEqual(w.isTerminal(caret: 1, text: ch, typedBefore: true), true)
        }
        // Sau ⏎ bộ đệm vẫn là ký tự cuối đã gõ: đầu dòng lệnh mới vẫn là terminal dù phím trước không phải ký tự thường.
        XCTAssertEqual(w.isTerminal(caret: 1, text: "d", typedBefore: false), true)
        XCTAssertFalse(w.plainSeen)
    }

    /// Chuỗi bộ gõ đưa (ký tự mồi + ký tự xoá + chữ mới) cũng là một lần nhận: ô giữ nguyên hay bỏ ký tự điều khiển đều khớp.
    func testTerminalAfterEngineEdit() {
        for shown in [(4, "9\u{7f}\u{7f}đ"), (2, "9đ")] {
            var w = ForwardingTerminalWatch()
            raw(&w, "d", shows: 1, "d")
            w.note("9\u{7f}\u{7f}đ", raw: false)
            w.observe(caret: shown.0, text: shown.1)
            XCTAssertEqual(w.isTerminal(caret: shown.0, text: shown.1, typedBefore: false), true, "\(shown)")
            raw(&w, "a", shows: 1, "a")
            XCTAssertEqual(w.isTerminal(caret: 1, text: "a", typedBefore: true), true)
            XCTAssertFalse(w.plainSeen)
        }
    }

    /// Bộ đệm báo chậm: còn cho thấy lần nhận trước đó — vẫn là terminal.
    func testTerminalWithLaggingCache() {
        var w = ForwardingTerminalWatch()
        raw(&w, "t", shows: 1, "t")
        w.note("i", raw: true)
        w.observe(caret: 1, text: "t")
        XCTAssertEqual(w.isTerminal(caret: 1, text: "t", typedBefore: true), true)
        XCTAssertFalse(w.plainSeen)
    }

    /// Ô thường: ký tự thứ hai làm bộ đệm dài hơn mọi lần nhận — từ đó là ô thường tới lần gắn sau, kể cả khi ô được xoá
    /// trắng (gửi tin nhắn).
    func testPlainFieldKeepsText() {
        var w = ForwardingTerminalWatch()
        w.observe(caret: 0, text: "")
        raw(&w, "t", shows: 1, "t")
        raw(&w, "i", shows: 2, "ti")
        XCTAssertTrue(w.plainSeen)
        XCTAssertEqual(w.isTerminal(caret: 2, text: "ti", typedBefore: true), false)
        w.observe(caret: 0, text: "")
        XCTAssertEqual(w.isTerminal(caret: 0, text: "", typedBefore: false), false)
        raw(&w, "d", shows: 1, "d")
        XCTAssertEqual(w.isTerminal(caret: 1, text: "d", typedBefore: true), false)
    }

    /// Ô thường đã có chữ (ô chat đang soạn dở, ô ghi chú): nhận ra ngay ở phím đầu, trước khi bộ gõ sửa gì.
    func testPlainFieldWithContent() {
        var w = ForwardingTerminalWatch()
        w.observe(caret: 37, text: "xin chào, tôi đang gõ thử một câu dài")
        XCTAssertEqual(w.isTerminal(caret: 37, text: "xin chào, tôi đang gõ thử một câu dài", typedBefore: false), false)
        var long = ForwardingTerminalWatch()
        long.observe(caret: 1938, text: nil)
        XCTAssertEqual(long.isTerminal(caret: 1938, text: nil, typedBefore: false), false)
    }

    /// Focus về terminal mà bộ gõ không được gắn lại: ba ký tự liền không làm bộ đệm dài thêm thì lại là terminal.
    func testBackToTerminalWithoutReattach() {
        var w = ForwardingTerminalWatch()
        raw(&w, "t", shows: 1, "t")
        raw(&w, "i", shows: 2, "ti")
        XCTAssertTrue(w.plainSeen)
        raw(&w, "l", shows: 1, "l")
        raw(&w, "s", shows: 1, "s")
        XCTAssertEqual(w.isTerminal(caret: 1, text: "s", typedBefore: true), false, "hai ký tự chưa đủ")
        raw(&w, " ", shows: 1, " ")
        XCTAssertFalse(w.plainSeen)
        XCTAssertEqual(w.isTerminal(caret: 1, text: " ", typedBefore: true), true)
    }

    /// Giới hạn đã biết: ô thường đang rỗng, từ đầu tiên mà phím thứ hai đã là phím dấu ("d9") — sau "d" bộ đệm giống hệt
    /// terminal, chưa có gì cho thấy ô giữ chữ.
    func testEmptyPlainFieldFirstCharacterIsIndistinguishable() {
        var w = ForwardingTerminalWatch()
        w.observe(caret: 0, text: "")
        raw(&w, "d", shows: 1, "d")
        XCTAssertEqual(w.isTerminal(caret: 1, text: "d", typedBefore: true), true)
    }
}
