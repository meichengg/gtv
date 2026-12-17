import Foundation
import XCTest
@testable import VietEngine

/// Bộ theo dõi ô nuốt phím của Gecko, từng bước.
final class GeckoSwallowWatchTests: XCTestCase {
    private let marker = GeckoSwallowWatch.marker

    /// Tới lúc dấu mốc đã được đặt (lần thử kế tiếp).
    private func probing(_ w: inout GeckoSwallowWatch, at now: Double) -> Double? {
        w.keyBegan(cacheEmpty: true, now: now)
        guard let probe = w.keyEnded(.rawText, now: now) else { return nil }
        return w.probeDue(probe.number, cacheEmpty: true, composing: false)
    }

    /// Ô rỗng + một ký tự thường → dấu mốc; huỷ rồi thấy đúng dấu mốc ở đầu ô → ô nuốt phím, giữ kết luận cho các phím sau.
    func testMarkerAtHeadAfterCancelMeansSwallow() {
        var w = GeckoSwallowWatch()
        XCTAssertEqual(probing(&w, at: 1), GeckoSwallowWatch.dwell[0])
        XCTAssertFalse(w.swallowed)
        XCTAssertNil(w.read(first: marker), "đang soạn: ký tự đầu ô là chuỗi trình duyệt tự nhớ, không phải bằng chứng")
        w.markerCancelled()
        XCTAssertNil(w.read(first: nil), "trang chưa báo gì")
        XCTAssertNil(w.read(first: ""))
        XCTAssertEqual(w.read(first: marker), .swallow)
        XCTAssertFalse(w.reading)
        w.keyBegan(cacheEmpty: true, now: 1.1)
        XCTAssertTrue(w.swallowed)
        XCTAssertNil(w.keyEnded(.chunk, now: 1.1), "đã có bằng chứng: không đặt dấu mốc nữa")
        w.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertTrue(w.swallowed)
    }

    /// Đầu ô là một chữ khác → ô giữ chữ; ô đó không bị đặt dấu mốc nữa cho tới khi focus có thể đã đổi — và cả sau đó, trong
    /// `eagerQuiet` giây, không dấu mốc SỚM nào được đặt (dấu mốc vừa rồi rơi vào một ô thường: trang đang chậm); lần sửa đầu
    /// của một từ gặp ô còn rỗng thì vẫn hẹn được.
    func testAnyOtherTextMeansKeeping() {
        for first in ["d", "x", " "] {
            var w = GeckoSwallowWatch()
            XCTAssertNotNil(probing(&w, at: 1))
            w.markerCancelled()
            XCTAssertEqual(w.read(first: first), .keeping, first.debugDescription)
            w.keyBegan(cacheEmpty: true, now: 1.5)
            XCTAssertFalse(w.swallowed)
            XCTAssertNil(w.keyEnded(.rawText, now: 1.5), "ô giữ chữ: thôi dấu mốc")
            w.focusMayHaveMoved()
            XCTAssertNil(probing(&w, at: 2), "click sang ô khác ngay sau một dấu mốc rơi vào ô thường: chưa đặt dấu mốc sớm")
            w.keyBegan(cacheEmpty: true, now: 2.2)
            XCTAssertNotNil(w.keyEnded(.keepsFocus, asked: true, now: 2.2), "lần sửa đầu của từ gặp ô còn rỗng: hẹn được")
            var later = GeckoSwallowWatch()
            XCTAssertNotNil(probing(&later, at: 1))
            later.markerCancelled()
            XCTAssertEqual(later.read(first: first), .keeping)
            later.keyBegan(cacheEmpty: true, now: 1.5)
            later.focusMayHaveMoved()
            XCTAssertNotNil(probing(&later, at: 1.5 + GeckoSwallowWatch.eagerQuiet + 0.1), "hết thời gian nghỉ: thử lại được")
        }
    }

