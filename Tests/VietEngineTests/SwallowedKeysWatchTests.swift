import XCTest
import Foundation
@testable import VietEngine

/// Bộ đệm của Chromium như bộ gõ đọc được (render_widget_host_view_cocoa.mm): chữ vào trong keyDown được chèn ngay vào bộ
/// đệm ở `anchor` (`_markedRange.location` — không phải chỗ con trỏ), con trỏ đặt ngay sau chữ vừa chèn; trang báo chữ về
/// thì cả bộ đệm bị thay. Ở trang kiểu fx.sh (`swallowing`), một chuỗi dài hơn một đơn vị tới trang như chữ của bộ gõ: trang
/// báo về trạng thái thoáng qua của ô nhập — đúng chuỗi đó, con trỏ ở cuối — rồi tự xoá trắng ô mà không báo; chỗ chèn dời
/// tới cuối chuỗi (Helium 0.23, IME Lab 48770565685: sau "9␡␡đ" bộ đệm là đúng 4 đơn vị đó, ký tự kế tiếp được chèn ở 4).
private struct ChromiumCache {
    var units: [UInt16] = []
    var caret = 0
    var anchor = 0

    mutating func guess(_ text: String, swallowing: Bool = true) {
        let u = Array(text.utf16)
        if swallowing, u.count > 1 {
            units = u
            caret = u.count
            anchor = u.count
            return
        }
        let at = min(anchor, units.count)
        units.insert(contentsOf: u, at: at)
        caret = at + u.count
    }

    mutating func report(_ text: String, caret: Int) {
        units = Array(text.utf16)
        self.caret = caret
    }

    /// Như InputMethodKit: vùng hỏi vượt quá chữ đang có thì không trả lời (IME Lab 48763424356).
    func read(_ location: Int, _ length: Int) -> String? {
        guard location >= 0, length > 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<(location + length)], as: UTF16.self)
    }
    var shown: String {
        String(decoding: units.prefix(caret), as: UTF16.self) + "|" + String(decoding: units.dropFirst(caret), as: UTF16.self)
    }
}

/// Bộ theo dõi ô nuốt phím, chạy trên mô hình bộ đệm của Chromium: ô nuốt phím (trang không báo gì) và ô thường (trang báo
/// lại chữ thật sau mỗi phím).
final class SwallowedKeysWatchTests: XCTestCase {
    /// Chữ trình duyệt đoán ở cuối ô không phải chữ của bộ gõ, dù một chuỗi cũ có đúng chữ ấy ("áo", rồi "chào", →: từ kế tiếp nằm nguyên con số — IME Lab 53109990411).
    func testOnlyWholeEditsAreOurs() {
        var given = GivenChunks()
        for c in ["\u{7F}ơ", "\u{7F}ớ", "\u{7F}\u{7F}áo", "2\u{7F}\u{7F}à"] { given.note(Array(c.utf16)) }
        func ours(_ t: String) -> Bool { given.isAll(Array(t.utf16)) }
        XCTAssertTrue(ours("\u{7F}ơ\u{7F}ớ \u{7F}\u{7F}áo"))
        XCTAssertTrue(ours("ớ \u{7F}ơ A \u{7F}ớ "), "chuỗi đầu bị cắt")
        XCTAssertTrue(ours("\u{7F}ơ 2\u{7F}"), "chuỗi cuối mới vào một phần (Gecko)")
        XCTAssertFalse(ours("\u{7F}ơ\u{7F}ớ \u{7F}ào"))
        XCTAssertTrue(ours("\u{7F}"), "con trỏ còn đứng giữa chuỗi (Gecko)")
        XCTAssertTrue(ours("\u{7F}\u{7F}"), "con trỏ còn đứng giữa chuỗi (Gecko)")
        XCTAssertFalse(ours("\u{7F}ơo"))
        XCTAssertFalse(ours("\u{7F}ơ\u{7F}ớ c"))
        XCTAssertFalse(ours("ơ ớ "), "không ký tự xoá nào")
        XCTAssertTrue(given.isAll(Array(" AB ".utf16), marked: false))
        XCTAssertTrue(given.isAll([], marked: false))
    }

    fileprivate var watch = SwallowedKeysWatch()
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

    /// Đầu một phím: bộ theo dõi xem bộ đệm như InputController đưa. Trả về: ở phím này có bằng chứng ô nuốt phím không.
    private func begin() -> Bool {
        watch.keyBegan(caret: cache.caret, now: now) { cache.read($0, $1) }
        return watch.swallowed
    }

