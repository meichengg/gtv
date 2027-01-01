import Foundation

/// Ô của ứng dụng không cho bộ gõ thay chữ đã gõ (winit bỏ tham số `replacementRange`) khi người dùng đã cấp quyền gửi phím:
/// phím thường đi nguyên văn vào ô; khi phải sửa chữ, bộ gõ gửi phím ⌫ qua hệ thống (đường phím): ứng dụng xoá phần chữ
/// khác đi, và ở phím ⌫ cuối của lần gửi ("phím mang chữ") bộ gõ chốt chữ mới bằng InputMethodKit — ứng dụng nhận lần chốt
/// thay cho phím ⌫ đó. Không có từ nào ở trạng thái đang soạn giữa hai phím nên ứng dụng không gạch chân / bôi nền gì.
///
/// Phiên gõ dùng ô này như một terminal không đọc được màn hình (`Session.handleTerminal`, kiểu `.inlineBare`): mỗi lần sửa
/// là "n ký tự xoá + chữ mới". Ô giữ hai bản chữ ngay trước con trỏ:
/// - `ideal`: chữ theo phiên gõ (đích);
/// - `actual`: chữ sau mọi phím ứng dụng ĐÃ xử lý. Bộ gõ thấy từng phím (của người dùng lẫn ⌫ của chính nó) đúng lúc ứng dụng
///   lấy phím đó khỏi hàng đợi, và chính bộ gõ quyết định mỗi phím làm gì (đi thẳng, hay nhận lần chốt chữ) — nên bản này
///   đúng theo thứ tự ứng dụng xử lý, kể cả khi phím của người dùng nằm trước hay xen giữa các phím bộ gõ gửi.
/// Lần sửa kế tiếp tính từ `predicted` (bản `actual` sau khi các phím đã gửi tới nơi) tới `ideal`: phím tới lệch thứ tự chỉ
/// làm chữ sai trong chốc lát, lần sửa sau đưa về đúng.
public final class KeyField: TextClient {
    /// Một lần sửa: xoá `deletes` ký tự trước con trỏ rồi chèn `text`.
    public struct Batch: Equatable {
        public let deletes: Int
        public let text: String
        /// Số phím ⌫ phải gửi: mỗi ký tự xoá một phím, thêm một phím mang chữ khi có chữ phải chèn.
        public var backspaces: Int { deletes + (text.isEmpty ? 0 : 1) }
    }

    /// Phím của người dùng làm gì với ô khi đi nguyên văn.
    public enum RawEffect: Equatable {
        /// Chèn chữ ở con trỏ.
        case text(String)
        /// Xoá ký tự trước con trỏ.
        case backspace
        /// Xoá bấy nhiêu ký tự trước con trỏ (phím xoá cả từ mà bộ gõ tự làm, xem `wordDelete`).
        case delete(Int)
        /// ← / →: con trỏ dời qua một ký tự.
        case left, right
        /// Không biết (⏎, ⇥, ↑ ↓, phím tắt…): chữ trước con trỏ không còn là chữ đang theo dõi.
        case unknown
    }

    private struct Flight {
        /// Số phím ⌫ xoá chữ còn chưa tới.
        var remaining: Int
        /// Chữ chốt ở phím ⌫ kế tiếp sau đó (rỗng: không có phím mang chữ).
        let text: [Unicode.Scalar]
        let postedAt: Double
    }

    public private(set) var ideal: [Unicode.Scalar] = []
    public private(set) var actual: [Unicode.Scalar] = []
    private var flights: [Flight] = []
    /// Chữ con trỏ đã lùi qua, đang đứng sau nó (ký tự sát con trỏ ở cuối mảng).
    private var ahead: [Unicode.Scalar] = []
    /// Đã có lý do bỏ theo dõi (`forget`) lúc còn phím đã gửi trên đường: bỏ khi chúng tới hết và ô đã đúng đích.
    public private(set) var forgetPending = false

