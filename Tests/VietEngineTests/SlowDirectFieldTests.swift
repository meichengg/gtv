import XCTest
@testable import VietEngine

/// Ô gõ trực tiếp của một ứng dụng nhiều tiến trình (trang trong Safari, WKWebView) lúc máy bận: phím đi thẳng xếp hàng, vào ô muộn hơn; câu hỏi của bộ gõ
/// được trả lời ngay từ thứ ô đang có, và lần thay của bộ gõ cũng vào ngay — trước cả các phím còn xếp hàng.
final class QueuedField: TextClient {
    var units: [UInt16] = []
    var caret = 0
    /// Phím vào ô sau chừng này; máy khựng thì chưa vào trước `stalledUntil`.
    var delay = 0.002
    var stalledUntil = 0.0
    /// Phím đầu hàng đã sang tới trang rồi: câu hỏi chờ trang xử lý xong nó mới được trả lời (cả bộ gõ đứng chờ theo), và lần thay vào ô sau nó; các phím
    /// còn lại xếp hàng thì lần thay vượt trước.
    var waits = false
    /// contenteditable: dấu cách cuối dòng là dấu cách không ngắt.
    var nbsp = false
    /// Trình soạn kiểu Slate đang rỗng: một ký tự giữ chỗ, chữ đầu tiên thay nó.
    var placeholder = false { didSet { if placeholder { units = [0xFEFF]; caret = 1 } } }
    /// Ô chat: ⏎ gửi tin, ô trống lại (false: ⏎ xuống dòng). `hidesReturn`: ứng dụng nhận ⏎ trước bộ gõ (Telegram).
    var clears = false
    var hidesReturn = false
    var sent: [String] = []
    var now = 0.0
    let session = Session()
    var options = EngineOptions()
    var edits = 0
    /// Gọi ngay trong lần thay của bộ gõ; sau khi một phím vào ô.
    var onEdit: (() -> Void)?
    var onDeliver: (() -> Void)?
    private var queue: [(due: Double, key: Character?)] = []          // nil: ⌫
    private var timers: [(at: Double, work: () -> Void)] = []

    var text: String { String(decoding: units, as: UTF16.self).replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\u{feff}", with: "") }
    /// Mọi tin đã gửi, rồi chữ còn trong ô.
    var all: String { (sent + [text]).joined(separator: "⏎") }

    func selectedRange() -> (location: Int, length: Int)? { wait(); return (caret, 0) }
    func text(location: Int, length: Int) -> String? {
        wait()
        guard location >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with s: String) {
        wait()
        guard location >= 0, location + length <= units.count else { return XCTFail("thay ra ngoài ô") }
        edits += 1
        units.replaceSubrange(location..<location + length, with: Array(s.utf16))
        caret = location + s.utf16.count
        settle()
        onEdit?()
    }
    func insertText(_ s: String) {
        wait()
        edits += 1
        put(s)
        onEdit?()
    }
    func setMarkedText(_ text: String) { XCTFail("gõ trực tiếp: không gạch chân") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("không phải Qt") }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { timers.append((now + delay, work)) }
    func currentTime() -> Double { now }
    func pause(_ seconds: Double) { now += seconds; deliver() }

    private func wait() {
        guard waits, let first = queue.first else { return }
        now = max(now, first.due, stalledUntil)
        deliver(only: 1)
    }
    private func put(_ s: String) {
        if placeholder, units == [0xFEFF] { units = []; caret = 0 }
        units.insert(contentsOf: Array(s.utf16), at: caret)
        caret += s.utf16.count
        settle()
    }
    private func settle() {
        guard nbsp else { return }
        for i in units.indices where units[i] == 0xA0 || units[i] == 0x20 { units[i] = i == units.count - 1 ? 0xA0 : 0x20 }
    }
    private func deliver(only limit: Int = .max) {
        var left = limit
        while left > 0, let first = queue.first, max(first.due, stalledUntil) <= now + 1e-9 {
            left -= 1
            queue.removeFirst()
            switch first.key {
            case nil: if caret > 0 { units.remove(at: caret - 1); caret -= 1; settle() }
            case Session.leftArrow?: caret = max(0, caret - 1)
            case Session.rightArrow?: caret = min(units.count, caret + 1)
            case "\r"? where clears:
                sent.append(text)
                units = placeholder ? [0xFEFF] : []
                caret = units.count
            case "\r"?: put("\n")
            case let ch?: put(String(ch))
            }
            onDeliver?()
        }
    }
    func tick(_ seconds: Double) {
        for _ in 0..<max(0, Int((seconds * 1000).rounded())) {
            now += 0.001
            deliver()
            let due = timers.filter { $0.at <= now + 1e-9 }
            timers.removeAll { $0.at <= now + 1e-9 }
            due.forEach { $0.work() }
        }
    }
    func press(_ key: Character?) {
        if hidesReturn, key == "\r" { return queue.append((now + delay, key)) }
        let handled = session.handle(key.map { .char($0) } ?? .backspace, self, options: options, forceMarked: false)
        if !handled { queue.append((now + delay, key)) }
    }
    /// Phím tới lúc `at`: bộ gõ còn đang chờ trang trả lời thì xử lý ngay khi nó rảnh, các phím dồn lại nối đuôi nhau.
    func press(_ key: Character?, at: Double) {
        if at > now { tick(at - now) }
        press(key)
    }
    func type(_ keys: String, every: Double) {
        for k in keys {
            tick(every)
            press(k)
        }
    }
    func finish() { tick(3) }
}

final class SlowDirectFieldTests: XCTestCase {
    private static let words: [(vni: String, telex: String, ideal: String)] = [
        ("d9a38ng", "ddawngr", "đẳng"), ("ca61p", "caaps", "cấp"), ("tuye65t", "tuyeetj", "tuyệt"), ("d9o61i", "ddoois", "đối"), ("a1", "as", "á"),
        ("xin", "xin", "xin"), ("ngu7o7i2", "nguwowif", "người"), ("to6i", "tooi", "tôi"), ("la2", "laf", "là"), ("ba", "ba", "ba"), ("ba2", "baf", "bà"),
        ("vie65t", "vieetj", "việt"), ("nam", "nam", "nam"), ("cha2o", "chaof", "chào"), ("user", "user", "user"), ("thu7o7ng2", "thuwowngf", "thường"),
    ]