    /// Phím đưa `text` vào ô (ký tự đi thẳng, hay chuỗi bộ gõ đưa). `settle`: có một rào đồng bộ xong sau phím, trước phím kế
    /// tiếp — ô thường thì lúc đó trang đã báo chữ thật.
    @discardableResult
    private func insert(_ text: String, settle: Bool = true, gap: Double = 0.08) -> Bool {
        let proof = begin()
        cache.guess(text, swallowing: field == nil)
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

    /// Phím không ra chữ; ở ô thường nó đổi chữ / con trỏ thật và trang báo lại. `keepsFocus`: ⏎ / ⌫ (mặc định); false:
    /// mũi tên, ⇥, ⎋.
    private func nonText(keepsFocus: Bool = true, effect: ((inout (text: String, caret: Int)) -> Void)? = nil) {
        _ = begin()
        if var f = field, let effect {
            effect(&f)
            field = f
            cache.report(f.text, caret: f.caret)
        }
        watch.keyEnded(inserted: nil, keepsFocus: keepsFocus)
        now += 0.08
    }

    /// Ô thường: bộ gõ thay `length` đơn vị ở `at` bằng `text`, rồi (nếu có) phím được trả cho trang: ⌫ hay ký tự `typed`.
    private func edit(at: Int, length: Int, _ text: String, backspace: Bool = false, typed: String = "") {
        _ = begin()
        var units = Array(field!.text.utf16)
        units.replaceSubrange(at..<(at + length), with: Array(text.utf16))
        if backspace { units.removeLast() }
        field = (String(decoding: units, as: UTF16.self) + typed, units.count + typed.utf16.count)
        watch.replaced(at: at, length: length, with: text)
        watch.keyEnded(inserted: typed.isEmpty ? nil : typed, keepsFocus: backspace, transparent: true, passed: backspace || !typed.isEmpty)
        cache.report(field!.text, caret: field!.caret)
        watch.settled(at: now + 0.008)
        now += 0.08
    }
    private func backspace() { nonText { $0.text.removeLast(); $0.caret -= 1 } }

    /// "Trời", ⏎ ở một terminal xterm.js, trang đưa con trỏ sang một ô THƯỜNG, và "na2" tới dồn một cục: con trỏ của ô mới lại đúng bằng mốc cũ (3), nên phần sau mốc rỗng — trông như ô vừa bị ⏎ xoá
    /// trắng. Không phải: trước mốc đã là chữ khác. (Người rà 01/01/2027: ký tự xoá vào ô ấy. 1.23.0 cũng vậy.)
    func testNewFieldAsLongAsTheOldMark() {
        for (typed, proven) in [("na2", false), ("nam", false)] {
            setUp()
            func key(_ text: String, typed: String, kept: String?) {
                _ = begin()
                cache.guess(text)
                watch.keyEnded(inserted: text, typed: typed)
                if let kept { cache.report(kept, caret: kept.utf16.count); cache.anchor = kept.utf16.count }
                watch.settled(at: now + 0.008)
                now += 0.09
            }
            key("T", typed: "T", kept: "T")
            key("r", typed: "r", kept: nil)
            key("o", typed: "o", kept: nil)
            key("\u{7F}ơ", typed: "7", kept: "T\u{7F}ơ")
            key("\u{7F}ờ", typed: "2", kept: "T\u{7F}ơ\u{7F}ờ")
            key("i", typed: "i", kept: nil)
            XCTAssertTrue(begin(), "chưa có bằng chứng ở dòng đầu")
            watch.keyEnded(inserted: nil, keepsFocus: true, enter: true, newLine: true)
            now += 0.01
            watch.owesLine = true
            for c in typed {
                _ = begin()
                cache.guess(String(c))
                watch.keyEnded(inserted: String(c), typed: String(c))
                now += 0.002
            }
            cache.report(typed, caret: 3)
            watch.settled(at: now + 0.008)
            XCTAssertEqual(watch.recheck(caret: cache.caret, now: now + 0.02) { cache.read($0, $1) }, proven, "\(typed)")
            XCTAssertFalse(watch.known, "\(typed): ô mới bị coi là terminal")
        }
    }

    /// VS Code vừa mở, trang còn nghẽn: "d", 9 (chuỗi sửa đầu tiên), "a" — lần báo tới lúc này là của ô nhập ẩn TRƯỚC chuỗi ấy (ba dấu cách của dòng lệnh trước, rồi ô
    /// rỗng sau ⏎). Từng bị coi là "ô giữ chữ": "đa5i" (IME Lab 52038314418). Ô thường thì có chữ thường trong lần báo ấy, và vẫn phải nhận ra ngay.
    func testReportOlderThanTheFirstChunk() {
        for left in ["   ", " A ", ""] {
            setUp()
            watch.pageLate = true
            cache.units = Array((left + "yc").utf16)
            cache.anchor = left.utf16.count
            cache.caret = left.utf16.count + 1
            insert("d")
            for caret in [left.utf16.count, 0] {
                _ = begin()
                watch.keyEnded(inserted: caret == 0 && !left.isEmpty ? "a" : "9\u{7f}\u{7f}đ", passed: false)
                cache.caret = caret
                now += 0.12
                _ = begin()
                XCTAssertFalse(watch.showsPlainText, "\(left.debugDescription), con trỏ \(caret)")
            }
            // Trang đã đọc xong chuỗi ấy (rào trả lời) mà vẫn chỉ báo như vậy: như trước.
            watch.keyEnded(inserted: "i")
            watch.settled(at: now + 0.008)
            now += 0.12
        }
        setUp()
        field = ("xin ", 4)
        cache.report("xin ", caret: 4)
        insert("d", settle: false)
        _ = begin()
        watch.keyEnded(inserted: "9\u{7f}\u{7f}đ", passed: false)
        cache.report("xin d", caret: 5)
        now += 0.12
        _ = begin()
        XCTAssertTrue(watch.showsPlainText, "ô thường đang nghẽn")
    }

    /// Gửi đi tin nhắn "d" (trang tự xoá trắng ô, Chromium không báo) rồi gõ "Á": ô chỉ có "A", đúng thứ xterm.js giữ lại khi nuốt mất "d". Không phải bằng
    /// chứng — ký tự xoá vào ô chat (tự tìm ra 2026-12-23, có từ 1.15.7).
    func testLettersBeforeARestAreNotSwallowed() {
        for rest in [0.3, 1.4, 8] {
            for old in ["d", "ok", "xin"] {
                setUp()
                field = ("", 0)
                for c in old { insert(String(c)) }
                now += rest
                field = ("", 0)
                for c in "A" { insert(String(c)) }
                XCTAssertFalse(begin(), "\(old), nghỉ \(rest)")
                XCTAssertFalse(watch.proven, "\(old), nghỉ \(rest)")
            }
        }
        // Gõ liền tay thì vẫn là bằng chứng: xterm.js giữ dấu cách, nuốt chữ thường.
        setUp()
        for c in "ls" { insert(String(c)) }
        XCTAssertTrue(begin())
    }

    /// Trình duyệt không báo lại một trạng thái y hệt lần báo trước: gửi "a" đi rồi gõ lại "a" thì chỗ chèn vẫn là của lần trước dù ô đã nhận chữ ấy.
    func testUnrepeatedReportIsNotALandingProof() {
        field = ("", 0)
        insert("a")
        cache.anchor = 1
        now += 1
        field = ("", 0)
        _ = begin()
        watch.fieldCleared()                                // (con trỏ trên màn hình đã về đầu ô)
        cache.guess("a", swallowing: false)                 // (trang nhận "a": trạng thái như cũ, không báo gì)
        watch.keyEnded(inserted: "a")
        watch.settled(at: now + 0.008)
        now += 0.1
        _ = begin()
        XCTAssertTrue(watch.landable(caretUnmoved: false))
        XCTAssertNil(watch.landed(caret: cache.caret, next: 1))
    }

    /// "o6d" ⌫ "a a1 ": ở phím ⌫ bộ gõ vừa đặt lại dấu vừa trả phím cho trang — trang có xoá. Không tính lần xoá ấy thì "o6a " trông như chữ
    /// xterm.js giữ lại, ô thường nhận ký tự xoá (người rà độc lập tìm ra, 2026-12-22).
    func testBackspaceTogetherWithAnEdit() {
        field = ("", 0)
        insert("o")
        edit(at: 0, length: 1, "ô")
        edit(at: 0, length: 1, "o6d")
        edit(at: 0, length: 3, "ôd", backspace: true)
        XCTAssertEqual(field!.text, "ô")
        insert("a")
        edit(at: 0, length: 2, "o6a", typed: " ")
        for c in ["a", "x", "y"] { XCTAssertFalse(insert(c), c) }
        XCTAssertFalse(watch.proven)
        XCTAssertFalse(watch.keepsSome)
    }

    /// Ô có sẵn chữ, và chữ ấy bị ⌫ rồi sửa: "an " + "A " ⌫⌫⌫ "6" → "ân ". Chữ có sẵn cũng là chữ của ô.
    func testTextAlreadyInTheFieldIsCounted() {
        field = ("an ", 3)
        cache.report("an ", caret: 3)
        insert("A")
        insert(" ")
        for _ in 0..<3 { backspace() }
        XCTAssertEqual(field!.text, "an")
        edit(at: 0, length: 2, "ân")
        insert(" ")
        for c in ["d", "x"] { XCTAssertFalse(insert(c), c) }
        XCTAssertFalse(watch.proven)

        // Một dấu cách có sẵn, gõ "o6 " rồi xoá đi: ô lại chỉ còn dấu cách — đúng chữ xterm.js sẽ giữ.
        setUp()
        field = (" ", 1)
        cache.report(" ", caret: 1)
        insert("o")
        edit(at: 1, length: 1, "ô")
        insert(" ")
        for _ in 0..<2 { backspace() }
        for c in ["d", "x"] { XCTAssertFalse(insert(c), c) }
        XCTAssertFalse(watch.proven)
    }

    /// ⏎ ở ô nhiều dòng chỉ thêm một dòng: ⌫ rồi sửa thì chạm tới chữ của dòng trước.
    func testTextBeforeAReturnIsCounted() {
        field = ("", 0)
        for c in ["a", "n"] { insert(c) }
        _ = begin()
        field = ("an\n", 3)
        cache.report("an\n", caret: 3)
        watch.keyEnded(inserted: nil, keepsFocus: true, enter: true)
        now += 0.08
        insert("A")
        insert(" ")
        for _ in 0..<3 { backspace() }
        edit(at: 0, length: 2, "ân")
        insert(" ")
        for c in ["d", "x"] { XCTAssertFalse(insert(c), c) }
        XCTAssertFalse(watch.proven)
    }

    /// Chính trang xoá trắng ô giữa lúc đang gõ: từ đó ô có đúng những gì trang vừa báo cộng những gì gõ tiếp.
    func testPageEmptiesAPlainField() {
        for before in ["1", "o", "xy"] {
            setUp()
            field = ("Ab", 2)
            cache.report("Ab", caret: 2)
            for c in before { insert(String(c)) }
            field = ("", 0)
            cache.report("", caret: 0)
            insert("d")
            edit(at: 0, length: 1, "đ")
            XCTAssertFalse(watch.proven, before)
            for c in ["i", " "] { XCTAssertFalse(insert(c), before + c) }
            XCTAssertFalse(watch.proven, before)
        }
    }

    /// Ô nuốt phím: hai ký tự đi thẳng liền nhau, có rào sau ký tự thứ hai — bộ đệm cho thấy chúng NGƯỢC thứ tự quanh con
    /// trỏ. Một ký tự thì chưa: ô thường đang rỗng cũng báo y như vậy.
    func testSwallowFieldProvenByThirdKey() {
        XCTAssertFalse(insert("c"))
        XCTAssertFalse(begin(), "mới một lần chèn nằm trong bộ đệm")
        XCTAssertTrue(watch.plausible, "bộ đệm \"c|\": đáng hỏi")
        cache.guess("h")
        watch.keyEnded(inserted: "h")
        watch.settled(at: now + 0.008)
        now += 0.08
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

    /// Ô giới hạn độ dài: gõ `text`, trang nhận tới `limit` đơn vị rồi bỏ phần còn lại — phím bị bỏ thì trang không báo gì, bộ đệm giữ
    /// nguyên chữ đoán, y như terminal vẽ trong trang.
    private func typeInto(limit: Int, _ text: String) -> Bool {
        var proof = false
        for ch in text {
            proof = begin() || proof
            cache.guess(String(ch), swallowing: false)
            if field!.text.utf16.count < limit {
                field!.text.append(ch)
                field!.caret += 1
                cache.report(field!.text, caret: field!.caret)
                cache.anchor = field!.caret                     // trang báo thì chỗ chèn chữ đoán dời theo con trỏ
            }
            watch.keyEnded(inserted: String(ch))
            watch.settled(at: now + 0.008)
            now += 0.08
        }
        return begin() || proof
    }

    /// Ô có `maxlength` đã đầy: hai phím bị bỏ cũng thành cặp ngược sau rào. Trước 1.15.7: bằng chứng giả, ký tự xoá nằm lại trong ô
    /// thành chữ rác ("a1␡␡"). Ô ấy đã nhận chữ đúng thứ tự trước khi đầy: không bao giờ có bằng chứng.
    func testFullFieldIsNeverProven() {
        field = ("", 0)
        XCTAssertFalse(typeInto(limit: 4, "ban tieng viet"))
        XCTAssertTrue(watch.keepsText)
        XCTAssertFalse(watch.plausible)
        XCTAssertEqual(cache.shown.contains("|"), true)
    }

    /// Biết ô giữ chữ rồi thì các phím sau không đọc gì nữa — tới khi focus có thể đã đổi, ⏎, hay ngừng gõ lâu.
    func testKeepsTextRestsUntilFocusMayMove() {
        func known() {
            setUp()
            field = ("", 0)
            for ch in "xin " { insert(String(ch)) }
            XCTAssertTrue(watch.keepsText)
            XCTAssertTrue(watch.skips(now: now))
            watch.keyEnded(inserted: "c")
        }
        known()
        now += 0.5
        XCTAssertTrue(watch.skips(now: now), "gõ tiếp")
        known()
        watch.focusMayHaveMoved()
        XCTAssertFalse(watch.skips(now: now), "click / phím tắt")
        known()
        watch.keyEnded(inserted: nil, keepsFocus: true, enter: true)
        XCTAssertFalse(watch.skips(now: now), "⏎ có thể đưa focus sang terminal")
        known()
        now += 5
        XCTAssertFalse(watch.skips(now: now), "nghỉ tay lâu")
    }

    /// Đang có bằng chứng mà trang báo chữ thường về (click sang một ô thường cùng trang): biết ngay ở phím đó, kể cả khi ô mới rỗng.
    func testPlainReportEndsTheTerminal() {
        for text in ["", "mot hai "] {
            setUp()
            for ch in "xin c" { insert(String(ch)) }
            XCTAssertTrue(begin())
            cache.report(text, caret: text.utf16.count)
            XCTAssertFalse(begin(), text)
            XCTAssertTrue(watch.showsPlainText, text)
            XCTAssertFalse(watch.proven, text)
        }
    }

    /// Tiếng vọng của chuỗi kiểu terminal tới MUỘN — sau khi phím kế tiếp đã tới: vẫn là tiếng vọng, bằng chứng còn nguyên.
    func testLateEchoKeepsTheChain() {
        for ch in "ca" { insert(String(ch)) }
        XCTAssertTrue(begin())
        let chunk = "2\u{7f}\u{7f}à"
        // Chuỗi vừa đưa: trình duyệt chèn chữ đoán, trang chưa báo.
        cache.units.insert(contentsOf: Array(chunk.utf16), at: cache.anchor)
        cache.caret = cache.anchor + chunk.utf16.count
        watch.keyEnded(inserted: chunk)
        now += 0.004
        _ = begin()
        cache.guess("o", swallowing: false)
        watch.keyEnded(inserted: "o")
        XCTAssertTrue(watch.silent(caret: cache.caret) { cache.read($0, $1) })
        cache.report(chunk, caret: chunk.utf16.count)           // giờ mới báo: chữ "o" đoán mất theo
        cache.anchor = chunk.utf16.count
        XCTAssertTrue(watch.silent(caret: cache.caret) { cache.read($0, $1) }, "tiếng vọng không phải chữ của trang")
        now += 0.004
        _ = begin()
        XCTAssertTrue(watch.proven)
        XCTAssertFalse(watch.showsPlainText)
        cache.report("chào", caret: 4)
        XCTAssertFalse(watch.silent(caret: cache.caret) { cache.read($0, $1) })
    }

    /// Phím bộ gõ giữ lại (chưa gửi gì vào ô) không đưa focus đi đâu: cặp quanh nó vẫn là cặp.
    func testHeldKeyDoesNotBreakThePair() {
        insert("d")
        _ = begin()
        watch.keyEnded(inserted: nil, transparent: true)
        now += 0.08
        insert("a")
        XCTAssertTrue(begin(), cache.shown)
    }

    /// Ô thường đã có chữ, gõ vào GIỮA: chữ sau con trỏ là chữ có sẵn. Dù nó trùng đúng ký tự vừa gõ trước đó ("to" gõ ngay
    /// trước "tôi") thì ký tự trước vẫn đứng sát trước ký tự sau — không phải cặp ngược.
    func testTypingBeforeTextThatStartsWithTheSameLetter() {
        field = ("tôi", 0)
        cache.report("tôi", caret: 0)
        XCTAssertFalse(insert("t"))
        XCTAssertFalse(insert("o"))
        XCTAssertEqual(cache.shown, "to|tôi")
        XCTAssertFalse(begin(), "\"t\" đứng sát trước \"o\": ô giữ chữ")
        XCTAssertFalse(watch.plausible)
    }

    /// Ô thường mà trang chưa kịp báo: bộ đệm chỉ là chữ đoán, trông y hệt ô nuốt phím — không có rào thì không kết luận.
    func testNoProofWithoutBarrier() {
        field = ("", 0)
        XCTAssertFalse(insert("c", settle: false))
        XCTAssertFalse(insert("h", settle: false))
        XCTAssertFalse(insert("a", settle: false))
        XCTAssertEqual(cache.shown, "a|hc")
        XCTAssertFalse(begin(), "chưa rào nào xong")
        XCTAssertTrue(watch.plausible, "nhưng đáng hỏi: phiên gõ sẽ đặt rào")
    }

    /// Rào xong sát lúc phím kế tiếp được bấm (dưới 2 ms): các báo cáo của trang có thể chưa tới bộ đệm — chưa kết luận.
    func testBarrierMustFinishBeforeTheKeyIsPressed() {
        insert("c", settle: false)
        _ = begin()
        cache.guess("h")
        watch.keyEnded(inserted: "h")
        watch.settled(at: now + 0.008)
        now += 0.009
        XCTAssertFalse(begin(), "rào xong 1 ms trước phím")
        cache.guess("a")
        watch.keyEnded(inserted: "a")
        watch.settled(at: now + 0.008)
        now += 0.08
        XCTAssertTrue(begin(), "rào xong 72 ms trước phím")
    }

    /// Gõ "o", ←, "d" vào một ô thường cho đúng "d|o": hai lần chèn không liền nhau (có phím mũi tên xen giữa), không phải
    /// cặp ngược.
    func testArrowKeyBetweenInsertsIsNotAPair() {
        field = ("", 0)
        insert("x")
        insert("o")
        nonText(keepsFocus: false) { $0.caret = 0 }
        XCTAssertFalse(insert("d"))
        XCTAssertEqual(cache.shown, "d|xo")
        XCTAssertFalse(begin())
        XCTAssertFalse(insert("a"))
        XCTAssertFalse(begin(), "\"da|xo\": ô giữ chữ")
    }

    /// Ô nuốt phím đã có bằng chứng: ⏎ (gửi dòng lệnh) không làm bộ đệm đổi — ký tự đầu của dòng mới có bằng chứng ngay ở
    /// phím kế tiếp, không cần gõ lại hai ký tự.
    func testChainSurvivesEnter() {
        insert("l")
        insert("s")
        XCTAssertTrue(begin())
        watch.keyEnded(inserted: nil, keepsFocus: true)       // ⏎
        now += 0.08
        XCTAssertFalse(insert("d"), "phím ngay trước là ⏎: chưa có rào nào sau một lần chèn")
        XCTAssertTrue(begin(), "bộ đệm đúng bằng lúc trước cộng \"d\": trang chưa báo gì")
    }

    /// ⇥ / ⎋ / mũi tên có thể đưa focus sang ô khác: chuỗi bị bỏ, phải có cặp ngược mới.
    func testOtherNonTextKeysVoidTheChain() {
        insert("l")
        insert("s")
        XCTAssertTrue(begin())
        watch.keyEnded(inserted: nil, keepsFocus: false)      // ⇥
        now += 0.08
        XCTAssertFalse(insert("d"))
        XCTAssertFalse(begin(), "một lần chèn sau ⇥")
        XCTAssertTrue(watch.plausible, "nhưng đáng hỏi: lần chèn rơi trước chỗ con trỏ cũ")
        cache.guess("a")
        watch.keyEnded(inserted: "a")
        watch.settled(at: now + 0.008)
        now += 0.08
        XCTAssertTrue(begin(), "cặp ngược mới \"a|d\"")
    }

    /// Chưa từng có cặp ngược thì ⏎ + một ký tự không là gì cả.
    func testNoChainNoProofAfterEnter() {
        insert("l")
        nonText()
        insert("d")
        XCTAssertFalse(begin())
    }

    /// Ô chat thường: ⏎ gửi tin, trang xoá trắng ô và báo — ký tự đầu của tin kế tiếp nằm một mình trong bộ đệm.
    func testChatBoxClearedOnEnter() {
        field = ("", 0)
        insert("h")
        insert("i")
        nonText { $0 = ("", 0) }
        XCTAssertFalse(insert("d"))
        XCTAssertFalse(begin())
        XCTAssertFalse(insert("9"))
    }

    /// Focus sang một ô thường đang rỗng mà bộ gõ không biết (trang không báo gì: ô trước và ô này cùng rỗng). Ký tự đầu gõ
    /// vào đó được trang báo lại — bộ đệm bị thay, chuỗi đứt.
    func testFocusMovedToEmptyPlainField() {
        insert("x")
        insert("y")
        XCTAssertTrue(begin())
        watch.keyEnded(inserted: nil, keepsFocus: true)       // (⏎ đóng hộp nhập, focus đổi)
        now += 0.08
        field = ("", 0)                     // từ đây phím vào một ô thường
        XCTAssertFalse(insert("a"))
        XCTAssertEqual(cache.shown, "a|")
        XCTAssertFalse(begin(), "trang đã báo \"a|\"")
        XCTAssertFalse(insert("b"))
        XCTAssertFalse(begin())
    }

    /// Chuỗi bộ gõ đưa cho terminal dời chỗ chèn của Chromium (sau chuỗi 4 đơn vị, ký tự kế tiếp được chèn ở 4, con trỏ bộ
    /// đệm 5): bằng chứng không phụ thuộc chỗ chèn.
    func testAnchorMovesAfterEngineChunk() {
        insert("c")
        insert("h")
        insert("a")
        XCTAssertTrue(insert("2\u{7f}\u{7f}à"))
        XCTAssertTrue(insert("o"), "bộ đệm \"2␡␡à|\": trang báo lại đúng chuỗi vừa đưa")
        XCTAssertEqual(cache.shown, "2\u{7f}\u{7f}ào|")
        XCTAssertEqual(cache.caret, 5)
        XCTAssertTrue(insert(" "))
        XCTAssertEqual(cache.caret, 5)
        XCTAssertTrue(insert("d"))
        XCTAssertTrue(begin(), "phím dấu thứ hai của từ kế tiếp")
    }

    /// wterm gõ nhanh: chuỗi sau dài đúng bằng chuỗi trước, mà lúc phím kế tiếp tới trang chưa kịp báo nó về ("ệ" rồi "đ" — Helium thật, 01/01/2027; cả khi hai chuỗi giống hệt nhau). Lần báo sau đó cho thấy
    /// ô đã tự xoá trắng: không phải xterm.js, và bằng chứng còn nguyên. (Một bản nháp 1.24 coi nó là xterm.js: từ đó mọi từ nằm nguyên con số.)
    func testWtermTakesAnEditAsLongAsTheLastOne() {
        for (first, second) in [("\u{7f}ệ", "\u{7f}đ"), ("\u{7f}â", "\u{7f}â")] {
            setUp()
            for c in ["c", "h", "e", first, "t", " ", "d"] { insert(c) }
            XCTAssertTrue(begin())
            watch.keyEnded(inserted: second)                   // … mà trang đang bận: bộ đệm chỉ có chữ trình duyệt đoán
            let all = Array(second.utf16)
            cache.units.insert(contentsOf: all, at: 2)
            cache.caret = 2 + all.count
            now += 0.022
            _ = begin()
            cache.units.insert(contentsOf: Array("o".utf16), at: 2)
            watch.keyEnded(inserted: "o")
            cache.report(second, caret: all.count)             // giờ nó mới báo về đúng chuỗi ấy, rồi lặng lẽ xoá trắng ô
            cache.anchor = all.count
            now += 0.044
            _ = begin()
            XCTAssertFalse(watch.keepsSome, "\(first.debugDescription) rồi \(second.debugDescription): không phải xterm.js")
            XCTAssertTrue(watch.clearsItself)
            cache.guess("n")
            watch.keyEnded(inserted: "n")
            watch.settled(at: now + 0.008)
            now += 0.08
            XCTAssertTrue(begin(), "\(first.debugDescription) rồi \(second.debugDescription): bằng chứng phải còn")
        }
    }

    /// Trang đứng hình lúc gõ từ đầu tiên, phím dấu đã đi nguyên văn, rồi tay nghỉ: chỉ sửa muộn khi trong ô là đúng những gì đã gõ — hay trang chỉ viết hoa chữ đầu từ, thì giữ chữ hoa ấy. Ô viết hoa cả chuỗi (mã giảm
    /// giá), ô tự chèn thêm gì đó thì để yên.
    func testLateRepairOnlyTouchesWhatWasTyped() {
        // (Ô không có chữ gì trước đó thì có thể là một ô thường: phiên gõ tự lo.)
        for (page, want) in [("Chào. gia2 ", "già "), ("Chào. Gia2 ", "Già "), ("Chào. GIA2 ", nil), ("Chào. gia-2 ", nil), ("Chào. gia2", nil), ("gia2 ", nil), ("Gia2 ", nil)] as [(String, String?)] {
            setUp()
            // (Chữ "a" bộ gõ giữ lại, rồi đưa cùng phím dấu.)
            for (typed, given) in [("g", "g"), ("i", "i"), ("a", nil), ("2", "a2"), (" ", " ")] as [(String, String?)] {
                _ = begin()
                watch.keyEnded(inserted: given, parts: given.map { [$0] }, transparent: given == nil, passed: given == typed, typed: typed)
                now += 0.08
            }
            cache.report(page, caret: page.utf16.count)
            watch.settled(at: now + 0.008, sure: true)
            now += 0.3
            watch.glance(caret: cache.caret, now: now) { cache.read($0, $1) }
            var options = EngineOptions()
            options.method = .vni
            let plan = watch.docs.flatMap { watch.docsPlan($0, caret: cache.caret, seen: cache.read(0, cache.caret), idle: true, options: options) }
            XCTAssertEqual(plan?.edit == nil ? nil : plan?.text, want, "trong ô là \(page.debugDescription)")
        }
    }

    /// Dòng lệnh kết thúc bằng một chuỗi bộ gõ đưa (từ có dấu ở cuối: "nhé"), độ dài chuỗi khác chỗ chèn đang dùng: ký tự
    /// đầu của dòng kế tiếp rơi vào giữa bộ đệm — vẫn là "bộ đệm trước cộng lần chèn".
    func testLineEndingWithChunkOfAnotherLength() {
        insert("x")
        insert("i")
        insert("n")
        XCTAssertTrue(insert("2\u{7f}\u{7f}à"))
        insert(" ")
        insert("n")
        insert("h")
        insert("e")
        XCTAssertTrue(insert("1\u{7f}\u{7f}\u{7f}\u{7f}nhé"))
        _ = begin()
        watch.keyEnded(inserted: nil, keepsFocus: true)       // ⏎
        now += 0.08
        XCTAssertFalse(insert("d"))
        XCTAssertEqual(cache.caret, 9)
        XCTAssertTrue(begin())
    }

    /// Trang báo lại một chuỗi dài KHÔNG phải chuỗi cho terminal (không có ký tự xoá), hay báo lại lúc chưa có bằng chứng:
    /// chuỗi bằng chứng không được nối tiếp.
    func testOnlyAnEchoedTerminalChunkKeepsTheChain() {
        insert("c")
        insert("h")
        XCTAssertTrue(insert("a"))
        XCTAssertTrue(insert("ào"), "chuỗi hai chữ không có ký tự xoá, đưa lúc đang có bằng chứng")
        XCTAssertFalse(begin(), "bộ đệm chỉ còn \"ào\": không coi là nối tiếp")
        setUp()
        insert("c")
        XCTAssertFalse(insert("2\u{7f}\u{7f}à"), "chưa từng có bằng chứng")
        XCTAssertFalse(begin())
    }

    /// Click / phím tắt bộ gõ không thấy: những gì đã ghi là của ô trước — cần một cặp ngược mới.
    func testUnseenClickVoidsEverything() {
        insert("c")
        insert("h")
        XCTAssertTrue(begin())
        cache.guess("a")
        watch.keyEnded(inserted: "a", unseen: true)
        watch.settled(at: now + 0.008)
        now += 0.08
        XCTAssertFalse(begin(), "\"a\" là lần chèn đầu sau click")
        cache.guess("b")
        watch.keyEnded(inserted: "b")
        watch.settled(at: now + 0.008)
        now += 0.08
        XCTAssertTrue(begin(), "cặp ngược mới: \"b|a…\"")
    }

    /// ⌫ ở ô thường: con trỏ lùi, chữ sau con trỏ không đổi.
    func testBackspaceInPlainFieldIsNotProof() {
        field = ("", 0)
        insert("o")
        insert("o")
        nonText { f in
            f.text.removeLast()
            f.caret -= 1
        }
        XCTAssertFalse(insert("d"))
        XCTAssertFalse(begin(), "ô thường báo \"od|\"")
    }

    /// Gõ "a", ⌫, "d" ngay trước chữ "a" có sẵn của một ô thường: bộ đệm "d|an" — hai lần chèn không liền nhau.
    func testRetypeBeforeSameLetterInPlainField() {
        field = ("an", 0)
        cache.report("an", caret: 0)
        insert("a")
        nonText { f in
            f.text.removeFirst()
            f.caret = 0
        }
        XCTAssertFalse(insert("d"))
        XCTAssertEqual(cache.shown, "d|an")
        XCTAssertFalse(begin())
    }

    /// Ô thường chỉ có dấu cách và chữ hoa (đúng thứ xterm.js giữ lại): không phải bằng chứng. Xoá chữ thường rồi gõ dấu cách cũng vậy.
    func testSpacesAndCapitalsAreNotProof() {
        for keys in ["A B C", "  ", "AB CD ", " A ", "a⌫ ", "ab⌫⌫ B", "V⌫ "] {
            setUp()
            field = ("", 0)
            for k in keys {
                if k == "⌫" {
                    nonText { f in
                        guard f.caret > 0 else { return }
                        f.text.removeLast()
                        f.caret -= 1
                    }
                } else {
                    insert(String(k))
                }
                XCTAssertFalse(watch.proven, "\(keys.debugDescription) ở \(k)")
                XCTAssertFalse(watch.keepsSome, "\(keys.debugDescription) ở \(k)")
            }
            XCTAssertFalse(begin(), keys)
            XCTAssertFalse(watch.proven, keys)
        }
    }

    /// Google Docs: ô nhận chữ ẩn luôn rỗng và trang báo vậy sau từng ký tự (IME Lab 51003052659). Terminal vẽ trong trang không báo gì.
    func testEditorThatDrawsItsOwnText() {
        for c in "xin" {
            _ = begin()
            XCTAssertEqual(watch.drawsItself, c == "n", "ở \(c)")
            cache.guess(String(c), swallowing: false)
            watch.keyEnded(inserted: String(c))
            now += 0.03
            watch.settled(at: now)
            cache.report("", caret: 0)
            cache.anchor = 0
            now += 0.08
        }
        XCTAssertFalse(begin(), "không phải terminal")
        XCTAssertTrue(watch.drawsItself)
        watch.focusMayHaveMoved()
        XCTAssertFalse(watch.drawsItself)
        // Terminal nuốt phím, và ô thường: không bao giờ.
        for plain in [false, true] {
            setUp()
            if plain { field = ("", 0) }
            for c in "xin chao" {
                insert(String(c))
                XCTAssertFalse(watch.drawsItself)
            }
        }
    }

    // MARK: - Google Docs ở Chromium (`placeholder`)

    /// Phím gõ thẳng ở Docs: trình duyệt đoán chữ, trang không báo gì — trừ khi lần báo cuối không phải "_" (chữ bộ gõ vừa thay): khi ấy nó báo "_" cùng phím này.
    private func docsType(_ text: String) {
        _ = begin()
        let last = String(decoding: cache.units, as: UTF16.self)
        cache.guess(text, swallowing: false)
        watch.keyEnded(inserted: text)
        if !last.contains("_") { cache.report("_", caret: 1); cache.anchor = 1 }
        watch.settled(at: now + 0.008)
        now += 0.08
    }
    /// Bộ gõ thay ký tự trước con trỏ của tài liệu bằng `text`: trang báo đúng chữ ấy một nhịp.
    private func docsReplace(_ text: String) {
        watch.gaveInWindow(text)
        watch.keyEnded(inserted: nil, transparent: true)
        cache.report(text, caret: text.utf16.count)
        cache.anchor = text.utf16.count
        watch.settled(at: now + 0.008)
        now += 0.08
    }

    /// Ô của Docs chỉ có "_". Trình duyệt chèn chữ đoán ở TRƯỚC nó (Helium, IME Lab 51937157916): trang trả lời xong mà chữ vẫn đứng đó là đủ biết, từ phím thứ hai. Đoán ở SAU
    /// nó thì giống hệt một ô thường: phải hỏi chỗ chèn. Có bằng chứng rồi thì giữ được qua mọi lần trang báo lại.
    func testDocsIsProvenAtTheSecondKey() {
        for (first, anchor) in [("d", 0), ("D", 0), ("u", 0), ("d", 1), ("D", 1)] {
            setUp()
            cache.report("_", caret: 1)
            cache.anchor = anchor
            docsType(first)
            XCTAssertTrue(watch.placeholder)
            XCTAssertEqual(begin(), anchor == 0, "\(first) \(anchor)")
            XCTAssertTrue(watch.plausible)
            if anchor == 1 {
                XCTAssertNil(watch.verdict(typedBefore: true, caretUnmoved: false), "con trỏ trên màn hình có dời thì cũng chưa phải ô thường")
                XCTAssertTrue(watch.landable(caretUnmoved: false), first)
                XCTAssertEqual(watch.landed(caret: cache.caret, next: cache.anchor), true, first)
            }
            XCTAssertTrue(watch.swallowed)
            for (i, text) in ["đ", "\u{E000}", "đẳng ", "ấp"].enumerated() {
                docsReplace(text)
                XCTAssertTrue(begin(), "\(first) \(i)")
                XCTAssertTrue(watch.placeholder && !watch.showsPlainText && !watch.keepsText && !watch.pageReported, "\(first) \(i)")
                docsType("n")
                XCTAssertTrue(begin(), "\(first) \(i): trang báo lại \"_\"")
                XCTAssertTrue(watch.placeholder && !watch.showsPlainText && !watch.keepsText, "\(first) \(i)")
                XCTAssertEqual(watch.verdict(typedBefore: true, caretUnmoved: false), true)
            }
        }
    }

    /// Dấu "_" của người dùng trong một ô thường (có sẵn, hay vừa gõ): không bao giờ thành Docs.
    func testAnUnderscoreInAnOrdinaryFieldIsNotDocs() {
        for typed in [false, true] {
            setUp()
            field = typed ? ("", 0) : ("_", 1)
            if typed { cache.anchor = 0; insert("_") } else { cache.report("_", caret: 1) }
            for c in "d9i hoc" {
                cache.anchor = field!.caret
                insert(String(c))
                XCTAssertFalse(begin(), "\(typed) \(c)")
                if c == "d" { _ = watch.landed(caret: cache.caret, next: cache.caret) }        // (chữ kế tiếp sẽ rơi đúng chỗ con trỏ: ô đã nhận chữ ấy)
                XCTAssertFalse(watch.placeholder, "\(typed) \(c)")
                XCTAssertFalse(watch.proven)
            }
        }
        // Trang chậm: dấu "_" được báo về sau khi chữ kế tiếp đã gõ. Chưa có rào thì chưa kết luận gì, có rào thì ô đã có đủ chữ.
        setUp()
        field = ("", 0)
        insert("_", settle: false)
        insert("d", settle: false)
        cache.report("_", caret: 1)
        XCTAssertFalse(begin())
        watch.keyEnded(inserted: nil, keepsFocus: true)
        cache.report("_d", caret: 2)
        watch.settled(at: now + 0.008); now += 0.08
        XCTAssertFalse(begin())
        XCTAssertFalse(watch.placeholder)
    }

    /// Docs đã phơi cả đoạn văn ra: từ đó là một ô thường, kể cả lúc nó chưa kịp báo. Cách ấy không còn tác dụng thì lại gõ như cũ, và không thử lại nữa.
    func testDocsOpened() {
        func opened() {
            setUp()
            cache.report("_", caret: 1)
            for c in "la" { docsType(String(c)) }
            XCTAssertTrue(begin())
            watch.windowOpened()
            watch.keyEnded(inserted: " \u{E000}")
        }
        opened()
        cache.report("_ \u{E000}", caret: 3); cache.anchor = 3
        now += 0.08
        XCTAssertFalse(begin()); XCTAssertFalse(watch.placeholder); XCTAssertTrue(watch.wasWindow); XCTAssertFalse(watch.plausible)
        cache.report("la c", caret: 4); watch.keyEnded(inserted: "c"); watch.settled(at: now + 0.008); now += 0.08
        XCTAssertFalse(begin()); XCTAssertFalse(watch.placeholder); XCTAssertFalse(watch.plausible); XCTAssertTrue(watch.openable)
        opened()
        cache.guess(" \u{E000}", swallowing: false)
        now += 0.08
        watch.settled(at: now + 0.008); now += 0.08
        XCTAssertFalse(begin(), "chưa có phím nào sau đó"); XCTAssertFalse(watch.placeholder); XCTAssertTrue(watch.openable)
        cache.guess("c", swallowing: false); watch.keyEnded(inserted: "c"); watch.settled(at: now + 0.008); now += 0.08
        _ = begin()
        XCTAssertTrue(watch.placeholder); XCTAssertFalse(watch.openable)
        opened()
        cache.report("_ \u{E000}", caret: 3); cache.anchor = 3
        now += 0.08; _ = begin()
        cache.report("_", caret: 1); watch.keyEnded(inserted: "c"); watch.settled(at: now + 0.008); now += 0.08
        _ = begin()
        XCTAssertTrue(watch.placeholder); XCTAssertFalse(watch.openable)
    }

    /// Con trỏ ở xa đầu văn bản: InputController không đọc bộ đệm — không bao giờ là ô nuốt phím.
    func testFarCaretIsNeverAsked() {
        let long = String(repeating: "x", count: SwallowedKeysWatch.window + 6)
        field = (long, long.utf16.count)
        cache.report(long, caret: long.utf16.count)
        insert("a")
        insert("b")
        XCTAssertFalse(begin())
        XCTAssertFalse(watch.plausible)
    }
}

/// Trang kiểu fx.sh (wterm) trong một trình duyệt Chromium, như bộ gõ thấy: bộ đệm chỉ có chữ Chromium tự đoán; phím thường
/// đi thẳng thì trang gửi ký tự của phím cho ứng dụng trong terminal; chuỗi bộ gõ chèn dài hơn một ký tự tới trang dưới
/// dạng chữ (mã phím 229), một ký tự thì trang chỉ thấy keydown của chính phím đó; lần thay có vùng: chữ mới tới trang nếu vùng bắt đầu ở
/// 0 / 1 (xem `Session.webLine`), không xoá gì, rồi keydown của phím. Phần nối với phiên gõ làm đúng như `InputController`.
final class WtermPage: TextClient {
    let session = Session()
    var options = EngineOptions()
    /// Bật theo dõi (Helium); tắt: đường ô web như 1.15.4.
    var watching = true
    fileprivate var watch = SwallowedKeysWatch()
    private var cache = ChromiumCache()
    private(set) var line = ""
    private(set) var lines: [String] = []
    private(set) var shown: [String] = []
    /// Số phím đi đường terminal.
    private(set) var terminalKeys = 0
    var now = 20.0
    private var timers: [(at: Double, work: () -> Void)] = []
    private var plain = ""
    private var parts: [String] = []
    private var ranged: [(text: String, location: Int)] = []

    init(_ method: InputMethod) {
        options.method = method
    }

    // MARK: xterm.js
    /// Terminal là xterm.js (mã nguồn 5.5 và bản chính): dấu cách và chữ hoa đi qua keypress mà không bị chặn, nên ở lại trong ô nhập ẩn, chuỗi
    /// bộ gõ đưa cũng vậy, tới ⏎; chữ bộ gõ đưa NGOÀI phím chỉ được nhận khi không còn phím nào đang giữ. Trình duyệt không có chỗ con trỏ.
    var xterm = false
    /// Mỗi phím được giữ bao lâu (giây).
    var hold = 0.08
    private var releasedAt = -1.0
    private var kept = ""
    private(set) var lost = 0
    private func stay(_ t: String, printed: Bool) {
        kept += t
        if printed { app(t) } else { lost += 1 }
        cache.report(kept, caret: kept.utf16.count)
        cache.anchor = kept.utf16.count
    }
    private static func atKeypress(_ t: String) -> Bool { t.count == 1 && (t == " " || t.allSatisfy { $0.isASCII && $0.isUppercase }) }
    /// Như `ClientAdapter.swallowNeedsKey`.
    private var needsKey: Bool { watching && (watch.keepsSome || (watch.hasOwnMarks && !watch.clearsItself) || (xterm && field == nil)) }
    var looksLikeXterm: Bool { watch.keepsSome }
    /// Chỗ của ô nhập ẩn trên màn hình (nil: không hỏi tới). Ở fx.sh nó đứng yên lúc gõ, chỉ nhảy khi trang đưa focus lại hay sang dòng mới.
    var place: (x: Double, y: Double)?
    var webCaretPlace: (x: Double, y: Double)? { ask(nil) { place } }
    /// Trang đang đứng hình (`ClientAdapter.webAnswersLate`).
    var late = false
    var webAnswersLate: Bool { late }
    var webTakesTextBeforeReturn: Bool { !needsKey }

    /// Phím tới giữa một câu hỏi (`NestedKey`).
    let nest = NestedKey()
    private func ask<T>(_ none: T, _ answer: () -> T) -> T { nest.ask(none, inKey: inKey, answer) }
    func typeNesting(_ keys: String, ms: Double) {
        nest.type(keys, wait: { tick(ms); if ms >= 34 { readChunk() } }) { k in
            switch k {
            case "⌫": keyNow(.backspace, bytes: "\u{7f}", keepsFocus: true)
            case "⏎": keyNow(.char("\r"), bytes: "\r", keepsFocus: true)
            default: keyNow(.char(k), bytes: String(k))
            }
        }
        tick(200)
        readChunk()
        tick(3000)
    }

    func selectedRange() -> (location: Int, length: Int)? { ask(nil) { (cache.caret, 0) } }
    func text(location: Int, length: Int) -> String? { ask(nil) { cached(location, length) } }
    private func cached(_ location: Int, _ length: Int) -> String? {
        let lo = max(0, location), hi = min(cache.units.count, location + length)
        guard lo < hi else { return length == 0 ? "" : nil }
        return String(decoding: cache.units[lo..<hi], as: UTF16.self)
    }
    // MARK: ô thường cùng trang

    /// Ô THƯỜNG người dùng vừa chuyển sang (cùng trang: bộ gõ không được gắn lại): giữ chữ, trang báo lại sau mỗi lần đổi. nil: đang ở
    /// terminal.
    private(set) var field: String?
    /// Google Docs vừa tải ở Chromium: trang lấy ký tự ở keypress và không báo gì — bộ gõ thấy một ô trống nuốt phím, y như terminal —, tới khi nhận một chuỗi của bộ gõ dài hơn một
    /// ký tự thì phơi cả đoạn văn ra (đo ở Helium, IME Lab 52452922261). `field`: chữ của đoạn văn, con trỏ ở cuối.
    private(set) var docsClosed = false
    private var docs = false
    /// Số chữ của tài liệu đứng sau con trỏ (← →).
    private var behind = 0
    /// Số chữ đang bôi đen ngay sau con trỏ (⇧←): gõ gì vào thì trang thay chúng bằng nó.
    private var chosen = 0
    /// Trang còn đang tải, đứng hình: mọi thứ gửi tới nằm xếp hàng, câu hỏi của bộ gõ không được trả lời. (Chỉ cho Docs.)
    var frozen = false {
        didSet {
            guard !frozen else { return }
            let work = backlog
            backlog = []
            work.forEach { $0() }
        }
    }
    private var backlog: [() -> Void] = []
    /// Trang chậm: mỗi phím nó bận ngần này giây, mọi thứ gửi tới sau thì xếp hàng. (Chỉ cho Docs.)
    var cost = 0.0
    /// Câu trả lời sau một lần đợi lâu chưa nói lên gì.
    var unsureAfterStall = false
    private var queue: [() -> Void] = []
    private var busyUntil = 0.0
    private func deliver(cost: Double = 0, _ work: @escaping () -> Void) {
        if frozen { return backlog.append(work) }
        guard cost > 0 || !queue.isEmpty else { return work() }
        queue.append(work)
        busyUntil = max(busyUntil, now) + cost
        timers.append((busyUntil, { [weak self] in if let self, !self.queue.isEmpty { self.queue.removeFirst()() } }))
    }
    /// Câu hỏi đồng bộ đứng chờ tới khi trang làm xong mọi thứ đã gửi.
    private func drain() {
        guard !queue.isEmpty else { return }
        now = max(now, busyUntil)
        while !queue.isEmpty { queue.removeFirst()() }
    }
    /// Chuỗi của một lần nhập kèm vùng tới trang của Docs. Lúc còn giấu chữ, trong ô chỉ có dấu "_": thay (0, 1) là thay ký tự ngay trước con trỏ của tài liệu; vùng khác thì trang bỏ lần
    /// nhập, rồi cho ô mất focus và lấy lại ngay.
    private func replaceInDocs(location: Int, length: Int, with t: String, between: Bool) {
        let text = t.filter { $0 != "\u{E000}" }
        if docsClosed {
            if location == 0, length == 1, field!.count > behind || chosen > 0 {
                let at = field!.index(field!.endIndex, offsetBy: -behind)
                if chosen > 0 {
                    field!.replaceSubrange(at..<field!.index(at, offsetBy: chosen), with: text)
                    (behind, chosen) = (behind - chosen, 0)
                } else {
                    field!.replaceSubrange(field!.index(before: at)..<at, with: text)
                }
                seen.append(field!)
            } else if location == 0, length == 1 { field!.insert(contentsOf: text, at: field!.index(field!.endIndex, offsetBy: -behind)); seen.append(field!) }
            // (Trong lúc xử lý một phím thì trang đặt lại dấu "_" mà trình duyệt không được báo: bộ đệm vẫn là chữ đoán — hàng docs-first-telex, IME Lab 52466546002.)
            if between || location > 0 || length != 1 {
                cache.report("_", caret: 1)
                cache.anchor = 1
            }
            return
        }
        var old = Array(field!.utf16)
        guard location <= old.count else { return }
        old.replaceSubrange(location..<min(old.count, location + length), with: Array(text.utf16))
        field = String(decoding: old, as: UTF16.self)
        report()
    }
    /// Đang giao cho trang những gì của một phím.
    private var inEvent = false
    /// Như `ClientAdapter.replaceInWindow`: mỗi lần một ký tự trước con trỏ của tài liệu.
    func replaceInWindow(deleting count: Int, with text: String) -> Bool {
        guard docs, field != nil else { return false }
        if count == 0, text.utf16.count == 1 { insertText(text); return true }
        if watching { watch.gaveInWindow(text, deleting: count) }
        if inKey { ranged.append(("", .max)) }
        let between = !inKey
        for part in Array(repeating: "\u{E000}", count: max(0, count - 1)) + [text.isEmpty ? "\u{E000}" : text] {
            deliver { self.replaceInDocs(location: 0, length: count == 0 ? 0 : 1, with: part, between: between) }
        }
        return true
    }
    var webIsWindow: Bool { watching && watch.placeholder }
    var webLedgerMark: (epoch: Int, at: Int)? { watching ? watch.ledgerMark : nil }
    func webLedger(since mark: (epoch: Int, at: Int)) -> String? { watching ? watch.ledger(since: mark) : nil }
    /// Trình duyệt thật (`InputController.probeWindow`): hỏi xem ô là terminal hay Docs. (Ô nhập của terminal, ô thường: Blink bỏ lần nhập ngoài vùng.)
    var browser = true
    private(set) var probes = 0
    var probeAnswers = 0.0
    private func probeWindow() {
        // (Như `InputController`: chỉ đợi câu trả lời ở chỗ từng là một tab Docs vừa mở.)
        watch.probed(until: knownDocsPlace ? now + 0.1 : -.infinity)
        probes += 1
        // (Trang nhả focus rồi lấy lại, trình duyệt được báo sau chừng này giây: đo ở Helium, 17–57 ms.)
        if docs { deliver { self.schedule(after: self.probeAnswers) { [weak self] in if let self, self.docsClosed { self.cache.report("_", caret: 1); self.cache.anchor = 1 } } } }
        let serial = recheckSerial
        schedule(after: 0.001) { [weak self] in
            guard let self, self.recheckSerial == serial else { return }
            _ = self.settle(looking: false)
            if self.knownDocsPlace { self.watch.probed(until: self.now + 0.045) }
            self.schedule(after: 0.004) { [weak self] in
                guard let self, self.recheckSerial == serial else { return }
                self.lookAtField()
            }
        }
    }
    /// Hỏi ngay sau chữ đầu tiên (`InputController.askEarly`). Docs trả lời làm hai nhịp: "_\0", rồi mới tới "_" (đo ở Helium: 10–21 ms).
    private(set) var asks = 0
    /// Con trỏ đứng đúng chỗ của một tab Docs vừa mở đã gặp (`DocsPlaces` của GTVInput): chỉ ở đó mới hỏi sớm.
    var knownDocsPlace = false
    private func askEarly() {
        let serial = recheckSerial
        schedule(after: 0.001) { [weak self] in
            guard let self, self.recheckSerial == serial, !self.session.webRepairPending, self.watch.mayAsk else { return }
            self.watch.asked(at: self.now)
            self.asks += 1
            guard self.docs else { return }
            self.deliver {
                self.schedule(after: 0.004) { [weak self] in if let self, self.docsClosed { self.cache.report("_\0", caret: 2); self.cache.anchor = 2 } }
                self.schedule(after: 0.018) { [weak self] in if let self, self.docsClosed { self.cache.report("_", caret: 1); self.cache.anchor = 1 } }
            }
        }
    }
    func webLookAgain() { if docs { lookAtField() } }
    private func lookAtField() {
        let proof = watch.recheck(caret: cache.caret, now: now, read: { self.cache.read($0, $1) })
        if settleDocs() { return }
        if let wait = watch.awaits(at: now) {
            let serial = recheckSerial
            return schedule(after: min(wait + 0.001, 0.004)) { [weak self] in if let self, self.recheckSerial == serial { self.lookAtField() } }
        }
        if proof, browser, watch.mayProbe {
            if let wait = watch.answerDue(at: now) {
                let serial = recheckSerial
                return schedule(after: wait) { [weak self] in
                    guard let self, self.recheckSerial == serial, self.session.webRepairPending || self.watch.mayTurn else { return }
                    self.lookAtField()
                }
            }
            if !watch.unanswered || cost > 0 { return probeWindow() }
            watch.probed()
        }
        if watch.window, !session.webRepairPending { session.webBecomesWindow(self) }
        if proof, !watch.placeholder, !needsKey, let have = watch.line, let meant = watch.story.outcome(options: options), meant.text != have {
            if session.webRepairLine(have, to: meant.text, word: meant.word, self) != nil { repairs += 1 }
            return watch.lineSettled()
        }
        guard session.webRepairPending else { return }
        if watch.pageReported || watch.keepsText { session.cancelWebRepair() }
        // (Như InputController: cục phím dồn vừa hết ở một terminal đang gõ dở thì bằng chứng từ trước cục vẫn dùng được; xterm.js thì phải đợi mọi phím đã nhả.)
        let again = session.webTerminal && watch.known && !watch.showsPlainText
        if again, needsKey, now < releasedAt {
            let serial = recheckSerial
            return schedule(after: releasedAt - now + 0.006) { [weak self] in
                guard let self, self.recheckSerial == serial, self.session.webRepairPending else { return }
                self.lookAtField()
            }
        }
        guard proof && !needsKey || again, session.repairWebWord(self) != nil else { return }
        repairs += 1
        lookForKept()
    }
    /// `after`: chữ có sẵn sau con trỏ.
    func openDocs(_ text: String = "", after: String = "") {
        (field, docsClosed, docs, behind, chosen) = (text + after, true, true, after.count, 0)
        cache.report("", caret: 0)
        cache.anchor = 0
    }
    /// Chữ người dùng thấy trong tài liệu sau mỗi lần đổi.
    private(set) var seen: [String] = []
    /// Ô thường: ký tự gõ bằng phím có được nhận không (ô số lọc ở keypress — chữ bộ gõ đưa thì ô ấy vẫn nhận), và giới hạn độ dài.
    var accepts: (Character) -> Bool = { _ in true }
    var maxLength = Int.max
    /// `reported` false: trang tự đưa focus bằng script — Chromium không báo gì cho tới phím kế tiếp.
    /// `known` false: trang báo ngay, mà cú click thì tới phím kế tiếp bộ gõ vẫn chưa biết (macOS 27 công bố mỗi nửa giây một lần).
    func switchToField(_ text: String, reported: Bool = true, known: Bool = true) {
        field = text
        if reported {
            clicked = known
            report()
        }
    }
    /// Có một click mà phím kế tiếp là phím đầu tiên biết tới (sổ phím, chuột đã dời).
    private var clicked = false
    private func report() {
        seen.append(field!)
        guard !silentReports, !docsClosed else { return }
        cache.report(field!, caret: field!.utf16.count - behind)
        cache.anchor = field!.utf16.count - behind
    }
    /// Trang vừa đứng hình: nó vẫn nhận mọi thứ đúng thứ tự, mà báo cáo của nó chưa tới trình duyệt.
    var silentReports = false
    /// … hay nó đã trả lời câu hỏi của bộ gõ, mà các báo cáo thì còn trên đường.
    var answersFirst = false
    /// Ô thường đang có gì lúc ⏎ tới nó.
    private(set) var fieldAtReturn: String?
    /// Đưa `t` vào cuối ô thường (con trỏ luôn ở cuối); `byKey`: qua keypress.
    private func put(_ typed: String, byKey: Bool) {
        guard docs else { return receive(typed, byKey: byKey, inEvent: inEvent) }
        let event = inEvent
        deliver { self.receive(typed, byKey: byKey, inEvent: event) }
    }
    /// Google Docs viết hoa chữ đầu câu khi từ ấy vừa hết ("Tự động viết hoa", mặc định bật): con trỏ không dời, và con số trình duyệt biết không đổi.
    var capitalizes = false
    private func capitalize() {
        guard capitalizes, docs, let text = field else { return }
        var all = Array(text)
        let end = all.count - behind
        guard end > 1, " .,".contains(all[end - 1]) else { return }
        var i = end - 1
        while i > 0, !" .,\n".contains(all[i - 1]) { i -= 1 }
        guard i < end - 1, all[i].isLowercase, i == 0 || (i > 1 && all[i - 1] == " " && all[i - 2] == ".") else { return }
        all[i] = Character(all[i].uppercased())
        field = String(all)
    }
    private func receive(_ typed: String, byKey: Bool, inEvent: Bool) {
        if chosen > 0 {
            let at = field!.index(field!.endIndex, offsetBy: -behind)
            field!.removeSubrange(at..<field!.index(at, offsetBy: chosen))
            (behind, chosen) = (behind - chosen, 0)
        }
        // Trang lọc vùng dùng riêng, giữ DEL. Chuỗi dài đi cùng một phím thì phơi cả đoạn văn ra; giữa hai phím thì chỉ đặt lại dấu "_", và lần này trình duyệt được báo.
        let t = docs ? typed.filter { $0 != "\u{E000}" } : typed
        if docsClosed, byKey || typed.utf16.count > 1 {
            if inEvent, typed.utf16.count > 1 {
                // Trình duyệt được báo chính chuỗi ấy trước (dấu "_" rồi tới nó), rồi mới tới cả đoạn văn — mà lần sau chỉ khi con trỏ của đoạn văn là một con số KHÁC: từ mới có một
                // chữ ở đầu đoạn thì hai con số trùng nhau, và trình duyệt không được báo gì thêm (đo ở Helium trên macOS 27, 29/12/2026: hàng docs-capital).
                docsClosed = false
                cache.report("_" + typed, caret: 1 + typed.utf16.count)
                cache.anchor = 1 + typed.utf16.count
                field!.insert(contentsOf: t, at: field!.index(field!.endIndex, offsetBy: -behind))
                capitalize()
                if field!.utf16.count - behind == 1 + typed.utf16.count { seen.append(field!) } else { report() }
                return
            } else {
                let at = field!.index(field!.endIndex, offsetBy: -behind)
                field!.insert(contentsOf: t, at: at)
                capitalize()
                seen.append(field!)
                if !byKey {
                    cache.report("_", caret: 1)
                    cache.anchor = 1
                }
                return
            }
        }
        let room = max(0, maxLength - field!.utf16.count)
        let taken = String(decoding: Array((byKey ? t.filter(accepts) : t).utf16).prefix(room), as: UTF16.self)
        guard !taken.isEmpty else { return }        // không đổi gì thì trang không báo gì
        field!.insert(contentsOf: taken, at: field!.index(field!.endIndex, offsetBy: -behind))
        capitalize()
        report()
    }

    func insertText(_ t: String) {
        cache.guess(t, swallowing: field == nil || docsClosed)
        if inKey {
            plain += t
            parts.append(t)
        } else {                                        // ngoài lúc xử lý phím: tới trang ngay
            if watching { watch.insertedBetweenKeys(t) }
            if field != nil { put(t, byKey: false) } else if xterm { stay(t, printed: now >= releasedAt) } else { app(t) }
        }
    }
    func replaceText(location: Int, length: Int, with t: String) {
        if docs, field != nil {
            let between = !inKey
            if inKey { ranged.append((t, .max)) }
            if watching { watch.replaced(at: location, length: length, with: t) }
            deliver { self.replaceInDocs(location: location, length: length, with: t, between: between) }
            return
        }
        if var old = field.map({ Array($0.utf16) }) {
            guard location <= old.count else { return }     // vùng ngoài chữ của ô: Blink bỏ cả lần thay
            old.replaceSubrange(location..<min(old.count, location + length), with: Array(t.utf16))
            field = String(decoding: old, as: UTF16.self)
            if inKey { ranged.append((t, .max)) }
            if watching { watch.replaced(at: location, length: length, with: t) }
            report()
        } else if inKey {
            ranged.append((t, location))
            if watching { watch.replaced(at: location, length: length, with: t) }
        } else {
            if watching { watch.replaced(at: location, length: length, with: t) }
            if location <= 1 { print(ranged: t) }
        }
    }
    /// Lần thay có vùng hợp lệ (bắt đầu ở 0 / 1) tới ô nhập ẩn. wterm: in chữ rồi xoá trắng ô — trình duyệt được báo ô rỗng. xterm.js
    /// (`keepsRanges`): ô nhập giữ chữ ấy, không in gì.
    var keepsRanges = false
    private func print(ranged t: String) {
        if keepsRanges {
            cache.report(t, caret: t.utf16.count)
            cache.anchor = t.utf16.count
        } else {
            app(t)
            cache.report("", caret: 0)
            cache.anchor = 0
        }
    }
    private var inKey = false
    private var recheckSerial = 0
    /// Số lần phải dọn ký tự xoá khỏi một ô thường.
    private(set) var cleanups = 0
    /// Số lần bộ gõ sửa lại cả từ trên dòng lệnh.
    private(set) var repairs = 0
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { XCTFail("ô web không dùng marked text") }
    func setMarkedText(_ t: String) { XCTFail("không gạch chân ở ô web") }
    func currentTime() -> Double { now }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { timers.append((now + delay, work)) }
    func settle() -> Bool { settle(looking: true) }
    private func settle(looking: Bool) -> Bool {
        guard !silentReports || answersFirst, !frozen else { return false }          // (đang đứng hình thì nó cũng chưa trả lời)
        let asked = now
        drain()
        _ = ask(0) { 0 }
        // (Như `PageQueue`: câu hỏi phải đợi lâu thì có khi trang mới xử lý được nửa chừng — chưa tính là rào.)
        if unsureAfterStall, now - asked > 0.05 { return true }
        watch.settled(at: now)
        if browser, watching, knownDocsPlace, !session.webRepairPending, watch.mayAsk { askEarly() }
        if looking, watching, session.webRepairPending || (browser && watch.mayTurn) {
            // Như InputController (`swallowBarrierAnswered`): một nhịp sau rào, xem lại bộ đệm — có bằng chứng thì sửa từ ngay.
            let serial = recheckSerial
            schedule(after: 0.004) { [weak self] in
                guard let self, self.recheckSerial == serial, self.session.webRepairPending || self.watch.mayTurn else { return }
                self.lookAtField()
            }
        }
        return true
    }
    /// Như `ClientAdapter.swallowUnmoved`: ở trang kiểu wterm con trỏ trên màn hình không bao giờ dời.
    private var unmoved = false
    /// Mốc "chỗ con trỏ ở đầu phím trước" có dùng được không (xem `ClientAdapter.swallowCaretAtLastKey`).
    private var reference = false
    private var lastKeyAt: Double?
    /// Số lần sửa đầu của từ được trả lời "chưa nói được" (phím đi nguyên văn).
    private(set) var undecidedEdits = 0
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        guard watching else { return false }
        if atWordStart { return webCrowdedTerminal || watch.window ? true : watch.plausible || hidden ? nil : false }
        var answer = watch.verdict(typedBefore: typedBefore, caretUnmoved: unmoved || hidden)
        if lands, answer != true, typedBefore, plain.isEmpty, watch.landable(caretUnmoved: unmoved && !hidden) {
            if let landed = landsElsewhere() { answer = !landed && watch.mustClean ? nil : landed }
        }
        if answer == false, watch.placeUnknown { (answer, watch.awaitsPlace) = (nil, true) }
        if answer == nil { undecidedEdits += 1 }
        return answer
    }
    private func landsElsewhere() -> Bool? {
        let landed = watch.landed(caret: cache.caret, next: cache.anchor)
        cache.caret = cache.anchor
        return landed
    }
    /// Các phím đang tới dồn một cục (`ClientAdapter.keysCrowd`). xterm.js đọc chuỗi bộ gõ đưa bằng một hẹn giờ bị hoãn tới khung hình kế tiếp: chữ của phím sau được gửi trước nó.
    var lump = false
    private var unread = ""
    /// Số chuỗi sửa bộ gõ đưa giữa cục (trừ chuỗi đi cùng ⏎).
    private(set) var chunksInLump = 0
    /// Trang đọc kịp từng chuỗi giữa cục (`ClientAdapter.letChunkLand`): lần sửa nào cũng đi ngay trong phím của nó.
    var landsInLump = false
    /// Các lần sửa trong cục (đếm từ 1) tới nơi SAU nhịp đọc của xterm.js: chữ nằm lại trong ô mà dòng lệnh không nhận được.
    var missed: Set<Int> = []
    private(set) var editsInLump = 0
    var webEditMayVanish: Bool { watching && lump && inKey && xterm && field == nil }
    var webCrowded: Bool { watching && watch.crowded }
    var webCrowdedTerminal: Bool { webCrowded && (watch.known || enteredTerminal) }
    var webCrowdUnproven: Bool { webCrowded && !watch.known && !watch.proven }
    private var enteredTerminal = false
    private func readChunk() {
        guard !unread.isEmpty else { return }
        app(unread)
        unread = ""
    }
    /// Như `ClientAdapter.landingSwallowed`: hỏi được chỗ chữ kế tiếp sẽ được chèn.
    var lands = false
    var webSwallowsNow: Bool { lands && watching && watch.provenNow }
    var webHoldsText: Bool {
        !watching || watch.keepsText || !(watch.plausible || watch.keepsSome || watch.hasOwnMarks || watch.proven || watch.drawsItself || watch.misleads)
    }
    func webMayEatKeys(typedBefore: Bool) -> Bool { watching && !watch.keepsText && (watch.plausible || hidden || !typedBefore) }
    /// Trình duyệt không có chỗ con trỏ cho ô (`ClientAdapter.swallowCaretHidden`).
    private var hidden: Bool { (xterm && !visible && field == nil) || (hiddenField && field != nil) }
    var webUnproven: Bool { watching && !watch.keepsText }
    var webAmbiguous: Bool { webUnproven && hidden }
    /// Ô thường mà trình duyệt cũng không cho biết chỗ con trỏ.
    var hiddenField = false

    /// xterm.js ở trình duyệt: ô nhập ẩn có con trỏ trên màn hình, đi theo con trỏ của terminal (VS Code thì không cho biết: `hidden`).
    var visible = false
    func webPageSilent() -> Bool { watching && watch.silent(caret: cache.caret) { cache.read($0, $1) } }
    var webRangesPrinted: Bool { watching && watch.rangesPrint }
    var webKeepsNothing: Bool { watching && watch.keepsNothing }
    func webRangePrints(location: Int, length: Int) -> Bool { watching && watch.takesRange(at: location, length: length) && now >= releasedAt }
    /// Như `ClientAdapter.webSwallowProven`. (Biến môi trường GTV_NO_FIRSTKEY: lượt đối chứng.)
    var webSwallowProven: Bool { watching && !Self.noFirstKey && watch.proven }
    private static let noFirstKey = ProcessInfo.processInfo.environment["GTV_NO_FIRSTKEY"] != nil

    /// Số ký tự của dòng lệnh đứng sau con trỏ.
    private var right = 0
    private func app(_ s: String) {
        if s == "\u{1b}[D" || s == "\u{1b}[C" {
            right = s == "\u{1b}[D" ? min(right + 1, line.count) : max(right - 1, 0)
            return
        }
        for u in s.unicodeScalars {
            let at = line.index(line.endIndex, offsetBy: -right)
            switch u {
            case "\u{7f}": if at > line.startIndex { line.remove(at: line.index(before: at)) }
            case "\r":
                lines.append(line)
                line = ""
                right = 0
            default: line.insert(Character(u), at: at)
            }
        }
        shown.append(line)
    }

    private func tick(_ ms: Double) {
        let end = now + ms / 1000
        while let i = timers.indices.filter({ timers[$0].at <= end }).min(by: { timers[$0].at < timers[$1].at }) {
            let next = timers.remove(at: i)             // (hai hẹn giờ cùng lúc: cả hai đều chạy, đúng thứ tự đặt)
            now = max(now, next.at)
            nest.timer(next.work)
        }
        now = end
    }

    /// Một phím: `bytes` là thứ trang gửi cho ứng dụng khi tự xử lý phím đó.
    private func key(_ k: Key, bytes: String, keepsFocus: Bool = false, arrow: Bool = false, ms: Double) {
        tick(ms)
        if ms >= 34 { readChunk() }
        keyNow(k, bytes: bytes, keepsFocus: keepsFocus, arrow: arrow)
    }
    private func keyNow(_ k: Key, bytes: String, keepsFocus: Bool = false, arrow: Bool = false) {
        // (Như `InputController`: dòng mới của một terminal mà phím dồn cục ngay từ đầu thì đi nguyên văn cả.)
        if !lump { enteredTerminal = false }
        watch.crowded = (lump && !landsInLump || enteredTerminal && !watch.known) && !watch.clearsItself && !watch.keepsNothing
        if watch.crowded, enteredTerminal { watch.owesLine = true }
        session.webTerminalStrict = watching
        var style: TerminalStyle?
        plain = ""
        parts = []
        ranged = []
        inKey = true
        if watching {
            recheckSerial += 1
            if clicked, opened { watch.booksHold = true }
            opened = false
            if clicked { watch.focusMayHaveMoved() }
            if watch.skips(now: now), field == nil { XCTFail("terminal trong trang bị coi là ô giữ chữ") }
            let barrierAge = watch.barrierAge(at: now)
            watch.hidesCaret = hidden
            watch.keyBegan(caret: cache.caret, now: now) { cache.read($0, $1) }
            if enteredTerminal, watch.keepsText || watch.showsPlainText {
                (enteredTerminal, watch.crowded) = (false, lump && !watch.clearsItself && !watch.keepsNothing)
                if !settleDocs() { session.cancelWebRepair(keepsText: true) }
            } else { settleDocs() }
            let settledLongAgo = (barrierAge ?? -1) >= 0.03
            unmoved = watch.plausible && !watch.swallowed && settledLongAgo && reference && !visible
            reference = settledLongAgo || lastKeyAt.map { now - $0 >= 0.3 } ?? true
            lastKeyAt = now
            if let stained = watch.takeStained() {
                if !cleanKept(proven: true) {
                let clean = watch.cleaned(stained)
                cleanups += 1
                replaceText(location: 0, length: stained.utf16.count, with: clean)
                session.webFieldCleaned(clean, from: stained)
                }
            } else {
                cleanKept(proven: watch.mustClean)
            }
            if !awaitParagraph(), watch.window, !session.webRepairPending { session.webBecomesWindow(self) }
            let lastChance = keepsFocus                 // ⏎, ⌫
            // (Như `InputController`: phím ra chữ mà từ còn nguyên văn thì hỏi thẳng chỗ chèn.)
            let landed = lands && !keepsFocus && session.webRepairPending && !watch.swallowed && watch.landable(caretUnmoved: unmoved && !hidden)
                && session.webNeedsRepair(self) && landsElsewhere() == true
            if watch.swallowed || landed || (lastChance && watch.proven), !needsKey || !keepsFocus, session.webRepairPending, !session.webTerminal,
               session.repairWebWord(self) != nil { repairs += 1 }
            if watch.pageReported || watch.keepsText { session.cancelWebRepair() }
            if watch.plausible || hidden, !session.webTerminal { session.recheckWebTerminal() }
            let leaves = session.webTerminal && watch.showsPlainText
            if watch.plausible || hidden || (session.webTerminal && !leaves) || session.webTerminalIsUndecided { style = watch.placeholder ? .window : watch.wasWindow ? nil : .inlineKeyed }
        }
        session.keyPressedAt = now
        // (Google Docs vừa được bảo phơi chữ ra mà chưa phơi: như `InputController`.)
        var blind = false
        if let since = openedAt {
            blind = watch.docsOpen && !watch.docsAstray && now - since < 1.5 && (k == .backspace || (bytes.unicodeScalars.count == 1 && bytes.unicodeScalars.first!.value >= 0x20))
            if !blind { openedAt = nil }
        }
        var handled = blind ? false : session.handle(k, self, options: options, forceMarked: false, gap: clicked ? .bypassed : .none, legacy: bytes,
                                     web: true, webTerminalStyle: style)
        clicked = false
        // (Như `InputController`: từ đầu tiên vừa hết thì ký tự ngăn cách làm trang phơi cả đoạn văn ra, và phím kế tiếp bắt đầu như sau một cú click.)
        if docs, watching, !handled, style == .window, watch.known, watch.openable, session.webTerminalBetweenWords, bytes.unicodeScalars.count == 1, (0x20..<0x7F).contains(bytes.unicodeScalars.first!.value) {
            session.webWindowOpened()
            insertText(bytes + EditWindow.eraser)
            watch.windowOpened()
            (handled, clicked, opened, openedAt, following) = (true, true, true, now, false)
        }
        inKey = false
        inEvent = true
        defer { inEvent = false }
        if session.webTerminal { terminalKeys += 1 }
        let printable = bytes.unicodeScalars.count == 1 && bytes.unicodeScalars.first!.value >= 0x20
            && bytes.unicodeScalars.first!.value != 0x7f
        for r in ranged where r.location <= 1 { print(ranged: r.text) }     // ImeCommitText có vùng: tới trang ngay
        if docs, cost > 0 { deliver(cost: cost) {} }            // (keydown)
        if field != nil {
            if !handled, printable { cache.guess(bytes, swallowing: docsClosed) }
            let whole = plain + (!handled && printable ? bytes : "")
            if !whole.isEmpty { put(whole, byKey: whole.utf16.count == 1) }
            if !handled, bytes == "\u{7f}", docs {
                deliver {
                    guard self.field!.count > self.behind else { return }
                    self.field!.remove(at: self.field!.index(self.field!.endIndex, offsetBy: -self.behind - 1))
                    self.report()
                }
            } else if !handled, bytes == "\u{7f}", !field!.isEmpty {
                field!.removeLast()
                report()
            }
            if !handled, bytes == "\r" { fieldAtReturn = field }
            if !handled, docs, arrow {
                deliver {
                    (self.behind, self.chosen) = (bytes.hasSuffix("D") ? min(self.behind + 1, self.field!.count) : max(self.behind - 1, 0), 0)
                    self.report()
                }
            }
            if !handled, docs, bytes == "⇧←" {
                deliver {
                    if self.behind < self.field!.count { (self.behind, self.chosen) = (self.behind + 1, self.chosen + 1) }
                    if !self.docsClosed { self.report() }
                }
            }
        } else if xterm {
            let whole = plain + (!handled && printable ? bytes : "")
            if !handled, printable { cache.guess(bytes) }
            if whole.utf16.count > 1 {
                if lump, landsInLump {
                    editsInLump += 1
                    stay(whole, printed: (printable || handled) && !missed.contains(editsInLump))
                } else if lump {
                    let earlier = unread
                    unread = ""
                    stay(whole, printed: false)
                    unread = earlier + whole
                    if bytes != "\r" { chunksInLump += 1 }
                } else {
                    stay(whole, printed: printable || handled)  // chuỗi đi trước một phím ⏎ / ⌫ thật thì mất
                }
            } else if printable {
                if Self.atKeypress(bytes) { stay(whole.isEmpty ? bytes : whole, printed: true) } else { app(bytes) }
            }
            if !printable, !handled {
                app(bytes)
                if bytes == "\r", !kept.isEmpty {
                    kept = ""
                    cache.report("", caret: 0)
                    cache.anchor = 0
                }
            }
            if whole.utf16.count <= 1 { readChunk() }           // (chữ của phím này đã đi trước chuỗi ấy)
            releasedAt = now + hold
        } else if !handled {
            if !plain.isEmpty { app(plain) }             // bộ gõ chèn chuỗi rồi phím vẫn đi thẳng: tới trang cùng một lần
            app(bytes)
            if printable { cache.guess(bytes) }
        } else if plain.utf16.count > 1 {
            app(plain)
        } else {
            app(bytes)                                   // keydown của chính phím đó tới trang, trang tự mã hoá
        }
        guard watching else { return }
        let typed = printable ? bytes : nil
        let text = plain + (handled ? "" : typed ?? "")
        let inserted = text.isEmpty ? nil : text
        let leaving = bytes == "\r" && (session.webTerminal || watch.proven)
        watch.keyEnded(inserted: inserted, parts: parts + (handled ? [] : [typed ?? ""]), keepsFocus: keepsFocus, transparent: !ranged.isEmpty || (handled && typed != nil) || arrow,
                       enter: bytes == "\r", passed: !handled, arrow: arrow, leftwards: arrow && bytes.hasSuffix("D"), typed: typed,
                       newLine: leaving)
        if bytes == "\r" { enteredTerminal = leaving } else if !printable, bytes != "\u{7f}" { enteredTerminal = false }
        if watch.mayKeep || watch.mayHide || watch.mustClean { lookForKept() }
        if docs || watch.owesLine, watch.docsOpen { lookForDocs() }
        if inserted != nil || !ranged.isEmpty, session.webRepairPending {
            // Như InputController: rào sau ký tự vừa gõ, rồi xem lại bộ đệm — có bằng chứng thì sửa từ ngay.
            let serial = recheckSerial
            schedule(after: 0.006) { [weak self] in
                guard let self, self.recheckSerial == serial, self.session.webRepairPending else { return }
                _ = self.settle()
            }
        }
    }

    /// ⌘V: trang tự đưa chữ cho terminal; xterm.js còn xoá trắng ô nhập ẩn bằng script — trình duyệt không được báo.
    private func paste(_ text: String, ms: Double) {
        key(.other, bytes: "", ms: ms)
        if watching { watch.focusMayHaveMoved() }
        app(text)
        kept = ""
    }

    /// Như `InputController.settleDocs`, `lookForDocs`.
    private var following = false, opened = false, openedAt: Double?
    /// Số lần chữ trong một ô giữ chữ phải sửa theo sổ phím.
    private(set) var settled = 0
    @discardableResult
    private func settleDocs(idle: Bool = false) -> Bool {
        guard watching, docs || watch.owesLine, watch.docs != nil || (watch.window && !following) || (watch.docsOpen && (!inKey || watch.docsEvident)) else { return false }
        watch.glance(caret: cache.caret, now: now) { self.cache.read($0, $1) }
        guard let found = watch.docs, !(found == .hidden && following && session.webTerminal) else { return false }
        return settleDocs(found, idle: idle)
    }
    private func settleDocs(_ found: SwallowedKeysWatch.Docs, idle: Bool = false) -> Bool {
        guard let plan = watch.docsPlan(found, caret: cache.caret, seen: cache.read(0, cache.caret), idle: idle, options: options) else { return false }
        let after = [16, 8, 4, 2, 1].lazy.compactMap { self.cache.read(self.cache.caret, $0) }.first ?? ""
        if plan.shown, plan.edit == nil, following || session.webFollows(plan.text) || (!watch.isDocs && !session.webTerminal && !watch.owesLine) {
            if !following || watch.calm { watch.docsForgotten() }
            return false
        }
        if field == nil { XCTFail("terminal trong trang bị coi là ô giữ chữ: \(plan.text)") }
        let calm = watch.calm
        if let edit = plan.edit {
            settled += 1
            if plan.shown { replaceText(location: edit.at, length: edit.units, with: edit.new) } else { _ = replaceInWindow(deleting: edit.deleting, with: edit.new) }
        }
        watch.docsSettled(shown: plan.shown, now: now, done: plan.shown && plan.edit == nil && calm)
        (following, openedAt) = (true, nil)
        if plan.shown { session.webAdoptField(plan.text, word: plan.word, stained: plan.stained, inserts: plan.inserts, at: plan.base, after: after, now: currentTime()) } else { session.webAdoptWindow(plan.text, word: plan.word, self) }
        return true
    }
    private func lookForDocs(_ step: Int = 0) {
        let looks = watch.owesLine ? [0.07, 0.14, 0.25, 0.4, 0.7, 1.2] : [0.008, 0.02, 0.035, 0.06, 0.1, 0.18, 0.3, 0.5, 0.9, 1.5]
        guard step < looks.count, watch.docsOpen else { return }
        let serial = recheckSerial
        schedule(after: looks[step] - (step > 0 ? looks[step - 1] : 0)) { [weak self] in
            guard let self, self.recheckSerial == serial, self.watch.docsOpen else { return }
            let idle = looks[step] >= 0.18
            if self.watch.docsSilent || idle && !self.watch.owesLine && self.watch.docsOwes(self.options) { _ = self.settle(looking: false) }
            if self.watch.owesLine, !self.watch.keepsText { _ = self.settle(looking: false); self.now += 0.003; self.lookAtField() } else if !self.settleDocs(idle: idle), self.watch.docsNowhere { self.watch.docsForgotten() }
            self.lookForDocs(step + 1)
        }
    }
    /// Như `InputController.awaitParagraph`.
    @discardableResult
    private func awaitParagraph() -> Bool {
        guard docs, watching, watch.docsPending else { return false }
        if openedAt == nil {
            (openedAt, following) = (now, false)
            session.webPlaceLost()
        }
        return true
    }

    /// Như `InputController.cleanKept`, `lookForKept`.
    @discardableResult
    private func cleanKept(proven: Bool = false) -> Bool {
        if settleDocs() { return true }
        guard watching, !inEvent || !docsClosed, proven || watch.mayKeep || watch.mayHide, let kept = watch.kept(caret: cache.caret, now: now, proven: proven, read: { self.cache.read($0, $1) }) else { return false }
        if field == nil { XCTFail("terminal trong trang bị coi là ô giữ chữ: \(kept)") }
        cleanups += 1
        if docs, watch.place(kept.dirty, at: kept.at), settleDocs(kept.inWindow ? .hidden : .shown) { return true }
        let clean = session.webPaid(kept.clean, from: kept.dirty)
        let at = kept.at, old = Array(kept.dirty.utf16), new = Array(clean.utf16)
        let same = zip(old, new).prefix { $0 == $1 }.count
        if kept.inWindow {
            if old.count > same { _ = replaceInWindow(deleting: old.count - same, with: String(decoding: new[same...], as: UTF16.self)) }
            return true
        }
        replaceText(location: at + same, length: old.count - same, with: String(decoding: new[same...], as: UTF16.self))
        session.webFieldCleaned(clean, from: kept.dirty, at: at)
        return true
    }
    private func lookForKept(_ step: Int = 0) {
        let sure = watch.mayKeep || watch.mustClean
        let looks = sure ? [0.002, 0.004, 0.007, 0.011, 0.016, 0.024, 0.04, 0.07, 0.12, 0.25, 0.5, 1] : [0.012, 0.045, 0.14]
        guard step < looks.count, sure || watch.mayHide else { return }
        let serial = recheckSerial
        schedule(after: looks[step] - (step > 0 ? looks[step - 1] : 0)) { [weak self] in
            guard let self, self.recheckSerial == serial, !self.cleanKept(proven: self.watch.mustClean) else { return }
            if self.watch.holdsPlace(caret: self.cache.caret, read: { self.cache.read($0, $1) }) { _ = self.settle() }
            self.lookForKept(step + 1)
        }
    }

    func pause(_ ms: Double) { tick(ms) }

    /// Dán mà chữ NẰM LẠI trong ô nhập ẩn: xterm.js không chặn việc dán của trình duyệt, nên trình duyệt tự chèn chữ ấy vào ô. `byMouse`: dán bằng trình đơn, bộ gõ chỉ biết là có cú bấm chuột.
    func pasteStays(_ text: String, byMouse: Bool) {
        if byMouse {
            tick(500)
            clicked = true
        } else {
            shortcut()
            session.webPasted()
        }
        app(text)
        kept += text
        cache.report(kept, caret: kept.utf16.count)
        cache.anchor = kept.utf16.count
    }
    /// Một phím tắt ⌘.
    func shortcut() {
        key(.other, bytes: "", ms: 250)
        if watching { watch.focusMayHaveMoved() }
    }
    /// Bấm chuột từ ô thường sang terminal của cùng trang.
    func clickIntoTerminal() {
        tick(500)
        (field, clicked, kept) = (nil, true, "")
        cache.report("", caret: 0)
        cache.anchor = 0
    }

    /// Sang ứng dụng khác rồi về: bộ gõ được gắn lại, bộ đệm của trình duyệt vẫn y như lúc đi.
    func leaveAndReturn(_ ms: Double = 1500) {
        tick(300)
        session.commit(self)
        session.reset()
        session.fieldChanged()
        watch.reset()
        reference = false
        unmoved = false
        lastKeyAt = nil
        recheckSerial += 1
        tick(ms)
    }

    func type(_ keys: String, ms: Double = 90) { timed(keys.map { ($0, ms) }) }
    /// Every key with its own pause before it.
    func timed(_ keys: [(Character, Double)], rest: Bool = true) {
        for (k, ms) in keys {
            switch k {
            case "⌫": key(.backspace, bytes: "\u{7f}", keepsFocus: true, ms: ms)
            case "⏎": key(.char("\r"), bytes: "\r", keepsFocus: true, ms: ms)
            case "⇥": key(.char("\t"), bytes: "\t", ms: ms)
            case "←": key(.char(Session.leftArrow), bytes: "\u{1b}[D", arrow: true, ms: ms)
            case "→": key(.char(Session.rightArrow), bytes: "\u{1b}[C", arrow: true, ms: ms)
            case "⎘": paste("dán", ms: ms)
            case "⇤": key(.other, bytes: "⇧←", ms: ms)
            case "☞": clicked = true                    // tới giờ bộ gõ mới biết có cú click (nó đã xảy ra từ trước)
            default: key(.char(k), bytes: String(k), ms: ms)
            }
        }
        guard !lump, rest else { return }
        tick(200)
        readChunk()
    }
}

/// Gõ vào trang kiểu fx.sh qua phiên gõ thật.
final class WebPageTerminalTests: XCTestCase {
    /// Google Docs vừa tải ở Chromium: từ đầu tiên đúng, không ký tự lạ nào nằm lại, dù mọi thứ bộ gõ thấy đều giống một terminal. (Tới 1.21.0: "d9xđẳng", "xin cu5␡␡ụ".)
    func testDocsJustLoadedInChromium() {
        for start in ["", "Mở đầu. "] {
            for ms in [110.0, 60, 30] {
                for lands in [true, false] {
                    for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "a1 o6ng u7 ", "á ông ư "), (.vni, "ban oi←←←5", "bạn oi"), (.vni, "cha oi←←←2o→→→ d9i ", "chào oi đi "), (.telex, "w tuw ", "ư tư "), (.vni, "cu5", "cụ"), (.vni, "xin cu5", "xin cụ"), (.vni, "D9", "Đ"), (.vni, "D9u1ng ro6i2 ", "Đúng rồi "), (.vni, "A1 anh ", "Á anh "), (.vni, "xin cha2o ba5n ", "xin chào bạn "),
                                            (.vni, "to6i d9ang go4 tie61ng Vie65t ", "tôi đang gõ tiếng Việt "), (.vni, "tie61nj⌫g d9a38ng ", "tiếng đẳng "), (.vni, "xin cha2o⌫⌫a1 ", "xin chá "),
                                            (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "xin w tuw uwowcs ", "xin ư tư ước "), (.telex, "xin user class ok ", "xin user class ok ")] {
                        let t = WtermPage(m)
                        t.lands = lands
                        t.place = (100, 100)
                        t.visible = true
                        t.openDocs(start)
                        t.type(keys, ms: ms)
                        t.pause(1500)
                        XCTAssertEqual(t.field, start + want, "\(t.seen) \(keys) \(ms) ms, hỏi chỗ chèn \(lands)")
                    }
                }
            }
        }
    }

    /// Docs vừa tải, từ mới có đúng MỘT chữ ở đầu đoạn văn rồi tới phím dấu, và dừng tay ở đó: không phím nào tới để trang báo thêm, dấu vẫn phải ra ngay.
    func testDocsOneLetterThenNothing() {
        for (m, keys, want) in [(InputMethod.vni, "D9", "Đ"), (.vni, "d9", "đ"), (.vni, "a1", "á"), (.vni, "O7", "Ơ"), (.vni, "u7", "ư"), (.telex, "dd", "đ"), (.telex, "as", "á"), (.telex, "Oo", "Ô")] {
            for start in ["", "x", "Mở đầu. "] {
                for ms in [110.0, 60, 30] {
                    let t = WtermPage(m)
                    (t.lands, t.visible, t.place) = (true, true, (100, 100))
                    t.openDocs(start)
                    t.type(keys, ms: ms)            // (`type` chờ thêm 200 ms)
                    XCTAssertEqual(t.field, start + want, "\(keys) \(ms) ms sau \(start.debugDescription): \(t.seen)")
                    t.type("ng ", ms: ms)
                    t.pause(1500)
                    XCTAssertEqual(t.field, start + want + "ng ", "\(keys) \(ms) ms sau \(start.debugDescription), rồi \"ng \": \(t.seen)")
                }
            }
        }
    }

    /// Docs còn đang tải: trang khựng giữa từ đầu tiên, phím dấu tới lúc chữ trước nó còn xếp hàng. `after`: khựng sau phím thứ mấy.
    func testDocsStallsWhileLoading() {
        for (m, keys, want) in [(InputMethod.vni, "to6i d9ang ", "tôi đang "), (.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "a1 o6ng ", "á ông "), (.vni, "nghie6ng qua3 ", "nghiêng quả "), (.vni, "Vie65t Nam ", "Việt Nam "),
                                (.telex, "tooi ddang ", "tôi đang "), (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "w tuw ", "ư tư "), (.vni, "lo71n lo72i ", "lớn lời "), (.telex, "lowns ", "lớn ")] {
            for start in ["", "Mở đầu. "] {
                for after in 0...9 {
                    for (ms, stall, answers) in [(90.0, 260.0, 0.0), (60, 330, 0), (30, 260, 0), (110, 500, 0), (30, 100, 0), (90, 260, 0.02), (60, 330, 0.03), (30, 260, 0.045), (110, 330, 0.02), (17, 330, 0.02)] {
                        for second in [0, 2, 5] {
                            let t = WtermPage(m)
                            (t.lands, t.visible, t.place) = (true, true, (100, 100))
                            (t.probeAnswers, t.knownDocsPlace) = (answers, second == 5)
                            t.openDocs(start)
                            // `second`: khựng thêm một lần nữa, sau ngần ấy phím.
                            var keys = keys.map { ($0, ms) }
                            for n in [after, second] where n < keys.count && !(n == second && second == 0) {
                                t.timed(Array(keys.prefix(n)), rest: false)
                                keys.removeFirst(n)
                                let count = min(keys.count, max(1, Int(stall / ms)))
                                t.frozen = true
                                t.timed(Array(keys.prefix(count)), rest: false)
                                keys.removeFirst(count)
                                t.frozen = false
                            }
                            t.timed(keys)
                            t.pause(1500)
                            XCTAssertEqual(t.field, start + want, "khựng \(stall) ms sau phím \(after), rồi sau \(second) phím nữa, nhịp \(ms) ms, sau \(start.debugDescription): \(t.seen)")
                        }
                    }
                }
            }
        }
    }

    /// Tab Docs vừa mở, trang không bận gì: từ đầu tiên ra dấu ngay, không con số nào lóe lên trong tài liệu — phím dấu tới sau chữ đầu tiên chừng một nhịp vẽ là đủ ("đẳng" từng ra "d9ẳng").
    func testDocsFirstWordNeverShowsTheDigit() {
        for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "a1 o6ng ", "á ông "), (.vni, "D9a4 ", "Đã "), (.vni, "U7 ", "Ư "), (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "as oong ", "á ông "),
                                (.telex, "w tuw ", "ư tư "), (.vni, "xin cha2o ", "xin chào "), (.vni, "d9", "đ")] {
            for start in ["", "Mở đầu. "] { for lands in [true, false] { for ms in [30.0, 45, 60, 75, 90, 110, 200, 600] {
                let t = WtermPage(m)
                (t.lands, t.visible, t.place, t.knownDocsPlace) = (lands, true, (100, 100), true)
                t.openDocs(start)
                t.type(keys, ms: ms)
                t.pause(1500)
                XCTAssertEqual(t.field, start + want, "nhịp \(ms) ms, sau \(start.debugDescription), xem chỗ chèn \(lands): \(t.seen)")
                XCTAssertTrue(t.watch.sawPlace, "không nhận ra Docs")
                // (Chỗ chưa gặp: không hỏi gì sớm, chữ cuối cùng vẫn đúng.)
                let n = WtermPage(m)
                (n.lands, n.visible, n.place) = (lands, true, (100, 100))
                n.openDocs(start)
                n.type(keys, ms: ms)
                n.pause(1500)
                XCTAssertEqual(n.field, start + want, "chỗ chưa gặp, nhịp \(ms) ms, sau \(start.debugDescription), xem chỗ chèn \(lands): \(n.seen)")
                XCTAssertEqual(n.asks, 0)
                let odd = t.seen.filter { s in s.contains("\u{7F}") || (m == .vni && s.dropFirst(start.count).contains(where: \.isNumber)) }
                if ms >= 45 { XCTAssertEqual(odd, [], "\(keys) nhịp \(ms) ms, sau \(start.debugDescription), xem chỗ chèn \(lands): \(t.seen)") }
            } } }
        }
    }

    /// Trang khựng ngay ở chữ đầu tiên, chỗ chưa gặp lần nào, từ đầu chỉ có một chữ và dấu của nó: lần thay đi trước, phím sau mới có bằng chứng "ô nuốt phím" và chuỗi kiểu terminal theo sau.
    /// Không còn chữ gõ thẳng nào trong sổ để nói đó là Docs — dấu "_" thì nói được. ("áx␡␡␡␡á" nằm lại trong tài liệu, Chrome, IME Lab 52543419522.)
    func testDocsStallsAtTheFirstLetter() {
        for (m, keys, want) in [(InputMethod.vni, "a1 o6ng u7 ", "á ông ư "), (.vni, "o6 ", "ô "), (.vni, "a1 ", "á "), (.telex, "as oong w ", "á ông ư "), (.vni, "U7 a2 ", "Ư à "), (.vni, "y1 ", "ý ")] {
            // `next`: các phím bấm trong lúc trang đứng dồn lại, tới nối nhau cách chừng ấy mili giây.
            for start in ["", "Mở đầu. "] { for next in stride(from: 12.0, through: 130, by: 3) { for stall in [0.09, 0.26, 0.4] { for (known, unsure) in [(false, true), (false, false), (true, false), (true, true)] {
                let t = WtermPage(m)
                (t.lands, t.visible, t.place, t.knownDocsPlace, t.unsureAfterStall) = (true, true, (100, 100), known, unsure)
                t.openDocs(start)
                t.cost = stall
                t.timed([(keys.first!, 200)], rest: false)
                t.cost = 0
                t.timed(keys.dropFirst().enumerated().map { ($1, $0 < 2 ? next : 130) })
                t.pause(2500)
                XCTAssertEqual(t.field, start + want, "\(keys) trang đứng \(stall) giây ở chữ đầu, hai phím dồn cách \(next) ms, chỗ đã gặp \(known), sau \(start.debugDescription): \(t.seen.suffix(6))")
            } } } }
        }
    }

    /// Docs còn đang tải: phím nào trang cũng bận một lúc, nên nó luôn báo trễ hơn tay gõ vài phím. Không ký tự lạ nào được nằm lại.
    func testDocsSlowWhileLoading() {
        for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "a1 o6ng u7 ", "á ông ư "), (.vni, "to6i d9ang ", "tôi đang "), (.vni, "tie61ng Vie65t o73 ", "tiếng Việt ở "), (.vni, "cu5", "cụ"),
                                (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "w tuw ddawngr ", "ư tư đẳng "), (.telex, "tooi ddang ", "tôi đang ")] {
            for start in ["", "Mở đầu. "] {
                for ms in [110.0, 80, 60, 30] {
                    for cost in [0.02, 0.045, 0.06, 0.09] {
                        let t = WtermPage(m)
                        (t.lands, t.visible, t.place) = (true, true, (100, 100))
                        t.openDocs(start)
                        t.cost = cost
                        t.type(keys, ms: ms)
                        t.pause(2500)
                        XCTAssertEqual(t.field, start + want, "trang bận \(cost) giây mỗi phím, nhịp \(ms) ms, sau \(start.debugDescription): \(t.seen)")
                    }
                }
            }
        }
    }

    /// Docs còn đang tải, trang vừa chậm vừa khựng ở chỗ bất kỳ, tay gõ nhanh chậm đủ cỡ: những lần sửa đầu có thể đi nhầm cách hay mất, nhưng chữ cuối cùng luôn đúng, và không ký tự xoá nào nằm
    /// lại. (Bộ mô phỏng, 01/01/2027: bản 1.23.0 sai 70 trên 1.120 phiên như vậy — "aso đỏ", "ư tư ddawngr", "to6i ␡␡␡tôi".)
    func testDocsSlowAndStalled() {
        var seed: UInt64 = 20270101
        func pick<T>(_ all: [T]) -> T { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return all[Int((seed >> 33) % UInt64(all.count))] }
        let words: [(InputMethod, String, String)] = [(.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "to6i ddi ", "tôi ddi "), (.vni, "a1o d9o3 ", "áo đỏ "), (.vni, "D9a6y la2 ", "Đây là "), (.vni, "u7 tu7 d9a38ng ", "ư tư đẳng "),
            (.vni, "Mo65t ho6m ", "Một hôm "), (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "w tuw ddawngr ", "ư tư đẳng "), (.telex, "W tuw ddawngr ", "Ư tư đẳng "), (.telex, "aso ddor ", "áo đỏ "),
            (.telex, "toiw nghix wowcs ", "tơi nghĩ ước "), (.telex, "DDaay laf ", "Đây là "), (.telex, "uwowcs mow ", "ước mơ "), (.vni, "tie61ng⌫⌫m ", "tiếm ")]
        for round in 0..<2400 {
            let (m, keys, want) = pick(words), start = pick(["", "", "Mở đầu. "]), ms = pick([30.0, 45, 70, 110, 160]), cost = pick([0.0, 0.008, 0.025, 0.06]), stall = pick([0.0, 60, 250, 600, 1200]), after = pick([1, 2, 3, 4, 5, 6])
            let t = WtermPage(m)
            (t.lands, t.visible, t.place, t.browser) = (true, true, (100, 100), true)
            (t.probeAnswers, t.knownDocsPlace) = (pick([0.004, 0.014, 0.03]), pick([true, false]))
            t.openDocs(start)
            t.cost = stall > 0 ? 0 : cost               // (trang giả không vừa chậm vừa đứng hình được: thứ tự của nó sẽ lẫn)
            var left = keys.map { ($0, ms) }
            if stall > 0 {
                t.timed(Array(left.prefix(after)), rest: false)
                left.removeFirst(min(after, left.count))
                let count = min(left.count, max(1, Int(stall / ms)))
                t.frozen = true
                t.timed(Array(left.prefix(count)), rest: false)
                left.removeFirst(count)
                t.frozen = false
            }
            t.timed(left)
            t.pause(3000)
            XCTAssertEqual(t.field, start + want, "bài \(round): \(keys) nhịp \(ms), trang bận \(cost), khựng \(stall) sau phím \(after), sau \(start.debugDescription): \(t.seen.suffix(8))")
        }
    }

    /// Tài liệu đã có chữ, vừa tải xong, con trỏ đứng giữa: không lần sửa nào được đụng tới chữ có sẵn, trang chậm, khựng ở đâu cũng vậy. ("Nam |nay", "d9e5p": lần sửa tính từ đầu đoạn lúc trang chưa báo
    /// đoạn văn có gì từng ra "đẹp  d9enay" — người rà, 01/01/2027; 1.23.0 cũng vậy.) Và trang tự viết hoa chữ đầu câu thì chữ trong ô khác với các phím đã gõ: vẫn phải nhận ra.
    func testDocsNeverTouchesTheTextAlreadyThere() {
        var seed: UInt64 = 20270102
        func pick<T>(_ all: [T]) -> T { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return all[Int((seed >> 33) % UInt64(all.count))] }
        let words: [(InputMethod, String, String)] = [(.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "cu3a d9e5p ", "của đẹp "), (.vni, "a1o d9o3 ", "áo đỏ "), (.vni, "xin cha2o ", "xin chào "), (.telex, "ddawngr caaps ", "đẳng cấp "),
            (.telex, "w tuw ddawngr ", "ư tư đẳng "), (.telex, "aso ddor ", "áo đỏ "), (.telex, "toiw nghix wowcs ", "tơi nghĩ ước "), (.vni, "D9i ve62 ", "Đi về ")]
        for round in 0..<1600 {
            let (m, keys, want) = pick(words), (before, after) = pick([("", "có sẵn"), ("Nam ", "nay trời đẹp"), ("đẳng cấp ", " tuyệt đối"), ("Mở đầu. ", ""), ("x ", "y"), ("ab ", "ab"), ("", "")])
            let ms = pick([30.0, 45, 70, 110, 160]), cost = pick([0.0, 0.008, 0.025, 0.06]), stall = pick([0.0, 60, 250, 600, 1200]), at = pick([1, 2, 3, 4]), capitalizes = pick([true, false])
            let t = WtermPage(m)
            (t.lands, t.visible, t.place, t.browser, t.capitalizes) = (true, true, (100, 100), true, capitalizes)
            (t.probeAnswers, t.knownDocsPlace) = (pick([0.004, 0.014, 0.03]), pick([true, false]))
            t.openDocs(before, after: after)
            t.cost = stall > 0 ? 0 : cost
            var left = keys.map { ($0, ms) }
            if stall > 0 {
                t.timed(Array(left.prefix(at)), rest: false)
                left.removeFirst(min(at, left.count))
                let count = min(left.count, max(1, Int(stall / ms)))
                t.frozen = true
                t.timed(Array(left.prefix(count)), rest: false)
                left.removeFirst(count)
                t.frozen = false
            }
            t.timed(left)
            t.pause(3000)
            let big = before + want.prefix(1).uppercased() + want.dropFirst() + after
            // (Trang theo kịp nhịp gõ thì chữ hoa nó vừa viết phải còn nguyên: lần sửa muộn từng viết "Á cụ" lại thành "á cụ" — Helium thật, 02/01/2027.)
            let opens = before.isEmpty || before.hasSuffix(". "), calm = stall == 0 && cost <= 0.008 && ms >= 70
            XCTAssertTrue(capitalizes && opens && calm ? t.field == big : t.field == before + want + after || (capitalizes && t.field == big),
                          "bài \(round): \(keys) giữa \(before.debugDescription) và \(after.debugDescription), nhịp \(ms), trang bận \(cost), khựng \(stall) sau phím \(at), viết hoa \(capitalizes): \(t.field ?? "-") ← \(t.seen.suffix(8))")
        }
    }

    /// Docs vừa tải, từ đầu tiên có dấu gạch dưới: "my_class" từng mất một chữ (người rà, 02/01/2027).
    func testDocsFirstWordWithAnUnderscore() {
        for (m, keys) in [(InputMethod.telex, "my_class "), (.telex, "my_books xin "), (.telex, "_layout "), (.vni, "my_a1b2c3 "), (.vni, "uu_A1B2 ")] {
            for ms in [110.0, 70, 40] {
                let t = WtermPage(m)
                (t.lands, t.visible, t.place, t.browser) = (true, true, (100, 100), true)
                t.openDocs()
                t.type(keys, ms: ms)
                t.pause(2500)
                XCTAssertEqual(t.field, keys, "\(keys) \(ms) ms: \(t.seen.suffix(8))")
            }
        }
    }

    /// Trang viết hoa chữ đầu câu, lần sửa theo sổ ngay sau đó đã giữ chữ hoa ấy, rồi tay nghỉ: lần xem muộn không được viết nó lại thành chữ thường. (Nhịp phím đo ở Helium thật, 02/01/2027: "Á cụ" thành "á cụ".)
    func testDocsKeepsTheCapitalThePageWrote() {
        for known in [true, false] {
            for lag in [0.0, 0.004, 0.012, 0.03] {
                for (m, keys, want) in [(InputMethod.vni, "a1 cu5 ", "Á cụ "), (.telex, "as cuj ", "Á cụ "), (.vni, "d9i ve62 ", "Đi về "), (.vni, "a1 ca61p d9o3 ", "Á cấp đỏ ")] {
                    let t = WtermPage(m)
                    (t.lands, t.visible, t.place, t.browser, t.capitalizes) = (true, true, (100, 100), true, true)
                    (t.probeAnswers, t.knownDocsPlace) = (0.014, known)
                    t.openDocs()
                    t.cost = lag
                    let gaps = [60.0, 41, 74, 13, 20, 27, 32, 40]
                    t.timed(keys.enumerated().map { ($1, gaps[min($0, gaps.count - 1)]) })
                    t.pause(3000)
                    XCTAssertEqual(t.field, want, "\(keys), trang bận \(lag), chỗ quen \(known): \(t.seen.suffix(8))")
                }
            }
        }
    }

    /// Docs vừa tải, bôi đen chữ vừa gõ rồi gõ đè: chữ trình duyệt đoán quanh con trỏ không phải chữ đang ở đó. ("w" từng ra "ơ": "o" của "chao" còn nằm trong bộ đệm.)
    func testDocsTypingOverASelection() {
        for (m, before, over, want) in [(InputMethod.telex, "xin chao", "w tuw ", "xin ư tư "), (.telex, "xin chao", "ddawngr ", "xin đẳng "), (.vni, "xin chao", "d9a38ng ", "xin đẳng "), (.vni, "xin toto", "a1 ", "xin á ")] {
            for ms in [110.0, 60, 30] {
                for lands in [true, false] {
                    let t = WtermPage(m)
                    (t.lands, t.visible, t.place) = (lands, true, (100, 100))
                    t.openDocs()
                    t.type(before + "⇤⇤⇤⇤" + over, ms: ms)
                    t.pause(1500)
                    XCTAssertEqual(t.field, want, "\(before) ⇧←×4 \(over) \(ms) ms, hỏi chỗ chèn \(lands): \(t.seen)")
                }
            }
        }
    }

    /// Terminal của VS Code (không có con trỏ trên màn hình), từ đầu mở bằng chữ hoa, gõ nhầm một chữ rồi ⌫, rồi phím dấu và dừng tay: ⌫ mà chữ trong ô nhập ẩn còn nguyên là bằng
    /// chứng. Ô thường không cho biết con trỏ thì ⌫ xoá thật, và không bao giờ nhận ký tự xoá.
    func testBackspaceIgnoredByTheFieldIsProof() {
        for (method, keys, want) in [(InputMethod.vni, "Ag⌫2", "À"), (.vni, "U7hb⌫⌫ng", "Ưng"), (.vni, "Dx⌫9i", "Đi"), (.vni, "Ox⌫7", "Ơ"), (.telex, "Ag⌫f", "À"), (.telex, "Dg⌫di", "Đi"), (.vni, "Ag⌫⌫O7 ", "Ơ "), (.vni, "A2g⌫", "À"), (.vni, "Bag⌫2 a1", "Bà á")] {
            for ms in [60.0, 90, 110, 170, 300] {
                let terminal = WtermPage(method)
                (terminal.xterm, terminal.lands) = (true, true)
                terminal.type(keys, ms: ms)
                terminal.pause(3000)
                XCTAssertEqual(terminal.line, want, "terminal: \(keys), \(ms) ms")
                for late in [false, true] {
                    let plain = WtermPage(method)
                    (plain.lands, plain.hiddenField) = (true, true)
                    plain.switchToField("")
                    plain.silentReports = late
                    plain.type(keys, ms: ms)
                    plain.silentReports = false
                    plain.pause(3000)
                    XCTAssertFalse(plain.field?.contains("\u{7f}") ?? true, "ô thường\(late ? " đứng hình" : ""): \(keys), \(ms) ms: \(plain.field.debugDescription)")
                    if !late { XCTAssertEqual(plain.field, want, "ô thường: \(keys), \(ms) ms") }
                }
            }
        }
    }

    /// Biểu mẫu: ô thứ nhất đã đầy (maxlength), click sang ô thứ hai mà bộ gõ chưa biết có cú click: từ đầu ở ô ấy là một từ mới.
    func testNextFieldAfterAFullOne() {
        for (method, first, second, want) in [(InputMethod.vni, "ho5c sinh gio3i", "d9i to6i ", "đi tôi "), (.telex, "hocj sinh gioir", "ddi tooi ", "đi tôi "), (.vni, "cha2o", "a1 ", "á "),
                                              (.telex, "chafo", "wowngs ", "ướng "), (.vni, "d9a", "cu5 ", "cụ ")] {
            for limit in [2, 6, 99] {
                for ms in [60.0, 110, 170] {
                    for rest in [40.0, 300, 1500] {
                        let p = WtermPage(method)
                        p.lands = true
                        p.place = (100, 500)
                        p.maxLength = limit
                        p.switchToField("")
                        p.type(first, ms: ms)
                        p.pause(rest)
                        p.maxLength = .max
                        p.place = (100, 560)
                        p.switchToField("", known: false)
                        p.type(second, ms: ms)
                        p.pause(2500)
                        XCTAssertEqual(p.field, want, "\(first) (tối đa \(limit)) → \(second), nhịp \(ms), nghỉ \(rest)")
                    }
                }
            }
        }
    }

    /// Chữ hoa đầu bị ⌫ vẫn nằm trong ô nhập ẩn của xterm.js: lần sửa "đúng cả hai khả năng" tính theo vị trí của ô thường thì dọn sai chỗ ("X", ⌫, "D9i" ra "Đii").
    func testCapitalDeletedThenAnotherCapitalWord() {
        for (method, keys, want) in [(InputMethod.vni, "X⌫D9i ", "Đi "), (.vni, "T⌫D9u1ng ", "Đúng "), (.telex, "T⌫Uwf ", "Ừ "), (.vni, "OK⌫⌫O73 ", "Ở ")] {
            for ms in [45.0, 90, 200] {
                let terminal = WtermPage(method)
                terminal.xterm = true
                terminal.type(keys, ms: ms)
                XCTAssertEqual(terminal.line, want, "\(keys) \(ms)")
            }
        }
    }

    /// Telex: từ mở đầu bằng "w" ra "ư" ngay ở phím đầu. Terminal in phím "w" như mọi phím thô; coi ô là ô thường từ phím ấy thì mỗi lần sửa sau là dòng lệnh thêm chữ
    /// ("wget" gõ nhầm rồi ⌫ ra "wwggưwgget" ở fx.sh, "whoami" ra "hoami" ở VS Code).
    func testWordsStartingWithWInTelex() {
        let cases = [("whoami ", "whoami "), ("wget ", "wget "), ("wg⌫get ", "wget "), ("wi⌫ith ", "with "), ("uwng ", "ưng "), ("wf ", "ừ "), ("ls wng ", "ls ưng ")]
        for (keys, want) in cases {
            for ms in [60.0, 90, 150] {
                for kind in ["wterm", "VS Code"] {
                    let page = WtermPage(.telex)
                    if kind == "VS Code" { page.xterm = true }
                    page.type(keys, ms: ms)
                    XCTAssertEqual(page.line, want, "\(kind): \(keys) \(ms)")
                }
                let plain = WtermPage(.telex)
                plain.switchToField("")
                plain.type(keys, ms: ms)
                XCTAssertEqual(plain.field, want, "ô thường: \(keys) \(ms)")
            }
        }
    }

    /// Terminal xterm.js đã nhận ra rồi, trình duyệt khựng, các phím tới dồn một cục: chuỗi sửa gửi giữa cục bị chữ của phím sau vượt lên trước ("dẳng", "tuờng", "câấ" — trang thật trên Helium
    /// và Chrome, IME Lab 51531591198). Mọi phím phải đi thẳng, hết cục thì cả đoạn được sửa trong một lần.
    func testLumpedKeysInAnXtermAreFixedAfterTheLump() {
        let cases: [(InputMethod, String, String, String, String)] = [
            (.vni, "xin cha2o ", "d9a38ng ca61p tu", "ye65t ", "xin chào đẳng cấp tuyệt "), (.vni, "xin cha2o ", "d9a38", "ng ", "xin chào đẳng "),
            (.vni, "xin cha2o ", "ca61p⌫n", " nhe1 ", "xin chào cấn nhé "), (.vni, "xin cha2o ", "ca61p ⌫", "t ", "xin chào cấpt "), (.vni, "xin cha2o ", "ca61 ⌫", "p ", "xin chào cấp "),
            (.vni, "xin cha2o ", "ca61p", "⌫n ", "xin chào cấn "), (.vni, "xin cha2o ", "ca61 ", "⌫p ", "xin chào cấp "), (.vni, "xin cha2o d9a", "38ng ca6", "1p ", "xin chào đẳng cấp "),
            (.vni, "xin cha2o d", "9a38ng", " ", "xin chào đẳng "), (.vni, "xin cha2o ", "ls ", "a1 ", "xin chào ls á "), (.vni, "xin cha2o ", "O73 nha2 ", "ca61p ", "xin chào Ở nhà cấp "),
            (.telex, "xin chaof ", "ddawngr caaps w", " as ", "xin chào đẳng cấp ư á "), (.telex, "xin chaof ", "user banj ", "tooi ", "xin chào user bạn tôi "),
            (.vni, "xin cha2o ", "d9a38ng (ca61p), tu", "o65i ", "xin chào đẳng (cấp), tuội "),
            // Xoá lùi giữa cục: hết cả từ, qua dấu cách về từ trước, hay lùi rồi gõ tiếp.
            (.vni, "xin cha2o ", "d9⌫a1 ", "ne2 ", "xin chào á nè "), (.vni, "xin cha2o ", "a1 ⌫", "i ", "xin chào ái "), (.vni, "xin cha2o ", "ca61 ⌫⌫", "m ", "xin chào cm "),
            (.vni, "xin cha2o ", "ca61 ⌫p tu", "i ", "xin chào cấp tui "), (.vni, "xin cha2o ", "ca61p ba5 ⌫n nhe1", " ", "xin chào cấp bạn nhé "), (.vni, "xin cha2o ", "a1⌫", "o6 ", "xin chào ô "),
            (.telex, "xin chaof ", "ddij ⌫⌫", "f ", "xin chào đf ")]
        for (method, before, lump, after, want) in cases {
            for visible in [false, true] {
                let page = WtermPage(method)
                (page.xterm, page.lands, page.visible) = (true, true, visible)
                page.type(before, ms: 90)
                XCTAssertTrue(page.looksLikeXterm, before)
                page.lump = true
                page.type(lump, ms: 8)
                page.lump = false
                page.type(after, ms: 90)
                XCTAssertEqual(page.line, want, "\(before)▮\(lump)▮\(after)")
                XCTAssertEqual(page.chunksInLump, 0, "\(before)▮\(lump)▮\(after)")
            }
        }
        // ⏎ ngay trong cục: dòng lệnh được sửa cùng phím.
        for (keys, want) in [("d9a38ng⏎", "xin chào đẳng"), ("ca61p d9i⏎", "xin chào cấp đi"), ("ls⏎", "xin chào ls")] {
            let page = WtermPage(.vni)
            (page.xterm, page.lands) = (true, true)
            page.type("xin cha2o ", ms: 90)
            page.lump = true
            page.type(keys, ms: 8)
            page.lump = false
            page.type("a1 ", ms: 90)
            XCTAssertEqual(page.lines, [want], keys)
            XCTAssertEqual(page.line, "á ", keys)
        }
        // wterm (fx.sh) nhận mọi thứ đúng thứ tự: không có gì phải chờ.
        let page = WtermPage(.vni)
        page.lands = true
        page.type("xin cha2o ", ms: 90)
        page.lump = true
        page.type("d9a38ng ca61p ", ms: 8)
        XCTAssertEqual(page.line, "xin chào đẳng cấp ")
    }

    /// Ứng dụng vừa tỉnh lại sau lúc đứng hình, dấu được gửi ngay trong từng phím của cục, mà xterm.js đọc ô của nó trước lúc một chuỗi tới nơi: lần sửa ấy mất, "tương" nằm lại "tuơng" (IME Lab,
    /// 02/01/2027). Hết cục thì đoạn ấy được gõ lại một lần: đúng dù lần nào mất, và không mất lần nào cũng vẫn đúng.
    func testEditMissedInsideALumpIsTypedAgain() {
        let cases: [(InputMethod, String, String, String, String)] = [
            (.vni, "xin cha2o ", "tu7o7ng", "2 nhe1 ", "xin chào tường nhé "), (.vni, "xin cha2o ", "d9a38ng ca61p", " a1 ", "xin chào đẳng cấp á "), (.vni, "xin cha2o ", "d9a38ng ca61p ", "a1 ", "xin chào đẳng cấp á "),
            (.vni, "xin cha2o ", "ca61p⌫n", " nhe1 ", "xin chào cấn nhé "), (.vni, "xin cha2o ", "cu5", "", "xin chào cụ"), (.vni, "xin cha2o d9a", "38ng ", "ca61p ", "xin chào đẳng cấp "),
            (.vni, "xin cha2o ", "d9i d9a6u d9o1 ", "nhe1 ", "xin chào đi đâu đó nhé "), (.vni, "xin cha2o ", "d9i, (a1)", " nhe1 ", "xin chào đi, (á) nhé "), (.vni, "xin cha2o ", "d9i ⌫", " a1 ", "xin chào đi á "),
            (.telex, "xin chaof ", "ddawngr caaps", " as ", "xin chào đẳng cấp á "), (.telex, "xin chaof ", "user tooi ddaay ", "as ", "xin chào user tôi đây á ")]
        for (method, before, lump, after, want) in cases {
            for visible in [false, true] {
                var last = 0
                for lost in 0...12 where lost <= last || lost == 0 {
                    let page = WtermPage(method)
                    (page.xterm, page.lands, page.visible, page.landsInLump, page.missed) = (true, true, visible, true, [lost])
                    page.type(before, ms: 90)
                    page.lump = true
                    page.type(lump, ms: 8)
                    page.lump = false
                    page.pause(400)
                    page.type(after, ms: 90)
                    page.pause(400)
                    XCTAssertEqual(page.line, want, "\(before)▮\(lump)▮\(after) mất lần sửa \(lost): \(page.shown.suffix(6))")
                    last = page.editsInLump
                }
                XCTAssertGreaterThan(last, 0, lump)
            }
        }
        // Gõ tiếp ngay sau cục, chưa có lúc nào mọi phím đã nhả: gõ lại lúc đầu tiên có thể, không đụng tới gì khác.
        for lost in 0...5 {
            let page = WtermPage(.vni)
            (page.xterm, page.lands, page.landsInLump, page.missed) = (true, true, true, [lost])
            page.type("xin cha2o ", ms: 90)
            page.lump = true
            page.type("d9a38ng ca61p ", ms: 8)
            page.lump = false
            page.type("tuye65t d9o61i nhe1 ", ms: 60)
            page.pause(400)
            XCTAssertEqual(page.line, "xin chào đẳng cấp tuyệt đối nhé ", "mất lần sửa \(lost): \(page.shown.suffix(6))")
        }
        // ⏎, mũi tên, phím tắt: dòng không còn là dòng ấy, không gì được gõ lại.
        for (key, want) in [("⏎", ""), ("⇥", "xin chào đi")] {
            let page = WtermPage(.vni)
            (page.xterm, page.lands, page.landsInLump) = (true, true, true)
            page.type("xin cha2o ", ms: 90)
            page.lump = true
            page.type("d9i" + key, ms: 8)
            page.lump = false
            let before = page.shown.count
            page.pause(900)
            XCTAssertEqual(page.line.replacingOccurrences(of: "\t", with: ""), want, key)
            XCTAssertEqual(page.shown.count, before, key)
        }
        // Gõ nhịp thường thì không gõ lại gì.
        let page = WtermPage(.vni)
        (page.xterm, page.lands) = (true, true)
        page.type("xin cha2o d9a38ng ca61p ", ms: 90)
        let writes = page.shown.count
        page.pause(900)
        XCTAssertEqual(page.shown.count, writes)
        XCTAssertEqual(page.line, "xin chào đẳng cấp ")
    }

    /// Lệnh vừa chạy làm trang bận, tay thì gõ tiếp: dòng kế tiếp tới dồn một cục, lúc chưa gì cho biết ô còn là terminal ấy (⏎ vừa xoá trắng ô nhập ẩn). Phím đi nguyên văn, hết cục thì cả dòng đúng.
    /// (Tới 1.23.0 từ đầu dòng có khi nằm nguyên phím tới hết dòng: "ba2n", "chir".)
    func testTheLineAfterReturnInALump() {
        let cases: [(InputMethod, String, String)] = [
            (.vni, "ba2n ", "bàn "), (.vni, "no1 npm ", "nó npm "), (.vni, "d9a38ng ca61p tuye65t ", "đẳng cấp tuyệt "), (.vni, "D9u71c ", "Đức "), (.vni, "cat⌫o1 ", "cáo "), (.vni, "a1 ", "á "),
            (.telex, "chir ", "chỉ "), (.telex, "tuwf push ", "từ push "), (.telex, "ngheof, ", "nghèo, "), (.telex, "ddax phuts ", "đã phút "), (.telex, "user ls ", "user ls "), (.telex, "w ", "ư "),
            (.telex, "cacs ", "các "), (.telex, "toots ", "tốt "), (.telex, "nons ", "nón ")]
        for (method, keys, want) in cases {
            for (xterm, visible) in [(true, true), (true, false), (false, false)] {
                // (Ở xterm.js bộ gõ thật đợi phím cuối được nhả rồi sửa; trang giả thì chỉ sửa được ở phím kế tiếp.)
                for tail in xterm ? [method == .vni ? "no1 " : "nos "] : ["", method == .vni ? "no1 " : "nos "] {
                    let page = WtermPage(method)
                    (page.xterm, page.lands, page.visible) = (xterm, true, visible)
                    page.type(method == .vni ? "xin cha2o ban5 " : "xin chaof banj ", ms: 90)
                    page.type("⏎", ms: 90)
                    page.lump = true
                    page.type(keys, ms: 8)
                    page.lump = false
                    page.pause(700)
                    page.type(tail, ms: 110)
                    page.pause(1500)
                    XCTAssertEqual(page.line, want + (tail.isEmpty ? "" : "nó "), "\(xterm ? "xterm.js" : "wterm") \(visible): ⏎▮\(keys)▮\(tail)")
                    XCTAssertEqual(page.lines, ["xin chào bạn "])
                }
            }
        }
    }

    /// Cũng vậy, mà ⏎ làm trang đưa con trỏ sang một ô THƯỜNG: chữ ở đó đúng, và không ký tự xoá nào vào nó — kể cả khi ô ấy có sẵn chữ.
    func testAFieldFocusedByReturnInALump() {
        for (method, keys, want) in [(InputMethod.vni, "la2m ", "làm "), (.vni, "the61 nha2 ", "thế nhà "), (.vni, "Vie65t d9i ", "Việt đi "), (.vni, "na2y d9e5p ", "này đẹp "), (.telex, "cura ", "của "),
                                     (.telex, "nafy hoom ", "này hôm "), (.telex, "cacs toots ", "các tốt "), (.telex, "user ls ", "user ls ")] {
            // (Chữ cuối trước ⏎: mốc của bộ theo dõi ở ô xterm.js dài ngắn khác nhau — "Trời", ⏎, "na2": con trỏ lại đúng là 3, trông như ô vừa trống.)
            for before in method == .vni ? ["xin cha2o ban5 ", "Tro72i", "xin cha2o mi2nh"] : ["xin chaof banj ", "Trowfi", "xin chaof mifnh"] {
                for (xterm, start) in [(true, ""), (false, ""), (true, "có sẵn "), (false, "có sẵn ")] {
                    for lumped in [keys.count, 2, 3, 4] {
                        let page = WtermPage(method)
                        (page.xterm, page.lands, page.visible) = (xterm, true, true)
                        page.type(before, ms: 90)
                        page.type("⏎", ms: 90)
                        page.switchToField(start, reported: true, known: false)
                        page.lump = true
                        page.type(String(keys.prefix(lumped)), ms: 8)
                        page.lump = false
                        page.type(String(keys.dropFirst(lumped)), ms: 110)
                        page.pause(1500)
                        XCTAssertEqual(page.field, start + want, "\(before)⏎ ở \(xterm ? "xterm.js" : "wterm"), ô \(start.debugDescription), ▮\(keys.prefix(lumped))▮\(keys.dropFirst(lumped))")
                    }
                }
            }
        }
    }

    /// fx.sh thật: ô nhập ẩn nhảy sang chỗ khác giữa hai từ trong lúc bộ đệm vẫn một con số. Đó không phải trang vừa tự xoá trắng ô: coi là vậy thì chữ đầu của từ bị quên, "đẳng" ra "d9ẳng"
    /// (Brave, IME Lab 51546813845 — do chính bản đang làm).
    func testJumpingHiddenFieldIsNotAClearedField() {
        for (before, line) in [("a1 b1 ", "á b1 "), ("a1 ", "á "), ("xin cha2o ", "xin chào "), ("ca61p ", "cấp "), ("ls ", "ls "), ("ls\u{23CE}", "")] {
            for (from, to) in [(155.0, 87.0), (87, 155), (113, 87)] {
                for ms in [90.0, 160] {
                    for (keys, want) in [("cha2o ", "chào "), ("d9a38ng ", "đẳng "), ("O73 ", "Ở "), ("lon ", "lon ")] {
                        let page = WtermPage(.vni)
                        (page.lands, page.place) = (true, (from, 526))
                        page.type(before, ms: ms)
                        page.pause(900)
                        page.place = (to, 526)
                        page.pause(900)
                        page.type(keys, ms: ms)
                        XCTAssertEqual(page.line, line + want, "\(before)▮\(keys) \(from) → \(to) nhịp \(ms)")
                    }
                }
            }
        }
    }

    /// Trình duyệt vừa đứng hình, các phím tới dồn một cục kèm cả ⏎ / ⌫: tin nhắn không được gửi đi với chữ thô ("vaang"), từ được sửa ngay trước phím ấy.
    func testLumpedKeysAreFixedBeforeReturn() {
        for (method, keys, want) in [(InputMethod.telex, "vaang⏎", "vâng"), (.vni, "d9u7o75c⏎", "được"), (.telex, "tieeps ddi⏎", "tiếp đi"), (.telex, "As⌫", ""), (.telex, "af⏎", "à"), (.telex, "ok⏎", "ok")] {
            let page = WtermPage(method)
            page.switchToField("")
            page.type("a⌫", ms: 90)             // (phím đầu sau cú click thì chỗ con trỏ còn chưa chắc)
            page.pause(4000)
            page.late = true
            page.silentReports = true
            page.type(keys, ms: 4)
            XCTAssertEqual(page.fieldAtReturn ?? page.field, want, keys)
        }
    }

    /// Terminal của VS Code, và ô thường cũng không có con trỏ trên màn hình: từ đầu tiên viết hoa thì trong ô chỉ có chữ hoa và chữ bộ gõ đưa, chưa nói được ô là
    /// gì. Gõ nhầm rồi ⌫, gõ tiếp hay thôi: ra đúng từ ấy, hay còn nguyên các phím đã gõ khi chưa có phím nào sau đó cho biết ô là gì — không bao giờ là chữ rác. (Bản
    /// đang làm 2026-12-24: ⌫ sửa kiểu ô thường, terminal ra "AwbĂn", "A5gẠ"; rồi một lần sửa "đúng cho cả hai" để lại ký tự xoá ở ô kiểu Slate — IME Lab 51501288089.)
    func testMistypedCapitalWordWhereTheCaretIsHidden() {
        let cases: [(InputMethod, String, String, String?)] = [
            (.telex, "Awb⌫n ", "Ăn ", nil), (.telex, "Awb⌫ ", "Ă ", nil), (.telex, "Uwhb⌫⌫ng ", "Ưng ", nil), (.telex, "Uwhb⌫⌫", "Ư", nil), (.telex, "Owrb⌫ ddaay ", "Ở đây ", nil),
            (.vni, "O7b⌫i ", "Ơi ", nil), (.vni, "O73b⌫", "Ở", nil), (.vni, "A5g⌫", "Ạ", nil), (.vni, "A1kb⌫⌫nh ", "Ánh ", nil), (.vni, "Ag⌫2", "À", "A2"), (.vni, "Ag⌫2 ", "À ", "A2 "),
            (.telex, "Ak⌫j", "Ạ", "Aj"), (.vni, "O7qn⌫⌫n ", "Ơn ", nil), (.vni, "D9b⌫i ", "Đi ", nil), (.telex, "DDb⌫i ", "Đi ", "DDi "), (.vni, "O73 nha2 ", "Ở nhà ", nil)]
        for (method, keys, want, raw) in cases {
            for ms in [45.0, 90, 200] {
                let terminal = WtermPage(method)
                (terminal.xterm, terminal.lands) = (true, true)
                terminal.type(keys, ms: ms)
                XCTAssertTrue([want, raw].contains(terminal.line), "terminal: \(keys) \(ms) ra \(terminal.line)")
                guard ms >= 90 else { continue }        // (vừa click xong 45 ms: chỗ con trỏ còn chưa chắc, phím dấu đi nguyên văn)
                let plain = WtermPage(method)
                (plain.xterm, plain.hiddenField, plain.lands) = (true, true, true)
                plain.switchToField("")
                plain.type(keys, ms: ms)
                XCTAssertTrue([want, raw].contains(plain.field ?? ""), "ô thường: \(keys) \(ms) ra \(plain.field ?? "")")
            }
        }
    }

    /// Đang gõ ở wterm (fx.sh) thì một ứng dụng khác ra trước rồi về: bộ đệm còn chuỗi cuối cùng đã đưa ("␡ào"), mà bộ gõ vừa được gắn lại nên không nhớ nó. Không vì thế mà tưởng ô ấy giữ chữ như của xterm.js — từ đó phím
    /// dồn cục nằm nguyên con số (Helium thật, 02/01/2027; 1.23.0 cũng vậy).
    func testWtermAfterAnotherApplication() {
        for (method, first, rest, want) in [(InputMethod.vni, "xin cha2o", "→ xin d9a38ng ca61p ", "xin chào xin đẳng cấp "), (.vni, "tie61ng", " vie65t na2y ", "tiếng việt này "), (.telex, "xin chaof", "→ ddawngr caaps ", "xin chào đẳng cấp "),
                                             (.telex, "nhes ", "banj veef ", "nhé bạn về ")] {
            for ms in [110.0, 60] {
                let page = WtermPage(method)
                (page.lands, page.visible) = (true, true)
                page.type(first, ms: ms)
                page.leaveAndReturn()
                page.type(rest, ms: ms)
                XCTAssertFalse(page.looksLikeXterm, "\(first) ⇄ \(rest) \(ms) ms")
                XCTAssertEqual(page.line, want, "\(first) ⇄ \(rest) \(ms) ms: \(page.shown)")
            }
        }
    }

    /// Gõ một lệnh, sang ứng dụng khác, về gõ tiếp: chữ quanh con trỏ trong bộ đệm chỉ là các phím lúc nãy chồng ngược lên nhau, không phải chữ có sẵn. Coi là
    /// có sẵn thì "cha2o" ra "cha2ào", "exit" ra "eẽxiit" (người rà độc lập tìm ra, 2026-12-23).
    func testBackToTheTerminalAfterACommand() {
        for xterm in [false, true] {
            for ms in [45.0, 110, 200] {
                for (before, keys, want, method) in [("ls⏎", "cha2o ", "chào ", InputMethod.vni), ("ls⏎", "d9i ", "đi ", .vni), ("ls⏎", "exit ", "exit ", .telex), ("ls⏎", "history ", "history ", .telex),
                                                    ("ls⏎", "wf nhir ", "ừ nhỉ ", .telex), ("y⏎", "exit ", "exit ", .telex), ("git status", "d9i ", "git statusđi ", .vni)] {
                    let page = WtermPage(method)
                    page.xterm = xterm
                    page.type(before, ms: ms)
                    page.leaveAndReturn()
                    page.type(keys, ms: ms)
                    XCTAssertEqual(page.line, want, "\(before) rồi \(keys), xterm.js \(xterm), \(ms) ms")
                }
            }
        }
    }

    /// Terminal của VS Code: chữ hoa đầu từ (Telex "DD", "W") sau một lệnh không có dấu cách, sau khi xoá cả từ, và chữ gõ cùng phím với chuỗi sửa.
    func testCapitalsInXtermWithoutACaret() {
        for ms in [45.0, 110, 200] {
            for (keys, want, method) in [("ls⏎DDungs rooif ", "Đúng rồi ", InputMethod.telex), ("ls⏎anh DDuwcs owi ", "anh Đức ơi ", .telex), ("DDaay⌫⌫⌫DDaay ", "Đây ", .telex),
                                         ("ls⏎O6ng D9u71c ", "Ông Đức ", .vni), ("Cuwar⌫⌫⌫Cuwar Own ", "Cửa Ơn ", .telex), ("D9a6y⌫⌫⌫O7n O7n ", "Ơn Ơn ", .vni), ("Wowcs gif ", "Ước gì ", .telex)] {
                let page = WtermPage(method)
                page.xterm = true
                page.type(keys, ms: ms)
                XCTAssertEqual(page.line, want, "\(keys), \(ms) ms")
            }
        }
    }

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

    /// Từ mà phím ĐẦU đã phải sửa (Telex "w" → "ư"), khi terminal đã có bằng chứng từ trước: gõ kiểu terminal ngay. Trước đây
    /// lần sửa đi đường ô web, trang in ký tự của PHÍM và chặn chữ chèn: IME Lab 50013788433 (Chrome, Brave, Helium, cả
    /// fx.sh thật) "xin w tuw uwowcs " ra "xin w tư ước ".
    func testWordStartingWithAnEditAfterTheProof() {
        for (keys, want) in [("xin w tuw uwowcs ", "xin ư tư ước "), ("xin wu tieen ", "xin ưu tiên "), ("xin wf nhes ", "xin ừ nhé "),
                             ("tooi wowng aws ", "tôi ương ắ "), ("xin wa wng w ", "xin ưa ưng ư "), ("ls⏎wng dungj⏎w ", "ư ")] {
            for ms in [60.0, 90, 160] {
                let page = WtermPage(.telex)
                page.type(keys, ms: ms)
                XCTAssertEqual(page.line, want, "\(keys.debugDescription), \(ms) ms mỗi phím: \(page.shown)")
            }
        }
        let lines = WtermPage(.telex)
        lines.type("ls⏎wng dungj⏎")
        XCTAssertEqual(lines.lines, ["ls", "ưng dụng"])
    }

    /// Các bài của IME Lab (trang chép lớp nhận chữ của fx.sh), mỗi bài bắt đầu ở một ô vừa được focus.
    func testLabRows() {
        let rows: [(InputMethod, String, String)] = [
            (.vni, "xin cha2o nha ", "xin chào nha "), (.vni, "xin d9a38ng ca61p ", "xin đẳng cấp "),
            (.telex, "xin ddawngr caaps ", "xin đẳng cấp "), (.vni, "xin a1 o6ng u7 ", "xin á ông ư "),
            (.vni, "tie61ng⌫⌫⌫e65t ", "tiệt "),
            (.vni, "to6i d9ang go4 tie61ng Vie65t o73 d9a6y, ra61t muo71t ", "tôi đang gõ tiếng Việt ở đây, rất mướt "),
            (.vni, "xin chao⌫⌫a2o ba5n ", "xin chào bạn "),
        ]
        for (method, keys, expect) in rows {
            for ms in [30.0, 90] {
                let page = WtermPage(method)
                page.type(keys, ms: ms)
                XCTAssertEqual(page.line, expect, "\(keys.debugDescription) \(ms) ms")
            }
        }
    }

    func testTelexSentence() {
        let page = WtermPage(.telex)
        page.type("xin chaof tieengs vieetj ")
        XCTAssertEqual(page.line, "xin chào tiếng việt ")
    }

    /// Dòng lệnh thứ hai trở đi: từ đầu dòng mà phím thứ hai đã là phím dấu ("d9") vẫn đúng ngay — kể cả khi dòng trước kết
    /// thúc bằng một từ có dấu ở cuối.
    func testNextLinesStartWithToneKey() {
        let page = WtermPage(.vni)
        page.type("xin cha2o⏎d9a38ng ca61p⏎a1 nhe1⏎d9i d9a6u d9o1⏎")
        XCTAssertEqual(page.lines, ["xin chào", "đẳng cấp", "á nhé", "đi đâu đó"])
    }

    /// ⇥ (ứng dụng trong terminal tự hoàn thành lệnh): chuỗi bằng chứng bị bỏ, nhưng dấu cách + chữ đầu của từ kế tiếp là
    /// một cặp ngược mới.
    func testAfterTabNextWordStillWorks() {
        let page = WtermPage(.vni)
        page.type("xin cha2o⇥ d9a38ng ")
        XCTAssertEqual(page.line, "xin chào\t đẳng ")
    }

    func testBackspaceThenRetype() {
        let page = WtermPage(.vni)
        page.type("xin chao⌫⌫a2o ba5n ⌫⌫⌫⌫d9i ")
        XCTAssertEqual(page.line, "xin chào đi ")
    }

    func testPlainEnglishUntouched() {
        let page = WtermPage(.vni)
        page.type("ls -la /tmp 2>&1 | grep v1.2 ")
        XCTAssertEqual(page.line, "ls -la /tmp 2>&1 | grep v1.2 ")
        XCTAssertEqual(page.terminalKeys, 0)
    }

    /// Đối chứng: không theo dõi (1.15.4) thì ra đúng thứ người dùng thấy.
    func testControlWithoutWatch() {
        let page = WtermPage(.vni)
        page.watching = false
        page.type("cha2o ")
        XCTAssertNotEqual(page.line, "chào ")
        XCTAssertTrue(page.line.contains("2"), page.line)
    }

    /// Bài nghiệm thu: vừa bấm vào terminal, gõ "d9a38ng ca61p" làm từ đầu tiên. Lần sửa đầu rơi vào phím thứ hai — mới một
    /// ký tự của từ vào ô, chưa có cặp — nên nó đi đường ô web và để lại "dđ9" trên dòng lệnh; ký tự kế tiếp ("a") cho đủ
    /// cặp ngược, và ngay sau rào của nó bộ gõ sửa lại cả từ. Từ đó gõ kiểu terminal.
    func testVeryFirstWordWithToneOnSecondKey() {
        for (method, keys) in [(InputMethod.vni, "d9a38ng ca61p "), (.telex, "ddawngr caaps ")] {
            for ms in [30.0, 90] {
                let page = WtermPage(method)
                page.type(keys, ms: ms)
                XCTAssertEqual(page.line, "đẳng cấp ", "\(method) \(ms) ms")
                XCTAssertEqual(page.repairs, 1, "\(method) \(ms) ms")
            }
        }
    }

    /// Nhịp gõ thường (phím thứ hai tới sau khi trang đã xử lý xong phím đầu từ lâu): con trỏ trên màn hình đứng yên nên
    /// lần sửa đầu KHÔNG đi đường ô web — phím đi nguyên văn ("d9"), có cặp ngay, từ được sửa lại ngay sau rào của phím đó,
    /// trước phím kế tiếp. Dòng lệnh không lúc nào có chữ thay kiểu ô web ("dđ9", lỗi người dùng báo ở 1.15.6 trên máy mà
    /// trang trả lời rào chậm hơn 10 ms).
    func testFirstWordGoesRawThenIsFixedBeforeTheNextKey() {
        for (method, keys, raw) in [(InputMethod.vni, "d9a38ng ca61p ", "d9"), (.telex, "ddawngr caaps ", "dd"), (.vni, "a1 xin ", "a1")] {
            for ms in [60.0, 90, 170] {
                let page = WtermPage(method)
                page.type(keys, ms: ms)
                let label = "\(keys.debugDescription) \(ms) ms: \(page.shown)"
                XCTAssertEqual(page.undecidedEdits, 1, label)
                XCTAssertEqual(page.repairs, 1, label)
                XCTAssertTrue(page.shown.contains(raw), label)
                XCTAssertFalse(page.shown.contains { $0.contains("dđ") || $0.contains("đ9") || $0.contains("aá") || $0.contains("á1") }, label)
                // Trạng thái ngay sau chữ thô là từ đã sửa: không phím nào khác kịp chen vào.
                let i = page.shown.firstIndex(of: raw)!
                XCTAssertEqual(page.shown[i + 1], method == .vni && raw == "a1" ? "á" : "đ", label)
            }
        }
        let page = WtermPage(.vni)
        page.type("d9a38ng ca61p tuye65t d9o61i nhi3 ", ms: 110)
        XCTAssertEqual(page.line, "đẳng cấp tuyệt đối nhỉ ")
    }

    /// Đang gõ dở một từ trong terminal rồi click sang một ô thường của CÙNG trang (bộ gõ không được gắn lại): từ gõ ở đó là chữ thường,
    /// xterm.js (code-server, ttyd…): mọi từ đúng, kể cả từ đầu tiên mà phím thứ hai đã là phím dấu, câu dài hơn cửa sổ của bộ theo dõi, chữ
    /// hoa, nhiều dòng. Trước 1.15.7: từ nào sau dấu cách cũng phải tìm lại bằng chứng, câu dài thì về hẳn chữ thô.
    func testXtermTerminal() {
        let rows: [(InputMethod, String, String)] = [
            (.vni, "xin cha2o nha ", "xin chào nha "), (.vni, "d9a38ng ca61p ", "đẳng cấp "), (.telex, "ddawngr caaps ", "đẳng cấp "),
            (.vni, "a1 o6ng u7 ", "á ông ư "), (.vni, "Vie65t Nam, HA2 NO65I ", "Việt Nam, HÀ NỘI "),
            (.vni, "tie61ng⌫⌫⌫e65t ", "tiệt "), (.telex, "xin w tuw uwowcs ", "xin ư tư ước "),
            (.vni, "to6i d9ang go4 tie61ng Vie65t o73 d9a6y, ra61t muo71t va2 kho6ng bi5 ma61t da61u na2o ca3, du2 ca6u ra61t da2i d9i nu74a ",
             "tôi đang gõ tiếng Việt ở đây, rất mướt và không bị mất dấu nào cả, dù câu rất dài đi nữa "),
        ]
        for (method, keys, expect) in rows {
            for ms in [45.0, 90, 160] {
                for hold in [0.006, 0.08, 0.13] {
                    let page = WtermPage(method)
                    page.xterm = true
                    page.hold = hold
                    page.type(keys, ms: ms)
                    XCTAssertEqual(page.line, expect, "\(keys.debugDescription) \(ms) ms, giữ \(hold) s: \(page.shown)")
                    XCTAssertEqual(page.lost, 0, "chuỗi bộ gõ đưa bị terminal bỏ: \(keys) \(ms) \(hold)")
                    XCTAssertTrue(page.looksLikeXterm, keys)
                }
            }
        }
        let lines = WtermPage(.vni)
        lines.xterm = true
        lines.type("xin cha2o⏎d9a38ng ca61p⏎a1 o6⏎ls -la⏎d9i ")
        XCTAssertEqual(lines.lines, ["xin chào", "đẳng cấp", "á ô", "ls -la"])
        XCTAssertEqual(lines.line, "đi ")
        // Ô nhập ẩn đã dài hơn cửa sổ của bộ theo dõi, rồi vài phím không ra chữ liền nhau (⌃C, mũi tên): vẫn tìm lại được bằng chứng.
        // (VS Code thật, IME Lab 51002208103: "vieejt" ở con trỏ 69.)
        let long = WtermPage(.vni)
        long.xterm = true
        long.type("tie61ng vie65t d9a38ng ca61p tuye65t d9o61i tie61ng vie65t d9a38ng ca61p ")
        long.type("⇥⇥⇥")
        long.type("vie65t nam d9a38ng ")
        XCTAssertTrue(long.line.hasSuffix("việt nam đẳng "), long.line)
        // Giữa một từ gõ dở (con trỏ bộ đệm còn tính cả ký tự trình duyệt đoán): IME Lab 51007535419, VS Code thật — mốc lệch một, không còn
        // bằng chứng nào nữa, cả buổi gõ ra chữ thô.
        long.type("vie⇥⇥ tie61ng d9a38ng ")
        XCTAssertTrue(long.line.hasSuffix(" tiếng đẳng "), long.line)
        long.type("c⇥⇥vie65t nam ")
        XCTAssertTrue(long.line.hasSuffix("việt nam "), long.line)
    }

    /// Ô chat của trang chậm: "u" đã báo, "7" còn giữ được đưa vào cùng phím ⏎, ⏎ xoá trắng ô, rồi gõ "u" — ô lại đúng là "u" như lần báo
    /// cuối nên trang không báo gì. Bộ đệm thành "u|u7", trông như ô nuốt phím; nó không phải.
    func testReturnBreaksThePair() {
        var watch = SwallowedKeysWatch()
        var cache = "u", caret = 1
        func look(_ now: Double) {
            let units = Array(cache.utf16)
            watch.keyBegan(caret: caret, now: now) { at, n in
                at >= 0 && at + n <= units.count ? String(decoding: units[at..<(at + n)], as: UTF16.self) : nil
            }
        }
        look(1); watch.keyEnded(inserted: "7", parts: ["7"], keepsFocus: true, enter: true)
        cache = "u7"; caret = 2
        watch.settled(at: 1.05)
        look(1.1); watch.keyEnded(inserted: "u", parts: ["u"])
        cache = "uu7"
        watch.settled(at: 1.15)
        look(1.2)
        XCTAssertFalse(watch.swallowed)
        XCTAssertFalse(watch.proven)
    }

    /// Dán (⌘V) vào xterm.js: ô nhập ẩn bị script xoá trắng mà trình duyệt không được báo. Từ gõ tiếp — có dấu ngay, hay một từ không dấu rồi
    /// dấu cách — vẫn ở đúng terminal ấy.
    func testXtermAfterAPaste() {
        for (keys, want) in [("xin cha2o ⎘ la d9i a1 ", "xin chào dán la đi á "), ("xin cha2o ⎘la ngu7o7i2 ", "xin chào dánla người "),
                             ("xin cha2o ⎘ d9a38ng ca61p ", "xin chào dán đẳng cấp "), ("xin cha2o ⎘A la2 ", "xin chào dánA là ")] {
            for ms in [60.0, 90, 160] {
                let page = WtermPage(.vni)
                page.xterm = true
                page.hold = ms * 0.7 / 1000
                page.type(keys, ms: ms)
                XCTAssertEqual(page.line, want, "\(keys) \(ms) ms: \(page.shown.suffix(12))")
            }
        }
        // Ứng dụng khựng ngay sau lần dán: cả cụm phím tới dồn một lúc, không câu hỏi nào kịp được trả lời xen giữa (IME Lab 51035547383).
        for (keys, want) in [("d9a38ng ca61p", "đẳng cấp á "), ("la ngu7o7i2", "la người á ")] {
            let page = WtermPage(.vni)
            page.xterm = true
            page.type("xin cha2o ⎘")
            page.type(keys, ms: 2)
            page.pause(1500)
            page.type(" a1 ")
            XCTAssertEqual(page.line, "xin chào dán" + want, "\(page.shown.suffix(20))")
        }
    }

    /// Gõ một dòng ở ô chat (hay ô soạn mã), chép, dán vào terminal xterm.js của cùng cửa sổ rồi gõ tiếp ở đó (viết câu lệnh cho một chương trình chat trong terminal của VS Code). Ô nhập ẩn của
    /// terminal khi ấy chứa đúng dòng vừa gõ, đúng chỗ: dấu nhớ "vẫn là ô giữ chữ ấy" (`webPlainField`) khớp mà không phải.
    func testLineCopiedFromAFieldIntoATerminal() {
        var runs = 0
        for text in ["chao ban", "xin chao moi nguoi", "ok nhe"] { for (keys, want) in [(" cu5 ba5n ", " cụ bạn "), ("cu5 ", "cụ "), (" d9a38ng ca61p ", " đẳng cấp "), (" ok la2 ", " ok là "), (" to6i d9i ", " tôi đi ")] {
            for copyByMouse in [false, true] { for pasteByMouse in [false, true] { for rest in [200.0, 1500] { for ms in [60.0, 110, 170] {
                let page = WtermPage(.vni)
                (page.xterm, page.hiddenField) = (true, true)
                page.switchToField("")
                page.type(text, ms: 110)
                page.pause(600)
                if !copyByMouse { page.shortcut(); page.shortcut() }         // ⌘A ⌘C
                page.clickIntoTerminal()
                page.pasteStays(text, byMouse: pasteByMouse)
                page.pause(rest)
                page.type(keys, ms: ms)
                page.pause(1500)
                runs += 1
                // (Chép và dán đều bằng chuột, rồi gõ dính liền vào chữ vừa dán: không gì cho biết đây là terminal, con số nằm nguyên. Không hỏng gì.)
                let glued = copyByMouse && pasteByMouse && keys.first != " "
                XCTAssertTrue(page.line == text + want || (glued && page.line == text + keys), "\(text) ⧉\(keys), chép bằng chuột \(copyByMouse), dán bằng chuột \(pasteByMouse), nghỉ \(rest), \(ms) ms: \(page.shown.suffix(6))")
            } } } }
        } }
        XCTAssertEqual(runs, 360)
    }

    /// wterm (fx.sh): bộ đệm trình duyệt còn chuỗi sửa cũ dù terminal đã xoá trắng ô — không phải xterm.js. ⏎ và ⌫ vẫn đi cùng chuỗi sửa được
    /// (IME Lab 51071486616: ⏎ mất, từ gõ dồn nằm nguyên văn, ở mọi trình duyệt nhân Chromium).
    func testWtermKeepsReturnAndBackspace() {
        for arrow in ["", "⇥"] {
            for ms in [60.0, 100, 160] {
                let page = WtermPage(.telex)
                page.type("xin chaof \(arrow)user⏎chaof user⏎", ms: ms)
                XCTAssertEqual(page.lines, ["xin chào \(arrow == "" ? "" : "\t")user", "chào user"], "\(ms) ms \(page.shown.suffix(8))")
            }
        }
        let burst = WtermPage(.vni)
        burst.type("xin cha2o ba1n ", ms: 110)
        burst.type("ca61p⌫n", ms: 3)
        burst.pause(1700)
        burst.type(" a1 ", ms: 110)
        XCTAssertEqual(burst.line, "xin chào bán cấn á ", "\(burst.shown.suffix(12))")
    }

    /// Click vào terminal rồi gõ ngay, mà cú click tới phím THỨ HAI mới được báo (chạm để click trên macOS 27: mỗi nửa giây công bố một lần).
    /// Bộ gõ từng coi như cú click nằm giữa hai phím, sửa kiểu ô thường và để lại "d9đuư7o7ng2" trên dòng lệnh.
    func testClickNoticedOnlyAtTheSecondKey() {
        let rows: [(InputMethod, String, String)] = [
            (.vni, "d☞9a38ng ca61p ", "đẳng cấp "), (.vni, "d☞9u7o7ng2.ca61p ", "đường.cấp "), (.vni, "a☞1 xin cha2o ", "á xin chào "),
            (.vni, "o☞6ng ba1n ", "ông bán "), (.telex, "d☞dawngr caaps ", "đẳng cấp "), (.telex, "a☞s xin chaof ", "á xin chào "),
        ]
        for (method, keys, want) in rows {
            for ms in [90.0, 120, 170] {
                let page = WtermPage(method)
                page.type(keys, ms: ms)
                XCTAssertEqual(page.line, want, "\(keys) \(ms) ms \(page.shown)")
            }
            // Ô thường: con trỏ có dời theo chữ, cú click báo muộn không đổi gì.
            for ms in [40.0, 90, 170] {
                let page = WtermPage(method)
                page.switchToField("")
                page.type(keys, ms: ms)
                XCTAssertEqual(page.field, want, "ô thường \(keys) \(ms) ms")
            }
        }
    }

    /// Click vào một terminal xterm.js đã có sẵn chữ rồi gõ ngay (code-server, ttyd… ở Helium, Chrome). Ô nhập ẩn của nó còn giữ dấu cách, chữ hoa và các chuỗi
    /// bộ gõ đưa; chưa gì cho thấy nó là terminal. Tới 1.15.7: "X d9a38ng" nằm nguyên số.
    func testFirstWordAfterAClickIntoXterm() {
        for (before, shown) in [("X ", "X "), ("ls -la ", "ls -la "), ("xin cha2o ", "xin chào "), ("", "")] {
            for (keys, want) in [("d9a38ng ca61p ", "đẳng cấp "), ("cha2o ", "chào "), ("a1 ", "á "), ("d9i ", "đi ")] {
                for visible in [true, false] {
                    let page = WtermPage(.vni)
                    page.xterm = true
                    page.visible = visible
                    page.lands = true
                    page.type(before, ms: 110)
                    page.pause(700)
                    page.type("☞" + keys, ms: 110)
                    page.pause(400)
                    XCTAssertEqual(page.line, shown + want, "\(before) | \(keys) thấy con trỏ \(visible): \(page.shown.suffix(10))")
                }
            }
        }
        // Chữ hoa đầu từ thì xterm.js giữ lại: câu dò không nói được gì và không được làm hỏng bằng chứng của các chữ sau ("D9u11nà").
        for visible in [true, false] {
            let page = WtermPage(.vni)
            page.xterm = true
            page.visible = visible
            page.lands = true
            page.type("cha2o ba5n ", ms: 110)
            page.pause(700)
            page.type("☞D9u1ng ro62i ", ms: 110)
            page.pause(400)
            XCTAssertEqual(page.line, "chào bạn Đúng rồi ", "thấy con trỏ \(visible): \(page.shown.suffix(10))")
        }
    }

    /// ⏎ ngay sau một từ phải trả lại nguyên văn: wterm nhận chuỗi sửa rồi phím ⏎ thật; xterm.js đánh rơi chuỗi đi trước ⏎ nên dấu xuống dòng
    /// đi cùng chuỗi.
    func testReturnAfterARestoredWord() {
        for (method, keys, want) in [(InputMethod.telex, "xin user⏎chaof ", "xin user"), (.vni, "xin file2⏎cha2o ", "xin file2")] {
            let page = WtermPage(method)
            page.type(keys)
            XCTAssertEqual(page.lines, [want])
            XCTAssertEqual(page.line, "chào ")
            XCTAssertFalse(page.looksLikeXterm)
            let other = WtermPage(method)
            other.xterm = true
            other.type(keys)
            XCTAssertEqual(other.lines, [want])
            XCTAssertEqual(other.lost, 0)
            XCTAssertEqual(other.line, "chào ")
        }
    }

    /// wterm không bao giờ bị nhận là xterm.js (chữ bộ gõ đưa ngoài phím tới ngay — sửa nhanh hơn một phím).
    func testWtermIsNotTakenForXterm() {
        for keys in ["xin cha2o d9a38ng ca61p tuye65t ", "d9a38ng⏎Vie65t Nam⏎a1 ", "tie61ng⌫⌫⌫e65t HA2 NO65I "] {
            for ms in [12.0, 45, 90] {
                let page = WtermPage(.vni)
                page.type(keys, ms: ms)
                XCTAssertFalse(page.looksLikeXterm, "\(keys.debugDescription) \(ms) ms")
            }
        }
    }

    /// không ký tự xoá nào vào ô. Trước 1.15.7 (chưa phát hành): "d9␡␡đi tôi ".
    func testClickingFromTheTerminalIntoAPlainField() {
        for before in ["xin tie61ng", "xin tie61ng ", "cd tai", "ls⏎"] {
            for existing in ["", "mot hai "] {
                let page = WtermPage(.vni)
                page.type(before)
                // (Từ dở chỉ toàn chữ thường, sang một ô rỗng: bộ đệm rỗng trông như đầu chuỗi cũ — phải qua một giây mới chắc.)
                if before == "cd tai", existing.isEmpty { page.pause(1200) }
                page.switchToField(existing)
                page.type("d9i to6i ", ms: 110)
                XCTAssertEqual(page.field, existing + "đi tôi ", "\(before.debugDescription) → \(existing.debugDescription)")
                XCTAssertEqual(page.cleanups, 0)
            }
        }
    }

    /// Ô có `maxlength` đã đầy: chữ gõ thêm biến mất như ở terminal; ⌫ bớt rồi gõ lại vẫn là chữ thường.
    func testFullFieldNeverGetsControlCharacters() {
        for limit in 1...14 {
            for keys in ["ba5n tie61ng⌫⌫⌫⌫a1 ", "ho5c sinh gio3i⌫⌫d9i ", "xin cha2o ca1c ba5n⌫⌫⌫⌫⌫⌫to6i "] {
                let page = WtermPage(.vni)
                page.switchToField("")
                page.maxLength = limit
                page.type(keys, ms: 110)
                XCTAssertFalse(page.field!.unicodeScalars.contains { $0.value == 0x7f }, "\(limit) \(keys): \(page.field!.debugDescription)")
            }
        }
    }

    /// Bằng chứng GIẢ lọt qua (ô số bỏ mọi chữ cái gõ bằng phím mà vẫn nhận chữ bộ gõ đưa; trang tự đưa focus sang ô thường giữa một từ):
    /// ký tự xoá nằm lại trong ô được dọn ngay ở phím sau, chữ có sẵn của người dùng còn nguyên.
    func testControlCharactersInAPlainFieldAreCleaned() {
        for existing in ["", "09"] {
            let page = WtermPage(.vni)
            page.switchToField(existing)
            page.accepts = { $0.isNumber }
            page.type("so61 0912345678", ms: 120)
            XCTAssertFalse(page.field!.unicodeScalars.contains { $0.value == 0x7f }, page.field!.debugDescription)
            XCTAssertTrue(page.field!.hasPrefix(existing) && page.field!.hasSuffix("0912345678"), page.field!.debugDescription)
        }
        for existing in ["", "mot hai "] {
            let page = WtermPage(.vni)
            page.type("xin tie61ng")
            page.switchToField(existing, reported: false)
            page.type("d9i to6i ", ms: 110)
            XCTAssertFalse(page.field!.unicodeScalars.contains { $0.value == 0x7f }, page.field!.debugDescription)
            XCTAssertTrue(page.field!.hasPrefix(existing) && page.field!.hasSuffix("tôi "), page.field!.debugDescription)
        }
    }

    /// Phím ngay lúc dọn lại là phím dấu của từ đang gõ, mà trang chưa kịp báo gì về lần dọn: từ ấy vẫn được gõ tiếp. ("too" từng nằm lại sau "ức".)
    func testMarkKeyAtTheMomentOfTheCleaning() {
        for (m, before, word, mark, rest, want) in [(InputMethod.telex, "uwcs ", "to", "o", "i ", "ức tôi "), (.telex, "uwcs ", "ban", "j", " ", "ức bạn "), (.vni, "d9i ", "to", "6", "i ", "đi tôi "),
                                                     (.vni, "a1 ", "vie", "6", "5t ", "á việt "), (.vni, "a1 ", "lon", "7", "2 ", "á lờn ")] {
            for existing in ["", "mot hai "] { for ms in [60.0, 110, 180] { for silent in [false, true] {
                let page = WtermPage(m)
                page.type("xin ")
                page.type(m == .vni ? "tie61ng " : "tieengs ")
                page.switchToField(existing, reported: false)
                page.type(before + word, ms: ms)
                (page.silentReports, page.answersFirst) = (silent, silent)
                page.type(mark, ms: ms)
                page.silentReports = false
                page.type(rest, ms: ms)
                XCTAssertEqual(page.field!, existing + want, "\(before)\(word)\(mark)\(rest) vào \(existing.debugDescription), \(ms) ms một phím, trang chưa báo \(silent), dọn \(page.cleanups) lần")
            } } }
        }
    }

    /// Dọn theo CHỮ, không theo số đếm: ký tự xoá chỉ xoá đúng ký tự nó nhắm tới, và chỉ khi ký tự đó đang ở đấy.
    func testCleanedText() {
        var watch = SwallowedKeysWatch()
        for t in ["s", "o"] { watch.keyEnded(inserted: t) }
        watch.keyEnded(inserted: "6\u{7f}\u{7f}ô")
        watch.keyEnded(inserted: "1\u{7f}\u{7f}ố")
        XCTAssertEqual(watch.cleaned("so6\u{7f}\u{7f}ô1\u{7f}\u{7f}ố"), "số")
        XCTAssertEqual(watch.cleaned("096\u{7f}\u{7f}ô1\u{7f}\u{7f}ố"), "09ố", "ô số: \"so\" chưa bao giờ vào ô, \"09\" là của người dùng")
        XCTAssertEqual(watch.cleaned("6\u{7f}\u{7f}ô"), "ô")
        XCTAssertEqual(watch.cleaned("abc"), "abc")
    }

    /// Máy khựng rồi giao phím dồn cục, cách nhau vài mili giây: phím dấu tới trước khi trang kịp trả lời về ký tự ngay trước nó. Mọi
    /// phím đi nguyên văn ra dòng lệnh, và ngay lúc tay ngừng thì cả đoạn được sửa trong một lần — chữ đứng trước không mất ký tự nào.
    /// (IME Lab 50986529843, bản trước: "xin chào⏎đẳngcấp", "bán d9a38ng".)
    func testKeysArrivingInABurst() {
        for prefix in ["", "xin cha2o ", "xin cha2o⏎"] {
            for (keys, want) in [("ca61p ", "cấp "), ("d9a38ng ca61p ", "đẳng cấp "), ("tu7o7ng2 ", "tường "), ("a1 ", "á "), ("i18n v1 ", "i18n v1 ")] {
                for ms in [1.0, 4, 8] {
                    let page = WtermPage(.vni)
                    page.type(prefix, ms: 110)
                    page.type(keys, ms: ms)
                    // (Từ đầu tiên chỉ hai phím: trang vừa báo ô rỗng, chưa có cặp nào để làm bằng chứng — đúng từ vài ký tự kế tiếp.)
                    if !(prefix.isEmpty && keys == "a1 ") {
                        XCTAssertEqual(page.line, (prefix.hasSuffix(" ") ? "xin chào " : "") + want, "\(prefix.debugDescription) + \(keys) \(ms) ms: \(page.shown)")
                    }
                    page.type("d9i ", ms: 110)
                    XCTAssertTrue(page.line.hasSuffix(want + "đi "), page.line)
                }
            }
        }
        for ms in [1.0, 5] {
            let page = WtermPage(.telex)
            page.type("xin chaof ", ms: 110)
            page.type("ddawngr caaps w tuw ", ms: ms)
            XCTAssertEqual(page.line, "xin chào đẳng cấp ư tư ", "\(ms) ms")
        }
    }

    /// Từ ĐẦU TIÊN sau khi click mà phím đầu đã ra chữ khác (Telex "w"): trang in chữ của PHÍM; ký tự kế tiếp cho đủ cặp, và từ được
    /// sửa lại. Tới 1.15.6 từ đó để lại "w".
    func testVeryFirstKeyIsAnEdit() {
        for (keys, want) in [("w tuw uwowcs ", "ư tư ước "), ("wf nhes ", "ừ nhé "), ("worry ", "worry ")] {
            for ms in [30.0, 110] {
                let page = WtermPage(.telex)
                page.type(keys, ms: ms)
                XCTAssertEqual(page.line, want, "\(keys) \(ms) ms: \(page.shown)")
            }
        }
    }

    /// Từ đầu tiên chỉ có một lần sửa, ở phím thứ hai, rồi hết từ: dấu cách là lần chèn thứ hai — sửa lại ngay sau nó.
    func testFirstWordEditedOnceThenSpace() {
        for (keys, expect) in [("a1 xin ", "á xin "), ("d9i d9a6u ", "đi đâu "), ("o6 a1 ", "ô á "), ("a1, a2 ", "á, à ")] {
            let page = WtermPage(.vni)
            page.type(keys)
            XCTAssertEqual(page.line, expect, keys.debugDescription)
        }
    }

    /// Từ đầu tiên sửa hai lần liền ("a12": á rồi à) trước khi có ký tự thường nào: không sửa lại được từ đó (không có cặp
    /// trong lúc từ còn sửa được) — từ kế tiếp trở đi đúng.
    func testFirstWordEditedTwiceInARow() {
        let page = WtermPage(.vni)
        page.type("a12 xin cha2o ")
        XCTAssertTrue(page.line.hasSuffix("xin chào "), page.line)
    }
}

