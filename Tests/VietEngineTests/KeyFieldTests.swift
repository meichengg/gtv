import XCTest
@testable import VietEngine

/// Ứng dụng winit giả cho đường phím: một hàng đợi sự kiện như của ứng dụng thật. Phím của người dùng vào cuối hàng đợi lúc
/// bấm; ứng dụng lấy từng phím ra, hỏi bộ gõ (bộ gõ thấy phím đúng lúc đó, và các phím nó gửi vào cuối hàng đợi lúc đó), rồi
/// tự xử lý phím: chữ thì chèn, ⌫ thì xoá. Bộ gõ không nuốt được phím nào và không thay được chữ đã có.
private final class KeyApp {
    enum Event {
        case user(Key, KeyField.RawEffect)
        case ownBackspace
        /// ⏎ bộ gõ gửi lại sau lần sửa.
        case ownReturn
    }

    let session = Session()
    let field = KeyField()
    var options = EngineOptions()
    var queue: [Event] = []
    var text: [Unicode.Scalar] = []
    /// Số phím của lần gửi gần nhất còn ở cuối hàng đợi: phím người dùng bấm đúng lúc bộ gõ đang gửi có thể xen vào giữa chúng.
    var lastBatch = 0
    var posts = 0
    /// Như bộ gõ thật: chỉ gửi phím khi ứng dụng không đang chậm hơn người gõ (không còn phím nào của người dùng chờ trong hàng
    /// đợi); đang chậm thì hoãn tới lúc hàng đợi hết phím của người dùng. false: gửi ngay ở mọi phím (lưới dự phòng: chữ cuối
    /// vẫn phải đúng nhờ đối chiếu).
    var gated = true
    /// Mọi trạng thái ô từng có sau một phím (để xem có lúc nào xoá quá phần đang theo dõi không).
    var underflow = false
    /// Các tin đã gửi (chữ trong ô lúc ứng dụng nhận ⏎).
    var sent: [String] = []
    /// Chữ người dùng thấy ở khung hình ứng dụng vẽ ngay sau mỗi phím của người dùng (winit vẽ lại trước khi lấy các phím
    /// bộ gõ gửi ra khỏi hàng đợi).
    var frames: [String] = []
    /// Ký tự bộ gõ chốt để giữ phím của người dùng lại (không hiện gì).
    static let hold: Unicode.Scalar = "\u{200B}"
    private var replay = false

    init(method: InputMethod) {
        options.method = method
        field.clock = { 0 }
        field.post = { [unowned self] batch in
            self.posts += 1
            self.queue += Array(repeating: Event.ownBackspace, count: batch.backspaces)
            self.lastBatch = batch.backspaces
            if self.replay { self.queue.append(.ownReturn) }
            self.replay = false
            return true
        }
    }

    /// `back`: phím xen vào trước bấy nhiêu phím cuối của lần gửi gần nhất (bấm đúng lúc bộ gõ đang gửi).
    func press(_ ch: Character, back: Int = 0) {
        let event: Event
        if ch == "\u{8}" {
            event = .user(.backspace, .backspace)
        } else if ch == "\r" {
            event = .user(.char(ch), .unknown)
        } else {
            event = .user(.char(ch), .text(String(ch)))
        }
        var tail = 0
        for e in queue.reversed() {
            if case .ownBackspace = e { tail += 1 } else { break }
        }
        queue.insert(event, at: queue.count - min(back, min(tail, lastBatch)))
        lastBatch = 0
    }

