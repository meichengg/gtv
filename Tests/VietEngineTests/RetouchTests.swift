import XCTest
@testable import VietEngine

/// Quay lại sửa một từ đã gõ xong, và các ca người rà độc lập tìm ra ngày 2026-12-23 (mỗi ca đã hỏng ở bản đang làm trước khi được sửa).
final class RetouchTests: XCTestCase {
    private func type(_ m: InputMethod, gecko: Bool, text: String = "", _ body: (ChromiumField) -> Void) -> String {
        let f = ChromiumField()
        f.gecko = gecko
        f.canSettle = !gecko
        f.showsPlace = true
        f.options.method = m
        if !text.isEmpty {
            f.pageSet(text)
            f.tick(1500)
        }
        body(f)
        f.finish()
        f.idle()
        return f.text
    }

    /// "bàn" thành "bác": nghỉ một lúc rồi ⌫, gõ dấu cách rồi ⌫⌫, hay lùi bằng mũi tên — cách nào cũng vậy (1.15.7 chỉ sai vài cách).
    func testNewFinalConsonantAfterAnyWayBack() {
        for gecko in [false, true] {
            for (m, word, keys, want) in [(InputMethod.vni, "ba2n", "c1", "bác"), (.telex, "banf", "cs", "bác"), (.vni, "ho3i", "c5", "học"), (.vni, "la4nh", "", "lãn"),
                                          (.vni, "ba2n", "ch1", "bách"), (.vni, "ba2n", "o1", "báo"), (.vni, "ba2n", "ng1", "báng"), (.vni, "ba2n", "c61", "bấc")] {
                XCTAssertEqual(type(m, gecko: gecko) { $0.type(word); $0.finish(); $0.tick(1300); $0.type("⌫" + keys) }, want, "\(word) nghỉ ⌫\(keys) gecko \(gecko)")
                XCTAssertEqual(type(m, gecko: gecko) { $0.type(word + " ⌫⌫" + keys) }, want, "\(word) cách ⌫⌫\(keys) gecko \(gecko)")
                XCTAssertEqual(type(m, gecko: gecko) { $0.type(word + "⌫" + keys) }, want, "\(word)⌫\(keys) gecko \(gecko)")
                XCTAssertEqual(type(m, gecko: gecko) { $0.type(word + " ←⌫" + keys) }, want + " ", "\(word) ←⌫\(keys) gecko \(gecko)")
            }
        }
    }

    /// Từ đầu tiên của một dòng không phải dòng đầu (chuỗi không bắt đầu ở đầu ô): ⌫ một chữ, hay lùi rồi tới bằng mũi tên, xong gõ dấu. Tới 1.15.7 ra "lớ2" ở mọi ô
    /// nhiều dòng; trình soạn Slate (Discord) thì cả dòng đầu cũng vậy — trước chữ của nó luôn có một dấu xuống dòng.
    func testRetouchingTheFirstWordOfALaterLine() {
        for gecko in [false, true] {
            for (keys, want) in [("lo71n ⌫⌫2 ", "lờ "), ("lo71n ←⌫2", "lờ "), ("lo71n x←←←→2", "lờn x"), ("lo71n ←2", "lờn "), ("cha2o ⌫⌫o1 ", "cháo "), ("lo71n⌫⌫o72n ", "lờn ")] {
                XCTAssertEqual(type(.vni, gecko: gecko) { $0.type("a\n" + keys) }, "a\n" + want, "\(keys) gecko \(gecko)")
                XCTAssertEqual(type(.vni, gecko: gecko) { $0.type("a\n\n" + keys) }, "a\n\n" + want, "\(keys) dòng trống, gecko \(gecko)")
            }
        }
    }

    /// "ưo" có chữ theo sau thì bộ gõ tự thêm móc thành "ươ". Phím móc gõ sau đó là gõ cho chữ o, không phải để bỏ móc: gõ nhầm một chữ rồi ⌫ gõ tiếp, hay gõ mỗi
    /// nguyên âm một phím móc mà phím thứ hai tới muộn. Gõ thêm lần nữa thì mới là bỏ móc.
    func testTheHornKeyConfirmsAnAutomaticHorn() {
        for (m, keys, want) in [(InputMethod.telex, "truwot⌫wsc", "trước"), (.vni, "tru7ot⌫71c", "trước"), (.telex, "dduwop⌫wjc", "được"), (.vni, "d9u7op⌫75c", "được"),
                                (.telex, "nguwoiwf", "người"), (.vni, "ngu7oi72", "người"), (.telex, "luwotwj", "lượt"), (.telex, "nguwowif", "người"), (.telex, "nguoiwf", "người")] {
            var o = EngineOptions()
            o.method = m
            let e = Engine(options: o)
            for ch in keys { if ch == "⌫" { _ = e.backspace() } else { _ = e.process(ch) } }
            XCTAssertEqual(e.finishWord().text, want, keys)
            for gecko in [false, true] { XCTAssertEqual(type(m, gecko: gecko) { $0.type(keys + " ") }, want + " ", "\(keys) gecko \(gecko)") }
        }
        // Hai phím móc đã gõ cho cả hai chữ rồi thì phím nữa vẫn là bỏ móc, như trước.
        for (m, keys, want) in [(InputMethod.telex, "muownsw", "muownsw"), (.vni, "muo77n", "muo7n"), (.telex, "nguwoiww", "nguoiw")] {
            var o = EngineOptions()
            o.method = m
            let e = Engine(options: o)
            for ch in keys { _ = e.process(ch) }
            XCTAssertEqual(e.finishWord().text, want, keys)
        }
    }