/// Hàng phím trang còn phải xử lý (`PageQueue`): câu trả lời của trang chỉ là "đã xử lý hết" khi hàng đã rỗng.
final class PageQueueTests: XCTestCase {
    /// Trang làm `tasks` (giây) cho mỗi phím — việc thứ hai đưa ký tự vào ô —, trả lời câu hỏi ngay sau việc nó đang làm (`skip` việc nữa:
    /// thứ tự hai hàng không cố định), cộng `latency`. Gõ mỗi `gap` giây; câu hỏi đầu 6 ms sau phím, chưa đủ thì hỏi thêm, như
    /// `ClientAdapter`. Trả về: số phím có câu trả lời được tin, bao nhiêu lần trong đó lúc trả lời ký tự nào đấy chưa vào ô, và tới lúc
    /// phím kế tiếp tới vẫn chưa (quá 10 ms), và số câu phải hỏi.
    private func run(tasks: [Double], gap: (Int) -> Double, keys: Int = 80, every: Int = 1, skip: Int = 0,
                     latency: Double = 0.001) -> (trusted: Int, wrong: Int, asked: Int) {
        var queue = PageQueue()
        var clock = 100.0, press = 100.0, trusted = 0, wrong = 0, questions = 0
        var done: [Double] = [], typed = 0.0    // lúc từng việc đã gửi được làm xong; lúc ký tự cuối vào ô
        for i in 1...keys {
            press += gap(i)
            clock = max(clock, press)
            queue.sent(at: clock)
            for (k, t) in tasks.enumerated() {
                done.append(max(done.last ?? 0, clock) + t)
                if k == 1 { typed = done.last! }
            }
            guard i % every == 0 else { continue }
            var next = clock + 0.006
            for _ in 0...PageQueue.extraQuestions {
                guard next < press + gap(i + 1) else { break }          // phím mới tới trước
                let k = done.firstIndex { $0 > next }
                let answer = (k.map { done[min($0 + skip, done.count - 1)] } ?? next) + latency
                clock = answer
                questions += 1
                if queue.answered(asked: next, at: answer) {
                    trusted += 1
                    // (Phím kế tiếp đã được bấm trước câu trả lời thì câu ấy không được dùng: `barrierMargin`.)
                    let following = press + gap(i + 1)
                    if following >= answer + 0.002, typed > following + 0.01 { wrong += 1 }
                    break
                }
                next = answer + (queue.slow ? 0.003 : 0.0002)
            }
        }
        return (trusted, wrong, questions)
    }