    /// Máy khựng từng lúc, gõ liền tay ở nhịp thường: dừng tay thì từ nào cũng đúng. (Tới 1.15.7: khựng 0,2 giây là một phần ba số từ nằm nguyên văn, và gõ
    /// càng liền tay càng nằm lâu.)
    func testWordsComeOutRightHoweverTheMachineStalls() {
        for mode in Mode.allCases {
            for stall in [0.0, 0.05, 0.1, 0.2, 0.4, 0.8] {
                for seed in 0..<100 {
                    var dice = Dice(state: UInt64(seed) &* 7919 &+ UInt64(stall * 1000))
                    var keys = "", want = ""
                    for _ in 0..<8 {
                        let w = Self.words[Int(dice.next() % UInt64(Self.words.count))]
                        keys += (seed % 2 == 0 ? w.telex : w.vni) + " "
                        want += w.ideal + " "
                    }
                    let f = Self.play(keys.map { $0 }, telex: seed % 2 == 0, nbsp: seed % 3 == 0, stall: stall, mode, &dice)
                    XCTAssertEqual(f.text, "ok " + want, "\(mode), khựng \(stall), \(seed): \(keys)")
                }
            }
        }
    }

    /// Cùng một chuỗi phím, gõ lúc máy êm và gõ lúc máy khựng, có ⌫ sửa chữ gõ nhầm, mũi tên, ⏎ và dấu câu: gần như luôn ra như nhau, và không bao giờ mất chữ,
    /// thừa chữ hay sửa nhầm từ bên cạnh — cùng lắm một từ còn nằm nguyên văn (⏎ tới ngay sau nó).
    func testStalledTypingMatchesCalmTyping() {
        for (mode, stall, share) in [(Mode.burst, 0.05, 0.0), (.burst, 0.1, 0.0), (.burst, 0.3, 0.01), (.burst, 0.8, 0.04), (.waiting, 0.3, 0.0), (.queued, 0.1, 0.01)] {
            for kind in [Chat.none, .clears, .placeholder] {
                var raw = 0
                let runs = 250
                for seed in 0..<runs {
                    var dice = Dice(state: UInt64(seed) &* 104729 &+ UInt64(stall * 1000))
                    let keys = Self.randomKeys(&dice, telex: false)
                    let calm = Self.play(keys, telex: false, nbsp: seed % 3 == 0, stall: 0, mode, &dice, chat: kind)
                    let slow = Self.play(keys, telex: false, nbsp: seed % 3 == 0, stall: stall, mode, &dice, chat: kind)
                    guard calm.all != slow.all else { continue }
                    raw += 1
                    XCTAssertEqual(Self.letters(slow.all), Self.letters(calm.all),
                                   "\(mode), \(kind), khựng \(stall), \(seed): \(String(keys.map { $0 ?? "⌫" }).debugDescription)")
                }
                XCTAssertTrue(Double(raw) <= share * Double(runs), "\(mode), \(kind), khựng \(stall): \(raw) / \(runs)")
            }
        }
    }

