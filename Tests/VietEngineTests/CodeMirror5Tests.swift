import Foundation
import XCTest
@testable import VietEngine

/// CodeMirror 5 (HackMD, HedgeDoc, CodePen, phpMyAdmin): chữ thật nằm trong tài liệu của trang, ô nhập ẩn chỉ giữ những gì vừa gõ. ⌫ và mũi tên thì trang tự xử lý, rồi làm trống ô bằng script,
/// trình duyệt không được báo.
final class CodeMirror5Tests: XCTestCase {
    private func play(_ m: InputMethod, _ keys: String, step: Double, cost: Double, own: Bool = true) -> ChromiumTab {
        var f = NewMessageAfterARestTests.field(); if own { f.document = []; f.breaks = 1 }
        return NewMessageAfterARestTests.play(m, [f], keys, guesses: true, step: step, end: 900, cost: cost)
    }

    /// Từ lần ⌫ đầu tiên trở đi bộ gõ biết trang là loại ấy: ⌫ rồi gõ tiếp, đổi dấu, xoá sang từ trước — mọi thứ ra đúng như ở ô thường.
    func testBackspaceOnceKnown() {
        var runs = 0
        for step in [130.0, 95, 70] { for cost in [0.001, 0.004, 0.012] {
            for (m, all) in [(InputMethod.vni, ["tuye65t⌫⌫3 d9o61i ", "d9a3k⌫ng ca61p ", "xin chaof⌫2 ba5n ", "tie61ng⌫⌫n Vie65t ", "cha2o⌫1 ba5n ", "lo71n ⌫⌫⌫a2 ", "nghie6ng⌫⌫⌫⌫⌫e6 d9i ", "hoa2n⌫ d9u7o75c ", "cu5⌫⌫⌫⌫to6i ", "a1⌫a2 ", "o6⌫⌫⌫a2 ",
                                                "Vie65t Nam⌫⌫⌫⌫ na2o ", "tha61y⌫⌫⌫⌫⌫d9i ho5c", "xin⌫⌫⌫cha2o"]),
                             (.telex, ["chaof⌫s banj ", "ddawngr⌫⌫ ddepj ", "tieengs⌫⌫n Vieejt ", "lowns ⌫⌫⌫af ", "w⌫uw ", "hoaf⌫⌫ oong "])] {
                for keys in all {
                    let head = m == .vni ? "xin⌫n a1 " : "xin⌫n as ", want = play(m, head + keys, step: step, cost: cost, own: false).texts[0]
                    let p = play(m, head + keys, step: step, cost: cost)
                    runs += 1
                    XCTAssertEqual(p.texts[0], want, "\(keys) mỗi \(step) ms, trang bận \(cost) — \(p.seen.map(\.text).suffix(8))")
                }
            }
        } }
        print("CodeMirror 5: \(runs) lượt")
    }

