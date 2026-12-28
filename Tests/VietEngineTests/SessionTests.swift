import XCTest
@testable import VietEngine

/// Ô nhập liệu giả, mô phỏng hành vi của ứng dụng thật.
final class Field: TextClient {
    var units: [UInt16] = []          // văn bản (UTF-16)
    var sel = (location: 0, length: 0)
    var readable = true               // ứng dụng có cho đọc văn bản không
    var suggestions: [String] = []    // gợi ý tự động kiểu thanh địa chỉ
    /// Mô phỏng ứng dụng Qt (Telegram): chuỗi chèn vào trùng ký tự phím đang bấm thì bị coi là nhấn
    /// phím thường — bỏ qua vùng cần thay, chèn tại con trỏ.
    var qtStyle = false
    /// Mô phỏng ô nhập liệu trong trang web (Chrome, Electron): marked text bỏ qua vùng cần thay,
    /// đặt tại con trỏ; thay trực tiếp thì đúng.
    var chromiumStyle = false
    private var currentKey: Character?

    let session = Session()
    var options = EngineOptions()
    /// Đồng hồ (giây): bài thử tự cho trôi khi cần "một lúc sau".
    var now = 0.0
    func currentTime() -> Double { now }

    var text: String { String(decoding: units, as: UTF16.self) }

    // MARK: TextClient
    func selectedRange() -> (location: Int, length: Int)? { sel }
    func text(location: Int, length: Int) -> String? {
        guard readable, location >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with s: String) {
        if qtStyle, let k = currentKey, s == String(k) || s.isEmpty {
            // Qt: chuỗi trùng phím đang bấm -> coi như phím thường; chuỗi rỗng -> bị bỏ qua.
            if !s.isEmpty { insertAtCursor(s) }
            return
        }
        units.replaceSubrange(location..<location + length, with: Array(s.utf16))
        sel = (location + s.utf16.count, 0)
        autocomplete()
    }
    /// Ô đã nhận phần đang soạn (marked text) — ô thật sẽ vẽ gạch chân.
    var markedSeen = false
    func setMarkedText(_ text: String) { if !text.isEmpty { markedSeen = true } }
    func replaceViaMarkedText(location: Int, length: Int, with s: String) {
        if chromiumStyle { insertAtCursor(s); return }
        // Qt và ứng dụng Cocoa: marked text thay đúng vùng, sau đó chốt.
        units.replaceSubrange(location..<location + length, with: Array(s.utf16))
        sel = (location + s.utf16.count, 0)
    }
    func insertText(_ text: String) { insertAtCursor(text) }

    private func insertAtCursor(_ text: String) {
        units.replaceSubrange(sel.location..<sel.location + sel.length, with: Array(text.utf16))
        sel = (sel.location + text.utf16.count, 0)
        autocomplete()
    }

    // MARK: Thao tác của người dùng
    func type(_ keys: String) {
        for k in keys {
            currentKey = k
            if !session.handle(.char(k), self, options: options, forceMarked: false, qtApp: qtStyle) {
                insertText(String(k))        // ứng dụng tự xử lý phím
            }
            currentKey = nil
        }
    }

    func backspace() {
        if session.handle(.backspace, self, options: options, forceMarked: false, qtApp: qtStyle) { return }
        if sel.length > 0 {
            units.removeSubrange(sel.location..<sel.location + sel.length)
        } else if sel.location > 0 {
            let before = String(decoding: units[0..<sel.location], as: UTF16.self)
            let n = before.last!.utf16.count
            units.removeSubrange(sel.location - n..<sel.location)
            sel.location -= n
        }
        sel.length = 0
    }

    /// Cmd+A — ứng dụng tự xử lý, bộ gõ không thấy.
    func selectAll() { sel = (0, units.count) }
    /// ← / → (AppKit đưa tới như ký tự), Home / End.
    func arrow(left: Bool) {
        XCTAssertFalse(session.handle(.char(left ? Session.leftArrow : Session.rightArrow), self, options: options, forceMarked: false))
        sel = (left ? max(0, sel.location - 1) : min(units.count, sel.location + max(1, sel.length)), 0)
    }
    func jump(end: Bool) {
        XCTAssertFalse(session.handle(.char(end ? "\u{F72B}" : "\u{F729}"), self, options: options, forceMarked: false))
        sel = (end ? units.count : 0, 0)
    }

    private func autocomplete() {
        let t = text
        guard sel.location == units.count, !t.isEmpty,
              let s = suggestions.first(where: { $0.hasPrefix(t) && $0 != t }) else { return }
        let rest = Array(s.utf16.dropFirst(units.count))
        units += rest
        sel.length = rest.count
    }
}

/// Ô soạn thảo kiểu Slate trong WebKit (ô soạn tin của Discord ở Dorion): lúc rỗng, trang giữ một ký tự không hiện gì (U+FEFF)
/// và báo con trỏ ở SAU nó (vị trí 1). Chữ đầu tiên gõ vào thay chỗ ký tự đó — con trỏ vẫn báo 1. Xoá hết chữ thì ký tự đó
/// trở lại. Mọi câu trả lời đều tức thời (ô không chậm).
private final class SlateLikeField: TextClient {
    private static let hole: [UInt16] = [0xFEFF]
    /// Chữ thật của ô (không tính ký tự giữ chỗ).
    var units: [UInt16] = []
    private var caret = 0
    let session = Session()
    var options = EngineOptions()
    var now = 0.0

    var text: String { String(decoding: units, as: UTF16.self) }
    private var shown: [UInt16] { units.isEmpty ? Self.hole : units }

