import Foundation
import XCTest
@testable import VietEngine

/// Người rà độc lập, 27/12/2026. Bài nào cũng qua ở 1.18.0 (HEAD) và hỏng ở cây 1.19.0 đang soạn.
final class ReviewFindingsTests: XCTestCase {
    private func field(_ m: InputMethod, step: Double) -> ChromiumField {
        let f = ChromiumField()
        (f.options.method, f.stepMS, f.promptReports, f.canSettle) = (m, step, true, true)
        return f
    }

    /// Ô viết HOA, rồi click (bộ gõ BIẾT có cú click) sang một ô thường còn trống: cả dòng ở ô ấy nằm nguyên phím.
    func testReviewClickAfterCapsField() {
        for (m, first, second, want) in [(InputMethod.vni, "nguye64n va8n a", "d9i ho5c ", "đi học "), (.vni, "tra62n thi5 ", "to6i d9a6y ", "tôi đây "), (.telex, "traanf thij ", "tooi ddaay ", "tôi đây ")] {
            for step in [80.0, 170] { for rest in [100.0, 1500] {
                let f = field(m, step: step)
                f.uppercases = true
                f.type(first); f.tick(rest)
                (f.uppercases, f.promptReports) = (false, false)
                f.pageSet(""); f.tick(60)
                f.promptReports = true
                f.type(second, firstGap: .bypassed); f.finish(); f.idle()
                XCTAssertEqual(f.text, want, "\(first) → click → \(second), \(step) ms, nghỉ \(rest)")
            } }
        }
    }

    /// Trang chỉ viết hoa chữ ĐẦU (ô "Họ tên" kiểu Title Case; ở đây: chữ "t" gõ vào thành "T"): các chữ sau không được hoa theo.
    func testReviewFirstLetterCapitalPage() {
        for (m, keys, want) in [(InputMethod.vni, "to6i ", "Tôi "), (.vni, "tra62n ", "Trần "), (.vni, "tuye61n ", "Tuyến "), (.telex, "tooi ", "Tôi "), (.telex, "traanf ", "Trần ")] {
            for step in [60.0, 110, 170] {
                let f = field(m, step: step)
                f.autoReplace = [(from: "t", to: "T")]
                f.type(keys); f.finish(); f.idle()
                XCTAssertEqual(f.text, want, "\(keys), \(step) ms")
            }
        }
    }

    /// Ô thường, trang chậm hai phím: gõ nhầm chữ hoa, ⌫, gõ lại chữ thường.
    func testReviewCapitalRetypedOnSlowPage() {
        for gecko in [false, true] {
            for (m, keys, want) in [(InputMethod.vni, "O⌫o6ng ", "ông "), (.vni, "D⌫d9i ", "đi "), (.telex, "A⌫aso ", "áo ")] {
                let f = ChromiumField()
                (f.options.method, f.stepMS, f.gecko, f.lag) = (m, 110, gecko, 2)
                f.type(keys); f.finish(); f.idle()
                XCTAssertEqual(f.text, want, "\(keys), gecko \(gecko)")
            }
        }
    }

    /// ⇥ / click đã biết sang ô trống ở hàng dưới, trang xử lý mỗi sự kiện 80–150 ms: chữ đầu của từ bị quên.
    func testReviewNextRowOnSlowPage() {
        for click in [false, true] {
            for (m, keys, want) in [(InputMethod.vni, "d9i ", "đi "), (.vni, "gia2 ", "già "), (.vni, "qua3 ", "quả "), (.telex, "giaf ", "già ")] {
                for cost in [0.004, 0.08, 0.1] { for ms in [80.0, 100] {
                    let p = ReviewFormPage(m, [.init(x: 100, y: 500), .init(x: 100, y: 560)])
                    p.cost = cost
                    p.type(m == .vni ? "xin cha2o " : "xin chaof ", ms: 170); p.wait(600)
                    if click { p.click(1, known: true) } else { p.press("⇥", ms: 0) }
                    p.type(keys, ms: ms); p.done()
                    XCTAssertEqual(p.texts, ["xin chào ", want], "\(click ? "click" : "⇥") → \(keys), trang \(Int(cost * 1000)) ms, nhịp \(ms)")
                } }
            }
        }
    }

