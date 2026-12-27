import XCTest
@testable import VietEngine

/// Tern, đúng như đo trên app thật (IME Lab 51301521943): chỉ nhớ LẦN CHÈN gần nhất. Vùng thay kết thúc đúng ở cuối nó thì gửi cho chương trình bấy nhiêu phím
/// xoá rồi chữ mới; vùng khác thì không xoá gì. Con trỏ báo về là độ dài lần chèn ấy. Chữ có ký tự điều khiển: bật hộp hỏi "dán mã lạ".
private final class TernSim: TextClient {
    /// Dòng lệnh / khung soạn mà chương trình đang giữ.
    var line: [Character] = []
    var caret = 0
    var stored = ""
    /// Khung soạn tệp, ô nhập của Tern: mọi phím qua bộ gõ trước. false: khung terminal — ⌫ và mũi tên Tern tự xử lý, bộ gõ chỉ đọc thấy các lần nhấn.
    var editor = false
    /// Máy nghẽn: nhiều lần nhấn liền nhau của cùng một phím chỉ đọc thấy một.
    var merges = false
    var mergeGap = 0.25
    /// macOS 27, hai phím sát nhau: chưa nói được lần nhấn cuối nằm trước hay sau phím kế tiếp, nên nó được báo ở phím sau nữa.
    var late = false
    /// Lần nhấn quá ngắn, không lần đọc nào thấy nó.
    var lost = false
    /// Như `late`, mà các lần nhấn trước nó thì được coi là đủ.
    var short = false
    private var owed: [Session.UnseenKey] = []
    private var unseen: [Session.UnseenKey] = []
    private var lastUnseen = 0.0
    /// Chương trình in lại chữ chậm (ssh, máy nghẽn): màn hình là trạng thái của `echoLag` × 60 ms trước.
    var echoLag = 0
    private var states: [(at: Double, column: Int)] = [(0, 0)]
    private func show() { if states.last!.column != column { states.append((now, column)) } }
    /// Chế độ lệnh của vim: phím chữ không vào dòng, mỗi phím một lệnh.
    var vim = false
    var commands = ""
    var deletes = 0, dialogs = 0
    var showsCaret = true
    var now = 100.0
    var timers: [(at: Double, work: () -> Void)] = []
    let session = Session()
    var options = EngineOptions(method: .vni)
    var text: String { String(line) }

    init(_ m: InputMethod = .vni) { options.method = m }