    func currentTime() -> Double { now }
    func selectedRange() -> (location: Int, length: Int)? { (units.isEmpty ? 1 : caret, 0) }
    func text(location: Int, length: Int) -> String? {
        let all = shown
        guard location >= 0, length >= 0, location + length <= all.count else { return nil }
        return String(decoding: all[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with s: String) {
        if units.isEmpty {
            units = Array(s.utf16)          // chữ thay chỗ ký tự giữ chỗ, bất kể vùng bộ gõ đưa
            caret = units.count
            return
        }
        let from = min(max(0, location), units.count)
        let to = min(units.count, from + max(0, length))
        units.replaceSubrange(from..<to, with: Array(s.utf16))
        caret = from + s.utf16.count
    }
    func setMarkedText(_ text: String) {}
    func insertText(_ text: String) { replaceText(location: caret, length: 0, with: text) }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { replaceText(location: location, length: length, with: text) }

    /// Gõ `keys` ("\u{8}": ⌫), mỗi phím cách phím trước `gap` giây.
    func type(_ keys: String, gap: Double = 0.12) {
        for k in keys {
            now += gap
            if k == "\u{8}" {
                if !session.handle(.backspace, self, options: options, forceMarked: false), caret > 0, !units.isEmpty {
                    units.remove(at: caret - 1)
                    caret -= 1
                }
            } else if !session.handle(.char(k), self, options: options, forceMarked: false) {
                insertText(String(k))
            }
        }
    }

    /// Trang tự xoá ô (JavaScript): bộ gõ không thấy gì.
    func clearedByPage() {
        units = []
        caret = 0
    }

    /// ⌘⌫: ứng dụng xoá cả dòng; bộ gõ chỉ thấy một phím tắt.
    func deleteLine() {
        now += 0.2
        _ = session.handle(.other, self, options: options, forceMarked: false)
        units = []
        caret = 0
    }

    /// WebKit gắn bộ gõ muộn: `raw` do người dùng gõ đi thẳng vào trang (không qua bộ gõ), rồi bộ gõ mới được gắn vào ô.
    /// `resumes`: GTVInput báo phím kế tiếp là phím đầu tiên sau khi gắn (`Session.resumeTypedBeforeAttach`).
    func typedBeforeAttach(_ raw: String, resumes: Bool = true) {
        for k in raw { insertText(String(k)) }
        session.reset()
        session.fieldChanged()
        if resumes { session.resumeTypedBeforeAttach(maxLetters: 3) }
    }
}

/// Ô có bộ đệm chậm như Chromium / Electron: bộ gõ đọc vị trí con trỏ và chữ từ một bản chụp chỉ cập nhật khi `flush()`
/// (trang báo lại), còn phím và lần sửa của bộ gõ áp dụng ngay, theo thứ tự, lên văn bản thật. `backspaceAlways`: ⌫ luôn
/// chạy cả khi bộ gõ trả lời đã xử lý (Chromium).
private final class LaggyField: TextClient {
    var real: [UInt16] = []
    var caret = 0
    private var snap: [UInt16] = []
    private var snapCaret = 0
    var autoFlush = true
    var backspaceAlways = false
    let session = Session()
    var options = EngineOptions()
    /// Đồng hồ (giây): bài thử tự cho trôi khi cần "một lúc sau".
    var now = 0.0
    func currentTime() -> Double { now }

    var text: String { String(decoding: real, as: UTF16.self) }

    func flush() { snap = real; snapCaret = caret }

    func selectedRange() -> (location: Int, length: Int)? { (snapCaret, 0) }
    func text(location: Int, length: Int) -> String? {
        guard location >= 0, location + length <= snap.count else { return nil }
        return String(decoding: snap[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with s: String) {
        let end = min(location + length, real.count)
        guard location >= 0, location <= end else { return }
        real.replaceSubrange(location..<end, with: Array(s.utf16))
        caret = location + s.utf16.count
    }
    func setMarkedText(_ text: String) { XCTFail("gõ trực tiếp") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("không phải Qt") }
    func insertText(_ s: String) {
        real.insert(contentsOf: Array(s.utf16), at: caret)
        caret += s.utf16.count
    }

    func type(_ keys: String) {
        for k in keys {
            if !session.handle(.char(k), self, options: options, forceMarked: false) { insertText(String(k)) }
            if autoFlush { flush() }
        }
    }

    func backspace() {
        let handled = session.handle(.backspace, self, options: options, forceMarked: false)
        if (!handled || backspaceAlways), caret > 0 {
            real.remove(at: caret - 1)
            caret -= 1
        }
        if autoFlush { flush() }
    }
}

/// Ô gõ trực tiếp báo con trỏ / chữ chậm `lag` giây sau mỗi thay đổi (ô có bộ đệm phía ứng dụng), có đồng hồ và timer thật.
/// `blackoutUntil`: trước lúc đó ô trả lời tạm {0,0} và không cho đọc chữ (ô vừa được gắn, ứng dụng vừa được chuyển tới).
private final class SlowField: TextClient {
    var real: [UInt16] = []
    var caret = 0
    private var shown: [UInt16] = []
    private var shownCaret = 0
    var lag = 0.02
    var blackoutUntil = 0.0
    var now = 0.0
    private var timers: [(at: Double, work: () -> Void)] = []
    private var reports: [(at: Double, units: [UInt16], caret: Int)] = []
    var markedSeen = false
    let session = Session()
    var options = EngineOptions()

    var text: String { String(decoding: real, as: UTF16.self) }

    func selectedRange() -> (location: Int, length: Int)? { now < blackoutUntil ? (0, 0) : (shownCaret, 0) }
    func text(location: Int, length: Int) -> String? {
        guard now >= blackoutUntil, location >= 0, location + length <= shown.count else { return nil }
        return String(decoding: shown[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with s: String) {
        let end = min(location + length, real.count)
        guard location >= 0, location <= end else { return }
        real.replaceSubrange(location..<end, with: Array(s.utf16))
        caret = location + s.utf16.count
        changed()
    }
    func setMarkedText(_ text: String) { if !text.isEmpty { markedSeen = true } }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("không phải Qt") }
    func insertText(_ s: String) {
        real.insert(contentsOf: Array(s.utf16), at: caret)
        caret += s.utf16.count
        changed()
    }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { timers.append((now + delay, work)) }
    func currentTime() -> Double { now }
    private func changed() { reports.append((now + lag, real, caret)) }

    func tick(_ seconds: Double) {
        var steps = Int((seconds * 1000).rounded())
        while steps > 0 {
            steps -= 1
            now += 0.001
            let ready = reports.filter { $0.at <= now + 1e-9 }
            reports.removeAll { $0.at <= now + 1e-9 }
            if let last = ready.last { shown = last.units; shownCaret = last.caret }
            let due = timers.filter { $0.at <= now + 1e-9 }
            timers.removeAll { $0.at <= now + 1e-9 }
            due.forEach { $0.work() }
        }
    }
    /// Gõ `keys`, cách nhau `every` giây.
    func type(_ keys: String, every: Double) {
        for k in keys {
            tick(every)
            if !session.handle(.char(k), self, options: options, forceMarked: false) { insertText(String(k)) }
        }
    }
    /// Ứng dụng tự xoá trắng ô (gửi tin bằng ⏎ mà bộ gõ không thấy) và báo ngay.
    func appClears() {
        real = []
        caret = 0
        shown = []
        shownCaret = 0
        reports = []
    }
    func finish() { tick(0.6) }
}

/// Ô kiểu Qt 5: luôn báo con trỏ ở 0, không cho đọc chữ, bỏ qua vùng cần thay (chèn tại con trỏ).
private final class Qt5Field: TextClient {
    var units: [UInt16] = []
    let session = Session()
    var options = EngineOptions()
    var text: String { String(decoding: units, as: UTF16.self) }

    func selectedRange() -> (location: Int, length: Int)? { (0, 0) }
    func text(location: Int, length: Int) -> String? { nil }
    func replaceText(location: Int, length: Int, with s: String) { units += Array(s.utf16) }
    func setMarkedText(_ text: String) {}
    func replaceViaMarkedText(location: Int, length: Int, with s: String) { units += Array(s.utf16) }
    func insertText(_ s: String) { units += Array(s.utf16) }

    func type(_ keys: String) {
        for k in keys where !session.handle(.char(k), self, options: options, forceMarked: false) {
            units += Array(String(k).utf16)
        }
    }
}

/// Ô web của Chromium (render_widget_host_view_cocoa.mm), theo đúng cách bộ đệm phía trình duyệt cập nhật:
/// - văn bản thật nằm ở trang; trang báo lại (con trỏ + chữ) cho bộ đệm sau `lag` phím;
/// - lần sửa của bộ gõ có vùng thay (ImeCommitText) chỉ tới trang, không vào bộ đệm;
/// - chèn không vùng thay (phím đi thẳng, insertText) làm bộ đệm đoán: con trỏ = vị trí trang báo lần cuối + độ dài, chữ chèn
///   vào chỗ đó (không cộng dồn);
/// - ⌫ của trang không vào bộ đệm; mọi thứ tới trang theo đúng thứ tự.
final class ChromiumField: TextClient {
    var units: [UInt16] = []
    var caret = 0
    var cUnits: [UInt16] = []
    var cCaret = 0
    var base = 0
    var lag = 0
    /// Một lần trang báo về: chữ, con trỏ, độ dài vùng bôi đen sau con trỏ; còn `due` phím nữa thì tới bộ đệm.
    struct Snap {
        var units: [UInt16]
        var caret: Int
        var due: Int
        var len = 0
    }
    var snapshots: [Snap] = []
    var now = 0.0
    var timers: [(at: Double, work: () -> Void)] = []
    var stepMS = 80.0
    let session = Session()
    var options = EngineOptions()

    /// Chữ người dùng coi là đã gõ: không tính phần gợi ý đang bôi đen sau con trỏ.
    var text: String {
        var u = units
        if selLen > 0 { u.removeSubrange(caret..<min(caret + selLen, u.count)) }
        return String(decoding: u, as: UTF16.self)
    }
    /// Vùng bôi đen thật của trang ngay sau con trỏ (gợi ý tự điền), và vùng bộ đệm đang báo.
    var selLen = 0
    var cLen = 0
    /// Gợi ý tự điền kiểu thanh địa chỉ: gõ xong mà từ cuối là phần đầu của một gợi ý thì trang điền nốt và bôi đen phần điền thêm.
    var completions: [String] = []
    /// Ô web của Gecko (Firefox, Zen): bộ đệm không tự đoán; lần thay có vùng là "đặt vùng chọn" rồi "chèn chữ", bước đặt vùng
    /// chọn bị bỏ khi vùng thay trùng vùng chọn bộ đệm đang báo; trang có thể báo cả trạng thái giữa hai bước (`midReports`).
    var gecko = false {
        didSet { session.webGuessFree = gecko }
    }
    /// Trình soạn kiểu Slate (ô soạn tin Discord): lúc rỗng nó giữ một ký tự không bề rộng (U+FEFF) và báo con trỏ SAU ký tự
    /// đó; chữ đầu tiên gõ vào thay ký tự ấy.
    var slateHole = false {
        didSet { if slateHole, units.isEmpty { cUnits = [0xFEFF]; cCaret = 1; base = 1; reportedCaret = 1 } }
    }
    var midReports = false
    /// Trang báo về ngay (trong 10 ms) chứ không đợi tới sát phím kế tiếp.
    var promptReports = false

    /// Phím tới giữa một câu hỏi (`NestedKey`).
    let nest = NestedKey()
    private func ask<T>(_ none: T, _ answer: () -> T) -> T { nest.ask(none, inKey: inKey, answer) }
    func typeNesting(_ keys: String) {
        nest.type(keys, wait: { tick(stepMS) }) { k in if k == "⌫" { backspaceNow() } else { pressNow(k) } }
    }

    func selectedRange() -> (location: Int, length: Int)? { ask(nil) { (cCaret, cLen) } }
    func text(location: Int, length: Int) -> String? { ask(nil) { cached(location, length) } }
    private func cached(_ location: Int, _ length: Int) -> String? {
        let lo = max(0, location), hi = min(cUnits.count, location + length)
        guard lo < hi else { return length == 0 ? "" : nil }
        return String(decoding: cUnits[lo..<hi], as: UTF16.self)
    }
    /// Ứng dụng có xterm.js (Orca, VS Code, Claude desktop…) nhưng ô này là ô web thường: bộ gõ hỏi `isWebTerminal` ở đầu từ.
    var xtermApp = false
    var terminalAsks = 0
    /// Ký tự xoá (DEL của kiểu gõ terminal) mà bộ gõ gửi vào ô này: phải luôn là 0.
    var deletesSent = 0
    var termStyle: TerminalStyle? { xtermApp ? .inlineKeyed : swallowStyle }
    var webReportsAll: Bool { gecko }
    var webHoldsText: Bool {
        if forwards { return watch.plainSeen }
        if swallowWatch { return swallow.keepsText || !(swallow.plausible || swallow.keepsSome || swallow.hasOwnMarks || swallow.proven || swallow.drawsItself) }
        return true
    }
    /// Trình duyệt mà ô web được theo dõi xem có nuốt phím không (Helium — `SwallowedKeysWatch`): ô này là ô thường của nó.
    /// Phần nối với phiên gõ làm đúng như InputController.
    var swallowWatch = false
    var swallow = SwallowedKeysWatch()
    /// Trang viết lại `value` bằng chữ hoa ở mỗi sự kiện nhập (biểu mẫu "HỌ VÀ TÊN").
    var uppercases = false
    /// Ô căn phải: con trỏ trên màn hình đứng yên khi gõ (chữ dài ra về bên trái).
    var rightAligned = false
    /// Ô cho biết chỗ con trỏ trên màn hình: theo chính trang, kể cả lúc nó tự xoá ô mà không báo gì.
    var showsPlace = false
    /// Đầu ô nằm ở đâu trên màn hình; `placeStays`: đã có chữ thì con trỏ báo ra đứng yên một chỗ, gõ gì hay ô bị xoá cũng vậy — kế bên chỗ của nó lúc ô mới
    /// mở (ô chữ trong VS Code: 332 lúc đầu, 340 mãi về sau — IME Lab 51335285031).
    var placeAt = (x: 100.0, y: 500.0), placeStays = false, placeStuck = false
    var webCaretPlace: (x: Double, y: Double)? { ask(nil) { caretPlace } }
    private var caretPlace: (x: Double, y: Double)? {
        guard showsPlace else { return nil }
        if placeStays, caret > 0 { placeStuck = true }
        return (placeAt.x + (placeStays ? (placeStuck ? 8 : 0) : 7 * Double(caret)), placeAt.y)
    }
    /// ⏎ ở ô chat: trang gửi tin rồi tự xoá trắng ô, Chromium không báo gì.
    func send() {
        tick(stepMS)
        _ = key { session.handle(.char("\r"), self, options: options, forceMarked: false, web: true, webTerminalStyle: termStyle) }
        units = []
        caret = 0
    }
    /// Người dùng sang một ô khác của cùng trang, đang có `text` và con trỏ ở cuối: bộ gõ được gắn lại, trang báo ngay.
    func moveToField(_ text: String, at place: (x: Double, y: Double), stays: Bool = false) {
        session.reset()
        swallow = SwallowedKeysWatch()
        placeAt = place
        placeStays = stays
        placeStuck = false
        pageSet(text)
        tick(1300)
    }
    /// Chỗ con trỏ trên màn hình theo trình duyệt: lấy từ lần trang báo gần nhất, không có phần đoán.
    private var reportedCaret = 0
    private var screenAtLastKey: Int?
    private var swallowLastKeyAt: Double?
    /// Như `ClientAdapter.swallowUnmoved`.
    private var unmoved = false
    private var swallowStyle: TerminalStyle?
    /// Trong phím đang xử lý bộ gõ đã thay chữ có vùng thay (Chromium không chèn chữ đoán cho lần thay đó).
    private var replacedInKey = false
    private var swallowRecheck = 0
    /// Phím đang xử lý là ⏎ / ⌫ không kèm phím bổ trợ.
    var keepsFocusNow = false
    /// Chữ Chromium tự đoán được chèn ở ĐẦU bộ đệm, con trỏ ngay sau nó (render_widget_host_view_cocoa.mm khi chưa lần soạn
    /// nào bị huỷ; IME Lab 48740019521) — không phải ở chỗ con trỏ trang báo lần cuối.
    var guessAtZero = false
    /// Ứng dụng có lớp nhận chữ riêng cho terminal (Orca): bộ gõ nhận ra terminal qua bộ đệm (`ForwardingTerminalWatch`) — ô
    /// này là ô thường của ứng dụng đó. `trailingBreak`: trình soạn kiểu ProseMirror / TipTap (ô chat, ghi chú của Orca) —
    /// trang báo một dấu xuống dòng cuối đoạn SAU con trỏ ngay khi ô có chữ (IME Lab 46415473942); false: textarea / input,
    /// sau con trỏ không có gì. Bộ gõ chỉ thấy nó khi bộ đệm đang là thứ trang báo (không phải chữ Chromium tự đoán).
    var forwards = false
    var trailingBreak = true
    var watch = ForwardingTerminalWatch()
    /// Bộ đệm đang là đúng thứ trang báo lần cuối (chưa có chữ đoán nào chồng lên).
    var cacheReported = true
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        if nest.gone { return false }
        terminalAsks += 1
        if swallowWatch {
            if atWordStart { return swallow.plausible ? nil : false }
            return swallow.swallowed ? true : unmoved ? nil : false
        }
        guard forwards else { return false }            // ứng dụng xterm.js nguyên bản: ô có con trỏ trên màn hình — ô thường
        let head = String(decoding: cUnits.prefix(cCaret), as: UTF16.self)
        let holds = trailingBreak && cacheReported && !cUnits.isEmpty
        return watch.answer(caret: cCaret, text: head, typedBefore: typedBefore, atWordStart: atWordStart) { holds }
    }
    /// Ô dùng EditContext (VS Code từ 1.101): trang chỉ báo lại cho bộ đệm khi CON TRỎ đổi chỗ (edit_context.cc: `SetSelection`
    /// thoát sớm nếu vùng chọn không đổi, không gọi `DidChangeSelection`). Lần thay của bộ gõ bằng chữ cùng độ dài (hầu hết
    /// phím dấu: "ê" → "ế") để con trỏ nguyên chỗ: bộ đệm còn giữ chữ CŨ tới lần đổi con trỏ kế tiếp.
    var editContext = false

    /// Số lần bộ gõ sửa chữ trong phím đang xử lý.
    var editsInKey = 0
    /// Số phím không ra chữ (⌥⌫, ⌘⌫…) bị Gecko nuốt vì bộ gõ sửa chữ ngay trong keyDown của chúng.
    var swallowed = 0

    func replaceText(location: Int, length: Int, with t: String) {
        if nest.gone { return }
        deletesSent += t.unicodeScalars.filter { $0 == "\u{7f}" }.count
        givenInKey += t
        replacedInKey = true
        guard location <= units.count else { return }
        if inKey { editsInKey += 1 }
        if gecko, length > 0, cCaret == location, cLen == length {
            // Gecko: vùng thay trùng vùng chọn nó đang nhớ — không đặt lại vùng chọn, chèn vào vùng chọn hiện có của trang.
            send(t)
            return
        }
        let lo = location, hi = min(location + length, units.count)
        let before = caret
        selLen = 0                                   // vùng chọn chuyển sang vùng thay: gợi ý cũ (nếu còn) thành chữ thường
        if gecko, midReports, hi > lo {
            snapshots.append(Snap(units: units, caret: lo, due: lag, len: hi - lo))     // đã chọn vùng, chưa chèn chữ
        }
        units.replaceSubrange(lo..<hi, with: Array(t.utf16))
        if caret >= hi { caret += t.utf16.count - (hi - lo) } else if caret > lo { caret = lo + t.utf16.count }
        if editContext, caret == before {
            shown.append(text)
            return
        }
        snapshot()
    }
    /// Mọi trạng thái chữ trang từng có (người dùng nhìn thấy): chữ thô ("d9") ra trang rồi mới được sửa lại là thấy ở đây.
    var shown: [String] = []
    /// Ô trả lời được câu hỏi đồng bộ (`TextClient.settle`, Chromium thật: `characterIndexForPoint` đi một vòng sang trang):
    /// trang phải xử lý xong mọi thứ đã nhận rồi mới trả lời; các báo cáo nó đã gửi tới bộ đệm khi ứng dụng quay lại vòng lặp.
    var canSettle = false
    var settleCalls = 0
    private var forced: [Snap] = []
    func settle() -> Bool {
        guard canSettle, !gecko else {
            watch.settleFailed(at: now)
            return false
        }
        XCTAssertFalse(inKey, "không hỏi đồng bộ trong lúc xử lý phím (chữ của phím chưa tới trang)")
        if nest.gone { return false }
        settleCalls += 1
        _ = ask(0) { 0 }
        forced += snapshots
        snapshots = []
        watch.settled(at: now)
        swallow.settled(at: now)
        if swallowWatch, session.webRepairPending {
            // Như InputController (`swallowBarrierAnswered`): một nhịp sau rào, xem lại bộ đệm.
            let serial = swallowRecheck
            schedule(after: 0.004) { [weak self] in
                guard let self, self.swallowRecheck == serial, self.session.webRepairPending else { return }
                let near = self.cLen == 0
                let proof = self.swallow.recheck(caret: near ? self.cCaret : nil, now: self.now) { location, length in
                    guard location >= 0, length > 0, location + length <= self.cUnits.count else { return nil }
                    return String(decoding: self.cUnits[location..<(location + length)], as: UTF16.self)
                }
                if self.swallow.pageReported { self.session.cancelWebRepair() }
                if proof, let chunk = self.session.repairWebWord(self) { self.swallow.insertedBetweenKeys(chunk) }
            }
        }
        return true
    }
    /// Đang trong keyDown của một phím (bộ gõ đang xử lý nó).
    var inKey = false
    /// Chữ bộ gõ chèn không kèm vùng thay trong lúc xử lý phím: Chromium gom lại (`textToBeInserted`), hết keyDown mới gửi cho
    /// trang — trong khi lần thay có vùng (ImeCommitText) đi NGAY. Bộ gõ chèn chữ rồi thay có vùng trong cùng một phím thì lần
    /// thay tới trang trước chữ vừa chèn (IME Lab 44236364944: "d9" → thay 2 ký tự bằng "đ" → trang ra "đ9").
    var queued: [String] = []

    func insertText(_ t: String) {
        if nest.gone { return }
        deletesSent += t.unicodeScalars.filter { $0 == "\u{7f}" }.count
        givenInKey += t
        if !gecko {
            // Bộ đệm đoán ngay lúc bộ gõ gọi (lab: con trỏ bộ đệm nhích ngay trong cùng phím).
            let at = guessAtZero ? 0 : base
            cUnits.insert(contentsOf: Array(t.utf16), at: min(at, cUnits.count))
            cCaret = at + t.utf16.count
            cLen = 0
            cacheReported = false
        }
        if inKey, !gecko {
            queued.append(t)
            return
        }
        send(t)
    }
    private func send(_ t: String) {
        if selLen > 0 {                              // gõ đè lên vùng đang bôi đen
            units.removeSubrange(caret..<min(caret + selLen, units.count))
            selLen = 0
        }
        units.insert(contentsOf: Array(t.utf16), at: caret)
        caret += t.utf16.count
        if caret == units.count, !completions.isEmpty {
            let typed = String(decoding: units, as: UTF16.self)
            let word = String(typed.reversed().prefix(while: { $0 != " " }).reversed())
            if !word.isEmpty, let hit = completions.first(where: { $0.hasPrefix(word) && $0 != word }) {
                let rest = Array(hit.dropFirst(word.count).utf16)
                units += rest
                selLen = rest.count
            }
        }
        snapshot()
    }
    /// Bộ gõ xử lý một phím: chữ nó chèn không kèm vùng thay tới trang khi phím xong.
    /// Ký tự của phím đang gõ (đặt trước `key`), và chuỗi bộ gõ đưa trong phím đó — cho `watch`, như InputController làm.
    var typedNow: String?
    var givenInKey = ""
    func key(_ handle: () -> Bool) -> Bool {
        if forwards { watch.keyBegan(caret: cCaret, text: String(decoding: cUnits.prefix(cCaret), as: UTF16.self), now: now) }
        swallowStyle = nil
        session.webTerminalStrict = swallowWatch
        if swallowWatch {
            let barrierAge = swallow.barrierAge(at: now)
            swallow.keyBegan(caret: cLen == 0 ? cCaret : nil, now: now) { location, length in
                // Như InputMethodKit: vùng hỏi vượt quá chữ bộ đệm đang có thì không trả lời.
                guard location >= 0, length > 0, location + length <= cUnits.count else { return nil }
                return String(decoding: cUnits[location..<(location + length)], as: UTF16.self)
            }
            let screen: Int? = cLen == 0 && cCaret <= SwallowedKeysWatch.window ? (rightAligned ? 0 : reportedCaret) : nil
            let settledLongAgo = (barrierAge ?? -1) >= 0.03
            unmoved = swallow.plausible && !swallow.swallowed && settledLongAgo && screen != nil && screen == screenAtLastKey
            let fresh = settledLongAgo || swallowLastKeyAt.map { now - $0 >= 0.3 } ?? true
            screenAtLastKey = fresh ? screen : nil
            swallowLastKeyAt = now
            swallowRecheck += 1
            givenInKey = ""
            if swallow.swallowed, session.webRepairPending { _ = session.repairWebWord(self) }
            if swallow.pageReported { session.cancelWebRepair() }
            if swallow.plausible, !session.webTerminal { session.recheckWebTerminal() }
            if swallow.plausible || session.webTerminal || session.webTerminalIsUndecided { swallowStyle = .inlineKeyed }
        }
        if !swallowWatch { givenInKey = "" }
        replacedInKey = false
        inKey = true
        editsInKey = 0
        let handled = handle()
        inKey = false
        let q = queued
        queued = []
        q.forEach(send)
        if forwards {
            if !givenInKey.isEmpty {
                watch.keyEnded(chunk: givenInKey, raw: givenInKey == typedNow)
            } else {
                watch.keyEnded(chunk: handled ? nil : typedNow, raw: true)
            }
            // Như InputController: phím vừa đưa chữ vào ô mà phiên gõ không tự đặt rào thì đặt rào cho bộ theo dõi.
            if !givenInKey.isEmpty || (!handled && typedNow != nil), !session.webTerminalIsUndecided,
               watch.wantsBarrier(caret: cCaret, text: String(decoding: cUnits.prefix(cCaret), as: UTF16.self)) {
                schedule(after: 0.006) { [weak self] in _ = self?.settle() }
            }
        }
        if swallowWatch {
            let inserted = replacedInKey ? nil : !givenInKey.isEmpty ? givenInKey + (handled ? "" : typedNow ?? "") : handled ? nil : typedNow
            swallow.keyEnded(inserted: inserted, keepsFocus: keepsFocusNow, transparent: replacedInKey)
            // (Trang chậm — báo về sau ít nhất một phím — thì rào của nó trả lời lâu: InputController không đặt rào xem lại.)
            if inserted != nil, session.webRepairPending, lag == 0 {
                // Như InputController: rào sau ký tự vừa gõ, rồi xem lại bộ đệm.
                let serial = swallowRecheck
                schedule(after: 0.006) { [weak self] in
                    guard let self, self.swallowRecheck == serial, self.session.webRepairPending else { return }
                    _ = self.settle()
                }
            }
        }
        keepsFocusNow = false
        typedNow = nil
        return handled
    }
    func setMarkedText(_ t: String) { XCTFail("ô web không dùng marked text") }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { XCTFail("ô web không dùng marked text") }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { timers.append((now + delay, work)) }
    func currentTime() -> Double { now }

    func snapshot() {
        if uppercases { units = Array(String(decoding: units, as: UTF16.self).uppercased().utf16) }
        snapshots.append(Snap(units: units, caret: caret, due: lag, len: selLen))
        shown.append(text)
        if promptReports, lag == 0 {
            forced += snapshots
            snapshots = []
        }
    }
    func report(_ s: Snap) {
        cUnits = s.units; cCaret = s.caret; cLen = s.len; base = s.caret; cacheReported = true
        if slateHole, s.units.isEmpty { cUnits = [0xFEFF]; cCaret = 1; base = 1 }
        reportedCaret = cCaret
    }

    /// Thời gian trôi tới phím kế tiếp: trang báo những gì tới hạn, timer tới hạn chạy.
    func tick(_ ms: Double) {
        var steps = Int(ms / 10)
        while steps > 0 {
            steps -= 1
            now += 0.01
            if !forced.isEmpty {
                let f = forced
                forced = []
                f.forEach(report)
            }
            let due = timers.filter { $0.at <= now + 1e-9 }
            timers.removeAll { $0.at <= now + 1e-9 }
            for t in due { nest.timer(t.work) }
        }
        let ready = snapshots.filter { $0.due <= 0 }
        snapshots = snapshots.filter { $0.due > 0 }.map { Snap(units: $0.units, caret: $0.caret, due: $0.due - 1, len: $0.len) }
        ready.forEach(report)
    }

    /// Trang tự đổi chữ ngay khi xử lý phím (Notion "->" → "→", "- " ở đầu dòng → dấu đầu dòng): chữ trước con trỏ kết thúc
    /// bằng `from` thì thay bằng `to`, báo như mọi lần xử lý phím.
    var autoReplace: [(from: String, to: String)] = []

    func press(_ k: Character) {
        tick(stepMS)
        pressNow(k)
    }
    private func pressNow(_ k: Character) {
        typedNow = String(k)
        if !key({ session.handle(.char(k), self, options: options, forceMarked: false, web: true, webTerminalStyle: termStyle) }) {
            insertText(String(k))
            for r in autoReplace where String(decoding: units[..<caret], as: UTF16.self).hasSuffix(r.from) {
                let n = r.from.utf16.count
                units.replaceSubrange((caret - n)..<caret, with: Array(r.to.utf16))
                caret += r.to.utf16.count - n
                snapshot()
                break
            }
        }
    }
    /// ⌫ của Blink xoá cả cụm (emoji ghép bằng ZWJ…); không bật thì xoá một đơn vị UTF-16.
    var graphemeBackspace = false
    /// `gap`: sổ phím báo có click / phím tắt bộ gõ không thấy trước phím này.
    func backspace(gap: KeyGap = .none) {
        tick(stepMS)
        backspaceNow(gap: gap)
    }
    private func backspaceNow(gap: KeyGap = .none) {
        keepsFocusNow = true
        guard !key({ session.handle(.backspace, self, options: options, forceMarked: false, gap: gap, web: true, webTerminalStyle: termStyle) }) else { return }
        if selLen > 0 {
            units.removeSubrange(caret..<min(caret + selLen, units.count))      // ⌫ xoá phần gợi ý đang bôi đen
            selLen = 0
            snapshot()
        } else if caret > 0 {
            let n = graphemeBackspace ? (String(decoding: units[..<caret], as: UTF16.self).last.map { String($0).utf16.count } ?? 1) : 1
            units.removeSubrange((caret - n)..<caret)
            caret -= n
            snapshot()
        }
    }
    /// Trang tự đổi chữ (dán bằng chuột…) và báo ngay.
    func pageSet(_ t: String) {
        units = Array(t.utf16)
        caret = units.count
        snapshot()
        snapshots[snapshots.count - 1].due = 0
    }
    func type(_ keys: String) {
        for k in keys {
            switch k {
            case "⌫": backspace()
            case "←": arrowLeft()
            case "→": move("\u{F703}", to: min(units.count, caret + 1))
            case "↖": move("\u{F729}", to: 0)
            case "↘": move("\u{F72B}", to: units.count)
            default: press(k)
            }
        }
    }
    /// Phím dời con trỏ khác: bộ gõ cho đi, trang dời con trỏ tới `to`.
    private func move(_ key: Character, to: Int) {
        tick(stepMS)
        guard !self.key({ session.handle(.char(key), self, options: options, forceMarked: false, web: true, webTerminalStyle: termStyle) }), to != caret else { return }
        caret = to
        snapshot()
    }
    /// ← (InputController đưa phím mũi tên như ký tự U+F702; bộ gõ cho đi, trang dời con trỏ).
    func arrowLeft() {
        tick(stepMS)
        if !key({ session.handle(.char("\u{F702}"), self, options: options, forceMarked: false, web: true, webTerminalStyle: termStyle) }), caret > 0 {
            caret -= 1
            snapshot()
        }
    }
    func finish() { for _ in 0..<5 { tick(100) } }
    func idle() { for _ in 0..<10 { tick(200) } }
    /// Phím không ra chữ mà bộ gõ thấy (⌥⌫, ⌘⌫, ⌥←…): bộ gõ cho đi, trang xử lý bằng `effect` rồi báo như mọi phím.
    /// `command`: phím tắt có ⌘ (⌘⌫…).
    func other(gap: KeyGap = .none, command: Bool = false, _ effect: () -> Void) {
        tick(stepMS)
        XCTAssertFalse(key({ session.handle(.other, self, options: options, forceMarked: false, gap: gap, web: true, webTerminalStyle: termStyle) }))
        if gecko, command, editsInKey > 0 {
            swallowed += 1                           // Gecko: bộ gõ vừa sửa chữ trong keyDown này — phím tắt có ⌘ bị nuốt
        } else {
            if selLen > 0 { units.removeSubrange(caret..<min(caret + selLen, units.count)); selLen = 0 }
            effect()
        }
        snapshot()
    }
    /// ⌥⌫: xoá từ ngay trước con trỏ (cùng các dấu cách sau nó).
    func deleteWord(gap: KeyGap = .none) {
        other(gap: gap) {
            var i = caret
            while i > 0, units[i - 1] == 0x20 { i -= 1 }
            while i > 0, units[i - 1] != 0x20, units[i - 1] != 0x0a { i -= 1 }
            units.removeSubrange(i..<caret)
            caret = i
        }
    }
    /// ⌘⌫: xoá từ đầu dòng tới con trỏ.
    func deleteLine(gap: KeyGap = .none) {
        other(gap: gap, command: true) {
            var i = caret
            while i > 0, units[i - 1] != 0x0a { i -= 1 }
            units.removeSubrange(i..<caret)
            caret = i
        }
    }
    /// Gõ `keys` với phím đầu mang `gap` (sổ phím báo có click / phím tắt bộ gõ không thấy trước nó).
    func type(_ keys: String, firstGap: KeyGap) {
        var gap = firstGap
        for k in keys {
            tick(stepMS)
            let g = gap
            if !key({ session.handle(.char(k), self, options: options, forceMarked: false, gap: g, web: true, webTerminalStyle: termStyle) }) { insertText(String(k)) }
            gap = .none
        }
    }
    /// Trang tự đổi chữ bằng JavaScript (xoá ô sau khi gửi, đổi nháp…): không qua phím nên trang không báo bộ đệm.
    func jsSet(_ t: String) {
        units = Array(t.utf16)
        caret = units.count
    }
    /// Người dùng click vào chỗ khác (Chromium không đưa click cho bộ gõ); click là sự kiện nhập liệu nên trang báo ngay.
    func click(at location: Int) {
        caret = location
        snapshot()
        snapshots[snapshots.count - 1].due = 0
    }
}

/// Ô GTK 3 (gdk/quartz, imquartz.c): marked text thật, `hasMarkedText` đúng; mỗi phím chỉ giữ LẦN CHÈN CUỐI (TIC_INSERT_TEXT bị
/// ghi đè) — phím bộ gõ cho đi mà ra chữ thì AppKit chèn chữ đó, đè lên lần chốt từ của bộ gõ trong cùng phím.
/// `winit`: thay vào đó như winit 0.30 — chèn khi không có marked text thì bị bỏ; sau lần chốt, phím bộ gõ cho đi bị nuốt trừ khi
/// bộ gõ đã gỡ marked text (setMarkedText "").
private final class ToolkitField: TextClient {
    var units: [UInt16] = []
    var marked = ""
    var winit: Bool
    var pending: [String] = []          // GTK: các lần chèn trong phím đang xử lý
    var committedThisKey = false        // winit: trạng thái Committed
    let session = Session()
    var options = EngineOptions()
    init(winit: Bool = false) { self.winit = winit }

    var text: String { String(decoding: units, as: UTF16.self) }

    func selectedRange() -> (location: Int, length: Int)? { winit ? nil : (0, 0) }
    func text(location: Int, length: Int) -> String? { nil }
    func replaceText(location: Int, length: Int, with t: String) { XCTFail("không thay trực tiếp ở \(winit ? "winit" : "GTK")") }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { XCTFail("không thay trực tiếp") }
    func setMarkedText(_ t: String) {
        marked = t
        if winit, t.isEmpty { committedThisKey = false }
    }
    func insertText(_ t: String) {
        if winit {
            guard !marked.isEmpty || committedThisKey else { return }      // không có marked text: bỏ
            units += Array(t.utf16)
            committedThisKey = true
            marked = ""
            return
        }
        marked = ""
        pending.append(t)
    }
    func hasMarkedText() -> Bool { !marked.isEmpty }

    /// Một phím: `chars` là chữ phím ra (nil: phím không ra chữ như ⏎ thì ô tự xử lý thành `effect`).
    func press(_ key: Key, chars: String?, effect: String? = nil) {
        committedThisKey = false
        pending = []
        let handled = session.handle(key, self, options: options, forceMarked: true, combinedCommit: true,
                                     clearAfterCommit: winit, trustMarked: true, keyText: chars)
        if winit {
            if !handled, !committedThisKey { units += Array((chars ?? effect ?? "").utf16) }   // còn Committed: phím bị nuốt
            return
        }
        if !handled, let chars { pending.append(chars) }                    // AppKit chèn chữ của phím
        if let last = pending.last { units += Array(last.utf16) }           // chỉ giữ lần chèn cuối
        if !handled, chars == nil, let effect { units += Array(effect.utf16) }   // ⏎: GTK tự xử lý sau lần chốt
    }

    func type(_ keys: String) {
        for k in keys {
            if k == "\n" { press(.char("\r"), chars: nil, effect: "\n") } else { press(.char(k), chars: String(k)) }
        }
    }
}

/// Ô `TextEdit` của egui 0.29.1 trên winit 0.30.13 (RustCord 0.4.45), theo mã nguồn hai bộ và số đo ở IME Lab (47781253010,
/// 47781268540):
/// - winit (platform_impl/macos/view.rs): `insertText` chỉ thành lần chốt khi view đang có marked text (không thì bị bỏ). Phím
///   tới lúc view đang soạn / vừa chốt là của bộ gõ: chỉ tới ứng dụng khi AppKit gọi `doCommandBySelector:` (phím không ra
///   chữ và không có ⌘) lúc view không còn ở trạng thái "vừa chốt". Phím bộ gõ không đụng tới thì tới ứng dụng như thường.
/// - InputMethodKit trả lời `markedRange` của view này là {NSNotFound, độ dài}: `hasMarkedText` của bộ gõ luôn là false.
/// - egui (widgets/text_edit/builder.rs, egui-winit): phần đang soạn nằm trong văn bản như một VÙNG CHỌN; chữ của phím thường,
///   lần đặt marked text kế tiếp và lần chốt đều thay vùng chọn đó. Marked text rỗng không xoá phần đang soạn (egui-winit đổi
///   `Preedit("", None)` thành "tắt IME"); lần chốt chỉ được nhận khi đầu vùng chọn còn ở chỗ bắt đầu soạn. Khung hình bắt
///   đầu lúc IME đang bật thì các phím ⌫ ← → của khung hình đó bị bỏ, và sự kiện của bộ gõ được xử lý trước sự kiện khác.
/// `trust`: bộ gõ tin câu trả lời `hasMarkedText` của ô này (cách của 1.12 – 1.14.4).
private final class EguiField: TextClient {
    enum Special { case backspace, left, right, enter, selectAll }
    private enum Ime { case disabled, ground, preedit, committed }
    private enum Event {
        case preedit(String), imeOff, commit(String), text(String), key(Special)
        var isIme: Bool {
            switch self {
            case .preedit, .imeOff, .commit: return true
            default: return false
            }
        }
    }

    var units: [UInt16] = []
    private var selStart = 0, selEnd = 0        // egui: secondary = selStart, primary (con trỏ) = selEnd
    private var imeOn = false                   // TextEditState.ime_enabled
    private var imeAnchor = 0                   // TextEditState.ime_cursor_range.secondary
    private var marked = ""                     // winit: marked_text
    private var ime = Ime.disabled              // winit: ime_state
    private var queue: [Event] = []             // sự kiện chờ khung hình kế tiếp của egui
    private var batching = false
    let trust: Bool
    /// Chữ của phím không thuộc từ nào đi thẳng (cách cũ) thay vì qua một lần chốt của bộ gõ.
    let rawPlain: Bool
    let session = Session()
    var options = EngineOptions()

    init(trust: Bool = false, rawPlain: Bool = false) {
        self.trust = trust
        self.rawPlain = rawPlain
        options.method = .vni
    }

    var text: String { String(decoding: units, as: UTF16.self) }
    var selection: String { String(decoding: units[selStart..<selEnd], as: UTF16.self) }

    func selectedRange() -> (location: Int, length: Int)? { nil }          // winit: {NSNotFound, 0}
    func text(location: Int, length: Int) -> String? { nil }
    func replaceText(location: Int, length: Int, with t: String) { XCTFail("winit bỏ vùng thay") }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { XCTFail("winit bỏ vùng thay") }
    func hasMarkedText() -> Bool { false }                                  // {NSNotFound, độ dài}: bộ gõ đọc là "không có"

    func setMarkedText(_ t: String) {
        marked = t
        ime = t.isEmpty ? .ground : .preedit
        queue.append(t.isEmpty ? .imeOff : .preedit(t))
    }

    func insertText(_ t: String) {
        guard !t.isEmpty else { return }                                    // `ClientAdapter.insertText`: chuỗi rỗng không gửi
        let control = t.unicodeScalars.first.map { $0.value < 0x20 || $0.value == 0x7f } ?? false
        guard !marked.isEmpty, ime != .disabled, !control else { return }   // "Commit only if we have marked text"
        queue.append(.imeOff)
        queue.append(.commit(t))
        ime = .committed
    }

    private func replaceSelection(with t: String, select: Bool) {
        let new = Array(t.utf16)
        units.replaceSubrange(selStart..<selEnd, with: new)
        selEnd = selStart + new.count
        if !select { selStart = selEnd }
    }

    /// Một khung hình của egui: xử lý mọi sự kiện đang chờ.
    private func frame() {
        var events = queue
        queue = []
        if imeOn {
            events.removeAll { if case let .key(k) = $0 { return k == .backspace || k == .left || k == .right }; return false }
            events = events.filter(\.isIme) + events.filter { !$0.isIme }
        }
        for event in events {
            switch event {
            case let .preedit(t):
                imeOn = true
                imeAnchor = selStart
                replaceSelection(with: t, select: true)
            case .imeOff:
                imeOn = false
            case let .commit(t):
                imeOn = false
                if !t.isEmpty, selStart == imeAnchor { replaceSelection(with: t, select: false) } else { selStart = selEnd }
            case let .text(t):
                replaceSelection(with: t, select: false)
            case let .key(k):
                switch k {
                case .backspace:
                    if selStart != selEnd { replaceSelection(with: "", select: false) }
                    else if selEnd > 0 { units.remove(at: selEnd - 1); selEnd -= 1; selStart = selEnd }
                case .left:
                    if selStart != selEnd { selEnd = selStart } else if selEnd > 0 { selEnd -= 1; selStart = selEnd }
                case .right:
                    if selStart != selEnd { selStart = selEnd } else if selEnd < units.count { selEnd += 1; selStart = selEnd }
                case .enter:
                    replaceSelection(with: "\n", select: false)
                case .selectAll:
                    selStart = 0; selEnd = units.count
                }
            }
        }
    }

    /// Các phím trong `body` tới cùng một khung hình (gõ dồn, hay ứng dụng vẽ chậm).
    func sameFrame(_ body: () -> Void) {
        batching = true
        body()
        batching = false
        frame()
    }

    /// Một phím (winit `keyDown:`): `chars` là chữ phím ra; `special`: phím không ra chữ; `command`: phím tắt có ⌘ (AppKit
    /// không gọi `doCommandBySelector:`).
    func press(_ key: Key, chars: String?, special: Special? = nil, command: Bool = false) {
        let old = ime
        var forward = false
        let handled = session.handle(key, self, options: options, forceMarked: true, combinedCommit: true,
                                     clearAfterCommit: true, trustMarked: trust, plainViaCommit: !rawPlain, keyText: chars)
        if !handled {
            if special == nil, let chars {
                insertText(chars)                                   // AppKit: insertText: với chữ của phím
            } else if !command, ime != .committed {                 // doCommandBySelector:
                forward = true
                if !marked.isEmpty, ime == .preedit { ime = .ground }
            }
        }
        if ime == .committed { marked = "" }
        let hadIme: Bool
        switch ime {
        case .committed: ime = .ground; hadIme = true
        case .preedit: hadIme = true
        default: hadIme = old != ime
        }
        if !hadIme || forward {
            if let special { queue.append(.key(special)) } else if let chars { queue.append(.text(chars)) }
        }
        if !batching { frame() }
    }

    /// Bộ gõ chốt từ ngoài lúc xử lý phím (ngừng gõ một lúc, ⌘ / ⌃ / ⌥ vừa được nhấn — `InputController`).
    func commitOutsideKey() {
        session.commit(self)
        if !batching { frame() }
    }

    /// Người dùng click vào vị trí `location` của ô: egui dời con trỏ tới đó (bỏ vùng chọn), chữ giữ nguyên. Click ở ứng dụng
    /// winit không tới bộ gõ, và view vẫn còn nguyên marked text của nó.
    func click(at location: Int) {
        selStart = location
        selEnd = location
    }

    /// Như `type`, nhưng trước phím đầu `InputController` thấy có click / phím bộ gõ không thấy (`KeyGap.drops`) và chốt từ
    /// đang soạn trong chính lần xử lý phím đó.
    func typeAfterUnseenClick(_ keys: String) {
        guard let first = keys.first else { return }
        batching = true
        session.commit(self)
        press(.char(first), chars: String(first))
        batching = false
        frame()
        type(String(keys.dropFirst()))
    }

    /// Gõ: "⌫" xoá lùi, "←" "→" mũi tên, "\n" Enter, "⌘" là ⌘A; còn lại là phím chữ.
    func type(_ keys: String) {
        for k in keys {
            switch k {
            case "⌫": press(.backspace, chars: nil, special: .backspace)
            case "←": press(.other, chars: nil, special: .left)
            case "→": press(.other, chars: nil, special: .right)
            case "\n": press(.char("\r"), chars: nil, special: .enter)
            case "⌘": press(.other, chars: nil, special: .selectAll, command: true)
            default: press(.char(k), chars: String(k))
            }
        }
    }
}

/// Ô tự vẽ (GPUI, terminal nhúng…) của ứng dụng chưa kiểm chứng:
/// - `blind`: như view terminal của Herdr / Zed — con trỏ luôn báo {độ dài marked text}, `insertText` bỏ qua vùng thay (ghi
///   thêm vào cuối), không đọc được chữ;
/// - không `blind`: ô soạn thảo thật (bắt đầu trống) — báo con trỏ thật, thay đúng vùng.
private final class CustomView: TextClient {
    var units: [UInt16] = []
    var caret = 0
    var marked: Range<Int>?
    let blind: Bool
    /// Như SDL2/SDL3 (SDL_cocoakeyboard.m): con trỏ báo lại vùng chọn của lần setMarkedText gần nhất (không đổi khi chèn),
    /// insertText bỏ qua vùng thay.
    var sdl = false
    var sdlSelection = 0
    let session = Session()
    var options = EngineOptions()
    init(blind: Bool) { self.blind = blind }

    var text: String { String(decoding: units, as: UTF16.self) }

    func selectedRange() -> (location: Int, length: Int)? {
        if sdl { return (sdlSelection, 0) }
        return blind ? (marked?.count ?? 0, 0) : (caret, 0)
    }
    func text(location: Int, length: Int) -> String? {
        guard !blind, !sdl, location >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with t: String) {
        if blind || sdl { insertText(t); return }           // bỏ qua vùng thay
        units.replaceSubrange(location..<location + length, with: Array(t.utf16))
        caret = location + t.utf16.count
    }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { replaceText(location: location, length: length, with: t) }
    func setMarkedText(_ t: String) {
        if sdl, !t.isEmpty { sdlSelection = t.utf16.count }
        let r = marked ?? caret..<caret
        units.replaceSubrange(r, with: Array(t.utf16))
        marked = t.isEmpty ? nil : r.lowerBound..<(r.lowerBound + t.utf16.count)
        caret = r.lowerBound + t.utf16.count
    }
    func insertText(_ t: String) {
        let r = marked ?? caret..<caret
        units.replaceSubrange(r, with: Array(t.utf16))
        caret = r.lowerBound + t.utf16.count
        marked = nil
    }
    func hasMarkedText() -> Bool { marked != nil }

    func type(_ keys: String) {
        for k in keys where !session.handle(.char(k), self, options: options, forceMarked: false) {
            insertText(String(k))
        }
    }

    /// Phím không ra chữ: nếu bộ gõ cho đi thì ô làm `effect`.
    func press(_ key: Key, effect: () -> Void) {
        if !session.handle(key, self, options: options, forceMarked: false) { effect() }
    }
}

/// Ô nhập liệu dùng marked text như NSTextView: marked text nằm trong văn bản, `insertText` chốt nó; ứng dụng có thể tự chốt
/// phần gạch chân mà bộ gõ không thấy (JetBrains Runtime khi click, ứng dụng đổi chữ bằng chương trình…).
private final class ComposingField: TextClient {
    var units: [UInt16] = []
    var caret = 0
    var marked: Range<Int>?
    let session = Session()
    var options = EngineOptions()

    var text: String { String(decoding: units, as: UTF16.self) }

    func selectedRange() -> (location: Int, length: Int)? { (caret, 0) }
    func text(location: Int, length: Int) -> String? {
        guard location >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with text: String) { XCTFail("chế độ gạch chân không thay chữ trực tiếp") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("chế độ gạch chân") }
    func setMarkedText(_ t: String) {
        let r = marked ?? caret..<caret
        units.replaceSubrange(r, with: Array(t.utf16))
        marked = t.isEmpty ? nil : r.lowerBound..<(r.lowerBound + t.utf16.count)
        caret = r.lowerBound + t.utf16.count
    }
    func insertText(_ t: String) {
        let r = marked ?? caret..<caret
        units.replaceSubrange(r, with: Array(t.utf16))
        caret = r.lowerBound + t.utf16.count
        marked = nil
    }
    func hasMarkedText() -> Bool { marked != nil }

    func type(_ keys: String) {
        for k in keys where !session.handle(.char(k), self, options: options, forceMarked: true) {
            XCTAssertNil(marked, "phím \(k) đi thẳng khi còn marked text")
            insertText(String(k))
        }
    }

    /// Ứng dụng tự chốt phần gạch chân (con trỏ đặt ở `caretAt` nếu có).
    func appCommits(caretAt at: Int? = nil) {
        marked = nil
        if let at { caret = at }
    }
}

/// Terminal giả, dùng chế độ gạch chân: phím đi qua và chữ chốt (`insertText`) tới shell ngay, không sửa lại
/// được nữa; marked text (gạch chân) chỉ hiện trên màn hình, chưa tới shell.
private final class Terminal: TextClient {
    var shell = ""            // những gì shell đã nhận
    var marked = ""           // marked text đang hiện
    let session = Session()
    var options = EngineOptions()

    var screen: String { shell + marked }

    func selectedRange() -> (location: Int, length: Int)? { (0, 0) }
    func text(location: Int, length: Int) -> String? { nil }
    func replaceText(location: Int, length: Int, with text: String) {
        XCTFail("terminal không sửa được chữ đã gửi (thay bằng \"\(text)\")")
    }
    func setMarkedText(_ text: String) { marked = text }
    func insertText(_ text: String) { marked = ""; shell += text }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) {
        XCTFail("terminal không sửa được chữ đã gửi (thay bằng \"\(text)\")")
    }

    /// Terminal (chốt sớm phần không còn đổi được); false: ứng dụng thường dùng gạch chân (giữ cả từ).
    var earlyCommit = true

    func type(_ keys: String) {
        for k in keys where !session.handle(.char(k), self, options: options, forceMarked: true, earlyCommit: earlyCommit) {
            // Bộ gõ phải chốt marked text trước khi để terminal tự xử lý phím.
            XCTAssertEqual(marked, "", "phím \(k) đi thẳng khi còn marked text")
            shell.append(k)
        }
    }

    func backspace() {
        if session.handle(.backspace, self, options: options, forceMarked: true, earlyCommit: earlyCommit) { return }
        XCTAssertEqual(marked, "", "Backspace đi thẳng khi còn marked text")
        if !shell.isEmpty { shell.removeLast() }
    }
}

/// Shell giả sau một terminal (chế độ terminal): phím đi thẳng và chuỗi `insertText` được ghi xuống shell
/// ngay; DEL (0x7F) xoá một ký tự như phím Backspace. Không được dùng marked text.
final class Shell: TextClient {
    var line: [Character] = []       // dòng lệnh của shell (mỗi phần tử một code point)
    var writes: [String] = []        // từng lần terminal ghi xuống shell
    let session = Session()
    var options = EngineOptions()
    var style = TerminalStyle.inline

    var text: String { String(String.UnicodeScalarView(line.flatMap { $0.unicodeScalars })) }

    /// Ô tự vẽ chữ (Emacs bản NS): báo một con số khác 0 mà không cho đọc chữ nào.
    var drawsItself = false
    func selectedRange() -> (location: Int, length: Int)? { (drawsItself ? line.count : 0, 0) }
    func text(location: Int, length: Int) -> String? { nil }
    func replaceText(location: Int, length: Int, with text: String) { XCTFail("terminal: không thay được chữ") }
    /// Kiểu `.deferred` (Ghostty): chỉ được dùng marked text rỗng U+200B (không hiện) để giữ phím.
    func setMarkedText(_ text: String) {
        if text == "\u{200B}" { invisibleMarks += 1; markActive = true } else { XCTFail("terminal: không được gạch chân (\(text))") }
    }
    func insertText(_ text: String) {
        markActive = false           // insertText thay marked text (như Ghostty)
        write(text)
    }
    var markActive = false
    func hasMarkedText() -> Bool { markActive }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("terminal: marked text") }

    var invisibleMarks = 0
    /// false: việc hẹn giờ bị trễ (phím sau tới trước) — chạy bằng `runLater()`.
    var runScheduledNow = true
    private var later: [() -> Void] = []
    func schedule(after delay: Double, _ work: @escaping () -> Void) {
        if runScheduledNow { work() } else { later.append(work) }
    }
    func runLater() {
        let works = later
        later = []
        works.forEach { $0() }
    }

    /// Số ký tự của dòng đứng sau con trỏ.
    private var right = 0
    private func write(_ s: String) {
        writes.append(s)
        for scalar in s.unicodeScalars {
            if scalar == "\u{7f}" {
                if line.count > right { line.remove(at: line.count - right - 1) }
            } else {
                line.insert(Character(scalar), at: line.count - right)
            }
        }
    }
    /// ← / →: tới bộ gõ như ký tự, rồi shell dời con trỏ.
    func arrow(left: Bool) {
        if !session.handle(.char(left ? Session.leftArrow : Session.rightArrow), self, options: options, forceMarked: false, terminal: style) {
            right = left ? min(right + 1, line.count) : max(right - 1, 0)
        }
    }

    func type(_ keys: String) {
        for k in keys where !session.handle(.char(k), self, options: options, forceMarked: false, terminal: style) {
            write(String(k))
        }
    }

    func backspace() {
        if !session.handle(.backspace, self, options: options, forceMarked: false, terminal: style) { write("\u{7f}") }
    }

    /// Phím đặc biệt (Ctrl+E, mũi tên…): bộ gõ không được giữ lại.
    func other() -> Bool { session.handle(.other, self, options: options, forceMarked: false, terminal: style) }

    // Terminal tự xử lý phím lặp mà không qua bộ gõ (Rex, Muxy)
    var now = 100.0
    func currentTime() -> Double { now }
    func typeRex(_ keys: String, gap: Double = 0.1) {
        for k in keys {
            if !session.handle(.char(k), self, options: options, forceMarked: false, terminal: .inline, repeatDelay: 0.4) {
                write(String(k))
            }
            now += gap
        }
    }
    func backspaceRex() {
        if !session.handle(.backspace, self, options: options, forceMarked: false, terminal: .inline, repeatDelay: 0.4) {
            write("\u{7f}")
        }
        now += 0.1
    }
    /// Giữ Backspace: các lần lặp tới shell, bộ gõ không thấy.
    func heldBackspaceRepeats(_ n: Int) {
        for _ in 0..<n { write("\u{7f}") }
        now += 0.5
    }
}

/// Ghostty 1.4.0 (macos/Sources/Ghostty/Surface View/SurfaceView_AppKit.swift, src/input/key_encode.zig), phần nhập liệu:
/// - keyDown nhớ có marked text từ trước không (`markedTextBefore`) và gom chữ `insertText` trong lúc chờ bộ gõ.
///   Nhánh A (có marked text từ trước, có chữ gom được): ghi nguyên văn từng chữ (trừ ký tự điều khiển đứng riêng),
///   chỉ phát lại ↑ ↓ →. Nhánh B (có chữ): chữ thành chữ của phím; mở đầu bằng ký tự điều khiển (C0, DEL) thì bị bỏ
///   — phím chữ không ghi gì. Nhánh C (không có chữ): đang soạn (còn hoặc vừa hết marked text) thì phím bị nuốt,
///   không thì mã hoá phím như thường.
/// - `insertText` ngoài keyDown: ghi nguyên văn (Ghostty bỏ nếu không có sự kiện nào đang xử lý: `dropOutside`).
/// - Marked text chỉ có ký tự rộng 0 (U+200B) thì không vẽ gì.
/// Đồng hồ giả: Ghostty còn trong keyDown `keyDownTail` giây sau khi bộ gõ trả lời; việc hẹn giờ của bộ gõ tới hạn
/// trong khoảng đó thì chạy trong keyDown — chỗ đua đã thấy ở IME Lab.
final class GhosttySim: TextClient {
    enum Press { case char(Character), backspace, ctrlE, enter, up, left, right }

    var line: [Character] = []
    var controls: [String] = []     // phím điều khiển shell nhận được (Ctrl+E, Enter, mũi tên)
    var mark = ""
    let session = Session()
    var options = EngineOptions()
    var now = 0.0
    var keyDownTail = 0.002
    var dropOutside = 0
    private var accumulator: [String]?
    private var timers: [(at: Double, seq: Int, work: () -> Void)] = []
    private var seq = 0

    var text: String { String(String.UnicodeScalarView(line.flatMap { $0.unicodeScalars })) }

    func selectedRange() -> (location: Int, length: Int)? { (0, 0) }
    func text(location: Int, length: Int) -> String? { nil }
    func replaceText(location: Int, length: Int, with text: String) { XCTFail("Ghostty: không thay được chữ") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("Ghostty: marked text") }
    func setMarkedText(_ text: String) {
        XCTAssertTrue(text == "\u{200B}" || text.isEmpty, "Ghostty: không được gạch chân (\(text))")
        mark = text
    }
    func insertText(_ text: String) {
        if accumulator == nil && dropOutside > 0 { dropOutside -= 1; return }
        mark = ""
        if accumulator != nil { accumulator!.append(text); return }
        write(text)
    }
    func hasMarkedText() -> Bool { !mark.isEmpty }
    func currentTime() -> Double { now }
    func schedule(after delay: Double, _ work: @escaping () -> Void) {
        seq += 1
        timers.append((now + delay, seq, work))
    }

    private func runTimers(until t: Double) {
        while let next = timers.filter({ $0.at <= t }).min(by: { ($0.at, $0.seq) < ($1.at, $1.seq) }) {
            timers.removeAll { $0.seq == next.seq }
            now = max(now, next.at)
            next.work()
        }
    }

    /// Thời gian trôi, Ghostty rảnh (ngoài keyDown).
    func wait(_ seconds: Double) {
        let end = now + seconds
        runTimers(until: end)
        now = end
    }

    /// Phím người dùng bấm; `ledger`: sổ phím báo gì cho phím này; `gap`: thời gian tới phím sau.
    func press(_ p: Press, gap: Double = 0.04, ledger: KeyGap = .none) {
        let markedBefore = !mark.isEmpty
        accumulator = []
        let key: Key
        var legacy: String?
        switch p {
        case let .char(c): key = .char(c)
        case .backspace: key = .backspace; legacy = "\u{7f}"
        case .enter: key = .char("\r"); legacy = "\r"
        case .up: key = .char("\u{F700}")
        case .left: key = .char("\u{F702}"); legacy = "\u{1b}[D"
        case .right: key = .char("\u{F703}"); legacy = "\u{1b}[C"
        case .ctrlE: key = .other; legacy = "\u{05}"
        }
        let handled = session.handle(key, self, options: options, forceMarked: false, terminal: .deferred, gap: ledger,
                                     legacy: legacy)
        runTimers(until: now + keyDownTail)          // vẫn trong keyDown
        if !handled, case let .char(c) = p { accumulator!.append(String(c)) }   // AppKit: insertText(c)
        let acc = accumulator!
        accumulator = nil
        let composing = !mark.isEmpty || markedBefore
        if markedBefore && !acc.isEmpty {
            for t in acc where !(composing && t.unicodeScalars.count == 1 && t.unicodeScalars.first!.value < 0x20) {
                write(t)
            }
            if case .up = p { write(encoded(p)) }
        } else if !acc.isEmpty {
            for t in acc where !Self.startsWithControl(t) { write(t) }
        } else if !composing {
            write(encoded(p))
        }
        wait(gap)
    }

    func type(_ keys: String, gap: Double = 0.04) {
        for k in keys { press(.char(k), gap: gap) }
    }

    private static func startsWithControl(_ t: String) -> Bool {
        guard let v = t.unicodeScalars.first?.value else { return false }
        return v < 0x20 || v == 0x7f
    }

    private func encoded(_ p: Press) -> String {
        switch p {
        case let .char(c): return String(c)
        case .backspace: return "\u{7f}"
        case .ctrlE: return "\u{05}"
        case .enter: return "\r"
        case .up: return "\u{1b}[A"
        case .left: return "\u{1b}[D"
        case .right: return "\u{1b}[C"
        }
    }

    /// Số ký tự của dòng đứng sau con trỏ (← →).
    private var right = 0
    private func write(_ s: String) {
        var scalars = Array(s.unicodeScalars)[...]
        while let scalar = scalars.first {
            scalars = scalars.dropFirst()
            if scalar == "\u{7f}" {
                if line.count > right { line.remove(at: line.count - right - 1) }
            } else if scalar == "\u{1b}" {
                let sequence = String(String.UnicodeScalarView([scalar] + scalars))      // chuỗi ESC tới hết
                controls.append(sequence)
                if sequence == "\u{1b}[D" { right = min(right + 1, line.count) } else if sequence == "\u{1b}[C" { right = max(right - 1, 0) }
                return
            } else if scalar.value < 0x20 {
                controls.append(String(scalar))
            } else {
                line.insert(Character(scalar), at: line.count - right)
            }
        }
    }

    /// Phím terminal tự xử lý mà không qua bộ gõ (vd. ⌘V dán).
    func bypassPaste(_ s: String) { write(s) }
}

/// Terminal giả có màn hình + con trỏ như iTerm2 / Terminal.app: báo vị trí con trỏ và cho đọc chữ trên màn
/// hình; chữ ghi xuống shell chỉ hiện sau khi shell in lại (`echo()`); một số phím terminal tự xử lý mà không
/// qua bộ gõ (`bypass…`).
final class ScreenTerminal: TextClient {
    var cells: [Character] = []
    var cursor = 0
    let base = 100                     // vị trí tuyệt đối của ô đầu dòng
    var prompt = ""                    // dấu nhắc của shell, ngay trước dòng lệnh
    var inFlight: [String] = []        // đã ghi xuống shell, chưa in lại lên màn hình
    var now = 1000.0
    let session = Session()
    var options = EngineOptions(method: .vni)

    var line: String { String(cells) }

    func selectedRange() -> (location: Int, length: Int)? { (base + cursor, 0) }
    func text(location: Int, length: Int) -> String? {
        let shown = Array(prompt) + cells
        let from = location - base + prompt.count, to = from + length
        guard from >= 0, to <= shown.count, from <= to else { return nil }
        return String(shown[from..<to])
    }
    func replaceText(location: Int, length: Int, with text: String) { XCTFail("terminal: không thay được chữ") }
    func setMarkedText(_ text: String) { XCTFail("terminal: không được gạch chân (\(text))") }
    func insertText(_ text: String) { inFlight.append(text) }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("terminal: marked text") }
    func currentTime() -> Double { now }

    /// Shell in lại mọi thứ đã nhận (DEL xoá ký tự trước con trỏ, chữ chèn tại con trỏ, ESC[D dời con trỏ sang trái).
    func echo() {
        for chunk in inFlight {
            if chunk == "\u{1b}[D" || chunk == "\u{1b}[C" {
                cursor = chunk == "\u{1b}[D" ? max(0, cursor - 1) : min(cells.count, cursor + 1)
                continue
            }
            for scalar in chunk.unicodeScalars {
                if scalar == "\u{7f}" {
                    if cursor > 0 { cells.remove(at: cursor - 1); cursor -= 1 }
                } else {
                    cells.insert(Character(scalar), at: cursor); cursor += 1
                }
            }
        }
        inFlight = []
    }

    /// ← không qua bộ gõ, shell chưa in lại (màn hình vẫn như cũ).
    func bypassLeftNotEchoed() { inFlight.append("\u{1b}[D") }

    /// Việc bộ gõ hẹn giờ (đo thời gian in lại…), chạy theo đồng hồ giả trong `tick`.
    var scheduled: [(due: Double, work: () -> Void)] = []
    func schedule(after delay: Double, _ work: @escaping () -> Void) { scheduled.append((now + delay, work)) }

    func tick(_ ms: Double) {
        let end = now + ms / 1000
        while let i = scheduled.indices.min(by: { scheduled[$0].due < scheduled[$1].due }), scheduled[i].due <= end {
            let item = scheduled.remove(at: i)
            now = max(now, item.due)
            item.work()
        }
        now = end
    }

    /// Gõ (mỗi phím cách nhau `ms`), shell in lại ngay sau mỗi phím nếu `echoes`; `gap`: sổ phím báo gì cho mỗi phím.
    func type(_ keys: String, ms: Double = 120, echoes: Bool = true, gap: KeyGap = .none) {
        for k in keys {
            if !session.handle(.char(k), self, options: options, forceMarked: false, terminal: .inline, gap: gap) {
                insertText(String(k))
            }
            if echoes { echo() }
            tick(ms)
        }
    }

    /// Một phím ("⌫": phím xoá đi qua bộ gõ, như ở iTerm2).
    func press(_ k: Character, ms: Double = 120, echoes: Bool = true) {
        if k == "⌫" {
            if !session.handle(.backspace, self, options: options, forceMarked: false, terminal: .inline) { insertText("\u{7f}") }
            if echoes { echo() }
            tick(ms)
        } else {
            type(String(k), ms: ms, echoes: echoes)
        }
    }

    func bypassLeft() { cursor -= 1; tick(120) }
    func bypassLineStart() { cursor = 0; tick(120) }
    func bypassBackspace() { cells.remove(at: cursor - 1); cursor -= 1; tick(120) }
}

/// Một NSView của GPUI (cửa sổ Zed) = một client / bộ điều khiển / Session; tiêu điểm đổi giữa khung terminal (mù: con trỏ {0,0},
/// bỏ qua vùng thay) và editor (con trỏ thật) trong cùng view.
private final class SharedGPUIView: TextClient {
    let terminal = CustomView(blind: true)
    let editor = CustomView(blind: false)
    var inEditor = false
    var target: CustomView { inEditor ? editor : terminal }
    let session = Session()
    var options = EngineOptions()
    var editorMarkedCalls = 0
    func selectedRange() -> (location: Int, length: Int)? { target.selectedRange() }
    func text(location: Int, length: Int) -> String? { target.text(location: location, length: length) }
    func replaceText(location: Int, length: Int, with t: String) { target.replaceText(location: location, length: length, with: t) }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) {
        target.replaceViaMarkedText(location: location, length: length, with: t)
    }
    func setMarkedText(_ t: String) {
        if inEditor, !t.isEmpty { editorMarkedCalls += 1 }
        target.setMarkedText(t)
    }
    func insertText(_ t: String) { target.insertText(t) }
    func hasMarkedText() -> Bool { target.hasMarkedText() }
    func type(_ keys: String) {
        for k in keys where !session.handle(.char(k), self, options: options, forceMarked: false) { target.insertText(String(k)) }
    }
}