    /// Gõ tiếp ngay sau một từ đã xong mà cả hai không còn là một âm tiết: phần gõ thêm là một từ mới, từ cũ giữ nguyên chữ — kể cả khi chữ gõ thêm đã kéo dấu
    /// thanh của nó đi ("hòa" + "ch").
    func testNewWordStuckToAFinishedOne() {
        for gecko in [false, true] {
            for (keys, want) in [("ba2n ⌫⌫cha2o ", "bàchào "), ("hoa2 ⌫cha2o ", "hòachào "), ("hoa2 ⌫nga2y ", "hòangày "), ("toa1n ⌫⌫cho1 ", "toáchó "), ("ba2 ⌫c ", "bàc "),
                                 ("hoa2 ⌫ch1 ", "hoách "), ("ha2 ⌫no65i ", "hànội ")] {
                XCTAssertEqual(type(.vni, gecko: gecko) { $0.type(keys) }, want, "\(keys) gecko \(gecko)")
            }
        }
    }

    /// Click giữa câu rồi ⌫: lúc chữ kế tiếp tới thì trang chưa kịp xác nhận con trỏ, nhưng chữ ấy vẫn là phần cuối của từ đứng ngay trước nó.
    func testClickThenBackspaceThenANewLetterWithATone() {
        for (keys, want) in [("o1 ", "tôi báo  rồi"), ("c1 ", "tôi bác  rồi"), ("ng1 ", "tôi báng  rồi"), ("cha2o ", "tôi bàchào  rồi"), ("⌫a6n1 ", "tôi bấn  rồi"), (" a1 ", "tôi bà á  rồi")] {
            for step in [60.0, 110, 200] {
                let got = type(.vni, gecko: false, text: "tôi bàn rồi") { f in
                    f.stepMS = step
                    f.click(at: 7)
                    f.tick(400)
                    f.backspace(gap: .bypassed)
                    f.type(keys)
                }
                XCTAssertEqual(got, want, "⌫\(keys) nhịp \(step)")
            }
        }
    }

    /// Con trỏ đã lùi vào giữa chữ vừa gõ rồi tới lại: trang chậm còn đang ở lúc con trỏ lùi thì đó là trạng thái cũ, không phải ai đó click về trước.
    func testArrowsBackAndForthOnASlowFirefoxPage() {
        for lag in 0...6 {
            for (keys, want) in [(" ←→keoj ", " kẹo "), ("la ←→keoj ", "la kẹo "), ("xin ←←←→→→chaof ", "xin chào ")] {
                XCTAssertEqual(type(.telex, gecko: true) { $0.lag = lag; $0.stepMS = 110; $0.type(keys) }, want, "\(keys) trễ \(lag)")
            }
        }
    }

    /// Firefox, trang còn đang xử lý các phím cũ lúc tay đã nghỉ hơn một giây: chữ gõ tiếp phải đứng sau tất cả.
    func testTypingOnWhileFirefoxIsStillBehind() {
        for lag in [0, 3, 8, 12] {
            let got = type(.telex, gecko: true) { f in
                f.type("cuwar hoanf ")
                f.lag = lag
                f.stepMS = 90
                f.type("sex⌫⌫")
                f.now += 1.2                 // (chỉ đồng hồ đi: trang chưa báo thêm gì)
                f.type("thaays ")
            }
            XCTAssertEqual(got, "cửa hoàn thấy ", "trễ \(lag)")
        }
    }

    // MARK: Chromium, ô nuốt phím

    private struct Cache {
        var text = "", caret = 0, place = 0
        mutating func guess(_ t: String) { text.insert(contentsOf: t, at: text.index(text.startIndex, offsetBy: place)); caret = place + t.count }
        mutating func report(_ t: String) { text = t; caret = t.count; place = caret }
        func read(_ at: Int, _ n: Int) -> String? {
            guard at >= 0, at + n <= text.count else { return nil }
            return String(text.dropFirst(at).prefix(n))
        }
    }

    /// Tin nhắn có dấu vừa gửi đi (trang xoá trắng ô): ô trống ấy không phải là "chữ thay không nằm lại", nên từ đầu của tin sau không bị để nguyên phím.
    func testSentMessageIsNotAFieldThatDropsReplacements() {
        var w = SwallowedKeysWatch(), c = Cache(), now = 10.0
        func key(_ t: String?, enter: Bool = false) {
            now += 0.11
            w.settled(at: now - 0.05)
            if !w.skips(now: now) { w.keyBegan(caret: c.caret, now: now) { c.read($0, $1) } }
            if let t { c.report(c.text + t) }
            w.keyEnded(inserted: t, keepsFocus: enter, enter: enter)
        }
        for ch in "cha" { key(String(ch)) }
        XCTAssertTrue(w.keepsText)
        w.replaced(at: 2, length: 1, with: "à")
        c.report("chà")
        key(nil, enter: true)
        c.report("")
        key("U")
        w.settled(at: now + 0.05)
        now += 0.11
        w.keyBegan(caret: c.caret, now: now) { c.read($0, $1) }
        XCTAssertFalse(w.rangesPrint)
        XCTAssertEqual(w.verdict(typedBefore: true, caretUnmoved: false), false)
    }