    /// Tới giờ hẹn mà ô đã có chữ, đang soạn, hay hẹn đã bị thay: không đặt dấu mốc.
    func testProbeNotSentWhenTheFieldChanged() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: true, now: 1)
        let n = w.keyEnded(.rawText, now: 1)!.number
        XCTAssertNil(w.probeDue(n, cacheEmpty: false, composing: false), "trang đã báo ký tự về: ô thường")
        w.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertNil(w.keyEnded(.rawText, now: 1.2), "ô đã cho thấy nó giữ chữ")

        var c = GeckoSwallowWatch()
        c.keyBegan(cacheEmpty: true, now: 2)
        let m = c.keyEnded(.rawText, now: 2)!.number
        XCTAssertNil(c.probeDue(m, cacheEmpty: true, composing: true))

        var o = GeckoSwallowWatch()
        o.keyBegan(cacheEmpty: true, now: 3)
        let k = o.keyEnded(.rawText, now: 3)!.number
        o.keyBegan(cacheEmpty: true, now: 3.01)
        XCTAssertNil(o.keyEnded(.other, now: 3.01), "⏎ / ⇥ / mũi tên: bỏ lần hẹn")
        XCTAssertNil(o.probeDue(k, cacheEmpty: true, composing: false))
    }

    /// Ký tự thường gõ tiếp trong lúc chờ không hẹn thêm lần nào; lần hẹn đầu vẫn còn.
    func testOnlyOneProbeArmedAtATime() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: true, now: 1)
        let n = w.keyEnded(.rawText, now: 1)!.number
        w.keyBegan(cacheEmpty: true, now: 1.01)
        XCTAssertNil(w.keyEnded(.rawText, now: 1.01))
        XCTAssertNotNil(w.probeDue(n, cacheEmpty: true, composing: false))
    }

    /// Bằng chứng hết hiệu lực: bộ đệm có chữ, phím không ra chữ khác ⌫, click / phím bộ gõ không thấy, ngừng gõ lâu.
    func testLatchVoided() {
        func latched() -> GeckoSwallowWatch {
            var w = GeckoSwallowWatch()
            _ = probing(&w, at: 1)
            w.markerCancelled()
            _ = w.read(first: GeckoSwallowWatch.marker)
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

        var e = latched()
        _ = e.keyEnded(.lineEnd, now: 1.1)
        e.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertFalse(e.swallowed, "⏎: bằng chứng cũ không dùng")
    }

    /// Bằng chứng hết chỉ vì ⏎ / ngừng gõ lâu: dấu mốc mới được đặt sớm (`confirmDelay`); có dấu hiệu focus đổi thì chờ đủ
    /// `probeDelay` như ô lạ.
    func testQuickReprobeAfterEnterOrPause() {
        func latched() -> GeckoSwallowWatch {
            var w = GeckoSwallowWatch()
            _ = probing(&w, at: 1)
            w.markerCancelled()
            _ = w.read(first: GeckoSwallowWatch.marker)
            w.keyBegan(cacheEmpty: true, now: 1.1)
            return w
        }
        var fresh = GeckoSwallowWatch()
        fresh.keyBegan(cacheEmpty: true, now: 1)
        XCTAssertEqual(fresh.keyEnded(.rawText, now: 1)?.delay, GeckoSwallowWatch.probeDelay)

        var a = latched()
        _ = a.keyEnded(.lineEnd, now: 1.1)
        a.keyBegan(cacheEmpty: true, now: 1.3)
        XCTAssertEqual(a.keyEnded(.rawText, now: 1.3)?.delay, GeckoSwallowWatch.confirmDelay)

        var b = latched()
        _ = b.keyEnded(.rawText, now: 1.1)
        b.keyBegan(cacheEmpty: true, now: 9)
        XCTAssertEqual(b.keyEnded(.rawText, now: 9)?.delay, GeckoSwallowWatch.confirmDelay, "ngừng gõ lâu")

        var c = latched()
        _ = c.keyEnded(.lineEnd, now: 1.1)
        c.focusMayHaveMoved()
        c.keyBegan(cacheEmpty: true, now: 1.3)
        XCTAssertEqual(c.keyEnded(.rawText, now: 1.3)?.delay, GeckoSwallowWatch.probeDelay, "click / chuột dời chỗ sau ⏎")

        var d = latched()
        _ = d.keyEnded(.other, now: 1.1)
        d.keyBegan(cacheEmpty: true, now: 1.3)
        XCTAssertEqual(d.keyEnded(.rawText, now: 1.3)?.delay, GeckoSwallowWatch.probeDelay, "⇥ / mũi tên")

        var e = latched()
        _ = e.keyEnded(.lineEnd, now: 1.1)
        e.keyBegan(cacheEmpty: false, now: 1.3)
        e.keyBegan(cacheEmpty: true, now: 1.4)
        XCTAssertNil(e.keyEnded(.rawText, now: 1.4), "ô đã cho thấy chữ: ô thường")

        var f = GeckoSwallowWatch()
        f.keyBegan(cacheEmpty: true, now: 1)
        _ = f.keyEnded(.lineEnd, now: 1)
        f.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertEqual(f.keyEnded(.rawText, now: 1.2)?.delay, GeckoSwallowWatch.probeDelay, "⏎ ở ô chưa từng có bằng chứng")
    }

    /// Trang không báo gì sau khi huỷ: không dấu mốc SỚM nào nữa trong `eagerQuiet` giây (trang đang chậm — mỗi dấu mốc là
    /// một lần phím không ra chữ có thể bị nuốt). Lần sửa đầu của một từ gặp ô còn rỗng thì thử lại, dấu mốc nằm lâu hơn;
    /// hết các mức thì nghỉ hẳn `backoff` giây.
    func testInconclusiveRetriesWithLongerDwellThenBacksOff() {
        var w = GeckoSwallowWatch()
        var now = 1.0
        XCTAssertEqual(probing(&w, at: now), GeckoSwallowWatch.dwell[0])
        w.keyBegan(cacheEmpty: true, now: now + 0.01)
        XCTAssertNil(w.keyEnded(.rawText, now: now + 0.01), "dấu mốc còn đó: không hẹn thêm")
        w.markerCancelled()
        XCTAssertNil(w.read(first: nil))
        XCTAssertNil(w.keyEnded(.rawText, now: now + 0.02), "đang đọc lại: không hẹn thêm")
        w.readsEnded(now: now + 0.06)
        XCTAssertFalse(w.reading)
        now += 0.09
        XCTAssertNil(probing(&w, at: now), "vừa lỡ một lần: không đặt dấu mốc sớm nữa")
        // Lần sửa đầu của từ gặp ô còn rỗng: thử lại, lâu hơn.
        w.keyBegan(cacheEmpty: true, now: now + 0.1)
        let asked = w.keyEnded(.keepsFocus, asked: true, now: now + 0.1)
        XCTAssertEqual(asked?.delay, GeckoSwallowWatch.probeDelay)
        XCTAssertEqual(w.probeDue(asked!.number, cacheEmpty: true, composing: false), GeckoSwallowWatch.dwell[1])
        w.markerCancelled()
        XCTAssertNil(w.read(first: nil))
        w.readsEnded(now: now + 0.2)
        w.keyBegan(cacheEmpty: true, now: now + 0.3)
        XCTAssertNil(w.keyEnded(.keepsFocus, asked: true, now: now + 0.3), "đã thử hết: nghỉ")
        w.keyBegan(cacheEmpty: true, now: now + 0.2 + GeckoSwallowWatch.backoff + 0.01)
        XCTAssertNotNil(w.keyEnded(.keepsFocus, asked: true, now: now + 0.2 + GeckoSwallowWatch.backoff + 0.01), "hết thời gian nghỉ")
        XCTAssertNil(probing(&w, at: now + GeckoSwallowWatch.eagerQuiet - 1), "dấu mốc sớm thì vẫn nghỉ")
    }

    /// Phím tới lúc dấu mốc còn đang soạn: GTVInput huỷ nó trong phím và đọc đầu ô ngay.
    func testKeyArrivingWhileTheMarkerIsThere() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(probing(&w, at: 1))
        XCTAssertNil(w.keyBeganDuringProbe(first: nil, now: 1.02), "trang chưa báo dấu mốc")
        XCTAssertFalse(w.probing)
        XCTAssertFalse(w.swallowed)
        XCTAssertTrue(w.reading, "đọc tiếp sau phím")
        XCTAssertNil(w.keyEnded(.rawText, now: 1.02), "đang đọc: chưa hẹn dấu mốc mới")
        XCTAssertEqual(w.read(first: marker), .swallow, "trang báo dấu mốc về ngay sau phím")
        w.keyBegan(cacheEmpty: true, now: 1.1)
        XCTAssertTrue(w.swallowed)

        var s = GeckoSwallowWatch()
        XCTAssertNotNil(probing(&s, at: 1))
        XCTAssertEqual(s.keyBeganDuringProbe(first: marker, now: 1.025), .swallow)
        XCTAssertTrue(s.latched)

        var k = GeckoSwallowWatch()
        XCTAssertNotNil(probing(&k, at: 1))
        XCTAssertEqual(k.keyBeganDuringProbe(first: "d", now: 1.025), .keeping)
        XCTAssertFalse(k.swallowed)
        XCTAssertNil(k.keyEnded(.rawText, now: 1.025))
    }

    /// Phím tới lúc đang đọc lại (dấu mốc đã huỷ): GTVInput đọc thêm một lần ở đầu phím.
    func testReadAtTheNextKey() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(probing(&w, at: 1))
        w.markerCancelled()
        XCTAssertNil(w.read(first: nil))
        XCTAssertEqual(w.read(first: marker), .swallow)
        w.keyBegan(cacheEmpty: true, now: 1.05)
        XCTAssertTrue(w.swallowed)
    }

    /// Bộ gõ rời ô lúc dấu mốc còn đó: không kết luận gì, không còn gì dở dang.
    func testAbandoned() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(probing(&w, at: 1))
        w.abandoned()
        XCTAssertFalse(w.probing)
        XCTAssertNil(w.read(first: marker))
        XCTAssertFalse(w.latched)
    }
}