    /// Click chưa biết sang ô trống ở hàng dưới, trang mất 150 ms cho mỗi phím. Chữ đầu còn chưa tới ô thì ô ấy cũng trống như lúc chưa gõ gì: vội coi là ô khác thì từ bị cắt đôi ("ddi");
    /// chờ quá thì dấu rơi vào chỗ của ô cũ rồi mất ("dang").
    func testReviewUnknownClickOnVerySlowPage() {
        var bad: [String] = []
        func check(_ m: InputMethod, _ first: String, _ keys: String, _ want: String, rest: [Double], wait: [Double], ms: [Double]) {
            for rest in rest { for wait in wait { for ms in ms { for row in [20.0, 60] {
                let p = ReviewFormPage(m, [.init(x: 100, y: 500), .init(x: 100, y: 500 + row)])
                p.cost = 0.15
                p.type(first, ms: ms); p.wait(rest); p.click(1, known: false); p.wait(wait)
                p.type(keys, ms: ms); p.done()
                if p.texts[1] != want { bad.append("\(first)→ \(keys) nghỉ \(rest), chờ \(wait), nhịp \(ms), hàng \(row): \(p.texts)") }
            } } } }
        }
        check(.telex, "ys ", "ddi ", "đi ", rest: [90, 250, 700, 1500], wait: [0], ms: [80, 100, 130, 170])
        check(.vni, "d9i ", "d9a38ng ", "đẳng ", rest: [250, 700, 1500], wait: [200], ms: [80, 100, 130, 170])
        check(.vni, "123 ", "a1 a5 ", "á ạ ", rest: [90, 250, 700, 1500], wait: [0, 40, 200], ms: [170])
        check(.vni, "gia2 ", "o73 ", "ở ", rest: [90, 250, 700, 1500], wait: [0, 40, 200], ms: [170])
        check(.telex, "giaf ", "quar ", "quả ", rest: [90, 250, 700, 1500], wait: [0, 40, 200], ms: [170])
        XCTAssertEqual(bad, [])
    }

    /// "LÊ", "VŨ" gõ ở ô viết hoa (không có dấu cách cuối), rồi click chưa biết sang một ô thường: chữ ở đó phải đúng như đã gõ, và vẫn ra dấu.
    func testReviewShortNameInCapitalsThenOrdinaryField() {
        var bad: [String] = []
        for (m, name, caps, keys, want) in [(InputMethod.vni, "le6", "LÊ", "nam d9i ", "nam đi "), (.vni, "vu4", "VŨ", "anh a1y ", "anh áy "), (.vni, "ho62", "HỒ", "em la2m ", "em làm "),
                                            (.vni, "tra62n", "TRẦN", "nam d9i ", "nam đi "), (.vni, "nguye64n", "NGUYỄN", "anh a1y ", "anh áy "), (.telex, "traanf", "TRẦN", "nam ddi ", "nam đi "),
                                            (.telex, "lee", "LÊ", "nam ddi ", "nam đi "), (.telex, "vux", "VŨ", "anh ays ", "anh áy "), (.telex, "hoof", "HỒ", "em lamf ", "em làm ")] {
            for ms in [80.0, 110, 150] { for cost in [0.002, 0.02] { for w in [false, true] { for (x, y, old) in [(400.0, 500.0, ""), (400, 500, "abc "), (100, 560, "abc ")] {
                let p = ReviewFormPage(m, [.init(x: 100, y: 500, transform: { $0.uppercased() }), .init(units: Array(old.utf16), caret: old.utf16.count, x: x, y: y)])
                (p.cost, p.watching) = (cost, w)
                p.type(name, ms: ms); p.wait(800); p.click(1, known: false); p.wait(300)
                p.type(keys, ms: ms); p.done()
                if p.texts != [caps, old + want] { bad.append("\(m) \(name) → \(keys)\(ms) ms, trang \(cost), theo dõi \(w), ô ở \(x),\(y): \(p.texts)") }
            } } } }
        }
        XCTAssertEqual(bad, [])
    }