    /// Ô thường: gõ một chữ, mũi tên trái (hay ⌫, click), rồi dấu cách, sang ứng dụng khác rồi về gõ tiếp. Chữ quanh con trỏ trông đúng như các phím chồng ngược của một ô
    /// nuốt phím, mà là chữ thật: coi là bằng chứng thì ký tự xoá vào ô ("Dx⌫⌫Đi" — bản đang làm 2026-12-24).
    func testCaretMovedBeforeLeavingAnOrdinaryField() {
        var w = SwallowedKeysWatch(), c = Cache(), now = 10.0
        func began() {
            now += 0.11
            w.settled(at: now - 0.05)
            w.keyBegan(caret: c.caret, now: now) { c.read($0, $1) }
        }
        func type(_ t: String) {
            c.guess(t)
            c.place = c.caret                       // (ô giữ chữ: trang báo đúng như thế)
            w.keyEnded(inserted: t)
        }
        began()
        type("b")
        began()
        (c.caret, c.place) = (0, 0)
        w.keyEnded(inserted: nil, arrow: true)
        began()
        type(" ")
        w.settled(at: now + 0.02)
        w.reset()
        now += 1.5
        for t in ["d", "9"] {
            w.keyBegan(caret: c.caret, now: now) { c.read($0, $1) }
            XCTAssertFalse(w.provenNow, "trước \(t)")
            type(t)
            now += 0.11
            w.settled(at: now - 0.05)
        }
        XCTAssertEqual(c.text, " d9b")
    }

    /// Mới gõ một chữ ở terminal trong trang thì sang ứng dụng khác: lúc về, chữ kế tiếp nằm TRƯỚC nó trong bộ đệm — vẫn là một cặp ngược.
    func testOneLetterBeforeLeavingTheTerminal() {
        for (first, count, answered) in [("q", 1, true), ("j", 4, true), ("q", 1, false), ("j", 4, false)] {
            var w = SwallowedKeysWatch(), c = Cache(), now = 10.0
            func key(_ t: String) {
                now += 0.11
                w.settled(at: now - 0.05)
                w.keyBegan(caret: c.caret, now: now) { c.read($0, $1) }
                c.guess(t)
                w.keyEnded(inserted: t)
            }
            for _ in 0..<count { key(first) }
            // (Trang đã xử lý xong phím cuối trước lúc rời đi — không thì một ô thường chậm cũng cho thấy đúng như vậy: không được coi là bằng chứng.)
            if answered { w.settled(at: now + 0.02) }
            w.reset()
            now += 1.5
            key("c")
            XCTAssertFalse(w.provenNow)
            now += 0.11
            w.settled(at: now - 0.05)
            w.keyBegan(caret: c.caret, now: now) { c.read($0, $1) }
            XCTAssertEqual(w.provenNow, answered, "\(first) × \(count)")
        }
        // Ô thường: chữ kế tiếp nằm sau.
        var w = SwallowedKeysWatch(), c = Cache()
        c.report("q")
        w.keyBegan(caret: 1, now: 1) { c.read($0, $1) }
        w.keyEnded(inserted: "q")
        w.reset()
        w.keyBegan(caret: c.caret, now: 3) { c.read($0, $1) }
        c.report("qc")
        w.keyEnded(inserted: "c")
        w.settled(at: 3.05)
        w.keyBegan(caret: c.caret, now: 3.11) { c.read($0, $1) }
        XCTAssertFalse(w.proven)
    }

    /// xterm.js: "D9a" mà ô chỉ có "Da" — chưa đủ là bằng chứng (ô tên tự bỏ chữ số cũng vậy) nhưng không được gọi nó là ô thường.
    func testMissingDigitKeepsTheQuestionOpen() {
        var w = SwallowedKeysWatch(), c = Cache(), now = 10.0
        func begin() {
            now += 0.11
            w.settled(at: now - 0.05)
            w.keyBegan(caret: c.caret, now: now) { c.read($0, $1) }
        }
        begin(); c.report("D"); w.keyEnded(inserted: "D")
        begin(); w.keyEnded(inserted: "9")          // (trang nhận rồi in ở terminal, ô không đổi)
        begin()
        XCTAssertNil(w.verdict(typedBefore: true, caretUnmoved: false))
        c.guess("a"); w.keyEnded(inserted: "a")
        begin()
        XCTAssertNil(w.verdict(typedBefore: true, caretUnmoved: false))
        XCTAssertFalse(w.proven)
    }

    // MARK: Firefox

    private func looks(_ w: inout GeckoSwallowWatch, _ text: String, _ now: Double) -> Bool {
        w.looksLikeXterm(caret: text.count, now: now) { at, n in at + n <= text.count ? String(text.dropFirst(at).prefix(n)) : nil }
    }

    /// Bôi đen "2 giờ" rồi gõ "3 gio7" trên trang chậm: lần xem đầu tiên có con trỏ tới sau khi đã gõ, nên không biết trong ô có gì — không được coi là xterm.js.
    func testTypingOverASelectionProvesNothing() {
        var w = GeckoSwallowWatch(), now = 5.0
        for ch in "3 g" {
            _ = w.looksLikeXterm(caret: nil, now: now) { _, _ in nil }
            w.keyBegan(cacheEmpty: false, now: now)
            w.received(String(ch), composed: false)
            w.keyEnded(.rawText, letter: ch.isLetter, now: now)
            now += 0.075
        }
        for (shown, ch) in [("họp lúc 3", "i"), ("họp lúc 3", "o"), ("họp lúc 3 ", "7"), ("họp lúc 3 g", "2")] {
            XCTAssertFalse(looks(&w, shown, now), shown)
            w.keyBegan(cacheEmpty: false, now: now)
            w.received(ch, composed: false)
            w.keyEnded(.rawText, letter: true, now: now)
            now += 0.075
        }
        XCTAssertFalse(w.latched)
    }

