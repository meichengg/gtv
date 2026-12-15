import XCTest
@testable import VietEngine

/// Bộ theo dõi ô nuốt phím của Gecko, từng bước.
final class GeckoSwallowWatchTests: XCTestCase {
    private let marker = GeckoSwallowWatch.marker

    /// Ô rỗng + một ký tự thường → hẹn dấu mốc; bộ đệm chỉ có dấu mốc → ô nuốt phím, giữ kết luận cho các phím sau.
    func testMarkerAloneMeansSwallow() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: true, now: 1)
        XCTAssertFalse(w.swallowed)
        let n = w.keyEnded(.rawText, now: 1)
        XCTAssertNotNil(n)
        XCTAssertTrue(w.probeDue(n!, cacheEmpty: true, composing: false, now: 1.018))
        XCTAssertNil(w.poll(text: nil), "trang chưa báo gì")
        XCTAssertEqual(w.poll(text: marker), .swallow)
        w.probeEnded(answered: true, now: 1.03)
        w.keyBegan(cacheEmpty: true, now: 1.1)
        XCTAssertTrue(w.swallowed)
        XCTAssertNil(w.keyEnded(.chunk, now: 1.1), "đã có bằng chứng: không đặt dấu mốc nữa")
        w.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertTrue(w.swallowed)
    }

    /// Bộ đệm có chữ (kèm hay chưa kèm dấu mốc) → ô giữ chữ.
    func testAnyOtherTextMeansKeeping() {
        for text in ["d", "d" + marker, "xin d" + marker] {
            var w = GeckoSwallowWatch()
            w.keyBegan(cacheEmpty: true, now: 1)
            let n = w.keyEnded(.rawText, now: 1)!
            XCTAssertTrue(w.probeDue(n, cacheEmpty: true, composing: false, now: 1.018))
            XCTAssertEqual(w.poll(text: text), .keeping, text.debugDescription)
            w.probeEnded(answered: true, now: 1.03)
            w.keyBegan(cacheEmpty: false, now: 1.1)
            XCTAssertFalse(w.swallowed)
        }
    }

    /// Tới giờ hẹn mà ô đã có chữ, đang soạn, hay hẹn đã bị thay: không đặt dấu mốc.
    func testProbeNotSentWhenTheFieldChanged() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: true, now: 1)
        let n = w.keyEnded(.rawText, now: 1)!
        XCTAssertFalse(w.probeDue(n, cacheEmpty: false, composing: false, now: 1.018), "trang đã báo ký tự về: ô thường")
        w.keyBegan(cacheEmpty: true, now: 2)
        let m = w.keyEnded(.rawText, now: 2)!
        XCTAssertFalse(w.probeDue(m, cacheEmpty: true, composing: true, now: 2.018))
        w.keyBegan(cacheEmpty: true, now: 3)
        let k = w.keyEnded(.rawText, now: 3)!
        w.keyBegan(cacheEmpty: true, now: 3.01)
        XCTAssertNil(w.keyEnded(.other, now: 3.01), "⏎ / ⇥ / mũi tên: bỏ lần hẹn")
        XCTAssertFalse(w.probeDue(k, cacheEmpty: true, composing: false, now: 3.018))
    }

    /// Ký tự thường gõ tiếp trong lúc chờ không hẹn thêm lần nào; lần hẹn đầu vẫn còn.
    func testOnlyOneProbeArmedAtATime() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: true, now: 1)
        let n = w.keyEnded(.rawText, now: 1)!
        w.keyBegan(cacheEmpty: true, now: 1.01)
        XCTAssertNil(w.keyEnded(.rawText, now: 1.01))
        XCTAssertTrue(w.probeDue(n, cacheEmpty: true, composing: false, now: 1.018))
    }

    /// Bằng chứng hết hiệu lực: bộ đệm có chữ, phím không ra chữ khác ⌫, click / phím bộ gõ không thấy, ngừng gõ lâu.
    func testLatchVoided() {
        func latched() -> GeckoSwallowWatch {
            var w = GeckoSwallowWatch()
            w.keyBegan(cacheEmpty: true, now: 1)
            let n = w.keyEnded(.rawText, now: 1)!
            _ = w.probeDue(n, cacheEmpty: true, composing: false, now: 1.018)
            _ = w.poll(text: GeckoSwallowWatch.marker)
            w.probeEnded(answered: true, now: 1.03)
            w.keyBegan(cacheEmpty: true, now: 1.1)
            XCTAssertTrue(w.swallowed)
            return w
        }
        var a = latched()
        _ = a.keyEnded(.keepsFocus, now: 1.1)
        a.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertTrue(a.swallowed, "⌫ giữ bằng chứng")
        _ = a.keyEnded(.other, now: 1.2)
        a.keyBegan(cacheEmpty: true, now: 1.3)
        XCTAssertFalse(a.swallowed, "⏎: focus có thể đã đổi")

        var b = latched()
        _ = b.keyEnded(.rawText, now: 1.1)
        b.keyBegan(cacheEmpty: false, now: 1.2)
        XCTAssertFalse(b.swallowed, "ô có chữ")
        b.keyBegan(cacheEmpty: true, now: 1.3)
        XCTAssertFalse(b.swallowed, "rỗng lại cũng không tự có lại bằng chứng")

        var c = latched()
        _ = c.keyEnded(.rawText, unseen: true, now: 1.1)
        c.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertFalse(c.swallowed)

        var d = latched()
        _ = d.keyEnded(.rawText, now: 1.1)
        d.keyBegan(cacheEmpty: true, now: 1.1 + GeckoSwallowWatch.idleLimit + 0.1)
        XCTAssertFalse(d.swallowed, "ngừng gõ lâu")
    }

    /// Trang không trả lời dấu mốc kịp: nghỉ một lúc, không soạn rồi huỷ ở từng ký tự.
    func testBackoffAfterTimeout() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: true, now: 1)
        let n = w.keyEnded(.rawText, now: 1)!
        XCTAssertTrue(w.probeDue(n, cacheEmpty: true, composing: false, now: 1.018))
        w.probeEnded(answered: false, now: 1.06)
        w.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertNil(w.keyEnded(.rawText, now: 1.2))
        w.keyBegan(cacheEmpty: true, now: 1.2 + GeckoSwallowWatch.backoff)
        XCTAssertNotNil(w.keyEnded(.rawText, now: 1.2 + GeckoSwallowWatch.backoff))
    }

    /// Phím tới lúc dấu mốc còn đang soạn mà chưa có trả lời: không nghỉ, ký tự thường kế tiếp hẹn lại ngay.
    func testCollisionRearms() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: true, now: 1)
        let n = w.keyEnded(.rawText, now: 1)!
        XCTAssertTrue(w.probeDue(n, cacheEmpty: true, composing: false, now: 1.018))
        XCTAssertNil(w.poll(text: nil))
        w.probeEnded(answered: false, now: 1.022)
        w.keyBeganAfterProbe(verdict: nil, now: 1.022)
        XCTAssertFalse(w.swallowed)
        XCTAssertNotNil(w.keyEnded(.rawText, now: 1.022), "dấu mốc mới nằm 4 ms: chưa nói được trang chậm")
    }
}

