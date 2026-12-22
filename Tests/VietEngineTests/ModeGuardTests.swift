import XCTest
import Foundation
@testable import VietEngine

/// Giữ chế độ Việt / Anh khi người dùng không định đổi (`ModeGuard.swift`).
final class ModeGuardTests: XCTestCase {
    // MARK: ⌘Tab bấm hụt thành ⌘⇧

    /// Đúng các lần đo trên máy người dùng: phím tắt, 0,4 – 0,7 s sau nhấn lại ⌘, rồi tới ứng dụng khác (hay bảng chuyển ứng
    /// dụng) — quay về tiếng Việt.
    func testToggleRightBeforeAppSwitchIsASlip() {
        for (retry, arrive) in [(0.25, 0.42), (0.3, 0.38), (0.58, 0.65), (1.1, 4.0)] {
            var u = UnusedToggle()
            u.modeChanged()
            u.toggledToEnglish(at: 100, in: "app.zen-browser.zen")
            u.modifierPressed(at: 100 + retry)
            XCTAssertTrue(u.arrived(in: "pro.bettercmdtab.BetterCmdTab", at: 100 + arrive), "\(retry) \(arrive)")
            XCTAssertFalse(u.arrived(in: "com.vng.zalo", at: 100 + arrive + 1), "chỉ một lần")
        }
    }

    /// Lần đổi chế độ thật thì giữ: đã gõ ở chế độ mới; chuyển ứng dụng không bằng ⌘ (bấm chuột); ⌘ được nhấn sau hơn
    /// `retryWindow`; vẫn ở ứng dụng cũ; chế độ đã đổi vì lý do khác.
    func testRealToggleIsKept() {
        func toggled() -> UnusedToggle {
            var u = UnusedToggle()
            u.toggledToEnglish(at: 100, in: "A")
            return u
        }
        var typed = toggled()
        XCTAssertFalse(typed.keyTyped())
        typed.modifierPressed(at: 100.4)
        XCTAssertFalse(typed.arrived(in: "B", at: 100.6))
        var clicked = toggled()
        XCTAssertFalse(clicked.arrived(in: "B", at: 100.5))
        var later = toggled()
        later.modifierPressed(at: 100 + UnusedToggle.retryWindow + 0.1)
        XCTAssertFalse(later.arrived(in: "B", at: 102))
        var same = toggled()
        same.modifierPressed(at: 100.3)
        XCTAssertFalse(same.arrived(in: "A", at: 100.5), "gắn lại vào ô của chính ứng dụng đó: chưa nói gì")
        XCTAssertTrue(same.arrived(in: "B", at: 100.9))
        var changed = toggled()
        changed.modifierPressed(at: 100.3)
        changed.modeChanged()
        XCTAssertFalse(changed.arrived(in: "B", at: 100.5))
        var held = toggled()
        held.modifierPressed(at: 100.3)
        XCTAssertFalse(held.arrived(in: "B", at: 100.3 + UnusedToggle.switchWindow + 1))
        // ⌘ nhấn nhiều lần: tính lần đầu.
        var twice = toggled()
        twice.modifierPressed(at: 100.4)
        twice.modifierPressed(at: 103)
        XCTAssertTrue(twice.arrived(in: "B", at: 104))
    }

