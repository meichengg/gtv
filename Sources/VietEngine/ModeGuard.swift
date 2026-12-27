/// Giữ chế độ Việt / Anh cố định khi người dùng không định đổi nó — phần thuần (không gọi hệ thống) để test trực tiếp;
/// GTVInput (`Modes`, `InputController`) đưa sự kiện vào.
///
/// Đo trên máy người dùng (macOS 27, 12/2026; sổ của LockIME — công cụ giữ bộ gõ họ phải cài thêm vì GTV "hay nhảy sang
/// English khi chuyển ứng dụng"): mỗi lần chế độ nhảy đều bắt đầu bằng chính phím tắt ⌘⇧ của GTV, 0,4 – 0,7 giây trước một
/// lần chuyển ứng dụng — ⌘Tab bấm hụt thành ⌘⇧ (phím ⇧ nằm ngay dưới Tab), thả ra, rồi bấm lại ⌘Tab. macOS không tự đổi lần nào
/// (phím tắt đổi bộ gõ của hệ thống trên máy đó đều tắt).

/// Phím tắt vừa đổi Việt → Anh mà từ đó chưa phím nào được gõ ở chế độ mới. Nếu ngay sau đó người dùng chuyển ứng dụng bằng
/// chính phím bổ trợ của phím tắt (⌘ của ⌘⇧ → ⌘Tab) thì đó là một cú chuyển ứng dụng bấm hụt, không phải lần đổi chế độ:
/// quay về tiếng Việt.
///
/// Chỉ chiều Việt → Anh: chiều kia bấm hụt thì chữ vẫn gõ được, còn ở đây người dùng gõ ra số / chữ không dấu ở ứng dụng kế
/// tiếp mà không biết vì sao. Người thật sự muốn "đổi sang tiếng Anh rồi chuyển ứng dụng ngay" thì bấm lại phím tắt ở ứng dụng
/// kia.
///
/// Quy tắc này không bao giờ tự tắt. 1.15.7 thôi dùng nó vĩnh viễn sau một lần thấy bấm lại phím tắt rồi gõ liền 15 phím ở tiếng Anh, coi là "muốn
/// tiếng Anh thật". Gõ lệnh trong terminal sau một cú bấm hụt nữa cũng y như vậy: trên máy người dùng nó đã tắt từ lúc nào không biết, và chế độ lại
/// nhảy (23/12/2026: ba lần, đều là ⌘⇧ trong Zen rồi ⌘Tab sang Rex sau chưa tới nửa giây).
public struct UnusedToggle {
    /// Phím bổ trợ được nhấn lại trong bấy nhiêu giây kể từ lúc phím tắt có tác dụng (đo được: 0,4 – 0,7).
    public static let retryWindow = 1.2
    /// Lần chuyển ứng dụng phải tới trong bấy nhiêu giây kể từ lần nhấn đó: bảng chuyển ứng dụng có thể được giữ mở một lúc.
    public static let switchWindow = 8.0

    /// Biết chắc tới đâu rằng lần nhấn phím tắt là nhấn rồi nhả trơn.
    public enum Certainty: Sendable {
        /// Bàn phím thật: đồng hồ HID ghi từng phím.
        case certain
        /// Điều khiển từ xa: bộ đếm của hệ thống nói không có phím nào xen vào.
        case counted
        /// Không biết, hay chưa biết.
        case unknown

        /// Chưa gõ phím nào mà sang ứng dụng khác trong bấy nhiêu giây kể từ lúc nhả thì không phải lần đổi chế độ, dù không thấy phím bổ trợ được nhấn
        /// lại: chưa ai kịp nhìn chế độ mới. (Càng không chắc thì càng rộng: ⌘⇧C chép địa chỉ trang rồi bấm sang cửa sổ khác bằng chuột cũng là nó.)
        public var switchesWithin: Double {
            switch self {
            case .certain: return 0
            case .counted: return 1.2
            case .unknown: return 20
            }
        }
    }

    private var toggled: (at: Double, app: String, certainty: Certainty)?
    private var retriedAt: Double?

    public init() {}

    /// Phím tắt vừa đổi sang tiếng Anh, ở ứng dụng `app`.
    public mutating func toggledToEnglish(at t: Double, in app: String, _ certainty: Certainty = .certain) {
        toggled = (t, app, certainty)
        retriedAt = nil
    }

    /// Bộ đếm của hệ thống vừa cho biết lần nhấn ấy là nhấn trơn.
    public mutating func confirmed() { toggled?.certainty = .counted }

