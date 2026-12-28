import Foundation
import XCTest
@testable import VietEngine

/// Người gõ dừng tay hơn một giây GIỮA một từ, hay bấm chuột vào một từ có sẵn, rồi bấm phím dấu — ở đủ kiểu ô của trình duyệt nhân Chromium. Con số (hay chữ) vừa bấm không được hiện ra rồi mới
/// thành dấu (người dùng báo 28/12/2026, Zalo; đo ở 1.20: 57% số phiên có nghỉ tay hay bấm chuột), mà cũng không phím nào được mất, không chữ nào được thừa.
final class RestInsideAWordTests: XCTestCase {
    enum Caret: String, CaseIterable { case shown, hidden, stuck }
    static let unseen: [Caret] = [.hidden, .stuck]

    /// `primed`: gõ trước một từ có dấu để con trỏ nguyên chỗ, tức ô đã cho thấy nó có báo lại những lần sửa như vậy (ô chat: gửi đi rồi, ô lại trống).
    static func page(_ m: InputMethod, _ start: String, _ caret: Caret = .hidden, editContext: Bool = false, chat: Bool = false, watching: Bool = true, strips: Bool = false,
                     primed: Bool = false) -> ChromiumTab {
        var f = ChromiumTab.Field(units: Array(start.utf16), caret: start.utf16.count, x: 100, y: 500)
        f.hidden = caret == .hidden; f.stuck = caret == .stuck; f.editContext = editContext; f.chat = chat; f.silentClear = chat
        if strips { f.rewrite = { String(String.UnicodeScalarView($0.decomposedStringWithCanonicalMapping.unicodeScalars.filter { !(0x300...0x36f).contains($0.value) })).replacingOccurrences(of: "đ", with: "d") } }
        let p = ChromiumTab(m, [f]); p.cost = 0.004; p.eager = true; p.watching = watching; p.wait(1500)
        if primed { type(p, m == .vni ? "cu5 " : "cuj ", ms: 110); if chat { p.press("⏎", ms: 90); p.wait(400); p.sent = [] } }
        return p
    }
    static func type(_ p: ChromiumTab, _ keys: String, ms: Double) { for c in keys { p.press(c, ms: ms) } }
    /// Chữ của ô, không kể từ gõ trước.
    static func out(_ s: String, _ primed: Bool) -> String { primed ? s.replacingOccurrences(of: "cụ ", with: "").replacingOccurrences(of: "cu ", with: "") : s }
    /// Lâu nhất trang cho thấy một chữ không phải là một bước của đường đi đúng (mili giây).
    static func blink(_ p: ChromiumTab, _ steps: Set<String>) -> Int {
        var worst = 0.0, since: Double?
        for (i, s) in p.seen.enumerated() where i < p.seenAt.count {
            if !steps.contains(s.text) { since = since ?? p.seenAt[i] } else if let t = since { worst = Swift.max(worst, (p.seenAt[i] - t) * 1000); since = nil }
        }
        return Int(worst.rounded())
    }

    /// Ô EditContext (ô soạn mã của VS Code) không báo gì khi lần sửa để con trỏ nguyên chỗ: đừng tưởng lần sửa ấy đã rơi ra ngoài ("tie", nghỉ, "6" từng ra "tiê6").
    func testEditContextMarkAfterARest() {
        for (m, before, key, rest, want) in [(InputMethod.vni, "tie", "6", "ng ", "tiêng "), (.vni, "ba", "5", "n ", "bạn "), (.telex, "ba", "j", "n ", "bạn "),
                                             (.vni, "tie6", "1", "ng ", "tiếng "), (.vni, "ba6", "1", "t ", "bất "), (.telex, "tiee", "s", "ng ", "tiếng "), (.telex, "a", "s", "k ", "ask ")] {
            for c in Caret.allCases { for w in [true, false] { for gap in [90.0, 130, 200, 400] { for primed in [false, true] {
                let p = Self.page(m, "abc ", c, editContext: true, watching: w, primed: primed)
                Self.type(p, before, ms: 90); p.wait(1200); Self.type(p, key, ms: 90); p.wait(gap - 90); Self.type(p, rest, ms: 90); p.done()
                XCTAssertEqual(Self.out(p.texts[0], primed), "abc " + want, "\(before) … \(key), phím kế sau \(Int(gap)) ms, con trỏ \(c), có theo dõi \(w), đã có dấu trước \(primed)")
            } } } }
        }
        // "as", nghỉ, "k": bộ đệm còn là "a" (VS Code, IME Lab d1-vs: ra "ák").
        for c in Caret.allCases { for w in [true, false] {
            let p = Self.page(.telex, "xin ", c, editContext: true, watching: w)
            Self.type(p, "as", ms: 110); p.wait(1300); Self.type(p, "k ddi ", ms: 110); p.done()
            XCTAssertEqual(p.texts[0], "xin ask đi ", "con trỏ \(c), có theo dõi \(w)")
        } }
    }

