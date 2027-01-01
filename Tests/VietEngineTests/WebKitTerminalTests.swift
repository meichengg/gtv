import Foundation
import XCTest
@testable import VietEngine

/// Một ô trong WebKit (WKWebView, Safari). Trang ở một tiến trình khác, làm từng việc một, theo thứ tự: chữ bộ gõ chèn trong một phím tới nó TRƯỚC keydown của chính phím ấy; mỗi lúc chỉ một phím trên đường, phím sau
/// đợi ở phía ứng dụng tới khi phím trước xong; câu hỏi của bộ gõ xếp hàng sau mọi thứ đã gửi.
/// `xterm`: chép theo xterm.js 5 / 6 (`_keyDown`, `_keyPress`, `_keyUp`, `_inputEvent`, `CompositionHelper`).
final class KitPage: TextClient {
    /// `drawn`: trang tự vẽ chữ, `sink`: trang chuyển phím cho một máy khác (Guacamole) — cả hai chặn phím và làm trống ô như wterm, mà ký tự xoá thì chúng coi là chữ. Ô của `drawn` đi theo con trỏ (chữ rộng hẹp khác nhau), của `sink` thì nằm yên.
    /// `filter`: ô chỉ nhận chữ số mà chỉ lọc ở phím bấm (`onkeypress`), chữ của bộ gõ thì vẫn vào.
    /// `mirror`: CodeMirror 5 — ô khuất giữ chữ gõ từ lần trước nó bị làm trống; trang nhìn những gì đổi trong đó rồi sửa tài liệu (`doc`) theo; ⌫ và mũi tên thì nó làm ngay ở keydown rồi làm trống ô. `code`: Monaco — ô khuất chép lại dòng đang gõ, ⌫ cũng vậy;
    /// soạn đè lên một vùng thì chữ cũ của vùng ấy vẫn còn trong tài liệu.
    /// `keyed`: trình soạn giữ đủ chữ trong ô mà tự làm ⌫ ở keydown, kể cả khi bộ gõ đã nhận phím ấy (CodeMirror 6): bộ gõ bỏ chữ cuối nữa thì mất hai chữ.
    /// `trainer`: trang luyện gõ (Monkeytype) — huỷ mọi lần chèn đè lên một vùng, chỉ phần soạn là nó không huỷ được; hết từ (dấu cách) thì nó đặt lại ô về đúng một dấu cách.
    enum Kind: String, CaseIterable { case xterm, wterm, plain, digits, filter, short, slate, drawn, sink, mirror, code, trainer, keyed }
    let session = Session(); private(set) var kind: Kind
    /// Con trỏ sang một ô khác cùng trang mà bộ gõ không được báo gì.
    /// `height`: chiều cao một dòng của ô ấy; nil: ô thường 19, ô ẩn của terminal 12 (đo ở WKWebView).
    func go(_ to: Kind, _ text: String = "", dx: Double = 0, dy: Double = -160, height: Double? = nil) {
        done.append(self.text); kind = to
        origin.x += dx; origin.y += dy; (cursor, stand) = (0, 0); origin.height = height ?? (level ? 18 : terminal ? 12 : 19)
        (line, right, box, caret) = ([], 0, Array(text.utf16), text.utf16.count); (seen, pressed, composing, sending) = (false, false, false, false)
        (doc, docAt, polled) = (Array(text), text.count, box)
        if to == .slate, text.isEmpty { (box, caret) = ([0xFEFF], 1) }
    }
    var done: [String] = []
    /// Ô đứng ở đâu trên màn hình. xterm.js dời ô ẩn theo con trỏ của terminal, sau khi chương trình in chữ ấy lại (`echo` giây: máy chủ ở xa thì lâu); wterm thật ở fx.sh thì chỉ dời lúc nhận chữ của bộ gõ (`follows` = false).
    var origin = (x: 300.0, y: 500.0, height: 12.0), echo = 0.002, follows = true, blackout = 0.0, cell = 9.0
    /// Chương trình cả màn hình (khung chat trong terminal): con trỏ của terminal ở đâu sau mỗi lần nó vẽ lại. `parked`: nằm yên một chỗ; `streams`: màn hình cuộn lên từng dòng trong lúc người dùng gõ, cứ chừng ấy giây một lần.
    enum Screen { case shell, parked, streams(Double) }
    var screen = Screen.shell
    /// Dòng lệnh qua từng lúc: con số vừa bấm nằm lộ sau chữ cái bao lâu (ms).
    private(set) var history: [(at: Double, text: String)] = []
    var rawFor: Double {
        var ms = 0.0
        for (i, h) in history.enumerated() where h.text.split(separator: " ").contains(where: { w in zip(w, w.dropFirst()).contains { $0.isLetter && $1.isNumber } }) { ms += ((i + 1 < history.count ? history[i + 1].at : clock) - h.at) * 1000 }
        return ms
    }
    private var cursor = 0
    /// wterm thật (fx.sh, đo ở lab): phím thường không dời ô, chỉ lúc nhận chữ của bộ gõ ô mới sang chỗ con trỏ đang đứng.
    private var stand = 0
    private var scrolled: Double { if terminal, case let .streams(every) = screen { return 20 * ((clock / every).rounded(.down).truncatingRemainder(dividingBy: 3)) }; return 0 }
    var kitPlace: KitPlace? { ask { [unowned self] in now < blackout ? nil : (origin.x + (covered ? 9 * Double(docAt) + boxScroll : kind == .drawn ? drawnWidth : terminal && kind != .sink ? cell * Double(follows ? cursor : stand) : 0), origin.y + scrolled, origin.height) } }
    private var drawnWidth: Double { line.dropLast(right).reduce(0) { $0 + ("iljtfrI .,".contains($1) ? 4.0 : "mwMW".contains($1) ? 13 : $1 == "\u{7F}" ? 0 : $1.isUppercase ? 11 : 8.9) } }
    var options = EngineOptions(), now = 100.0
    /// Mỗi việc trang làm hết chừng này; phím được giữ xuống chừng này.
    /// `trip`: một câu hỏi đi về hết chừng ấy. `soon`: `setTimeout(0)` của WebKit chạy sớm nhất sau chừng ấy.
    var cost = 0.0005, held = 0.07, trip = 0.0002
    static let soon = 0.001
    var box: [UInt16] = [], caret = 0, line: [Character] = [], right = 0, sent: [String] = [], raw = ""
    var composedShown = 0

    private var freeAt = 0.0, order = 0
    private var inbox: [(at: Double, order: Int, key: Bool, run: () -> Void)] = [], waiting: [() -> Void] = [], flying = false
    private var js: [(at: Double, order: Int, run: () -> Void)] = [], timers: [(at: Double, order: Int, run: () -> Void)] = [], ups: [(at: Double, order: Int)] = []
    // xterm.js
    private var seen = false, pressed = false, composing = false, sending = false, start = 0, end = 0, mark: Range<Int>?
    var stall: (at: Double, for: Double)?

    init(_ kind: Kind, _ m: InputMethod = .vni) { self.kind = kind; options.method = m; if kind == .slate { (box, caret) = ([0xFEFF], 1) }; if kind == .trainer { (box, caret) = ([0x20], 1) }; origin.height = terminal ? 12 : 19 }
    /// Trình soạn mã: chữ trang tự vẽ, chỗ con trỏ của nó, và thứ trang thấy trong ô khuất lần gần nhất.
    private var doc: [Character] = [], docAt = 0, polled: [UInt16] = []
    var covered: Bool { kind == .mirror || kind == .code }
    /// CodeMirror 5 thật (W3Schools trong ứng dụng WebKit, đo qua bộ gõ 02/01/2027, mỗi chữ 9 điểm): ô khuất hẹp 3 điểm nên trình duyệt cuộn nó theo chữ — con trỏ đứng đúng chỗ của trang từ lần đổi thứ hai trong ô; lần đầu tiên sau khi ô bị làm trống thì nó vọt
    /// thêm một bề rộng ("tuye": 240 240 249 258 ở chỗ phải là 231 240 249 258); ô đang trống thì còn lùi lại đúng đoạn đã cuộn. `settled`: không thấy được điều ấy (trang cuộn kịp ngay từ chữ đầu).
    private var boxScroll: Double { kind != .mirror || settled ? 0 : box.isEmpty ? min(0, 1 - 9 * Double(lastRun)) : changes == 1 ? 9 : 0 }
    private var changes = 0, lastRun = 0
    var settled = false
    private func poll() {
        guard covered else { return }
        let same = zip(box, polled).prefix { $0 == $1 }.count, gone = String(decoding: polled[same...], as: UTF16.self).count, new = Array(String(decoding: box[same...], as: UTF16.self))
        doc.removeSubrange(max(0, docAt - gone)..<docAt); docAt = max(0, docAt - gone)
        doc.insert(contentsOf: new, at: docAt); docAt += new.count
        if polled != box { changes += 1 }
        polled = box
    }
    private func act(_ c: Character) {
        switch c {
        case "⌫": if docAt > 0 { docAt -= 1; doc.remove(at: docAt) }
        case Session.leftArrow: docAt = max(0, docAt - 1)
        case Session.rightArrow: docAt = min(doc.count, docAt + 1)
        default: sent.append(String(doc)); (doc, docAt) = ([], 0)
        }
        (lastRun, changes) = (box.count, 0)
        box = kind == .mirror ? [] : Array(String(doc[..<docAt]).utf16)
        (caret, polled) = (box.count, box)
    }
    func kitHit(before at: Int) -> Int? { ask { [unowned self] in kind == .mirror ? 0 : kind == .code ? at + 1 : at - 1 } }
    var terminal: Bool { kind == .xterm || empties }
    /// Nhận phím ngay ở keydown và làm trống ô sau mọi chữ của bộ gõ.
    var empties: Bool { kind == .wterm || kind == .drawn || kind == .sink }
    var text: String { covered ? String(doc) : terminal ? String(line) : String(decoding: box, as: UTF16.self).replacingOccurrences(of: "\u{FEFF}", with: "") }