/// Một trang trong trình duyệt Gecko như bộ gõ thấy (đo trên Firefox / Zen thật — IME Lab 49487551741, 49487556456,
/// 49576467503 — và mã nguồn `TextInputHandler.mm` / `ContentCache.cpp`):
/// - bộ đệm chỉ đổi khi trang báo về, `lag` giây sau mỗi lần trang xử lý xong việc; không có chữ tự đoán cho phím đi thẳng;
/// - trang xử lý mọi thứ theo đúng thứ tự gửi; ở mỗi phím thật nó bận `busy` giây (trình xử lý keydown nặng) rồi mới làm,
///   mọi thứ gửi sau xếp hàng chờ — các việc làm liền nhau chỉ để lại trạng thái cuối trong bộ đệm;
/// - câu hỏi về một vùng dài hơn chữ đang có: không được trả lời;
/// - đang soạn (dấu mốc): vùng nằm trọn trong phần đang soạn được trả lời bằng chuỗi trình duyệt tự nhớ, NGAY, dù trang chưa
///   xử lý gì; vùng khác tính từ chỗ phần đang soạn nằm trong trang theo bộ đệm;
/// - phím đi thẳng: trang nhận keydown rồi ký tự của phím;
/// - bộ gõ chèn chuỗi KHÔNG kèm vùng thay trong lúc xử lý phím, không có gì đang soạn hay vừa soạn trong phím: Gecko phát
///   từng ký tự của chuỗi như một phím (kể cả ký tự xoá U+007F, nguyên văn);
/// - lần đầu bộ gõ đưa chữ vào ô trong một phím (chèn hay thay), Gecko phát keydown của phím với `key` = chính chuỗi đó
///   (`KeyEventState::InitKeyEvent(…, mInsertString)`): trang kiểu fx.sh in phím một ký tự ngay ở keydown, rồi lại nhận chuỗi
///   qua sự kiện input — chuỗi MỘT ký tự ra dòng lệnh HAI lần (IME Lab `g-wterm-off`, Zen / Firefox thật: "dđđaảảẳẳng",
///   "d99a38ng"); chuỗi dài hơn, lần chèn sau của phím, lần chèn ngoài phím: một lần;
/// - chèn có vùng thay, hay chèn lúc đang soạn / ngoài phím: đi đường soạn chữ — Gecko lọc mọi ký tự điều khiển.
/// `swallow`: trang kiểu fx.sh — phím thường và chữ chốt được gửi cho ứng dụng trong terminal (ký tự xoá xoá một ký tự), ô
/// nhập không bao giờ giữ gì ngoài chữ đang soạn. Không thì là ô thường giữ chữ.
/// Phần nối bộ theo dõi với phiên gõ làm đúng như `InputController`.
private final class GeckoPage: TextClient {
    let session = Session()
    var options = EngineOptions()
    var swallow: Bool
    /// Bật theo dõi (Zen); tắt: đường ô web như 1.15.5.
    var watching = true
    var lag: Double
    var busy: Double
    /// Ô tự chuyển focus sang ô kế tiếp (rỗng) sau mỗi ký tự; bộ gõ không được gắn lại, chỉ thấy ô của con trỏ đổi chỗ.
    var autoAdvance = false
    /// Trình duyệt này vừa có bằng chứng ô nuốt phím gần đây (`GeckoSwallowProof` của GTVInput): dấu mốc đặt sớm. Một kết
    /// luận "nuốt phím" bật nó lên (`learns`), như ở GTVInput.
    var eager: Bool
    var learns = true
    /// Gợi ý tự điền kiểu thanh địa chỉ (trang ?ac=1 của IME Lab): sau mỗi lần nhập, nếu từ cuối là phần đầu của một gợi ý
    /// và con trỏ ở cuối ô thì trang điền nốt và bôi đen phần điền thêm.
    var suggestions: [String] = []

    private var watch = GeckoSwallowWatch()
    // Trang thật.
    private(set) var units: [UInt16] = []
    private(set) var caret = 0
    /// Vùng bôi đen ngay sau con trỏ (gợi ý tự điền).
    private(set) var selLen = 0
    private var composition: Range<Int>?
    private var busyUntil = 0.0
    private(set) var cells: [String] = []
    private(set) var line = ""
    private(set) var lines: [String] = []
    private(set) var shown: [String] = []
    // Bộ đệm phía trình duyệt: thứ trang báo về gần nhất.
    private var cUnits: [UInt16] = []
    private var cCaret = 0
    private var cSelLen = 0
    private var cComposition: Int?
    private var cCell = 0
    // Phần đang soạn trình duyệt tự nhớ: chỗ bộ gõ đặt dấu mốc, theo con trỏ bộ đệm lúc đó.
    private var wMarker: Int?
    private var markerEchoUntil = 0.0
    // Đo.
    private(set) var markers = 0
    private(set) var terminalKeys = 0
    private(set) var collisions = 0
    private(set) var verdicts: [GeckoSwallowWatch.Verdict] = []
    /// Số lần trình duyệt trả lời "dấu mốc" bằng chuỗi tự nhớ lúc trang chưa hề báo dấu mốc về.
    private(set) var guessedMarkerReads = 0
    var now = 30.0
    private var timers: [(at: Double, order: Int, work: () -> Void)] = []
    private var order = 0
    private var inKey = false
    private var composedInKey = false
    private var plainInKey = ""
    private var rangedInKey = false
    private var caretAtKey = 0
    private var epoch = 0
    private var keyAt = 0.0
    private var asked = false
    private var sendsInKey = 0
    private var cancelledInKey = false
    /// Số lần phiên gõ thay chữ lúc dấu mốc còn hiện trong bộ đệm (phải là 0).
    private(set) var editsOnStaleCache = 0
    /// Số lần từ đã đi đường ô web được sửa lại trên dòng lệnh khi có bằng chứng (`Session.webFieldSwallows`).
    private(set) var repairs = 0
    /// Số lần hẹn dấu mốc lúc trình duyệt chưa có bằng chứng (sau một lần sửa gặp ô còn rỗng).
    private(set) var lateProbes = 0

    init(_ method: InputMethod, swallow: Bool, lag: Double = 0.006, busy: Double = 0, eager: Bool = true) {
        options.method = method
        session.webGuessFree = true
        self.swallow = swallow
        self.lag = lag
        self.busy = busy
        self.eager = eager
    }

    var text: String { String(decoding: units, as: UTF16.self) }
    /// Chữ người dùng thấy là của mình (như IME Lab chấm trang ?ac=1): bỏ phần gợi ý còn đang bôi đen ở cuối ô.
    var typed: String {
        selLen > 0 && caret + selLen == units.count ? String(decoding: units[..<caret], as: UTF16.self) : text
    }

    // MARK: Trình duyệt trả lời InputMethodKit

    /// `attributedSubstring(from:)` như Gecko trả lời.
    private func imk(_ location: Int, _ length: Int) -> String? {
        guard length > 0 else { return nil }
        var at = location
        if let start = wMarker {
            if location >= start, location + length <= start + 1 {
                if !cUnits.contains(0x200B) { guessedMarkerReads += 1 }
                return GeckoSwallowWatch.marker
            }
            at = (cComposition ?? cCaret) + (location - start)
        }
        guard at >= 0, at + length <= cUnits.count else { return nil }
        return String(decoding: cUnits[at..<(at + length)], as: UTF16.self)
    }

    // MARK: TextClient (thứ phiên gõ gọi)

