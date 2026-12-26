import XCTest
@testable import VietEngine

/// Bảng THAO TÁC × LOẠI Ô: ⌫, đổi dấu, gõ tiếp một từ đã xong… phải ra cùng một chữ ở mọi nơi. Ô văn bản đọc lại được chữ từ chính nó; terminal
/// thì không cho đọc gì — tới 1.15.7, ⌫ lùi qua dấu cách về từ trước rồi gõ phím dấu ra "chào1" ở mọi terminal.
final class EditingMatrixTests: XCTestCase {
    /// (tên, VNI, Telex, chữ phải có)
    static let rows: [(String, String, String, String)] = [
        ("dấu cuối từ", "chao2 ", "chaof ", "chào "),
        ("dấu giữa từ", "cha2o ", "chafo ", "chào "),
        ("đổi dấu trong từ", "cha2o1 ", "chafos ", "cháo "),
        ("bỏ dấu trong từ", "cha2o0 ", "chafoz ", "chao "),
        ("gõ sai một chữ, ⌫, gõ tiếp", "cha2p⌫o ", "chafp⌫o ", "chào "),
        ("⌫ một chữ rồi đổi dấu", "cha2o⌫o1 ", "chafo⌫os ", "cháo "),
        ("⌫ hết từ rồi gõ lại", "cha2o⌫⌫⌫⌫to6i ", "chafo⌫⌫⌫⌫tooi ", "tôi "),
        // (Terminal trong trang web, tới 1.15.7: "aá1", "dđ9" — sau ⌫ bộ gõ tưởng ô đã rõ là ô thường.)
        ("gõ nhầm chữ đầu, ⌫, từ một chữ cái", "x⌫a1 ", "x⌫as ", "á "),
        ("gõ nhầm chữ đầu, ⌫, chữ đ", "a⌫d9 ", "a⌫dd ", "đ "),
        ("gõ nhầm hai chữ, ⌫⌫, từ một chữ cái", "tu⌫⌫o63 ", "tu⌫⌫oor ", "ổ "),
        ("⌫ dấu cách rồi thêm dấu", "chao ⌫2 ", "chao ⌫f ", "chào "),
        ("⌫ dấu cách rồi đổi dấu", "cha2o ⌫1 ", "chafo ⌫s ", "cháo "),
        ("⌫ dấu cách rồi bỏ dấu", "cha2o ⌫0 ", "chafo ⌫z ", "chao "),
        ("⌫ dấu cách và một chữ rồi gõ lại có dấu", "cha2o ⌫⌫o1 ", "chafo ⌫⌫os ", "cháo "),
        ("⌫ dấu cách rồi thêm chữ", "to6 ⌫i ", "too ⌫i ", "tôi "),
        ("⌫ dấu cách, gõ dính một từ nữa", "cha2o ⌫ba5n ", "chafo ⌫bajn ", "chàobạn "),
        ("⌫ dấu cách, gõ dính một từ nữa có dấu ở cuối", "quye63n ⌫hoa2 ", "quyeenr ⌫hoaf ", "quyểnhòa "),
        ("⌫ dấu cách, gõ dính một từ có đ", "to6i ⌫d9i ", "tooi ⌫ddi ", "tôiđi "),
        ("⌫ dấu cách sau hai từ dính nhau, gõ dính từ thứ ba", "an ⌫o6 ⌫khoa1 ", "an ⌫oo ⌫khoas ", "anôkhóa "),
        ("⌫ qua cả từ sau, đổi dấu từ trước", "cha2o ba5n⌫⌫⌫⌫1 ", "chafo bajn⌫⌫⌫⌫s ", "cháo "),
        ("⌫ qua hai từ, đổi dấu", "to6i d9i ho5c⌫⌫⌫⌫⌫⌫⌫1 ", "tooi ddi hojc⌫⌫⌫⌫⌫⌫⌫s ", "tối "),
        ("hai dấu cách, ⌫⌫, đổi dấu", "cha2o  ⌫⌫1 ", "chafo  ⌫⌫s ", "cháo "),
        ("dấu phẩy, ⌫, đổi dấu", "cha2o,⌫1 ", "chafo,⌫s ", "cháo "),
        ("số sau từ, ⌫⌫, đổi dấu", "cha2o ba5n 2⌫⌫1 ", "chafo bajn 2⌫⌫s ", "chào bán "),
        ("⌫ hết dòng rồi gõ", "d9i ⌫⌫⌫d9e6m2 ", "ddi ⌫⌫⌫ddeemf ", "đềm "),
        ("câu dài, ⌫ giữa câu", "ho6m nay to6i d9i ho5c ⌫⌫⌫⌫ho5p ", "hoom nay tooi ddi hojc ⌫⌫⌫⌫hojp ", "hôm nay tôi đi họp "),
        ("từ tiếng Anh, ⌫ về từ Việt, đổi dấu", "cha2o hello⌫⌫⌫⌫⌫⌫1 ", "chafo hello⌫⌫⌫⌫⌫⌫s ", "cháo "),
        ("gõ nhầm dấu cách giữa từ", "vie6 ⌫t5 ", "viee ⌫tj ", "việt "),
        ("gõ nhầm dấu cách trước phụ âm cuối", "d9uo7 ⌫c5 ", "dduow ⌫cj ", "được "),
        ("gõ nhầm chữ cuối, dấu cách, ⌫⌫", "cha2op ⌫⌫ ", "chafop ⌫⌫ ", "chào "),
        ("từ viết tắt, ⌫, gạch chữ d", "HD ⌫9 ", "HD ⌫D ", "HĐ "),
        ("từ tiếng Anh, ⌫, thêm chữ", "user ⌫s ", "user ⌫s ", "users "),
        // Con trỏ tới cuối một từ bằng mũi tên thì từ đó được gõ tiếp (người dùng 2026-12-23: "lớn", dấu cách, ←, 2 phải ra "lờn").
        ("← về cuối từ, đổi dấu", "lo71n ←2", "lowns ←f", "lờn "),
        ("← nhiều lần, đổi dấu từ trước nữa", "cha2o ba5n ←←←←←1", "chafo bajn ←←←←←s", "cháo bạn "),
        ("← về một từ chưa có dấu", "chao ban←←←←2", "chao ban←←←←f", "chào ban"),
        ("← về cuối từ, thêm chữ", "ba ←n5", "ba ←nj", "bạn "),
        ("← về cuối từ, bỏ dấu", "cha2o ←0", "chafo ←z", "chao "),
        ("← ← ← → rồi đổi dấu", "lo71n x←←←→2", "lowns x←←←→f", "lờn x"),
        ("←, ⌫, đổi dấu", "lo71n ←⌫2", "lowns ←⌫f", "lờ "),
        ("←, gõ dính một từ nữa", "lo71n ←cha2o", "lowns ←chafo", "lớnchào "),
        ("←, gõ dính một từ nữa (dấu của từ trước không được dời)", "cha2o ←ba5n", "chafo ←bajn", "chàobạn "),
        ("← đổi dấu, gõ tiếp từ mới", "lo71n ←2 ba5n", "lowns ←f bajn", "lờn bạn "),
        ("← đổi dấu hai lần", "lo71n ←21", "lowns ←fs", "lớn "),
        ("← về từ tiếng Anh, thêm chữ", "user ←s", "user ←s", "users "),
    ]