    /// Ngay sau ⏎ chữ mất có thể vì ô chat xoá trắng muộn. Qua nửa giây thì tính lại, và chữ hoa còn đứng ở đầu ô là bằng chứng nó không hề bị xoá.
    func testProofComesBackHalfASecondAfterEnter() {
        var w = GeckoSwallowWatch(), now = 5.0, field = ""
        func key(_ ch: Character) -> Bool {
            let xterm = looks(&w, field, now)
            w.keyBegan(cacheEmpty: xterm || field.isEmpty, caretAhead: false, now: now)
            if ch == "\r" {
                w.lineEnded()
                w.keyEnded(.lineEnd, now: now)
            } else {
                w.received(String(ch), composed: false)
                w.keyEnded(.rawText, letter: ch.isLetter, now: now)
                if ch == " " || ch.isUppercase { field.append(ch) }
            }
            now += 0.11
            return xterm
        }
        var proof: [Bool] = []
        for ch in "\rD9u1ng r" { proof.append(key(ch)) }
        XCTAssertFalse(proof.dropLast().contains(true))
        XCTAssertTrue(proof.last!, "dấu cách hiện ra mà các chữ gõ trước nó thì không")
    }

    // MARK: Bằng chứng theo thứ tự (2026-12-23, tối)

    private struct Keys {
        var w = SwallowedKeysWatch(), c = Cache(), now = 10.0
        mutating func begin(settled: Bool = true) {
            now += 0.11
            if settled { w.settled(at: now - 0.05) }
            let cache = c
            if !w.skips(now: now) { w.keyBegan(caret: c.caret, now: now) { cache.read($0, $1) } }
        }
    }

    /// Khung chat của VS Code đang có sẵn "chợ ": ⌫ xoá thật một chữ trang đã báo — ô giữ chữ, nên "3" ra "chở" ngay. Terminal không đổi gì ở ⌫; ô vừa bị xoá trắng
    /// hay mất một chữ trình duyệt đoán thì không nói lên gì.
    func testDeletingReportedTextProvesAnOrdinaryField() {
        var k = Keys()
        k.c.report("chợ ")
        k.begin()
        k.w.keyEnded(inserted: nil, keepsFocus: true)
        k.c.report("chợ")
        k.begin()
        XCTAssertTrue(k.w.keepsText)
        XCTAssertEqual(k.w.verdict(typedBefore: true, caretUnmoved: true), false)

        var gone = Keys()                               // "X" ở xterm.js, sang ứng dụng khác rồi về, ⌫: ô rỗng
        gone.c.report("X")
        gone.begin()
        gone.w.keyEnded(inserted: nil, keepsFocus: true)
        gone.c.report("")
        gone.begin()
        XCTAssertFalse(gone.w.keepsText)

        var guess = Keys()                              // "X a": chữ "a" chỉ là chữ đoán, trang báo muộn "X "
        guess.c.report("X ")
        guess.begin()
        guess.c.guess("a")
        guess.w.keyEnded(inserted: "a")
        guess.begin(settled: false)
        guess.w.keyEnded(inserted: nil, keepsFocus: true)
        guess.c.report("X ")
        guess.begin(settled: false)
        XCTAssertFalse(guess.w.keepsText)
    }

    /// Khung chat của VS Code đang có sẵn "lúc họp", click sau "lúc", 5: chữ rơi đúng chỗ con trỏ mà sau con trỏ còn chữ. Chữ đoán chồng lên nhau ở terminal thì không
    /// bao giờ rơi đúng đó.
    func testTextAfterTheCaretProvesAnOrdinaryField() {
        var k = Keys()
        k.c.report("lúc họp")
        k.c.caret = 3
        k.c.place = 3
        k.begin()
        k.c.guess("5")
        k.w.keyEnded(inserted: "5")
        k.begin()
        XCTAssertTrue(k.w.keepsText)

        var t = Keys()                                  // terminal kiểu wterm: gõ "ls" từ trước bằng bộ gõ khác, "s|l"
        t.c.guess("l")
        t.c.guess("s")
        t.begin()
        t.c.guess("d")
        t.w.keyEnded(inserted: "d")
        t.begin()
        XCTAssertFalse(t.w.keepsText)
    }

    /// xterm.js trên Chromium: "ls", ⏎, rồi "O73" gõ ngay — chữ hoa đầu dòng còn đứng đầu ô nên ô không hề bị xoá từ đó: bằng chứng của dòng trước còn nguyên.
    func testCapitalRightAfterEnterKeepsTheProof() {
        var k = Keys()
        for ch in "ls" {
            k.begin()
            k.c.guess(String(ch))
            k.w.keyEnded(inserted: String(ch))
        }
        k.begin()
        XCTAssertTrue(k.w.provenNow)
        k.w.keyEnded(inserted: nil, keepsFocus: true, enter: true)
        k.begin()
        k.w.keyEnded(inserted: "O")
        k.c.report("O")
        k.begin()
        XCTAssertTrue(k.w.provenNow)
    }

