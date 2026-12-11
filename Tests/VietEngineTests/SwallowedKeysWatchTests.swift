import XCTest
@testable import VietEngine

/// Bộ đệm của Chromium như bộ gõ đọc được (render_widget_host_view_cocoa.mm): chữ vào trong keyDown được chèn ngay vào bộ
/// đệm ở đầu (`_markedRange.location` là 0 khi chưa lần soạn nào bị huỷ), con trỏ đặt ngay sau chữ vừa chèn; trang báo về
/// thì cả bộ đệm bị thay.
private struct ChromiumCache {
    var units: [UInt16] = []
    var caret = 0

    mutating func guess(_ text: String) {
        units.insert(contentsOf: Array(text.utf16), at: 0)
        caret = text.utf16.count
    }

    mutating func report(_ text: String, caret: Int) {
        units = Array(text.utf16)
        self.caret = caret
    }

    var before: String { String(decoding: units.prefix(caret), as: UTF16.self) }

    func after(_ count: Int) -> String? {
        guard caret + count <= units.count else { return count == 0 ? "" : nil }
        return String(decoding: units[caret..<(caret + count)], as: UTF16.self)
    }
}

/// Bộ theo dõi ô nuốt phím, chạy trên mô hình bộ đệm của Chromium: ô nuốt phím (trang không báo gì) và ô thường (trang báo
/// lại chữ thật sau mỗi phím).
final class SwallowedKeysWatchTests: XCTestCase {
    private var watch = SwallowedKeysWatch()
    private var cache = ChromiumCache()
    private var now = 50.0
    /// Ô thường: chữ thật và con trỏ thật của trang. nil: ô nuốt phím.
    private var field: (text: String, caret: Int)?

    override func setUp() {
        watch = SwallowedKeysWatch()
        cache = ChromiumCache()
        now = 50.0
        field = nil
    }

    /// Đầu một phím: bộ theo dõi xem bộ đệm (chữ trước con trỏ chỉ được đọc khi con trỏ đứng ngay sau lần chèn cuối, như
    /// InputController). Trả về: ở phím này có bằng chứng ô nuốt phím không.
    private func begin() -> Bool {
        let before = cache.caret > 0 && cache.caret == watch.expectedCaret ? cache.before : nil
        watch.keyBegan(caret: cache.caret, before: before, now: now)
        return watch.swallowed { cache.after($0) }
    }

    /// Phím đưa `text` vào ô (ký tự đi thẳng, hay chuỗi bộ gõ đưa). `settle`: có một rào đồng bộ xong sau phím, trước phím kế
    /// tiếp — ô thường thì lúc đó trang đã báo chữ thật.
    @discardableResult
    private func insert(_ text: String, settle: Bool = true, gap: Double = 0.08) -> Bool {
        let proof = begin()
        cache.guess(text)
        if var f = field {
            let at = f.text.utf16.index(f.text.utf16.startIndex, offsetBy: f.caret)
            f.text.insert(contentsOf: text, at: at)
            f.caret += text.utf16.count
            field = f
        }
        watch.keyEnded(inserted: text)
        if settle {
            if let f = field { cache.report(f.text, caret: f.caret) }
            watch.settled(at: now + 0.008)
        }
        now += gap
        return proof
    }

    /// Phím không ra chữ. `keepsLine`: ⏎ / ⌫.
    private func nonText(keepsLine: Bool, effect: ((inout (text: String, caret: Int)) -> Void)? = nil) {
        _ = begin()
        if var f = field, let effect {
            effect(&f)
            field = f
            cache.report(f.text, caret: f.caret)
        }
        watch.keyEnded(inserted: nil, keepsLine: keepsLine)
        now += 0.08
    }

    /// Ô nuốt phím: hai ký tự đi thẳng liền nhau, có rào sau ký tự thứ hai — bộ đệm cho thấy chúng NGƯỢC thứ tự quanh con
    /// trỏ. Một ký tự thì chưa: ô thường đang rỗng cũng báo y như vậy.
    func testSwallowFieldProvenByThirdKey() {
        XCTAssertFalse(insert("c"))
        XCTAssertFalse(insert("h"), "mới một lần chèn nằm trong bộ đệm")
        XCTAssertTrue(insert("a"), "bộ đệm là \"h|c\" sau một rào")
        XCTAssertTrue(begin(), "bộ đệm là \"a|hc\"")
    }

