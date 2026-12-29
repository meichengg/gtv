import Foundation
import XCTest
@testable import VietEngine

/// Vừa gửi một tin bằng nút bấm, vừa bấm sang ô khác, hay cửa sổ có nhiều kiểu ô: phím đầu tiên sau đó thường lại là một phím dấu của chữ CŨ ("1", "5", "s"). Bộ gõ giữ nó, hỏi trang, sửa rồi kiểm lại: không
/// chữ nào được mất, không con số nào được thừa ra ở bất kì ô nào. (Người rà độc lập của 1.21 tìm ra các ca này trên những bản nháp trước.)
final class NewMessageAfterARestTests: XCTestCase {
    /// `script`: các phím; {n}: phím kế tiếp sau n ms; ①②: bấm chuột ra sau chữ của ô ấy; «n»: bấm vào chỗ thứ n của ô đang gõ; ✉: nút gửi; ‖n‖: trang bận n ms.
    static func play(_ m: InputMethod, _ fields: [ChromiumTab.Field], _ script: String, known: Double = 1e9, watching: Bool = true, guesses: Bool = false, step: Double = 90, end: Double = 6000, pointer: Bool = true, answer: Double = 0.0005, cost: Double = 0.004, tune: (ChromiumTab) -> Void = { _ in }) -> ChromiumTab {
        var fields = fields; for i in fields.indices { (fields[i].x, fields[i].y) = (100, 500 - 60 * Double(i)) }
        let p = ChromiumTab(m, fields); (p.cost, p.eager, p.watching, p.pointerCounts, p.answerTime) = (cost, true, watching, pointer, answer); tune(p); p.wait(1500); if guesses { p.queue = PageQueue() }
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

    /// Tin vừa gửi bằng nút bấm có mấy từ, tin sau chỉ có một chữ một dấu ("ạ"): trang đã báo ô chỉ còn chữ ấy, nên dấu hiện ra ngay. (Tới 1.21.0 chuỗi cũ còn được nhớ và một chữ thì chưa đủ làm chứng: dấu hiện chậm
    /// một phần tư giây, hay đợi phím kế tiếp — CKEditor 5, Ace ở Helium, IME Lab 52453036420.)
    func testOneLetterAfterTheBoxWasEmptied() {
        for (known, pointer) in [(0.0, true), (0.2, true), (1e9, true), (1e9, false)] { for c in RestInsideAWordTests.Caret.allCases { for gap in [70, 134] { for script in [nil, 0.0, 6] { for arrow in [false, true] { for hides in [false, true] { for click in [false, true] {
            for (m, first, a, b, want) in [(InputMethod.vni, "a1 o6ng u7 ", Character("a"), Character("5"), "ạ"), (.vni, "d9a38ng ca61p ", "d", "9", "đ"), (.telex, "chaof em ", "a", "j", "ạ"), (.vni, "xin chao ban", "o", "6", "ô")] {
                // Gửi bằng nút bấm, hay chính trang tự xoá ô bằng script (nó xử lý ⏎ xong mới xoá): không có cú bấm nào cả.
                let p = Self.play(m, [Self.field("", c, chat: true)], first + (script == nil ? "✉" : ""), known: known, end: 900, pointer: pointer) { $0.emptyHides = hides }
                // (Dòng trống có khi cao thấp khác dòng có chữ: chỗ con trỏ trên màn hình không nói lên gì.)
                if let script { p.wait(900); (p.fields[0].units, p.fields[0].caret) = ([], 0); p.layout(script); p.wait(900) }
                if click { p.clickAt(0, knownAfter: 0); p.wait(700) }          // bấm lại vào ô rồi mới gõ
                if arrow { p.press("→", ms: 300); p.wait(700) }
                p.press(a, ms: 90); p.press(b, ms: Double(gap))
                p.wait(45)
                XCTAssertEqual(p.texts[0], want, "\(first)✉ \(a)\(b) cách \(gap) ms, trang tự xoá \(script.map { "\($0)" } ?? "không"), có → \(arrow), bấm lại vào ô \(click), con trỏ \(c), chuột có dời \(pointer), biết sau \(known), ô trống không cho biết con trỏ \(hides): 45 ms sau phím dấu")
                p.wait(1500)
                XCTAssertEqual(p.texts[0], want, "\(first)✉ \(a)\(b)")
            }
        } } } } } } }
    }

    /// CodeMirror 5 ở Chromium: trang tự xử lý ⌫, làm trống ô nhập ẩn, và trình duyệt không được báo. Không chữ nào được mọc thừa hay sai thứ tự; từ gõ sau ⌫ đúng như thường. (Tới 1.21.0: "đảng ẳ".)
    func testBackspaceHandledByThePage() {
        for step in [120.0, 80, 50] { for cost in [0.004, 0.015] {
            for (m, keys, want) in [(InputMethod.vni, "d9a3k⌫ng ca61p ", ["đảng cấp "]), (.vni, "xin chao⌫⌫ba5n ", ["xin chbạn "]), (.vni, "tie61ng⌫ ba5n o7i ", ["tiến bạn ơi "]), (.vni, "to6i⌫⌫⌫to6i d9i ", ["tôi đi "]), (.vni, "ba5n⌫⌫⌫ma21y ba2 ", ["máy bà "]),
                                    (.vni, "cha2o⌫1 ba5n ", ["chà1 bạn ", "chà bạn "]), (.telex, "chaof⌫⌫⌫⌫ddawngr ", ["đẳng "]), (.vni, "a1⌫a1 a1⌫⌫⌫o6ng ", ["ông "]), (.vni, "cha2o ba5n nha⌫⌫⌫⌫⌫⌫ ba5n ", ["chào b bạn "]), (.vni, "vie65t⌫t nam ho5c ", ["việt nam học "]), (.vni, "d9a3k⌫8ng ", ["đả8ng "]), (.telex, "chaof⌫s ban ", ["chàs ban ", "chà ban "])] {
                var f = Self.field(); f.document = []; f.breaks = 1           // (ô nhập vừa bị làm trống vẫn nhận lần sửa ở chữ thứ hai: "đảẳ", IME Lab 52453036420)
                let p = Self.play(m, [f], keys, guesses: true, step: step, end: 900, cost: cost)
                XCTAssertTrue(want.contains(p.texts[0]), "\(keys) mỗi \(step) ms, trang bận \(cost): \(p.texts[0]) — \(p.seen.map(\.text))")
            }
        } }
    }

    /// Ô bảng tính của Google Sheets, chữ vừa bật đậm ở TinyMCE hay CKEditor 5: trước chữ đầu tiên có ký tự vô hình của trang, một lúc sau trang tự bỏ nó đi mà trình duyệt không được báo. Dừng tay lúc nào thì dấu cũng đúng chỗ.
    /// (Tới 1.21.0, IME Lab 52471257114: "cuụ", "aá", "9ẳng".)
    func testInvisibleCharacterThePageTakesOut() {
        for filler in ["\u{FEFF}", "\u{2060}\u{2060}\u{2060}\u{2060}\u{2060}\u{2060}\u{2060}", "\u{200B}"] { for tidy in [0.004, 0.06, 0.25] { for c in RestInsideAWordTests.Caret.allCases { for attach in [false, true] {
            for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "d{420}9a{420}38ng ", "đẳng "), (.vni, "cu{420}5", "cụ"), (.vni, "a{420}1", "á"), (.vni, "A{420}1 ", "Á "), (.telex, "tieng{420}es ", "tiếng "), (.telex, "uw{420}s ", "ứ "),
                                    (.telex, "w{420}s ", "ứ "), (.vni, "xin{420} cha{420}2o ba{420}5n ", "xin chào bạn "), (.vni, "tie61nk⌫g ", "tiếng "), (.vni, "15 a1 ", "15 á "), (.vni, "d9i{1300}5 ", "đị ")] {
                // (Bảy ký tự của CKEditor 5 thì trang bỏ ngay khi có chữ. Ô không cho biết con trỏ mà bị gắn lại giữa từ, từ chỉ có một chữ: chưa có gì làm chứng.)
                if filler.count > 1, tidy > 0.1 || keys.hasPrefix("cu") || keys.hasPrefix("tieng") { continue }
                if attach, c == .hidden, keys == "a{420}1" { continue }
                var f = Self.field("", c); f.filler = filler; f.tidy = tidy
                let p = ChromiumTab(m, [f]); (p.eager, p.pointerCounts) = (true, false); p.wait(1500)
                var ms = 110.0, number: String?, first = true
                for k in keys {
                    if k == "{" { number = ""; continue }
                    if k == "}" { ms = Double(number!)!; number = nil; continue }
                    if number != nil { number!.append(k); continue }
                    p.press(k, ms: ms); ms = 110
                    // (Sheets mở ô ngay ở chữ đầu tiên: macOS gắn lại bộ gõ giữa từ.)
                    if first, attach { p.wait(40); p.attachedAgain(); p.watch.reset() }
                    first = false
                }
                p.wait(1500)
                XCTAssertEqual(p.texts[0], want, "\(keys), trang bỏ ký tự ấy sau \(tidy) giây, con trỏ \(c), gắn lại \(attach): \(p.seen.map(\.text))")
                XCTAssertFalse(p.texts[0].contains(filler), "\(keys)")
                // (Gắn lại ngay sau chữ đầu tiên: từ ấy vẫn là nó, con số không được hiện ra.)
                if attach, filler == "\u{FEFF}", c == .shown, !keys.contains("k") { XCTAssertEqual(p.flashes, 0, "\(keys), trang bỏ ký tự ấy sau \(tidy) giây, gắn lại giữa từ: \(p.seen.map(\.text))") }
            }
        } } } }
    }

    /// Slate (Discord), Quill (Slack): ký tự vô hình ấy nằm trong và quanh một mục liền khối — tên được nhắc, biểu tượng riêng. Lần thay nào chạm tới nó thì cả mục bị xoá: chỉ được sửa đúng từ đang gõ.
    func testMentionsAndEmojiStay() {
        let z = "\u{FEFF}"
        for (had, typed, want) in [("\(z)@Bob cho mình hỏi ban", "5", "\(z)@Bob cho mình hỏi bạn"), ("\(z)\(z)@Bob cho", "2", "\(z)\(z)@Bob chò"), ("\(z)@Bob\(z)", "d9a38ng ", "\(z)@Bob\(z)đẳng "),
                                   ("xin \(z)", "a1 ba5n ", "xin \(z)á bạn "), ("\(z)\(z)", "d9i d9a6u ", "\(z)\(z)đi đâu "), ("a\n\(z)\(z)", "cu5 ", "a\n\(z)\(z)cụ "), ("\(z)@Bob\(z) xin ban", "5", "\(z)@Bob\(z) xin bạn"),
                                   ("\(z)@Bob\(z) ", "cha2o ba5n ", "\(z)@Bob\(z) chào bạn "), ("xin \(z) ", "⌫a1 ", "xin \(z)á "), ("\(z)😀\(z)ban", "5 ", "\(z)😀\(z)bạn ")] {
            for c in RestInsideAWordTests.Caret.allCases { for attach in [false, true] { for ms in [40.0, 110, 420] { for cost in [0.004, 0.09] {
                // (Ô không cho biết con trỏ, chưa gõ gì ở đó mà phím đầu tiên đã là phím dấu: không có gì cho biết trước con trỏ là chữ nào.)
                if c == .hidden, typed.count == 1 { continue }
                let p = ChromiumTab(.vni, [Self.field(had, c)]); (p.eager, p.pointerCounts, p.cost) = (true, false, cost); p.wait(1500)
                if attach { p.attachedAgain(); p.watch.reset(); p.wait(600) }
                for k in typed { p.press(k, ms: ms) }
                p.wait(1500)
                XCTAssertEqual(p.texts[0], want, "\(typed) mỗi \(ms) ms sau \(had.debugDescription), con trỏ \(c), gắn lại \(attach), trang bận \(cost): \(p.seen.map(\.text))")
            } } } }
        }
    }

    /// CKEditor 5 ở Chromium: trang tự xoá ký tự ở ⌫ mà trình duyệt không được báo. Chữ còn đủ trong ô: từ vừa ⌫ vẫn đổi dấu được, không phím nào hiện thô.
    func testBackspaceTheBrowserIsNotToldAbout() {
        for step in [120.0, 80, 50] { for cost in [0.004, 0.015] {
            for (m, keys, want) in [(InputMethod.vni, "d9a3k⌫8ng ", "đẳng "), (.vni, "cha2o ba5n nha⌫⌫⌫⌫⌫2n vie65t", "chào bàn việt"), (.vni, "cha2o⌫1o ", "cháo "), (.telex, "vieejtg⌫ nam hoafn⌫ ", "việt nam hoà "), (.vni, "xin cha2o⌫⌫a1 ", "xin chá "), (.vni, "cu5t⌫1 ", "cú "),
                                    (.vni, "tie61ng⌫⌫t5 ", "tiệt "), (.telex, "chaof⌫s ban ", "chá ban ")] {
                var f = Self.field(); f.quietErase = true
                let p = Self.play(m, [f], keys, guesses: true, step: step, end: 900, cost: cost)
                XCTAssertTrue([want, want.replacingOccurrences(of: "hoà", with: "hòa")].contains(p.texts[0]), "\(keys) mỗi \(step) ms, trang bận \(cost): \(p.texts[0]) — \(p.seen.map(\.text))")
                if !keys.contains("k") { XCTAssertEqual(p.flashes, 0, "\(keys) mỗi \(step) ms, trang bận \(cost): \(p.seen.map(\.text))") }        // (gõ nhầm "k": từ trả về nguyên các phím là đúng)
            }
        } }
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
        // Trang trả lời chậm hơn VS Code (Zalo: 2–5 ms mỗi câu, mỗi phím bận 20–40 ms): con số vẫn ra ngay, không đợi phím kế tiếp.
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for answer in [0.002, 0.005, 0.008, 0.017] { for cost in [0.004, 0.02, 0.04] { for known in [0.0, 0.45, 1e9] {
            let p = Self.play(.vni, [Self.field("", c, chat: true)], "xin chao ban✉{1200}1", known: known, watching: w, end: 700, answer: answer, cost: cost)
            XCTAssertEqual(p.texts[0], "1", "0,7 giây sau, trang trả lời mỗi câu \(answer) giây, mỗi phím bận \(cost) giây, con trỏ \(c), có theo dõi \(w), biết sau \(known)")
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

    /// Ô soạn tin của ứng dụng Claude: không cho biết con trỏ ở đâu, và không báo lại một lần sửa để con trỏ nguyên chỗ (nhật ký 28/12/2026, 9 trên 9 lần). Nghỉ tay giữa từ mà không đụng tới chuột thì
    /// không con số nào được hiện ra. (Trừ khi dấu rơi vào đúng chữ cái đầu tiên của ô: chỗ ấy không cách nào xem lại được, phím còn ra thô một nhịp.)
    func testRestInABoxThatKeepsQuiet() {
        for (script, want) in [("xin chao ka⌫⌫{1520}b{53}a{122}n{128}5 ", "xin chao bạn "), ("xin chao k⌫{1819}b{147}a{143}5 ", "xin chao bạ "), ("xin ba{1360}5 ", "xin bạ "), ("xin ba{1360}5{700}n ", "xin bạn "),
                               ("xin chao{1200},{143} {145}n{67}g{128}h{33}i{134}4 ", "xin chao, nghĩ "), ("vie{1100}6{900}5t ", "việt "), ("d{2000}9i{1200} ", "đi "), ("to{400}6{400}i ", "tôi ")] {
            for c in RestInsideAWordTests.unseen { for quiet in [true, false] { for w in [true, false] { for start in ["", "cu5 ", "to6i d9i "] {
                let p = Self.play(.vni, [Self.field("", c, chat: true, editContext: quiet)], start + script, watching: w), shown = ["": "", "cu5 ": "cụ ", "to6i d9i ": "tôi đi "][start]!
                XCTAssertEqual(p.texts[0], shown + want, "\(start)\(script), con trỏ \(c), im lặng \(quiet), có theo dõi \(w)")
                if !quiet || !start.isEmpty, !start.isEmpty || !script.hasPrefix("d{") { XCTAssertFalse(p.seen.contains { $0.text.contains { $0.isNumber } }, "con số hiện ra: \(start)\(script), con trỏ \(c), im lặng \(quiet), có theo dõi \(w)") }
            } } } }
        }
        for (script, want) in [("a{1300}1 ", "á "), ("u{1500}72 ", "ừ "), ("a{2500}5", "ạ"), ("o{1200}7{1200}2 ", "ờ ")] { for c in RestInsideAWordTests.unseen { for quiet in [true, false] { for w in [false] {
            let p = Self.play(.vni, [Self.field("", c, chat: true, editContext: quiet)], script, watching: w)
            XCTAssertEqual(p.texts[0], want, "\(script), con trỏ \(c), im lặng \(quiet), có theo dõi \(w)")
        } } } }
    }

    /// Ô của một trình soạn (ProseMirror: ứng dụng Claude; Lexical, Quill, Slate): trống rồi vẫn nhận lần sửa ở chữ thứ hai, thứ ba, con trỏ thì đứng trước hay sau nó. "ban", nút gửi, "sao" từng ra "ao án" ở ProseMirror thật.
    func testSendButtonInTheBoxOfAnEditor() {
        for c in RestInsideAWordTests.Caret.allCases { for w in [true, false] { for (own, ahead) in [(1, false), (1, true), (2, true)] { for known in [0.0, 0.2, 0.45, 1e9] { for away in [350, 700, 1200] { for cost in [0.004, 0.02] {
            for (m, first, next, want) in [(InputMethod.vni, "ban", "1 cai1 ", "1 cái "), (.vni, "tha", "1 cai1 ", "1 cái "), (.vni, "xin ban", "5 phu1t ", "5 phút "), (.vni, "o", "7 cai1 ", "7 cái "), (.vni, "cu5", "15h ", "15h "), (.telex, "ban", "sao ", "sao "), (.telex, "cuj", "w ", "ư "), (.telex, "tu", "was ", "ứa "), (.vni, "ban", "d9a38ng ", "đẳng ")] where !w || first != "o" {        // (một chữ cái chưa đủ cho biết một ô như vậy trong trình duyệt)
                var f = Self.field("", c, chat: true); (f.breaks, f.breaksAhead) = (own, ahead)
                let p = Self.play(m, [f], "cu5 to6i⏎{600}" + first + "{500}✉{\(away)}" + next, known: known, watching: w, cost: cost)
                XCTAssertEqual(p.texts[0], want, "\(first) ✉ {\(away)}\(next), con trỏ \(c), \(own) ký tự riêng, con trỏ sau \(ahead), có theo dõi \(w), biết sau \(known), mỗi phím \(cost) giây")
            }
        } } } } } }
    }

    /// Ô nhiều dòng còn sống mà dòng đầu đọc giống hệt chữ vừa sửa ("ôi", xuống dòng, "thôi"): không phải một ô đã trống vừa nhận lần sửa. (Ở một bản nháp: "6thôi6".)
    func testFirstLineThatReadsLikeTheEdit() {
        for c in RestInsideAWordTests.Caret.allCases { for w in [true, false] { for quiet in [true, false] { for rest in [350, 600, 1200] { for cost in [0.002, 0.012] {
            for (m, script, want) in [(InputMethod.vni, "o6i⏎thoi{\(rest)}6 ", "ôi\nthôi "), (.vni, "o7i⏎tro72i{\(rest)} o7{\(rest)}i ", "ơi\ntrời ơi "), (.vni, "a1⏎ba{\(rest)}1 ", "á\nbá "), (.vni, "a1⏎ba{\(rest)}1", "á\nbá"), (.telex, "ooi⏎tho{\(rest)}oi ", "ôi\nthôi ")] {
                let p = Self.play(m, [Self.field("", c, editContext: quiet)].map { var f = $0; f.multi = true; return f }, script, watching: w, cost: cost)
                XCTAssertEqual(p.texts[0], want, "\(script), con trỏ \(c), im lặng \(quiet), có theo dõi \(w), mỗi phím \(cost) giây")
            }
        } } } } }
    }

    /// Trang trả lời rồi mà báo cáo của nó còn đến muộn hơn chục mili giây, ngay sau nút gửi: tin mới không được dính chữ của tin cũ ("1án cái"), cũng không mất phím đầu.
    func testSendButtonOnAPageThatReportsLate() {
        for c in RestInsideAWordTests.Caret.allCases { for report in [0.001, 0.009, 0.012, 0.02] { for cost in [0.004, 0.02] { for known in [0.0, 0.45, 1e9] { for away in [700, 1200] {
            for (m, first, next, want) in [(InputMethod.vni, "ban", "1 cai1 ", "1 cái "), (.vni, "xin ban", "5 phu1t ", "5 phút "), (.telex, "ban", "sao ", "sao ")] {
                let p = Self.play(m, [Self.field("", c, chat: true)], first + "{900}✉{\(away)}" + next, known: known, watching: false, step: 95, cost: cost) { $0.reportDelay = report }
                XCTAssertEqual(p.texts[0], want, "\(first) ✉ {\(away)}\(next), con trỏ \(c), báo sau \(report), mỗi phím \(cost) giây, biết sau \(known)")
            }
        } } } } }
    }

    /// Chuột nằm yên trên nút gửi, bấm mà không ai báo cho bộ gõ (điều khiển máy từ xa; hay phím đầu tới trong nửa giây): mấy phím đầu của tin mới vẫn không được mất, dù chúng là dấu của chữ vừa gửi, triệt tiêu
    /// nhau, hay sửa vào chính chữ đầu ô. (Người rà độc lập, 28/12/2026: ở một bản nháp "123" mất cả ba phím, "1h" ra "o721h", "2 cái" ra "ư2 cái".)
    func testSendButtonUnderAParkedPointer() {
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for (rest, away, known) in [(900, 700, 1e9), (1500, 1200, 1e9), (900, 300, 0.45)] { for step in [90.0, 130] {
            for (m, first, next, want) in [(InputMethod.vni, "la2m", "123 ", "123 "), (.vni, "o72", "1h ", "1h "), (.vni, "u72", "2 cai1 ", "2 cái "), (.vni, "xin ban", "10h ", "10h "), (.vni, "xin ban", "15h ", "15h "),
                                           (.telex, "owf", "sao ", "sao "), (.telex, "banj", "ro ", "ro ")] {
                let p = Self.play(m, [Self.field("", c, chat: true)], first + "{\(rest)}✉{\(away)}" + next, known: known, watching: w, step: step, pointer: false)
                XCTAssertEqual(p.texts[0], want, "\(first), nghỉ \(rest), ✉ {\(away)}\(next), con trỏ \(c), có theo dõi \(w), biết sau \(known), \(Int(step)) ms một phím")
            }
        } } } }
    }

    /// macOS báo cú bấm nút gửi đúng lúc phím thứ hai, thứ ba của tin mới tới (macOS 27: mỗi nửa giây một lần), mà trang thì còn đang bận: cú bấm ấy là của TRƯỚC phím đầu, không phải giữa hai phím.
    /// ("nghiêng", nút gửi, "gia2" từng ra "ìa"; "5 phút" ở VS Code thật từng mất số 5.)
    func testClickPublishedLateBehindTheSendButton() {
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for cost in [0.004, 0.03, 0.06] { for step in [60.0, 110] { for away in [350, 450] { for later in [20.0, 70, 130, 200, 290] { for answer in [0.0005, 0.004, 0.02] where (cost + answer) * 1000 < step {          // (trang không theo kịp tay gõ thì từ ấy ra dấu lúc tay nghỉ)
            for (m, first, next, want) in [(InputMethod.vni, "nghie6ng", "gia2 ", "già "), (.vni, "gia2", "123 ", "123 "), (.vni, "xin ban", "5 phu1t ", "5 phút "), (.vni, "ban", "1 cai1 ", "1 cái "), (.telex, "ban", "sao ", "sao ")] {
                let p = Self.play(m, [Self.field("", c, chat: true)], first + "✉{\(away)}" + next, known: (Double(away) + later) / 1000, watching: w, step: step, answer: answer, cost: cost)
                XCTAssertEqual(p.texts[0], want, "\(first) ✉ {\(away)}\(next), biết sau phím đầu \(later) ms, mỗi phím \(cost) giây, \(Int(step)) ms một phím, trả lời \(answer), con trỏ \(c), có theo dõi \(w)")
            }
        } } } } } } }
    }

    /// Dấu vừa gõ sau một quãng nghỉ, trang đang khựng, tay đã bấm sang ô khác: phím dấu ấy không bao giờ được hiện ra ở ô mới.
    func testMouseTakenRightAfterAMark() {
        for a in RestInsideAWordTests.unseen { for b in RestInsideAWordTests.unseen { for quiet in [true, false] { for w in [true, false] { for stall in [0, 120, 250] { for away in [60, 150, 300] { for known in [0.0, 0.45, 1e9] {
            let p = Self.play(.vni, [Self.field("", a, editContext: quiet), Self.field("to", b)], "xin cu{990}‖\(stall)‖5{\(away)}②{500}1 ", known: known, watching: w)
            XCTAssertEqual(p.texts, ["xin cụ", "tó "], "con trỏ \(a) / \(b), im lặng \(quiet), có theo dõi \(w), trang khựng \(stall) ms, bấm sau \(away) ms, biết sau \(known)")
        } } } } } } }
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

    /// Sau ⏎, trang báo về muộn hơn câu trả lời của nó cả chục mili giây: chữ đầu của tin mới không được coi là "ai đó vừa bấm chuột" ("Đúng" từng ra "D9úng" ở bản nháp).
    func testLateReportAfterReturn() {
        for c in RestInsideAWordTests.Caret.allCases { for report in [0.001, 0.006, 0.012, 0.02, 0.03] { for cost in [0.002, 0.008, 0.016] { for step in [70.0, 95, 130] { for w in [true, false] { for guesses in [true, false] {
            for (m, first, next, want) in [(InputMethod.vni, "xin 123", "D9u1ng ", "Đúng "), (.vni, "cha2o", "Vie65t ", "Việt "), (.telex, "xin", "DDungs ", "Đúng ")] {
                let p = Self.play(m, [Self.field("", c, chat: true)], first + "⏎" + next, watching: w, guesses: guesses, step: step, cost: cost) { $0.reportDelay = report }
                XCTAssertEqual(p.texts[0], want, "\(first)⏎\(next), con trỏ \(c), báo sau \(report) giây, mỗi phím \(cost) giây, \(Int(step)) ms một phím, có theo dõi \(w), đoán \(guesses)")
            }
        } } } } } }
    }

    /// Bấm sang một ô khác lúc ở đó có sẵn chữ, rồi bấm phím dấu ngay — ô có con trỏ hay không, cú bấm được biết sớm hay muộn, bộ gõ chỉ đoán được trang còn nợ gì. ("cha1" từng nằm lại ở bản nháp.)
    func testMarkInAnotherBox() {
        for a in [RestInsideAWordTests.Caret.shown, .hidden] { for b in [RestInsideAWordTests.Caret.shown, .hidden] { for known in [0.0, 0.2, 0.45, 1e9] { for guesses in [true, false] { for gap in [400, 900, 1500] {
            for (there, key, want) in [("xin cha", "1", "xin chá"), ("xin lơ", "2", "xin lờ"), ("tôi go", "4", "tôi gõ")] {
                let p = Self.play(.vni, [Self.field(there, a), Self.field("ban", b)], "②{400} ban{300}①{\(gap)}" + key, known: known, watching: false, guesses: guesses)
                XCTAssertEqual(p.texts, [want, "ban ban"], "[\(there)]\(key) sau \(gap) ms, con trỏ \(a) / \(b), biết sau \(known), đoán \(guesses)")
            }
        } } } } }
    }

    /// ⏎ được macOS giao tới đúng giữa một câu hỏi của bộ gõ, lúc nó đang giữ phím dấu cuối: dấu phải vào tin này, không rơi sang tin sau.
    func testReturnInsideAQuestion() {
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for cost in [0.002, 0.01, 0.025] {
            func run(_ at: Int, _ late: Bool, _ loses: Bool) -> ChromiumTab {
                let p = RestInsideAWordTests.page(.vni, "", c, chat: true, watching: w); p.cost = cost; RestInsideAWordTests.type(p, "xin cu", ms: 90); p.wait(1200)
                p.nest.at = at; p.nest.late = late; p.nest.loses = loses; p.typeNesting("5⏎", ms: { _ in 90 }); p.done(); return p
            }
            let plain = run(0, false, false); XCTAssertEqual(plain.sent, ["xin cụ"], "con trỏ \(c), có theo dõi \(w)")
            for at in stride(from: 1, through: plain.nest.questions, by: 1) { for (late, loses) in [(false, true), (true, false), (false, false)] {
                let p = run(at, late, loses)
                XCTAssertTrue(p.sent == ["xin cụ"] && p.texts[0].isEmpty, "câu hỏi \(at)/\(plain.nest.questions), muộn \(late), mất ô \(loses), con trỏ \(c), có theo dõi \(w), mỗi phím \(cost) giây: \(p.sent), \(p.texts)")
            } }
        } } }
    }

    /// Trang có một hàng việc của riêng nó, bộ gõ chỉ đoán được nó còn nợ gì: hai câu trả lời vẫn chưa là bằng chứng ("tiê6ng").
    func testPageWithAQueueOfItsOwn() {
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for primed in ["", "cu5 "] { for work in ["‖50‖‖50‖‖50‖", "‖16‖‖16‖‖16‖‖16‖‖16‖‖16‖", "‖30‖‖80‖", "‖120‖", "‖8‖‖8‖‖8‖"] { for at in [0, 5, 10, 20, 35, 60, 90] { for gap in [100, 450] {
            let p = Self.play(.vni, [Self.field("", c)], primed + "tie{1200}6", watching: w, guesses: true, end: Double(at)); for part in work.split(separator: "‖") { p.busy(Double(part)! / 1000) }
            p.wait(Double(max(1, gap - at))); for k in "ng " { p.press(k, ms: k == "n" ? 1 : 90) }; p.done()
            XCTAssertEqual(p.texts[0], (primed.isEmpty ? "" : "cụ ") + "tiêng ", "việc \(work) lúc \(at) ms, phím kế sau \(gap) ms, con trỏ \(c), có theo dõi \(w), đã có dấu trước \(!primed.isEmpty)")
        } } } } } }
    }

    /// Như trên, mà ngay sau phím dấu thì sang ứng dụng khác: con số bộ gõ đưa ra để hỏi trang không được nằm lại ("cụ5").
    func testAppLeftWhileThePageIsAsked() {
        for c in RestInsideAWordTests.unseen { for w in [true, false] { for primed in ["", "cu5 "] { for work in ["‖50‖‖50‖‖50‖", "‖30‖‖80‖", "‖120‖", "‖20‖‖20‖‖20‖"] { for at in [0, 5, 20, 60] { for left in [10, 40, 80, 130, 180, 240, 320, 450] {
            let p = Self.play(.vni, [Self.field("", c)], primed + "xin cu{1200}5", watching: w, guesses: true, end: Double(at)); for part in work.split(separator: "‖") { p.busy(Double(part)! / 1000) }
            p.wait(Double(max(1, left - at))); p.leaveApp(); p.done()
            XCTAssertEqual(p.texts[0], (primed.isEmpty ? "" : "cụ ") + "xin cụ", "việc \(work) lúc \(at) ms, rời ứng dụng sau \(left) ms, con trỏ \(c), có theo dõi \(w), đã có dấu trước \(!primed.isEmpty)")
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
