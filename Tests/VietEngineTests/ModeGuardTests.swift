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
        typed.keyTyped()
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

    /// Điều khiển từ xa: không biết chắc lần nhấn có trơn không (⌘⇧C chép địa chỉ trang trông như ⌘⇧). Chưa gõ phím nào mà sang ứng dụng khác thì không
    /// phải lần đổi chế độ, dù bộ gõ không thấy ⌘ được nhấn lại — đúng ba lần nhảy chế độ ngày 23/12/2026 trên máy người dùng (tới bảng chuyển ứng dụng
    /// sau 0,63 / 0,43 / 0,38 giây).
    func testUnsureToggleBeforeAppSwitchIsASlip() {
        func toggled() -> UnusedToggle {
            var u = UnusedToggle()
            u.toggledToEnglish(at: 100, in: "app.zen-browser.zen", .unknown)
            return u
        }
        for arrive in [0.1, 0.38, 0.43, 0.63, 2, 6, 19.5] {
            var u = toggled()
            XCTAssertFalse(u.arrived(in: "app.zen-browser.zen", at: 100 + arrive / 2), "gắn lại vào ô của chính ứng dụng đó")
            XCTAssertTrue(u.arrived(in: "pro.bettercmdtab.BetterCmdTab", at: 100 + arrive), "\(arrive)")
            XCTAssertFalse(u.arrived(in: "com.superlogical.rex", at: 101 + arrive), "chỉ một lần")
        }
        // ⌘ nhấn lại muộn hơn `retryWindow` cũng vậy.
        var late = toggled()
        late.modifierPressed(at: 104)
        XCTAssertTrue(late.arrived(in: "com.superlogical.rex", at: 104.4))
        // Đã gõ ở tiếng Anh, đã đổi chế độ vì lý do khác, hay đã lâu: lần đổi thật.
        var typed = toggled()
        typed.keyTyped()
        XCTAssertFalse(typed.arrived(in: "com.superlogical.rex", at: 101))
        var changed = toggled()
        changed.modeChanged()
        XCTAssertFalse(changed.arrived(in: "com.superlogical.rex", at: 101))
        var old = toggled()
        XCTAssertFalse(old.arrived(in: "com.superlogical.rex", at: 121))
        // Bộ đếm của hệ thống nói là nhấn trơn: chỉ còn là bấm hụt nếu sang ứng dụng khác ngay.
        for (arrive, slip) in [(0.38, true), (0.63, true), (1.1, true), (1.5, false), (4, false)] {
            var counted = toggled()
            counted.confirmed()
            XCTAssertEqual(counted.arrived(in: "com.superlogical.rex", at: 100 + arrive), slip, "\(arrive)")
        }
    }

    /// Quy tắc không bao giờ tự tắt: bấm hụt, lại bấm hụt rồi gõ cả câu lệnh ở tiếng Anh (1.15.7 tới đây là thôi dùng nó vĩnh viễn), lần sau vẫn được
    /// nhận ra.
    func testGuardNeverTurnsItselfOff() {
        for sure in [UnusedToggle.Certainty.certain, .counted, .unknown] {
            var u = UnusedToggle()
            var t = 100.0
            for _ in 0..<6 {
                u.modeChanged()
                u.toggledToEnglish(at: t, in: "app.zen-browser.zen", sure)
                u.modifierPressed(at: t + 0.4)
                XCTAssertTrue(u.arrived(in: "pro.bettercmdtab.BetterCmdTab", at: t + 0.6), "\(sure) \(t)")
                u.modeChanged()
                u.toggledToEnglish(at: t + 5, in: "com.superlogical.rex", sure)
                for _ in 0..<60 { u.keyTyped() }
                t += 30
            }
        }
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

    fileprivate static let cmd: UInt64 = 0x100000
    fileprivate static let shift: UInt64 = 0x20000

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

    /// Bảng chuyển ứng dụng nuốt luôn phím Tab (BetterCmdTab), máy đang được điều khiển từ xa: bộ đếm của hệ thống nói không phím nào xen vào. Máy người dùng, 24/12/2026 22:33:49 (1.15.7):
    /// ⌘ giữ sẵn 992 ms, rồi ⌘⇧ 387 ms, thả ra là sang Royal TSX — chế độ nhảy sang tiếng Anh và nằm đó hai mươi phút.
    func testSwitcherThatEatsTabIsNotTheHotkey() {
        let panel = "pro.bettercmdtab.BetterCmdTab", target = "com.lemonmojo.RoyalTSX.App"
        XCTAssertTrue(ChordProof.endsSwitch(lead: 0.992, from: panel, to: panel))
        // Mọi cú ⌘⇧ khác trong nhật ký của máy ấy, và người bấm chậm.
        for ms in [2, 3, 6, 12, 13, 15, 16, 17, 18, 19, 20, 23, 24, 25, 26, 27, 28, 29, 30, 33, 48, 120, 250, 390] {
            XCTAssertFalse(ChordProof.endsSwitch(lead: Double(ms) / 1000, from: target, to: target), "\(ms) ms")
        }
        // ⌘⇧ nhấn cùng lúc, Tab bị nuốt, ứng dụng đã đổi trước khi lần nhả tới bộ gõ.
        XCTAssertTrue(ChordProof.endsSwitch(lead: 0.02, from: panel, to: target))
        XCTAssertTrue(ChordProof.endsSwitch(lead: nil, from: panel, to: target))
        // Lần giữ bắt đầu bằng ⇧, hay không biết ứng dụng nào: không nói gì.
        XCTAssertFalse(ChordProof.endsSwitch(lead: nil, from: target, to: target))
        XCTAssertFalse(ChordProof.endsSwitch(lead: 0.02, from: "", to: target))
        // Đổi sau lúc nhả: chưa gõ phím nào mà tới ứng dụng khác — kể cả về lại đúng ứng dụng vừa rời, vì tổ hợp được nhấn ở bảng chuyển ứng dụng.
        for back in [target, "app.zen-browser.zen"] {
            var u = UnusedToggle()
            u.toggledToEnglish(at: 100, in: panel, .unknown)
            XCTAssertTrue(u.arrived(in: back, at: 100.4))
        }
    }

    /// Ứng dụng đang bận không giao lần nhấn lại ⌘ cho bộ gõ: thấy nó ở trạng thái phím bổ trợ của hệ thống.
    func testRetrySeenOnlyByTheSystem() {
        var log = PressLog()
        func read(_ t: Double, _ f: UInt64) { log.sample(at: t, held: [], button: false, flags: f) }
        read(10, 0); read(10.008, Self.cmd); read(10.05, Self.cmd | Self.shift)
        let armed = 10.051                                       // bộ gõ nhận đủ tổ hợp
        read(10.09, Self.cmd); read(10.12, 0)
        var unused = UnusedToggle()
        unused.toggledToEnglish(at: 10.125, in: "a")
        read(10.16, 0); read(10.2, 0)
        XCTAssertEqual(unused.awaitingRetry, 10.125)
        XCTAssertNil(log.modifierPress(after: armed + 0.02, flags: Self.cmd), "lần nhấn của chính tổ hợp không tính")
        read(10.24, Self.shift); read(10.28, 0)
        XCTAssertNil(log.modifierPress(after: armed + 0.02, flags: Self.cmd), "⇧ không tính")
        for t in stride(from: 10.32, to: 10.42, by: 0.04) { read(t, 0) }
        read(10.43, Self.cmd); read(10.46, 0)
        let press = log.modifierPress(after: armed + 0.02, flags: Self.cmd)
        XCTAssertEqual(press, 10.43)
        if let press { unused.modifierPressed(at: press) }
        XCTAssertNil(unused.awaitingRetry)
        XCTAssertTrue(unused.arrived(in: "b", at: 10.9))
    }

    // MARK: macOS 27, điều khiển từ xa — đồng hồ HID đứng yên, bộ đếm công bố mỗi 0,5 giây

    /// Một đoạn thao tác như máy người dùng cho thấy: phím bổ trợ tức thời; bộ đếm keyDown chỉ đổi ở các mốc 0,5 s (công bố trễ
    /// `publishLag`); đồng hồ HID chỉ nhích ở sự kiện đầu tiên cách lần nhích trước ít nhất 5 giây (đo 22/12/2026 lúc điều khiển
    /// từ xa: ⌘ nhấn lúc 597599,151 làm nó nhích đúng lúc đó, lần trước là 597593,568). `keys`: mọi keyDown (thời điểm, bộ gõ có
    /// nhận không).
    private struct Desk {
        var keys: [(t: Double, seen: Bool)] = []
        var firstDown = 10.0, secondDown = 10.08, firstUp = 10.2, lastUp = 10.23
        var publishLag = 0.01
        var hidLive = false
        /// Lần nhích trước của đồng hồ HID lúc điều khiển từ xa; nil: 2 giây trước lần giữ (không nhích trong lúc giữ).
        var lastTick: Double?
        /// Mọi sự kiện bàn phím của đoạn này, theo thứ tự.
        var events: [Double] { (keys.flatMap { [$0.t, $0.t + 0.06] } + [firstDown, secondDown, firstUp, lastUp]).sorted() }
        /// Lần nhấn lại ⌘ sau khi nhả; lúc gần nhất trước đó một phím có thể đã đi vòng.
        var nextCommand: Double?
        /// Tab của lần nhấn ⌘ ấy (bộ gõ không nhận; hệ thống đếm). `tabSampled`: đọc thấy nó ở trạng thái phím — bảng chuyển ứng dụng nuốt thì không.
        var tab: Double?
        var tabSampled = true
        var unseenChance = -Double.infinity
        /// Ứng dụng đang bận giao mọi sự kiện muộn bấy nhiêu giây. `byDelivery`: tính theo lúc bộ gõ nhận, như trước 1.15.7.
        var late = 0.0
        var byDelivery = false

        func flags(_ t: Double) -> UInt64 {
            (t >= firstDown && t < lastUp ? ModeGuardTests.cmd : 0) | (t >= secondDown && t < firstUp ? ModeGuardTests.shift : 0)
        }
        func count(_ t: Double) -> UInt32 {
            let mark = ChordProof.mark(before: t - publishLag)
            return 1000 + UInt32(keys.filter { $0.t <= mark }.count + (tab.map { $0 <= mark ? 1 : 0 } ?? 0))
        }
        func hid(_ t: Double) -> Double {
            let past = events.filter { $0 <= t }
            if hidLive { return past.last ?? 0 }
            var tick = lastTick ?? firstDown - 2
            for e in past where e - tick >= 5 { tick = e }
            return tick
        }
        /// (kết luận ngay lúc nhả, kết luận theo bộ đếm — cũng dưới dạng có / không / không biết).
        func run() -> (now: PressLog.TapVerdict, later: Bool?, verdict: ChordProof.Verdict) {
            var log = PressLog()
            func read(_ t: Double) {
                let tabHeld = tabSampled && (tab.map { t >= $0 && t < $0 + 0.06 } ?? false)
                log.sample(at: t, held: tabHeld ? [48] : [], button: false, flags: flags(t), keyDownCount: count(t))
            }
            let start = firstDown + 0.002 + late, arm = secondDown + 0.003 + late, end = lastUp + 0.003 + late
            let lag = byDelivery ? 0 : late
            read(start); log.startHold(); log.noteHID(hid(start))
            var t = start + 0.008
            while t < arm { read(t); log.noteHID(hid(t)); t += 0.008 }
            read(arm); log.startHID(); log.noteHID(hid(arm))
            t = arm + 0.002
            while t < end { read(t); log.noteHID(hid(t)); t += 0.002 }
            read(end); log.noteHID(hid(end))
            let received = keys.filter(\.seen).map(\.t)
            let now = log.hotkeyTap(armedAt: arm - lag, lastKeyAt: received.filter { $0 < arm - lag }.max() ?? -10, heldSince: start - lag)
            log.endHID()
            let proof = ChordProof(heldSince: start - lag, releasedAt: end - lag, lastUnseenChance: unseenChance)
            t = end
            while t < proof.readAt { t += 0.008; read(t) }
            let after = nextCommand.map { $0 > end - lag && $0 <= proof.due } ?? false
            // Giờ của phím cuối cùng hệ thống ghi nhận: công bố ở mốc, làm tròn xuống mốc.
            let last = keys.map(\.t).filter { $0 <= ChordProof.mark(before: t - publishLag) }.max().map(ChordProof.mark)
            let verdict = proof.judge(published: log.published, received: received, modifierAfter: after,
                                      specialsAfter: log.specialPresses(after: proof.releasedAt, before: proof.due),
                                      lastKeyDown: byDelivery ? nil : last ?? 1).verdict
            return (now, verdict == .clean ? true : verdict == .dirty ? false : nil, verdict)
        }
    }

    /// ⌘⇧C ở trình duyệt (chép địa chỉ trang) rồi sang ứng dụng khác để dán — thao tác của người dùng ngay trước mỗi lần chế độ
    /// nhảy. Chữ C không tới bộ gõ. Bàn phím thật (đồng hồ HID chạy) thì biết ngay; điều khiển từ xa (đứng yên) thì "không biết",
    /// và bộ đếm cho biết có phím xen vào.
    func testCopyLinkShortcutIsNeverTheHotkey() {
        for offset in stride(from: 0.0, to: 0.5, by: 0.03) {
            for hold in [0.12, 0.2, 0.35] {
                var d = Desk()
                (d.firstDown, d.secondDown) = (10 + offset, 10.07 + offset)
                (d.firstUp, d.lastUp) = (d.secondDown + hold, d.secondDown + hold + 0.03)
                d.keys = [(d.secondDown + 0.05, false)]
                let label = "lệch mốc \(offset), giữ \(hold)"
                let dead = d.run()
                XCTAssertEqual(dead.now, .unknown, label)
                XCTAssertEqual(dead.later, false, label)
                d.hidLive = true
                XCTAssertEqual(d.run().now, .dirty, label)
            }
        }
    }

    /// ⌘⇧C rồi ⌘Tab liền tay (máy người dùng 23/12/2026: ⌘Tab tới 0,2 – 0,5 giây sau khi nhả ⌘⇧): ở mọi chỗ so với mốc không bao giờ là "nhấn trơn".
    /// Tới 1.15.7 chữ C được tính là của lần nhấn ⌘ sau. ⌘⇧ thật rồi ⌘Tab ngay thì vẫn là nhấn trơn khi đọc thấy phím Tab.
    func testCopyLinkThenSwitchAtOnce() {
        for offset in stride(from: 0.0, to: 0.5, by: 0.02) {
            for command in [0.12, 0.2, 0.3, 0.4] {
                for tab in [0.05, 0.12, 0.28] {
                    for sampled in [true, false] {
                        for letter in [true, false] {
                            var d = Desk()
                            (d.firstDown, d.secondDown) = (10 + offset, 10.017 + offset)
                            (d.firstUp, d.lastUp) = (d.secondDown + 0.13, d.secondDown + 0.14)
                            d.keys = letter ? [(d.secondDown + 0.05, false)] : []
                            d.nextCommand = d.lastUp + command
                            d.tab = d.lastUp + command + tab
                            d.tabSampled = sampled
                            let r = d.run(), label = "lệch mốc \(offset), ⌘ sau \(command), Tab sau \(tab), đọc thấy Tab \(sampled)"
                            if letter {
                                XCTAssertNotEqual(r.verdict, .clean, label)
                            } else if sampled, abs((d.tab! / 0.5).rounded() * 0.5 - d.tab!) > 0.01 {
                                XCTAssertEqual(r.verdict, .clean, label)           // (Tab đúng lúc mốc: trước hay sau nó thì không biết)
                            } else {
                                XCTAssertNotEqual(r.verdict, .dirty, label)
                            }
                        }
                    }
                }
            }
        }
    }

    /// Như trên lúc trình duyệt đang bận (vừa ⌘⇧R, trang đang nạp): mọi phím tới bộ gõ muộn, chữ C đã được đếm từ trước lúc bộ gõ
    /// nhận phím ⌘. Tính theo giờ của sự kiện thì vẫn biết; theo lúc nhận (trước 1.15.7) thì chế độ nhảy. ⌘⇧ thật thì vẫn đổi.
    func testCopyLinkShortcutInABusyApp() {
        var wrongBefore = 0, checked = 0
        for late in [0.0, 0.003, 0.06, 0.2, 0.45, 0.8, 1.7] {
            for offset in stride(from: 0.0, to: 0.5, by: 0.03) {
                for letter in [true, false] {
                    var d = Desk()
                    (d.firstDown, d.secondDown) = (10 + offset, 10.07 + offset)
                    (d.firstUp, d.lastUp) = (d.secondDown + 0.15, d.secondDown + 0.18)
                    if letter { d.keys = [(d.secondDown + 0.05, false)] }
                    d.late = late
                    let label = "giao muộn \(late), lệch mốc \(offset), có chữ C \(letter)"
                    let r = d.run()
                    XCTAssertEqual(r.now, .unknown, label)
                    XCTAssertEqual(r.later ?? true, !letter, label)
                    d.byDelivery = true
                    checked += 1
                    if (d.run().later ?? true) == letter { wrongBefore += 1 }
                }
            }
        }
        XCTAssertGreaterThan(wrongBefore, checked / 8, "đối chứng: tính theo lúc nhận thì sai")
    }

    /// Giao muộn mà quanh đó có gõ chữ (bộ gõ nhận): không đủ bằng chứng thì coi là phím tắt thật, không huỷ.
    func testLateRealTapAmongTypingIsNotCancelled() {
        for late in [0.2, 0.8] {
            for offset in stride(from: 0.0, to: 0.5, by: 0.05) {
                var d = Desk()
                (d.firstDown, d.secondDown, d.firstUp, d.lastUp) = (10 + offset, 10.04 + offset, 10.13 + offset, 10.15 + offset)
                d.late = late
                d.keys = [(d.firstDown - 0.31, true), (d.firstDown - 0.17, true), (d.lastUp + 0.12, true), (d.lastUp + 0.25, true)]
                XCTAssertNotEqual(d.run().later, false, "giao muộn \(late), lệch mốc \(offset)")
            }
        }
    }

    /// Bàn phím thật, nhấn chậm (giữ ⌘ hơn nửa giây rồi mới ⇧) lúc ứng dụng giao muộn: không ai đọc đoạn đầu của lần giữ — để bộ
    /// đếm trả lời, không coi luôn là có phím xen vào.
    func testSlowChordDeliveredLateIsLeftToTheCounter() {
        var d = Desk()
        (d.firstDown, d.secondDown, d.firstUp, d.lastUp) = (10.1, 10.8, 10.95, 10.98)
        d.hidLive = true
        XCTAssertEqual(d.run().now, .clean)
        d.late = 0.3
        XCTAssertEqual(d.run().now, .unknown)
        XCTAssertEqual(d.run().later, true)
        d.keys = [(10.4, false)]
        XCTAssertEqual(d.run().later, false)
    }

    /// Điều khiển từ xa mà đồng hồ HID nhích đúng ở một sự kiện của lần nhấn — kể cả ở chính lần nhả phím bổ trợ cuối, trông như
    /// đồng hồ đang ghi từng phím: vẫn không được coi ⌘⇧C là nhấn trơn. Nhấn trơn thật thì không bị huỷ.
    func testRemoteClockTickingInsideTheChord() {
        for offset in stride(from: 0.0, to: 0.5, by: 0.05) {
            for together in [false, true] {
                var d = Desk()
                (d.firstDown, d.secondDown) = (10 + offset, 10.07 + offset)
                (d.firstUp, d.lastUp) = (d.secondDown + 0.15, d.secondDown + (together ? 0.151 : 0.18))
                for letter in [true, false] {
                    d.keys = letter ? [(d.secondDown + 0.05, false)] : []
                    for (i, e) in d.events.enumerated() {
                        d.lastTick = e - 5
                        let r = d.run(), label = "nhích ở sự kiện \(i), lệch mốc \(offset), nhả cùng lúc \(together), có chữ C \(letter)"
                        if letter { XCTAssertNotEqual(r.now, .clean, label) } else { XCTAssertNotEqual(r.now, .dirty, label) }
                        XCTAssertEqual(r.later, !letter, label)
                    }
                }
            }
        }
    }

    /// ⌘⇧ bấm thật: bộ đếm xác nhận, dù ngay trước / ngay sau có gõ chữ (bộ gõ nhận), ở mọi chỗ so với mốc.
    func testRealTapIsConfirmed() {
        for offset in stride(from: 0.0, to: 0.5, by: 0.03) {
            for (before, after) in [(false, false), (true, false), (false, true), (true, true)] {
                var d = Desk()
                (d.firstDown, d.secondDown, d.firstUp, d.lastUp) = (10 + offset, 10.04 + offset, 10.13 + offset, 10.15 + offset)
                if before { d.keys += [(d.firstDown - 0.31, true), (d.firstDown - 0.17, true), (d.firstDown - 0.02, true)] }
                if after { d.keys += [(d.lastUp + 0.12, true), (d.lastUp + 0.25, true), (d.lastUp + 0.4, true)] }
                let r = d.run()
                XCTAssertEqual(r.now, .unknown, "lệch mốc \(offset)")
                XCTAssertEqual(r.later, true, "lệch mốc \(offset), gõ trước \(before), gõ sau \(after)")
                d.hidLive = true
                if !after { XCTAssertEqual(d.run().now, .clean, "đồng hồ HID chạy thật: biết ngay, như trước") }
            }
        }
    }

    /// Phím bộ gõ không thấy nằm NGOÀI lần giữ mà vẫn trong khoảng đếm: vừa ⌘V xong rồi bấm ⌘⇧ thật; bấm ⌘⇧ thật rồi ⌘V ngay. Có
    /// dịp như vậy thì cho qua một phím — không huỷ lần đổi thật.
    func testUnseenKeysAroundARealTapAreForgiven() {
        for offset in stride(from: 0.0, to: 0.5, by: 0.05) {
            var pasted = Desk()
            (pasted.firstDown, pasted.secondDown, pasted.firstUp, pasted.lastUp) = (10 + offset, 10.04 + offset, 10.13 + offset, 10.15 + offset)
            pasted.keys = [(pasted.firstDown - 0.2, false)]
            pasted.unseenChance = pasted.firstDown - 0.12
            XCTAssertEqual(pasted.run().later, true, "vừa ⌘V, lệch mốc \(offset)")
            var then = pasted
            then.keys = [(then.lastUp + 0.2, false)]
            then.unseenChance = -.infinity
            then.nextCommand = then.lastUp + 0.1
            // (V trước mốc: trông y như ⌘⇧C rồi ⌘Tab — không rõ, không phải "có phím xen vào".)
            XCTAssertNotEqual(then.run().verdict, .dirty, "rồi ⌘V ngay, lệch mốc \(offset)")
            // Đối chứng: không có dịp nào cho một phím ngoài lần giữ thì phím không thấy chỉ có thể nằm trong nó.
            pasted.unseenChance = -.infinity
            if offset > 0.21 { XCTAssertEqual(pasted.run().later, false, "lệch mốc \(offset)") }
        }
    }

    /// Không đọc được bộ đếm ở mốc nào (bộ gõ bị khựng): không kết luận.
    func testMissingCountsGiveNoAnswer() {
        let proof = ChordProof(heldSince: 10.1, releasedAt: 10.3)
        XCTAssertEqual(proof.judge(published: { _ in nil }, received: [], modifierAfter: false).verdict, .unknown)
        XCTAssertEqual(proof.judge(published: { $0 < 10.2 ? 5 : nil }, received: [], modifierAfter: false).verdict, .unknown)
        XCTAssertEqual(proof.due, 10.5)
        // Bộ đếm 32 bit quay vòng.
        XCTAssertEqual(proof.judge(published: { $0 < 10.2 ? UInt32.max : 1 }, received: [10.2, 10.4], modifierAfter: false).verdict, .clean)
        XCTAssertEqual(proof.judge(published: { $0 < 10.2 ? UInt32.max : 1 }, received: [10.2], modifierAfter: false).verdict, .dirty)
    }

    /// Ô mật khẩu đẩy máy sang ABC: đợi hết ô mật khẩu; macOS tự trả lại thì thôi, không trả thì GTV tự về.
    func testKeyboardLeftBehindByAPasswordField() {
        var k = SourceKeeper()
        k.sourceChanged(to: .keyboard, pushed: true)
        for i in 0..<40 { XCTAssertFalse(k.look(busy: true, at: Double(i) * 0.25), "còn trong ô mật khẩu") }
        XCTAssertFalse(k.look(busy: false, at: 10))
        XCTAssertFalse(k.look(busy: false, at: 10.25))
        XCTAssertTrue(k.look(busy: false, at: 10.5))
        k.sourceChanged(to: .gtv, pushed: false)
        XCTAssertFalse(k.watching)
        XCTAssertFalse(k.look(busy: false, at: 20))
        // Người dùng tự chọn ABC (không khoá), hay tự chọn một bộ gõ khác: không giành lại.
        k.sourceChanged(to: .keyboard, pushed: false)
        for i in 0..<20 { XCTAssertFalse(k.look(busy: false, at: 30 + Double(i))) }
        k.sourceChanged(to: .keyboard, pushed: true)
        k.sourceChanged(to: .otherMethod, pushed: true)
        for i in 0..<20 { XCTAssertFalse(k.look(busy: false, at: 60 + Double(i))) }
    }

    /// Chỗ đang đứng không nhận bộ gõ nào: thử vài lần rồi thôi, sang chỗ khác thì thử lại.
    func testKeeperNeverFightsForever() {
        var k = SourceKeeper(), returned = 0
        for i in 0..<80 {
            k.sourceChanged(to: .keyboard, pushed: true)
            for j in 0..<4 where k.look(busy: false, at: Double(i * 4 + j) * 0.25 * 0.2) { returned += 1 }
        }
        XCTAssertTrue(returned <= 9, "\(returned)")
        k.moved()
        k.sourceChanged(to: .keyboard, pushed: true)
        XCTAssertFalse(k.look(busy: false, at: 100)); XCTAssertTrue(k.look(busy: false, at: 100.5))
    }
}