    /// Lúc phím tắt có tác dụng, khi còn chờ xem phím bổ trợ có được nhấn lại không; nil: không chờ gì.
    public var awaitingRetry: Double? { retriedAt == nil ? toggled?.at : nil }

    /// Phím bổ trợ của phím tắt (không tính ⇧) vừa được nhấn lại, một mình.
    public mutating func modifierPressed(at t: Double) {
        guard let toggled, retriedAt == nil else { return }
        if t - toggled.at <= Self.retryWindow, t >= toggled.at { retriedAt = t } else if toggled.certainty == .certain { self.toggled = nil }
    }

    /// Phím bổ trợ đã được nhấn lại và chưa biết có chuyển ứng dụng không (bảng chuyển ứng dụng còn đang mở).
    public func retrying(at t: Double) -> Bool {
        guard toggled != nil, let retriedAt else { return false }
        return t - retriedAt <= Self.switchWindow
    }

    /// Có phím được gõ: lần đổi chế độ vừa rồi đã được dùng.
    public mutating func keyTyped() { modeChanged() }

    /// Chế độ vừa đổi vì bất kỳ lý do gì (gọi trước `toggledToEnglish`).
    public mutating func modeChanged() {
        toggled = nil
        retriedAt = nil
    }

    /// Ứng dụng nhận phím vừa thành `app`. Trả về true nếu lần đổi chế độ kia là một cú chuyển ứng dụng bấm hụt: GTV quay về
    /// tiếng Việt.
    public mutating func arrived(in app: String, at t: Double) -> Bool {
        guard let toggled, app != toggled.app else { return false }
        let slipped = retriedAt.map { t - $0 <= Self.switchWindow && t >= $0 } ?? false
            || (t >= toggled.at && t - toggled.at < toggled.certainty.switchesWithin)
        modeChanged()
        return slipped
    }
}

/// GTV bỏ qua một chế độ không do người dùng chọn thì chọn lại chế độ của mình. Một công cụ giữ bộ gõ (LockIME, Input Source
/// Pro, script của người dùng…) thấy vậy lại chọn chế độ của nó: hai bên giành nhau vài lần mỗi giây — biểu tượng nhấp nháy,
/// rồi công cụ kia bỏ cuộc và chế độ kẹt ở bên GTV (máy người dùng: LockIME báo "conflictPaused", máy kẹt ở English). Bên kia
/// giành lại lần thứ `limit` thì đó là ý của người dùng đã cài nó: GTV theo.
///
/// Một lần hệ thống tự chọn lại chế độ nó nhớ cho ứng dụng thì không giành lại: GTV chọn xong là yên. Cùng một lần đổi được
/// báo hai lần (setValue và thông báo) chỉ tính một: phải thấy chế độ của GTV đã có hiệu lực ở giữa (`regained`).
public struct ModeContest {
    public static let window = 1.5
    public static let limit = 3

    private var mode: Bool?
    private var count = 0
    private var lastAt = -Double.infinity
    private var effective = false

    public init() {}

    /// Vừa đổi ứng dụng / ô nhập liệu, hay người dùng vừa tự chọn chế độ: đếm lại từ đầu.
    public mutating func reset() { self = ModeContest() }

    /// Hệ thống báo chế độ GTV vừa chọn lại đã có hiệu lực.
    public mutating func regained() { effective = true }

    /// GTV sắp bỏ qua chế độ `on` (true: tiếng Việt). Trả về true nếu phải thôi giành và theo nó.
    public mutating func rejects(_ on: Bool, at t: Double) -> Bool {
        if mode == on, t - lastAt < Self.window {
            if effective { count += 1 }
        } else {
            count = 1
        }
        mode = on
        lastAt = t
        effective = false
        return count >= Self.limit
    }
}

/// Một lần GIỮ phím bổ trợ, từ lúc phím bổ trợ đầu tiên được nhấn tới lúc nhả hết. Phím tắt đổi chế độ là nhấn rồi nhả ⌘⇧
/// "trơn": cả lần giữ phải trơn, không chỉ từ lúc đủ tổ hợp — ⌘Tab rồi ⇧ (lùi một ứng dụng), ⌘C rồi ⇧, mà không nhả ⌘ ở giữa,
/// thì lần nhả sau cùng không phải là phím tắt.
///
/// Một bản cho cả bộ gõ: giữ ⌘ ở ứng dụng này, bảng chuyển ứng dụng hiện ra thành ô nhập liệu khác, ⇧ được bấm ở đó.
public struct ModifierHold {
    /// Lúc phím bổ trợ đầu tiên của lần giữ được nhấn (giờ của sự kiện); nil: không biết.
    public private(set) var since: Double?
    /// Có phím nào tới bộ gõ trong lần giữ này không.
    public private(set) var used = false