    /// Gửi phím ra hệ thống. false: không gửi được (mất quyền…).
    public var post: ((Batch) -> Bool)?
    public var clock: () -> Double = { ProcessInfo.processInfo.systemUptime }
    public var scheduler: (Double, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Số phím của người dùng tới khi phím bộ gõ gửi còn trên đường (ứng dụng khựng) — để ghi nhật ký.
    public private(set) var surprises = 0
    /// Phím đã gửi quá hạn này mà chưa tới: coi như mất.
    public static let flightLimit = 2.0
    private static let keep = 96

    public init() {}

    /// Còn phím đã gửi mà ứng dụng chưa xử lý.
    public var inFlight: Bool { !flights.isEmpty }

    /// Số lần sửa đã gửi mà chưa tới hết.
    public var flightCount: Int { flights.count }

    /// Bỏ mọi thứ đang theo dõi (phím tắt, mũi tên, ⏎, đổi ô…). Phím đã gửi mà chưa tới vẫn tới ứng dụng; chỉ thôi tính chúng
    /// — phím mang chữ của chúng khi đó đi thẳng như một phím ⌫ thường (chữ không còn được chốt).
    public func reset() {
        ideal.removeAll()
        actual.removeAll()
        ahead.removeAll()
        flights.removeAll()
        forgetPending = false
    }

    /// Có dấu hiệu con trỏ đã ở chỗ khác (click, phím bộ gõ không thấy): bỏ phần chữ đang theo dõi. Còn phím đã gửi trên
    /// đường thì chưa bỏ ngay: bỏ ngay là phím mang chữ của lần sửa đó tới như một phím ⌫ thường — ứng dụng xoá thêm một
    /// ký tự và chữ mới không bao giờ được chốt ("ca" + phím dấu còn lại "c" rồi mất luôn). Lần sửa đã gửi thì đằng nào cũng
    /// tới ứng dụng; để nó tới trọn vẹn (và ô về đúng đích) rồi mới bỏ theo dõi. Dấu hiệu tới đúng lúc còn phím trên đường
    /// — vài chục mili giây sau phím trước — hầu như luôn là dấu hiệu muộn của một việc xảy ra trước đó (bộ đếm click của
    /// macOS 27 công bố chậm tới 0,5 s), không phải một cú click vừa xen vào giữa hai phím.
    public func forget() {
        if flights.isEmpty {
            reset()
        } else {
            forgetPending = true
        }
    }

    /// Các phím đã gửi tới hết và ô đã đúng đích: bỏ theo dõi nếu đang chờ bỏ (`forget`). Trả về true nếu vừa bỏ.
    @discardableResult
    public func settle() -> Bool {
        guard forgetPending, flights.isEmpty, actual == ideal else { return false }
        reset()
        return true
    }

    /// Có phím đã gửi quá hạn mà chưa tới (ứng dụng mất focus đúng lúc, mất quyền…): chữ trong ô không còn biết chắc.
    public func expired() -> Bool {
        guard let first = flights.first else { return false }
        return clock() - first.postedAt > Self.flightLimit
    }

    // MARK: - Phím ứng dụng xử lý, theo đúng thứ tự

    /// Phím của người dùng (luôn đi nguyên văn tới ứng dụng). `handled`: phiên gõ đã tự ghi kết quả của phím này vào `ideal`
    /// (qua `insertText`); không thì phím đi nguyên văn cũng là đích.
    public func userKey(_ effect: RawEffect, handled: Bool) {
        if !flights.isEmpty { surprises += 1 }
        switch effect {
        case .unknown:
            reset()
            return
        case .left, .right:
            // Chỉ khi ô đang đúng đích và không còn phím nào trên đường: chúng xoá / chèn ở chỗ con trỏ đứng lúc tới.
            let left = effect == .left
            guard flights.isEmpty, !forgetPending, actual == ideal, let next = left ? ideal.last : ahead.last, TypedLine.isPlain(next) else {
                reset()
                return
            }
            if left {
                ideal.removeLast()
                actual.removeLast()
                ahead.append(next)
            } else {
                ahead.removeLast()
                ideal.append(next)
                actual.append(next)
            }
            return
        default: break
        }
        Self.apply(effect, to: &actual)
        if !handled { Self.apply(effect, to: &ideal) }
        trim()
    }

    /// Chỉ riêng phím này đi nguyên văn đã cho đúng chữ (không phải sửa gì): chữ thường của một từ, dấu cách…
    public func rawSuffices(_ effect: RawEffect, handled: Bool) -> Bool {
        if effect == .unknown || effect == .left || effect == .right { return true }
        var after = predicted
        // (Phím đi nguyên văn được ứng dụng xử lý NGAY, trước các phím đã gửi còn trên đường.)
        if !flights.isEmpty {
            var now = actual
            Self.apply(effect, to: &now)
            for f in flights {
                now.removeLast(min(f.remaining, now.count))
                now += f.text
            }
            after = now
        } else {
            Self.apply(effect, to: &after)
        }
        var want = ideal
        if !handled { Self.apply(effect, to: &want) }
        return after == want
    }

    /// Phím của người dùng mà bộ gõ GIỮ LẠI (ứng dụng không nhận phím): bộ gõ chốt `placeholder` vào ô thay cho nó — ký tự
    /// không hiện gì, lần sửa gửi ngay sau đó xoá nó cùng phần chữ khác. Nhờ vậy khung hình ứng dụng vẽ giữa phím này và
    /// lần sửa trông y như trước khi gõ phím, không có phím nguyên văn nào nháy lên.
    public func swallowedKey(_ effect: RawEffect, handled: Bool, placeholder: String) {
        if !flights.isEmpty { surprises += 1 }
        if !handled { Self.apply(effect, to: &ideal) }
        actual += Array(placeholder.unicodeScalars)
    }

    /// Một phím ⌫ bộ gõ gửi vừa tới ứng dụng. Trả về chữ phải chốt NGAY ở phím này (phím mang chữ: bộ gõ chốt chữ đó bằng
    /// InputMethodKit, ứng dụng không nhận phím ⌫ này); nil: phím đi thẳng, ứng dụng xoá một ký tự.
    public func ownBackspace() -> String? {
        guard !flights.isEmpty else {
            // Lần gửi đã bị bỏ theo dõi (click, phím tắt…): phím đi thẳng.
            if !actual.isEmpty { actual.removeLast() }
            return nil
        }
        if flights[0].remaining > 0 {
            flights[0].remaining -= 1
            if !actual.isEmpty { actual.removeLast() }
            if flights[0].remaining == 0, flights[0].text.isEmpty { flights.removeFirst() }
            return nil
        }
        let text = flights.removeFirst().text
        actual += text
        trim()
        var view = String.UnicodeScalarView()
        view.append(contentsOf: text)
        return String(view)
    }

    // MARK: - Xoá cả từ (⌥⌫)

    /// Phần chữ phím "xoá cả từ" xoá theo luật của egui (`ccursor_previous_word`): ký tự ngay trước con trỏ, rồi cả dãy ký
    /// tự cùng loại (chữ của từ / không phải) với ký tự kế đó. `open`: dãy chạm tới đầu phần chữ đang theo dõi mà chưa gặp
    /// ký tự khác loại — ứng dụng còn xoá tiếp sang phần chữ bộ gõ không biết.
    static func wordSpan(_ s: [Unicode.Scalar], word: (Unicode.Scalar) -> Bool) -> (count: Int, open: Bool) {
        guard s.count >= 2 else { return (s.count, true) }
        let kind = word(s[s.count - 2])
        var n = 2
        while n < s.count {
            if word(s[s.count - 1 - n]) != kind { return (n, false) }
            n += 1
        }
        return (n, true)
    }

    /// Chữ của từ theo luật egui hiện nay (`char::is_alphanumeric` hoặc "_").
    static func isWord(_ u: Unicode.Scalar) -> Bool {
        if u == "_" || u.properties.isAlphabetic { return true }
        switch u.properties.generalCategory {
        case .decimalNumber, .letterNumber, .otherNumber: return true
        default: return false
        }
    }

    /// Chữ của từ theo luật egui tới 0.29 (`is_ascii_alphanumeric` hoặc "_"): chữ có dấu, "đ", "ư"… bị coi như dấu câu.
    static func isASCIIWord(_ u: Unicode.Scalar) -> Bool {
        u == "_" || (u.isASCII && (u.properties.isAlphabetic || u.properties.generalCategory == .decimalNumber))
    }

    /// Ai xoá gì ở phím xoá cả từ (xem `wordDelete`).
    public enum WordDelete: Equatable {
        /// Bộ gõ tự xoá bấy nhiêu ký tự trước con trỏ: luật của ứng dụng cho kết quả khác.
        case own(Int)
        /// Ứng dụng tự xoá, và xoá đúng bấy nhiêu ký tự của phần đang theo dõi (hai luật như nhau ở đây). Dãy chạm đầu phần
        /// đang theo dõi thì nó còn có thể xoá tiếp sang phần bộ gõ không biết — khi đó phần đang theo dõi cũng đã hết.
        case app(Int)
    }

    /// Phím xoá cả từ (⌥⌫) ở ứng dụng mà luật "một từ" chỉ tính chữ ASCII (egui tới 0.29 — RustCord: gõ "đẳng" rồi ⌥⌫ còn
    /// "đẳ", "xin chào" còn "xin ch"). `.own`: số ký tự bộ gõ phải tự xoá để từ tiếng Việt được xoá như một từ không dấu ở
    /// chính ứng dụng đó — cùng luật của egui, chỉ khác là chữ có dấu cũng là chữ. `.app`: hai luật cho cùng kết quả (từ
    /// không dấu, dấu cách, dấu câu) — để ứng dụng tự xử lý phím, bộ gõ chỉ ghi lại phần nó xoá (lần ⌥⌫ kế tiếp vẫn biết
    /// chữ trước con trỏ). nil: không biết chữ trước con trỏ.
    public func wordDelete() -> WordDelete? {
        let want = Self.wordSpan(ideal, word: Self.isWord)
        guard want.count > 0 else { return nil }
        // Còn phím đã gửi trên đường (⌥⌫ bấm sát ngay sau một phím dấu): ứng dụng sẽ xử lý ⌥⌫ TRƯỚC các phím đó, trên chữ còn
        // sửa dở — không để nó tự xoá.
        if !flights.isEmpty { return .own(want.count) }
        guard actual == ideal else { return .own(want.count) }      // còn lần sửa chưa gửi
        let native = Self.wordSpan(actual, word: Self.isASCIIWord)
        guard native.count == want.count, native.open == want.open else { return .own(want.count) }
        // Cùng phần chữ. Cả hai chạm đầu phần đang theo dõi: ứng dụng xoá tiếp sang phần bộ gõ không biết theo loại của dãy
        // — hai luật xếp dãy này khác loại (dãy chữ có dấu) thì ứng dụng coi nó như dấu câu và xoá lố sang dấu cách / từ có
        // dấu đứng trước.
        if want.open, ideal.count >= 2 {
            let second = ideal[ideal.count - 2]
            if Self.isWord(second) != Self.isASCIIWord(second) { return .own(want.count) }
        }
        return .app(want.count)
    }

    // MARK: - Đối chiếu

    /// Chữ trước con trỏ sau khi mọi phím đã gửi tới nơi (không có phím nào khác xen vào).
    public var predicted: [Unicode.Scalar] {
        var s = actual
        for f in flights {
            s.removeLast(min(f.remaining, s.count))
            s += f.text
        }
        return s
    }

    /// Lần gửi đưa ô về `ideal`; nil: ô đã (sẽ) đúng.
    public func plan() -> Batch? {
        let now = predicted
        guard now != ideal else { return nil }
        var p = 0
        while p < now.count, p < ideal.count, now[p] == ideal[p] { p += 1 }
        var text = String.UnicodeScalarView()
        text.append(contentsOf: ideal[p...])
        return Batch(deletes: now.count - p, text: String(text))
    }

    /// Tính lần sửa còn thiếu và gửi. Trả về lần đã gửi.
    @discardableResult
    public func reconcile() -> Batch? {
        guard let batch = plan(), let post else { return nil }
        guard post(batch) else {
            reset()
            return nil
        }
        flights.append(Flight(remaining: batch.deletes, text: Array(batch.text.unicodeScalars), postedAt: clock()))
        return batch
    }

    private static func apply(_ effect: RawEffect, to s: inout [Unicode.Scalar]) {
        switch effect {
        case let .text(t): s += Array(t.unicodeScalars)
        case .backspace: if !s.isEmpty { s.removeLast() }
        case let .delete(n): s.removeLast(min(max(n, 0), s.count))
        case .left, .right: break           // (`userKey`)
        case .unknown: s.removeAll()
        }
    }

    /// Chỉ giữ phần cuối: phần đầu giống nhau ở cả hai bản và không lần sửa nào còn chạm tới.
    private func trim() {
        guard flights.isEmpty, ideal.count > Self.keep, actual.count > Self.keep else { return }
        var p = 0
        while p < ideal.count, p < actual.count, ideal[p] == actual[p] { p += 1 }
        let drop = min(p, min(ideal.count, actual.count) - Self.keep / 2)
        guard drop > 0 else { return }
        ideal.removeFirst(drop)
        actual.removeFirst(drop)
    }

    // MARK: - TextClient (phiên gõ kiểu terminal không đọc được màn hình)

    public func selectedRange() -> (location: Int, length: Int)? { nil }
    public func text(location: Int, length: Int) -> String? { nil }
    public func replaceText(location: Int, length: Int, with text: String) {}
    public func setMarkedText(_ text: String) {}
    public func kitHit(before caret: Int) -> Int? { nil }
    public func replaceComposed(location: Int, length: Int, with text: String, hidden: Bool) { replaceText(location: location, length: length, with: text) }        // (đường phím không bao giờ ở một ô WebKit)
    public func replaceViaMarkedText(location: Int, length: Int, with text: String) {}

    /// Từ (dãy chữ cái) nằm sát trước con trỏ theo đích hiện tại — để phiên gõ gõ tiếp vào nó (`Session.handleTerminal`).
    /// Chỉ chữ dựng sẵn, mỗi chữ một code point (như bộ gõ xuất); dài quá một từ tiếng Việt thì thôi.
    public func knownWordBeforeCaret() -> String? {
        // Đang chờ bỏ theo dõi (có dấu hiệu con trỏ đã ở chỗ khác): phần chữ còn giữ chỉ để các phím đã gửi tới trọn vẹn —
        // không gõ tiếp vào nó.
        guard !forgetPending else { return nil }
        var n = 0
        while n < ideal.count, n <= 12, ideal[ideal.count - 1 - n].properties.isAlphabetic { n += 1 }
        guard n > 0, n <= 12 else { return nil }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: ideal[(ideal.count - n)...])
        let word = String(view)
        return word.unicodeScalars.count == word.count ? word : nil
    }

    /// Chuỗi kiểu terminal: DEL / BS xoá ký tự trước con trỏ, ký tự khác được chèn.
    public func insertText(_ text: String) {
        for u in text.unicodeScalars {
            if u.value == 0x7f || u.value == 0x08 {
                if !ideal.isEmpty { ideal.removeLast() }
            } else {
                ideal.append(u)
            }
        }
    }

    /// Phiên gõ ghi phím ⏎ ("\r") ngay sau lần sửa cùng phím: ⏎ là phím bộ gõ gửi lại, không phải chữ của ô.
    @discardableResult
    public func dropTrailingReturn() -> Bool {
        guard let last = ideal.last, last.value == 0x0d else { return false }
        ideal.removeLast()
        return true
    }

    public func schedule(after delay: Double, _ work: @escaping () -> Void) { scheduler(delay, work) }
    public func currentTime() -> Double { clock() }
}