    /// Người muốn tiếng Anh thật bấm lại phím tắt rồi gõ: thôi dùng quy tắc. Bấm lại mà lại chuyển ứng dụng ngay (cú hụt thứ
    /// hai), hay gõ vài phím rồi đổi về tiếng Việt, thì vẫn dùng.
    func testRegret() {
        func slip(_ u: inout UnusedToggle, at t: Double) -> Bool {
            u.modeChanged()
            u.toggledToEnglish(at: t, in: "A")
            u.modifierPressed(at: t + 0.4)
            defer { u.modeChanged() }
            return u.arrived(in: "B", at: t + 0.6)
        }
        var u = UnusedToggle()
        XCTAssertTrue(slip(&u, at: 100))
        u.modeChanged()
        u.toggledToEnglish(at: 103, in: "B")
        for _ in 1..<UnusedToggle.regretKeys { XCTAssertFalse(u.keyTyped()) }
        XCTAssertTrue(u.keyTyped())
        XCTAssertFalse(u.keyTyped(), "báo một lần")
        var again = UnusedToggle()
        XCTAssertTrue(slip(&again, at: 100))
        XCTAssertTrue(slip(&again, at: 110), "cú hụt thứ hai vẫn được nhận ra")
        for _ in 0..<40 { XCTAssertFalse(again.keyTyped(), "đang ở tiếng Việt") }
        var noticed = UnusedToggle()
        XCTAssertTrue(slip(&noticed, at: 100))
        noticed.modeChanged()
        noticed.toggledToEnglish(at: 105, in: "B")
        for _ in 0..<7 { XCTAssertFalse(noticed.keyTyped()) }
        noticed.modeChanged()                                    // nhận ra, đổi về tiếng Việt
        for _ in 0..<40 { XCTAssertFalse(noticed.keyTyped()) }
        var late = UnusedToggle()
        XCTAssertTrue(slip(&late, at: 100))
        late.modeChanged()
        late.toggledToEnglish(at: 100.6 + UnusedToggle.regretWindow + 1, in: "B")
        for _ in 0..<40 { XCTAssertFalse(late.keyTyped()) }
    }

    // MARK: Giành chế độ với công cụ khác

    /// LockIME trên máy người dùng (nhịp 0,35 s): GTV chọn lại chế độ của mình hai lần, tới lần thứ ba thì theo.
    func testContestYieldsAtTheThirdTime() {
        var c = ModeContest()
        var t = 10.0
        var kept = 0
        while !c.rejects(true, at: t) {
            kept += 1
            c.regained()                    // hệ thống báo chế độ GTV vừa chọn lại
            t += 0.36
            if kept > 10 { break }
        }
        XCTAssertEqual(kept, ModeContest.limit - 1)
    }

    /// Hệ thống tự chọn lại chế độ nó nhớ cho ứng dụng: một lần đổi báo hai lần (setValue + thông báo) chỉ tính một; mỗi lần
    /// chuyển ứng dụng đếm lại từ đầu; cách nhau lâu thì không phải giành nhau.
    func testSystemRestoresNeverWin() {
        var twice = ModeContest()
        for i in 0..<6 { XCTAssertFalse(twice.rejects(false, at: 10 + Double(i) * 0.1), "chưa thấy chế độ của GTV có hiệu lực") }
        var switching = ModeContest()
        for i in 0..<20 {
            switching.reset()
            XCTAssertFalse(switching.rejects(false, at: 10 + Double(i) * 0.4))
            switching.regained()
        }
        var slow = ModeContest()
        for i in 0..<20 {
            XCTAssertFalse(slow.rejects(false, at: 10 + Double(i) * (ModeContest.window + 0.1)))
            slow.regained()
        }
        var other = ModeContest()
        for i in 0..<10 {
            XCTAssertFalse(other.rejects(i % 2 == 0, at: 10 + Double(i) * 0.3), "hai chế độ khác nhau: không ai cố giữ một chế độ")
            other.regained()
        }
    }

    // MARK: Cả lần giữ phím bổ trợ

    func testModifierHold() {
        var h = ModifierHold()
        XCTAssertNil(h.since)
        h.changed(held: 1, pressed: true, at: 10)          // ⌘
        h.changed(held: 2, pressed: true, at: 10.4)        // ⇧
        XCTAssertEqual(h.since, 10)
        h.changed(held: 1, pressed: false, at: 10.5)       // nhả ⇧, còn ⌘
        XCTAssertEqual(h.since, 10, "còn giữ ⌘: vẫn lần giữ đó")
        h.keyDown()
        h.changed(held: 2, pressed: true, at: 10.8)
        XCTAssertTrue(h.used)
        h.changed(held: 0, pressed: false, at: 11)
        XCTAssertNil(h.since)
        XCTAssertFalse(h.used)
        // Lần nhả đi tới ứng dụng khác (bộ gõ không thấy): lần nhấn sau vẫn là lần giữ mới.
        h.changed(held: 1, pressed: true, at: 20)
        h.keyDown()
        h.changed(held: 1, pressed: true, at: 30)
        XCTAssertEqual(h.since, 30)
        XCTAssertFalse(h.used)
    }