    /// Ứng dụng xử lý một sự kiện.
    func step() {
        guard !queue.isEmpty else { return }
        switch queue.removeFirst() {
        case let .user(key, effect):
            let userWaiting = queue.contains { if case .user = $0 { return true } else { return false } }
            // ⏎ (như `InputController.handleKeyRoute`): ứng dụng không chậm thì phiên gõ được sửa từ cùng phím; bộ gõ giữ ⏎
            // lại bằng một lần chốt dấu cách rồi gửi ⌫ + lần sửa + ⏎.
            let fixWithReturn = key == .char("\r") && !userWaiting && !field.inFlight
            let handled = session.handle(key, field, options: options, forceMarked: false, terminal: .inlineBare,
                                         legacy: fixWithReturn ? "\r" : nil)
            if fixWithReturn, handled, field.dropTrailingReturn() {
                text.append(Self.hold)
                field.swallowedKey(.unknown, handled: true, placeholder: String(Self.hold))
                replay = true
                field.reconcile()
                frames.append(string)
                return
            }
            if key == .char("\r") { sent.append(string) }
            // Phím phải kèm một lần sửa: bộ gõ giữ phím lại (chốt ký tự không hiện gì) rồi gửi lần sửa — trừ lúc ứng dụng chậm.
            if !(gated && userWaiting), !field.rawSuffices(effect, handled: handled) {
                text.append(Self.hold)
                field.swallowedKey(effect, handled: handled, placeholder: String(Self.hold))
                field.reconcile()
                frames.append(string)
                return
            }
            field.userKey(effect, handled: handled)
            switch effect {
            case let .text(t): text += Array(t.unicodeScalars)
            case .backspace: if text.isEmpty { underflow = true } else { text.removeLast() }
            case .unknown: text.removeAll()
            }
        case .ownBackspace:
            if let commit = field.ownBackspace() {
                text += Array(commit.unicodeScalars)        // phím mang chữ: bộ gõ chốt chữ, ứng dụng không nhận ⌫
            } else if text.isEmpty {
                underflow = true
            } else {
                text.removeLast()
            }
        case .ownReturn:
            sent.append(string)
            text.removeAll()
            session.reset()
            field.reset()
        }
        let userWaiting = queue.contains { if case .user = $0 { return true } else { return false } }
        if !gated || !userWaiting { field.reconcile() }
    }


    func drain() { while !queue.isEmpty { step() } }

    /// Chữ người dùng thấy: ký tự giữ phím không hiện gì.
    var string: String {
        var v = String.UnicodeScalarView()
        v.append(contentsOf: text.filter { $0 != Self.hold })
        return String(v)
    }

    /// Ô còn sót ký tự giữ phím không.
    var holdsLeft: Int { text.filter { $0 == Self.hold }.count }

    /// Gõ `keys`, ứng dụng xử lý xong mỗi phím (và các phím bộ gõ gửi) trước phím kế tiếp.
    static func typed(_ keys: String, method: InputMethod) -> String {
        let app = KeyApp(method: method)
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
        XCTAssertEqual(KeyApp.typed("ddawngr caaps", method: .telex), "đẳng cấp")
    }

    /// Khung hình ứng dụng vẽ ngay sau mỗi phím của người dùng chỉ có thể là chữ trước phím đó hoặc chữ sau khi đã sửa xong —
    /// không bao giờ là phím dấu nguyên văn ("viêt5") hay chữ xoá dở. Bản 1.15 để phím đi nguyên văn rồi mới sửa: khung
    /// hình đó hiện phím nguyên văn ở mọi phím dấu (người dùng báo "giật nổ mắt").
    func testFrameAfterEachKeyIsNeverRaw() {
        for (keys, method) in [("d9a38ng ca61p tuye65t d9o61i ", InputMethod.vni), ("Vie65t Nam, d9a5i ho5c. ", .vni),
                               ("ddawngr caaps tieesng Vieejt user ", .telex), ("vie65t\u{8}\u{8}n tie61ng\u{8}e ", .vni)] {
            let app = KeyApp(method: method)
            var before = ""
            for ch in keys {
                app.press(ch)
                app.step()                       // ứng dụng xử lý phím của người dùng, rồi vẽ một khung hình
                let frame = app.string
                app.drain()                      // các phím bộ gõ gửi tới nơi
                let after = app.string
                XCTAssertTrue(frame == before || frame == after,
                              "sau phím \(String(ch).debugDescription) của \(keys.debugDescription): khung hình \(frame.debugDescription), trước \(before.debugDescription), sau \(after.debugDescription)")
                before = after
            }
            XCTAssertEqual(app.holdsLeft, 0, "còn sót ký tự giữ phím: \(keys.debugDescription)")
        }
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
        // Mỗi lần sửa xoá ký tự giữ phím (thay cho phím dấu) cùng phần chữ khác, rồi chốt phần chữ mới.
        XCTAssertEqual(batches, [KeyField.Batch(deletes: 2, text: "ê"), KeyField.Batch(deletes: 3, text: "ệt")])
        XCTAssertEqual(batches.map(\.backspaces), [3, 4])
    }

