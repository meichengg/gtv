import XCTest
@testable import VietEngine

/// Ứng dụng winit giả cho đường phím: một hàng đợi sự kiện như của ứng dụng thật. Phím của người dùng vào cuối hàng đợi lúc
/// bấm; ứng dụng lấy từng phím ra, hỏi bộ gõ (bộ gõ thấy phím đúng lúc đó, và các phím nó gửi vào cuối hàng đợi lúc đó), rồi
/// tự xử lý phím: chữ thì chèn, ⌫ thì xoá. Bộ gõ không nuốt được phím nào và không thay được chữ đã có.
private final class KeyApp {
    enum Event {
        case user(Key, KeyField.RawEffect)
        case ownBackspace
        case ownText(String)
    }

    let session = Session()
    let field = KeyField()
    var options = EngineOptions()
    var queue: [Event] = []
    var text: [Unicode.Scalar] = []
    /// Phím chữ bộ gõ gửi có đi qua bộ gõ không (chưa đo trên ứng dụng thật: thử cả hai).
    var textThroughIME = false
    var posts = 0
    /// Như bộ gõ thật: chỉ gửi phím khi ứng dụng không đang chậm hơn người gõ (không còn phím nào của người dùng chờ trong hàng
    /// đợi); đang chậm thì hoãn tới lúc hàng đợi hết phím của người dùng. false: gửi ngay ở mọi phím (lưới dự phòng: chữ cuối
    /// vẫn phải đúng nhờ đối chiếu).
    var gated = true
    /// Mọi trạng thái ô từng có sau một phím (để xem có lúc nào xoá quá phần đang theo dõi không).
    var underflow = false

    init(method: InputMethod) {
        options.method = method
        field.clock = { 0 }
        field.post = { [unowned self] batch in
            self.posts += 1
            self.queue += Array(repeating: Event.ownBackspace, count: batch.deletes)
            if !batch.text.isEmpty { self.queue.append(.ownText(batch.text)) }
            return true
        }
    }

    func press(_ ch: Character) {
        if ch == "\u{8}" {
            queue.append(.user(.backspace, .backspace))
        } else if ch == "\r" {
            queue.append(.user(.char(ch), .unknown))
        } else {
            queue.append(.user(.char(ch), .text(String(ch))))
        }
    }

    /// Ứng dụng xử lý một sự kiện.
    func step() {
        guard !queue.isEmpty else { return }
        switch queue.removeFirst() {
        case let .user(key, effect):
            let handled = session.handle(key, field, options: options, forceMarked: false, terminal: .inlineBare)
            field.userKey(effect, handled: handled)
            switch effect {
            case let .text(t): text += Array(t.unicodeScalars)
            case .backspace: if text.isEmpty { underflow = true } else { text.removeLast() }
            case .unknown: text.removeAll()
            }
        case .ownBackspace:
            field.ownBackspace()
            if text.isEmpty { underflow = true } else { text.removeLast() }
        case let .ownText(t):
            if textThroughIME { field.ownText() }
            text += Array(t.unicodeScalars)
        }
        let userWaiting = queue.contains { if case .user = $0 { return true } else { return false } }
        if !gated || !userWaiting { field.reconcile() }
    }

    func drain() { while !queue.isEmpty { step() } }

    var string: String {
        var v = String.UnicodeScalarView()
        v.append(contentsOf: text)
        return String(v)
    }

    /// Gõ `keys`, ứng dụng xử lý xong mỗi phím (và các phím bộ gõ gửi) trước phím kế tiếp.
    static func typed(_ keys: String, method: InputMethod, textThroughIME: Bool = false) -> String {
        let app = KeyApp(method: method)
        app.textThroughIME = textThroughIME
        for ch in keys {
            app.press(ch)
            app.drain()
        }
        return app.string
    }
}

/// Bộ sinh số giả ngẫu nhiên có hạt giống (kết quả lặp lại được).
private struct Lcg {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

final class KeyFieldTests: XCTestCase {
    func testUserReport() {
        XCTAssertEqual(KeyApp.typed("d9a38ng ca61p", method: .vni), "đẳng cấp")
        XCTAssertEqual(KeyApp.typed("d9a38ng ca61p", method: .vni, textThroughIME: true), "đẳng cấp")
        XCTAssertEqual(KeyApp.typed("ddawngr caaps", method: .telex), "đẳng cấp")
    }

    func testSentences() {
        XCTAssertEqual(KeyApp.typed("Vie65t Nam, d9a5i ho5c d9a38ng ca61p. ", method: .vni), "Việt Nam, đại học đẳng cấp. ")
        XCTAssertEqual(KeyApp.typed("tieesng Vieejt, tuyeejt ddoois ", method: .telex), "tiếng Việt, tuyệt đối ")
        XCTAssertEqual(KeyApp.typed("xin chao2 ca1c ba5n ", method: .vni), "xin chào các bạn ")
    }

    func testBackspace() {
        XCTAssertEqual(KeyApp.typed("vie65t\u{8}\u{8}", method: .vni), "vi")
        XCTAssertEqual(KeyApp.typed("vie65t\u{8}\u{8}\u{8}\u{8}tie61ng ", method: .vni), "tiếng ")
        XCTAssertEqual(KeyApp.typed("tie61ng \u{8}\u{8}\u{8}n ", method: .vni), "tiến ")
    }

    func testEnglishWordRestoredAtSpace() {
        // Từ không phải tiếng Việt được trả lại phím đã gõ khi hết từ, như ở mọi ô khác.
        XCTAssertEqual(KeyApp.typed("user ", method: .telex), "user ")
    }