    public init() {}

    /// Phím bổ trợ vừa đổi. `held`: số phím bổ trợ đang giữ; `pressed`: phím vừa đổi là phím vừa được NHẤN.
    /// Chỉ còn đúng một phím và nó vừa được nhấn: lần giữ mới (kể cả khi lần nhả trước đó đi tới ứng dụng khác, bộ gõ không
    /// thấy).
    public mutating func changed(held: Int, pressed: Bool, at t: Double) {
        if held == 0 {
            since = nil
            used = false
        } else if held == 1, pressed {
            since = t
            used = false
        }
    }

    /// Bộ gõ nhận một keyDown.
    public mutating func keyDown() { used = true }
}

/// Có phím nào được bấm trong lúc giữ tổ hợp phím tắt mà bộ gõ không nhận không (⌘⇧C, ⌘⇧4, ⌘⇧Tab: ứng dụng hay hệ thống bắt
/// trước), tính bằng bộ đếm keyDown của hệ thống. macOS 27 chỉ công bố bộ đếm ở các mốc 0,5 giây kể từ lúc khởi động, nên câu
/// trả lời tới sau khi nhả phím 0,1 – 0,6 giây — nhưng nó đếm MỌI phím, không phải đoán.
///
/// Giữa mốc ngay trước lúc phím bổ trợ đầu tiên được nhấn và mốc đầu tiên sau lúc nhả hết: số phím hệ thống đếm, trừ số phím bộ
/// gõ nhận trong khoảng đó, là số phím nó không thấy. Khoảng đó rộng hơn lần giữ (tới 0,5 giây mỗi bên): có dịp cho một phím
/// không thấy nằm ngay TRƯỚC lần giữ (vừa ⌘V xong, vừa đổi ứng dụng) thì cho qua một phím. Nằm SAU nó (đã nhấn lại ⌘) thì chỉ cho qua phím đặc
/// biệt đọc thấy được (Tab của ⌘Tab); còn một phím không rõ của lần nào thì nói là không rõ (`Verdict.unclear`). Tới 1.15.7 nó cũng được cho qua:
/// ⌘⇧C rồi ⌘Tab ngay thì chữ C được tính là của lần nhấn ⌘ sau, và chế độ nhảy sang tiếng Anh.
public struct ChordProof: Equatable, Sendable {
    public static let quantum = 0.5
    /// Đọc bộ đếm sau mốc bấy nhiêu giây: phím bấm ngay trước mốc cũng kịp tới bộ gõ.
    public static let readLag = 0.1
    /// Phím bộ gõ nhận có thời điểm sau mốc tới bấy nhiêu giây vẫn có thể đã được đếm ở mốc đó.
    static let edge = 0.05

    /// Lúc phím bổ trợ đầu tiên được nhấn, lúc nhả hết — giờ của chính sự kiện, không phải lúc bộ gõ nhận nó: ứng dụng đang bận
    /// (trình duyệt nạp trang) giao phím muộn cả giây, và bộ đếm thì đếm lúc bấm.
    public let heldSince: Double
    public let releasedAt: Double
    /// Có dịp cho một phím bộ gõ không thấy ngay trước lần giữ (sau mốc trước nó).
    public let maybeBefore: Bool

    /// `lastUnseenChance`: lúc gần nhất, trước lần giữ này, mà một phím có thể đã đi vòng bộ gõ (hết một lần giữ ⌘ / ⌃ / ⌥ khác,
    /// bộ gõ vừa được gắn vào ứng dụng này).
    public init(heldSince: Double, releasedAt: Double, lastUnseenChance: Double = -.infinity) {
        self.heldSince = heldSince
        self.releasedAt = releasedAt
        maybeBefore = lastUnseenChance >= Self.mark(before: heldSince) - Self.edge
    }

    /// Phím bổ trợ chính (⌘ của ⌘⇧) được giữ một mình lâu hơn thế rồi ⇧ mới tới thì nhiều phần là đang đi lùi trong một bảng chuyển ứng dụng. (Máy người dùng, 24/12/2026: cú
    /// ⌘⇧ nào cũng 2–48 ms; cú làm chế độ nhảy sang tiếng Anh là 992 ms, thả ra ở BetterCmdTab.)
    public static let slowestTap = 0.4