    /// Ô tên đăng nhập bỏ hết dấu: lần sửa vào rồi mà trông như chưa.
    func testFieldThatStripsMarks() {
        for c in Self.unseen { for w in [true, false] { for gap in [90.0, 130, 200, 400] { for primed in [false, true] {
            let p = Self.page(.vni, "abc ", c, watching: w, strips: true, primed: primed); Self.type(p, "tie", ms: 90); p.wait(1200); p.press("6", ms: 90); p.wait(gap - 90); Self.type(p, "ng ", ms: 90); p.done()
            XCTAssertEqual(Self.out(p.texts[0], primed), "abc tieng ", "phím kế sau \(Int(gap)) ms, con trỏ \(c), có theo dõi \(w), đã có dấu trước \(primed)")
        } } } }
    }

    /// Phím kế tiếp được xử lý ngay giữa một câu hỏi của chính lần sửa đang giữ, hay của lần kiểm lại sau nó.
    func testKeyInsideTheHeldEdit() {
        for w in [true, false] {
            func run(_ at: Int, _ late: Bool, _ loses: Bool) -> ChromiumTab {
                let p = Self.page(.vni, "abc ", watching: w); Self.type(p, "tie", ms: 90); p.wait(1200)
                p.nest.at = at; p.nest.late = late; p.nest.loses = loses; p.typeNesting("6ng ", ms: { _ in 90 }); p.done(); return p
            }
            let plain = run(0, false, false); XCTAssertEqual(plain.texts[0], "abc tiêng ")
            for at in stride(from: 1, through: plain.nest.questions, by: 1) { for (late, loses) in [(false, true), (true, false), (false, false), (true, true)] {
                XCTAssertEqual(run(at, late, loses).texts[0], "abc tiêng ", "câu hỏi \(at)/\(plain.nest.questions), muộn \(late), mất ô \(loses), có theo dõi \(w)")
            } }
        }
        for ms in [40.0, 60, 90] { for (m, first, second, want) in [(InputMethod.vni, "ban", "1 cai1 ", "1 cái "), (.vni, "ban", "5k nhe1 ", "5k nhé "), (.telex, "ban", "sao ", "sao ")] {
            func run(_ at: Int, _ late: Bool, _ loses: Bool) -> ChromiumTab {
                let p = Self.page(m, "", chat: true); Self.type(p, first, ms: 90); p.wait(400); p.sendButton(knownAfter: 1e9); p.wait(1200)
                p.nest.at = at; p.nest.late = late; p.nest.loses = loses; p.typeNesting(second, ms: { _ in ms }); p.done(); return p
            }
            let plain = run(0, false, false); XCTAssertEqual(plain.texts[0], want, "\(first) ✉ \(second), \(Int(ms)) ms mỗi phím")
            for at in stride(from: 1, through: plain.nest.questions, by: 1) { for (late, loses) in [(false, true), (true, false)] {
                XCTAssertEqual(run(at, late, loses).texts[0], want, "\(first) ✉ \(second), \(Int(ms)) ms mỗi phím, câu hỏi \(at)/\(plain.nest.questions), muộn \(late), mất ô \(loses)")
            } }
        } }
    }

    /// ⏎, ⌫ hay sang ứng dụng khác ngay sau phím đang giữ, kể cả lúc trang khựng: chữ ấy phải đi trước.
    func testHeldKeyThenAnotherKey() {
        for busy in [0.0, 0.05, 0.15] { for gap in [6.0, 10, 14, 20, 40, 90] {
            let sent = Self.page(.vni, "abc ", chat: true); Self.type(sent, "tie", ms: 90); sent.wait(1200); sent.pressBusy("6", ms: 90, busy); sent.press("⏎", ms: gap); sent.done()
            XCTAssertTrue(["abc tiê", "abc tie6"].contains(sent.sent.first ?? "") && sent.texts[0].isEmpty, "⏎ sau \(gap) ms, trang bận \(busy): gửi \(sent.sent), còn trong ô \(sent.texts[0].debugDescription)")
            let back = Self.page(.vni, "abc "); Self.type(back, "tie", ms: 90); back.wait(1200); back.pressBusy("6", ms: 90, busy); back.press("⌫", ms: gap); back.done()
            XCTAssertTrue(["abc tie", "abc ti"].contains(back.texts[0]), "⌫ sau \(gap) ms, trang bận \(busy): \(back.texts[0])")
            let left = Self.page(.vni, "abc "); Self.type(left, "tie", ms: 90); left.wait(1200); left.pressBusy("6", ms: 90, busy); left.wait(gap); left.leaveApp(); left.done()
            XCTAssertTrue(["abc tiê", "abc tie6"].contains(left.texts[0]), "ứng dụng khác sau \(gap) ms, trang bận \(busy): \(left.texts[0])")
        } }
    }