    /// Bộ đệm như phiên gõ được thấy: GTVInput bỏ dấu mốc khỏi chữ nó đọc cho phiên gõ (trang báo dấu mốc về lúc phiên gõ
    /// đang đối chiếu bộ đệm với chuỗi của nó).
    private var seen: (units: [UInt16], caret: Int) {
        guard let i = cUnits.firstIndex(of: 0x200B) else { return (cUnits, cCaret) }
        var u = cUnits
        u.remove(at: i)
        return (u, cCaret > i ? cCaret - 1 : cCaret)
    }

    /// Như `ClientAdapter.webCacheUnsettled`. (Biến môi trường GTV_NO_HOLD: lượt đối chứng — bỏ việc giữ lần sửa, như 1.15.6.)
    var webCacheUnsettled: Bool {
        if Self.noHold || !watching { return false }
        if watch.probing || cancelledInKey { return true }
        return now - cancelledAt <= 0.08 && cUnits.contains(0x200B)
    }
    private var cancelledAt = -Double.infinity
    private static let noHold = ProcessInfo.processInfo.environment["GTV_NO_HOLD"] != nil

    /// Như `ClientAdapter.dropGeckoMarkerBeforeEdit`.
    private func dropMarkerBeforeEdit() {
        guard watching, watch.probing else { return }
        _ = cancelMarker()
        epoch += 1
        watch.interrupted()
    }

