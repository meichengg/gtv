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
    /// Con trỏ trên màn hình: chữ rộng hẹp khác nhau; nil: ứng dụng không báo.
    var showsCaret = true
    var place = (x: 20.0, y: 300.0)
    var insertCaret: (x: Double, y: Double, height: Double)? {
        guard showsCaret else { return nil }
        if lag > 0 { return trail.count > lag ? trail[trail.count - 1 - lag] : trail.first ?? truePlace }
        return truePlace
    }
    /// Con trỏ báo về là chỗ của nó mấy lần đổi trước.
    var lag = 0
    private var trail: [(x: Double, y: Double, height: Double)] = []
    private var truePlace: (x: Double, y: Double, height: Double) {
        let row = before.lastIndex(of: "\n").map { before[($0 + 1)...] } ?? before[...]
        return (place.x + row.reduce(0) { $0 + 6 + Double($1.unicodeScalars.first!.value % 5) }, place.y - 18 * Double(before.filter { $0 == "\n" }.count), 16)
    }
    /// Ứng dụng tự xoá ô, hay tự đưa con trỏ sang một ô khác đang trống: không phím, không click.
    func cleared() { (before, after) = ([], []); wait(0.02) }
    var now = 10.0
    private var timers: [(at: Double, work: () -> Void)] = []
    func currentTime() -> Double { now }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { timers.append((now + delay, work)) }
    func wait(_ s: Double) {
        let end = now + s
        while let i = timers.indices.min(by: { timers[$0].at < timers[$1].at }), timers[i].at <= end { let t = timers.remove(at: i); now = max(now, t.at); t.work() }
        now = end
    }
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
        // GTK đặt lại ngữ cảnh bộ gõ sau mỗi phím dời con trỏ hay xoá chữ (đọc thấy trong nhật ký với CherryTree 1.0.2).
        if kit == .gtk, !handled, key == .backspace || key == .char(Session.leftArrow) || key == .char(Session.rightArrow) { session.commitRequested(self); session.commitRequested(self) }
        if kit == .gtk { XCTAssertTrue(inserts <= 1, "GTK chỉ giữ lần chèn cuối của một phím") }
        if trail.last.map({ $0.x != truePlace.x }) ?? true { trail.append(truePlace) }
        wait(pace)
    }
    var pace = 0.1
    /// Tk tự xử lý các phím này; GTV chỉ đếm được chúng.
    func unseen(_ keys: [Session.UnseenKey], after quiet: Double = 0.05, reported: Int? = nil, sure: Bool = true) -> KeyGap {
        for k in keys {
            switch k {
            case .backspace: if !before.isEmpty { before.removeLast() }
            case .left: if let c = before.popLast() { after.insert(c, at: 0) }
            case .right: if !after.isEmpty { before.append(after.removeFirst()) }
            }
        }
        wait(quiet)
        if reported == 0 { return .none }
        return session.pressedUnseen(Array(keys.prefix(reported ?? keys.count)), self, options: options, quiet: quiet, sure: sure) ? .unverified : .bypassed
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

    /// Ứng dụng tự xoá ô (gửi tin xong), tự sang ô khác: chữ của từ cũ không bao giờ hiện ra ở đó. Bản đầu của cách gõ này ra "u5cu5" (Tk, SDL 3 thật).
    func testFieldClearedByTheApp() {
        for kit in [DirectToolkitField.Kit.gtk, .sdl] {
            for (first, keys, want) in [("cu5", "cu5", "cụ"), ("cha2o", " ba5n", " bạn"), ("lo71n", "D9a2 ", "Đà "), ("xin cu", "5", "5"), ("a", "1", "1"), ("tie61ng", "e", "e")] {
                let f = DirectToolkitField(kit)
                f.type(first); f.wait(0.6); f.cleared(); f.type(keys)
                XCTAssertEqual(f.text, want, "\(kit): \(first), ô bị xoá, \(keys)")
            }
        }
    }

    /// Ứng dụng GTK tự đặt lại ngữ cảnh lúc không phím nào vừa được bấm (đổi ô): từ cũ bị bỏ.
    func testContextResetByTheApp() {
        let f = DirectToolkitField(.gtk)
        f.showsCaret = false
        f.type("cu"); f.wait(0.5); f.session.commitRequested(f); f.cleared()
        f.type("5"); XCTAssertEqual(f.text, "5")
        f.type(" cun⌫"); f.wait(0.5); f.session.commitRequested(f)
        f.type("5"); XCTAssertEqual(f.text, "5 cu5")
    }

    /// Đã lâu không gõ (thôi đọc trạng thái phím): con trỏ còn đúng chỗ thì phím dấu vẫn ăn; đã dời thì không đụng tới chữ nào.
    func testToneAfterLongPause() {
        for kit in [DirectToolkitField.Kit.gtk, .sdl] {
            let f = DirectToolkitField(kit)
            f.type("xin chao"); f.wait(90)
            XCTAssertTrue(f.session.caretRested(f), "\(kit)")
            f.type("2 "); XCTAssertEqual(f.text, "xin chào ", "\(kit)")
            f.type("lon"); f.wait(90); f.click(at: 3)
            XCTAssertFalse(f.session.caretRested(f), "\(kit)")
            f.type("1", gap: .bypassed); XCTAssertEqual(f.text, "xin1 chào lon", "\(kit)")
            let g = DirectToolkitField(kit); g.showsCaret = false
            g.type("cu"); g.wait(90); XCTAssertFalse(g.session.caretRested(g), "\(kit): ứng dụng không báo con trỏ")
        }
    }

    /// Ứng dụng vẽ muộn: con trỏ báo chậm không làm mất dấu.
    func testSlowCaret() {
        for kit in [DirectToolkitField.Kit.gtk, .sdl] {
            for pace in [0.02, 0.26, 0.4, 0.7, 1.5] {
                let f = DirectToolkitField(kit); f.pace = pace
                f.type("d9a38ng ca61p⌫p tuye65t"); XCTAssertEqual(f.text, "đẳng cấp tuyệt", "\(kit) \(pace)")
            }
        }
    }

    /// Tk không báo ⌫ và mũi tên cho bộ gõ: từ vẫn đi theo chúng ("tie61ng", ⌫ ba lần, "e65t").
    func testKeysTheAppKeeps() {
        for (typed, keys, more, want) in [("tie61ng", [Session.UnseenKey.backspace, .backspace, .backspace], "e65t ", "tiệt "), ("lo71n ", [.left], "2", "lờn "), ("cha2o ba5n ", [.left, .left, .left, .left, .left], "1", "cháo bạn "),
                                          ("ba ", [.left], "n5", "bạn "), ("lo71n ", [.left, .backspace], "2", "lờ "), ("cho ", [.backspace], "5", "chọ")] {
            for quiet in [0.05, 0.4, 2] {
                let f = DirectToolkitField(.sdl)
                f.type(typed); f.wait(quiet)
                f.type(more, gap: f.unseen(keys, after: quiet))
                XCTAssertEqual(f.text, want, "\(typed) \(keys) \(more), nghỉ \(quiet)")
            }
        }
    }

    /// Máy nghẽn: đọc thấy ít lần ⌫ hơn số đã bấm. Con trỏ trên màn hình (chữ rộng hẹp khác nhau) nói đúng mấy lần.
    func testCaretCountsThePresses() {
        for (typed, real, seen, more, want) in [("tie61ng", 3, 1, "e65t ", "tiệt "), ("tie61ng", 3, 2, "e65t ", "tiệt "), ("ba5nh", 1, 1, "1 ", "bán "), ("d9a38ng ca61p", 2, 1, "a62n ", "đẳng cần "), ("ba5n be", 3, 1, "6 ", "bận "), ("illi1", 4, 2, "a2", "ìa")] {
            for sure in [false, true] {
                let f = DirectToolkitField(.sdl)
                f.type(typed)
                let gap = f.unseen(Array(repeating: .backspace, count: real), after: 0.3, reported: seen, sure: sure)
                f.type(more, gap: gap)
                XCTAssertEqual(f.text, want, "\(typed) ⌫×\(real), đọc thấy \(seen), chắc: \(sure)")
            }
        }
        // Ứng dụng chưa xử lý phím nào, hay không báo con trỏ: không nói được.
        let f = DirectToolkitField(.sdl)
        f.type("lo71n "); XCTAssertEqual(f.session.drawnPresses(f), nil)
        f.click(at: 1); XCTAssertEqual(f.session.drawnPresses(f), 3)
        f.click(at: 0); XCTAssertEqual(f.session.drawnPresses(f), 4)
        let g = DirectToolkitField(.sdl); g.showsCaret = false
        g.type("cha2o"); XCTAssertEqual(g.session.drawnPresses(g), nil)
        XCTAssertEqual(g.unseen([.backspace, .backspace], after: 0.3, reported: 1, sure: false), .bypassed)
    }

    /// Máy nghẽn tới mức không lần đọc nào thấy phím ← hay ⌫ (IME Lab 51962066502, Tk): con trỏ trên màn hình vẫn cho biết. Không báo con trỏ thì phím dấu nằm nguyên văn, chữ cũ không bị đụng.
    func testPressesNobodySaw() {
        for (typed, keys, more, want) in [("lo71n ", [Session.UnseenKey.left], "2", "lờn "), ("cha2o ba5n ", [.left, .left, .left, .left, .left], "1", "cháo bạn "), ("cha2oo", [.backspace], "1 ", "cháo "),
                                          ("tie61ng", [.backspace, .backspace, .backspace], "e65t ", "tiệt "), ("ba ", [.left], "n5", "bạn ")] {
            for quiet in [0.05, 0.12, 0.6] {
                let f = DirectToolkitField(.sdl)
                f.type(typed)
                _ = f.unseen(keys, after: quiet, reported: 0)
                f.type(more)
                if typed == "cha2oo" { XCTAssertTrue([want, "cha2o1 "].contains(f.text), f.text) } else { XCTAssertEqual(f.text, want, "\(typed) \(keys.count) phím, \(quiet)") }
            }
        }
    }

    /// Con trỏ được vẽ chậm một nhịp: chỗ đo được không bao giờ là chỗ của chữ đứng trước.
    func testLateCaretIsNoProof() {
        for lag in [1, 2, 3] {
            let f = DirectToolkitField(.sdl); f.lag = lag
            f.type("tie61ng"); f.wait(0.01)
            for n in 0...3 { if let seen = f.session.drawnPresses(f) { XCTFail("trễ \(lag): chưa bấm gì mà nói đã lùi \(seen) chữ (\(n))") } }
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

/// Emacs bản NS: `selectedRange` là một con số khác 0, `attributedSubstring` luôn rỗng; sửa bằng ký tự xoá nằm trong chuỗi.
final class SelfDrawnShellTests: XCTestCase {
    /// Tay dừng, hay máy đứng, nửa giây giữa từ: từ ấy vẫn được gõ tiếp.
    func testPauseInsideAWord() {
        for style in [TerminalStyle.inlineBare, .inline] {
            for pause in [0.3, 0.45, 1, 3] {
                for at in 1..<7 {
                    let s = Shell()
                    s.style = style
                    s.drawsItself = true
                    s.options.method = .vni
                    for round in 0..<3 {
                        for (i, k) in "d9a38ng ".enumerated() {
                            s.now += i == at ? pause : 0.1
                            s.type(String(k))
                        }
                        XCTAssertEqual(s.text, String(repeating: "đẳng ", count: round + 1), "dừng \(pause) giây trước phím \(at), lần \(round)")
                    }
                }
            }
        }
    }
}