    /// Mọi loại ô: gõ một chuỗi phím ("⌫": phím xoá), trả về chữ cuối cùng.
    static let fields: [(name: String, type: (InputMethod, String) -> String)] = [
        ("ô văn bản Cocoa", { m, keys in
            let f = Field()
            f.options.method = m
            for k in keys { if k == "⌫" { f.backspace() } else if k == "←" || k == "→" { f.arrow(left: k == "←") } else { f.type(String(k)) } }
            return f.text
        }),
        ("terminal (kitty, WezTerm, Rex, Muxy)", { m, keys in shell(.inline, m, keys) }),
        ("terminal, không ký tự mồi", { m, keys in shell(.inlineBare, m, keys) }),
        ("terminal trong ứng dụng Electron", { m, keys in shell(.inlineKeyed, m, keys) }),
        ("GTK", { m, keys in let f = DirectToolkitField(.gtk, m); f.type(keys); return f.text }),
        ("SDL 3", { m, keys in let f = DirectToolkitField(.sdl, m); f.type(keys); return f.text }),
        ("Ghostty", { m, keys in ghostty(m, keys, gap: 0.09) }),
        ("Ghostty, gõ nhanh hơn lần gửi", { m, keys in ghostty(m, keys, gap: 0.001) }),
        ("iTerm2 (tự xử lý mũi tên)", { m, keys in screen(m, keys, hidden: "←→", echoes: { _ in true }) }),
        ("iTerm2, shell in lại chậm", { m, keys in screen(m, keys, hidden: "←→", echoes: { $0 % 3 == 2 }) }),
        ("Terminal của Apple (tự xử lý ⌫, không đưa cho bộ gõ)", { m, keys in screen(m, keys, hidden: "⌫←→", echoes: { _ in true }) }),
        ("Terminal của Apple, shell in lại chậm", { m, keys in screen(m, keys, hidden: "⌫←→", echoes: { $0 % 3 == 2 }) }),
        ("iTerm2, máy nghẽn đọc thiếu lần nhấn", { m, keys in screen(m, keys, hidden: "←→", merges: !keys.contains("→"), echoes: { _ in true }) }),
        ("Terminal của Apple, máy nghẽn đọc thiếu lần nhấn", { m, keys in screen(m, keys, hidden: "⌫←→", merges: !keys.contains("→") && !(keys.contains("←") && keys.contains("⌫")), echoes: { _ in true }) }),
        ("terminal trong trang web (fx.sh), Chromium", { m, keys in chromium(m, keys) { $0.lands = true } }),
        ("terminal trong trang web (xterm.js), Chromium", { m, keys in chromium(m, keys) { $0.lands = true; $0.xterm = true } }),
        ("ô web thường, Chromium", { m, keys in keys.contains("←") ? plainChromium(m, keys, step: 110) : chromium(m, keys) { $0.lands = true; $0.switchToField("") } }),
        ("ô web thường, Chromium, gõ nhanh", { m, keys in plainChromium(m, keys, step: 45) }),
        ("terminal trong trang web (fx.sh), Firefox", { m, keys in gecko(m, keys, swallow: true) }),
        ("ô web thường, Firefox", { m, keys in gecko(m, keys, swallow: false) }),
        ("ô web thường, Firefox, trang chậm", { m, keys in gecko(m, keys, swallow: false, lag: 0.15) }),
        ("RustCord (đường phím)", { m, keys in KeyApp.typed(keys.replacingOccurrences(of: "⌫", with: "\u{8}").replacingOccurrences(of: "←", with: String(Session.leftArrow))
            .replacingOccurrences(of: "→", with: String(Session.rightArrow)), method: m) }),
        ("Java (JetBrains Runtime)", { m, keys in java(true, m, keys) }),
        ("Java (JDK gốc, có trợ thủ)", { m, keys in java(false, m, keys) }),
    ]