/// Máy rời GTV: hệ thống đẩy đi hay người dùng chọn (`LeaveJudge`).
final class LeaveJudgeTests: XCTestCase {
    private let nobody: (Double) -> Bool = { _ in false }

    /// Ô mật khẩu giữ bàn phím lúc có thông báo mà lúc xét đã nhả (tự điền mật khẩu, trang tải lại): vẫn là hệ thống.
    func testPasswordFieldAlreadyGone() {
        var j = LeaveJudge()
        j.landed(at: 10)
        j.secureSeen(at: 20)
        XCTAssertTrue(j.pushed(at: 20.5, userActed: { _ in true }))
        XCTAssertFalse(j.pushed(at: 22, userActed: nobody))
    }

    /// IME Lab 52046668654: Safari vừa rời ô mật khẩu. GTV tự về (146,59), ô không gắn nên chọn lại (147,05 rồi 147,66), macOS đẩy sang U.S. ngay sau lần ấy; xét lúc 148,21.
    func testSafariPushesAgainAfterThePasswordField() {
        var j = LeaveJudge()
        j.secureSeen(at: 141)
        j.entered(at: 146.59, returning: true)
        j.landed(at: 146.72)
        j.entered(at: 147.05, returning: false)
        j.landed(at: 147.16)
        j.entered(at: 147.66, returning: false)
        XCTAssertTrue(j.pushed(at: 148.21, userActed: nobody))
        XCTAssertFalse(j.pushed(at: 148.21, userActed: { $0 <= 148 }), "người dùng vừa bấm ⌃Space hay mở menu bộ gõ: họ chọn")
    }

