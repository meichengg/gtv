import Foundation
import XCTest
@testable import VietEngine

/// Khung chat của ứng dụng Claude: một EditContext. Trang chặn chữ gõ thẳng, tự sửa mô hình của nó, và trình duyệt chỉ được báo ở phím KẾ TIẾP (nhật ký của người dùng, 01/01/2027). Lần thay có vùng thì trang nhận ngay, trình duyệt biết ngay.
/// Chữ trình duyệt tự đoán vào bộ đệm thì mất ở lần báo kế tiếp.
private final class LateChat: TextClient {
    let session = Session()
    var options = EngineOptions()
    private(set) var page = "", caret = 0, sent: [String] = []
    private var cache = "", cCaret = 0, cLength = 0, selected = false
    private var owes = false, inKey = false, now = 50.0, pressedAt = 0.0, order = 0
    private var timers: [(at: Double, order: Int, run: () -> Void)] = []
    /// Chữ trên trang sau mỗi phím.
    private(set) var shown: [String] = []

    init(_ m: InputMethod) {
        options.method = m
        if ProcessInfo.processInfo.environment["GTV_LOG"] != nil { session.log = { [unowned self] t in print(String(format: "      %.3f  # ", now) + t) } }
    }
    private func told() { (cache, cCaret, cLength, owes) = (page, selected ? 0 : caret, selected ? page.utf16.count : 0, false) }
    private func put(_ t: String) {
        if selected { (page, caret, selected) = ("", 0, false) }
        let i = page.utf16.index(page.utf16.startIndex, offsetBy: caret)
        page.insert(contentsOf: t, at: i); caret += t.utf16.count
    }
    private func run(to end: Double) {
        while let i = timers.indices.filter({ timers[$0].at <= end }).min(by: { (timers[$0].at, timers[$0].order) < (timers[$1].at, timers[$1].order) }) {
            now = max(now, timers[i].at)
            timers.remove(at: i).run()
        }
        now = max(now, end)
    }
    private func key(_ k: Key, _ bytes: String, gap: KeyGap = .none, page act: () -> Void) {
        pressedAt = now
        session.keyPressedAt = now
        inKey = true
        let handled = session.handle(k, self, options: options, forceMarked: false, gap: gap, legacy: bytes, web: true, webTerminalStyle: nil)
        inKey = false
        if !handled, bytes.utf16.count == 1, bytes >= " " { cache.append(contentsOf: bytes); cCaret += 1 }          // (trình duyệt đoán)
        if owes { told() }
        if !handled { act(); owes = true }
        shown.append(page)
    }
    func press(_ c: Character, ms: Double = 110, gap: KeyGap = .none) {
        run(to: now + ms / 1000)
        switch c {
        case "⏎": key(.char("\r"), "\r", gap: gap) { sent.append(page); (page, caret, selected) = ("", 0, false) }
        case "⌫": key(.backspace, "\u{7f}", gap: gap) { if selected { (page, caret, selected) = ("", 0, false) } else if caret > 0 { page.remove(at: page.utf16.index(page.utf16.startIndex, offsetBy: caret - 1)); caret -= 1 } }
        case "⌃": key(.other, "", gap: gap) { (page, caret, selected) = ("", 0, false) }                            // ⌘⌫
        case "⌥":                                                                                                    // ⌥⌫
            key(.other, "", gap: gap) { while page.last == " " { page.removeLast() }; while let l = page.last, l != " " { page.removeLast() }; caret = page.utf16.count }
        case "Ⓐ": key(.other, "", gap: gap) { selected = !page.isEmpty }
        default: key(.char(c), String(c), gap: gap) { put(String(c)) }
        }
    }
    /// Nút Gửi: trang xoá trắng ô mà không báo gì.
    func sendButton() { run(to: now + 0.4); sent.append(page); (page, caret, selected, owes) = ("", 0, false, true) }
    func type(_ keys: String, ms: Double = 110) { for c in keys { press(c, ms: ms) }; run(to: now + 1) }

