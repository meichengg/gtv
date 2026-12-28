import Foundation
import XCTest
@testable import VietEngine

/// Vừa gửi một tin bằng nút bấm, vừa bấm sang ô khác, hay cửa sổ có nhiều kiểu ô: phím đầu tiên sau đó thường lại là một phím dấu của chữ CŨ ("1", "5", "s"). Bộ gõ giữ nó, hỏi trang, sửa rồi kiểm lại: không
/// chữ nào được mất, không con số nào được thừa ra ở bất kì ô nào. (Người rà độc lập của 1.21 tìm ra các ca này trên những bản nháp trước.)
final class NewMessageAfterARestTests: XCTestCase {
    /// `script`: các phím; {n}: phím kế tiếp sau n ms; ①②: bấm chuột ra sau chữ của ô ấy; «n»: bấm vào chỗ thứ n của ô đang gõ; ✉: nút gửi; ‖n‖: trang bận n ms.
    static func play(_ m: InputMethod, _ fields: [ChromiumTab.Field], _ script: String, known: Double = 1e9, watching: Bool = true, guesses: Bool = false, step: Double = 90, end: Double = 6000, pointer: Bool = true) -> ChromiumTab {
        var fields = fields; for i in fields.indices { (fields[i].x, fields[i].y) = (100, 500 - 60 * Double(i)) }
        let p = ChromiumTab(m, fields); (p.cost, p.eager, p.watching, p.pointerCounts) = (0.004, true, watching, pointer); p.wait(1500); if guesses { p.queue = PageQueue() }
        var ms = step, number: String?, mode: Character = " "
        for c in script {
            if number != nil {
                guard "}»‖".contains(c) else { number!.append(c); continue }
                let n = Double(number!)!; number = nil
                switch mode { case "{": ms = n; case "‖": p.busy(n / 1000); default: p.wait(ms); ms = step; p.clickAt(Int(n), knownAfter: known) }
                continue
            }
            switch c {
            case "{", "«", "‖": (mode, number) = (c, "")
            case "①", "②": p.wait(ms); ms = step; p.click(c == "①" ? 0 : 1, knownAfter: known)
            case "✉": p.wait(ms == step ? 400 : ms); ms = step; p.sendButton(knownAfter: known)
            default: p.press(c, ms: ms); ms = step
            }
        }
        p.wait(end); return p
    }
    static func field(_ text: String = "", _ caret: RestInsideAWordTests.Caret = .shown, chat: Bool = false, editContext: Bool = false, frame: Bool = false) -> ChromiumTab.Field {
        var f = ChromiumTab.Field(units: Array(text.utf16), caret: text.utf16.count); (f.hidden, f.stuck, f.chat, f.silentClear, f.editContext, f.multi, f.frame) = (caret == .hidden, caret == .stuck, chat, chat, editContext, editContext, frame); return f
    }

