import XCTest
@testable import VietEngine

/// Nhận ra terminal có lớp nhận chữ riêng (Orca) qua bộ đệm của Chromium. Các dãy trạng thái lấy từ nhật ký IME Lab
/// 46370929074 (Orca 1.4.283 thật: mọi phím đều thấy bộ đệm "con trỏ 1, đúng ký tự vừa gõ") và từ các ô web thường.
final class ForwardingTerminalWatchTests: XCTestCase {
    private var now = 100.0

    /// Một ký tự đi thẳng; rồi (nếu `settle`) một rào đồng bộ, và thời gian trôi tới phím kế tiếp (`gap` giây).
    private func raw(_ w: inout ForwardingTerminalWatch, _ ch: String, settle: Bool = true, gap: Double = 0.06) {
        w.keyEnded(chunk: ch, raw: true)
        if settle { w.settled(at: now + 0.008) }
        now += gap
    }

    /// Terminal: hai ký tự đi thẳng liền nhau, qua một rào, mà bộ đệm vẫn chỉ có ký tự sau — bằng chứng. Trước đó: chưa nói được.
    func testTerminalNeedsProof() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        XCTAssertNil(w.isTerminal(caret: 0, text: ""))
        raw(&w, "l")
        w.keyBegan(caret: 1, text: "l", now: now)
        XCTAssertNil(w.isTerminal(caret: 1, text: "l"), "mới một ký tự: ô thường đang rỗng cũng báo y như vậy")
        raw(&w, "s")
        w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        XCTAssertEqual(w.isTerminal(caret: 1, text: "s"), true)
        // Sau ⏎ bộ đệm vẫn là ký tự cuối đã gõ: đầu dòng lệnh mới vẫn là terminal.
        w.keyEnded(chunk: nil, raw: false)
        w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertEqual(w.isTerminal(caret: 1, text: "s"), true)
    }

    /// Không có rào đồng bộ (gõ nhanh hơn một nhịp rào, hay trang không trả lời): bộ đệm "chỉ có ký tự sau" có thể chỉ là chữ
    /// Chromium tự đoán trên một ô thường đang rỗng mà trang chưa kịp báo — không phải bằng chứng.
    func testNoProofWithoutBarrier() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        raw(&w, "x", settle: false)
        w.keyBegan(caret: 1, text: "x", now: now)
        raw(&w, "i", settle: false)
        w.keyBegan(caret: 1, text: "i", now: now)
        XCTAssertFalse(w.terminalSeen)
        XCTAssertNil(w.isTerminal(caret: 1, text: "i"))
        // Rào của một phím TRƯỚC đó (chưa có rào nào sau ký tự vừa gõ): cũng chưa.
        w.settled(at: now)
        w.keyEnded(chunk: "n", raw: true)
        now += 0.004
        w.keyBegan(caret: 1, text: "n", now: now)
        XCTAssertFalse(w.terminalSeen)
    }

    /// Ô thường: ký tự thứ hai làm bộ đệm dài hơn mọi lần nhận — ô giữ chữ, kể cả sau khi nó được xoá trắng (gửi tin nhắn).
    func testPlainFieldKeepsText() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        raw(&w, "t")
        w.keyBegan(caret: 1, text: "t", now: now)
        raw(&w, "i")
        w.keyBegan(caret: 2, text: "ti", now: now)
        XCTAssertTrue(w.plainSeen)
        XCTAssertEqual(w.isTerminal(caret: 2, text: "ti"), false)
        w.keyBegan(caret: 0, text: "", now: now)
        XCTAssertEqual(w.isTerminal(caret: 0, text: ""), false)
        raw(&w, "d")
        w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertEqual(w.isTerminal(caret: 1, text: "d"), false)
    }

    /// Lỗi người dùng báo ở 1.14.2: ô chat của Orca đang rỗng, từ đầu tiên "d9…" — sau "d" bộ đệm giống hệt terminal. Không
    /// được nói là terminal; trang cho biết quanh con trỏ có chữ thì là ô thường.
    func testEmptyPlainFieldIsNeverCalledTerminal() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        raw(&w, "d")
        w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertNil(w.isTerminal(caret: 1, text: "d"))
        w.pageHasText()
        XCTAssertEqual(w.isTerminal(caret: 1, text: "d"), false)
    }

    /// Đang ở terminal (đã có bằng chứng) mà bộ đệm thành rỗng: ô đã đổi (focus sang ô chat rỗng, bộ gõ không được gắn lại) —
    /// bằng chứng cũ hết hiệu lực, ký tự đầu gõ vào ô mới không được coi là terminal.
    func testEmptyCacheVoidsTheProof() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
        raw(&w, "s"); w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        w.keyBegan(caret: 0, text: "", now: now)
        XCTAssertFalse(w.terminalSeen)
        XCTAssertNil(w.isTerminal(caret: 0, text: ""))
        raw(&w, "d")
        w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertNil(w.isTerminal(caret: 1, text: "d"))
    }

    /// Ô thường đã có chữ (ô chat đang soạn dở): nhận ra ngay ở phím đầu, dù trước đó đang ở terminal.
    func testPlainFieldWithContent() {
        var w = ForwardingTerminalWatch()
        raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
        raw(&w, "s"); w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        w.keyBegan(caret: 37, text: "xin chào, tôi đang gõ thử một câu dài", now: now)
        XCTAssertEqual(w.isTerminal(caret: 37, text: "xin chào, tôi đang gõ thử một câu dài"), false)
        XCTAssertFalse(w.terminalSeen)
        var long = ForwardingTerminalWatch()
        long.keyBegan(caret: 1938, text: nil, now: now)
        XCTAssertEqual(long.isTerminal(caret: 1938, text: nil), false)
    }

    /// Chuỗi bộ gõ đưa (ký tự mồi + ký tự xoá + chữ mới) cũng là một lần nhận: bộ đệm có đúng chuỗi đó, hay chuỗi đó sau một
    /// ký tự nó còn giữ từ trước (IME Lab 46404865242: "9" + chuỗi 6 đơn vị = con trỏ 7) — không bị coi là "ô giữ chữ". Bộ
    /// đệm báo chậm (còn lần nhận trước) cũng vậy.
    func testTerminalAfterEngineEdit() {
        for shown in [(4, "9\u{7f}\u{7f}đ"), (5, "d9\u{7f}\u{7f}đ")] {
            var w = ForwardingTerminalWatch()
            raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
            raw(&w, "d"); w.keyBegan(caret: 1, text: "d", now: now)
            XCTAssertTrue(w.terminalSeen)
            w.keyEnded(chunk: "9\u{7f}\u{7f}đ", raw: false)
            w.keyBegan(caret: shown.0, text: shown.1, now: now)
            XCTAssertEqual(w.isTerminal(caret: shown.0, text: shown.1), true, "\(shown)")
            raw(&w, "a")
            w.keyBegan(caret: shown.0, text: shown.1, now: now)          // bộ đệm còn lần nhận trước
            XCTAssertEqual(w.isTerminal(caret: shown.0, text: shown.1), true)
            XCTAssertFalse(w.plainSeen)
        }
    }

    /// Ô thường lỡ nhận một chuỗi kiểu terminal (bằng chứng cũ của ô khác) giữ luôn cả ký tự xoá: sau chuỗi đầu bộ đệm còn
    /// giải thích được ("d" + chuỗi), tới ký tự kế tiếp thì không — ô giữ chữ, không gửi thêm ký tự xoá nào nữa. (Ghi chú
    /// của Orca ở IME Lab 46404865242 báo "d9␡␡đa8␡␡ă3␡␡ẳng ": ký tự xoá nằm trong chữ không có nghĩa là terminal.)
    func testPlainFieldThatReceivedTerminalEditIsRecognised() {
        var w = ForwardingTerminalWatch()
        raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
        raw(&w, "s"); w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        raw(&w, "d"); w.keyBegan(caret: 1, text: "d", now: now)
        w.keyEnded(chunk: "9\u{7f}\u{7f}đ", raw: false)
        w.keyBegan(caret: 5, text: "d9\u{7f}\u{7f}đ", now: now)
        XCTAssertFalse(w.plainSeen)
        raw(&w, "a")
        w.keyBegan(caret: 6, text: "d9\u{7f}\u{7f}đa", now: now)
        XCTAssertTrue(w.plainSeen)
        XCTAssertFalse(w.terminalSeen)
        XCTAssertEqual(w.isTerminal(caret: 6, text: "d9\u{7f}\u{7f}đa"), false)
        let kept = "d9\u{7f}\u{7f}đa8\u{7f}\u{7f}ă3\u{7f}\u{7f}ẳng "
        XCTAssertEqual(ForwardingTerminalWatch().isTerminal(caret: kept.utf16.count, text: kept), false)
    }

    /// "Terminal" — câu trả lời cho phép gửi ký tự xoá — chỉ có ở lần sửa đầu của một từ, sau khi trang (hỏi về chính ký tự
    /// vừa gõ của từ) không nói ký tự ấy nằm trong ô. Ở đầu từ thì không bao giờ: bằng chứng có thể là của ô khác.
    func testTerminalAnswerOnlyAtFirstEditAfterAskingThePage() {
        var w = ForwardingTerminalWatch()
        raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
        raw(&w, "s"); w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        var asked = 0
        XCTAssertNil(w.answer(caret: 1, text: "s", typedBefore: true, atWordStart: true) { asked += 1; return false })
        XCTAssertNil(w.answer(caret: 1, text: "s", typedBefore: false, atWordStart: false) { asked += 1; return false })
        XCTAssertEqual(asked, 1, "không có ký tự nào vừa gõ thì không có gì để hỏi trang")
        // Chưa có rào sau ký tự vừa gõ: bộ đệm có thể là chữ đoán, chữ đoán của phím trước còn nằm sau con trỏ — chưa hỏi
        // trang, chưa trả lời gì.
        raw(&w, "x", settle: false); w.keyBegan(caret: 1, text: "x", now: now)
        XCTAssertNil(w.answer(caret: 1, text: "x", typedBefore: true, atWordStart: false) { asked += 1; return true })
        XCTAssertEqual(asked, 1)
        XCTAssertFalse(w.plainSeen)
        raw(&w, "d"); w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertEqual(w.answer(caret: 1, text: "d", typedBefore: true, atWordStart: false) { false }, true)
        // Cùng bộ đệm, cùng bằng chứng — nhưng trang báo ô đang giữ nội dung: ô thường (focus đã sang ô khác).
        XCTAssertEqual(w.answer(caret: 1, text: "d", typedBefore: true, atWordStart: false) { true }, false)
        XCTAssertTrue(w.plainSeen)
        XCTAssertFalse(w.terminalSeen)
        XCTAssertEqual(w.answer(caret: 1, text: "d", typedBefore: true, atWordStart: false) { false }, false)
    }

    /// Phím tắt ⌘ (mở ghi chú mới, sang khung khác…) hay click bộ gõ không thấy: focus có thể đã đổi mà bộ đệm vẫn là của
    /// terminal — bằng chứng hết hiệu lực; gõ tiếp ở terminal thì hai ký tự đi thẳng là có lại.
    func testShortcutVoidsTheProof() {
        var w = ForwardingTerminalWatch()
        raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
        raw(&w, "s"); w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        w.keyEnded(chunk: nil, raw: false)
        w.focusMayHaveMoved()
        w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertNil(w.isTerminal(caret: 1, text: "s"))
        raw(&w, "d"); w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertNil(w.answer(caret: 1, text: "d", typedBefore: true, atWordStart: false) { false })
        raw(&w, "9"); w.keyBegan(caret: 1, text: "9", now: now)
        XCTAssertEqual(w.answer(caret: 1, text: "9", typedBefore: true, atWordStart: false) { false }, true)
    }

    /// Bộ đệm có một ký tự mà không phải ký tự nào vừa gõ (ô khác, đang có sẵn một ký tự): không khớp — chưa nói được.
    func testForeignSingleCharacterIsNotTerminal() {
        var w = ForwardingTerminalWatch()
        raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
        raw(&w, "s"); w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        XCTAssertNil(w.isTerminal(caret: 1, text: "•"))
        XCTAssertNil(w.isTerminal(caret: 1, text: nil))
    }

    /// Ứng dụng treo rồi chạy lại, phím dồn ra không rào nào xong kịp: bộ đệm là chữ trang báo lần cuối cộng ký tự đoán — "ie"
    /// ở terminal (IME Lab 46415469052) không phải bằng chứng ô giữ chữ. Có rào rồi mà vẫn hai ký tự thì mới là giữ.
    func testUnconfirmedGuessIsNotKeptText() {
        var w = ForwardingTerminalWatch()
        raw(&w, "V"); w.keyBegan(caret: 1, text: "V", now: now)
        raw(&w, "i"); w.keyBegan(caret: 1, text: "i", now: now)
        XCTAssertTrue(w.terminalSeen)
        raw(&w, "e", settle: false, gap: 0.001)
        w.keyBegan(caret: 2, text: "ie", now: now)
        XCTAssertFalse(w.plainSeen)
        XCTAssertNil(w.isTerminal(caret: 2, text: "ie"), "không khớp thứ vừa đưa vào: không gửi ký tự xoá, cũng không coi là ô thường")
        raw(&w, "6", settle: false, gap: 0.001)
        w.keyBegan(caret: 2, text: "i6", now: now)
        XCTAssertFalse(w.plainSeen)
        // Trang xử lý xong, báo về: lại chỉ còn ký tự cuối.
        w.settled(at: now + 0.01); now += 0.8
        w.keyBegan(caret: 1, text: "6", now: now)
        XCTAssertEqual(w.isTerminal(caret: 1, text: "6"), true)
        // Ô thường: sau rào vẫn thấy cả hai ký tự.
        var p = ForwardingTerminalWatch()
        p.keyBegan(caret: 0, text: "", now: now)
        raw(&p, "t", settle: false); p.keyBegan(caret: 1, text: "t", now: now)
        raw(&p, "i", settle: false); p.keyBegan(caret: 2, text: "ti", now: now)
        XCTAssertFalse(p.plainSeen, "chưa có rào: ký tự sau có thể chỉ là chữ đoán")
        p.settled(at: now); now += 0.05
        p.keyBegan(caret: 2, text: "ti", now: now)
        XCTAssertTrue(p.plainSeen)
        // Ô không đặt được rào: tới ký tự thứ ba thì hai ký tự trước chắc chắn là chữ trang đã báo (chữ đoán không cộng dồn).
        var n = ForwardingTerminalWatch()
        n.keyBegan(caret: 0, text: "", now: now)
        raw(&n, "t", settle: false); n.keyBegan(caret: 1, text: "t", now: now)
        raw(&n, "i", settle: false); n.keyBegan(caret: 2, text: "ti", now: now)
        raw(&n, "e", settle: false); n.keyBegan(caret: 3, text: "tie", now: now)
        XCTAssertTrue(n.plainSeen)
        // Ô đã có sẵn chữ từ trước (không phải thứ vừa gõ): nhận ra ngay, không cần rào.
        var q = ForwardingTerminalWatch()
        q.keyBegan(caret: 9, text: "xin chào ", now: now)
        XCTAssertTrue(q.plainSeen)
    }

    /// Phím được BẤM trước khi rào xong (bấm lúc ứng dụng treo, tới bộ gõ sau khi rào đã xong): các báo cáo của trang chưa
    /// tới bộ đệm — chưa phải bằng chứng gì. IME Lab 46428809039: rào xong 1,3 ms trước khi phím tới, terminal vẫn báo "i5".
    func testBarrierAfterTheKeyWasPressedDoesNotCount() {
        var w = ForwardingTerminalWatch()
        raw(&w, "V"); w.keyBegan(caret: 1, text: "V", now: now)
        raw(&w, "i"); w.keyBegan(caret: 1, text: "i", now: now)
        XCTAssertTrue(w.terminalSeen)
        let pressed = now - 1.5                                     // bấm từ lúc ứng dụng còn treo
        w.keyEnded(chunk: "5", raw: true)
        w.settled(at: now + 0.006)
        w.keyBegan(caret: 2, text: "i5", now: pressed)
        XCTAssertFalse(w.plainSeen)
        XCTAssertNil(w.answer(caret: 2, text: "i5", typedBefore: true, atWordStart: false) { true })
        var p = ForwardingTerminalWatch()
        p.keyBegan(caret: 0, text: "", now: now)
        p.keyEnded(chunk: "x", raw: true); p.settled(at: now + 0.006)
        p.keyBegan(caret: 1, text: "x", now: now + 0.001)
        p.keyEnded(chunk: "i", raw: true); p.settled(at: now + 0.012)
        p.keyBegan(caret: 1, text: "i", now: now + 0.002)
        XCTAssertFalse(p.terminalSeen, "phím bấm trước khi rào xong: bộ đệm có thể chưa nhận báo cáo của trang")
        // Gõ rất nhanh nhưng phím nào cũng bấm sau khi rào của phím trước đã xong: vẫn là bằng chứng.
        var q = ForwardingTerminalWatch()
        q.keyBegan(caret: 0, text: "", now: now)
        q.keyEnded(chunk: "x", raw: true); q.settled(at: now + 0.008)
        q.keyBegan(caret: 1, text: "x", now: now + 0.012)
        q.keyEnded(chunk: "i", raw: true); q.settled(at: now + 0.020)
        q.keyBegan(caret: 1, text: "i", now: now + 0.024)
        XCTAssertTrue(q.terminalSeen)
    }

    /// Focus về terminal mà bộ gõ không được gắn lại (ô trước là ô thường): có bằng chứng mới thì lại là terminal.
    func testBackToTerminalWithoutReattach() {
        var w = ForwardingTerminalWatch()
        raw(&w, "t"); w.keyBegan(caret: 1, text: "t", now: now)
        raw(&w, "i"); w.keyBegan(caret: 2, text: "ti", now: now)
        XCTAssertTrue(w.plainSeen)
        raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
        raw(&w, "s"); w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        XCTAssertEqual(w.isTerminal(caret: 1, text: "s"), true)
    }

    /// Hai ký tự không liền nhau (có ⏎, ⌫, click xen giữa) không phải bằng chứng: ô thường có thể đã tự xoá chữ ở phím xen giữa.
    func testProofNeedsConsecutiveCharacters() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        raw(&w, "a"); w.keyBegan(caret: 1, text: "a", now: now)
        w.keyEnded(chunk: nil, raw: false)                       // ⏎: ô chat gửi tin, xoá trắng
        w.keyBegan(caret: 1, text: "a", now: now)
        raw(&w, "b"); w.keyBegan(caret: 1, text: "b", now: now)
        XCTAssertFalse(w.terminalSeen)
        var c = ForwardingTerminalWatch()
        raw(&c, "a"); c.keyBegan(caret: 1, text: "a", now: now)
        c.keyEnded(chunk: "b", raw: true, unseen: true)           // có click bộ gõ không thấy trước phím này
        c.settled(at: now + 0.008); now += 0.06
        c.keyBegan(caret: 1, text: "b", now: now)
        XCTAssertFalse(c.terminalSeen)
    }
}