/// Một trang trong trình duyệt Gecko như bộ gõ thấy (đo trên Firefox / Zen thật, IME Lab 49487551741 và 49487556456):
/// - bộ đệm chỉ đổi khi trang báo về, `lag` mili giây sau mỗi thay đổi; không có chữ tự đoán;
/// - phím đi thẳng: trang nhận keydown rồi ký tự của phím;
/// - bộ gõ chèn chuỗi KHÔNG kèm vùng thay trong lúc xử lý phím, không có gì đang soạn: Gecko phát từng ký tự của chuỗi như
///   một phím (kể cả ký tự xoá U+007F, nguyên văn);
/// - chèn có vùng thay, hay chèn lúc đang soạn / ngoài phím: đi đường soạn chữ — Gecko lọc mọi ký tự điều khiển;
/// - soạn (dấu mốc): chữ đang soạn nằm trong ô cho tới khi chốt / huỷ.
/// `swallow`: trang kiểu fx.sh — phím thường và chữ chốt được gửi cho ứng dụng trong terminal (ký tự xoá xoá một ký tự), ô
/// nhập không bao giờ giữ gì ngoài chữ đang soạn. Không thì là ô thường giữ chữ.
/// Phần nối bộ theo dõi với phiên gõ làm đúng như `InputController`.
private final class GeckoPage: TextClient {
    let session = Session()
    var options = EngineOptions()
    var swallow: Bool
    /// Bật theo dõi (Zen / Firefox); tắt: đường ô web như 1.15.5.
    var watching = true
    var lag: Double
    /// Ô tự chuyển focus sang ô kế tiếp (rỗng) sau mỗi ký tự; bộ gõ không được gắn lại, chỉ thấy ô của con trỏ đổi chỗ.
    var autoAdvance = false