    /// Chưa từng thấy trang ra sao sau ⌫, mà ô là ô khuất của một trình soạn tự vẽ chữ: từ ⌫ ĐẦU TIÊN đã đúng (CodePen, W3Schools, HackMD, gõ thật 02/01/2027: "tuye65t" ⌫ ⌫ 3 ra "tuy3").
    func testTheVeryFirstBackspace() {
        var runs = 0, asks = 0
        for step in [150.0, 110, 80] { for cost in [0.001, 0.004, 0.012] {
            for (m, all) in [(InputMethod.vni, ["tuye65t⌫⌫3 d9o61i ", "d9a3k⌫8ng ca61p ", "ban⌫n5 nhe1 ", "cu5t⌫⌫a3 ", "xin chaof⌫2 ba5n ", "tie61ng⌫⌫n Vie65t ", "cha2o⌫1 ba5n ", "lo71n ⌫⌫⌫a2 ", "nghie6ng⌫⌫⌫e6 d9i ", "hoa2n⌫ d9u7o75c ",
                                                "Vie65t Nam⌫⌫⌫⌫ na2o ", "tha61y⌫⌫⌫⌫⌫d9i ho5c", "xin⌫⌫⌫cha2o"]),
                             (.telex, ["chaof⌫s banj ", "ddawngr⌫⌫ ddepj ", "tieengs⌫⌫n Vieejt ", "lowns ⌫⌫⌫af ", "hoaf⌫⌫ oong "])] {
                for keys in all {
                    let want = play(m, keys, step: step, cost: cost, own: false).texts[0]
                    var f = NewMessageAfterARestTests.field(); f.document = []; f.breaks = 1
                    let p = NewMessageAfterARestTests.play(m, [f], "", guesses: true, step: step, end: 0, cost: cost)
                    p.covers = true
                    for c in keys { p.press(c, ms: step) }
                    p.wait(900)
                    runs += 1; asks = max(asks, p.coverAsks)
                    XCTAssertEqual(p.texts[0], want, "\(keys) mỗi \(step) ms, trang bận \(cost) — \(p.seen.map(\.text).suffix(8))")
                }
            }
        } }
        print("CodeMirror 5, ⌫ đầu tiên: \(runs) lượt, hỏi nhiều nhất \(asks) câu")
        XCTAssertTrue(asks <= 4, "\(asks)")
    }

    /// Ô thường chỉ tốn một câu hỏi cho mỗi lần focus có thể đã đổi, và ⌫ ở đó vẫn là việc của trang.
    func testAnOrdinaryBoxIsAskedOnce() {
        for step in [150.0, 80] { for keys in ["tuye65t⌫⌫3 d9o61i ", "xin cha2o⌫1 ba5n "] {
            let p = NewMessageAfterARestTests.play(.vni, [NewMessageAfterARestTests.field()], "", guesses: true, step: step, end: 0, cost: 0.001)
            p.covers = false
            for c in keys { p.press(c, ms: step) }
            p.wait(900)
            XCTAssertEqual(p.coverAsks, 1, keys)
            XCTAssertEqual(p.erasedByUs, 0, keys)
            XCTAssertEqual(p.texts[0], play(.vni, keys, step: step, cost: 0.001, own: false).texts[0])
        } }
    }

    /// Cũng vậy ở Zen, Firefox, LibreWolf.
    func testBackspaceOnceKnownInGecko() {
        func run(_ m: InputMethod, _ keys: String, _ step: Double, _ lag: Double, own: Bool) -> GeckoPage {
            let p = GeckoPage(m, swallow: false, lag: lag); if own { p.document = "" }
            p.type(keys, ms: step); p.idle(1.6); return p
        }
        for step in [130.0, 95, 70] { for lag in [0.002, 0.008, 0.02] {
            for (m, all) in [(InputMethod.vni, ["tuye65t⌫⌫3 d9o61i ", "d9a3k⌫ng ca61p ", "xin chaof⌫2 ba5n ", "tie61ng⌫⌫n Vie65t ", "cha2o⌫1 ba5n ", "lo71n ⌫⌫⌫a2 ", "hoa2n⌫ d9u7o75c ", "cu5⌫⌫⌫⌫to6i ", "a1⌫a2 ", "o6⌫⌫⌫a2 ",
                                                "Vie65t Nam⌫⌫⌫⌫ na2o ", "tha61y⌫⌫⌫⌫⌫d9i ho5c", "xin⌫⌫⌫cha2o"]),
                             (.telex, ["chaof⌫s banj ", "ddawngr⌫⌫ ddepj ", "tieengs⌫⌫n Vieejt ", "lowns ⌫⌫⌫af ", "w⌫uw ", "hoaf⌫⌫ oong "])] {
                for keys in all {
                    let head = m == .vni ? "xin⌫n a1 " : "xin⌫n as ", want = run(m, head + keys, step, lag, own: false).written, p = run(m, head + keys, step, lag, own: true)
                    XCTAssertEqual(p.written, want, "Gecko \(keys) mỗi \(step) ms, trang trễ \(lag)")
                }
            }
        } }
    }