    private static func chromium(_ m: InputMethod, _ keys: String, _ setUp: (WtermPage) -> Void) -> String {
        let p = WtermPage(m)
        setUp(p)
        p.type(keys, ms: 110)
        p.pause(500)
        return p.field ?? p.line
    }
    private static func gecko(_ m: InputMethod, _ keys: String, swallow: Bool, lag: Double = 0.006) -> String {
        let p = GeckoPage(m, swallow: swallow, lag: lag)
        p.bothWays = true
        p.movesCaret = true
        p.type(keys, ms: 110)
        p.finish()
        XCTAssertTrue(p.probes <= (!swallow && lag <= 0.02 ? 0 : keys.filter { "\r←→".contains($0) }.count + 1),
                      "soạn hộ nhiều nhất một chữ cái mỗi dòng, và chỉ khi ô không cho thấy gì: \(p.probes) ở \(keys.debugDescription), báo sau \(lag)")
        return swallow ? p.line : p.text
    }
    private static func shell(_ style: TerminalStyle, _ m: InputMethod, _ keys: String) -> String {
        let t = Shell()
        t.style = style
        t.options.method = m
        for k in keys { if k == "⌫" { t.backspace() } else if k == "←" || k == "→" { t.arrow(left: k == "←") } else { t.type(String(k)) } }
        return t.text
    }
    private static func plainChromium(_ m: InputMethod, _ keys: String, step: Double) -> String {
        let f = ChromiumField()
        f.options.method = m
        f.stepMS = step
        f.promptReports = true
        f.canSettle = true
        f.type(keys)
        f.finish()
        return f.text
    }
    /// iTerm2, Terminal của Apple: các phím `hidden` tới thẳng shell; bộ gõ chỉ biết có những lần nhấn nào (`KeyWatch.unseenKeys`), lúc phím kế tiếp
    /// tới.
    /// `merges`: máy nghẽn, nhiều lần nhấn liền nhau của cùng một phím chỉ đọc thấy một.
    /// `drops`: trong một loạt lần nhấn liền nhau, lần thứ mấy không ai đọc kịp — mà bộ đọc phím không biết là mình đã lỡ.
    private static func screen(_ m: InputMethod, _ keys: String, hidden: String, merges: Bool = false, drops: Int? = nil, echoes: (Int) -> Bool) -> String {
        let t = ScreenTerminal()
        t.prompt = "~/viec $ "
        t.options.method = m
        var unseen: [Session.UnseenKey] = []
        for (i, k) in keys.enumerated() {
            if hidden.contains(k) {
                t.insertText(k == "⌫" ? "\u{7f}" : k == "←" ? "\u{1b}[D" : "\u{1b}[C")
                if echoes(i) { t.echo() }
                t.tick(120)
                unseen.append(k == "⌫" ? .backspace : k == "←" ? .left : .right)
                continue
            }
            let hadUnseen = !unseen.isEmpty
            if merges { unseen = unseen.reduce(into: []) { if $0.last != $1 { $0.append($1) } } }
            if let drops, unseen.count > drops + 1 { unseen.remove(at: drops) }
            let known = unseen.isEmpty || t.session.pressedUnseen(unseen, t, options: t.options, quiet: merges ? 0.4 : 0.12, sure: !merges)
            unseen = []
            if k == "⌫" { t.press(k, echoes: echoes(i)) } else { t.type(String(k), echoes: echoes(i), gap: known ? hadUnseen ? .unverified : .none : .bypassed) }
        }
        t.echo()
        return t.line
    }
    /// iTerm2 trên máy chậm: bốn lần ← liền tay mà chỉ đọc thấy ba, phím dấu tới ngay sau đó (IME Lab 51391631289: "echo chào1 bạn", "echo lớn2 x"). Con trỏ thật trên
    /// màn hình cho biết nó đang đứng ở đâu.
    func testArrowPressNobodySaw() {
        for (vni, telex, want) in [("echo cha2o ba5n←←←←1", "echo chafo bajn←←←←s", "echo cháo bạn"), ("echo chao ban←←←←2", "echo chao ban←←←←f", "echo chào ban"),
                                   ("echo lo71n x←←←→2", "echo lowsn x←←←→f", "echo lờn x"), ("echo lo71n xin←←←←2", "echo lowsn xin←←←←f", "echo lờn xin")] {
            for (method, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                for drops in 0..<3 {
                    XCTAssertEqual(Self.screen(method, keys, hidden: "←→", drops: drops) { _ in true }, want, "\(keys) lỡ lần \(drops)")
                }
            }
        }
    }

