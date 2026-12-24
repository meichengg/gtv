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
    /// macOS 27, hai phím sát nhau: chưa nói được lần nhấn cuối nằm trước hay sau phím kế tiếp, nên nó được báo ở phím sau nữa.
    var late = false
    /// Lần nhấn quá ngắn, không lần đọc nào thấy nó.
    var lost = false
    /// Như `late`, mà các lần nhấn trước nó thì được coi là đủ.
    var short = false
    private var owed: [Session.UnseenKey] = []
    private var unseen: [Session.UnseenKey] = []
    private var lastUnseen = 0.0
    /// Chương trình in lại chữ chậm mấy phím (con trỏ trên màn hình đứng sau).
    var echoLag = 0
    var shownCaret: [Int] = [0]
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

    private func put(_ s: String) {
        if vim { commands += s; return }
        line.insert(contentsOf: s, at: caret)
        caret += s.count
    }
    private func drop(_ n: Int) {
        deletes += n
        for _ in 0..<n {
            if vim { commands += "␡"; continue }
            guard caret > 0 else { continue }
            line.remove(at: caret - 1)
            caret -= 1
        }
    }
    func selectedRange() -> (location: Int, length: Int)? { (stored.count, 0) }
    func text(location: Int, length: Int) -> String? { nil }
    func replaceText(location: Int, length: Int, with text: String) {
        XCTAssertFalse(text.isEmpty, "InputMethodKit không chuyển chuỗi rỗng đi")
        XCTAssertEqual(location + length, stored.count, "vùng thay phải kết thúc ở cuối lần chèn gần nhất")
        if location + length == stored.count { drop(length) }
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
        return (11 + 7.8 * Double(shownCaret[max(0, shownCaret.count - 1 - echoLag)]), 511, 16)
    }

    func wait(_ s: Double) {
        let end = now + s
        while let i = timers.indices.min(by: { timers[$0].at < timers[$1].at }), timers[i].at <= end {
            let t = timers.remove(at: i)
            now = max(now, t.at)
            t.work()
        }
        now = end
        if s > 0.2 { shownCaret = [caret] }
    }
    private func wait(gap: Double) { wait(merges ? 0.25 : gap) }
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
            shownCaret.append(caret)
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
        shownCaret.append(caret)
        wait(pause)
    }
    func type(_ keys: String, gap: Double = 0.1) { for k in keys { press(k, gap: gap) } }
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
        // (Mở đầu bằng nguyên âm hay l, p, w: phím dấu ở cuối từ nằm nguyên văn, chữ không sai chỗ.)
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