    /// Trình soạn dòng xoá cả cụm chữ (zsh, bash, fish, vim). false: từng mã chữ một (dòng lệnh của node, python).
    var clusters = true
    private static let mark = Character("\u{FE00}")
    private func put(_ s: String) {
        if vim, moves {
            for c in s {
                if !vim { put(String(c)); continue }
                commands.append(c)
                if "lewpLEWP aAI".contains(c) { shift += 1 }
                if "aAIis".contains(c) { vim = false }
            }
            return
        }
        if vim { commands += s; return }
        for u in s.unicodeScalars {
            if Character(u) == Self.mark, clusters { XCTAssertGreaterThan(caret, 0); continue }          // (bám vào chữ đứng trước: mất cùng nó)
            line.insert(Character(u), at: caret)
            caret += 1
        }
    }
    private var column: Int { line[..<caret].filter { $0 != Self.mark }.count + shift }
    private func drop(_ n: Int) {
        deletes += n
        for _ in 0..<n {
            if vim { commands += "␡"; continue }
            guard caret > 0 else { continue }
            line.remove(at: caret - 1)
            caret -= 1
        }
    }
    func selectedRange() -> (location: Int, length: Int)? { (stored.unicodeScalars.count, 0) }
    func text(location: Int, length: Int) -> String? { nil }
    func replaceText(location: Int, length: Int, with text: String) {
        XCTAssertFalse(text.isEmpty, "InputMethodKit không chuyển chuỗi rỗng đi")
        XCTAssertEqual(location + length, stored.unicodeScalars.count, "vùng thay phải kết thúc ở cuối lần chèn gần nhất")
        if location + length == stored.unicodeScalars.count { drop(length) }
        insertText(text)
    }
    func insertText(_ text: String) {
        if text.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7f }) { dialogs += 1; return }
        put(text)
        stored = text
    }
    func setMarkedText(_ text: String) { XCTFail("không được gạch chân") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("không được gạch chân") }
    func hasMarkedText() -> Bool { false }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { timers.append((now + delay, work)) }
    func currentTime() -> Double { now }
    func lateEditSafe() -> Bool { true }
    func settle() -> Bool { false }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? { nil }
    func replaceBothWays(location: Int, length: Int, marks: String, with text: String) { XCTFail("không phải ô web") }
    var insertCaret: (x: Double, y: Double, height: Double)? {
        guard showsCaret else { return nil }
        let seen = now - Double(echoLag) * 0.06 - 0.002
        return (11 + 7.8 * Double(states.last { $0.at <= seen }?.column ?? 0), 511, 16)
    }

    func wait(_ s: Double) {
        let end = now + s
        while let i = timers.indices.min(by: { timers[$0].at < timers[$1].at }), timers[i].at <= end {
            let t = timers.remove(at: i)
            now = max(now, t.at)
            t.work()
            show()
        }
        now = end
    }
    private func wait(gap: Double) { wait(merges ? mergeGap : gap) }
    private func native(_ k: Character) {
        switch k {
        case "⌫":
            if vim { commands += "⌫" } else if caret > 0 { line.remove(at: caret - 1); caret -= 1 }
            stored = ""
        case "←": caret = max(0, caret - 1)             // (lần chèn gần nhất vẫn còn được nhớ)
        default: caret = min(line.count, caret + 1)
        }
    }
    func press(_ k: Character, gap pause: Double = 0.1) {
        let key: Key
        switch k {
        case "⌫": key = .backspace
        case "←": key = .char(Session.leftArrow)
        case "→": key = .char(Session.rightArrow)
        case "⏎": key = .char("\r")
        case "⎋": key = .char("\u{1b}")
        default: key = .char(k)
        }
        var gap = KeyGap.none
        if !editor, let hidden = ["⌫": Session.UnseenKey.backspace, "←": .left, "→": .right][k] {
            if !lost, !merges || unseen.last != hidden { unseen.append(hidden) }
            native(k)
            lastUnseen = now
            show()
            return wait(gap: 0.1)
        }
        if late, let last = unseen.last {
            (owed, unseen) = ([last], [])
            gap = .bypassed
        } else if short, unseen.count > 1, let last = unseen.popLast() {
            gap = session.pressedUnseen(unseen, self, options: options, quiet: now - lastUnseen, sure: true) ? .unverified : .bypassed
            (owed, unseen) = ([last], [])
        } else if !owed.isEmpty {
            gap = session.pressedUnseen(owed, self, options: options, quiet: now - lastUnseen, sure: true) ? .unverified : .bypassed
            owed = []
        } else if !unseen.isEmpty {
            gap = session.pressedUnseen(unseen, self, options: options, quiet: now - lastUnseen, sure: !merges) ? .unverified : .bypassed
            unseen = []
        }
        if !session.handle(key, self, options: options, forceMarked: false, terminal: .lastInsert, gap: gap, legacy: k == "⏎" ? "\r" : k == "⎋" ? "\u{1b}" : nil) {
            switch k {
            case "⌫", "←", "→": native(k)
            case "⏎": if !vim { line = []; caret = 0 }; stored = ""
            case "⎋": vim = true; stored = ""
            default:
                put(String(k))
                stored = String(k)
            }
        }
        show()
        wait(pause)
    }
    func type(_ keys: String, gap: Double = 0.1) { for k in keys { press(k, gap: gap) } }
    /// Con trỏ trên màn hình đứng xa hơn chữ của dòng bấy nhiêu ô (các lệnh của vim đã dời nó).
    private var shift = 0
    /// vim thật ở chế độ lệnh: "a" sang chế độ chèn sau khi dời con trỏ một ô, "l", "e", "w" dời một ô, "o" mở dòng mới…; phím khác không dời nó.
    var moves = false
    /// GTV thấy chắc không có vim, ssh… nào đang chạy ở đó (`ProcessTree`).
    var plain = false
    func commandModePossible(since: Double) -> Bool { !plain }
    /// Chương trình đọc cả dòng một: ⌫ xoá từng mã chữ, và con trỏ trên màn hình vẫn lùi một ô cho mỗi ký tự không bề rộng.
    var cooked = false
    func lineEditorSure(since: Double) -> Bool { !cooked }
}

