import Foundation
import XCTest
@testable import VietEngine

/// Xoá cả ô rồi gõ lại (ô tìm kiếm, ô địa chỉ, ô chat): ⌘A, ⌫, và từ đầu tiên phải ra dấu ngay, không con số nào lộ ra. Tới 1.22 ở Zen, Firefox, LibreWolf "u72" nằm trơ hơn một giây:
/// hai phím liền nhau mà bộ gõ không biết tác dụng thì nó không dám tin chỗ con trỏ (đo trên Google và YouTube thật ở Zen, 29/12/2026).
final class SelectAllTests: XCTestCase {
    static func raw(_ t: String) -> Bool { var last: Character = " "; for c in t { if c.isNumber, last.isLetter { return true }; last = c }; return false }

    func testGeckoWordAfterClearingTheBox() {
        var runs = 0, flashed = 0, wrong = 0
        for lag in [0.002, 0.006, 0.015, 0.03] { for busy in [0, 0.004, 0.02] { for frame in [0, 0.016] { for clicked in [0, 1, 2] { for rest in [80.0, 200, 500] { for step in [60.0, 95, 160] {
            for (old, keys, want) in [("xin", "u72", "ừ"), ("xin chao", "cu5", "cụ"), ("a1", "d9a38ng", "đẳng"), ("cha2o ", "a1", "á"), ("", "o6", "ô"), ("d9i", "d9i", "đi")] { for clear in ["⌘⌫", "⌘⌫⌘⌫", "⌘"] {
                if clear == "⌘", old.isEmpty { continue }
                let p = GeckoPage(.vni, swallow: false, lag: lag, busy: busy); p.frame = frame
                p.type(old); p.idle(1.6)
                if clicked > 0 { p.click(at: clicked == 1 ? nil : 0); p.pause(400) }
                p.type(clear, ms: 200); p.pause(rest)
                let from = p.shown.count
                p.type(keys, ms: step); p.pause(250)
                let now = p.text, seen = p.shown[from...].contains(where: Self.raw)
                runs += 1
                if now != want { wrong += 1 }
                if seen { flashed += 1 }
                let late = (lag + busy + frame) * 1000 >= step       // (trang trễ hơn cả nhịp gõ: chữ đầu còn chưa hiện thì con số đã tới)
                if late, now == want { flashed -= seen ? 1 : 0; continue }
                if now != want || seen, wrong + flashed < 12 { XCTFail("\(old) \(clear) \(keys) mỗi \(step) ms, nghỉ \(rest), bấm \(clicked), trang trễ \(lag) bận \(busy) nhịp \(frame): \(now), đã hiện \(p.shown[from...].suffix(6))") }
            } }
        } } } } } }
        print("⌘A ⌫ ở Gecko: \(runs) lượt, \(wrong) chưa ra đúng sau 0,25 giây, \(flashed) lộ số")
        XCTAssertEqual(wrong + flashed, 0)
    }
}
