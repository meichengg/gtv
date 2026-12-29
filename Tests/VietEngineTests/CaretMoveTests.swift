import XCTest
@testable import VietEngine

/// Con trỏ tới chỗ mới bằng bất kì cách nào (click, Home / End, nhảy từng từ, mũi tên giữ lâu…) thì chữ đứng ngay trước nó được gõ tiếp, kể cả chữ có sẵn trong ô mà
/// bộ gõ không gõ ra (người dùng, 2026-12-23: "buộc bộ gõ phải tự nhận dạng từ hoặc chữ đứng trước cursor cả khi người dùng chuyển cursor đến vị trí bất kì").
/// Mũi tên từng bước, ⌫ và terminal: `EditingMatrixTests`.
final class CaretMoveTests: XCTestCase {
    /// (chữ có sẵn, con trỏ được đặt sau bấy nhiêu ký tự, VNI, Telex, chữ phải có)
    static let rows: [(String, Int, String, String, String)] = [
        ("lớn ", 3, "2", "f", "lờn "),
        ("lớn", 3, "2", "f", "lờn"),
        ("xin lớn bạn", 7, "2", "f", "xin lờn bạn"),
        ("xin lớn bạn", 6, "2", "f", "xin lờn bạn"),                 // giữa từ: phần trước con trỏ
        ("xin lon bạn", 7, "2", "f", "xin lòn bạn"),
        ("hoa", 3, "1", "s", "hóa"),
        ("cháo", 4, "0", "z", "chao"),
        ("cháo", 4, "2", "f", "chào"),
        ("viet", 4, "65", "ej", "việt"),
        ("d", 1, "9", "d", "đ"),
        ("di", 2, "9", "d", "đi"),
        ("LỚN", 3, "2", "F", "LỜN"),
        ("Đung", 4, "1", "s", "Đúng"),
        ("(lớn)", 4, "2", "f", "(lờn)"),
        ("một,hai", 7, "2", "f", "một,hài"),
        ("chàobạn", 7, "1", "s", "chàobán"),
        ("tiếng", 5, "2 ", "f ", "tiềng "),
        ("lớn bạn", 0, "xin ", "xin ", "xin lớn bạn"),
        ("lớn bạn", 4, "cha2o ", "chafo ", "lớn chào bạn"),
        ("ba", 2, "n5 ", "nj ", "bạn "),
        // Không phải tiếng Việt: để yên đúng như gõ.
        ("user", 4, "s", "s", "users"),
        ("user", 2, "x", "x", "usxer"),
        ("abc 12", 6, "3", "3", "abc 123"),
        ("test", 4, "1", "1", "test1"),
        ("https://a.vn/x", 14, "2", "2", "https://a.vn/x2"),
    ]

