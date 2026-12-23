import XCTest
@testable import VietEngine
final class ZZDebugTests: XCTestCase {
    func testZZSlate() {
        let f = ChromiumField()
        f.options.method = .vni
        f.lag = 4; f.stepMS = 35
        f.gecko = true; f.promptReports = true
        f.slateHole = true
        f.session.log = { print("   [s]", $0) }
        f.session.trace = { print("   [t]", $0) }
        for ch in "d9i a1 o6ng d9a38ng " { print("key", ch, "cache", f.cCaret, String(decoding: f.cUnits, as: UTF16.self).debugDescription, "page", f.text); f.type(String(ch)) }
        f.finish()
        print("finish", f.cCaret, String(decoding: f.cUnits, as: UTF16.self).debugDescription, f.text)
        f.tick(6000); print("rest", f.cCaret, String(decoding: f.cUnits, as: UTF16.self).debugDescription, f.text)
    }
}
