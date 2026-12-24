import XCTest
@testable import VietEngine

/// Ứng dụng winit giả cho đường phím: một hàng đợi sự kiện như của ứng dụng thật. Phím của người dùng vào cuối hàng đợi lúc
/// bấm; ứng dụng lấy từng phím ra, hỏi bộ gõ (bộ gõ thấy phím đúng lúc đó, và các phím nó gửi vào cuối hàng đợi lúc đó), rồi
/// tự xử lý phím: chữ thì chèn, ⌫ thì xoá. Bộ gõ không nuốt được phím nào và không thay được chữ đã có.
final class KeyApp {
    enum Event {
        case user(Key, KeyField.RawEffect)
        /// ⌥⌫ của người dùng (xoá cả từ).
        case wordDelete
        case ownBackspace
        /// ⏎ bộ gõ gửi lại sau lần sửa.
        case ownReturn
    }

    let session = Session()
    let field = KeyField()
    var options = EngineOptions()
    var queue: [Event] = []
    var text: [Unicode.Scalar] = []
    /// Chữ sau con trỏ (ký tự sát con trỏ ở cuối mảng).
    var tail: [Unicode.Scalar] = []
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
    /// Ký hiệu của ⌥⌫ trong chuỗi phím của bài kiểm tra.
    static let optionBackspace: Character = "\u{17}"
    /// Bộ gõ tự xoá cả từ khi ⌥⌫ (ứng dụng trong `AppToolkit.asciiWordApps`); false: ứng dụng tự xử lý ⌥⌫ theo luật của nó.
    var fixesWordDelete = true
    /// Số lần bộ gõ tự xoá cả từ.
    var wordDeletes = 0
    /// Bộ gõ ghi "ứng dụng tự xoá n ký tự" mà ứng dụng xoá số khác (lúc cả từ nằm trong phần đang theo dõi).
    var mispredicted = false
    /// Số lần sửa được phép cùng trên đường (`InputController.keyStackLimit`); `.max`: chồng không giới hạn như bản 1.15.2.
    var stackLimit = 2
    /// Số lần sửa cùng trên đường nhiều nhất từng có, và tổng số phím ⌫ đã gửi.
    var maxFlights = 0
    var backspacesPosted = 0
    private var replay = false
    /// Bộ gõ nhận ra ⌫ của mình theo THỨ TỰ gửi (phím không mang dấu gì): ⌫ người dùng bấm lúc còn phím đang trên đường bị nhận thành ⌫ của bộ
    /// gõ, và ⌫ thừa ra của bộ gõ tới sau cùng thì bị coi là của người dùng. false: phím bộ gõ gửi có dấu riêng.
    var matchesByOrder = false
    private var unmatched = 0

    private static func isUser(_ e: Event) -> Bool {
        switch e {
        case .user, .wordDelete: return true
        default: return false
        }
    }

    init(method: InputMethod) {
        options.method = method
        field.clock = { 0 }
        field.post = { [unowned self] batch in
            self.posts += 1
            self.backspacesPosted += batch.backspaces
            self.maxFlights = max(self.maxFlights, self.field.flightCount + 1)
            self.queue += Array(repeating: Event.ownBackspace, count: batch.backspaces)
            self.lastBatch = batch.backspaces
            self.unmatched += batch.backspaces
            if self.replay { self.queue.append(.ownReturn) }
            self.replay = false
            return true
        }
    }