    /// (tên, gõ: phương pháp, chữ có sẵn, chỗ con trỏ, phím → chữ cuối cùng)
    static let fields: [(name: String, type: (InputMethod, String, Int, String) -> String)] = [
        ("ô Cocoa, click", { m, text, at, keys in
            let f = Field()
            f.options.method = m
            f.units = Array(text.utf16)
            f.sel = (f.units.count, 0)
            f.session.commit(f, clicked: true)
            f.sel = (at, 0)
            f.now += 0.3
            type(f, keys)
            return f.text
        }),
        ("ô Cocoa, Home rồi →", { m, text, at, keys in
            let f = Field()
            f.options.method = m
            f.units = Array(text.utf16)
            f.sel = (f.units.count, 0)
            f.jump(end: false)
            for _ in 0..<at { f.now += 0.1; f.arrow(left: false) }
            f.now += 0.1
            type(f, keys)
            return f.text
        }),
        ("ô Cocoa, End rồi ←", { m, text, at, keys in
            let f = Field()
            f.options.method = m
            f.units = Array(text.utf16)
            f.sel = (0, 0)
            f.jump(end: true)
            for _ in 0..<(text.utf16.count - at) { f.now += 0.1; f.arrow(left: true) }
            f.now += 0.1
            type(f, keys)
            return f.text
        }),
        ("ô Cocoa, vừa gõ một từ ở chỗ khác", { m, text, at, keys in
            let f = Field()
            f.options.method = m
            f.units = Array((text + " ").utf16)
            f.sel = (f.units.count, 0)
            type(f, m == .vni ? "ba5n " : "bajn ")
            f.sel = (at, 0)                 // click mà bộ gõ không thấy
            f.now += 1
            type(f, keys)
            return f.text.hasSuffix(" bạn ") ? String(f.text.dropLast(5)) : f.text
        }),
        ("ô web, Chromium, click", { m, text, at, keys in chromium(m, text, at, keys, lag: 0, step: 90) }),
        ("ô web, Chromium, trang chậm", { m, text, at, keys in chromium(m, text, at, keys, lag: 1, step: 90) }),
        ("ô web, Firefox, click", { m, text, at, keys in gecko(m, text, at, keys, lag: 0.006) }),
        ("ô web, Firefox, trang chậm", { m, text, at, keys in gecko(m, text, at, keys, lag: 0.08) }),
    ]
    private static func type(_ f: Field, _ keys: String) {
        for k in keys {
            f.type(String(k))
            f.now += 0.09
        }
    }
    private static func chromium(_ m: InputMethod, _ text: String, _ at: Int, _ keys: String, lag: Int, step: Double) -> String {
        let f = ChromiumField()
        f.options.method = m
        f.stepMS = step
        f.pageSet(text)
        f.finish()
        f.idle()
        f.click(at: at)
        f.finish()
        f.idle()
        f.promptReports = lag == 0
        f.canSettle = true
        f.lag = lag
        f.type(keys)
        f.finish()
        return f.text
    }
    private static func gecko(_ m: InputMethod, _ text: String, _ at: Int, _ keys: String, lag: Double) -> String {
        let p = GeckoPage(.vni, swallow: false, lag: lag)
        p.bothWays = true
        p.movesCaret = true
        p.type(text, ms: 60)
        p.options.method = m
        p.finish()
        p.pause(1500)
        p.click(at: at)
        p.pause(400)
        p.type(keys, ms: 100)
        p.finish()
        return p.text
    }

    func testTheWordBeforeTheCaretGoesOnHoweverTheCaretGotThere() {
        for field in Self.fields {
            for (text, at, vni, telex, want) in Self.rows {
                for (method, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                    // (Chữ có sẵn trong ô Firefox của bài thử được gõ vào: chỉ dùng được khi gõ ra đúng như vậy.)
                    if field.name.contains("Firefox"), !text.allSatisfy(\.isASCII) { continue }
                    XCTAssertEqual(field.type(method, text, at, keys), want, "\(field.name) · \(text.debugDescription) |\(at) · \(method) \(keys)")
                }
            }
        }
    }

    /// Firefox báo chậm vài phím (máy bận): ← / → rồi phím dấu vẫn vào đúng từ, và không bao giờ vào từ bên cạnh ("chào bạn", lùi 5 lần, 1 từng ra "chào bán" vì
    /// "lớn|" lúc chưa báo dấu cách trông y như "lớn| " vừa lùi xong — IME Lab 51314442188). Home / End trên trang như vậy: dấu ra lúc trang báo đủ, hay còn
    /// nguyên số.
    func testArrowsOnASlowFirefoxPage() {
        for (keys, want) in [("lo71n ←2", "lờn "), ("lo71n x←←←→2", "lờn x"), ("cha2o ba5n ←←←←←1", "cháo bạn "), ("chao ban←←←←2", "chào ban"), ("ba ←n5", "bạn ")] {
            for slate in [false, true] {
                for lag in 0...3 {
                    for step in [60.0, 110, 150, 210, 360] {
                        let f = ChromiumField()
                        f.options.method = .vni
                        f.gecko = true
                        f.slateHole = slate
                        f.lag = lag
                        f.stepMS = step
                        f.type(keys)
                        f.finish()
                        f.idle()
                        XCTAssertEqual(f.text, want, "\(keys) slate \(slate) trễ \(lag) nhịp \(step)")
                    }
                }
            }
        }
        for lag in 0...3 {
            for step in [110.0, 210, 360] {
                let f = ChromiumField()
                f.options.method = .vni
                f.gecko = true
                f.lag = lag
                f.stepMS = step
                f.type("lo71n↖↘2")
                f.finish()
                f.idle()
                XCTAssertTrue(["lờn", "lớn2"].contains(f.text), "trễ \(lag) nhịp \(step): \(f.text)")
                if lag == 0 { XCTAssertEqual(f.text, "lờn", "nhịp \(step)") }
            }
        }
    }