/// Ô Java gõ trực tiếp, mỗi phím chỉ nhận trọn vẹn một lần sửa của bộ gõ (`Session.singleEditPerKey`).
/// - `jbr` (JetBrains Runtime, AWTView.insertText): vùng cần thay được chọn ngay; chữ của lần chèn CUỐI trong lúc xử lý phím
///   thành chữ của chính phím đó (kể cả lần chèn của hệ thống cho phím đi thẳng: dấu cách đè mất chữ bộ gõ vừa đưa). Phím
///   luôn được phát cho Java: ⌫ xoá vùng đang chọn (hay ký tự trước con trỏ), ⏎ thay vùng chọn bằng dòng mới, rồi mới tới chữ.
/// - AWT gốc + trợ thủ: mỗi lần sửa của bộ gõ được áp dụng ngay; sau đó phím không ra chữ của chính lần bấm đó bị AWT bỏ.
final class JavaDirectField: TextClient {
    var units: [UInt16] = []
    var sel = (location: 0, length: 0)
    let jbr: Bool
    private var typed: String?        // JetBrains Runtime: actualCharacters
    private var edited = false        // AWT gốc: đã có lần chèn của bộ gõ trong phím này
    let session = Session()
    var options = EngineOptions()
    /// Mỗi phím cách phím trước bấy nhiêu giây.
    var gap = 0.0
    private var now = 100.0
    func currentTime() -> Double { now }

    init(jbr: Bool, _ method: InputMethod) {
        self.jbr = jbr
        options.method = method
        session.cursorReliable = true
        session.singleEditPerKey = true
    }

    var text: String { String(decoding: units, as: UTF16.self) }

    func selectedRange() -> (location: Int, length: Int)? { sel }
    func text(location: Int, length: Int) -> String? {
        guard location >= 0, length >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with s: String) {
        guard location >= 0, location + length <= units.count else { XCTFail("thay ngoài văn bản"); return }
        if jbr {
            if length > 0 { sel = (location, length) }
            typed = s
        } else {
            sel = (location, length)
            over(s)
            edited = true
        }
    }
    func insertText(_ s: String) {
        if jbr { typed = s } else { over(s); edited = true }
    }
    func setMarkedText(_ text: String) { XCTFail("ô Java gõ trực tiếp: không soạn") }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("không phải Qt") }

    private func over(_ s: String) {
        units.replaceSubrange(sel.location..<sel.location + sel.length, with: Array(s.utf16))
        sel = (sel.location + s.utf16.count, 0)
    }

    /// "<" = ⌫, "\n" = ⏎.
    func type(_ keys: String) {
        for k in keys {
            now += gap
            typed = nil
            edited = false
            if k == "<" {
                let handled = session.handle(.backspace, self, options: options, forceMarked: false)
                if jbr || !(handled || edited) {
                    if sel.length == 0, sel.location > 0 { sel = (sel.location - 1, 1) }
                    over("")
                }
            } else if k == "\n" {
                let handled = session.handle(.char("\r"), self, options: options, forceMarked: false)
                if jbr || !(handled || edited) { over("\n") }
            } else if k == "←" || k == "→" {
                // (AWT đưa mũi tên cho Java trước, rồi bộ gõ mới thấy nó: `AWTView.performKeyEquivalent`.)
                sel = (k == "←" ? max(0, sel.location - 1) : min(units.count, sel.location + 1), 0)
                XCTAssertFalse(session.handle(.char(k == "←" ? Session.leftArrow : Session.rightArrow), self, options: options, forceMarked: false))
            } else if !session.handle(.char(k), self, options: options, forceMarked: false) {
                if jbr { typed = String(k) } else { over(String(k)) }       // hệ thống chèn chữ của phím
            }
            if jbr, let t = typed { over(t) }
        }
    }
}

/// Terminal xterm.js trong một ứng dụng Electron (Chromium): ô nhập liệu là textarea ẩn của xterm.js, chữ đi xuống shell chứ
/// không nằm lại trong ô. Mô phỏng theo mã nguồn xterm.js / Orca và số đo ở IME Lab (46364018230, 46370929074: ứng dụng thật):
/// - phím đi thẳng: ký tự của phím xuống shell;
/// - bộ gõ đưa một chuỗi DÀI HƠN một ký tự trong keyDown: Chromium báo keydown mã 229, chỉ đúng chuỗi đó xuống shell;
/// - bộ gõ đưa đúng MỘT ký tự: Chromium gửi nó như phím thường kèm keydown của phím thật — xterm.js nguyên bản gõ ký tự của
///   phím (chữ bộ gõ đưa mất), Orca (lớp nhận chữ riêng) gửi chữ bộ gõ đưa;
/// - bộ gõ giữ phím mà không đưa gì: xterm.js nguyên bản vẫn gõ ký tự của phím, Orca nuốt;
/// - bộ gõ thay một vùng (`replaceText`, đường ô web): vùng thay vô nghĩa — chữ mới xuống shell mà không xoá gì, rồi (bản
///   nguyên bản) thêm ký tự của phím thật.
/// Nhận ra terminal: bản nguyên bản — ô không có con trỏ trên màn hình (trả lời ngay); Orca — qua bộ đệm, đúng bộ theo dõi
/// thật (`ForwardingTerminalWatch`), với bộ đệm như đo được: chỉ có lần nhận gần nhất (một ký tự vừa gõ: "con trỏ 1").
final class XtermField: TextClient {
    enum Kind { case stock, orca }
    let kind: Kind
    let session = Session()
    var options = EngineOptions()
    /// Kiểu gõ terminal cho ô web (nil: bộ gõ chưa biết ứng dụng có xterm.js — đường ô web như trước).
    var style: TerminalStyle? = .inlineKeyed
    var asks = 0
    /// Dòng lệnh shell đang có tới con trỏ, phần sau con trỏ, và các dòng đã ⏎.
    private(set) var line = ""
    private(set) var right = ""
    private(set) var lines: [String] = []
    /// Mọi chuỗi bộ gõ đưa cho ô.
    private(set) var given: [String] = []
    /// Mọi trạng thái dòng lệnh từng có (sau mỗi phím / lần gửi).
    private(set) var shownLines: [String] = []
    private var watch = ForwardingTerminalWatch()
    /// Bộ đệm Chromium: lần nhận gần nhất.
    private var cache: [UInt16] = []
    /// Chuỗi bộ gõ đưa được Chromium nối vào ký tự bộ đệm đang nhớ (IME Lab 46404865242: "9" + chuỗi 6 đơn vị = con trỏ 7).
    var appendsGuess = false
    /// Ứng dụng vừa chạy lại sau khi treo, phím dồn ra liền nhau: trang chưa báo gì về chúng — bộ đệm là thứ trang báo lần
    /// cuối CỘNG chữ đoán cho phím vừa rồi, không cộng dồn (IME Lab 46415469052, vni-stall: "i" + "e" = con trỏ 2, phím kế
    /// tiếp vẫn 2), và không rào đồng bộ nào xong kịp giữa các phím.
    var burst = false {
        didSet {
            if !burst, let last = lastChunk { cache = last }
            guessAfterCaret = false
            pressedAt = burst ? now : nil
        }
    }
    /// Các phím dồn ra được BẤM lúc ứng dụng còn treo (dấu thời gian của sự kiện là lúc đó).
    private var pressedAt: Double?
    /// Chữ đoán của phím trước còn nằm sau con trỏ trong bộ đệm (phím dồn: chữ đoán mới được chèn vào chỗ trang báo lần cuối).
    private var guessAfterCaret = false
    private var reported: [UInt16] = []
    private var lastChunk: [UInt16]?
    private var inserted = ""
    private var ranged: [String] = []
    var now = 10.0
    private var timers: [(at: Double, work: () -> Void)] = []

    init(_ kind: Kind, _ method: InputMethod) {
        self.kind = kind
        options.method = method
    }

    /// Phím tới giữa một câu hỏi (`NestedKey`).
    let nest = NestedKey()
    private var inKey = false
    private func ask<T>(_ none: T, _ answer: () -> T) -> T { nest.ask(none, inKey: inKey, answer) }
    func typeNesting(_ keys: String, ms: Double) {
        nest.type(keys, wait: { tick(ms) }) { k in keyNow(k == "⌫" ? .backspace : .char(k), bytes: k == "⌫" ? "\u{7f}" : String(k)) }
    }

    /// As the real client: Orca's boxes keep text once plain text has been seen in one.
    var webHoldsText: Bool { kind == .orca ? watch.plainSeen : true }
    func selectedRange() -> (location: Int, length: Int)? { ask(nil) { (cache.count, 0) } }
    func text(location: Int, length: Int) -> String? { ask(nil) { cached(location, length) } }
    private func cached(_ location: Int, _ length: Int) -> String? {
        let lo = max(0, location), hi = min(cache.count, location + length)
        guard lo < hi else { return length == 0 ? "" : nil }
        return String(decoding: cache[lo..<hi], as: UTF16.self)
    }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        if nest.gone { return false }
        asks += 1
        if kind == .stock { return true }
        // (Có chữ sau con trỏ không: ô terminal bị xoá trắng sau mỗi lần nhận — không; trừ chữ đoán còn sót lúc phím dồn.)
        let after = guessAfterCaret
        return watch.answer(caret: cache.count, text: String(decoding: cache, as: UTF16.self), typedBefore: typedBefore,
                            atWordStart: atWordStart) { after }
    }
    func insertText(_ t: String) {
        if nest.gone { return }
        given.append(t)
        inserted += t
    }
    func replaceText(location: Int, length: Int, with t: String) {
        if nest.gone { return }
        given.append(t)
        if !inKey { shell(t); cache = []; return }          // (ngoài phím: tới trang ngay, ô vừa bị xoá trắng: chữ xuống shell, không xoá gì)
        ranged.append(t)
    }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { replaceText(location: location, length: length, with: t) }
    func setMarkedText(_ t: String) { XCTFail("không soạn (marked text) ở terminal xterm.js") }
    func currentTime() -> Double { now }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { timers.append((now + delay, work)) }
    func settle() -> Bool {
        if nest.gone { return false }
        _ = ask(0) { 0 }
        watch.settled(at: now)
        return true
    }

    private func shell(_ s: String) {
        if s == "\u{1b}[D" { if let c = line.popLast() { right = String(c) + right }; return }
        if s == "\u{1b}[C" { if !right.isEmpty { line.append(right.removeFirst()) }; return }
        for u in s.unicodeScalars {
            switch u {
            case "\u{7f}": if !line.isEmpty { line.removeLast() }
            case "\r":
                lines.append(line + right)
                line = ""
                right = ""
            default: line.append(Character(u))
            }
        }
        shownLines.append(line)
    }

    private func tick(_ ms: Double) {
        let end = now + ms / 1000
        while let i = timers.indices.filter({ timers[$0].at <= end }).min(by: { timers[$0].at < timers[$1].at }) {
            let next = timers.remove(at: i)             // (hai hẹn giờ cùng lúc: cả hai đều chạy, đúng thứ tự đặt)
            now = max(now, next.at)
            nest.timer(next.work)
        }
        now = end
    }

    /// Một phím: `bytes` là thứ xterm.js gửi xuống shell khi tự xử lý phím đó (ký tự của phím, DEL cho ⌫, CR cho ⏎).
    private func key(_ k: Key, bytes: String, gap: KeyGap = .none, ms: Double) {
        tick(ms)
        keyNow(k, bytes: bytes, gap: gap)
    }
    private func keyNow(_ k: Key, bytes: String, gap: KeyGap = .none) {
        watch.keyBegan(caret: cache.count, text: String(decoding: cache, as: UTF16.self), now: pressedAt ?? now)
        inserted = ""
        ranged = []
        inKey = true
        defer { inKey = false }
        let handled = session.handle(k, self, options: options, forceMarked: false, gap: gap, legacy: bytes, web: true,
                                     webTerminalStyle: style)
        let printable = bytes.unicodeScalars.count == 1 && bytes.unicodeScalars.first!.value >= 0x20
            && bytes.unicodeScalars.first!.value != 0x7f
        let everything = ranged.joined() + inserted
        for t in ranged {
            shell(t)                                    // lần thay có vùng tới trang ngay: chữ mới xuống shell, không xoá gì
            cache = Array(t.utf16)
        }
        if !burst { reported = cache.count == 1 ? cache : Array(cache.suffix(1)) }
        func cached(_ chunk: [UInt16], appending: Bool = false) {
            if burst, lastChunk != nil, cache.count > reported.suffix(1).count { guessAfterCaret = true }
            lastChunk = chunk
            cache = burst || appending ? reported.suffix(1) + chunk : chunk
        }
        if !handled {
            shell(bytes)
            if printable { cached(Array(bytes.utf16)) }
        } else if inserted.unicodeScalars.count > 1 {
            shell(inserted)
            cached(Array(inserted.utf16), appending: appendsGuess && cache.count == 1)
        } else if inserted.unicodeScalars.count == 1 {
            shell(kind == .stock && printable ? bytes : inserted)
            cached(Array(inserted.utf16))
        } else if ranged.isEmpty, kind == .stock, printable {
            shell(bytes)                                // phím bị bộ gõ giữ mà không đưa gì: xterm.js nguyên bản vẫn gõ ký tự của phím
        }
        if !ranged.isEmpty, kind == .stock, printable { shell(bytes) }
        let typed = printable ? bytes : nil
        if !everything.isEmpty {
            watch.keyEnded(chunk: everything, raw: everything == typed, unseen: gap == .interrupted || gap == .bypassed)
        } else {
            watch.keyEnded(chunk: handled ? nil : typed, raw: true, unseen: gap == .interrupted || gap == .bypassed)
        }
        // Như InputController: phím vừa đưa chữ vào ô mà phiên gõ không tự đặt rào thì đặt rào cho bộ theo dõi.
        if !everything.isEmpty || (!handled && typed != nil), !session.webTerminalIsUndecided,
           watch.wantsBarrier(caret: cache.count, text: String(decoding: cache, as: UTF16.self)) {
            schedule(after: 0.006) { [weak self] in _ = self?.settle() }
        }
    }

    func type(_ keys: String, ms: Double = 60) {
        for k in keys { key(.char(k), bytes: k == "\n" ? "\r" : String(k), ms: ms) }
    }
    func backspace(ms: Double = 60) { key(.backspace, bytes: "\u{7f}", ms: ms) }
    func arrow(left: Bool, ms: Double = 60) { key(.char(left ? "\u{F702}" : "\u{F703}"), bytes: left ? "\u{1b}[D" : "\u{1b}[C", ms: ms) }
    /// Phím không ra chữ mà terminal tự xử lý (mũi tên, Ctrl+…): không đổi dòng trong mô phỏng này.
    func other(gap: KeyGap = .none, ms: Double = 60) { key(.other, bytes: "", gap: gap, ms: ms) }
    func enter(ms: Double = 60) { key(.char("\r"), bytes: "\r", ms: ms) }
    /// Phím tắt ⌘ mà focus vẫn ở terminal (⌘K, ⌘V lúc bộ nhớ tạm rỗng…): bộ gõ thấy phím, không biết focus còn ở đây không.
    func shortcut(ms: Double = 60) {
        key(.other, bytes: "", ms: ms)
        watch.focusMayHaveMoved()
    }
    /// Focus vừa từ một ô thường của cùng ứng dụng sang terminal này mà bộ gõ KHÔNG được gắn lại (⌘T mở tab terminal mới —
    /// nhật ký máy người dùng 2026-12-01; ⏎ / ⎋ đóng một hộp nhập): bộ theo dõi còn nguyên kết luận "ô giữ chữ" của ô trước,
    /// bộ đệm còn nội dung ô đó (`stale`; rỗng nếu ô ấy đã bị xoá trắng).
    func arriveFromPlainField(stale: String) {
        var w = ForwardingTerminalWatch()
        var at = now - 3
        var typed = ""
        w.keyBegan(caret: 0, text: "", now: at)
        for ch in "xin chao" {
            w.keyEnded(chunk: String(ch), raw: true)
            w.settled(at: at + 0.008)
            at += 0.08
            typed.append(ch)
            w.keyBegan(caret: typed.utf16.count, text: typed, now: at)
        }
        XCTAssertTrue(w.plainSeen)
        watch = w
        cache = Array(stale.utf16)
    }
    /// Một phím không ra chữ bấm ở ô TRƯỚC (⏎ đóng hộp nhập, ⌘A ⌫ xoá ô chat…): terminal này không nhận gì.
    func keyElsewhere(_ k: Key = .char("\r"), ms: Double = 60) { key(k, bytes: "", ms: ms) }
    /// Bộ gõ được gắn lại (Orca làm vậy mỗi lần focus về terminal): ô vừa nhận focus, bộ đệm rỗng.
    func reattach() {
        session.reset()
        session.fieldChanged()
        watch.reset()
        cache = []
    }
}

final class SessionTests: XCTestCase {
    func testTypingThroughSession() {
        let f = Field()
        f.type("Tooi yeeu tieengs Vieetj, ddepj lawms!")
        XCTAssertEqual(f.text, "Tôi yêu tiếng Việt, đẹp lắm!")
    }

    /// Gõ, Cmd+A, Delete, gõ lại — bộ gõ không thấy Cmd+A.
    func testSelectAllDeleteRetype() {
        let cases: [(String, String, String)] = [
            ("uw", "uw", "ư"), ("ow", "ow", "ơ"), ("ee", "ee", "ê"), ("w", "w", "ư"),
            ("oo thees", "oo", "ô"), ("dd", "dd", "đ"), ("vieetj", "aa", "â"),
        ]
        for readable in [true, false] {
            for (first, again, expected) in cases {
                let f = Field()
                f.readable = readable
                f.type(first)
                f.selectAll()
                f.backspace()
                f.type(again)
                XCTAssertEqual(f.text, expected, "\(first) -> \(again), readable=\(readable)")
            }
        }
    }

    /// Cmd+A rồi gõ đè luôn (không xoá).
    func testSelectAllOverwrite() {
        for readable in [true, false] {
            let f = Field()
            f.readable = readable
            f.type("ow")
            f.selectAll()
            f.type("uw")
            XCTAssertEqual(f.text, "ư", "readable=\(readable)")
        }
    }

    /// Thanh địa chỉ có gợi ý tự động đang bôi đen sau con trỏ.
    func testAutocomplete() {
        let f = Field()
        f.suggestions = ["dantri.com.vn", "oops.com", "tuoitre.vn"]
        f.type("dd")
        XCTAssertEqual(f.text, "đ")
        let g = Field()
        g.suggestions = f.suggestions
        g.type("oo")
        XCTAssertEqual(g.text, "ô")
        let h = Field()
        h.suggestions = f.suggestions
        h.type("tuoi")
        XCTAssertEqual(h.text, "tuoitre.vn")
        h.type("o")                          // gợi ý "tre.vn" đang bôi đen bị thay luôn
        XCTAssertEqual(h.text, "tuôi")
    }

    /// Backspace khi có gợi ý tự động: chỉ xoá gợi ý, từ đang gõ giữ nguyên.
    func testBackspaceOnSuggestion() {
        let f = Field()
        f.suggestions = ["vietnamnet.vn"]
        f.type("vie")
        XCTAssertEqual(f.text, "vietnamnet.vn")
        f.backspace()
        XCTAssertEqual(f.text, "vie")
        f.type("e")
        XCTAssertEqual(f.text, "viê")
    }

    /// Văn bản đổi ngoài tầm bộ gõ (Cmd+Z, dán...) ở giữa từ.
    func testExternalEdit() {
        let f = Field()
        f.type("tieng")
        f.units = Array("xin chao".utf16)
        f.sel = (8, 0)
        f.type("f")
        XCTAssertEqual(f.text, "xin chào")
    }

    /// Telegram (Qt): "[[" từng ra "ơ[" vì chuỗi thay vào trùng ký tự phím vừa bấm.
    func testQtStyleApp() {
        let cases: [(String, String)] = [
            ("[[", "["), ("]]", "]"), ("[[[", "[["), ("ww", "w"), ("t[[", "t["),
            ("vieetj", "việt"), ("dduwowngf", "đường"), ("ass", "as"), ("aaa", "aa"),
        ]
        for (keys, expected) in cases {
            let f = Field()
            f.qtStyle = true
            f.type(keys)
            XCTAssertEqual(f.text, expected, keys)
        }
    }

    /// Ô nhập liệu trong trang web (ô "Ask Google" của Chrome, Claude desktop): bản 1.10.4 dùng marked
    /// text cho "[[" ở mọi ứng dụng nên ra "ơ[". Chỉ ứng dụng Qt mới dùng marked text.
    func testChromiumWebField() {
        let cases: [(String, String)] = [
            ("[[", "["), ("]]", "]"), ("ww", "w"), ("t[[", "t["), ("vieetj", "việt"), ("dduwowngf", "đường"),
        ]
        for (keys, expected) in cases {
            let f = Field()
            f.chromiumStyle = true
            f.type(keys)
            XCTAssertEqual(f.text, expected, keys)
        }
    }

    /// Xoá lùi vào một từ đã gõ xong rồi gõ tiếp: "hoirr " → xoá " ", "r" → "hoi" → gõ "r" → "hỏi".
    func testContinueWordAfterBackspace() {
        let f = Field()
        f.type("hoirr ")
        XCTAssertEqual(f.text, "hoir ")
        f.backspace(); f.backspace()
        XCTAssertEqual(f.text, "hoi")
        f.type("r")
        XCTAssertEqual(f.text, "hỏi")

        let g = Field()
        g.type("viet ")
        g.backspace(); g.backspace()          // "vie"
        g.type("etj")
        XCTAssertEqual(g.text, "việt")

        let h = Field()
        h.type("toi ")
        h.backspace()                         // xoá dấu cách, còn "toi"
        h.type("f")
        XCTAssertEqual(h.text, "tòi")

        // Gõ sau dấu cách vẫn là từ mới, không nối vào từ trước
        let k = Field()
        k.type("toi f")
        XCTAssertEqual(k.text, "toi f")

        // Ứng dụng không cho đọc văn bản: không đọc lại được, gõ như từ mới (không ghi sai chỗ)
        let m = Field()
        m.readable = false
        m.type("hoirr ")
        m.backspace(); m.backspace()
        m.type("r")
        XCTAssertEqual(m.text, "hoir")
    }

    /// InputMethodKit / ứng dụng gọi `commitComposition` giữa từ mà ô nhập liệu không mất focus. Gõ trực tiếp, từ vẫn nằm
    /// nguyên trước con trỏ: giữ từ — 'd' rồi '9' vẫn ra "đ" (TinyCast: "d9ẳng").
    func testCommitRequestKeepsDirectWord() {
        let f = Field()
        f.options.method = .vni
        f.type("d")
        f.session.commitRequested(f)
        f.type("9a38ng")
        XCTAssertEqual(f.text, "đẳng")

        // Ứng dụng đã tự đổi văn bản: bỏ từ, không sửa nhầm chữ khác.
        let g = Field()
        g.options.method = .vni
        g.type("d")
        g.units = Array("x".utf16)
        g.sel = (1, 0)
        g.session.commitRequested(g)
        g.type("9")
        XCTAssertEqual(g.text, "x9")

        // Không đọc được văn bản: không chắc từ còn nguyên — bỏ từ như trước.
        let h = Field()
        h.options.method = .vni
        h.readable = false
        h.type("d")
        h.session.commitRequested(h)
        h.type("9")
        XCTAssertEqual(h.text, "d9")

        // Đang bôi đen (gợi ý tự động sau con trỏ…): bỏ từ.
        let k = Field()
        k.type("vie")
        k.selectAll()
        k.session.commitRequested(k)
        k.type("e")
        XCTAssertEqual(k.text, "e")
    }

    func testBackspaceInWord() {
        let f = Field()
        f.type("vieetj")
        f.backspace()
        f.backspace()
        XCTAssertEqual(f.text, "vi")
        f.type("eets")
        XCTAssertEqual(f.text, "viết")
    }

    // MARK: - Terminal (chế độ gạch chân)

    func testTerminalVietnamese() {
        let telex = Terminal()
        telex.type("Tooi yeeu tieengs Vieetj, ddepj lawms! Nguowif, Ddaof, quys, gif, ww.")
        XCTAssertEqual(telex.shell, "Tôi yêu tiếng Việt, đẹp lắm! Người, Đào, quý, gì, w.")
        XCTAssertEqual(telex.marked, "")

        let vni = Terminal()
        vni.options.method = .vni
        vni.type("To6i ye6u tie61ng Vie65t, d9e5p la81m! git commit -m \"Su73a lo64i\"")
        XCTAssertEqual(vni.shell, "Tôi yêu tiếng Việt, đẹp lắm! git commit -m \"Sửa lỗi\"")
        XCTAssertEqual(vni.marked, "")
    }

    /// Issue #2: lệnh tiếng Anh phải tới shell ngay khi gõ (để hiện gợi ý lệnh), không bị giữ trong phần
    /// gạch chân tới khi gõ dấu cách. Chỉ phần còn có thể thêm dấu mới bị giữ lại.
    func testTerminalSendsKeysEarly() {
        // (kiểu gõ, phím, shell đã nhận, đang gạch chân)
        let cases: [(InputMethod, String, String, String)] = [
            (.telex, "ls -la", "ls -l", "a"),           // "la" có thể thành "là"
            (.telex, "brew", "brew", ""),               // "br" không phải tiếng Việt: chốt ngay
            (.telex, "cd ~/Downloads", "cd ~/Downloads", ""),
            (.telex, "git st", "git st", ""),
            (.telex, "git status", "git status", ""),
            (.telex, "npm", "npm", ""),
            (.telex, "echo", "echo", ""),
            (.telex, "text", "text", ""),               // "tẽ" + t: khôi phục rồi chốt
            (.telex, "make", "make", ""),
            (.telex, "git", "g", "it"),                 // còn có thể thành "gít"
            (.telex, "nguowif", "ng", "ười"),
            (.telex, "dd", "", "đ"),                    // d có thể thành đ
            (.telex, "w", "", "ư"),
            (.vni, "ls -la", "ls -l", "a"),
            (.vni, "cd ~/Downloads", "cd ~/Downloads", ""),
            (.vni, "git checkout -b fix2", "git checkout -b fix2", ""),
            (.vni, "nguo7i2", "ng", "ười"),
        ]
        for (method, keys, shell, marked) in cases {
            let t = Terminal()
            t.options.method = method
            t.type(keys)
            XCTAssertEqual(t.shell, shell, "\(method) \(keys)")
            XCTAssertEqual(t.marked, marked, "\(method) \(keys)")
        }
    }

    /// Ứng dụng thường dùng gạch chân (bật tay, ứng dụng không báo con trỏ): giữ cả từ trong phần gạch chân như
    /// bản gốc, nên sửa chữ bằng ⌫ rồi thêm dấu vẫn đúng.
    /// Ứng dụng Java (AWT: Burp Suite…) chỉ gõ được bằng marked text: bộ gõ không bao giờ sửa chữ đã chốt (`Terminal` báo lỗi
    /// nếu có) và không để phím đi thẳng khi còn marked text (Java sẽ phát lại phím gốc). Cùng các bài với IME Lab (`apps`).
    func testJavaStyleMarkedTyping() {
        let cases: [(InputMethod, String, String)] = [
            (.vni, "Vie65t Nam, d9a5i ho5c d9a38ng ", "Việt Nam, đại học đẳng "),
            (.telex, "Vieetj Nam, ddaij hocj ", "Việt Nam, đại học "),
            (.vni, "tie61ng<<<e65t ", "tiệt "),
            (.vni, "d9a38ng, vie65t.", "đẳng, việt."),
        ]
        for (method, keys, expect) in cases {
            let t = Terminal()
            t.earlyCommit = false
            t.options.method = method
            for k in keys { if k == "<" { t.backspace() } else { t.type(String(k)) } }
            XCTAssertEqual(t.screen, expect, "\(method) \(keys)")
            XCTAssertEqual(t.marked, "", "\(keys): từ cuối phải được chốt bằng dấu câu / dấu cách")
        }
    }

    /// ⌫ làm dời dấu thanh (kiểu cũ "hoàn" ⌫ → "hòa"): bộ gõ thay phần đổi nhưng để chính ứng dụng xoá ký tự cuối — đúng cả
    /// khi ứng dụng vẫn chạy ⌫ của nó sau lần thay của bộ gõ (Chromium; IME Lab: "hoafn⌫" từng ra "hò").
    func testBackspaceToneMoveNeverDeletesTwice() {
        for always in [false, true] {
            let f = LaggyField()
            f.backspaceAlways = always
            f.type("hoafn")
            f.backspace()
            f.type(" ")
            XCTAssertEqual(f.text, "hòa ", "ứng dụng luôn chạy ⌫: \(always)")

            let g = LaggyField()
            g.backspaceAlways = always
            g.options.method = .vni
            g.type("toa1n")
            g.backspace()
            g.type(" ")
            XCTAssertEqual(g.text, "tóa ", "VNI, ứng dụng luôn chạy ⌫: \(always)")
        }
        // Ô thường vẫn như cũ.
        let h = Field()
        h.type("hoafn")
        h.backspace()
        h.type(" ")
        XCTAssertEqual(h.text, "hòa ")
    }

    /// Ô có bộ đệm chậm (Chromium khi trang chậm): bộ gõ đọc thấy trạng thái cũ thì không đoán — chữ đi nguyên văn, không bao
    /// giờ thay sai chỗ, đảo thứ tự phím hay xoá chữ không do nó gõ.
    func testLaggyClientNeverEditsFromStaleView() {
        // 'h' chưa được trang báo lại khi 'w' tới: không chèn "ư" trước 'h' ("toi nưh").
        let f = LaggyField()
        f.type("toi n")
        f.autoFlush = false
        f.type("hw")
        f.flush()
        f.autoFlush = true
        XCTAssertEqual(f.text, "toi nhw")
        f.type(" ")                                     // ô đã báo kịp: phần đi nguyên văn được sửa trước dấu cách
        XCTAssertEqual(f.text, "toi như ")

        // ⌫ chưa được báo lại khi 's' tới: không đọc lại "tieng" rồi thay đè lên chữ sau từ ("tiếngabc").
        let g = LaggyField()
        g.type("tieng abc")
        g.caret = 5
        g.flush()
        g.type("")                                  // con trỏ dời: từ mới bắt đầu ở phím sau
        let start = Session()
        _ = start
        g.autoFlush = false
        g.backspace()
        g.type("s")
        g.flush()
        XCTAssertTrue(g.text.hasSuffix(" abc"), "chữ sau từ phải còn nguyên: \(g.text)")
        XCTAssertFalse(g.text.contains("ếngabc"))

        // Lần thay e → ê chưa được báo lại khi 's' tới: không đọc lại "tie" rồi thay thành "tíe" (mất mũ).
        let h = LaggyField()
        h.type("tie")
        h.autoFlush = false
        h.type("es")
        h.flush()
        XCTAssertNotEqual(h.text, "tíe")
        XCTAssertTrue(h.text == "tiês" || h.text == "tiế", h.text)

        // Bình thường (trang báo lại kịp): gõ đúng cả câu, kể cả ⌫ trong từ.
        let k = LaggyField()
        k.type("Tooi yeeu tieengs Vieetj ")
        XCTAssertEqual(k.text, "Tôi yêu tiếng Việt ")
    }

    /// Electron / Chrome khi trang chậm (bộ đệm chậm 0–3 phím, phím cách nhau 10–120 ms): không bao giờ bỏ dấu, không sửa sai
    /// chỗ (người dùng: "d9a38ng" ra "đa38ng" / "đả8ng").
    func testChromiumLagNeverDropsTones() {
        let cases: [(InputMethod, String, String)] = [
            (.vni, "d9a38ng ", "đẳng "),
            (.vni, "Vie65t Nam, to6i ye6u tie61ng Vie65t d9a5i ho5c. ", "Việt Nam, tôi yêu tiếng Việt đại học. "),
            (.telex, "Vieetj Nam ddaij hocj tieengs Vieetj nguwowif ", "Việt Nam đại học tiếng Việt người "),
            (.telex, "hoafn⌫ ", "hòa "),
            (.vni, "tie61ng⌫⌫⌫e65t ", "tiệt "),
            (.telex, "text password coffee ", "text password coffee "),
            (.vni, "ho6i⌫⌫oi3 ", "hỏi "),
            (.vni, "ho6i⌫⌫i3 ", "hỉ "),
        ]
        for (method, keys, expect) in cases {
            for lag in 0...3 {
                for step in [10.0, 45.0, 120.0] {
                    let f = ChromiumField()
                    f.options.method = method
                    f.lag = lag
                    f.stepMS = step
                    f.type(keys)
                    f.finish()
                    XCTAssertEqual(f.text, expect, "\(method) \(keys) lag \(lag) step \(step)")
                }
            }
        }
    }

    /// Click lùi vào giữa văn bản (Chromium không đưa click cho bộ gõ) rồi gõ: từ mới ở chỗ click, không sửa vào chỗ cũ. ⌫ lùi qua
    /// dấu cách về từ trước rồi gõ dấu: gõ tiếp từ đó.
    func testChromiumClickAndBackspaceIntoPreviousWord() {
        for lag in 0...1 {
            let f = ChromiumField()
            f.options.method = .vni
            f.lag = lag
            f.type("abc def ")
            f.finish()
            f.click(at: 2)
            f.tick(300)
            f.type("d9")
            f.finish()
            // ("ab" + "d9": gõ tiếp một từ không phải tiếng Việt thì nguyên văn, như gõ liền "abd9".)
            XCTAssertEqual(f.text, "abd9c def ", "click lag \(lag)")

            let g = ChromiumField()
            g.options.method = .vni
            g.lag = lag
            g.type("anh chi ")
            g.finish()
            g.click(at: 4)
            g.tick(300)
            g.type("d9i ")
            g.finish()
            XCTAssertEqual(g.text, "anh đi chi ", "click đầu một từ, lag \(lag)")
        }
        // ⌫ khi đã ngừng gõ (chuỗi đã hết) rồi gõ dấu ngay, lúc trang chưa báo lần xoá: chữ vừa xoá không sống lại.
        for lag in 0...2 {
            for step in [10.0, 45.0, 120.0] {
                let h = ChromiumField()
                h.options.method = .vni
                h.lag = lag
                h.stepMS = step
                h.type("hoc ")
                h.finish()
                h.tick(1500)
                h.type("⌫⌫5 ")
                h.finish()
                XCTAssertEqual(h.text, "họ ", "⌫ sau khi ngừng lag \(lag) step \(step)")
            }
        }
        let cases: [(InputMethod, String, String)] = [
            (.vni, "toi ⌫6 ", "tôi "), (.vni, "hoc ⌫5 ", "học "), (.vni, "ma ⌫⌫a1 ", "má "), (.vni, "to6i ⌫⌫⌫a ", "ta "),
            (.vni, "d9i ⌫⌫a8ng ", "đăng "), (.telex, "hoc ⌫j ", "học "), (.telex, "ddi ⌫⌫ ⌫as ", "đá "),
        ]
        for (method, keys, expect) in cases {
            for lag in 0...3 {
                for step in [10.0, 45.0, 120.0] {
                    let g = ChromiumField()
                    g.options.method = method
                    g.lag = lag
                    g.stepMS = step
                    g.type(keys)
                    g.finish()
                    XCTAssertEqual(g.text, expect, "\(keys) lag \(lag) step \(step)")
                }
            }
        }
    }

