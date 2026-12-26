import XCTest
@testable import VietEngine

/// Ô của GTK 3.24 (gdk/quartz/GdkQuartzView.c + modules/input/imquartz.c, đọc mã nguồn và mã máy của bản trong CherryTree 1.0.2): bộ gõ không đọc được gì; `selectedRange` là độ dài
/// lần chèn gần nhất; vùng thay chỉ có ĐỘ DÀI được dùng — `delete-surrounding(-n, n)` rồi `commit`; trong một phím chỉ lần chèn CUỐI được giữ, và nó tới ô sau khi phím xử lý xong.
/// Ô của SDL 3 (src/video/cocoa/SDL_cocoakeyboard.m): vùng thay nào có vị trí thì thành MỘT phím ⌫ rồi chữ; chữ mở đầu bằng ký tự điều khiển bị bỏ.
final class DirectToolkitField: TextClient {
    enum Kit { case gtk, sdl }
    let kit: Kit
    let session = Session()
    var options = EngineOptions()
    private(set) var before: [Character] = [], after: [Character] = []
    var selected = 0                    // số ký tự ngay trước con trỏ đang được chọn
    private var last = 0
    private var slot: (delete: Int, text: String)?
    private var inserts = 0
    init(_ kit: Kit, _ method: InputMethod = .vni) { self.kit = kit; options.method = method }

    var text: String { String(before) + String(after) }
    func selectedRange() -> (location: Int, length: Int)? { (kit == .gtk ? last : 0, 0) }
    func text(location: Int, length: Int) -> String? { nil }
    func hasMarkedText() -> Bool { false }
    func setMarkedText(_ text: String) { XCTFail("không được soạn (gạch chân): \(text.debugDescription)") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("không được soạn") }
    func insertText(_ text: String) { put(0, text) }
    func replaceText(location: Int, length: Int, with text: String) {
        XCTAssertTrue(length > 0)
        XCTAssertTrue(location >= 0)
        put(kit == .sdl ? 1 : length, text)
    }
    private func put(_ delete: Int, _ text: String) {
        XCTAssertFalse(text.isEmpty, "InputMethodKit không chuyển chuỗi rỗng")
        inserts += 1
        switch kit {
        case .gtk:
            XCTAssertFalse(text.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7f }, "GTK bỏ chuỗi có ký tự điều khiển")
            slot = (delete, text)
            last = text.utf16.count
        case .sdl:
            erase(delete)
            if let c = text.unicodeScalars.first, c.value >= 0x20, c.value != 0x7f { write(text) }
        }
    }
    private func erase(_ n: Int) {
        XCTAssertTrue(n <= before.count, "xoá quá chữ đang có")
        if selected > 0, n > 0 { XCTFail("xoá lúc đang có vùng chọn") }
        before.removeLast(min(n, before.count))
    }
    private func write(_ s: String) {
        before.removeLast(selected); selected = 0
        before += Array(s.precomposedStringWithCanonicalMapping)
    }

    func press(_ key: Key, gap: KeyGap = .none, shifted: Bool = false, _ native: () -> Void) {
        inserts = 0; slot = nil
        session.keyUnshifted = !shifted
        let handled = session.handle(key, self, options: options, forceMarked: false, terminal: kit == .gtk ? .before : .steps, gap: gap, legacy: nil)
        if case let .char(c) = key, !handled, c.unicodeScalars.first!.value >= 0x20, !(0xF700...0xF8FF).contains(c.unicodeScalars.first!.value) {
            XCTAssertTrue(kit == .sdl || slot == nil, "GTK: phím ra chữ mà bộ gõ cũng chèn — chỉ một trong hai còn lại")
            insertText(String(c))
        }
        if let s = slot { erase(s.delete); write(s.text) }
        if !handled { native() }
        if kit == .gtk { XCTAssertTrue(inserts <= 1, "GTK chỉ giữ lần chèn cuối của một phím") }
    }
    func type(_ keys: String, gap: KeyGap = .none) {
        var g = gap
        for k in keys {
            switch k {
            case "⌫": press(.backspace, gap: g) { if selected > 0 { before.removeLast(selected); selected = 0 } else if !before.isEmpty { before.removeLast() } }
            case "←": press(.char(Session.leftArrow), gap: g) { selected = 0; if let c = before.popLast() { after.insert(c, at: 0) } }
            case "→": press(.char(Session.rightArrow), gap: g) { selected = 0; if !after.isEmpty { before.append(after.removeFirst()) } }
            case "⏎": press(.char("\r"), gap: g) { before.append("\n") }
            default: press(.char(k), gap: g) {}
            }
            g = .none
        }
    }
    func click(at i: Int) { let all = before + after; before = Array(all.prefix(i)); after = Array(all.dropFirst(i)); selected = 0 }
}