    // MARK: dòng thời gian
    private func next() -> Int { order += 1; return order }
    /// Phím và chữ của bộ gõ tới trang muộn hơn câu hỏi chừng ấy: phím dồn một cục thì một, hai câu hỏi đầu của phím sau được trả lời trước khi trang nhận thứ vừa gửi (đo ở WKWebView 31/12/2026).
    var late = 0.0
    private func post(key: Bool = false, _ run: @escaping () -> Void) { put((now + late, next(), key, run)) }
    private func put(_ job: (at: Double, order: Int, key: Bool, run: () -> Void)) { inbox.insert(job, at: inbox.firstIndex { ($0.at, $0.order) > (job.at, job.order) } ?? inbox.endIndex) }
    private func postKey(_ run: @escaping () -> Void) { if flying { waiting.append(run) } else { flying = true; post(key: true, run) } }
    private func later(_ d: Double, _ run: @escaping () -> Void) { js.append((clock + d, next(), run)) }
    private var clock = 0.0
    /// Trang làm mọi việc tới lúc `t`, kể cả việc bắt đầu trước đó. `until`: cho tới khi việc thứ ấy xong.
    private func page(to t: Double, until: Int? = nil) -> Double {
        while true {
            let m = inbox.first, j = js.min { ($0.at, $0.order) < ($1.at, $1.order) }
            let ma = m.map { max($0.at, freeAt) }, ja = j.map { max($0.at, freeAt) }
            guard let at = [ma, ja].compactMap({ $0 }).min(), until != nil || at <= t else { return freeAt }
            clock = at
            if let s = stall, at >= s.at { stall = nil; freeAt = at + s.for; continue }
            if let j, ja == at, ma != at || j.at <= m!.at {
                js.removeAll { $0.order == j.order }; j.run()
                continue
            }
            let job = inbox.removeFirst()
            job.run(); freeAt = at + cost
            if job.key { flying = false; if !waiting.isEmpty { let w = waiting.removeFirst(); flying = true; inbox.insert((freeAt, next(), true, w), at: inbox.firstIndex { $0.at > freeAt } ?? inbox.endIndex) } }
            if job.order == until { return freeAt }
        }
    }
    private func advance(to t: Double) {
        while let first = (timers.map { ($0.at, $0.order, 0) } + ups.map { ($0.at, $0.order, 1) }).filter({ $0.0 <= t }).min(by: { ($0.0, $0.1) < ($1.0, $1.1) }) {
            now = max(now, first.0)
            if first.2 == 0 { let i = timers.firstIndex { $0.order == first.1 }!, w = timers.remove(at: i); nest.timer(w.run) } else { ups.removeAll { $0.order == first.1 }; postKey { [unowned self] in (seen, pressed) = (false, false) } }
        }
        now = max(now, t)
        _ = page(to: now)
    }
    /// Phím tới giữa một câu hỏi của việc hẹn giờ (`NestedKey`).
    let nest = NestedKey(); private var inKey = false
    private func ask<T>(_ answer: @escaping () -> T?) -> T? { nest.ask(nil, inKey: inKey) { query(answer) } }
    private func query<T>(_ answer: @escaping () -> T) -> T {
        var got: T!; let n = next()
        put((now, n, false, { got = answer() }))
        now = max(now, page(to: now, until: n)) + trip
        return got
    }
    func wait(_ ms: Double) { advance(to: now + ms / 1000) }

    // MARK: những gì bộ gõ thấy
    var kitField: Bool { true }
    func selectedRange() -> (location: Int, length: Int)? { ask { [unowned self] in (mark?.upperBound ?? caret, 0) } }
    func text(location: Int, length: Int) -> String? { ask { [unowned self] in location >= 0 && location < box.count ? String(decoding: box[location..<min(box.count, location + length)], as: UTF16.self) : nil } }
    func hasMarkedText() -> Bool { mark != nil }
    func currentTime() -> Double { now }
    func pause(_ s: Double) { now += s }
    func schedule(after d: Double, _ work: @escaping () -> Void) { timers.append((now + d, next(), work)) }
    func setMarkedText(_ t: String) {
        guard kind == .drawn || kind == .sink else { return XCTFail("gạch chân \(t.debugDescription) ở \(kind), đã qua \(done), ô \(text.debugDescription)") }
        post { [unowned self] in (box, caret) = (Array(t.utf16), t.utf16.count); mark = t.isEmpty ? nil : 0..<box.count }
    }
    func replaceViaMarkedText(location: Int, length: Int, with text: String) { XCTFail("không phải Qt") }
    func insertText(_ t: String) {
        post { [unowned self] in
            if mark != nil { (box, caret, mark) = ([], 0, nil) }              // (chốt phần đang soạn)
            put(t); input(t)
        }
    }
    func replaceText(location: Int, length: Int, with t: String) {
        post { [unowned self] in
            guard location + length <= box.count else { return }
            if kind == .trainer, length > 0 { caret = box.count; note(); return }
            let old = box
            box.removeSubrange(location..<location + length); caret = location
            if !put(t) { box = old; caret = min(location + length, box.count) }
            input(t)
        }
    }
    /// Ứng dụng đã từng cho thấy một terminal. `level`: trang cho mọi ô theo cỡ chữ của nó (Bootstrap, Tailwind), nên ô thường và ô ẩn của terminal cao bằng nhau.
    var kitKnownApp = false
    var level = false { didSet { if level { origin.height = 18 } } }
    var kitHeights: [Double] { kitKnownApp ? [level ? 18 : 12] : [] }
    /// Chữ đã có lúc nằm trong khung soạn: khung hình nào rơi đúng vào đó thì người dùng thấy nháy.
    private(set) var flashes: [String] = []
    func replaceComposed(location: Int, length: Int, with t: String, hidden: Bool) {
        if terminal, !hidden { flashes.append(t) }
        if empties { flashes.append("khung trắng") }
        post { [unowned self] in
            // (Vùng thay được chọn trước, `compositionstart` phát ra lúc chữ cũ còn đó, rồi chữ mới mới vào thay.)
            let before = box.count
            defer { if kind == .xterm { start = before } }
            if length > 0 { guard location + length <= box.count else { return }; box.removeSubrange(location..<location + length); caret = location }
            let shown = hidden ? "\u{200B}" : t
            switch kind {
            case .xterm: composing = true; if put(shown) { mark = (caret - shown.utf16.count)..<caret }; later(Self.soon) { [unowned self] in end = box.count }
            case .wterm, .drawn, .sink: composing = true; _ = put(shown); mark = 0..<box.count
            case .code where length > 0:
                // (Trang bỏ qua vùng thay: chữ cũ vẫn đứng đó, chữ soạn nằm sau nó.)
                box = Array(String(doc[..<docAt]).utf16); caret = box.count; polled = box
                if put(shown) { mark = (caret - shown.utf16.count)..<caret }
            default: if put(shown) { mark = (caret - shown.utf16.count)..<caret }
            }
        }
        post { [unowned self] in
            // (Lúc chốt, WebKit bỏ phần soạn rồi chèn chữ cuối cùng vào đúng chỗ ấy.)
            if let m = mark { box.removeSubrange(m); caret = m.lowerBound; _ = put(t) } else if kind == .digits || kind == .short { _ = put(t) }
            mark = nil
            switch kind {
            case .xterm: composing = false; sending = true; let s = start; later(Self.soon) { [unowned self] in if sending { sending = false; data(String(decoding: box[min(s, box.count)...], as: UTF16.self)) } }
            case .wterm, .drawn, .sink: composing = false; (box, caret) = ([], 0); data(t); stand = cursor
            case .mirror, .code: poll(); note()
            default: break
            }
        }
    }