    /// Trang vừa hết khựng: hai lần thay có vùng đi liền nhau, terminal in cả hai rồi báo ô rỗng hai lần — lần sau không phải trang tự báo chữ. Còn dấu cách đứng một
    /// mình thì có thể là của xterm.js, nơi chữ thay chưa hề được in.
    func testTwoReplacementsAreAnsweredTwice() {
        var k = Keys()
        k.begin()
        k.c.guess("d")
        k.w.keyEnded(inserted: "d")
        for (at, text) in [(0, "đ"), (1, "ư")] {
            k.begin(settled: false)
            k.w.replaced(at: at, length: 1, with: text)
            k.w.keyEnded(inserted: nil, transparent: true)
        }
        k.c.report("")
        k.begin(settled: false)
        XCTAssertTrue(k.w.rangesPrint)
        XCTAssertFalse(k.w.pageReported)
        k.c.guess("o")
        k.w.keyEnded(inserted: "o")
        k.begin(settled: false)
        k.c.guess("n")
        k.w.keyEnded(inserted: "n")
        k.c.report("")
        k.begin(settled: false)
        XCTAssertFalse(k.w.pageReported)

        var x = Keys()
        x.begin()
        x.c.guess("w")
        x.w.keyEnded(inserted: "w")
        x.begin(settled: false)
        x.w.replaced(at: 1, length: 1, with: "wq")
        x.w.keyEnded(inserted: " ", passed: true)
        x.c.report(" ")
        x.begin(settled: false)
        XCTAssertFalse(x.w.rangesPrint)
    }

    /// fx.sh ở Zen: chữ cái của lần dò hiện ra một mình trong ô rồi mất. Đó là terminal nhận chữ, không phải trang tự xoá trắng ô — tưởng nhầm thì "tooi" nằm nguyên phím.
    func testTheProbeLetterVanishingIsNotAClearedField() {
        var w = GeckoSwallowWatch(), now = 5.0
        _ = looks(&w, "", now)
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
        w.received("t", composed: false)
        w.keyEnded(.rawText, letter: true, now: now)
        now += 0.15
        _ = looks(&w, "", now)
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
        XCTAssertNotNil(w.probeWanted("o", eager: false, bothWays: true, now: now))
        w.received("o", composed: true)
        w.keyEnded(.rawText, letter: true, now: now)
        w.probeCommitted()
        var asked = 0                                   // chữ ấy mất ngay giữa hai câu hỏi của cùng một lần xem
        _ = w.looksLikeXterm(caret: 1, now: now + 0.035) { _, _ in
            asked += 1
            return asked == 1 ? "o" : nil
        }
        _ = w.read(head: "o")
        _ = w.read(head: nil, caretAhead: false)
        now += 0.075
        _ = looks(&w, "", now)
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
        XCTAssertFalse(w.wiped)
        XCTAssertTrue(w.latched)
    }

    /// xterm.js ở Firefox: "D" gõ ngay sau ⏎ còn đứng đầu ô, thứ bộ gõ đưa sau nó cũng còn, mà "ươ" gõ ở giữa thì không có: ô không giữ chữ, khỏi chờ nửa giây.
    func testCapitalAtTheStartProvesTheTerminalRightAfterEnter() {
        var w = GeckoSwallowWatch(), now = 5.0
        _ = looks(&w, "", now)
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
        w.lineEnded()
        w.keyEnded(.lineEnd, now: now)
        now += 0.08
        var field = ""
        for ch in "Du" {
            _ = looks(&w, field, now)
            w.keyBegan(cacheEmpty: field.isEmpty, caretAhead: false, now: now)
            w.received(String(ch), composed: false)
            w.keyEnded(.rawText, letter: true, now: now)
            if ch == "D" { field = "D" }
            now += 0.08
        }
        XCTAssertFalse(looks(&w, field, now))
        w.keyBegan(cacheEmpty: false, now: now)
        w.replacedBothWays(at: 1, length: 1, marks: "x\u{7f}\u{7f}", with: "ư")
        w.keyEnded(.keepsFocus, now: now)
        now += 0.08
        w.received(" ", composed: false)
        XCTAssertTrue(looks(&w, "D ", now))
        XCTAssertTrue(w.latched)
    }

    /// Một phím đi thẳng ở Firefox; `field`: thứ trang đã báo lúc phím tới.
    private func press(_ w: inout GeckoSwallowWatch, _ ch: String, field: String, _ now: Double) {
        let xterm = looks(&w, field, now)
        w.keyBegan(cacheEmpty: xterm || field.isEmpty, ownAlone: !xterm && w.echoes(field), caretAhead: false, now: now)
        if xterm { w.typesIntoXterm() }
        w.received(ch, composed: false)
        w.keyEnded(.rawText, letter: ch.first!.isLetter, now: now)
    }

    /// Ô chat Firefox trên trang rất chậm: chữ cái của lần dò vừa hiện ra trong ô thì con trỏ cũng dời theo nó. "Con trỏ dời mà ô vẫn trống" không dùng được ở đây — ô
    /// thường từng bị coi là terminal và nhận ký tự xoá ("Ăn", ⏎, "DDeer beeps ").
    func testCaretMovingWithTheProbeLetterIsNoTerminal() {
        for shown in ["", "D"] {
            var w = GeckoSwallowWatch(), now = 5.0
            _ = looks(&w, "", now)
            w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
            XCTAssertNil(w.caretSeen(x: 100, y: 10, height: 16, empty: true, now: now))
            w.received("D", composed: true)
            w.keyEnded(.rawText, letter: true, now: now)
            w.interrupted()                             // (chữ ấy là chữ của bộ gõ, trang chưa báo gì)
            now += 0.1
            w.keyBegan(cacheEmpty: shown.isEmpty, ownAlone: !shown.isEmpty, caretAhead: false, now: now)
            _ = w.caretSeen(x: 109, y: 10, height: 16, empty: true, now: now)
            let verdict = w.caretSeen(x: 109, y: 10, height: 16, empty: true, now: now + 0.03)
            XCTAssertEqual(verdict == .swallow, shown.isEmpty, "trong ô: \(shown.debugDescription)")
            XCTAssertEqual(w.latched, shown.isEmpty)
        }
    }