    /// Lần chọn của chính GTV không tới nơi: máy đang ở bàn phím nó đi ngang qua.
    func testOwnPassNeverLanded() {
        var j = LeaveJudge()
        j.landed(at: 50)
        j.entered(at: 100, returning: false)
        XCTAssertTrue(j.pushed(at: 100.6, userActed: nobody))
        j.landed(at: 100.7)
        XCTAssertFalse(j.pushed(at: 101, userActed: nobody), "đã về tới GTV rồi mới đổi: có ai đó chọn")
        XCTAssertFalse(j.pushed(at: 103, userActed: nobody))
    }

    /// vim với `im-select`: Esc thì chọn ABC. GTV vừa tự nối lại ô cho lần chọn trước của chính công cụ ấy cũng không được giành lại.
    func testToolThatSelectsABC() {
        var j = LeaveJudge()
        j.landed(at: 10)                                    // công cụ chọn GTV
        j.entered(at: 10.2, returning: false)               // ô điếc: GTV chọn lại
        j.landed(at: 10.3)
        XCTAssertFalse(j.pushed(at: 10.9, userActed: nobody))
        XCTAssertFalse(j.pushed(at: 60, userActed: nobody))
    }

    func testNothingHappened() { XCTAssertFalse(LeaveJudge().pushed(at: 5, userActed: nobody)) }
}