    private var watch = GeckoSwallowWatch()
    // Trang thật.
    private(set) var units: [UInt16] = []
    private(set) var caret = 0
    private var composition: Range<Int>?
    private(set) var cells: [String] = []
    private(set) var line = ""
    private(set) var lines: [String] = []
    private(set) var shown: [String] = []
    // Bộ đệm phía trình duyệt.
    private var cUnits: [UInt16] = []
    private var cCaret = 0
    private var cMarked = false
    private var cCell = 0
    // Đo.
    private(set) var markers = 0
    private(set) var terminalKeys = 0
    private(set) var collisions = 0
    var now = 30.0
    private var timers: [(at: Double, order: Int, work: () -> Void)] = []
    private var order = 0
    private var inKey = false
    private var plainInKey = ""
    private var rangedInKey = false
    private var caretAtKey = 0
    private var epoch = 0

    init(_ method: InputMethod, swallow: Bool, lag: Double = 0.006) {
        options.method = method
        session.webGuessFree = true
        self.swallow = swallow
        self.lag = lag
    }

    var text: String { String(decoding: units, as: UTF16.self) }

    // MARK: TextClient (thứ phiên gõ gọi)

    /// Bộ đệm như phiên gõ được thấy: GTVInput bỏ dấu mốc khỏi chữ nó đọc cho phiên gõ (trang chậm báo dấu mốc về muộn,
    /// lúc phiên gõ đang đối chiếu bộ đệm với chuỗi của nó).
    private var seen: (units: [UInt16], caret: Int) {
        guard hidesMarker, let i = cUnits.firstIndex(of: 0x200B) else { return (cUnits, cCaret) }
        var u = cUnits
        u.remove(at: i)
        return (u, cCaret > i ? cCaret - 1 : cCaret)
    }
    var hidesMarker = true