    /// Đang tiếng Việt mà không cách nào biết chắc có phím nào xen vào không (điều khiển từ xa; bảng chuyển ứng dụng loại BetterCmdTab lại nuốt luôn phím Tab, nên bộ đếm của hệ thống
    /// cũng nói là không): lần nhấn vừa nhả là đuôi của một cú chuyển ứng dụng, không phải phím tắt. `lead`: phím bổ trợ chính được giữ một mình bao lâu trước lúc đủ tổ hợp (nil:
    /// lần giữ bắt đầu bằng ⇧). `from`, `to`: ứng dụng nhận phím lúc đủ tổ hợp và lúc nhả.
    public static func endsSwitch(lead: Double?, from: String, to: String) -> Bool {
        if let lead, lead > slowestTap { return true }
        return !from.isEmpty && !to.isEmpty && from != to
    }

    /// Mốc công bố gần nhất trước `t`.
    public static func mark(before t: Double) -> Double { (t / quantum).rounded(.down) * quantum }

    /// Mốc công bố đầu tiên sau lúc nhả hết, và lúc đã đọc được nó.
    public var due: Double { Self.mark(before: releasedAt) + Self.quantum }
    public var readAt: Double { due + Self.readLag + 0.02 }

    /// `published`: bộ đếm công bố ở một mốc (`PressLog.published`); `received`: thời điểm các keyDown (không tính phím lặp) bộ gõ
    /// đã nhận; `modifierAfter`: ⌘ / ⌃ / ⌥ đã được nhấn lại trước mốc `due`; `lastKeyDown`: giờ của phím cuối cùng hệ thống ghi
    /// nhận (làm tròn xuống mốc); `specialsAfter`: số phím đặc biệt (Tab, ⏎, mũi tên…) đọc thấy được nhấn từ lúc nhả hết tới mốc `due`. Kèm số phím hệ
    /// thống đếm được (nil: không có bộ đếm ở mốc trước lần giữ) và số phím bộ gõ nhận — cho nhật ký.
    public func judge(published: (Double) -> UInt32?, received: [Double], modifierAfter: Bool, specialsAfter: Int = 0, lastKeyDown: Double? = nil)
        -> (verdict: Verdict, counted: Int?, seen: Int) {
        let start = Self.mark(before: heldSince)
        // Bộ gõ chỉ bắt đầu đọc bộ đếm khi nhận phím bổ trợ đầu tiên: nhấn ngay trước một mốc thì mốc đó là mốc đầu tiên đọc
        // được. Chưa phím nào kịp xen vào trong khoảng bỏ sót đó.
        let from = [start, start + Self.quantum].first { $0 <= heldSince + Self.edge && published($0) != nil }
        guard let from, let before = published(from), let after = published(due) else {
            switch lastKeyDown.flatMap({ clean(lastKeyDown: $0, received: received) }) {
            case true?: return (.clean, nil, 0)
            case false?: return (.dirty, nil, 0)
            case nil: return (.unknown, nil, 0)
            }
        }
        let counted = Int(after &- before)
        let seen = received.filter { $0 > from && $0 <= due + Self.edge }.count
        let unseen = counted - seen - (maybeBefore && from == start ? 1 : 0)
        guard unseen > 0 else { return (.clean, counted, seen) }
        guard modifierAfter else { return (.dirty, counted, seen) }
        let left = unseen - specialsAfter
        return (left <= 0 ? .clean : left == 1 ? .unclear : .dirty, counted, seen)
    }

    public enum Verdict: Equatable, Sendable {
        /// Không phím nào xen vào: đúng là phím tắt.
        case clean
        /// Có phím xen vào.
        case dirty
        /// Có một phím không biết của lần giữ này hay của lần nhấn ⌘ ngay sau nó.
        case unclear
        /// Không có số liệu.
        case unknown
    }

    /// Không có bộ đếm ở mốc trước lần giữ: ứng dụng giao phím muộn, lúc bộ gõ nhận phím bổ trợ đầu tiên thì mốc đó đã qua. Giờ của
    /// phím cuối cùng vẫn nói được: phím đó nằm trong nửa giây kể từ mốc ghi ở nó.
    private func clean(lastKeyDown: Double, received: [Double]) -> Bool? {
        let cell = Self.mark(before: lastKeyDown + Self.edge)
        if cell < Self.mark(before: heldSince) { return true }              // từ trước lần giữ tới giờ không có phím nào
        guard cell <= Self.mark(before: releasedAt) else { return nil }     // đã có phím sau lần giữ, che mất phím trong đó
        if received.contains(where: { $0 > cell - Self.edge && $0 < cell + Self.quantum + Self.edge }) { return nil }
        if maybeBefore, cell == Self.mark(before: heldSince) { return nil }
        return false
    }
}

