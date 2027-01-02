import Foundation
import XCTest
@testable import VietEngine

/// A Chromium tab as the input method sees it: a page that works through its events one by one, reports later, stalls; clicks that become known late or never; a question that may be answered
/// before the queued keys; a composer that clears itself without telling the browser; fields that do not say where their caret is on the screen (`hidden`: Zalo, the boxes of VS Code), whose
/// caret never moves (`stuck`), that say nothing when an edit leaves the caret in place (`editContext`: the editor of VS Code), that change the case or take the marks away; keys that arrive
/// inside one of the input method's own questions. (Written by the independent reviewer of 1.21.)
final class ChromiumTab: TextClient {
    /// A Backspace the input method keeps without sending anything still reaches the page as a plain keydown, and Blink's own key table erases at that keydown (from reading, not measured). GTV_SWALLOW=ignored: it does nothing.
    static let swallowedErases = true
    static let realOrder = true
    let nest = NestedKey()
    /// Questions that reach the app (one round trip each), and those asked while a key is being handled; synchronous questions and the longest one.
    var asks = 0, asksInKey = 0, settles = 0, settlesHanging = 0, keysHandled = 0
    /// How long the browser stood still for synchronous questions.
    var blocked = 0.0
    var clipboard = "đẹp lắm"
    private var undo: [([UInt16], Int)] = []
    /// Puts the page into its state before the last input.
    private func remember() { undo.append((fields[focus].units, fields[focus].caret)); if undo.count > 200 { undo.removeFirst() } }
    enum Case { case none, upper, title, sentence }
    private static func titled(_ s: String) -> String {
        var out = "", start = true
        for c in s { out += start ? String(c).uppercased() : String(c); start = c == " " }
        return out
    }
    private static func sentenced(_ s: String) -> String { s.isEmpty ? s : s.prefix(1).uppercased() + s.dropFirst() }
    /// `breaks`: the box of an editor (ProseMirror, Lexical, Quill: 1; Slate: 2; measured in the real VS Code on 2026-12-28): empty, it still holds so many characters of its own, so it takes an edit that begins at its
    /// second or third letter too. The caret stays in front of what came in (ProseMirror, Quill) or goes behind it (`breaksAhead`: Lexical, Slate).
    struct Field { var frame = false; var breaks = 0; var breaksAhead = false; var units: [UInt16] = []; var caret = 0; var x = 100.0, y = 500.0; var max = Int.max; var advance = false; var chat = false; var silentClear = true; var shrink = 0.0; var shape = Case.none; var hidden = false; var wrap = Int.max; var rewrite: ((String) -> String)?; var complete: ((String) -> String?)?; var tail = 0; var multi = false; var later: Double?; var onBlur = false; var slate = false; var trailing = false; var editContext = false; var pairs = false; var indent = ""; var jumps = false; var word: String?; var stuck = false
        /// CodeMirror 5 (HackMD, HedgeDoc): the text lives in the page's own document; the hidden box only holds what was typed since it was last emptied. The page handles ⌫ itself, at keydown: the last character of
        /// the document goes, the box is emptied by script, and the browser is not told (IME Lab 52453036420: caret 3 at the next key).
        var document: [UInt16]?; var mirrored: [UInt16] = []
        /// How many units of the document stand behind its caret. An arrow key moves that caret, by script too, and the box is emptied.
        var behind = 0
        /// What is selected in the document (⌘A, ⇧←): the box then holds a selected copy of it, and the browser is told ({0, 8}). ⌫ takes it away and empties the box, and that the browser is not told: the next key still
        /// finds {0, 8} (Helium, 2026-12-31).
        var chosen: Range<Int>?
        /// CKEditor 5: the page erases the character itself, by script; the text is all there, only the browser is not told (IME Lab 52466567333).
        var quietErase = false
        /// Characters nobody sees that the page puts in front of the caret of an empty box to carry its formatting (Google Sheets, TinyMCE: U+FEFF; CKEditor 5: seven U+2060), and takes out by script, untold, so long after the
        /// last change (Sheets: 250 ms).
        var filler = ""; var tidy = 0.25
        /// Typing tests (Monkeytype: " "; 10fastfingers): a space ends the word, and the page puts the box back to this in the same event. The browser is told the result, never the word with its space.
        var home: String?; var words: [String] = []
        /// The grid of a spreadsheet: a character typed here opens the editor (the next field) and lands there.
        var opens = false
        /// The page cancels an insertion (what stands in the box, what is coming in): Monkeytype takes a replacement for more letters and refuses what would not fit on the line. The browser has
        /// selected the replaced part by then, and it stays selected.
        var refuses: ((String, String) -> Bool)?
        /// It takes several composed letters out again and adds them one by one, and each of them is refused too.
        var dropsComposed = false }
    var fields: [Field]
    var focus = 0
    let session = Session()
    var options = EngineOptions()
    var now = 50.0
    var cost = 0.004, reportDelay = 0.001, placeDelay = 0.016
    /// The synchronous question is answered right after the event the page is working on, not after all queued ones.
    var eager = false
    /// As the real client: it does not know what the page still has to do, it only guesses (`PageQueue`). nil: known exactly.
    var queue: PageQueue?
    private var fully = false
    func settleFully(anew: Bool) -> Bool { fully = true; defer { fully = false }; return settle() }
    /// Work of the page's own (painting, its timers) that begins `after` seconds from now and keeps it busy for `seconds`.
    func noise(after: Double, seconds: Double) { schedule(after: after) { [unowned self] in work.append((now, seconds, {}, nil)) } }
    var watching = true
    /// An empty field reports no caret (lab logs: 0–1 × 12) until the place of its first letter arrives.
    var emptyHides = false
    private var placeHidden = false, hiddenAtLastKey = false
    var log: [String] = []
    var sent: [String] = []
    /// Every text the page ever showed in a field (what the user sees), field by field.
    var seen: [(field: Int, text: String)] = []
    /// VNI: how many times a tone or mark digit stood behind a letter on the page although it is gone in the end.
    var seenAt: [Double] = []
    /// VNI: the longest time, in ms, a digit that is gone in the end stood behind a letter on the page.
    var flashMS: Int {
        func raw(_ t: String) -> Bool { var last: Character = " "; for c in t { if c.isNumber, last.isLetter { return true }; last = c }; return false }
        var best = 0.0, since: Double?
        for (i, s) in seen.enumerated() where i < seenAt.count {
            let on = raw(s.text) && !raw(texts[s.field])
            if on { if since == nil { since = seenAt[i] } } else if let t = since { best = Swift.max(best, seenAt[i] - t); since = nil }
        }
        return Int((best * 1000).rounded())
    }
    var flashes: Int {
        func raw(_ t: String) -> Bool { var last: Character = " "; for c in t { if c.isNumber, last.isLetter { return true }; last = c }; return false }
        return seen.filter { raw($0.text) && !raw(texts[$0.field]) }.count
    }
    /// A ranged replacement is one task of the page, but the browser hears of the selection as it begins, and of the text only `half` seconds later: the page's own `beforeinput` / `input` handlers.
    var half = 0.0
    private var work: [(arrive: Double, cost: Double, run: () -> Void, begin: (() -> Void)?)] = []
    private var freeAt = 0.0
    var cUnits: [UInt16] = [], cCaret = 0, base = 0, cLen = 0
    var cPlace: (x: Double, y: Double)
    private var deliveries: [(at: Double, order: Int, run: () -> Void)] = []
    private var timers: [(at: Double, order: Int, run: () -> Void)] = []
    private var order = 0
    var watch = SwallowedKeysWatch()
    /// A quick typist: nothing of what was composed between two keys is reported before the next one.
    var composedLate = false
    /// As the real client: ⌫ with or without a modifier.
    private(set) var webKeyErases = false
    private var composedQuiet = false
    private var inKey = false, plain = "", parts: [String] = [], replaced = false
    private var keySerial = 0, settledKey = -1, settledAt = -1.0, settleTook = 0.0
    private(set) var webSettledAll = false
    var webAnswerTook: Double { settleTook }
    /// What a question costs on a page with nothing to do (VS Code: under a millisecond; Zalo: 2 to 5).
    var answerTime = 0.0005
    private var recheck = 0, lastPlace: (x: Double, y: Double)?, lastKeyAt: Double?, refPlace: (x: Double, y: Double)?, unmoved = false
    /// Time from which a click may be known; nil: none waiting.
    var clickKnownAt: Double? { didSet { if clickKnownAt != nil, pointerCounts { pointerMoved = true } } }
    /// Every click but one on the very same spot moves the pointer, and the input method sees that at the next key, known click or not.
    var pointerCounts = true
    private var pointerMoved = false
    private(set) var webPointerMoved = false
    var webPointerAway: Bool { pointerMoved }
    var height = 16.0, shift = 0.0
    var nextStall = 0.0
    /// People type at their own pace: a key pressed while the browser waits for the page reaches the input method late, right behind the others, with the time it was pressed.
    var bursts = false
    private var due = 0.0, stamp = 0.0