    /// Ô chat vừa gửi tin (tự xoá trắng) mà gõ tiếp ngay: từ đầu của tin sau có dấu — kể cả khi ứng dụng nhận ⏎ trước bộ gõ, hay trình soạn rỗng giữ một ký tự
    /// không hiện gì trước con trỏ.
    func testFirstWordRightAfterSending() {
        for kind in [Chat.clears, .hidesReturn, .placeholder] {
            for pace in [0.004, 0.012, 0.03, 0.08, 0.2] {
                for (keys, want) in [("ba\rd9a38ng ca61p ", "ba⏎đẳng cấp "), ("ba \ra1 ", "ba ⏎á "), ("d9o61i\ri1 ", "đối⏎í "), ("nam\rma2 ", "nam⏎mà ")] {
                    let f = QueuedField()
                    f.options.method = .vni
                    f.clears = true
                    f.hidesReturn = kind == .hidesReturn
                    f.placeholder = kind == .placeholder
                    f.type("ok ", every: 0.1)
                    f.tick(0.1)
                    f.type(keys, every: pace)
                    f.finish()
                    XCTAssertEqual(f.all, "ok " + want, "\(kind), \(pace)")
                }
            }
        }
    }

    /// Các phím tới dồn một cục, phím cuối là ⏎: từ được sửa xong rồi tin mới đi.
    func testReturnWaitsForTheWordBeforeIt() {
        let f = QueuedField()
        f.options.method = .vni
        f.clears = true
        f.type("ok ", every: 0.1)
        f.tick(0.1)
        f.delay = 0.02
        f.type("cha2o\r", every: 0.001)
        f.finish()
        XCTAssertEqual(f.all, "ok chào⏎")
    }

    /// ← → hay ⌫ gõ ngay trước từ còn đang trên đường: ô báo con trỏ lùi về trước đầu từ. Đó không phải người dùng dời con trỏ — đọc lại từ ở đó là bỏ mất chữ đầu
    /// ("d9ẳng") hay sửa vào từ bên cạnh ("bâ b").
    func testKeysBeforeTheWordAreStillOnTheirWay() {
        let left = String(Session.leftArrow), right = String(Session.rightArrow)
        for (first, keys, want) in [("ba ", left + right + "d9a38ng ", "ba đẳng "), ("cha2o. ", left + right + "ba2 ", "chào. bà ")] {
            for delay in [0.006, 0.015, 0.03] {
                let f = QueuedField()
                f.options.method = .vni
                f.type(first, every: 0.1)
                f.tick(0.1)
                f.delay = delay
                f.type(keys, every: 0.004)
                f.finish()
                XCTAssertEqual(f.text, want, "\(first)\(delay)")
            }
        }
        for delay in [0.006, 0.015, 0.03] {
            let f = QueuedField()
            f.options.method = .telex
            f.type("ba ", every: 0.1)
            f.tick(0.1)
            f.delay = delay
            f.press(nil)
            f.type(" ba as ", every: 0.004)
            f.finish()
            XCTAssertEqual(f.text, "ba ba á ", "\(delay)")
        }
    }

    /// Ô tự đổi các chữ đang nằm nguyên văn: không còn đúng là các phím đã gõ thì không đụng vào.
    func testRawTextIsLeftAloneWhenTheFieldChangedIt() {
        let f = QueuedField()
        f.options.method = .vni
        f.type("ok ", every: 0.1)
        f.tick(0.1)
        f.stalledUntil = f.now + 0.3
        f.onDeliver = { [unowned f] in
            if f.units.count == 4 { f.units[3] = UInt16(UInt8(ascii: "D")) }        // ứng dụng viết hoa chữ vừa gõ
        }
        f.type("d9a3", every: 0.02)
        let edits = f.edits
        f.finish()
        XCTAssertEqual(f.text, "ok D9a3")
        XCTAssertEqual(f.edits, edits)
    }

    /// Còn chữ nằm nguyên văn thì người dùng sang ô khác trong cùng trang (InputMethodKit chỉ yêu cầu chốt, không gắn lại): từ đầu ở ô mới có dấu ngay.
    func testOwedLettersDoNotFollowIntoAnotherField() {
        let f = QueuedField()
        f.options.method = .vni
        f.type("ok ", every: 0.1)
        f.tick(0.1)
        f.stalledUntil = f.now + 0.2
        f.onDeliver = { [unowned f] in if f.units.count == 4 { f.units[3] = UInt16(UInt8(ascii: "D")) } }
        f.type("d9a3", every: 0.02)
        f.session.commitRequested(f)
        f.type("8", every: 0.02)                            // (vừa gõ xong mà InputMethodKit gọi chốt: vẫn là từ ấy)
        f.tick(0.6)
        XCTAssertEqual(f.text, "ok D9a38")
        f.onDeliver = nil
        f.session.commitRequested(f)
        f.units = Array("mot hai ba ".utf16)
        f.caret = f.units.count
        f.type("d9", every: 0.05)
        XCTAssertEqual(f.text, "mot hai ba đ")
        f.type("a38ng ", every: 0.05)
        f.finish()
        XCTAssertEqual(f.text, "mot hai ba đẳng ")
    }