    /// Trang theo kịp nhịp gõ (cả khi mỗi phím làm nó bận 20–30 ms, hay chính câu trả lời mất 20 ms như Helium trên máy người dùng): phím nào
    /// cũng có câu trả lời được tin, và chỉ một câu là đủ.
    func testKeepingUp() {
        for (tasks, gap, latency) in [([0.0002, 0.0008], 0.02, 0.001), ([0.001, 0.001], 0.045, 0.001), ([0.002, 0.003], 0.1, 0.001),
                                      ([0.02, 0.001], 0.09, 0.001), ([0.001, 0.03], 0.12, 0.001), ([0.015, 0.015, 0.001], 0.12, 0.001),
                                      ([0.001, 0.001], 0.07, 0.018), ([0.002, 0.002, 0.001], 0.11, 0.02)] {
            for every in [1, 2, 4] {
                let r = run(tasks: tasks, gap: { _ in gap }, every: every, latency: latency)
                XCTAssertEqual(r.wrong, 0, "\(tasks) \(gap) \(every)")
                XCTAssertTrue(r.trusted >= 80 / every - 1, "\(tasks) \(gap) \(every): chỉ \(r.trusted)")
                XCTAssertTrue(r.asked <= 80 / every + 8, "\(tasks) \(gap) \(every): hỏi \(r.asked) câu")
            }
        }
    }