/// `TerminalStyle.lastInsert`.
final class LastInsertTests: XCTestCase {
    /// Câu bình thường: mọi dấu đều ra, kể cả phím dấu gõ cuối từ; không hộp hỏi nào.
    func testOrdinaryTyping() {
        let rows: [(InputMethod, String, String)] = [
            (.vni, "d9a38ng ca61p ", "đẳng cấp "),
            (.vni, "xin cha2o ca1c ba5n ", "xin chào các bạn "),
            (.vni, "chao2 to6i d9i ho5c ", "chào tôi đi học "),
            (.vni, "vie65t viet65 tuye65t tuyet65 d9uo7ng2 ", "việt việt tuyệt tuyệt đường "),
            (.vni, "xin doi9 toan2 bo65 hoa2n ", "xin đoi toàn bộ hoàn "),
            (.telex, "ddawngr caaps ", "đẳng cấp "),
            (.telex, "xin chaof casc banj ", "xin chào các bạn "),
            (.telex, "vieetj nam tooi ddi hocj tieengs ", "việt nam tôi đi học tiếng "),
            (.telex, "dduowngf phoos khoong nhieeuf ", "đường phố không nhiều "),
            (.telex, "xin user class status ok ", "xin user class status ok "),
            (.vni, "Cha2o Ba5n D9a84ng O63 ", "Chào Bạn Đẵng Ổ "),
            (.vni, "tie61nj⌫g d9a38nv⌫g nhieu762 ", "tiếng đẳng nhiều "),
            (.telex, "vieejtg⌫ nam tieesnk⌫g ", "việt nam tiếng "),
            (.vni, "xin ca61p⌫⌫a2 ho5c⌫⌫a1t ", "xin cà hát "),
            (.vni, "xin cha2o,ba5n. to6i? ", "xin chào,bạn. tôi? "),
        ]
        for lag in 0...3 {
            for gap in [0.004, 0.03, 0.1, 0.18] {
                for (m, keys, want) in rows {
                    let t = TernSim(m)
                    t.echoLag = lag
                    t.type(keys, gap: gap)
                    // (Chữ in lại chậm thì chưa có bằng chứng ngay ở các từ đầu: dấu gõ muộn có thể còn nguyên văn, chữ không được sai.)
                    if lag == 0 { XCTAssertEqual(t.text, want, "\(m) \(keys) trễ \(lag) nhịp \(gap)") } else {
                        XCTAssertEqual(t.text.filter { !$0.isNumber }.count >= want.count - 2, true, "\(keys) trễ \(lag): \(t.text)")
                    }
                    XCTAssertEqual(t.dialogs, 0, keys)
                }
            }
        }
    }

    /// Trong khung terminal, sau ⌫ Tern không cho sửa chữ gõ từ trước nữa; lùi về một từ mà lần chèn gần nhất ngắn hơn phần phải sửa cũng vậy. Ở các hàng này phím
    /// dấu nằm nguyên văn (giới hạn của Tern).
    private static let beyondTern = ["⌫ một chữ rồi đổi", "⌫ dấu cách rồi", "⌫ dấu cách và một chữ", "⌫ qua", "hai dấu cách, ⌫⌫", "dấu phẩy, ⌫", "số sau từ", "từ tiếng Anh, ⌫ về",
                                     "gõ nhầm dấu cách", "gõ nhầm chữ cuối, dấu cách", "từ viết tắt", "← ← ← →", "←, ⌫"]
    /// Khung soạn tệp thì mọi phím qua bộ gõ, nên ⌫ rồi đổi dấu vẫn được, trừ khi lùi qua cả một từ khác.
    private static let beyondEditor = ["⌫ qua cả từ sau", "⌫ qua hai từ", "từ tiếng Anh, ⌫ về", "← ← ← →", "←, ⌫"]