    /// → ở cuối dòng không dời gì cả; rồi trang tự xoá ô bằng script và gõ từ mới. Chuỗi mới hiện đúng trong ô không nói lên rằng trang để yên ô nhập lúc → ("đảng ẳ", "chào bạn2 vie6 " trên máy này, 30/12/2026).
    func testArrowAtTheEndTeachesNothing() {
        for step in [60.0, 90] { for cost in [0.001, 0.004] { for arrow in ["", "→", "←", "←→"] {
            for (m, keys, want) in [(InputMethod.vni, "d9a3k⌫8ng ", ["đả8ng ", "đẳng "]), (.vni, "cha2o ⌫1 ba5n nha⌫⌫⌫⌫⌫n2 vie6 ⌫t5 ", ["chào1 bàn việt ", "cháo bàn việt "]), (.telex, "hoafn⌫ ", ["hòa "])] {
                let p = play(m, "xin chao " + arrow, step: step, cost: cost)
                (p.fields[0].units, p.fields[0].caret, p.fields[0].document, p.fields[0].behind) = ([], 0, [], 0); p.layout(0); p.wait(1500)
                for c in keys { p.press(c, ms: step) }
                p.wait(1500)
                XCTAssertTrue(want.contains(p.texts[0]), "\(arrow) \(keys) mỗi \(step) ms, trang bận \(cost): \(p.texts[0])")
            }
        } } }
    }

    /// Ở mọi ô khác thì ⌫ là việc của trang: không gì người ta gõ hay trang tự làm được khiến bộ gõ tưởng đó là CodeMirror 5. (Tưởng nhầm CKEditor 5 — Teams — thì "tieesnk" ⌫ ra "tieesnkến": IME Lab 52601618597.)
    func testNoOtherPageIsTakenForOne() {
        struct Dice { var s: UInt64; mutating func next(_ n: Int) -> Int { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Int(s % UInt64(n)) } }
        let n = Int(ProcessInfo.processInfo.environment["GTV_NOTCM5"] ?? "") ?? 3000, from = Int(ProcessInfo.processInfo.environment["GTV_NOTCM5_FROM"] ?? "") ?? 1
        var erased = 0, backs = 0, shown = 0
        for seed in from..<(from + n) {
            var d = Dice(s: UInt64(seed) &* 0x9E3779B97F4A7C15 | 1); let m: InputMethod = d.next(3) == 0 ? .telex : .vni
            let vni = ["xin ", "? ", ", ", "cha2o ", "ba5n ", "tie61ng ", "d9i ", "u72 ", "hoa2", "la1", "a1 "], telex = ["xin ", "? ", ", ", "chaof ", "banj ", "tieengs ", "ddi ", "uwf ", "hoaf", "las", "as "]
            var script = ""
            for _ in 0..<(8 + d.next(10)) {
                switch d.next(12) {
                case 0, 1, 2: script += "⌫"; backs += 1
                case 3: script += "⌫⏎"; backs += 1
                case 4: script += ["←", "→", "←→", "←←"][d.next(4)]
                case 5: script += "⏎"
                case 6: script += "✉"
                case 7: script += "{\([300, 700, 1500][d.next(3)])}" + (m == .vni ? "a" : "e")
                default: script += (m == .vni ? vni : telex)[d.next(11)]
                }
            }
            let caret: RestInsideAWordTests.Caret = [.shown, .hidden, .stuck][d.next(3)], chat = d.next(3) > 0
            var f = NewMessageAfterARestTests.field(d.next(4) == 0 ? "cũ " : "", caret, chat: chat, editContext: !chat && d.next(4) == 0)
            // (CKEditor 5: trình soạn tự làm ⌫ bằng script, chữ còn nguyên, chỉ trình duyệt là không được báo.)
            f.quietErase = d.next(3) == 0
            let p = NewMessageAfterARestTests.play(m, [f], script, known: [0, 0.2, 1e9][d.next(3)], guesses: true, step: [55.0, 90, 140][d.next(3)], end: 900, pointer: d.next(2) == 0, cost: [0.0005, 0.004, 0.012][d.next(3)])
            if p.erasedByUs > 0 {
                erased += 1
                if shown < 8 { shown += 1; XCTFail("\(seed): \(m) \(script), con trỏ \(caret), chat \(chat): tự làm ⌫ \(p.erasedByUs) lần — \(p.texts[0])") }
            }
        }
        print("không phải CodeMirror 5: \(n) phiên, \(backs) lần ⌫, tự làm ở \(erased) phiên")
        XCTAssertEqual(erased, 0)
    }