    /// Trang chậm đến mức sổ của bộ gõ không còn khớp với gì trong ô: một chữ thường gõ thẳng mà hiện ra vẫn đủ để biết ô giữ chữ.
    func testAPlainLetterInTheFieldProvesItKeepsText() {
        var w = GeckoSwallowWatch(), now = 5.0
        for ch in ["o", "w"] {
            press(&w, ch, field: "", now)
            now += 0.1
        }
        w.replacedBothWays(at: 5, length: 2, marks: "x\u{7f}\u{7f}\u{7f}", with: "ơ")         // (chỗ sửa không còn khớp với sổ)
        press(&w, "n", field: "", now)
        XCTAssertFalse(looks(&w, "ơ", now + 0.1))       // chữ của bộ gõ: chưa nói lên gì
        XCTAssertTrue(w.undecided)
        XCTAssertFalse(looks(&w, "ơn", now + 0.2))
        XCTAssertTrue(w.lettersSeen)
        XCTAssertFalse(w.latched)
    }

    /// Gõ vài chữ lúc trang đang tải, trang khởi động xong tự xoá trắng ô (Firefox không cho thấy gì cả), nghỉ tay rồi gõ tiếp: ô chỉ có chữ hoa và dấu cách của phần
    /// gõ tiếp là vì các chữ trước đã bị xoá, không phải vì nó là terminal. Ô thật là terminal thì chữ gõ SAU lúc nghỉ cũng thiếu.
    func testLettersLostInAPauseAreNoEvidence() {
        for terminal in [false, true] {
            var w = GeckoSwallowWatch(), now = 5.0
            for ch in ["a", "n"] {
                press(&w, ch, field: "", now)
                now += 0.1
            }
            now += 1
            press(&w, "A", field: "", now)
            press(&w, " ", field: "A", now + 0.1)
            press(&w, "b", field: "A ", now + 0.2)
            XCTAssertFalse(w.latched, "terminal \(terminal)")
            press(&w, " ", field: terminal ? "A " : "A b", now + 0.3)
            press(&w, "c", field: terminal ? "A  " : "A b ", now + 0.4)
            XCTAssertEqual(w.keepsSome, terminal)
            XCTAssertEqual(w.lettersSeen, !terminal)
        }
    }

    /// Còn sót ký tự xoá trong một ô thường của trang rất chậm: dọn khi mọi chữ đã đứng yên, không dọn theo vị trí lúc trang còn đang nhận dần (từng làm con trỏ
    /// nhảy vào giữa câu).
    func testStraysAreCleanedOnlyOnceTheTextIsStill() {
        var w = GeckoSwallowWatch(), now = 5.0
        press(&w, "d", field: "", now)
        w.replacedBothWays(at: 0, length: 1, marks: "x\u{7f}\u{7f}", with: "đ")
        func litter(_ text: String, _ now: Double) -> String? {
            let units = Array(text.utf16)
            return w.litter(caret: units.count, now: now) { at, count in
                at >= 0 && at + count <= units.count ? String(decoding: units[at..<(at + count)], as: UTF16.self) : nil
            }
        }
        var text = "dx\u{7f}\u{7f}đ"
        for ch in "ang hieu" {                           // trang nhận dần, 150 ms một chữ
            XCTAssertNil(litter(text, now))
            text.append(ch)
            now += 0.15
        }
        XCTAssertNil(litter(text, now))
        XCTAssertNil(litter(text, now + 0.2))
        XCTAssertEqual(litter(text, now + 0.4), text)
    }

    /// xterm.js để lại trong ô nhập ẩn cả chữ vừa DÁN (nó không chặn việc dán của trình duyệt), mà chữ dán thì có đủ mọi chữ cái đã gõ. Đó không phải là chữ gõ thẳng nằm lại:
    /// tưởng vậy thì terminal bị gõ như ô thường tới hết phiên.
    func testPastedTextIsNotTypedText() {
        for known in [false, true] {
            var w = GeckoSwallowWatch(), now = 5.0
            var field = ""
            for ch in "ab n" {                           // xterm.js chỉ giữ dấu cách
                press(&w, String(ch), field: field, now)
                if ch == " " { field = " " }
                now += 0.1
            }
            if known {
                XCTAssertTrue(looks(&w, field, now))
                w.typesIntoXterm()
            }
            w.keyBegan(cacheEmpty: known, now: now)
            w.changedOtherwise()                        // ⌘V
            w.keyEnded(.other, now: now)
            now += 0.1
            for (i, ch) in "nabc".enumerated() {
                if i == 1 { field += "ab ban" }         // (trang báo chữ dán muộn một phím)
                press(&w, String(ch), field: field, now)
                XCTAssertFalse(w.lettersSeen, "đã biết là xterm.js: \(known), \(ch)")
                now += 0.1
            }
            if known { XCTAssertTrue(w.keepsSome) }
        }
    }

    /// fx.sh ở Zen: chữ cái soạn hộ trùng với chữ ĐẦU của dòng ("nha65n") và hiện ra một mình trong ô một nhịp trước khi trang xoá nó — trông như chữ đầu dòng của một ô
    /// thường chậm.
    func testTheProbeLetterMayBeTheFirstLetterOfTheLine() {
        var w = GeckoSwallowWatch(), now = 5.0
        for ch in ["n", "h", "a"] {
            press(&w, ch, field: "", now)
            now += 0.1
        }
        w.replacedBothWays(at: 2, length: 1, marks: "x\u{7f}\u{7f}", with: "ậ")
        now += 0.1
        _ = looks(&w, "", now)
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
        XCTAssertNotNil(w.probeWanted("n", eager: false, bothWays: true, now: now))
        w.received("n", composed: true)
        w.keyEnded(.rawText, letter: true, now: now)
        w.probeCommitted()
        XCTAssertFalse(looks(&w, "n", now + 0.03))
        XCTAssertFalse(w.lettersSeen)
        XCTAssertNil(w.read(head: "n"))
        XCTAssertEqual(w.read(head: nil, caretAhead: false), .swallow)
    }