    /// Chữ tổ hợp (macOS hay viết tên file kiểu này: "lớn" là l o + móc + sắc + n): con trỏ ở cuối từ, đổi dấu — không để lại dấu cũ.
    func testDecomposedText() {
        for (text, vni, telex, want) in [("lớn", "2", "f", "lờn"), ("việt", "1", "s", "viết"), ("xin chào", "1", "s", "xin cháo")] {
            for (method, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                let f = Field()
                f.options.method = method
                f.units = Array(text.decomposedStringWithCanonicalMapping.utf16)
                f.sel = (f.units.count, 0)
                f.type(keys)
                let raw = (text + keys).precomposedStringWithCanonicalMapping
                XCTAssertTrue([want, raw].contains(f.text.precomposedStringWithCanonicalMapping), "\(text) \(method): \(f.text.debugDescription)")
            }
        }
    }

    /// Có vùng bôi đen: phím gõ thay vùng đó, không đụng chữ quanh nó.
    func testSelectionIsReplaced() {
        for (text, from, count, vni, telex, want) in [("lớn bạn", 0, 3, "xa1 ", "xas ", "xá  bạn"), ("chào", 2, 2, "u2 ", "uf ", "chù "), ("một hai", 4, 3, "ba5n", "bajn", "một bạn")] {
            for (method, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                let f = Field()
                f.options.method = method
                f.units = Array(text.utf16)
                f.sel = (from, count)
                f.type(keys)
                XCTAssertEqual(f.text, want, "\(text) \(method)")
            }
        }
    }

    /// Bộ gõ bị gắn lại giữa một từ, và một phím đã tới đúng lúc trình duyệt chưa có con trỏ (Google Sheets mở ô soạn ở phím chữ đầu tiên): từ ấy vẫn ra dấu.
    func testAttachedAgainInsideAWord() {
        for (m, keys, want) in [(InputMethod.vni, "d9a38ng ", "đẳng "), (.vni, "u72 ", "ừ "), (.vni, "a1 ", "á "), (.telex, "ddawngr ", "đẳng "), (.vni, "to6i ", "tôi "), (.vni, "xin ", "xin "), (.vni, "12 ", "12 ")] {
            for step in [40.0, 80, 120] { for start in ["", "a b "] { for detached in [false, true] {
                var grid = NewMessageAfterARestTests.field("x"); (grid.caret, grid.tail, grid.opens) = (0, 1, true)
                let p = ChromiumTab(m, [grid, NewMessageAfterARestTests.field(start)]); p.wait(1500); p.queue = PageQueue()
                for (i, c) in keys.enumerated() {
                    if i == 1 { p.wait(step - 6); p.nowhere = true; if detached { p.attachedAgain() }; p.press(c, ms: 6); continue }
                    if i == 2 { p.wait(step - 6); p.nowhere = false; p.attachedAgain(); p.press(c, ms: 6); continue }
                    p.press(c, ms: step)
                }
                p.wait(900)
                XCTAssertEqual(p.texts[1], start + want, "\(m) \(keys) mỗi \(step) ms, bị gỡ ra trước phím ấy \(detached), sau \(start.debugDescription) — \(p.seen.map(\.text).suffix(6))")
            } } }
        }
    }
}
