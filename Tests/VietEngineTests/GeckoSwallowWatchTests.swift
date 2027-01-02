import Foundation
import XCTest
@testable import VietEngine

/// Bộ theo dõi ô nuốt phím của Gecko, từng bước.
final class GeckoSwallowWatchTests: XCTestCase {
    /// Một chữ cái đi thẳng vào ô rỗng ở `now` (phím trọn vẹn); trả về thời gian soạn nếu bộ gõ soạn hộ nó.
    private func letter(_ w: inout GeckoSwallowWatch, _ ch: String = "d", eager: Bool = false, asked: Bool = false,
                        at now: Double) -> Double? {
        w.keyBegan(cacheEmpty: true, now: now)
        let dwell = w.probeWanted(ch, eager: eager, asked: asked, now: now)
        w.keyEnded(.rawText, letter: ch.first?.isLetter == true, asked: asked, now: now)
        return dwell
    }

    /// Chữ cái đầu ở chỗ một terminal đã biết được soạn; chốt xong thấy đúng nó một mình trong ô, rồi ô rỗng lại → ô nuốt
    /// phím, giữ kết luận cho các phím sau.
    func testOwnLetterAloneThenEmptyMeansSwallow() {
        var w = GeckoSwallowWatch()
        XCTAssertEqual(letter(&w, eager: true, at: 1), GeckoSwallowWatch.dwell[0])
        XCTAssertTrue(w.probing)
        XCTAssertFalse(w.swallowed)
        XCTAssertNil(w.read(head: "d"), "đang soạn: đầu ô là chuỗi trình duyệt tự nhớ, không phải bằng chứng")
        w.probeCommitted()
        XCTAssertNil(w.read(head: nil), "trang chưa báo gì")
        XCTAssertNil(w.read(head: ""))
        XCTAssertNil(w.read(head: "d"), "trang đã nhận phần soạn, chưa biết nó có ở lại không")
        XCTAssertEqual(w.read(head: ""), .swallow)
        XCTAssertFalse(w.reading)
        w.keyBegan(cacheEmpty: true, now: 1.1)
        XCTAssertTrue(w.swallowed)
        XCTAssertNil(w.probeWanted("a", eager: true, now: 1.1), "đã có bằng chứng: không soạn gì nữa")
        w.keyEnded(.chunk, now: 1.1)
        w.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertTrue(w.swallowed)
    }