    private static func ghostty(_ m: InputMethod, _ keys: String, gap: Double) -> String {
        let t = GhosttySim()
        t.options.method = m
        for k in keys { t.press(k == "⌫" ? .backspace : k == "←" ? .left : k == "→" ? .right : .char(k), gap: gap) }
        t.wait(1)
        return t.text
    }
    private static func java(_ jbr: Bool, _ m: InputMethod, _ keys: String) -> String {
        let f = JavaDirectField(jbr: jbr, m)
        f.type(keys.replacingOccurrences(of: "⌫", with: "<"))
        return f.text
    }

    /// Dòng dài: mọi từ đều đúng, kể cả sau rất nhiều chữ mà ô chưa cho thấy gì (terminal vẽ trong trang có con trỏ không bao giờ dời).
    func testLongLines() {
        let vni = "xin cha2o ca1c ba5n to6i d9ang go4 tie61ng vie65t tre6n trang na2y ra61t da2i d9e63 xem no1 co1 co2n d9u1ng kho6ng nhe1 "
        let telex = "xin chafo casc bajn tooi ddang gox tieesng vieejt treen trang nafy raast dafi ddeer xem nos cos cofn ddusng khoong nhes "
        let want = "xin chào các bạn tôi đang gõ tiếng việt trên trang này rất dài để xem nó có còn đúng không nhé "
        for field in Self.fields {
            for (method, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                XCTAssertEqual(field.type(method, keys), want, "\(field.name) · \(method)")
            }
        }
    }