/// Máy không ở lại một bàn phím tiếng Anh (ABC, U.S.) mà người dùng không chọn.
///
/// Ô mật khẩu làm macOS đổi sang ABC, và rời ô rồi thì có lúc nó không trả lại bộ gõ (Safari: tới khi rời hẳn trang). "Khoá ở Tiếng Việt" thì mọi lần rời GTV sang một bàn phím như thế đều
/// không phải ý người dùng. Bộ gõ KHÁC (người dùng cài thêm, tự chọn) thì không đụng tới: hệ thống không bao giờ tự chọn một bộ gõ khác.
public struct SourceKeeper: Sendable {
    public enum Source: Equatable, Sendable { case gtv, keyboard, otherMethod }
    /// Hết ô mật khẩu chừng ấy giây mà macOS chưa trả lại bộ gõ thì GTV tự chọn lại mình.
    public static let settle = 0.4
    /// Vừa chọn lại đã bị đẩy đi, mấy lần liền: chỗ đang đứng không nhận bộ gõ nào. Đợi tới lần đổi ứng dụng / ô nhập liệu kế tiếp.
    public static let limit = 3, window = 6.0

    private var pushedAway = false
    private var calmSince: Double?
    private var tries: [Double] = []

    public init() {}

    /// Có lần rời GTV nào đang chờ được sửa không.
    public var watching: Bool { pushedAway }

    /// `pushed`: lần đổi này không phải ý người dùng (ô mật khẩu, màn hình khoá, hay đang khoá ở Tiếng Việt).
    public mutating func sourceChanged(to source: Source, pushed: Bool) {
        switch source {
        case .gtv, .otherMethod: pushedAway = false
        case .keyboard: pushedAway = pushedAway || pushed
        }
        calmSince = nil
    }

    /// Người dùng sang ứng dụng / ô khác: chỗ mới có thể nhận bộ gõ.
    public mutating func moved() { tries = [] }

    /// Xem lại, mỗi phần tư giây. `busy`: ô mật khẩu còn đang giữ bàn phím, hay màn hình đang khoá. true: chọn lại GTV ngay bây giờ.
    public mutating func look(busy: Bool, at t: Double) -> Bool {
        guard pushedAway else { return false }
        guard !busy else { calmSince = nil; return false }
        guard let since = calmSince else { calmSince = t; return false }
        guard t - since >= Self.settle else { return false }
        tries.removeAll { t - $0 > Self.window }
        guard tries.count < Self.limit else { return false }
        tries.append(t)
        calmSince = nil
        return true
    }
}

/// Máy vừa rời GTV sang một bàn phím của macOS: hệ thống đẩy đi, hay người dùng chọn?
///
/// Ô mật khẩu giữ bàn phím thì chắc chắn là hệ thống — kể cả khi lát nữa GTV mới xét, lúc nó đã nhả. Ngoài ra, sau khi GTV tự về mà ứng dụng (Safari vừa rời ô mật khẩu)
/// không nhận nó, macOS đẩy máy sang ABC / U.S. lần nữa, có khi ô mật khẩu đã nhả từ lâu: không ai làm thao tác chọn bộ gõ nào thì đó vẫn là lần đẩy cũ. Tưởng là người dùng
/// chọn thì GTV không bao giờ tự về nữa (IME Lab 52046668654, 27/12/2026).
public struct LeaveJudge: Sendable {
    /// Còn coi là chuyện của ô mật khẩu chừng này giây sau lần cuối thấy nó giữ bàn phím; của lần GTV tự về chừng này giây; của lần chọn chưa thấy kết quả chừng này giây.
    public static let secureFor = 1.0, returnFor = 3.0, enterFor = 2.0

    private var secureAt = -Double.infinity, cameBackAt = -Double.infinity, enteredAt = -Double.infinity, landedAt = -Double.infinity

    public init() {}

    /// Đang có ô mật khẩu giữ bàn phím.
    public mutating func secureSeen(at t: Double) { secureAt = t }
    /// GTV tự chọn mình (`returning`: từ một bộ gõ khác về).
    public mutating func entered(at t: Double, returning: Bool) {
        enteredAt = t
        if returning { cameBackAt = t }
    }
    /// Máy đang ở GTV.
    public mutating func landed(at t: Double) { landedAt = t }

    /// `userActed(since)`: từ lúc ấy tới giờ người dùng có làm thao tác chọn bộ gõ nào không.
    public func pushed(at t: Double, userActed: (Double) -> Bool) -> Bool {
        if t - secureAt <= Self.secureFor { return true }
        if t - cameBackAt <= Self.returnFor { return !userActed(cameBackAt) }
        if t - enteredAt <= Self.enterFor, landedAt < enteredAt { return !userActed(enteredAt) }
        return false
    }
}