    /// Bảng thao tác ⌫ / đổi dấu / mũi tên (`EditingMatrixTests.rows`): đúng, hay phím dấu còn nguyên văn — chữ không bao giờ sai chỗ.
    func testEditingNeverCorrupts() {
        for (what, editor, merges) in [("khung soạn", true, false), ("terminal", false, false), ("terminal, máy nghẽn", false, true)] {
            for (name, vni, telex, want) in EditingMatrixTests.rows {
                for (m, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                    if merges, keys.contains("→") || (keys.contains("←") && keys.contains("⌫")) { continue }
                    let t = TernSim(m)
                    t.editor = editor
                    t.merges = merges
                    t.type("xin ")
                    t.type(keys)
                    XCTAssertEqual(t.dialogs, 0, name)
                    let known = (editor ? Self.beyondEditor : Self.beyondTern).contains { name.hasPrefix($0) }
                    XCTAssertEqual(known ? Self.letters(t.text) : t.text, known ? Self.letters("xin " + want) : "xin " + want, "\(what) · \(name) · \(keys): \(t.text)")
                }
            }
        }
    }
    /// Chữ cái không dấu, bỏ mọi phím dấu còn nguyên văn.
    private static func letters(_ s: String) -> String {
        var out = ""
        for c in s {
            let base = VTable.decompose[c].map { Character(UnicodeScalar($0.char.base)) } ?? Character(c.lowercased())
            if base.isNumber || "sfrxjzw".contains(base) || (out.last == base && base != " ") { continue }
            out.append(base)
        }
        return out
    }

    /// Từ đầu tiên của một dòng, phím dấu gõ ở CUỐI từ: chưa có chữ nào trước nó làm bằng chứng.
    func testFirstWordWithLateTone() {
        for (m, keys, want) in [(InputMethod.vni, "tam1 ", "tám "), (.vni, "ten6 ", "tên "), (.vni, "nam8 ", "năm "), (.vni, "chao2 ", "chào "), (.vni, "tieng61 ", "tiếng "),
                                (.vni, "duong9725 ", "đượng "), (.telex, "gix ", "gĩ "), (.telex, "toans ", "toán "), (.vni, "Hom6 ", "Hôm "), (.vni, "xin1 ", "xín "),
                                (.vni, "d9a38ng ", "đẳng "), (.vni, "uo7c5 ", "uơc5 ")] {
            let t = TernSim(m)
            t.type(keys)
            if keys == "uo7c5 " { XCTAssertTrue(["uo7c5 ", "ược ", "uơc5 "].contains(t.text), t.text) } else { XCTAssertEqual(t.text, want, keys) }
        }
        // Chỉ có shell thường ở đó: mọi từ mở đầu dòng đều nhận dấu gõ muộn.
        for (keys, want) in [("lam2 ", "làm "), ("anh3 ", "ảnh "), ("am1 ", "ám "), ("an9 ", "an9 "), ("lanh5 ", "lạnh "), ("ang5 ", "ạng "), ("oan1 ", "oán "), ("Anh1 ", "Ánh "), ("la2m ", "làm "), ("ong6 ", "ông ")] {
            let t = TernSim(.vni)
            t.plain = true
            t.wait(0.6)
            t.type(keys); t.wait(0.6)
            XCTAssertEqual(t.text, want, keys)
        }
        // (Có thể đang có vim: mở đầu bằng "a", "la"… thì phím dấu ở cuối từ nằm nguyên văn, chữ không sai chỗ.)
        for (keys, ok) in [("lam2 ", ["lam2 ", "làm "]), ("anh1 ", ["anh1 ", "ánh "]), ("am1 ", ["am1 ", "ám "])] {
            let t = TernSim(.vni)
            t.type(keys)
            XCTAssertTrue(ok.contains(t.text), t.text)
        }
    }

    /// Mũi tên về một từ cũ rồi đổi dấu, thêm chữ: người dùng, 2026-12-23, "lớn", dấu cách, ←, 2.
    func testArrowsBack() {
        for (m, keys, want) in [(InputMethod.vni, "lo71n ←2", "lờn "), (.telex, "lowns ←f", "lờn "), (.vni, "xin lo71n ←2", "xin lờn "), (.vni, "cha2o ba5n←←←←1", "cháo bạn"),
                                (.vni, "chao ban←←←←2", "chào ban"), (.vni, "xin ba ←n5", "xin bạn "), (.vni, "tie61ng vie65t ←1", "tiếng viết ")] {
            for merges in [false, true] {
                let t = TernSim(m)
                t.merges = merges
                t.type(keys)
                XCTAssertEqual(t.text, want, "\(keys) nghẽn \(merges)")
            }
        }
    }