    /// Trang chậm sau một lúc ngừng gõ: các phím đi thẳng chưa báo chồng lên nhau trong bộ đệm (mỗi lần đoán chèn vào cùng một
    /// chỗ) — chữ sau con trỏ là các lần đoán, không phải dấu hiệu click lùi.
    func testChromiumStackedGuessesAreNotClicks() {
        let cases: [(InputMethod, String, String, String)] = [
            (.vni, "abc", "  ho5c ", "abc  học "), (.vni, "Xin chao.", "  To6i d9i ", "Xin chao.  Tôi đi "),
            (.telex, "abc", "  Tooi ddi ", "abc  Tôi đi "), (.vni, "abc", "..d9i ", "abc..đi "),
            (.telex, "Hello world. ", "te⌫ext ", "Hello world. text "), (.telex, "", "vep⌫ef ", "về "),
            (.vni, "", "cuuo⌫71 ", "cứu "),
        ]
        for (method, prefix, keys, expect) in cases {
            for lag in 0...6 {
                for step in [10.0, 45.0, 120.0] {
                    let f = ChromiumField()
                    f.options.method = method
                    f.lag = lag
                    f.stepMS = step
                    f.type(prefix)
                    f.finish()
                    f.tick(1500)
                    f.type(keys)
                    f.finish()
                    XCTAssertEqual(f.text, expect, "\(keys) lag \(lag) step \(step)")
                }
            }
        }
    }

    /// ⌫ ở ô web (review): click về ranh giới từ rồi gõ; click rồi ⌫ qua dấu cách; ⌫ lùi qua đầu chuỗi; ⌫ nhiều hơn chữ đã đọc;
    /// ⌫ ngay sau mũi tên / ⏎; ⌫ lùi vào từ trước khi gõ liền. Không bao giờ sửa sai chỗ, chữ đã xoá không sống lại.
    func testChromiumBackspaceCases() {
        func run(_ method: InputMethod, _ steps: [(String, Bool)], lag: Int, step: Double) -> String {
            let f = ChromiumField()
            f.options.method = method
            f.lag = lag
            f.stepMS = step
            for (keys, pause) in steps {
                if keys.hasPrefix("@") {
                    f.click(at: Int(keys.dropFirst())!)
                    f.tick(300)
                    continue
                }
                f.type(keys)
                if pause { f.finish(); f.idle() }
            }
            f.finish()
            return f.text
        }
        let exact: [(InputMethod, [(String, Bool)], String)] = [
            (.vni, [("toi di ", false), ("", true), ("@4", false), ("d9 ", false)], "toi đ di "),
            (.telex, [("toi di ", false), ("", true), ("@4", false), ("dd ", false)], "toi đ di "),
            (.vni, [("hoc ban ", true), ("@4", false), ("⌫5 ", false)], "học ban "),
            (.telex, [("hoc ban ", true), ("@4", false), ("⌫j ", false)], "học ban "),
            (.vni, [("abc dep ", true), ("g⌫⌫⌫⌫a1 ", false)], "abc dá "),
            (.telex, [("Toi la ", true), ("x⌫⌫⌫af ", false)], "Toi là "),
            (.telex, [("ban ", true), ("⌫⌫⌫⌫⌫⌫s ", false)], "s "),
            (.vni, [("Xin chao,", true), (String(repeating: "⌫", count: 12) + "to6i d9i ho5c ", false)], "tôi đi học "),
            (.vni, [("Xin chao ban, mot hai ba bon nam sau bay tam chin ", true),
                    (String(repeating: "⌫", count: 38) + "5 ", false)], "Xin chao bạn "),
            (.vni, [("hoc ⌫⌫5 ", false)], "họ "),
            (.vni, [("toi di hoc ⌫⌫⌫⌫⌫⌫⌫⌫6 ", false)], "tôi "),
        ]
        let either: [(InputMethod, String, [String])] = [
            (.vni, "hoc ban ←⌫5", ["hoc bạ ", "hoc ba5 "]),
            (.vni, "Chao ban nhe←←←←⌫5", ["Chao bạ nhe", "Chao ba5 nhe"]),
            (.vni, "di hoc\r⌫⌫5", ["di\nhọ", "di\nho5", "di họ", "di ho5"]),
        ]
        for lag in 0...6 {
            for step in [10.0, 45.0, 120.0] {
                for (method, steps, expect) in exact {
                    XCTAssertEqual(run(method, steps, lag: lag, step: step), expect, "\(steps) lag \(lag) step \(step)")
                }
                for (method, keys, ok) in either {
                    let got = run(method, [(keys, false)], lag: lag, step: step)
                    XCTAssertTrue(ok.contains(got), "\(keys.debugDescription) lag \(lag) step \(step): \(got.debugDescription)")
                }
            }
        }
    }

    /// Review 811e85c: click giữa từ rồi ⌫; chuỗi bắt đầu từ bộ đệm cũ sau ← / ⏎ / ⌫ đi thẳng; click + ⌫ có gap; ⌫ lùi qua emoji.
    /// Ra đúng hoặc đi nguyên văn — không bao giờ sửa vào chữ khác, chữ đã xoá không sống lại.
    func testChromiumStaleStartAndMidWordClick() {
        typealias Case = (InputMethod, (ChromiumField) -> Void, [String])
        let cases: [Case] = [
            (.telex, { f in f.type("xin chao ban"); f.finish(); f.finish(); f.click(at: 8); f.tick(300); f.type("⌫s") },
             ["xin chá ban", "xin chas ban"]),
            (.vni, { f in f.type("Viet Nam la"); f.finish(); f.finish(); f.click(at: 4); f.tick(300); f.type("⌫⌫e65t") },
             ["Việt Nam la", "Vie65t Nam la"]),
            (.vni, { f in f.type("toi di hoc"); f.finish(); f.finish(); f.click(at: 6); f.tick(300); f.type("⌫⌫d9i") },
             ["toi đi hoc", "toi d9i hoc"]),
            (.vni, { f in f.type("toi di hoc"); f.finish(); f.finish(); f.click(at: 4); f.tick(300); f.type("⌫5 ") },
             ["tọi di hoc", "toi5 di hoc"]),
            // (Từ 1.15.8 chữ đứng trước con trỏ được gõ tiếp — "cha" + a + a: "châ" rồi trả lại "chaa". Trang chậm thì từ mới bắt đầu ở con trỏ.)
            (.telex, { f in f.type("xin chao←aa ") }, ["xin chaa o", "xin chaâ o", "xin chaaa o"]),
            (.vni, { f in f.type("xin chao←a2 ") }, ["xin chaà o", "xin chaa2 o"]),
            (.telex, { f in f.type("hoa←oo ") }, ["hoo a", "hoô a", "hooo a"]),
            (.telex, { f in f.type("Viet Nam←aj ") }, ["Viet Nậ m", "Viet Naạ m", "Viet Naaj m"]),
            (.telex, { f in f.type("cho a\r⌫aa ") }, ["cho aâ ", "cho aaa ", "cho aa "]),
            (.telex, { f in f.type("da\r⌫⌫dd ") }, ["dđ ", "ddd ", "dd "]),
            (.telex, { f in f.type("xin chao←⌫uw ") }, ["xin chư o", "xin chuw o"]),
            (.vni, { f in f.type("toi di hoc ←⌫a1 ") }, ["toi di hóa  ", "toi di hoá  ", "toi di hoa1  "]),
            (.telex, { f in f.type("xin chao←⌫⌫w ") }, ["xin cư o", "xin cw o"]),
            (.telex, { f in f.type("xin chao\r⌫⌫⌫w ") }, ["xin chư ", "xin chw "]),
            (.vni, { f in f.type("toi di hoc "); f.finish(); f.click(at: 4); f.tick(300); f.backspace(gap: .interrupted); f.type("⌫d9 ") },
             ["tođ di hoc ", "tod9 di hoc "]),
            (.vni, { f in f.type("toi di hoc "); f.finish(); f.click(at: 7); f.tick(300); f.backspace(gap: .interrupted); f.type("a1 ") },
             ["toi diá hoc ", "toi dia1 hoc "]),
            (.telex, { f in f.type("abc←w ") }, ["abư c", "abw c"]),
            (.telex, { f in f.graphemeBackspace = true; f.type("haha "); f.idle(); f.pageSet("haha 🤦‍♂️"); f.finish(); f.idle()
                       f.type("xy⌫⌫⌫⌫aa ") }, ["hahaâ ", "hahaaa "]),
            (.vni, { f in f.graphemeBackspace = true; f.type("ban "); f.idle(); f.pageSet("ban 🏳️‍🌈"); f.finish(); f.idle()
                       f.type("xy⌫⌫⌫⌫a1 ") }, ["bána ", "bana1 ", "bán ", "baná "]),
        ]
        for (i, (method, run, ok)) in cases.enumerated() {
            for lag in 0...6 {
                for step in [10.0, 45.0, 120.0] {
                    let f = ChromiumField()
                    f.options.method = method
                    f.lag = lag
                    f.stepMS = step
                    run(f)
                    f.finish()
                    XCTAssertTrue(ok.contains(f.text), "case \(i) lag \(lag) step \(step): \(f.text.debugDescription)")
                }
            }
        }
    }

    /// Review cc5ec9b (ô web): click chỗ khác giữa từ rồi gõ tiếp; click về trước đầu chuỗi rồi ⌫; ⌫ trên chữ Unicode tổ hợp; ⌫ lùi
    /// về từ trước có ngừng tay. Ra đúng hoặc đi nguyên văn — không sửa vào chữ khác.
    func testChromiumReviewCc5ec9b() {
        typealias Case = (InputMethod, (ChromiumField) -> Void, [String])
        let cases: [Case] = [
            (.vni, { f in f.type("toi di"); f.finish(); f.idle(); f.click(at: 2); f.tick(300); f.type("a1 ") }, ["tóa i di", "toa1 i di"]),
            (.telex, { f in f.type("toi di"); f.finish(); f.idle(); f.click(at: 2); f.tick(300); f.type("as ") }, ["tóa i di", "toas i di"]),
            (.telex, { f in f.type("toi di"); f.finish(); f.idle(); f.click(at: 4); f.tick(300); f.type("vaf ") }, ["toi và di", "toi vaf di"]),
            (.vni, { f in f.type("toi di"); f.finish(); f.idle(); f.click(at: 4); f.tick(300); f.type("d9a4 ") }, ["toi đã di", "toi d9a4 di"]),
            (.vni, { f in f.pageSet("Hello world "); f.finish(); f.idle(); f.type("abc "); f.finish(); f.click(at: 5); f.type("⌫a1 ") },
             ["Hellá  world abc ", "Hella1  world abc "]),
            (.telex, { f in f.pageSet("Hello world "); f.finish(); f.idle(); f.type("abc "); f.finish(); f.click(at: 5); f.type("⌫as ") },
             ["Hellá  world abc ", "Hellas  world abc "]),
            (.vni, { f in f.pageSet("xin cha\u{300}o"); f.finish(); f.idle(); f.type("⌫⌫⌫a1o ") }, ["xin cháo ", "xin cha1o "]),
            (.telex, { f in f.type("toi di hoc ⌫"); f.finish(); f.idle(); f.type("j ") }, ["toi di học "]),
            (.vni, { f in f.type("Viet Nam ⌫⌫⌫⌫⌫⌫"); f.finish(); f.idle(); f.type("65t ") }, ["Việt "]),
            (.telex, { f in f.type("Xin chao "); f.finish(); f.idle(); f.type("ba⌫⌫⌫f ") }, ["Xin chào "]),
            (.vni, { f in f.type("Viet "); f.finish(); f.idle(); f.type("Nam⌫⌫⌫⌫⌫65t ") }, ["Việt "]),
        ]
        for (i, (method, run, ok)) in cases.enumerated() {
            for lag in 0...6 {
                for step in [10.0, 45.0, 120.0] {
                    let f = ChromiumField()
                    f.options.method = method
                    f.lag = lag
                    f.stepMS = step
                    run(f)
                    f.finish()
                    XCTAssertTrue(ok.contains(f.text), "case \(i) lag \(lag) step \(step): \(f.text.debugDescription)")
                }
            }
        }
    }

    /// Review e4867fb (ô web): trang chậm 6 phím với nhiều trạng thái mỗi phím; click trên trang bận (trang báo click sau khi xử
    /// lý xong phím trước); cửa sổ đọc lại bắt đầu giữa một emoji.
    func testChromiumReviewE4867fb() {
        for lag in 0...6 {
            for step in [10.0, 45.0, 120.0] {
                for (method, keys, expect) in [(InputMethod.telex, "toi ddirw⌫⌫ nhes ", "toi đi nhé "),
                                               (.telex, "toi Virw⌫⌫eetj nhes ", "toi Việt nhé "),
                                               (.vni, "toi d9i1o⌫⌫ nhe1 ", "toi đi nhé ")] {
                    let f = ChromiumField()
                    f.options.method = method
                    f.lag = lag
                    f.stepMS = step
                    f.type(keys)
                    f.finish()
                    XCTAssertEqual(f.text, expect, "\(keys) lag \(lag) step \(step)")
                }
                // Click được báo theo thứ tự (sau khi trang xử lý xong phím trước), phím đầu sau click có gap.
                let g = ChromiumField()
                g.options.method = .telex
                g.lag = lag
                g.stepMS = step
                g.type("toi di hoc")
                g.tick(300)
                g.caret = 3
                g.snapshot()
                g.tick(200)
                g.tick(g.stepMS)
                if !g.key({ g.session.handle(.char("s"), g, options: g.options, forceMarked: false, gap: .interrupted, web: true) }) {
                    g.insertText("s")
                }
                g.type(" ")
                g.finish()
                XCTAssertTrue(["tói  di hoc", "tois  di hoc", "tó  di hoc"].contains(g.text), "click lag \(lag) step \(step): \(g.text)")
            }
        }
        for lag in 0...2 {
            for step in [30.0, 80.0] {
                let f = ChromiumField()
                f.options.method = .telex
                f.graphemeBackspace = true
                f.pageSet("ban 😀" + String(repeating: "x", count: 47))
                f.finish()
                f.idle()
                f.lag = lag
                f.stepMS = step
                f.type(String(repeating: "⌫", count: 50) + "s ")
                f.finish()
                XCTAssertTrue(["bá ", "bas "].contains(f.text), "emoji lag \(lag) step \(step): \(f.text)")
            }
        }
    }

    /// Review a3b1690 (ô web): click bộ gõ không thấy sau lúc ngừng tay; ← rồi gõ trên trang chậm; ⏎ rồi gõ chữ giống dòng trên khi
    /// trang chậm; click được báo sau ⌫ đầu. Ra đúng hoặc đi nguyên văn — không sửa vào chữ khác.
    func testChromiumReviewA3b1690() {
        typealias Case = (InputMethod, (ChromiumField) -> Void, [String])
        func clickInOrder(_ f: ChromiumField, _ at: Int) { f.caret = at; f.snapshot(); f.tick(300) }
        let cases: [Case] = [
            (.vni, { f in f.type("toi di hoc "); f.finish(); f.idle(); clickInOrder(f, 7); f.backspace(gap: .interrupted); f.type("⌫5 ") },
             ["toi d5 hoc "]),
            (.telex, { f in f.type("xin chao ban "); f.finish(); f.idle(); clickInOrder(f, 8); f.backspace(gap: .interrupted)
                       f.type("f ") }, ["xin chaf  ban ", "xin chà  ban "]),
            (.telex, { f in f.type("toi hoc←←←va ddi ") }, ["toi va đi hoc", "toi va ddi hoc"]),
            (.telex, { f in f.type("toi\roir ") }, ["toi\rỏi ", "toi\roir "]),
            (.vni, { f in f.type("toi\roi3 ") }, ["toi\rỏi ", "toi\roi3 "]),
            (.telex, { f in f.type("toi di hocj\rcos ") }, ["toi di học\rcó ", "toi di học\rcos "]),
            (.vni, { f in f.type("nao\rnao2 ") }, ["nao\rnào ", "nao\rnao2 "]),
            (.vni, { f in f.type("hoi3\rhoi3 ") }, ["hỏi\rhỏi ", "hỏi\rhoi3 "]),
            (.vni, { f in f.type("toi di hoc "); f.finish(); f.caret = 7; f.snapshot(); f.snapshots[f.snapshots.count - 1].due = 2
                       f.tick(150); f.type("⌫⌫5 ") }, ["toi d5 hoc ", "toi dọ hoc "]),
        ]
        for (i, (method, run, ok)) in cases.enumerated() {
            for lag in 0...6 {
                for step in [10.0, 45.0, 120.0] {
                    let f = ChromiumField()
                    f.options.method = method
                    f.lag = lag
                    f.stepMS = step
                    run(f)
                    f.finish()
                    XCTAssertTrue(ok.contains(f.text), "case \(i) lag \(lag) step \(step): \(f.text.debugDescription)")
                }
            }
        }
    }

    /// Gõ chèn trước chữ có sẵn (VS Code tự đóng ngoặc / nháy): chữ có sẵn sau con trỏ trùng chữ vừa gõ mà trang chưa báo — không
    /// phải click lùi.
    func testChromiumTypingBeforeExistingText() {
        typealias Case = (InputMethod, String, Int, String, [String])
        let cases: [Case] = [
            (.vni, "oc", 0, "ho⌫a1 ", ["há oc"]), (.telex, "oc", 0, "ho⌫as ", ["há oc"]),
            (.telex, "an com", 2, "chaof gif Vieetj ", ["anchào gì Việt  com"]),
            (.telex, "\")", 0, "xin chaof", ["xin chào\")"]),
            (.telex, ")", 0, "ddi ddaau", ["đi đâu)"]),
            (.vni, "\"", 0, "Vie65t Nam d9e5p", ["Việt Nam đẹp\""]),
        ]
        for (method, pre, at, keys, ok) in cases {
            for lag in 0...6 {
                for step in [10.0, 45.0, 120.0] {
                    let f = ChromiumField()
                    f.options.method = method
                    f.pageSet(pre)
                    f.finish()
                    f.idle()
                    f.click(at: at)
                    f.finish()
                    f.idle()
                    f.lag = lag
                    f.stepMS = step
                    f.type(keys)
                    f.finish()
                    XCTAssertTrue(ok.contains(f.text), "\(pre.debugDescription) \(keys.debugDescription) lag \(lag) step \(step): \(f.text.debugDescription)")
                }
            }
        }
    }

    /// Fuzz: gõ chèn giữa chữ có sẵn (sau click) ở mọi độ chậm 0–6 — cùng kết quả như trang không chậm, chữ có sẵn không bị đụng.
    func testChromiumFuzzTypingInsideText() {
        var seed: UInt64 = 12345
        func rnd(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        let words = ["chaof", "gif", "Vieetj", "ddi", "hocj", "ddaau", "nhes", "toi", "xin", "an", "com", "tieengs", "ddepj", "ban"]
        let pres = ["an com", "\")", ")", "oc", "abc def", " xyz", "\""]
        var diverge = 0, corrupt = 0
        for _ in 0..<300 {
            let pre = pres[rnd(pres.count)]
            var at = rnd(pre.utf16.count + 1)
            // (Ngay sau một chữ cái thì chữ ấy được gõ tiếp — `CaretMoveTests`; ở đây chỉ xét chữ không bị đụng tới.)
            while at > 0, Character(UnicodeScalar(Array(pre.utf16)[at - 1])!).isLetter { at -= 1 }
            var keys = ""
            for _ in 0..<(1 + rnd(4)) { keys += words[rnd(words.count)] + (rnd(4) == 0 ? "⌫" : "") + " " }
            var results: [String] = []
            for lag in 0...6 {
                let f = ChromiumField()
                f.options.method = .telex
                f.pageSet(pre); f.finish(); f.idle(); f.click(at: at); f.finish(); f.idle()
                f.lag = lag; f.stepMS = 45
                f.type(keys); f.finish()
                results.append(f.text)
                let head = String(decoding: Array(pre.utf16)[..<at], as: UTF16.self)
                let tail = String(decoding: Array(pre.utf16)[at...], as: UTF16.self)
                if !f.text.hasPrefix(head) || !f.text.hasSuffix(tail) {
                    corrupt += 1
                    print("CORRUPT", pre.debugDescription, at, keys.debugDescription, lag, f.text.debugDescription)
                }
            }
            if Set(results).count > 1 {
                diverge += 1
                if diverge <= 5 { print("DIVERGE", pre.debugDescription, at, keys.debugDescription, results.map { $0.debugDescription }) }
            }
        }
        XCTAssertEqual(diverge, 0)
        XCTAssertEqual(corrupt, 0)
    }

    /// Fuzz: câu có ⏎ / ← / ⌫ ở mọi độ chậm 0–6, so với trang không chậm — chỉ được khác ở chỗ phím dấu đi nguyên văn (thêm chữ),
    /// không bao giờ mất chữ hay dấu rơi sai chỗ.
    func testChromiumFuzzNeverCorrupts() {
        var seed: UInt64 = 777
        func rnd(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        let words = ["chaof", "gif", "Vieetj", "ddi", "hocj", "ddaau", "nhes", "toi", "xin", "an", "com", "tieengs", "ddepj", "ban", "aa", "oo"]
        var bad = 0, total = 0, literal = 0, same = 0
        var perLag = [Int](repeating: 0, count: 7)
        for _ in 0..<400 {
            var keys = ""
            for _ in 0..<(2 + rnd(5)) {
                keys += words[rnd(words.count)]
                switch rnd(8) { case 0: keys += "⌫"; case 1: keys += "⌫⌫"; case 2: keys += "←"; case 3: keys += "\r"; default: break }
                keys += " "
            }
            // Kết quả đúng: gõ ở ô Cocoa thật (trực tiếp) — chuẩn.
            for lag in 0...6 {
                for step in [10.0, 80.0] {
                    total += 1
                    let f = ChromiumField()
                    f.options.method = .telex
                    f.lag = lag; f.stepMS = step
                    f.type(keys); f.finish()
                    let g = ChromiumField()
                    g.options.method = .telex
                    g.type(keys); g.finish()           // lag 0 nhịp 80: tham chiếu
                    if f.text != g.text {
                        if f.text.count < g.text.count {
                            bad += 1
                            if bad <= 6 { print("BAD", keys.debugDescription, lag, step, f.text.debugDescription, "ref", g.text.debugDescription) }
                        } else if f.text.count == g.text.count {
                            same += 1
                            if same <= 10 { print("SAME", keys.debugDescription, lag, step, f.text.debugDescription, "ref", g.text.debugDescription) }
                        } else { literal += 1; perLag[lag] += 1 }
                    }
                }
            }
        }
        XCTAssertEqual(bad, 0, "mất chữ")
        XCTAssertEqual(same, 0, "dấu rơi sai chỗ")
        XCTAssertEqual(perLag[0], 0)
        _ = (total, literal)
    }

    /// Click / phím tắt bộ gõ không thấy được báo muộn (macOS 27: bộ đếm click công bố mỗi 0,5 s) ở đầu một từ khi trang chậm:
    /// không bắt đầu lại chuỗi ở con trỏ cũ của bộ đệm (sửa sai chỗ).
    /// Giới hạn: trang chậm từ 2 phím và chưa báo gì sau lúc có gap thì không phân biệt được với click thật trên trang bận — từ đó
    /// đi nguyên văn (không đoán vị trí).
    func testChromiumLateGapKeepsChain() {
        for lag in 0...6 {
            for step in [10.0, 45.0, 120.0] {
                let f = ChromiumField()
                f.options.method = .vni
                f.lag = lag
                f.stepMS = step
                let keys = Array("to6i d9i ho5c ")
                for (i, k) in keys.enumerated() {
                    f.tick(f.stepMS)
                    let gap: KeyGap = i == 5 || i == 9 ? .bypassed : .none
                    if !f.key({ f.session.handle(.char(k), f, options: f.options, forceMarked: false, gap: gap, web: true) }) {
                        f.insertText(String(k))
                    }
                }
                f.finish()
                if lag <= 1 {
                    XCTAssertEqual(f.text, "tôi đi học ", "lag \(lag) step \(step)")
                } else {
                    XCTAssertTrue(["tôi đi học ", "tôi d9i học ", "tôi đi ho5c ", "tôi d9i ho5c "].contains(f.text),
                                  "lag \(lag) step \(step): \(f.text)")
                }
            }
        }
    }

    /// ⌫ ngay sau ⏎ (bộ đệm chưa có ⏎): không dựng từ theo bộ đệm cũ rồi sửa vào chữ người dùng không đụng tới.
    func testChromiumBackspaceRightAfterEnter() {
        for lag in 0...2 {
            for step in [10.0, 45.0, 120.0] {
                for (keys, expect) in [("ba\r⌫⌫a2 ", ["bà ", "ba2 "]), ("xin chao\r⌫⌫⌫a2o ", ["xin chào ", "xin cha2o "])] {
                    let f = ChromiumField()
                    f.options.method = .vni
                    f.lag = lag
                    f.stepMS = step
                    f.type(keys)
                    f.finish()
                    XCTAssertTrue(expect.contains(f.text), "\(keys.debugDescription) lag \(lag) step \(step): \(f.text)")
                }
            }
        }
    }

    /// Trang tự đổi chữ khi xử lý phím (Notion, Slack, Discord): bộ đệm cho thấy chữ khác chuỗi của bộ gõ — không coi là trang
    /// chậm, không sửa vào vị trí cũ.
    /// Giới hạn: trang vừa tự đổi chữ vừa chậm từ 2 phím trở lên thì lúc sửa, bộ đệm chưa cho thấy lần đổi chữ (chỉ có trạng
    /// thái cũ của chính chuỗi) — không phân biệt được với trang chậm.
    func testChromiumPageRewritesTextWhileTyping() {
        for lag in 0...1 {
            for step in [10.0, 45.0, 120.0] {
                let f = ChromiumField()
                f.options.method = .vni
                f.lag = lag
                f.stepMS = step
                f.autoReplace = [("->", "→")]
                f.type("abc ->d9i ho5c ")
                f.finish()
                XCTAssertEqual(f.text, "abc →đi học ", "arrow lag \(lag) step \(step)")

                let g = ChromiumField()
                g.options.method = .vni
                g.lag = lag
                g.stepMS = step
                g.autoReplace = [("- ", "")]
                g.type("- to6i d9i ho5c ")
                g.finish()
                XCTAssertEqual(g.text, "tôi đi học ", "bullet lag \(lag) step \(step)")
            }
        }
    }

    /// Trang xoá ô bằng JavaScript (không báo bộ đệm) rồi người dùng gõ tiếp: không coi đó là trang chậm (lab: mọi phím dấu biến
    /// mất vì lần sửa gửi tới vị trí cũ, ngoài văn bản).
    /// Giới hạn: trang đổi chữ mà không báo VÀ trang chậm hơn một phím ngay đó thì bộ đệm chỉ là lần đoán của Chromium trên vị trí
    /// cũ — không phân biệt được với trạng thái đúng; lần sửa đầu có thể mất, các phím sau đọc lại từ và không bỏ dấu.
    func testChromiumPageClearsFieldBetweenWords() {
        for idle in [0.1, 2.0] {
            for lag in 0...2 {
                let f = ChromiumField()
                f.options.method = .vni
                f.lag = lag
                f.type("khoi dong ")
                f.finish()
                f.jsSet("")
                f.tick(idle * 1000)
                f.type("d9a38ng ")
                f.finish()
                if lag == 0 || (idle > 1 && lag == 1) {
                    XCTAssertEqual(f.text, "đẳng ", "idle \(idle) lag \(lag)")
                } else {
                    // Tệ nhất: phím đi nguyên văn — không bao giờ xoá / sửa nhầm chữ.
                    XCTAssertTrue(["đẳng ", "dẳng ", "da38ng "].contains(f.text), "idle \(idle) lag \(lag): \(f.text)")
                }
            }
        }
    }

    /// Trang xoá trắng ô khi một từ còn đang gõ dở (không dấu cách, không ⏎), có báo hay không báo: chữ gõ tiếp là của ô trống. Tới 1.15.7 nó bị nối vào từ
    /// cũ: "cu5", xoá, "cu5" ra "cu5cu5", "xin" mất chữ x (IME Lab 51303313534).
    func testChromiumPageClearsFieldInsideAWord() {
        for before in ["cu5", "Cu5", "d9", "chao", "D9a84ng", "ba", "xin cha2o"] {
            for (keys, want) in [("cu5 ", "cụ "), ("Cu5 ", "Cụ "), ("d9i ", "đi "), ("xin cha2o ", "xin chào "), ("ba5n ", "bạn "), ("n ", "n ")] {
                for reported in [false, true] {
                    for rest in [500.0, 1300] {
                        let f = ChromiumField()
                        f.options.method = .vni
                        f.showsPlace = true
                        f.canSettle = true
                        f.type(before)
                        f.finish()
                        if reported { f.pageSet("") } else { f.jsSet("") }
                        f.tick(rest)
                        f.type(keys)
                        f.finish()
                        XCTAssertEqual(f.text, want, "\(before) | \(keys) báo \(reported) nghỉ \(rest)")
                    }
                }
            }
        }
        // Con trỏ vẫn đứng sau từ đang gõ: nghỉ bao lâu cũng gõ tiếp được nó.
        for rest in [500.0, 1300, 5000] {
            let f = ChromiumField()
            f.options.method = .vni
            f.showsPlace = true
            f.canSettle = true
            f.type("xin cu")
            f.finish()
            f.tick(rest)
            f.type("5 ")
            f.finish()
            XCTAssertEqual(f.text, "xin cụ ", "nghỉ \(rest)")
        }
    }

    /// Gõ xong một từ, bấm phím dời con trỏ (con trỏ không đi đâu, hay đi rồi về), trang tự xoá trắng ô mà Chromium không báo gì, rồi gõ tiếp. Con trỏ trên màn hình đã lùi về
    /// đầu ô: từ cũ không còn ở đó. (Bản đang làm 2026-12-24 nối vào từ cũ: "đẳng", →, xoá, "ddawngr" ra "dẳngdawngr" ở CodeMirror — IME Lab 51510763253.)
    func testChromiumPageClearsFieldAfterAnArrow() {
        for (method, before) in [(InputMethod.telex, "ddawngr"), (.telex, "chaof"), (.vni, "d9a38ng"), (.vni, "xin cu5")] {
            for moves in ["→", "→→", "←→"] {
                for rest in [200.0, 700, 1300, 3000] {
                    let next = method == .telex ? [("ddawngr ", "đẳng "), ("s ", "s "), ("ddi ", "đi ")] : [("d9a38ng ", "đẳng "), ("1 ", "1 "), ("d9i ", "đi ")]
                    for (keys, want) in next {
                        let f = ChromiumField()
                        f.options.method = method
                        f.showsPlace = true
                        f.canSettle = true
                        f.type(before)
                        f.finish()
                        f.type(moves)
                        f.finish()
                        f.tick(rest)
                        f.jsSet("")
                        f.tick(rest)
                        f.type(keys)
                        f.finish()
                        XCTAssertEqual(f.text, want, "\(before)\(moves) nghỉ \(rest), xoá, \(keys)")
                    }
                }
            }
        }
    }

    /// Ô chat tự xoá trắng khi ⏎ mà Chromium không báo: nghỉ tay rồi gõ tin kế tiếp, chữ cuối của tin đã gửi vẫn còn trong bộ đệm ngay trước con trỏ. Nối vào
    /// nó thì phím đầu mất ("á quyên" chỉ còn " quyên" — người rà độc lập tìm ra, 2026-12-23).
    func testNextMessageAfterTheChatClearedItself() {
        for (first, next, want) in [("Em d9a6y", "a1 quye6n ", "á quyên "), ("2 ca1i", "6 gio72 ", "6 giờ "), ("chao", "d9i ", "đi "), ("ok", "D9u1ng ", "Đúng "), ("la2m", "u7m ", "ưm ")] {
            for rest in [400.0, 1100, 1500, 5000] {
                for lag in 0...2 {
                    let f = ChromiumField()
                    f.options.method = .vni
                    f.canSettle = true
                    f.lag = lag
                    f.type(first)
                    f.finish()
                    f.tick(300)
                    f.send()
                    f.finish()
                    f.tick(rest)
                    f.type(next)
                    f.finish()
                    f.idle()
                    XCTAssertEqual(f.text, want, "\(first) ⏎ \(next) nghỉ \(rest) trễ \(lag)")
                }
            }
        }
    }

    /// Trang chậm, sửa giữa đoạn văn: click, ⌫⌫, gõ lại — chữ đứng sau con trỏ không bao giờ bị đè.
    func testCorrectionInsideATextOnASlowPage() {
        for lag in 0...4 {
            for step in [45.0, 60, 110, 200] {
                let f = ChromiumField()
                f.options.method = .telex
                f.canSettle = true
                f.pageSet("tôi đi học bài")
                f.tick(1300)
                f.lag = lag
                f.stepMS = step
                f.click(at: 6)
                f.tick(400)
                f.type("⌫⌫dduwngs")
                f.finish()
                f.idle()
                XCTAssertTrue(f.text.hasPrefix("tôi ") && f.text.hasSuffix(" học bài"), "trễ \(lag) nhịp \(step): \(f.text)")
            }
        }
    }

    /// Firefox báo chậm cả một từ: gõ một từ, ⌫ hết, nghỉ một chút rồi gõ từ khác. Bộ đệm lúc nghỉ mới tới trạng thái TRƯỚC khi gõ từ ấy, trông y như đã xoá xong.
    func testRetypedWordOnAVerySlowFirefoxPage() {
        for (keys, next, want) in [("khong tu72⌫⌫", "vi2 ", "khong vì "), ("nao2 but1⌫⌫⌫", "chi5 ", "nào chị "), ("xin la2m ⌫⌫⌫⌫", "gio72 ", "xin giờ ")] {
            for gecko in [false, true] {
                for lag in 0...7 {
                    for step in [90.0, 150] {
                        let f = ChromiumField()
                        f.options.method = .vni
                        f.gecko = gecko
                        f.canSettle = !gecko
                        f.lag = lag
                        f.stepMS = step
                        f.type(keys)
                        f.tick(700)
                        f.type(next)
                        f.finish()
                        f.idle()
                        XCTAssertEqual(f.text, want, "\(keys) \(next) gecko \(gecko) trễ \(lag) nhịp \(step)")
                    }
                }
            }
        }
    }

    /// Chỗ con trỏ đứng trong ô khác không nói gì về ô này. Ô chữ của VS Code báo con trỏ đứng yên một chỗ, mà bộ gõ tưởng nó có dời (so với ô gõ trước
    /// đó) nên tin từ cũ còn đó dù trang đã tự xoá ô: phím "w" đầu tin nhắn mới mất luôn (IME Lab 51323774767). Hai ô có cùng con số con trỏ thì
    /// ngược lại: từ đứng trước con trỏ ở ô mới bị coi là đã mất, phím dấu ra thô.
    func testCaretPlaceOfAnotherFieldProvesNothing() {
        for first in ["xin chafo", "ab", "a", ""] {
            for start in ["", "D"] {
                let f = ChromiumField()
                f.options.method = .telex
                f.showsPlace = true
                f.canSettle = true
                f.type(first)
                f.finish()
                f.tick(1300)
                f.moveToField(start, at: (340, 654), stays: true)
                f.jsSet("")
                f.tick(100)
                for word in ["cuj", "cuj", "toois"] {
                    f.type(word)
                    f.finish()
                    f.tick(1300)
                    f.session.reset()
                    f.jsSet("")
                    f.tick(1400)
                }
                f.type("w")
                f.finish()
                f.idle()
                XCTAssertEqual(f.text, "ư", "\(first) rồi ô có \(start)")
            }
        }
        for place in [(x: 340.0, y: 654.0), (x: 100, y: 540)] {
            for (text, key, want) in [("chào", "1", "cháo"), ("xin chào", "1", "xin cháo"), ("lớn", "2", "lờn"), ("cu", "5", "cụ")] {
                let f = ChromiumField()
                f.options.method = .vni
                f.showsPlace = true
                f.canSettle = true
                f.type("ab")
                f.finish()
                f.tick(1300)
                f.type("cdefghij".prefix(text.count - 2) + "")          // con trỏ dừng ở đúng con số ấy
                f.finish()
                f.tick(1300)
                f.moveToField(text, at: place)
                f.type(key)
                f.finish()
                f.idle()
                XCTAssertEqual(f.text, want, "\(text) + \(key) ở \(place)")
            }
        }
    }

    /// Ô được trang tự focus và điền nháp (trang chưa từng báo: bộ đệm {0,0} rỗng): lần sửa đầu chờ trang báo rồi mới sửa,
    /// không sửa chữ đầu của nháp ("Hello" + "d9" phải ra "Hellođ", không phải "đellod"). Giới hạn còn lại: trang chậm tới mức
    /// chưa báo cả phím đầu khi phím thứ ba tới (trễ 2 phím) thì bộ đệm chỉ là lần đoán, không phân biệt được với ô trống.
    func testChromiumUnreportedDraftNeverEditsWrongPlace() {
        for lag in 0...1 {
            for step in [10.0, 80.0] {
                let f = ChromiumField()
                f.units = Array("Hello ".utf16)
                f.caret = 6
                f.lag = lag
                f.stepMS = step
                f.options.method = .vni
                f.type("d9a38ng ")
                f.finish()
                XCTAssertEqual(f.text, "Hello đẳng ", "lag \(lag) step \(step)")
            }
        }
    }

    /// Ô soạn thảo thật (GPUI, Qt 6…): End bấm ở đầu ô (con trỏ {0,0}) không được để lại chế độ gạch chân — ⌫ rồi gõ dấu vẫn
    /// nạp lại từ trước con trỏ ("hoi" + r → "hỏi").
    func testNonWordKeyAtCaretZeroKeepsContinueWord() {
        let f = CustomView(blind: false)
        f.type("hoi x")
        XCTAssertEqual(f.text, "hoi x")
        f.press(.char("\u{F729}")) { f.caret = 0 }                       // Home
        f.press(.char("\u{F72B}")) { f.caret = f.units.count }           // End
        for _ in 0..<2 {
            f.press(.backspace) { f.units.remove(at: f.caret - 1); f.caret -= 1 }
        }
        f.type("r ")
        XCTAssertEqual(f.text, "hỏi ")
        // Ô soạn thảo thật: dấu cách rồi ⌫ đưa con trỏ về chỗ cũ — không bị coi là ô mù (vẫn gõ trực tiếp).
        let g = CustomView(blind: false)
        g.type("ab ")
        g.press(.backspace) { g.units.remove(at: g.caret - 1); g.caret -= 1 }
        g.type("x")
        XCTAssertEqual(g.text, "abx")
        XCTAssertNil(g.marked, "ô thật bị coi là ô mù sau dấu cách + ⌫")
    }

    /// Cờ ô mù không dính cả cửa sổ: khung terminal mù rồi sang editor thật của cùng view (Zed) — editor gõ thẳng như thường
    /// (click: InputController báo `fieldChanged`; không có click thì từ đầu tiên ô báo con trỏ khác là đủ).
    func testBlindLatchDoesNotLeakToRealField() {
        let ref = SharedGPUIView()
        ref.inEditor = true
        ref.type("xin vieejt nam ")
        for click in [true, false] {
            let v = SharedGPUIView()
            v.type("ls ")
            XCTAssertTrue(v.session.blindLatched)
            v.editor.type("xin ")                         // chữ có sẵn trong editor
            v.editor.units = Array("xin ".utf16); v.editor.caret = 4
            v.session.commit(v)
            if click { v.session.fieldChanged() }
            v.inEditor = true
            v.type("vieejt nam ")
            XCTAssertEqual(v.editor.text, "xin việt nam ", "click \(click)")
            XCTAssertEqual(v.editorMarkedCalls, 0, "click \(click)")
            XCTAssertFalse(v.session.blindLatched, "click \(click)")
        }
        XCTAssertEqual(ref.editorMarkedCalls, 0)
    }

    /// Ô chậm (bộ đệm) báo {0,0} ở phím thứ hai của ô trống: không bị coi là ô mù mãi — từ sau gõ thẳng, không gạch chân.
    func testSlowFieldAtStartIsNotBlindForever() {
        let f = LaggyField()
        f.options.method = .telex
        f.autoFlush = false
        f.type("d")
        f.type("d")
        f.flush()
        f.type("a")
        f.flush()
        f.type(" ")
        f.flush()
        f.autoFlush = true
        f.type("vieejt nam ")
        XCTAssertTrue(f.text.hasSuffix("việt nam "), f.text)
        XCTAssertFalse(f.session.blindLatched)
    }

    /// Cửa sổ Java gõ trực tiếp (JetBrains Runtime, hay JDK gốc có trợ thủ): focus sang một ô trống khác mà bộ gõ không được
    /// gắn lại. Ô báo đúng con trỏ (0): từ mới bắt đầu ở đó — không phải "ô không cho biết con trỏ" (IME Lab 44115545997:
    /// JetBrains Runtime ra "d9a38ng" nguyên văn ở ô mới, rồi soạn từng từ).
    func testReliableCursorJumpToEmptyFieldStartsNewWord() {
        let f = Field()
        f.options.method = .vni
        f.session.cursorReliable = true
        f.type("tie61ng")
        XCTAssertEqual(f.text, "tiếng")
        f.units = []                      // ô khác, trống
        f.sel = (0, 0)
        f.type("d9a38ng ca61p ")
        XCTAssertEqual(f.text, "đẳng cấp ")
        XCTAssertFalse(f.session.blindLatched)
    }

    /// Sang một ô đã có chữ, con trỏ ở cuối: gõ tiếp như thường, chữ cũ của ô giữ nguyên.
    func testReliableCursorJumpToFilledFieldKeepsItsText() {
        let f = Field()
        f.options.method = .vni
        f.session.cursorReliable = true
        f.type("tie61ng")
        f.units = Array("GET /a ".utf16)
        f.sel = (7, 0)
        f.type("d9a38ng ")
        XCTAssertEqual(f.text, "GET /a đẳng ")
    }

    /// Ô thường đã từng báo con trỏ khác 0: con trỏ về 0 giữa từ là chữ đã bị xoá thật (ứng dụng tự xoá ô) — phím kế tiếp bắt
    /// đầu từ mới ở đầu ô, có dấu như thường; không bị coi là ô mù.
    func testCursorJumpToZeroStartsNewWordInSightedField() {
        let f = Field()
        f.options.method = .vni
        f.type("tie61ng")
        f.units = []
        f.sel = (0, 0)
        f.now += 0.4
        f.type("d9a38ng ")
        XCTAssertEqual(f.text, "đẳng ")
        XCTAssertFalse(f.session.blindLatched)
        XCTAssertFalse(f.markedSeen)
    }

    // MARK: Ô chat kiểu Telegram: ứng dụng tự xử lý ⏎ trước bộ gõ rồi xoá trắng ô

    /// Nhật ký máy người dùng 2026-11-26 (Telegram): ⏎ gửi tin không tới bộ gõ, ô bị xoá trắng, bộ gõ còn giữ từ cuối của tin
    /// vừa gửi. Từ đầu của tin kế tiếp phải ra dấu ngay; gõ dở, xoá bằng ⌥⌫ rồi gõ lại ở đầu ô không được soạn bằng marked text
    /// (gạch chân).
    func testChatFieldClearedOnSendKeepsTyping() {
        for (method, first, next, want) in [
            (InputMethod.vni, "tie61ng vie65t", "d9a38ng ca61p ", "đẳng cấp "),
            (.vni, "k", "d9a38ng ca61p ", "đẳng cấp "),                 // tin một chữ: ô chưa kịp báo con trỏ khác 0
            (.vni, "ok", "a1 a2 ", "á à "),
            (.telex, "tieengs vieetj", "ddawngr caaps ", "đẳng cấp "),
            (.telex, "k", "ddawngr caaps ", "đẳng cấp "),
        ] {
            let f = Field()
            f.options.method = method
            f.type(first)
            f.units = []; f.sel = (0, 0)                  // ⏎: ứng dụng gửi tin, xoá ô — bộ gõ không thấy gì
            f.now += 0.25                                 // từ phím cuối của tin trước tới phím đầu của tin sau
            f.type(next)
            XCTAssertEqual(f.text, want, "\(method) \(first) ⏎ \(next)")
            XCTAssertFalse(f.markedSeen, "\(method) \(first): không được soạn bằng marked text")
            XCTAssertFalse(f.session.blindLatched, "\(method) \(first)")
            // Gửi tiếp, gõ dở từ đầu, xoá bằng ⌥⌫ rồi gõ lại ở đầu ô.
            f.units = []; f.sel = (0, 0)
            f.now += 0.25
            f.type(String(next.prefix(2)))
            XCTAssertFalse(f.session.handle(.other, f, options: f.options, forceMarked: false))
            f.units = []; f.sel = (0, 0)                  // ⌥⌫ xoá từ đang gõ dở
            f.type(next)
            XCTAssertEqual(f.text, want, "\(method) \(first): gõ lại sau ⌥⌫ ở đầu ô")
            XCTAssertFalse(f.markedSeen, "\(method) \(first): gõ lại ở đầu ô không được gạch chân")
        }
    }

    // MARK: Ô gõ trực tiếp báo chậm: giữ phím chờ ô báo kịp

    /// Ô vừa được gắn còn trả lời tạm {0,0} (gõ ngay lúc vừa mở Raycast / vừa chuyển ứng dụng): phím dấu tới trong lúc đó không
    /// đi nguyên văn và ô không bị coi là ô mù — phím được giữ tới khi ô trả lời thật.
    func testFieldAnsweringLateAfterAttachKeepsTones() {
        for (method, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.telex, "ddawngr caaps ", "đẳng cấp ")] {
            for every in [0.012, 0.02, 0.035] {
                let f = SlowField()
                f.options.method = method
                f.lag = 0.001
                f.blackoutUntil = 0.05
                f.type(keys, every: every)
                f.finish()
                XCTAssertEqual(f.text, want, "\(method), \(Int(every * 1000)) ms / phím")
                XCTAssertFalse(f.markedSeen, "\(method), \(Int(every * 1000)) ms / phím")
                XCTAssertFalse(f.session.blindLatched)
            }
        }
    }

    /// Như trên mà máy đang bận, ô trả lời thật muộn hơn lúc bộ gõ hết kiên nhẫn: các phím đã trả cho ô được sửa lại ngay khi nó trả lời, và ô không bị coi là ô mù.
    func testFieldAnsweringVeryLateAfterAttachIsRepaired() {
        for (method, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.telex, "ddawngr caaps ", "đẳng cấp "), (.vni, "d9a38ng", "đẳng"), (.telex, "chaof", "chào")] {
            for every in [0.05, 0.08, 0.12] {
                for blackout in [0.2, 0.35] {
                    let f = SlowField()
                    f.options.method = method
                    f.lag = 0.001
                    f.blackoutUntil = blackout
                    f.type(keys, every: every)
                    f.tick(1)
                    XCTAssertEqual(f.text, want, "\(method) \(keys), \(Int(every * 1000)) ms / phím, \(blackout)")
                    XCTAssertFalse(f.markedSeen, "\(method) \(keys), \(Int(every * 1000)) ms / phím, \(blackout)")
                }
            }
        }
    }