    /// `back`: phím xen vào trước bấy nhiêu phím cuối của lần gửi gần nhất (bấm đúng lúc bộ gõ đang gửi).
    func press(_ ch: Character, back: Int = 0) {
        let event: Event
        if ch == Self.optionBackspace {
            event = .wordDelete
        } else if ch == "\u{8}" {
            event = .user(.backspace, .backspace)
        } else if ch == "\r" {
            event = .user(.char(ch), .unknown)
        } else if ch == Session.leftArrow || ch == Session.rightArrow {
            event = .user(.char(ch), ch == Session.leftArrow ? .left : .right)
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
        var event = queue.removeFirst()
        if matchesByOrder {
            if case .user(.backspace, _) = event, unmatched > 0 { event = .ownBackspace } else if case .ownBackspace = event, unmatched == 0 {
                event = .user(.backspace, .backspace)
            }
        }
        if case .ownBackspace = event { unmatched -= 1 }
        switch event {
        case .wordDelete:
            let userWaiting = queue.contains(where: Self.isUser)
            _ = session.handle(.other, field, options: options, forceMarked: false, terminal: .inlineBare, legacy: nil)
            // Như `InputController.handleKeyRoute`: bộ gõ giữ ⌥⌫ lại rồi gửi đủ số ⌫ thường — trừ lúc ứng dụng chậm.
            let decision = fixesWordDelete ? field.wordDelete() : nil
            if !(gated && userWaiting), !field.forgetPending, case let .own(n)? = decision {
                text.append(Self.hold)
                field.swallowedKey(.delete(n), handled: false, placeholder: String(Self.hold))
                wordDeletes += 1
                field.reconcile()
                frames.append(string)
                return
            }
            // Ứng dụng tự xoá, theo luật của egui 0.29: chỉ chữ ASCII là chữ của từ. Bộ gõ ghi lại phần nó xoá khi hai
            // luật như nhau; không thì thôi theo dõi.
            let native = KeyField.wordSpan(text, word: KeyField.isASCIIWord).count
            text.removeLast(native)
            if case let .app(n)? = decision {
                if native != n, !KeyField.wordSpan(Array(text) + field.actual.suffix(n), word: KeyField.isASCIIWord).open {
                    mispredicted = true
                }
                field.userKey(.delete(n), handled: false)
            } else {
                field.userKey(.unknown, handled: false)
            }
        case let .user(key, effect):
            let userWaiting = queue.contains(where: Self.isUser)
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
            if !(gated && userWaiting), field.flightCount < stackLimit, !field.forgetPending,
               !field.rawSuffices(effect, handled: handled) {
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
            case let .delete(n): text.removeLast(min(n, text.count))
            case .left: if let last = text.popLast() { tail.append(last) }
            case .right: if let next = tail.popLast() { text.append(next) }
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
        // Còn phím đã gửi trên đường: không chồng thêm lần sửa (bản có giới hạn) — gửi một lần khi chúng tới hết.
        if field.inFlight, stackLimit != .max { return }
        let userWaiting = queue.contains(where: Self.isUser)
        if !gated || !userWaiting { field.reconcile() }
        field.settle()
    }

    /// Bộ gõ nhận dấu hiệu "con trỏ có thể đã ở chỗ khác" (click công bố muộn…) ở phím kế tiếp: phiên gõ bỏ từ, ô bỏ theo
    /// dõi (`InputController.handleKeyRoute`). `waits`: bản mới — còn phím trên đường thì chờ chúng tới hết.
    func interrupt(waits: Bool = true) {
        session.reset()
        if waits { field.forget() } else { field.reset() }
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
    static func typed(_ keys: String, method: InputMethod, fixesWordDelete: Bool = true) -> String {
        let app = KeyApp(method: method)
        app.fixesWordDelete = fixesWordDelete
        for ch in keys {
            app.press(ch)
            app.drain()
        }
        return app.string + String(String.UnicodeScalarView(app.tail.reversed()))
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
    /// Người dùng bấm ⌫ lúc ứng dụng khựng, phím ⌫ của bộ gõ còn trên đường. Nhận nhầm phím nào của ai thì ⌫ của người dùng rơi vào một chữ gõ
    /// sau đó: "đẳng" còn "đng" (IME Lab 51125033873, RustCord trên máy chậm). Phím của bộ gõ có dấu riêng thì chữ luôn đúng.
    func testUserBackspaceAmongOwnKeys() {
        var random = Lcg(state: 20261223)
        let samples: [(String, InputMethod)] = [
            ("tie61nj\u{8}g d9a38nv\u{8}g hoi3\u{8}c5 nhieu762 ", .vni), ("vieejtg\u{8} nam hoafn\u{8} tieesnk\u{8}g ", .telex),
            ("xin cha2oo\u{8} ba5n d9a6uu\u{8} ", .vni), ("d9i\u{8}i ho5c\u{8}c ba2i ", .vni), ("ddi\u{8}i lafm\u{8}m vieecj ", .telex),
        ]
        var wrongByOrder = 0
        for round in 0..<1500 {
            let (keys, method) = samples[round % samples.count]
            let expected = KeyApp.typed(keys, method: method)
            // Nhịp ứng dụng ngẫu nhiên, chung cho hai lượt.
            var steps: [Int] = []
            for _ in keys { steps.append(random.below(4) == 0 ? 0 : random.below(5)) }
            for byOrder in [false, true] {
                let app = KeyApp(method: method)
                app.matchesByOrder = byOrder
                app.gated = false       // giờ của phím là lúc ứng dụng GIAO nó: bộ gõ không biết còn phím nào đang xếp hàng
                for (ch, n) in zip(keys, steps) {
                    app.press(ch)
                    for _ in 0..<n { app.step() }
                }
                app.drain()
                if byOrder {
                    if app.string != expected { wrongByOrder += 1 }
                } else {
                    XCTAssertEqual(app.string, expected, "\(keys.debugDescription) nhịp \(steps)")
                }
            }
        }
        XCTAssertTrue(wrongByOrder > 100, "mô hình phải dựng lại được lỗi: \(wrongByOrder)")
    }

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

    // MARK: - ⌥⌫ (xoá cả từ) ở ứng dụng chỉ coi chữ ASCII là chữ của từ (RustCord, egui 0.29)

    private static let ob = String(KeyApp.optionBackspace)

    private func scalars(_ s: String) -> [Unicode.Scalar] { Array(s.unicodeScalars) }

    /// Luật của egui: ký tự ngay trước con trỏ, rồi cả dãy cùng loại với ký tự kế đó. Bản 0.29 chỉ coi chữ ASCII là chữ.
    func testWordSpanRules() {
        func old(_ s: String) -> Int { KeyField.wordSpan(scalars(s), word: KeyField.isASCIIWord).count }
        func new(_ s: String) -> Int { KeyField.wordSpan(scalars(s), word: KeyField.isWord).count }
        // Người dùng báo: "đẳng" ⌥⌫ còn "đẳ".
        XCTAssertEqual(old("đẳng"), 2)
        XCTAssertEqual(new("đẳng"), 4)
        XCTAssertEqual(old("xin chào"), 2)             // còn "xin ch"
        XCTAssertEqual(new("xin chào"), 4)
        XCTAssertEqual(old("các bạn"), 2)              // còn "các b"
        XCTAssertEqual(new("các bạn"), 3)
        XCTAssertEqual(old("ở đã"), 4)                 // chữ có dấu bị coi như dấu câu: xoá lố cả từ trước
        XCTAssertEqual(new("ở đã"), 2)
        // Chữ không dấu, dấu cách, dấu câu: hai luật như nhau.
        for s in ["xin chao", "hello ", "a, ", "abc_def", "i18n", "x  ", "a", ""] {
            XCTAssertEqual(old(s), new(s), s.debugDescription)
        }
        XCTAssertEqual(new("xin chao"), 4)
        XCTAssertEqual(new("hello "), 6)
        XCTAssertEqual(new("a, "), 2)
        XCTAssertTrue(KeyField.wordSpan(scalars("đẳng"), word: KeyField.isWord).open)
        XCTAssertFalse(KeyField.wordSpan(scalars("xin đẳng"), word: KeyField.isWord).open)
    }

    /// Bộ gõ chỉ tự xoá khi luật của ứng dụng cho kết quả khác (từ có dấu); còn lại để ứng dụng xử lý phím.
    func testWordDeleteDecision() {
        func decide(_ s: String) -> KeyField.WordDelete? {
            let f = KeyField()
            f.userKey(.text(s), handled: false)
            return f.wordDelete()
        }
        XCTAssertEqual(decide("đẳng"), .own(4))
        XCTAssertEqual(decide("xin chào"), .own(4))
        XCTAssertEqual(decide("chào các bạn"), .own(3))
        XCTAssertEqual(decide("tiếng "), .own(6))       // dấu cách sau từ: xoá cả từ lẫn dấu cách, như "hello " ở egui
        XCTAssertEqual(decide("đã"), .own(2))           // ứng dụng coi cả từ là dấu câu và xoá lố sang chữ đứng trước
        XCTAssertEqual(decide("ở đã"), .own(2))
        XCTAssertEqual(decide("Việt Nam, đại"), .own(3))
        // Từ không dấu, dấu câu, một ký tự: ứng dụng tự xử lý, bộ gõ ghi lại phần nó xoá.
        for (s, n) in [("xin chao", 4), ("tiếng viet", 4), ("hello ", 6), ("a, ", 2), ("đẳng, ", 2), ("ở", 1), ("x", 1),
                       ("i18n", 4), ("đẳng  ", 2)] {
            XCTAssertEqual(decide(s), .app(n), s.debugDescription)
        }
        XCTAssertNil(decide(""))                        // không biết chữ trước con trỏ
        // Còn lần sửa chưa gửi / phím đã gửi còn trên đường: bộ gõ tự xoá (ứng dụng sẽ xử lý ⌥⌫ trên chữ còn sửa dở).
        let f = KeyField()
        f.post = { _ in true }
        f.userKey(.text("a"), handled: false)
        f.insertText("\u{7f}á")
        f.userKey(.text("1"), handled: true)
        XCTAssertEqual(f.wordDelete(), .own(1))
        XCTAssertNotNil(f.reconcile())
        XCTAssertTrue(f.inFlight)
        XCTAssertEqual(f.wordDelete(), .own(1))
    }

    /// Người dùng báo (RustCord, 2026-12-09): gõ "đẳng" rồi ⌥⌫ còn "đẳ".
    func testOptionBackspaceDeletesVietnameseWord() {
        let ob = Self.ob
        // Đối chứng — ứng dụng tự xử lý ⌥⌫ (bộ gõ không can thiệp): đúng lỗi người dùng báo.
        XCTAssertEqual(KeyApp.typed("d9a38ng" + ob, method: .vni, fixesWordDelete: false), "đẳ")
        XCTAssertEqual(KeyApp.typed("xin chao2" + ob, method: .vni, fixesWordDelete: false), "xin ch")
        XCTAssertEqual(KeyApp.typed("ddawngr" + ob, method: .telex, fixesWordDelete: false), "đẳ")
        // Bộ gõ tự xoá cả từ.
        XCTAssertEqual(KeyApp.typed("d9a38ng" + ob, method: .vni), "")
        XCTAssertEqual(KeyApp.typed("ddawngr" + ob, method: .telex), "")
        XCTAssertEqual(KeyApp.typed("xin chao2" + ob, method: .vni), "xin ")
        XCTAssertEqual(KeyApp.typed("xin chao2 ca1c ba5n" + ob, method: .vni), "xin chào các ")
        XCTAssertEqual(KeyApp.typed("xin chao2 ca1c ba5n" + ob + ob, method: .vni), "xin chào ")
        XCTAssertEqual(KeyApp.typed("xin chao2 ca1c ba5n" + ob + ob + ob, method: .vni), "xin ")
        XCTAssertEqual(KeyApp.typed("xin chao2 ca1c ba5n" + ob + ob + ob + ob, method: .vni), "")
        XCTAssertEqual(KeyApp.typed("tie61ng " + ob, method: .vni), "")
        XCTAssertEqual(KeyApp.typed("Vie65t Nam, d9a5i" + ob, method: .vni), "Việt Nam, ")
        // Gõ tiếp sau khi xoá: từ mới không dính gì của từ cũ, phần chữ đứng trước vẫn được theo dõi.
        XCTAssertEqual(KeyApp.typed("d9a38ng" + ob + "ca61p ", method: .vni), "cấp ")
        XCTAssertEqual(KeyApp.typed("xin d9a38ng" + ob + "ca61p" + ob + "ba5n ", method: .vni), "xin bạn ")
        XCTAssertEqual(KeyApp.typed("xin d9a38ng" + ob + "1", method: .vni), "xin 1")
        XCTAssertEqual(KeyApp.typed("tieesng Vieejt" + ob + "Nam ", method: .telex), "tiếng Nam ")
        // Từ đang chờ trả lại phím đã gõ (Telex, "user" đang hiện "úe"… ): xoá hết phần đang hiện.
        XCTAssertEqual(KeyApp.typed("xin user" + ob, method: .telex), "xin ")
        // Từ không dấu: ứng dụng tự xử lý như trước, bộ gõ không gửi phím nào.
        let plain = KeyApp(method: .vni)
        for ch in "xin chao" + ob + "ban" + ob + ob {
            plain.press(ch)
            plain.drain()
        }
        XCTAssertEqual(plain.string, "")
        XCTAssertEqual(plain.posts, 0)
        XCTAssertEqual(plain.wordDeletes, 0)
        XCTAssertFalse(plain.mispredicted)
        // Từ không dấu do ứng dụng tự xoá: bộ gõ vẫn biết chữ đứng trước — lần ⌥⌫ kế tiếp qua từ có dấu vẫn xoá cả từ.
        // (Bản không ghi lại phần ứng dụng xoá: "hello đẳng world" ⌥⌫ ⌥⌫ còn "hello đẳ".)
        let mixed = KeyApp(method: .vni)
        for ch in "hello d9a38ng world" + ob {
            mixed.press(ch)
            mixed.drain()
        }
        XCTAssertEqual(mixed.string, "hello đẳng ")
        XCTAssertTrue(mixed.field.ideal.elementsEqual("hello đẳng ".unicodeScalars))
        XCTAssertTrue(mixed.field.actual.elementsEqual("hello đẳng ".unicodeScalars))
        mixed.press(KeyApp.optionBackspace)
        mixed.drain()
        XCTAssertEqual(mixed.string, "hello ")
        mixed.press(KeyApp.optionBackspace)
        mixed.drain()
        XCTAssertEqual(mixed.string, "")
        XCTAssertEqual(mixed.wordDeletes, 1)
        XCTAssertFalse(mixed.mispredicted)
        XCTAssertEqual(KeyApp.typed("xin chao d9a38ng, ok" + ob + ob + ob + "ba5n ", method: .vni), "xin chao bạn ")
        // Không sót ký tự giữ phím, không xoá quá phần đang theo dõi; số phím ⌫ gửi đúng bằng ký tự giữ phím + từ.
        let app = KeyApp(method: .vni)
        var batches: [KeyField.Batch] = []
        let post = app.field.post!
        app.field.post = { b in batches.append(b); return post(b) }
        for ch in "xin d9a38ng" {
            app.press(ch)
            app.drain()
        }
        batches.removeAll()
        app.press(KeyApp.optionBackspace)
        app.drain()
        XCTAssertEqual(app.string, "xin ")
        XCTAssertEqual(batches, [KeyField.Batch(deletes: 5, text: "")])
        XCTAssertEqual(app.wordDeletes, 1)
        XCTAssertEqual(app.holdsLeft, 0)
        XCTAssertFalse(app.underflow)
        XCTAssertTrue(app.field.ideal.elementsEqual("xin ".unicodeScalars))
    }

    /// Khung hình ứng dụng vẽ ngay sau ⌥⌫ là chữ trước phím hoặc chữ đã xoá xong cả từ — không có lúc nào hiện "đẳ".
    func testOptionBackspaceFrames() {
        for (keys, method) in [("xin d9a38ng" + Self.ob + "ca61p" + Self.ob, InputMethod.vni),
                               ("tieesng Vieejt" + Self.ob + Self.ob, .telex)] {
            let app = KeyApp(method: method)
            var before = ""
            for ch in keys {
                app.press(ch)
                app.step()
                let frame = app.string
                app.drain()
                let after = app.string
                XCTAssertTrue(frame == before || frame == after,
                              "sau phím \(String(ch).debugDescription) của \(keys.debugDescription): khung hình \(frame.debugDescription), trước \(before.debugDescription), sau \(after.debugDescription)")
                before = after
            }
            XCTAssertEqual(app.holdsLeft, 0)
        }
    }

    /// ⌥⌫ bấm lúc phím bộ gõ gửi còn trên đường / phím xen vào giữa một lần gửi: chữ cuối cùng vẫn như khi gõ thong thả.
    func testOptionBackspaceRandomInterleavings() {
        let ob = Self.ob
        let corpus: [(String, InputMethod)] = [
            ("d9a38ng" + ob + "ca61p ", .vni), ("xin chao2 ca1c ba5n" + ob + ob + "to6i ", .vni),
            ("Vie65t Nam, d9a5i ho5c" + ob + ob + "d9a38ng ca61p" + ob, .vni), ("a1" + ob + "a2" + ob + "d9a4 ", .vni),
            ("ddawngr caaps" + ob + "tuyeejt ", .telex), ("tieesng Vieejt" + ob + ob + "xin user ", .telex),
            ("hello d9a38ng world" + ob + ob + ob + "ok ", .vni), ("xin chao d9a38ng, ok" + ob + ob + ob + "ba5n ", .vni),
        ]
        var rng = Lcg(state: 20261209)
        var runs = 0
        for (keys, method) in corpus {
            let expected = KeyApp.typed(keys, method: method)
            for round in 0..<400 {
                let app = KeyApp(method: method)
                app.gated = false                // (ứng dụng chậm thì ⌥⌫ đi thẳng — ứng dụng tự xoá theo luật của nó)
                let interleave = round % 2 == 1
                var pending = Array(keys)
                while !pending.isEmpty || !app.queue.isEmpty {
                    if !pending.isEmpty, app.queue.isEmpty || rng.below(3) > 0 {
                        app.press(pending.removeFirst(), back: interleave ? rng.below(4) : 0)
                    } else {
                        app.step()
                    }
                }
                XCTAssertEqual(app.string, expected, "\(keys.debugDescription) xen=\(interleave)")
                XCTAssertEqual(app.holdsLeft, 0, "còn sót ký tự giữ phím: \(keys.debugDescription)")
                XCTAssertFalse(app.mispredicted, keys.debugDescription)
                runs += 1
            }
        }
        XCTAssertEqual(runs, corpus.count * 400)
    }

    // MARK: - Ứng dụng khựng / phím đã gửi về chậm (Serein, 2026-12-09)

    /// Người dùng gõ tiếp lúc các phím bộ gõ gửi chưa về (ứng dụng khựng): bản 1.15.2 giữ MỌI phím lại và chồng lần sửa mới
    /// lên các lần chưa tới — mỗi lần dài hơn lần trước. Nay chỉ chồng tới `stackLimit` lần, các phím sau đi thẳng, và một
    /// lần sửa cho tất cả khi các phím đã gửi tới hết. Chữ cuối cùng như nhau.
    func testStackingIsBounded() {
        for (keys, method) in [("d9a38ng ca61p tuye65t d9o61i ", InputMethod.vni), ("xin ca62n ro62i nhe1 ", .vni),
                               ("ddawngr caaps tuyeetj ddoois ", .telex)] {
            let old = KeyApp(method: method)
            old.gated = false
            old.stackLimit = .max
            let new = KeyApp(method: method)
            new.gated = false
            for app in [old, new] {
                for ch in keys { app.press(ch) }            // mọi phím đã nằm trong hàng đợi trước khi ứng dụng chạy
                app.drain()
                XCTAssertEqual(app.string, KeyApp.typed(keys, method: method), keys.debugDescription)
                XCTAssertEqual(app.holdsLeft, 0)
            }
            XCTAssertTrue(new.maxFlights <= 2, "\(keys.debugDescription): \(new.maxFlights) lần sửa cùng trên đường")
            XCTAssertTrue(old.maxFlights > 5, "\(keys.debugDescription): bản cũ \(old.maxFlights) lần sửa cùng trên đường")
            // (Bản cũ: mỗi phím làm lại cả phần chữ từ lần sửa đầu còn dang dở.)
            XCTAssertTrue(new.backspacesPosted * 3 < old.backspacesPosted,
                          "\(keys.debugDescription): \(new.backspacesPosted) so với \(old.backspacesPosted) phím ⌫")
        }
    }

    /// Nhật ký máy người dùng: sau phím dấu, phím chữ kế tiếp tới lúc lần sửa chưa về. Chồng một lần thì chữ không nháy
    /// (phím vẫn được giữ); phím thứ ba trở đi đi thẳng.
    func testShallowOverlapStillHolds() {
        let app = KeyApp(method: .vni)
        app.gated = false
        for ch in "ca62n" { app.press(ch) }             // cả năm phím đã nằm trong hàng đợi của ứng dụng
        app.step(); app.step()                          // "c", "a"
        app.step()                                      // "6": giữ, lần sửa 1 trên đường
        XCTAssertEqual(app.field.flightCount, 1)
        app.step()                                      // "2" tới trước khi lần sửa 1 về: vẫn giữ, lần sửa 2
        XCTAssertEqual(app.field.flightCount, 2)
        XCTAssertEqual(app.string, "ca")                // hai phím dấu không hiện nguyên văn
        app.step()                                      // "n": đã đủ hai lần sửa trên đường — đi thẳng, không gửi thêm
        XCTAssertEqual(app.field.flightCount, 2)
        XCTAssertEqual(app.posts, 2)
        XCTAssertEqual(app.string, "can")
        app.drain()
        XCTAssertEqual(app.string, "cần")
        XCTAssertEqual(app.posts, 3)                    // một lần sửa cho phần còn lại
        XCTAssertEqual(app.holdsLeft, 0)
    }

    /// Dấu hiệu "có thể có click" tới lúc lần sửa của phím dấu còn trên đường (bộ đếm click của macOS 27 công bố muộn). Bản
    /// 1.15.2 bỏ theo dõi ngay: phím mang chữ của lần sửa đó tới như một phím ⌫ thường — ứng dụng xoá thêm một ký tự và chữ
    /// mới không bao giờ được chốt.
    func testInterruptWhileEditInFlight() {
        // Bản cũ: "ca" + "6" rồi ngắt → còn lại chỉ "2n".
        let old = KeyApp(method: .vni)
        for ch in "ca6" { old.press(ch) }
        old.step(); old.step(); old.step()
        old.interrupt(waits: false)
        for ch in "2n" { old.press(ch) }
        old.drain()
        XCTAssertEqual(old.string, "2n")
        // Nay: lần sửa tới trọn vẹn, phần gõ sau lúc ngắt đi nguyên văn (từ đã bị bỏ), không mất chữ nào.
        let app = KeyApp(method: .vni)
        for ch in "ca6" { app.press(ch) }
        app.step(); app.step(); app.step()
        XCTAssertTrue(app.field.inFlight)
        app.interrupt()
        XCTAssertTrue(app.field.forgetPending)
        for ch in "2n" { app.press(ch) }
        app.drain()
        XCTAssertEqual(app.string, "câ2n")
        XCTAssertEqual(app.holdsLeft, 0)
        XCTAssertFalse(app.field.forgetPending)
        // Đã bỏ theo dõi lúc lần sửa tới hết: chỉ còn biết phần gõ sau đó.
        XCTAssertTrue(app.field.ideal.elementsEqual("2n".unicodeScalars))
        // Hai phím sau đã nằm trong hàng đợi TRƯỚC các phím bộ gõ gửi (ứng dụng khựng): chúng vào ô trước, lần sửa tới sau
        // xoá nhầm vào chúng — một lần sửa nữa đưa ô về đúng rồi mới bỏ theo dõi.
        let behind = KeyApp(method: .vni)
        behind.gated = false
        for ch in "ca62n" { behind.press(ch) }
        behind.step(); behind.step(); behind.step()
        behind.interrupt()
        behind.drain()
        XCTAssertEqual(behind.string, "câ2n")
        XCTAssertEqual(behind.holdsLeft, 0)
        XCTAssertFalse(behind.field.forgetPending)
        XCTAssertTrue(behind.field.ideal.isEmpty)
        // Ngắt lúc không có phím nào trên đường: bỏ theo dõi ngay như trước.
        let idle = KeyApp(method: .vni)
        for ch in "ca6" { idle.press(ch); idle.drain() }
        idle.interrupt()
        XCTAssertTrue(idle.field.ideal.isEmpty)
        XCTAssertFalse(idle.field.forgetPending)
        for ch in "2n" { idle.press(ch); idle.drain() }
        XCTAssertEqual(idle.string, "câ2n")
    }

    func testForgetKeepsCarrier() {
        let f = KeyField()
        f.post = { _ in true }
        f.userKey(.text("c"), handled: false)
        f.userKey(.text("a"), handled: false)
        f.insertText("\u{7f}â")
        f.swallowedKey(.text("6"), handled: true, placeholder: "\u{200B}")
        XCTAssertEqual(f.reconcile(), KeyField.Batch(deletes: 2, text: "â"))
        f.forget()
        XCTAssertTrue(f.inFlight)
        XCTAssertNil(f.ownBackspace())
        XCTAssertNil(f.ownBackspace())
        XCTAssertEqual(f.ownBackspace(), "â")           // phím mang chữ vẫn chốt chữ
        XCTAssertTrue(f.settle())
        XCTAssertTrue(f.ideal.isEmpty)
        XCTAssertFalse(f.settle())
    }

    /// macOS 27: bộ gõ bị khựng vài chục tới vài trăm mili giây (CPU bận) giữa hai phím không phải lý do bỏ từ.
    func testCoverageRule() {
        for every in [false, true] {
            // Người dùng báo "cần" ra "ca62n" — phím dấu cách phím trước 175 ms, bộ gõ khựng giữa chừng.
            XCTAssertFalse(CoverageRule.counts(hole: 0.1, everyKeyArrives: every, sinceLastKey: 0.175))
            XCTAssertFalse(CoverageRule.counts(hole: 0.3, everyKeyArrives: every, sinceLastKey: 0.34))
            // Gõ thong thả, khựng ngắn hơn một lần nhấn phím.
            XCTAssertFalse(CoverageRule.counts(hole: 0.09, everyKeyArrives: every, sinceLastKey: 2))
            // Đã thôi đọc vì lâu không gõ.
            XCTAssertTrue(CoverageRule.counts(hole: 6, everyKeyArrives: every, sinceLastKey: 7))
            // Cuối khoảng hở thấy một phím đi vòng hay nút chuột vừa được nhấn; thời điểm không dùng được.
            XCTAssertTrue(CoverageRule.counts(hole: 0.1, pressed: true, everyKeyArrives: every, sinceLastKey: 0.175))
            XCTAssertTrue(CoverageRule.counts(hole: 0.1, everyKeyArrives: every, sinceLastKey: -1))
            XCTAssertFalse(CoverageRule.counts(hole: 0, everyKeyArrives: every, sinceLastKey: 7))
        }
        // Khựng dài lúc gõ thong thả: ứng dụng đưa mọi phím cho bộ gõ thì không có gì để lỡ; không thì có thể có một phím ← trong đó.
        XCTAssertFalse(CoverageRule.counts(hole: 0.4, everyKeyArrives: true, sinceLastKey: 0.8))
        XCTAssertTrue(CoverageRule.counts(hole: 0.4, everyKeyArrives: false, sinceLastKey: 0.8))
    }

    // MARK: - Gõ tiếp vào từ đang nằm trước con trỏ (Serein, 2026-12-09: "cấp23")

    /// Âm tiết kết thúc bằng c / ch / p / t chỉ nhận thanh sắc và nặng: phím thanh khác là một con số thường — luật chính tả
    /// của lõi, không phải lỗi. Từ kết thúc bằng âm khác ("đẳng") đổi được mọi thanh.
    func testStopFinalToneRule() {
        XCTAssertEqual(KeyApp.typed("d9a38ng ca61p23", method: .vni), "đẳng cấp23")
        XCTAssertEqual(KeyApp.typed("ca61p5", method: .vni), "cập")
        XCTAssertEqual(KeyApp.typed("d9a38ng2", method: .vni), "đằng")
        XCTAssertEqual(KeyApp.typed("d9a38ng21", method: .vni), "đắng")
        // Nhờ luật này, số dính sau từ không dấu không bị nuốt.
        XCTAssertEqual(KeyApp.typed("top2 ep3 ", method: .vni), "top2 ep3 ")
    }

    /// Xoá con số / dấu cách vừa gõ sau một từ rồi gõ phím dấu: dấu vào đúng từ đó. Bản 1.15.3: phiên gõ đã thôi theo dõi từ
    /// ngay ở con số bị từ chối, ô lại không đọc được — "cấp2", ⌫, 5 ra "cấp5".
    func testResumeWordBeforeCaret() {
        XCTAssertEqual(KeyApp.typed("ca61p2\u{8}5", method: .vni), "cập")
        XCTAssertEqual(KeyApp.typed("d9a38ng ca61p23\u{8}\u{8}5 ", method: .vni), "đẳng cập ")
        XCTAssertEqual(KeyApp.typed("d9a38ng ca61p23\u{8}\u{8}1 ", method: .vni), "đẳng câp1 ")      // lặp lại thanh đang có: gỡ thanh
        XCTAssertEqual(KeyApp.typed("xin tie61ng \u{8}2 ", method: .vni), "xin tiềng ")
        XCTAssertEqual(KeyApp.typed("xin tie61ng, \u{8}\u{8}5", method: .vni), "xin tiệng")
        XCTAssertEqual(KeyApp.typed("caaps \u{8}j", method: .telex), "cập")
        // Xoá vào giữa từ rồi gõ tiếp: như trước.
        XCTAssertEqual(KeyApp.typed("tie61ng \u{8}\u{8}\u{8}n ", method: .vni), "tiến ")
        XCTAssertEqual(KeyApp.typed("xin ca\u{8}\u{8}vie65t ", method: .vni), "xin việt ")
        // Trước con trỏ không phải chữ: phím số là số.
        XCTAssertEqual(KeyApp.typed("lo7p1 5 ", method: .vni), "lớp 5 ")
        XCTAssertEqual(KeyApp.typed("ca61p23", method: .vni), "cấp23")
        XCTAssertEqual(KeyApp.typed("ca61p2\u{8}", method: .vni), "cấp")
        // Từ tiếng Anh đã được trả lại phím gõ: gõ tiếp không biến nó thành tiếng Việt.
        XCTAssertEqual(KeyApp.typed("user \u{8}s ", method: .telex), "users ")
        // Không sót ký tự giữ phím, không xoá quá phần đang theo dõi.
        let app = KeyApp(method: .vni)
        for ch in "d9a38ng ca61p23\u{8}\u{8}5 ok " {
            app.press(ch)
            app.drain()
        }
        XCTAssertEqual(app.string, "đẳng cập ok ")
        XCTAssertEqual(app.holdsLeft, 0)
        XCTAssertFalse(app.underflow)
    }

    /// ← / → tới cuối một từ rồi gõ dấu (người dùng 2026-12-23: "lớn ", ←, 2 phải ra "lờn").
    func testArrowsIntoWords() {
        let l = String(Session.leftArrow), r = String(Session.rightArrow)
        XCTAssertEqual(KeyApp.typed("lo71n \(l)2", method: .vni), "lờn ")
        XCTAssertEqual(KeyApp.typed("lowns \(l)f", method: .telex), "lờn ")
        XCTAssertEqual(KeyApp.typed("cha2o ba5n \(l)\(l)\(l)\(l)\(l)1", method: .vni), "cháo bạn ")
        XCTAssertEqual(KeyApp.typed("chao ban\(l)\(l)\(l)\(l)2", method: .vni), "chào ban")
        XCTAssertEqual(KeyApp.typed("lo71n x\(l)\(l)\(l)\(r)2", method: .vni), "lờn x")
        XCTAssertEqual(KeyApp.typed("lo71n \(l)cha2o", method: .vni), "lớnchào ")
        XCTAssertEqual(KeyApp.typed("lo71n \(l)\u{8}2", method: .vni), "lờ ")
        XCTAssertEqual(KeyApp.typed("ba \(l)n5 ", method: .vni), "bạn  ")
        // → ở cuối phần đang theo dõi: không biết sau con trỏ có gì — phím dấu là con số.
        XCTAssertEqual(KeyApp.typed("lo71n\(r)2", method: .vni), "lớn2")
        // Bốn phím bấm dồn lúc ứng dụng khựng: đúng, hay phím dấu nằm nguyên văn — không bao giờ sửa nhầm chỗ.
        let app = KeyApp(method: .vni)
        for ch in "lo71n " { app.press(ch); app.drain() }
        app.press(Session.leftArrow)
        app.press("2")
        app.press(Session.rightArrow)
        app.press("a")
        app.drain()
        XCTAssertFalse(app.underflow)
        XCTAssertEqual(app.holdsLeft, 0)
        XCTAssertTrue(["lờn a", "lớn2 a"].contains(app.string), app.string)
    }

    func testKnownWordBeforeCaret() {
        func word(_ s: String) -> String? {
            let f = KeyField()
            f.userKey(.text(s), handled: false)
            return f.knownWordBeforeCaret()
        }
        XCTAssertEqual(word("đẳng cấp"), "cấp")
        XCTAssertEqual(word("cấp"), "cấp")
        XCTAssertNil(word("cấp2"))
        XCTAssertNil(word("cấp "))
        XCTAssertNil(word(""))
        XCTAssertNil(word("abcdefghijklmnop"))          // dài hơn một từ
        XCTAssertEqual(word("i18n"), "n")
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

extension KeyFieldTests {
    /// Đường phím (RustCord, Serein): gõ thừa một chữ rồi ⌫ — từ phải có dấu như ở ô thường.
    func testKeyRouteTypoThenBackspace() {
        XCTAssertEqual(KeyApp.typed("tie61nj\u{8}g ", method: .vni), "tiếng ")
        XCTAssertEqual(KeyApp.typed("d9a38nv\u{8}g ca61p ", method: .vni), "đẳng cấp ")
        XCTAssertEqual(KeyApp.typed("vieejtg\u{8} nam ", method: .telex), "việt nam ")
        XCTAssertEqual(KeyApp.typed("hoafn\u{8} ", method: .telex), "hòa ")
        XCTAssertEqual(KeyApp.typed("xin tie61nj" + String(repeating: "\u{8}", count: 7) + "cha2o ", method: .vni), "xin chào ")
    }
}