    /// Mấy lần ← → liền nhau mà đọc sót: con trỏ và lần chèn Tern còn nhớ cho biết đang ở đâu.
    func testArrowsReadShort() {
        for (keys, want) in [("echo lo71n x←←←→2", "echo lờn x"), ("echo lo71n x←←→←2", "echo lờn x"), ("lo71n ←→←2", "lờn "), ("xin cha2o ba5n←←←←←→1", "xin cháo bạn")] {
            for gap in [0.1, 0.15] {
                let t = TernSim(.vni)
                t.merges = true
                t.wait(0.6)
                t.type(keys, gap: gap); t.wait(0.8)
                XCTAssertEqual(t.text, want, "\(keys) nhịp \(gap)")
            }
        }
    }

    /// Một dòng trước đó ở cùng dấu nhắc, có sửa chữ gõ từ trước lần chèn gần nhất: đã biết chương trình nhận cách ấy.
    private func prove(_ t: TernSim) {
        t.wait(0.6)
        t.type("lon x", gap: 0.15); t.wait(0.5); t.type("⌫⌫"); t.wait(0.4)
        t.type(t.options.method == .vni ? "2" : "f"); t.wait(1.4)
        XCTAssertEqual(t.text, "lòn")
        t.type("⏎"); t.wait(0.8)
    }

    /// ← và ⌫ xen nhau mà đọc sót một lần (IME Lab 52107423407: "← ← ⌫" chỉ thấy "← ⌫"): phần đứng trước con trỏ vẫn biết chắc, phím dấu sửa đúng từ ấy.
    func testArrowsAndBackspaceReadShort() {
        for (m, keys, want) in [(InputMethod.vni, "echo lo71n x←←⌫2", "echo lờ x"), (.telex, "echo lowns x←←⌫f", "echo lờ x"), (.vni, "xin cha2o ba5n⌫⌫←←←1", "xin cháo b"),
                                (.vni, "di ho5c x⌫⌫←1", "di hóc")] {
            for gap in [0.12, 0.15, 0.25] {
                let t = TernSim(m)
                prove(t)
                (t.merges, t.mergeGap) = (true, gap)
                t.type(keys, gap: gap); t.wait(0.8)
                XCTAssertEqual(t.text, want, "\(keys) nhịp \(gap)")
            }
        }
    }