    /// Ứng dụng khựng: mọi phím của người dùng đã nằm trong hàng đợi trước khi ứng dụng xử lý phím đầu — các phím bộ gõ gửi tới
    /// sau chúng. Chữ cuối cùng vẫn phải đúng.
    func testAllKeysQueuedBeforeAppRuns() {
        for (keys, method) in [("d9a38ng ca61p ", InputMethod.vni), ("Vie65t Nam, d9a5i ho5c ", .vni),
                               ("ddawngr caaps ", .telex), ("vie65t\u{8}\u{8}n ", .vni)] {
            for gated in [true, false] {
                let app = KeyApp(method: method)
                app.gated = gated
                for ch in keys { app.press(ch) }
                app.drain()
                XCTAssertEqual(app.string, KeyApp.typed(keys, method: method), "\(keys.debugDescription) gated=\(gated)")
                // Hoãn lúc ứng dụng chậm: không lần xoá nào chạm tới chữ ngoài phần đang theo dõi.
                if gated { XCTAssertFalse(app.underflow, keys.debugDescription) }
            }
        }
    }

    /// Thứ tự bấm / xử lý xáo trộn ngẫu nhiên: lúc nào ứng dụng cũng có thể đang chậm hơn người gõ vài phím, và phím của người
    /// dùng có thể xen vào giữa các phím của một lần gửi (trình gõ của IME Lab gõ cách nhau 2 ms làm được việc đó — lab
    /// 47990554332: "đả8ng ca61p" khi chữ mới còn đi bằng một phím riêng mà bộ gõ không thấy).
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
            for round in 0..<400 {
                let app = KeyApp(method: method)
                app.gated = round % 2 == 0
                let interleave = round % 4 >= 2
                var pending = Array(keys)
                while !pending.isEmpty || !app.queue.isEmpty {
                    // Người dùng bấm phím kế tiếp, hoặc ứng dụng xử lý một sự kiện.
                    if !pending.isEmpty, app.queue.isEmpty || rng.below(3) > 0 {
                        app.press(pending.removeFirst(), back: interleave ? rng.below(4) : 0)
                    } else {
                        app.step()
                    }
                }
                XCTAssertEqual(app.string, expected, "\(keys.debugDescription) gated=\(app.gated) xen=\(interleave)")
                XCTAssertEqual(app.holdsLeft, 0, "còn sót ký tự giữ phím: \(keys.debugDescription)")
                if app.gated, !interleave {
                    XCTAssertFalse(app.underflow, "xoá quá phần đang theo dõi: \(keys.debugDescription)")
                }
                runs += 1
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

    /// ⏎ ngay sau một từ không phải tiếng Việt: từ được trả lại phím đã gõ TRƯỚC khi ứng dụng nhận ⏎ (tin gửi đi đúng chữ).
    func testReturnAfterWordToRestore() {
        let app = KeyApp(method: .telex)
        for ch in "xin user\rtieesng\rok" {
            app.press(ch)
            app.drain()
        }
        XCTAssertEqual(app.sent, ["xin user", "tiếng"])
        XCTAssertEqual(app.string, "ok")
        XCTAssertFalse(app.underflow)
        // Ứng dụng đang chậm (phím sau ⏎ đã nằm trong hàng đợi): ⏎ đi thẳng, không giữ lại — không phím nào lạc sang tin sau.
        let slow = KeyApp(method: .telex)
        for ch in "tieesng\rok" { slow.press(ch) }
        slow.drain()
        XCTAssertEqual(slow.sent.count, 1)
        XCTAssertEqual(slow.string, "ok")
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
        XCTAssertNil(f.ownBackspace())               // hai ⌫ xoá "6" và "a"
        XCTAssertNil(f.ownBackspace())
        XCTAssertEqual(f.ownBackspace(), "â")        // ⌫ thứ ba mang chữ: bộ gõ chốt "â"
        XCTAssertFalse(f.inFlight)
        XCTAssertTrue(f.actual.elementsEqual("â".unicodeScalars))
        XCTAssertNil(f.plan())
        XCTAssertEqual(sent.count, 1)
        // Lần gửi bị bỏ theo dõi (click): ⌫ còn trên đường đi thẳng, không chốt gì.
        f.insertText("\u{7f}ấ")
        f.userKey(.text("1"), handled: true)
        XCTAssertNotNil(f.reconcile())
        f.reset()
        XCTAssertNil(f.ownBackspace())
    }
}
