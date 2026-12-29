import Foundation
import XCTest
@testable import VietEngine

/// Trang luyện gõ (Monkeytype, 10fastfingers…): hết mỗi từ là trang đặt lại ô nhập ngay trong lúc xử lý dấu cách. Trình duyệt chỉ được báo ô đã trở về như lúc đầu từ — đúng trạng thái
/// nó đã báo một từ trước đó. Từ vừa xong mà không có dấu nào thì tới 1.22 bộ gõ tưởng trang đang báo chậm: lần sửa của từ sau rơi ra ngoài chữ của ô và mất ("hay đợi" ra "hay dợi",
/// "ăn" ra "an" — đo trên Monkeytype thật ở Helium, 29/12/2026).
final class TypingTestPageTests: XCTestCase {
    struct Dice { var s: UInt64; mutating func next(_ n: Int) -> Int { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Int(s % UInt64(n)) } }
    static let words = ["hay", "thi", "nam", "ba", "em", "anh", "cho", "khi", "ra", "con", "xin", "a", "o", "nay", "hoa", "đợi", "ăn", "được", "dưới", "đâu", "người", "ừ", "ở", "à", "ý", "thầy", "nước", "tiếng", "ấm", "ông", "đi", "đẹp", "ưa",
                        "ơi", "lớn", "nhỏ", "Đường", "Ấn", "Ý", "Việt", "ngoài"]
    static func keys(_ word: String, _ m: InputMethod, late: Bool) -> String {
        let shape: [UnicodeScalar: (String, String)] = ["\u{302}": ("6", "="), "\u{31b}": ("7", "w"), "\u{306}": ("8", "w")]
        let tones: [UnicodeScalar: (String, String)] = ["\u{301}": ("1", "s"), "\u{300}": ("2", "f"), "\u{309}": ("3", "r"), "\u{303}": ("4", "x"), "\u{323}": ("5", "j")]
        var out = "", tone = ""
        for c in word {                 // (mũ, móc trước, dấu thanh sau: "ệ" tách ra thì dấu nặng đứng trước dấu mũ)
            let marks = String(c).decomposedStringWithCanonicalMapping.unicodeScalars, base = String(marks.first!)
            out += base == "đ" ? (m == .vni ? "d9" : "dd") : base == "Đ" ? (m == .vni ? "D9" : "DD") : base
            for u in marks { if let k = shape[u] { out += m == .vni ? k.0 : k.1 == "=" ? base.lowercased() : k.1 } }
            for u in marks { if let k = tones[u] { if late { tone = m == .vni ? k.0 : k.1 } else { out += m == .vni ? k.0 : k.1 } } }
        }
        return out + tone
    }

    /// Từ cuối mỗi dòng: chữ đã đủ, dấu đến sau cùng, trang chặn lần thay (nó tính như chữ gõ thêm). Dấu phải vào, và không chữ nào bị đè mất. Sau khi chữ được đặt lại bằng đường soạn, Chromium không báo con trỏ mới tới khi
    /// trang xử lý phím kế tiếp (`quiet`: cả chữ cũng chưa) — tin nó thì "thay62" ra "th " (trang mô phỏng của IME Lab trên máy này, 30/12/2026).
    func testTheLastWordOfALine() {
        for step in [90.0, 110, 160, 450, 1300] { for cost in [0.0005, 0.004, 0.008] { for home in [" ", ""] { for last in ["thầy", "dưới", "nước", "đợi", "ấm", "người"] { for m in [InputMethod.vni, .telex] { for drops in [false, true] { for quiet in [false, true] { for both in [false, true] {
            var f = NewMessageAfterARestTests.field(home); f.home = home; f.dropsComposed = drops
            let want = ["được", last, "nhé"], room = home.count + last.count
            var turn = 0
            f.refuses = { box, coming in turn += 1; return !box.hasPrefix(home + "đ") && !box.hasPrefix(home + "n") && box.count >= room && coming != " " && box.count + coming.count > room }
            // (`both`: cả mũ, móc lẫn dấu thanh đều gõ ở cuối từ, nên hai lần sửa liền nhau cùng bị chặn.)
            let marksLast = [InputMethod.vni: ["thầy": "thay62", "dưới": "duoi71", "nước": "nuoc71", "đợi": "d9oi75", "ấm": "am61", "người": "nguoi72"], .telex: ["thầy": "thayaf", "dưới": "duoiws", "nước": "nuocws", "đợi": "ddoiwj", "ấm": "amas", "người": "nguoiwf"]]
            let script = want.map { (both ? marksLast[m]![$0] : nil) ?? Self.keys($0, m, late: true) }.map { $0 + " " }.joined()
            let p = NewMessageAfterARestTests.play(m, [f], script, guesses: true, step: step, end: 1500, cost: cost) { $0.composedLate = quiet }
            XCTAssertEqual(p.fields[0].words, want, "\(m) \(script) mỗi \(step) ms, trang \(cost), ô \(home.debugDescription), bị chặn \(p.refused) lần, trang bỏ phần soạn \(drops), trình duyệt im \(quiet)")
        } } } } } } } }
    }