    func selectedRange() -> (location: Int, length: Int)? { (seen.caret, 0) }
    func text(location: Int, length: Int) -> String? {
        let units = seen.units
        let lo = max(0, location), hi = min(units.count, location + length)
        guard lo < hi else { return length == 0 ? "" : nil }
        return String(decoding: units[lo..<hi], as: UTF16.self)
    }
    func insertText(_ t: String) {
        if inKey, composition == nil {
            plainInKey += t
            typeAsKeys(t)
        } else {
            commit(t)
        }
    }
    func replaceText(location: Int, length: Int, with t: String) {
        rangedInKey = true
        let clean = Self.sanitized(t)
        if swallow {
            app(clean)
        } else {
            let lo = min(location, units.count), hi = min(location + length, units.count)
            units.replaceSubrange(lo..<hi, with: Array(clean.utf16))
            caret = lo + clean.utf16.count
            changed()
        }
    }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { replaceText(location: location, length: length, with: t) }
    func setMarkedText(_ t: String) { XCTFail("phiên gõ không soạn (gạch chân) ở ô web") }
    func hasMarkedText() -> Bool { false }
    func currentTime() -> Double { now }
    func schedule(after delay: Double, _ work: @escaping () -> Void) {
        order += 1
        timers.append((now + delay, order, work))
    }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        guard watching else { return false }
        if atWordStart { return watch.swallowed ? nil : false }
        return watch.swallowed
    }

    // MARK: Trang

    private static func sanitized(_ t: String) -> String {
        String(String.UnicodeScalarView(t.unicodeScalars.filter { $0 == "\t" || $0 == "\n" || !($0.value < 0x20 || $0.value == 0x7f) }))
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

    /// Trang vừa đổi: `lag` giây sau bộ đệm nhận đúng trạng thái lúc này.
    private func changed() {
        shown.append(text)
        let snapshot = (units, caret, composition != nil, cells.count)
        schedule(after: lag) { [weak self] in
            guard let self else { return }
            (self.cUnits, self.cCaret, self.cMarked, self.cCell) = snapshot
        }
    }

    /// Từng ký tự như một phím.
    private func typeAsKeys(_ t: String) {
        if swallow {
            app(t)
            return
        }
        for u in t.utf16 {
            units.insert(u, at: caret)
            caret += 1
            if autoAdvance {
                cells.append(text)
                units = []
                caret = 0
            }
        }
        changed()
    }

    /// Chốt chữ qua đường soạn (thay phần đang soạn nếu có).
    private func commit(_ t: String) {
        let clean = Self.sanitized(t)
        if let range = composition {
            units.replaceSubrange(range, with: [])
            caret = range.lowerBound
            composition = nil
        }
        if swallow {
            app(clean)
        } else {
            units.insert(contentsOf: Array(clean.utf16), at: caret)
            caret += clean.utf16.count
        }
        changed()
    }

    private func setMarker() {
        markers += 1
        let m = Array(GeckoSwallowWatch.marker.utf16)
        units.insert(contentsOf: m, at: caret)
        composition = caret..<(caret + m.count)
        caret += m.count
        changed()
    }

    private func cancelMarker() {
        guard let range = composition else { return }
        units.replaceSubrange(range, with: [])
        caret = range.lowerBound
        composition = nil
        changed()
    }

    // MARK: Phần nối (như InputController)

    private var cacheEmpty: Bool { cUnits.isEmpty && !cMarked }
    private var head: String? { cUnits.isEmpty ? nil : String(decoding: cUnits.prefix(3), as: UTF16.self) }

    private func tick(to end: Double) {
        while let next = timers.filter({ $0.at <= end }).min(by: { ($0.at, $0.order) < ($1.at, $1.order) }) {
            timers.removeAll { $0.order == next.order }
            now = max(now, next.at)
            next.work()
        }
        now = end
    }

    private func poll(step: Int, epoch: Int) {
        let steps = GeckoSwallowWatch.pollSteps
        schedule(after: steps[step] - (step > 0 ? steps[step - 1] : 0)) { [weak self] in
            guard let self, self.watch.probing, self.epoch == epoch else { return }
            let verdict = self.watch.poll(text: self.head)
            if verdict != nil || step + 1 == steps.count {
                self.cancelMarker()
                self.watch.probeEnded(answered: verdict != nil, now: self.now)
            } else {
                self.poll(step: step + 1, epoch: epoch)
            }
        }
    }

    enum Stroke {
        case char(Character), backspace, enter, tab
    }

    private func key(_ stroke: Stroke, ms: Double) {
        tick(to: now + ms / 1000)
        var style: TerminalStyle?
        var collision = false
        session.webTerminalStrict = watching
        if watching {
            if watch.probing {
                let verdict = watch.poll(text: head)
                cancelMarker()
                watch.probeEnded(answered: verdict != nil, now: now)
                watch.keyBeganAfterProbe(verdict: verdict, now: now)
                collision = true
                collisions += 1
            } else {
                watch.keyBegan(cacheEmpty: cacheEmpty, now: now)
                caretAtKey = cCell
            }
            if watch.swallowed, !session.webTerminal { session.recheckWebTerminal() }
            if !collision, watch.swallowed || session.webTerminal || session.webTerminalIsUndecided { style = .inlineKeyed }
        }
        inKey = true
        plainInKey = ""
        rangedInKey = false
        let handled: Bool
        var typed: String?
        switch stroke {
        case let .char(ch):
            typed = String(ch)
            handled = session.handle(.char(ch), self, options: options, forceMarked: false, legacy: String(ch), web: true,
                                     webTerminalStyle: style)
        case .backspace:
            handled = session.handle(.backspace, self, options: options, forceMarked: false, legacy: "\u{7f}", web: true,
                                     webTerminalStyle: style)
        case .enter:
            handled = session.handle(.char("\r"), self, options: options, forceMarked: false, legacy: "\r", web: true,
                                     webTerminalStyle: style)
        case .tab:
            handled = session.handle(.char("\t"), self, options: options, forceMarked: false, legacy: "\t", web: true,
                                     webTerminalStyle: style)
        }
        inKey = false
        if session.webTerminal { terminalKeys += 1 }
        if !handled {
            if collision {
                // Phím vừa huỷ dấu mốc: Gecko không phát ký tự của nó nữa — bộ gõ tự chốt ký tự; phím không ra chữ thì mất.
                if let typed { commit(typed) }
            } else {
                switch stroke {
                case let .char(ch): typeAsKeys(String(ch))
                case .backspace:
                    if swallow { app("\u{7f}") } else if caret > 0 { units.remove(at: caret - 1); caret -= 1; changed() }
                case .enter:
                    if swallow { app("\r") } else { cells.append(text); units = []; caret = 0; changed() }
                case .tab:
                    if swallow { app("\t") } else { changed() }
                }
            }
        }
        guard watching else { return }
        let kind: GeckoSwallowWatch.KeyKind
        if rangedInKey {
            kind = .keepsFocus
        } else if !plainInKey.isEmpty {
            kind = .chunk
        } else if !handled, typed != nil {
            kind = .rawText
        } else if case .backspace = stroke {
            kind = .keepsFocus
        } else {
            kind = .other
        }
        if let number = watch.keyEnded(kind, now: now) {
            let epoch = self.epoch
            schedule(after: GeckoSwallowWatch.probeDelay) { [weak self] in
                guard let self, self.epoch == epoch else { return }
                guard self.watch.probeDue(number, cacheEmpty: self.cCell == self.caretAtKey && self.cacheEmpty, composing: false,
                                          now: self.now) else { return }
                self.setMarker()
                self.poll(step: 0, epoch: epoch)
            }
        }
    }

    func type(_ keys: String, ms: Double = 90) {
        for k in keys {
            switch k {
            case "⌫": key(.backspace, ms: ms)
            case "⏎": key(.enter, ms: ms)
            case "⇥": key(.tab, ms: ms)
            default: key(.char(k), ms: ms)
            }
        }
    }

    func pause(_ ms: Double) { tick(to: now + ms / 1000) }
    func finish() { tick(to: now + 0.5) }

    /// Focus sang một ô thường đang rỗng mà bộ gõ không được gắn lại, trang không báo gì (ô trước cũng rỗng).
    func silentlyBecomeKeeping() {
        swallow = false
        units = []
        caret = 0
    }
}

