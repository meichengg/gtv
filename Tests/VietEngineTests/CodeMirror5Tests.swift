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
                // (Sau ← thì đã biết trang là loại nào: đúng cả từ.)
                XCTAssertTrue(arrow == "←" ? p.texts[0] == want.last : want.contains(p.texts[0]), "\(arrow) \(keys) mỗi \(step) ms, trang bận \(cost): \(p.texts[0])")
            }
        } } }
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