    /// … và chuỗi gõ thường ngày từng nhầm: bỏ dấu cách thừa, nghỉ một lúc, đặt dấu câu, gõ tiếp.
    func testSpaceTakenBackBeforeAStop() {
        for step in [70.0, 110, 220] { for cost in [0.001, 0.004, 0.012] { for rest in [400.0, 1000, 2500] { for (keys, want) in [("? la1⌫a1 ", "xin? lá "), (", cu5⌫u5 ", "xin, cụ "), ("h la1⌫a2 ", "xinh là ")] {
            var f = NewMessageAfterARestTests.field(); f.quietErase = true
            let p = NewMessageAfterARestTests.play(.vni, [f], "xin ⌫{\(Int(rest))}" + keys, guesses: true, step: step, end: 1200, cost: cost)
            XCTAssertEqual(p.erasedByUs, 0, "xin ⌫ nghỉ \(rest) \(keys) mỗi \(step) ms, trang \(cost)")
            XCTAssertEqual(p.texts[0], want, "xin ⌫ nghỉ \(rest) \(keys) mỗi \(step) ms, trang \(cost)")
        } } } }
    }

    /// ⌫, nghỉ tay, rồi gõ tiếp: chưa đủ để biết trang là loại ấy, nhưng cũng không được kết luận ngược lại — ⌫ gõ liền tay sau đó vẫn phải cho biết, và mọi thứ từ đấy đúng như ở ô thường.
    func testAPauseAfterBackspaceTeachesNothing() {
        for step in [70.0, 95, 130] { for cost in [0.001, 0.004] { for rest in [400.0, 1200, 2500] { for (keys, want) in [("xin⌫⌫n a1 cu5⌫u5 ", " á cụ "), ("xin⌫⌫n a1 cha2o ⌫1 ba5n ", " á cháo bạn "), ("xin⌫⌫n a1 vie6 ⌫t5 ", " á việt ")] {
            let p = play(.vni, "hoa ⌫{\(Int(rest))}" + keys, step: step, cost: cost)
            XCTAssertTrue(p.texts[0].hasSuffix(want), "hoa ⌫ nghỉ \(rest) \(keys) mỗi \(step) ms, trang \(cost): \(p.texts[0])")
        } } } }
    }

