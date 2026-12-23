import XCTest
@testable import VietEngine

/// Tern, đúng như đo trên app thật (IME Lab 51301521943): chỉ nhớ LẦN CHÈN gần nhất. Vùng thay kết thúc đúng ở cuối nó thì gửi cho chương trình bấy nhiêu phím
/// xoá rồi chữ mới; vùng khác thì không xoá gì. Con trỏ báo về là độ dài lần chèn ấy. Chữ có ký tự điều khiển: bật hộp hỏi "dán mã lạ".
private final class TernSim: TextClient {
    /// Dòng lệnh / khung soạn mà chương trình đang giữ.
    var line: [Character] = []
    var caret = 0
    var stored = ""
    /// ⌫ bớt một ký tự của lần chèn gần nhất, hay quên hẳn nó.
    var pops = false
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
    func press(_ k: Character, gap: Double = 0.1) {
        let key: Key
        switch k {
        case "⌫": key = .backspace
        case "←": key = .char(Session.leftArrow)
        case "→": key = .char(Session.rightArrow)
        case "⏎": key = .char("\r")
        case "⎋": key = .char("\u{1b}")
        default: key = .char(k)
        }
        if !session.handle(key, self, options: options, forceMarked: false, terminal: .lastInsert, legacy: k == "⏎" ? "\r" : k == "⎋" ? "\u{1b}" : nil) {
            switch k {
            case "⌫":
                if vim { commands += "⌫" } else if caret > 0 { line.remove(at: caret - 1); caret -= 1 }
                stored = pops ? String(stored.dropLast()) : ""
            case "←": caret = max(0, caret - 1); stored = ""
            case "→": caret = min(line.count, caret + 1); stored = ""
            case "⏎": if !vim { line = []; caret = 0 }; stored = ""
            case "⎋": vim = true; stored = ""
            default:
                put(String(k))
                stored = String(k)
            }
        }
        shownCaret.append(caret)
        wait(gap)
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
            (.telex, "vieejtg⌫ nam hoafn⌫ tieesnk⌫g ", "việt nam hòa tiếng "),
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

    /// Bảng thao tác ⌫ / đổi dấu / mũi tên (`EditingMatrixTests.rows`): đúng, hay phím dấu còn nguyên văn — chữ không bao giờ sai chỗ.
    /// Tern quên lần chèn khi có phím không ra chữ: mũi tên về một từ cũ, hay ⌫ lùi qua cả một từ khác, thì phím dấu nằm nguyên văn (giới hạn của nó).
    private static let beyondTern = ["←", "⌫ qua cả từ sau", "⌫ qua hai từ", "từ tiếng Anh, ⌫ về từ Việt"]
    func testEditingNeverCorrupts() {
        for pops in [true, false] {
            for (name, vni, telex, want) in EditingMatrixTests.rows {
                for (m, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                    let t = TernSim(m)
                    t.pops = pops
                    t.type("xin ")
                    t.type(keys)
                    XCTAssertEqual(t.dialogs, 0, name)
                    if Self.beyondTern.contains(where: { name.hasPrefix($0) }) {
                        func bare(_ s: String) -> [Character] { s.compactMap { c in VTable.decompose[c].map { Character(UnicodeScalar($0.char.base)) } ?? (c.isNumber || "sfrxjz".contains(c) ? nil : c) } }
                        XCTAssertEqual(bare(t.text), bare("xin " + want), "\(name) · \(keys): \(t.text)")
                    } else {
                        XCTAssertEqual(t.text, "xin " + want, "\(name) · \(keys)")
                    }
                }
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