    /// Firefox: trang tự xoá trắng ô giữa hai lần gõ, bộ gõ không được gắn lại (nút gửi tin…) — chữ gõ sau đó phải rơi đúng chỗ, dù trang chưa
    /// kịp báo gì. Không ký tự xoá nào nằm lại trong ô (IME Lab 51258295641: "hox␡␡ae d").
    func testFieldWipedByThePage() {
        for before in ["d9a3ng, vie65t.", "xin cha2o ", "OK ", "A1 ", "abc", "O7 D9"] {
            for rest in [0.2, 1.5, 4.0] {
                for lag in [0.004, 0.03, 0.15] {
                    for (after, want) in [("ho5⌫a d9⌫e ", "ha e "), ("d9a38ng ca61p ", "đẳng cấp "), ("D9u1ng ", "Đúng ")] {
                        for ms in [4.0, 25, 60, 110] {
                            let p = GeckoPage(.vni, swallow: false, lag: lag)
                            p.bothWays = true
                            p.type(before, ms: 100)
                            p.pause(600)
                            p.wipe()
                            p.pause(rest * 1000)
                            p.type(after, ms: ms)
                            p.finish()
                            p.pause(2000)
                            XCTAssertFalse(p.text.contains("\u{7f}"), "\(before) | \(after) nghỉ \(rest) trễ \(lag) nhịp \(ms): \(p.text.debugDescription)")
                            if rest > 1 { XCTAssertEqual(p.text, want, "\(before) | \(after) nghỉ \(rest) trễ \(lag) nhịp \(ms)") }
                        }
                    }
                }
            }
        }
    }

    /// Trình soạn có định dạng ở Firefox, Zen: phím dấu bấm sau khi dời con trỏ được sửa lúc trang báo về, tức giữa hai phím; rồi trang tự xoá trắng ô. Từ gõ sau đó là một từ
    /// mới, không phải phần nối dài của từ cũ ("lờn", trang xoá, "lo71n" từng nằm nguyên phím — IME Lab 51541678124).
    func testRichFieldWipedAfterALateRepair() {
        for lag in [0.006, 0.08, 0.13, 0.2] {
            for rest in [900.0, 2300] {
                for left in ["", "\n"] { for (after, want) in [("lo71n ", "lớn "), ("cha2o ", "chào "), ("d9i ", "đi "), ("O73 ", "Ở ")] {
                    let p = GeckoPage(.vni, swallow: false, lag: lag)
                    p.bothWays = true
                    p.type("lo71n", ms: 120)
                    p.type("→", ms: 150)            // (Home, End, → ở cuối ô: bộ gõ không biết con trỏ tới đâu)
                    p.type("2", ms: 300)
                    p.pause(rest)
                    XCTAssertEqual(p.text, "lờn", "trễ \(lag) nghỉ \(rest)")
                    p.wipe(leaving: left)
                    p.pause(1000)
                    p.type(after, ms: 120)
                    p.finish()
                    XCTAssertEqual(p.text, want + left, "trễ \(lag) nghỉ \(rest) còn \(left.debugDescription)")
                } }
            }
        }
    }

    /// fx.sh ở Firefox: gõ tiếp ngay sau ⏎ thì từ đầu của dòng mới cũng đúng từ phím đầu tiên, không hiện phím thô.
    func testNextLineRightAfterEnter() {
        for (method, keys, want) in [(InputMethod.vni, "xin cha2o ba5n nhe1\rd9a38ng ca61p ", "đẳng cấp "), (.telex, "xin chafo bajn nhes\rddawngr caaps ", "đẳng cấp ")] {
            for ms in [45.0, 110] {
                let p = GeckoPage(method, swallow: true, lag: 0.006)
                p.bothWays = true
                p.type(keys, ms: ms)
                p.finish()
                XCTAssertEqual(p.line, want, "\(method) nhịp \(ms)")
                XCTAssertEqual(p.lines, ["xin chào bạn nhé"], "\(method) nhịp \(ms)")
                let raw = p.shown.filter { $0.contains("9") || $0.hasPrefix("dda") }
                XCTAssertTrue(raw.isEmpty, "\(method) nhịp \(ms): hiện phím thô \(raw)")
            }
        }
    }

