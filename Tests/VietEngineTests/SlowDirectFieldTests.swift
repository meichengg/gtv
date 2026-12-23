import Foundation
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
    /// WebKit thật: phím đầu hàng đã sang tới trang rồi, nên câu hỏi chờ trang xử lý xong nó mới được trả lời (cả bộ gõ đứng chờ theo), và lần thay vào
    /// ô sau nó; các phím còn lại xếp hàng thì lần thay vượt trước. false: câu hỏi được trả lời ngay, lần thay vượt trước mọi phím.
    var waits = false
    /// contenteditable: dấu cách cuối dòng là dấu cách không ngắt.
    var nbsp = false
    /// Trình soạn kiểu Slate đang rỗng: một ký tự giữ chỗ, chữ đầu tiên thay nó.
    var placeholder = false { didSet { if placeholder { units = [0xFEFF]; caret = 1 } } }
    /// Ô chat: ⏎ gửi tin rồi trang xoá trắng ô sau chừng này (nil: ⏎ xuống dòng). `hidesReturn`: ứng dụng nhận ⏎ trước bộ gõ (Telegram).
    var clearsAfter: Double?
    var hidesReturn = false
    var sent: [String] = []
    private var clearAt: Double?
    var now = 0.0
    let session = Session()
    var options = EngineOptions()
    private var queue: [(due: Double, key: Character?)] = []          // nil: ⌫
    private var timers: [(at: Double, work: () -> Void)] = []
    var questions = 0, edits = 0
    /// Lần thay của bộ gõ tới lúc còn phím xếp hàng.
    var overtakes = 0

    var text: String { String(decoding: units, as: UTF16.self).replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\u{feff}", with: "") }

    func selectedRange() -> (location: Int, length: Int)? { questions += 1; wait(); return (caret, 0) }
    func text(location: Int, length: Int) -> String? {
        wait()
        guard location >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with s: String) {
        wait()
        guard location >= 0, location + length <= units.count else { return XCTFail("thay ra ngoài ô") }
        edits += 1
        overtakes += queue.isEmpty ? 0 : 1
        units.replaceSubrange(location..<location + length, with: Array(s.utf16))
        caret = location + s.utf16.count
        settle()
    }
    func insertText(_ s: String) {
        wait()
        edits += 1
        overtakes += queue.isEmpty ? 0 : 1
        put(s)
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
    private func clear() {
        guard let at = clearAt, at <= now + 1e-9 else { return }
        clearAt = nil
        sent.append(text)
        units = placeholder ? [0xFEFF] : []
        caret = units.count
    }
    /// Mọi tin đã gửi, rồi chữ còn trong ô.
    var all: String { (sent + [text]).joined(separator: "⏎") }

    private func deliver(only limit: Int = .max) {
        clear()
        var left = limit
        while left > 0, let first = queue.first, max(first.due, stalledUntil) <= now + 1e-9 {
            left -= 1
            clear()
            queue.removeFirst()
            switch first.key {
            case nil: if caret > 0 { units.remove(at: caret - 1); caret -= 1; settle() }
            case Session.leftArrow?: caret = max(0, caret - 1)
            case Session.rightArrow?: caret = min(units.count, caret + 1)
            case "\r"?:
                guard let wait = clearsAfter else { put("\n"); break }
                clearAt = now + wait
                clear()
            case let ch?: put(String(ch))
            }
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

    /// Đo: máy khựng từng lúc, gõ liền tay ở nhịp thường — bao nhiêu từ còn sai khi đã dừng tay.
    func testMeasureStalledDirectField() {
        for mode in Mode.allCases {
            for stall in [0.0, 0.05, 0.1, 0.2, 0.4, 0.8] {
                var total = 0, wrong = 0
                var samples: [String] = []
                for seed in 0..<400 {
                    let (got, want, _) = Self.session(seed, stall: stall, mode)
                    total += want.count
                    let bad = got.count == want.count ? zip(got, want).filter { $0 != $1 }.count : want.count
                    wrong += bad
                    if bad > 0, samples.count < 6 { samples.append("\(got.joined(separator: " ")) ≠ \(want.joined(separator: " "))") }
                }
                print("\(mode) khựng \(Int(stall * 1000)) ms: \(wrong)/\(total) từ sai; \(samples)")
            }
        }
    }

    /// Cùng một chuỗi phím, gõ lúc máy êm và gõ lúc máy khựng: chữ trong ô phải như nhau. Có cả ⌫, mũi tên, ⏎ và dấu câu.
    func testStalledFuzz() {
        for mode in Mode.allCases {
            for stall in [0.1, 0.3, 0.8] {
                var runs = 0, wrong = 0, garbage = 0
                var samples: [String] = []
                for seed in 0..<Self.fuzzRuns {
                    var dice = Dice(state: UInt64(seed) &* 104729 &+ UInt64(stall * 1000))
                    let telex = seed % 2 == 0
                    let keys = Self.randomKeys(&dice, telex: telex)
                    let calm = Self.play(keys, telex: telex, nbsp: seed % 3 == 0, stall: 0, mode, &dice)
                    let slow = Self.play(keys, telex: telex, nbsp: seed % 3 == 0, stall: stall, mode, &dice)
                    runs += 1
                    guard calm.text != slow.text else { continue }
                    wrong += 1
                    let raw = String(keys.map { $0 ?? "⌫" })
                    // Chữ còn nguyên văn thì vẫn là các phím đã gõ; khác thế là sửa nhầm.
                    let kept = slow.text.filter { !$0.isWhitespace }.count >= calm.text.filter { !$0.isWhitespace }.count
                    if !kept { garbage += 1 }
                    if samples.count < 5 { samples.append("\(seed) \(raw.debugDescription): \(slow.text.debugDescription) ≠ \(calm.text.debugDescription)") }
                }
                print("\(mode) khựng \(Int(stall * 1000)) ms: khác lúc máy êm \(wrong)/\(runs), mất chữ \(garbage)")
                samples.forEach { print("     " + $0) }
            }
        }
    }
    private static let fuzzRuns = 1500

    func testDumpFuzz() {
        guard let n = ProcessInfo.processInfo.environment["DUMP"].flatMap(Int.init) else { return }
        for mode in Mode.allCases {
            for stall in [0.0, 0.05, 0.1, 0.3, 0.8] {
                for seed in 100_000..<100_000 + n {
                    var dice = Dice(state: UInt64(seed) &* 104729 &+ UInt64(stall * 1000))
                    let keys = Self.randomKeys(&dice, telex: seed % 2 == 0)
                    let chat = seed / 7 % 5, pace = [0.06, 0.03, 0.012][seed / 35 % 3]
                    // (Mốc: cùng chuỗi phím, gõ thong thả trong một ô không bao giờ chậm.)
                    let calm = Self.play(keys, telex: seed % 2 == 0, nbsp: seed % 3 == 0, stall: 0, mode, &dice, chat: chat, pace: 0.2)
                    let slow = Self.play(keys, telex: seed % 2 == 0, nbsp: seed % 3 == 0, stall: stall, mode, &dice, chat: chat, pace: pace)
                    print("\(mode)|\(stall)|\(seed)|\(calm.all == slow.all ? 1 : 0)|\(String(keys.map { $0 ?? "⌫" }).debugDescription)|\(slow.all.debugDescription)|\(calm.all.debugDescription)|\(chat)|\(pace)")
                }
            }
        }
    }

    func testDebugEngine() {
        for (keys, copyAt) in [("ngunh⌫⌫w", 5), ("ngunh⌫⌫w", 6), ("ngunh⌫⌫w", 7), ("userhn⌫⌫ ", 6), ("tuyeetn⌫j", 7), ("ddooin⌫s", 6)] {
            var e = Engine()
            e.options.method = .telex
            let calm = Engine(options: e.options)
            for (i, k) in keys.enumerated() {
                if i == copyAt { let n = Engine(); n.become(e); e = n }
                for x in [e, calm] { if k == "⌫" { _ = x.backspace() } else { _ = x.process(k) } }
            }
            print(keys, copyAt, e.displayed, calm.displayed, e.finishWord().text, calm.finishWord().text)
        }
    }

    func testDebugFuzz() {
        let env = ProcessInfo.processInfo.environment
        guard let seed = env["SEED"].flatMap(Int.init), let stall = env["STALL"].flatMap(Double.init) else { return }
        let mode: Mode = env["MODE"] == "queued" ? .queued : env["MODE"] == "waiting" ? .waiting : .burst
        var dice = Dice(state: UInt64(seed) &* 104729 &+ UInt64(stall * 1000))
        let keys = Self.randomKeys(&dice, telex: seed % 2 == 0)
        let chat = seed >= 100_000 ? seed / 7 % 5 : 0, pace = seed >= 100_000 ? [0.06, 0.03, 0.012][seed / 35 % 3] : 0.06
        _ = Self.play(keys, telex: seed % 2 == 0, nbsp: seed % 3 == 0, stall: 0, mode, &dice, chat: chat, pace: seed >= 100_000 ? 0.2 : 0.06)
        let f = Self.play(keys, telex: seed % 2 == 0, nbsp: seed % 3 == 0, stall: stall, mode, &dice, chat: chat, pace: pace, loud: true)
        print("chat \(chat) nhịp \(pace): \(f.all.debugDescription)")
    }

    /// Gõ như người thật: chữ gõ nhầm thì xoá rồi gõ lại đúng (có khi xoá cả dấu cách), từ nào cũng rời nhau, ⏎ xuống dòng.
    private static func randomKeys(_ dice: inout Dice, telex: Bool) -> [Character?] {
        var keys: [Character?] = []
        for _ in 0..<(4 + Int(dice.next() % 5)) {
            let w = words[Int(dice.next() % UInt64(words.count))]
            let raw = Array(telex ? w.telex : w.vni)
            for (i, ch) in raw.enumerated() {
                keys.append(ch)
                if dice.next() % 18 == 0 {
                    for _ in 0...Int(dice.next() % 2) { keys.append("nhmkc".randomElement(using: &dice)) }
                    let typos = keys.reversed().prefix(while: { $0 != nil && "nhmkc".contains($0!) && $0 != raw[i] }).count
                    keys += Array(repeating: nil, count: typos)
                }
            }
            switch dice.next() % 12 {
            case 0: keys += [" ", nil, " "]
            case 1: keys += [",", " "]
            case 2: keys += ["\r"]
            case 3: keys += [" ", Session.leftArrow, Session.rightArrow]
            case 4: keys += [".", " "]
            default: keys += [" "]
            }
        }
        return keys
    }

    /// Kiểu ô: 0: ⏎ xuống dòng; 1: ô chat xoá ngay; 2: ô chat trang xoá sau 30 ms; 3: như 1 mà bộ gõ không thấy ⏎; 4: trình soạn Slate (có ký tự giữ chỗ).
    private static func play(_ keys: [Character?], telex: Bool, nbsp: Bool, stall: Double, _ mode: Mode, _ dice: inout Dice, chat: Int = 0, pace: Double = 0.06,
                             loud: Bool = false) -> QueuedField {
        let f = QueuedField()
        f.clearsAfter = chat == 0 ? nil : chat == 2 ? 0.03 : 0
        f.hidesReturn = chat == 3
        f.placeholder = chat == 4
        f.options.method = telex ? .telex : .vni
        f.nbsp = nbsp
        f.waits = mode == .waiting
        if loud { f.session.log = { print("   \(Int(f.now * 1000)) \($0)") } }
        // (Từ đầu tiên lúc máy êm: ô phải từng báo con trỏ thật.)
        f.type("ok ", every: 0.1)
        var at = f.now, held = 0.0
        for k in keys {
            at += pace * (1 + Double(dice.next() % 150) / 100)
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
            if loud { print("  \(Int(f.now * 1000)) phím \(k.map { String($0).debugDescription } ?? "⌫") → \(f.text.debugDescription)\(hit ? " khựng \(Int(length * 1000))" : "")") }
        }
        f.finish()
        return f
    }

    /// `queued`: trang khựng, bộ gõ vẫn chạy và được trả lời ngay từ thứ ô đang có. `waiting`: câu hỏi chờ trang (`waits`). `burst`: cả máy khựng, các
    /// phím gõ trong lúc ấy tới bộ gõ dồn một cục, và phím nào cũng vào ô muộn.
    enum Mode: CaseIterable { case queued, waiting, burst }

    private static func session(_ seed: Int, stall: Double, _ mode: Mode, loud: Bool = false) -> (got: [String], want: [String], field: QueuedField) {
        var dice = Dice(state: UInt64(seed) &* 7919 &+ UInt64(stall * 1000))
        let f = QueuedField(), telex = seed % 2 == 0
        f.options.method = telex ? .telex : .vni
        f.nbsp = seed % 3 == 0
        f.waits = mode == .waiting
        var want: [String] = [], at = 0.0, held = 0.0
        if loud { f.session.log = { print("   \(Int(f.now * 1000)) \($0)") } }
        for _ in 0..<8 {
            let w = words[Int(dice.next() % UInt64(words.count))]
            for k in (telex ? w.telex : w.vni) + " " {
                at += 0.06 + Double(dice.next() % 90) / 1000
                if mode == .burst { f.delay = 0.003 + Double(dice.next() % 40) / 1000 }
                f.press(k, at: mode == .burst ? max(at, held) : at)
                if mode == .burst, f.now <= held + 0.05 { held += 0.001 }
                if loud { print("  \(Int(f.now * 1000)) phím \(k) → \(f.text)") }
                if mode == .burst {
                    if stall > 0, dice.next() % 12 == 0 { held = f.now + stall * (0.5 + Double(dice.next() % 100) / 100); if loud { print("  khựng tới \(Int(held * 1000))") } }
                } else if stall > 0, dice.next() % 12 == 0 { f.stalledUntil = f.now + stall * (0.5 + Double(dice.next() % 100) / 100); if loud { print("  khựng tới \(Int(f.stalledUntil * 1000))") } }
            }
            want.append(w.ideal)
        }
        f.finish()
        return (f.text.split(separator: " ").map(String.init), want, f)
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