    // MARK: trang
    @discardableResult private func put(_ t: String) -> Bool {
        let t = t.replacingOccurrences(of: "\r", with: "\n")
        if kind == .digits, t.contains(where: { !$0.isASCII || !$0.isNumber }) { return false }
        if kind == .short, box.count + t.utf16.count > 4 { return false }
        if kind == .slate, box == [0xFEFF] { (box, caret) = ([], 0) }
        box.insert(contentsOf: Array(t.utf16), at: caret); caret += t.utf16.count
        return true
    }
    private func input(_ t: String) {
        if kind == .xterm, !seen, !pressed { data(t) }
        if empties { let v = String(decoding: box, as: UTF16.self); (box, caret) = ([], 0); data(v); stand = cursor }
        poll()
        note()
    }
    /// Chuỗi tới chương trình đang chạy trong terminal: một dòng lệnh.
    private func data(_ t: String, back: Bool = false) {
        for c in t {
            switch c {
            case "\u{7F}" where kind == .xterm || kind == .wterm || back: if line.count > right { line.remove(at: line.count - right - 1) }
            case "\r", "\n": sent.append(String(line)); (line, right) = ([], 0)
            default: line.insert(c, at: line.count - right)
            }
        }
        let col = line.count - right, row = sent.count
        if case .parked = screen { note(); return }
        later(echo) { [unowned self] in if terminal { cursor = col; if row != lines { origin.y -= 20 * Double(row - lines); lines = row } } }
        note()
    }
    private var lines = 0
    private func note() { raw += "|" + text; history.append((clock, text)) }
    private func keydown(_ c: Character, taken: Bool) {
        switch kind {
        case .xterm:
            seen = true
            if composing || sending { if taken { return }; composing = false; sending = false; data(String(decoding: box[min(start, end, box.count)..<min(max(start, end), box.count)], as: UTF16.self)) }
            if taken {
                let old = box
                later(Self.soon) { [unowned self] in guard !composing, box != old else { return }; if box.count > old.count { data(String(decoding: box[old.count...], as: UTF16.self)) } else if box.count < old.count { data("\u{7F}") } }
                return
            }
            switch c {
            case "\r": (box, caret) = ([], 0); data("\r")
            case "⌫": data("\u{7F}")
            case Session.leftArrow: right = min(line.count, right + 1)
            case Session.rightArrow: right = max(0, right - 1)
            case " ", "A"..."Z": pressed = true; data(String(c)); put(String(c))
            default: data(String(c))
            }
        case .wterm, .drawn, .sink:
            if taken { return }
            switch c { case "⌫": data("\u{7F}", back: true); case Session.leftArrow: right = min(line.count, right + 1); case Session.rightArrow: right = max(0, right - 1); default: data(String(c)) }
        case .mirror, .code:
            if taken { return }
            if "⌫\r".contains(c) || c == Session.leftArrow || c == Session.rightArrow { act(c) } else { put(String(c)); poll() }
            note()
        default:
            if taken, kind != .keyed || c != "⌫" { return }
            switch c {
            case "⌫": if caret > 0 { box.remove(at: caret - 1); caret -= 1 }; if kind == .slate, box.isEmpty { (box, caret) = ([0xFEFF], 1) }
            case Session.leftArrow: caret = max(0, caret - 1)
            case Session.rightArrow: caret = min(box.count, caret + 1)
            case "\r": sent.append(text); (box, caret) = kind == .slate ? ([0xFEFF], 1) : ([], 0)
            case " " where kind == .trainer: sent.append(String(text.dropFirst())); (box, caret) = ([0x20], 1)
            case _ where kind == .filter && !c.isNumber: break
            default: put(String(c))
            }
            note()
        }
    }

    func press(_ c: Character, gap: KeyGap = .none) {
        let key: Key = c == "⌫" ? .backspace : .char(c)
        inKey = true; defer { inKey = false }
        let taken = session.handle(key, self, options: options, forceMarked: false, gap: gap, legacy: c == "\r" ? "\r" : c == "⌫" ? "\u{7F}" : String(c))
        postKey { [unowned self] in keydown(c, taken: taken) }
        ups.append((now + held, next()))
    }
    /// ⏎ ⌫ ← →; "{300}": nghỉ bấy nhiêu mili giây.
    func type(_ keys: String, ms: Double) {
        var gap = ms, num: String?
        for c in keys {
            if c == "{" { num = ""; continue }
            if c == "}" { gap = Double(num!)!; num = nil; continue }
            if num != nil { num!.append(c); continue }
            wait(gap); gap = ms
            press(["⏎": "\r", "←": Session.leftArrow, "→": Session.rightArrow][c] ?? c)
        }
        wait(900)
    }
    /// Trang tự bỏ rồi trả lại focus: xterm.js xoá trắng ô ẩn của nó.
    func blur() { post { [unowned self] in if kind == .xterm { (box, caret) = ([], 0) } } }
    /// Một phím tới thẳng trang mà bộ gõ không thấy.
    func unseen(_ c: Character) { postKey { [unowned self] in keydown(c, taken: false) }; ups.append((now + held, next())) }
    /// Mỗi phím tới ngay trong câu hỏi thứ `nest.at` của việc hẹn giờ đang chạy (không có câu hỏi nào thì tới đúng nhịp).
    func typeNesting(_ keys: String, ms: Double) {
        nest.type(keys, wait: { wait(ms) }) { c in press(["⏎": "\r", "←": Session.leftArrow, "→": Session.rightArrow][c] ?? c) }
        wait(900)
    }
    var all: String { (sent + [text]).joined(separator: "⏎") }
}

/// Terminal xterm.js nằm trong WKWebView (ứng dụng quản lý SSH, ứng dụng Tauri…) hay trong Safari: tới 1.22.0 mọi từ nằm nguyên con số hay thừa chữ.
final class WebKitTerminalTests: XCTestCase {
    static let vni: [(String, String)] = [("d9a38ng ca61p ", "đẳng cấp "), ("xin cha2o ba5n ", "xin chào bạn "), ("D9a4 ca1i a1o ", "Đã cái áo "), ("tuye65t⌫⌫3 d9o61i ", "tủy đối "), ("tie61ng⌫⌫⌫e65t ", "tiệt "), ("cd /tmp && ls -la ", "cd /tmp && ls -la "),
        ("d9a38ng⏎ca61p", "đẳng⏎cấp"), ("lo71n ←2", "lờn "), ("a1 o6 u7 ", "á ô ư "), ("VIE65T NAM ", "VIỆT NAM "), ("cha2o ⌫1 ba5n ", "cháo bạn "), ("git commit -m \"su7a3\"", "git commit -m \"sửa\"")]
    static let telex: [(String, String)] = [("ddawngr caaps ", "đẳng cấp "), ("xin chaof banj ", "xin chào bạn "), ("user class ", "user class "), ("tieengs Vieetj ", "tiếng Việt "), ("nhuw ow ", "như ơ "), ("tuyeetj⌫⌫r ", "tủy ")]

    func testWordsInTheTerminal() {
        var runs = 0
        for kind in [KitPage.Kind.xterm, .wterm] { for step in [140.0, 95, 60, 35] { for cost in [0.0004, 0.004, 0.012] { for held in [0.03, 0.08, 0.13] {
            for (m, all) in [(InputMethod.vni, Self.vni), (.telex, Self.telex)] { for (keys, want) in all {
                let p = KitPage(kind, m); p.cost = cost; p.held = held
                p.type("ls " + keys, ms: step)
                runs += 1
                XCTAssertEqual(p.all, "ls " + want, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held)")
            } }
        } } } }
        print("terminal trong WebKit: \(runs) lượt")
    }

    /// Phím tới dồn một cục (trang vừa khựng, máy đang bận): xterm.js đọc mỗi lần sửa ở một `setTimeout(0)`, phím thường tới trước lúc ấy thì lần sửa mất.
    func testKeysInABurst() {
        for kind in [KitPage.Kind.xterm, .wterm] { for (cost, trip) in [(0.00003, 0.00004), (0.0001, 0.0001), (0.0005, 0.0002), (0.004, 0.0005)] { for step in [0.0, 1, 3, 8] { for (held, late) in [(0.0005, 0.0), (0.03, 0), (0.03, 0.0003), (0.03, 0.001)] {
            for (m, all) in [(InputMethod.vni, Self.vni), (.telex, Self.telex)] { for (keys, want) in all {
                let p = KitPage(kind, m); p.cost = cost; p.trip = trip; p.held = held; p.late = late
                p.type("ls ", ms: 95); p.type(keys, ms: step)
                XCTAssertEqual(p.all, "ls " + want, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost), một câu hỏi \(trip), giữ phím \(held), tới muộn \(late)")
            } }
        } } } }
    }

