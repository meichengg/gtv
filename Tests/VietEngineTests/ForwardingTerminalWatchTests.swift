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
        // Sau ⏎ bộ đệm vẫn là ký tự cuối đã gõ. Ở đầu dòng lệnh mới chưa ký tự nào vào ô: chưa trả lời; ký tự đầu của từ vào
        // ô, trang xác nhận, là dùng được bằng chứng đang có — không phải gõ lại hai ký tự.
        w.keyEnded(chunk: nil, raw: false)
        w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertNil(w.isTerminal(caret: 1, text: "s"))
        XCTAssertTrue(w.terminalSeen)
        raw(&w, "d")
        w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertEqual(w.isTerminal(caret: 1, text: "d"), true)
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

    /// Ô thường: ký tự thứ hai làm bộ đệm dài hơn mọi lần nhận — ô giữ chữ. Sau khi nó được xoá trắng (gửi tin nhắn) thì
    /// bộ đệm lại trông như terminal sau ký tự đầu: không trả lời "ô thường" theo kết luận cũ (ô rỗng có thể là ô KHÁC —
    /// ⏎ đóng hộp nhập, focus về terminal), cũng không bao giờ "terminal"; ký tự thứ hai nằm lại thì lại là ô thường.
    func testPlainFieldKeepsText() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        raw(&w, "t")
        w.keyBegan(caret: 1, text: "t", now: now)
        raw(&w, "i")
        w.keyBegan(caret: 2, text: "ti", now: now)
        XCTAssertTrue(w.plainSeen)
        XCTAssertEqual(w.isTerminal(caret: 2, text: "ti"), false)
        w.keyEnded(chunk: nil, raw: false)                       // ⏎
        w.keyBegan(caret: 0, text: "", now: now)
        XCTAssertNil(w.isTerminal(caret: 0, text: ""))
        raw(&w, "d")
        w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertNil(w.isTerminal(caret: 1, text: "d"))
        raw(&w, "9")
        w.keyBegan(caret: 2, text: "d9", now: now)
        XCTAssertEqual(w.isTerminal(caret: 2, text: "d9"), false)
        // Gõ nhanh hơn rào ở ô đã biết là giữ chữ: vẫn "ô thường" — hai ký tự gõ liền nhau thì focus không đổi ở giữa.
        raw(&w, "a", settle: false, gap: 0.004)
        w.keyBegan(caret: 3, text: "d9a", now: now)
        XCTAssertEqual(w.isTerminal(caret: 3, text: "d9a"), false)
    }

    /// Lỗi người dùng báo ở 1.14.2: ô chat của Orca đang rỗng, từ đầu tiên "d9…" — sau "d" bộ đệm giống hệt terminal. Không
    /// được nói là terminal; trang cho biết quanh con trỏ có chữ thì là ô thường.
    func testEmptyPlainFieldIsNeverCalledTerminal() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        raw(&w, "d")
        w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertNil(w.isTerminal(caret: 1, text: "d"))
        XCTAssertEqual(w.answer(caret: 1, text: "d", typedBefore: true, atWordStart: false) { true }, false)
        XCTAssertTrue(w.plainSeen)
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

    /// Ô thường đã có chữ (ô chat đang soạn dở), focus vừa sang đó: nội dung có sẵn trong bộ đệm chưa nói được gì (bộ đệm
    /// không đổi khi focus sang một ô RỖNG — nó có thể là nội dung của ô trước), nhưng không bao giờ là "terminal". Một ký tự
    /// gõ vào, trang xác nhận, bộ đệm vẫn dài: ô giữ chữ.
    func testPlainFieldWithContent() {
        let content = "xin chào, tôi đang gõ thử một câu dài"
        var w = ForwardingTerminalWatch()
        raw(&w, "l"); w.keyBegan(caret: 1, text: "l", now: now)
        raw(&w, "s"); w.keyBegan(caret: 1, text: "s", now: now)
        XCTAssertTrue(w.terminalSeen)
        w.keyEnded(chunk: nil, raw: false)
        w.focusMayHaveMoved()                                   // phím tắt ⌘ / click đưa focus sang ô chat
        w.keyBegan(caret: 37, text: content, now: now)
        XCTAssertNil(w.isTerminal(caret: 37, text: content))
        raw(&w, "d")
        w.keyBegan(caret: 38, text: content + "d", now: now)
        XCTAssertTrue(w.plainSeen)
        XCTAssertEqual(w.isTerminal(caret: 38, text: content + "d"), false)
        var long = ForwardingTerminalWatch()
        long.keyBegan(caret: 1938, text: nil, now: now)
        XCTAssertNil(long.isTerminal(caret: 1938, text: nil))
        raw(&long, "d")
        long.keyBegan(caret: 1939, text: nil, now: now)
        XCTAssertEqual(long.isTerminal(caret: 1939, text: nil), false)
    }

    /// Lỗi người dùng báo ở 1.14.3: gõ ở ô chat của Orca (ô giữ chữ), ⌘A ⌫ xoá, ⌘T mở terminal mới, gõ "d9a83ng…" — ra
    /// "dđaảng cấp tuyệt đối". Bằng chứng "ô giữ chữ" còn nguyên sau ⌘T (Orca không gắn lại bộ gõ khi mở tab mới), nên từ đầu
    /// đi đường ô thường. Nay phím tắt ⌘ bỏ cả bằng chứng đó: terminal mới không bao giờ bị coi là ô thường.
    func testPlainProofDoesNotSurviveShortcut() {
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        raw(&w, "t"); w.keyBegan(caret: 1, text: "t", now: now)
        raw(&w, "i"); w.keyBegan(caret: 2, text: "ti", now: now)
        XCTAssertTrue(w.plainSeen)
        XCTAssertEqual(w.isTerminal(caret: 2, text: "ti"), false)
        w.keyEnded(chunk: nil, raw: false)                      // ⌘A, ⌫: ô chat rỗng
        w.keyBegan(caret: 0, text: "", now: now)
        w.keyEnded(chunk: nil, raw: false)                      // ⌘T
        w.focusMayHaveMoved()
        XCTAssertFalse(w.plainSeen)
        w.keyBegan(caret: 0, text: "", now: now)
        XCTAssertNil(w.answer(caret: 0, text: "", typedBefore: false, atWordStart: true) { false })
        raw(&w, "d"); w.keyBegan(caret: 1, text: "d", now: now)
        XCTAssertNil(w.answer(caret: 1, text: "d", typedBefore: true, atWordStart: false) { false }, "chưa có bằng chứng: phím đi nguyên văn")
        raw(&w, "9"); w.keyBegan(caret: 1, text: "9", now: now)
        XCTAssertEqual(w.answer(caret: 1, text: "9", typedBefore: true, atWordStart: false) { false }, true)
    }

    /// Như trên nhưng ô chat còn chữ lúc ⌘T: focus sang textarea rỗng của terminal không làm bộ đệm đổi — nó còn nguyên nội
    /// dung ô chat. Nội dung đó không phải bằng chứng "ô giữ chữ" cho ô mới.
    func testStaleContentOfPreviousFieldIsNotEvidence() {
        let chat = "xin chào"
        var w = ForwardingTerminalWatch()
        w.keyBegan(caret: 0, text: "", now: now)
        for ch in chat {
            raw(&w, String(ch))
        }
        w.keyBegan(caret: 8, text: chat, now: now)
        XCTAssertTrue(w.plainSeen)
        w.keyEnded(chunk: nil, raw: false)                      // ⌘T
        w.focusMayHaveMoved()
        w.keyBegan(caret: 8, text: chat, now: now)              // phím đầu ở terminal mới: bộ đệm vẫn là ô chat
        XCTAssertFalse(w.plainSeen)
        XCTAssertNil(w.answer(caret: 8, text: chat, typedBefore: false, atWordStart: true) { false })
        // Chưa có rào: bộ đệm là nội dung cũ cộng ký tự đoán — vẫn chưa nói được gì.
        raw(&w, "d", settle: false, gap: 0.004)
        w.keyBegan(caret: 9, text: chat + "d", now: now)
        XCTAssertFalse(w.plainSeen)
        XCTAssertNil(w.answer(caret: 9, text: chat + "d", typedBefore: true, atWordStart: false) { false })
        // Trang (terminal) báo về: chỉ còn ký tự vừa gõ.
        raw(&w, "9"); w.keyBegan(caret: 1, text: "9", now: now)
        XCTAssertFalse(w.plainSeen)
        raw(&w, "a"); w.keyBegan(caret: 1, text: "a", now: now)
        XCTAssertTrue(w.terminalSeen)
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
            w.settled(at: now + 0.008); now += 0.06
            w.keyBegan(caret: shown.0, text: shown.1, now: now)
            XCTAssertEqual(w.isTerminal(caret: shown.0, text: shown.1), true, "\(shown)")
            XCTAssertFalse(w.wantsBarrier(caret: shown.0, text: shown.1), "đang gõ dở một từ kiểu terminal: không cần rào")
            raw(&w, "a")
            w.keyBegan(caret: shown.0, text: shown.1, now: now)          // bộ đệm còn lần nhận trước
            XCTAssertEqual(w.isTerminal(caret: shown.0, text: shown.1), true)
            XCTAssertFalse(w.plainSeen)
            XCTAssertTrue(w.terminalSeen)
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
        var fresh = ForwardingTerminalWatch()
        XCTAssertNil(fresh.isTerminal(caret: kept.utf16.count, text: kept))
        raw(&fresh, "c")
        fresh.keyBegan(caret: kept.utf16.count + 1, text: kept + "c", now: now)
        XCTAssertEqual(fresh.isTerminal(caret: kept.utf16.count + 1, text: kept + "c"), false)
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
        XCTAssertNil(w.answer(caret: 1, text: "d", typedBefore: true, atWordStart: false) { false }, "không còn bằng chứng nào cho \"terminal\"")
    }

    /// Phím tắt ⌘ (mở ghi chú mới, sang khung khác…) hay click bộ gõ không thấy: focus có thể đã đổi mà bộ đệm vẫn là của
    /// terminal — bằng chứng hết hiệu lực; gõ tiếp ở terminal thì hai ký tự đi thẳng là có lại.
    /// Ứng dụng khựng đúng lúc gõ từ cuối, tỉnh lại thì không còn phím nào tới: giữa hai phím cũng nói được ô là terminal, với đúng các bằng chứng của phím kế tiếp — không ít hơn.
    func testTerminalBetweenKeys() {
        func typed(barrier: Bool, chars: [String] = ["c", "u", "5"]) -> ForwardingTerminalWatch {
            var w = ForwardingTerminalWatch(), t = 1.0
            for (i, c) in chars.enumerated() {
                w.keyBegan(caret: i == 0 ? 1 : i, text: i == 0 ? " " : chars[..<i].joined(), now: t)
                w.keyEnded(chunk: c, raw: true)
                t += 0.01
            }
            if barrier { w.settled(at: 1.1) }
            return w
        }
        XCTAssertTrue(typed(barrier: true).terminalNow(caret: 1, text: "5", now: 1.3) { false })
        XCTAssertFalse(typed(barrier: false).terminalNow(caret: 1, text: "5", now: 1.3) { false }, "chưa có rào nào sau phím cuối")
        XCTAssertFalse(typed(barrier: true).terminalNow(caret: 1, text: "5", now: 1.3) { true }, "có chữ sau con trỏ: ô thường")
        XCTAssertFalse(typed(barrier: true).terminalNow(caret: 3, text: "cu5", now: 1.3) { false }, "chữ nằm lại trong ô")
        XCTAssertFalse(typed(barrier: true).terminalNow(caret: 0, text: "", now: 1.3) { false }, "ô rỗng: vừa bị xoá, hay ô khác")
        XCTAssertFalse(typed(barrier: true, chars: ["5"]).terminalNow(caret: 1, text: "5", now: 1.3) { false }, "mới một ký tự: ô thường nào cũng trông như vậy")
        let w = typed(barrier: true); _ = w.terminalNow(caret: 1, text: "5", now: 1.3) { false }
        XCTAssertFalse(w.terminalSeen, "chỉ hỏi, không đổi sổ")
    }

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
        // Ô đã có sẵn chữ từ trước: nội dung đó chưa nói được gì (có thể là của ô trước); một ký tự gõ vào được trang xác
        // nhận thì nhận ra.
        var q = ForwardingTerminalWatch()
        q.keyBegan(caret: 9, text: "xin chào ", now: now)
        XCTAssertFalse(q.plainSeen)
        raw(&q, "d")
        q.keyBegan(caret: 10, text: "xin chào d", now: now)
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
