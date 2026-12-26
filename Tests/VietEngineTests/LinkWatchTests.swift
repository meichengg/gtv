import XCTest
@testable import VietEngine

final class LinkWatchTests: XCTestCase {
    /// Lần đổi bình thường: ứng dụng báo lại ngay, không câu hỏi, không lần lật nào.
    func testReported() {
        var w = LinkWatch()
        let n = w.changed(to: "en")!
        w.reported("en")
        XCTAssertEqual(w.look(n), .done)
        XCTAssertFalse(w.expecting)
    }
    /// Không lời báo nào: hỏi một câu, chờ, lật một lần, rồi thôi.
    func testSilentApp() {
        var w = LinkWatch()
        let n = w.changed(to: "vi")!
        w.reported("en")                    // lời báo của chế độ cũ tới muộn không tính
        w.eventArrived()                    // phím tới trước câu hỏi: có thể là phím của phiên cũ
        guard case .ask = w.look(n) else { return XCTFail() }
        guard case .flip = w.look(n) else { return XCTFail() }
        XCTAssertEqual(w.look(n), .giveUp)
        XCTAssertEqual(w.look(n), .done)
    }
    /// Còn đưa phím (không báo lại chế độ, macOS bỏ lời báo ở một ô đã mở phiên từ trước): không lật.
    func testStillDelivering() {
        var w = LinkWatch()
        let n = w.changed(to: "vi")!
        _ = w.look(n)
        w.eventArrived()
        XCTAssertEqual(w.look(n), .done)
    }
    /// Lật xong thì ứng dụng báo lại; ô đổi thì thôi; đổi chế độ lần nữa thì lần xem lại cũ thôi.
    func testAnsweredLaterAndReplaced() {
        var w = LinkWatch()
        var n = w.changed(to: "vi")!
        _ = w.look(n); _ = w.look(n)
        w.reported("vi")
        XCTAssertEqual(w.look(n), .done)
        n = w.changed(to: "en")!
        w.reattached()
        XCTAssertEqual(w.look(n), .done)
        let old = w.changed(to: "vi")!, new = w.changed(to: "en")!
        XCTAssertEqual(w.look(old), .done)
        guard case .ask = w.look(new) else { return XCTFail() }
        XCTAssertNil({ var v = LinkWatch(); _ = v.changed(to: "vi"); return v.changed(to: "vi") }())      // hai lời báo của cùng một lần đổi
    }
    /// Thông báo đổi nguồn của chính lần vừa được báo lại tới sau: không phải lần đổi mới (chờ nữa thì sẽ lật mãi).
    func testLateNotificationOfTheSameChange() {
        var w = LinkWatch()
        _ = w.changed(to: "en")
        w.reported("en")
        XCTAssertNil(w.changed(to: "en"))
        // Lật: ô báo chế độ kia rồi báo chế độ này, thông báo của cả hai tới sau.
        let n = w.changed(to: "vi")!
        _ = w.look(n); _ = w.look(n)
        w.reported("en"); w.reported("vi")
        XCTAssertNil(w.changed(to: "vi"))
        // Không lời báo nào: đã thử một lần thì thôi.
        let m = w.changed(to: "en")!
        _ = w.look(m); _ = w.look(m)
        XCTAssertEqual(w.look(m), .giveUp)
        XCTAssertNil(w.changed(to: "en"))
        XCTAssertNotNil(w.changed(to: "vi"))
    }
}

/// Lần GTV tự lật chế độ để nối lại ứng dụng không bao giờ được tính là người dùng đổi chế độ, và ngược lại.
final class FlipLedgerTests: XCTestCase {
    // (Hai closure khai báo chung một `let` trong một lớp: trình biên dịch Swift 6 cho cả hai cùng một thân.)
    private func never() -> Bool { false }
    private func acted() -> Bool { true }

    func testFlipInsideTheApp() {
        var f = FlipLedger()
        f.select("en", other: "en", at: 10)
        XCTAssertTrue(f.busy)
        XCTAssertTrue(f.claims("en", reported: true, at: 10.01, userActed: acted))          // người dùng bấm chuột đúng lúc ấy cũng không đổi gì: thứ tự là bằng chứng
        f.select("vi", other: "en", at: 10.02)
        XCTAssertFalse(f.claims("vi", reported: true, at: 10.03, userActed: never))
        f.finished()
        XCTAssertFalse(f.busy)
        XCTAssertTrue(f.claims("en", reported: false, at: 10.1, userActed: never))          // thông báo hệ thống đọc muộn một nhịp
        // Người dùng tự chọn English ngay sau đó: lời báo đã trả đủ, đây là của họ.
        XCTAssertFalse(f.claims("en", reported: true, at: 10.4, userActed: acted))
        XCTAssertFalse(f.claims("en", reported: false, at: 10.45, userActed: acted))
    }

    /// Ứng dụng bận: ba lần chọn chế độ kia từ ngoài được đọc sau khi GTV đã thôi từ lâu.
    func testLateReports() {
        var f = FlipLedger()
        for k in 0..<3 {
            f.select("en", other: "en", at: 10 + Double(k) * 0.28)
            f.select("vi", other: "en", at: 10.14 + Double(k) * 0.28)
        }
        f.finished()
        for t in [12.0, 14, 16] { XCTAssertTrue(f.claims("en", reported: true, at: t, userActed: never)) }
        XCTAssertFalse(f.claims("en", reported: true, at: 16.1, userActed: never))
    }

    func testTheUserWins() {
        var f = FlipLedger()
        f.select("en", other: "en", at: 10)
        f.finished()
        XCTAssertFalse(f.claims("en", reported: true, at: 12, userActed: acted))             // vừa bấm ⌃Space hay menu bộ gõ
        XCTAssertFalse(f.claims("en", reported: true, at: 12.1, userActed: never))           // và từ đó không còn nợ gì
        f.select("en", other: "en", at: 20)
        f.forget()                                                                             // phím tắt của GTV
        XCTAssertFalse(f.busy)
        XCTAssertFalse(f.claims("en", reported: true, at: 20.1, userActed: never))
        f.select("en", other: "en", at: 30)
        f.finished()
        XCTAssertFalse(f.claims("en", reported: true, at: 61, userActed: never))             // quá lâu
        XCTAssertFalse(FlipLedger().busy)
    }

    /// Đang gõ tiếng Anh thì chế độ kia là tiếng Việt: số còn nợ của chiều cũ không dùng cho chiều mới.
    func testOtherDirection() {
        var f = FlipLedger()
        f.select("en", other: "en", at: 10)
        f.select("vi", other: "vi", at: 10.2)
        f.finished()
        XCTAssertFalse(f.claims("en", reported: true, at: 10.3, userActed: never))
        XCTAssertTrue(f.claims("vi", reported: true, at: 10.3, userActed: never))
        XCTAssertFalse(f.claims("vi", reported: true, at: 10.4, userActed: never))
    }
}