    /// fx.sh ở Firefox trên máy chậm: trang vẽ chậm hơn thời gian chữ cái của lần dò nằm trong ô nên không lần dò nào có kết luận. → ở cuối dòng, nghỉ tay, gõ từ kế
    /// tiếp: từ ấy từng nằm nguyên "cu5" (IME Lab 51565730967). Ô thường trên trang đứng hình suốt lúc ấy thì phần dọn của lần sửa phải rơi đúng chỗ.
    func testArrowAtTheEndOfALineThatNeverShows() {
        for swallow in [true, false] {
            for (frame, phase) in [(0.034, 0.0), (0.034, 0.02), (0.05, 0.0), (0.05, 0.013), (0.05, 0.03)] {
                for (first, shown) in [("cha2o ", "chào "), ("D9u1ng ro62i ", "Đúng rồi "), ("ls ", "ls "), ("ho5c", "học")] {
                    for arrows in ["→", "→→", "→←→", "←→→"] {
                        for (keys, want) in [("cu5 ", "cụ "), ("d9a38ng ca61p ", "đẳng cấp ")] {
                            for frozen in swallow ? [0, 0.9] : [2.5, 4] {
                                let p = GeckoPage(.vni, swallow: swallow, lag: 0.002)
                                p.bothWays = true
                                p.movesCaret = true
                                p.frame = frame
                                p.framePhase = phase
                                p.freeze(frozen)
                                p.type(first + arrows, ms: 110)
                                p.pause(1300)
                                p.type(keys, ms: 110)
                                p.pause(5000)
                                XCTAssertEqual(swallow ? p.line : p.text, shown + want,
                                               "\(swallow ? "terminal" : "ô thường") khung \(frame)+\(phase) đứng hình \(frozen): \(first)\(arrows) \(keys)")
                            }
                        }
                    }
                }
            }
        }
    }

    /// Mũi tên trong ô còn trống rồi gõ liền tay: từ đầu tiên vẫn ra dấu ngay, dù trang vẽ chậm chưa cho biết ô là gì (fx.sh ở Zen: "ddawngr caaps " từng nằm nguyên, IME Lab 51621118430).
    func testArrowInAnEmptyFieldThenTheFirstWord() {
        for swallow in [true, false] {
            for (frame, phase) in [(0.0167, 0.0), (0.034, 0.02), (0.05, 0.013), (0.05, 0.03)] {
                for arrows in ["→", "←", "→→←"] {
                    for (method, keys, want) in [(InputMethod.telex, "ddawngr caaps ", "đẳng cấp "), (.vni, "cu5 a1 ", "cụ á "), (.vni, "D9u1ng ", "Đúng ")] {
                        for frozen in [0, 1.5] {
                            let p = GeckoPage(method, swallow: swallow, lag: 0.002)
                            p.bothWays = true
                            p.movesCaret = true
                            p.frame = frame
                            p.framePhase = phase
                            p.freeze(frozen)
                            p.type(arrows + keys, ms: 110)
                            p.pause(4000)
                            XCTAssertEqual(swallow ? p.line : p.text, want, "\(swallow ? "terminal" : "ô thường") khung \(frame)+\(phase) đứng hình \(frozen): \(arrows)\(keys)")
                        }
                    }
                }
            }
        }
    }

    /// Dòng kế tiếp sau ⏎, trang vẽ chậm, dòng trước không cho kết luận gì: phải biết ô là gì rồi mới sửa được, nên chữ cái ĐẦU của dòng đã được soạn hộ và nằm lâu hơn.
    func testNextLineOnASlowPage() {
        var bad: [String] = []
        for ms in [90.0, 110, 150] {
            for (frame, phase) in [(0.034, 0.0), (0.034, 0.01), (0.034, 0.02), (0.05, 0.0), (0.05, 0.013), (0.05, 0.03), (0.05, 0.04)] {
                for (method, first, keys, want) in [(InputMethod.vni, "cha2o", "cu5 ", "cụ "), (.vni, "xin cu5", "cha2o ", "chào "), (.telex, "cuj", "ddawngr ", "đẳng "), (.vni, "ls", "lo71n ", "lớn ")] {
                    let p = GeckoPage(method, swallow: true, lag: 0.002)
                    p.bothWays = true
                    p.frame = frame
                    p.framePhase = phase
                    p.type(first + "⏎", ms: ms)
                    p.pause(1300)
                    p.type(keys, ms: ms)
                    p.finish()
                    if p.line != want { bad.append("nhịp \(ms) khung \(frame)+\(phase): \(first)⏎\(keys)→ \(p.line)") }
                }
            }
        }
        // (Khung hình 50 ms mà cả từ chỉ có hai chữ cái: có nhịp gõ mà cả hai lần dò cùng rơi vào giữa hai khung hình.)
        XCTAssertTrue(bad.count <= 3 && bad.allSatisfy { $0.contains("khung 0.05") && $0.contains("cu5") }, "\(bad.count) / 84: \(bad.prefix(8))")
    }