    func selectedRange() -> (location: Int, length: Int)? { (cCaret, cLength) }
    func text(location: Int, length: Int) -> String? {
        let u = Array(cache.utf16), lo = max(0, location), hi = min(u.count, location + length)
        return lo < hi ? String(decoding: u[lo..<hi], as: UTF16.self) : length == 0 ? "" : nil
    }
    func replaceText(location: Int, length: Int, with t: String) {
        var u = Array(page.utf16)
        let lo = min(location, u.count), hi = min(location + length, u.count)
        u.replaceSubrange(lo..<hi, with: Array(t.utf16))
        (page, caret, selected) = (String(decoding: u, as: UTF16.self), lo + t.utf16.count, false)
        told()
    }
    func insertText(_ t: String) { put(t); told() }
    func replaceBothWays(location: Int, length: Int, marks: String, with text: String) { XCTFail("Gecko") }
    func replaceInWindow(deleting count: Int, with text: String) -> Bool { XCTFail("Google Docs"); return false }
    func replaceComposed(location: Int, length: Int, with text: String, hidden: Bool) { XCTFail("WebKit") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("phần soạn") }
    func setMarkedText(_ text: String) { XCTFail("phần soạn") }
    func kitHit(before caret: Int) -> Int? { nil }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { order += 1; timers.append((now + delay, order, work)) }
    func pause(_ seconds: Double) {}
    func currentTime() -> Double { now }
    /// Trang trả lời mọi câu hỏi, mà không báo gì thêm.
    func settle() -> Bool { now += 0.001; return true }
    var webTellsLate: Bool { true }
    var webUntold: Bool { owes }
}

final class LateChatTests: XCTestCase {
    /// Con số chỉ được hiện ra thành dấu: sau không phím nào trên trang có một chữ số đứng ngay sau chữ cái.
    private func clean(_ c: LateChat) -> Bool { !c.shown.contains { var last: Character = " "; for ch in $0 { if ch.isNumber, last.isLetter { return true }; last = ch }; return false } }

    /// Gửi tin bằng ⏎ rồi gõ tiếp: tới phím đầu trang mới báo ô trống. Từ đầu của tin kế tiếp từng nằm nguyên "d9" tới chữ thứ tư, Telex ra hẳn "ddẳng".
    func testTheFirstWordAfterSending() {
        for ms in [90.0, 130, 200] {
            for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "a1 o6ng ", "á ông "), (.vni, "u72 D9u1ng ", "ừ Đúng "), (.vni, "cu5 ", "cụ "), (.vni, "A5 d9e63 ", "Ạ để "),
                                    (.telex, "ddawngr caaps ", "đẳng cấp "), (.telex, "aa ow ", "â ơ "), (.telex, "As w ", "Á ư "), (.telex, "DDungs roofi ", "Đúng rồi ")] {
                for before in [m == .vni ? "cha2o" : "chaof", m == .vni ? "xin cha2o ba5n " : "xin chaof banj ", "ok"] {
                    for end in ["⏎", "⌃", "Ⓐ", "Ⓐ⌫", "nút"] {
                        let c = LateChat(m)
                        c.type(before, ms: ms)
                        if end == "nút" { c.sendButton() } else { for k in end { c.press(k, ms: ms) } }
                        for (i, k) in keys.enumerated() { c.press(k, ms: i == 0 ? 600 : ms, gap: end == "nút" && i == 0 && ms == 130 ? .bypassed : .none) }
                        XCTAssertEqual(c.page, want, "\(before) \(end) \(keys) mỗi \(ms) ms — \(c.shown.suffix(keys.count))")
                        XCTAssertTrue(clean(c), "\(before) \(end) \(keys) mỗi \(ms) ms: con số lộ ra — \(c.shown.suffix(keys.count))")
                    }
                }
            }
        }
    }

    /// ⌥⌫ xoá từ cuối rồi gõ từ khác: chữ trước nó còn nguyên.
    func testAnotherWordAfterDeletingOne() {
        for (m, keys, want) in [(InputMethod.vni, "cha2o ba5n⌥d9a38ng ", "chào đẳng "), (.vni, "xin cha2o⌥a1 ", "xin á "), (.telex, "chaof banj⌥ddawngr ", "chào đẳng "), (.telex, "xin chaof⌥oo ", "xin ô ")] {
            for ms in [90.0, 130, 200] {
                let c = LateChat(m)
                c.type(keys, ms: ms)
                XCTAssertEqual(c.page, want, "\(keys) mỗi \(ms) ms — \(c.shown)")
                XCTAssertTrue(clean(c), "\(keys) mỗi \(ms) ms: con số lộ ra — \(c.shown)")
            }
        }
    }

    /// Nghỉ tay lâu thì bộ đệm vẫn là của một phím trước: "ban" nghỉ, ⌫, "n5"; "xin chao" nghỉ, ⌫, "o2" từng ra "xin chòo".
    func testAPauseDoesNotMakeTheCacheTrue() {
        for (m, head, tail, want) in [(InputMethod.vni, "ban", "⌫n5 nhe1 ", "bạn nhé "), (.vni, "xin chao", "⌫o2 ", "xin chào "), (.telex, "ban", "⌫nj nhes ", "bạn nhé "), (.vni, "go", "⌫⌫tie61ng ", "tiếng ")] {
            let c = LateChat(m)
            c.type(head)
            c.type(tail)
            XCTAssertEqual(c.page, want, "\(head) … \(tail) — \(c.shown)")
        }
    }
}