    /// Ô thường, rồi click chưa biết sang một ô tên còn TRỐNG ở hàng dưới, ô ấy tự viết hoa chữ đầu (của câu, hay của mỗi từ).
    func testReviewNameFieldBelowAfterUnknownClick() {
        func sentence(_ t: String) -> String { t.prefix(1).uppercased() + t.dropFirst() }
        func title(_ t: String) -> String {
            var first = true
            return String(t.map { ch -> Character in
                defer { first = ch == " " }
                return first ? Character(ch.uppercased()) : ch
            })
        }
        var bad: [String] = []
        for (m, first, keys, want) in [(InputMethod.vni, "o73 d9a6y ", "a1 a5 ", "á ạ "), (.vni, "xin cha2o", "le6 va8n nam ", "lê văn nam "), (.vni, "to6i d9i ", "u71c ", "ức "), (.vni, "ho5c", "o73 d9a6y ", "ở đây "),
                                       (.telex, "owr ddaay ", "as aj ", "á ạ "), (.telex, "xin chaof", "lee vawn nam ", "lê văn nam "), (.telex, "tooi ddi ", "uwcs ", "ức "), (.telex, "hocj", "owr ddaay ", "ở đây ")] {
            for (kind, shape) in [("câu", sentence), ("mỗi từ", title)] as [(String, (String) -> String)] { for ms in [80.0, 110, 150] { for row in [24.0, 60] { for cost in [0.002, 0.02] {
                let p = ReviewFormPage(m, [.init(x: 100, y: 500), .init(x: 100, y: 500 + row, transform: shape)])
                p.cost = cost
                p.type(first, ms: ms); p.wait(350); p.click(1, known: false); p.wait(300)
                p.type(keys, ms: ms); p.done()
                if p.texts[1] != shape(want) { bad.append("\(m) \(kind) \(first)→ \(keys)\(ms) ms, hàng \(row), trang \(cost): \(p.texts[1].debugDescription)") }
            } } } }
        }
        XCTAssertEqual(bad, [])
    }

    /// Ô họ tên tự đổi hoa thường (viết hoa cả chữ, chữ đầu mỗi từ, chữ đầu câu), vào bằng click hay ⇥, trống hay có sẵn chữ: gõ ra dấu như ô thường. Tới 1.18.0 vào bằng click thì
    /// hầu hết nằm nguyên con số.
    func testNameFieldEnteredByClickOrTab() {
        func title(_ t: String) -> String {
            var first = true
            return String(t.map { ch -> Character in
                defer { first = ch == " " }
                return first ? Character(ch.uppercased()) : ch
            })
        }
        let shapes: [(String, (String) -> String)] = [("HOA", { $0.uppercased() }), ("Mỗi Từ", title), ("Đầu câu", { $0.prefix(1).uppercased() + $0.dropFirst() })]
        var bad: [String] = []
        for (m, keys, want) in [(InputMethod.vni, "le6 thi5 hoa2 ", "lê thị hòa "), (.vni, "tra62n va8n a1nh ", "trần văn ánh "), (.vni, "o6ng y1 ", "ông ý "), (.vni, "d9o64 my4 linh ", "đỗ mỹ linh "),
                                (.telex, "nguyeenx vawn anhs ", "nguyễn văn ánh "), (.telex, "ddoox myx linh ", "đỗ mỹ linh "), (.telex, "ys lan ", "ý lan "), (.telex, "uwcs quar taos ", "ức quả táo ")] {
            for (name, shape) in shapes { for click in [false, true] { for old in ["", "abc "] { for ms in [80.0, 130] { for cost in [0.002, 0.02] {
                let p = ReviewFormPage(m, [.init(x: 100, y: 500), .init(units: Array(old.utf16), caret: old.utf16.count, x: 100, y: 540, transform: shape)])
                p.cost = cost
                p.type("ok ", ms: ms); p.wait(600)
                if click { p.click(1, known: true) } else { p.press("⇥", ms: 0) }
                p.wait(400); p.type(keys, ms: ms); p.done()
                if p.texts[1] != shape(old + want) { bad.append("ô \(name), \(click ? "click" : "⇥"), có sẵn \(old.debugDescription): \(keys)\(ms) ms, trang \(cost) → \(p.texts[1].debugDescription)") }
            } } } } }
        }
        XCTAssertEqual(bad, [])
    }