    /// Một phím tới ngay giữa lần sửa lại (InputMethodKit xử lý phím lồng trong lời gọi sang ứng dụng): nó gõ tiếp đúng từ ấy.
    func testKeyInsideTheRepairContinuesTheWord() {
        let f = QueuedField()
        f.options.method = .vni
        f.type("ok ", every: 0.1)
        f.tick(0.1)
        f.stalledUntil = f.now + 0.1
        f.type("d9a3", every: 0.01)
        f.onEdit = { [unowned f] in
            f.onEdit = nil
            f.press("8")
        }
        f.finish()
        f.type("ng ", every: 0.1)
        f.finish()
        XCTAssertEqual(f.text, "ok đẳng ")
    }

    // MARK: Mô phỏng

    /// `queued`: trang khựng, bộ gõ vẫn chạy và được trả lời ngay từ thứ ô đang có. `waiting`: câu hỏi chờ trang (`waits`). `burst`: cả máy khựng, các
    /// phím gõ trong lúc ấy tới bộ gõ dồn một cục, và phím nào cũng vào ô muộn.
    enum Mode: CaseIterable { case queued, waiting, burst }
    /// ⏎ xuống dòng; gửi tin; gửi tin mà bộ gõ không thấy ⏎ (Telegram); gửi tin ở trình soạn Slate, lúc rỗng có ký tự giữ chỗ (Dorion).
    enum Chat { case none, clears, hidesReturn, placeholder }

    /// Chữ cái gốc, bỏ dấu và chữ số (VNI).
    private static func letters(_ text: String) -> String {
        var out = ""
        for u in text.decomposedStringWithCanonicalMapping.unicodeScalars where !(0x300...0x36F).contains(u.value) && !(0x30...0x39).contains(u.value) {
            out.unicodeScalars.append(u == "đ" ? "d" : u)
        }
        return out
    }

    /// Gõ như người thật: chữ gõ nhầm thì xoá rồi gõ lại đúng (có khi xoá cả dấu cách), từ nào cũng rời nhau.
    private static func randomKeys(_ dice: inout Dice, telex: Bool) -> [Character?] {
        var keys: [Character?] = []
        for _ in 0..<(4 + Int(dice.next() % 5)) {
            let w = words[Int(dice.next() % UInt64(words.count))]
            for ch in telex ? w.telex : w.vni {
                keys.append(ch)
                if dice.next() % 18 == 0 {
                    let typos = 1 + Int(dice.next() % 2)
                    for _ in 0..<typos { keys.append("nhmkc".randomElement(using: &dice)) }
                    keys += Array(repeating: nil, count: typos)
                }
            }
            switch dice.next() % 12 {
            case 0: keys += [" ", nil, " "]
            case 1: keys += [",", " "]
            case 2: keys += ["\r"]
            case 3: keys += [" ", Session.leftArrow, Session.rightArrow]
            case 4: keys += [".", " "]
            case 5:                                         // xoá chữ cuối (đang mang dấu) rồi gõ lại nó
                keys += [nil] + (telex ? "is" : "i1").map { $0 } + [" "]
            default: keys += [" "]
            }
        }
        return keys
    }

    private static func play(_ keys: [Character?], telex: Bool, nbsp: Bool, stall: Double, _ mode: Mode, _ dice: inout Dice, chat: Chat = .none) -> QueuedField {
        let f = QueuedField()
        f.options.method = telex ? .telex : .vni
        f.nbsp = nbsp
        f.waits = mode == .waiting
        f.clears = chat != .none
        f.hidesReturn = chat == .hidesReturn
        f.placeholder = chat == .placeholder
        // (Từ đầu tiên lúc máy êm: ô phải từng báo con trỏ thật.)
        f.type("ok ", every: 0.1)
        var at = f.now, held = 0.0
        for k in keys {
            at += 0.06 + Double(dice.next() % 90) / 1000
            let hit = stall > 0 && dice.next() % 12 == 0, length = stall * (0.5 + Double(dice.next() % 100) / 100)
            if mode == .burst, stall > 0 {
                f.delay = 0.003 + Double(dice.next() % 40) / 1000
                f.press(k, at: max(at, held))
                if f.now <= held + 0.05 { held += 0.001 }
                if hit { held = f.now + length }
            } else {
                f.press(k, at: at)
                if hit { f.stalledUntil = f.now + length }
            }
        }
        f.finish()
        return f
    }
}

private struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