    func selectedRange() -> (location: Int, length: Int)? { (seen.caret, cSelLen) }
    func text(location: Int, length: Int) -> String? {
        let units = seen.units
        guard location >= 0, length >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<(location + length)], as: UTF16.self)
    }
    /// Trang kiểu fx.sh in chuỗi này thêm một lần ở keydown (xem đầu lớp).
    private func printedAtKeydown(_ t: String) -> Bool {
        let first = inKey && sendsInKey == 0 && !composedInKey
        if inKey { sendsInKey += 1 }
        return swallow && first && t.unicodeScalars.count == 1
    }

    func insertText(_ t: String) {
        dropMarkerBeforeEdit()
        let twice = printedAtKeydown(t)
        if inKey, wMarker == nil, !composedInKey {
            plainInKey += t
            deliver { self.typeAsKeys(twice ? t + t : t) }
        } else {
            deliver { self.commit(t) }
        }
    }
    func replaceText(location: Int, length: Int, with t: String) {
        if cUnits.contains(0x200B), now - cancelledAt <= 0.08 { editsOnStaleCache += 1 }
        dropMarkerBeforeEdit()
        let twice = printedAtKeydown(t)
        rangedInKey = true
        let clean = Self.sanitized(t)
        deliver {
            if self.swallow {
                self.app(twice ? clean + clean : clean)
            } else {
                // Trang đặt vùng chọn theo vùng thay rồi chèn chữ: vùng bôi đen cũ (gợi ý) nằm ngoài vùng thay thì ở lại
                // thành chữ thật.
                let lo = min(location, self.units.count), hi = min(location + length, self.units.count)
                self.units.replaceSubrange(lo..<hi, with: Array(clean.utf16))
                self.caret = lo + clean.utf16.count
                self.selLen = 0
                self.suggest()
                self.changed()
            }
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
        let open = watch.swallowed || watch.likely
        if atWordStart { return open || watch.looksEmpty ? nil : false }
        let answer: Bool? = watch.swallowed && !composedInKey ? true : open ? nil : false
        if answer != true, watch.looksEmpty { asked = true }
        return answer
    }

    // MARK: Trang

    private static func sanitized(_ t: String) -> String {
        String(String.UnicodeScalarView(t.unicodeScalars.filter { $0 == "\t" || $0 == "\n" || !($0.value < 0x20 || $0.value == 0x7f) }))
    }

    /// Một sự kiện tới trang: làm ngay nếu trang rảnh, không thì sau khi nó xong việc đang bận. `key`: phím thật — trang
    /// bận `busy` giây rồi mới làm.
    private func deliver(key: Bool = false, _ work: @escaping () -> Void) {
        let at = max(now, busyUntil) + (key ? busy : 0)
        busyUntil = at
        if at <= now {
            work()
        } else {
            order += 1
            timers.append((at, order, work))
        }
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
        shown.append(typed)
        let snapshot = (units, caret, selLen, composition?.lowerBound, cells.count)
        schedule(after: lag) { [weak self] in
            guard let self else { return }
            (self.cUnits, self.cCaret, self.cSelLen, self.cComposition, self.cCell) = snapshot
        }
    }

    /// Chữ sắp vào ô thay vùng đang bôi đen.
    private func dropSelection() {
        guard selLen > 0 else { return }
        units.removeSubrange(caret..<min(caret + selLen, units.count))
        selLen = 0
    }

    /// Trình xử lý `input` của trang có gợi ý tự điền (không chạy ở lần nhập kiểu xoá).
    private func suggest() {
        guard !suggestions.isEmpty, !swallow, selLen == 0, caret == units.count else { return }
        let all = text
        let word = String(all[(all.lastIndex(of: " ").map { all.index(after: $0) } ?? all.startIndex)...])
        guard !word.isEmpty, let hit = suggestions.first(where: { $0.hasPrefix(word) && $0 != word }) else { return }
        let rest = Array(hit.dropFirst(word.count).utf16)
        units.append(contentsOf: rest)
        selLen = rest.count
    }

    /// Từng ký tự như một phím.
    private func typeAsKeys(_ t: String) {
        if swallow {
            app(t)
            return
        }
        dropSelection()
        for u in t.utf16 {
            units.insert(u, at: caret)
            caret += 1
            if autoAdvance {
                cells.append(text)
                units = []
                caret = 0
            }
        }
        suggest()
        changed()
    }

    /// Chốt chữ qua đường soạn (thay phần đang soạn nếu có).
    private func commit(_ t: String) {
        let clean = Self.sanitized(t)
        if let range = composition {
            units.replaceSubrange(range, with: [])
            caret = range.lowerBound
            composition = nil
        } else {
            dropSelection()
        }
        if swallow {
            app(clean)
        } else {
            units.insert(contentsOf: Array(clean.utf16), at: caret)
            caret += clean.utf16.count
            suggest()
        }
        changed()
    }

    private func setMarker() {
        markers += 1
        wMarker = cCaret
        markerEchoUntil = now + 3
        deliver {
            // Phần đang soạn thay vùng đang bôi đen (gợi ý tự điền), như mọi chữ gõ vào.
            self.dropSelection()
            let m = Array(GeckoSwallowWatch.marker.utf16)
            self.units.insert(contentsOf: m, at: self.caret)
            self.composition = self.caret..<(self.caret + m.count)
            self.caret += m.count
            self.changed()
        }
    }

    /// Huỷ dấu mốc rồi đọc ngay ký tự đầu ô (như `InputController.cancelGeckoMarker`).
    private func cancelMarker() -> String? {
        wMarker = nil
        markerEchoUntil = now + 3
        cancelledAt = now
        deliver {
            guard let range = self.composition else { return }
            self.units.replaceSubrange(range, with: [])
            self.caret = range.lowerBound
            self.composition = nil
            // Lần huỷ cũng là một lần nhập với trang (Firefox thật: gợi ý tự điền được điền lại — IME Lab 49998100221).
            if !self.swallow { self.suggest() }
            self.changed()
        }
        return imk(0, 1)
    }

    // MARK: Phần nối (như InputController)

    private var cacheEmpty: Bool {
        guard wMarker == nil else { return false }
        guard let first = imk(0, 1) else { return true }
        return first == GeckoSwallowWatch.marker && now < markerEchoUntil
    }

    private func tick(to end: Double) {
        while let next = timers.filter({ $0.at <= end }).min(by: { ($0.at, $0.order) < ($1.at, $1.order) }) {
            timers.removeAll { $0.order == next.order }
            now = max(now, next.at)
            next.work()
        }
        now = end
    }

    private func note(_ verdict: GeckoSwallowWatch.Verdict) {
        verdicts.append(verdict)
        if verdict == .swallow, learns { eager = true }
    }

    private func read(_ first: String?, step: Int, epoch: Int) {
        if let verdict = watch.read(first: first) {
            note(verdict)
            return
        }
        let steps = GeckoSwallowWatch.readSteps
        guard step < steps.count else {
            watch.readsEnded(now: now)
            return
        }
        schedule(after: steps[step] - (step > 0 ? steps[step - 1] : 0)) { [weak self] in
            guard let self, self.watch.reading, self.epoch == epoch else { return }
            self.read(self.imk(0, 1), step: step + 1, epoch: epoch)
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
        composedInKey = false
        asked = false
        keyAt = now
        if watching {
            if watch.probing {
                if let verdict = watch.keyBeganDuringProbe(first: cancelMarker(), now: now) { note(verdict) }
                if watch.reading { read(nil, step: 0, epoch: epoch) }
                collision = true
                composedInKey = true
                cancelledInKey = true
                collisions += 1
            } else {
                if watch.reading {
                    if let verdict = watch.read(first: imk(0, 1)) { note(verdict) } else { watch.readsEnded(now: now) }
                }
                watch.keyBegan(cacheEmpty: cacheEmpty, now: now)
                caretAtKey = cCell
            }
            inKey = true
            plainInKey = ""
            rangedInKey = false
            sendsInKey = 0
            if watch.swallowed, !collision, session.webWordAwaitsVerdict {
                if session.webFieldSwallows(self, style: .inlineKeyed) { repairs += 1 }
            } else if !watch.swallowed, !watch.likely, !watch.looksEmpty, !collision {
                session.webFieldKeeps()
            }
            let open = watch.swallowed || watch.likely || watch.looksEmpty
            if open, !session.webTerminal { session.recheckWebTerminal() }
            if open || session.webTerminal || session.webTerminalIsUndecided, !(collision && session.webTerminal) {
                style = .inlineKeyed
            }
        }
        if !watching {
            plainInKey = ""
            rangedInKey = false
            sendsInKey = 0
        }
        inKey = true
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
        cancelledInKey = false
        if session.webTerminal { terminalKeys += 1 }
        if !handled {
            if collision {
                // Phím vừa huỷ dấu mốc: Gecko không phát ký tự của nó nữa — bộ gõ tự chốt ký tự; phím không ra chữ thì mất.
                if let typed { deliver(key: true) { self.commit(typed) } }
            } else {
                deliver(key: true) {
                    switch stroke {
                    case let .char(ch): self.typeAsKeys(String(ch))
                    case .backspace:
                        if self.swallow {
                            self.app("\u{7f}")
                        } else if self.selLen > 0 {
                            self.dropSelection()
                            self.changed()
                        } else if self.caret > 0 {
                            self.units.remove(at: self.caret - 1)
                            self.caret -= 1
                            self.changed()
                        }
                    case .enter:
                        if self.swallow {
                            self.app("\r")
                        } else {
                            self.cells.append(self.typed)
                            self.units = []
                            self.caret = 0
                            self.selLen = 0
                            self.changed()
                        }
                    case .tab:
                        if self.swallow { self.app("\t") } else { self.changed() }
                    }
                }
            }
        }
        guard watching else { return }
        let kind: GeckoSwallowWatch.KeyKind
        let sent = rangedInKey || !plainInKey.isEmpty
        let asked = self.asked || (sent && !session.webTerminal && watch.looksEmpty)
        if rangedInKey {
            kind = .keepsFocus
        } else if !plainInKey.isEmpty {
            kind = session.webTerminal ? .chunk : .keepsFocus
        } else if typed != nil {
            kind = handled ? .keepsFocus : .rawText
        } else if case .backspace = stroke {
            kind = .keepsFocus
        } else if case .enter = stroke, !handled {
            kind = .lineEnd
        } else {
            kind = .other
        }
        if let probe = watch.keyEnded(kind, eager: eager, asked: asked, now: now) {
            lateProbes += eager ? 0 : 1
            let epoch = self.epoch
            schedule(after: probe.delay) { [weak self] in
                guard let self, self.epoch == epoch else { return }
                guard let dwell = self.watch.probeDue(probe.number, cacheEmpty: self.cCell == self.caretAtKey && self.cacheEmpty,
                                                      composing: false) else { return }
                self.setMarker()
                self.schedule(after: dwell) { [weak self] in
                    guard let self, self.watch.probing, self.epoch == epoch else { return }
                    let first = self.cancelMarker()
                    self.watch.markerCancelled()
                    self.read(first, step: 0, epoch: epoch)
                }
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

    /// Focus sang textarea ẩn của một terminal trong trang (rỗng) mà bộ gõ không được gắn lại; ô trước đang rỗng.
    func silentlyBecomeSwallowing() {
        swallow = true
        units = []
        caret = 0
        selLen = 0
        line = ""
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

    /// Ô thường mà trang CHẬM (báo về sau 30–200 ms): có thể có dấu mốc ở mấy ký tự đầu (nhiều nhất ba lần, rồi nghỉ), kết
    /// luận không bao giờ là "nuốt phím" — không phím nào đi đường terminal, không ký tự điều khiển / ký tự không bề rộng
    /// nào nằm lại, và chữ cuối cùng giống hệt khi không theo dõi.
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
                    XCTAssertTrue(watched.markers <= GeckoSwallowWatch.dwell.count, "\(label): \(watched.markers) dấu mốc")
                    XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                }
            }
        }
    }

    /// Ô thường mà trang BẬN ở mỗi phím (trình xử lý keydown nặng — trang "slow" của IME Lab): dấu mốc được đặt lúc trang
    /// chưa xử lý ký tự vừa gõ, và trong lúc đó trình duyệt trả lời "đầu ô là dấu mốc" bằng chuỗi nó tự nhớ. Bản đầu của bộ
    /// theo dõi đọc câu trả lời ấy và kết luận nhầm (IME Lab 49492805182: ký tự xoá vào ô thường). Giờ chỉ đọc sau khi huỷ:
    /// không bao giờ "nuốt phím", chữ giống hệt khi không theo dõi.
    func testBusyKeepingPageNeverTypedTerminalStyle() {
        for busy in [0.03, 0.06, 0.1, 0.2] {
            for ms in [60.0, 90, 160] {
                for keys in ["d9a38ng ca61p ", "xin cha2o d9a38ng ", "a1 o6 ", "d9i⏎d9a6u "] {
                    func run(_ watching: Bool) -> GeckoPage {
                        let page = GeckoPage(.vni, swallow: false, lag: 0.004, busy: busy)
                        page.watching = watching
                        page.type(keys, ms: ms)
                        page.finish()
                        page.pause(busy * 1000 * Double(keys.count))
                        return page
                    }
                    let plain = run(false), watched = run(true)
                    let label = "\(keys.debugDescription) bận \(busy * 1000) ms mỗi phím, \(ms) ms mỗi phím"
                    XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                    XCTAssertEqual(watched.terminalKeys, 0, label)
                    XCTAssertEqual(watched.guessedMarkerReads, 0, "\(label): không được đọc đầu ô lúc đang soạn")
                    XCTAssertFalse(hasControl(watched.text), "\(label): \(watched.text.debugDescription)")
                    XCTAssertEqual(watched.text, plain.text, label)
                    XCTAssertEqual(watched.cells, plain.cells, label)
                }
            }
        }
    }

    /// Trang kiểu fx.sh mà CHẬM (bận 40 ms ở mỗi phím): lần thử đầu trang xử lý dấu mốc và lần huỷ liền nhau, không báo gì —
    /// chưa kết luận, không đoán. Ký tự thường kế tiếp thử lại với dấu mốc nằm lâu hơn thì thấy; từ đó gõ kiểu terminal.
    func testSlowTerminalPageLatchesOnALaterAttempt() {
        let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: 0.04)
        page.type("to6i ")
        page.pause(100)
        XCTAssertEqual(page.verdicts, [.swallow], "\(page.markers) dấu mốc")
        XCTAssertEqual(page.markers, 2, "lần đầu sau \"t\" chưa kết luận, lần hai sau \"o\"")
        XCTAssertEqual(page.line, "tôi ", "có bằng chứng trước phím dấu: không phím thô nào ra dòng lệnh")
        page.type("cha2o d9a38ng ")
        page.finish()
        XCTAssertEqual(page.line, "tôi chào đẳng ")
    }

    /// Lần thử đầu lỡ (trang chậm đúng lúc đó) mà phím thứ hai của từ đã là phím dấu: chưa có bằng chứng, từ đó đi đường ô
    /// web như trước (dòng lệnh nhận phím thô) — không ký tự xoá nào được gửi khi chưa chắc. Từ sau đúng.
    func testSlowTerminalPageFirstWordWithEarlyTone() {
        let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: 0.04)
        page.type("d9a38ng ")
        XCTAssertFalse(page.verdicts.contains(.keeping))
        page.type("ca61p ")
        page.finish()
        XCTAssertTrue(page.line.hasSuffix("cấp "), page.line)
    }

    /// Dòng kế tiếp sau ⏎ ở một terminal vừa có bằng chứng, trang chậm đúng lúc lấy bằng chứng mới: lần sửa đầu của từ không
    /// đi đường ô web (rác trên dòng lệnh) mà phím đi nguyên văn; có bằng chứng thì cả từ được sửa lại ở phím kế tiếp.
    func testLineAfterEnterIsRepairedWhenTheProofComesLate() {
        for busy in [0.03, 0.04, 0.05] {
            let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: busy)
            page.type("xin ban be ")
            page.pause(200)
            // (Trang bận từ 40 ms: dấu mốc đầu lỡ, và từ đó không dấu mốc sớm nào nữa — bằng chứng tới sau lần sửa đầu.)
            if busy < 0.04 { XCTAssertTrue(page.verdicts.contains(.swallow), "bận \(busy * 1000) ms") }
            page.type("⏎d9a38ng ca61p ")
            page.pause(300)
            XCTAssertEqual(page.lines, ["xin ban be "], "bận \(busy * 1000) ms")
            XCTAssertEqual(page.line, "đẳng cấp ", "bận \(busy * 1000) ms: \(page.shown.suffix(12))")
        }
    }

    /// Sau ⏎ focus lặng lẽ sang một ô thường đang rỗng (bộ gõ không được gắn lại): ô đó nhận một dấu mốc sớm rồi được kết
    /// luận là ô giữ chữ — không ký tự xoá nào, chữ đúng; trang bận thì phím dấu đầu đi nguyên văn rồi được sửa lại kiểu ô web.
    func testEnterThenSilentFocusMoveToKeepingField() {
        for busy in [0.0, 0.04] {
            let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: busy)
            page.type("xin ban be ")
            page.pause(200)
            page.type("⏎")
            page.pause(100)
            page.silentlyBecomeKeeping()
            page.type("d9a38ng ca61p ")
            page.finish()
            page.pause(600)
            XCTAssertEqual(page.text, "đẳng cấp ", "bận \(busy * 1000) ms")
            XCTAssertFalse(hasControl(page.text))
            XCTAssertTrue(page.verdicts.filter { $0 == .swallow }.count <= 1, "bận \(busy * 1000) ms: nhiều nhất một lần, ở terminal")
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

    // MARK: Dấu mốc ở ô thường không được làm hỏng gì (IME Lab 49998100221)

    private static let suggestions = ["axyz", "tiendo", "toolbar", "tieuhoc"]

    /// Hàng `firefoxac·coarse ac-tone` của IME Lab 49998100221, đúng trình tự trong nhật ký: ô có gợi ý tự điền, trang báo
    /// "a" về chậm hơn 16 ms nên dấu mốc được đặt (thay luôn phần gợi ý đang bôi đen), phím "1" tới lúc dấu mốc còn đang
    /// soạn. Bộ gõ huỷ dấu mốc trong phím đó; trang xử lý lần huỷ thì điền lại gợi ý — bản trước thay "a" bằng "á" ngay,
    /// tính trên bộ đệm chưa có gợi ý ấy, và gợi ý dính lại thành chữ thật ("á xyz"). Giờ lần sửa chờ trang báo.
    func testToneKeyArrivesWhileMarkerIsThereInAFieldWithSuggestions() {
        let page = GeckoPage(.vni, swallow: false, lag: 0.006, busy: 0.012)
        page.suggestions = Self.suggestions
        page.type("a1 ", ms: 30)
        page.finish()
        XCTAssertEqual(page.collisions, 1, "bài này phải có phím tới lúc dấu mốc còn đang soạn")
        XCTAssertEqual(page.typed, "á ", "gợi ý không được dính lại: \(page.text.debugDescription)")
        XCTAssertEqual(page.editsOnStaleCache, 0)
        XCTAssertFalse(hasControl(page.text))
    }

    /// Cùng ô đó, mọi nhịp gõ và độ chậm của trang: chỗ nào không theo dõi ra đúng thì có theo dõi cũng phải ra đúng — kể cả
    /// khi có dấu mốc, phím tới lúc dấu mốc còn đó, hay bộ đệm còn hiện dấu mốc lúc phím dấu tới. Không lần thay chữ nào
    /// được gửi lúc bộ đệm còn hiện dấu mốc.
    func testFieldWithSuggestionsIsNeverWorseThanWithoutTheWatch() {
        var withMarker = 0, withCollision = 0, checked = 0
        for (keys, expect) in [("a1 ", "á "), ("tie61ng ", "tiếng "), ("a1 tie61ng to6i a2 ", "á tiếng tôi à "), ("to6i ", "tôi ")] {
            for busy in [0.0, 0.008, 0.012, 0.02, 0.04] {
                for lag in [0.003, 0.006, 0.012, 0.02] {
                    for ms in [22.0, 30, 38, 50, 80, 130] {
                        func run(_ watching: Bool) -> GeckoPage {
                            let page = GeckoPage(.vni, swallow: false, lag: lag, busy: busy)
                            page.suggestions = Self.suggestions
                            page.watching = watching
                            page.type(keys, ms: ms)
                            page.finish()
                            page.pause(busy * 1000 * Double(keys.count))
                            return page
                        }
                        let plain = run(false), watched = run(true)
                        let label = "\(keys.debugDescription) bận \(busy * 1000) ms, trễ \(lag * 1000) ms, \(ms) ms mỗi phím"
                        if watched.markers > 0 { withMarker += 1 }
                        if watched.collisions > 0 { withCollision += 1 }
                        XCTAssertEqual(watched.editsOnStaleCache, 0, label)
                        XCTAssertFalse(hasControl(watched.text), "\(label): \(watched.text.debugDescription)")
                        XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                        XCTAssertEqual(watched.terminalKeys, 0, label)
                        guard plain.typed == expect else { continue }
                        checked += 1
                        XCTAssertEqual(watched.typed, expect, "\(label) (\(watched.markers) dấu mốc, \(watched.collisions) lần chạm)")
                    }
                }
            }
        }
        XCTAssertTrue(withMarker > 20 && withCollision > 5 && checked > 100,
                      "bài phải có đủ trường hợp có dấu mốc: \(withMarker) có dấu mốc, \(withCollision) chạm phím, \(checked) trường hợp chấm")
    }

    /// Trình duyệt chưa có bằng chứng ô nuốt phím (mặc định của mọi người dùng không gõ ở terminal trong trang): ô thường
    /// không nhận dấu mốc nào, chữ trên trang giống hệt khi không theo dõi, từng bước — kể cả khi trang báo về chậm hơn
    /// 16 ms (mức mà bản 1.15.6 đã đặt dấu mốc): ở đó dấu mốc chờ `unprovenDelay`.
    func testNoMarkerInKeepingFieldsUntilTheBrowserHasShownAWebTerminal() {
        let scripts: [(InputMethod, String)] = [
            (.vni, "d9a38ng ca61p tuye65t d9o61i "), (.vni, "a1 o6ng u7o71c "), (.vni, "xin cha2o ca1c ba5n "),
            (.vni, "tie61ng⌫⌫⌫e61ng vie65t⌫t "), (.vni, "o6 a1 u7 d9 "), (.telex, "xin chaof tieengs vieetj dduwowcj "),
            (.vni, "d9i⏎d9a6u⏎"), (.telex, "uwowcs gif ddaay w ww "), (.vni, "hello world, xin cha2o "),
        ]
        for (method, keys) in scripts {
            for lag in [0.002, 0.006, 0.012, 0.018, 0.022] {
                for ms in [35.0, 60, 90, 160] {
                    func run(_ watching: Bool) -> GeckoPage {
                        let page = GeckoPage(method, swallow: false, lag: lag, eager: false)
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

    /// Chưa có bằng chứng nào, trang CHẬM hay BẬN (chưa báo gì sau `unprovenDelay`): có thể có dấu mốc (nhiều nhất ba lần
    /// rồi nghỉ); chữ cuối cùng giống hệt khi không theo dõi, không ký tự lạ nào, không bao giờ "nuốt phím".
    func testSlowKeepingFieldsWithoutProof() {
        for (lag, busy) in [(0.03, 0.0), (0.06, 0), (0.12, 0), (0.2, 0), (0.004, 0.03), (0.004, 0.06), (0.004, 0.1), (0.004, 0.2)] {
            for ms in [35.0, 60, 90, 160] {
                for keys in ["d9a38ng ca61p ", "xin cha2o d9a38ng ", "a1 o6 ", "d9i⏎d9a6u ", "hello world "] {
                    func run(_ watching: Bool) -> GeckoPage {
                        let page = GeckoPage(.vni, swallow: false, lag: lag, busy: busy, eager: false)
                        page.watching = watching
                        page.type(keys, ms: ms)
                        page.finish()
                        page.pause(busy * 1000 * Double(keys.count) + 600)
                        return page
                    }
                    let plain = run(false), watched = run(true)
                    let label = "\(keys.debugDescription) trễ \(lag * 1000) ms, bận \(busy * 1000) ms, \(ms) ms mỗi phím"
                    XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                    XCTAssertEqual(watched.terminalKeys, 0, label)
                    XCTAssertEqual(watched.editsOnStaleCache, 0, label)
                    XCTAssertFalse(hasControl(watched.text), "\(label): \(watched.text.debugDescription)")
                    XCTAssertEqual(watched.text, plain.text, label)
                    XCTAssertEqual(watched.cells, plain.cells, label)
                    XCTAssertTrue(watched.markers <= GeckoSwallowWatch.dwell.count, "\(label): \(watched.markers) dấu mốc")
                }
            }
        }
    }

    /// Lần đầu gõ ở một terminal vẽ trong trang (trình duyệt chưa có bằng chứng): dấu mốc đi trước phím dấu đầu tiên ở nhịp
    /// gõ thường — từ đầu tiên đúng ngay, kể cả khi gõ xong từ rồi DỪNG ("cha2o", hàng `wterm-user` của IME Lab; lượt
    /// 50013753855, bản chưa có điều này: Firefox ra "cha22o", LibreWolf ra "chaào" cho tới phím kế tiếp).
    func testFirstEverWordInAWebTerminal() {
        let cases: [(InputMethod, String, String, String)] = [
            (.vni, "cha2o", "chào", "d9a38ng ca61p "), (.vni, "d9a38ng ca61p ", "đẳng cấp ", "d9a38ng ca61p "),
            (.telex, "ddawngr caaps ", "đẳng cấp ", "ddawngr caaps "), (.vni, "xin cha2o ", "xin chào ", "d9a38ng ca61p "),
            (.vni, "a1 nhe1 ", "á nhé ", "d9a38ng ca61p "), (.telex, "uwowcs gif ", "ước gì ", "ddawngr caaps "),
        ]
        for (method, keys, want, next) in cases {
            for ms in [90.0, 120, 160] {
                let page = GeckoPage(method, swallow: true, eager: false)
                page.type(keys, ms: ms)
                page.finish()
                let label = "\(keys.debugDescription) \(method), \(ms) ms mỗi phím"
                XCTAssertEqual(page.line, want, "\(label): \(page.shown)")
                XCTAssertEqual(page.markers, 1, label)
                XCTAssertEqual(page.repairs, 0, "\(label): kết luận có trước phím dấu — không có rác nào phải sửa lại")
                XCTAssertTrue(page.shown.allSatisfy { s in !s.contains { $0.isNumber } && !s.contains("dd") && !s.contains("dđ") && !s.contains("w") },
                              "\(label): \(page.shown)")
                XCTAssertTrue(page.eager, label)
                // Dòng kế tiếp: đã có bằng chứng — dấu mốc sớm, không rác, không phím thô nào.
                let before = page.shown.count
                page.type("⏎" + next, ms: ms)
                page.finish()
                XCTAssertEqual(page.line, "đẳng cấp ", label)
                XCTAssertTrue(page.shown[before...].allSatisfy { s in !s.contains { $0.isNumber } && !s.contains("dd") && !s.contains("dđ") && !s.contains("w") },
                              "\(label): \(page.shown[before...])")
            }
        }
    }

    /// Như trên mà phím dấu tới TRƯỚC kết luận (gõ lăn hai phím đầu): lần sửa đầu của từ đi đường ô web như ở ô thường —
    /// dòng lệnh nhận rác đúng như đo trên Zen thật (chữ thay một ký tự ra hai lần) — rồi cả từ được sửa lại ở phím kế tiếp
    /// sau khi có kết luận. Dòng lệnh cuối cùng đúng.
    func testFirstEverWordTypedFasterThanTheVerdict() {
        for (method, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.telex, "ddawngr caaps ", "đẳng cấp "),
                                     (.vni, "a1 nhe1 ", "á nhé ")] {
            for ms in [30.0, 45, 60] {
                let page = GeckoPage(method, swallow: true, eager: false)
                page.type(keys, ms: ms)
                page.finish()
                let label = "\(keys.debugDescription) \(method), \(ms) ms mỗi phím"
                XCTAssertEqual(page.line, want, "\(label): \(page.shown)")
                XCTAssertTrue(page.repairs <= 1, label)
                XCTAssertTrue(page.eager, label)
            }
        }
        // Đúng trình tự rác → sửa lại, ở nhịp mà phím dấu chắc chắn tới trước dấu mốc (30 ms mỗi phím, dấu mốc chờ 40 ms).
        let page = GeckoPage(.vni, swallow: true, eager: false)
        page.type("d9a38ng ca61p ", ms: 30)
        page.finish()
        XCTAssertEqual(page.repairs, 1)
        XCTAssertTrue(page.shown.contains("dđđ"), "\(page.shown)")
    }

    /// Chưa có bằng chứng, từ đầu tiên mà phím ĐẦU đã phải sửa (Telex "w" → "ư"): giới hạn đã biết — terminal nhận gì ở phím
    /// đó thì chưa đo ra quy luật, nên bộ gõ không sửa lại từ ấy (không xoá gì khi không biết dòng lệnh đang có gì). Các từ
    /// sau vẫn đúng, và không ký tự nào đứng trước bị xoá nhầm.
    func testFirstEverWordStartingWithAnEdit() {
        for keys in ["xin w tuw uwowcs ", "w tuw uwowcs "] {
            for ms in [70.0, 110, 160] {
                let page = GeckoPage(.telex, swallow: true, eager: false)
                page.type(keys, ms: ms)
                page.finish()
                let label = "\(keys.debugDescription), \(ms) ms mỗi phím: \(page.shown)"
                XCTAssertTrue(page.line.hasSuffix(" tư ước "), label)
                if keys.hasPrefix("xin") { XCTAssertTrue(page.line.hasPrefix("xin "), label) }
            }
        }
    }

    /// Chưa có bằng chứng, gõ lệnh không dấu ở terminal: một dấu mốc sau ký tự đầu, dòng lệnh không đổi gì.
    func testPlainCommandsInAWebTerminal() {
        let page = GeckoPage(.vni, swallow: true, eager: false)
        page.type("ls -la /tmp⏎git status⏎echo hello world⏎")
        page.finish()
        XCTAssertEqual(page.lines, ["ls -la /tmp", "git status", "echo hello world"])
        XCTAssertTrue(page.eager)
    }

    /// Chưa có bằng chứng, terminal trong trang CHẬM: phím dấu đầu đi nguyên văn; kết luận tới muộn thì từ được sửa ở phím
    /// kế tiếp sau khi có kết luận — dòng lệnh cuối cùng đúng, không rác.
    func testFirstEverWordInASlowWebTerminal() {
        for busy in [0.03, 0.04, 0.05] {
            for ms in [60.0, 90, 160] {
                let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: busy, eager: false)
                page.type("d9a38ng ca61p tuye65t d9o61i ", ms: ms)
                page.pause(400)
                XCTAssertEqual(page.line, "đẳng cấp tuyệt đối ", "bận \(busy * 1000) ms, \(ms) ms mỗi phím: \(page.markers) dấu mốc, \(page.repairs) lần sửa lại, \(page.verdicts)")
            }
        }
    }

    /// Ô chat thường ở trình duyệt đã có bằng chứng (dấu mốc sớm), trang báo chậm hơn 16 ms: tin đầu có thể nhận một dấu
    /// mốc, nhưng sau ⏎ gửi tin ô ấy đã cho thấy chữ — các tin sau không nhận dấu mốc nào nữa (bản 1.15.6: mỗi tin một cái).
    func testChatFieldGetsNoMarkerAfterItHasShownText() {
        for lag in [0.018, 0.025, 0.035, 0.06, 0.08] {
            let page = GeckoPage(.vni, swallow: false, lag: lag)
            page.type("xin cha2o⏎")
            let first = page.markers
            XCTAssertTrue(first <= 1, "trễ \(lag * 1000) ms: \(first) dấu mốc ở tin đầu")
            page.type("d9a38ng ca61p⏎to6i d9i nhe1⏎a1⏎")
            page.pause(GeckoSwallowWatch.idleLimit * 1000 + 500)
            page.type("tie61ng vie65t ")
            page.finish()
            XCTAssertEqual(page.cells, ["xin chào", "đẳng cấp", "tôi đi nhé", "á"], "trễ \(lag * 1000) ms")
            XCTAssertEqual(page.typed, "tiếng việt ", "trễ \(lag * 1000) ms")
            XCTAssertEqual(page.markers, first, "trễ \(lag * 1000) ms: không thêm dấu mốc nào sau khi ô đã cho thấy chữ")
        }
    }

    /// Ô thường vừa cho thấy chữ, ⏎, rồi focus lặng lẽ sang một terminal trong trang (bộ gõ không được gắn lại, không click):
    /// dấu mốc tới muộn hơn, nhưng dòng lệnh vẫn đúng — lần sửa đầu tới trước kết luận thì từ được sửa lại ở phím kế tiếp.
    func testKeepingFieldThenSilentMoveToAWebTerminal() {
        for ms in [45.0, 90, 160] {
            let page = GeckoPage(.vni, swallow: false)
            page.type("xin cha2o⏎", ms: ms)
            page.pause(100)
            page.silentlyBecomeSwallowing()
            page.type("d9a38ng ca61p ", ms: ms)
            page.finish()
            XCTAssertEqual(page.line, "đẳng cấp ", "\(ms) ms mỗi phím: \(page.shown.suffix(10))")
            page.type("⏎tuye65t d9o61i ", ms: ms)
            page.finish()
            XCTAssertEqual(page.line, "tuyệt đối ", "\(ms) ms mỗi phím")
        }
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