    private static let cmd: UInt64 = 0x100000
    private static let shift: UInt64 = 0x20000

    /// Một lần giữ ⌘ rồi ⇧ như `LiveInput` đọc trên macOS 27: 8 ms một lần từ lúc ⌘ được nhấn, 2 ms từ lúc đủ tổ hợp.
    /// `tab`: Tab được nhấn (và nhả sau 60 ms) — `swallowed`: bị công cụ khác chặn, chỉ HID thấy. `letters`: phím chữ của
    /// phím tắt ứng dụng (chỉ thấy qua sự kiện HID).
    private func tap(shiftDown: Double, shiftUp: Double, cmdUp: Double, tab: Double? = nil, swallowed: Bool = false,
                     letters: [Double] = [], heldSince: Bool = true) -> Bool {
        var hid = [10.0, shiftDown, shiftUp, cmdUp]
        if let tab { hid += [tab, tab + 0.06] }
        for l in letters { hid += [l, l + 0.07] }
        func flags(_ t: Double) -> UInt64 {
            (t >= 10 && t < cmdUp ? Self.cmd : 0) | (t >= shiftDown && t < shiftUp ? Self.shift : 0)
        }
        func keys(_ t: Double) -> Set<UInt16> { tab.map { t >= $0 && t < $0 + 0.06 ? [48] : [] } ?? [] }
        func latest(_ t: Double) -> Double { hid.filter { $0 <= t }.max() ?? -100 }
        var log = PressLog()
        func read(_ t: Double) {
            log.sample(at: t, held: swallowed ? [] : keys(t), button: false, flags: flags(t), physical: keys(t), physicalButton: false)
        }
        let start = 10.002, arm = shiftDown + 0.003
        read(start)
        log.startHold()
        log.noteHID(latest(start))
        var t = start + 0.008
        while t < arm { read(t); log.noteHID(latest(t)); t += 0.008 }
        read(arm)
        log.startHID()
        log.noteHID(latest(arm))
        t = arm + 0.002
        while t < cmdUp + 0.004 { read(t); log.noteHID(latest(t)); t += 0.002 }
        return log.hotkeyTapClean(armedAt: arm, lastKeyAt: -10, heldSince: heldSince ? start : nil)
    }

    /// ⌘⇧ bấm rồi nhả: vẫn là phím tắt, kể cả khi hai phím cách nhau.
    func testDeliberateTapStillCounts() {
        for lead in [0.02, 0.08, 0.2, 0.45, 0.9] {
            XCTAssertTrue(tap(shiftDown: 10 + lead, shiftUp: 10 + lead + 0.09, cmdUp: 10 + lead + 0.12), "\(lead)")
        }
    }

    /// ⌘Tab (Tab bị bảng chuyển ứng dụng chặn hay không), còn giữ ⌘ rồi chạm ⇧, rồi nhả: không phải phím tắt. Cách cũ (chỉ xét
    /// từ lúc đủ tổ hợp) coi là phím tắt.
    func testAppSwitchThenShiftIsNotATap() {
        for swallowed in [false, true] {
            XCTAssertFalse(tap(shiftDown: 10.35, shiftUp: 10.45, cmdUp: 10.6, tab: 10.1, swallowed: swallowed))
            XCTAssertTrue(tap(shiftDown: 10.35, shiftUp: 10.45, cmdUp: 10.6, tab: 10.1, swallowed: swallowed, heldSince: false),
                          "đối chứng: cách cũ")
        }
        // Tab bấm SAU khi đủ tổ hợp (⌘⇧Tab) mà bị chặn.
        XCTAssertFalse(tap(shiftDown: 10.05, shiftUp: 10.4, cmdUp: 10.45, tab: 10.15, swallowed: true))
    }

    /// ⌘C rồi vẫn giữ ⌘, chạm ⇧: không phải phím tắt.
    func testShortcutThenShiftIsNotATap() {
        XCTAssertFalse(tap(shiftDown: 10.8, shiftUp: 10.9, cmdUp: 11, letters: [10.2]))
        XCTAssertTrue(tap(shiftDown: 10.8, shiftUp: 10.9, cmdUp: 11, letters: [10.2], heldSince: false), "đối chứng: cách cũ")
    }
}