    /// Phím chỉ được gửi khi phải sửa chữ; chữ thường không tốn lần gửi nào.
    func testPlainLettersPostNothing() {
        let app = KeyApp(method: .vni)
        for ch in "xin chao ban " {
            app.press(ch)
            app.drain()
        }
        XCTAssertEqual(app.string, "xin chao ban ")
        XCTAssertEqual(app.posts, 0)
    }

    /// Lần sửa chỉ xoá phần khác nhau (và phím vừa đi nguyên văn).
    func testEditIsMinimal() {
        let app = KeyApp(method: .vni)
        var batches: [KeyField.Batch] = []
        let post = app.field.post!
        app.field.post = { b in batches.append(b); return post(b) }
        for ch in "vie6t5" {
            app.press(ch)
            app.drain()
        }
        XCTAssertEqual(app.string, "việt")
        XCTAssertEqual(batches, [KeyField.Batch(deletes: 2, text: "ê"), KeyField.Batch(deletes: 3, text: "ệt")])
    }

    /// Ứng dụng khựng: mọi phím của người dùng đã nằm trong hàng đợi trước khi ứng dụng xử lý phím đầu — các phím bộ gõ gửi tới
    /// sau chúng. Chữ cuối cùng vẫn phải đúng.
    func testAllKeysQueuedBeforeAppRuns() {
        for through in [false, true] {
            for (keys, method) in [("d9a38ng ca61p ", InputMethod.vni), ("Vie65t Nam, d9a5i ho5c ", .vni),
                                   ("ddawngr caaps ", .telex), ("vie65t\u{8}\u{8}n ", .vni)] {
                for gated in [true, false] {
                    let app = KeyApp(method: method)
                    app.textThroughIME = through
                    app.gated = gated
                    for ch in keys { app.press(ch) }
                    app.drain()
                    XCTAssertEqual(app.string, KeyApp.typed(keys, method: method),
                                   "\(keys.debugDescription) through=\(through) gated=\(gated)")
                    // Hoãn lúc ứng dụng chậm: không lần xoá nào chạm tới chữ ngoài phần đang theo dõi.
                    if gated { XCTAssertFalse(app.underflow, keys.debugDescription) }
                }
            }
        }
    }

    /// Thứ tự bấm / xử lý xáo trộn ngẫu nhiên: lúc nào ứng dụng cũng có thể đang chậm hơn người gõ vài phím.
    func testRandomInterleavings() {
        let corpus: [(String, InputMethod)] = [
            ("d9a38ng ca61p tuye65t d9o61i ", .vni), ("Vie65t Nam, d9a5i ho5c d9a38ng ca61p. ", .vni),
            ("xin chao2 ca1c ba5n, to6i la2 ngu7o72i Vie65t ", .vni), ("vie65t\u{8}\u{8}n tie61ng\u{8}\u{8} ", .vni),
            ("ddawngr caaps tuyeejt ddoosi ", .telex), ("user test tieesng Vieejt ", .telex),
            ("nguwowif dduwowngf thuowngr ", .telex), ("a6a6 d9d9 o7o7 ", .vni),
        ]
        var rng = Lcg(state: 20261208)
        var runs = 0
        for (keys, method) in corpus {
            let expected = KeyApp.typed(keys, method: method)
            for through in [false, true] {
                for round in 0..<200 {
                    let app = KeyApp(method: method)
                    app.textThroughIME = through
                    app.gated = round % 2 == 0
                    var pending = Array(keys)
                    while !pending.isEmpty || !app.queue.isEmpty {
                        // Người dùng bấm phím kế tiếp, hoặc ứng dụng xử lý một sự kiện.
                        if !pending.isEmpty, app.queue.isEmpty || rng.below(3) > 0 {
                            app.press(pending.removeFirst())
                        } else {
                            app.step()
                        }
                    }
                    XCTAssertEqual(app.string, expected, "\(keys.debugDescription) through=\(through) gated=\(app.gated)")
                    if app.gated { XCTAssertFalse(app.underflow, "xoá quá phần đang theo dõi: \(keys.debugDescription)") }
                    runs += 1
                }
            }
        }
        XCTAssertEqual(runs, corpus.count * 400)
    }

    /// ⏎ / mũi tên: bộ gõ thôi theo dõi, không gửi gì thêm vào ô sau đó.
    func testUnknownKeyResetsTracking() {
        let app = KeyApp(method: .vni)
        for ch in "vie65t\rxin " {
            app.press(ch)
            app.drain()
        }
        XCTAssertEqual(app.string, "xin ")
        XCTAssertTrue(app.field.ideal.elementsEqual("xin ".unicodeScalars))
    }

    func testPlanAndFlights() {
        let f = KeyField()
        var sent: [KeyField.Batch] = []
        f.post = { sent.append($0); return true }
        f.userKey(.text("a"), handled: false)
        XCTAssertNil(f.plan())
        // Phiên gõ thay "a" + phím "6" bằng "â".
        f.insertText("\u{7f}â")
        f.userKey(.text("6"), handled: true)
        XCTAssertEqual(f.reconcile(), KeyField.Batch(deletes: 2, text: "â"))
        XCTAssertTrue(f.inFlight)
        XCTAssertNil(f.plan())                       // đã gửi: không gửi lần hai
        f.ownBackspace()
        f.ownBackspace()
        XCTAssertTrue(f.actual.elementsEqual("â".unicodeScalars))
        f.userKey(.text("n"), handled: false)        // phím chữ không qua bộ gõ: lần gửi kế tiếp sẽ cho biết
        XCTAssertNil(f.plan())
        XCTAssertEqual(sent.count, 1)
    }
}