    /// Ô rỗng ngay từ lần đọc đầu (chưa từng thấy chữ của mình): không bao giờ là bằng chứng — trang chưa xử lý tới phần
    /// soạn cũng trông như vậy.
    func testNothingReadIsNeverEvidence() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&w, eager: true, at: 1))
        w.probeCommitted()
        for _ in GeckoSwallowWatch.readSteps { XCTAssertNil(w.read(head: nil)) }
        w.readsEnded(now: 1.06)
        XCTAssertFalse(w.reading)
        w.keyBegan(cacheEmpty: true, now: 1.1)
        XCTAssertFalse(w.swallowed, "ô rỗng ở phím kế tiếp mà chưa từng thấy chữ của mình: vẫn chưa nói được gì")
        XCTAssertTrue(w.looksEmpty)
    }

    /// Trong ô có chữ khác (ký tự gõ trước còn nằm lại) → ô giữ chữ; ô đó không bị soạn hộ nữa, và trong `eagerQuiet` giây
    /// không soạn SỚM ở đâu cả (lần dò vừa rồi rơi vào một ô thường: trang đang chậm).
    func testAnyOtherTextMeansKeeping() {
        var w = GeckoSwallowWatch()
        XCTAssertNil(letter(&w, "c", at: 1), "chưa có lý do gì để soạn chữ cái đầu")
        XCTAssertEqual(letter(&w, "h", at: 1.1), GeckoSwallowWatch.dwell[0], "bộ đệm vẫn rỗng 100 ms sau chữ trước: soạn chữ này")
        w.probeCommitted()
        XCTAssertEqual(w.read(head: "ch"), .keeping)
        XCTAssertFalse(w.reading)
        w.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertFalse(w.swallowed)
        XCTAssertFalse(w.looksEmpty, "ô đã cho thấy chữ")
        XCTAssertNil(w.probeWanted("a", eager: true, now: 1.2))
        w.keyEnded(.rawText, now: 1.2)
        // Bộ gõ được gắn lại (focus sang ô khác): lại dò được — nhưng chưa soạn sớm trong `eagerQuiet` giây.
        w.abandoned()
        XCTAssertNil(letter(&w, eager: true, at: 1.3), "vừa có một lần dò rơi vào ô thường: chưa soạn sớm")
        XCTAssertNotNil(letter(&w, "x", at: 1.4), "nhưng bộ đệm rỗng mãi sau một chữ thì vẫn dò")
        w.abandoned()
        XCTAssertNotNil(letter(&w, eager: true, at: 1.3 + GeckoSwallowWatch.eagerQuiet + 0.2), "hết hạn: soạn sớm lại")
        // Một chữ cái trùng chữ đứng trước ("ll"): đầu ô một ký tự giống chữ của mình rồi thành hai ký tự — ô giữ chữ.
        var v = GeckoSwallowWatch()
        XCTAssertNil(letter(&v, "l", at: 5))
        XCTAssertNotNil(letter(&v, "l", at: 5.1))
        v.probeCommitted()
        XCTAssertNil(v.read(head: "l"))
        XCTAssertEqual(v.read(head: "ll"), .keeping)
    }

    /// Chữ của mình còn một mình trong ô tới hết các lần đọc: ô giữ nó, hoặc trang chưa xử lý tới lần chốt. Đầu phím kế tiếp
    /// cho biết: ô có chữ → giữ chữ; ô rỗng (không có dấu hiệu focus đổi) → nuốt phím.
    func testEvidenceAtTheNextKey() {
        for emptyNext in [true, false] {
            var w = GeckoSwallowWatch()
            XCTAssertNotNil(letter(&w, eager: true, at: 1))
            w.probeCommitted()
            for _ in GeckoSwallowWatch.readSteps { XCTAssertNil(w.read(head: "d")) }
            w.readsEnded(now: 1.06)
            XCTAssertEqual(w.keyBegan(cacheEmpty: emptyNext, now: 1.1), emptyNext ? .swallow : nil)
            XCTAssertEqual(w.swallowed, emptyNext)
            XCTAssertEqual(w.looksEmpty, emptyNext)
        }
        // Có click / chuột dời chỗ trước phím kế tiếp: ô rỗng lúc đó không còn nói được gì về chữ cái ấy.
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&w, eager: true, at: 1))
        w.probeCommitted()
        XCTAssertNil(w.read(head: "d"))
        w.readsEnded(now: 1.06)
        w.disturbed()
        XCTAssertNil(w.keyBegan(cacheEmpty: true, now: 1.1))
        XCTAssertFalse(w.swallowed)
        // Ngừng gõ lâu cũng vậy.
        var u = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&u, eager: true, at: 1))
        u.probeCommitted()
        XCTAssertNil(u.read(head: "d"))
        u.readsEnded(now: 1.06)
        XCTAssertNil(u.keyBegan(cacheEmpty: true, now: 1.1 + GeckoSwallowWatch.idleLimit + 1))
        XCTAssertFalse(u.swallowed)
    }

    /// Một chữ cái đi thẳng vào ô rỗng, con trỏ ở đầu ô (`caretAhead: false`), ở chỗ một terminal đã biết: được soạn.
    private func probe(_ w: inout GeckoSwallowWatch, _ ch: String = "d", at now: Double) -> Double? {
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: now)
        let dwell = w.probeWanted(ch, eager: true, now: now)
        w.keyEnded(.rawText, letter: true, now: now)
        return dwell
    }

    /// Bằng chứng bằng CON TRỎ (xem đầu `GeckoSwallowWatch`): lúc bộ gõ chốt, Gecko tự tính con trỏ ra sau chữ vừa chốt; ô
    /// rỗng mà con trỏ còn ở đó là "trang chưa báo gì"; ô vẫn rỗng mà con trỏ về đầu ô là trang đã báo — nó nhận chữ rồi bỏ
    /// chữ đi. Không cần lần nào đọc trúng chữ ấy trong ô.
    func testCaretComingBackToTheStartMeansSwallow() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&w, at: 1))
        w.probeCommitted()
        XCTAssertNil(w.read(head: nil, caretAhead: true), "đã chốt, trang chưa báo gì: con trỏ ở chỗ trình duyệt tự tính")
        XCTAssertNil(w.read(head: nil, caretAhead: true))
        XCTAssertEqual(w.read(head: nil, caretAhead: false), .swallow, "ô vẫn rỗng mà con trỏ về đầu ô: trang đã nhận chữ rồi bỏ nó")
        XCTAssertFalse(w.reading)
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.1)
        XCTAssertTrue(w.swallowed)
        // Thấy chữ của mình rồi ô rỗng mà con trỏ CHƯA kịp về đầu ô (hai lần báo của trang tới cách nhau): vẫn là bằng chứng.
        var v = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&v, at: 1))
        v.probeCommitted()
        XCTAssertNil(v.read(head: "d"))
        XCTAssertEqual(v.read(head: nil, caretAhead: true), .swallow)
    }

    /// Con trỏ ở đầu ô ngay từ lần đọc ĐẦU sau khi chốt (chưa lần nào đọc được chữ của mình, chưa lần nào thấy con trỏ đứng
    /// sau đầu ô): vẫn là bằng chứng — lúc chốt Gecko đã tự đặt con trỏ ra sau chữ, chỉ lần báo của trang mới đưa nó về; trang
    /// báo theo nhịp vẽ nên lần báo ấy có khi tới trước lần đọc đầu (IME Lab 50205313078: 161 / 492 lần dò trên Firefox / Zen /
    /// LibreWolf thật). Không biết con trỏ (`nil`), trình duyệt không khẳng định ô rỗng, hay lần dò bắt đầu lúc con trỏ không
    /// ở đầu ô: không phải bằng chứng.
    func testCaretAtTheStartAfterTheCommitMeansSwallow() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&w, at: 1))
        w.probeCommitted()
        XCTAssertEqual(w.read(head: nil, caretAhead: false), .swallow)
        XCTAssertFalse(w.reading)
        w.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.1)
        XCTAssertTrue(w.swallowed)
        var v = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&v, at: 1))
        v.probeCommitted()
        XCTAssertNil(v.read(head: nil, caretAhead: true))
        XCTAssertNil(v.read(head: nil, caretAhead: nil), "không biết con trỏ ở đâu: chưa nói được gì")
        XCTAssertNil(v.read(head: nil, empty: false, caretAhead: false), "trình duyệt không khẳng định ô rỗng: không phải bằng chứng")
        // Lần dò bắt đầu lúc con trỏ còn ở chỗ tự tính của một lần chốt TRƯỚC (trang chưa báo gì từ đó — nó xử lý phần soạn và
        // lần chốt ấy trong cùng một nhịp): lần chốt này lại đặt con trỏ ra sau chữ, nên con trỏ về đầu ô vẫn là bằng chứng.
        var u = GeckoSwallowWatch()
        u.keyBegan(cacheEmpty: true, caretAhead: true, now: 1)
        XCTAssertTrue(u.looksEmpty, "ô rỗng theo chữ: con trỏ đứng sau đầu ô không làm nó thành ô có chữ")
        XCTAssertNotNil(u.probeWanted("d", eager: true, now: 1))
        u.keyEnded(.rawText, letter: true, now: 1)
        u.probeCommitted()
        XCTAssertNil(u.read(head: nil, caretAhead: true))
        XCTAssertEqual(u.read(head: nil, caretAhead: false), .swallow)
        // Lần dò bắt đầu lúc không biết con trỏ ở đâu: cũng không.
        var n = GeckoSwallowWatch()
        n.keyBegan(cacheEmpty: true, caretAhead: nil, now: 1)
        XCTAssertNotNil(n.probeWanted("d", eager: true, now: 1))
        n.keyEnded(.rawText, letter: true, now: 1)
        n.probeCommitted()
        XCTAssertNil(n.read(head: nil, caretAhead: false))
        // Ô thường mà trang chưa báo gì: sau lần chốt con trỏ đứng SAU đầu ô suốt (chỗ Gecko tự tính), rồi chữ hiện ra — ô
        // giữ chữ, không bao giờ "nuốt phím".
        var k = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&k, at: 1))
        k.probeCommitted()
        for _ in 0..<3 { XCTAssertNil(k.read(head: nil, caretAhead: true)) }
        XCTAssertNil(k.read(head: "d"))
        XCTAssertNil(k.read(head: "d"))
        k.readsEnded(now: 1.06)
        XCTAssertNil(k.keyBegan(cacheEmpty: false, ownAlone: true, now: 1.1))
        XCTAssertFalse(k.swallowed)
    }

    /// Con trỏ còn đứng sau đầu ô tới hết các lần đọc (trang chưa báo gì): đầu phím kế tiếp xem lại — về đầu ô là bằng chứng,
    /// vẫn ở đó thì chưa nói được gì và chữ cái ấy được dò lại. Chỉ khi phím xen giữa là CHỮ CÁI, không click, không quá hạn.
    func testCaretEvidenceAtTheNextKey() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&w, at: 1))
        w.probeCommitted()
        for _ in GeckoSwallowWatch.readSteps { XCTAssertNil(w.read(head: nil, caretAhead: true)) }
        w.readsEnded(now: 1.06)
        XCTAssertEqual(w.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.1), .swallow)
        XCTAssertTrue(w.swallowed)
        // Vẫn đứng sau đầu ô (trang xử lý phần soạn và lần chốt trong cùng một nhịp — không bao giờ báo): ô vẫn là "rỗng,
        // chưa có kết luận", không bị coi là ô có chữ, và chữ cái kế tiếp được dò lại.
        var v = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&v, at: 1))
        v.probeCommitted()
        for _ in GeckoSwallowWatch.readSteps { XCTAssertNil(v.read(head: nil, caretAhead: true)) }
        v.readsEnded(now: 1.06)
        XCTAssertNil(v.keyBegan(cacheEmpty: true, caretAhead: true, now: 1.15))
        XCTAssertFalse(v.swallowed)
        XCTAssertTrue(v.looksEmpty)
        XCTAssertNil(v.probeWanted("a", eager: true, now: 1.15), "vừa lỡ một lần: không soạn SỚM nữa trong `eagerQuiet` giây")
        XCTAssertEqual(v.probeWanted("a", eager: true, asked: true, now: 1.15), GeckoSwallowWatch.dwell[1],
                       "nhưng phiên gõ cần kết luận thì dò lại, để lâu hơn")
        v.keyEnded(.rawText, letter: true, now: 1.15)
        v.probeCommitted()
        XCTAssertNil(v.read(head: "a"))
        XCTAssertEqual(v.read(head: nil, caretAhead: false), .swallow, "lần này đọc trúng chữ của mình rồi ô rỗng lại")
        // Phím xen giữa không phải chữ cái (⌫, dấu cách, phím bộ gõ giữ lại): con trỏ về đầu ô sau đó không còn là bằng chứng.
        for kind in [GeckoSwallowWatch.KeyKind.keepsFocus, .chunk] {
            var u = GeckoSwallowWatch()
            XCTAssertNotNil(probe(&u, at: 1))
            u.probeCommitted()
            XCTAssertNil(u.read(head: nil, caretAhead: true))
            u.readsEnded(now: 1.06)
            XCTAssertNil(u.keyBegan(cacheEmpty: true, caretAhead: true, now: 1.1))
            u.keyEnded(kind, now: 1.1)
            XCTAssertNil(u.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.2))
            XCTAssertFalse(u.swallowed)
        }
        // Quá hạn, hay có click / chuột dời chỗ: cũng không.
        var t = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&t, at: 1))
        t.probeCommitted()
        XCTAssertNil(t.read(head: nil, caretAhead: true))
        t.readsEnded(now: 1.06)
        XCTAssertNil(t.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.06 + GeckoSwallowWatch.pendingFor + 0.1))
        XCTAssertFalse(t.swallowed)
        var c = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&c, at: 1))
        c.probeCommitted()
        XCTAssertNil(c.read(head: nil, caretAhead: true))
        c.readsEnded(now: 1.06)
        c.disturbed(now: 1.08)
        XCTAssertNil(c.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.1))
        XCTAssertFalse(c.swallowed)
    }

    /// Ngay sau một việc có thể làm RỖNG một ô thường (⌫, ⏎, phím không ra chữ, click): lần báo "ô rỗng, con trỏ về đầu ô"
    /// của chính việc đó có thể còn trên đường tới, và ô chat của trang chậm bị xoá sau khi chữ cái kế tiếp đã vào (chữ hiện ra rồi mất như
    /// ở terminal): trong `caretSettle` giây sau đó không dò gì.
    /// Trừ ô vừa có bằng chứng nuốt phím trong chính lần gắn này (dòng lệnh kế tiếp sau ⏎ ở terminal).
    func testNoCaretEvidenceRightAfterAKeyThatCanEmptyAField() {
        for (kind, backspace) in [(GeckoSwallowWatch.KeyKind.keepsFocus, true), (.lineEnd, false), (.other, false)] {
            var w = GeckoSwallowWatch()
            w.keyBegan(cacheEmpty: true, caretAhead: false, now: 1)
            w.keyEnded(kind, emptier: backspace ? true : nil, now: 1)
            XCTAssertNil(probe(&w, at: 1.1), "\(kind)")
            XCTAssertNil(w.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.2))
            XCTAssertFalse(w.swallowed)
            // Đủ lâu sau đó thì dùng được.
            var v = GeckoSwallowWatch()
            v.keyBegan(cacheEmpty: true, caretAhead: false, now: 1)
            v.keyEnded(kind, emptier: backspace ? true : nil, now: 1)
            XCTAssertNotNil(probe(&v, at: 1 + GeckoSwallowWatch.caretSettle + 0.05))
            v.probeCommitted()
            XCTAssertNil(v.read(head: nil, caretAhead: true))
            XCTAssertEqual(v.read(head: nil, caretAhead: false), .swallow, "\(kind)")
        }
        // Phím dấu bộ gõ giữ lại / thay chữ (không phải ⌫) không làm rỗng ô: không chặn. Phím mũi tên cũng vậy.
        for (kind, emptier) in [(GeckoSwallowWatch.KeyKind.keepsFocus, Bool?.none), (.other, false)] {
            var k = GeckoSwallowWatch()
            k.keyBegan(cacheEmpty: true, caretAhead: false, now: 1)
            k.keyEnded(kind, asked: kind == .keepsFocus, emptier: emptier, now: 1)
            XCTAssertNotNil(probe(&k, "a", at: 1.1))
            k.probeCommitted()
            XCTAssertNil(k.read(head: nil, caretAhead: true))
            XCTAssertEqual(k.read(head: nil, caretAhead: false), .swallow, "\(kind)")
        }
        // Terminal vừa có bằng chứng, ⏎, dòng kế tiếp: dùng được ngay.
        var s = GeckoSwallowWatch()
        XCTAssertNotNil(probe(&s, at: 1))
        s.probeCommitted()
        XCTAssertNil(s.read(head: "d"))
        XCTAssertEqual(s.read(head: nil, caretAhead: false), .swallow)
        s.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.2)
        s.keyEnded(.lineEnd, now: 1.2)
        s.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.3)
        XCTAssertFalse(s.swallowed, "⏎ bỏ bằng chứng cũ")
        XCTAssertNotNil(s.probeWanted("x", eager: false, now: 1.3), "ô nhiều phần vẫn là terminal ấy: dò ngay chữ đầu")
        s.keyEnded(.rawText, letter: true, now: 1.3)
        s.probeCommitted()
        XCTAssertNil(s.read(head: nil, caretAhead: true))
        XCTAssertEqual(s.read(head: nil, caretAhead: false), .swallow)
    }

    /// Khi nào chữ cái được soạn hộ: không bao giờ ở chữ đầu của một ô chưa biết gì; chữ sau đó chỉ khi bộ đệm vẫn rỗng từ
    /// `secondKeyGap` giây trở lên; ô đã cho thấy chữ thì không.
    func testWhenALetterIsComposed() {
        var w = GeckoSwallowWatch()
        XCTAssertNil(letter(&w, "x", at: 1))
        XCTAssertNil(letter(&w, "i", at: 1.02), "gõ lăn: 20 ms sau chữ trước, ô thường cũng chưa kịp báo")
        XCTAssertNil(letter(&w, "n", at: 1.05), "vẫn gõ lăn (30 ms sau phím trước): phím kế tiếp nhiều phần tới lúc còn đang soạn")
        XCTAssertNotNil(letter(&w, "h", at: 1.12), "bộ đệm vẫn rỗng từ chữ đầu, và phím này không tới sát phím trước")
        // Dấu cách không bao giờ được soạn hộ, trừ khi đang cần kết luận cho một từ vừa sửa ở ô còn rỗng.
        var sp = GeckoSwallowWatch()
        XCTAssertNil(letter(&sp, "x", at: 1))
        XCTAssertNil(letter(&sp, " ", eager: true, at: 1.2))
        sp.keyBegan(cacheEmpty: true, now: 1.3)
        sp.keyEnded(.keepsFocus, asked: true, now: 1.3)
        XCTAssertNotNil(letter(&sp, " ", at: 1.4))
        // Ô có chữ ở phím thứ hai: ô thường — không soạn gì, kể cả ở chỗ một terminal đã biết.
        var k = GeckoSwallowWatch()
        XCTAssertNil(letter(&k, "x", at: 1))
        k.keyBegan(cacheEmpty: false, now: 1.1)
        XCTAssertNil(k.probeWanted("i", eager: true, now: 1.1))
        k.keyEnded(.rawText, now: 1.1)
        k.keyBegan(cacheEmpty: true, now: 1.2)            // ⌥⌫ đã xoá hết: ô rỗng lại
        XCTAssertNil(k.probeWanted("a", eager: true, now: 1.2), "ô đã cho thấy chữ: không dò nữa cho tới khi bộ gõ được gắn lại")
        // ⌫ / lần thay chữ giữa chừng: "bộ đệm rỗng sau một chữ đi thẳng" không còn nói được gì.
        var b = GeckoSwallowWatch()
        XCTAssertNil(letter(&b, "x", at: 1))
        b.keyBegan(cacheEmpty: true, now: 1.1)
        b.keyEnded(.keepsFocus, now: 1.1)
        XCTAssertNil(letter(&b, "y", at: 1.2))
        XCTAssertNotNil(letter(&b, "z", at: 1.3))
    }

    /// Bằng chứng thôi dùng khi: bộ đệm có chữ, ⏎, phím không ra chữ, click / chuột dời chỗ, ngừng gõ lâu. Trừ trường hợp
    /// đầu, ô còn là "nhiều phần vẫn là terminal": chữ cái kế tiếp được soạn ngay để lấy bằng chứng mới.
    func testLatchVoided() {
        func latched() -> GeckoSwallowWatch {
            var w = GeckoSwallowWatch()
            _ = letter(&w, eager: true, at: 1)
            w.probeCommitted()
            _ = w.read(head: "d")
            XCTAssertEqual(w.read(head: ""), .swallow)
            w.keyBegan(cacheEmpty: true, now: 1.1)
            XCTAssertTrue(w.swallowed)
            return w
        }
        var w = latched()
        w.keyEnded(.chunk, now: 1.1)
        w.keyBegan(cacheEmpty: false, now: 1.2)
        XCTAssertFalse(w.swallowed, "bộ đệm có chữ: ô giữ chữ")
        XCTAssertFalse(w.likely)
        w.keyEnded(.rawText, now: 1.2)
        w.keyBegan(cacheEmpty: true, now: 1.3)
        XCTAssertNil(w.probeWanted("a", eager: true, now: 1.3))

        for kind in [GeckoSwallowWatch.KeyKind.lineEnd, .other] {
            w = latched()
            w.keyEnded(kind, now: 1.1)
            w.keyBegan(cacheEmpty: true, now: 1.2)
            XCTAssertFalse(w.swallowed, "\(kind)")
            XCTAssertTrue(w.likely, "\(kind): nhiều phần vẫn là terminal ấy")
            XCTAssertNotNil(w.probeWanted("a", eager: false, now: 1.2), "\(kind): chữ cái đầu lấy bằng chứng mới")
        }

        w = latched()
        w.keyEnded(.chunk, now: 1.1)
        w.disturbed()                                   // click / chuột dời chỗ, bộ gõ không bị gắn lại
        w.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertFalse(w.swallowed)
        XCTAssertTrue(w.likely)
        XCTAssertNotNil(w.probeWanted("a", eager: false, now: 1.2))

        w = latched()
        w.keyEnded(.chunk, now: 1.1)
        w.keyBegan(cacheEmpty: true, now: 1.1 + GeckoSwallowWatch.idleLimit + 1)
        XCTAssertFalse(w.swallowed, "ngừng gõ lâu")
        XCTAssertTrue(w.likely)

        w = latched()
        w.keyEnded(.chunk, now: 1.1)
        w.keyBegan(cacheEmpty: true, now: 1.2)
        w.keyEnded(.keepsFocus, now: 1.2)               // ⌫
        w.keyBegan(cacheEmpty: true, now: 1.3)
        XCTAssertTrue(w.swallowed, "⌫ không làm mất bằng chứng")

        w = latched()
        w.abandoned()                                   // bộ gõ rời ô / được gắn lại: bỏ hết
        w.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertFalse(w.swallowed)
        XCTAssertFalse(w.likely)
        XCTAssertNil(w.probeWanted("a", eager: false, now: 1.2))
    }

    /// Ô thường vừa cho thấy chữ, rồi ⏎ (ô chat sau khi gửi tin): chữ cái đầu của tin sau KHÔNG được soạn hộ, kể cả khi nằm
    /// đúng chỗ một terminal đã biết; bộ đệm rỗng mãi sau chữ đó thì chữ kế tiếp mới được soạn.
    func testCalmFieldAfterEnter() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: false, now: 1)
        w.keyEnded(.rawText, now: 1)
        w.keyBegan(cacheEmpty: false, now: 1.1)
        w.keyEnded(.lineEnd, now: 1.1)
        XCTAssertNil(letter(&w, "x", eager: true, at: 1.3))
        XCTAssertNil(letter(&w, "i", eager: true, at: 1.4), "ô chat có thể đang chờ xoá trắng")
        XCTAssertNotNil(letter(&w, "n", eager: true, at: 1.7))
    }

    /// Chưa kết luận được (trang chưa báo gì): chữ cái kế tiếp thử lại với thời gian soạn dài hơn; hết các mức thì nghỉ.
    /// Thời gian soạn không bao giờ dài tới lúc phím kế tiếp nhiều phần sẽ tới (theo nhịp gõ vừa rồi).
    func testInconclusiveRetriesWithLongerDwellThenBacksOff() {
        var w = GeckoSwallowWatch()
        var now = 1.0
        XCTAssertNil(letter(&w, "a", at: now))
        var q = GeckoSwallowWatch()
        XCTAssertNil(letter(&q, "a", at: 1))
        XCTAssertEqual(letter(&q, "b", at: 1.05), GeckoSwallowWatch.dwell[0], "gõ 50 ms mỗi phím: lần dò đầu 20 ms, chưa tới 60 % nhịp gõ")
        q.probeCommitted()
        q.readsEnded(now: 1.09)
        let second = letter(&q, "c", at: 1.1) ?? 0
        XCTAssertTrue(abs(second - 0.03) < 0.0001, "lần hai: 40 ms bị rút còn 60 % của 50 ms — \(second)")
        for (i, dwell) in GeckoSwallowWatch.dwell.enumerated() {
            now += 0.1
            XCTAssertEqual(letter(&w, "b", at: now), dwell, "lần \(i + 1)")
            w.probeCommitted()
            XCTAssertNil(w.read(head: nil))
            w.readsEnded(now: now + 0.06)
        }
        now += 0.1
        XCTAssertNil(letter(&w, "c", at: now), "đã thử hết các mức: nghỉ")
        now += GeckoSwallowWatch.backoff + 0.1
        XCTAssertEqual(letter(&w, "d", at: now), GeckoSwallowWatch.dwell[0], "hết giờ nghỉ: thử lại từ mức đầu")
    }

    /// Phím tới lúc chữ cái của lần dò còn đang soạn (GTVInput chốt nó ngay trong phím): lần dò bỏ, không kết luận gì, không
    /// tính là một lần lỡ; chữ cái sau đó dò lại.
    func testKeyArrivingWhileTheLetterIsComposing() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&w, eager: true, at: 1))
        XCTAssertNil(w.keyBeganDuringProbe(head: nil, now: 1.01), "trang chưa báo gì: lần dò bỏ")
        XCTAssertFalse(w.probing)
        XCTAssertFalse(w.reading)
        XCTAssertFalse(w.swallowed)
        XCTAssertTrue(w.looksEmpty)
        XCTAssertNil(w.probeWanted("a", eager: false, now: 1.01), "phím vừa chốt chữ đang soạn không dò")
        w.keyEnded(.rawText, now: 1.01)
        XCTAssertEqual(letter(&w, "n", at: 1.1), GeckoSwallowWatch.dwell[0], "không tính là một lần lỡ: vẫn mức đầu")
        // Lúc chốt trong phím, trang đã nhận chữ ấy (đứng một mình trong ô): phím sau cho biết ô có giữ nó không.
        for emptyNext in [true, false] {
            var v = GeckoSwallowWatch()
            XCTAssertNotNil(letter(&v, "x", eager: true, at: 1))
            XCTAssertNil(v.keyBeganDuringProbe(head: "x", now: 1.01))
            v.keyEnded(.rawText, letter: true, now: 1.01)
            XCTAssertEqual(v.keyBegan(cacheEmpty: emptyNext, now: 1.1), emptyNext ? .swallow : nil)
            XCTAssertEqual(v.swallowed, emptyNext)
        }
        // … và trang chưa báo gì sau lần chốt (trong ô vẫn chỉ có chữ ấy): vẫn chờ, không coi là ô giữ chữ.
        var u = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&u, "x", eager: true, at: 1))
        XCTAssertNil(u.keyBeganDuringProbe(head: "x", now: 1.01))
        u.keyEnded(.rawText, letter: true, now: 1.01)
        XCTAssertEqual(u.echoOwn, "x")
        XCTAssertNil(u.keyBegan(cacheEmpty: false, ownAlone: true, now: 1.1))
        XCTAssertTrue(u.looksEmpty)
        u.keyEnded(.rawText, letter: true, now: 1.1)
        XCTAssertEqual(u.keyBegan(cacheEmpty: true, now: 1.2), .swallow)
        // Trong ô có chữ khác lúc chốt: ô giữ chữ.
        var k = GeckoSwallowWatch()
        XCTAssertNil(letter(&k, "c", at: 1))
        XCTAssertNotNil(letter(&k, "h", at: 1.1))
        XCTAssertEqual(k.keyBeganDuringProbe(head: "ch", now: 1.11), .keeping)
        XCTAssertFalse(k.looksEmpty)
    }

    /// Trong lúc chữ cái còn đang soạn mà ô cho thấy thêm chữ khác: ô giữ chữ ngay, không còn gì để đọc sau khi chốt.
    func testOtherTextSeenWhileComposing() {
        var w = GeckoSwallowWatch()
        XCTAssertNil(letter(&w, "c", at: 1))
        XCTAssertNotNil(letter(&w, "h", at: 1.1))
        XCTAssertEqual(w.probeSawOtherText(), .keeping)
        w.probeCommitted()
        XCTAssertFalse(w.reading)
        XCTAssertFalse(w.probing)
        w.keyBegan(cacheEmpty: false, now: 1.2)
        XCTAssertFalse(w.looksEmpty)
        XCTAssertNil(w.probeSawOtherText(), "không có lần dò nào đang chạy")
    }

    /// Phiên gõ tới lần sửa đầu của một từ lúc bộ đệm còn rỗng (chưa có bằng chứng): chữ cái kế tiếp được soạn, dù ô chưa
    /// từng có chữ nào đi thẳng vào.
    func testAskedMakesTheNextLetterProbe() {
        var w = GeckoSwallowWatch()
        w.keyBegan(cacheEmpty: true, now: 1)
        w.keyEnded(.keepsFocus, asked: true, now: 1)
        XCTAssertEqual(letter(&w, "a", at: 1.06), GeckoSwallowWatch.dwell[0])
        // Ngay ở phím hỏi, nếu chính nó là một chữ cái đi thẳng (Telex "dd": chữ "d" thứ hai đi nguyên văn).
        var v = GeckoSwallowWatch()
        XCTAssertNil(letter(&v, "d", at: 1))
        XCTAssertNotNil(letter(&v, "d", asked: true, at: 1.06))
    }

    /// Các chỗ yếu một lượt soát mã độc lập chỉ ra (2026-12-18), mỗi chỗ một bài.
    func testEchoOfTheLastProbeIsNeverTakenForAnythingElse() {
        // 1. Đã có kết luận "nuốt phím" (thấy ô rỗng): nếu sau đó ô lại hiện đúng chữ cái ấy thì đó là CHỮ — ô giữ chữ.
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&w, eager: true, at: 1))
        w.probeCommitted()
        XCTAssertNil(w.read(head: "d"))
        XCTAssertEqual(w.read(head: ""), .swallow)
        XCTAssertNil(w.echoOwn, "đã thấy ô rỗng: chữ cái của lần dò không còn hiện trong bộ đệm")
        w.keyBegan(cacheEmpty: false, ownAlone: true, now: 1.1)
        XCTAssertFalse(w.swallowed, "ô đang có chữ: không gõ kiểu terminal")
        // 2. Chữ cái của lần dò trước có thể còn hiện trong bộ đệm: không dò tiếp (lần dò mới sẽ đọc nhầm nó).
        var v = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&v, eager: true, at: 1))
        v.probeCommitted()
        XCTAssertNil(v.read(head: "d"))
        v.readsEnded(now: 1.06)
        v.keyBegan(cacheEmpty: false, ownAlone: true, now: 1.1)
        v.keyEnded(.keepsFocus, now: 1.1)                                   // ⌫, trang chưa kịp báo
        v.keyBegan(cacheEmpty: false, ownAlone: true, now: 1.2)
        XCTAssertNil(v.probeWanted("d", eager: true, now: 1.2), "bộ đệm còn hiện chữ cái của lần dò trước")
        v.keyEnded(.rawText, letter: true, now: 1.2)
        XCTAssertNil(v.keyBegan(cacheEmpty: true, now: 1.3), "ô rỗng vì ⌫ của người dùng, không phải vì ô nuốt phím")
        XCTAssertFalse(v.swallowed)
        // 3. Phím tới lúc đang soạn, trang chưa báo gì — rồi trang báo chữ cái vừa chốt về (một mình): không phải "ô giữ chữ".
        var u = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&u, eager: true, at: 1))
        XCTAssertNil(u.keyBeganDuringProbe(head: nil, now: 1.01))
        u.keyEnded(.rawText, letter: true, now: 1.01)
        XCTAssertNil(u.keyBegan(cacheEmpty: false, ownAlone: true, now: 1.1))
        XCTAssertTrue(u.looksEmpty)
        var t = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&t, eager: true, at: 1))
        t.interrupted()
        XCTAssertNil(t.keyBegan(cacheEmpty: false, ownAlone: true, now: 1.1))
        XCTAssertTrue(t.looksEmpty)
        // 4. Chữ cái còn một mình trong ô, rồi dấu phẩy / dấu cách làm ô tự xoá trắng (ô nhập thẻ): không phải bằng chứng.
        for delimiter in [",", " "] {
            var k = GeckoSwallowWatch()
            XCTAssertNotNil(letter(&k, "a", eager: true, at: 1))
            k.probeCommitted()
            XCTAssertNil(k.read(head: "a"))
            k.readsEnded(now: 1.06)
            k.keyBegan(cacheEmpty: false, ownAlone: true, now: 1.1)
            k.keyEnded(.rawText, letter: false, now: 1.1)
            XCTAssertNil(k.keyBegan(cacheEmpty: true, now: 1.2), "sau \(delimiter.debugDescription)")
            XCTAssertFalse(k.swallowed)
        }
        //    … và chỉ trong `pendingFor` giây.
        var late = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&late, "a", eager: true, at: 1))
        late.probeCommitted()
        XCTAssertNil(late.read(head: "a"))
        late.readsEnded(now: 1.06)
        XCTAssertNil(late.keyBegan(cacheEmpty: true, now: 1.06 + GeckoSwallowWatch.pendingFor + 0.1))
        XCTAssertFalse(late.swallowed)
        // 5. Trình duyệt không trả lời: không phải "ô rỗng", cũng không phải "ô có chữ".
        var q = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&q, eager: true, at: 1))
        q.probeCommitted()
        XCTAssertNil(q.read(head: "d"))
        XCTAssertNil(q.read(head: nil, empty: false), "không đọc được gì mà bộ đệm không khẳng định ô rỗng")
        XCTAssertTrue(q.reading)
        XCTAssertEqual(q.read(head: nil, empty: true), .swallow)
        q.keyBegan(cacheEmpty: nil, now: 1.1)
        XCTAssertFalse(q.swallowed, "không biết gì ở phím này: không gõ kiểu terminal")
        q.keyEnded(.rawText, letter: true, now: 1.1)
        q.keyBegan(cacheEmpty: true, now: 1.2)
        XCTAssertTrue(q.swallowed, "… nhưng bằng chứng không mất")
        // Hạn "không soạn sớm" còn nguyên sau khi bộ gõ được gắn sang ô khác.
        var r = GeckoSwallowWatch()
        XCTAssertNil(letter(&r, "c", at: 1))
        XCTAssertNotNil(letter(&r, "h", at: 1.1))
        r.probeCommitted()
        XCTAssertEqual(r.read(head: "ch"), .keeping)
        r.reattached()
        XCTAssertNil(letter(&r, eager: true, at: 1.3), "trang chậm thì ô nào của nó cũng chậm")
    }

    /// Bằng chứng CHẮC (chữ dò hiện ra một mình rồi mất, mà chữ gõ trước nó cũng không có ở đó) sống qua ⏎, lúc nghỉ và click: ở Gecko chưa gắn lại bộ gõ thì vẫn là ô ấy. Trang chậm
    /// mà cứ đòi chứng minh lại ở mỗi dòng thì mọi dòng sau ⏎ đầu tiên nằm nguyên phím (fx.sh, 26/12/2026).
    func testSolidProofOutlivesEnter() {
        func proven(earlier: Bool) -> GeckoSwallowWatch {
            var w = GeckoSwallowWatch()
            if earlier { XCTAssertNil(letter(&w, "x", at: 0.8)) }
            XCTAssertNotNil(letter(&w, "i", eager: true, at: 1))
            w.probeCommitted()
            XCTAssertNil(w.read(head: "i"))
            XCTAssertEqual(w.read(head: ""), .swallow)
            w.keyBegan(cacheEmpty: true, now: 1.1); XCTAssertTrue(w.swallowed)
            return w
        }
        for earlier in [true, false] {
            for what in ["⏎", "nghỉ", "click"] {
                var w = proven(earlier: earlier)
                if what == "⏎" { w.keyEnded(.lineEnd, now: 1.1) } else { w.keyEnded(.rawText, letter: true, now: 1.1) }
                if what == "click" { w.disturbed(now: 1.2) }
                w.keyBegan(cacheEmpty: true, now: what == "nghỉ" ? 9 : 1.4)
                XCTAssertEqual(w.swallowed, earlier, "\(what), chữ gõ trước: \(earlier)")
                // Ô hoá ra giữ chữ: hết ngay, và không quay lại sau ⏎.
                w.keyEnded(.rawText, letter: true, now: 1.4)
                w.keyBegan(cacheEmpty: false, now: 9.2); XCTAssertFalse(w.swallowed)
                w.keyEnded(.lineEnd, now: 9.2)
                w.keyBegan(cacheEmpty: true, now: 9.4); XCTAssertFalse(w.swallowed, what)
            }
            var w = proven(earlier: earlier)
            w.keyEnded(.lineEnd, now: 1.1)
            w.reattached()
            w.keyBegan(cacheEmpty: true, now: 1.4); XCTAssertFalse(w.swallowed, "focus sang ô khác")
        }
    }

    /// Con trỏ đang ở chỗ trình duyệt tự tính mà về đầu ô trong khi ô vẫn trống, giữa chừng chỉ có chữ được gõ: trang đã nhận một phần soạn rồi bỏ nó. ⏎, ⌫, click thì không nói lên gì.
    func testCaretReturningWithoutAProbe() {
        for between in ["chữ", "⏎", "click", "⌫"] {
            var w = GeckoSwallowWatch()
            w.keyBegan(cacheEmpty: true, caretAhead: false, now: 1); w.keyEnded(.rawText, letter: true, now: 1)
            w.keyBegan(cacheEmpty: true, caretAhead: true, now: 1.1)
            w.keyEnded(between == "⏎" ? .lineEnd : between == "⌫" ? .keepsFocus : .rawText, letter: between == "chữ", unseen: between == "click", emptier: between == "⏎" || between == "⌫", now: 1.1)
            XCTAssertEqual(w.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.2), between == "chữ" ? .swallow : nil, between)
        }
        var kept = GeckoSwallowWatch()
        kept.keyBegan(cacheEmpty: false, now: 1); kept.keyEnded(.rawText, letter: true, now: 1)
        kept.keyBegan(cacheEmpty: true, caretAhead: true, now: 1.1); kept.keyEnded(.rawText, letter: true, now: 1.1)
        XCTAssertNil(kept.keyBegan(cacheEmpty: true, caretAhead: false, now: 1.2), "ô đã cho thấy chữ")
    }

    /// Trang chậm hơn tay gõ thì không lần dò nào trong lúc gõ kịp thấy gì: tay nghỉ giữa dòng, ở ô đã nhận một lần sửa đúng cả hai khả năng, thì dò lúc ấy — mỗi dòng nhiều nhất ba lần,
    /// lần sau để lâu hơn. Ô nào chỉ cần MỘT dấu hiệu là ô thường (đã cho thấy chữ, vừa có việc làm rỗng ô, con trỏ do trang báo) thì không.
    func testRestProbe() {
        func slow(_ change: (inout GeckoSwallowWatch) -> Void = { _ in }) -> GeckoSwallowWatch {
            var w = GeckoSwallowWatch()
            w.keyBegan(cacheEmpty: true, caretAhead: false, now: 1); w.keyEnded(.rawText, letter: true, now: 1)
            w.keyBegan(cacheEmpty: true, now: 1.1); w.replacedBothWays(at: 0, length: 1, marks: "x\u{7F}\u{7F}", with: "đ"); w.keyEnded(.chunk, now: 1.1)
            XCTAssertNil(w.restProbe(caretAhead: true, now: 1.3), "chưa lần dò nào hụt: không có lý do gì để nghĩ trang chậm")
            w.keyBegan(cacheEmpty: true, caretAhead: true, now: 1.4)
            XCTAssertNotNil(w.probeWanted("a", eager: false, now: 1.4)); w.keyEnded(.rawText, letter: true, now: 1.4)
            w.probeCommitted()
            for _ in GeckoSwallowWatch.readSteps { XCTAssertNil(w.read(head: nil, caretAhead: true)) }
            w.readsEnded(now: 1.45)
            change(&w)
            return w
        }
        var w = slow()
        for (n, dwell) in GeckoSwallowWatch.restDwell.enumerated() {
            XCTAssertEqual(w.restTries, n)
            XCTAssertEqual(w.restProbe(caretAhead: true, now: 1.7 + Double(n)), dwell)
            XCTAssertTrue(w.probing)
            w.probeCommitted()
            XCTAssertNil(w.read(head: nil, caretAhead: true))
            w.readsEnded(now: 1.8 + Double(n))
        }
        XCTAssertNil(w.restProbe(caretAhead: true, now: 5), "ba lần là thôi")
        // Trang nhận ký tự ấy một mình rồi ô rỗng lại: nuốt phím. Có chữ khác: ô giữ chữ.
        w = slow(); XCTAssertNotNil(w.restProbe(caretAhead: true, now: 1.7)); w.probeCommitted()
        XCTAssertEqual(w.read(head: "", caretAhead: false), .swallow)
        w = slow(); XCTAssertNotNil(w.restProbe(caretAhead: true, now: 1.7)); w.probeCommitted()
        XCTAssertNil(w.read(head: GeckoSwallowWatch.blankOwn))
        XCTAssertEqual(w.read(head: ""), .swallow)
        w = slow(); XCTAssertNotNil(w.restProbe(caretAhead: true, now: 1.7)); w.probeCommitted()
        XCTAssertEqual(w.read(head: "đa"), .keeping)
        XCTAssertNil(w.restProbe(caretAhead: true, now: 3))
        for caret in [false, nil] as [Bool?] { w = slow(); XCTAssertNil(w.restProbe(caretAhead: caret, now: 1.7), "\(String(describing: caret))") }
        w = slow { $0.keyBegan(cacheEmpty: false, now: 1.6); $0.keyEnded(.rawText, letter: true, now: 1.6) }
        XCTAssertNil(w.restProbe(caretAhead: true, now: 2), "ô đã cho thấy chữ")
        w = slow { $0.keyBegan(cacheEmpty: true, now: 1.6); $0.keyEnded(.lineEnd, now: 1.6) }
        XCTAssertNil(w.restProbe(caretAhead: true, now: 2), "⏎ có thể vừa làm rỗng một ô chat")
        w = slow { $0.reattached() }
        XCTAssertNil(w.restProbe(caretAhead: true, now: 2), "focus sang ô khác")
    }

    /// Ký tự không bề rộng của phần dọn một lần sửa trước, trang chậm giờ mới báo, là của bộ gõ: không phải chữ ô giữ lại ("đăngẳng" ở fx.sh, trang mất 80 ms mỗi phím).
    func testOwnBlankIsNotKeptText() {
        for blank in ["\u{200B}", "\u{200B}\u{200B}"] {
            var w = GeckoSwallowWatch()
            XCTAssertNotNil(letter(&w, "a", eager: true, at: 1))
            w.probeCommitted()
            XCTAssertNil(w.read(head: blank))
            XCTAssertTrue(w.reading, "đọc tiếp")
            XCTAssertNil(w.read(head: "a"))
            XCTAssertEqual(w.read(head: ""), .swallow)
            var v = GeckoSwallowWatch()
            XCTAssertNotNil(letter(&v, "a", eager: true, at: 1))
            v.probeCommitted()
            XCTAssertNil(v.read(head: blank))
            XCTAssertEqual(v.read(head: "\u{200B}đ"), .keeping, "có chữ đi cùng: ô giữ chữ")
        }
    }

    func testAbandoned() {
        var w = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&w, eager: true, at: 1))
        w.abandoned()
        XCTAssertFalse(w.probing)
        XCTAssertNil(w.read(head: ""))
        w.probeCommitted()
        XCTAssertFalse(w.reading, "lần dò đã bỏ: không còn gì để đọc")
        // Bộ gõ sắp đưa chữ khác vào ô lúc chữ cái còn đang soạn: lần dò bỏ, không tính là một lần lỡ.
        var v = GeckoSwallowWatch()
        XCTAssertNotNil(letter(&v, eager: true, at: 1))
        v.interrupted()
        XCTAssertFalse(v.probing)
        v.keyBegan(cacheEmpty: true, now: 1.1)
        XCTAssertEqual(v.probeWanted("a", eager: true, now: 1.1), GeckoSwallowWatch.dwell[0])
    }
}