    /// Tin một chữ gửi bằng nút bấm (cú bấm không bao giờ được biết), tin sau mở đầu bằng một phím vốn là dấu của chữ ấy: "ờ", "1 cái" chứ không phải "ớ cái". Ô trống nhận cả lần sửa ở ngay đầu nó.
    func testReplyThenDigit() {
        for (m, first, second, want) in [(InputMethod.vni, "o72", "1 cai1 ", "1 cái "), (.vni, "u72", "5 phu1t ", "5 phút "), (.telex, "uwf", "sao ", "sao "), (.vni, "ban", "1 cai1 ", "1 cái ")] {
            for c in Self.unseen { for w in [true, false] { for primed in [false, true] {
                let p = Self.page(m, "", c, chat: true, watching: w, primed: primed); Self.type(p, first, ms: 90); p.wait(400); p.sendButton(knownAfter: 1e9); p.wait(1200); Self.type(p, second, ms: 90); p.done()
                XCTAssertEqual(p.texts[0], want, "\(first) ✉ \(second), con trỏ \(c), có theo dõi \(w), đã có dấu trước \(primed)")
            } } }
        }
        // Ô trống còn giữ một ký tự của riêng nó (Slate): lần sửa bắt đầu ở 1 vẫn rơi vào trong.
        for (m, first, second, want) in [(InputMethod.vni, "ban", "1 cai1 ", "1 cái "), (.telex, "ban", "sao ", "sao "), (.vni, "xin ban", "5k ", "5k ")] {
            let p = Self.page(m, "\u{feff}", chat: true); p.fields[0].slate = true; Self.type(p, first, ms: 90); p.wait(400); p.press("⏎", ms: 90); Self.type(p, first, ms: 90); p.wait(400)
            p.sendButton(knownAfter: 1e9); p.wait(1200); p.fields[0].units = [0xFEFF]; p.fields[0].caret = 1; Self.type(p, second, ms: 90); p.done()
            XCTAssertEqual(p.texts[0].replacingOccurrences(of: "\u{feff}", with: ""), want, "\(first) ✉ \(second)")
        }
        // Tin mới chỉ là một con số rồi ⏎.
        for c in Self.unseen { for gap in [100.0, 150, 200] {
            let p = Self.page(.vni, "", c, chat: true, primed: true); Self.type(p, "ban", ms: 90); p.wait(400); p.sendButton(knownAfter: 1e9); p.wait(1200); p.press("1", ms: 90); p.press("⏎", ms: gap); p.done()
            XCTAssertEqual(p.sent, ["ban", "1"], "ban ✉ 1 ⏎ sau \(Int(gap)) ms, con trỏ \(c)")
        } }
    }

    /// Nghỉ 1,2 giây ở mọi chỗ của một từ, mọi kiểu ô: chữ cuối luôn đúng, và không con số nào nháy ra — trừ ngay chữ đầu tiên của một ô không cho biết con trỏ (không gì phân biệt được với một ô vừa
    /// tự xoá trắng), và chỗ thứ hai của một ô EditContext như vậy.
    func testARestAnywhereInAWord() {
        let words: [(InputMethod, String)] = ["tie61ng", "d9a38ng", "cu5", "nguye64n", "to6i", "a1", "u72"].map { (.vni, $0) } + ["tieengs", "ddawngr", "nguwowif"].map { (.telex, $0) }
        for c in Caret.allCases { for ec in [false, true] { for w in [true, false] { for start in ["", "abc "] { for (m, word) in words { for at in 1..<word.count { for gap in [90.0, 200] {
            let ideal = InstantField(m, start); var steps: Set<String> = [start]; for k in word + " " { ideal.press(k); steps.insert(ideal.text) }
            let p = Self.page(m, start, c, editContext: ec, watching: w)
            for (i, k) in (word + " ").enumerated() { p.press(k, ms: i == at ? 1290 : i == at + 1 ? gap : 90) }
            p.done()
            let what = "\(start)\(word), nghỉ trước phím \(at + 1), phím kế sau \(Int(gap)) ms, con trỏ \(c), EditContext \(ec), có theo dõi \(w)"
            XCTAssertEqual(p.texts[0], ideal.text, what)
            if c == .shown || (!ec && !(start.isEmpty && at <= 2)) { XCTAssertEqual(Self.blink(p, steps), 0, what) }
        } } } } } } }
    }