    /// Ô đã ĐẦY (maxlength) nuốt mọi phím sau, trông y như ô nhập ẩn của một terminal: không ký tự xoá nào được vào ô kế tiếp (⏎ hay click đưa tới). Lỗi có từ trước 1.18.0.
    func testReviewFullFieldIsNotATerminal() {
        var bad: [String] = []
        for (m, first, limit, keys, want) in [(InputMethod.vni, "Ha2 No65i ", 3, "Ha2 No65i ", "Hà Nội "), (.vni, "Vo4 Va8n Hu2ng ", 3, "cu5 to6i ", "cụ tôi "), (.vni, "Le6 Lo75i ", 3, "d9a6y ", "đây "),
                                              (.telex, "Haf Nooij ", 3, "Haf Nooij ", "Hà Nội "), (.telex, "Vox Vawn ", 3, "cuj tooi ", "cụ tôi "), (.telex, "Haf noi ", 3, "ddaay ", "đây ")] {
            for ms in [70.0, 100, 150] { for click in [false, true] { for cost in [0.002, 0.008, 0.03] {
                let p = ReviewFormPage(m, [.init(x: 100, y: 500, max: limit), .init(x: 100, y: 528)])
                p.cost = cost
                p.type(first, ms: ms); p.wait(600)
                if click { p.click(1, known: true) } else { p.enterMovesOn = true; p.press("⏎", ms: 0) }
                p.wait(200); p.type(keys, ms: ms); p.done()
                if p.texts[1] != want { bad.append("\(first)(tối đa \(limit)) \(click ? "click" : "⏎") \(keys)\(ms) ms, trang \(cost): \(p.texts[1].debugDescription)") }
            } } }
        }
        // Ô có sẵn chữ và đã đầy từ trước.
        for (m, first, keys, want) in [(InputMethod.vni, "to6i d9i ", "d9a6y ", "đây "), (.vni, "Ha2 No65i ", "Ha2 No65i ", "Hà Nội "), (.telex, "tooi ddi ", "oong ays ", "ông áy "), (.telex, "nghieeng ", "Haf Nooij ", "Hà Nội ")] {
            for ms in [70.0, 130] { for cost in [0.002, 0.02] {
                let p = ReviewFormPage(m, [.init(units: Array("abc xyz ".utf16), caret: 8, x: 100, y: 500, max: 6), .init(x: 100, y: 528)])
                p.cost = cost; p.enterMovesOn = true
                p.type(first, ms: ms); p.wait(500); p.press("⏎", ms: 0); p.wait(200); p.type(keys, ms: ms); p.done()
                if p.texts[1] != want { bad.append("có sẵn chữ: \(first)⏎ \(keys)\(ms) ms, trang \(cost): \(p.texts[1].debugDescription)") }
            } }
        }
        XCTAssertEqual(bad, [])
    }

    /// Terminal vẽ trong trang, từ đầu gõ dở thì con trỏ sang hàng khác (hết hàng, hay dấu nhắc in lại muộn): mất chữ đầu trên dòng lệnh.
    func testReviewTerminalCaretChangesRow() {
        for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "D9u1ng ro62i ", "Đúng rồi ")] {
            for xterm in [false, true] {
                let t = WtermPage(m)
                (t.xterm, t.visible) = (xterm, true)
                t.place = (708, 500)
                t.schedule(after: 0.25) { [unowned t] in t.place = (100, 483) }          // (giữa phím thứ hai và phím thứ ba)
                t.type(keys, ms: 110); t.pause(3000)
                XCTAssertEqual(t.line, want, "\(xterm ? "xterm.js" : "wterm"): \(keys)")
            }
        }
    }

    /// Terminal trong trang, đang dở một từ đã sửa ("d9" → "đ"), focus sang một ô thường còn trống mà bộ gõ không được báo: ký tự xoá vào ô ấy.
    func testReviewHalfWordThenPlainField() {
        for (m, half, keys, want) in [(InputMethod.vni, "d9", "d9i ", "đi "), (.vni, "cha2", "a5 ", "ạ "), (.telex, "dd", "ddi ", "đi ")] {
            let t = WtermPage(m)
            t.type("la ", ms: 90); t.type(half, ms: 90); t.pause(400)
            t.switchToField("", known: false)
            t.type(keys, ms: 90); t.pause(3000)
            XCTAssertEqual(t.field, want, "\(half) → \(keys)")
        }
    }
}