    /// Ô thường, trang báo sau mỗi phím: hai ký tự nằm đúng thứ tự trước con trỏ — không bao giờ là bằng chứng, và từ ký tự
    /// thứ ba ô không còn trông như ô nuốt phím (phiên gõ không được hỏi gì nữa).
    func testPlainFieldNeverProven() {
        field = ("", 0)
        for (i, ch) in "tieng viet".enumerated() {
            XCTAssertFalse(insert(String(ch)), "phím thứ \(i + 1)")
            if i >= 2 { XCTAssertFalse(watch.plausible, "ô thường giữa văn bản (phím thứ \(i + 1))") }
        }
        XCTAssertFalse(begin())
        XCTAssertFalse(watch.plausible)
    }

    /// Ô thường mà trang chưa kịp báo: bộ đệm chỉ là chữ đoán, trông y hệt ô nuốt phím — không có rào thì không kết luận.
    func testNoProofWithoutBarrier() {
        field = ("", 0)
        XCTAssertFalse(insert("c", settle: false))
        XCTAssertFalse(insert("h", settle: false))
        XCTAssertFalse(insert("a", settle: false))
        XCTAssertFalse(begin(), "bộ đệm \"a|hc\" nhưng chưa rào nào xong")
    }

    /// Rào xong sát lúc phím kế tiếp được bấm (dưới 2 ms): các báo cáo của trang có thể chưa tới bộ đệm — chưa kết luận.
    func testBarrierMustFinishBeforeTheKeyIsPressed() {
        insert("c")
        insert("h")
        _ = begin()
        cache.guess("a")
        watch.keyEnded(inserted: "a")
        watch.settled(at: now + 0.008)
        now += 0.009
        XCTAssertFalse(begin(), "rào xong 1 ms trước phím")
        now += 0.01
        XCTAssertTrue(begin(), "phím bấm 11 ms sau rào")
    }

    /// Gõ "o", ←, "d" vào một ô thường cho đúng "d|o": phím mũi tên xoá những gì đã ghi, không phải bằng chứng.
    func testArrowKeyVoidsHistory() {
        field = ("", 0)
        insert("x")
        insert("o")
        nonText(keepsLine: false) { $0.caret = 0 }
        XCTAssertFalse(insert("d"))
        XCTAssertEqual(cache.before + "|" + (cache.after(2) ?? ""), "d|xo")
        XCTAssertFalse(begin(), "ô thường báo \"d|xo\": con trỏ về đầu dòng bằng phím mũi tên")
    }

    /// Ô nuốt phím, sau ⏎ (gửi dòng lệnh): ký tự đầu của dòng mới cần HAI lần chèn trước ⏎ nằm ngược sau con trỏ.
    func testAfterEnterNeedsTwoOlderInserts() {
        insert("l")
        insert("s")
        nonText(keepsLine: true)
        XCTAssertFalse(insert("d"), "chưa ký tự nào của dòng mới vào ô")
        XCTAssertTrue(begin(), "bộ đệm \"d|sl\"")
    }

    func testAfterEnterOneOlderInsertIsNotEnough() {
        insert("l")
        nonText(keepsLine: true)
        insert("d")
        XCTAssertFalse(begin(), "trước ⏎ mới có một lần chèn")
    }

    /// Ô chat thường: ⏎ gửi tin, trang xoá trắng ô và báo — ký tự đầu của tin kế tiếp nằm một mình trong bộ đệm.
    func testChatBoxClearedOnEnter() {
        field = ("", 0)
        insert("h")
        insert("i")
        nonText(keepsLine: true) { $0 = ("", 0) }
        XCTAssertFalse(insert("d"))
        XCTAssertFalse(begin())
        XCTAssertFalse(insert("9"))
    }

    /// Focus sang một ô thường đang rỗng mà bộ gõ không biết (trang không báo gì: ô trước và ô này cùng rỗng). Ký tự đầu gõ
    /// vào đó được trang báo lại — bộ đệm là "a|", không còn lần chèn trước nằm sau con trỏ.
    func testFocusMovedToEmptyPlainField() {
        insert("x")
        insert("y")
        XCTAssertTrue(begin())
        field = ("", 0)                         // từ đây phím vào một ô thường
        watch.keyEnded(inserted: nil, keepsLine: true)      // (⏎ đóng hộp nhập, focus đổi)
        now += 0.08
        XCTAssertFalse(insert("a"))
        XCTAssertFalse(begin(), "trang đã báo \"a|\"")
    }

    /// Chuỗi bộ gõ đưa cho terminal (ký tự mồi + ký tự xoá + chữ mới) cũng là một lần chèn: ký tự kế tiếp đứng trước nó.
    func testEngineChunkCountsAsInsert() {
        insert("c")
        insert("h")
        insert("a")
        let chunk = "2\u{7f}\u{7f}à"
        XCTAssertTrue(insert(chunk))
        XCTAssertTrue(insert("o"), "bộ đệm \"2␡␡à|ahc\": con trỏ ở sau cả chuỗi, lần chèn trước (\"a\") ngay sau nó")
        XCTAssertTrue(begin(), "bộ đệm \"o|2␡␡à…\"")
    }