    /// Nhiều lượt trong cùng một ô, trang nhanh chậm thất thường: đầu mỗi lượt ô lại trống như cũ và không có lần báo nào, nên bộ gõ không biết trạng thái đầu từ là do trang báo. Nó phải hỏi trang cho tới khi chắc.
    /// ("hay đợi" ra "hay dợi": trang mô phỏng của IME Lab trên máy này, 30/12/2026.)
    func testTurnsInTheSameBox() {
        for cost in [0.0005, 0.004, -1] { for step in [95.0, 60, 130] { for rest in [700.0, 1500, 3000] { for caret in [RestInsideAWordTests.Caret.shown, .stuck, .hidden] {
            for (m, keys, want) in [(InputMethod.vni, "hay d9o75i a8n thi ", ["hay", "đợi", "ăn", "thi"]), (.vni, "hay d9o7i5 a8n thi ", ["hay", "đợi", "ăn", "thi"]), (.telex, "hay ddowij awn thi ", ["hay", "đợi", "ăn", "thi"]),
                                    (.vni, "em ba cha2o o63 ", ["em", "ba", "chào", "ổ"]), (.vni, "a8n thi u72 em o73 ", ["ăn", "thi", "ừ", "em", "ở"])] {
                var f = NewMessageAfterARestTests.field(" ", caret); f.home = " "
                let p = ChromiumTab(m, [f]); var dice = Dice(s: 7)
                (p.cost, p.eager, p.watching, p.pointerCounts, p.answerTime) = (cost < 0 ? 0.001 : cost, true, true, true, 0.0005); p.queue = PageQueue(); p.wait(1500)
                for turn in 0..<4 {
                    (p.fields[0].words, p.fields[0].units, p.fields[0].caret) = ([], Array(" ".utf16), 1); p.layout(0); p.wait(rest)
                    for c in keys { if cost < 0 { p.cost = [0.0005, 0.001, 0.014, 0.002, 0.03, 0.001][dice.next(6)] }; p.press(c, ms: step) }
                    p.wait(300)
                    XCTAssertEqual(p.fields[0].words, want, "\(m) \(keys) mỗi \(step) ms, trang \(cost), nghỉ \(rest), con trỏ \(caret), lượt \(turn + 1)")
                }
            }
        } } } }
    }

    func testEveryWordOfATypingTest() {
        var wrong = 0, slow = 0, runs = 0, flashes = 0, shown = 0, kinds: [String: (Int, Int)] = [:]
        let n = Int(ProcessInfo.processInfo.environment["GTV_TYPING"] ?? "") ?? 1500
        for seed in 1...n {
            var d = Dice(s: UInt64(seed) &* 0x9E3779B97F4A7C15 | 1); let m: InputMethod = d.next(3) == 0 ? .telex : .vni
            let want = (0..<(6 + d.next(8))).map { _ in Self.words[d.next(Self.words.count)] }, script = want.map { Self.keys($0, m, late: d.next(2) == 0) + " " }.joined()
            let caret: RestInsideAWordTests.Caret = [.shown, .hidden, .stuck][d.next(3)]
            var f = NewMessageAfterARestTests.field(d.next(2) == 0 ? " " : "", caret); f.home = String(decoding: f.units, as: UTF16.self)
            let step = [55.0, 80, 95, 120, 160, 300][d.next(6)], cost = [0.0005, 0.004, 0.004, 0.015, 0.03, 0.06][d.next(6)]
            let p = NewMessageAfterARestTests.play(m, [f], script, guesses: true, step: step, end: 2500, cost: min(cost, step / 1000 * 0.8))
            runs += 1
            let kind = "\(caret) \(f.home!.debugDescription)"; kinds[kind, default: (0, 0)].1 += 1; if p.fields[0].words != want { kinds[kind]!.0 += 1 }
            if p.fields[0].words != want, cost > 0.02 || caret == .hidden { slow += 1 } else if p.fields[0].words != want {
                wrong += 1
                if shown < 12 { shown += 1; XCTFail("\(seed): \(m) \(script.debugDescription) mỗi \(step) ms, trang \(cost), ô \(f.home!.debugDescription): \(p.fields[0].words) — muốn \(want)") }
            }
            if p.flashMS > 0 { flashes += 1 }
        }
        print("trang luyện gõ: \(wrong)/\(runs) phiên sai, \(flashes) phiên có con số lộ; ", kinds.map { "\($0.key): \($0.value.0)/\($0.value.1)" }.sorted())
        XCTAssertEqual(wrong, 0, "trang trả lời trong 15 ms")
        XCTAssertTrue(slow < n / 15, "trang cần 30–60 ms mỗi phím, hay ô giấu con trỏ")
    }
}