/// Một trang trong trình duyệt Gecko như bộ gõ thấy (đo trên Firefox / Zen thật — IME Lab 49487551741, 49487556456,
/// 49576467503 — và mã nguồn `TextInputHandler.mm` / `ContentCache.cpp`):
/// - bộ đệm chỉ đổi khi trang báo về, `lag` giây sau mỗi lần trang xử lý xong việc; không có chữ tự đoán cho phím đi thẳng;
/// - trang xử lý mọi thứ theo đúng thứ tự gửi; ở mỗi phím thật nó bận `busy` giây (trình xử lý keydown nặng) rồi mới làm,
///   mọi thứ gửi sau xếp hàng chờ — các việc làm liền nhau chỉ để lại trạng thái cuối trong bộ đệm;
/// - câu hỏi về một vùng dài hơn chữ đang có: không được trả lời;
/// - đang soạn (chữ cái của lần dò): vùng nằm trọn trong phần đang soạn được trả lời bằng chuỗi trình duyệt tự nhớ, NGAY, dù
///   trang chưa xử lý gì; vùng khác tính từ chỗ phần đang soạn nằm trong trang theo bộ đệm;
/// - phím đi thẳng: trang nhận keydown rồi ký tự của phím; phím bộ gõ soạn hộ: trang nhận phần soạn (trang kiểu fx.sh không
///   in gì ở keydown của phím đang qua bộ gõ), lúc chốt mới nhận chữ;
/// - trang tự kết thúc lần soạn (trình xử lý `input` chuyển focus, viết lại `value`): chữ đang soạn ở lại thành chữ thật —
///   trình duyệt còn đang soạn thì nó đòi bộ gõ chốt, đã chốt rồi thì tiến trình trang tự chốt chuỗi nó đang có
///   (`TextComposition::RequestToCommit`);
/// - bộ gõ chèn chuỗi KHÔNG kèm vùng thay trong lúc xử lý phím, không có gì đang soạn hay vừa soạn trong phím: Gecko phát
///   từng ký tự của chuỗi như một phím (kể cả ký tự xoá U+007F, nguyên văn);
/// - lần đầu bộ gõ đưa chữ vào ô trong một phím (chèn hay thay), Gecko phát keydown của phím với `key` = chính chuỗi đó
///   (`KeyEventState::InitKeyEvent(…, mInsertString)`). Chuỗi MỘT ký tự: trang kiểu fx.sh in nó ngay ở keydown và CHẶN
///   phím — từ đó tới hết phím mọi keypress bị bỏ (`BrowserChild`: keydown bị chặn thì bỏ keypress theo sau). Nên:
///   · lần THAY có vùng một ký tự: trang nhận thêm chữ ấy qua lệnh chèn (sự kiện input) — ra dòng lệnh HAI lần
///     ("dđđaảảẳẳng");
///   · lần CHÈN không vùng thay một ký tự (đi đường keypress): chỉ một lần — lần in ở keydown;
///   · ký tự của chính phím đó, nếu bộ gõ trả phím sau khi đã gửi như vậy (lần sửa còn chờ được gửi ở đầu phím kế tiếp):
///     đi đường keypress — MẤT ("vie65t" ra "vie66t": phím "6" bị giữ, in ở keydown; được chèn lại ở đầu phím "5", in thêm
///     lần nữa; chính "5" mất).
///   Chuỗi dài hơn một ký tự: trang không nhận keydown ấy, chuỗi tới đủ một lần, các lần gửi sau của phím cũng tới. Lần gửi
///   ngoài phím: một lần. (Đối chiếu từng hàng với lượt đối chứng tắt theo dõi trên Firefox / Zen / LibreWolf thật, trang
///   thử kiểu wterm lẫn fx.sh thật — IME Lab 50205357959; bài `testModelMatchesTheRealControlArm`.)
/// - chèn có vùng thay, hay chèn lúc đang soạn / ngoài phím: đi đường soạn chữ — Gecko lọc mọi ký tự điều khiển;
/// - phím bộ gõ GIỮ lại mà không đưa gì vào ô (không chèn, không soạn): Gecko vẫn phát keydown THƯỜNG của phím đó, không kèm
///   keypress (`TextInputHandler::HandleKeyDownEvent`) — ô thường không nhận gì, trang kiểu fx.sh in phím ngay ở keydown
///   (IME Lab 50118193858, hàng `firefoxwterm wterm-user`: phím "2" bị giữ rồi được chèn lại sau ra "cha22o");
/// - lúc bộ gõ CHỐT một lần soạn (chữ cái của lần dò), Gecko tự tính con trỏ = chỗ bắt đầu + độ dài chữ vừa chốt và trả
///   lời bằng số đó (`IMEInputHandler::DispatchCompositionCommitEvent`: "emulate the selection after committing
///   composition") cho tới khi trang báo vùng chọn ĐỔI; trang chỉ báo vùng chọn khi nó khác lần báo trước, và mọi thay đổi
///   trong cùng một nhịp báo chỉ để lại trạng thái cuối. Trang kiểu fx.sh xử lý phần soạn và lần chốt trong cùng một nhịp
///   thì không báo gì: con trỏ tự tính ở lại mãi dù ô rỗng (IME Lab 50118185040, `firefoxwterm`: sel={1, 0} suốt cả trang).
///   Chèn / thay chữ lúc không có gì đang soạn thì không có chuyện đó (Gecko gửi lệnh chèn chữ, vùng chọn nó nhớ vẫn là thứ
///   trang báo lần trước — IME Lab 50118225113: "sel={7, 0}" ngay sau lần thay 7 đơn vị bằng 4).
/// `swallow`: trang kiểu fx.sh — phím thường và chữ chốt được gửi cho ứng dụng trong terminal (ký tự xoá xoá một ký tự), ô
/// nhập không bao giờ giữ gì ngoài chữ đang soạn. Không thì là ô thường giữ chữ.
/// Phần nối bộ theo dõi với phiên gõ làm đúng như `InputController`.
final class GeckoPage: TextClient {
    let session = Session()
    var options = EngineOptions()
    var swallow: Bool
    /// Bật theo dõi; tắt: đường ô web như 1.15.5.
    var watching = true
    var lag: Double
    var busy: Double
    /// Ô tự chuyển focus sang ô kế tiếp (rỗng) ngay khi có chữ vào (ô nhập mã từng ký tự). Mặc định chuyển lặng lẽ (bộ gõ
    /// không được gắn lại — khắt khe hơn Gecko thật); `reattaches`: `lag` giây sau trình duyệt gắn lại bộ gõ, như Gecko thật.
    var autoAdvance = false
    var reattaches = false
    /// Trang viết lại `value` ở mỗi sự kiện nhập (ô tự viết hoa): lần soạn đang có bị kết thúc ngay.
    var uppercases = false
    /// Trình soạn có định dạng: chữ đầu tiên vào thì trang mở một đoạn, và Gecko tính một dấu xuống dòng trước nó (đo ở Zen, IME Lab 52453044774): ngay lúc ấy (Rooster), ở khung hình kế tiếp (Trix), hay ở
    /// keydown của phím sau (CKEditor 4) — trước khi chữ của bộ gõ cho phím ấy tới nơi.
    enum Wrap { case atOnce, later(Double), atKeydown }
    var wraps: Wrap?
    /// Thứ trang đặt trước chữ ấy: dấu xuống dòng của đoạn, hay một ký tự vô hình (Google Sheets: U+FEFF).
    var wrapper: UInt16 = 0x0A
    /// Trang tự bỏ ký tự ấy bằng script ngần này giây sau lần nhập cuối (Google Sheets).
    var tidy: Double?
    private var tidySerial = 0
    private func tidyLater() {
        guard let tidy else { return }
        tidySerial += 1
        let serial = tidySerial
        schedule(after: tidy) { [weak self] in
            guard let self, self.tidySerial == serial, self.units.first == self.wrapper, self.units.count > 1 else { return }
            self.units.removeFirst()
            self.caret = max(0, self.caret - 1)
            self.wraps = nil
            self.changed()
        }
    }
    private func wrapNow() {
        guard wraps != nil, !units.isEmpty, units[0] != wrapper else { return }
        units.insert(wrapper, at: 0)
        caret += 1
        changed()
    }
    private func wrap() {
        defer { tidyLater() }
        guard let wraps, !units.isEmpty, units[0] != wrapper else { return }
        switch wraps {
        case .atOnce:
            units.insert(wrapper, at: 0)
            caret += 1
        case let .later(seconds): schedule(after: seconds) { [weak self] in self?.wrapNow() }
        case .atKeydown: break
        }
    }
    /// CodeMirror 5: chữ thật nằm trong tài liệu của trang; ô nhập ẩn chỉ giữ những gì gõ từ lần cuối nó bị làm trống. Trang tự xử lý ⌫ ngay ở keydown: bỏ ký tự cuối của tài liệu rồi làm trống ô.
    var document: String?
    private var mirrored: [UInt16] = []
    private func mirror() {
        guard var doc = document.map({ Array($0.utf16) }) else { return }
        let same = zip(mirrored, units).prefix { $0 == $1 }.count
        doc.removeLast(min(doc.count, mirrored.count - same))
        document = String(decoding: doc + units[same...], as: UTF16.self)
        mirrored = units
    }
    /// Keydown của ⌫ chỉ được phát khi bộ gõ làm việc đầu tiên trong phím, hay khi nó trả phím về; việc ấy mà là soạn thì trang chỉ thấy "Process" (`replaceHidingKey`).
    private var ownBackspacePending = false
    private func ownKeydown() { if ownBackspacePending { ownBackspacePending = false; deliver { self.ownBackspace() } } }
    func hidesBackspace() -> Bool { inKey }
    func replaceHidingKey(location: Int, length: Int, with t: String) {
        ownBackspacePending = false
        replaceText(location: location, length: length, with: t)
    }
    private func ownBackspace() {
        guard document?.isEmpty == false else { return }
        document?.removeLast()
        (units, caret, mirrored) = ([], 0, [])
        changed()
    }
    /// Chữ người dùng thấy trong trình soạn, và sau mỗi lần đổi.
    var written: String { document ?? (text.utf16.first == wrapper && wraps != nil ? String(decoding: Array(text.utf16).dropFirst(), as: UTF16.self) : text) }
    private(set) var writtenLog: [(at: Double, text: String)] = []
    /// Con trỏ của ô nằm đúng chỗ một terminal vẽ trong trang đã biết (`GeckoTerminalPlaces` của GTVInput). Một kết luận
    /// "nuốt phím" bật nó lên (`learns`), như ở GTVInput.
    var eager: Bool
    var learns = true
    /// Gợi ý tự điền kiểu thanh địa chỉ (trang ?ac=1 của IME Lab): sau mỗi lần nhập, nếu từ cuối là phần đầu của một gợi ý
    /// và con trỏ ở cuối ô thì trang điền nốt và bôi đen phần điền thêm.
    var suggestions: [String] = []
    /// Trong lúc đang soạn, hai ký tự đầu ô đọc được khi ô có thêm chữ khác (`InputController.geckoOtherTextDuringProbe`).
    /// false: không đọc được gì lúc đang soạn — bộ gõ chốt khi hết hạn rồi mới đọc.
    var acks = true
    /// Trang chỉ báo về trình duyệt theo NHỊP VẼ (`IMEContentObserver::IMENotificationSender::Dispatch`: tiến trình trang
    /// xếp lần báo vào `nsRefreshDriver::AddEarlyRunner`): mọi thay đổi trong một nhịp gộp thành một lần báo ở đầu nhịp kế
    /// tiếp, `lag` giây sau thì tới trình duyệt (`frame`: độ dài một nhịp, giây). 0: báo `lag` giây sau mỗi thay đổi (như các bài cũ). `framePhase`: lệch pha
    /// của nhịp so với đồng hồ của bài thử.
    var frame = 0.0
    var framePhase = 0.0
    /// Vị trí con trỏ tới trình duyệt sau chữ ngần này giây (hai lần báo riêng: IME Lab 51582752714, máy chậm: vài chục mili giây).
    var caretLate = 0.0
    /// Lần đọc đầu tiên sau khi chốt chữ cái của lần dò tới trình duyệt chậm ngần này giây (mỗi câu hỏi của InputMethodKit
    /// là một lượt đi-về sang trình duyệt; máy lab: 5–6 ms cho hai câu đầu — IME Lab 50205313078).
    var readCost = 0.0

    private var watch = GeckoSwallowWatch()
    /// In từng phím và những gì bộ theo dõi thấy (chỉ để soi một trường hợp).
    var debug = false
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
    // Phần đang soạn trình duyệt tự nhớ: chữ cái của lần dò, đặt ở chỗ con trỏ trình duyệt đang trả lời lúc đó.
    private var wOwn: (start: Int, text: String)?
    /// Con trỏ trình duyệt TỰ TÍNH sau lần chốt gần nhất (xem đầu lớp); nil: nó trả lời bằng vùng chọn trang đã báo.
    private var wSel: Int?
    /// Vùng chọn trang báo lần gần nhất (trang chỉ báo khi nó đổi).
    private var nSel = (0, 0)
    /// Lần báo mới nhất hẹn cho từng thời điểm: các thay đổi cùng một nhịp chỉ để lại trạng thái cuối.
    private var latestReport: [Double: Int] = [:]
    private var reportSerial = 0
    /// Lượt đối chứng (biến môi trường GTV_OLD_EMPTY): "ô rỗng" tính theo con trỏ như bản trước — con trỏ tự tính của trình
    /// duyệt làm ô nuốt phím bị coi là ô có chữ.
    private static let oldEmpty = ProcessInfo.processInfo.environment["GTV_OLD_EMPTY"] != nil
    // Đo.
    /// Số chữ cái bộ gõ soạn hộ (lần dò).
    private(set) var probes = 0
    private(set) var terminalKeys = 0
    private(set) var collisions = 0
    private(set) var verdicts: [GeckoSwallowWatch.Verdict] = []
    /// Mọi chuỗi bộ gõ từng soạn (marked text) vào trang: chỉ được là chính chữ cái của phím đang gõ.
    private(set) var composedTexts: [String] = []
    /// Số lần trang tự kết thúc lần soạn (chuyển focus / viết lại `value`) lúc trình duyệt còn đang soạn / đã chốt rồi.
    private(set) var pageEndedWhileComposing = 0
    private(set) var pageEndedAfterCommit = 0
    var now = 30.0
    private var timers: [(at: Double, order: Int, work: () -> Void)] = []
    private var order = 0
    private var inKey = false
    private var composedInKey = false
    private var plainInKey = ""
    private var rangedInKey = false
    private var epoch = 0
    private var asked = false
    private var sendsInKey = 0
    /// Keydown của phím đang xử lý đã được phát (kèm lần gửi đầu của bộ gõ), và trang kiểu fx.sh đã chặn nó.
    private var keydownDone = false
    private var eaten = false
    private var cancelledInKey = false
    /// Số lần phiên gõ thay chữ lúc chữ cái của lần dò còn đang soạn (phải là 0).
    private(set) var editsWhileComposing = 0
    /// Số lần từ đã đi đường ô web được sửa lại trên dòng lệnh khi có bằng chứng (`Session.webFieldSwallows`).
    private(set) var repairs = 0

    init(_ method: InputMethod, swallow: Bool, lag: Double = 0.006, busy: Double = 0, eager: Bool = false) {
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
        guard length > 0, !deaf else { return nil }
        var at = location
        if let w = wOwn {
            let own = Array(w.text.utf16)
            if location >= w.start, location + length <= w.start + own.count {
                return String(decoding: own[(location - w.start)..<(location - w.start + length)], as: UTF16.self)
            }
            at = (cComposition ?? cCaret) + (location - w.start)
        }
        guard at >= 0, at + length <= cUnits.count else { return nil }
        return String(decoding: cUnits[at..<(at + length)], as: UTF16.self)
    }

    /// Như `InputController.geckoHead`.
    private var head: String? { imk(0, 2) ?? imk(0, 1) }

    /// Như `InputController.geckoOtherTextDuringProbe`: hai ký tự đầu ô đọc được lúc đang soạn — ô có thêm chữ khác.
    private var otherTextDuringProbe: Bool { acks && wOwn != nil && cUnits.count >= 2 }

    /// Như `InputController.scheduleGeckoProbeCommit`.
    private func pollProbe(cap: Double, step: Int, epoch: Int) {
        let steps = GeckoSwallowWatch.ackSteps
        let last = step >= steps.count || steps[step] >= cap
        let at = last ? cap : steps[step]
        schedule(after: max(0, at - (step > 0 ? steps[step - 1] : 0))) { [weak self] in
            guard let self, self.watch.probing, self.epoch == epoch else { return }
            let other = self.otherTextDuringProbe
            guard other || last else {
                self.pollProbe(cap: cap, step: step + 1, epoch: epoch)
                return
            }
            if other, let verdict = self.watch.probeSawOtherText() { self.note(verdict) }
            self.commitOwn()
            self.watch.probeCommitted()
            if other { return }
            guard self.readCost > 0 else {
                self.read(self.head, step: 0, epoch: epoch)
                return
            }
            self.schedule(after: self.readCost) { [weak self] in
                guard let self, self.watch.reading, self.epoch == epoch else { return }
                self.read(self.head, step: 0, epoch: epoch)
            }
        }
    }

    // MARK: TextClient (thứ phiên gõ gọi)

    /// Như `ClientAdapter.webCacheUnsettled`. (Biến môi trường GTV_NO_HOLD: lượt đối chứng — bỏ việc giữ lần sửa.)
    var webCacheUnsettled: Bool {
        if Self.noHold || !watching { return false }
        return watch.probing || cancelledInKey
    }
    private static let noHold = ProcessInfo.processInfo.environment["GTV_NO_HOLD"] != nil

    /// Như `ClientAdapter.webEcho`. (Biến môi trường GTV_NO_ECHO: lượt đối chứng.)
    var webEcho: String? { watching && !Self.noEcho ? watch.echoOwn : nil }
    private static let noEcho = ProcessInfo.processInfo.environment["GTV_NO_ECHO"] != nil

    /// Như `ClientAdapter.commitGeckoProbeBeforeEdit`.
    private func commitProbeBeforeEdit() {
        guard watching, watch.probing else { return }
        commitOwn()
        epoch += 1
        watch.interrupted()
    }

    /// Vùng chọn trình duyệt trả lời InputMethodKit.
    private func widgetSelection() -> (location: Int, length: Int) {
        if let w = wOwn { return (w.start + w.text.utf16.count, 0) }
        if let wSel { return (wSel, 0) }
        return (cCaret, cSelLen)
    }

    /// Như `ClientAdapter.selectedRange`: bộ đệm chưa có chữ nào thì con trỏ trình duyệt tự tính sau lần chốt không phải thứ
    /// phiên gõ được đọc.
    func selectedRange() -> (location: Int, length: Int)? { ask(nil) { selection() } }
    func text(location: Int, length: Int) -> String? { ask(nil) { reported(location, length) } }
    /// Phím tới giữa một câu hỏi (`NestedKey`).
    let nest = NestedKey()
    private func ask<T>(_ none: T, _ answer: () -> T) -> T { nest.ask(none, inKey: inKey, answer) }
    func typeNesting(_ keys: String, ms: Double) {
        nest.type(keys, wait: { tick(to: now + ms / 1000) }) { k in keyNow(k == "⌫" ? .backspace : k == "⏎" ? .enter : .char(k)) }
        tick(to: now + 4)
    }
    /// Một bảng thông báo của trình duyệt đang mở trên trang (Zen, IME Lab 52449052754): phím vẫn tới trang, còn mọi câu hỏi và mọi chữ của bộ gõ thì không.
    var deaf = false
    private(set) var lost = ""
    private func selection() -> (location: Int, length: Int)? {
        if deaf { return nil }
        let sel = widgetSelection()
        if watching, wOwn == nil, wSel != nil, sel.location > 0, sel.length == 0, (imk(0, 1) ?? "").isEmpty { return (0, 0) }
        return sel
    }
    private func reported(_ location: Int, _ length: Int) -> String? {
        if deaf { return nil }
        if wOwn != nil { return length == 0 ? "" : imk(location, length) }
        guard location >= 0, length >= 0, location + length <= cUnits.count else { return nil }
        return String(decoding: cUnits[location..<(location + length)], as: UTF16.self)
    }
    /// Lần gửi đầu của bộ gõ trong phím đang xử lý: Gecko phát keydown của phím với `key` = `t`. Trả về true nếu trang
    /// kiểu fx.sh in `t` ngay ở keydown (và chặn phím) — xem đầu lớp.
    private func keydownCarries(_ t: String) -> Bool {
        guard inKey, !composedInKey, !keydownDone else { return false }
        keydownDone = true
        guard swallow, t.unicodeScalars.count == 1 else { return false }
        eaten = true
        return true
    }