    /// Trang tụt lại: không câu trả lời nào bị hiểu nhầm, dù việc nặng nằm ở keydown hay ở lúc nhận chữ.
    func testFallingBehind() {
        for cost in [0.06, 0.1, 0.15, 0.22, 0.3] {
            for tasks in [[cost, 0.001], [0.001, cost], [cost / 2, cost / 2], [cost, 0.001, 0.001]] {
                for gap in [0.02, 0.03, 0.06, 0.09] {
                    for every in [1, 2, 3, 5] {
                        for skip in [0, 1] {
                            let r = run(tasks: tasks, gap: { _ in gap }, every: every, skip: skip)
                            XCTAssertEqual(r.wrong, 0, "\(tasks) \(gap) \(every) \(skip)")
                            let uneven = run(tasks: tasks, gap: { $0 % 4 == 0 ? gap * 4 : gap }, every: every, skip: skip)
                            XCTAssertEqual(uneven.wrong, 0, "nhịp không đều \(tasks) \(gap) \(every) \(skip)")
                        }
                    }
                }
            }
        }
    }

    /// Câu trả lời nhanh của một trang đang rảnh không nói lên phím làm nó bận bao lâu: mỗi phím 160 ms, ngừng tay một lúc rồi gõ tiếp.
    func testQuickAnswersAfterAPauseAreNotTheCostOfAKey() {
        for pause in [0.8, 1.5, 6.0] {
            var queue = PageQueue()
            for i in 0..<3 { queue.sent(at: 10 + Double(i) * 0.1) }
            var t = 10.2 + pause
            for _ in 0..<8 where !queue.answered(asked: t, at: t + 0.001) { t += 0.0012 }
            // Hai phím dồn: phím đầu còn đang làm thì phím sau tới; câu hỏi được trả lời sau phần đuôi của việc ấy.
            queue.sent(at: t + 0.1)
            queue.sent(at: t + 0.22)
            XCTAssertFalse(queue.answered(asked: t + 0.226, at: t + 0.26), "\(pause)")
        }
    }