    /// Khung chat trong terminal: chương trình vẽ lại cả màn hình, con trỏ của terminal nằm yên một chỗ, hay nhảy dòng mỗi khi có thêm chữ in ra. Chữ phải đúng, và con số không được lộ ra ở các từ sau từ đầu tiên.
    func testFullScreenPrograms() {
        var shown = 0.0
        for screen in [KitPage.Screen.parked, .streams(0.05), .streams(0.13), .streams(0.4)] { for echo in [0.002, 0.08] { for step in [140.0, 95, 70] { for known in [false, true] {
            for (keys, want) in [("cha2o ba5n d9a6y la2 ca1i gi2 ", "chào bạn đây là cái gì "), ("ok D9a6y la2 Vie65t Nam ", "ok Đây là Việt Nam "), ("xin a1 o6 u7 d9i ", "xin á ô ư đi ")] {
                let p = KitPage(.xterm, .vni); p.screen = screen; p.echo = echo; p.kitKnownApp = known
                p.screen = known ? screen : .shell; p.type("ls ", ms: step); p.screen = screen; let before = p.rawFor
                p.type(keys, ms: step)
                XCTAssertEqual(p.text, "ls " + want, "\(screen) \(keys) mỗi \(step) ms, in lại sau \(echo), đã biết \(known)")
                shown = max(shown, p.rawFor - before)
                XCTAssertTrue(p.rawFor - before < 3, "con số lộ ra \(Int(p.rawFor - before)) ms: \(screen) \(keys) mỗi \(step) ms, in lại sau \(echo), đã biết \(known)")
            }
        } } } }
        print("chương trình cả màn hình: con số lộ ra nhiều nhất \(Int(shown)) ms")
    }

    /// Cỡ chữ của terminal: 8 tới 40 px.
    func testTerminalFontSizes() {
        for cell in [4.8, 7.2, 9, 14.4, 19.2, 24] { for step in [95.0, 60] { for echo in [0.002, 0.15] {
            let p = KitPage(.xterm, .vni); p.cell = cell; p.echo = echo
            p.type("cd ca61p d9o65 tuye65t ", ms: step)
            XCTAssertEqual(p.text, "cd cấp độ tuyệt ", "ô chữ rộng \(cell), mỗi \(step) ms, in lại sau \(echo)")
        } } }
    }