    init(_ m: InputMethod, _ fields: [Field]) {
        options.method = m; self.fields = fields
        placeHidden = fields[0].units.isEmpty; cPlace = (fields[0].x, fields[0].y); cUnits = fields[0].units; cCaret = fields[0].caret; base = cCaret; if fields[0].slate, fields[0].units.isEmpty { self.fields[0].units = [0xFEFF]; self.fields[0].caret = 1; (cUnits, cCaret, base) = ([0xFEFF], 1, 1) }
        let loud = ProcessInfo.processInfo.environment["GTV_TRACE"] != nil
        if ProcessInfo.processInfo.environment["GTV_LOG"] != nil { session.log = { [unowned self] t in print(String(format: "      %.3f  # ", now) + t) } }
        session.trace = { [unowned self] t in
            if loud { print(String(format: "      %.3f  · ", now) + t) }
            for (k, v) in [("trên hàng khác", "OTHER"), ("ô kế tiếp", "NEXTBOX"), ("viết hoa", "CAPS"), ("terminal (chữ gõ", "TERM")] where t.contains(k) { log.append(v) }
        }
    }
    var texts: [String] { fields.map { f in String(decoding: f.document ?? f.units, as: UTF16.self).filter { !f.filler.contains($0) } } }
    private func mirror() {
        guard var doc = fields[focus].document else { return }
        if let r = fields[focus].chosen {
            guard fields[focus].tail == 0 else { return }           // (still selected, nothing came over it)
            let behind = doc.count - r.upperBound
            doc.replaceSubrange(r, with: fields[focus].units)
            (fields[focus].document, fields[focus].behind, fields[focus].mirrored, fields[focus].chosen) = (doc, behind, fields[focus].units, nil)
            return
        }
        let f = fields[focus], same = zip(f.mirrored, f.units).prefix { $0 == $1 }.count
        let tail = Array(doc.suffix(f.behind)); doc.removeLast(f.behind)
        doc.removeLast(Swift.min(doc.count, f.mirrored.count - same))
        fields[focus].document = doc + f.units[same...] + tail
        fields[focus].mirrored = f.units
    }
    private func place() -> (x: Double, y: Double) {
        let f = fields[focus], c = f.wrap == .max ? f.caret : f.caret % f.wrap, row = f.wrap == .max ? 0 : f.caret / f.wrap
        if f.stuck { return (f.x + (f.caret > 0 ? 7 : 0), f.y + shift) }      // VS Code: one place while empty, another one for ever after
        return (f.x + 7 * Double(c), f.y + shift - 18 * Double(row) * 0 + 18 * Double(row))
    }
    private func post(half extra: Double = 0, begin: (() -> Void)? = nil, _ run: @escaping () -> Void) { work.append((now, cost + nextStall + extra, run, begin)); nextStall = 0 }
    private var told: (Int, Int, Int)?
    private func report(text said: Bool = true) {
        if composedQuiet { return }
        mirror()
        let f = fields[focus], p = place(), end = now, text = said && !(f.editContext && told.map { $0 == (focus, f.caret, f.tail) } ?? false)
        if text { told = (focus, f.caret, f.tail) } else if said { seen.append((focus, String(decoding: f.document ?? f.units, as: UTF16.self))); seenAt.append(now) }
        if text { seen.append((focus, String(decoding: f.document ?? f.units, as: UTF16.self))); seenAt.append(now) }
        order += 1
        if text { let told = f.trailing && !f.units.isEmpty ? f.units + [0x0a] : f.units; deliveries.append((end + reportDelay, order, { [unowned self] in (cUnits, cCaret, base, cLen) = (told, f.caret, f.caret, f.tail) })) }
        order += 1
        let none = f.units.isEmpty
        deliveries.append((end + placeDelay, order, { [unowned self] in (cPlace, placeHidden) = (p, none) }))
    }
    func layout(_ dy: Double) { shift += dy; report(text: false) }
    private func advance(to end: Double, browser: Bool = true, events: Int = .max) {
        var left = events
        while true {
            var best = Double.infinity, kind = 0
            if left > 0, let w = work.first { let s = Swift.max(w.arrive, freeAt) + w.cost; if s <= end { (best, kind) = (s, 1) } }
            if left > 0, let w = work.first, w.begin != nil { let s = Swift.max(w.arrive, freeAt) + w.cost - half; if s <= end { (best, kind) = (s, 4) } }
            if browser {
                if let d = deliveries.min(by: { ($0.at, $0.order) < ($1.at, $1.order) }), d.at <= end, d.at < best { (best, kind) = (d.at, 2) }
                if let t = timers.min(by: { ($0.at, $0.order) < ($1.at, $1.order) }), t.at <= end, t.at < best { (best, kind) = (t.at, 3) }
            }
            guard kind != 0 else { break }
            now = Swift.max(now, best)
            switch kind {
            case 4: let b = work[0].begin!; work[0].begin = nil; b()
            case 1: let w = work.removeFirst(); freeAt = now; left -= 1; w.run()
            case 2: let i = deliveries.indices.min { (deliveries[$0].at, deliveries[$0].order) < (deliveries[$1].at, deliveries[$1].order) }!; deliveries.remove(at: i).run()
            default: let i = timers.indices.min { (timers[$0].at, timers[$0].order) < (timers[$1].at, timers[$1].order) }!; let t = timers.remove(at: i); nest.timer(t.run)
            }
        }
        now = Swift.max(now, end)
    }
    func pause(_ s: Double) {}
    func wait(_ ms: Double) { advance(to: now + ms / 1000); due = now }

