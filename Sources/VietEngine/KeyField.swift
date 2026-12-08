import Foundation

/// Ô của ứng dụng không cho bộ gõ thay chữ đã gõ (winit bỏ tham số `replacementRange`) khi người dùng đã cấp quyền gửi phím:
/// phím thường đi nguyên văn vào ô; khi phải sửa chữ, bộ gõ gửi phím ⌫ rồi chữ mới qua hệ thống (đường phím). Không soạn từ
/// (marked text) nên ứng dụng không gạch chân / bôi nền gì.
///
/// Phiên gõ dùng ô này như một terminal không đọc được màn hình (`Session.handleTerminal`, kiểu `.inlineBare`): mỗi lần sửa
/// là "n ký tự xoá + chữ mới". Ô giữ hai bản chữ ngay trước con trỏ:
/// - `ideal`: chữ theo phiên gõ (đích);
/// - `actual`: chữ sau mọi phím ứng dụng ĐÃ xử lý. Bộ gõ thấy từng phím (của người dùng lẫn ⌫ của chính nó) đúng lúc ứng dụng
///   lấy phím đó khỏi hàng đợi, nên bản này đúng theo thứ tự ứng dụng xử lý — kể cả khi phím của người dùng đã nằm trong hàng
///   đợi trước các phím bộ gõ gửi (ứng dụng khựng).
/// Lần sửa kế tiếp tính từ `predicted` (bản `actual` sau khi các phím đã gửi tới nơi) tới `ideal`: phím tới lệch thứ tự chỉ
/// làm chữ sai trong chốc lát, lần sửa sau đưa về đúng.
public final class KeyField: TextClient {
    /// Một lần gửi: `deletes` phím ⌫ rồi `text`.
    public struct Batch: Equatable {
        public let deletes: Int
        public let text: String
    }

    /// Phím của người dùng làm gì với ô khi đi nguyên văn.
    public enum RawEffect: Equatable {
        /// Chèn chữ ở con trỏ.
        case text(String)
        /// Xoá ký tự trước con trỏ.
        case backspace
        /// Không biết (⏎, ⇥, mũi tên, phím tắt…): chữ trước con trỏ không còn là chữ đang theo dõi.
        case unknown
    }

    private struct Flight {
        var remaining: Int
        let text: [Unicode.Scalar]
        /// Chữ của lần gửi đã tính vào `actual` (ngay sau ⌫ cuối của nó); chỉ còn chờ xem phím chữ có qua bộ gõ không.
        var textApplied: Bool
        let postedAt: Double
    }

    public private(set) var ideal: [Unicode.Scalar] = []
    public private(set) var actual: [Unicode.Scalar] = []
    private var flights: [Flight] = []

    /// Gửi phím ra hệ thống. false: không gửi được (mất quyền…).
    public var post: ((Batch) -> Bool)?
    public var clock: () -> Double = { ProcessInfo.processInfo.systemUptime }
    public var scheduler: (Double, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Số phím của người dùng tới khi phím bộ gõ gửi còn trên đường (ứng dụng khựng) — để ghi nhật ký.
    public private(set) var surprises = 0
    /// Phím chữ bộ gõ gửi có đi qua bộ gõ không (nil: chưa biết).
    public private(set) var textThroughIME: Bool?
    /// Phím đã gửi quá hạn này mà chưa tới: coi như mất.
    public static let flightLimit = 2.0
    private static let keep = 96

    public init() {}

    public var inFlight: Bool { !flights.isEmpty }

    /// Bỏ mọi thứ đang theo dõi (click, phím tắt, đổi ô…). Phím đã gửi mà chưa tới vẫn tới ứng dụng; chỉ thôi tính chúng.
    public func reset() {
        ideal.removeAll()
        actual.removeAll()
        flights.removeAll()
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
        if case .unknown = effect {
            reset()
            return
        }
        Self.apply(effect, to: &actual)
        if !handled { Self.apply(effect, to: &ideal) }
        trim()
    }

    /// Một phím ⌫ bộ gõ gửi vừa tới ứng dụng.
    public func ownBackspace() {
        // Lần gửi trước chỉ còn chờ phím chữ mà ⌫ của lần sau đã tới: phím chữ không đi qua bộ gõ.
        while let first = flights.first, first.textApplied {
            textThroughIME = false
            flights.removeFirst()
        }
        guard !flights.isEmpty else { return }
        if !actual.isEmpty { actual.removeLast() }
        flights[0].remaining -= 1
        guard flights[0].remaining <= 0 else { return }
        // Chữ được gửi liền sau ⌫ cuối: ứng dụng xử lý nó ngay sau phím này.
        actual += flights[0].text
        if flights[0].text.isEmpty { flights.removeFirst() } else { flights[0].textApplied = true }
        trim()
    }

    /// Phím chữ bộ gõ gửi vừa đi qua bộ gõ.
    public func ownText() {
        textThroughIME = true
        guard let first = flights.first, first.remaining <= 0 else { return }
        if !first.textApplied { actual += first.text }
        flights.removeFirst()
        trim()
    }

    // MARK: - Đối chiếu

    /// Chữ trước con trỏ sau khi mọi phím đã gửi tới nơi (không có phím nào khác xen vào).
    public var predicted: [Unicode.Scalar] {
        var s = actual
        for f in flights where !f.textApplied {
            s.removeLast(min(max(0, f.remaining), s.count))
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
        let text = Array(batch.text.unicodeScalars)
        if batch.deletes == 0 {
            // Không có ⌫ nào để biết lúc phím chữ tới: tính ngay.
            actual += text
            flights.append(Flight(remaining: 0, text: text, textApplied: true, postedAt: clock()))
        } else {
            flights.append(Flight(remaining: batch.deletes, text: text, textApplied: false, postedAt: clock()))
        }
        return batch
    }

    private static func apply(_ effect: RawEffect, to s: inout [Unicode.Scalar]) {
        switch effect {
        case let .text(t): s += Array(t.unicodeScalars)
        case .backspace: if !s.isEmpty { s.removeLast() }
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
    public func replaceViaMarkedText(location: Int, length: Int, with text: String) {}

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

    public func schedule(after delay: Double, _ work: @escaping () -> Void) { scheduler(delay, work) }
    public func currentTime() -> Double { clock() }
}
