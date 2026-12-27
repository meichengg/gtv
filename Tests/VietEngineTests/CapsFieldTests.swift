import XCTest
@testable import VietEngine

/// Ô web tự viết HOA mọi chữ gõ vào (biểu mẫu "HỌ VÀ TÊN"): chữ trên trang không bao giờ là chữ người dùng gõ.
final class CapsFieldTests: XCTestCase {
    private func type(_ keys: String, _ method: InputMethod, step: Double, caps: Bool = true, gecko: Bool = false) -> String {
        let f = ChromiumField()
        f.options.method = method
        f.stepMS = step
        f.promptReports = true
        f.canSettle = !gecko
        f.gecko = gecko
        f.uppercases = caps
        for k in keys { if k == "⌫" { f.backspace() } else { f.type(String(k)) } }
        f.finish()
        return f.text
    }

    func testNamesInCapitals() {
        let rows: [(InputMethod, String, String)] = [
            (.vni, "nguye64n va8n a ", "NGUYỄN VĂN A "), (.vni, "Nguye64n Thi5 Hoa2 ", "NGUYỄN THỊ HÒA "), (.telex, "traanf thij hoaf ", "TRẦN THỊ HÒA "),
            (.telex, "ddawngr caaps ", "ĐẲNG CẤP "), (.vni, "so61 12 d9u7o7ng2 le6 lo7i5 ", "SỐ 12 ĐƯỜNG LÊ LỢI "), (.vni, "a1 ", "Á "), (.vni, "O7 ", "Ơ "),
            (.vni, "cha2o⌫⌫o1 ", "CHÓ "), (.vni, "tie61ng⌫⌫⌫e65t ", "TIỆT "), (.telex, "vieejtg⌫ nam ", "VIỆT NAM "),
        ]
        for (m, keys, want) in rows {
            for step in [45.0, 80, 140] {
                XCTAssertEqual(type(keys, m, step: step), want, "\(keys) mỗi phím \(step) ms")
                XCTAssertEqual(type(keys, m, step: step, caps: false).uppercased(), want, "ô thường: \(keys)")
            }
        }
    }

    /// Ô mã giảm giá, mã đặt chỗ cũng tự viết hoa: con số dính liền chữ ở đó là con số, không phải dấu ("GIAM20" từng gõ được vì phím dấu nằm nguyên văn; không được mất số).
    func testCodesInCapitals() {
        for keys in ["giam20 ", "giam15 ", "giam100 ", "he2026 ", "le1111 ", "tet25 ", "sale50k ", "mua11 ", "giam20", "an68 ", "ma150ab "] {
            for step in [45.0, 80, 140] {
                XCTAssertEqual(type(keys, .vni, step: step), keys.uppercased(), "\(keys) mỗi phím \(step) ms")
            }
        }
        // Họ mở đầu bằng Đ gõ mọi dấu ở cuối từ: số 9 là chữ đ, không phải một phần của con số.
        for (keys, want) in [("dang985 va8n ", "ĐẶNG VĂN "), ("do964 ", "ĐỖ "), ("dau965 ", "ĐẬU "), ("dinh9 ", "ĐINH "), ("dao92 ", "ĐÀO "), ("d9a85ng ", "ĐẶNG "), ("deal99 ", "DEAL99 "), ("dong50 ", "DONG50 ")] {
            XCTAssertEqual(type(keys, .vni, step: 80), want, keys)
        }
        // Tên có dấu thì vẫn ra dấu, và ô thường vẫn như trước.
        XCTAssertEqual(type("le6 quo61c a26n ", .vni, step: 80), "LÊ QUỐC ẦN ")
        for (keys, want) in [("giam20 ", "giam "), ("he22026 ", "he2026 "), ("hoa12 ", "hòa ")] { XCTAssertEqual(type(keys, .vni, step: 80, caps: false), want) }
    }

    /// Ô thường không bị coi là ô viết hoa, kể cả khi người dùng gõ toàn chữ hoa hay chữ số.
    func testOrdinaryFieldStaysAsTyped() {
        for (keys, want) in [("CHA2O ba5n ", "CHÀO bạn "), ("A1 a1 ", "Á á "), ("12 d9o62ng ", "12 đồng "), ("Vie65t NAM ", "Việt NAM ")] {
            XCTAssertEqual(type(keys, .vni, step: 80, caps: false), want)
        }
    }
}