    private var editSerial = 0
    private func rewriteLater(_ i: Int) {
        if !fields[i].filler.isEmpty {
            editSerial += 1; order += 1
            let serial = editSerial, filler = Array(fields[i].filler.utf16)
            deliveries.append((now + fields[i].tidy, order, { [unowned self] in
                guard editSerial == serial, fields[i].units.count > filler.count, fields[i].units.starts(with: filler) else { return }
                fields[i].units.removeFirst(filler.count); fields[i].caret = fields[i].units.count
                report(text: false)
            }))
        }
        guard let wait = fields[i].later else { return }
        editSerial += 1; order += 1
        let serial = editSerial
        deliveries.append((now + wait, order, { [unowned self] in
            guard editSerial == serial, let change = fields[i].rewrite else { return }
            let old = String(decoding: fields[i].units, as: UTF16.self), new = change(old)
            guard new != old else { return }
            let tail = fields[i].units.count - fields[i].caret
            fields[i].units = Array(new.utf16); fields[i].caret = Swift.max(0, new.utf16.count - tail)
            if focus == i { report() }
        }))
    }
    private func blurred(_ i: Int) {
        guard fields[i].onBlur, let change = fields[i].rewrite else { return }
        fields[i].units = Array(change(String(decoding: fields[i].units, as: UTF16.self)).utf16); fields[i].caret = fields[i].units.count
    }
    /// A click inside the text of the focused field.
    func clickAt(_ position: Int, knownAfter: Double) {
        post { [unowned self] in fields[focus].caret = Swift.min(position, fields[focus].units.count); report() }
        clickKnownAt = now + knownAfter
    }
    private func settle(_ f: inout Field) {
        if f.later != nil || f.onBlur { return }
        guard let change = f.rewrite else { f.units = shaped(f); return }
        let tail = f.units.count - f.caret, new = Array(change(String(decoding: f.units, as: UTF16.self)).utf16)
        f.units = new; f.caret = Swift.max(0, new.count - tail)
    }
    /// A password manager or an autocomplete list writes the whole value by script.
    func fill(_ t: String) { post { [unowned self] in fields[focus].units = Array(t.utf16); fields[focus].caret = t.utf16.count; report() } }
    private func shaped(_ f: Field) -> [UInt16] {
        let s = String(decoding: f.units, as: UTF16.self)
        switch f.shape {
        case .none: return f.units
        case .upper: return Array(s.uppercased().utf16)
        case .title: return Array(Self.titled(s).utf16)
        case .sentence: return Array(Self.sentenced(s).utf16)
        }
    }
    private func put(_ t: String) {
        var f = fields[focus]
        let room = Swift.max(0, f.max - f.units.count), taken = Array(Array(t.utf16).prefix(room))
        guard !taken.isEmpty else { return }
        remember()
        if f.opens, focus + 1 < fields.count { focus += 1; put(t); return }
        if f.slate, f.units == [0xFEFF] { f.units = []; f.caret = 0 }
        if f.units.isEmpty, !f.filler.isEmpty { f.units = Array(f.filler.utf16); f.caret = f.units.count }
        if f.tail > 0 { f.units.removeSubrange(Swift.min(f.caret, f.units.count)..<Swift.min(f.caret + f.tail, f.units.count)); f.tail = 0; f.caret = Swift.min(f.caret, f.units.count) }
        f.units.insert(contentsOf: taken, at: f.caret); f.caret += taken.count
        if f.pairs, let close = ["(": ")", "[": "]", "{": "}", "\"": "\""][t] { f.units.insert(contentsOf: Array(close.utf16), at: f.caret) }
        if f.jumps { f.caret = f.units.count }
        settle(&f)
        suggest(&f)
        if let home = f.home, t.hasSuffix(" ") {
            f.words.append(String(String(decoding: f.units, as: UTF16.self).dropFirst(home.count).dropLast()))
            f.units = Array(home.utf16); f.caret = f.units.count
        }
        fields[focus] = f
        report()
        rewriteLater(focus)
        if f.advance, f.units.count >= f.max, focus + 1 < fields.count { focus += 1; report() }
    }
    /// Inline completion: the rest of the suggestion stands selected behind the caret; the page may write the typed part in the suggestion's own case.
    private func suggest(_ f: inout Field) {
        guard let complete = f.complete, f.caret == f.units.count, let full = complete(String(decoding: f.units, as: UTF16.self)), full.utf16.count > f.units.count else { return }
        f.tail = full.utf16.count - f.units.count; f.units = Array(full.utf16)
    }
    private func guess(_ t: String) { if cLen > 0 { let hi = Swift.min(cUnits.count, cCaret + cLen); if cCaret < hi { cUnits.removeSubrange(cCaret..<hi) }; cLen = 0 }; put_(t) }
    private func put_(_ t: String) { cUnits.insert(contentsOf: Array(t.utf16), at: Swift.min(base, cUnits.count)); cCaret = base + t.utf16.count }