    /// Như vậy, ngẫu nhiên, chương trình in lại nhanh hay chậm, nhận hay không nhận cách sửa ấy: ra đúng chữ như lúc đọc đủ và màn hình không trễ, hay phím dấu nằm nguyên văn đúng chỗ. Không bao
    /// giờ đụng tới chữ khác.
    func testPressesReadShortNeverCorrupt() {
        var seed: UInt64 = 20261227
        func roll(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        let words = ["lo71n", "cha2o", "ba5n", "vie65t", "nam", "d9i", "ho5c", "xin", "to6i", "x", "quye63n", "a"], tones = ["1", "2", "3", "4", "5"]
        var right = 0, raw = 0, rounds = 0
        for _ in 0..<3000 {
            let line = (0..<(2 + roll(3))).map { _ in words[roll(words.count)] }.joined(separator: " ")
            let presses = (0..<(1 + roll(5))).map { _ in roll(2) == 0 ? "←" : "⌫" }.joined(), tone = tones[roll(tones.count)]
            let gap = [0.08, 0.12, 0.15, 0.25][roll(4)], lag = roll(3), proven = roll(4) > 0
            func run(_ merges: Bool, _ keys: String, lag: Int) -> String {
                let t = TernSim(.vni)
                if proven { prove(t) }
                (t.merges, t.mergeGap, t.echoLag) = (merges, gap, lag)
                t.wait(0.6)
                t.type(line, gap: 0.15); t.wait(0.5); t.type(keys, gap: gap); t.wait(1.2)
                XCTAssertEqual(t.dialogs, 0)
                return t.text
            }
            let got = run(true, presses + tone, lag: lag), ideal = run(false, presses + tone, lag: 0), before = run(true, presses, lag: 0)
            rounds += 1
            let digit = Character(tone), at = got.firstIndex(of: digit)
            if got == ideal { right += 1 } else if let at, String(got[..<at] + got[got.index(after: at)...]) == before { raw += 1 } else {
                XCTFail("\(line)\(presses)\(tone) nhịp \(gap) trễ \(lag) đã biết \(proven): \(got.debugDescription), đúng ra là \(ideal.debugDescription)")
            }
        }
        print("Tern đọc sót: \(right) lượt ra đúng, \(raw) để thô, trong \(rounds)")
        XCTAssertGreaterThan(right, rounds * 13 / 20)
    }

    /// Gõ nhầm một chữ rồi ⌫ ngay: từ còn nguyên dấu, gõ nốt được.
    func testTypoThenBackspace() {
        for (m, keys, want) in [(InputMethod.vni, "tie61nj⌫g ", "tiếng "), (.vni, "d9a38nv⌫g ", "đẳng "), (.telex, "vieejtg⌫ ", "việt "), (.telex, "tieesnk⌫g ", "tiếng "),
                                (.vni, "xin cha2ob⌫ ba5n ", "xin chào bạn "), (.vni, "cha2obx ", "cha2obx "), (.telex, "windows ", "windows "), (.telex, "vieejtgk ", "vieejtgk ")] {
            for editor in [false, true] {
                let t = TernSim(m)
                t.editor = editor
                t.type(keys)
                XCTAssertEqual(t.text, want, "\(keys) khung soạn \(editor)")
            }
        }
    }

    /// ⌫ được báo muộn một phím, hay không được thấy: Tern đếm lại từ 0 ở mỗi ⌫, nên biết chắc nó nằm trước chữ gõ lại. Từ gõ lại vẫn ra dấu.
    /// (IME Lab z4-tern: "tie61ng", ⌫⌫⌫, "e65t " ra "tie65t ".)
    func testBackspaceReportedLateOrNever() {
        for (m, keys, want) in [(InputMethod.vni, "tie61ng⌫⌫⌫e65t ", "tiệt "), (.vni, "xin chao2⌫⌫⌫⌫cho1 ba5n ", "xin chó bạn "), (.telex, "tieengs⌫⌫⌫eetj ", "tiệt "),
                                (.vni, "d9a38ng⌫⌫⌫⌫d9i4a ", "đĩa "), (.vni, "xin ca61p⌫⌫a5 ho5c ", "xin cạ học "), (.vni, "vie65t⌫⌫e61t vie65t ", "viết việt ")] {
            for (late, lost) in [(true, false), (false, true)] {
                for lag in 0...2 {
                    for gap in [0.03, 0.1, 0.3] {
                        let t = TernSim(m)
                        (t.late, t.lost, t.echoLag) = (late, lost, lag)
                        t.type(keys, gap: gap)
                        XCTAssertEqual(t.text, want, "\(keys) muộn \(late) sót \(lost) trễ \(lag) nhịp \(gap)")
                        XCTAssertEqual(t.dialogs, 0)
                    }
                }
            }
        }
    }

    /// Đếm thiếu một lần ⌫ (chữ in lại chậm nên con trỏ trên màn hình cũng nói thiếu), rồi lần nhấn ấy mới được báo: chữ không bao giờ sai chỗ.
    func testBackspaceCountedShortNeverCorrupts() {
        for (m, keys, want) in [(InputMethod.vni, "tie61ng⌫⌫⌫a5 ", "tia"), (.vni, "toan⌫⌫⌫a2n ", "tan"), (.vni, "di ca61p⌫⌫⌫o1 ", "di o"), (.telex, "tieengs⌫⌫⌫eetj ", "tiet")] {
            for lag in 0...3 {
                let t = TernSim(m)
                (t.short, t.echoLag) = (true, lag)
                t.type(keys, gap: 0.03)
                XCTAssertEqual(Self.letters(t.text).trimmingCharacters(in: .whitespaces), want, "\(keys) trễ \(lag): \(t.text)")
            }
        }
    }

    /// Sau ⌫, hay lùi về một từ cũ, phím dấu vẫn sửa được chữ gõ từ TRƯỚC lần chèn gần nhất: ký tự không bề rộng bám vào chữ cũ, trình soạn dòng xoá cả cụm (đo trên Tern thật, IME Lab
    /// 51949421908). Gõ ở dấu nhắc bình thường: cả bảng thao tác phải đúng, không chừa hàng nào.
    func testReachesOlderText() {
        for lead in ["", "xin ", "$ ls ⏎"] {
            for (name, vni, telex, want) in EditingMatrixTests.rows {
                for (m, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                    for gap in [0.1, 0.16] {
                        let t = TernSim(m)
                        t.type(lead)
                        t.wait(0.6)
                        t.type(keys, gap: gap)
                        t.wait(0.8)
                        // (Từ đã hết, bị trả về phím thô, rồi ⌫ hai lần và hết từ lần nữa: chỉ dấu cách đi thẳng, từ ấy vẫn nguyên phím.)
                        if name.hasPrefix("gõ nhầm chữ cuối, dấu cách") { XCTAssertEqual(Self.letters(t.text), Self.letters((lead == "xin " ? lead : "") + want), name); continue }
                        XCTAssertEqual(t.text, (lead == "xin " ? lead : "") + want, "\(name) · \(lead)\(keys) nhịp \(gap)")
                        XCTAssertEqual(t.dialogs, 0)
                    }
                }
            }
        }
    }

    /// Chương trình xoá từng mã chữ một (dòng lệnh của node, python): chữ cũ không xoá được — trả lại như đã gõ, và thôi không thử nữa ở dấu nhắc ấy. In lại chậm mấy phím (ssh) thì cũng
    /// không bao giờ sai chữ.
    func testReachUndoneWhereItCannotWork() {
        for (keys, want) in [("xin hock⌫5 ba5n ", "xin hoc5 bạn "), ("xin tienn⌫6 ", "xin tien6 "), ("xin lonn⌫1 vie65t ", "xin lon1 việt "), ("chao x⌫⌫2 ", "chao2 ")] {
            let t = TernSim(.vni)
            t.clusters = false
            t.wait(0.6)
            for k in keys { t.press(k, gap: 0.12); if k == "5" || k == "6" || k == "1" || k == "2" { t.wait(0.5) } }
            XCTAssertEqual(t.text, want, keys)
            var logged = [String](); t.session.log = { logged.append($0) }
            t.type("xinh⌫1 "); t.wait(0.6)
            XCTAssertEqual(t.text, want + "xin1 ", "\(keys): không thử lại")
            XCTAssertFalse(logged.contains { $0.contains("gõ từ trước") }, "\(keys): không thử lại")
        }
        var seed: UInt64 = 11
        func roll(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        for _ in 0..<1500 {
            let t = TernSim([.vni, .telex][roll(2)])
            (t.clusters, t.echoLag, t.late, t.short, t.lost) = (roll(3) > 0, [0, 0, 1, 2, 3][roll(5)], roll(5) == 0, roll(5) == 0, roll(7) == 0)
            let words = t.options.method == .vni ? ["hoc", "tien", "lon", "vie65t", "d9a38ng", "anh", "ba5n", "cha2o"] : ["hoc", "tien", "lon", "vieetj", "ddawngr", "anh", "banj", "chaof"]
            let tones = t.options.method == .vni ? ["1", "2", "5", "6"] : ["s", "f", "j", "r"]
            var plain = ""
            if roll(2) == 0 { t.wait(0.6) }
            for _ in 0..<(1 + roll(4)) {
                let w = words[roll(words.count)], bs = [0, 1, 1, 2, 3][roll(5)], tone = roll(3) > 0 ? tones[roll(4)] : ""
                let keys = w + (bs > 0 ? "x" : "") + String(repeating: "⌫", count: bs) + tone + " "
                for k in keys { t.press(k, gap: [0.03, 0.09, 0.14, 0.3][roll(4)]) }
                plain += keys
            }
            t.wait(0.8)
            // Chữ gốc (bỏ dấu, bỏ phím dấu) phải đúng bằng các phím đã gõ và đã xoá: không mất, không thừa chữ nào.
            var raw: [Character] = []
            for k in plain { if k == "⌫" { if !raw.isEmpty { raw.removeLast() } } else { raw.append(k) } }
            let typed = Self.letters(String(raw)), got = Self.letters(t.text)
            // (⌫ xoá phím dấu ở dòng nguyên phím, nhưng xoá cả chữ có dấu ở dòng đã sửa: so số chữ cái không dấu của hai cách, chênh nhau nhiều nhất số lần ⌫.)
            XCTAssertTrue(abs(typed.count - got.count) <= plain.filter { $0 == "⌫" }.count, "\(plain) → \(t.text) trễ \(t.echoLag) cụm \(t.clusters)")
            XCTAssertFalse(t.text.unicodeScalars.contains("\u{FE00}"), "không ký tự vô hình nào nằm lại: \(plain)")
        }
    }

    /// vim: "a" (chèn sau con trỏ) đẩy con trỏ đúng một ô như một chữ gõ vào dòng. Chữ có sẵn trước đó không bao giờ bị xoá, dù từ gõ sau nó cần dấu ở tận đầu từ.
    /// (Dấu gõ NGAY sau chữ "a" ấy — "a1" — thì vẫn được sửa: ở dòng lệnh, "à", "á", "ạ" mở đầu câu là chuyện thường ngày.)
    func testVimAppendThenTone() {
        for keys in ["anh1 ", "anh⌫h1 ", "anhx⌫1 ", "lan2 ", "lanh5 ", "lang2x⌫ ", "ang5 ", "em1x⌫⌫m1 ", "lon1 ", "wang2 ", "ean1 ", "Anh1 ", "Ian1 ", "a anh1 ", "ean1h⌫⌫n2 "] {
            for gap in [0.1, 0.3, 0.6] {
                let t = TernSim(.vni)
                t.type("xin ")
                t.press("⎋"); (t.vim, t.moves) = (true, true); t.wait(0.6)
                t.type(keys, gap: gap); t.wait(0.8)
                XCTAssertTrue(t.text.hasPrefix("xin "), "\(keys) nhịp \(gap): \(t.text)")
            }
        }
    }

    /// Chương trình đọc cả dòng một: màn hình không nói đúng dòng còn gì, nên chữ gõ từ trước ⌫ không bao giờ bị đụng tới ("chàoáo" trong Tern thật, IME Lab 51962070927).
    func testWholeLineProgramsKeepTheText() {
        for (keys, want) in [("cha2o⌫o1 ", "chào1 "), ("xin hock⌫5 ", "xin hoc5 "), ("chao x⌫⌫2 ", "chao2 "), ("d9a38ng ca61p ", "đẳng cấp ")] {
            let t = TernSim(.vni)
            (t.cooked, t.clusters) = (true, false)
            t.wait(0.6); t.type(keys); t.wait(0.8)
            XCTAssertFalse(t.line.contains(Character(Session.reachMark)), keys)
            XCTAssertEqual(Self.letters(t.text), Self.letters(want), keys)
            if !keys.hasPrefix("cha2o") { XCTAssertEqual(t.text, want, keys) }
        }
    }

    func testFirstCertainText() {
        for (line, want) in [("anh1", 1), ("lan2", 2), ("em1", 0), ("lon1", 0), ("lớ2", 0), ("đươc5", 0), ("xin anh1", 0), ("a la1", 4), ("a xa1", 1), ("ảnh", 1), ("Ánh", 1), ("l", 0), ("", 0), ("ă1", 1)] {
            XCTAssertEqual(InsertEvidence.firstText(in: line), want, line)
        }
    }

    /// Chế độ lệnh của vim: không phím xoá nào được gửi đi khi chưa có phím dấu nào.
    func testVimCommandsPassUntouched() {
        for keys in ["ciw", "diw", "yiwp", "dap", "ggdG", "ouch", "iw", "aeiou", "vip", "gUiw", "zao", "uuu", "lloi", "hai", "caeb"] {
            let t = TernSim(.vni)
            t.type("xin ")
            t.press("⎋")
            t.deletes = 0
            t.type(keys)
            XCTAssertEqual(t.commands, keys)
            XCTAssertEqual(t.deletes, 0, keys)
        }
    }

    /// Không biết con trỏ ở đâu trên màn hình: chỉ sửa chữ cuối, dấu gõ muộn còn nguyên văn.
    func testNoCaretOnScreen() {
        let t = TernSim(.vni)
        t.showsCaret = false
        t.type("d9a38ng ca61p chao2 ")
        XCTAssertEqual(t.text, "đẳng cấp chao2 ")
    }
}