    /// Phím đầu của tin mới, rồi thôi (chưa gõ tiếp, gõ tiếp sau một lúc, hay ⏎ ngay): nó phải ra trên màn hình, và được gửi đi.
    func testFirstKeyOfTheNextMessage() {
        for c in RestInsideAWordTests.Caret.allCases { for w in [true, false] { for primed in [false, true] {
            for (m, first, key, rest, want) in [(InputMethod.vni, "ban", "1", " cai1 ", "1 cái "), (.vni, "xin ban", "5", " phu1t ", "5 phút "), (.telex, "ban", "s", "ao ", "sao ")] {
                let prep = primed ? (m == .vni ? "cu5 ⏎{500}" : "cuj ⏎{500}") : "", what = "\(first) ✉ \(key), con trỏ \(c), có theo dõi \(w), đã có dấu trước \(primed)"
                // (Cú bấm vào nút gửi: biết ngay, biết muộn, hay không bao giờ. Tới 1.20, biết là mất hẳn con số.)
                for known in [0.0, 0.2, 0.45, 1e9] { for away in [350, 550, 1200] { for gap in away == 1200 ? [90, 300, 1000, 2000, 5000] : [90, 400] {
                    XCTAssertEqual(Self.play(m, [Self.field("", c, chat: true)], prep + first + "✉{\(away)}\(key){\(gap)}\(rest)", known: known, watching: w).texts[0], want, what + ", bấm gửi xong \(away) ms, gõ tiếp sau \(gap) ms, biết sau \(known)")
                    XCTAssertEqual(Self.play(m, [Self.field("", c, chat: true)], prep + first + "✉{\(away)}\(key){\(gap)}⏎", known: known, watching: w).sent.suffix(2), [first, key], what + ", bấm gửi xong \(away) ms, ⏎ sau \(gap) ms, biết sau \(known)")
                } } }
                XCTAssertEqual(Self.play(m, [Self.field("", c, chat: true)], prep + first + "✉{1200}" + key, watching: w, end: 1000).texts[0], key, what + ", một giây sau")
            }
            XCTAssertEqual(Self.play(.vni, [Self.field("", c, chat: true)], "ban✉{1200}1{60}⏎", watching: w).sent, ["ban", "1"], "1 ⏎ cách nhau 60 ms, con trỏ \(c), có theo dõi \(w)")
        } } }
        // Hai phím đầu của tin mới đều là dấu của chữ cũ, phím thứ hai tới đúng lúc phép kiểm của phím đầu đang dở.
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for away in [350, 700, 1200] { for gap in stride(from: 20, through: 130, by: 5) { for known in [0.0, 0.45, 1e9] {
            for (m, first, next, want) in [(InputMethod.vni, "ban", "1{\(gap)}5h ", "15h "), (.telex, "ban", "s{\(gap)}f ", "sf ")] {
                XCTAssertEqual(Self.play(m, [Self.field("", c, chat: true)], first + "✉{\(away)}" + next, known: known, watching: w).texts[0], want, "\(first) ✉ {\(away)}\(next), con trỏ \(c), có theo dõi \(w), biết sau \(known)")
            }
        } } } } }
        // Con trỏ chuột nằm yên trên nút gửi từ tin trước, và macOS chưa báo cú bấm: không có gì để nghi, nên chỉ xem lại khi tay đã ngừng (hay nhờ các phím gõ sau đó). Vẫn không mất chữ nào.
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for away in [350, 550] { for gap in [90, 160, 400, 1000] {
            for (m, first, next, want) in [(InputMethod.vni, "ban", "1{\(gap)} cai1 ", "1 cái "), (.vni, "ban", "1{\(gap)}5h ", "15h "), (.telex, "ban", "s{\(gap)}ao ", "sao "), (.vni, "xin ban", "5{\(gap)} phu1t ", "5 phút ")] {
                XCTAssertEqual(Self.play(m, [Self.field("", c, chat: true)], first + "✉{\(away)}" + next, watching: w, pointer: false).texts[0], want, "chuột nằm yên: \(first) ✉ {\(away)}\(next), con trỏ \(c), có theo dõi \(w)")
            }
            if gap >= 400 { XCTAssertEqual(Self.play(.vni, [Self.field("", c, chat: true)], "ban✉{\(away)}1{\(gap)}⏎", watching: w, pointer: false).sent, ["ban", "1"], "chuột nằm yên: ban ✉ {\(away)}1{\(gap)}⏎, con trỏ \(c), có theo dõi \(w)") }
        } } } }
        // Từ gửi đi đã từng được bấm chuột vào giữa: điều đó chỉ đúng cho phím ngay sau cú bấm.
        for c in RestInsideAWordTests.Caret.allCases { for w in [true, false] { for known in [0.0, 0.45, 1e9] {
            for (m, first, sent, next, want) in [(InputMethod.vni, "o{500}«1»{700}72", "ờ", "1 cai1 ", "1 cái "), (.vni, "a{500}«1»{700}n", "an", "1 cai1 ", "1 cái "), (.vni, "da{500}←→{700}5", "dạ", "1h ", "1h "), (.telex, "u{500}«1»{700}wf", "ừ", "sao ", "sao ")] where c == .shown || !w || first.hasPrefix("d") {        // (một chữ cái chưa đủ cho biết một ô như vậy trong trình duyệt là ô thường hay terminal: nó đi nguyên văn)
                let p = Self.play(m, [Self.field("", c, chat: true)], first + "✉{1200}" + next, known: known, watching: w)
                XCTAssertEqual(p.sent + p.texts, [sent, want], "\(first) ✉ \(next), con trỏ \(c), có theo dõi \(w), biết sau \(known)")
            }
        } } }
    }

    /// Nhịp gõ của chính các lần con số nháy ra ở Zalo và ứng dụng Claude ngày 28/12/2026 (nhật ký chỉ ghi loại phím và giờ, không ghi chữ): ⌫ vài cái, nghỉ, gõ lại từ ấy; dấu câu rồi gõ tiếp; nghỉ ngay
    /// trước phím dấu. Không con số nào được hiện ra.
    func testRhythmsOfRealFlashes() {
        for (script, want) in [("xin chao ka⌫⌫{1520}b{53}a{122}n{128}5 ", "xin chao bạn "), ("xin chao k⌫{1819}b{147}a{143}5 ", "xin chao bạ "), ("xin chao ka⌫{399}⌫{1142},{162} {119}b{135}a{66}5 ", "xin chao , bạ "),
                               ("xin chao ka⌫{140}⌫{7897}b{122}a{97}n{84}5 ", "xin chao bạn "), ("xin ca2 {168}ba {118}b{57}a{127}n{57}5 ", "xin cà ba bạn "), ("xin ba{1360}5 ", "xin bạ "),
                               ("xin chao{1200},{143} {145}n{67}g{128}h{33}i{134}4 ", "xin chao, nghĩ "), ("xin k{100}⌫{1724}b{100}a{80}n{187}5 ", "xin bạn ")] {
            for c in RestInsideAWordTests.Caret.allCases { for w in [true, false] { for start in ["", "hôm nay "] {
                let p = Self.play(.vni, [Self.field(start, c)], script, watching: w)
                XCTAssertEqual(p.texts[0], start + want, "\(script), con trỏ \(c), có theo dõi \(w)")
                XCTAssertFalse(p.seen.contains { $0.text.contains { $0.isNumber } }, "con số hiện ra: \(script), con trỏ \(c), có theo dõi \(w), ô có sẵn \(start.debugDescription)")
            } } }
        }
    }

    /// Ngay sau ⏎, trang còn bận: câu trả lời vừa có là của câu hỏi trước, trình duyệt vẫn đang cho thấy tin vừa gửi ("uwcs" từng ra "uức").
    func testWordRightAfterReturnOnABusyPage() {
        for c in RestInsideAWordTests.Caret.allCases { for busy in [0, 30, 60, 90, 120, 200] { for gap in [60, 90, 150, 300] { for w in [true, false] {
            for (m, first, next, want) in [(InputMethod.telex, "banj", "uwcs ", "ức "), (.telex, "chaof", "ow ", "ơ "), (.vni, "ba5n", "u71c ", "ức "), (.vni, "cha2o", "d9i ", "đi ")] {
                let p = Self.play(m, [Self.field("", c, chat: true)], first + "‖\(busy)‖⏎{\(gap)}" + next, watching: w)
                XCTAssertEqual(p.texts[0], want, "\(first) ⏎ \(next) sau \(gap) ms, trang bận \(busy) ms, con trỏ \(c), có theo dõi \(w)")
            }
        } } } }
    }

    /// Trang có một hàng việc của riêng nó, bộ gõ chỉ đoán được nó còn nợ gì: hai câu trả lời vẫn chưa là bằng chứng ("tiê6ng").
    func testPageWithAQueueOfItsOwn() {
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for primed in ["", "cu5 "] { for work in ["‖50‖‖50‖‖50‖", "‖16‖‖16‖‖16‖‖16‖‖16‖‖16‖", "‖30‖‖80‖", "‖120‖", "‖8‖‖8‖‖8‖"] { for at in [0, 5, 10, 20, 35, 60, 90] { for gap in [100, 450] {
            let p = Self.play(.vni, [Self.field("", c)], primed + "tie{1200}6", watching: w, guesses: true, end: Double(at)); for part in work.split(separator: "‖") { p.busy(Double(part)! / 1000) }
            p.wait(Double(max(1, gap - at))); for k in "ng " { p.press(k, ms: k == "n" ? 1 : 90) }; p.done()
            XCTAssertEqual(p.texts[0], (primed.isEmpty ? "" : "cụ ") + "tiêng ", "việc \(work) lúc \(at) ms, phím kế sau \(gap) ms, con trỏ \(c), có theo dõi \(w), đã có dấu trước \(!primed.isEmpty)")
        } } } } } }
    }

    /// Một cửa sổ có ô thường và ô EditContext (ô chat bên cạnh ô soạn mã), đều không cho biết con trỏ ở đâu: ô này báo lại các lần sửa không nói gì về ô kia.
    func testTwoKindsOfFieldInOneWindow() {
        let kinds = RestInsideAWordTests.Caret.allCases
        for a in kinds { for b in kinds { for first in [true, false] { for known in [0.0, 1e9] { for w in [true, false] {
            for (m, warm, warmed) in [(InputMethod.vni, "cu5 to6i ", "cụ tôi "), (.telex, "cuj tooi ", "cụ tôi ")] {
                for (keys, want) in m == .vni ? [("tie{1200}6ng ", "tiêng "), ("tie6{1200}1ng ", "tiếng "), ("cu{1200}5 ", "cụ ")] : [("tie{1200}eng ", "tiêng "), ("tiee{1200}sng ", "tiếng "), ("as{1200}k ", "ask ")] {
                    let p = Self.play(m, [Self.field("", a, editContext: first), Self.field("", b, editContext: !first)], warm + "{500}②{700}" + keys, known: known, watching: w)
                    XCTAssertEqual(p.texts, [warmed, want], "\(warm)②\(keys), con trỏ \(a) / \(b), EditContext ở ô \(first ? 1 : 2), biết sau \(known), có theo dõi \(w)")
                }
            }
        } } } } }
    }

    /// Ô chat của một extension trong VS Code (khung nhúng, không cho biết con trỏ ở đâu): bấm chuột ra sau một từ có sẵn rồi bấm phím dấu. Terminal của VS Code thì ở khung chính, nên phím giữ lại được: dấu
    /// hiện ra ngay, không con số nào.
    func testClickBehindAWordInAnEmbeddedBox() {
        for frame in [true, false] { for known in [0.0, 0.45, 1e9] { for gap in [350, 700, 1300] {
            for (start, key, want) in [("ba", "5", "bạ"), ("xin ba", "5", "xin bạ"), ("xin lơ", "2", "xin lờ"), ("tôi gửi", "4", "tôi gữi")] {
                let p = Self.play(.vni, [Self.field("", frame ? .hidden : .shown, frame: frame), Self.field(start, .hidden, frame: true)], "cu5{500}②{\(gap)}" + key, known: known)
                XCTAssertEqual(p.texts, ["cụ", want], "[\(start)]\(key) sau \(gap) ms, biết sau \(known)")
                XCTAssertFalse(p.seen.contains { $0.text.contains(key) }, "[\(start)]\(key) sau \(gap) ms, biết sau \(known): con số hiện ra")
            }
        } } }
    }
}