    /// Phím dấu tới lúc chữ cái của lần dò còn đang soạn thì bị giữ lại một nhịp: nó chưa đưa gì vào ô, nên ô trống lại ở phím sau vẫn là bằng chứng ("xaaus" ở fx.sh từng ra
    /// "xâuấu").
    func testAHeldMarkKeyKeepsTheEvidence() {
        for held in [true, false] {
            var w = GeckoSwallowWatch(), now = 5.0
            press(&w, "x", field: "", now)
            now += 0.1
            w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
            XCTAssertNotNil(w.probeWanted("u", eager: false, bothWays: true, now: now))
            w.received("u", composed: true)
            w.keyEnded(.rawText, letter: true, now: now)
            now += 0.06
            w.keyBeganDuringProbe(head: "u", caretAhead: nil, now: now)
            w.keyEnded(.keepsFocus, letter: true, held: held, now: now)
            now += 0.06
            XCTAssertEqual(w.keyBegan(cacheEmpty: true, caretAhead: false, now: now) == .swallow, held)
        }
    }

    /// Trang đứng hình ngay ở ⏎, mấy chữ gõ sau đó chưa tới lượt: nửa giây trôi qua mà ô còn trống thì CHƯA phải là trang đã nhận hết — chữ hoa gõ sau ⏎ thì loại ô nào
    /// cũng phải cho thấy.
    func testFrozenPageAfterEnterHasNotTakenAnything() {
        var w = GeckoSwallowWatch(), now = 5.0
        press(&w, "a", field: "", now)
        now += 0.1
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
        w.lineEnded()
        w.keyEnded(.lineEnd, now: now)
        for ch in ["N", "h", "e", " ", "S", "a"] {
            now += 0.12
            press(&w, ch, field: "", now)
        }
        XCTAssertFalse(looks(&w, "N", now + 0.1))        // trang bắt đầu báo: mới có chữ N
        XCTAssertFalse(w.lettersSeen)
        XCTAssertTrue(looks(&w, "N ", now + 0.12))       // có dấu cách gõ sau mà thiếu "he": xterm.js
    }

    /// Chromium: phím dấu bị giữ lại vì trang chưa trả lời, rồi được đưa vào ô nguyên văn vì con trỏ trên màn hình trông như của terminal ("u", rồi "7" + "2"). Trang chỉ báo
    /// đúng chuỗi ấy mà thiếu "u" gõ trước nó: ô nuốt phím. Có đủ "u72" thì là ô thường. Không có phím nào bị giữ thì chuỗi của chính bộ gõ không nói lên gì.
    func testReleasedMarkKeyTellsATerminalFromAField() {
        for (shown, released, terminal) in [("72", true, true), ("u72", true, false), ("72", false, false)] {
            var k = Keys()
            k.begin()
            k.c.guess("u")
            k.w.keyEnded(inserted: "u")
            k.begin(settled: false)
            k.w.keyEnded(inserted: nil, transparent: true, passed: false)          // "7": giữ lại
            k.begin(settled: false)
            if released { k.w.releasesHeldKey() }
            k.w.keyEnded(inserted: "72", parts: ["7", "2"], passed: false)
            k.c.report(shown)
            k.begin()
            XCTAssertEqual(k.w.swallowed, terminal, "trang báo \(shown), thả phím: \(released)")
        }
    }

    /// Như trên, tay ngừng ngay sau phím dấu ("a5"): phím ấy được đưa vào ngoài lúc xử lý phím.
    func testMarkKeyReleasedAfterThePauseTellsToo() {
        for (shown, terminal) in [("5", true), ("a5", false)] {
            var k = Keys()
            k.begin()
            k.c.guess("a")
            k.w.keyEnded(inserted: "a")
            k.begin(settled: false)
            k.w.keyEnded(inserted: nil, transparent: true, passed: false)
            k.w.releasesHeldKey()
            k.w.insertedBetweenKeys("5")
            k.c.report(shown)
            k.now += 0.1
            k.w.settled(at: k.now - 0.05)
            let cache = k.c
            XCTAssertEqual(k.w.recheck(caret: k.c.caret, now: k.now) { cache.read($0, $1) }, terminal, "trang báo \(shown)")
        }
    }

    /// Trang rất chậm tự xoá trắng ô đúng lúc một lần sửa đúng cả hai khả năng còn trên đường tới: ô trống lại (`wiped`) rồi lần sửa ấy mới tới, phần dọn theo vị trí của nó
    /// trượt. Vẫn phải canh để dọn, dù cả chục giây sau trang mới xử lý tới.
    func testStraysAreStillWatchedForAfterThePageClearsItself() {
        var w = GeckoSwallowWatch(), now = 5.0
        press(&w, "a", field: "", now)
        press(&w, "n", field: "a", now + 0.1)
        XCTAssertTrue(w.lettersSeen)                     // ô thường, đang chậm một phím
        w.replacedBothWays(at: 0, length: 2, marks: "x\u{7f}\u{7f}\u{7f}", with: "án")
        now += 0.3
        _ = looks(&w, "", now)
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
        XCTAssertTrue(w.wiped)
        XCTAssertTrue(w.mayLitter(now: now + 9))
        let text = "x\u{7f}\u{7f}\u{7f}án", units = Array(text.utf16)
        func litter(_ now: Double) -> String? {
            w.litter(caret: units.count, now: now) { at, count in
                at >= 0 && at + count <= units.count ? String(decoding: units[at..<(at + count)], as: UTF16.self) : nil
            }
        }
        XCTAssertNil(litter(now + 9))
        XCTAssertTrue(w.seesLitter)
        XCTAssertEqual(litter(now + 9.5), text)
        XCTAssertFalse(w.seesLitter)
    }