    func insertText(_ t: String) {
        ownKeydown()
        if deaf { lost += t; return }
        if watch.probing { editsWhileComposing += 1 }
        commitProbeBeforeEdit()
        if inKey, !composedInKey {
            // (Gecko thật bỏ cả chuỗi, trang nhận phím vừa bấm: mọi dấu thành con số — Firefox ở IME Lab 53109990411.)
            if let first = t.unicodeScalars.first, first.value < 0x20 || first.value == 0x7F, plainInKey.isEmpty { XCTFail("Gecko: chuỗi đưa trong phím mở đầu bằng ký tự điều khiển: \(t.debugDescription)") }
            plainInKey += t
            let atKeydown = keydownCarries(t)
            sendsInKey += 1
            if atKeydown {
                deliver { self.app(t) }                 // in ở keydown; keypress của nó bị bỏ
            } else if !eaten {
                deliver { self.typeAsKeys(t) }
            }                                           // (trang đã chặn keydown của phím: keypress này không tới)
        } else {
            if inKey { sendsInKey += 1 }
            deliver { self.commit(t) }
        }
    }
    func replaceText(location: Int, length: Int, with t: String) {
        ownKeydown()
        if deaf { lost += t; return }
        if bothWays, watching { watch.replaced(at: location, length: length, with: t) }
        if watch.probing { editsWhileComposing += 1 }
        commitProbeBeforeEdit()
        let twice = keydownCarries(t)
        if inKey { sendsInKey += 1 }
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
                self.wrap()
                self.reformat()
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
    /// Như `ClientAdapter`: lần sửa lúc chưa biết ô là gì được gửi cho đúng ở cả hai khả năng, không soạn hộ chữ cái nào.
    var bothWays = false
    var webFitsBoth: Bool {
        bothWays && watching && inKey && !composedInKey && plainInKey.isEmpty && !rangedInKey && !watch.lettersSeen
            && (watch.looksEmpty || watch.maybeXterm)
    }
    var webNeverShown: Bool { bothWays && watching && !watch.lettersSeen && (watch.looksEmpty || watch.maybeXterm) }
    var webOwesText: Bool { bothWays && watching && watch.owesText }
    var webKeyDoesNothing: Bool { bothWays && watching && keyMoves && watch.untouched }
    private var keyMoves = false
    var webWiped: Bool { bothWays && watching && watch.wiped }
    var webSwallowsNow: Bool { bothWays && watching && watch.swallowed && !composedInKey }
    var webReportsAll: Bool { true }
    var webHoldsText: Bool { !watching || watch.lettersSeen || !(watch.looksEmpty || watch.maybeXterm || watch.keepsSome || watch.latched) }
    var webLikelyTerminal: Bool { bothWays && watching && watch.likely }
    func replaceBothWays(location: Int, length: Int, marks: String, with t: String) {
        if deaf { lost += t; return }
        // (Như `ClientAdapter.geckoBoxHolds`: trang đã báo có chữ trước con trỏ thì soạn một lần đè lên cả đoạn — ở ô thường kết quả y như hai lần.)
        let sel = widgetSelection(), once = sel.location > 0 && (reported(sel.location - 1, 1).map { !$0.isEmpty && $0 != "\u{200B}" && $0 != "\u{7F}" } ?? false)
        watch.replacedBothWays(at: location, length: length, marks: marks, with: t, once: once)
        rangedInKey = true
        sendsInKey += 1
        keydownDone = true
        deliver { self.typeAsKeys(marks + t) }
        let extra = length + marks.utf16.count, end = location + t.utf16.count
        deliver {
            guard !self.swallow else { return }
            let lo = min(location, self.units.count)
            self.units.removeSubrange(lo..<min(lo + extra, self.units.count))
            self.caret = min(end, self.units.count)
            self.changed()
        }
        wSel = end
    }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        guard watching else { return false }
        let open = watch.swallowed || watch.likely
        if atWordStart { return open || watch.looksEmpty ? nil : false }
        let answer: Bool? = watch.swallowed && !composedInKey ? true : open ? nil : false
        if answer != true, typedBefore, watch.looksEmpty { asked = true }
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

    /// Số ký tự của dòng lệnh đứng sau con trỏ.
    private var right = 0
    private func app(_ s: String) {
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

    /// Trang vừa đổi: `lag` giây sau bộ đệm nhận đúng trạng thái lúc này.
    private func changed() {
        mirror()
        writtenLog.append((now, written))
        shown.append(typed)
        let snapshot = (units, caret, selLen, composition?.lowerBound)
        reportSerial += 1
        var at = now + lag
        if frame > 0 {
            // Đầu nhịp vẽ kế tiếp (sau lúc này), rồi `lag` giây trên đường tới trình duyệt.
            let k = ((now - framePhase) / frame).rounded(.down) + 1
            at = framePhase + k * frame + lag
        }
        let serial = reportSerial
        latestReport[at] = serial
        schedule(after: at - now) { [weak self] in
            guard let self, self.latestReport[at] == serial else { return }       // cùng nhịp đã có trạng thái mới hơn
            self.latestReport[at] = nil
            (self.cUnits, self.cComposition) = (snapshot.0, snapshot.3)
            let caretComes = { [weak self] in
                guard let self else { return }
                (self.cCaret, self.cSelLen) = (snapshot.1, snapshot.2)
                if (snapshot.1, snapshot.2) != self.nSel {
                    self.nSel = (snapshot.1, snapshot.2)
                    self.wSel = nil                                                   // trình duyệt nhận vùng chọn trang báo
                }
            }
            if self.caretLate > 0 { self.schedule(after: self.caretLate, caretComes) } else { caretComes() }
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

    /// Trình xử lý `input` của ô tự viết hoa.
    private func reformat() {
        guard uppercases, !swallow else { return }
        units = Array(text.uppercased().utf16)
        caret = min(caret, units.count)
    }

    /// Ô một ký tự vừa có chữ: trang chuyển focus sang ô kế tiếp (rỗng).
    private func advanceCell() {
        cells.append(text)
        units = []
        caret = 0
        guard reattaches else { return }
        // Gecko thật: mỗi lần một ô soạn được nhận focus, trình duyệt rời / gắn lại bộ gõ (`InputController.activateServer`:
        // phiên gõ và bộ theo dõi bắt đầu lại; trình duyệt bỏ con trỏ nó tự tính).
        schedule(after: lag) { [weak self] in
            guard let self else { return }
            self.wOwn = nil
            self.wSel = nil
            self.nSel = (self.cCaret, self.cSelLen)
            self.session.reset()
            self.session.fieldChanged()
            guard self.watching else { return }
            self.epoch += 1
            self.placePending = false
            self.watch.reset()
        }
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
            if autoAdvance { advanceCell() }
        }
        wrap()
        reformat()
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
            wrap()
            if autoAdvance, !clean.isEmpty { advanceCell() }
            reformat()
            suggest()
        }
        changed()
    }

    /// Bộ gõ soạn chữ cái của phím đang gõ (lần dò): trình duyệt nhớ chuỗi ngay, trang nhận phần soạn khi tới lượt.
    private func compose(_ own: String) {
        probes += 1
        if debug { print("   [dò] soạn \(own.debugDescription) @\(Int((now - 30) * 1000)) ms, con trỏ trình duyệt \(widgetSelection().location)") }
        composedTexts.append(own)
        wOwn = (widgetSelection().location, own)
        composedInKey = true
        deliver(key: true) {
            // Phần đang soạn thay vùng đang bôi đen (gợi ý tự điền), như mọi chữ gõ vào.
            self.dropSelection()
            let o = Array(own.utf16)
            self.units.insert(contentsOf: o, at: self.caret)
            self.composition = self.caret..<(self.caret + o.count)
            self.caret += o.count
            // Trình xử lý `input` của trang chạy ngay với chữ đang soạn.
            if !self.swallow {
                if self.autoAdvance {
                    self.endCompositionByPage()
                    self.advanceCell()
                } else if self.uppercases {
                    self.endCompositionByPage()
                    self.reformat()
                } else if !self.suggestions.isEmpty {
                    self.endCompositionByPage()
                    self.suggest()
                }
            }
            self.changed()
        }
    }

    /// Trang tự kết thúc lần soạn: chữ đang soạn ở lại thành chữ thật. Trình duyệt còn đang soạn thì nó đòi bộ gõ chốt
    /// (`InputController.commitComposition` → `abandonGeckoMarker`: bộ gõ chốt đúng chữ ấy); đã chốt rồi thì tiến trình
    /// trang tự chốt chuỗi nó đang có — vẫn là chữ ấy.
    private func endCompositionByPage() {
        guard composition != nil else { return }
        composition = nil
        if wOwn != nil {
            pageEndedWhileComposing += 1
            wOwn = nil
            epoch += 1
            placePending = false
            watch.abandoned()
        } else {
            pageEndedAfterCommit += 1
        }
    }

    /// Bộ gõ chốt chữ cái đang soạn (như `ClientAdapter.commitGeckoOwn`): trình duyệt thôi soạn ngay, trang nhận lần chốt
    /// khi tới lượt.
    private func commitOwn() {
        guard let w = wOwn else { return }
        wOwn = nil
        wSel = w.start + w.text.utf16.count
        deliver {
            guard self.composition != nil else { return }          // trang đã tự kết thúc lần soạn: không còn gì để chốt
            self.composition = nil
            if self.swallow {
                // Terminal vẽ trong trang: gửi chữ đã chốt cho ứng dụng trong terminal rồi xoá trắng ô nhập.
                self.units = []
                self.caret = 0
                self.app(w.text)
            } else {
                self.suggest()
            }
            self.changed()
        }
    }

    // MARK: Phần nối (như InputController)

    /// Như `InputController.geckoField`.
    private var field: (empty: Bool, ahead: Bool?) {
        let sel = widgetSelection()
        if Self.oldEmpty {
            // Bản trước: "ô rỗng" tính theo con trỏ.
            guard wOwn == nil, sel.length == 0, sel.location == 0 else { return (false, nil) }
            return ((imk(0, 1) ?? "").isEmpty, nil)
        }
        if let first = imk(0, 1), !first.isEmpty { return (false, nil) }
        guard wOwn == nil, sel.length == 0 else { return (false, nil) }
        guard sel.location > 0 else { return (true, false) }
        if let two = imk(0, 2), !two.isEmpty { return (false, nil) }
        return (true, true)
    }
    private var cacheEmpty: Bool { field.empty }

    private func tick(to end: Double) {
        while let next = timers.filter({ $0.at <= end }).min(by: { ($0.at, $0.order) < ($1.at, $1.order) }) {
            timers.removeAll { $0.order == next.order }
            now = max(now, next.at)
            nest.timer(next.work)
        }
        now = end
    }

    /// Như `InputController.noteGeckoTerminalPlace`: chỗ của terminal chỉ được nhớ khi kết luận còn nguyên ở phím kế tiếp.
    private var placePending = false
    private func note(_ verdict: GeckoSwallowWatch.Verdict) {
        verdicts.append(verdict)
        if debug { print("   [dò] kết luận \(verdict) @\(Int((now - 30) * 1000)) ms") }
        if verdict == .swallow { placePending = true }
    }

    private func read(_ head: String?, step: Int, epoch: Int) {
        let f: (empty: Bool, ahead: Bool?) = (head ?? "").isEmpty ? field : (false, nil)
        if debug { print("   [dò] đọc lần \(step) @\(Int((now - 30) * 1000)) ms: đầu ô \((head ?? "").debugDescription) rỗng \(f.empty) sau đầu ô \(String(describing: f.ahead))") }
        if let verdict = watch.read(head: head, empty: !(head ?? "").isEmpty || f.empty, caretAhead: f.ahead) {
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
            self.read(self.head, step: step + 1, epoch: epoch)
        }
    }

    enum Stroke {
        case char(Character), backspace, enter, tab, arrow
        /// ← / → tới bộ gõ như ký tự (như `InputController`), và dời con trỏ.
        case move(left: Bool)
        /// ⌘A: bộ gõ chỉ thấy một phím tắt.
        case selectAll
    }

    private func key(_ stroke: Stroke, ms: Double) {
        tick(to: now + ms / 1000)
        keyNow(stroke)
    }
    private func keyNow(_ stroke: Stroke) {
        var style: TerminalStyle?
        var collision = false
        session.webTerminalStrict = watching
        composedInKey = false
        asked = false
        switch stroke {
        case .move, .arrow: keyMoves = true
        default: keyMoves = false
        }
        if watching {
            if watch.probing {
                // Phím tới lúc chữ cái của lần dò còn đang soạn: chốt nó ngay trong phím (Gecko coi phím này là của bộ gõ).
                commitOwn()
                epoch += 1
                placePending = false
                let h = head
                let ahead = (h ?? "").isEmpty ? field.ahead : nil
                if let verdict = watch.keyBeganDuringProbe(head: h, caretAhead: ahead, now: now) { note(verdict) }
                collision = true
                composedInKey = true
                cancelledInKey = true
                collisions += 1
            } else {
                if watch.reading {
                    let h = head
                    let f: (empty: Bool, ahead: Bool?) = (h ?? "").isEmpty ? field : (false, nil)
                    if let verdict = watch.read(head: h, empty: !(h ?? "").isEmpty || f.empty, caretAhead: f.ahead) { note(verdict) } else { watch.readsEnded(now: now) }
                }
                // (Như `InputController.beginGeckoSwallowKey`: chữ trong ô có đúng là thứ xterm.js giữ lại không, trước mọi câu hỏi khác.)
                let xterm = bothWays && looksLikeXterm()
                let ownAlone = !xterm && watch.echoOwn != nil && (self.head.map(watch.echoes) ?? false)
                let f: (empty: Bool, ahead: Bool?) = xterm ? (true, false) : field
                let pending = placePending
                placePending = false
                if watch.keyBegan(cacheEmpty: f.empty, ownAlone: ownAlone, caretAhead: f.ahead, now: now) == .swallow {
                    note(.swallow)
                } else if pending, watch.swallowed, learns {
                    eager = true
                }
                if xterm { watch.typesIntoXterm() }
            }
            if debug {
                print("phím \(stroke) @\(Int((now - 30) * 1000)) ms: va chạm \(collision), bộ đệm \(String(decoding: cUnits, as: UTF16.self).debugDescription) con trỏ trình duyệt \(widgetSelection().location), rỗng \(field.empty) sau đầu ô \(String(describing: field.ahead)); nuốt \(watch.swallowed) trông rỗng \(watch.looksEmpty) nhiều phần \(watch.likely); chờ kết luận \(session.webWordAwaitsVerdict); dòng \(line.debugDescription)")
            }
            inKey = true
            plainInKey = ""
            rangedInKey = false
            sendsInKey = 0
            keydownDone = false
            eaten = false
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
            keydownDone = false
            eaten = false
        }
        inKey = true
        if case .atKeydown? = wraps { deliver { self.wrapNow() } }
        if document != nil, case .backspace = stroke { ownBackspacePending = true }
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
        case .arrow:
            handled = session.handle(.other, self, options: options, forceMarked: false, legacy: "\u{1b}[C", web: true,
                                     webTerminalStyle: style)
        case .selectAll:
            handled = session.handle(.other, self, options: options, forceMarked: false, legacy: nil, web: true, webTerminalStyle: style)
        case let .move(left):
            handled = session.handle(.char(left ? Session.leftArrow : Session.rightArrow), self, options: options, forceMarked: false,
                                     legacy: left ? "\u{1b}[D" : "\u{1b}[C", web: true, webTerminalStyle: style)
        }
        ownKeydown()
        inKey = false
        cancelledInKey = false
        if session.webTerminal { terminalKeys += 1 }
        let sent = rangedInKey || !plainInKey.isEmpty
        let asked = watching && (self.asked || (sent && !session.webTerminal && watch.looksEmpty))
        if !handled {
            if collision, let typed {
                // Phím vừa chốt chữ cái của lần dò: Gecko không phát ký tự của nó nữa — bộ gõ tự chốt ký tự. (Phím không ra
                // chữ — ⏎, ⌫, ⇥, mũi tên — vẫn tới trang như thường sau lần chốt: IME Lab 50140540696.)
                deliver(key: true) { self.commit(typed) }
            } else if watching, !sent, !session.webTerminal, case let .char(ch) = stroke, ch.isLetter || ch == " ",
                      String(ch).utf16.count == 1, watch.looksEmpty,
                      let dwell = watch.probeWanted(String(ch), eager: eager, asked: asked, bothWays: bothWays && (session.webTrustsPlace || watch.likely), now: now) {
                // Lần dò: bộ gõ soạn chính ký tự này rồi chốt lại khi trang báo nó về (lâu nhất `dwell`).
                compose(String(ch))
                pollProbe(cap: dwell, step: 0, epoch: epoch)
            } else {
                // Bộ gõ đã gửi gì đó trong phím này rồi mới trả phím: ký tự của phím đi đường keypress — trang kiểu fx.sh đã
                // chặn keydown (lần gửi đầu là một ký tự) thì nó không tới.
                let lost = swallow && keydownDone && eaten
                deliver(key: true) {
                    switch stroke {
                    case let .char(ch): if !lost { self.typeAsKeys(String(ch)) }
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
                    case .arrow:
                        break               // → ở cuối dòng: không đổi gì
                    case .selectAll:
                        if !self.swallow { (self.caret, self.selLen) = (0, self.units.count); self.changed() }
                    case let .move(left):
                        if self.swallow {
                            self.right = left ? min(self.right + 1, self.line.count) : max(self.right - 1, 0)
                        } else {
                            self.caret = left ? max(0, self.caret - 1) : min(self.units.count, self.caret + 1)
                            self.changed()
                        }
                    }
                }
            }
        }
        if handled, !sent, !composedInKey {
            // Bộ gõ giữ phím mà không đưa gì vào ô: Gecko vẫn phát keydown thường của nó — trang kiểu fx.sh in phím ngay.
            deliver(key: true) {
                guard self.swallow else { return }
                switch stroke {
                case let .char(ch): self.app(String(ch))
                case .backspace: self.app("\u{7f}")
                case .enter: self.app("\r")
                case .tab: self.app("\t")
                case .arrow, .move, .selectAll: break
                }
            }
        }
        guard watching else { return }
        if bothWays {
            // Như `InputController.noteGeckoSwallowKey`.
            if !plainInKey.isEmpty { watch.received(plainInKey, composed: collision || rangedInKey) }
            if let typed {
                // (Chữ cái được soạn hộ, hay ký tự của phím vừa chốt chữ cái ấy, là chữ của bộ gõ.)
                if !handled { watch.received(typed, composed: composedInKey || !plainInKey.isEmpty || rangedInKey) }
            } else if case .backspace = stroke {
                if !handled { watch.backspaced() }
            } else if case .enter = stroke {
                if !handled { watch.lineEnded() }
            } else if !sent {
                var arrow = false
                if case .arrow = stroke { arrow = true }
                if case .move = stroke { arrow = true }
                watch.changedOtherwise(moves: arrow)
            }
        }
        let kind: GeckoSwallowWatch.KeyKind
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
        var letter = false
        if case let .char(ch) = stroke, kind == .rawText { letter = ch.isLetter }
        // Như `InputController.noteGeckoSwallowKey`: ⌫, ⏎, ⇥ có thể làm rỗng một ô thường; phím mũi tên thì không.
        var emptier = kind == .lineEnd
        switch stroke {
        case .backspace, .tab, .enter: emptier = true
        case .arrow, .move, .selectAll: emptier = false
        case .char: break
        }
        watch.keyEnded(kind, letter: letter, held: bothWays && handled && typed != nil && plainInKey.isEmpty && !rangedInKey, asked: asked, emptier: emptier, now: now)
    }

    private func looksLikeXterm() -> Bool {
        let sel = selectedRange()
        return watch.looksLikeXterm(caret: sel?.length == 0 ? sel?.location : nil, now: now) { self.imk($0, $1) }
    }

    func idle(_ seconds: Double) { tick(to: now + seconds) }
    /// "→" dời con trỏ; false: như các bài cũ (→ ở cuối dòng, một phím không biết tác dụng).
    var movesCaret = false
    func type(_ keys: String, ms: Double = 90) {
        for k in keys {
            switch k {
            case "⌫": key(.backspace, ms: ms)
            case "⏎": key(.enter, ms: ms)
            case "⇥": key(.tab, ms: ms)
            case "→": key(movesCaret ? .move(left: false) : .arrow, ms: ms)
            case "←": key(.move(left: true), ms: ms)
            case "⎋": key(.arrow, ms: ms)             // một phím không ra chữ, không đổi gì trong ô
            case "⌘": key(.selectAll, ms: ms)
            default: key(.char(k), ms: ms)
            }
        }
    }

    /// Như `type`, nhịp riêng cho từng phím (`gap()` trả về số mili giây trước mỗi phím).
    func type(_ keys: String, gap: () -> Double) {
        for k in keys {
            switch k {
            case "⌫": key(.backspace, ms: gap())
            case "⏎": key(.enter, ms: gap())
            case "⇥": key(.tab, ms: gap())
            case "→": key(.arrow, ms: gap())
            default: key(.char(k), ms: gap())
            }
        }
    }

    func pause(_ ms: Double) { tick(to: now + ms / 1000) }
    /// Trang đứng hình từ lúc này: mọi thứ gửi tới nó xếp hàng.
    func freeze(_ seconds: Double) { busyUntil = max(now, busyUntil) + seconds }
    /// Script của trang xoá trắng ô (tin nhắn vừa gửi bằng nút bấm…); bộ gõ không được gắn lại.
    /// `leaving`: trình soạn có định dạng còn một dấu xuống dòng trong ô "rỗng", đứng sau con trỏ.
    func wipe(leaving rest: String = "") {
        units = Array(rest.utf16)
        caret = 0
        selLen = 0
        changed()
    }
    func finish() { tick(to: now + 0.5) }

    /// Người dùng click / dời chuột trong trang (bộ gõ không bị gắn lại).
    func pointerActivity() { if watching { watch.disturbed(now: now) } }

    /// Người dùng click trong chính ô đang gõ, con trỏ tới `at` (nil: cuối ô). Như `InputController.handle`: Gecko đưa sự kiện chuột cho bộ gõ.
    func click(at: Int? = nil) {
        if watch.probing {
            commitOwn()
            epoch += 1
            watch.interrupted()
        }
        session.commit(self, clicked: true)
        session.fieldChanged()
        pointerActivity()
        deliver {
            self.selLen = 0
            self.caret = min(at ?? self.units.count, self.units.count)
            self.changed()
        }
    }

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
    /// Trình soạn có định dạng còn rỗng (TinyMCE, Trix, CKEditor 4, Rooster ở Zen): từ đầu tiên đúng dù trang bọc nó vào một đoạn lúc nào, và dấu đầu tiên hiện ra ngay. (Tới 1.21.0: "đẳng cấp d" ở Trix, và chỗ dấu đầu
    /// tiên hiện chậm một phần mười giây.)
    func testFirstWordInAParagraphEditor() {
        for (wraps, wrapper) in [(GeckoPage.Wrap.atOnce, 0x0A), (.later(0.004), 0x0A), (.later(0.016), 0x0A), (.later(0.035), 0x0A), (.atKeydown, 0x0A), (.atOnce, 0xFEFF), (.atOnce, 0x200B)] as [(GeckoPage.Wrap, UInt16)] {
            for ms in [110.0, 60, 30, 22] {
                for lag in [0.004, 0.01, 0.018] {
                    // (Phím dấu thứ hai tới trước khi trang kịp báo lần sửa đầu: chưa ai biết đoạn đã mở hay chưa.)
                    if case .later(0.016) = wraps, ms < 25, lag > 0.01 { continue }
                    if case .atKeydown = wraps, ms / 1000 < lag * 1.7 + 0.006 { continue }
                    for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "a1 o6ng ", "á ông "), (.vni, "u71 ", "ứ "), (.vni, "a5", "ạ"), (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "as oong ", "á ông "),
                                            (.telex, "uwowc ", "ươc "), (.vni, "xin cha2o ", "xin chào ")] {
                        let page = GeckoPage(m, swallow: false, lag: lag)
                        page.bothWays = true
                        (page.wraps, page.wrapper) = (wraps, wrapper)
                        page.type(keys, ms: ms)
                        page.idle(3)
                        XCTAssertEqual(page.written, want, "\(keys) bọc \(wraps) \(wrapper), \(ms) ms, báo sau \(lag): \(page.writtenLog.map(\.text))")
                    }
                }
            }
        }
        let page = GeckoPage(.vni, swallow: false, lag: 0.004)
        page.bothWays = true
        page.wraps = .atOnce
        page.type("d", ms: 100)
        page.type("9", ms: 100)
        page.pause(12)
        XCTAssertEqual(page.written, "đ")
    }

    /// Google Sheets ở Zen, Firefox: ký tự vô hình trang đặt trước chữ đầu tiên bị nó tự bỏ một phần tư giây sau khi tay ngừng, cả chuỗi dời lại một chỗ.
    func testInvisibleCharacterThePageTakesOut() {
        for (parts, want) in [(["o6", "1 "], "ố "), (["d9a3k", "⌫", "8ng "], "đẳng "), (["tie61ng ", "Vie65t"], "tiếng Việt"), (["cu", "5 ba", "2 "], "cụ bà "), (["a", "1"], "á")] {
            for rest in [300.0, 650, 1500] {
                for lag in [0.004, 0.012] {
                    // (Ô thường cùng nhịp: nghỉ tay hơn một giây giữa một từ đang nằm nguyên phím thì ô nào cũng gõ tiếp nguyên phím.)
                    let pages = [true, false].map { hidden -> GeckoPage in
                        let page = GeckoPage(.vni, swallow: false, lag: lag)
                        page.bothWays = true
                        if hidden { (page.wraps, page.wrapper, page.tidy) = (.atOnce, 0xFEFF, 0.25) }
                        for part in parts {
                            page.type(part, ms: 110)
                            page.pause(rest)
                        }
                        page.idle(2)
                        return page
                    }
                    XCTAssertEqual(pages[0].written, pages[1].written, "\(parts), nghỉ \(rest) ms, báo sau \(lag): \(pages[0].writtenLog.map(\.text))")
                    if rest < 1000 || !parts.contains("⌫") { XCTAssertEqual(pages[1].written, want, "ô thường: \(parts), nghỉ \(rest) ms") }
                }
            }
        }
    }

    /// CodeMirror 5 (HackMD, HedgeDoc): trang tự xử lý ⌫ rồi làm trống ô nhập ẩn. Chữ gõ trước ⌫ không còn sửa được, nhưng không được sinh chữ thừa, và từ gõ sau đó đúng như thường. (Tới 1.21.0: "d9a3đả8ng".)
    func testBackspaceHandledByThePage() {
        for ms in [110.0, 60, 35] {
            for lag in [0.004, 0.012] {
                for (m, keys, want) in [(InputMethod.vni, "d9a3k⌫ng ca61p ", ["d9a3ng cấp "]), (.vni, "xin chao⌫⌫ba5n ", ["xin chbạn "]), (.vni, "tie61ng⌫ ba5n o7i ", ["tiến bạn ơi "]), (.vni, "to6i⌫⌫⌫to6i d9i ", ["tôi đi "]),
                                        (.telex, "vieejtg⌫ nam hoaf ", ["vieejt nam hoà ", "vieejt nam hòa "]), (.telex, "nam hoafn⌫ tieesng ", ["nam hoà tiếng "]), (.vni, "ba5n⌫⌫⌫ma21y ba2 ", ["máy bà "]), (.vni, "a1⌫a1 a1⌫⌫⌫o6ng ", ["ông "])] {
                    let page = GeckoPage(m, swallow: false, lag: lag)
                    page.bothWays = true
                    page.document = ""
                    page.type(keys, ms: ms)
                    page.idle(3)
                    XCTAssertTrue(want.contains(page.written), "\(keys) \(ms) ms, báo sau \(lag): \(page.written) — \(page.writtenLog.map(\.text))")
                }
            }
        }
        // Ô thường, trang khựng đúng lúc lùi hai chữ liền tay: dấu đang nằm ở chữ bị xoá thì về lại chữ còn lại.
        for ms in [75.0, 110] {
            for lag in [0.02, 0.15, 0.45] {
                for (m, keys, want) in [(InputMethod.telex, "axin⌫⌫ ", "ã "), (.telex, "hoafn⌫⌫ ", "hò "), (.vni, "a4in⌫⌫ ", "ã "), (.telex, "axin⌫⌫⌫b ", "ab "), (.telex, "xin axin⌫⌫n ", "xin ãn ")] {
                    let page = GeckoPage(m, swallow: false, lag: lag)
                    page.bothWays = true
                    page.type(keys, ms: ms)
                    page.idle(3)
                    XCTAssertEqual(page.written, want, "\(keys) \(ms) ms, báo sau \(lag): \(page.writtenLog.map(\.text))")
                }
            }
        }
        // Ô thường: gõ nhầm làm từ hết là tiếng Việt, ⌫ thì dấu trở lại.
        for ms in [110.0, 60, 30] {
            let page = GeckoPage(.vni, swallow: false, lag: 0.006)
            page.bothWays = true
            page.type("d9a3k⌫8ng tie61nk⌫g ", ms: ms)
            page.idle(3)
            XCTAssertEqual(page.written, "đẳng tiếng ", "\(ms) ms: \(page.writtenLog.map(\.text))")
            let stop = GeckoPage(.vni, swallow: false, lag: 0.006)
            stop.bothWays = true
            stop.type("xin d9a3k⌫", ms: ms)
            stop.pause(40)
            XCTAssertEqual(stop.written, "xin đả", "dấu trở lại không đợi phím kế tiếp: \(stop.writtenLog.map(\.text))")
        }
    }

    /// Trình duyệt đang không nhận gì từ bộ gõ: không phím nào được mất, và hết lúc ấy thì chữ thành dấu như thường. (Tới 1.21.0 "đẳng cấp" ra "dang cap": bộ gõ giữ các phím số rồi đưa chữ vào chỗ không
    /// ai nhận.)
    func testBrowserThatTakesNothingFromTheInputMethod() {
        for swallowing in [false] {
            for (m, keys, raw, want) in [(InputMethod.vni, "d9a38ng ca61p ", "d9a38ng ca61p ", "đẳng cấp "), (.vni, "cu5", "cu5", "cụ"), (.telex, "w ddawngr ", "w ddawngr ", "ư đẳng "), (.vni, "xin cha2o", "xin cha2o", "xin chào")] {
                for bothWays in [false, true] {
                    let page = GeckoPage(m, swallow: swallowing)
                    page.bothWays = bothWays
                    page.deaf = true
                    page.type(keys, ms: 110)
                    XCTAssertEqual(page.text, raw, "\(keys) \(bothWays)")
                    XCTAssertEqual(page.lost, "", keys)
                    // Bảng ấy đóng lại, tay nghỉ: chữ còn nguyên phím được sửa. (Từ đã xong từ lâu thì thôi.)
                    page.deaf = false
                    page.idle(1.4)
                    if !keys.contains(" ") { XCTAssertEqual(page.text, want, "\(keys) \(bothWays)") }
                    page.type(m == .vni ? " xin cha2o " : " xin chaof ", ms: 110)
                    XCTAssertTrue(page.text.hasSuffix(" xin chào "), page.text)
                }
                // Đóng giữa chừng.
                let page = GeckoPage(m, swallow: swallowing)
                page.deaf = true
                page.type(String(keys.prefix(3)), ms: 110)
                page.deaf = false
                page.type(String(keys.dropFirst(3)), ms: 110)
                page.idle(1.4)
                XCTAssertEqual(page.text, want, "\(keys) đóng giữa chừng")
            }
        }
    }

    /// Firefox, Zen, LibreWolf: gõ nhầm rồi ⌫ lúc chưa biết ô là gì. Ở Gecko lần sửa đúng cả hai khả năng đi cùng được với ⌫ của ứng dụng — phải đi đường ấy, thay kiểu
    /// ô thường thì terminal in thêm chữ.
    func testMistypedWordWhereTheFieldIsUndecided() {
        let cases: [(InputMethod, String, String)] = [
            (.telex, "Awb⌫n ", "Ăn "), (.telex, "Uwhb⌫⌫ng ", "Ưng "), (.vni, "O7b⌫i ", "Ơi "), (.vni, "O73b⌫", "Ở"), (.vni, "A5g⌫", "Ạ"), (.vni, "a5g⌫", "ạ"),
            (.vni, "o7k⌫i ", "ơi "), (.telex, "uwq⌫ng ", "ưng "), (.vni, "d9ak⌫6u ", "đâu "), (.telex, "ddeb⌫en ", "đên ")]
        var bad: [String] = []
        for (method, keys, want) in cases {
            for ms in [45.0, 70, 90, 150, 200] {
                for lag in [0.002, 0.009, 0.02, 0.04] {
                    for swallow in [true, false] {
                        let page = GeckoPage(method, swallow: swallow, lag: lag)
                        page.bothWays = true
                        page.type(keys, ms: ms)
                        page.finish()
                        let got = swallow ? page.line : String(decoding: page.units, as: UTF16.self)
                        if got != want { bad.append("\(swallow ? "terminal" : "ô thường") \(keys) \(ms) \(lag): \(got)") }
                    }
                }
            }
        }
        XCTAssertEqual(bad, [])
    }

    private func hasControl(_ s: String) -> Bool { s.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7f || $0 == "\u{200B}" } }

    /// Mọi thứ bộ gõ từng soạn vào trang chỉ là chính chữ cái của phím đang gõ.
    private func assertOnlyOwnLetters(_ page: GeckoPage, _ keys: String, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        for t in page.composedTexts {
            XCTAssertTrue(t.count == 1 && (t.first!.isLetter || t == " ") && keys.contains(t), "\(label): bộ gõ đã soạn \(t.debugDescription)", file: file, line: line)
        }
    }

    /// Bài nghiệm thu: vừa bấm vào terminal (chỗ đã biết), gõ "d9a38ng ca61p" làm từ đầu tiên.
    func testFirstWordAfterFocus() {
        for method in [(InputMethod.vni, "d9a38ng ca61p "), (.telex, "ddawngr caaps ")] {
            for acks in [true, false] {
                let page = GeckoPage(method.0, swallow: true, eager: true)
                page.acks = acks
                page.type(method.1)
                page.finish()
                let label = "\(method.0), đọc được lúc đang soạn: \(acks)"
                XCTAssertEqual(page.line, "đẳng cấp ", label)
                XCTAssertEqual(page.probes, 1, "\(label): chữ cái đầu được soạn hộ một lần, rồi giữ kết luận")
                XCTAssertEqual(page.repairs, 0, label)
                XCTAssertTrue(page.shown.allSatisfy { !$0.contains("9") && !$0.contains("w") && !$0.contains("dd") && !$0.contains("dđ") },
                              "\(label): không phím thô nào hiện ra: \(page.shown)")
            }
        }
    }

    func testSentencesAndLines() {
        for acks in [true, false] {
            let page = GeckoPage(.vni, swallow: true, eager: true)
            page.acks = acks
            page.type("xin cha2o ca1c ba5n⏎d9a38ng ca61p tuye65t d9o61i⏎a1 nhe1⏎")
            page.finish()
            XCTAssertEqual(page.lines, ["xin chào các bạn", "đẳng cấp tuyệt đối", "á nhé"], "đọc được lúc đang soạn: \(acks)")
            XCTAssertEqual(page.probes, 3, "⏎ bỏ bằng chứng: mỗi dòng một lần dò ở chữ cái đầu")
            XCTAssertEqual(page.repairs, 0)
        }
    }

    func testBackspaceRetypeAndPlainText() {
        let page = GeckoPage(.vni, swallow: true, eager: true)
        page.type("xin chao⌫⌫a2o ba5n ⌫⌫⌫⌫d9i ls -la /tmp 2>&1 ")
        page.finish()
        XCTAssertEqual(page.line, "xin chào đi ls -la /tmp 2>&1 ")
    }

    /// Ngừng gõ lâu rồi gõ tiếp: bằng chứng cũ không dùng, chữ cái đầu lấy bằng chứng mới — từ đầu sau lúc nghỉ vẫn đúng ngay.
    func testAfterAPause() {
        let page = GeckoPage(.vni, swallow: true, eager: true)
        page.type("xin cha2o ")
        page.pause(GeckoSwallowWatch.idleLimit * 1000 + 500)
        page.type("d9a38ng ")
        page.finish()
        XCTAssertEqual(page.line, "xin chào đẳng ")
        XCTAssertEqual(page.probes, 2)
        XCTAssertEqual(page.repairs, 0)
    }

    /// Click / dời chuột trong terminal (bộ gõ không bị gắn lại) rồi gõ tiếp: từ đầu sau đó vẫn đúng ngay, kể cả khi chỗ con
    /// trỏ chưa từng được nhớ.
    func testAfterAClickInTheTerminal() {
        let page = GeckoPage(.vni, swallow: true, eager: true)
        page.learns = false
        page.type("xin cha2o ")
        page.eager = false
        page.pointerActivity()
        page.type("d9a38ng ca61p ")
        page.finish()
        XCTAssertEqual(page.line, "xin chào đẳng cấp ")
        XCTAssertEqual(page.repairs, 0)
        XCTAssertTrue(page.shown.allSatisfy { !$0.contains("9") && !$0.contains("dđ") }, "\(page.shown)")
    }

    /// Gõ nhanh (30 ms mỗi phím): kết luận có trước phím kế tiếp.
    func testFastTyping() {
        let page = GeckoPage(.vni, swallow: true, lag: 0.003, eager: true)
        page.type("xin d9a38ng ca61p tuye65t d9o61i ", ms: 30)
        page.finish()
        XCTAssertEqual(page.line, "xin đẳng cấp tuyệt đối ")
    }

    /// Phím tới lúc chữ cái của lần dò còn đang soạn (gõ lăn): không mất, không lặp ký tự nào; có bằng chứng rồi thì các từ
    /// sau đúng.
    func testKeyArrivesWhileTheLetterIsComposing() {
        for acks in [true, false] {
            // Trang báo về chậm hơn nhịp gõ (hay không đọc được gì lúc đang soạn): phím kế tiếp tới lúc chữ cái còn đang soạn.
            let page = GeckoPage(.vni, swallow: true, lag: acks ? 0.04 : 0.009, eager: true)
            page.acks = acks
            page.type("xin ", ms: 12)
            XCTAssertTrue(page.collisions > 0, "bài này phải có phím tới lúc chữ cái còn đang soạn (đọc được lúc đang soạn: \(acks))")
            page.type("cha2o d9a38ng ", ms: 90)
            page.finish()
            XCTAssertEqual(page.line, "xin chào đẳng ", "đọc được lúc đang soạn: \(acks)")
            // Ô thường, cùng nhịp: chữ y như khi không theo dõi.
            let plain = GeckoPage(.vni, swallow: false, lag: acks ? 0.04 : 0.009, eager: true)
            plain.acks = acks
            plain.type("xin ", ms: 12)
            XCTAssertTrue(plain.collisions > 0)
            plain.type("cha2o d9a38ng ", ms: 90)
            plain.finish()
            XCTAssertEqual(plain.text, "xin chào đẳng ", "đọc được lúc đang soạn: \(acks)")
        }
    }

    /// Đang gõ dở trong ô thường, bấm lại vào ô (hay phím mũi tên) rồi gõ tiếp ngay, chưa tới một giây sau phím cuối: phím dấu của từ đầu tiên
    /// sửa ngay như mọi từ. Trước đây trang đã báo hết mọi phím mà bộ gõ không nhớ điều đó: chữ hiện thô (`d9i`) tới hết từ mới được sửa, và ⏎
    /// ngay sau nó thì gửi đi chữ thô.
    func testTypingRightAfterAClickOrAnArrow() {
        for (keys, want) in [("d9i", "đi"), ("to6i", "tôi"), ("a1", "á"), ("nu7o71c", "nước")] {
            for ms in [70.0, 110] {
                for before in ["ab ", "xin chao "] {
                    let raw: (GeckoPage, String) = (GeckoPage(.vni, swallow: false), "\(before)+\(keys) \(ms) ms")
                    for (kind, act) in [("click cuối ô", { (p: GeckoPage) in p.click() }), ("click đầu ô", { $0.click(at: 0) }),
                                        ("click hai lần", { $0.click(at: 1); $0.pause(120); $0.click() }),
                                        ("→ rồi click", { $0.type("→", ms: ms); $0.pause(80); $0.click() }), ("→ →", { $0.type("→→", ms: ms) })] {
                        let page = GeckoPage(.vni, swallow: false)
                        page.type(before, ms: ms)
                        page.pause(200)
                        act(page)
                        page.pause(250)
                        page.type(keys, ms: ms)
                        page.pause(60)
                        let label = "\(raw.1), \(kind)"
                        XCTAssertEqual(page.text, kind == "click đầu ô" ? want + before : before + want, label)
                        XCTAssertFalse(page.shown.contains { $0.contains { $0.isNumber } }, "\(label): phím dấu hiện thô — \(page.shown.suffix(6))")
                    }
                }
            }
        }
    }

    /// Gõ ngay trước một chữ giống hệt chữ đầu của từ: chữ cũ còn nguyên sau con trỏ, vẫn sửa ngay.
    func testTypingBeforeTheSameLetter() {
        for keys in ["a1 ", "d9i "] {
            let page = GeckoPage(.vni, swallow: false)
            page.type(keys == "a1 " ? "abc xyz " : "dem xyz ", ms: 90)
            page.pause(150)
            page.click(at: 0)
            page.pause(200)
            page.type(keys, ms: 90)
            page.pause(60)
            XCTAssertEqual(page.text, keys == "a1 " ? "á abc xyz " : "đi dem xyz ")
            XCTAssertFalse(page.shown.contains { $0.contains { $0.isNumber } }, "\(page.shown.suffix(5))")
        }
    }

    /// Bấm vào ngay sau một chữ giống hệt chữ sắp gõ, ở trang chậm: thấy chữ ấy ở đó chưa phải là thấy chữ vừa gõ.
    func testClickBehindTheSameLetterOnASlowPage() {
        for busy in [0.0, 0.05, 0.15] {
            for lag in [0.006, 0.09] {
                let page = GeckoPage(.vni, swallow: false, lag: lag, busy: busy)
                page.type("xda ", ms: 110)
                page.pause(700)
                page.click(at: 1)
                page.pause(300)
                page.type("→", ms: 90)          // (con trỏ ở sau "x")
                page.click(at: 2)               // … rồi ra sau "d"
                page.type("d9", ms: 60)
                page.pause(2500)
                // (Từ chỉ có hai phím thì chưa đủ để biết chắc chỗ: để thô còn hơn sửa nhầm chữ bên cạnh.)
                XCTAssertTrue(["xdđa ", "xdd9a "].contains(page.text), "bận \(busy), trễ \(lag): \(page.shown.suffix(8))")
            }
        }
    }

    /// Ô thường của Gecko, trang báo về kịp: không chữ nào bị soạn hộ, chữ trên trang giống hệt khi không theo dõi, từng bước.
    func testKeepingFieldsUntouched() {
        let scripts: [(InputMethod, String)] = [
            (.vni, "d9a38ng ca61p tuye65t d9o61i "), (.vni, "a1 o6ng u7o71c "), (.vni, "xin cha2o ca1c ba5n "),
            (.vni, "tie61ng⌫⌫⌫e61ng vie65t⌫t "), (.vni, "o6 a1 u7 d9 "), (.telex, "xin chaof tieengs vieetj dduwowcj "),
            (.vni, "d9i⏎d9a6u⏎"), (.telex, "uwowcs gif ddaay w ww "), (.vni, "hello world, xin cha2o "),
        ]
        for (method, keys) in scripts {
            for lag in [0.002, 0.006, 0.012, 0.018, 0.022] {
                for ms in [45.0, 60, 90, 160] {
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
                    XCTAssertEqual(watched.probes, 0, label)
                    XCTAssertEqual(watched.terminalKeys, 0, label)
                    XCTAssertFalse(hasControl(watched.text), label)
                }
            }
        }
    }

    /// Ô thường mà trang CHẬM (báo về sau 30–200 ms) hay BẬN ở mỗi phím, ở chỗ chưa biết lẫn chỗ trùng một terminal đã biết:
    /// vài chữ cái đầu có thể được soạn hộ — kết luận không bao giờ là "nuốt phím", không phím nào đi đường terminal, không
    /// ký tự nào người dùng không gõ được đưa vào trang, và chữ cuối cùng giống hệt khi không theo dõi.
    func testSlowKeepingFieldNeverTypedTerminalStyle() {
        var probed = 0
        for (lag, busy) in [(0.03, 0.0), (0.06, 0), (0.12, 0), (0.2, 0), (0.004, 0.03), (0.004, 0.06), (0.004, 0.1), (0.004, 0.2)] {
            for ms in [35.0, 60, 90, 160] {
                for keys in ["d9a38ng ca61p ", "xin cha2o d9a38ng ", "a1 o6 ", "d9i⏎d9a6u ", "hello world "] {
                    for eager in [false, true] {
                        func run(_ watching: Bool) -> GeckoPage {
                            let page = GeckoPage(.vni, swallow: false, lag: lag, busy: busy, eager: eager)
                            page.watching = watching
                            page.acks = Int(lag * 1000) % 2 == 0      // nửa số trường hợp: không đọc được gì lúc đang soạn
                            page.type(keys, ms: ms)
                            page.finish()
                            page.pause(busy * 1000 * Double(keys.count) + 600)
                            return page
                        }
                        let plain = run(false), watched = run(true)
                        let label = "\(keys.debugDescription) trễ \(lag * 1000) ms, bận \(busy * 1000) ms, \(ms) ms mỗi phím, chỗ đã biết: \(eager)"
                        if watched.probes > 0 { probed += 1 }
                        XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                        XCTAssertEqual(watched.terminalKeys, 0, label)
                        XCTAssertEqual(watched.editsWhileComposing, 0, label)
                        XCTAssertFalse(hasControl(watched.text), "\(label): \(watched.text.debugDescription)")
                        assertOnlyOwnLetters(watched, keys, label)
                        XCTAssertEqual(watched.text, plain.text, label)
                        XCTAssertEqual(watched.cells, plain.cells, label)
                    }
                }
            }
        }
        XCTAssertTrue(probed > 50, "bài phải có đủ trường hợp có chữ cái được soạn hộ: \(probed)")
    }

    /// Trang kiểu fx.sh mà CHẬM (bận 12–30 ms ở mỗi phím): lần dò đầu có thể lỡ (trang xử lý phần soạn và lần chốt liền
    /// nhau, không báo gì) — chưa kết luận, không đoán; lần sau để lâu hơn. Dòng lệnh cuối cùng vẫn đúng: từ nào đã đi đường
    /// ô web được sửa lại khi có bằng chứng.
    func testSlowTerminalPage() {
        for busy in [0.012, 0.02, 0.03] {
            for ms in [70.0, 90, 160] {
                for eager in [false, true] {
                    let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: busy, eager: eager)
                    page.type("to6i cha2o d9a38ng ca61p tuye65t d9o61i ", ms: ms)
                    page.pause(600)
                    let label = "bận \(busy * 1000) ms, \(ms) ms mỗi phím, chỗ đã biết: \(eager): \(page.probes) lần dò, \(page.repairs) lần sửa lại, \(page.verdicts)"
                    XCTAssertFalse(page.verdicts.contains(.keeping), label)
                    XCTAssertTrue(page.line.hasSuffix("tuyệt đối "), "\(label): \(page.line)")
                    assertOnlyOwnLetters(page, "to6i cha2o d9a38ng ca61p tuye65t d9o61i ", label)
                }
            }
        }
    }

    /// Dòng kế tiếp sau ⏎ ở một terminal vừa có bằng chứng, trang chậm đúng lúc lấy bằng chứng mới: lần sửa đầu của từ không
    /// đi đường ô web (rác trên dòng lệnh) mà phím đi nguyên văn; có bằng chứng thì cả từ được sửa lại ở phím kế tiếp.
    func testLineAfterEnterIsRepairedWhenTheProofComesLate() {
        for busy in [0.0, 0.012, 0.03] {
            let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: busy, eager: true)
            page.type("xin ban be ")
            page.pause(200)
            if busy < 0.02 { XCTAssertTrue(page.verdicts.contains(.swallow), "bận \(busy * 1000) ms") }
            page.type("⏎d9a38ng ca61p ")
            page.pause(300)
            XCTAssertEqual(page.lines.first, "xin ban be ", "bận \(busy * 1000) ms")
            XCTAssertTrue(page.line.hasSuffix("cấp "), "bận \(busy * 1000) ms: \(page.shown.suffix(12))")
            if busy < 0.02 { XCTAssertEqual(page.line, "đẳng cấp ", "bận \(busy * 1000) ms: \(page.shown.suffix(12))") }
        }
    }

    /// Sau ⏎ focus lặng lẽ sang một ô thường đang rỗng (bộ gõ không được gắn lại — Gecko thật luôn gắn lại): chữ cái đầu gõ
    /// vào đó được soạn hộ rồi ô được kết luận là ô giữ chữ — không ký tự xoá nào, chữ đúng.
    func testEnterThenSilentFocusMoveToKeepingField() {
        for busy in [0.0, 0.04] {
            let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: busy, eager: true)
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
    /// trước. Trang nhanh hay chậm, chỗ chưa biết hay trùng chỗ một terminal đã biết, trình duyệt gắn lại bộ gõ hay không:
    /// các ô nhận đúng những ký tự đã gõ như khi không theo dõi — không ký tự nào thêm, không ký tự nào mất — và không bao giờ
    /// có kết luận "nuốt phím". (Bản 1.15.6 soạn một ký tự không bề rộng làm dấu mốc: IME Lab 50069135202 bắt được nó nằm
    /// lại trong một ô — "h|e|<U+200B>|l|l|o".)
    func testAutoAdvanceCellsGetExactlyWhatWasTyped() {
        var composedInCells = 0, endedByPage = 0
        for (method, keys) in [(InputMethod.telex, "aaddoo abc"), (.vni, "hello abc"), (.vni, "1357 2468"), (.vni, "d9a1o6 abc"), (.vni, "kma9x2")] {
            for busy in [0.0, 0.012, 0.03, 0.06, 0.1] {
                for lag in [0.003, 0.012, 0.03] {
                    for ms in [35.0, 90, 200] {
                        for eager in [false, true] {
                            for reattaches in [false, true] {
                                func run(_ watching: Bool) -> GeckoPage {
                                    let page = GeckoPage(method, swallow: false, lag: lag, busy: busy, eager: eager)
                                    page.autoAdvance = true
                                    page.acks = Int(lag * 1000) % 2 == 0      // nửa số trường hợp: không đọc được gì lúc đang soạn
                                    page.reattaches = reattaches
                                    page.watching = watching
                                    page.type(keys, ms: ms)
                                    page.finish()
                                    page.pause(busy * 1000 * Double(keys.count) + 300)
                                    return page
                                }
                                let plain = run(false), watched = run(true)
                                let label = "\(keys.debugDescription) \(method), bận \(busy * 1000) ms, trễ \(lag * 1000) ms, \(ms) ms mỗi phím, chỗ đã biết: \(eager), gắn lại: \(reattaches)"
                                composedInCells += watched.probes
                                endedByPage += watched.pageEndedWhileComposing + watched.pageEndedAfterCommit
                                XCTAssertEqual(watched.cells, plain.cells, label)
                                XCTAssertEqual(watched.text, plain.text, label)
                                XCTAssertEqual(watched.terminalKeys, 0, label)
                                XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                                XCTAssertFalse(watched.cells.contains { hasControl($0) }, "\(label): \(watched.cells)")
                                XCTAssertTrue(watched.composedTexts.allSatisfy { $0.count == 1 && ($0.first!.isLetter || $0 == " ") }, "\(label): \(watched.composedTexts)")
                            }
                        }
                    }
                }
            }
        }
        XCTAssertTrue(composedInCells > 100 && endedByPage > 100,
                      "bài phải có đủ trường hợp chữ cái được soạn hộ rồi trang tự kết thúc lần soạn: \(composedInCells) lần soạn, \(endedByPage) lần trang tự kết thúc")
    }

    /// Ô tự viết lại `value` ở mỗi lần nhập (tự viết hoa): trang kết thúc lần soạn giữa chừng — chữ vẫn y như khi không theo
    /// dõi, ở mọi nhịp gõ và độ chậm.
    func testFieldThatRewritesItsValueGetsExactlyWhatWasTyped() {
        var composed = 0
        for keys in ["hello abc ", "nguyen van a ", "ab12 cd34 "] {
            for busy in [0.0, 0.012, 0.03, 0.06] {
                for lag in [0.003, 0.012, 0.03, 0.06] {
                    for ms in [35.0, 90, 200] {
                        for eager in [false, true] {
                            func run(_ watching: Bool) -> GeckoPage {
                                let page = GeckoPage(.vni, swallow: false, lag: lag, busy: busy, eager: eager)
                                page.uppercases = true
                                page.acks = Int(lag * 1000) % 2 == 0      // nửa số trường hợp: không đọc được gì lúc đang soạn
                                page.watching = watching
                                page.type(keys, ms: ms)
                                page.finish()
                                page.pause(busy * 1000 * Double(keys.count) + 300)
                                return page
                            }
                            let plain = run(false), watched = run(true)
                            let label = "\(keys.debugDescription) bận \(busy * 1000) ms, trễ \(lag * 1000) ms, \(ms) ms mỗi phím, chỗ đã biết: \(eager)"
                            composed += watched.probes
                            XCTAssertEqual(plain.text, keys.uppercased(), label)
                            XCTAssertEqual(watched.text, plain.text, label)
                            XCTAssertEqual(watched.terminalKeys, 0, label)
                            XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                        }
                    }
                }
            }
        }
        XCTAssertTrue(composed > 50, "bài phải có đủ trường hợp chữ cái được soạn hộ: \(composed)")
    }

    /// Đang ở terminal có bằng chứng, focus lặng lẽ sang một ô thường đang rỗng (bộ gõ không được gắn lại): ký tự đầu gõ vào
    /// đó được trang báo về — bằng chứng hết hiệu lực trước lần sửa đầu, không ký tự xoá nào vào ô thường.
    func testSilentFocusMoveToEmptyKeepingField() {
        let page = GeckoPage(.vni, swallow: true, eager: true)
        page.type("xin cha2o")
        XCTAssertEqual(page.line, "xin chào")
        page.silentlyBecomeKeeping()
        page.type(" d9a38ng ca61p ")
        page.finish()
        XCTAssertEqual(page.text, " đẳng cấp ")
        XCTAssertFalse(hasControl(page.text))
    }

    // MARK: Lần dò ở ô thường không được làm hỏng gì

    private static let suggestions = ["axyz", "tiendo", "toolbar", "tieuhoc"]

    /// Ô có gợi ý tự điền (hàng `firefoxac·coarse ac-tone` của IME Lab 49998100221: bản soạn ký tự không bề rộng làm gợi ý
    /// dính lại thành chữ thật — "á xyz"), mọi nhịp gõ và độ chậm của trang, chỗ chưa biết lẫn chỗ trùng một terminal đã
    /// biết: chỗ nào không theo dõi ra đúng thì có theo dõi cũng phải ra đúng — kể cả khi chữ cái đầu được soạn hộ hay phím
    /// tới lúc nó còn đang soạn. Không lần thay chữ nào được gửi lúc chữ cái còn đang soạn.
    func testFieldWithSuggestionsIsNeverWorseThanWithoutTheWatch() {
        var withProbe = 0, withCollision = 0, checked = 0
        for (keys, expect) in [("a1 ", "á "), ("tie61ng ", "tiếng "), ("a1 tie61ng to6i a2 ", "á tiếng tôi à "), ("to6i ", "tôi ")] {
            for busy in [0.0, 0.008, 0.012, 0.02, 0.04] {
                for lag in [0.003, 0.006, 0.012, 0.02] {
                    for ms in [12.0, 22, 30, 38, 50, 80, 130] {
                        for eager in [false, true] {
                            func run(_ watching: Bool) -> GeckoPage {
                                let page = GeckoPage(.vni, swallow: false, lag: lag, busy: busy, eager: eager)
                                page.suggestions = Self.suggestions
                                page.acks = Int(lag * 1000) % 2 == 0      // nửa số trường hợp: không đọc được gì lúc đang soạn
                                page.watching = watching
                                page.type(keys, ms: ms)
                                page.finish()
                                page.pause(busy * 1000 * Double(keys.count))
                                return page
                            }
                            let plain = run(false), watched = run(true)
                            let label = "\(keys.debugDescription) bận \(busy * 1000) ms, trễ \(lag * 1000) ms, \(ms) ms mỗi phím, chỗ đã biết: \(eager)"
                            if watched.probes > 0 { withProbe += 1 }
                            if watched.collisions > 0 { withCollision += 1 }
                            XCTAssertEqual(watched.editsWhileComposing, 0, label)
                            XCTAssertFalse(hasControl(watched.text), "\(label): \(watched.text.debugDescription)")
                            XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                            XCTAssertEqual(watched.terminalKeys, 0, label)
                            assertOnlyOwnLetters(watched, keys, label)
                            guard plain.typed == expect else { continue }
                            checked += 1
                            XCTAssertEqual(watched.typed, expect, "\(label) (\(watched.probes) lần dò, \(watched.collisions) lần chạm)")
                        }
                    }
                }
            }
        }
        XCTAssertTrue(withProbe > 20 && withCollision > 5 && checked > 100,
                      "bài phải có đủ trường hợp: \(withProbe) có chữ cái được soạn hộ, \(withCollision) chạm phím, \(checked) trường hợp chấm")
    }

    /// Lần đầu gõ ở một terminal vẽ trong trang (chỗ chưa biết): chữ cái thứ hai được soạn hộ vì bộ đệm vẫn rỗng sau chữ đầu
    /// — có kết luận trước phím dấu ở nhịp gõ thường, kể cả khi gõ xong từ rồi DỪNG ("cha2o", hàng `wterm-user` của IME
    /// Lab). Từ mà phím thứ hai đã là phím dấu ("d9…", "dd…", "a1"): lần sửa đầu đi đường ô web (dòng lệnh có rác một hai
    /// nhịp phím) rồi cả từ được sửa lại sau khi có kết luận. Dòng lệnh cuối cùng luôn đúng; dòng kế tiếp không còn rác nào.
    func testFirstEverWordInAWebTerminal() {
        let cases: [(InputMethod, String, String, String, Bool)] = [
            (.vni, "cha2o ", "chào ", "d9a38ng ca61p ", true), (.vni, "d9a38ng ca61p ", "đẳng cấp ", "d9a38ng ca61p ", false),
            (.telex, "ddawngr caaps ", "đẳng cấp ", "ddawngr caaps ", false), (.vni, "xin cha2o ", "xin chào ", "d9a38ng ca61p ", true),
            (.vni, "a1 nhe1 ", "á nhé ", "d9a38ng ca61p ", false), (.telex, "uwowcs gif ", "ước gì ", "ddawngr caaps ", false),
            (.vni, "tie61ng vie65t ", "tiếng việt ", "d9a38ng ca61p ", true),
        ]
        for (method, keys, want, next, clean) in cases {
            for ms in [45.0, 90, 120, 160] {
                let page = GeckoPage(method, swallow: true)
                page.type(keys, ms: ms)
                page.finish()
                let label = "\(keys.debugDescription) \(method), \(ms) ms mỗi phím"
                XCTAssertEqual(page.line, want, "\(label): \(page.shown)")
                XCTAssertTrue(page.eager, label)
                if clean, ms >= 90 {
                    XCTAssertEqual(page.repairs, 0, "\(label): kết luận có trước phím dấu — không có rác nào phải sửa lại")
                    XCTAssertTrue(page.shown.allSatisfy { s in !s.contains { $0.isNumber } }, "\(label): \(page.shown)")
                }
                assertOnlyOwnLetters(page, keys, label)
                // Dòng kế tiếp: chỗ này đã biết là terminal — chữ cái đầu lấy bằng chứng ngay, không rác, không phím thô nào.
                let before = page.shown.count
                page.type("⏎" + next, ms: ms)
                page.finish()
                XCTAssertEqual(page.line, "đẳng cấp ", label)
                if ms >= 90 {
                    XCTAssertTrue(page.shown[before...].allSatisfy { s in !s.contains { $0.isNumber } && !s.contains("dd") && !s.contains("dđ") && !s.contains("w") },
                                  "\(label): \(page.shown[before...])")
                }
            }
        }
    }

    /// Gõ một từ rồi DỪNG hẳn ở một terminal chưa biết: dòng lệnh đúng mà không cần phím nào nữa.
    func testFirstEverWordThenNothing() {
        for (keys, want) in [("cha2o", "chào"), ("xin cha2o", "xin chào"), ("tie61ng", "tiếng")] {
            for ms in [90.0, 120, 160] {
                let page = GeckoPage(.vni, swallow: true)
                page.type(keys, ms: ms)
                page.finish()
                XCTAssertEqual(page.line, want, "\(keys.debugDescription), \(ms) ms mỗi phím: \(page.shown)")
            }
        }
    }

    /// Chưa có bằng chứng, từ đầu tiên mà phím ĐẦU đã phải sửa (Telex "w" → "ư"): terminal nhận gì ở phím đó có trong bảng của
    /// sổ dòng lệnh (`Session.webLine`), nên có kết luận là cả dòng đúng.
    func testFirstEverWordStartingWithAnEdit() {
        for (keys, want) in [("xin w tuw uwowcs ", "xin ư tư ước "), ("w tuw uwowcs ", "ư tư ước ")] {
            for ms in [70.0, 110, 160] {
                let page = GeckoPage(.telex, swallow: true)
                page.type(keys, ms: ms)
                page.finish()
                XCTAssertEqual(page.line, want, "\(keys.debugDescription), \(ms) ms mỗi phím: \(page.shown)")
            }
        }
    }

    /// Chỗ chưa biết, gõ lệnh không dấu ở terminal: dòng lệnh không đổi gì — không ký tự nào thêm, mất hay lặp.
    func testPlainCommandsInAWebTerminal() {
        for ms in [12.0, 30, 45, 90, 160] {
            for eager in [false, true] {
                let page = GeckoPage(.vni, swallow: true, eager: eager)
                page.type("ls -la /tmp⏎git status⏎echo hello world⏎", ms: ms)
                page.finish()
                XCTAssertEqual(page.lines, ["ls -la /tmp", "git status", "echo hello world"], "\(ms) ms mỗi phím, chỗ đã biết: \(eager)")
            }
        }
    }

    /// Ô chat thường, trang báo chậm: tin đầu có thể có một chữ cái được soạn hộ, nhưng sau ⏎ gửi tin ô ấy đã cho thấy chữ —
    /// các tin sau không còn bị soạn hộ ở chữ cái đầu nữa, kể cả ở chỗ trùng một terminal đã biết.
    func testChatFieldIsLeftAloneAfterItHasShownText() {
        for lag in [0.018, 0.025, 0.035] {
            for eager in [false, true] {
                let page = GeckoPage(.vni, swallow: false, lag: lag, eager: eager)
                page.type("xin cha2o⏎")
                let first = page.probes
                XCTAssertTrue(first <= 1, "trễ \(lag * 1000) ms: \(first) lần dò ở tin đầu")
                page.type("d9a38ng ca61p⏎to6i d9i nhe1⏎a1⏎")
                page.pause(GeckoSwallowWatch.idleLimit * 1000 + 500)
                page.type("tie61ng vie65t ")
                page.finish()
                XCTAssertEqual(page.cells, ["xin chào", "đẳng cấp", "tôi đi nhé", "á"], "trễ \(lag * 1000) ms")
                XCTAssertEqual(page.typed, "tiếng việt ", "trễ \(lag * 1000) ms")
                XCTAssertEqual(page.probes, first, "trễ \(lag * 1000) ms, chỗ đã biết: \(eager): không thêm lần dò nào sau khi ô đã cho thấy chữ")
            }
        }
    }

    /// Ô thường vừa cho thấy chữ, ⏎, rồi focus lặng lẽ sang một terminal trong trang (bộ gõ không được gắn lại, không click):
    /// bằng chứng tới muộn hơn, nhưng dòng lệnh vẫn đúng — lần sửa đầu tới trước kết luận thì từ được sửa lại sau đó.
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

    /// Hàng nghiệm thu của người dùng ở chỗ CHƯA từng biết là terminal: vừa bấm vào terminal (click / mũi tên — đầu chuỗi
    /// của đường ô web chưa đáng tin), gõ "d9a38ng ca61p" làm từ đầu tiên. Lần sửa đầu tới trước mọi kết luận: nó đi đường ô
    /// web (giữ phím rồi chèn lại — terminal in phím bị giữ ở keydown, rồi in cả ký tự chèn lại), dòng lệnh có rác một hai
    /// nhịp phím; có kết luận thì cả dòng được sửa lại ĐÚNG TỪNG KÝ TỰ (bản trước không tính lần in ở keydown của phím bị
    /// giữ: xoá thiếu một ký tự, rác ở lại).
    func testFirstWordAfterAClickAtAnUnknownTerminal() {
        for (method, keys) in [(InputMethod.vni, "d9a38ng ca61p "), (.telex, "ddawngr caaps "), (.vni, "xin cha2o d9a38ng "), (.vni, "a1 nhe1 ")] {
            // (Gõ rất nhanh — 14 / 22 / 28 ms mỗi phím: lần sửa còn chờ được gửi ngay trong phím kế tiếp, ký tự của chính phím
            // đó không tới terminal — xem đầu `GeckoPage`.)
            for ms in [14.0, 22, 28, 45, 90, 130, 200] {
                for busy in [0.0, 0.004, 0.012] {
                    for click in [true, false] {
                        let page = GeckoPage(method, swallow: true, lag: 0.004, busy: busy)
                        if click { page.pointerActivity() }
                        page.type("→" + keys, ms: ms)
                        // Gõ nhanh hơn lần dò thì kết luận có thể chưa tới lúc hết bài: gõ tiếp một từ ở nhịp thường.
                        if ms < 45 {
                            page.pause(300)
                            page.type(method == .telex ? "nhes " : "nhe1 ", ms: 120)
                        }
                        page.finish()
                        let want = (method == .telex ? "đẳng cấp " : keys == "d9a38ng ca61p " ? "đẳng cấp "
                            : keys == "xin cha2o d9a38ng " ? "xin chào đẳng " : "á nhé ") + (ms < 45 ? "nhé " : "")
                        let label = "\(keys.debugDescription) \(method), \(ms) ms mỗi phím, bận \(busy * 1000) ms, click: \(click): \(page.probes) lần dò, \(page.repairs) lần sửa lại, \(page.verdicts): \(page.shown)"
                        XCTAssertEqual(page.line, want, label)
                        assertOnlyOwnLetters(page, keys, label)
                    }
                }
            }
        }
    }

    /// Trang kiểu fx.sh xử lý phần soạn và lần chốt của chữ cái dò trong CÙNG một nhịp (trang bận lâu hơn thời gian soạn):
    /// nó không báo gì, con trỏ trình duyệt tự tính ở lại sau đầu ô dù ô rỗng. Ô vẫn phải được coi là "rỗng, chưa có kết
    /// luận" — không thành "ô có chữ" (IME Lab 50118185040: cả một trang Firefox ra "d99a38ng ca661p" vì một lần như vậy) —
    /// và các từ đã gõ lúc chưa có kết luận được sửa lại hết khi kết luận tới, kể cả từ đã gõ xong trước đó.
    func testWordsTypedBeforeTheProofAreAllRepaired() {
        var late = 0, exact = 0, total = 0
        var wrong: [String] = []
        for busy in [0.025, 0.03, 0.045] {
            for ms in [70.0, 90, 120, 160] {
                for eager in [false, true] {
                    for keys in ["to6i d9ang go4 tie61ng vie65t ", "xin d9a38ng ca61p tuye65t d9o61i ", "d9a38ng ca61p "] {
                        let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: busy, eager: eager)
                        page.type(keys, ms: ms)
                        // Trang hết bận: lần dò kế tiếp có kết luận, phím sau đó sửa lại dòng lệnh.
                        page.busy = 0
                        page.pause(1200)
                        page.type("ro62i nhe1 ", ms: 120)
                        page.finish()
                        let want = (keys == "to6i d9ang go4 tie61ng vie65t " ? "tôi đang gõ tiếng việt "
                            : keys == "d9a38ng ca61p " ? "đẳng cấp " : "xin đẳng cấp tuyệt đối ") + "rồi nhé "
                        let label = "\(keys.debugDescription) bận \(busy * 1000) ms, \(ms) ms mỗi phím, chỗ đã biết: \(eager): \(page.probes) lần dò, \(page.repairs) lần sửa lại, \(page.verdicts)"
                        XCTAssertFalse(page.verdicts.contains(.keeping), label)
                        if page.repairs > 0 { late += 1 }
                        total += 1
                        if page.line == want { exact += 1 } else if wrong.count < 12 { wrong.append("\(label): \(page.line.debugDescription)") }
                        XCTAssertTrue(page.verdicts.contains(.swallow), label)
                        XCTAssertEqual(page.line, want, label)
                        assertOnlyOwnLetters(page, keys + "ro62i nhe1 ", label)
                    }
                }
            }
        }
        XCTAssertTrue(late > 10, "bài phải có đủ trường hợp kết luận tới muộn: \(late)")
        if ProcessInfo.processInfo.environment["GTV_DBG"] == "late" {
            print("kết luận muộn: \(late) / \(total), đúng trọn dòng: \(exact)")
            for w in wrong { print("   " + w) }
        }
    }

    /// Như trên, kiểu gõ Telex có từ tiếng Anh (bộ gõ khôi phục nó lúc hết từ — lần sửa ấy cũng vào terminal như rác khi
    /// chưa có kết luận): mọi từ được sửa lại đúng, từ tiếng Anh ra nguyên văn.
    func testEnglishWordsTypedBeforeTheProofAreRestored() {
        for busy in [0.03, 0.045] {
            for ms in [90.0, 130] {
                for (keys, want) in [("user ddawngr caaps ", "user đẳng cấp "), ("xin chaof user ", "xin chào user "), ("keeper tooi ", "keeper tôi ")] {
                    let page = GeckoPage(.telex, swallow: true, lag: 0.004, busy: busy)
                    page.type(keys, ms: ms)
                    page.busy = 0
                    page.pause(1200)
                    page.type("rooif nhes ", ms: 120)
                    page.finish()
                    let label = "\(keys.debugDescription) bận \(busy * 1000) ms, \(ms) ms mỗi phím: \(page.probes) lần dò, \(page.repairs) lần sửa lại, \(page.verdicts)"
                    XCTAssertTrue(page.verdicts.contains(.swallow), label)
                    XCTAssertEqual(page.line, want + "rồi nhé ", label)
                }
            }
        }
    }

    /// ⏎ ngay sau một từ tiếng Anh: Gecko đưa ⏎ cho terminal trước mọi chữ bộ gõ chèn trong cùng phím, nên từ phải trở lại các phím đã gõ TRƯỚC ⏎ ("user" ra "ủe" tới 1.16.0).
    func testEnglishWordThenReturn() {
        for (keys, want) in [("xin user⏎chaof ", "xin user⏎chào "), ("git status⏎", "git status⏎"), ("yes⏎", "yes⏎"), ("way⏎", "way⏎"), ("swap⏎", "swap⏎"), ("choose⏎", "choose⏎"), ("affair⏎", "affair⏎"),
                             ("xin users⏎", "xin users⏎"), ("sure⌫⌫⌫⌫cure⏎", "cure⏎"), ("user⌫⌫⌫⌫ddi⏎", "đi⏎"), ("user⌫s⏎", "uses⏎"), ("user⌫⌫⏎", "ú⏎"), ("user⌫⌫⌫owngs⏎", "ướng⏎"), ("tieengs⏎", "tiếng⏎"), ("cheese⌫⌫⌫⌫aof⏎", "chào⏎"),
                             ("tiesng⏎", "tiesng⏎"), ("chieuf⏎", "chieuf⏎"), ("chieefu⏎", "chiều⏎"), ("xin chaof⏎", "xin chào⏎")] {
            for ms in [80.0, 130] {
                let page = GeckoPage(.telex, swallow: true, lag: 0.004, busy: 0.004)
                page.type("xin baj ", ms: ms); page.pause(400)
                page.type(keys, ms: ms)
                page.finish()
                XCTAssertTrue(page.verdicts.contains(.swallow), keys)
                XCTAssertEqual(page.lines.map { $0 + "⏎" }.joined() + page.line, "xin bạ " + want, "\(keys) nhịp \(ms)")
            }
        }
    }

    /// Các trạng thái giữa chừng của chữ tiếng Việt không bị trả về phím gõ.
    func testEndsRaw() {
        func state(_ keys: String, _ m: InputMethod = .telex) -> Bool { let e = Engine(options: EngineOptions(method: m)); for c in keys { _ = e.process(c) }; return e.endsRaw }
        for keys in ["user", "yes", "way", "swap", "choose", "cursor", "two⌫", "affair", "sure", "wo", "we", "kings"].map({ $0.replacingOccurrences(of: "⌫", with: "") }) where keys != "two" && keys != "wo" { XCTAssertTrue(state(keys), keys) }
        for keys in ["tiee", "tiees", "ties", "chieef", "chief".replacingOccurrences(of: "f", with: ""), "nguwow", "nguwowf", "tuw", "tuwow", "uow", "huow", "thuowr", "ddieej", "nghieej", "quyeef", "khuyeen", "hoaf", "tooi", "aw", "aa", "ddaw", "hoaw", "xuaa", "gif", "quas", "rooif", "yee", "yees", "two", "hienr"] { XCTAssertFalse(state(keys), keys) }
        for keys in ["tie6", "tie61", "tie1", "d9u7", "ngu7o72", "nguo7", "d9ie6", "hoa8", "xua6", "quye6", "ye6", "ye61", "a1", "hue6"] { XCTAssertFalse(state(keys, .vni), keys) }
        for keys in ["king1", "room1"] { XCTAssertTrue(state(keys, .vni), keys) }
    }

    /// Soi một trường hợp (chỉ chạy khi có biến môi trường GTV_DBG): in từng trạng thái của trang và nhật ký phiên gõ.
    func testZZDebugCase() {
        guard let which = ProcessInfo.processInfo.environment["GTV_DBG"] else { return }
        func dump(_ page: GeckoPage, _ label: String) {
            print("== \(label): chữ \(page.text.debugDescription) dòng \(page.line.debugDescription) ô \(page.cells) lần dò \(page.probes) kết luận \(page.verdicts) sửa lại \(page.repairs)")
            print("   \(page.shown)")
        }
        switch which {
        case "enter-silent":
            let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: 0, eager: true)
            page.session.log = { print("   [log] \($0)") }
            page.type("xin ban be ")
            page.pause(200)
            page.type("⏎")
            page.pause(100)
            page.silentlyBecomeKeeping()
            print("--- sang ô thường")
            page.type("d9a38ng ca61p ")
            page.finish()
            page.pause(600)
            dump(page, which)
        case "late-one":
            let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: 0.045, eager: false)
            page.session.log = { print("   [log] \($0)") }
            page.session.trace = { print("   [trace] \($0)") }
            page.debug = true
            page.type("d9a38ng ca61p ", ms: 90)
            page.busy = 0
            page.pause(1200)
            print("--- trang hết bận")
            page.type("ro62i nhe1 ", ms: 120)
            page.finish()
            dump(page, which)
        case "fast-cold":
            let page = GeckoPage(.vni, swallow: true, lag: 0.004, busy: 0)
            page.session.log = { print("   [log] \($0)") }
            page.session.trace = { print("   [trace] \($0)") }
            page.debug = true
            page.type("→xin cha2o d9a38ng ", ms: 14)
            page.pause(300)
            print("--- nhịp thường")
            page.type("nhe1 ", ms: 120)
            page.finish()
            dump(page, which)
        case "replay":
            // GTV_DBG_KEYS, GTV_DBG_RHYTHM (ms, cách nhau dấu phẩy), GTV_DBG_LAG / GTV_DBG_BUSY (ms), GTV_DBG_EAGER,
            // GTV_DBG_SWALLOW, GTV_DBG_METHOD (vni / telex), GTV_DBG_ACKS, GTV_DBG_TAIL (gõ thêm sau 700 ms nghỉ).
            let env = ProcessInfo.processInfo.environment
            let keys = env["GTV_DBG_KEYS"] ?? "d9i⏎d9a6u "
            let rhythm = (env["GTV_DBG_RHYTHM"] ?? "").split(separator: ",").compactMap { Double($0) }
            let lag = (Double(env["GTV_DBG_LAG"] ?? "") ?? 4) / 1000
            let busy = (Double(env["GTV_DBG_BUSY"] ?? "") ?? 0) / 1000
            let swallow = env["GTV_DBG_SWALLOW"] == "1"
            let method: InputMethod = env["GTV_DBG_METHOD"] == "telex" ? .telex : .vni
            for watching in (env["GTV_DBG_WATCH"] == "1" ? [true] : [false, true]) {
                let page = GeckoPage(method, swallow: swallow, lag: lag, busy: busy, eager: env["GTV_DBG_EAGER"] == "1")
                page.watching = watching
                page.acks = env["GTV_DBG_ACKS"] != "0"
                if let hz = Double(env["GTV_DBG_FRAME"] ?? ""), hz > 0 { page.frame = 1 / hz }
                page.framePhase = (Double(env["GTV_DBG_PHASE"] ?? "") ?? 0) / 1000
                page.readCost = (Double(env["GTV_DBG_READCOST"] ?? "") ?? 0) / 1000
                print("--- theo dõi: \(watching)")
                page.session.log = { print("   [log] \($0)") }
                page.session.trace = { print("   [trace] \($0)") }
                page.debug = true
                var i = 0
                page.type(keys) {
                    defer { i += 1 }
                    return i < rhythm.count ? rhythm[i] : 90
                }
                if let tail = env["GTV_DBG_TAIL"] {
                    page.busy = 0
                    page.pause(700)
                    page.type(tail, ms: 130)
                }
                page.finish()
                page.pause(busy * 1000 * Double(keys.count) + 600)
                dump(page, "\(which) theo dõi \(watching)")
            }
        case "slow-keep":
            for watching in [false, true] {
                let page = GeckoPage(.vni, swallow: false, lag: 0.2, busy: 0, eager: true)
                page.watching = watching
                page.acks = true
                print("--- theo dõi: \(watching)")
                page.session.log = { print("   [log] \($0)") }
                page.type("d9i⏎d9a6u ", ms: 35)
                page.finish()
                page.pause(600)
                dump(page, "\(which) theo dõi \(watching)")
            }
        default:
            break
        }
    }

    /// Terminal vẽ trong trang, mọi nhịp gõ lẫn lộn (6–160 ms mỗi phím, đổi ở từng phím), trang nhanh hay bận, chỗ đã biết
    /// hay chưa, đầu chuỗi đáng tin hay không: lúc chưa có kết luận dòng lệnh có thể có rác của đường ô web, nhưng một khi
    /// kết luận tới (ở từ gõ thong thả cuối bài) thì CẢ DÒNG phải đúng — sổ dòng lệnh (`Session.webLine`) phải khớp từng ký
    /// tự với thứ terminal thật sự nhận, ở mọi đường gửi (thay chữ trong phím, giữ phím rồi chèn lại trong / ngoài phím,
    /// lần sửa bị giữ vì chữ cái của lần dò đang soạn, sửa lúc hết từ).
    func testAnyTypingRhythmEndsWithACorrectLine() {
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next() -> UInt64 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return seed >> 33
        }
        // (GTV_FUZZ_ROUNDS / GTV_FUZZ_SEED: chạy rộng hơn, hạt giống khác, lúc soi tay.)
        let rounds = Int(ProcessInfo.processInfo.environment["GTV_FUZZ_ROUNDS"] ?? "") ?? 60
        if let s = ProcessInfo.processInfo.environment["GTV_FUZZ_SEED"], let v = UInt64(s) { seed = v }
        let gaps: [Double] = [6, 10, 14, 22, 30, 45, 70, 110, 160]
        let texts: [(InputMethod, String, String)] = [
            (.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "xin cha2o ba5n ", "xin chào bạn "),
            (.vni, "tie61ng vie65t a1 ", "tiếng việt á "), (.vni, "to6i d9ang go4 ", "tôi đang gõ "),
            (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "xin chaof banj ", "xin chào bạn "),
            (.vni, "a1 o6ng u7o71c ", "á ông ước "), (.telex, "user tooi ", "user tôi "),
            // Từ mà phím ĐẦU đã phải sửa (Telex "w" → "ư").
            (.telex, "xin w tuw ", "xin ư tư "), (.telex, "wng dungj ", "ưng dụng "), (.telex, "w wa wf ", "ư ưa ừ "),
        ]
        var wrong: [String] = []
        var cases = 0, late = 0
        for round in 0..<rounds {
            for (method, keys, want) in texts {
                for busy in [0.0, 0.006, 0.03] {
                    for arrow in [false, true] {
                        let eager = next() % 2 == 0
                        let page = GeckoPage(method, swallow: true, lag: 0.004, busy: busy, eager: eager)
                        // Nửa số trường hợp: trang báo về theo nhịp vẽ (60 / 120 Hz, pha bất kỳ), lần đọc đầu tới chậm.
                        let frames: [Double] = [0, 0, 1.0 / 60, 1.0 / 120]
                        page.frame = frames[Int(next() % 4)]
                        page.framePhase = Double(next() % 16) / 1000
                        page.readCost = [0, 0.001, 0.003, 0.006][Int(next() % 4)]
                        if page.frame > 0 { page.lag = 0.0005 }
                        var used: [Int] = []
                        page.type((arrow ? "→" : "") + keys) {
                            let g = gaps[Int(next() % UInt64(gaps.count))]
                            used.append(Int(g))
                            return g
                        }
                        // Một từ gõ thong thả: kết luận chắc chắn có, dòng lệnh được sửa lại nếu còn gì sai.
                        page.busy = 0
                        page.pause(700)
                        page.type(method == .telex ? "rooif nhes " : "ro62i nhe1 ", ms: 130)
                        page.finish()
                        cases += 1
                        if page.repairs > 0 { late += 1 }
                        if page.line != want + "rồi nhé " || !page.verdicts.contains(.swallow) {
                            if wrong.count < 10 {
                                wrong.append("vòng \(round) \(keys.debugDescription) \(method), bận \(busy * 1000) ms, mũi tên: \(arrow), chỗ đã biết: \(eager), nhịp vẽ \(page.frame > 0 ? Int(1 / page.frame) : 0) Hz pha \(Int(page.framePhase * 1000)) ms đọc chậm \(Int(page.readCost * 1000)) ms, nhịp \(used): \(page.line.debugDescription) (\(page.probes) lần dò, \(page.repairs) lần sửa lại, \(page.verdicts))")
                            } else {
                                wrong.append("")
                            }
                        }
                    }
                }
            }
        }
        XCTAssertTrue(wrong.isEmpty, "\(wrong.count) / \(cases) trường hợp sai:\n" + wrong.filter { !$0.isEmpty }.joined(separator: "\n"))
        XCTAssertTrue(late > 200, "bài phải có đủ trường hợp dòng lệnh được sửa lại sau khi có kết luận: \(late) / \(cases)")
    }

    /// Ô THƯỜNG của Gecko, mọi nhịp gõ lẫn lộn (6–160 ms mỗi phím, đổi ở từng phím), trang nhanh, chậm hay bận, chỗ con trỏ
    /// trùng một terminal đã biết hay không: việc theo dõi không bao giờ làm chữ tệ hơn khi không theo dõi — mọi trường hợp
    /// bản không theo dõi ra đúng chữ thì bản theo dõi cũng ra đúng chữ ấy; không bao giờ kết luận "nuốt phím", không phím
    /// nào đi đường terminal, không ký tự điều khiển nào vào trang.
    func testAnyTypingRhythmNeverMakesAKeepingFieldWorse() {
        var seed: UInt64 = 0xD1B54A32D192ED03
        func next() -> UInt64 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return seed >> 33
        }
        let rounds = Int(ProcessInfo.processInfo.environment["GTV_FUZZ_ROUNDS"] ?? "") ?? 30
        if let s = ProcessInfo.processInfo.environment["GTV_FUZZ_SEED"], let v = UInt64(s) { seed = v }
        let gaps: [Double] = [6, 10, 14, 22, 30, 45, 70, 110, 160]
        let texts: [(InputMethod, String, [String], String)] = [
            (.vni, "d9a38ng ca61p ", [], "đẳng cấp "), (.vni, "xin cha2o ba5n ", [], "xin chào bạn "),
            (.vni, "tie61ng vie65t a1 ", [], "tiếng việt á "), (.telex, "ddawngr caaps ", [], "đẳng cấp "),
            (.telex, "xin chaof banj ", [], "xin chào bạn "), (.vni, "hello world ", [], "hello world "),
            (.vni, "d9i⏎d9a6u ", ["đi"], "đâu "), (.telex, "user tooi ", [], "user tôi "),
        ]
        var worse: [String] = []
        var cases = 0, both = 0, better = 0, differ = 0, probed = 0
        for round in 0..<rounds {
            for (method, keys, cells, want) in texts {
                for (lag, busy) in [(0.004, 0.0), (0.012, 0), (0.03, 0), (0.12, 0), (0.004, 0.03)] {
                    let eager = next() % 2 == 0
                    // Nhịp của người gõ: hai phím có thể tới sát nhau (gõ lăn, 6–14 ms), nhưng không phải ba phím liền — phím
                    // sau một cặp gõ lăn cách ít nhất 45 ms. (Dồn bốn năm phím trong 30 ms lên một trang báo chậm 120 ms thì
                    // trang chậm hơn mức đường ô web theo được — `Session.webLagLimit` — có hay không có bộ theo dõi: ở đó kết
                    // quả của hai bản khác nhau theo cả hai chiều, không nói lên điều gì.)
                    var short = false
                    let rhythm: [Double] = keys.map { _ in
                        var g = gaps[Int(next() % UInt64(gaps.count))]
                        if short, g < 45 { g = 45 }
                        short = g < 22
                        return g
                    }
                    // Nửa số trường hợp: trang báo về theo nhịp vẽ (60 / 120 Hz, pha bất kỳ), lần đọc đầu tới chậm.
                    let frame = [0, 0, 1.0 / 60, 1.0 / 120][Int(next() % 4)]
                    let phase = Double(next() % 16) / 1000
                    let readCost = [0, 0.001, 0.003, 0.006][Int(next() % 4)]
                    func run(_ watching: Bool) -> GeckoPage {
                        let page = GeckoPage(method, swallow: false, lag: lag, busy: busy, eager: eager)
                        page.watching = watching
                        page.acks = round % 2 == 0
                        page.frame = frame
                        page.framePhase = phase
                        page.readCost = readCost
                        var i = 0
                        page.type(keys) {
                            defer { i += 1 }
                            return rhythm[i]
                        }
                        page.finish()
                        page.pause(busy * 1000 * Double(keys.count) + 600)
                        return page
                    }
                    let plain = run(false), watched = run(true)
                    cases += 1
                    if watched.probes > 0 { probed += 1 }
                    let label = "vòng \(round) \(keys.debugDescription) \(method), trễ \(lag * 1000) ms, bận \(busy * 1000) ms, chỗ đã biết: \(eager), nhịp vẽ \(frame > 0 ? Int(1 / frame) : 0) Hz pha \(Int(phase * 1000)) ms đọc chậm \(Int(readCost * 1000)) ms, nhịp \(rhythm.map { Int($0) })"
                    XCTAssertFalse(watched.verdicts.contains(.swallow), label)
                    XCTAssertEqual(watched.terminalKeys, 0, label)
                    XCTAssertEqual(watched.editsWhileComposing, 0, label)
                    XCTAssertFalse(hasControl(watched.text), "\(label): \(watched.text.debugDescription)")
                    let plainRight = plain.text == want && plain.cells == cells
                    let watchedRight = watched.text == want && watched.cells == cells
                    if plainRight, watchedRight { both += 1 }
                    if !plainRight, watchedRight { better += 1 }
                    if !plainRight, !watchedRight, (watched.text != plain.text || watched.cells != plain.cells) { differ += 1 }
                    if plainRight, !watchedRight {
                        worse.append(worse.count < 10 ? "\(label): \(watched.cells) \(watched.text.debugDescription) (\(watched.probes) lần dò, \(watched.collisions) phím tới lúc đang soạn, \(watched.verdicts))" : "")
                    }
                }
            }
        }
        if ProcessInfo.processInfo.environment["GTV_DBG"] == "fuzz" {
            print("ô thường, nhịp ngẫu nhiên: \(cases) trường hợp — cả hai đúng \(both), chỉ bản theo dõi đúng \(better), cả hai sai mà khác nhau \(differ), bản theo dõi tệ hơn \(worse.count); có lần dò: \(probed)")
        }
        XCTAssertTrue(worse.isEmpty, "\(worse.count) / \(cases) trường hợp bản theo dõi tệ hơn:\n" + worse.filter { !$0.isEmpty }.joined(separator: "\n"))
        XCTAssertTrue(probed > 100, "bài phải có đủ trường hợp có chữ cái được soạn hộ: \(probed) / \(cases)")
    }

    /// Ô thường tự xoá khi ⏎ (ô chat), trang CHẬM (báo về sau 120 ms), ⏎ tới ngay sau một chữ cái đang được soạn hộ: lúc đó
    /// con trỏ trình duyệt trả lời là chỗ nó tự tính (trước chữ trang đã báo). Chuỗi của dòng kế tiếp vẫn phải bắt đầu ở vị
    /// trí đáng tin như khi không theo dõi — không thì từ đầu của dòng đó nằm nguyên văn ("d9a6u") mãi. (Các nhịp này do bài
    /// nhịp ngẫu nhiên `testAnyTypingRhythmNeverMakesAKeepingFieldWorse` tìm ra với hạt giống khác.)
    func testEnterRightAfterAProbedLetterOnASlowKeepingPage() {
        let rhythms: [[Double]] = [
            [110, 70, 45, 14, 160, 14, 22, 70, 14, 45], [14, 22, 70, 30, 160, 30, 30, 160, 160, 45],
            [70, 30, 70, 70, 160, 45, 70, 14, 160, 22], [110, 70, 45, 14, 160, 30, 45, 70, 160, 22],
        ]
        for rhythm in rhythms {
            func run(_ watching: Bool) -> GeckoPage {
                let page = GeckoPage(.vni, swallow: false, lag: 0.12, busy: 0, eager: true)
                page.watching = watching
                var i = 0
                page.type("d9i⏎d9a6u ") {
                    defer { i += 1 }
                    return rhythm[i]
                }
                page.finish()
                page.pause(600)
                return page
            }
            let plain = run(false), watched = run(true)
            let label = "nhịp \(rhythm.map { Int($0) }): \(watched.probes) lần dò, \(watched.collisions) phím tới lúc đang soạn"
            XCTAssertEqual(plain.text, "đâu ", label)
            XCTAssertEqual(watched.text, "đâu ", label)
            XCTAssertEqual(watched.cells, ["đi"], label)
            XCTAssertTrue(watched.probes > 0, label)
            XCTAssertFalse(watched.verdicts.contains(.swallow), label)
        }
    }

    /// Trang kiểu fx.sh báo về theo NHỊP VẼ (60 / 120 Hz, mọi pha), và lần đọc đầu của bộ gõ sau khi chốt tới trình duyệt
    /// chậm 1–6 ms: lần trang báo "đã xoá trắng ô" có khi tới TRƯỚC lần đọc đó — bộ gõ không lần nào đọc được chữ của mình
    /// trong ô, cũng không lần nào thấy con trỏ còn ở chỗ trình duyệt tự tính (Firefox / Zen / LibreWolf thật, IME Lab
    /// 50205313078: 161 / 492 lần dò như vậy, cả dòng ra "d9a38ng ca61p"). Con trỏ ở đầu ô sau lần chốt vẫn là bằng chứng:
    /// lúc chốt trình duyệt đã tự đặt nó ra sau chữ, chỉ lần báo của trang mới đưa nó về. Từ đầu tiên phải đúng ngay, ở mọi
    /// pha — và ô thường báo về cùng kiểu thì không bao giờ bị coi là ô nuốt phím.
    func testPageThatReportsOncePerFrame() {
        var firstProbe = 0, cases = 0
        for frame in [1.0 / 60, 1.0 / 120] {
            for phase in stride(from: 0.0, to: frame, by: 0.001) {
                for readCost in [0.001, 0.003, 0.006] {
                    for (method, keys) in [(InputMethod.vni, "d9a38ng ca61p "), (.telex, "ddawngr caaps ")] {
                        let page = GeckoPage(method, swallow: true, lag: 0.0005, eager: true)
                        page.frame = frame
                        page.framePhase = phase
                        page.readCost = readCost
                        page.type(keys, ms: 110)
                        page.finish()
                        let label = "\(method), nhịp \(Int(1 / frame)) Hz pha \(Int(phase * 1000)) ms, đọc chậm \(Int(readCost * 1000)) ms: \(page.probes) lần dò, \(page.repairs) lần sửa lại, \(page.verdicts)"
                        cases += 1
                        if page.probes == 1 { firstProbe += 1 }
                        XCTAssertEqual(page.line, "đẳng cấp ", label)
                        XCTAssertEqual(page.repairs, 0, "\(label): không phím thô nào ra dòng lệnh rồi mới được sửa")
                        XCTAssertTrue(page.shown.allSatisfy { !$0.contains("9") && !$0.contains("dd") && !$0.contains("dđ") }, "\(label): \(page.shown)")
                        // Ô thường, cùng nhịp báo: chữ y như khi không theo dõi, không kết luận "nuốt phím".
                        func plain(_ watching: Bool) -> GeckoPage {
                            let p = GeckoPage(method, swallow: false, lag: 0.0005, eager: true)
                            p.frame = frame
                            p.framePhase = phase
                            p.readCost = readCost
                            p.watching = watching
                            p.type(keys, ms: 110)
                            p.finish()
                            return p
                        }
                        let off = plain(false), on = plain(true)
                        XCTAssertEqual(on.text, off.text, label)
                        XCTAssertEqual(on.text, "đẳng cấp ", label)
                        XCTAssertFalse(on.verdicts.contains(.swallow), label)
                        XCTAssertEqual(on.terminalKeys, 0, label)
                    }
                }
            }
        }
        XCTAssertEqual(firstProbe, cases, "kết luận phải có ngay ở lần dò đầu tiên")
    }

    /// Mô hình trang kiểu fx.sh phải cho ĐÚNG những gì Firefox / Zen / LibreWolf thật cho ở lượt đối chứng tắt theo dõi
    /// (IME Lab 50205357959 — trang thử kiểu wterm và fx.sh thật ra giống nhau từng ký tự): sổ dòng lệnh của phiên gõ
    /// (`Session.webLine`) được kiểm bằng mô hình này, mô hình sai thì lần sửa lại xoá thừa / thiếu ký tự trên máy thật.
    /// Đầu chuỗi đáng tin (bộ gõ vừa được gắn vào ô, gõ luôn) và chưa đáng tin (có phím mũi tên trước đó).
    func testModelMatchesTheRealControlArm() {
        let rows: [(InputMethod, String, Double, String)] = [
            (.vni, "d9a38ng ca61p ", 110, "dđđaảảẳẳng ca66p "),
            (.telex, "ddawngr caaps ", 110, "dđđaăăngẳng caaas "),
            (.vni, "xin cha2o to6i d9ang go4 ", 100, "xin chaàào toôôi dđđang goõõ "),
            (.vni, "tie61ng vie65t a1 ", 100, "tieêêếếng vie66t a11 "),
            (.vni, "cha2o ", 120, "chaàào "),
            (.vni, "ls -la /tmp ", 80, "ls -la /tmp "),
            (.vni, "→d9a38ng ca61p ", 110, "d99a38ng ca661p "),
            (.telex, "→ddawngr caaps ", 110, "dddawngr caaaps "),
            (.vni, "→xin cha2o to6i d9ang go4 ", 100, "xin cha22o to66i d99ang go44 "),
            (.vni, "→cha2o", 120, "cha22o"),
            (.vni, "→xin d9a38ng ca61p ", 100, "xin d99a38ng ca661p "),
        ]
        for (method, keys, ms, real) in rows {
            let page = GeckoPage(method, swallow: true)
            page.watching = false
            page.session.webLagKeys = 8         // bản đo được lúc đó
            page.type(keys, ms: ms)
            page.finish()
            page.pause(1200)
            XCTAssertEqual(page.line, real, "\(keys.debugDescription) \(method), \(ms) ms mỗi phím: \(page.shown)")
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

/// Terminal xterm.js trong Firefox / Zen / LibreWolf (`GeckoSwallowWatch.looksLikeXterm`): ô nhập ẩn giữ dấu cách, chữ hoa và chữ bộ gõ đưa.
final class GeckoXtermTests: XCTestCase {
    private var watch = GeckoSwallowWatch()
    private var now = 10.0
    /// Chữ trang đã báo.
    private var text = ""

    override func setUp() {
        watch = GeckoSwallowWatch()
        now = 10
        text = ""
    }

    private func look() -> Bool {
        let units = Array(text.utf16)
        return watch.looksLikeXterm(caret: units.count, now: now) { at, n in
            at >= 0 && n > 0 && at + n <= units.count ? String(decoding: units[at..<(at + n)], as: UTF16.self) : nil
        }
    }

    /// Một phím: xem ô, ghi nhận bộ gõ kết luận gì, rồi phím đưa `typed` vào ô; ô có thêm `stays`.
    @discardableResult
    private func key(_ typed: String, stays: String, composed: Bool = false) -> Bool {
        now += 0.11
        let xterm = look()
        watch.keyBegan(cacheEmpty: xterm || text.isEmpty, now: now)
        if xterm { watch.typesIntoXterm() }
        let proof = watch.swallowed
        watch.received(typed, composed: composed)
        text += stays
        return proof
    }

    /// Nhật ký IME Lab 50999840600: "x" đi thẳng, "i" được soạn hộ, "n" đi thẳng, dấu cách nằm lại.
    func testRecognisedFromWhatStays() {
        XCTAssertFalse(key("x", stays: ""))
        XCTAssertFalse(key("i", stays: "i", composed: true))
        XCTAssertFalse(look(), "chữ vừa đưa: wterm cũng cho thấy vậy trong vài mili giây")
        XCTAssertTrue(key("n", stays: ""), "một phím sau nó vẫn còn đó")
        XCTAssertTrue(key(" ", stays: " "))
        XCTAssertTrue(watch.keepsSome)
        for c in "cha" { XCTAssertTrue(key(String(c), stays: "")) }
        XCTAssertTrue(key("2\u{7f}\u{7f}à", stays: "2\u{7f}\u{7f}à"))
        XCTAssertTrue(key("o", stays: ""))
        // ⏎ xoá trắng ô; nghỉ tay lâu, click: vẫn là ô ấy (Gecko gắn lại bộ gõ mỗi lần focus đổi).
        watch.lineEnded()
        text = ""
        now += 9
        watch.disturbed(now: now)
        watch.changedOtherwise()
        XCTAssertTrue(key("d", stays: ""))
        XCTAssertTrue(watch.keepsSome)
        watch.reattached()
        XCTAssertFalse(watch.keepsSome)
    }

    /// Trang tự xoá trắng ô (dán chữ, trang dọn terminal) sau khi đã biết nó là xterm.js: vẫn là nó — IME Lab 51009920807, mọi từ sau đó
    /// bị coi là gõ ở wterm rồi ra chữ đôi.
    func testPageEmptiesTheField() {
        for c in "ls" { key(String(c), stays: "") }
        key(" ", stays: " ")
        XCTAssertTrue(key("a", stays: ""))
        for _ in 0..<4 {
            text = ""
            now += 0.7
            for c in "cha" { XCTAssertTrue(key(String(c), stays: "")) }
            XCTAssertTrue(key("2\u{7f}\u{7f}à", stays: "2\u{7f}\u{7f}à"))
            XCTAssertTrue(key("o", stays: ""))
            XCTAssertTrue(key(" ", stays: " "))
            XCTAssertTrue(watch.keepsSome)
        }
    }

    /// Mũi tên trước từ đầu tiên: ô rỗng thì vẫn biết trong đó có gì.
    func testArrowBeforeTheFirstWord() {
        now += 0.11
        _ = look()
        watch.keyBegan(cacheEmpty: true, now: now)
        watch.changedOtherwise()
        now += 0.7
        XCTAssertFalse(key("c", stays: ""))
        XCTAssertFalse(key("h", stays: "h", composed: true))
        XCTAssertFalse(key("a", stays: ""))
        XCTAssertTrue(key("2", stays: ""), "phím dấu của chính từ đầu tiên")
        XCTAssertTrue(watch.keepsSome)
    }

    /// Terminal tự xoá trắng ô (wterm) mà trang khựng một lần đúng lúc nên bị tưởng là xterm.js: hai chữ đưa sau đó không nằm lại là biết. Và
    /// ngược lại: tưởng là wterm mà chữ nằm lại lâu thì xét lại từ đầu.
    func testKindIsNeverLatched() {
        XCTAssertFalse(key("x", stays: ""))
        XCTAssertFalse(key("i", stays: "i", composed: true))
        XCTAssertFalse(key("n", stays: ""))
        XCTAssertTrue(key("g", stays: ""))                          // trang khựng: "i" vẫn còn đó sau hơn 60 ms
        XCTAssertTrue(watch.keepsSome)
        text = ""
        key("a", stays: "")
        // (Gõ liền tay mà ô còn trống thì có thể chỉ là trang đang bận, chưa tới lượt chữ ấy — lâu tới 100 ms một phím: chưa nói lên gì.)
        for _ in 0..<3 {
            key("a\u{7f}\u{7f}à", stays: "")
            key("o", stays: "")
        }
        XCTAssertTrue(watch.keepsSome, "trang bận")
        key("a\u{7f}\u{7f}à", stays: "")
        now += 0.3
        key("o", stays: "")
        XCTAssertTrue(watch.keepsSome, "một lần có thể chỉ là trang vừa xoá ô")
        key("o\u{7f}\u{7f}ồ", stays: "")
        now += 0.3
        key("n", stays: "")
        XCTAssertFalse(watch.keepsSome)
        // Giờ thì chữ nằm lại: xét lại.
        for c in "di" { key(String(c), stays: "") }
        key("i\u{7f}\u{7f}ì", stays: "i\u{7f}\u{7f}ì")
        for c in " muon" { key(String(c), stays: c == " " ? " " : "") }
        for c in " mua " { key(String(c), stays: c == " " ? " " : "") }
        XCTAssertTrue(watch.keepsSome)
    }

    /// Ô chat của trang chậm: ⏎ rồi gõ "h " ngay, trang xoá trắng ô muộn cuốn mất "h" — ô chỉ còn dấu cách.
    func testLateClearAfterEnter() {
        for c in "anh" { key(String(c), stays: String(c)) }
        setUp()                                             // (gắn lại: chưa biết gì về ô)
        now += 0.1
        _ = look()
        watch.keyBegan(cacheEmpty: true, now: now)
        watch.lineEnded()
        watch.keyEnded(.lineEnd, now: now)
        XCTAssertFalse(key("h", stays: ""))
        XCTAssertFalse(key(" ", stays: " "))
        for c in "test " { XCTAssertFalse(key(String(c), stays: String(c)), "\(c)") }
        XCTAssertFalse(watch.keepsSome)
    }

    /// Ô thường có sẵn "x ", trang chậm: "em" ⌫⌫⌫ xoá cả dấu cách có sẵn, gõ lại nó rồi "dd" → "đ". Đếm từ mốc cũ thì lệch một ký tự và "đ"
    /// trông như chữ duy nhất còn lại của "đd".
    func testBackspaceBeyondTheOldText() {
        text = "x "
        for c in "em" { XCTAssertFalse(key(String(c), stays: "")) }
        for _ in 0..<3 { now += 0.1; _ = look(); watch.keyBegan(cacheEmpty: false, now: now); watch.backspaced() }
        text = "x"
        XCTAssertFalse(key(" ", stays: " "))
        XCTAssertFalse(key("d", stays: ""))
        now += 0.1
        _ = look()
        watch.keyBegan(cacheEmpty: false, now: now)
        watch.replaced(at: 2, length: 1, with: "đ")
        text = "x đ"
        for c in "ang" { XCTAssertFalse(key(String(c), stays: String(c)), "\(c)") }
        XCTAssertFalse(watch.keepsSome)
    }

    /// Trang xoá trắng ô thường đúng một lần, ngay sau chữ đầu tiên, trước khi kịp báo nó: chữ gõ tiếp trông như ô xterm.js. Chữ thường hiện ra
    /// trong ô là biết đã nhầm — thôi gõ kiểu terminal hẳn, và chuỗi đã lỡ đưa thì dọn (người rà độc lập tìm ra, 2026-12-22).
    func testPageEmptiesTheFieldOnce() {
        XCTAssertFalse(key("x", stays: ""))
        XCTAssertFalse(key("d", stays: "d", composed: true))
        now += 0.025
        XCTAssertFalse(look())                                          // (lần dò đọc ô ngay sau khi chốt chữ cái)
        XCTAssertTrue(key("9\u{7f}\u{7f}đ", stays: "9\u{7f}\u{7f}đ"), "đến đây hai loại ô trông y như nhau")
        key("i", stays: "i")
        now += 0.11
        XCTAssertFalse(look())
        XCTAssertFalse(look())                                          // (lần xem trên có thể là của một hẹn giờ: phím sau vẫn phải dọn)
        XCTAssertEqual(watch.takeStained(), "d9\u{7f}\u{7f}đi")
        XCTAssertEqual(watch.cleaned("d9\u{7f}\u{7f}đi"), "đi")
        text = "đi"
        for c in " tooi ddi " { XCTAssertFalse(key(String(c), stays: String(c)), "\(c)") }
        XCTAssertNil(watch.stained)
        XCTAssertFalse(watch.keepsSome)
        XCTAssertTrue(watch.lettersSeen)
    }

    /// Như trên, mà trang xoá muộn hơn: lần xem lại sau chữ đầu tiên đã thấy chữ ấy.
    func testTheFirstLetterIsLookedAt() {
        for first in ["x", "6"] {
            setUp()
            XCTAssertTrue(GeckoSwallowWatch.tells(first))
            XCTAssertFalse(key(first, stays: first))
            XCTAssertTrue(watch.undecided)
            now += GeckoSwallowWatch.letterLook
            XCTAssertFalse(look())
            XCTAssertTrue(watch.lettersSeen)
            XCTAssertFalse(watch.undecided)
            text = ""
            XCTAssertFalse(key("d", stays: "d", composed: true))
            for c in "9i to6i " { XCTAssertFalse(key(String(c), stays: String(c)), "\(c)") }
        }
        XCTAssertFalse(GeckoSwallowWatch.tells(" "))
        XCTAssertFalse(GeckoSwallowWatch.tells("A"))
    }

    /// Ô có sẵn "A", trang chậm: ⌫⌫ rồi " u a1 " — lần báo ô rỗng tới lúc dấu cách đã gõ còn trên đường.
    func testLateReportOfAnEmptiedField() {
        text = "A"
        for _ in 0..<2 { now += 0.09; _ = look(); watch.keyBegan(cacheEmpty: false, now: now); watch.backspaced() }
        XCTAssertFalse(key(" ", stays: ""))
        text = ""
        XCTAssertFalse(key("u", stays: " "))
        XCTAssertFalse(key(" ", stays: "u"))
        XCTAssertFalse(key("a", stays: " "))
        XCTAssertFalse(key("1", stays: "a"))
        XCTAssertFalse(watch.keepsSome)
    }

    /// Dấu cách gõ bằng phím nằm lại mà chữ thường gõ trước nó không có: biết ngay, không cần chữ nào của bộ gõ.
    func testTypedSpaceIsEnough() {
        for c in "ls" { XCTAssertFalse(key(String(c), stays: "")) }
        XCTAssertFalse(key(" ", stays: " "))
        XCTAssertTrue(key("a", stays: ""))
        XCTAssertTrue(watch.keepsSome)
    }

    /// Ô thường: chữ thường gõ vào là thấy ngay — thôi xét hẳn, kể cả khi sau đó ô chỉ còn dấu cách.
    func testPlainFieldIsNeverXterm() {
        for typed in ["xin chao ", "a b", "Vi ", "  a "] {
            setUp()
            for c in typed { XCTAssertFalse(key(String(c), stays: String(c)), typed) }
            now += 0.1
            XCTAssertFalse(look(), typed)
            XCTAssertTrue(watch.lettersSeen, typed)
            text = " "
            XCTAssertFalse(look(), typed)
        }
        // Chỉ dấu cách và chữ hoa: chưa nói được gì.
        setUp()
        for c in "A B " { XCTAssertFalse(key(String(c), stays: String(c))) }
        XCTAssertFalse(watch.keepsSome)
        XCTAssertFalse(watch.lettersSeen)
        // Ô có sẵn chữ.
        setUp()
        text = "xin "
        for c in "chao" { XCTAssertFalse(key(String(c), stays: String(c))) }
        XCTAssertTrue(watch.lettersSeen)
    }

    /// Trang chậm báo muộn vài phím: chữ báo về luôn có các chữ thường, không bao giờ là bằng chứng.
    func testSlowPlainFieldIsNeverXterm() {
        let typed = Array("hom nay troi dep qua ")
        for lag in 1...8 {
            setUp()
            for (i, c) in typed.enumerated() {
                text = String(typed[..<max(0, i - lag)])
                XCTAssertFalse(key(String(c), stays: ""), "chậm \(lag) phím, ở phím \(i)")
            }
            XCTAssertFalse(watch.keepsSome)
        }
    }

    /// Ô thường, từ đầu viết hoa, trang chậm ngang nhịp gõ: chữ thường gõ mãi chưa thấy trong ô là vì trang chậm, không phải vì ô nuốt nó. Từng có luật đoán
    /// theo thời gian ở đây: "Cần xe kẹo" ra "Cần xex⌦⌦…ần xe keo5⌦⌦⌦ẹo", ký tự xoá nằm lại trong ô (người rà độc lập tìm ra, 2026-12-23).
    func testMissingLettersOnASlowPageAreNotProof() {
        for step in [0.06, 0.11, 0.2, 0.6] {
            for lag in 2...6 {
                setUp()
                // Các trạng thái ô thường đi qua khi gõ "Ca6n2 xe keo5 "; trang báo muộn `lag` trạng thái.
                var states = [""]
                func press(_ send: () -> Void, _ after: String) {
                    now += step
                    text = states[max(0, states.count - 1 - lag)]
                    let xterm = look()
                    watch.keyBegan(cacheEmpty: xterm || text.isEmpty, now: now)
                    XCTAssertFalse(xterm || watch.swallowed || watch.keepsSome, "nhịp \(step), chậm \(lag), ô đang cho thấy \(text.debugDescription)")
                    send()
                    states.append(after)
                    now += 0.03
                    _ = look()
                }
                press({ watch.received("C", composed: false) }, "C")
                press({ watch.received("a", composed: false) }, "Ca")
                press({ watch.replacedBothWays(at: 1, length: 1, marks: "x\u{7f}\u{7f}", with: "â") }, "Câ")
                press({ watch.received("n", composed: false) }, "Cân")
                press({ watch.replaced(at: 1, length: 2, with: "ần") }, "Cần")
                for c in " xe keo" { press({ watch.received(String(c), composed: false) }, states.last! + String(c)) }
            }
        }
    }

    /// Lần sửa đúng cả hai khả năng bằng MỘT lần soạn (ô đã cho thấy nó giữ chữ hoa): vùng soạn gồm cả chữ phải còn lại, nên ở xterm.js chữ ấy nằm lại trong ô nhập, dù phím trước đó có vào ô hay không.
    func testOneCompositionLeavesTheTextInXtermsBox() {
        for once in [false, true] {
            for (c, mark, full) in [("D", "Đ", "Đú"), ("U", "Ư", "Ưú")] {
                var box = VietEngine.XtermField()
                box.inserted(Array(c.utf16))                                     // "D": xterm.js để nó lại
                XCTAssertEqual(String(decoding: box.kept, as: UTF16.self), c)
                box.replacedBothWays(at: 0, length: 1, marks: Array("x\u{7f}\u{7f}".utf16), with: Array(mark.utf16), once: once)
                XCTAssertEqual(String(decoding: box.kept, as: UTF16.self), mark)
                box.inserted(Array("u".utf16))                                   // chữ thường: không vào ô của nó
                XCTAssertEqual(String(decoding: box.kept, as: UTF16.self), mark)
                box.replacedBothWays(at: 1, length: 1, marks: Array("x\u{7f}\u{7f}".utf16), with: Array("ú".utf16), once: once)
                // (Hai lần soạn: vùng bị bỏ tính theo một ô giữ chữ, nên "ú" cũng đi theo.)
                XCTAssertEqual(String(decoding: box.kept, as: UTF16.self), once ? full : mark)
                XCTAssertFalse(box.unknown)
            }
        }
    }

    /// wterm (fx.sh): chữ được soạn hộ hiện trong ô vài mili giây rồi mất — bằng chứng còn, nhưng không phải xterm.js.
    func testWtermIsToldApart() {
        XCTAssertFalse(key("c", stays: ""))
        XCTAssertFalse(key("h", stays: "h", composed: true))
        XCTAssertFalse(look())
        text = ""
        now += 0.02
        XCTAssertFalse(look())
        XCTAssertFalse(watch.keepsSome)
        XCTAssertTrue(key("a", stays: ""), "đã có bằng chứng ô nuốt phím")
    }
}