final class ToolkitDirectTests: XCTestCase {
    private func typed(_ kit: DirectToolkitField.Kit, _ m: InputMethod, _ keys: String) -> String { let f = DirectToolkitField(kit, m); f.type(keys); return f.text }

    func testWords() {
        for kit in [DirectToolkitField.Kit.gtk, .sdl] {
            XCTAssertEqual(typed(kit, .vni, "d9a38ng ca61p tuye65t d9o61i "), "đẳng cấp tuyệt đối ", "\(kit)")
            XCTAssertEqual(typed(kit, .telex, "ddawngr caaps tuyeetj ddoois "), "đẳng cấp tuyệt đối ", "\(kit)")
            XCTAssertEqual(typed(kit, .vni, "Vie65t Nam, 2026: to6i d9i ho5c."), "Việt Nam, 2026: tôi đi học.", "\(kit)")
            XCTAssertEqual(typed(kit, .telex, "install config user windows "), "install config user windows ", "\(kit)")
            XCTAssertEqual(typed(kit, .vni, "a1⏎u7⏎"), "á\nư\n", "\(kit)")
            // Từ tiếng Anh bị bỏ dấu nhầm được trả lại ngay trước ⏎.
            XCTAssertEqual(typed(kit, .telex, "user⏎ddi⏎"), "user\nđi\n", "\(kit)")
        }
    }

    /// Cùng bảng thao tác với mọi loại ô khác (`EditingMatrixTests`).
    func testEditingMatrix() {
        for kit in [DirectToolkitField.Kit.gtk, .sdl] {
            for (name, vni, telex, want) in EditingMatrixTests.rows {
                XCTAssertEqual(typed(kit, .vni, vni), want, "\(kit), VNI: \(name)")
                XCTAssertEqual(typed(kit, .telex, telex), want, "\(kit), Telex: \(name)")
            }
        }
    }

    /// Con trỏ có thể đã bị dời (click, phím tắt): chữ có sẵn không bao giờ bị đụng tới; ⇧← chọn chữ thì phím dấu không sửa gì.
    func testNeverTouchesOtherText() {
        for kit in [DirectToolkitField.Kit.gtk, .sdl] {
            for gap in [KeyGap.interrupted, .bypassed] {
                let f = DirectToolkitField(kit)
                f.type("lon xanh ")
                f.click(at: 3)
                f.type("1", gap: gap)
                XCTAssertEqual(f.text, "lon1 xanh ", "\(kit) \(gap)")
                f.type(" ba5n")
                XCTAssertEqual(f.text, "lon1 bạn xanh ", "\(kit) \(gap)")
            }
            let f = DirectToolkitField(kit)
            f.type("chao")
            f.press(.char(Session.leftArrow), shifted: true) { f.selected = 1 }
            f.type("2")
            XCTAssertEqual(f.text, "cha2", "\(kit): thay vùng chọn bằng chính phím ấy")
            f.type(" cha2o")
            XCTAssertEqual(f.text, "cha2 chào")
        }
    }

    func testSpeed() {
        var seed: UInt64 = 7
        func roll(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        let words = ["d9a38ng", "ca61p", "tuye65t", "d9o61i", "hello", "x", "ngu7o72i", "D9u1ng", "2026", "a1"]
        for _ in 0..<300 {
            // Cùng một chữ với terminal (đường gõ dùng chung), kể cả với ⌫ rơi vào bất kỳ đâu.
            var keys = ""
            for _ in 0..<(1 + roll(5)) { keys += words[roll(words.count)] + String(repeating: "⌫", count: [0, 0, 0, 1, 2][roll(5)]) + [" ", " ", ", ", ""][roll(4)] }
            XCTAssertEqual(typed(.gtk, .vni, keys), typed(.sdl, .vni, keys), keys)
            let shell = Shell(); shell.style = .inlineBare; shell.options.method = .vni; for k in keys { if k == "⌫" { shell.backspace() } else { shell.type(String(k)) } }
            XCTAssertEqual(typed(.gtk, .vni, keys), shell.text, keys)
        }
    }
}