    /// Trang có việc riêng của nó (vẽ lại, hẹn giờ) chen vào đúng lúc bộ gõ đang giữ phím, hỏi, sửa, kiểm lại; bộ gõ chỉ đoán được trang còn nợ gì (`PageQueue`), như ngoài đời. Không một con số
    /// nào được thừa ra, không phím nào mất.
    func testPageWithWorkOfItsOwn() {
        for (m, word, at, want) in [(InputMethod.vni, "mo65t ba5n ", 2, "một bạn "), (.vni, "tie61ng ", 4, "tiếng "), (.vni, "tuye65t ", 4, "tuyệt "), (.telex, "banj owi ", 3, "bạn ơi "), (.telex, "ask ddi ", 2, "ask đi ")] {
            for c in [Caret.hidden, .stuck] { for ec in [false, true] { for w in [true, false] { for start in ["abc ", "xin chào mọi người, hôm nay "] {
                for after in [0.0, 0.005, 0.012, 0.02, 0.03, 0.045, 0.06] { for busy in [0.02, 0.06, 0.12, 0.25] { for primed in [false, true] { for gap in [110.0, 700] {
                    let p = Self.page(m, start, c, editContext: ec, watching: w, primed: primed); p.queue = PageQueue()
                    for (i, k) in word.enumerated() {
                        p.press(k, ms: i == at ? 1290 : i == at + 1 ? gap : 110)
                        if i == at { p.noise(after: after, seconds: busy); p.noise(after: after + 0.001, seconds: busy) }       // (hai việc liền nhau: câu trả lời lọt vào giữa chúng, lần sửa thì chưa)
                    }
                    p.done()
                    XCTAssertEqual(Self.out(p.texts[0], primed), start + want, "\(start)\(word), nghỉ trước phím \(at + 1), trang bận \(busy) giây sau \(after), con trỏ \(c), EditContext \(ec), có theo dõi \(w), đã có dấu trước \(primed), phím kế sau \(Int(gap)) ms")
                } } } }
            } } } }
        }
    }

    /// Bấm chuột vào ngay sau một từ vừa gõ rồi bấm phím dấu cho nó, rồi bấm về cuối ô gõ tiếp một từ có dấu ("lớn" thành "lờn"; "đ" của từ kế không được nối vào từ trước). Cú bấm được biết ngay, muộn, hay
    /// không bao giờ.
    func testClickBehindAWordThenAMark() {
        for (m, word, mark, next, want) in [(InputMethod.vni, "lo71n ", "2", "d9a38ng ", "lờn đẳng "), (.vni, "cu5 ", "1", "d9i ", "cú đi "), (.vni, "xin chie62u ", "1", "vie65t ", "xin chiếu việt "),
                                            (.telex, "lowns ", "f", "ddi ", "lờn đi "), (.telex, "banj ", "s", "vieetj ", "bán việt ")] {
            for c in [Caret.shown, .hidden] { for ec in [false, true] { for w in [true, false] { for (known, again) in [(0.0, 0.0), (0.02, 0.45), (0.45, 0.3), (1e9, 1e9), (0.45, 1e9)] { for wait in [450.0, 900] {
                let p = Self.page(m, "abc ", c, editContext: ec, watching: w), what = "\(word)☞\(mark)☜\(next), con trỏ \(c), EditContext \(ec), có theo dõi \(w), biết sau \(known) / \(again), chờ \(wait)"
                Self.type(p, word, ms: 110); p.wait(500)
                let typed = String(p.texts[0].dropLast())
                p.clickAt(typed.utf16.count, knownAfter: known); p.wait(wait)
                Self.type(p, mark, ms: 1); p.wait(600)
                XCTAssertFalse(p.seen.contains { $0.text.hasPrefix(typed + mark) }, "phím dấu hiện nguyên ra: " + what)
                p.clickAt(p.texts[0].utf16.count, knownAfter: again); p.wait(wait)
                Self.type(p, next, ms: 110); p.done()
                XCTAssertEqual(p.texts[0], "abc " + want, what)
            } } } } }
        }
    }
}