    /// Click / phím tắt bộ gõ không thấy: những gì đã ghi là của ô trước.
    func testUnseenClickVoidsHistory() {
        insert("c")
        insert("h")
        _ = begin()
        cache.guess("a")
        watch.keyEnded(inserted: "a", unseen: true)
        watch.settled(at: now + 0.008)
        now += 0.08
        XCTAssertFalse(begin())
        watch.focusMayHaveMoved()
        XCTAssertFalse(watch.plausible)
    }

    /// Hai chữ giống nhau liền nhau ("oo") rồi về đầu dòng bằng ⌫ là không thể; với mũi tên thì đã bị xoá sổ — còn lại
    /// trường hợp ⌫ ở ô thường: chữ sau con trỏ không đổi, con trỏ chỉ lùi.
    func testBackspaceInPlainFieldIsNotProof() {
        field = ("", 0)
        insert("o")
        insert("o")
        nonText(keepsLine: true) { f in
            f.text.removeLast()
            f.caret -= 1
        }
        XCTAssertFalse(insert("d"))
        XCTAssertFalse(begin(), "ô thường báo \"od|\"")
    }
}

/// Trang kiểu fx.sh (wterm) trong một trình duyệt Chromium, như bộ gõ thấy: bộ đệm chỉ có chữ Chromium tự đoán; phím thường
/// đi thẳng thì trang gửi ký tự của phím cho ứng dụng trong terminal; chuỗi bộ gõ chèn dài hơn một ký tự tới trang dưới
/// dạng chữ (mã phím 229), một ký tự thì trang chỉ thấy keydown của chính phím đó; lần thay có vùng tới trang là chữ mới —
/// không xoá gì — rồi keydown của phím. Phần nối với phiên gõ làm đúng như `InputController`.
private final class WtermPage: TextClient {
    let session = Session()
    var options = EngineOptions()
    /// Bật theo dõi (Helium); tắt: đường ô web như 1.15.4.
    var watching = true
    private var watch = SwallowedKeysWatch()
    private var cache = ChromiumCache()
    private(set) var line = ""
    private(set) var lines: [String] = []
    private(set) var shown: [String] = []
    var now = 20.0
    private var timers: [(at: Double, work: () -> Void)] = []
    private var plain = ""
    private var ranged: [String] = []
    private var caretNow: Int?
    private var style: TerminalStyle?

    init(_ method: InputMethod) {
        options.method = method
        session.webGuessFree = false
    }

    func selectedRange() -> (location: Int, length: Int)? { (cache.caret, 0) }
    func text(location: Int, length: Int) -> String? {
        let lo = max(0, location), hi = min(cache.units.count, location + length)
        guard lo < hi else { return length == 0 ? "" : nil }
        return String(decoding: cache.units[lo..<hi], as: UTF16.self)
    }
    func insertText(_ t: String) {
        plain += t
        cache.guess(t)
    }
    func replaceText(location: Int, length: Int, with t: String) { ranged.append(t) }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { XCTFail("ô web không dùng marked text") }
    func setMarkedText(_ t: String) { XCTFail("không gạch chân ở ô web") }
    func currentTime() -> Double { now }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { timers.append((now + delay, work)) }
    func settle() -> Bool {
        watch.settled(at: now)
        return true
    }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        guard watching, caretNow != nil else { return false }
        if atWordStart { return watch.plausible ? nil : false }
        return watch.swallowed { cache.after($0) }
    }

    private func app(_ s: String) {
        for u in s.unicodeScalars {
            switch u {
            case "\u{7f}": if !line.isEmpty { line.removeLast() }
            case "\r":
                lines.append(line)
                line = ""
            default: line.append(Character(u))
            }
        }
        shown.append(line)
    }

    private func tick(_ ms: Double) {
        let end = now + ms / 1000
        while let next = timers.filter({ $0.at <= end }).min(by: { $0.at < $1.at }) {
            timers.removeAll { $0.at == next.at }
            now = max(now, next.at)
            next.work()
        }
        now = end
    }

    /// Một phím: `bytes` là thứ trang gửi cho ứng dụng khi tự xử lý phím đó.
    private func key(_ k: Key, bytes: String, keepsLine: Bool, ms: Double) {
        tick(ms)
        session.webTerminalStrict = watching
        style = nil
        if watching {
            caretNow = cache.caret
            let before = cache.caret > 0 && cache.caret == watch.expectedCaret ? cache.before : nil
            watch.keyBegan(caret: cache.caret, before: before, now: now)
            if watch.plausible, !session.webTerminal { session.recheckWebTerminal() }
            if watch.plausible || session.webTerminal || session.webTerminalIsUndecided { style = .inlineKeyed }
        }
        plain = ""
        ranged = []
        let handled = session.handle(k, self, options: options, forceMarked: false, legacy: bytes, web: true,
                                     webTerminalStyle: style)
        let printable = bytes.unicodeScalars.count == 1 && bytes.unicodeScalars.first!.value >= 0x20
            && bytes.unicodeScalars.first!.value != 0x7f
        ranged.forEach(app)                              // ImeCommitText có vùng: tới trang ngay, chữ mới, không xoá gì
        if !handled {
            app(bytes)
            if printable { cache.guess(bytes) }
        } else if plain.utf16.count > 1 {
            app(plain)
        } else {
            app(bytes)                                   // keydown của chính phím đó tới trang, trang tự mã hoá
        }
        if watching {
            let given = ranged.joined() + plain
            let inserted = !given.isEmpty ? given : handled ? nil : (printable ? bytes : nil)
            watch.keyEnded(inserted: inserted, keepsLine: keepsLine && !handled)
        }
    }

    func type(_ keys: String, ms: Double = 90) {
        for k in keys {
            switch k {
            case "⌫": key(.backspace, bytes: "\u{7f}", keepsLine: true, ms: ms)
            case "⏎": key(.char("\r"), bytes: "\r", keepsLine: true, ms: ms)
            default: key(.char(k), bytes: String(k), keepsLine: false, ms: ms)
            }
        }
        tick(200)
    }
}