    /// "Ừ" mở đầu một dòng lệnh ở xterm.js (Chromium): ô nhập ẩn giữ chữ "U" y như một ô thường. Phím dấu bị giữ lại mà con trỏ vẫn đi thêm một ô — trang đã in nó: từ đó là
    /// terminal, và còn là vậy ở phím sau; ô đã cho thấy nó giữ chữ thường thì dấu hiệu ấy không đổi được gì.
    func testCaretMovingUnderAHeldKeyProvesTheTerminal() {
        for plain in [false, true] {
            var k = Keys()
            k.begin()
            for ch in plain ? "nhU" : "U" {
                k.c.report(k.c.text + String(ch))
                k.w.keyEnded(inserted: String(ch))
                k.begin()
            }
            XCTAssertEqual(k.w.keepsText, plain)
            XCTAssertNotEqual(k.w.verdict(typedBefore: true, caretUnmoved: false), true)
            k.w.keyEnded(inserted: nil, transparent: true, passed: false)          // "7": giữ lại
            k.w.pagePrintedHeldKey()
            XCTAssertEqual(k.w.provenNow, !plain)
            k.begin()
            XCTAssertEqual(k.w.provenNow, !plain)
        }
    }

    /// Trang đứng hình, chưa biết ô là gì: ở nhịp thường phím dấu được giữ lại chờ trang. Các phím tới dồn một cục thì không giữ — chưa chữ nào của chúng hiện ra, mà
    /// terminal vẽ trong trang thì in cả phím bị giữ ("cooong").
    func testNoKeyIsHeldWhileKeysArriveInABurst() {
        final class FrozenPage: TextClient {
            var units: [UInt16] = [], now = 10.0
            let session = Session()
            func selectedRange() -> (location: Int, length: Int)? { (units.count, 0) }
            func text(location: Int, length: Int) -> String? {
                location >= 0 && location + length <= units.count ? String(decoding: units[location..<location + length], as: UTF16.self) : nil
            }
            func replaceText(location: Int, length: Int, with s: String) { units.replaceSubrange(location..<location + length, with: Array(s.utf16)) }
            func insertText(_ s: String) { units += Array(s.utf16) }
            func setMarkedText(_ text: String) {}
            func replaceViaMarkedText(location: Int, length: Int, with text: String) {}
            func schedule(after delay: Double, _ work: @escaping () -> Void) {}
            func currentTime() -> Double { now }
            func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? { atWordStart ? nil : false }
            func webMayEatKeys(typedBefore: Bool) -> Bool { true }
            var webAnswersLate: Bool { true }
            func type(_ keys: String, ms: Double, waited: Double, _ options: EngineOptions) {
                for k in keys {
                    now += ms / 1000
                    session.keyPressedAt = now - waited
                    if !session.handle(.char(k), self, options: options, forceMarked: false, web: true, webTerminalStyle: .inlineKeyed) { insertText(String(k)) }
                }
            }
        }
        for (method, keys) in [(InputMethod.telex, "coo"), (.vni, "co6")] {
            // (Phím bấm đã lâu mới tới cũng vậy, dù phím trước cách nó cả nhịp: các phím sau đang đợi ngay sau nó — "O77i Ơi".)
            for (ms, waited, held) in [(2.0, 0.0, false), (12, 0, false), (60, 0.003, true), (60, 0.05, false), (150, 0.12, false)] {
                let p = FrozenPage()
                p.session.webTerminalStrict = true
                var options = EngineOptions()
                options.method = method
                p.type(keys, ms: ms, waited: waited, options)
                XCTAssertEqual(p.session.webHoldsMark, held, "\(keys) \(ms) \(waited)")
            }
        }
    }

    /// fx.sh ở Chromium: "e" tới đúng lúc bộ gõ đang chèn lần sửa của từ trước nên đi chung một chuỗi với nó và hiện trong ô nhập ẩn. "em" nằm đúng thứ tự sau một chuỗi như vậy
    /// chưa phải là ô giữ chữ; thêm một chữ nữa mà vẫn đúng thứ tự thì là ô giữ chữ thật.
    func testLetterThatTravelledWithOurChunkIsNoProof() {
        var k = Keys()
        k.begin()
        for ch in "nhe" {
            k.c.guess(String(ch))
            k.w.keyEnded(inserted: String(ch))
            k.begin()
        }
        XCTAssertTrue(k.w.provenNow)                                    // cặp ngược: terminal
        let chunk = "x\u{7f}\u{7f}é "
        k.w.insertedBetweenKeys(chunk)
        k.w.keyEnded(inserted: "e")
        k.c.report(chunk + "e")
        k.begin()
        k.c.report(chunk + "em")                                        // ("m" chỉ là chữ trình duyệt đoán)
        k.w.keyEnded(inserted: "m")
        k.begin()
        XCTAssertFalse(k.w.keepsText)
        k.c.report(chunk + "emo")
        k.w.keyEnded(inserted: "o")
        k.begin()
        XCTAssertTrue(k.w.keepsText)
    }
}