    /// Câu trả lời nhanh sau một phím lẻ được tin ngay, nhưng còn nhớ thiếu mấy câu: chỗ chèn của chữ vừa gõ chỉ là bằng chứng khi đã hỏi đủ — trang khựng đúng giữa
    /// keydown và ký tự của nó thì một ô thường cũng "chưa nhận chữ", và ký tự xoá nằm lại trong đó.
    func testQuickAnswerOwesTheRest() {
        var queue = PageQueue()
        queue.sent(at: 10)
        XCTAssertFalse(queue.answered(asked: 10.006, at: 10.0065, strict: true))
        queue = PageQueue()
        queue.sent(at: 10)
        XCTAssertTrue(queue.answered(asked: 10.006, at: 10.0065))
        XCTAssertGreaterThan(queue.leftover, 0)
        queue.sent(at: 11)
        for i in 0..<3 { _ = queue.answered(asked: 11.006 + Double(i) * 0.001, at: 11.0065 + Double(i) * 0.001, strict: true) }
        XCTAssertEqual(queue.leftover, 0)

        for whole in [false, true] {
            var watch = SwallowedKeysWatch(), cache = ChromiumCache()
            watch.keyBegan(caret: cache.caret, now: 10) { cache.read($0, $1) }
            cache.guess("c")
            watch.keyEnded(inserted: "c")
            watch.settled(at: 10.01, sure: false)
            if whole { watch.settledSurely() }
            watch.keyBegan(caret: cache.caret, now: 10.1) { cache.read($0, $1) }
            XCTAssertEqual(watch.landable(caretUnmoved: false), whole)
        }
    }

