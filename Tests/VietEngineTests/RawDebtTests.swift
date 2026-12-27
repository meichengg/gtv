import XCTest
@testable import VietEngine

/// Sổ các từ còn nguyên văn trên một trang chậm, qua cả phím ⌫. Ở đây "đường gõ chính" thôi theo dõi ở mỗi ⌫, rồi có lúc nhận lại từ, có lúc coi chữ gõ tiếp là từ mới — sổ phải đúng ở mọi lối.
final class RawDebtTests: XCTestCase {
    private func run(_ keys: String, _ method: InputMethod, adopts: Bool, file: StaticString = #filePath, line: UInt = #line) -> (page: String, wanted: String)? {
        let options = EngineOptions(method: method)
        var debt = RawDebt(), page = ""
        // Đường gõ chính: phần từ nó theo dõi (mọi phím đi nguyên văn), và các phím của phần ấy.
        var main = "", back = false
        for k in keys {
            if k == "⌫" {
                page = String(page.dropLast())
                guard debt.backspace(current: main, keys: main.isEmpty ? nil : main, options: options), debt.handBack(now: "", before: main) else { return nil }
                (main, back) = ("", true)
                continue
            }
            page.append(k)
            if back, adopts, k.isLetter || k.isNumber, let o = debt.open {
                guard debt.adopted(o.page) else { return nil }
                main = o.page
            }
            back = false
            if k == " " {
                guard debt.add(page: main + " ", wanted: { let e = Engine(options: options); for c in main { _ = e.process(c) }; let f = e.finishWord(); if case let .replace(_, n) = f.action { return n + " " }; return f.text + " " }()) else { return nil }
                main = ""
            } else if main.isEmpty, k.isNumber {
                guard debt.add(page: String(k), wanted: String(k)), debt.typed(k) else { return nil }
            } else {
                main.append(k)
                guard debt.typed(k) else { return nil }
            }
        }
        let word = Engine(options: options)
        for c in main { _ = word.process(c) }
        let full = debt.full(main, wanted: word.displayed)
        XCTAssertEqual(full.page, page, "trang: \(keys)", file: file, line: line)
        return full
    }

    /// Chữ phải ra đúng như gõ cùng các phím ấy ở một trang nhanh.
    func testSameAsAFastPage() {
        let rows: [(InputMethod, String, String)] = [
            (.telex, "vieejtg⌫ nam hoafn⌫ tieesnk⌫g ", "việt nam hòa tiếng "), (.vni, "tie61ng⌫⌫⌫e65t ", "tiệt "), (.vni, "d9a38nv⌫g ", "đẳng "),
            (.vni, "hoi3⌫c5 ", "học "), (.vni, "tie61nj⌫g d9a38nv⌫g hoi3⌫c5 nhieu762 ", "tiếng đẳng học nhiều "), (.vni, "xin ca61p⌫p ", "xin cấp "),
            (.vni, "cha2o ⌫1 ", "cháo "), (.telex, "chaof ⌫s ", "cháo "), (.vni, "vie65t⌫⌫e65t nam ", "việt nam "), (.vni, "d9a38ng", "đẳng"), (.vni, "xin⌫⌫⌫d9i ", "đi "),
        ]
        for (m, keys, want) in rows {
            for adopts in [false, true] { XCTAssertEqual(run(keys, m, adopts: adopts)?.wanted, want, "\(keys) nhận lại \(adopts)") }
        }
    }

    /// Chữ định gõ đã hết mà trên trang còn phím thô ("d9" ⌫): không ghi tiếp được, sổ bị bỏ chứ không đoán.
    func testGivesUpInsteadOfGuessing() {
        XCTAssertNil(run("d9⌫", .vni, adopts: false))
        XCTAssertNil(run("a1⌫", .vni, adopts: false))
        XCTAssertNotNil(run("d⌫", .vni, adopts: false))
        XCTAssertNil(run("⌫", .vni, adopts: false))
    }

    /// Phiên ngẫu nhiên: trang luôn khớp sổ, và chữ định gõ không phụ thuộc đường gõ chính nhận lại từ hay không.
    func testRandomSessions() {
        var g = SystemRandomNumberGenerator()
        let words: [(InputMethod, [String])] = [(.vni, ["d9a38ng", "ca61p", "tuye65t", "xin", "chao2", "lo71n", "cu5", "tie61ng"]), (.telex, ["ddawngr", "caaps", "xin", "chaof", "lowsn", "cuj", "tieesng"])]
        for _ in 0..<3000 {
            let (m, list) = words.randomElement(using: &g)!
            var keys = ""
            for _ in 0..<Int.random(in: 1...4, using: &g) {
                keys += list.randomElement(using: &g)!
                if Bool.random(using: &g) { keys += String(repeating: "⌫", count: Int.random(in: 1...2, using: &g)) + ["", "n", "t", "g "].randomElement(using: &g)! }
                keys += Bool.random(using: &g) ? " " : ""
            }
            guard let a = run(keys, m, adopts: false), let b = run(keys, m, adopts: true) else { continue }
            XCTAssertEqual(a.wanted, b.wanted, keys)
        }
    }
}