    /// Đừng bao giờ nhớ nhầm nó là ô thường: từ đó mọi dấu sau ⌫ mất hẳn ("chào bạn2 vie6 " — lượt gõ thật ở Helium sáng 30/12/2026). Trang tự xoá trắng ô (gửi tin, sang tài liệu khác), ⌘A rồi gõ đè hay xoá, ⇧←,
    /// sổ phím báo một khoảng trống, trang bận khựng lại rồi nhanh trở lại: sau tất cả những thứ ấy, một ⌫ gõ liền tay là đủ để nó biết lại.
    func testNeverTakenForAPlainBox() {
        let rows = ["d9a38ng ca61p ", "a1 o6ng ", "d9a38ngⒶd9a38ng", "a1Ⓐa2", "xin chao⇠⇠⇠⇠d9a38ng ", "xin chaoⒶ⌫u72 cu5 ", "Vie65t Nam, d9a5i ho5c ", "a5", "tie61ng⌫⌫⌫e65t ", "vie65tg⌫ nam hoa2n⌫ ", "cha2o ⌫1 ba5n nha⌫⌫⌫⌫⌫n2 vie6 ⌫t5 "]
        var runs = 0
        for seed in 1...260 {
            var dice = UInt64(seed) &* 0x9E3779B97F4A7C15 | 1
            func next(_ n: Int) -> Int { dice ^= dice << 13; dice ^= dice >> 7; dice ^= dice << 17; return Int(dice % UInt64(n)) }
            let step = [45.0, 60, 95][next(3)], cost = [0.0008, 0.004, 0.012, 0.03][next(4)]
            let p = play(.vni, next(2) == 0 ? "khoi dong " : "khoi dong hoa⌫a1 ", step: 60, cost: cost)
            func row(_ keys: String, step: Double) {
                p.wait(1000); if next(4) > 0 { p.press("→", ms: 0) }
                p.wait(100); p.wipe(); p.wait([300.0, 540, 1400][next(3)])
                var after = false
                for c in keys { if after, next(3) == 0 { p.clickKnownAt = p.now }; after = c == "Ⓐ"; p.press(c, ms: step) }
                p.wait(500)
            }
            for _ in 0..<(2 + next(4)) { row(rows[next(rows.count)], step: step) }
            p.cost = 0.001
            row("hoa⌫a1 ", step: 90)
            for (keys, want) in [("tie61ng⌫⌫⌫e65t ", "tiệt "), ("cha2o ⌫1 ba5n nha⌫⌫⌫⌫⌫n2 vie6 ⌫t5 ", "cháo bàn việt ")] {
                row(keys, step: 90)
                runs += 1
                XCTAssertEqual(p.texts[0], want, "phiên \(seed), \(keys) sau những bài gõ mỗi \(step) ms ở trang bận \(cost)")
            }
        }
        print("CodeMirror 5, không nhớ nhầm: \(runs) lượt")
    }

    /// Mũi tên rồi phím dấu: không chữ nào được mọc thừa. (Con số nằm nguyên: chữ đứng trước con trỏ không còn trong ô, không cách nào sửa được.)
    func testArrowsLeaveNoExtraLetters() {
        for step in [130.0, 95] { for cost in [0.001, 0.004] { for known in [false, true] {
            for (keys, want) in [("lo71n ←2", "lớn2 "), ("lo71n ←←2", "lớ2n "), ("xin cha2o←←1", "xin ch1ào"), ("lo71n ←→2", "lớn 2"), ("lo71n ←a1 ", "lớná  "), ("cu←→5", "cu5")] {
                let p = play(.vni, (known ? "hoa⌫a1 " : "") + keys, step: step, cost: cost), text = p.texts[0]
                XCTAssertTrue(text.hasSuffix(want), "\(keys) mỗi \(step) ms, trang bận \(cost), đã biết \(known): \(text) — \(p.seen.map(\.text).suffix(6))")
            }
            // Đi rồi về đúng chỗ cũ, trước đó đã có một từ khác: chưa biết trang là loại nào thì lần sửa rơi hẳn ra ngoài ô trống, con số mất, nhưng không có gì mọc thừa.
            for (keys, want) in [("a cu←→5 ", ["a cu5 ", "a cu "]), ("cha←←→→2 ", ["cha2 ", "cha "])] {
                let p = play(.vni, (known ? "hoa⌫a1 " : "") + keys, step: step, cost: cost), text = p.texts[0]
                XCTAssertTrue(want.prefix(known ? 1 : 2).contains(where: text.hasSuffix), "\(keys) mỗi \(step) ms, trang bận \(cost), đã biết \(known): \(text)")
            }
        } } }
    }
}
