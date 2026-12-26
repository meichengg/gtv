import XCTest
@testable import VietEngine

final class LinkWatchTests: XCTestCase {
    /// Lần đổi bình thường: ứng dụng báo lại ngay, không câu hỏi, không lần chọn lại nào.
    func testReported() {
        var w = LinkWatch()
        let n = w.changed(to: "en")!
        w.reported("en")
        XCTAssertEqual(w.look(n), .done)
        XCTAssertFalse(w.expecting)
    }
    /// Không lời báo nào: hỏi một câu, chờ, chọn lại tối đa ba lần, rồi thôi.
    func testSilentApp() {
        var w = LinkWatch()
        let n = w.changed(to: "vi")!
        w.reported("en")                    // lời báo của chế độ cũ tới muộn không tính
        w.eventArrived()                    // phím tới trước câu hỏi: có thể là phím của phiên cũ
        guard case .ask = w.look(n) else { return XCTFail() }
        for _ in 0..<3 { guard case .rejoin = w.look(n) else { return XCTFail() } }
        XCTAssertEqual(w.look(n), .giveUp)
        XCTAssertEqual(w.look(n), .done)
    }
    /// Còn đưa phím (không báo lại chế độ, macOS bỏ lời báo ở một ô đã mở phiên từ trước): không chọn lại.
    func testStillDelivering() {
        var w = LinkWatch()
        let n = w.changed(to: "vi")!
        _ = w.look(n)
        w.eventArrived()
        XCTAssertEqual(w.look(n), .done)
    }
    /// Chọn lại xong thì ứng dụng báo lại; ô đổi thì thôi; đổi chế độ lần nữa thì lần xem lại cũ thôi.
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
    /// Thông báo đổi nguồn của chính lần vừa được báo lại tới sau: không phải lần đổi mới (chờ nữa thì sẽ chọn lại mãi).
    func testLateNotificationOfTheSameChange() {
        var w = LinkWatch()
        _ = w.changed(to: "en")
        w.reported("en")
        XCTAssertNil(w.changed(to: "en"))
        // Ô báo chế độ kia rồi báo chế độ này, thông báo của cả hai tới sau.
        let n = w.changed(to: "vi")!
        _ = w.look(n); _ = w.look(n)
        w.reported("en"); w.reported("vi")
        XCTAssertNil(w.changed(to: "vi"))
        // Không lời báo nào: đã thử đủ thì thôi.
        let m = w.changed(to: "en")!
        for _ in 0..<4 { _ = w.look(m) }
        XCTAssertEqual(w.look(m), .giveUp)
        XCTAssertNil(w.changed(to: "en"))
        XCTAssertNotNil(w.changed(to: "vi"))
    }
}