    /// Hết tụt lại (ngừng tay một lúc) thì câu trả lời lại được tin.
    func testRecoversAfterAPause() {
        var queue = PageQueue()
        for i in 0..<20 { queue.sent(at: 10 + Double(i) * 0.06) }
        XCTAssertFalse(queue.answered(asked: 11.2, at: 11.42))
        // Nghỉ chưa đủ cho hàng ấy theo mức chậm vừa đo: phải có vài câu trả lời nhanh liền nhau.
        queue.sent(at: 13)
        for i in 0..<3 { XCTAssertFalse(queue.answered(asked: 13.006 + Double(i) * 0.001, at: 13.0068 + Double(i) * 0.001)) }
        XCTAssertTrue(queue.answered(asked: 13.009, at: 13.0098))
        queue.sent(at: 25)
        XCTAssertTrue(queue.answered(asked: 25.006, at: 25.007))
    }
}

/// Ô nhận chữ ẩn của trình soạn tự vẽ chữ, sau khi đã được nhận ra.
final class SelfDrawnFieldTests: XCTestCase {
    private func recognized() -> SelfDrawnField { var f = SelfDrawnField(); f.recognized(); return f }

    /// Từ vừa soạn còn trong bộ đệm của trình duyệt mà trang bảo ô rỗng: vẫn là ô đó. Trang báo ô rỗng thì càng vậy.
    func testStaysAfterAComposedWord() {
        var f = recognized()
        f.look(before: "", atEnd: true)
        f.typed("đẳng ")
        f.answered(index: 0)
        f.look(before: "đẳng ", atEnd: true)
        XCTAssertTrue(f.active)
        f.typed("cấp"); f.typed(" ")
        f.look(before: "đẳng cấp ", atEnd: true)
        XCTAssertTrue(f.active)
        f.look(before: "cấp ", atEnd: true)
        XCTAssertTrue(f.active)
        f.look(before: "", atEnd: true)
        XCTAssertTrue(f.active)
    }