    /// Ô thường ở Firefox, máy bận: chữ vừa gõ đã tới trình duyệt mà vị trí con trỏ thì chưa — trông như người dùng vừa click lùi vào giữa từ. "đại" từng ra "đa5i" (IME Lab 51582752714).
    func testCaretReportedAfterTheText() {
        for (method, keys, want) in [(InputMethod.vni, "Vie65t Nam, d9a5i ho5c d9a38ng ", "Việt Nam, đại học đẳng "), (.telex, "xin chaof ddawngr caaps ", "xin chào đẳng cấp "),
                                     (.vni, "ho5c⌫c d9a4 xong cu5 ", "học đã xong cụ "), (.vni, "cha2o ba5m⌫n nhe1 ", "chào bạn nhé ")] {
            for late in [0.004, 0.02, 0.045, 0.09] {
                for lag in [0.002, 0.02, 0.06] {
                    for ms in [30.0, 45, 70, 110] {
                        let p = GeckoPage(method, swallow: false, lag: lag)
                        p.bothWays = true
                        p.caretLate = late
                        p.type("a ", ms: 110)
                        p.pause(1500)
                        p.type(keys, ms: ms)
                        p.finish()
                        p.pause(500)
                        XCTAssertEqual(p.text, "a " + want, "con trỏ trễ \(late) trang \(lag) nhịp \(ms)")
                    }
                }
            }
        }
    }

    /// Ô THƯỜNG trên một trang Firefox đứng hình ngay từ chữ đầu: người dùng gõ, không thấy gì, ⌫, ⏎, nghỉ, gõ lại. Trang tỉnh dậy và báo dần từng phím: "ô rỗng lại" lúc đó là của các phím xoá,
    /// con trỏ đọc được là chỗ từ trước các phím ấy. Tới 1.15.7 (và bản đầu của 1.15.8) có ca ô giữ lại cả ký tự xoá: "uwfx…ừ ban".
    func testFrozenOrdinaryFieldKeepsNoMarks() {
        let cases: [(InputMethod, String)] = [
            (.telex, "⎋wi⌫⌫⌫uwf ban "), (.telex, "wi⌫⌫⌫uwf ban "), (.telex, "⎋wi⌫⌫⌫uwf Beepsn "), (.telex, "ddo⏎|si→af⌫⌫af "), (.vni, "⎋d9u⏎|7o7ng2 "), (.vni, "em⏎|o6⌫⌫g6 "),
            (.telex, "chaof⌫⌫⌫⌫⌫⌫|chaof banj "), (.vni, "cha2o→|⌫⌫⌫⌫ho5c "), (.telex, "b⌫banj ddi "), (.vni, "cu5⌫⌫⌫|cu5 to1i "), (.vni, "a1⏎|a1 o63 "), (.telex, "ANH DDuwo⏎|wcj⌫j→")]
        for frozen in [1.2, 1.5, 1.6, 2.5, 4] {
            for ms in [45.0, 75, 110, 150] {
                for (frame, phase, busy) in [(0.0167, 0.0, 0.005), (0.0167, 0.009, 0.005), (0.0167, 0.004, 0.012), (0.05, 0.013, 0.02)] {
                    for (method, keys) in cases {
                        let p = GeckoPage(method, swallow: false, lag: 0.002, busy: busy)
                        p.bothWays = true
                        p.movesCaret = true
                        p.frame = frame
                        p.framePhase = phase
                        p.freeze(frozen)
                        for (i, part) in keys.split(separator: "|").enumerated() {
                            if i > 0 { p.pause(1300) }
                            p.type(String(part), ms: ms)
                        }
                        p.pause(8000)
                        let text = p.cells.joined(separator: "⏎") + p.text
                        XCTAssertFalse(text.contains("\u{7f}") || text.lowercased().contains("x"), "đứng hình \(frozen) nhịp \(ms) khung \(frame)+\(phase) \(keys): \(text.debugDescription)")
                    }
                }
            }
        }
    }

