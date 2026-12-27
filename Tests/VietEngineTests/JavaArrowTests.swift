import XCTest
@testable import VietEngine

/// Ô Java gõ thẳng: lùi về từ vừa gõ rồi bấm phím dấu ngay, không cần đợi (Burp Suite; IME Lab 52115708885: "lớn", dấu cách, ←, 2 cách nhau 146 ms ra "lớn2").
final class JavaArrowTests: XCTestCase {
    func testToneRightAfterArrow() {
        for (m, keys, want) in [(InputMethod.vni, "lo71n ←2", "lờn "), (.telex, "lowns ←f", "lờn "), (.vni, "ba ←n5", "bạn "), (.vni, "cha2o ba5n ←←←←←1", "cháo bạn "), (.vni, "lo71n x←←2", "lờn x"),
                                (.vni, "to6i d9i ←←←←1", "tối đi ")] {
            for jbr in [true, false] {
                for gap in [0.03, 0.06, 0.1, 0.14, 0.2, 0.5] {
                    let f = JavaDirectField(jbr: jbr, m)
                    f.gap = gap
                    f.type(keys)
                    XCTAssertEqual(f.text, want, "\(keys) \(jbr ? "JetBrains" : "JDK gốc") nhịp \(gap)")
                }
            }
        }
    }
}