/// Gõ vào trang kiểu fx.sh qua phiên gõ thật.
final class WebPageTerminalTests: XCTestCase {
    /// Lỗi người dùng báo: "cha2o" ra "cha2o" / "cha2ào". Từ đầu tiên của ô, lần sửa đầu ở phím thứ tư.
    func testFirstWordOfTheField() {
        let page = WtermPage(.vni)
        page.type("cha2o ")
        XCTAssertEqual(page.line, "chào ")
        XCTAssertTrue(page.shown.allSatisfy { !$0.contains("2") }, "phím số không bao giờ hiện trên dòng: \(page.shown)")
    }

    func testSentence() {
        let page = WtermPage(.vni)
        page.type("xin cha2o d9a38ng ca61p tuye65t d9o61i ")
        XCTAssertEqual(page.line, "xin chào đẳng cấp tuyệt đối ")
    }

    func testTelexSentence() {
        let page = WtermPage(.telex)
        page.type("xin chaof tieengs vieetj ")
        XCTAssertEqual(page.line, "xin chào tiếng việt ")
    }

    /// Dòng lệnh thứ hai trở đi: từ đầu dòng mà phím thứ hai đã là phím dấu ("d9") vẫn đúng ngay.
    func testSecondLineStartsWithToneKey() {
        let page = WtermPage(.vni)
        page.type("xin cha2o⏎d9a38ng ca61p⏎")
        XCTAssertEqual(page.lines, ["xin chào", "đẳng cấp"])
    }

    func testBackspaceThenRetype() {
        let page = WtermPage(.vni)
        page.type("xin chao⌫⌫a2o ban5 ")
        XCTAssertEqual(page.line, "xin chào bạn ")
    }

    func testPlainEnglishUntouched() {
        let page = WtermPage(.vni)
        page.type("ls -la /tmp 2>&1 | grep v1.2 ")
        XCTAssertEqual(page.line, "ls -la /tmp 2>&1 | grep v1.2 ")
    }

    /// Đối chứng: không theo dõi (1.15.4) thì ra đúng thứ người dùng thấy.
    func testControlWithoutWatch() {
        let page = WtermPage(.vni)
        page.watching = false
        page.type("cha2o ")
        XCTAssertNotEqual(page.line, "chào ")
        XCTAssertTrue(page.line.contains("2"), page.line)
    }

    /// Giới hạn đã biết: từ ĐẦU TIÊN gõ vào ô mà phím thứ hai đã là phím dấu — chưa đủ hai lần chèn để có bằng chứng, từ đó
    /// đi đường ô web như trước; các từ sau đúng.
    func testVeryFirstWordWithToneOnSecondKey() {
        let page = WtermPage(.vni)
        page.type("d9a38ng ca61p ")
        XCTAssertTrue(page.line.hasSuffix(" cấp "), page.line)
    }
}