    /// Như trên, rồi sửa ngay chỗ ấy: ⌫ lùi qua chỗ đã bấm → không làm GTV quên từ sau nằm ở đâu.
    func testDeletingBackPastTheArrow() {
        for swallow in [true, false] {
            for (keys, want) in [("cha2o →ba⌫⌫co5 ", "chào cọ "), ("cha2o ba5n→⌫⌫⌫lo71n ", "chào lớn "), ("ho5c→⌫⌫⌫a1 ", "á "), ("cha2o→⌫⌫i2nh ", "chình "), ("cha2o →←← co5 ", "chà cọ o "),
                                 ("cha2o →lo71n ←2→", "chào lờn "), ("cu5→lo71n ←2→", "cụlờn "), ("cu5→lo71n⌫2 ", "cụlờ "), ("xin cu5→cha2o ba5n ←←←←←1→→→→→", "xin cụcháo bạn "), ("cha2o →lo71n ⌫2 ", "chào lờn "), ("cha2o →cu5 an ←←←←1→→→→", "chào cú an "), ("ls →→cha2o ba5n ←←←←←1", "ls cháo bạn ")] {
                for (frame, phase) in [(0.034, 0.0), (0.05, 0.013), (0.05, 0.03)] {
                    let p = GeckoPage(.vni, swallow: swallow, lag: 0.002)
                    p.bothWays = true
                    p.movesCaret = true
                    p.frame = frame
                    p.framePhase = phase
                    p.freeze(swallow ? 0 : 4)
                    p.type(keys, ms: 110)
                    p.pause(6000)
                    XCTAssertEqual(swallow ? p.line : p.text, want, "\(swallow ? "terminal" : "ô thường") khung \(frame)+\(phase): \(keys)")
                }
            }
        }
    }

    func testEveryEditingActionInEveryField() {
        for field in Self.fields {
            for row in Self.rows {
                // xterm.js giữ chữ hoa và dấu cách trong ô nhập ẩn, ⌫ thì nó tự xử lý: từ ĐẦU TIÊN toàn chữ hoa rồi ⌫ trông như ô thường chậm.
                if field.name.contains("xterm.js), Chromium"), row.0.hasPrefix("từ viết tắt") { continue }
                for (method, keys) in [(InputMethod.vni, row.1), (.telex, row.2)] {
                    XCTAssertEqual(field.type(method, keys), row.3, "\(field.name) · \(row.0) · \(method) \(keys)")
                }
            }
        }
    }

    /// Từ ĐẦU TIÊN gõ vào một ô vừa mở (người dùng 2026-12-23: "bắt đầu gõ đẳng trong fx.sh thì bị khựng lâu mới ra chữ"): phím dấu ra dấu NGAY ở phím
    /// ấy, không phím thô nào hiện ra, dù terminal hay ô thường, dù trang báo về nhanh hay chậm. (VNI: phím dấu là chữ số — chữ số nào hiện ra là
    /// phím thô.)
    func testFirstWordNeverShowsARawKey() {
        for (keys, want) in [("d9a38ng ca61p ", "đẳng cấp "), ("a1 o63 ", "á ổ "), ("cha2o ", "chào "), ("tie61ng vie65t ", "tiếng việt "), ("D9u1ng ro62i ", "Đúng rồi ")] {
            for ms in [45.0, 70, 110, 200] {
                let c = WtermPage(.vni)
                c.lands = true
                c.type(keys, ms: ms)
                XCTAssertEqual(c.line, want, "Chromium \(ms) ms")
                XCTAssertTrue(c.shown.allSatisfy { !$0.contains(where: \.isNumber) }, "Chromium \(ms) ms: \(c.shown)")
                for swallow in [true, false] {
                    for lag in [0.002, 0.006, 0.02, 0.08, 0.3] {
                        let g = GeckoPage(.vni, swallow: swallow, lag: lag)
                        g.bothWays = true
                        g.type(keys, ms: ms)
                        g.finish()
                        XCTAssertEqual(swallow ? g.line : g.text, want, "Firefox \(swallow) \(ms) ms, báo sau \(lag)")
                        XCTAssertTrue(g.shown.allSatisfy { !$0.contains(where: \.isNumber) }, "Firefox \(swallow) \(ms) ms, báo sau \(lag): \(g.shown)")
                        // (Ô thường báo kịp thì không chữ nào được soạn hộ; chưa thấy gì thì nhiều nhất một chữ mỗi dòng.)
                        XCTAssertTrue(g.probes <= (!swallow && lag <= 0.02 ? 0 : 1), "Firefox \(swallow) \(ms) ms, báo sau \(lag)")
                    }
                }
            }
        }
    }
}