/// Trang có nhiều ô: bộ đệm phía trình duyệt (kèm chữ đoán), trang xử lý từng sự kiện một theo thời gian, báo cáo tới sau.
private final class ReviewFormPage: TextClient {
    struct Field { var units: [UInt16] = []; var caret = 0; var x = 100.0, y = 500.0; var max = Int.max; var one = false; var chat = false; var transform: ((String) -> String)? }
    var fields: [Field]
    var focus = 0
    let session = Session()
    var options = EngineOptions()
    var now = 50.0
    /// Renderer: cost of one event, delay of the text report and of the caret-place report after an event is handled.
    var cost = 0.004, reportDelay = 0.001, placeDelay = 0.016
    var watching = true
    var log: [String] = []
    // renderer
    private var work: [(arrive: Double, run: () -> Void)] = []
    private var freeAt = 0.0
    // browser cache
    var cUnits: [UInt16] = [], cCaret = 0, base = 0
    var cPlace: (x: Double, y: Double)
    private var deliveries: [(at: Double, order: Int, run: () -> Void)] = []
    private var timers: [(at: Double, order: Int, run: () -> Void)] = []
    private var order = 0
    var watch = SwallowedKeysWatch()
    private var inKey = false, plain = "", parts: [String] = [], replaced = false
    private var keySerial = 0, settledKey = -1, settledAt = -1.0
    private(set) var webSettledAll = false
    private(set) var webAnswerTook = 0.0
    /// Lúc phím được bấm: trình duyệt đang chờ trang trả lời thì phím ấy tới muộn hơn.
    private var pressedAt: Double?
    private var recheck = 0, lastPlace: (x: Double, y: Double)?, prevPlace: (x: Double, y: Double)?, lastKeyAt: Double?, refPlace: (x: Double, y: Double)?, unmoved = false
    var clicked = false
    /// ⏎ đưa sang ô kế tiếp.
    var enterMovesOn = false
    var height = 16.0
    var shift = 0.0          // layout shift of everything

    init(_ m: InputMethod, _ fields: [Field]) { options.method = m; self.fields = fields; cPlace = (fields[0].x, fields[0].y); cUnits = fields[0].units; cCaret = fields[0].caret; base = cCaret
        session.trace = { [unowned self] t in if t.contains("trên hàng khác") { log.append("OTHER") } else if t.contains("ô kế tiếp") { log.append("NEXTBOX") } else if t.contains("viết hoa") { log.append("CAPS") } else if t.contains("terminal (chữ gõ") { log.append("TERM") } } }
    var texts: [String] { fields.map { String(decoding: $0.units, as: UTF16.self) } }

    private func place() -> (x: Double, y: Double) { let f = fields[focus]; return (f.x + 7 * Double(f.caret), f.y + shift) }
    private func post(_ run: @escaping () -> Void) { work.append((now, run)) }
    private func report(text: Bool = true) {
        let f = fields[focus], p = place(), end = now
        order += 1
        if text { deliveries.append((end + reportDelay, order, { [unowned self] in (cUnits, cCaret, base) = (f.units, f.caret, f.caret) })) }
        order += 1
        deliveries.append((end + placeDelay, order, { [unowned self] in cPlace = p }))
    }
    /// Runs everything up to `end`. `browser` false: the browser's main thread is blocked (a synchronous question): deliveries and timers wait.
    private func advance(to end: Double, browser: Bool = true) {
        while true {
            var best = Double.infinity, kind = 0
            if let w = work.first { let s = Swift.max(w.arrive, freeAt) + cost; if s <= end { (best, kind) = (s, 1) } }
            if browser {
                if let d = deliveries.min(by: { ($0.at, $0.order) < ($1.at, $1.order) }), d.at <= end, d.at < best { (best, kind) = (d.at, 2) }
                if let t = timers.min(by: { ($0.at, $0.order) < ($1.at, $1.order) }), t.at <= end, t.at < best { (best, kind) = (t.at, 3) }
            }
            guard kind != 0 else { break }
            now = Swift.max(now, best)
            switch kind {
            case 1: let w = work.removeFirst(); freeAt = now; w.run()
            case 2: let i = deliveries.indices.min { (deliveries[$0].at, deliveries[$0].order) < (deliveries[$1].at, deliveries[$1].order) }!; deliveries.remove(at: i).run()
            default: let i = timers.indices.min { (timers[$0].at, timers[$0].order) < (timers[$1].at, timers[$1].order) }!; timers.remove(at: i).run()
            }
        }
        now = Swift.max(now, end)
    }
    func pause(_ s: Double) {}
    func wait(_ ms: Double) { advance(to: now + ms / 1000) }