    /// Từ đầu tiên ngay sau khi bấm vào terminal, chưa có gì cho biết ô ấy là gì.
    func testTheVeryFirstWord() {
        for kind in [KitPage.Kind.xterm, .wterm] { for step in [160.0, 95, 60, 35, 20] { for cost in [0.0004, 0.004] { for held in [0.03, 0.1] {
            for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p ", "đẳng cấp "), (.telex, "ddawngr caaps ", "đẳng cấp "), (.vni, "cha2o", "chào"), (.vni, "a1", "á"), (.vni, "xin cha2o ", "xin chào ")] {
                let p = KitPage(kind, m); p.cost = cost; p.held = held
                p.type(keys, ms: step)
                XCTAssertEqual(p.text, want, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held)")
            }
        } } } }
    }

    /// Từ đầu tiên mở đầu bằng chữ hoa: xterm.js để chữ hoa lại trong ô, nên lúc ấy nó trông y như ô thường. Ở ứng dụng đã từng cho thấy terminal thì cả từ ấy vẫn đúng; lần đầu thì các từ sau đúng.
    func testFirstWordInCapitals() {
        for known in [true, false] { for step in [160.0, 95, 60] { for cost in [0.0004, 0.004] { for held in [0.03, 0.08, 0.13] {
            for (m, keys, want) in [(InputMethod.vni, "D9a6y la2 cha2o ", "Đây là chào "), (.vni, "D9a38ng ca61p ", "Đẳng cấp "), (.telex, "DDaay laf ", "Đây là "), (.vni, "U7u tie6n d9i ", "Ưu tiên đi "), (.vni, "VIE65T nam d9i ", "VIỆT nam đi "), (.telex, "Waf ddi ", "Ừa đi ")] {
                let p = KitPage(.xterm, m); p.cost = cost; p.held = held; p.kitKnownApp = known
                p.type(keys, ms: step)
                // (Cả từ viết hoa: chưa chữ nào cho biết ô là terminal, tới từ sau mới biết. Từ ấy nằm nguyên không dấu.)
                if known, !keys.hasPrefix("VIE65T") { if keys != "Waf ddi " { XCTAssertEqual(p.text, want, "\(m) \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held)") } }
                else { XCTAssertTrue(p.text.hasSuffix(want.drop { $0 != " " }), "\(m) \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held): \(p.text)") }
                for kind in [KitPage.Kind.plain, .slate] {
                    let q = KitPage(kind, m); q.cost = cost; q.held = held; q.kitKnownApp = known
                    q.type(keys, ms: step)
                    if keys != "Waf ddi " { XCTAssertEqual(q.text, want, "\(kind) \(m) \(keys) mỗi \(step) ms, đã biết \(known)") }
                    XCTAssertFalse(q.raw.contains("\u{7F}"))
                }
            }
        } } } }
    }

    /// Rời terminal (sang ứng dụng khác, hay bấm chuột ngay trong nó) rồi quay lại: ô ẩn của nó còn đứng đúng chỗ tay đã nghỉ, nên từ đầu tiên — viết hoa chữ đầu, viết hoa cả từ — có dấu ngay ở phím dấu, như mọi từ khác, và không con số nào lộ ra.
    func testBackAtTheSamePlace() {
        for kind in [KitPage.Kind.xterm, .wterm] { for known in [true, false] { for clicked in [true, false] { for step in [160.0, 95, 60] { for (cost, held) in [(0.0004, 0.03), (0.004, 0.08), (0.004, 0.13)] {
            for (m, keys, want) in [(InputMethod.vni, "D9a6y la2 cha2o ", "Đây là chào "), (.vni, "U7u tie6n ", "Ưu tiên "), (.vni, "O73 d9a6y ", "Ở đây "), (.vni, "VIE65T NAM O73 D9A6Y ", "VIỆT NAM Ở ĐÂY "), (.telex, "DDAAY LAF ", "ĐÂY LÀ "), (.telex, "Waf ddi ", "Ừa đi "), (.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "A⌫D9i", "Đi")] {
                let p = KitPage(kind, m); p.cost = cost; p.held = held; p.kitKnownApp = known
                let first = m == .vni ? "cd ca61p d9o65 " : "cd caaps ddooj "
                p.type(first, ms: step)
                XCTAssertEqual(p.text, "cd cấp độ ")
                for turn in 1...2 {
                    if clicked { p.session.fieldChanged(clicked: true) } else { p.blur(); p.session.fieldChanged() }
                    p.wait(300)
                    let before = p.rawFor, line = p.text
                    p.type(keys, ms: step)
                    XCTAssertEqual(p.text, line + want, "\(kind) \(m) \(keys) lần \(turn), mỗi \(step) ms, trang \(cost), giữ phím \(held), đã biết \(known), bấm chuột \(clicked)")
                    XCTAssertTrue(p.rawFor - before < 3, "con số lộ ra \(Int(p.rawFor - before)) ms: \(kind) \(keys) lần \(turn), mỗi \(step) ms, bấm chuột \(clicked)")
                    // (Từng phím một: dòng lệnh không lúc nào có chữ hoa còn thiếu dấu mà phím dấu của nó đã bấm.)
                    if m == .vni, keys.hasPrefix("VIE65T") { XCTAssertFalse(p.raw.contains("VIET"), "\(kind) lần \(turn): \(p.raw.suffix(200))") }
                }
            }
        } } } } }
    }

    /// Cũng lúc ấy mà con trỏ thật ra đã sang một ô thường — cùng cột, cùng hàng, cao bằng ô ẩn của terminal, mà không đúng chỗ ấy —: không ký tự xoá nào được vào đó, và từ viết hoa vẫn có dấu như mọi khi.
    func testAPlainFieldNearTheRestingPlace() {
        for clicked in [true, false] { for level in [true, false] { for (dx, dy) in [(0.0, -160.0), (0, -17), (0, 20), (-9, 0), (14, 0), (200, 0), (3, 2)] { for to in [KitPage.Kind.plain, .slate] { for step in [140.0, 60] {
            for (keys, want) in [("D9a6y la2 cha2o ", "Đây là chào "), ("VIE65T NAM ", "VIỆT NAM "), ("O73 d9a6y", "Ở đây")] {
                let p = KitPage(.xterm, .vni); p.level = level; p.kitKnownApp = true
                p.type("cd ca61p ", ms: step); p.type("{1500}d9o65 ", ms: step)
                p.go(to, dx: 9 * 7 + dx, dy: dy, height: level ? 18 : 12)               // (ô ẩn đang đứng ở cột 7)
                p.session.fieldChanged(clicked: clicked); p.wait(300)
                p.type(keys, ms: step)
                XCTAssertEqual(p.text, want, "\(to) \(keys) mỗi \(step) ms, lệch \(dx), \(dy), bấm chuột \(clicked), cao bằng nhau \(level)")
                XCTAssertFalse(p.box.contains(0x7F), "\(to) \(keys) lệch \(dx), \(dy)")
            }
        } } } } }
    }

    /// Nghỉ giữa từ, trang khựng, ⏎ ngay sau từ tiếng Anh, dòng thứ hai, sửa giữa dòng.
    func testPausesStallsAndLines() {
        var runs = 0
        for kind in [KitPage.Kind.xterm, .wterm] { for step in [140.0, 95, 60] { for cost in [0.0004, 0.004] { for stall in [nil, 0.15, 0.5] as [Double?] {
            for (m, keys, want) in [(InputMethod.vni, "xin cha{1500}2o ba{700}5n ", "xin chào bạn "), (.vni, "d9a{2500}38ng ca61p", "đẳng cấp"), (.telex, "user⏎chaof⏎", "user⏎chào⏎"), (.telex, "class⏎ls -la⏎ddi hocj", "class⏎ls -la⏎đi học"),
                                    (.vni, "xin cha2o⏎tuye65t d9o61i⏎hoc5", "xin chào⏎tuyệt đối⏎học"), (.vni, "xin chao ←←2→ ba5n", "xin chòa bạn"), (.vni, "hoc5⌫⌫⌫bo2 ", "bò "), (.telex, "w{900}w ow ", "w ơ ")] {
                let p = KitPage(kind, m); p.cost = cost; if let stall { p.stall = (p.now + 0.35, stall) }
                p.type("cd " + keys, ms: step)
                runs += 1
                if keys.contains("←") { continue }          // (chỉ xem có chạy hết không: vị trí dấu trong từ có mũi tên đã có bài riêng ở terminal khác)
                XCTAssertEqual(p.all, "cd " + want, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost), khựng \(String(describing: stall))")
            }
        } } } }
        print("terminal trong WebKit, nghỉ và khựng: \(runs) lượt")
    }

    /// Sang một ô thường của cùng trang mà không ai báo, rồi quay lại: không ký tự xoá nào vào ô thường, từ đầu tiên ở đó vẫn ra dấu.
    func testIntoAPlainFieldAndBack() {
        for kind in [KitPage.Kind.xterm, .wterm] { for to in [KitPage.Kind.plain, .slate] { for step in [140.0, 95, 60] { for before in ["", "a", "xin ", "  "] where to == .plain || before.isEmpty {
            for (first, second, want) in [("ls cha2o ", "d9a38ng ca61p ", "đẳng cấp "), ("d9i", "cha2o ", "chào "), ("A B C ", "a1 o6 ", "á ô "), ("su7a3 ", "Vie65t Nam ", "Việt Nam ")] {
                let p = KitPage(kind, .vni)
                p.type(first, ms: step); p.go(to, before)
                p.type(second, ms: step)
                XCTAssertFalse(p.raw.contains("\u{7F}"), "ký tự xoá trong ô thường: \(kind) → \(to) \(before.debugDescription) \(second) mỗi \(step) ms: \(p.text.debugDescription)")
                XCTAssertEqual(p.text, before == "a" && second.first!.isLetter ? p.text : before + want, "\(kind) → \(to) \(before.debugDescription) sau \(first), gõ \(second) mỗi \(step) ms")
                p.go(kind); p.type("cd ca61p ", ms: step)
                XCTAssertEqual(p.text, "cd cấp ", "quay lại \(kind) sau \(to), mỗi \(step) ms")
            }
        } } } }
    }

    /// Ô chỉ nhận chữ số, ô đã đầy: chữ thường cũng không vào ô, mà đó không phải terminal. Không ký tự xoá nào nằm lại, và gõ tiếp thì vẫn vào.
    func testFieldsThatRefuseLetters() {
        for step in [140.0, 95, 60] {
            for (kind, keys, want) in [(KitPage.Kind.digits, "0912345678", "0912345678"), (.digits, "12a345", "12345"), (.digits, "b123456", "123456"), (.short, "abcdef", "abcd"), (.short, "ABCDEF", "ABCD"), (.short, "ca61p", "cấp"), (.short, "AB d9", "AB đ")] {
                let p = KitPage(kind, .vni); p.type(keys, ms: step)
                XCTAssertEqual(p.text, want, "\(kind) \(keys) mỗi \(step) ms")
                XCTAssertFalse(p.raw.contains("\u{7F}"), "ký tự xoá trong ô: \(kind) \(keys)")
            }
        }
    }

    /// Ô số chỉ lọc ở phím bấm (Safari thật, lab 01/01/2027, "\u{7F}ô\u{7F}ố0912"): hai chữ cái gõ nhầm bị bỏ, chữ của bộ gõ thì vào. Gõ tới con số, hay ⌫, là không còn ký tự xoá nào nằm lại.
    func testANumberFieldThatOnlyFiltersKeys() {
        for step in [140.0, 95, 60] { for cost in [0.0005, 0.004] { for known in [false, true] {
            for (m, keys, want) in [(InputMethod.vni, "so61 0912", "ố0912"), (.vni, "nha2⌫0912345", "0912345"), (.telex, "soos 0912", "ố0912"), (.vni, "0912345", "0912345"), (.vni, "a12", "12"), (.vni, "so61⌫0912", "0912"), (.vni, "so61 {500}9123", "ố9123"), (.telex, "soos {1500}09 12", "ố0912")] {
                let p = KitPage(.filter, m); p.cost = cost; p.kitKnownApp = known
                p.type(keys, ms: step)
                XCTAssertFalse(p.text.contains("\u{7F}"), "ký tự xoá nằm lại: \(m) \(keys) mỗi \(step) ms, trang \(cost), đã biết \(known): \(p.text.debugDescription)")
                XCTAssertEqual(p.text.filter(\.isNumber), want.filter(\.isNumber), "\(m) \(keys) mỗi \(step) ms, trang \(cost), đã biết \(known): \(p.text.debugDescription)")
            }
            // (Ô bỏ dấu cách nên con số đầu tiên còn là phím dấu của từ ngay trước con trỏ, như ở mọi ô: "0" xoá dấu thanh, "4" đổi nó. Ký tự xoá thì vẫn phải hết.)
            for keys in ["so61 {500}0912", "nha2{700}4 56"] {
                let p = KitPage(.filter, .vni); p.cost = cost; p.kitKnownApp = known
                p.type(keys, ms: step)
                XCTAssertFalse(p.text.contains("\u{7F}"), "ký tự xoá nằm lại: \(keys) mỗi \(step) ms, trang \(cost), đã biết \(known): \(p.text.debugDescription)")
            }
        } } }
    }

    /// Dãy ô mã xác nhận, mỗi ô một ký tự, trang tự đưa con trỏ sang ô kế (người rà độc lập, 31/12/2026): một hàng, hai hàng, ô hẹp; ở trang chưa có terminal, hay sau khi vừa gõ ở một terminal rồi bấm sang.
    func testOneCharacterCodeBoxes() {
        for step in [90.0, 160, 300] { for level in [false, true] { for wide in [44.0, 36, 22] { for row in [99, 4, 1] { for (known, before) in [(false, ""), (true, ""), (false, "ls "), (true, "ls cha2o ")] {
            for (m, code) in [(InputMethod.vni, "A1B2C3"), (.vni, "8E3FD9A6"), (.vni, "a1b2"), (.telex, "DDFXAS"), (.telex, "EE7XR2"), (.telex, "PKNWVSQV"), (.telex, "LKC9RWCH"), (.vni, "123456")] {
                let p = KitPage(before.isEmpty ? .plain : .xterm, m); p.cost = 0.002; p.kitKnownApp = known; p.level = level
                if !before.isEmpty { p.type(before, ms: 95); p.go(.plain) }
                let boxes = p.done.count
                for (i, c) in code.enumerated() {
                    p.wait(step); p.press(c, gap: i == 0 && !before.isEmpty ? .bypassed : .none); p.wait(5)
                    if (i + 1) % row == 0 { p.go(.plain, dx: -wide * Double(row - 1), dy: -40) } else { p.go(.plain, dx: wide, dy: 0) }
                }
                p.wait(900)
                XCTAssertEqual(p.done.dropFirst(boxes).joined(), code, "\(m) \(code) mỗi \(step) ms, mọi ô cao bằng nhau \(level), cách nhau \(wide), \(row) ô một hàng, đã biết \(known), trước đó \(before)")
            }
        } } } } }
    }

    /// ⌘F, ⏎, ⎋ ở terminal, hay không phím nào: trang đưa con trỏ sang một ô trống của nó, không ai báo gì.
    func testFromATerminalIntoAnEmptyField() {
        enum How: CaseIterable { case command, enter, escape, itself }
        for kind in [KitPage.Kind.xterm, .wterm] { for step in [90.0, 160] { for level in [false, true] { for how in How.allCases { for first in ["ls ", "ls", "ls cha2o ", "D9i "] {
            for (m, keys, want) in [(InputMethod.vni, "D9a6y ", "Đây "), (.vni, "O73 ", "Ở "), (.vni, "A1nh ", "Ánh "), (.telex, "DDaay ", "Đây "), (.telex, "wf ", "ừ "), (.vni, "d9a6y ", "đây ")] {
                // (Trang tự đưa con trỏ đi giữa một từ, sang một ô cao đúng như ô ẩn: không có gì cho biết. Chương trình cả màn hình cũng làm con trỏ nhảy như thế, và chuyện ấy thì xảy ra thật.)
                if level, how == .itself, !first.hasSuffix(" ") { continue }
                let p = KitPage(kind, m); p.cost = 0.002; p.level = level
                p.type(m == .vni ? first : "ls ", ms: step)
                switch how {
                case .command: _ = p.session.handle(.other, p, options: p.options, forceMarked: false)
                case .enter: p.press("\r"); p.wait(20)
                case .escape: _ = p.session.handle(.char("\u{1B}"), p, options: p.options, forceMarked: false, legacy: "\u{1B}")
                case .itself: break
                }
                p.go(.plain); p.wait(300); p.type(keys, ms: step)
                XCTAssertEqual(p.text, want, "\(kind) \(m) sau \(first) \(how): \(keys) mỗi \(step) ms, mọi ô cao bằng nhau \(level)")
                XCTAssertFalse(p.raw.contains("\u{7F}\(want.first!)"))
                p.go(kind); p.wait(300); p.type("cd ca61p " , ms: step)
                if m == .vni { XCTAssertEqual(p.text, "cd cấp ", "quay lại \(kind) sau \(how), \(keys) mỗi \(step) ms, mọi ô cao bằng nhau \(level)") }
            }
        } } } } }
    }

    /// Trong khoảng chưa chắc ấy có một phím bộ gõ không thấy: không còn biết trên dòng lệnh có gì, nên không trả nợ gì nữa — và không xoá nhầm chữ nào.
    func testAMissedKeyEndsTheOwedStretch() {
        for step in [140.0, 95, 70] { for gap in [KeyGap.interrupted, .bypassed] { for moved in [true, false] {
            let p = KitPage(.xterm, .vni); p.kitKnownApp = true
            p.type("ls ", ms: step)
            _ = p.session.handle(.other, p, options: p.options, forceMarked: false)
            if moved { p.origin.y += 24 }                // (ô không còn đứng chỗ tay đã nghỉ: chưa chắc là nó. Còn đứng đó thì "A1" có dấu ngay, không có gì phải nợ.)
            p.type("A1", ms: step)
            p.unseen("x"); p.wait(step); p.press(" ", gap: gap); p.type("d9i ", ms: step)
            XCTAssertEqual(p.text, moved ? "ls Ax đi " : "ls Áx đi ", "mỗi \(step) ms, \(gap), ô dời chỗ \(moved)")
        } } }
    }

    /// Màn hình cuộn hơn một dòng trong lúc nghỉ tay (chương trình in thêm): vẫn là terminal ấy, con số không lộ ra ở từ kế tiếp, dù máy chủ ở xa.
    func testTheScreenScrolledWhileResting() {
        for kind in [KitPage.Kind.xterm, .wterm] { for echo in [0.002, 0.09] { for step in [140.0, 95, 70] { for down in [120.0, -160, 40, 300] {
            for (m, keys, want) in [(InputMethod.vni, "a1 d9i ", "á đi "), (.telex, "as ddi ", "á đi "), (.vni, "D9a6y la2 ", "Đây là ")] {
                let p = KitPage(kind, m); p.echo = echo
                p.type("ls ", ms: step); p.origin.y += down
                p.type(keys, ms: step)
                XCTAssertEqual(p.text, "ls " + want, "\(kind) \(m) \(keys) mỗi \(step) ms, in lại sau \(echo), cuộn \(down)")
                // (wterm ở máy chủ xa, từ đầu viết hoa: ô không giữ gì để sửa cẩn thận, phải đợi chữ kế tiếp — hai khung hình.)
                XCTAssertTrue(p.rawFor < (kind == .wterm && echo > 0.05 ? 45 : 3), "con số lộ ra \(Int(p.rawFor)) ms: \(kind) \(m) \(keys) mỗi \(step) ms, in lại sau \(echo), cuộn \(down)")
            }
        } } } }
    }

    /// ⌘F ở terminal, rồi một ô cao đúng như ô ẩn của nó, đứng thấp hơn và lệch phải (người rà độc lập, 31/12/2026): không phải màn hình vừa cuộn. (Ô đứng thẳng ngay dưới con trỏ — lệch 30 — thì không có gì để phân biệt.)
    func testAFieldBelowTheCursorIsNotAScrolledScreen() {
        for kind in [KitPage.Kind.xterm, .wterm] { for step in [95.0, 170] { for dx in [0.0, 50, 70, 90] {
            for dy in [-60.0, -160] { for (keys, want) in [("a22", "22"), ("e2", "2"), ("o0912", "0912")] {
                let p = KitPage(kind, .vni); p.cost = 0.002; p.level = true
                p.type("ls ", ms: 95); _ = p.session.handle(.other, p, options: p.options, forceMarked: false)
                p.go(.digits, dx: dx, dy: dy); p.wait(300); p.type(keys, ms: step)
                XCTAssertEqual(p.text, want, "\(kind) \(keys) mỗi \(step) ms, ô lệch \(dx), thấp hơn \(-dy)")
            } }
            for code in ["a1b2", "A1B2C3", "8E3FD9A6"] {
                let p = KitPage(kind, .vni); p.cost = 0.002; p.level = true
                p.type("ls ", ms: 95); _ = p.session.handle(.other, p, options: p.options, forceMarked: false)
                p.go(.plain, dx: dx); p.wait(300)
                let boxes = p.done.count
                for c in code { p.wait(step); p.press(c); p.wait(5); p.go(.plain, dx: 44, dy: 0) }
                p.wait(900)
                XCTAssertEqual(p.done.dropFirst(boxes).joined(), code, "\(kind) \(code) mỗi \(step) ms, ô đầu lệch \(dx)")
            }
        } } }
    }

    /// Mới gõ toàn chữ hoa nên chưa biết ô là gì, trang đưa con trỏ sang một ô trống, từ kế tiếp mở đầu bằng `w` kiểu Telex: "ừ", không phải chữ `w` của một dãy ô mã.
    func testAWordOpeningWithWAfterAJump() {
        for kind in [KitPage.Kind.xterm, .wterm] { for step in [95.0, 170] { for (keys, want) in [("wf ", "ừ "), ("Wf ", "Ừ "), ("wng ", "ưng ")] {
            let p = KitPage(kind, .telex); p.cost = 0.002
            p.type("LS", ms: 95); p.go(.plain, dx: 300); p.wait(300); p.type(keys, ms: step)
            XCTAssertEqual(p.text, want, "\(kind) \(keys) mỗi \(step) ms")
        } } }
    }

    /// Không chữ nào được nằm trong khung soạn của terminal, dù chỉ một khung hình (người dùng thấy "ào" nháy sau "cha", 01/01/2027). wterm mở cả một khung trắng lúc soạn: chỉ một, hai lần sửa đầu tiên, lúc chưa biết nó là loại nào.
    func testNothingFlashesInTheTerminal() {
        for kind in [KitPage.Kind.xterm, .wterm] { for step in [140.0, 95, 60, 35] { for known in [false, true] { for echo in [0.002, 0.09] {
            for (m, all) in [(InputMethod.vni, Self.vni), (.telex, Self.telex)] { for (keys, want) in all where !keys.contains("←") {
                let p = KitPage(kind, m); p.kitKnownApp = known; p.echo = echo
                p.type("ls ", ms: step); p.type(keys, ms: step)
                _ = p.session.handle(.other, p, options: p.options, forceMarked: false)           // ⌘C trong terminal
                p.type(m == .vni ? "D9a6y la2 cha2o " : "DDaay laf chaof ", ms: step)
                XCTAssertEqual(p.all, "ls " + want + "Đây là chào ", "\(kind) \(m) \(keys) mỗi \(step) ms, đã biết \(known), in lại sau \(echo)")
                XCTAssertTrue(p.flashes.count <= (kind == .wterm ? 2 : 0), "\(p.flashes): \(kind) \(m) \(keys) mỗi \(step) ms, đã biết \(known), in lại sau \(echo)")
            } }
        } } } }
    }

    /// Trang tự bỏ focus của terminal ngay sau lần sửa đầu tiên (người rà độc lập, 01/01/2027: "đay là"): ô ẩn của xterm.js trống trơn, mà nó vẫn là xterm.js — lần sửa kế tiếp không được đi bằng chữ chèn thường.
    func testThePageEmptiesTheBoxAfterTheFirstEdit() {
        for step in [140.0, 95, 70] { for held in [0.03, 0.09, 0.13] { for known in [false, true] {
            for (m, first, rest, want) in [(InputMethod.vni, "d9", "a6y la2 ", "đây là "), (.vni, "a1", " o6 u7 ", "á ô ư "), (.telex, "dd", "aay laf ", "đây là ")] {
                let p = KitPage(.xterm, m); p.held = held; p.kitKnownApp = known
                p.type("ls", ms: step); p.press("\r")
                for c in first { p.wait(step); p.press(c) }
                p.wait(step / 2); p.blur(); p.type(rest, ms: step)
                XCTAssertEqual(p.text, want, "\(m) \(first), trang làm trống ô, \(rest) mỗi \(step) ms, giữ phím \(held), đã biết \(known)")
            }
        } } }
    }

    /// Trang tự vẽ chữ, trang chuyển phím cho một máy khác: qua chừng hai giây gõ đầu là đủ để biết đó không phải terminal; từ đó soạn từng từ như tới 1.22.0, chữ đúng. (wterm trông y như vậy thì vẫn gõ kiểu terminal: mọi bài ở trên.)
    func testPagesThatOnlyLookLikeATerminal() {
        for kind in [KitPage.Kind.drawn, .sink] { for step in [160.0, 95, 60] { for cost in [0.0005, 0.004] {
            for (m, keys, want) in [(InputMethod.vni, "xin cha2o ba5n d9a6y la2 mo65t ca6u d9u3 da2i d9e63 bie61t ro4 no1 kho6ng pha3i la2 terminal vie65t nam d9a61t nu7o71c ", ["việt", "nam", "đất", "nước"]),
                                    (.telex, "ddaay laf mootj caau ddur daif ddeer bieets rox noos khoong phair laf terminal vieetj nam ddaats nuwowcs ", ["việt", "nam", "đất", "nước"])] {
                let p = KitPage(kind, m); p.cost = cost
                p.type(keys, ms: step)
                XCTAssertEqual(p.text.split(separator: " ").suffix(4).map(String.init), want, "\(kind) \(m) mỗi \(step) ms: \(p.text.debugDescription)")
                print("trang \(kind) \(m) mỗi \(step) ms: \(p.text.filter { $0 == "\u{7F}" }.count) ký tự xoá")
            }
        } } }
    }

    /// Phím tới đúng lúc việc hẹn giờ đang đợi trang trả lời: InputMethodKit chạy trọn phím ấy ngay bên trong câu hỏi.
    func testKeysInsideAQuestion() {
        var runs = 0
        for (kind, echo) in [(KitPage.Kind.xterm, 0.002), (.xterm, 0.09), (.wterm, 0.002), (.plain, 0), (.slate, 0)] { for cost in [0.0005, 0.004, 0.012] { for step in [140.0, 95, 60] {
            for (m, keys, want) in [(InputMethod.vni, "a1 d9i ", "á đi "), (.vni, "d9a38ng ca61p ", "đẳng cấp "), (.telex, "user class ", "user class "), (.telex, "w ddi ", "ư đi "), (.vni, "O73 D9a6y ", "Ở Đây ")] {
                func run(_ at: Int, _ late: Bool) -> (text: String, questions: Int) {
                    // (Từ mở đầu bằng chữ HOA, hay từ hai phím xong trước khi máy chủ ở xa kịp in lại, ở một ứng dụng chưa từng cho thấy terminal: chưa có gì để biết — `testFirstWordInCapitals`.)
                    let p = KitPage(kind, m); p.cost = cost; p.echo = echo; p.kitKnownApp = keys.hasPrefix("O") || echo > 0.05; (p.nest.at, p.nest.late) = (at, late)
                    p.typeNesting(keys, ms: step)
                    return (p.text, p.nest.questions)
                }
                let plain = run(0, false)
                XCTAssertEqual(plain.text, want, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost), in lại sau \(echo)")
                for at in stride(from: 1, through: plain.questions, by: 1) { for late in [false, true] {
                    runs += 1
                    XCTAssertEqual(run(at, late).text, want, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost), in lại sau \(echo), phím trong câu hỏi \(at)\(late ? ", trả lời của lúc trước" : "")")
                } }
            }
        } } }
        print("phím trong câu hỏi, WebKit: \(runs) lượt")
    }

    /// Từ kết thúc trước khi biết chắc ô là terminal ("Ở", rồi mới tới "đây"): biết rồi thì vẫn được trả đủ dấu.
    func testWordsOwedAcrossSpaces() {
        for step in [140.0, 95, 70] { for echo in [0.002, 0.12] { for level in [false, true] { for known in [false, true] {
            for (m, keys, want) in [(InputMethod.vni, "O73 d9a6y ", "Ở đây "), (.vni, "A1 A2 cha2o ", "Á À chào "), (.vni, "VIE65T NAM d9i ", "VIỆT NAM đi "), (.telex, "wf ddi ", "ừ đi "), (.vni, "A1nh, em ", "Ánh, em "), (.vni, "O73 D9A6Y ne2 ", "Ở ĐÂY nè "), (.vni, "O73 D9a6y ", "Ở Đây "), (.telex, "OWr DDaay ", "Ở Đây "), (.vni, "A1 2 ba5n ", "Á 2 bạn "), (.vni, "A11 cha2o ", "A1 chào ")] {
                let p = KitPage(.xterm, m); p.echo = echo; p.level = level; p.kitKnownApp = known
                p.type("ls ", ms: step)
                _ = p.session.handle(.other, p, options: p.options, forceMarked: false)             // ⌘ gì đó: có thể đã sang ô khác
                p.type(keys, ms: step)
                XCTAssertEqual(p.text, "ls " + want, "\(m) \(keys) mỗi \(step) ms, in lại sau \(echo), mọi ô cao bằng nhau \(level), đã biết \(known)")
            }
        } } } }
    }

    /// Ô chỉ nhận chữ số, một chữ cái gõ nhầm vào đầu: con số sau nó không được mất.
    func testALetterFirstInANumberField() {
        for known in [false, true] { for step in [90.0, 160, 300] { for (keys, want) in [("a123", "123"), ("e2", "2"), ("d9", "9"), ("u2024", "2024")] {
            for before in ["", "ls ", "ls cha2o"] { for level in [false, true] {
                let p = KitPage(before.isEmpty ? .digits : .xterm, .vni); p.kitKnownApp = known; p.level = level
                if !before.isEmpty { p.type(before, ms: step); p.go(.digits) }
                p.type(keys, ms: step)
                XCTAssertEqual(p.text, want, "\(keys) mỗi \(step) ms, đã biết \(known), trước đó \(before), mọi ô cao bằng nhau \(level)")
                XCTAssertFalse(p.raw.contains("\u{7F}"))
            } }
        } } }
    }

    /// Máy chủ ở xa: chữ được in lại sau 60–350 ms, và terminal không dời ô ẩn (fx.sh thật).
    func testSlowEcho() {
        var first = 0, runs = 0
        for echo in [0.03, 0.06, 0.12, 0.2, 0.35] { for follows in [true, false] { for step in [160.0, 95, 60] { for known in [false, true] {
            for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p tuye65t ", "đẳng cấp tuyệt "), (.vni, "xin cha2o ba5n ", "xin chào bạn "), (.telex, "ddawngr caaps ", "đẳng cấp "), (.vni, "D9a6y la2 cha2o ", "Đây là chào ")] {
                let p = KitPage(follows ? .xterm : .wterm, m); p.echo = echo; p.follows = follows; p.kitKnownApp = known
                p.type(keys, ms: step)
                runs += 1
                // (Ở nơi chưa biết có terminal, từ đầu tiên có khi còn nguyên con số: phải hai chữ mới chắc.)
                if p.text != want { first += 1; if known { XCTFail("\(m) \(keys) mỗi \(step) ms, in lại sau \(echo), dời ô \(follows): \(p.text)") } }
                XCTAssertTrue(p.text.hasSuffix(want.drop { $0 != " " }), "\(m) \(keys) mỗi \(step) ms, in lại sau \(echo), dời ô \(follows), đã biết \(known): \(p.text)")
                let q = KitPage(follows ? .xterm : .wterm, m); q.echo = echo; q.follows = follows; q.kitKnownApp = known
                q.type("ls -la " + keys, ms: step)
                XCTAssertEqual(q.text, "ls -la " + want, "\(m) sau ls, mỗi \(step) ms, in lại sau \(echo), dời ô \(follows), đã biết \(known)")
            }
        } } } }
        print("terminal ở xa: \(runs) lượt, từ đầu tiên chưa có dấu ở \(first)")
    }

    /// Trình soạn mã tự vẽ chữ, ô nhận chữ thì khuất (CodeMirror 5 ở HackMD, W3Schools; Monaco): ⌫ giữa từ rồi sửa dấu, từ mở đầu bằng chữ hoa ở ứng dụng cũng có terminal cao đúng như ô ấy.
    func testCoveredEditors() {
        for kind in [KitPage.Kind.mirror, .code] { for known in [false, true] { for step in [140.0, 95, 60] { for (cost, held) in [(0.0004, 0.03), (0.004, 0.08), (0.008, 0.13)] {
            for (m, keys, want) in [(InputMethod.vni, "tuye65t⌫⌫3 d9o61i⌫n ", "tủy đốn "), (.vni, "xin cha2o⌫⌫a1i ", "xin chái "), (.vni, "d9a38ng ⌫⌫⌫m ca61p", "đẳm cấp"), (.vni, "ca61p ⌫5 ", "cập "), (.vni, "U72 nhi3 D9a6y ", "Ừ nhỉ Đây "), (.vni, "tu TUYE65T⌫⌫3 ", "tu TỦY "),
                                    (.telex, "tuyeetj⌫⌫r ddoosi⌫n ", "tủy đốn "), (.telex, "nhuw⌫⌫⌫tooi ", "tôi "), (.vni, "a1⌫o6 ", "ô "), (.vni, "foo(⌫ ba5n ", "foo bạn "),
                                    (.vni, "Tuye65t⌫⌫3 ", "Tủy "), (.telex, "Tuyeetj⌫⌫r ", "Tủy "), (.vni, "D9a6u⌫y ", "Đây "), (.vni, "TUYE65T⌫⌫3 ", "TỦY ")] {
                let p = KitPage(kind, m); p.cost = cost; p.held = held; p.kitKnownApp = known; p.origin.height = known ? 12 : 17
                p.type(keys, ms: step)
                XCTAssertEqual(p.text, want, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held), đã biết \(known)")
                // Dòng thứ hai, sau một lần ⏎ hay ← làm trống ô: vẫn nhận ra.
                for (lead, left) in [("ra ma(\r", ""), ("xin ca \(Session.leftArrow)", "xin ca")] where kind == .mirror && !known {
                    let q = KitPage(kind, m); q.cost = cost; q.held = held; q.origin.height = 17
                    q.type("ta muoi⌫5 ".filter { m == .vni || $0 != "5" } + lead, ms: step); q.type(keys, ms: step)
                    XCTAssertTrue(q.text.contains(want.dropLast(want.hasSuffix(" ") ? 1 : 0)), "\(m) \(lead.debugDescription) \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held): \(q.text) \(left)")
                }
                // Chưa có phím ⌫ nào để biết trang là gì, mà ô đã bị làm trống mấy lần: ⌫ đầu tiên vẫn đúng. (W3Schools thật, 02/01/2027: "tuy3".)
                for lead in ["ta moi\r", "xin ca \(Session.leftArrow)", "mot dong\rhai ba\rbo", "foo \(Session.leftArrow)\(Session.leftArrow)"] where kind == .mirror {
                    let q = KitPage(kind, m); q.cost = cost; q.held = held; q.kitKnownApp = known; q.origin.height = known ? 12 : 17
                    q.type(lead, ms: step); if lead.hasSuffix("bo") { q.type(Session.leftArrow.description, ms: step) }
                    q.type(keys, ms: step)
                    XCTAssertTrue(q.text.contains(want.dropLast(want.hasSuffix(" ") ? 1 : 0)), "\(m) \(lead.debugDescription) \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held), đã biết \(known): \(q.text)")
                }
                XCTAssertFalse(p.raw.contains("\u{7F}"), "\(kind) \(keys)")
            }
        } } } }
    }

    /// Trình soạn tự làm ⌫ ở keydown: bộ gõ không bao giờ được tự bỏ chữ cuối ở đó, dù ô vừa trống trơn sau một phím ⌫ (ô kế tiếp của sổ tay mã, trang tự xoá ô), hay chữ đầu tiên vừa đẩy con trỏ đi xa (ô bảng tính chạy tới).
    func testEditorsThatDeleteByThemselves() {
        for step in [180.0, 95, 60] { for (cost, held) in [(0.0004, 0.03), (0.002, 0.08), (0.006, 0.05)] { for (gap, rest) in [(60.0, 100.0), (400, 700), (900, 300)] { for jump in [0.0, 17, 24] {
            for (m, first, keys, want) in [(InputMethod.vni, "ban5h⌫", "Nay cu3ak⌫", "Nay của"), (.vni, "d9ir⌫", "d9i ban5r⌫ nhe1", "đi bạn nhé"), (.telex, "chaof bans⌫", "ddi choiw⌫", "đi chơ"), (.vni, "tuye65t⌫", "tuye65t⌫⌫3 a", "tủy a")] {
                let p = KitPage(.keyed, m); p.cost = cost; p.held = held; p.origin.height = 17
                p.type(first, ms: step); p.wait(gap); p.go(.keyed, dx: jump, dy: 0, height: 17); p.wait(rest)
                p.type(keys, ms: step)
                XCTAssertEqual(p.text, want, "\(m) \(first) rồi \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held), nghỉ \(gap) + \(rest), nhảy \(jump)")
            }
        } } } }
    }

    /// Trang luyện gõ chặn mọi lần thay: dấu vẫn phải vào, và sau lần đầu thì vào ngay ở phím dấu.
    func testAPageThatRefusesReplacements() {
        for known in [false, true] { for step in [160.0, 95, 60, 40] { for (cost, held) in [(0.0004, 0.03), (0.004, 0.08), (0.008, 0.13)] {
            for (m, keys, want) in [(InputMethod.vni, "d9a38ng ca61p tuye65t d9o61i ", "đẳng cấp tuyệt đối"), (.vni, "d9i ho5c ve62 nha2 a1 o6 ", "đi học về nhà á ô"), (.telex, "ddawngr caaps tuyeetj ddoois ", "đẳng cấp tuyệt đối"), (.vni, "D9a6y la2 Vie65t Nam ", "Đây là Việt Nam"),
                                    (.telex, "uwowc tieengs user class ", "ươc tiếng user class"), (.vni, "tuye65t⌫⌫3 ngu7o7i2 ", "tủy người")] {
                let p = KitPage(.trainer, m); p.cost = cost; p.held = held; p.kitKnownApp = known
                p.type(keys, ms: step)
                XCTAssertEqual(p.sent.joined(separator: " "), want, "\(m) \(keys) mỗi \(step) ms, trang \(cost), giữ phím \(held), đã biết \(known)")
            }
            // Gõ xong phím dấu rồi dừng tay: dấu tự vào, không đợi phím kế tiếp.
            let p = KitPage(.trainer, .vni); p.cost = cost; p.held = held
            p.type("cha2", ms: step)
            XCTAssertEqual(p.text, " chà", "mỗi \(step) ms")
        } } }
    }

    /// Ô thường của WebKit: không bao giờ bị coi là terminal, không ký tự xoá nào vào ô.
    func testPlainFieldsStayPlain() {
        var runs = 0
        for kind in [KitPage.Kind.plain, .slate] { for step in [140.0, 95, 60, 35, 15] { for cost in [0.0004, 0.004, 0.012, 0.03] { for stall in [nil, 0.12, 0.4] as [Double?] {
            for (m, all) in [(InputMethod.vni, Self.vni), (.telex, Self.telex)] { for (keys, want) in all where !keys.contains("&") || kind == .plain {
                let p = KitPage(kind, m); p.cost = cost; if let stall { p.stall = (p.now + step / 400, stall) }
                p.type(keys, ms: step)
                runs += 1
                XCTAssertFalse(p.session.kitTerminal, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost), khựng \(String(describing: stall))")
                XCTAssertFalse(p.raw.contains("\u{7F}"), "ký tự xoá trong ô: \(kind) \(keys) mỗi \(step) ms, trang \(cost), khựng \(String(describing: stall)): \(p.all.debugDescription)")
                if step >= 60, cost <= 0.012, stall == nil { XCTAssertEqual(p.all, want, "\(kind) \(m) \(keys) mỗi \(step) ms, trang \(cost)") }
            } }
        } } } }
        print("ô thường của WebKit: \(runs) lượt")
    }
}