/// Gõ vào trang kiểu fx.sh và vào ô thường trong Gecko, qua phiên gõ thật.
final class GeckoWebPageTerminalTests: XCTestCase {
    private func hasControl(_ s: String) -> Bool { s.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7f || $0 == "\u{200B}" } }

    /// Bài nghiệm thu: vừa bấm vào terminal, gõ "d9a38ng ca61p" làm từ đầu tiên.
    func testFirstWordAfterFocus() {
        for method in [(InputMethod.vni, "d9a38ng ca61p "), (.telex, "ddawngr caaps ")] {
            let page = GeckoPage(method.0, swallow: true)
            page.type(method.1)
            page.finish()
            XCTAssertEqual(page.line, "đẳng cấp ", "\(method.0)")
            XCTAssertEqual(page.markers, 1, "một dấu mốc sau ký tự đầu, rồi giữ kết luận")
            XCTAssertTrue(page.shown.allSatisfy { !$0.contains("9") && !$0.contains("w") }, "không phím thô nào hiện ra: \(page.shown)")
        }
    }

    func testSentencesAndLines() {
        let page = GeckoPage(.vni, swallow: true)
        page.type("xin cha2o ca1c ba5n⏎d9a38ng ca61p tuye65t d9o61i⏎a1 nhe1⏎")
        page.finish()
        XCTAssertEqual(page.lines, ["xin chào các bạn", "đẳng cấp tuyệt đối", "á nhé"])
        XCTAssertEqual(page.markers, 3, "⏎ bỏ bằng chứng: mỗi dòng một dấu mốc ở ký tự đầu")
    }

    func testBackspaceRetypeAndPlainText() {
        let page = GeckoPage(.vni, swallow: true)
        page.type("xin chao⌫⌫a2o ba5n ⌫⌫⌫⌫d9i ls -la /tmp 2>&1 ")
        page.finish()
        XCTAssertEqual(page.line, "xin chào đi ls -la /tmp 2>&1 ")
    }

    /// Ngừng gõ lâu rồi gõ tiếp: bằng chứng cũ không dùng, dấu mốc mới ở ký tự đầu — từ đầu sau lúc nghỉ vẫn đúng ngay.
    func testAfterAPause() {
        let page = GeckoPage(.vni, swallow: true)
        page.type("xin cha2o ")
        page.pause(GeckoSwallowWatch.idleLimit * 1000 + 500)
        page.type("d9a38ng ")
        page.finish()
        XCTAssertEqual(page.line, "xin chào đẳng ")
        XCTAssertEqual(page.markers, 2)
    }

    /// Gõ nhanh (30 ms mỗi phím): dấu mốc xong trước phím kế tiếp.
    func testFastTyping() {
        let page = GeckoPage(.vni, swallow: true, lag: 0.003)
        page.type("xin d9a38ng ca61p tuye65t d9o61i ", ms: 30)
        page.finish()
        XCTAssertEqual(page.line, "xin đẳng cấp tuyệt đối ")
    }

    /// Phím tới lúc dấu mốc còn đang soạn (trang trả lời chậm hơn nhịp gõ): không mất ký tự nào; có bằng chứng rồi thì các
    /// từ sau đúng.
    func testKeyArrivesWhileMarkerIsPending() {
        let page = GeckoPage(.vni, swallow: true, lag: 0.009)
        page.type("xin ", ms: 24)
        XCTAssertTrue(page.collisions > 0, "bài này phải có phím tới lúc dấu mốc còn đó")
        page.type("cha2o d9a38ng ", ms: 90)
        page.finish()
        XCTAssertEqual(page.line, "xin chào đẳng ")
    }

    /// Ô thường của Gecko, trang báo về kịp: không dấu mốc nào, chữ trên trang giống hệt khi không theo dõi, từng bước.
    func testKeepingFieldsUntouched() {
        let scripts: [(InputMethod, String)] = [
            (.vni, "d9a38ng ca61p tuye65t d9o61i "), (.vni, "a1 o6ng u7o71c "), (.vni, "xin cha2o ca1c ba5n "),
            (.vni, "tie61ng⌫⌫⌫e61ng vie65t⌫t "), (.vni, "o6 a1 u7 d9 "), (.telex, "xin chaof tieengs vieetj dduwowcj "),
            (.vni, "d9i⏎d9a6u⏎"), (.telex, "uwowcs gif ddaay w ww "),
        ]
        for (method, keys) in scripts {
            for lag in [0.002, 0.006, 0.012] {
                for ms in [35.0, 90] {
                    func run(_ watching: Bool) -> GeckoPage {
                        let page = GeckoPage(method, swallow: false, lag: lag)
                        page.watching = watching
                        page.type(keys, ms: ms)
                        page.finish()
                        return page
                    }
                    let plain = run(false), watched = run(true)
                    let label = "\(keys.debugDescription) \(method), trễ \(lag * 1000) ms, \(ms) ms mỗi phím"
                    XCTAssertEqual(watched.shown, plain.shown, label)
                    XCTAssertEqual(watched.cells, plain.cells, label)
                    XCTAssertEqual(watched.markers, 0, label)
                    XCTAssertEqual(watched.terminalKeys, 0, label)
                    XCTAssertFalse(hasControl(watched.text), label)
                }
            }
        }
    }

    /// Ô thường mà trang CHẬM (báo về sau 60–200 ms): có thể có một lần dấu mốc ở từ đầu, kết luận không bao giờ là "nuốt
    /// phím" — không phím nào đi đường terminal, không ký tự điều khiển / ký tự không bề rộng nào nằm lại, và chữ cuối cùng
    /// giống hệt khi không theo dõi.
    func testSlowKeepingFieldNeverTypedTerminalStyle() {
        for lag in [0.03, 0.06, 0.12, 0.2] {
            for ms in [35.0, 90, 160] {
                for keys in ["d9a38ng ca61p ", "xin cha2o d9a38ng ", "a1 o6 "] {
                    func run(_ watching: Bool) -> GeckoPage {
                        let page = GeckoPage(.vni, swallow: false, lag: lag)
                        page.watching = watching
                        page.type(keys, ms: ms)
                        page.finish()
                        return page
                    }
                    let plain = run(false), watched = run(true)
                    let label = "\(keys.debugDescription) trễ \(lag * 1000) ms, \(ms) ms mỗi phím"
                    XCTAssertEqual(watched.terminalKeys, 0, label)
                    XCTAssertFalse(hasControl(watched.text), "\(label): \(watched.text.debugDescription)")
                    XCTAssertEqual(watched.text, plain.text, label)
                    XCTAssertTrue(watched.markers <= 1, "\(label): \(watched.markers) dấu mốc")
                }
            }
        }
    }

    /// Ô nhập từng ký tự tự chuyển focus sang ô kế tiếp (mã xác nhận, ô chữ): mỗi ô mới đều rỗng, ký tự vừa gõ nằm ở ô
    /// trước. Ô của con trỏ đã đổi chỗ nên không dấu mốc nào được đặt — không bao giờ kết luận "nuốt phím".
    func testAutoAdvanceCellsAreNotSwallowFields() {
        func run(_ watching: Bool) -> GeckoPage {
            let page = GeckoPage(.telex, swallow: false)
            page.autoAdvance = true
            page.watching = watching
            page.type("aaddoo abc")
            page.finish()
            return page
        }
        let plain = run(false), watched = run(true)
        XCTAssertEqual(watched.cells, plain.cells)
        XCTAssertEqual(watched.markers, 0)
        XCTAssertEqual(watched.terminalKeys, 0)
        XCTAssertFalse(watched.cells.contains { hasControl($0) }, "\(watched.cells)")
    }

    /// Đang ở terminal có bằng chứng, focus lặng lẽ sang một ô thường đang rỗng (bộ gõ không được gắn lại): ký tự đầu gõ vào
    /// đó được trang báo về — bằng chứng hết hiệu lực trước lần sửa đầu, không ký tự xoá nào vào ô thường.
    func testSilentFocusMoveToEmptyKeepingField() {
        let page = GeckoPage(.vni, swallow: true)
        page.type("xin cha2o")
        XCTAssertEqual(page.line, "xin chào")
        page.silentlyBecomeKeeping()
        page.type(" d9a38ng ca61p ")
        page.finish()
        XCTAssertEqual(page.text, " đẳng cấp ")
        XCTAssertFalse(hasControl(page.text))
    }

    /// Đối chứng: không theo dõi (1.15.5) thì trang kiểu fx.sh nhận phím thô.
    func testControlWithoutWatch() {
        let page = GeckoPage(.vni, swallow: true)
        page.watching = false
        page.type("d9a38ng ")
        page.finish()
        XCTAssertNotEqual(page.line, "đẳng ")
    }
}