    // page side
    private func put(_ t: String, byKey: Bool) {
        var f = fields[focus]
        let room = Swift.max(0, f.max - f.units.count), taken = Array(Array(t.utf16).prefix(room))
        guard !taken.isEmpty else { return }
        f.units.insert(contentsOf: taken, at: f.caret); f.caret += taken.count
        if let tr = f.transform { f.units = Array(tr(String(decoding: f.units, as: UTF16.self)).utf16) }
        fields[focus] = f
        report()
        if f.one, focus + 1 < fields.count { focus += 1; report() }
    }
    private func guess(_ t: String) {
        cUnits.insert(contentsOf: Array(t.utf16), at: Swift.min(base, cUnits.count)); cCaret = base + t.utf16.count
    }

    // TextClient
    func selectedRange() -> (location: Int, length: Int)? { (cCaret, 0) }
    func text(location: Int, length: Int) -> String? {
        let lo = Swift.max(0, location), hi = Swift.min(cUnits.count, location + length)
        guard lo < hi else { return length == 0 ? "" : nil }
        return String(decoding: cUnits[lo..<hi], as: UTF16.self)
    }
    func insertText(_ t: String) {
        guess(t)
        if inKey { plain += t; parts.append(t) } else { if watching { watch.insertedBetweenKeys(t) }; post { [unowned self] in put(t, byKey: false) } }
    }
    func replaceText(location: Int, length: Int, with t: String) {
        if inKey { replaced = true }
        if watching { watch.replaced(at: location, length: length, with: t) }
        post { [unowned self] in
            var f = fields[focus]
            guard location <= f.units.count else { log.append("replace out of range"); return }
            let hi = Swift.min(f.units.count, location + length), new = Array(t.utf16)
            f.units.replaceSubrange(location..<hi, with: new)
            if f.caret >= hi { f.caret += new.count - (hi - location) } else if f.caret > location { f.caret = location + new.count }
            if let tr = f.transform { f.units = Array(tr(String(decoding: f.units, as: UTF16.self)).utf16) }
            fields[focus] = f
            report()
        }
    }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { XCTFail("marked") }
    func setMarkedText(_ t: String) { XCTFail("marked") }
    func currentTime() -> Double { now }
    func schedule(after d: Double, _ run: @escaping () -> Void) { order += 1; timers.append((now + d, order, run)) }
    func settle() -> Bool {
        webSettledAll = false
        let start = now
        // everything queued before the question is handled first
        while !work.isEmpty { advance(to: Swift.max(work[0].arrive, freeAt) + cost, browser: false); if now - start > 1.5 { return false } }
        now += 0.0005
        (webSettledAll, settledKey, settledAt) = (true, keySerial, now)
        webAnswerTook = now - start
        if watching { watch.settled(at: now) }
        if watching, session.webRepairPending {
            let serial = recheck
            schedule(after: 0.004) { [weak self] in
                guard let self, self.recheck == serial, self.session.webRepairPending else { return }
                let proof = self.watch.recheck(caret: self.cCaret, now: self.now, read: { self.read($0, $1) })
                if self.watch.pageReported || self.watch.keepsText { self.session.cancelWebRepair(keepsText: self.watch.keepsText) }
                if proof, let c = self.session.repairWebWord(self) { self.log.append("REPAIR \(c.debugDescription)") }
            }
        }
        return true
    }
    private func read(_ l: Int, _ n: Int) -> String? {
        guard l >= 0, n > 0, l + n <= cUnits.count else { return nil }
        return String(decoding: cUnits[l..<(l + n)], as: UTF16.self)
    }
    var webAnsweredAll: Bool { webSettledAll && settledKey == (inKey ? keySerial - 1 : keySerial) && now - settledAt > 0.004 }
    var webCaretPlace: (x: Double, y: Double)? { cPlace }
    var webCaretLeaped: Bool { lastPlace.map { abs(cPlace.x - $0.x) > height * 1.2 || abs(cPlace.y - $0.y) > 4 } ?? false }
    var webHoldsText: Bool { !watching || watch.keepsText || !(watch.plausible || watch.keepsSome || watch.hasOwnMarks || watch.proven || watch.drawsItself) }
    func webFieldWasCleared() { if watching { watch.fieldCleared() } }
    func webFieldIsSame() { if watching, inKey, !watch.keepsText { watch.sameField(now: now) } }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        guard watching else { return false }
        if atWordStart { return watch.plausible ? nil : false }
        return watch.verdict(typedBefore: typedBefore, caretUnmoved: unmoved)
    }
    func webMayEatKeys(typedBefore: Bool) -> Bool { watching && !watch.keepsText && (watch.plausible || !typedBefore) }
    var webUnproven: Bool { watching && !watch.keepsText }
    var webSwallowProven: Bool { watching && watch.proven }
    func webPageSilent() -> Bool { watching && watch.silent(caret: cCaret) { read($0, $1) } }
    var webRangesPrinted: Bool { watching && watch.rangesPrint }

    // keys
    private func key(_ k: Key, bytes: String, focusKept: Bool = false, page: @escaping () -> Void) {
        keySerial += 1
        plain = ""; parts = []; replaced = false
        session.webTerminalStrict = watching
        var style: TerminalStyle?
        inKey = true
        if watching {
            recheck += 1
            if clicked { watch.focusMayHaveMoved() }
            if watch.skips(now: now) { (lastPlace, prevPlace, unmoved) = (nil, nil, false) } else {
                let age = watch.barrierAge(at: now)
                watch.keyBegan(caret: cCaret, now: now) { read($0, $1) }
                let settledLong = (age ?? -1) >= 0.03
                unmoved = watch.plausible && !watch.swallowed && settledLong && refPlace.map { $0 == cPlace } ?? false
                refPlace = settledLong || lastKeyAt.map { now - $0 >= 0.3 } ?? true ? cPlace : nil
                prevPlace = lastPlace; lastPlace = cPlace
            }
            lastKeyAt = now
            if watch.swallowed, session.webRepairPending, let c = session.repairWebWord(self) { log.append("REPAIR \(c.debugDescription)") }
            if watch.pageReported || watch.keepsText { session.cancelWebRepair(keepsText: watch.keepsText) }
            if watch.plausible, !session.webTerminal { session.recheckWebTerminal() }
            let leaves = session.webTerminal && watch.showsPlainText
            if watch.plausible || (session.webTerminal && !leaves) || session.webTerminalIsUndecided { style = .inlineKeyed }
        }
        session.keyPressedAt = pressedAt ?? now
        let handled = session.handle(k, self, options: options, forceMarked: false, gap: clicked ? .bypassed : .none, legacy: bytes, web: true, webTerminalStyle: style)
        clicked = false; inKey = false
        let printable = bytes.unicodeScalars.count == 1 && bytes.unicodeScalars.first!.value >= 0x20 && bytes != "\u{7f}"
        if !handled, printable { guess(bytes) }
        let whole = plain + (!handled && printable ? bytes : "")
        if !whole.isEmpty { post { [unowned self] in put(whole, byKey: true) } }
        if !handled, !printable { post(page) }
        if watching {
            let typed = printable ? bytes : nil, text = plain + (handled ? "" : typed ?? "")
            watch.keyEnded(inserted: text.isEmpty ? nil : text, parts: parts + (handled ? [] : [typed ?? ""]), keepsFocus: focusKept, transparent: replaced || (handled && typed != nil), enter: bytes == "\r", passed: !handled)
            if !text.isEmpty || replaced, session.webRepairPending {
                let serial = recheck
                schedule(after: 0.006) { [weak self] in guard let self, self.recheck == serial, self.session.webRepairPending else { return }; _ = self.settle() }
            }
        }
    }
    func press(_ c: Character, ms: Double) {
        pressedAt = now + ms / 1000
        wait(ms)
        switch c {
        case "⌫": key(.backspace, bytes: "\u{7f}", focusKept: true) { [unowned self] in
            var f = fields[focus]; guard f.caret > 0 else { return }
            f.units.remove(at: f.caret - 1); f.caret -= 1; fields[focus] = f; report() }
        case "⇥": key(.char("\t"), bytes: "\t") { [unowned self] in if focus + 1 < fields.count { focus += 1; report() } }
        case "⏎": key(.char("\r"), bytes: "\r", focusKept: true) { [unowned self] in
            if enterMovesOn { if focus + 1 < fields.count { focus += 1; report() }; return }
            if fields[focus].chat { fields[focus].units = []; fields[focus].caret = 0; report(text: false) } }
        default: key(.char(c), bytes: String(c)) {}
        }
    }
    func type(_ s: String, ms: Double) { for c in s { press(c, ms: ms) } }
    /// A click on field `i` (caret at its end). `known`: GTV learns of it at the next key.
    func click(_ i: Int, known: Bool) {
        post { [unowned self] in focus = i; fields[i].caret = fields[i].units.count; report() }
        if known { clicked = true }
    }
    func done() { wait(6000) }
}