    /// Keys that were handled inside a question.
    var nestedKeys = 0
    private func ask<T>(_ none: T, _ answer: () -> T) -> T { asks += 1; if inKey { asksInKey += 1 }; let k = keysHandled; defer { if keysHandled != k { nestedKeys += 1 } }; return nest.ask(none, inKey: inKey, answer) }
    /// The page is moving the focus: the browser has no caret to tell about, and what is typed goes in raw.
    var nowhere = false
    func selectedRange() -> (location: Int, length: Int)? { ask(nil) { nowhere ? nil : (cCaret, cLen) } }
    func text(location: Int, length: Int) -> String? { ask(nil) { nowhere ? nil : shownText(location, length) } }
    private func shownText(_ location: Int, _ length: Int) -> String? {
        let lo = Swift.max(0, location), hi = Swift.min(cUnits.count, location + length)
        guard lo < hi else { return length == 0 ? "" : nil }
        return String(decoding: cUnits[lo..<hi], as: UTF16.self)
    }
    func insertText(_ t: String) {
        guess(t)
        if inKey { plain += t; parts.append(t) } else { queue?.sentBetweenKeys(at: now); if watching { watch.insertedBetweenKeys(t) }; post { [unowned self] in put(t) } }
    }
    /// The browser can tell a hidden box lying under the text the page draws (`ClientAdapter.webAskCover`): two answers, at two carets, the second one with at least three letters in the box. nil: not asked here.
    var covers: Bool?
    private var coverFirst: Int?, coverKnown: Bool?
    private(set) var coverAsks = 0
    var webCoverOpen: Bool { covers != nil && coverKnown == nil }
    var webIsCovered: Bool { covers != nil && coverKnown == true }
    func webAskCover(caret: Int) {
        if inKey { XCTFail("asked inside a key") }
        guard webCoverOpen, caret >= 2 else { return }
        coverAsks += 1
        guard covers == true else { coverKnown = false; return }
        if let first = coverFirst, caret >= 3, caret > first { coverKnown = true } else if coverFirst == nil { coverFirst = caret }
    }
    func coverForgotten() { (coverFirst, coverKnown) = (nil, nil) }
    /// Set in a key and committed right after it: the page sees keydown 229, never the ⌫ itself.
    func hidesBackspace() -> Bool { inKey }
    func replaceHidingKey(location: Int, length: Int, with t: String) {
        if !inKey || t.isEmpty { XCTFail("⌫ hidden outside a key, or nothing to set") }
        hides = true
        erasedByUs += 1
        replace(location, length, t, composing: true)
    }
    /// How many times the input method did a ⌫ itself: only on pages that would empty their box at it (CodeMirror 5).
    var erasedByUs = 0
    private var hides = false
    /// Insertions the page has refused.
    var refused = 0
    /// Set and committed between two keys: no page can refuse that.
    func composeOver(_ units: [(at: Int, text: String)], caretAt end: Int) {
        if inKey { XCTFail("composed in a key") }
        // (The browser is told where the last composed letter ends, never that the caret went on to the end of the word: Helium, 2026-12-30.)
        if composedLate {
            // (Until the page has worked on the next key the browser shows its own guess: the new letter put in beside the old one.)
            for u in units { cUnits.insert(contentsOf: Array(u.text.utf16), at: Swift.min(u.at, cUnits.count)); (cCaret, cLen) = (u.at + u.text.utf16.count, 0) }
            composedQuiet = true
        }
        for u in units { replace(u.at, u.text.utf16.count, u.text, composing: true) }
        post { [unowned self] in fields[focus].caret = Swift.min(end, fields[focus].units.count); composedQuiet = false }
    }
    func replaceText(location: Int, length: Int, with t: String) { replace(location, length, t, composing: false) }
    private func replace(_ location: Int, _ length: Int, _ t: String, composing: Bool) {
        if t.isEmpty { return }             // (InputMethodKit does not pass an empty string on)
        if inKey { replaced = true } else { queue?.sentBetweenKeys(at: now) }
        if watching { watch.replaced(at: location, length: length, with: t) }
        let split = half > 0 && !composing && length > 0 && !fields[focus].editContext
        post(half: split ? half : 0, begin: split ? { [unowned self] in
            let f = fields[focus]
            guard !composedQuiet, location + length <= f.units.count else { return }
            order += 1
            deliveries.append((now + reportDelay, order, { [unowned self] in (cUnits, cCaret, base, cLen) = (f.units, location, location, length) }))
        } : nil) { [unowned self] in
            var f = fields[focus]
            let own = f.units.isEmpty && location > 0 && location <= f.breaks, location = own ? 0 : location
            guard location <= f.units.count else { log.append("RANGE"); return }
            if !composing, let no = f.refuses, no(String(decoding: f.units, as: UTF16.self), t) {
                (f.caret, f.tail) = (location, Swift.min(length, f.units.count - location)); fields[focus] = f; refused += 1; report(); return
            }
            let before = String(decoding: f.units, as: UTF16.self)
            remember()
            let hi = Swift.min(f.units.count, location + length)
            // (A length limit holds for edits by range too: Blink cuts what does not fit.)
            let new = Array(Array(t.utf16).prefix(f.max == .max ? .max : Swift.max(0, f.max - (f.units.count - (hi - location))))); f.tail = 0
            f.units.replaceSubrange(location..<hi, with: new)
            if composing, f.dropsComposed, t.utf16.count > 1, let no = f.refuses, no(before, t) { f.units.removeSubrange(location..<(location + new.count)); f.caret = location } else if composing { f.caret = location + new.count } else if own { f.caret = f.breaksAhead ? new.count : 0 } else if f.caret >= hi { f.caret += new.count - (hi - location) } else if f.caret > location { f.caret = location + new.count }
            settle(&f)
            suggest(&f)
            fields[focus] = f
            report()
            rewriteLater(focus)
        }
    }
    func replaceViaMarkedText(location: Int, length: Int, with t: String) { XCTFail("marked") }
    func setMarkedText(_ t: String) { XCTFail("marked") }
    func currentTime() -> Double { now }
    func schedule(after d: Double, _ run: @escaping () -> Void) { order += 1; timers.append((now + d, order, run)) }
    func settle() -> Bool {
        webSettledAll = false
        let start = now
        settles += 1; if work.contains(where: { $0.cost > 0.1 }) { settlesHanging += 1 }
        defer { blocked += now - start; let k = keysHandled; _ = nest.ask(true, inKey: inKey) { true }; if keysHandled != k { nestedKeys += 1 } }
        if eager {
            if let w = work.first, w.arrive <= now { let end = Swift.max(w.arrive, freeAt) + w.cost; if end - start > 1.5 { now += 1.5; return false }; advance(to: Swift.max(now, end), browser: false, events: 1) }
        } else {
            while !work.isEmpty { let end = Swift.max(work[0].arrive, freeAt) + work[0].cost; if end - start > 1.5 { now += 1.5; return false }; advance(to: Swift.max(now, end), browser: false, events: 1) }
        }
        now += answerTime
        settleTook = now - start
        func next() -> Bool {
            if let w = work.first, w.arrive <= now {
                let end = Swift.max(w.arrive, freeAt) + w.cost
                if end - now > 1.5 { now += 1.5; return false }
                advance(to: Swift.max(now, end), browser: false, events: 1)
            }
            now += answerTime
            return true
        }
        if queue != nil {
            var asked = start, sure = queue!.answered(asked: asked, at: now), extra = 0
            while !sure, extra < PageQueue.extraQuestions, now - asked < 0.06, fully || (watching && !watch.keepsText) {
                extra += 1; asked = now
                guard next() else { return true }
                sure = queue!.answered(asked: asked, at: now)
            }
            guard sure else { return true }
        } else { guard work.isEmpty else { return true } }
        (webSettledAll, settledKey, settledAt) = (true, keySerial, now)
        if watching {
            // (An answer believed early is not a sure one: the real client asks for what the page may still owe.)
            let left = queue?.leftover ?? 0
            watch.settled(at: now, sure: left == 0)
            if left > 0, !watch.keepsText, !watch.proven {
                for _ in 0..<left { guard next() else { return true } }
                watch.settledSurely()
            }
        }
        if watching, session.webRepairPending {
            let serial = recheck
            schedule(after: Swift.max(0.004, reportDelay + 0.001)) { [weak self] in
                guard let self, self.recheck == serial, self.session.webRepairPending else { return }
                let proof = self.watch.recheck(caret: self.cCaret, now: self.now, read: { self.read($0, $1) })
                if self.watch.pageReported || self.watch.keepsText { self.session.cancelWebRepair(keepsText: self.watch.keepsText) }
                if proof, let c = self.session.repairWebWord(self) { self.log.append("REPAIR \(c.debugDescription)") }
            }
        }
        return true
    }
    private func read(_ l: Int, _ n: Int) -> String? {
        guard l >= 0, n > 0, l + n <= cUnits.count else { return nil }
        return String(decoding: cUnits[l..<(l + n)], as: UTF16.self)
    }
    var hidden: Bool { fields[focus].hidden || (emptyHides && placeHidden) }
    var webAnsweredAll: Bool { watching && webSettledAll && settledKey == (inKey ? keySerial - 1 : keySerial) && now - settledAt > 0.004 }
    var webCaretPlace: (x: Double, y: Double)? { ask(nil) { hidden ? nil : cPlace } }
    var webCaretHidden: Bool { hidden }
    var webCaretLeaped: Bool { hidden ? false : lastPlace.map { abs(cPlace.x - $0.x) > height * 1.2 || abs(cPlace.y - $0.y) > 4 } ?? false }
    var webHoldsText: Bool { !watching || watch.keepsText || !(watch.plausible || watch.keepsSome || watch.hasOwnMarks || watch.proven || watch.drawsItself) }
    func webFieldWasCleared() { if watching { watch.fieldCleared() } }
    func webFieldIsSame() { if watching, !watch.keepsText { watch.sameField(now: now) } }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        guard watching else { return false }
        if atWordStart { return watch.plausible || hidden ? nil : false }
        var answer = watch.verdict(typedBefore: typedBefore, caretUnmoved: unmoved || hidden)
        if answer != true, typedBefore, inKey, plain.isEmpty, !replaced, cLen == 0, watch.landable(caretUnmoved: false) {       // as LivePage and the real client
            let caret = cCaret
            cCaret = base
            if let landed = watch.landed(caret: caret, next: base) { answer = landed }
        }
        return answer
    }
    func webMayEatKeys(typedBefore: Bool) -> Bool { watching && !watch.keepsText && (watch.plausible || hidden || !typedBefore) }
    var webUnproven: Bool { watching && !watch.keepsText }
    var webAmbiguous: Bool { webUnproven && hidden }
    /// VS Code: the box stands in an embedded frame (the chat of an extension); its own terminal never does.
    var webInChildFrame: Bool { webAmbiguous && fields[focus].frame }
    var webSwallowProven: Bool { watching && watch.proven }
    func webPageSilent() -> Bool { watching && watch.silent(caret: cCaret) { read($0, $1) } }
    var webRangesPrinted: Bool { watching && watch.rangesPrint }

    private func key(_ k: Key, bytes: String, focusKept: Bool = false, arrow: Bool = false, erases: Bool = false, page: @escaping () -> Void) {
        webKeyErases = erases || bytes == "\u{7f}"
        keySerial += 1; keysHandled += 1
        plain = ""; parts = []; replaced = false; hides = false
        if ProcessInfo.processInfo.environment["GTV_TRACE"] != nil { print(String(format: "   %.3f key ", now) + bytes.debugDescription + " cache " + String(decoding: cUnits, as: UTF16.self).debugDescription + " caret \(cCaret) place \(cPlace) page \(texts)") }
        (webPointerMoved, pointerMoved) = (pointerMoved, false)
        let clicked = clickKnownAt.map { now >= $0 } ?? false
        if clicked { clickKnownAt = nil }
        if clicked, ProcessInfo.processInfo.environment["GTV_TRACE"] != nil { print("      KNOWN CLICK at this key") }
        session.webTerminalStrict = watching
        var style: TerminalStyle?
        inKey = true
        if watching {
            recheck += 1
            if clicked { watch.focusMayHaveMoved() }
            if watch.skips(now: now) { (lastPlace, unmoved) = (nil, false) } else {
                let age = watch.barrierAge(at: stamp)
                watch.hidesCaret = hiddenAtLastKey
                watch.pageLate = settleTook > 0.06
                watch.keyBegan(caret: cCaret, now: stamp) { read($0, $1) }
                let settledLong = (age ?? -1) >= 0.03
                unmoved = watch.plausible && !watch.swallowed && settledLong && refPlace.map { $0 == cPlace } ?? false
                refPlace = settledLong || lastKeyAt.map { now - $0 >= 0.3 } ?? true ? cPlace : nil
                hiddenAtLastKey = !watch.keepsText && hidden && (refPlace.map { $0 == cPlace } ?? true)
                lastPlace = cPlace
            }
            lastKeyAt = now
            if watch.swallowed, session.webRepairPending, let c = session.repairWebWord(self) { log.append("REPAIR \(c.debugDescription)") }
            if watch.pageReported || watch.keepsText { session.cancelWebRepair(keepsText: watch.keepsText) }
            if watch.plausible || hidden, !session.webTerminal { session.recheckWebTerminal() }
            let leaves = session.webTerminal && watch.showsPlainText
            if watch.plausible || hidden || (session.webTerminal && !leaves) || session.webTerminalIsUndecided { style = .inlineKeyed }
        }
        session.keyPressedAt = stamp
        let handled = session.handle(k, self, options: options, forceMarked: false, gap: clicked ? .bypassed : .none, legacy: bytes, web: true, webTerminalStyle: style)
        inKey = false
        queue?.sent(at: now)
        let printable = bytes.unicodeScalars.count == 1 && bytes.unicodeScalars.first!.value >= 0x20 && bytes != "\u{7f}"
        if !handled, printable { guess(bytes) }
        let whole = plain + (!handled && printable ? bytes : "")
        // (Chromium, `keyEvent:` in render_widget_host_view_cocoa.mm: text inserted without a range is gathered until the keyDown ends. One unit goes out as the key's own keypress, AFTER the key has done
        // its work — ⌫ erases first, ⏎ sends first; two units or more go out before it.)
        let after = Self.realOrder && !handled && !printable && plain.utf16.count == 1
        if after { post(page) }
        if !whole.isEmpty { post { [unowned self] in put(whole) } }
        if !handled, !printable, !after { post(page) }
        if handled, bytes == "\u{7f}", plain.isEmpty, !replaced { log.append("SWALLOWED"); if Self.swallowedErases { post(page) } }
        if watching {
            let typed = printable ? bytes : nil, text = plain + (handled ? "" : typed ?? "")
            watch.keyEnded(inserted: text.isEmpty ? nil : text, parts: parts + (handled ? [] : [typed ?? ""]), keepsFocus: focusKept, transparent: replaced || (handled && typed != nil) || arrow, enter: bytes == "\r", passed: !handled, arrow: arrow)
            if !text.isEmpty || replaced, session.webRepairPending {
                let serial = recheck
                schedule(after: 0.006) { [weak self] in guard let self, self.recheck == serial, self.session.webRepairPending else { return }; _ = self.settle() }
            }
        }
    }
    func press(_ c: Character, ms: Double) {
        if bursts {
            due = Swift.max(due, 50) + ms / 1000
            if due > now { advance(to: due) }
            stamp = due
        } else {
            wait(ms)
            stamp = now
        }
        switch c {
        case "⌫": key(.backspace, bytes: "\u{7f}", focusKept: true) { [unowned self] in
            if let doc = fields[focus].document {
                if let r = fields[focus].chosen { fields[focus].behind = doc.count - r.upperBound; fields[focus].document?.removeSubrange(r) } else { let at = doc.count - fields[focus].behind; guard at > 0 else { return }; fields[focus].document?.remove(at: at - 1) }
                (fields[focus].units, fields[focus].caret, fields[focus].tail, fields[focus].mirrored, fields[focus].chosen) = ([], 0, 0, [], nil); seen.append((focus, texts[focus])); seenAt.append(now); return
            }
            var f = fields[focus]; if f.tail > 0 { f.units.removeSubrange(f.caret..<(f.caret + f.tail)); f.tail = 0; fields[focus] = f; report(); return }; guard f.caret > 0 else { return }
            if f.slate, f.units == [0xFEFF] { return }; remember()
            if f.quietErase { f.units.remove(at: f.caret - 1); f.caret -= 1; fields[focus] = f; seen.append((focus, texts[focus])); seenAt.append(now); return }
            f.units.remove(at: f.caret - 1); f.caret -= 1; if f.slate, f.units.isEmpty { f.units = [0xFEFF]; f.caret = 1 }; if f.rewrite != nil || f.shape != .none { settle(&f) }; fields[focus] = f; report() }
        case "⇥" where fields[focus].word != nil: key(.char("\t"), bytes: "\t") { [unowned self] in           // the editor completes the word
            var f = fields[focus]; let head = String(decoding: f.units[..<f.caret], as: UTF16.self), part = String(head.reversed().prefix { $0.isLetter || $0.isNumber }.reversed()), whole = f.word!
            guard !part.isEmpty else { put("    "); return }
            remember(); f.units.replaceSubrange((f.caret - part.utf16.count)..<f.caret, with: Array(whole.utf16)); f.caret += whole.utf16.count - part.utf16.count; fields[focus] = f; report() }
        case "⇥": key(.char("\t"), bytes: "\t") { [unowned self] in if focus + 1 < fields.count { blurred(focus); focus += 1; report() } }
        case "⏎" where fields[focus].multi: key(.char("\r"), bytes: "\r", focusKept: true) { [unowned self] in var f = fields[focus]; f.units.insert(contentsOf: Array(("\n" + f.indent).utf16), at: f.caret); f.caret += 1 + f.indent.utf16.count; settle(&f); fields[focus] = f; report(); rewriteLater(focus) }
        case "⏎": key(.char("\r"), bytes: "\r", focusKept: true) { [unowned self] in
            if fields[focus].chat { sent.append(String(decoding: fields[focus].units, as: UTF16.self)); fields[focus].units = fields[focus].slate ? [0xFEFF] : []; fields[focus].caret = fields[focus].units.count; fields[focus].y += fields[focus].shrink; report(text: !fields[focus].silentClear) }
            else if focus + 1 < fields.count { focus += 1; report() } }
        case "⌘": key(.other, bytes: "") {}
        case "Ⓐ" where fields[focus].document != nil: key(.other, bytes: "") { [unowned self] in choose(0..<fields[focus].document!.count) }
        case "⇠" where fields[focus].document != nil: key(.char(Session.leftArrow), bytes: "\u{1b}[D", arrow: true) { [unowned self] in                      // ⇧←
            let end = fields[focus].document!.count - fields[focus].behind, r = fields[focus].chosen ?? end..<end
            choose(Swift.max(0, r.lowerBound - 1)..<r.upperBound) }
        case "Ⓐ": key(.other, bytes: "") { [unowned self] in fields[focus].caret = 0; fields[focus].tail = fields[focus].units.count; report() }
        case "⇤": key(.other, bytes: "") { [unowned self] in                                                    // ⌥⇧←: the word before the caret is selected
            var f = fields[focus]; let end = f.caret + f.tail; var i = f.caret; while i > 0, f.units[i - 1] == 0x20 { i -= 1 }; while i > 0, f.units[i - 1] != 0x20, f.units[i - 1] != 0x0a { i -= 1 }; f.caret = i; f.tail = end - i; fields[focus] = f; report() }
        case "⌥": key(.other, bytes: "", erases: true) { [unowned self] in erase { u, c in var i = c; while i > 0, u[i - 1] == 0x20 { i -= 1 }; while i > 0, u[i - 1] != 0x20, u[i - 1] != 0x0a { i -= 1 }; return i } }
        case "⌃": key(.other, bytes: "", erases: true) { [unowned self] in erase { u, c in var i = c; while i > 0, u[i - 1] != 0x0a { i -= 1 }; return i } }
        case "↶": key(.other, bytes: "") { [unowned self] in guard let last = undo.popLast() else { return }; (fields[focus].units, fields[focus].caret) = last; report() }
        case "⎘": key(.other, bytes: "") { [unowned self] in put(clipboard) }
        case "↑": key(.other, bytes: "") { [unowned self] in fields[focus].caret = 0; report() }
        case "↓": key(.other, bytes: "") { [unowned self] in fields[focus].caret = fields[focus].units.count; report() }
        case "←" where fields[focus].document != nil, "→" where fields[focus].document != nil: key(.char(c == "←" ? Session.leftArrow : Session.rightArrow), bytes: c == "←" ? "\u{1b}[D" : "\u{1b}[C", arrow: true) { [unowned self] in
            if let r = fields[focus].chosen { fields[focus].behind = fields[focus].document!.count - (c == "←" ? r.lowerBound : r.upperBound) }
            else { fields[focus].behind = c == "←" ? Swift.min(fields[focus].document!.count, fields[focus].behind + 1) : Swift.max(0, fields[focus].behind - 1) }
            (fields[focus].units, fields[focus].caret, fields[focus].tail, fields[focus].mirrored, fields[focus].chosen) = ([], 0, 0, [], nil) }
        case "←": key(.char(Session.leftArrow), bytes: "\u{1b}[D", arrow: true) { [unowned self] in if fields[focus].caret > 0 { fields[focus].caret -= 1; report() } }
        case "→": key(.char(Session.rightArrow), bytes: "\u{1b}[C", arrow: true) { [unowned self] in if fields[focus].caret < fields[focus].units.count { fields[focus].caret += 1; report() } }
        case "⚑": fill("Nguyễn Văn An")
        case "…": wait(700)
        default: key(.char(c), bytes: String(c)) {}
        }
    }
    /// The page's own document: `r` of it is selected, and its hidden box now holds a selected copy.
    private func choose(_ r: Range<Int>) {
        guard !r.isEmpty, let doc = fields[focus].document else { return }
        (fields[focus].chosen, fields[focus].units, fields[focus].caret, fields[focus].tail, fields[focus].mirrored) = (r, Array(doc[r]), 0, r.count, [])
        report()
    }
    /// The page empties its own document by script (a new note, a message sent): the browser is not told, not even where the caret stands now (Helium, 2026-12-30: the next letter was taken for more of the last word).
    func wipe() { (fields[focus].units, fields[focus].caret, fields[focus].tail, fields[focus].document, fields[focus].behind, fields[focus].chosen, fields[focus].mirrored) = ([], 0, 0, fields[focus].document == nil ? nil : [], 0, nil, []) }
    private func erase(_ from: ([UInt16], Int) -> Int) {
        var f = fields[focus]; if f.slate, f.units == [0xFEFF] { return }
        let i = from(f.units, f.caret); guard i < f.caret else { return }
        remember(); f.units.removeSubrange(i..<f.caret); f.caret = i; if f.slate, f.units.isEmpty { f.units = [0xFEFF]; f.caret = 1 }; settle(&f); fields[focus] = f; report()
    }
    /// Each key once inside the question number `nest.at` of the timer that is running when it comes.
    func typeNesting(_ keys: String, ms: (Int) -> Double) {
        var i = 0
        nest.type(keys, wait: { wait(ms(i)); i += 1 }) { c in press(c, ms: 0) }
    }
    /// The send button of the composer: the page takes the text and clears the field by script.
    func sendButton(knownAfter: Double) {
        post { [unowned self] in
            sent.append(String(decoding: fields[focus].units, as: UTF16.self)); fields[focus].units = []; fields[focus].caret = 0; fields[focus].y += fields[focus].shrink; report(text: !fields[focus].silentClear) }
        clickKnownAt = now + knownAfter
    }
    /// A click on field `i` (caret at its end).
    func click(_ i: Int, knownAfter: Double) {
        post { [unowned self] in blurred(focus); focus = i; fields[i].caret = fields[i].units.count; report() }
        clickKnownAt = now + knownAfter
    }
    func done() { wait(6000) }
    /// The page starts on something of its own three milliseconds before this key.
    func pressBusy(_ c: Character, ms: Double, _ seconds: Double) { if seconds > 0 { wait(ms - 3); busy(seconds); press(c, ms: 3) } else { press(c, ms: ms) } }
    /// The page has something of its own to do (an autosave, a debounced handler): nothing sent now is handled, nothing asked is answered, for that long.
    func busy(_ seconds: Double) { work.append((now, seconds, {}, nil)) }
    /// Another app comes to the front (`deactivateServer`: the word is committed), and later this one again.
    func leaveApp() { session.commit(self); session.reset(); session.fieldChanged() }
    /// The input method is attached again without having been detached (`activateServer`).
    func attachedAgain() { if session.holding { session.commit(self) }; session.reset(); session.fieldChanged() }
    /// ⌘A: a shortcut GTV sees as an unknown key; the page reports everything selected.
    func selectAll(ms: Double = 150) { press("⌘", ms: ms); post { [unowned self] in fields[focus].caret = 0; fields[focus].tail = fields[focus].units.count; report() } }
}