    /// Sang một ô giữ chữ: từ đầu còn được soạn, rồi trang cho biết chữ nằm lại — thôi.
    func testLeavesAFieldThatKeepsText() {
        var f = recognized()
        f.look(before: "", atEnd: true)
        f.typed("đẳng ")
        f.answered(index: 5)
        XCTAssertTrue(f.active, "chưa hết từ thì chưa đổi cách gõ")
        f.look(before: "đẳng ", atEnd: true)
        XCTAssertFalse(f.active)
    }

    /// Chữ không phải của bộ gõ, chữ sau con trỏ, vùng chọn, con trỏ ở xa: một ô khác.
    func testLeavesAtForeignText() {
        for (before, atEnd) in [("xin", true), ("x đẳng ", true), ("đẳng ", false), (nil, true)] as [(String?, Bool)] {
            var f = recognized()
            f.typed("đẳng ")
            f.look(before: before, atEnd: atEnd)
            XCTAssertFalse(f.active, "\(before ?? "nil") \(atEnd)")
        }
    }

    /// Chưa nhận ra thì không gì bật nó lên.
    func testInactiveByDefault() {
        var f = SelfDrawnField()
        f.typed("a"); f.answered(index: 0); f.look(before: "", atEnd: true)
        XCTAssertFalse(f.active)
    }
}

/// Con trỏ trên màn hình của terminal đã đi hết các chữ đã gõ chưa (`CaretEcho`): dòng lệnh chỉ được đo bằng nó khi có bằng chứng ấy.
final class CaretEchoTests: XCTestCase {
    private var echo = CaretEcho()
    private var column = 0.0
    override func setUp() { (echo, column) = (CaretEcho(), 0) }

    private func place(_ column: Double, line: Double = 500) -> CaretEcho.Place { .init(x: 100 + 8 * column, y: line, height: 17) }
    /// Đầu một phím: con trỏ đang ở cột nào, trang xử lý xong phím trước bao lâu rồi.
    @discardableResult private func key(at column: Double, age: Double? = 0.05, idle: Double = 0.09, cell: Double? = nil, line: Double = 500) -> Bool {
        echo.keyBegan(at: place(column, line: line), age: age, idle: idle, cell: cell)
        return echo.current
    }

    func testCaretOfALocalTerminalIsAlwaysCurrent() {
        XCTAssertTrue(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertTrue(key(at: 1)); echo.keyEnded(.letter)
        XCTAssertTrue(key(at: 2)); echo.keyEnded(.nothing)          // phím dấu bị giữ lại: con trỏ đứng yên là phải
        XCTAssertTrue(key(at: 2)); echo.keyEnded(.letter)
        XCTAssertTrue(key(at: 3))
    }

    /// Máy ở xa: chữ in lại sau vài phím. Con trỏ đứng yên sau một chữ gõ thẳng là nó đang chậm, và dời một ô thì vẫn còn chậm.
    func testCaretThatLagsIsNotTrustedUntilItCaughtUp() {
        XCTAssertTrue(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertFalse(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertFalse(key(at: 1, cell: 8)); echo.keyEnded(.letter)
        XCTAssertFalse(key(at: 2, cell: 8)); echo.keyEnded(.letter)
        XCTAssertTrue(key(at: 4, cell: 8), "đã đi đủ số chữ")
    }
    func testCaretThatCaughtUpWithoutAKnownCell() {
        XCTAssertTrue(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertFalse(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertTrue(key(at: 2))
        XCTAssertTrue(echo.current)
    }
    /// Có một lần thay chữ xen vào thì không đếm được nữa: phải đợi tay ngừng.
    func testCaretThatLagsAcrossAnEditWaitsForTheHandToRest() {
        XCTAssertTrue(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertFalse(key(at: 0)); echo.keyEnded(.other)
        XCTAssertFalse(key(at: 2, cell: 8)); echo.keyEnded(.letter)
        XCTAssertFalse(key(at: 3, cell: 8)); echo.keyEnded(.letter)
        XCTAssertTrue(key(at: 4, idle: 1.2, cell: 8))
    }

    /// Lần thay có vùng: terminal có khi không in gì. Con trỏ đứng yên chỉ nói được điều đó khi đã đợi lâu hơn hẳn lần vọng đã thấy.
    func testCaretStandingStillAfterAnEditSaysNothingTooEarly() {
        XCTAssertTrue(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertTrue(key(at: 1, age: 0.06)); echo.keyEnded(.other)     // vọng trong vòng 60 ms
        XCTAssertFalse(echo.holds(place(1), age: 0.03), "có thể chưa kịp vọng")
        XCTAssertTrue(echo.holds(place(2), age: 0.03), "đã dời: vọng về rồi")
        XCTAssertTrue(echo.holds(place(1), age: 0.095))
        XCTAssertGreaterThan(echo.patience, 0.08)
        XCTAssertFalse(key(at: 1, age: 0.05))
    }
    func testCaretStandingStillAfterALetterIsNeverTrusted() {
        XCTAssertTrue(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertTrue(key(at: 1)); echo.keyEnded(.letter)
        XCTAssertFalse(echo.holds(place(1), age: 5))
        XCTAssertTrue(echo.holds(place(2), age: 0.02))
        XCTAssertEqual(echo.patience, 0)
    }
    func testFieldWithoutACaretStartsOver() {
        XCTAssertTrue(key(at: 0)); echo.keyEnded(.letter)
        XCTAssertFalse(key(at: 0)); echo.keyEnded(.letter)
        echo.keyBegan(at: nil, age: nil, idle: 0.1, cell: nil)
        XCTAssertTrue(echo.current)
        XCTAssertFalse(echo.holds(place(0), age: 1), "chưa có chỗ nào để so")
    }
    /// ⏎: con trỏ sang dòng khác. Chưa sang (máy ở xa) thì chỗ bắt đầu của từ kế tiếp chưa dùng được.
    func testLineBreakIsWaitedForLikeALetter() {
        XCTAssertTrue(key(at: 4)); echo.keyEnded(.other)
        XCTAssertFalse(key(at: 4, age: 0.03)); echo.keyEnded(.letter)
        XCTAssertFalse(key(at: 0, age: 0.05, line: 517))
    }
}