    /// Mọi dạng một từ có thể mang khi bộ gõ thôi theo dõi nó giữa chừng: phần đầu đã gõ thành chữ, phần còn lại nguyên văn.
    private func partials(_ raw: String, _ method: InputMethod) -> Set<String> {
        var out: Set<String> = [raw]
        let keys = Array(raw)
        for j in 1...keys.count {
            let e = Engine()
            e.options.method = method
            for k in keys[..<j] { _ = e.process(k) }
            out.insert(e.displayed + String(keys[j...]))
        }
        return out
    }

    /// Ô báo chậm hơn tốc độ gõ (bộ đệm phía ứng dụng, không phải ô web): từ nào cũng là "phần đầu đã thành chữ + phần còn lại
    /// nguyên văn" — không bao giờ sửa nhầm chỗ, mất phím, đảo thứ tự, và không soạn bằng marked text. Ô báo kịp trước phím
    /// kế tiếp thì luôn ra đúng. Lõi cũ ở đây sửa lệch một ký tự ("ca61p" ra "cáp" rồi thừa "6" cuối dòng).
    func testSlowFieldNeverCorruptsAndCatchesUp() {
        let words: [(raw: String, ideal: String)] = [
            ("d9a38ng", "đẳng"), ("ca61p", "cấp"), ("tuye65t", "tuyệt"), ("d9o61i", "đối"), ("a1", "á"), ("xin", "xin"),
            ("ngu7o7i2", "người"), ("to6i", "tôi"), ("la2", "là"), ("a2", "à"), ("ba", "ba"), ("ba2", "bà"),
        ]
        var checked = 0, exact = 0
        for lag in [0.002, 0.008, 0.02, 0.06, 0.12] {
            for every in [0.004, 0.012, 0.03, 0.08, 0.2] {
                for clearAfter in [nil, 3] as [Int?] {
                    let f = SlowField()
                    f.options.method = .vni
                    f.lag = lag
                    f.type("ok ", every: lag + 0.03)             // ô đã báo con trỏ thật trước khi gõ nhanh
                    var expect: [(raw: String, ideal: String)] = [("ok", "ok")]
                    for (i, w) in words.enumerated() {
                        if i == clearAfter {
                            f.tick(0.3)
                            f.appClears()
                            expect = []
                        }
                        f.type(w.raw + " ", every: every)
                        expect.append(w)
                    }
                    f.finish()
                    let got = f.text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
                    let note = "ô chậm \(Int(lag * 1000)) ms, gõ \(Int(every * 1000)) ms / phím\(clearAfter == nil ? "" : ", ứng dụng xoá ô"): \(f.text.debugDescription)"
                    XCTAssertFalse(f.markedSeen, "soạn bằng marked text — " + note)
                    guard got.count == expect.count + 1, got.last == "" else { XCTFail("mất / thừa từ — " + note); continue }
                    for (i, w) in expect.enumerated() {
                        checked += 1
                        if got[i] == w.ideal { exact += 1 }
                        XCTAssertTrue(partials(w.raw, .vni).contains(got[i]), "sửa nhầm chỗ ở từ \(i) (\(got[i])) — " + note)
                        if every > lag + 0.0015 { XCTAssertEqual(got[i], w.ideal, "ô báo kịp mà từ \(i) mất dấu — " + note) }
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 500)
        XCTAssertGreaterThan(exact, checked / 2)
    }

    // MARK: Ô web: xoá cả từ / cả dòng rồi gõ lại (người dùng báo: ra số thay vì ra dấu — Claude desktop, Zalo)

    private func web(_ method: InputMethod, lag: Int = 0, step: Double = 80) -> ChromiumField {
        let f = ChromiumField()
        f.options.method = method
        f.lag = lag
        f.stepMS = step
        return f
    }

    /// Trang phản hồi kịp (báo trước phím kế tiếp — Claude desktop, Zalo, Chrome bình thường): phải ra đúng. Trang chậm hơn thì
    /// từng từ hoặc ra đúng hoặc đi nguyên văn như đã gõ — không bao giờ sửa vào chữ khác.
    private func assertWeb(_ f: ChromiumField, _ expect: String, raw: String, lag: Int, _ note: String,
                           file: StaticString = #filePath, line: UInt = #line) {
        if lag == 0 {
            XCTAssertEqual(f.text, expect, note, file: file, line: line)
            return
        }
        let got = f.text.split(separator: " ", omittingEmptySubsequences: false)
        let good = expect.split(separator: " ", omittingEmptySubsequences: false)
        let plain = raw.split(separator: " ", omittingEmptySubsequences: false)
        guard got.count == good.count, good.count == plain.count else {
            XCTFail("\(note): \(f.text.debugDescription)", file: file, line: line)
            return
        }
        for (i, w) in got.enumerated() where w != good[i] && w != plain[i] {
            XCTFail("\(note): từ \(i) là \(String(w).debugDescription) trong \(f.text.debugDescription)", file: file, line: line)
        }
    }

    /// Gõ sai, ⌥⌫ xoá cả từ rồi gõ lại ngay: từ gõ lại phải ra dấu (nhật ký máy người dùng: "tuye65t" ra nguyên văn).
    func testChromiumRetypeAfterDeleteWord() {
        for lag in 0...3 {
            for step in [40.0, 80, 150] {
                let v = web(.vni, lag: lag, step: step)
                v.type("xin tuye65")
                v.deleteWord()
                v.type("tuye65t d9o61i ")
                v.finish()
                assertWeb(v, "xin tuyệt đối ", raw: "xin tuye65t d9o61i ", lag: lag, "VNI, trang chậm \(lag) phím, \(step) ms")
                let t = web(.telex, lag: lag, step: step)
                t.type("xin tuyeet")
                t.deleteWord()
                t.type("tuyeetj ddoois ")
                t.finish()
                assertWeb(t, "xin tuyệt đối ", raw: "xin tuyeetj ddoois ", lag: lag, "Telex, trang chậm \(lag) phím, \(step) ms")
            }
        }
    }

    /// Từ gõ lại bắt đầu bằng "đ" (d9 / dd): lần sửa đầu chỉ có một ký tự trước con trỏ.
    func testChromiumRetypeDWordAfterDeleteWord() {
        for lag in 0...3 {
            let v = web(.vni, lag: lag)
            v.type("ca61p d9ang")
            v.deleteWord()
            v.type("d9a38ng ca61p ")
            v.finish()
            assertWeb(v, "cấp đẳng cấp ", raw: "cấp d9a38ng ca61p ", lag: lag, "VNI, trang chậm \(lag) phím")
            let t = web(.telex, lag: lag)
            t.type("caaps ddang")
            t.deleteWord()
            t.type("ddawngr caaps ")
            t.finish()
            assertWeb(t, "cấp đẳng cấp ", raw: "cấp ddawngr caaps ", lag: lag, "Telex, trang chậm \(lag) phím")
        }
    }

    /// ⌘⌫ xoá cả dòng rồi gõ lại ngay.
    func testChromiumRetypeAfterDeleteLine() {
        for lag in 0...3 {
            let v = web(.vni, lag: lag)
            v.type("tuye65t vo72i luo6n em")
            v.deleteLine()
            v.type("d9a38ng ca61p tuye65t d9o61i ")
            v.finish()
            assertWeb(v, "đẳng cấp tuyệt đối ", raw: "d9a38ng ca61p tuye65t d9o61i ", lag: lag, "VNI, trang chậm \(lag) phím")
            let t = web(.telex, lag: lag)
            t.type("tuyeetj vowif")
            t.deleteLine()
            t.type("ddawngr caaps tuyeetj ddoois ")
            t.finish()
            assertWeb(t, "đẳng cấp tuyệt đối ", raw: "ddawngr caaps tuyeetj ddoois ", lag: lag, "Telex, trang chậm \(lag) phím")
        }
    }

    /// ⌥⌫ hai lần liền (xoá hai từ) rồi gõ lại — đúng chuỗi thao tác trong nhật ký máy người dùng.
    func testChromiumRetypeAfterTwoDeleteWords() {
        for step in [40.0, 80, 200] {
            let v = web(.vni, step: step)
            v.type("xin chao tuye65t ")
            v.deleteWord()
            v.deleteWord()
            v.type("d9a38ng ca61p tuye65t ")
            v.finish()
            XCTAssertEqual(v.text, "xin đẳng cấp tuyệt ", "VNI, \(step) ms")
            let t = web(.telex, step: step)
            t.type("xin chao tuyeetj ")
            t.deleteWord()
            t.deleteWord()
            t.type("ddawngr caaps tuyeetj ")
            t.finish()
            XCTAssertEqual(t.text, "xin đẳng cấp tuyệt ", "Telex, \(step) ms")
        }
    }

    /// Xoá rồi gõ lại nhiều lượt liền, không ngừng tay: lượt nào cũng phải ra dấu (lỗi cũ: hỏng một lần là hỏng cả tràng).
    func testChromiumRepeatedDeleteAndRetype() {
        for method in [InputMethod.vni, .telex] {
            let f = web(method)
            let keys = method == .vni ? "tuye65t d9o61i" : "tuyeetj ddoois"
            f.type("xin ")
            for _ in 0..<6 {
                f.type(keys)
                XCTAssertEqual(f.text, "xin tuyệt đối", "\(method)")
                f.deleteLine()
                f.type("xin ")
            }
        }
    }

    /// Click vào ô (bộ gõ không thấy click; sổ phím báo ở phím kế tiếp) rồi gõ: từ đầu tiên phải ra dấu.
    func testChromiumFirstWordAfterClick() {
        for gap in [KeyGap.interrupted, .bypassed] {
            for lag in 0...1 {
                let v = web(.vni, lag: lag)
                v.type("xin chao ")
                v.idle()
                v.click(at: v.caret)
                v.tick(300)
                v.type("tuye65t d9o61i ", firstGap: gap)
                v.finish()
                XCTAssertEqual(v.text, "xin chao tuyệt đối ", "VNI, \(gap), trang chậm \(lag) phím")
                let d = web(.vni, lag: lag)
                d.type("xin chao ")
                d.click(at: d.caret)
                d.tick(300)
                d.type("d9a38ng ca61p ", firstGap: gap)
                d.finish()
                XCTAssertEqual(d.text, "xin chao đẳng cấp ", "VNI đ, \(gap), trang chậm \(lag) phím")
            }
        }
    }

    /// Một từ đã bị bỏ dấu (bộ gõ không chắc vị trí): ⌥⌫ rồi gõ lại không được dính tiếp trạng thái "đi nguyên văn".
    func testChromiumDeleteWordEndsRawWord() {
        let v = web(.vni)
        v.type("xin ")
        v.jsSet("khac han ")            // trang tự đổi chữ, không báo: lần sửa kế tiếp không xác minh được
        v.type("tuye65t")
        v.deleteWord()
        v.idle()
        v.type("tuye65t ")
        v.finish()
        XCTAssertTrue(v.text.hasSuffix("tuyệt "), v.text)
    }

    /// ⌥⌫ ở ô trống (không có gì để xoá) rồi gõ.
    func testChromiumDeleteWordInEmptyField() {
        let v = web(.vni)
        v.deleteWord()
        v.type("d9a38ng tuye65t ")
        v.finish()
        XCTAssertEqual(v.text, "đẳng tuyệt ")
    }

    /// Ô mù (view tự vẽ không cho biết con trỏ): từ đầu tiên lộ ra là ô mù đi nguyên văn phần còn lại, các từ sau gạch chân
    /// (không đi nguyên văn mãi).
    func testBlindViewWithoutPermissionFallsBackToMarked() {
        let f = CustomView(blind: true)
        f.options.method = .vni
        f.type("d9a82ng tie61ng vie65t ")
        XCTAssertTrue(f.text.hasSuffix("tiếng việt "), f.text)
        XCTAssertTrue(f.session.blindLatched)
    }

    /// GTK (CherryTree…) và winit (egui, iced, Alacritty): từ đang gạch chân được chốt cùng chữ của phím kết thúc từ trong một lần
    /// chèn; ⏎ ngay sau từ vẫn có tác dụng (winit: gỡ marked text để không bị nuốt).
    func testGtkAndWinitKeepWordAndTerminator() {
        for winit in [false, true] {
            let f = ToolkitField(winit: winit)
            f.type("vieejt nam, ddaij hocj.\nxong ")
            XCTAssertEqual(f.text, "việt nam, đại học.\nxong ", winit ? "winit" : "GTK")
            let g = ToolkitField(winit: winit)
            g.options.method = .vni
            g.type("vie65t\nd9a82ng ")
            XCTAssertEqual(g.text, "việt\nđằng ", winit ? "winit" : "GTK")
        }
    }

    /// RustCord (egui trên winit): người dùng báo 2026-12-07 — gõ "đẳng cấp" ra "938 c", chữ "c" còn bôi nền. Bộ gõ tin câu
    /// trả lời "ô không còn marked text" (luôn như vậy ở view của winit) nên bỏ từ đang soạn ở phím thứ hai của mọi từ.
    /// Dorion (Discord trong WebKit, ô soạn thảo Slate): người dùng báo từ đầu tiên của tin ra "d9ẳng", và gõ "đẳng", ⌘⌫ rồi gõ
    /// lại thì ra "d9a38ng". Ô rỗng báo con trỏ ở 1 và chữ đầu tiên không làm con trỏ "nhích".
    func testSlateLikeFieldFirstWord() {
        let f = SlateLikeField()
        f.options.method = .vni
        f.type("d9a38ng ca61p ")
        XCTAssertEqual(f.text, "đẳng cấp ")
        f.deleteLine()
        f.type("d9a38ng")
        XCTAssertEqual(f.text, "đẳng")
        f.deleteLine()
        f.type("d9a38ng tuye65t d9o61i")
        XCTAssertEqual(f.text, "đẳng tuyệt đối")
    }

    /// Dorion (nhật ký máy người dùng 2026-12-16): chọn kênh rồi gõ ngay — ký tự đầu đi thẳng vào trang trước khi WebKit gắn
    /// bộ gõ vào ô, bộ gõ thấy phím thứ hai là phím đầu tiên. "d9a38ng" ra "d9ẳng". Bộ gõ gõ tiếp vào chữ cái đứng ngay trước
    /// con trỏ.
    func testFirstLetterTypedBeforeLateAttach() {
        let rows: [(InputMethod, String, String, String)] = [
            (.vni, "d", "9a38ng ca61p ", "đẳng cấp "), (.telex, "d", "dawngr caaps ", "đẳng cấp "),
            (.vni, "t", "ie61ng vie65t ", "tiếng việt "), (.telex, "q", "uas ", "quá "), (.vni, "a", "1 ", "á "),
            (.vni, "x", "in cha2o ", "xin chào "), (.vni, "D", "9a5i ", "Đại "), (.vni, "to", "6i ", "tôi "),
        ]
        for (method, raw, keys, expect) in rows {
            for gap in [0.04, 0.12, 0.3] {
                let f = SlateLikeField()
                f.options.method = method
                f.typedBeforeAttach(raw)
                f.type(keys, gap: gap)
                XCTAssertEqual(f.text, expect, "\(raw)+\(keys.debugDescription) \(method) \(gap)")
            }
        }
    }

    /// Ô vừa được focus mà trước con trỏ đã có chữ: từ 1.15.8 phím đầu tiên gõ tiếp từ đó, dù nó có từ bao giờ.
    func testExistingWordGoesOnAfterAttach() {
        func after(_ existing: String, _ keys: String, method: InputMethod = .vni) -> String {
            let f = SlateLikeField()
            f.options.method = method
            f.typedBeforeAttach(existing)
            f.type(keys)
            return f.text
        }
        XCTAssertEqual(after("xin chao", "2 "), "xin chào ")
        XCTAssertEqual(after("xin đa", "3 "), "xin đả ")
        XCTAssertEqual(after("a1", "b2 "), "a1b2 ", "có chữ số")
        XCTAssertEqual(after("xin ", "d9i "), "xin đi ", "trước con trỏ là dấu cách: từ mới như thường")
        XCTAssertEqual(after("", "d9i "), "đi ", "ô rỗng")
        XCTAssertEqual(after("ban", " a1 "), "ban á ", "phím đầu là dấu cách: không đụng từ có sẵn")
        XCTAssertEqual(after("comment", "s ", method: .telex), "comments ", "từ tiếng Anh dài")
        // Phím thứ hai trở đi không đọc lại nữa.
        let f = SlateLikeField()
        f.options.method = .vni
        f.typedBeforeAttach("xin ")
        f.type("d9i ")
        f.clearedByPage()
        f.typedBeforeAttach("o", resumes: false)
        f.type("6 ")
        XCTAssertEqual(f.text, "o6 ")
    }

    func testSlateLikeFieldFastAndTelex() {
        for gap in [0.03, 0.12, 0.4] {
            let f = SlateLikeField()
            f.options.method = .vni
            f.type("d9a38ng", gap: gap)
            XCTAssertEqual(f.text, "đẳng", "nhịp \(gap)")
            let t = SlateLikeField()
            t.options.method = .telex
            t.type("ddawngr caaps", gap: gap)
            XCTAssertEqual(t.text, "đẳng cấp", "nhịp \(gap)")
        }
    }

    /// Ô tự xoá chữ (trang xoá bằng JavaScript) lúc bộ gõ còn nhớ một từ, rồi người dùng đổi VNI → Telex: từ gõ sau đó bắt đầu
    /// bằng một lần đọc lại ô — phải gõ theo Telex, không theo kiểu gõ của từ cũ.
    func testSlateLikeFieldOptionsAfterFieldClearedItself() {
        let f = SlateLikeField()
        f.options.method = .vni
        f.type("d9a38ng")
        XCTAssertEqual(f.text, "đẳng")
        f.clearedByPage()
        f.options.method = .telex
        f.now += 1.2
        f.type("ddawngr caaps")
        XCTAssertEqual(f.text, "đẳng cấp")
    }

    /// Xoá lùi hết chữ (ký tự giữ chỗ trở lại) rồi gõ tiếp.
    func testSlateLikeFieldBackspaceToEmpty() {
        let f = SlateLikeField()
        f.options.method = .vni
        f.type("d9\u{8}d9a38ng")
        XCTAssertEqual(f.text, "đẳng")
        let g = SlateLikeField()
        g.options.method = .vni
        g.type("vie65t\u{8}\u{8}\u{8}\u{8}tie61ng ")
        XCTAssertEqual(g.text, "tiếng ")
    }

    func testEguiOnWinitUserReport() {
        let old = EguiField(trust: true, rawPlain: true)
        old.type("d9a38ng c")
        XCTAssertEqual(old.text, "938 c", "mô hình phải ra đúng thứ người dùng thấy với cách cũ")
        XCTAssertEqual(old.selection, "c")

        let f = EguiField()
        f.type("d9a38ng c")
        XCTAssertEqual(f.text, "đẳng c")
        f.type("a61p")
        XCTAssertEqual(f.text, "đẳng cấp")
        XCTAssertEqual(f.selection, "cấp", "từ đang soạn là một vùng chọn của egui")
        f.type("\n")
        XCTAssertEqual(f.text, "đẳng cấp\n")
    }

    func testEguiOnWinitWords() {
        for (keys, expect) in [("Vie65t Nam, d9a5i ho5c d9a38ng ", "Việt Nam, đại học đẳng "),
                               ("d9a38ng, vie65t.", "đẳng, việt."),
                               ("HD9 d9c ND9-CP Ba81c Ka5n i18n ", "HĐ đc NĐ-CP Bắc Kạn i18n "),
                               ("tie61ng⌫⌫⌫e65t ", "tiệt "),
                               ("ab ←x ", "abx  "),
                               ("vie65t\nnam ", "việt\nnam ")] {
            let f = EguiField()
            f.type(keys)
            XCTAssertEqual(f.text, expect, keys)
        }
        let t = EguiField()
        t.options.method = .telex
        t.type("ddawngr caaps tuyeetj ddoois ")
        XCTAssertEqual(t.text, "đẳng cấp tuyệt đối ")
        // Gõ dồn: mọi phím của một từ và dấu cách tới cùng một khung hình.
        let burst = EguiField()
        burst.sameFrame { burst.type("d9a38ng ca61p ") }
        XCTAssertEqual(burst.text, "đẳng cấp ")
    }

    /// Gõ dồn vào một khung hình (ứng dụng khựng một nhịp): egui xử lý sự kiện của bộ gõ trước chữ của phím đi thẳng — dấu cách
    /// đi thẳng sau "Nam," bị xếp sau phần đang soạn của từ kế tiếp và đè mất nó (IME Lab 47788049133). Chữ nào cũng đi bằng
    /// lần chốt của bộ gõ thì vào ô đúng thứ tự gõ.
    func testEguiOnWinitBurstKeepsOrder() {
        let old = EguiField(rawPlain: true)
        old.type("Vie65t Nam")
        old.sameFrame { old.type(", d9a5i") }
        old.type(" ho5c ")
        XCTAssertEqual(old.text, "Việt Nam, học ", "mô hình phải ra đúng thứ lab thấy khi dấu cách đi thẳng")

        let f = EguiField()
        f.type("Vie65t Nam")
        f.sameFrame { f.type(", d9a5i") }
        f.type(" ho5c ")
        XCTAssertEqual(f.text, "Việt Nam, đại học ")
        let g = EguiField()
        g.sameFrame { g.type("Vie65t Nam, d9a5i ho5c 123 d9a38ng. ") }
        XCTAssertEqual(g.text, "Việt Nam, đại học 123 đẳng. ")
        let h = EguiField()
        h.type("a1, b2. 3 + 4 = 7! xin cha2o ")
        XCTAssertEqual(h.text, "á, b2. 3 + 4 = 7! xin chào ")
    }

    /// ⌫ xoá hết từ đang soạn: egui giữ chữ cuối lại như một vùng chọn (marked text rỗng không xoá gì) — chữ gõ kế tiếp, dấu
    /// cách hay ⌫ lần nữa đều thay / xoá đúng vùng đó.
    func testEguiOnWinitBackspaceToEmpty() {
        for (keys, expect) in [("xin ca⌫⌫vie65t ", "xin việt "), ("xin ca⌫⌫ vie65t ", "xin  việt "), ("xin ca⌫⌫⌫⌫", "xin")] {
            let f = EguiField()
            f.type(keys)
            XCTAssertEqual(f.text, expect, keys)
        }
    }

    /// Phím tắt có ⌘ tới lúc view còn đang soạn thì winit không chuyển cho ứng dụng. `InputController` chốt từ ngay khi ⌘ / ⌃ /
    /// ⌥ được nhấn (flagsChanged), và lần chốt ngoài lúc xử lý phím phải gỡ marked text — không thì phím kế tiếp bị nuốt.
    func testEguiOnWinitShortcutAfterComposingWord() {
        let swallowed = EguiField()
        swallowed.type("vie65t⌘⌫xyz ")
        XCTAssertEqual(swallowed.text, "việxyz ", "không chốt trước: ⌘A bị nuốt (IME Lab 47781268540)")

        let f = EguiField()
        f.type("vie65t")
        f.commitOutsideKey()            // ⌘ vừa được nhấn
        XCTAssertEqual(f.text, "việt")
        XCTAssertEqual(f.selection, "")
        f.type("⌘⌫xyz ")
        XCTAssertEqual(f.text, "xyz ")
    }

    /// Ngừng gõ một lúc: từ được chốt (`InputController.scheduleIdleCommit`), mũi tên / ⌫ sau đó tới ứng dụng như thường.
    func testEguiOnWinitKeysAfterIdleCommit() {
        let now = EguiField()
        now.type("vie65t←x ")
        XCTAssertEqual(now.text, "việtx ", "mũi tên ngay sau từ đang soạn: egui bỏ phím đó, từ vẫn được chốt đúng")

        let f = EguiField()
        f.type("vie65t")
        f.commitOutsideKey()
        f.type("←x ")
        XCTAssertEqual(f.text, "việx t")
        let g = EguiField()
        g.type("xin vie65t")
        g.commitOutsideKey()
        g.type("⌫⌫a ")
        XCTAssertEqual(g.text, "xin via ")
    }

    /// Click sang chỗ khác lúc đang soạn dở một từ rồi gõ tiếp: click không tới bộ gõ, sổ phím báo có click — bộ gõ chốt từ
    /// cũ trước (egui bỏ lần chốt vì con trỏ đã dời), không dựng lại nó ở chỗ mới.
    func testEguiOnWinitClickWhileComposing() {
        let blind = EguiField()
        blind.type("xin chao")
        blind.click(at: 0)
        blind.type("d9i ")
        XCTAssertEqual(blind.text, "chaod9i xin chao", "không biết có click: dựng lại từ ở chỗ mới (IME Lab 47785162034)")

        let f = EguiField()
        f.type("xin chao")
        f.click(at: 0)
        f.typeAfterUnseenClick("d9i ")
        XCTAssertEqual(f.text, "đi xin chao")
        // Báo nhầm (không có click nào): từ cũ được chốt tại chỗ, không mất chữ nào.
        let g = EguiField()
        g.type("xin chao")
        g.typeAfterUnseenClick("d9i ")
        XCTAssertEqual(g.text, "xin chaođi ")
    }

    func testQt5StyleFieldNeverInsertsMidWord() {
        for c in ["awesome", "how", "hello"] {
            let f = Qt5Field()
            f.type(c + " ")
            XCTAssertEqual(f.text, c + " ", c)
        }
        // Ô không cho biết con trỏ mà không được nhận ra trước (Qt 5 được nhận ra theo bộ công cụ), chưa có quyền gửi phím:
        // không bao giờ chèn chữ rác giữa từ; từ lộ ra là ô mù xong thì gõ bằng gạch chân.
        let g = Qt5Field()
        g.options.method = .vni
        g.type("ab vie65t ")
        XCTAssertEqual(g.text, "ab việt ")
    }

    /// Ứng dụng tự chốt phần gạch chân giữa từ: gõ tiếp là từ mới, không dựng lại cả từ ở chỗ mới (thành chữ đôi "việviệt").
    func testMarkedTextEndedByAppStartsNewWord() {
        let f = ComposingField()
        f.options.method = .vni
        f.type("vie65")
        XCTAssertEqual(f.text, "việ")
        f.appCommits()
        f.type("t ")
        XCTAssertEqual(f.text, "việt ")

        // Click sang chỗ khác (ứng dụng tự chốt rồi dời con trỏ về đầu dòng).
        let g = ComposingField()
        g.options.method = .vni
        g.type("to6i ")
        g.type("vie6")
        g.appCommits(caretAt: 0)
        g.type("a1 ")
        XCTAssertEqual(g.text, "á tôi viê")

        // Bình thường (ứng dụng không tự chốt): vẫn gõ đúng cả câu, kể cả xoá lùi trong từ.
        let h = ComposingField()
        h.options.method = .vni
        h.type("Vie65t Nam d9a38ng ")
        XCTAssertEqual(h.text, "Việt Nam đẳng ")
    }

    func testMarkedAppKeepsWholeWordForBackspaceFixes() {
        let cases: [(InputMethod, String, String)] = [
            (.telex, "anht<f", "ành"), (.telex, "tooss<f", "tồ"), (.telex, "hocx<j", "học"),
            (.telex, "hocf<j", "học"), (.telex, "demw<<tej", "dệt"), (.telex, "tooss<s", "tố"),
            (.telex, "shoq<w", "show"), (.telex, "knoq<w", "know"),
            (.vni, "anht<2", "ành"), (.vni, "to611<2", "tồ"),
        ]
        for (method, keys, expect) in cases {
            let t = Terminal()
            t.earlyCommit = false
            t.options.method = method
            for k in keys { if k == "<" { t.backspace() } else { t.type(String(k)) } }
            XCTAssertEqual(t.screen, expect, "\(method) \(keys)")
        }
    }

    /// Terminal gạch chân: từ đã chốt (không phải tiếng Việt), ⌫ rồi gõ tiếp vẫn là chữ thường, không biến đổi
    /// giữa từ; xoá hết từ đã chốt thì từ gõ sau đó lại có dấu.
    func testTerminalLiteralWordBackspace() {
        let t = Terminal()
        t.type("shoq")
        t.backspace()
        t.type("w ")
        XCTAssertEqual(t.screen, "show ")
        let u = Terminal()
        u.type("ls")
        u.backspace()
        u.backspace()
        u.type("vieets ")
        XCTAssertEqual(u.shell, "viết ")
    }

    func testTerminalBackspace() {
        let t = Terminal()
        t.type("tooi")
        XCTAssertEqual(t.shell, "t")
        XCTAssertEqual(t.screen, "tôi")
        t.backspace()                     // xoá trong phần gạch chân
        XCTAssertEqual(t.screen, "tô")
        t.type("s")
        XCTAssertEqual(t.screen, "tố")
        t.backspace()
        XCTAssertEqual(t.screen, "t")
        XCTAssertEqual(t.marked, "")
        t.backspace()                     // "t" đã ở shell: terminal tự xoá
        XCTAssertEqual(t.screen, "")
        t.type("ddi ")
        XCTAssertEqual(t.shell, "đi ")

        // Xoá phụ âm đầu đã gửi rồi gõ tiếp
        let u = Terminal()
        u.type("thx")
        XCTAssertEqual(u.shell, "thx")
        let v = Terminal()
        v.type("tr")
        v.backspace()
        v.type("hoaf")
        XCTAssertEqual(v.shell, "th")
        XCTAssertEqual(v.screen, "thòa")

        // Từ đã chốt (không phải tiếng Việt), xoá lùi rồi gõ tiếp: không ghi sai chỗ
        let w = Terminal()
        w.type("dock")
        XCTAssertEqual(w.shell, "dock")
        w.backspace()
        w.type("s ")
        XCTAssertEqual(w.shell, "docs ")
    }

    /// Click chuột / mất focus: chỉ chốt phần đang gạch chân, không gửi lại phần đã tới shell.
    func testTerminalCommit() {
        let t = Terminal()
        t.type("nguowif")
        t.session.commit(t)
        XCTAssertEqual(t.shell, "người")
        XCTAssertEqual(t.marked, "")
        t.type("ls")
        t.session.commit(t)
        XCTAssertEqual(t.shell, "ngườils")
    }

    // MARK: - Chế độ terminal (không gạch chân)

    func testTerminalModeVietnamese() {
        for style in TerminalStyle.allCases.filter { $0 != .before && $0 != .steps } where style != .lastInsert && style != .window {
            let telex = Shell()
            telex.style = style
            telex.type("Tooi yeeu tieengs Vieetj, ddepj lawms! Nguowif, Ddaof, quys, gif, ww, text, windows.")
            XCTAssertEqual(telex.text, "Tôi yêu tiếng Việt, đẹp lắm! Người, Đào, quý, gì, w, text, windows.", "\(style)")

            let vni = Shell()
            vni.style = style
            vni.options.method = .vni
            vni.type("To6i ye6u tie61ng Vie65t, d9e5p la81m! git commit -m \"Su73a lo64i\" ls -la")
            XCTAssertEqual(vni.text, "Tôi yêu tiếng Việt, đẹp lắm! git commit -m \"Sửa lỗi\" ls -la", "\(style)")
        }
    }

    /// Issue #2: mọi phím tới shell ngay khi gõ (gợi ý của fish hiện ngay), Ctrl+E không bị giữ lại.
    func testTerminalModeKeysReachShellImmediately() {
        let t = Shell()
        t.options.method = .vni
        for (i, k) in "./suo".enumerated() {
            t.type(String(k))
            XCTAssertEqual(t.text, String(Array("./suo")[0...i]))
        }
        XCTAssertFalse(t.other(), "Ctrl+E phải tới shell")
        t.type("x")
        XCTAssertEqual(t.text, "./suox")
    }

    /// Mỗi lần sửa là một lần ghi: xoá và chữ mới tới shell cùng lúc (shell vẽ lại một lần, không nháy).
    func testTerminalModeEditsAreSingleWrites() {
        let t = Shell()
        t.type("tieengs Vieetj nguowif")
        let edits = t.writes.filter { $0.contains("\u{7f}") }
        XCTAssertFalse(edits.isEmpty)
        for w in edits {
            XCTAssertFalse(w.hasSuffix("\u{7f}"), "sửa phải kèm chữ mới trong cùng lần ghi: \(w.debugDescription)")
            XCTAssertNotEqual(w.unicodeScalars.first, "\u{7f}", "kiểu inline mở đầu bằng ký tự thường: \(w.debugDescription)")
        }
    }

    func testTerminalModeBackspace() {
        let t = Shell()
        t.options.method = .vni
        t.type("tie61ng")
        XCTAssertEqual(t.text, "tiếng")
        t.backspace(); t.backspace(); t.backspace()
        XCTAssertEqual(t.text, "ti")
        t.type("e65t ")
        XCTAssertEqual(t.text, "tiệt ")

        // Xoá hết rồi gõ lại
        let u = Shell()
        u.type("dd")
        u.backspace()
        XCTAssertEqual(u.text, "")
        u.type("ddi")
        XCTAssertEqual(u.text, "đi")
    }

    /// Rex/Muxy: giữ Backspace, phím lặp không qua bộ gõ — sau đó không được xoá theo từ cũ.
    func testTerminalHeldBackspaceRepeatsBypass() {
        let t = Shell()
        t.options.method = .vni
        t.typeRex("tie61ng")
        XCTAssertEqual(t.text, "tiếng")
        t.backspaceRex()                  // bộ gõ thấy lần đầu
        t.heldBackspaceRepeats(2)         // 2 lần lặp đi thẳng
        XCTAssertEqual(t.text, "ti")
        t.typeRex("e65t ")
        XCTAssertEqual(t.text, "tiệt ")

        // Backspace một lần rồi gõ dấu ngay (không kịp lặp): vẫn sửa đúng từ đang gõ
        let u = Shell()
        u.options.method = .vni
        u.typeRex("tien")
        u.backspaceRex()
        u.typeRex("6")
        XCTAssertEqual(u.text, "tiê")
    }

    /// Ghostty (kiểu .deferred): giữ phím bằng marked text rỗng rồi gửi xoá + chữ mới sau keyDown.
    func testTerminalModeDeferred() {
        for now in [true, false] {
            let t = Shell()
            t.style = .deferred
            t.options.method = .vni
            t.runScheduledNow = now
            t.type("To6i ye6u tie61ng Vie65t, d9e5p la81m! ls -la ./suo")
            t.runLater()
            XCTAssertEqual(t.text, "Tôi yêu tiếng Việt, đẹp lắm! ls -la ./suo", "chạy ngay=\(now)")
            XCTAssertGreaterThan(t.invisibleMarks, 0)
        }
        // Phím sau tới trước khi lần sửa trước kịp gửi: lần sửa vẫn tới shell trước phím đó.
        let u = Shell()
        u.style = .deferred
        u.options.method = .vni
        u.runScheduledNow = false
        u.type("tie6")
        XCTAssertEqual(u.text, "tie")       // chưa gửi
        u.type("n")
        XCTAssertEqual(u.text, "tiên")
        u.runLater()                        // lần gửi cũ đến muộn: không gửi lại
        XCTAssertEqual(u.text, "tiên")
    }

    /// Ghostty: lần sửa tới lúc Ghostty còn trong keyDown của chính phím đó thì bị bỏ (IME Lab: mất ~4% lần sửa khi
    /// gửi ngay). Gửi trễ `deferDelay` thì luôn tới, kể cả khi Ghostty ra khỏi keyDown chậm vài mili giây.
    func testGhosttyDeferredSendWaitsForKeyDownToEnd() {
        let words = "Vie65t Nam, to6i ye6u tie61ng Vie65t d9a5i ho5c."
        let expect = "Việt Nam, tôi yêu tiếng Việt đại học."
        for tail in [0.0002, 0.001, 0.004] {
            let g = GhosttySim()
            g.options.method = .vni
            g.keyDownTail = tail
            g.type(words)
            XCTAssertEqual(g.text, expect, "Ghostty ra khỏi keyDown sau \(tail * 1000) ms")
            XCTAssertEqual(g.mark, "")
        }
        // Gửi ngay như bản cũ: mô phỏng tái hiện đúng lỗi đã thấy ở IME Lab.
        let saved = Session.deferDelay
        defer { Session.deferDelay = saved }
        Session.deferDelay = 0
        let g = GhosttySim()
        g.options.method = .vni
        g.keyDownTail = 0.0002
        g.type(words)
        XCTAssertNotEqual(g.text, expect)
    }

    /// Ghostty, gõ rất nhanh (phím sau tới trước khi lần sửa kịp gửi): lần sửa đi cùng phím sau, đúng thứ tự.
    func testGhosttyDeferredFastTyping() {
        for method in [InputMethod.vni, .telex] {
            let g = GhosttySim()
            g.options.method = method
            g.keyDownTail = 0.0005
            g.type(method == .vni ? "Vie65t Nam, to6i ye6u tie61ng Vie65t d9a5i ho5c."
                                  : "Vieetj Nam, tooi yeeu tieengs Vieetj ddaij hocj.", gap: 0.001)
            g.wait(0.1)
            XCTAssertEqual(g.text, "Việt Nam, tôi yêu tiếng Việt đại học.", "\(method)")
            XCTAssertEqual(g.mark, "")
        }
    }

    /// Ghostty bỏ insertText ngoài keyDown khi không có sự kiện nào đang xử lý: marked text rỗng còn nguyên thì gửi
    /// lại; bỏ cả 3 lần thì phím kế tiếp mang lần sửa tới (lúc đó Ghostty ghi nguyên văn).
    func testGhosttyDeferredResendWhenDropped() {
        let g = GhosttySim()
        g.options.method = .vni
        g.type("tie")
        g.dropOutside = 1
        g.press(.char("6"), gap: 0.1)
        XCTAssertEqual(g.text, "tiê")
        XCTAssertEqual(g.mark, "")
        g.dropOutside = 10
        g.press(.char("1"), gap: 0.2)
        XCTAssertEqual(g.text, "tiê")
        XCTAssertEqual(g.mark, "\u{200B}")
        g.dropOutside = 0
        g.type("ng")
        XCTAssertEqual(g.text, "tiếng")
        XCTAssertEqual(g.mark, "")
    }

    /// Ghostty: Ctrl+E, ↑, Enter sau chữ có dấu (gõ bình thường) tới shell, không bị nuốt.
    func testGhosttyDeferredControlKeysPass() {
        let g = GhosttySim()
        g.options.method = .vni
        g.type("./suo")
        g.press(.ctrlE)
        g.type(" tie6")
        g.press(.ctrlE)
        g.press(.up)
        g.press(.enter)
        XCTAssertEqual(g.text, "./suo tiê")
        XCTAssertEqual(g.controls, ["\u{05}", "\u{05}", "\u{1b}[A", "\r"])
    }

    /// Bảng mã Unicode tổ hợp: terminal vẫn nhận chữ dựng sẵn (shell xoá cả chữ lẫn dấu bằng một DEL, xoá theo
    /// code point sẽ xoá lố ra ngoài từ).
    func testTerminalModeCombiningCharsetUsesPrecomposed() {
        for style in TerminalStyle.allCases.filter { $0 != .before && $0 != .steps } where style != .lastInsert && style != .window {
            let t = Shell()
            t.style = style
            t.options.charset = .unicodeCombining
            t.line = Array("echo X ")
            t.type("asa ass tiesnge pass ")
            t.runLater()
            XCTAssertEqual(t.text, "echo X ấ as tiếng pas ", "\(style)")   // Telex: ss huỷ dấu
            XCTAssertTrue(t.writes.allSatisfy { !$0.unicodeScalars.contains { (0x300...0x323).contains($0.value) } })
        }
    }

    /// Phím đặc biệt (mũi tên, Ctrl+…) giữa từ: bộ gõ thôi theo dõi từ, không xoá nhầm chữ của shell.
    func testTerminalModeNeverDeletesShellText() {
        let t = Shell()
        t.line = Array("echo ")
        t.type("vie")
        _ = t.other()                 // vd. Ctrl+A rồi Ctrl+E, shell đổi chỗ con trỏ
        t.type("6")
        XCTAssertEqual(t.text, "echo vie6")
    }
    // MARK: - Terminal: phím terminal tự xử lý, không qua bộ gõ

    /// iTerm2: mũi tên không qua bộ gõ. Gõ "tie", ←, "6": không được xoá nhầm (chữ "e" sau con trỏ còn đó).
    func testTerminalGuardArrowBypass() {
        let t = ScreenTerminal()
        t.type("tie")
        t.bypassLeft()
        t.type("6")
        XCTAssertEqual(t.line, "ti6e")
    }

    /// Terminal.app: Backspace không qua bộ gõ. Gõ "tie61ng", xoá 3 lần, gõ tiếp "e65t ": đọc lại từ trên màn hình.
    func testTerminalGuardBackspaceBypass() {
        let t = ScreenTerminal()
        t.type("tie61ng")
        XCTAssertEqual(t.line, "tiếng")
        t.bypassBackspace(); t.bypassBackspace(); t.bypassBackspace()
        t.type("e65t ")
        XCTAssertEqual(t.line, "tiệt ")
    }

    /// Ctrl+A không qua bộ gõ: con trỏ về đầu dòng, phím dấu tiếp theo không xoá chữ phía sau.
    func testTerminalGuardLineStartBypass() {
        let t = ScreenTerminal()
        t.type("tie")
        t.bypassLineStart()
        t.type("6")
        XCTAssertEqual(t.line, "6tie")
    }

    /// Terminal.app: ⌫ không qua bộ gõ; gõ tiếp liền tay (sổ phím chưa chắc: "chưa biết" ở mọi phím sau đó). Màn hình cho
    /// thấy đúng từ nằm trước con trỏ thì vẫn thêm dấu được — không phải chờ dừng tay.
    func testTerminalScreenConfirmsWordWhenUnsure() {
        let t = ScreenTerminal()
        t.type("tie61ng", ms: 45)
        XCTAssertEqual(t.line, "tiếng")
        t.bypassBackspace(); t.bypassBackspace(); t.bypassBackspace()
        t.type("e", ms: 45, gap: .unsure)                  // phím đầu sau ⌫: có phím chưa thấy mới
        t.type("65t ", ms: 45, gap: .unsureSteady)         // không có gì mới kể từ phím trước
        XCTAssertEqual(t.line, "tiệt ")
        // Mũi tên trái (không qua bộ gõ) rồi gõ liền: màn hình không khớp → bỏ từ, không xoá gì.
        let u = ScreenTerminal()
        u.type("tie", ms: 45)
        u.bypassLeft()
        u.type("6", ms: 45, gap: .unsure)
        XCTAssertEqual(u.line, "ti6e")
        // ← chưa được shell in lại (màn hình còn cũ, vẫn "khớp"): phím ngay sau đó có phím chưa thấy mới → không tin màn
        // hình, không xoá gì (DEL sẽ rơi vào chỗ con trỏ mới).
        let v = ScreenTerminal()
        v.type("tie", ms: 45)
        v.bypassLeftNotEchoed()
        v.type("6", ms: 2, echoes: false, gap: .unsure)
        v.echo()
        XCTAssertEqual(v.line, "ti6e")
    }

    /// iTerm2 / Terminal.app: ứng dụng treo rồi các phím tới dồn (shell chưa kịp in lại phím nào): sổ phím "chưa biết"
    /// cho tới phím cuối — màn hình lệch chỉ vì chưa in kịp, không được bỏ từ; phím cuối (sạch) sửa cả từ một lần.
    func testTerminalScreenLagDuringStallBurst() {
        let t = ScreenTerminal()
        t.type("Vi", ms: 120)
        t.type("e6", ms: 0.3, echoes: false, gap: .unsure)
        t.type("5", ms: 0.3, echoes: false, gap: .unsure)
        t.type("t", ms: 0.3, echoes: false, gap: .none)
        t.echo()
        t.type(" Nam", ms: 120)
        XCTAssertEqual(t.line, "Việt Nam")
    }

    /// Ghostty: Enter / Ctrl+E bấm khi lần sửa dấu còn chờ (vài ms sau phím dấu): gửi kèm lần sửa trong một lần ghi —
    /// Ghostty không nuốt phím, thứ tự đúng.
    func testGhosttyPendingEditCarriesControlKeys() {
        let g = GhosttySim()
        g.options = EngineOptions(method: .vni)
        g.type("echo to")
        g.press(.char("6"), gap: 0.001)
        g.press(.enter)
        XCTAssertEqual(g.text, "echo tô")
        XCTAssertEqual(g.controls, ["\r"])
        let h = GhosttySim()
        h.options = EngineOptions(method: .vni)
        h.type("echo to")
        h.press(.char("6"), gap: 0.001)
        h.press(.ctrlE)                                     // ⌃ của chính phím này: sổ phím vẫn báo sạch
        XCTAssertEqual(h.text, "echo tô")
        XCTAssertEqual(h.controls, ["\u{05}"])
        XCTAssertTrue(h.mark.isEmpty)
    }

    /// Ghostty (không đọc được màn hình): click dời con trỏ ở dấu nhắc fish (bộ gõ thấy qua trạng thái nút chuột: phím sau
    /// nhận `.bypassed`): bỏ từ cũ, phím này bắt đầu từ mới — không gửi DEL nào theo từ cũ.
    func testGhosttyBypassStartsFreshWord() {
        let g = GhosttySim()
        g.options = EngineOptions(method: .vni)
        g.type("echo tie")
        g.press(.char("6"), ledger: .bypassed)
        XCTAssertEqual(g.text, "echo tie6")
        g.type(" to6i")
        XCTAssertEqual(g.text, "echo tie6 tôi")
    }

    /// Ghostty: từ có phím đi nguyên văn lúc chưa chắc rồi Enter (đã chắc): sửa cả từ cùng Enter trong keyDown — Ghostty
    /// ghi chữ của phím Enter mở đầu bằng ký tự thường.
    func testGhosttyUnsureWordFixedWithEnter() {
        let g = GhosttySim()
        g.options = EngineOptions(method: .vni)
        g.type("echo to")
        g.press(.char("6"), ledger: .unsure)
        g.press(.enter)
        XCTAssertEqual(g.text, "echo tô")
        XCTAssertEqual(g.controls, ["\r"])
    }

    /// Ghostty: lần sửa còn chờ, người dùng dán (⌘V, đi vòng bộ gõ) rồi bấm Enter: bỏ lần sửa (không xoá chữ dán), gỡ
    /// marked text, Enter vẫn tới shell (gửi kèm ký tự mồi bị xoá ngay: "\r" đứng riêng thì Ghostty bỏ); không kẹt: các phím
    /// sau tới bình thường.
    func testGhosttyStaleEditDroppedNoStuckMark() {
        let g = GhosttySim()
        g.options = EngineOptions(method: .vni)
        g.type("tie")
        g.press(.char("6"), gap: 0.001)
        g.bypassPaste("/tmp")
        g.press(.enter, ledger: .interrupted)
        XCTAssertEqual(g.text, "tie/tmp")
        XCTAssertTrue(g.mark.isEmpty)
        XCTAssertEqual(g.controls, ["\r"])
        g.press(.enter)
        g.press(.up)
        XCTAssertEqual(g.controls, ["\r", "\r", "\u{1b}[A"])
        // phím chữ thì tự gửi
        let h = GhosttySim()
        h.options = EngineOptions(method: .vni)
        h.type("tie")
        h.press(.char("6"), gap: 0.001)
        h.bypassPaste("/tmp")
        h.press(.char("x"), ledger: .interrupted)
        XCTAssertEqual(h.text, "tie/tmpx")
        XCTAssertTrue(h.mark.isEmpty)
        // ⌫ cũng tới shell: xoá ký tự cuối của chữ dán
        let b = GhosttySim()
        b.options = EngineOptions(method: .vni)
        b.type("tie")
        b.press(.char("6"), gap: 0.001)
        b.bypassPaste("/tmp")
        b.press(.backspace, ledger: .interrupted)
        XCTAssertEqual(b.text, "tie/tm")
        XCTAssertTrue(b.mark.isEmpty)
    }

    /// Ghostty: từ không phải tiếng Việt kết thúc bằng Enter (sổ phím sạch) vẫn được khôi phục — "nvm use", không phải
    /// "nvm úe" — trong cùng lần ghi với Enter.
    func testGhosttyEnterRestoresWord() {
        let g = GhosttySim()
        g.options = EngineOptions(method: .telex)
        g.type("nvm use")
        g.press(.enter)
        XCTAssertEqual(g.text, "nvm use")
        XCTAssertEqual(g.controls, ["\r"])
        XCTAssertTrue(g.mark.isEmpty)
    }

    /// Shell chưa kịp in lại chữ vừa gõ (gõ nhanh, ssh): con trỏ đứng sau là bình thường, vẫn thêm dấu đúng.
    func testTerminalGuardEchoLag() {
        let t = ScreenTerminal()
        t.type("tie6", ms: 30, echoes: false)
        t.echo()
        XCTAssertEqual(t.line, "tiê")
        let u = ScreenTerminal()
        u.type("Vie65t Nam to6i", ms: 20, echoes: false)
        u.echo()
        XCTAssertEqual(u.line, "Việt Nam tôi")
    }

    /// iTerm2/Terminal.app, sổ phím chứng minh không có phím nào đi vòng: màn hình lệch chỉ vì shell chưa in lại. fish
    /// hiện gợi ý "n" sau con trỏ; gõ "n" rồi "1" ngay (shell chưa in "n"): không được hiểu nhầm là con trỏ nằm giữa từ
    /// "tiê|n" (DEL sẽ xoá chữ "n" vừa gõ, ra "tiêế").
    func testTerminalGuardFishSuggestionWithEchoLag() {
        let t = ScreenTerminal()
        t.type("tie6")
        t.cells.append("n")                     // gợi ý của fish, sau con trỏ
        t.type("n", ms: 2, echoes: false)
        t.type("1", ms: 2, echoes: false)
        t.echo()
        XCTAssertEqual(String(t.cells[..<t.cursor]), "tiến")
    }

    /// Gõ bình thường (shell in lại ngay): kết quả như không có kiểm tra con trỏ.
    func testTerminalGuardNormalTyping() {
        let t = ScreenTerminal()
        t.type("To6i ye6u tie61ng Vie65t, d9e5p la81m!")
        XCTAssertEqual(t.line, "Tôi yêu tiếng Việt, đẹp lắm!")
    }

    // MARK: - Gõ trực tiếp: từ đi nguyên văn (`untracked`) không kéo sang từ sau, không sống qua ⌫

    /// Mất dấu từ đang gõ đúng ở phím kết thúc từ (dấu cách, dấu ngoặc): từ SAU vẫn có dấu.
    func testLostTrackAtTerminatorDoesNotLeakIntoNextWord() {
        // Ô chat: gõ "ok", bấm nút Gửi bằng chuột (ô tự xoá, bộ gõ không thấy), tin sau mở đầu bằng dấu ngoặc / nháy.
        for opener in ["(", "\"", "@", "#", " ", "-"] {
            let f = Field()
            f.options.method = .vni
            f.type("ok")
            f.units = []; f.sel = (0, 0)
            f.type(opener + "d9a38ng tie61ng ")
            XCTAssertEqual(f.text, opener + "đẳng tiếng ", "mở đầu \(opener.debugDescription)")
        }
        let g = Field()
        g.type("ok")
        g.units = []; g.sel = (0, 0)
        g.type("(tieengs vieejt) ")
        XCTAssertEqual(g.text, "(tiếng việt) ")
        // Phím đi thẳng bị ô bỏ (con trỏ không nhích) rồi dấu cách.
        let h = Field()
        h.options.method = .vni
        h.units = Array("abc ".utf16); h.sel = (4, 0)
        h.type("x")
        h.units.removeLast(); h.sel = (4, 0)
        h.type(" d9a38ng ")
        XCTAssertEqual(h.text, "abc  đẳng ")
        // Ô chậm vẫn chưa báo gì ở đầu từ sau: từ đó đi nguyên văn, không sửa sai chỗ; xoá rồi gõ lại thì ra dấu.
        let s = LaggyField()
        s.options.method = .vni
        s.flush()
        s.type("xi")
        s.autoFlush = false
        s.type("n d9a38ng")
        XCTAssertEqual(s.text, "xin d9a38ng")
        s.flush()
        s.autoFlush = true
        s.backspace()                                   // ô đã báo kịp: từ được sửa, rồi ⌫ xoá chữ cuối của nó
        XCTAssertEqual(s.text, "xin đẳn")
        for _ in 0..<3 { s.backspace() }
        s.type("d9a38ng ")
        XCTAssertEqual(s.text, "xin đẳng ")
        // Ô chậm: "n" rồi dấu cách liền tay (ô chưa báo "n"), sau đó gõ chậm.
        for (m, next, want) in [(InputMethod.vni, "d9a38ng", "đẳng"), (.telex, "tieengs", "tiếng")] {
            let l = LaggyField()
            l.options.method = m
            l.flush()
            l.type("xi")
            l.autoFlush = false
            l.type("n ")
            l.flush()
            l.autoFlush = true
            l.now += 0.5                                  // "sau đó gõ chậm": ô đã có thời gian báo
            l.type(next + " ")
            XCTAssertEqual(l.text, "xin " + want + " ", "\(m)")
        }
    }

    /// Từ đang đi nguyên văn bị xoá hết bằng ⌫ rồi gõ lại: gõ như thường (máy người dùng: xoá rồi gõ lại vẫn ra số).
    func testUntrackedWordDeletedThenRetyped() {
        let f = Field()
        f.options.method = .vni
        f.type("ok")
        f.readable = false                                // từ đi nguyên văn: ô không cho đọc lại chữ trước con trỏ
        f.type(" tie")
        f.readable = true
        f.units.removeLast(); f.sel = (5, 0)              // ô bỏ phím vừa đi thẳng: con trỏ không nhích
        f.type("61ng")
        XCTAssertTrue(f.text.hasPrefix("ok ti"), f.text)
        while !f.text.isEmpty { f.backspace() }
        f.type("d9a38ng ")
        XCTAssertEqual(f.text, "đẳng ")
        // Con trỏ chưa nhích sau phím đi thẳng.
        let g = Field()
        g.options.method = .vni
        g.units = Array("xin ".utf16); g.sel = (4, 0)
        g.type("t")
        g.units.removeLast(); g.sel = (4, 0)
        g.type("ie61ng")
        XCTAssertEqual(g.text, "xin iếng")              // (ô bỏ mất "t": phần còn lại gõ như một từ mới)
        for _ in 0..<4 { g.backspace() }
        g.type("tie61ng ")
        XCTAssertEqual(g.text, "xin tiếng ")
        // Ô chậm: "9" tới khi ô chưa báo "d".
        let l = LaggyField()
        l.options.method = .vni
        l.real = Array("xin ".utf16); l.caret = 4
        l.flush()
        l.autoFlush = false
        l.type("d9")
        l.flush()
        l.autoFlush = true
        l.type("a38ng")
        XCTAssertEqual(l.text, "xin đẳng")
        for _ in 0..<4 { l.backspace() }
        XCTAssertEqual(l.text, "xin ")
        l.type("d9a38ng ")
        XCTAssertEqual(l.text, "xin đẳng ")
        // Xoá chưa hết (còn chữ đầu của từ) rồi gõ tiếp: đọc lại chữ còn lại trước con trỏ.
        let m = LaggyField()
        m.options.method = .vni
        m.real = Array("xin ".utf16); m.caret = 4
        m.flush()
        m.autoFlush = false
        m.type("d9")
        m.flush()
        m.autoFlush = true
        m.type("a38ng")
        for _ in 0..<3 { m.backspace() }
        XCTAssertEqual(m.text, "xin đ")
        m.type("a38ng ")
        XCTAssertEqual(m.text, "xin đẳng ")
    }

    /// Chữ tổ hợp (NFD — tên file của Finder) ngay trước con trỏ: lần sửa đầu viết lại chữ đó, các phím sau vẫn ra dấu.
    func testDecomposedTextBeforeCaret() {
        for (m, keys, want) in [(InputMethod.vni, "o7i2 ", "người "), (.telex, "owif ", "người ")] {
            let f = Field()
            f.options.method = m
            f.units = Array("ngu\u{31b}x".utf16); f.sel = (f.units.count, 0)
            f.backspace()                                 // xoá "x": chữ sau đọc lại "ngư"
            f.type(keys)
            XCTAssertEqual(f.text, want, "\(m)")
            XCTAssertEqual(Array(f.text.unicodeScalars), Array(want.unicodeScalars), "\(m): dựng sẵn")
        }
        let h = Field()
        h.options.method = .vni
        h.units = Array("Tie\u{302}\u{301}ng Vie\u{302}".utf16); h.sel = (h.units.count, 0)
        h.type("t")
        h.backspace()
        h.type("5t ")
        XCTAssertEqual(h.text, "Tiếng Việt ")
    }

    /// Ngay trước con trỏ là chữ của một từ không nạp lại được (dài quá, có chữ lạ): gõ tiếp đi nguyên văn, không bắt đầu
    /// âm tiết mới giữa từ ("responsibilitié").
    func testUnseedableWordBeforeCaretStaysRaw() {
        for (word, cut, retype) in [("administrator", 2, "or"), ("vulnerabilities", 3, "ies"), ("authentication", 5, "ation"),
                                    ("responsibilities", 2, "es"), ("communications", 3, "ons"), ("na\u{EF}ve", 1, "es")] {
            let f = Field()
            f.type(word + " ")
            XCTAssertEqual(f.text, word + " ")
            for _ in 0...cut { f.backspace() }            // xoá dấu cách + vài chữ cuối
            f.type(retype + " ")
            XCTAssertEqual(f.text, String(word.dropLast(cut)) + retype + " ", word)
        }
        let g = Field()
        g.type("moderator ")
        for _ in 0..<3 { g.backspace() }
        g.type("or ")
        XCTAssertEqual(g.text, "moderator ")
        let v = Field()
        v.options.method = .vni
        v.type("authentication ")
        for _ in 0..<3 { v.backspace() }
        v.type("on2 ")
        XCTAssertEqual(v.text, "authentication2 ")
        // Sau đó từ kế tiếp gõ như thường.
        v.type("tie61ng ")
        XCTAssertEqual(v.text, "authentication2 tiếng ")
    }

    /// Ghostty: ⏎ tới khi lần sửa còn chờ gửi (gõ liền tay) vẫn khôi phục từ không phải tiếng Việt trước khi chạy lệnh.
    func testGhosttyQuickEnterRestoresWord() {
        for (m, keys, want) in [(InputMethod.telex, "user", "user"), (.vni, "iu7", "iu7"), (.telex, "nvm use", "nvm use"),
                                (.telex, "tieengs", "tiếng")] {
            let g = GhosttySim()
            g.options = EngineOptions(method: m)
            let k = Array(keys)
            for (i, c) in k.enumerated() { g.press(.char(c), gap: i == k.count - 1 ? 0.001 : 0.04) }
            g.press(.enter, gap: 0.001)
            g.wait(0.5)
            XCTAssertEqual(g.text, want, "\(m) \(keys)")
            XCTAssertEqual(g.controls, ["\r"], keys)
            XCTAssertTrue(g.mark.isEmpty, keys)
        }
    }

    // MARK: - Ô Java gõ trực tiếp: mỗi phím một lần sửa

    /// Lần sửa cuối từ (khôi phục từ tiếng Anh, "thửo" → "thuở") đi cùng chữ của phím kết thúc từ (IME Lab: "keeper " ra "ke ").
    func testJavaDirectWordEndFixupGoesWithTerminator() {
        for jbr in [true, false] {
            for (m, keys, want) in [
                (InputMethod.telex, "keeper user thuwor huow, khuow.", "keeper user thuở huơ, khuơ."),
                (.telex, "HDD ddc keeper Kanj ", "HĐ đc keeper Kạn "),
                (.telex, "tieengs vieejt users ", "tiếng việt users "),
                (.vni, "thu7o3 hu7o tie61 d9a38ng ", "thuở huơ tie61 đẳng "),
                (.vni, "Vie65t Nam, d9a5i ho5c.", "Việt Nam, đại học."),
            ] {
                let f = JavaDirectField(jbr: jbr, m)
                f.type(keys)
                XCTAssertEqual(f.text, want, "\(jbr ? "JetBrains Runtime" : "trợ thủ") \(m) \(keys)")
            }
        }
    }

    /// ⌫ làm dời dấu ("hoàn" ⌫ → "hòa"): bộ gõ xoá luôn ký tự cuối trong cùng lần thay.
    func testJavaDirectBackspaceMovesTone() {
        for jbr in [true, false] {
            for (m, keys, want) in [
                (InputMethod.telex, "hoafn< ", "hòa "), (.vni, "toa1n< ", "tóa "), (.telex, "hoafn<<<", "h"),
                (.vni, "tie61ng<<<e65t ", "tiệt "), (.telex, "tooi<<oi ", "toi "), (.vni, "d9a38ng<<<ang ", "đang "),
            ] {
                let f = JavaDirectField(jbr: jbr, m)
                f.type(keys)
                XCTAssertEqual(f.text, want, "\(jbr ? "JetBrains Runtime" : "trợ thủ") \(m) \(keys)")
            }
        }
    }

    /// Phím kết thúc từ không ra chữ (⏎): không sửa gì trong phím đó — chữ để nguyên như đang hiện, phím vẫn có tác dụng.
    func testJavaDirectNonTextTerminatorLeavesWord() {
        for jbr in [true, false] {
            let f = JavaDirectField(jbr: jbr, .telex)
            f.type("thuwor\nuser\nvieejt\nx ")
            XCTAssertEqual(f.text, "thửo\nủe\nviệt\nx ", jbr ? "JetBrains Runtime" : "trợ thủ")
        }
    }

    // MARK: - Ô web dùng EditContext (VS Code): bộ đệm còn chữ cũ sau lần sửa cùng độ dài

    /// Nhật ký máy người dùng (VS Code 1.147, 2026-11-19): gõ "tie61" (phím cuối là phím dấu — lần thay cùng độ dài, EditContext
    /// không báo lại chữ mới), ⌥⌫, gõ lại "tie61…" thì số 6 bị giữ 250 ms rồi ra thô, số 1 đi thẳng, các từ sau cũng thô tới
    /// khi ⏎ / ⌘Tab. Bộ đệm lúc bấm ⌥⌫ là trạng thái ngay trước lần sửa cuối của chính chuỗi đó: vẫn biết trang còn gì chưa báo.
    func testEditContextRetypeAfterDeleteWord() {
        for (method, first, again, want) in [
            (InputMethod.vni, "d9a38ng tie61", "tie61ng vie65t ", "đẳng tiếng việt "),
            (.vni, "xin tuye65", "tuye65t d9o61i ", "xin tuyệt đối "),
            (.vni, "to6i ye6u", "ye6u tie61ng Vie65t ", "tôi yêu tiếng Việt "),
            (.telex, "ddawngr tiees", "tieengs vieejt ", "đẳng tiếng việt "),
            (.telex, "xin tuyeetj", "tuyeetj ddoois ", "xin tuyệt đối "),
        ] {
            for step in [40.0, 100, 250] {
                let f = web(method, step: step)
                f.editContext = true
                f.type(first)
                f.deleteWord()
                f.type(again)
                f.finish()
                XCTAssertEqual(f.text, want, "\(method) \(first) ⌥⌫ \(again), \(step) ms")
            }
        }
    }

    func testEditContextRetypeAfterDeleteLine() {
        for (method, first, again, want) in [
            (InputMethod.vni, "xin d9a38ng tie61", "tie61ng vie65t d9a38ng ca61p ", "tiếng việt đẳng cấp "),
            (.vni, "d9a38ng ca61p", "d9a38ng ca61p tuye65t d9o61i ", "đẳng cấp tuyệt đối "),
            (.telex, "xin ddawngr tiees", "tieengs vieejt ddawngr caaps ", "tiếng việt đẳng cấp "),
        ] {
            for step in [40.0, 100, 250] {
                let f = web(method, step: step)
                f.editContext = true
                f.type(first)
                f.deleteLine()
                f.type(again)
                f.finish()
                XCTAssertEqual(f.text, want, "\(method) \(first) ⌘⌫ \(again), \(step) ms")
            }
        }
    }

    // MARK: Ô web trả lời được câu hỏi đồng bộ: không chữ thô nào ra trang rồi mới được sửa lại

    /// Các trạng thái trang từng hiện (từ `from`) có chữ số — chữ thô VNI đã ra trang.
    private func rawShown(_ f: ChromiumField, from: Int = 0) -> [String] {
        f.shown[from...].filter { $0.contains(where: { $0.isASCII && $0.isNumber }) }
    }

    /// Nhật ký máy người dùng 2026-11-19 (VS Code, Claude desktop): gõ "đẳng cấp", ⌘⌫ (hai lần — lần sau không còn gì để xoá, con
    /// trỏ đứng yên nên bộ đệm không cho biết trang đã xử lý nó chưa), gõ lại: thấy "d9…" hiện ra rồi mới nhảy thành chữ có
    /// dấu. Ô trả lời được câu hỏi đồng bộ thì bộ gõ biết chắc vị trí ngay sau phím đầu của từ: không chữ thô nào ra trang.
    func testWebSettleNoRawFlashAfterDeleteLineTwice() {
        for editContext in [false, true] {
            for lag in 0...2 {
                for step in [60.0, 110, 160] {
                    for deletes in 1...3 {
                        let f = web(.vni, lag: lag, step: step)
                        f.editContext = editContext
                        f.canSettle = true
                        f.type("d9a38ng ca61p")
                        for _ in 0..<deletes { f.deleteLine() }
                        let from = f.shown.count
                        f.type("d9a38ng ca61p ")
                        f.finish()
                        let note = "\(editContext ? "EditContext" : "ô thường"), trang chậm \(lag) phím, \(step) ms, ⌘⌫ ×\(deletes)"
                        XCTAssertEqual(f.text, "đẳng cấp ", note)
                        XCTAssertEqual(rawShown(f, from: from), [], "chữ thô ra trang — " + note)
                    }
                }
            }
        }
    }

    /// Đối chứng: ô KHÔNG trả lời được câu hỏi đồng bộ thì đúng kịch bản trên có chữ thô ra trang rồi mới được sửa (bài thử
    /// trên bắt được lỗi người dùng báo), chữ cuối cùng vẫn đúng.
    func testWebWithoutSettleShowsRawThenFixes() {
        let f = web(.vni)
        f.editContext = true
        f.type("d9a38ng ca61p")
        f.deleteLine()
        f.deleteLine()
        let from = f.shown.count
        f.type("d9a38ng ca61p ")
        f.finish()
        XCTAssertEqual(f.text, "đẳng cấp ")
        XCTAssertFalse(rawShown(f, from: from).isEmpty, "không có rào đồng bộ: từ đầu phải đi nguyên văn rồi mới được sửa")
        XCTAssertEqual(f.settleCalls, 0)
    }

    /// Nhiều phím tắt liền nhau không làm đổi con trỏ (⌘S, ⌘⌫ ở ô trống…), rồi gõ: không chữ thô.
    func testWebSettleNoRawFlashAfterShortcuts() {
        for editContext in [false, true] {
            for step in [60.0, 120] {
                for count in 1...4 {
                    let f = web(.vni, step: step)
                    f.editContext = editContext
                    f.canSettle = true
                    f.type("xin chao ")
                    for _ in 0..<count { f.other {} }
                    let from = f.shown.count
                    f.type("d9a38ng tie61ng a1 ")
                    f.finish()
                    XCTAssertEqual(f.text, "xin chao đẳng tiếng á ", "\(count) phím tắt, \(step) ms")
                    XCTAssertEqual(rawShown(f, from: from), [], "chữ thô ra trang — \(count) phím tắt, \(step) ms")
                }
            }
        }
    }

    /// Trình duyệt có theo dõi ô nuốt phím (Helium, `SwallowedKeysWatch`): ô web THƯỜNG phải gõ y hệt như khi không theo dõi
    /// — cùng từng trạng thái chữ trên trang, không ký tự xoá nào được gửi, không phím nào đi đường terminal. Cả hai kiểu chữ
    /// đoán của Chromium (chèn ở chỗ con trỏ trang báo lần cuối / ở đầu bộ đệm), trang nhanh và chậm, có và không có rào.
    func testSwallowWatchLeavesPlainWebFieldsAlone() {
        let scripts: [(InputMethod, String)] = [
            (.vni, "d9a38ng ca61p tuye65t d9o61i "), (.vni, "a1 o6ng u7o71c "), (.vni, "xin cha2o ca1c ba5n "),
            (.vni, "to6i d9ang go4 tie61ng Vie65t trong o6 web "), (.vni, "tie61ng⌫⌫⌫e61ng vie65t⌫t "),
            (.vni, "o←d9i a ←←a1 "), (.vni, "d9 d9i d9a6u d9o1 "), (.telex, "xin chaof tieengs vieetj dduwowcj "),
            (.telex, "uwowcs gif ddaay w ww "), (.vni, "ab1 c2d a1b2c3 "), (.vni, "o6 a1 u7 d9 o72 y1 o6 "),
            (.telex, "aa ow uw dd ee oo as af "), (.vni, "a o6 e a1 i u7 o "), (.vni, "xin o6 xin a1 xin u7 xin d9 "),
        ]
        var runs = 0
        for (method, keys) in scripts {
            for lag in 0...2 {
                for step in [35.0, 90] {
                    for settles in [false, true] {
                        for atZero in [false, true] {
                            for prompt in [false, true] {
                                func run(_ watching: Bool) -> ChromiumField {
                                    let f = web(method, lag: lag, step: step)
                                    f.canSettle = settles
                                    f.guessAtZero = atZero
                                    f.promptReports = prompt
                                    f.swallowWatch = watching
                                    f.type(keys)
                                    f.finish()
                                    return f
                                }
                                let plain = run(false), watched = run(true)
                                let label = "\(keys.debugDescription) \(method), chậm \(lag) phím, \(step) ms, rào \(settles), đoán ở đầu \(atZero), báo ngay \(prompt)"
                                if keys.contains("←"), watched.text != plain.text {
                                    // Trang chậm không kịp báo chỗ mới của con trỏ: ở ô chưa rõ là gì bộ gõ tự tính nó dời qua đâu, nên ra dấu được
                                    // nhiều hơn — không bao giờ ít hơn.
                                    func digits(_ s: String) -> Int { s.filter(\.isNumber).count }
                                    XCTAssertTrue(digits(watched.text) < digits(plain.text), label + ": \(watched.text) / \(plain.text)")
                                } else {
                                    XCTAssertEqual(watched.shown, plain.shown, label)
                                    XCTAssertEqual(watched.text, plain.text, label)
                                }
                                XCTAssertEqual(watched.deletesSent, 0, label)
                                XCTAssertFalse(watched.session.webTerminal, label)
                                runs += 1
                            }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(runs, scripts.count * 3 * 2 * 2 * 2 * 2)
    }

    /// Ô thường mà con trỏ trên màn hình KHÔNG dời khi gõ (ô căn phải) trong trình duyệt có theo dõi ô nuốt phím: từ đầu
    /// tiên của ô rỗng mà phím thứ hai đã là phím dấu thì được trả lời "chưa nói được" — phím đi nguyên văn rồi đường ô web
    /// sửa lại ngay khi trang báo chữ về. Chữ cuối cùng phải y như khi không theo dõi, không ký tự xoá nào được gửi, không
    /// phím nào đi đường terminal; trên đường đi chỉ được có thêm trạng thái chữ thô của chính từ đó.
    func testSwallowWatchRightAlignedFieldGetsTheSameText() {
        let scripts: [(InputMethod, String)] = [
            (.vni, "d9a38ng ca61p tuye65t d9o61i "), (.vni, "a1 o6ng u7o71c "), (.vni, "o6 a1 u7 d9 "),
            (.telex, "ddawngr caaps "), (.vni, "d9i⌫⌫d9a6u "), (.vni, "xin cha2o ca1c ba5n "), (.vni, "a12 o6 "),
        ]
        var undecided = 0
        for (method, keys) in scripts {
            for lag in 0...2 {
                for step in [35.0, 90, 160] {
                    for atZero in [false, true] {
                        func run(_ watching: Bool) -> ChromiumField {
                            let f = web(method, lag: lag, step: step)
                            f.canSettle = true
                            f.guessAtZero = atZero
                            f.rightAligned = true
                            f.swallowWatch = watching
                            f.type(keys)
                            f.finish()
                            return f
                        }
                        let plain = run(false), watched = run(true)
                        let label = "\(keys.debugDescription) \(method), chậm \(lag) phím, \(step) ms, đoán ở đầu \(atZero)"
                        XCTAssertEqual(watched.text, plain.text, label)
                        XCTAssertEqual(watched.deletesSent, 0, label)
                        XCTAssertFalse(watched.session.webTerminal, label)
                        if watched.shown != plain.shown { undecided += 1 }
                    }
                }
            }
        }
        XCTAssertTrue(undecided > 0, "bài này phải có lần đi nhánh \"chưa nói được\"")
    }

    /// Claude desktop (nhật ký 2026-11-19): ⌫ lùi vào chữ cũ sau một lúc nghỉ (chuỗi dựng lại từ bộ đệm), gõ tiếp, nghỉ, ⌥⌫ rồi
    /// gõ lại ngay — từ gõ lại không được ra chữ thô.
    func testWebSettleNoRawFlashAfterRebuildAndDeleteWord() {
        let f = web(.vni)
        f.canSettle = true
        f.type("xin chao ban ")
        f.idle()
        f.backspace()
        f.type(" tie61ng vie65")
        f.idle()
        f.deleteWord()
        let from = f.shown.count
        f.type("d9a38ng ca61p ")
        f.finish()
        XCTAssertEqual(f.text, "xin chao ban tiếng đẳng cấp ")
        XCTAssertEqual(rawShown(f, from: from), [])
    }

    /// Click chỗ khác (bộ gõ không thấy click, chỉ được sổ phím báo ở phím kế tiếp) rồi gõ: từ đầu ra dấu ngay, đúng chỗ click.
    func testWebSettleNoRawFlashAfterClick() {
        for lag in 0...2 {
            let f = web(.vni, lag: lag, step: 90)
            f.canSettle = true
            f.type("mot hai ba ")
            f.click(at: 4)
            let from = f.shown.count
            f.type("d9a38ng ", firstGap: .bypassed)
            f.finish()
            XCTAssertEqual(f.text, "mot đẳng hai ba ", "trang chậm \(lag) phím")
            XCTAssertEqual(rawShown(f, from: from), [], "trang chậm \(lag) phím")
        }
    }

    /// Bắt đầu gõ sau một lúc nghỉ, phím dấu là phím thứ hai ("đ", "á"): dấu ra ngay ở phím đó — không đợi tới phím kế tiếp.
    func testWebSettleFirstToneKeyAppliesAtOnce() {
        for (keys, want) in [("d9", "đ"), ("a1", "á"), ("o6", "ô")] {
            let f = web(.vni, step: 100)
            f.canSettle = true
            f.idle()
            f.type(keys)
            XCTAssertEqual(f.text, want, "\(keys): dấu phải ra ngay trong phím dấu")
            XCTAssertEqual(rawShown(f), [])
        }
    }

    /// Trang treo (không trả lời câu hỏi đồng bộ): bộ gõ về cách cũ — chữ cuối cùng vẫn đúng, không sửa nhầm chỗ.
    func testWebSettleUnavailableFallsBack() {
        let f = web(.vni)
        f.type("d9a38ng ca61p")
        f.deleteLine()
        f.type("tie61ng vie65t ")
        f.finish()
        XCTAssertEqual(f.text, "tiếng việt ")
    }

    // MARK: Ô web của Gecko (Firefox, Zen): bộ đệm không tự đoán, không hỏi đồng bộ được

    private func gecko(_ method: InputMethod, lag: Int = 0, step: Double = 80) -> ChromiumField {
        let f = web(method, lag: lag, step: step)
        f.gecko = true
        f.promptReports = true
        return f
    }

    /// Trình soạn Slate (Discord web) trong Firefox / Zen / LibreWolf: từ đầu tiên của ô rỗng mà phím thứ hai đã là phím dấu
    /// ra "dđẳng", "aá" (IME Lab, Slate thật: 20 / 36 hàng ở cả ba trình duyệt, từ trước 1.15.5). Chữ cái đầu thay ký tự giữ
    /// chỗ của ô rỗng nên chuỗi bắt đầu sớm hơn một ký tự so với con trỏ đọc được lúc đầu.
    /// Như bài dưới, ở Chromium: phím dấu tới trước khi trang kịp báo là chữ đầu đã thay ký tự giữ chỗ (IME Lab 51473883356, Helium: "đối" ra "dđối").
    func testChromiumSlateFirstWordOfAnEmptyEditor() {
        let rows: [(InputMethod, String, String)] = [
            (.vni, "d9o61i ", "đối "), (.telex, "ddoois ", "đối "), (.vni, "a1 o6ng ", "á ông "), (.vni, "d9i a1 ", "đi á "), (.vni, "d9", "đ"), (.telex, "uwf nhas ", "ừ nhá ")]
        var bad: [String] = []
        for (method, keys, want) in rows {
            for lag in 0...2 {
                for step in [4.0, 12, 35, 90, 170] {
                    let f = ChromiumField()
                    f.options.method = method
                    (f.lag, f.stepMS, f.canSettle) = (lag, step, true)
                    f.slateHole = true
                    f.type(keys)
                    f.finish()
                    f.tick(3000)
                    if f.text != want { bad.append("\(keys)\(method) chậm \(lag) phím, \(step) ms: \(f.text)") }
                    // Nhịp gõ của người: dấu ra ngay, không thấy "d9" nhảy thành "đ".
                    if method == .vni, step >= 35, f.shown.contains(where: { $0.contains(where: \.isNumber) }) { bad.append("\(keys) \(step) ms: thấy phím thô \(f.shown.prefix(6))") }
                }
            }
        }
        XCTAssertEqual(bad, [])
    }

    func testGeckoSlateFirstWordOfAnEmptyEditor() {
        let rows: [(InputMethod, String, String)] = [
            (.vni, "d9a38ng ca61p ", "đẳng cấp "), (.telex, "ddawngr caaps ", "đẳng cấp "), (.vni, "a1 o6ng ", "á ông "),
            (.vni, "d9i a1 o6ng d9a38ng ", "đi á ông đẳng "), (.vni, "xin cha2o ", "xin chào "), (.vni, "o6 a1 u7 d9 ", "ô á ư đ "),
            (.vni, "d9", "đ"), (.vni, "to6i d9i ", "tôi đi "),
            // ⌫ ngay sau phím dấu, gõ dồn (IME Lab 51282515329: "hoe  d").
            (.vni, "ho5⌫a d9⌫e ", "ha e "), (.telex, "hoj⌫a dd⌫e ", "ha e "),
        ]
        for (method, keys, expect) in rows {
            for lag in 0...4 {
                for step in [4.0, 12, 35, 90, 170] {
                    let f = gecko(method, lag: lag, step: step)
                    f.slateHole = true
                    f.type(keys)
                    f.finish()
                    XCTAssertEqual(f.text, expect, "\(keys.debugDescription) \(method), chậm \(lag) phím, \(step) ms: \(f.shown)")
                    // (Tin kế tiếp mà trang chậm hơn hai phím: lúc gõ nó, bộ đệm còn đang cho thấy tin trước.
                    // ⌫ lúc phím dấu còn nằm nguyên văn thì xoá đúng thứ đang hiện.)
                    if lag > 2 || (lag > 1 && keys.contains("⌫")) { continue }
                    // Tin kế tiếp: trang tự xoá trắng ô (gửi tin — bộ gõ chỉ thấy một phím không ra chữ), rồi gõ ngay, phiên
                    // gõ còn đang giữ chuỗi của tin trước. (Đúng nhịp của IME Lab: mũi tên, trang xoá ô, gõ.)
                    f.other { }
                    f.units = []
                    f.caret = 0
                    f.snapshot()
                    f.tick(300)
                    f.type(keys)
                    f.finish()
                    if lag > 1 { f.tick(3000) }              // gõ xong, nghỉ tay một chút là đúng
                    XCTAssertEqual(f.text, expect, "tin thứ hai — \(keys.debugDescription) \(method), chậm \(lag) phím, \(step) ms: \(f.shown.suffix(12))")
                }
            }
        }
    }

    /// IME Lab 45776448337 (Firefox thật, đường gõ trực tiếp cũ): gõ nhanh ra "đo61i", trang chậm ra "d9a38ng" / "ho5c" — đúng
    /// lỗi "một từ không nhận dấu" người dùng gặp ở Zen. Đi đường ô web: trang báo kịp thì luôn ra đúng và không chữ thô nào ra
    /// trang; trang chậm vài phím vẫn ra đúng (bộ gõ tự giữ vị trí), không bao giờ sửa nhầm chỗ.
    func testGeckoWebTypesWithTones() {
        for (method, keys, want) in [
            (InputMethod.vni, "Vie65t Nam, d9a5i ho5c d9a38ng ca61p tuye65t d9o61i ", "Việt Nam, đại học đẳng cấp tuyệt đối "),
            (.telex, "Vieetj Nam, ddaij hocj ddawngr caaps tuyeetj ddoois ", "Việt Nam, đại học đẳng cấp tuyệt đối "),
            (.vni, "d9 a1 o6 u7o7ng2 ", "đ á ô ường "),
        ] {
            for lag in 0...3 {
                for step in [10.0, 30, 80, 150] {
                    let f = gecko(method, lag: lag, step: step)
                    f.idle()
                    f.type(keys)
                    f.finish()
                    let note = "\(method), trang chậm \(lag) phím, \(Int(step)) ms / phím"
                    XCTAssertEqual(f.text, want, note)
                    if lag == 0, method == .vni { XCTAssertEqual(rawShown(f), [], "chữ thô ra trang — " + note) }
                }
            }
        }
    }

    /// Xoá rồi gõ lại ở Gecko (⌥⌫ / ⌘⌫, một hay nhiều lần): từ gõ lại ra dấu ngay, không chữ thô nào ra trang khi trang báo kịp.
    func testGeckoDeleteAndRetype() {
        for lag in 0...2 {
            for step in [40.0, 110] {
                for deletes in 1...5 {
                    let f = gecko(.vni, lag: lag, step: step)
                    f.type("d9a38ng ca61p")
                    for _ in 0..<deletes { f.deleteLine() }
                    let from = f.shown.count
                    f.type("d9a38ng ca61p ")
                    f.finish(); f.idle()
                    let note = "trang chậm \(lag) phím, \(Int(step)) ms, ⌘⌫ ×\(deletes)"
                    XCTAssertEqual(f.text, "đẳng cấp ", note)
                    if lag == 0 { XCTAssertEqual(rawShown(f, from: from), [], "chữ thô ra trang — " + note) }

                    let g = gecko(.vni, lag: lag, step: step)
                    g.type("xin chao tuye65t ")
                    g.deleteWord()
                    g.type("d9a38ng tie61")
                    g.deleteWord()
                    g.type("tie61ng vie65t ")
                    g.finish(); g.idle()
                    if lag == 0 {
                        XCTAssertEqual(g.text, "xin chao đẳng tiếng việt ", "⌥⌫ — " + note)
                    } else {
                        // Trang chậm mà phím xoá tới trước khi có bằng chứng vị trí: từ đang nguyên văn để nguyên — không sửa nhầm.
                        XCTAssertTrue(["xin chao đẳng tiếng việt ", "xin chao d9a38ng tiếng việt "].contains(g.text), "⌥⌫ — " + note + ": " + g.text)
                    }
                }
            }
        }
    }

    /// Gecko bỏ bước đặt vùng chọn khi vùng thay trùng vùng chọn nó đang nhớ. Trang báo cả trạng thái giữa chừng của một lần thay
    /// (đã chọn vùng, chưa chèn chữ) đúng lúc bộ gõ gửi lần thay kế tiếp trên cùng vùng ("a6" rồi "1": "â" rồi "ấ"): bộ gõ phải
    /// nới vùng thay để Gecko đặt lại vùng chọn — không thì chữ mới bị chèn thêm ("âấ").
    func testGeckoSameRangeTwiceWhileSelectionPending() {
        for lag in 0...2 {
            for step in [10.0, 30, 80] {
                for (keys, want) in [("a61 ", "ấ "), ("xin a61 o72 u7o71c ", "xin ấ ờ ước "), ("d9a61 ", "đấ "), ("a16 a62 ", "ấ ầ ")] {
                    let f = gecko(.vni, lag: lag, step: step)
                    f.midReports = true
                    f.type(keys)
                    f.finish()
                    XCTAssertEqual(f.text, want, "\(keys), trang chậm \(lag) phím, \(Int(step)) ms")
                }
            }
        }
    }

    /// Gecko nuốt phím tắt nếu bộ gõ sửa chữ ngay trong keyDown của nó (IME Lab 45776448337: gõ dở "tie61" rồi ⌘⌫ — lần khôi phục
    /// "tiế" → "tie61" làm ⌘⌫ không xoá gì, ra "xin đẳng tie61tiếng việt"). Ở Gecko bộ gõ không sửa cuối từ ở phím không ra chữ.
    func testGeckoNoEditInsideShortcutKey() {
        for step in [40.0, 120] {
            let f = gecko(.vni, step: step)
            f.type("xin d9a38ng tie61")
            f.deleteLine()
            f.type("tie61ng vie65t ")
            f.finish()
            XCTAssertEqual(f.swallowed, 0, "bộ gõ sửa chữ trong keyDown của ⌘⌫")
            XCTAssertEqual(f.text, "tiếng việt ", "\(Int(step)) ms")

            let g = gecko(.telex, step: step)
            g.type("ddawngr tiees")
            g.deleteWord()
            g.type("tieengs vieejt ")
            g.finish()
            XCTAssertEqual(g.swallowed, 0)
            XCTAssertEqual(g.text, "đẳng tiếng việt ", "telex, \(Int(step)) ms")
        }
        // Chromium không nuốt: lần khôi phục cuối từ vẫn làm như trước.
        let c = web(.vni)
        c.type("xin d9a38ng tie61")
        c.deleteLine()
        c.type("tie61ng vie65t ")
        c.finish()
        XCTAssertEqual(c.text, "tiếng việt ")
    }

    // MARK: Ô web có gợi ý tự điền bôi đen sau con trỏ (thanh địa chỉ, ô tìm kiếm)

    /// IME Lab 45784599049 (Chrome thật): trang thử xoá ô bằng JavaScript nên bộ đệm còn báo con trỏ CŨ lúc chuỗi bắt đầu, rồi
    /// trang báo gợi ý tự điền đang bôi đen sau chữ vừa gõ — các bước lấy lại vị trí đều bỏ cuộc vì "đang có vùng chọn", phím dấu
    /// đi nguyên văn ("a1"). Vùng bôi đen bắt đầu ở con trỏ là gợi ý: vẫn lấy được vị trí, và lần sửa thay luôn gợi ý.
    func testWebInlineSuggestionWithStaleStart() {
        for canSettle in [false, true] {
            for (method, keys, want) in [(InputMethod.vni, "a1 ", "á "), (.vni, "tie61ng ", "tiếng "), (.telex, "as tieengs ", "á tiếng ")] {
                let f = web(method, step: 150)
                f.promptReports = true
                f.canSettle = canSettle
                f.completions = ["axyz", "tiendo"]
                f.type("xin chao ban ")
                f.idle()
                f.jsSet("")                                  // trang tự xoá ô, bộ đệm không được báo: con trỏ cũ 13
                f.type(keys)
                f.finish()
                let note = "\(canSettle ? "hỏi đồng bộ được" : "không hỏi đồng bộ"), \(method) \(keys)"
                if canSettle {
                    XCTAssertEqual(String(decoding: f.units, as: UTF16.self), want, note)
                } else {
                    // Không có rào đồng bộ: không được để gợi ý dính lại thành chữ thật; từ đầu có thể ra nguyên văn.
                    XCTAssertTrue(!String(decoding: f.units, as: UTF16.self).contains("xyz")
                                  && !String(decoding: f.units, as: UTF16.self).contains("ndo"), note + ": " + f.text)
                }
            }
        }
    }

    /// IME Lab 45776448337 (Chrome thật, trang có gợi ý tự điền): "a1" ra "a1", "tie61ng" ra "tieng" — phím dấu mất hẳn. Phím dấu
    /// phải thay cả phần gợi ý đang bôi đen (như khi người dùng gõ đè lên nó), không để gợi ý dính lại thành chữ thật.
    func testWebInlineSuggestionReplacedByToneKey() {
        for isGecko in [false, true] {
            for canSettle in [false, true] where !(isGecko && canSettle) {
                for step in [20.0, 80, 150] {
                    for (method, keys, want) in [
                        (InputMethod.vni, "a1 ", "á "), (.vni, "tie61ng ", "tiếng "), (.vni, "a1 tie61ng to6i a2 ", "á tiếng tôi à "),
                        (.telex, "as tieengs tooi af ", "á tiếng tôi à "), (.vni, "to6 ", "tô "), (.vni, "xin tie61ng ", "xin tiếng "),
                    ] {
                        let f = isGecko ? gecko(method, step: step) : web(method, step: step)
                        f.promptReports = true
                        f.canSettle = canSettle
                        f.completions = ["axyz", "tiendo", "toolbar", "tieuhoc"]
                        f.idle()
                        f.type(keys)
                        f.finish()
                        let note = "\(isGecko ? "Gecko" : "Chromium")\(canSettle ? ", hỏi đồng bộ được" : ""), \(method) \(keys), \(Int(step)) ms"
                        XCTAssertEqual(f.text, want, note)
                        XCTAssertEqual(String(decoding: f.units, as: UTF16.self), want, "gợi ý dính lại thành chữ thật — " + note)
                    }
                }
            }
        }
    }

    /// Xoá rồi gõ lại nhiều lượt liền, kể cả ⌥⌫ hai lần, ở ô EditContext.
    func testEditContextRepeatedDeleteAndRetype() {
        for method in [InputMethod.vni, .telex] {
            let f = web(method)
            f.editContext = true
            let word = method == .vni ? "tie61" : "tiees"
            let full = method == .vni ? "tie61ng vie65t" : "tieengs vieejt"
            f.type("xin ")
            for _ in 0..<5 {
                f.type(word)
                f.deleteWord()
                f.type(full)
                XCTAssertEqual(f.text, "xin tiếng việt", "\(method)")
                f.deleteWord()
                f.deleteWord()
                XCTAssertEqual(f.text, "xin ", "\(method)")
            }
            f.type(full + " ")
            XCTAssertEqual(f.text, "xin tiếng việt ", "\(method)")
        }
    }

    /// Gõ thường ở ô EditContext (không xoá gì): như mọi ô web.
    func testEditContextPlainTyping() {
        let v = web(.vni, step: 60)
        v.editContext = true
        v.type("To6i ye6u tie61ng Vie65t, d9e5p la81m! Ngu7o7i2 ta ba3o ra82ng… d9u7o7ng2 xa. ")
        XCTAssertEqual(v.text, "Tôi yêu tiếng Việt, đẹp lắm! Người ta bảo rằng… đường xa. ")
        let t = web(.telex, step: 60)
        t.editContext = true
        t.type("Tooi yeeu tieengs Vieejt, ddepj lawms! Nguwowif ta baor rawngf dduwowngf xa. ")
        XCTAssertEqual(t.text, "Tôi yêu tiếng Việt, đẹp lắm! Người ta bảo rằng đường xa. ")
    }

    // MARK: - Ô web: đầu chuỗi chưa đáng tin vẫn lấy lại được bằng chứng khi trang báo kịp

    /// Phím xoá tới kèm dấu hiệu có click / phím tắt bộ gõ không thấy (sổ phím): đầu chuỗi sau đó chưa đáng tin. Trang báo kịp
    /// thì bộ đệm cho thấy trọn chữ đang gõ ở cùng một chỗ qua hai phím liền — đủ bằng chứng: từ đang đi nguyên văn và từ còn
    /// nợ đều được sửa, không từ nào ở lại dạng thô tới ⏎ / ⌘Tab như trước.
    func testChromiumUntrustedStartRecovers() {
        for gap in [KeyGap.bypassed, .interrupted] {
            for (method, first, again, want) in [
                (InputMethod.vni, "xin tie61", "tie61ng vie65t d9a38ng ", "xin tiếng việt đẳng "),
                (.vni, "xin tie61", "d9a38ng ca61p tuye65t ", "xin đẳng cấp tuyệt "),
                (.telex, "xin tiees", "tieengs vieejt ddawngr ", "xin tiếng việt đẳng "),
            ] {
                for step in [40.0, 100] {
                    let f = web(method, step: step)
                    f.type(first)
                    f.deleteWord(gap: gap)
                    f.type(again)
                    f.finish()
                    XCTAssertEqual(f.text, want, "\(method) \(gap) \(again), \(step) ms")
                }
            }
        }
    }

    /// Từ còn nằm nguyên văn lúc ngừng gõ: quá `webIdleBreak` mà bộ đệm cho thấy trọn nó thì được sửa, không cần gõ tiếp.
    func testChromiumRawWordFixedAfterIdle() {
        let f = web(.vni, step: 60)
        f.type("xin tie61")
        f.deleteWord(gap: .bypassed)
        f.type("d9a")
        f.idle()
        f.idle()
        XCTAssertEqual(f.text, "xin đa")
        f.type("38ng ")
        XCTAssertEqual(f.text, "xin đẳng ")
    }

    /// Gõ – gõ dở – ⌥⌫ / ⌘⌫ – gõ lại, lặp ngẫu nhiên, ở ô web thường và ô EditContext, trang báo kịp hay chậm vài phím, có lúc
    /// sổ phím báo có click / phím tắt bộ gõ không thấy ngay ở phím xoá. Không bao giờ sửa nhầm chỗ (mỗi từ hoặc đúng dấu hoặc
    /// đúng các phím đã gõ, không mất / thừa từ nào); trang báo kịp và không có dấu hiệu click thì mọi từ phải ra đúng dấu (có
    /// dấu hiệu click thì bộ gõ cần thấy trang báo thêm vài phím mới đủ bằng chứng — từ rất ngắn ngay sau đó có thể còn thô).
    func testChromiumFuzzDeleteAndRetype() {
        var seed: UInt64 = 20261119
        func rnd(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        let words: [(raw: String, ideal: String)] = [
            ("tie61ng", "tiếng"), ("vie65t", "việt"), ("d9a38ng", "đẳng"), ("ca61p", "cấp"), ("tuye65t", "tuyệt"),
            ("d9o61i", "đối"), ("xin", "xin"), ("ngu7o7i2", "người"), ("la2", "là"), ("to6i", "tôi"), ("ban", "ban"),
            ("d9i", "đi"), ("a1", "á"), ("ho5c", "học"),
        ]
        let partials = ["tie61", "vie65", "tuye6", "d9a3", "ngu7o7", "d9", "to6", "ca6"]
        enum Op { case word(Int), partial(Int), deleteWord(Bool), deleteLine(Bool) }
        var corrupt = 0, inexact = 0, total = 0, settleInexact = 0, flashed = 0, settleRuns = 0, geckoSwallowed = 0
        for _ in 0..<250 {
            var ops: [Op] = []
            for _ in 0..<(4 + rnd(8)) {
                switch rnd(10) {
                case 0, 1:
                    ops.append(.partial(rnd(partials.count)))
                    ops.append(rnd(3) == 0 ? .deleteLine(rnd(4) == 0) : .deleteWord(rnd(4) == 0))
                case 2: ops.append(.deleteWord(rnd(4) == 0))
                case 3: ops.append(.deleteLine(rnd(4) == 0))
                default: ops.append(.word(rnd(words.count)))
                }
            }
            ops.append(.word(rnd(words.count)))
            ops.append(.word(rnd(words.count)))
            for lag in 0...3 {
                for editContext in [false, true] {
                    for step in [40.0, 100.0] {
                      for mode in 0..<3 where !(mode == 2 && editContext) {
                        // 0: Chromium; 1: Chromium, hỏi đồng bộ được; 2: Gecko (bộ đệm không tự đoán, không hỏi đồng bộ được).
                        let settle = mode == 1
                        total += 1
                        let f = mode == 2 ? gecko(.vni, lag: lag, step: step) : web(.vni, lag: lag, step: step)
                        f.editContext = editContext
                        f.canSettle = settle
                        var model: [(raw: String, ideal: String)] = []
                        var script = ""
                        var flagged = false
                        // Trạng thái trang sinh ra trong chính phím xoá (từ gõ dở được trả về chữ gốc ngay trước khi bị xoá)
                        // không tính là "chữ thô ra trang".
                        var inDelete = Set<Int>()
                        for op in ops {
                            switch op {
                            case let .word(i):
                                f.type(words[i].raw + " ")
                                model.append(words[i])
                                script += words[i].raw + " "
                            case let .partial(i):
                                f.type(partials[i])
                                model.append((partials[i], partials[i]))
                                script += partials[i]
                            case let .deleteWord(gap):
                                let a = f.shown.count
                                f.deleteWord(gap: gap ? .bypassed : .none)
                                inDelete.formUnion(a..<f.shown.count)
                                flagged = flagged || gap
                                if !model.isEmpty { model.removeLast() }
                                script += gap ? "⌥⌫* " : "⌥⌫ "
                            case let .deleteLine(gap):
                                let a = f.shown.count
                                f.deleteLine(gap: gap ? .bypassed : .none)
                                inDelete.formUnion(a..<f.shown.count)
                                flagged = flagged || gap
                                model.removeAll()
                                script += gap ? "⌘⌫* " : "⌘⌫ "
                            }
                        }
                        f.finish(); f.idle(); f.idle()
                        if f.swallowed > 0 {
                            // Gecko, trang chậm: phím dấu còn đang giữ chờ trang báo thì gặp ⌘⌫ — bộ gõ buộc phải trả phím trong
                            // keyDown của ⌘⌫, Gecko nuốt ⌘⌫ đó (người dùng bấm lại). Trang báo kịp thì không bao giờ xảy ra.
                            geckoSwallowed += 1
                            if lag == 0 { XCTFail("Gecko nuốt ⌘⌫ dù trang báo kịp — \(script.debugDescription)") }
                            continue
                        }
                        let got = f.text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
                        let note = "trang chậm \(lag) phím, \(editContext ? "EditContext" : "ô thường"), \(step) ms\(settle ? ", hỏi đồng bộ được" : mode == 2 ? ", Gecko" : ""): \(script.debugDescription) ra \(f.text.debugDescription)"
                        guard got.count == model.count + 1, got.last == "" else {
                            corrupt += 1
                            if corrupt <= 6 { XCTFail("mất / thừa từ — " + note) }
                            continue
                        }
                        var exact = true
                        var ok = true
                        for (i, w) in model.enumerated() {
                            if got[i] != w.ideal { exact = false }
                            if got[i] != w.ideal, got[i] != w.raw { ok = false }
                        }
                        if !ok {
                            corrupt += 1
                            if corrupt <= 6 { XCTFail("sửa nhầm chỗ — " + note) }
                        } else if lag == 0, !flagged, !exact {
                            inexact += 1
                            if inexact <= 6 { XCTFail("trang báo kịp mà còn từ nguyên văn — " + note) }
                        } else if settle, !exact {
                            settleInexact += 1
                            if settleInexact <= 6 { XCTFail("hỏi đồng bộ được mà còn từ nguyên văn — " + note) }
                        }
                        if settle {
                            settleRuns += 1
                            let raw = f.shown.enumerated().first { !inDelete.contains($0.offset) && $0.element.contains(where: { $0.isASCII && $0.isNumber }) }
                            if let raw {
                                flashed += 1
                                if flashed <= 6 { XCTFail("chữ thô ra trang (\(raw.element.debugDescription)) — " + note) }
                            }
                        }
                      }
                    }
                }
            }
        }
        XCTAssertEqual(corrupt, 0, "sửa nhầm chỗ / mất từ trong \(total) lượt")
        XCTAssertEqual(inexact, 0, "trang báo kịp mà còn từ nguyên văn trong \(total) lượt")
        XCTAssertEqual(settleInexact, 0, "hỏi đồng bộ được mà còn từ nguyên văn trong \(settleRuns) lượt")
        XCTAssertEqual(flashed, 0, "chữ thô ra trang rồi mới được sửa trong \(settleRuns) lượt hỏi đồng bộ được")
        XCTAssertTrue(geckoSwallowed < total / 50, "Gecko nuốt ⌘⌫ ở \(geckoSwallowed) / \(total) lượt")
    }

    // MARK: - Terminal xterm.js trong ô web của ứng dụng Electron (Orca, VS Code…)

    private static let xtermSentences: [(InputMethod, String, String)] = [
        (.vni, "Vie65t Nam, to6i ye6u tie61ng Vie65t d9a5i ho5c.", "Việt Nam, tôi yêu tiếng Việt đại học."),
        (.vni, "tuye65t d9o61i d9a83ng ca61p ", "tuyệt đối đẳng cấp "),
        (.telex, "Vieetj Nam, tooi yeeu tieengs Vieetj ddaij hocj.", "Việt Nam, tôi yêu tiếng Việt đại học."),
        (.telex, "tieen, wu dduwowcj khoong ", "tiên, ưu được không "),
    ]

    /// Lỗi người dùng báo (Orca 1.4.283, 2026-11-30): gõ "đẳng cấp" trong terminal ra "dđaẳng caáp". Terminal là textarea ẩn
    /// của xterm.js: thay chữ như ô web chỉ làm shell nhận thêm chữ mới. Gõ kiểu terminal (ký tự xoá + chữ mới, luôn dài hơn
    /// một ký tự) thì shell có đúng chữ — ở cả xterm.js nguyên bản lẫn lớp nhận chữ riêng của Orca.
    func testXtermWebTerminalTypesWithTones() {
        for kind in [XtermField.Kind.stock, .orca] {
            for (method, keys, expect) in Self.xtermSentences {
                for ms in [60.0, 12] {
                    let f = XtermField(kind, method)
                    f.type(keys, ms: ms)
                    XCTAssertEqual(f.line, expect, "\(kind) \(method) \(ms) ms")
                    // Không lúc nào dòng lệnh có chữ bị gõ đôi (chữ cũ còn nguyên + chữ mới gõ thêm).
                    XCTAssertFalse(f.shownLines.contains { $0.contains("eê") || $0.contains("dđ") || $0.contains("oô") }, "\(kind) \(method)")
                }
            }
        }
    }

    /// Đối chứng: bộ gõ không biết ô là terminal (đường ô web như 1.14.1) thì ra đúng kiểu rác đã thấy — Orca "dđaẳng caáp"
    /// (người dùng báo), VS Code thật "dđ9a5ại" (IME Lab 46364018230).
    func testXtermWebTerminalWithoutDetectionIsGarbage() {
        let orca = XtermField(.orca, .vni)
        orca.style = nil
        orca.type("d9a83ng ca61p")
        XCTAssertNotEqual(orca.line, "đẳng cấp")
        XCTAssertTrue(orca.line.hasPrefix("dđa") && orca.line.contains(" ca"), "chữ cũ còn nguyên, chữ mới gõ thêm vào — \(orca.line)")
        let stock = XtermField(.stock, .vni)
        stock.style = nil
        stock.type("d9a5i")
        XCTAssertNotEqual(stock.line, "đại")
        XCTAssertTrue(stock.line.contains("9"), "xterm.js nguyên bản: phím bộ gõ giữ vẫn ra ký tự của phím — \(stock.line)")
    }

    /// Mọi chuỗi bộ gõ đưa cho terminal xterm.js nguyên bản đều dài hơn một ký tự: đúng một ký tự thì xterm.js gõ ký tự của
    /// PHÍM chứ không phải chữ bộ gõ đưa (Telex: "w" đầu từ → "ư").
    func testXtermWebTerminalNeverGivesSingleCharacter() {
        for (method, keys, _) in Self.xtermSentences {
            let f = XtermField(.stock, method)
            f.type(keys)
            XCTAssertTrue(f.given.allSatisfy { $0.unicodeScalars.count > 1 }, "\(method): \(f.given.filter { $0.unicodeScalars.count <= 1 })")
        }
    }

    /// Terminal kiểu Orca vừa nhận focus (bộ gõ vừa được gắn, chưa gõ gì): chưa có bằng chứng ô là terminal — một ô chat đang
    /// rỗng trông y hệt. Từ đầu tiên mà phím THỨ HAI đã là phím dấu ("d9…"): phím đó đi nguyên văn (không sửa kiểu nào khi
    /// chưa chắc), ký tự ấy vào ô là có bằng chứng, phím kế tiếp sửa cả từ trong một lần gửi. Dòng lệnh không lúc nào có chữ
    /// gõ đôi; sau đó mọi từ ra dấu ngay, kể cả đầu dòng lệnh sau ⏎.
    func testXtermOrcaFirstWordAfterFocus() {
        let f = XtermField(.orca, .vni)
        f.type("d9a5i ho5c")
        XCTAssertEqual(f.line, "đại học")
        XCTAssertTrue(f.shownLines.contains("d9"), "phím dấu đầu tiên đi nguyên văn: \(f.shownLines)")
        XCTAssertFalse(f.shownLines.contains { $0.contains("dđ") || $0.contains("\u{7f}") })
        let seen = f.shownLines.count
        f.type(" d9i a1")
        XCTAssertEqual(f.line, "đại học đi á")
        XCTAssertFalse(f.shownLines[seen...].contains { $0.contains("9") || $0.contains("1") }, "đã có bằng chứng: ra dấu ngay — \(Array(f.shownLines[seen...]))")
        f.enter()
        f.type("d9a83ng ca61p")
        XCTAssertEqual(f.line, "đẳng cấp")
        XCTAssertFalse(f.shownLines[seen...].contains { $0.contains("d9") })
        // Từ đầu có hai ký tự đi thẳng trước phím dấu ("to6i"): bằng chứng có trước lần sửa đầu — không phím nào nguyên văn.
        let g = XtermField(.orca, .vni)
        g.type("to6i ye6u")
        XCTAssertEqual(g.line, "tôi yêu")
        XCTAssertFalse(g.shownLines.contains { $0.contains("6") }, "\(g.shownLines)")
        // Bộ gõ được gắn lại (focus sang ô khác rồi về): lại phải có bằng chứng mới.
        f.reattach()
        f.enter()
        f.type("a1 d9i")
        XCTAssertEqual(f.line, "á đi")
    }

    /// Gõ liền tay nhanh hơn nhịp lấy bằng chứng ngay sau khi terminal nhận focus: các từ đầu tạm nguyên văn, có bằng chứng
    /// thì được sửa cả — không mất dấu từ nào, không gõ đôi chữ nào.
    func testXtermOrcaFastTypingRightAfterFocus() {
        let f = XtermField(.orca, .vni)
        f.type("d9a5i ho5c", ms: 3)
        f.type(" tie61ng", ms: 60)
        XCTAssertEqual(f.line, "đại học tiếng")
        XCTAssertFalse(f.shownLines.contains { $0.contains("dđ") || $0.contains("oọ") })
    }

    func testXtermWebTerminalBackspaceAndEnter() {
        for kind in [XtermField.Kind.stock, .orca] {
            let f = XtermField(kind, .vni)
            f.type("tie61ng")
            f.backspace(); f.backspace(); f.backspace()
            f.type("e65t ")
            XCTAssertEqual(f.line, "tiệt ", "\(kind)")
            // ⏎ ngay sau một từ không phải tiếng Việt: lệnh chạy đúng chữ đã gõ.
            f.type("user")
            f.enter()
            XCTAssertEqual(f.lines.last, "tiệt user", "\(kind)")
            f.type("d9i ")
            f.enter()
            XCTAssertEqual(f.lines.last, "đi ", "\(kind)")
        }
    }

    /// Lùi về một từ đã gõ rồi đổi dấu, khi từ sau nó mới gõ được một hai chữ cái (IME Lab 51391774164, Orca thật: "echo lớn2 x", "cháo bạn2 việt").
    func testXtermOrcaGoesBackToAnEarlierWord() {
        for (vni, telex, want) in [("echo lo71n x←←2", "echo lowsn x←←f", "echo lờn x"), ("echo chao ban←←←←2", "echo chao ban←←←←f", "echo chào ban"),
                                   ("echo lo71n x←←⌫2", "echo lowsn x←←⌫f", "echo lờ x"), ("echo lo71n x←←←→2", "echo lowsn x←←←→f", "echo lờn x"),
                                   ("cha2o v⌫⌫1 ba5n vi⌫⌫⌫2 vie65t ", "chafo v⌫⌫s bajn vi⌫⌫⌫f vieejt ", "cháo bàn việt "),
                                   ("echo lo71n x←←cha2o", "echo lowsn x←←chafo", "echo lớnchào x")] {
            for (method, keys) in [(InputMethod.vni, vni), (.telex, telex)] {
                for ms in [60.0, 150] {
                    let f = XtermField(.orca, method)
                    for k in keys {
                        switch k {
                        case "←", "→": f.arrow(left: k == "←", ms: ms)
                        case "⌫": f.backspace(ms: ms)
                        default: f.type(String(k), ms: ms)
                        }
                    }
                    XCTAssertEqual(f.line + f.right, want, "\(method) \(keys) \(ms) ms")
                }
            }
        }
    }

    /// Phím terminal tự xử lý (mũi tên, Ctrl+…) rồi gõ tiếp: không xoá nhầm chữ đã có.
    func testXtermWebTerminalAfterOtherKey() {
        for kind in [XtermField.Kind.stock, .orca] {
            let f = XtermField(kind, .vni)
            f.type("ls vie")
            f.other()
            f.type("65t")
            XCTAssertEqual(f.line, "ls vie65t", "\(kind)")
            f.type(" d9a5i")
            XCTAssertEqual(f.line, "ls vie65t đại", "\(kind)")
        }
    }

    /// Lỗi người dùng báo ở 1.14.2: ô chat của Orca (ô web thường) đang RỖNG, từ đầu tiên "d9a38ng" ra "d9 đa3 ả8 ẳn" — bộ gõ
    /// coi ô rỗng là terminal và gửi ký tự xoá vào ô. Nay: không bằng chứng thì không gõ kiểu terminal. Ô chat của Orca
    /// (TipTap) có dấu xuống dòng sau con trỏ ngay từ ký tự đầu: trang đã báo kịp thì gõ y như ở ứng dụng thường, không chữ
    /// thô nào ra trang; chưa kịp (gõ nhanh hơn trang báo), hay ô không có gì sau con trỏ (textarea, input), thì phím dấu đầu
    /// đi nguyên văn một thoáng rồi được sửa — và không bao giờ có ký tự xoá nào vào ô.
    func testOrcaEmptyChatFieldFirstWord() {
        let scripts = ["d9a83ng ca61p ", "a1 d9i o6ng a61y ", "o73 d9a6y ", "xin chao d9a5i ho5c "]
        for script in scripts {
            for lag in 0...2 {
                for settle in [false, true] {
                    func run(orca: Bool, trailingBreak: Bool = true) -> ChromiumField {
                        let f = web(.vni, lag: lag)
                        f.canSettle = settle
                        f.xtermApp = orca
                        f.forwards = orca
                        f.trailingBreak = trailingBreak
                        f.type(script)
                        f.tick(600)
                        return f
                    }
                    let plain = run(orca: false), chat = run(orca: true), area = run(orca: true, trailingBreak: false)
                    let label = "\(script) lag \(lag) settle \(settle)"
                    XCTAssertEqual(chat.deletesSent, 0, label)
                    XCTAssertEqual(area.deletesSent, 0, label)
                    XCTAssertEqual(chat.text, plain.text, label)
                    if lag == 0 {
                        // (Ô không trả lời câu hỏi đồng bộ thì không có rào: chưa biết bộ đệm là chữ trang báo hay chữ đoán —
                        // phím dấu đầu đi nguyên văn một thoáng.)
                        if settle { XCTAssertEqual(chat.shown, plain.shown, "trang báo kịp: gõ y như ứng dụng thường — \(label)") }
                        XCTAssertEqual(area.text, plain.text, label)
                    }
                }
            }
        }
    }

    /// Đang gõ ở terminal Orca (đã có bằng chứng), focus sang ô khác đang rỗng mà bộ gõ không được gắn lại. Bộ đệm của
    /// Chromium KHÔNG đổi khi focus sang một ô rỗng — vẫn "con trỏ 1, ký tự cuối gõ ở terminal" (IME Lab 46404865242: ghi chú
    /// mới của Orca; 11e2cc6 vẫn gửi ký tự xoá vào đó). Từ đầu tiên ở ô mới không nhận ký tự xoá nào:
    /// - ô chat / ghi chú (TipTap): bằng chứng cũ còn nguyên cũng không dùng được — trang báo có chữ sau con trỏ (IME Lab
    ///   46415469052 cho thấy câu hỏi "ký tự ở điểm này" không làm được việc đó: ghi chú vẫn nhận ký tự xoá);
    /// - textarea / input (sau con trỏ không có gì): phím tắt ⌘, click, chuột dời đã bỏ bằng chứng cũ từ trước — từ đầu đi
    ///   nguyên văn rồi được sửa.
    func testOrcaChatFieldAfterTerminalWithoutReattach() {
        for script in ["d9a5i ho5c ", "a1 d9i ", "o6ng a61y ", "tie61ng Vie65t "] {
            for (trailingBreak, moveSeen, staleCache) in [(true, false, true), (true, true, true), (false, true, true),
                                                          (true, false, false), (false, true, false)] {
                for lag in 0...1 {
                    let f = web(.vni, lag: lag)
                    f.canSettle = true
                    f.xtermApp = true
                    f.forwards = true
                    f.trailingBreak = trailingBreak
                    var w = ForwardingTerminalWatch()
                    w.keyBegan(caret: 0, text: "", now: 1)
                    w.keyEnded(chunk: "l", raw: true); w.settled(at: 1.01); w.keyBegan(caret: 1, text: "l", now: 1.06)
                    w.keyEnded(chunk: "s", raw: true); w.settled(at: 1.07); w.keyBegan(caret: 1, text: "s", now: 1.12)
                    XCTAssertTrue(w.terminalSeen)
                    if moveSeen { w.focusMayHaveMoved() }
                    f.watch = w
                    if staleCache {
                        // Trang (ô mới, rỗng) báo "rỗng" — trùng lần báo cuối của terminal, nên không có gì tới bộ đệm: nó còn
                        // nguyên ký tự cuối gõ ở terminal, và chữ đoán cho phím kế tiếp được cộng vào đó.
                        f.cUnits = Array("s".utf16)
                        f.cCaret = 1
                        f.base = 1
                    }
                    f.type(script)
                    f.tick(600)
                    let label = "\(script) trailingBreak \(trailingBreak) moveSeen \(moveSeen) staleCache \(staleCache) lag \(lag)"
                    XCTAssertEqual(f.deletesSent, 0, label)
                    let plain = web(.vni, lag: lag)
                    plain.canSettle = true
                    plain.type(script)
                    plain.tick(600)
                    XCTAssertEqual(f.text, plain.text, label)
                }
            }
        }
    }

    /// Lỗi người dùng báo ở 1.14.3: gõ ở ô chat của Orca, ⌘A ⌫, ⌘T mở terminal mới, gõ "d9a83ng ca61p tuye65t d9o61i" — ra
    /// "dđaảng cấp tuyệt đối": kết luận "ô giữ chữ" của ô chat còn nguyên sau ⌘T, từ đầu đi đường ô thường (chữ mới được
    /// nối thêm chứ không thay). Nay terminal mới không bao giờ bị coi là ô thường — dù ô trước đã xoá trắng hay còn chữ
    /// (bộ đệm khi đó còn nguyên nội dung ô trước), dù focus đổi bằng phím tắt ⌘ hay bằng một phím bộ gõ không coi là đổi
    /// focus (⏎ đóng hộp nhập): từ đầu tạm nguyên văn tới khi có bằng chứng rồi được sửa, không gõ đôi chữ nào.
    func testXtermOrcaNewTerminalAfterPlainField() {
        for script in ["d9a83ng ca61p tuye65t d9o61i", "a1 d9i o6ng a61y", "tie61ng Vie65t d9a5i ho5c", "o73 d9a6y"] {
            for stale in ["", "xin chao"] {
                for how in ["⌘T", "⏎", "⌘A ⌫ ⌘T"] {
                    let f = XtermField(.orca, .vni)
                    f.arriveFromPlainField(stale: stale)
                    switch how {
                    case "⌘T": f.shortcut()
                    case "⏎": f.keyElsewhere()
                    default:
                        f.shortcut()
                        f.keyElsewhere(.backspace)
                        f.shortcut()
                    }
                    f.type(script)
                    let expect = XtermField(.stock, .vni)
                    expect.type(script)
                    let label = "\(script) sau \(how), bộ đệm cũ \(stale.debugDescription)"
                    XCTAssertEqual(f.line, expect.line, label)
                    XCTAssertFalse(f.shownLines.contains { $0.contains("dđ") || $0.contains("aá") || $0.contains("oô") || $0.contains("eê") },
                                   "\(label): \(f.shownLines)")
                }
            }
        }
    }

    /// Ứng dụng có xterm.js nguyên bản (VS Code): đang gõ ở một ô thường (ô tìm, bảng lệnh), ⏎ đóng nó, focus về terminal —
    /// gõ tiếp ngay (chưa tới 0,7 s). Phiên gõ từng coi "vẫn đang gõ liền tay ở ô thường" qua cả phím ⏎ và không hỏi lại: từ
    /// đầu ở terminal đi đường ô thường. ⏎ / ⇥ / ⎋ / mũi tên giờ buộc từ kế tiếp hỏi lại.
    func testPlainLatchDoesNotSurviveEnter() {
        final class Switching: TextClient {
            var terminal = false
            var asks = 0
            var given: [String] = []
            func selectedRange() -> (location: Int, length: Int)? { (0, 0) }
            func text(location: Int, length: Int) -> String? { length == 0 ? "" : nil }
            func replaceText(location: Int, length: Int, with s: String) { given.append("thay:" + s) }
            func setMarkedText(_ text: String) {}
            func replaceViaMarkedText(location: Int, length: Int, with s: String) { given.append("thay:" + s) }
            func insertText(_ s: String) { given.append(s) }
            var now = 50.0
            func currentTime() -> Double { now }
            func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
                asks += 1
                return terminal
            }
        }
        for closing in ["\r", "\u{1b}", "\t"] {
            let c = Switching()
            let s = Session()
            var o = EngineOptions()
            o.method = .vni
            func type(_ keys: String) {
                for k in keys {
                    c.now += 0.08
                    _ = s.handle(.char(k), c, options: o, forceMarked: false, web: true, webTerminalStyle: .inlineKeyed)
                }
            }
            type("tim ")
            XCTAssertEqual(c.asks, 1)
            type("ab")
            c.terminal = true                                    // phím kế tiếp đóng hộp nhập: focus về terminal
            type(closing)
            let before = c.asks
            type("d9")
            XCTAssertEqual(c.asks, before + 1, "sau \(closing.debugDescription) phải hỏi lại ô là gì")
            XCTAssertTrue(s.webTerminal, "sau \(closing.debugDescription)")
            XCTAssertFalse(c.given.contains { $0.hasPrefix("thay:") }, "không thay chữ kiểu ô web ở terminal: \(c.given)")
        }
    }

    /// Ứng dụng treo rồi chạy lại (IME Lab, bài vni-stall): phím dồn ra liền nhau, bộ đệm cho thấy hai ký tự ("i" trang báo
    /// lần cuối + "e" đoán) — không phải ô giữ chữ. 1638cb0 coi đó là ô thường, cả từ ra nguyên văn "Vie65t".
    func testXtermOrcaKeysPiledUpAfterStall() {
        // 1 ms: không rào nào kịp xong giữa các phím; 7 ms: rào xong ngay trước phím kế tiếp, lúc bộ đệm vẫn là chữ đoán (IME
        // Lab 46428809039: rào xong 1,3 ms trước phím "t", bộ đệm "i5").
        for ms in [1.0, 7.0, 9.0] {
            let f = XtermField(.orca, .vni)
            f.type("ls Vi")
            f.burst = true
            f.type("e65t", ms: ms)
            f.burst = false
            f.type(" Nam", ms: 200)
            XCTAssertEqual(f.line, "ls Việt Nam", "\(ms) ms: \(f.shownLines)")
            XCTAssertFalse(f.shownLines.contains { $0.contains("\u{7f}") })
            f.enter()
            f.type("d9a5i ho5c")
            XCTAssertEqual(f.line, "đại học", "\(ms) ms")
        }
    }

    /// Terminal Orca sau một phím tắt ⌘ (bằng chứng bị bỏ vì focus có thể đã đổi): từ kế tiếp tạm nguyên văn tới khi có bằng
    /// chứng mới (hai ký tự), rồi được sửa — kể cả khi phím thứ ba là ⏎; không gõ đôi, không mất dấu.
    func testXtermOrcaAfterShortcut() {
        for appends in [false, true] {
            let f = XtermField(.orca, .vni)
            f.appendsGuess = appends
            f.type("d9a5i ho5c to6i")
            XCTAssertEqual(f.line, "đại học tôi", "\(appends)")
            f.shortcut()
            f.type(" d9a5i")
            XCTAssertEqual(f.line, "đại học tôi đại", "\(appends)")
            f.shortcut()
            f.type(" a1")
            f.enter()
            XCTAssertEqual(f.lines.last, "đại học tôi đại á", "\(appends)")
            f.type("d9i d9a6u d9a61y")
            XCTAssertEqual(f.line, "đi đâu đấy", "\(appends)")
            XCTAssertFalse(f.shownLines.contains { $0.contains("dđ") || $0.contains("aá") || $0.contains("\u{7f}") }, "\(appends): \(f.shownLines)")
        }
    }

    /// Ô web thường trong ứng dụng có xterm.js nguyên bản (ô chat của Claude desktop, ô soạn thảo của VS Code): gõ y như khi
    /// ứng dụng không có xterm.js — cùng chữ, cùng những gì từng hiện trên trang, không một ký tự xoá nào; và chỉ hỏi "ô này
    /// có phải terminal không" thưa (gõ liền tay thì một lần cho cả chuỗi từ).
    func testXtermAppPlainFieldTypesAsBefore() {
        let scripts = ["d9a83ng ca61p tuye65t d9o61i ", "Vie65t Nam, to6i ye6u tie61ng Vie65t d9a5i ho5c. ", "a1 d9 o6ng a6y "]
        for script in scripts {
            for lag in 0...2 {
                for settle in [false, true] {
                    func run(_ xterm: Bool) -> ChromiumField {
                        let f = web(.vni, lag: lag)
                        f.canSettle = settle
                        f.xtermApp = xterm
                        f.type(script)
                        f.tick(400)
                        return f
                    }
                    let plain = run(false), inApp = run(true)
                    XCTAssertEqual(inApp.text, plain.text, "\(script) lag \(lag) settle \(settle)")
                    XCTAssertEqual(inApp.shown, plain.shown, "\(script) lag \(lag) settle \(settle)")
                    XCTAssertEqual(inApp.deletesSent, 0)
                    XCTAssertEqual(plain.terminalAsks, 0)
                    XCTAssertTrue(inApp.terminalAsks >= 1 && inApp.terminalAsks <= 2, "hỏi \(inApp.terminalAsks) lần cho \(script)")
                }
            }
        }
    }
}

// MARK: - Gõ nhầm rồi xoá, chữ bị xoá mà bộ gõ không thấy (rà mã nguồn 2026-12-22)

extension SessionTests {
    /// Terminal, mọi kiểu: gõ thừa một chữ làm từ thành phím thô ("tie61nj"), ⌫ ngay rồi gõ tiếp — từ phải có dấu như ở ô thường.
    /// Trước 1.15.7 bộ gõ thôi theo dõi từ ở phím ⌫ đó: "tie61ng" nằm lại trên dòng lệnh.
    func testTerminalTypoThenBackspace() {
        let cases: [(InputMethod, String, String)] = [
            (.vni, "tie61nj<g ", "tiếng "), (.vni, "d9a38nv<g ca61p ", "đẳng cấp "), (.vni, "d9a38nn<g ", "đẳng "),
            (.telex, "tieesnk<g ", "tiếng "), (.telex, "vieejtg< nam ", "việt nam "), (.telex, "hoafn< ", "hòa "),
        ]
        for style in TerminalStyle.allCases.filter { $0 != .before && $0 != .steps } where style != .lastInsert && style != .window {
            for (method, keys, want) in cases {
                let t = Shell()
                t.style = style
                t.options.method = method
                for k in keys { if k == "<" { t.backspace() } else { t.type(String(k)) } }
                XCTAssertEqual(t.text, want, "\(style) \(method) \(keys)")
            }
        }
        // Ghostty (mô hình keyDown thật của nó), nhịp thường.
        let ghostty = GhosttySim()
        ghostty.options.method = .vni
        ghostty.type("tie61nj"); ghostty.press(.backspace); ghostty.type("g "); ghostty.wait(0.1)
        XCTAssertEqual(ghostty.text, "tiếng ", "Ghostty")
        // iTerm2 (đọc được màn hình).
        let screen = ScreenTerminal()
        screen.type("tie61nj")
        if !screen.session.handle(.backspace, screen, options: screen.options, forceMarked: false, terminal: .inline) {
            screen.insertText("\u{7f}")
        }
        screen.echo(); screen.tick(120)
        screen.type("g ")
        XCTAssertEqual(screen.line, "tiếng ", "iTerm2")
        // Ô thường: đã đúng từ trước, phải giữ nguyên.
        let field = Field()
        field.options.method = .vni
        field.type("tie61nj"); field.backspace(); field.type("g ")
        XCTAssertEqual(field.text, "tiếng ", "ô thường")
    }

    /// Terminal: xoá nhiều hơn chữ gõ nhầm, xoá hết từ rồi gõ lại — sau MỖI phím dòng lệnh giống hệt ô thường (các ⌫ liền nhau
    /// sau chữ gõ nhầm bỏ từng PHÍM đã gõ, xem `Engine.rewind`).
    func testTerminalBackspacePastTheTypo() {
        for style in TerminalStyle.allCases.filter { $0 != .before && $0 != .steps } where style != .lastInsert && style != .window {
            for (method, keys) in [(InputMethod.vni, "tie61nj<<<<<<<"), (.vni, "tie61nj<<<n "), (.vni, "xin tie61nj<<<<<<<cha2o "),
                                   (.vni, "git tie61nj<<<<<<<status "), (.telex, "xin vieejtg<<<ts nam "), (.telex, "hoafn<<<ngj ")] {
                let t = Shell(), f = Field()
                t.style = style
                t.options.method = method
                f.options.method = method
                for (i, k) in keys.enumerated() {
                    if k == "<" { t.backspace(); f.backspace() } else { t.type(String(k)); f.type(String(k)) }
                    XCTAssertEqual(t.text, f.text, "\(style) \(method) \(keys.prefix(i + 1))")
                }
            }
        }
    }

    private func pace(_ f: Field, _ keys: String, _ gap: Double = 0.12) { for k in keys { f.now += gap; f.type(String(k)) } }

    /// Ô báo tức thì, chữ cuối bị xoá mà bộ gõ không thấy (⌘Z), lâu sau mới gõ tiếp: không phải ô báo chậm.
    func testUnseenUndoDoesNotTurnTheSentenceRaw() {
        for think in [0.6, 1.0, 5.0, 60.0] {
            let f = Field()
            f.options.method = .vni
            pace(f, "xin tie61nh")
            f.now += think
            f.units.removeLast(); f.sel = (f.units.count, 0)
            pace(f, "g vie65t nam d9e5p la81m va2 vui ")
            XCTAssertEqual(f.text, "xin tiếng việt nam đẹp lắm và vui ", "nghỉ \(think) s")
        }
    }

    /// Một chữ trong ô rỗng, ⌘A (bộ gõ không thấy), gõ lại: từ đầu tiên phải có dấu.
    func testSelectAllAfterOneLetter() {
        for (first, keys, method, want) in [("t", "d9a38ng ", InputMethod.vni, "đẳng "), ("t", "ddawngr ", .telex, "đẳng "),
                                            ("w", "ddawngr ", .telex, "đẳng ")] {
            let f = Field()
            f.options.method = method
            pace(f, first)
            f.now += 1
            f.selectAll()
            pace(f, keys)
            XCTAssertEqual(f.text, want, "\(first) ⌘A \(keys)")
        }
    }

    /// Tin nhắn một chữ "k", ⏎ lúc ô chưa báo chữ đó; nghỉ tay rồi gõ tin kế tiếp: con trỏ cũ không còn nói lên điều gì.
    func testStaleCaretExpiresAfterAPause() {
        let f = SlowField()
        f.options.method = .vni
        f.lag = 0.002
        f.type("ok ", every: 0.1); f.tick(0.2); f.appClears(); f.tick(1)
        f.lag = 0.12
        f.type("k", every: 0.1)
        f.tick(0.08)
        XCTAssertFalse(f.session.handle(.char("\r"), f, options: f.options, forceMarked: false))
        f.appClears()
        f.lag = 0.002
        f.tick(5)
        f.type("d9a38ng ca61p nhe1 ", every: 0.12)
        f.finish()
        XCTAssertEqual(f.text, "đẳng cấp nhé ")
    }

    /// Ô chat tự xoá trắng (⏎ bộ gõ không thấy) lúc từ cuối đang đi nguyên văn vì dài quá: tin sau vẫn có dấu.
    func testUntrackedWordDoesNotOutliveAClearedField() {
        let f = Field()
        f.options.method = .vni
        pace(f, "congratulation "); f.backspace(); pace(f, "s")
        f.now += 1; f.units = []; f.sel = (0, 0); f.now += 5
        pace(f, "d9a38ng ca61p ")
        XCTAssertEqual(f.text, "đẳng cấp ")
    }

    /// Xoá một vùng chọn ngay sau từ rồi gõ dấu: như xoá từng ký tự.
    func testResumeAfterDeletingASelection() {
        let f = Field()
        f.type("hoi abc")
        f.sel = (3, 4); f.backspace(); f.type("r")
        XCTAssertEqual(f.text, "hỏi")
    }

    /// TCVN3: gõ tiếp vào từ sau khi xoá dấu cách — dấu không được đặt lên chữ cuối như thể nó là cả từ.
    func testTcvn3ResumeSeesTheWholeWord() {
        let f = Field()
        f.options.charset = .tcvn3
        f.type("tooi "); f.backspace(); f.type("s")
        XCTAssertTrue(["t\u{AB}is", "t\u{E8}i"].contains(f.text), f.text)       // "t«is" (không đụng) hay "tèi" ("tối")
    }

    /// Bộ gõ được gắn lại đúng lúc đang giữ một phím chờ ô báo: phím đó không được mất.
    func testHeldLetterSurvivesReattach() {
        for keys in ["d9", "d9a"] {
            let f = SlowField()
            f.options.method = .vni
            f.lag = 0.001
            f.blackoutUntil = 0.2
            f.type(keys, every: 0.012)
            XCTAssertTrue(f.session.holding, keys)
            // GTVInput: `activateServer` chốt phím đang giữ rồi mới bắt đầu lại.
            if f.session.holding { f.session.commit(f) }
            f.session.reset()
            f.tick(0.4)
            XCTAssertTrue([keys, keys.replacingOccurrences(of: "d9", with: "đ")].contains(f.text), "\(keys) → \(f.text)")
        }
    }

    /// SDL 2 và các bản SDL 3 đầu (ô chat trong game): "con trỏ" ô báo là độ dài phần bộ gõ soạn lần gần nhất, không bao giờ về 0 —
    /// không được coi là con trỏ thật. (Bài này bị bỏ ở bc2097b; từ đó tới 1.15.6 cứ một từ có dấu lại một từ nguyên văn.)
    func testSDLStyleFakeCaretKeepsAllWords() {
        for (method, keys) in [(InputMethod.telex, "vieejt nam vieejt dduowcj caaps "), (.vni, "vie65t nam vie65t d9uo7c5 ca61p ")] {
            let f = CustomView(blind: false)
            f.sdl = true
            f.options.method = method
            f.type(keys)
            f.session.fieldChanged()                     // click trong cửa sổ: vẫn là ô đó
            f.type(method == .vni ? "tie61ng vie65t " : "tieengs vieejt ")
            XCTAssertTrue(f.text.hasSuffix("nam việt được cấp tiếng việt "), f.text)
        }
    }

    /// Ô cho đọc chữ mà con trỏ tình cờ đứng đúng ở độ dài từ vừa soạn: ô thật, gõ thẳng.
    func testReadableFieldIsNotTakenForSDL() {
        let f = CustomView(blind: false)
        XCTAssertTrue(f.session.handle(.char("v"), f, options: f.options, forceMarked: true))      // một từ được soạn: "v"
        f.session.commit(f)
        f.type(" "); f.caret = 1                                                                   // rồi click ngay sau chữ v
        f.session.fieldChanged()
        f.type("i")
        XCTAssertNil(f.marked)
    }

    /// Terminal bật "Soạn từng từ": chữ viết tắt toàn phụ âm vẫn gõ được đ ở giữa / cuối (VNĐ, TGĐ, HĐND).
    func testAbbreviationsInAComposingTerminal() {
        for (method, keys, want) in [(InputMethod.vni, "VND9 TGD9 BCD9 HD9ND ls VNDC ", "VNĐ TGĐ BCĐ HĐND ls VNDC "),
                                     (.telex, "VNDD TGDD ls -la git ", "VNĐ TGĐ ls -la git ")] {
            let t = Terminal()
            t.options.method = method
            t.type(keys)
            XCTAssertEqual(t.screen, want)
            XCTAssertEqual(t.marked, "")
        }
        let t = Terminal()                                // xoá lùi trong từ đã chốt rồi gõ tiếp: không soạn lại gì
        t.options.method = .vni
        t.type("VNC"); t.backspace(); t.type("D")
        XCTAssertEqual(t.screen, "VND")
    }
}
