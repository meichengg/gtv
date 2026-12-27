import AppKit
import Carbon
import InputMethodKit
import VietEngine

/// Chế độ Tiếng Việt / Tiếng Anh của GTV.
///
/// Đây là 2 input mode của cùng bộ gõ GTV ("<id>.vi", "<id>.en"). Chuyển chế độ bằng cách chọn input mode đó
/// (`InputSources.selectMode`, TISSelectInputSource): bộ gõ không bị gỡ ra hay gắn lại, nên chuyển tức thì, không nháy
/// cửa sổ, và ⌘⇧ luôn do bộ gõ bắt được.
///
/// Ứng dụng loại trừ: khi GTV được gắn vào ô nhập liệu của ứng dụng trong danh sách thì chuyển sang
/// tiếng Anh; khi sang ứng dụng khác thì khôi phục tiếng Việt nếu trước đó đang gõ tiếng Việt.
final class Modes {
    static let shared = Modes()

    private(set) var vietnamese: Bool
    /// Đang ở ứng dụng loại trừ và trước đó đang gõ tiếng Việt.
    private var restoreVietnamese = false
    private var clientBundleID = ""
    /// Ứng dụng của ô đang gắn có nằm trong danh sách loại trừ không, theo lần xét gần nhất (xem `exclusionChanged`).
    private var clientExcluded = false
    /// Đã nhận thông báo đổi bộ gõ nào từ lúc tiến trình khởi động chưa. Chưa thì `lastSourceIsGTV` = false chỉ là "chưa
    /// biết", không phải "người dùng đang ở bộ gõ khác".
    private var sourceNotified = false
    /// Từ lúc tạm dừng (khoá / ngủ) đã thấy màn hình khoá hiện chưa (xem `pollUnlock`).
    private var lockSeen = false
    /// GTV có đang được chọn không, bỏ qua lần đổi sang ABC do màn hình khoá (để khôi phục khi mở khoá).
    /// Nhớ qua các lần chạy: bộ gõ được thay (cập nhật) đúng lúc máy đang khoá, màn hình khoá giữ ABC — tiến trình mới mà coi là
    /// "người dùng không dùng GTV" thì mở khoá xong máy ở lại ABC.
    private var gtvInUse = InputSources.isGTVSelected || (lockScreenShowing && UserDefaults.standard.bool(forKey: "gtvInUse")) {
        didSet { if gtvInUse != oldValue { UserDefaults.standard.set(gtvInUse, forKey: "gtvInUse") } }
    }
    /// Máy đang khoá màn hình hoặc đang ngủ: không coi các lần đổi bộ gõ lúc này là do người dùng.
    private var suspended = false
    /// Đổi sang bộ gõ khác chỉ được ghi nhận sau một lúc: khi gập máy, macOS có thể chuyển sang ABC
    /// trước khi kịp báo khoá/ngủ.
    private var pendingLeaveGTV: DispatchWorkItem?
    /// Hạn chờ màn hình hết khoá (đang chờ nếu khác nil).
    private var unlockDeadline: Date?
    /// Lúc GTV vừa được gắn vào một ô nhập liệu (đổi ứng dụng / ô nhập liệu, hoặc quay lại GTV từ bộ gõ khác).
    private var activatedAt: TimeInterval = 0
    /// Lúc một ứng dụng vừa được kích hoạt (NSWorkspace).
    private var appActivatedAt: TimeInterval = 0
    /// Ngay sau khi đổi ứng dụng / ô nhập liệu, macOS (hoặc ứng dụng) có thể tự chọn một chế độ khác của GTV
    /// (bộ gõ nhớ theo từng ứng dụng / cửa sổ). Lần đổi trong khoảng này mà người dùng không bấm phím hay click
    /// gì kể từ lúc kích hoạt thì không phải do người dùng: giữ nguyên chế độ của GTV.
    private static let activationWindow: TimeInterval = 0.6
    /// Bộ gõ đang chọn (theo thông báo gần nhất) có phải GTV không. Lúc tiến trình vừa khởi động coi như chưa: macOS khởi động
    /// GTV khi người dùng chọn một chế độ của nó từ bộ gõ khác (thông báo của lần chọn đó tới trước khi GTV kịp nghe) — lần gắn
    /// đầu tiên là lần quay lại GTV, lựa chọn đó (setValue) quyết định, GTV không chọn đè chế độ đã lưu.
    private var lastSourceIsGTV = false
    /// Lần rời GTV gần nhất là do hệ thống (ô mật khẩu, khoá màn hình, đổi ứng dụng), không phải người dùng tự
    /// chọn bộ gõ khác: lần quay lại GTV sau đó cũng do hệ thống, giữ chế độ của GTV. Người dùng tự chọn bộ gõ
    /// khác rồi tự chọn lại một chế độ của GTV thì theo lựa chọn đó.
    private var leftGTVBySystem = false
    /// Chế độ vừa bị bỏ qua vì do hệ thống chọn, và lúc đó: ứng dụng chọn lại chế độ này ngay sau đó (không có
    /// thao tác nào của người dùng) cũng bỏ qua.
    private var rejected: (on: Bool, at: TimeInterval)?
    /// Các lần GTV tự chọn một chế độ của nó trong 1 giây gần nhất (xem `select`, `ownSelection`).
    private var selfSelected: [(id: String, at: TimeInterval)] = []
    /// Ô vừa gắn chưa báo chế độ lần nào. InputMethodKit báo chế độ của ô (setValue) ngay sau mỗi lần gắn; lời báo đầu tiên đó
    /// là của hệ thống (chế độ nó nhớ cho ô / cửa sổ ấy), không phải người dùng chọn — kể cả khi ứng dụng bận và nó tới muộn
    /// hơn `activationWindow` (ứng dụng Java nặng như Burp Suite: cả giây).
    private var awaitingFirstReport = false
    /// Quá bấy nhiêu giây sau lần gắn mà chưa có lời báo nào thì thôi chờ.
    private static let firstReportWindow: TimeInterval = 5
    /// Phím tắt vừa đổi Việt → Anh mà chưa gõ phím nào từ đó (`UnusedToggle`): chuyển ứng dụng ngay sau đó thì đấy là ⌘Tab
    /// bấm hụt thành ⌘⇧, quay về tiếng Việt.
    private var unused = UnusedToggle()
    /// Lần nhấn phím tắt chưa chắc là nhấn trơn (macOS 27, phím tới từ điều khiển từ xa: chưa biết có phím chữ nào xen vào không), chờ đối chiếu bộ đếm hệ
    /// thống. `applied`: chế độ đã được đổi (nhấn rất nhanh, hay người dùng đã gõ tiếp) — `change`: số lần đổi chế độ lúc đó.
    private struct PendingTap {
        let proof: ChordProof
        let serial: Int
        var applied = false
        var change = 0
        var clean: Bool?
        /// Số lần bộ nhớ tạm đã đổi, lúc nhấn đủ tổ hợp.
        var pasteboard = 0
        /// Chế độ lúc nhấn là tiếng Việt: lần nhấn này đổi sang tiếng Anh.
        var fromVietnamese = true
        /// Chỉ đổi khi bộ đếm nói rõ không có phím nào xen vào (`PressLog.TapVerdict.unsure`).
        var strict = false
    }
    private var pendingTap: PendingTap?
    /// Lúc bộ gõ nhận tổ hợp đủ phím của lần nhấn phím tắt gần nhất.
    private var chordArmedAt: TimeInterval = 0
    /// Số lần bộ nhớ tạm đã đổi (không đọc gì trong đó) lúc nhấn đủ tổ hợp: đổi thêm ngay sau đó thì ứng dụng vừa chạy một lệnh chép — ⌘⇧C, không phải
    /// phím tắt đổi chế độ.
    private var chordPasteboard = 0
    private var tapSerial = 0
    private var modeChanges = 0
    /// Công cụ khác đang giành chế độ với GTV (`ModeContest`).
    private var contest = ModeContest()
    /// Lần rời GTV gần nhất là lúc secure input đang bật (ô mật khẩu), và số lần đã chờ thêm vì nó chưa tắt.
    private var leftForSecureInput = false
    private var secureWaits = 0

    private init() {
        // Giữ chế độ người dùng chọn lần trước (bộ gõ có thể khởi động lại khi cập nhật, hay khi đang ở ABC).
        vietnamese = Settings.shared.vietnameseLock || (UserDefaults.standard.object(forKey: "vietnameseMode") as? Bool
            ?? (InputSources.currentID != InputSources.englishID))
        NotificationCenter.default.addObserver(forName: .gtvExcludedAppsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.exclusionChanged()
        }
        // macOS không phải lúc nào cũng báo cho bộ gõ (setValue) khi đổi chế độ, vd. khi ứng dụng đang
        // dùng không có ô nhập liệu nào đang focus: nghe thêm thông báo đổi bộ gõ của toàn hệ thống.
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil, queue: .main) { [weak self] _ in
            self?.sourceChangeNotified()
        }
        // Màn hình khoá luôn chuyển sang ABC để gõ mật khẩu, và macOS thường không trả lại bộ gõ bên
        // thứ ba khi mở khoá: tự chọn lại GTV.
        // Gập máy / máy ngủ cũng vậy (khi thức dậy màn hình thường bị khoá).
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.suspend("khoá màn hình")
        }
        dnc.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.resume("mở khoá")
        }
        let wnc = NSWorkspace.shared.notificationCenter
        wnc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            self?.appActivatedAt = Self.now
            LiveInput.shared.keep(for: Self.activationWindow + 0.5)   // xem `userInput(since:)`
            self?.contest.reset()
            self?.keeper.moved()
            if let app = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier {
                self?.undoSlip(arrivedIn: app)
            }
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            wnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] n in
                self?.suspend(n.name.rawValue)
            }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            wnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] n in
                self?.resume(n.name.rawValue)
            }
        }
        UserDefaults.standard.set(gtvInUse, forKey: "gtvInUse")
        if Self.lockScreenShowing { suspend("khởi động lúc màn hình đang khoá") }
    }

    /// Hạn tự dò màn hình khoá sau mỗi lần tạm dừng.
    private static let lockWatch: TimeInterval = 12 * 3600

    private func suspend(_ reason: String) {
        DebugLog.mode("tạm dừng theo dõi (\(reason)), gtvInUse=\(gtvInUse), hiện tại=\(InputSources.currentID ?? "-")")
        suspended = true
        pendingLeaveGTV?.cancel()
        pendingLeaveGTV = nil
        // Không trông vào thông báo mở khoá / thức dậy (máy macOS 27 của người dùng có lúc không nhận được): từ đây tự dò —
        // thấy màn hình khoá hiện rồi hết thì coi là đã mở khoá. Chưa từng thấy khoá (chỉ tắt màn hình) thì chờ thông báo.
        watchLock(seen: Self.lockScreenShowing)
    }

    /// Thức dậy / mở khoá. Thông báo "mở khoá" có thể đến trước khi hệ thống kịp tắt cờ "màn hình khoá" (thấy khi gập máy
    /// rồi mở lại), nên nếu còn khoá thì dò tiếp mỗi 0,5 giây tới khi hết khoá (không giới hạn 2 phút như trước: để màn hình
    /// khoá hiện lâu hơn rồi mới nhập mật khẩu thì GTV kẹt ở trạng thái tạm dừng, mở khoá xong vẫn ở ABC).
    private func resume(_ reason: String) {
        let locked = Self.lockScreenShowing
        DebugLog.mode("tiếp tục (\(reason)), màn hình khoá=\(locked), gtvInUse=\(gtvInUse), hiện tại=\(InputSources.currentID ?? "-")")
        if locked {
            watchLock(seen: true)
            return
        }
        unlockDeadline = nil
        lockSeen = false
        unlocked()
    }

    /// Dò màn hình khoá mỗi 0,5 giây (tối đa `lockWatch`), khôi phục GTV khi nó đã hiện rồi hết. `seen`: đang thấy nó hiện.
    private func watchLock(seen: Bool) {
        if seen { lockSeen = true }
        let startPolling = unlockDeadline == nil
        unlockDeadline = Date().addingTimeInterval(Self.lockWatch)
        if startPolling { pollUnlock() }
    }

    private func pollUnlock() {
        guard let deadline = unlockDeadline else { return }
        let showing = Self.lockScreenShowing
        if showing { lockSeen = true }
        if lockSeen, !showing {
            unlockDeadline = nil
            lockSeen = false
            DebugLog.mode("màn hình đã hết khoá")
            unlocked()
        } else if suspended, Date() < deadline {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.pollUnlock() }
        } else {
            unlockDeadline = nil
            lockSeen = false
        }
    }

    private func unlocked() {
        suspended = false
        for delay in [0.0, 0.5, 1.0, 2.0, 4.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.restoreGTV() }
        }
    }

    private func restoreGTV() {
        guard gtvInUse, !suspended, !Self.lockScreenShowing, !InputSources.isGTVSelected else { return }
        DebugLog.mode("khôi phục GTV (\(vietnamese ? "vi" : "en")), đang ở \(InputSources.currentID ?? "-")")
        select(vietnamese ? InputSources.vietnameseID : InputSources.englishID)
    }

    private static var isScreenLocked: Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (info["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }

    /// Màn hình khoá đang hiện: cờ của phiên, hoặc cửa sổ đăng nhập đang ở trước (cờ có lúc tắt / bật lệch với màn hình thật).
    private static var lockScreenShowing: Bool {
        isScreenLocked || NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.loginwindow"
    }


    /// Lần xử lý thông báo đổi bộ gõ đang hẹn (xem `sourceChangeNotified`).
    private var sourceCheck: DispatchWorkItem?
    /// Chờ bấy nhiêu giây sau thông báo đổi bộ gõ rồi mới đọc bộ gõ hiện tại.
    private static let sourceSettle: TimeInterval = 0.08

    /// Thông báo đổi bộ gõ của hệ thống. Không đọc bộ gõ hiện tại ngay trong lúc nhận: khi bộ gõ do tiến trình khác chọn (menu bộ
    /// gõ, ⌃Space, công cụ chọn bộ gõ), lần đọc ngay lúc đó có lúc còn ra bộ gõ CŨ — IME Lab 44072909915: ô báo `setValue .en`,
    /// 10 ms sau thông báo tới mà đọc ra `.vi`, GTV coi đó là người dùng chọn lại tiếng Việt (hệ thống thì ở tiếng Anh; lệch
    /// tới lần đổi ứng dụng kế tiếp thì chế độ "tự nhảy"). Một lần đổi cũng thường báo nhiều lần. Nên chờ một nhịp rồi xử lý
    /// một lần, theo trạng thái đã yên.
    private func sourceChangeNotified() {
        if IsSecureEventInputEnabled() { leave.secureSeen(at: Self.now) }         // (tới lúc xét thì ô mật khẩu có thể đã nhả bàn phím)
        sourceCheck?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.sourceCheck = nil
            self?.systemInputSourceChanged()
        }
        sourceCheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.sourceSettle, execute: work)
    }

    /// Máy rời GTV do hệ thống hay do người dùng (`LeaveJudge`).
    private var leave = LeaveJudge()

    private func systemInputSourceChanged() {
        if IsSecureEventInputEnabled() { leave.secureSeen(at: Self.now) }
        if Self.now - enteredAt < 0.5, !InputSources.isGTVSelected { return sourceChangeNotified() }         // còn đang đi qua bàn phím của macOS (`enter`): xem lại khi đã yên
        // Phím gõ ở bộ gõ khác / phím đổi bộ gõ không tới GTV: đặt lại sổ phím — trừ khi đây chỉ là lần GTV tự chọn lại chế độ
        // của nó (không có phím nào đi vòng; đặt lại sẽ quên phím đi vòng vừa thấy, vd. ⌫ ở Terminal.app).
        let own = InputSources.currentID.map(ownSelection) ?? false
        if !own { KeyWatch.shared.rebase() }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? clientBundleID
        DebugLog.mode("bộ gõ đổi -> \(InputSources.currentID ?? "-"), front=\(front), tạm dừng=\(suspended)")
        let wasGTV = lastSourceIsGTV
        lastSourceIsGTV = InputSources.isGTVSelected
        sourceNotified = true
        if lastSourceIsGTV { leave.landed(at: Self.now) }
        let kind = InputSources.currentKind
        let pushed = kind == .keyboard && leave.pushed(at: Self.now) { Self.userInput(since: $0) }
        keeper.sourceChanged(to: kind, pushed: locked || pushed)
        watchSource()
        if !suspended, !lastSourceIsGTV, front == "com.apple.loginwindow" || Self.isScreenLocked {
            // Màn hình khoá đã chuyển sang ABC mà thông báo khoá chưa tới — hoặc không bao giờ tới (máy macOS 27 của người dùng:
            // mở khoá xong máy ở lại ABC). Tự coi là đang khoá và tự chờ mở khoá (tối đa 12 giờ), không trông vào thông báo.
            suspend("màn hình khoá, chưa có thông báo")
            watchLock(seen: true)
        }
        if wasGTV && !lastSourceIsGTV {
            link.reattached()                   // về lại GTV thì ứng dụng phải báo lại chế độ, dù là chế độ nó đã báo trước đó
            leftForSecureInput = IsSecureEventInputEnabled()
            secureWaits = 0
            leftGTVBySystem = suspended || front == "com.apple.loginwindow" || Self.isScreenLocked
                || leftForSecureInput || pushed || appSwitchedBySystem
            DebugLog.mode("rời GTV: \(leftGTVBySystem ? "do hệ thống" : "người dùng chọn bộ gõ khác")")
        }
        if !suspended && front != "com.apple.loginwindow" && !Self.isScreenLocked {
            pendingLeaveGTV?.cancel()
            pendingLeaveGTV = nil
            if InputSources.isGTVSelected {
                gtvInUse = true
            } else if gtvInUse, !keeper.watching {
                confirmLeaveGTV()
            }
        }
        guard InputSources.isGTVSelected, let id = InputSources.currentID else { return }
        if isPassing(id, reported: false) {
            if !wasGTV { watchUnattached() }
            return
        }
        defer {
            watchLink()
            if !wasGTV {
                returnedAt = Self.now
                watchUnattached()
            }
        }
        guard id == InputSources.vietnameseID || id == InputSources.englishID else {
            syncSystemMode()   // bộ gõ "cha" được chọn: chọn lại chế độ
            return
        }
        if own {
            ownSelectionArrived(id, from: "thông báo đổi bộ gõ")
            return
        }
        if id == InputSources.vietnameseID && isExcluded(currentApp(front: front)) {
            if wantsVietnameseHere { restoreVietnamese = true }
            vietnamese = false
            syncSystemMode()
            return
        }
        adopt(id == InputSources.vietnameseID, from: "thông báo đổi bộ gõ", returning: !wasGTV)
    }

    /// Người dùng tự chọn bộ gõ khác? Chỉ tin sau 3 giây không có khoá / ngủ.
    private func confirmLeaveGTV() {
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.suspended, !InputSources.isGTVSelected else { return }
            if Self.lockScreenShowing {
                // Lần đổi sang ABC tới trước khi màn hình kịp báo khoá, và thông báo khoá không tới: không phải người dùng rời
                // GTV.
                self.suspend("màn hình khoá sau khi rời GTV, chưa có thông báo")
                self.watchLock(seen: true)
                return
            }
            // Còn trong ô mật khẩu đã làm hệ thống chuyển sang ABC (gõ mật khẩu lâu hơn 3 giây): không phải người dùng rời GTV
            // — ghi nhận vậy thì khoá máy lúc đó, mở khoá xong máy ở lại ABC. Chờ thêm, tối đa một phút: "Secure Keyboard Entry"
            // của terminal thì bật suốt.
            if self.leftForSecureInput, IsSecureEventInputEnabled(), self.secureWaits < 20 {
                self.secureWaits += 1
                self.confirmLeaveGTV()
                return
            }
            self.gtvInUse = false
            DebugLog.mode("ghi nhận: người dùng đã rời GTV")
        }
        pendingLeaveGTV = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Người dùng có làm thao tác CHỌN BỘ GÕ sau thời điểm `t` không: bấm phím mà macOS dùng để đổi bộ gõ — ⌃ (⌃Space,
    /// ⌃⌥Space), 🌐 / fn, Caps Lock — hoặc (`clicks`) click chuột (menu bộ gõ). macOS / ứng dụng tự chọn lại chế độ khi kích
    /// hoạt thì không có thao tác nào như vậy.
    ///
    /// Phím khác không tính: ⌘ ⌥ ⇧, Tab, ⌫, mũi tên, ⏎ là thứ người dùng bấm suốt quanh lúc đổi ứng dụng (⌘Tab, ⌘V, ⌥⌫,
    /// chữ hoa…) mà không hề chọn bộ gõ — bản trước tính cả chúng, nên chế độ hệ thống tự chọn lại cho ứng dụng vừa kích hoạt
    /// bị coi là người dùng chọn: gõ ra số / chữ không dấu cho tới lần đổi ứng dụng sau. Click ngay sau khi kích hoạt (bấm
    /// vào ô, bấm đúp đổi tên tab) cũng vậy: chỉ tính ở chỗ không phải vừa kích hoạt (`clicks`).
    ///
    /// Đọc liên tục từ lúc kích hoạt (`LiveInput`, cập nhật ngay trên mọi phiên bản macOS). Thời điểm sự kiện của
    /// WindowServer chỉ dùng trên macOS 26: macOS 27 công bố chúng mỗi 0,5 s, làm tròn xuống — sự kiện vừa xảy ra trông như
    /// chưa xảy ra.
    private static func userInput(since t: TimeInterval, clicks: Bool = true) -> Bool {
        let live = LiveInput.shared
        live.sample()
        let log = live.log
        let end = now
        if log.sourceKeyPressed(from: t, to: end) { return true }                             // ⌃, fn / 🌐, caps lock
        guard clicks else { return false }
        if log.history.contains(where: { $0.key == nil && $0.at >= t }) { return true }      // click
        guard KeyWatch.shared.counterMode == .exact else { return false }
        let age = end - t
        let types: [CGEventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        return types.contains { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) < age }
    }

    /// Ứng dụng đang nhận phím: ô được gắn gần nhất nếu lần gắn đó mới hơn lần đổi ứng dụng (bảng kiểu Spotlight / Raycast /
    /// Alfred không làm đổi ứng dụng phía trước), không thì ứng dụng phía trước.
    private func currentApp(front: String) -> String {
        !clientBundleID.isEmpty && activatedAt >= appActivatedAt ? clientBundleID : front
    }

    private var currentApp: String {
        currentApp(front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? clientBundleID)
    }

    /// Chọn chế độ của GTV (ghi lại để thông báo đổi bộ gõ do chính lần chọn này gây ra không bị coi là người dùng đổi).
    private func select(_ id: String) {
        let now = Self.now
        selfSelected.removeAll { now - $0.at >= 1 }
        selfSelected.append((id, now))
        LiveInput.shared.keep(for: 1.5)                       // xem `ownSelection`
        if InputSources.isGTVSelected { InputSources.selectMode(id) } else { enter() }
        watchLink()
    }

    /// Về chế độ đang dùng sao cho ô đang gõ được gắn. Ô chỉ được gắn khi chính ứng dụng đổi thật (xem `InputSources.enter`), nên GTV đã từng có một phiên nhập ở ứng dụng đang nhận phím thì nhờ
    /// nó chọn, qua phiên ấy (cách của InputMethodKit): máy đã ở GTV mà ô điếc thì qua chế độ kia rồi về (100 / 100 lần, macOS 15, 26, 27); từ một bộ gõ khác về thì chọn thẳng chế độ đang dùng,
    /// chỉ macOS 27 nghe (17 / 17; macOS 15, 26: 0 / 16). Còn lại thì chọn từ tiến trình bộ gõ.
    private func enter() {
        let now = Self.now, id = wantedID, other = unwantedID, inside = InputSources.isGTVSelected
        entries = now - enteredAt < 3 ? entries + 1 : 0
        // (Vừa nhờ xong mà máy vẫn chưa về GTV: phiên ấy không còn chọn được gì. Đã nhờ hai lần mà ô vẫn điếc, hay người dùng đã gỡ chế độ kia: cách khác.)
        let field = (inside ? entries % 3 != 2 && InputSources.isEnabled(other) : Self.asksFromElsewhere && now - askedAt > 3) ? frontField : nil
        (enteredAt, returnedAt) = (now, now)
        leave.entered(at: now, returning: !inside)
        selfSelected += [(other, now), (id, now)]
        LiveInput.shared.keep(for: 3)                       // xem `userInput(since:)`
        if let field {
            askedAt = now
            if inside {
                flips.passed(other, at: now)
                field.selectInApp(other)
            }
            field.selectInApp(id)
            // (Phiên ấy có thể đã chết theo cửa sổ của nó.)
            if !inside {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    guard let self, self.enteredAt == now, !InputSources.isGTVSelected, !self.suspended, !Self.userInput(since: now) else { return }
                    self.enter()
                }
            }
        } else if InputSources.enter(id, through: entries % 2 == 0 ? other : nil) {
            flips.passed(other, at: now)
        }
        watchUnattached(after: 0.45, sure: field != nil && !inside)
        // Ứng dụng chết hay treo giữa hai lần chọn thì hệ thống còn ở chế độ kia: xem lại khi đã yên.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { [weak self] in self?.syncSystemMode() }
    }
    /// Lúc GTV đi qua chế độ kia hay một bàn phím của macOS lần gần nhất (`enter`): hệ thống có thể còn đang ở đó (ứng dụng bận đọc lời nhắn muộn). Chọn chen vào giữa thì lại làm ô điếc.
    private var enteredAt = -Double.infinity
    /// Lúc nhờ chính ứng dụng chọn lần gần nhất, và số lần đã chọn liên tiếp.
    private var askedAt = -Double.infinity, entries = 0
    private var flips = FlipLedger()
    private static let asksFromElsewhere: Bool = { if #available(macOS 27, *) { true } else { false } }()
    /// Phiên nhập gần nhất của GTV ở từng ứng dụng, đang gắn hay không.
    private struct Field { weak var controller: GTVInputController? }
    private var fields: [String: Field] = [:]
    /// … ở ứng dụng đang nhận phím. (Vừa mở khoá máy thì ô được gắn gần nhất có khi là ô mật khẩu của chính macOS.)
    private var frontField: GTVInputController? {
        let app = Settings.passwordHosts.contains(clientBundleID) ? NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "" : currentApp
        return fields[app]?.controller
    }

    /// Chế độ `id` vừa thấy chỉ là GTV đang đi qua: không ai chọn nó. Đã yên rồi mà còn thấy thì đưa hệ thống về chế độ đang dùng.
    private func isPassing(_ id: String, reported: Bool) -> Bool {
        let now = Self.now
        guard flips.claims(id, reported: reported, at: now, userActed: { Self.userInput(since: now - 1) }) else { return false }
        if now - enteredAt > 0.8 { syncSystemMode() }
        return true
    }

    // MARK: - Ứng dụng có còn đưa phím không (`LinkWatch`)

    private var link = LinkWatch()
    /// Bộ điều khiển của ô đang gắn với bộ gõ (từ `activateServer` tới `deactivateServer`).
    private weak var linked: GTVInputController?
    private var linkedAt = -Double.infinity
    /// Số lần liên tiếp một ứng dụng không báo lại chế độ, kể cả sau khi được chọn lại: tới ba lần thì thôi.
    private var silent: [String: Int] = [:]

    func attached(_ controller: GTVInputController, bundleID: String) {
        noteField(controller, bundleID)
        linkedAt = Self.now
        link.reattached()
        if !neverAttach.isEmpty, let app = NSWorkspace.shared.frontmostApplication { neverAttach.remove(app.processIdentifier) }
    }
    private func noteField(_ controller: GTVInputController, _ bundleID: String) {
        linked = controller
        if fields.count > 40 { fields = fields.filter { $0.value.controller != nil } }
        if !bundleID.isEmpty { fields[bundleID] = Field(controller: controller) }
    }
    func detached(_ controller: GTVInputController) {
        guard linked === controller else { return }
        linked = nil
        link.reattached()
        let now = Self.now
        if !lastSourceIsGTV, now - linkedAt < 0.15 {
            watchUnattached(after: 0.03, field: true)       // vừa gắn đã gỡ, lúc máy còn chưa kịp báo là đã về GTV: một công cụ chọn GTV từ ngoài. Chắc chắn có ô đang được gõ
        } else if now - enteredAt < 0.5 {
            watchUnattached(after: 0.45, field: true)       // chính GTV vừa đi qua chế độ kia: phải thấy ô ấy gắn lại
        } else if now - returnedAt < 5 {
            watchUnattached()                               // ứng dụng bận: tới giờ nó mới thôi phiên của lần đổi sang bộ gõ khác, sau khi máy đã về GTV
        }
    }
    /// Bộ gõ vừa nhận một sự kiện từ ứng dụng. (Bộ gõ khởi động lại lúc ô đang mở — sau khi cập nhật — thì không có `activateServer` cho ô đó: sự kiện đầu tiên là bằng chứng nó đang gắn.)
    func eventArrived(_ controller: GTVInputController, bundleID: String) {
        if linked == nil { noteField(controller, bundleID) }
        link.eventArrived()
        returnedAt = -Double.infinity
    }
    /// Lúc máy vừa về GTV từ một bộ gõ khác, tới khi có sự kiện đầu tiên từ ứng dụng.
    private var returnedAt = -Double.infinity

    private var wantedID: String { vietnamese ? InputSources.vietnameseID : InputSources.englishID }
    private var unwantedID: String { vietnamese ? InputSources.englishID : InputSources.vietnameseID }

    /// Nguồn gõ vừa thành một chế độ của GTV: ứng dụng đang gắn phải báo lại chế độ ấy.
    private func watchLink() {
        #if DEBUG
        if Self.labNoRejoin { return }
        #endif
        let id = wantedID
        guard linked != nil, silent[clientBundleID, default: 0] < 3, InputSources.currentID == id, let serial = link.changed(to: id) else { return }
        lookAtLink(serial, after: LinkWatch.patience)
    }

    private func lookAtLink(_ serial: Int, after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            // (Hỏi thì chờ ứng dụng trả lời: chỉ khi nó đang là nơi nhận phím — người dùng đã sang ứng dụng khác thì không bắt chỗ mới chờ theo.)
            guard let field = self.linked, self.currentApp == self.clientBundleID else { return }
            guard InputSources.currentID == self.wantedID else {
                if Self.now - self.enteredAt < 1 { self.lookAtLink(serial, after: 0.2) }          // còn đang đi qua chế độ kia
                return
            }
            switch self.link.look(serial) {
            case .done: return
            case let .ask(after):
                field.pokeField()
                self.lookAtLink(serial, after: after)
            case let .rejoin(after):
                DebugLog.mode("\(self.clientBundleID) không báo lại chế độ \(self.vietnamese ? "vi" : "en"): có thể đã thôi đưa phím, chọn lại để nó gắn")
                self.enter()
                self.lookAtLink(serial, after: after)
            case .giveUp:
                self.silent[self.clientBundleID, default: 0] += 1
                DebugLog.mode("\(self.clientBundleID): đã chọn lại mà vẫn không báo lại (lần \(self.silent[self.clientBundleID]!))")
            }
        }
    }

    /// Máy vừa về GTV từ một bộ gõ khác mà ứng dụng đang có bàn phím không gắn GTV vào ô nào: một công cụ (`im-select`, `macism`, LockIME…) chọn GTV từ ngoài thì ô điếc (`InputSources.enter`), hay chỉ là
    /// không có ô nào đang được gõ. `field`: chắc chắn có ô (nó vừa được gắn rồi gỡ ra ngay): chọn lại tới khi gắn. Không chắc thì chọn lại MỘT lần (không thấy gì trên màn hình), rồi chỉ chọn nữa khi có
    /// phím được gõ mà không phím nào tới GTV.
    private struct Unattached { let pid: pid_t, until: TimeInterval; var keys: UInt32, field: Bool, joins = 0 }
    private var unattached: Unattached?
    private var unattachedLook = 0
    /// Ứng dụng đã thử đủ mà không bao giờ gắn: nó không đưa phím cho bộ gõ nào cả (máy ảo, điều khiển từ xa, trò chơi).
    private var neverAttach: Set<pid_t> = []

    private static func keyDowns() -> UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }

    #if DEBUG
    /// IME Lab: chọn GTV từ bộ gõ khác đúng như lúc GTV tự về; và so các cách chọn mà không để GTV tự chọn lại xen vào (`labNoRejoin`).
    func labEnter() { select(wantedID) }
    static var labNoRejoin: Bool { UserDefaults.standard.bool(forKey: "labNoRejoin") }
    #endif

    /// `sure`: vừa nhờ chính ứng dụng chọn, cách ấy không hụt: ô không gắn là vì không có ô nào đang được gõ.
    private func watchUnattached(after delay: TimeInterval? = nil, field: Bool = false, sure: Bool = false) {
        #if DEBUG
        if Self.labNoRejoin { return }
        #endif
        guard linked == nil, let app = NSWorkspace.shared.frontmostApplication, !neverAttach.contains(app.processIdentifier) else { return }
        if unattached?.pid == app.processIdentifier {
            guard field, unattached?.field == false else { return }          // đang chờ rồi
            unattached?.field = true
        } else {
            unattached = Unattached(pid: app.processIdentifier, until: Self.now + 30, keys: Self.keyDowns(), field: field, joins: sure ? 1 : 0)
        }
        // Người dùng chọn GTV (menu, ⌃Space, 🌐) thì ứng dụng tự mở phiên, lần đầu có khi mất vài trăm mili giây; GTV tự về thì đã chọn đúng cách rồi. Còn lại là một chương trình khác chọn.
        let ours = Self.now - enteredAt < 1 || Self.userInput(since: Self.now - 1.2)
        lookAtUnattached(after: delay ?? (ours ? 0.6 : 0.15))
    }

    private func lookAtUnattached(after delay: TimeInterval) {
        unattachedLook += 1
        let look = unattachedLook
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, look == self.unattachedLook, let u = self.unattached else { return }
            guard self.linked == nil, Self.now < u.until, !self.suspended, InputSources.isGTVSelected, !IsSecureEventInputEnabled(),
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == u.pid else { self.unattached = nil; return }
            // (Phím tắt của ứng dụng không bao giờ tới bộ gõ, và một phím lẻ thì chưa nói lên gì.)
            let typed = Self.keyDowns() &- u.keys >= 2 && CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: [.maskCommand, .maskControl])
            guard u.joins < (u.field ? 3 : 1) || typed else { return self.lookAtUnattached(after: 0.25) }
            guard u.joins < 6 else {
                DebugLog.mode("ứng dụng không gắn bộ gõ lần nào: thôi")
                self.unattached = nil
                self.neverAttach.insert(u.pid)
                return
            }
            DebugLog.mode("đã ở GTV mà ứng dụng (\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "-")) không gắn bộ gõ vào ô nào\(typed ? ", có phím được gõ" : ""): chọn lại để nó gắn")
            self.unattached?.joins += 1
            self.unattached?.keys = Self.keyDowns()
            self.enter()
            self.lookAtUnattached(after: u.field ? 0.45 : 0.6)
        }
    }

    /// Hệ thống báo chế độ `id` mà chính GTV vừa chọn (`select`, trong 1 giây — thường tới 2 lần: setValue và thông báo
    /// đổi bộ gõ), và người dùng không thao tác gì từ lần chọn đó. Có thao tác (⌃Space, 🌐, menu bộ gõ — kể cả chọn lại đúng
    /// chế độ GTV vừa chọn sau khi đã đổi sang chế độ kia) thì đây là lựa chọn của người dùng.
    private func ownSelection(_ id: String) -> Bool {
        let now = Self.now
        guard let own = selfSelected.last(where: { $0.id == id && now - $0.at < 1 }) else { return false }
        return !Self.userInput(since: own.at)
    }

    /// Lời báo cho lần GTV tự chọn không bao giờ là người dùng chọn. Lúc GTV chọn, chế độ đó khớp với GTV; nếu giờ đã
    /// khác thì người dùng vừa chọn chế độ kia ngay trong lúc đó (vd. từ ABC chọn "Tiếng Việt (GTV)": macOS gắn GTV vào ô
    /// — GTV chọn lại chế độ cũ — rồi mới báo chế độ người dùng chọn; lời báo cho lần GTV chọn tới sau cùng, lab
    /// 42055281996): giữ lựa chọn của người dùng, chọn lại cho khớp.
    private func ownSelectionArrived(_ id: String, from source: String) {
        guard (id == InputSources.vietnameseID) != vietnamese else {
            contest.regained()
            return
        }
        DebugLog.mode("giữ chế độ \(vietnamese ? "vi" : "en"): \(id == InputSources.vietnameseID ? "vi" : "en") là lần GTV tự chọn (\(source))")
        syncSystemMode()
    }

    /// Ở ứng dụng loại trừ, hệ thống báo chế độ tiếng Việt: chỉ nhớ để khôi phục tiếng Việt khi rời ứng dụng nếu người dùng
    /// đang ở tiếng Việt hoặc tự chọn nó — ứng dụng / macOS tự chọn lại tiếng Việt (nhớ theo ứng dụng) không được biến chế độ
    /// tiếng Anh của người dùng thành tiếng Việt.
    private var wantsVietnameseHere: Bool {
        vietnamese || Self.userInput(since: max(activatedAt, appActivatedAt), clicks: false)
    }

    /// Vừa đổi ứng dụng mà người dùng chưa thao tác gì sau đó.
    private var appSwitchedBySystem: Bool {
        Self.now - appActivatedAt < Self.activationWindow && !Self.userInput(since: appActivatedAt, clicks: false)
    }

    /// GTV vừa được gắn vào ô nhập liệu (hoặc vừa đổi ứng dụng) và người dùng chưa thao tác gì sau đó.
    private var activatedBySystem: Bool {
        if Self.now - activatedAt < Self.activationWindow && !Self.userInput(since: activatedAt, clicks: false) { return true }
        return appSwitchedBySystem
    }

    /// Hệ thống báo đang ở chế độ `on`. Theo nếu do người dùng đổi (menu bộ gõ, ⌃Space, 🌐, công cụ chọn bộ gõ);
    /// chọn lại chế độ của GTV nếu do hệ thống chọn — giữ chế độ cố định:
    /// - quay lại GTV sau khi hệ thống chuyển sang bộ gõ khác (ô mật khẩu, khoá màn hình) hoặc do đổi ứng dụng;
    /// - ngay sau khi đổi ứng dụng / ô nhập liệu mà người dùng chưa thao tác gì;
    /// - ứng dụng chọn lại chế độ vừa bị bỏ qua (người dùng chưa thao tác gì từ lúc đó).
    private func adopt(_ on: Bool, from source: String, returning: Bool, firstReport: Bool = false) {
        guard on != vietnamese else {
            // Người dùng tự chọn lại GTV ở đúng chế độ đang có (vd. "English (GTV)" khi đang chờ khôi phục tiếng Việt sau ứng
            // dụng loại trừ): lựa chọn đó thắng, không khôi phục đè nữa.
            if returning, !leftGTVBySystem, !appSwitchedBySystem {
                let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? clientBundleID
                if !isExcluded(currentApp(front: front)) { restoreVietnamese = false }
            }
            return
        }
        if !on, lockedHere {
            DebugLog.mode("đang khoá ở Tiếng Việt: bỏ qua en (\(source))")
            return holdVietnamese()
        }
        var reason: String?
        if let r = rejected, r.on == on, Self.now - r.at < 2, !Self.userInput(since: r.at) {
            // Cùng một lần đổi được báo nhiều lần (thông báo + setValue), hoặc ứng dụng chọn lại.
            reason = "chọn lại chế độ vừa bỏ qua"
        } else if returning {
            if leftGTVBySystem {
                reason = "quay lại sau khi hệ thống chuyển sang bộ gõ khác"
            } else if appSwitchedBySystem {
                reason = "quay lại do đổi ứng dụng"
            }
        } else if activatedBySystem {
            reason = "vừa gắn vào \(clientBundleID)"
        } else if firstReport, !Self.userInput(since: activatedAt, clicks: false) {
            reason = "lời báo đầu tiên của ô vừa gắn (\(clientBundleID), muộn \(String(format: "%.2f", Self.now - activatedAt)) s)"
        }
        if let given = reason, contest.rejects(on, at: Self.now) {
            // Một công cụ khác giữ chế độ này: lần thứ ba GTV chọn lại chế độ của mình thì nó lại chọn chế độ của nó.
            DebugLog.mode("thôi giành chế độ: \(on ? "vi" : "en") cứ được chọn lại (\(source), \(given))")
            reason = nil
        }
        if let reason {
            DebugLog.mode("giữ chế độ \(vietnamese ? "vi" : "en"): bỏ qua \(on ? "vi" : "en") do hệ thống chọn (\(source), \(reason))")
            rejected = (on, Self.now)
            LiveInput.shared.keep(for: 2.5)                       // xem `userInput(since:)`
            syncSystemMode()
            return
        }
        DebugLog.mode("chế độ -> \(on ? "vi" : "en") (\(source)\(returning ? ", người dùng chọn lại GTV" : ""))")
        rejected = nil
        contest.reset()
        pendingTap = nil
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? clientBundleID
        if !isExcluded(currentApp(front: front)) { restoreVietnamese = false }   // người dùng đã chọn: không khôi phục đè lên
        set(on, updateSystem: false)
    }

    /// Bộ gõ nhận một keyDown (`plain`: không kèm ⌘ / ⌃ / ⌥), trước khi xử lý nó: chế độ vừa đổi bằng phím tắt (nếu có) đã được
    /// dùng — phím tắt còn đang chờ đối chiếu thì có tác dụng ngay từ phím này.
    func keyTyped(plain: Bool) {
        if plain, let p = pendingTap, !p.applied {
            if Self.now >= p.proof.readAt {
                checkTap(p.serial)
            } else if p.strict {
                pendingTap = nil                // (máy bận, chưa chắc là phím tắt mà người dùng đã gõ tiếp: không đổi chế độ giữa chừng)
            } else {
                applyPendingTap()
            }
        }
        unused.keyTyped()
    }

    /// Vừa nhấn đủ tổ hợp phím tắt (chưa phím nào khác kịp xen vào).
    func chordPressed() {
        chordPasteboard = NSPasteboard.general.changeCount
        chordApp = currentApp
    }
    /// Ứng dụng nhận phím lúc đủ tổ hợp phím tắt: tới lúc nhả (hay ngay sau đó) mà đã là ứng dụng khác thì đó là một cú chuyển ứng dụng.
    private var chordApp = ""

    /// Phím bổ trợ chính của phím tắt (⌘ của ⌘⇧) được nhấn một mình lúc `t` (`Hotkey.time(of:)`: giờ của sự kiện — tính lúc nhận thì
    /// ⌘ mà ứng dụng đang bận giao muộn 1,3 giây trông như một lần nhấn khác, quá hạn: IME Lab 50974261200). Sự kiện tới sau lúc
    /// phím tắt có tác dụng thì là lần nhấn sau nó.
    func hotkeyModifierPressed(at t: TimeInterval) {
        // Có lúc giờ của sự kiện lại là lúc ứng dụng GIAO nó (IME Lab 51035605196: ứng dụng treo 1,2 giây, ⌘ tới muộn 1,6 giây mà ghi "vừa
        // nhấn xong"): lần nhấn đọc thẳng từ hệ thống sớm hơn thì lấy nó.
        let press = min(t, retryPress() ?? t)
        DebugLog.write("phím bổ trợ của phím tắt được nhấn \(Int((Self.now - press) * 1000)) ms trước (sự kiện: \(Int((Self.now - t) * 1000)) ms), phím tắt chờ từ \(unused.awaitingRetry.map { "\(Int((Self.now - $0) * 1000)) ms trước" } ?? "không")")
        unused.modifierPressed(at: max(press, unused.awaitingRetry ?? press))
    }

    /// Lần nhấn lại phím bổ trợ chính của phím tắt (⌘ của ⌘⇧) sau lần đổi chế độ đang chờ xem, theo trạng thái phím đọc thẳng từ hệ thống.
    /// Lần nhấn của chính tổ hợp thì đã được đọc lúc đủ tổ hợp.
    private func retryPress() -> TimeInterval? {
        guard unused.awaitingRetry != nil, let main = Settings.shared.hotkey.flags?.subtracting(.shift) else { return nil }
        return LiveInput.shared.withLog { $0.modifierPress(after: chordArmedAt + 0.02, flags: UInt64(main.rawValue)) }
    }

    /// Phím tắt vừa đổi sang tiếng Anh ở `app`: từ đây xem nó có phải một cú chuyển ứng dụng bấm hụt không (`undoSlip`).
    private func watchForSlip(_ certainty: UnusedToggle.Certainty) {
        let app = chordApp.isEmpty ? currentApp : chordApp
        unused.toggledToEnglish(at: Self.now, in: app, certainty)
        LiveInput.shared.keep(for: UnusedToggle.retryWindow + 1.5)      // (ứng dụng đang rời bận: chuyển xong muộn cả giây)
    }

    /// Ứng dụng nhận phím vừa thành `app`: nếu phím tắt vừa đổi sang tiếng Anh chỉ là một cú chuyển ứng dụng bấm hụt
    /// (`UnusedToggle`) thì quay về tiếng Việt.
    private func undoSlip(arrivedIn app: String) {
        // Lần nhấn lại ⌘ thường tới bộ gõ qua ứng dụng đang rời (`hotkeyModifierPressed`). Ứng dụng đang bận thì nó không kịp
        // giao (IME Lab 50970837671: nhấn ⌘ rồi chuyển ứng dụng sau 0,3 giây, bộ gõ không nhận được gì), hay giao trước lúc lần
        // đổi chế độ kịp ghi nhận: xem cả trạng thái phím bổ trợ đọc thẳng từ hệ thống.
        if let since = unused.awaitingRetry, let press = retryPress() { unused.modifierPressed(at: max(press, since)) }
        DebugLog.write("tới \(app): phím tắt chờ từ \(unused.awaitingRetry.map { "\(Int((Self.now - $0) * 1000)) ms trước" } ?? "không"), đã nhấn lại: \(unused.retrying(at: Self.now))")
        guard unused.arrived(in: app, at: Self.now) else { return }
        let waiting = pendingTap.map { !$0.applied } ?? false
        pendingTap = nil
        guard waiting || !vietnamese else { return }
        DebugLog.mode("phím tắt đổi sang en ngay trước lúc chuyển ứng dụng (tới \(app)), chưa gõ phím nào: coi là bấm hụt, giữ vi")
        if !waiting { set(true) }
    }

    /// Phím tắt vừa được nhấn rồi nhả trơn, chắc chắn. `received`: lúc bộ gõ nhận tổ hợp đủ phím. `lead`: `ChordProof.endsSwitch`.
    func tappedClean(receivedAt received: TimeInterval, lead: Double?) {
        pendingTap = nil
        chordArmedAt = received
        // (⌘ đã được giữ một lúc rồi ⇧ mới tới: vẫn đổi, nhưng chưa gõ phím nào mà sang ứng dụng khác thì đó là một cú chuyển ứng dụng.)
        cleanTap = lead.map { $0 > ChordProof.slowestTap } ?? false ? .unknown : .certain
        toggle(byHotkey: true)
        cleanTap = .certain
    }
    private var cleanTap = UnusedToggle.Certainty.certain

    /// Phím tắt vừa được nhấn rồi nhả mà chưa biết có phím chữ nào xen vào không (`Hotkey.tap` trả lời "không biết"). `quick`: nhấn rồi
    /// nhả rất nhanh — đổi ngay. Không thì chờ: phím kế tiếp được gõ là đổi (người dùng đã gõ tiếp), không thì đợi mốc công bố
    /// bộ đếm. Có phím xen vào (⌘⇧C, ⌘⇧4…) thì không phải phím tắt: không đổi gì, hay đổi lại.
    /// `strict`: máy bận nên lúc giữ có quãng không ai đọc phím — bộ đếm nói rõ là không có phím nào xen vào thì mới đổi.
    func tapped(_ proof: ChordProof, receivedAt received: TimeInterval, quick: Bool, lead: Double?, strict: Bool = false) {
        if vietnamese, ChordProof.endsSwitch(lead: lead, from: chordApp, to: currentApp) {
            DebugLog.mode("tổ hợp phím tắt nhả ra lúc đang chuyển ứng dụng (\(chordApp) → \(currentApp), phím đầu giữ sẵn \(lead.map { "\(Int($0 * 1000)) ms" } ?? "?")): không phải lần đổi Anh/Việt")
            return
        }
        tapSerial += 1
        chordArmedAt = received
        let serial = tapSerial
        pendingTap = PendingTap(proof: proof, serial: serial, pasteboard: chordPasteboard, fromVietnamese: vietnamese, strict: strict)
        LiveInput.shared.keep(for: proof.readAt - Self.now + 0.3)       // đọc bộ đếm ở mốc đó
        if vietnamese { watchForSlip(.unknown) }
        if quick {
            // Chọn chế độ ngoài lúc đang xử lý sự kiện phím.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.pendingTap?.serial == serial else { return }
                self.applyPendingTap()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, proof.readAt - Self.now)) { [weak self] in
            self?.checkTap(serial)
        }
    }

    private func applyPendingTap() {
        guard var p = pendingTap, !p.applied else { return }
        let before = modeChanges
        toggle(byHotkey: true, sound: false)
        guard modeChanges != before else {              // ứng dụng loại trừ: phím tắt không đổi gì
            pendingTap = nil
            return
        }
        p.applied = true
        p.change = modeChanges
        pendingTap = p
    }

    /// Bộ đếm hệ thống đã công bố: lần nhấn phím tắt `serial` có trơn không.
    private func checkTap(_ serial: Int) {
        guard var p = pendingTap, p.serial == serial else { return }
        if p.clean == nil {
            let after = Hotkey.commandPressed(after: p.proof.releasedAt, before: p.proof.due)
            let received = KeyWatch.shared.receivedKeys
            let last = Self.now - CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
            let found = LiveInput.shared.withLog {
                p.proof.judge(published: $0.published, received: received, modifierAfter: after,
                              specialsAfter: $0.specialPresses(after: p.proof.releasedAt, before: p.proof.due), lastKeyDown: last)
            }
            // Bộ nhớ tạm vừa đổi: ứng dụng đã chạy một lệnh chép (⌘⇧C) — dù bộ đếm không thấy phím nào.
            let copied = NSPasteboard.general.changeCount != p.pasteboard
            switch copied ? .dirty : found.verdict {
            case .clean:
                p.clean = true
                unused.confirmed()
            case .dirty: p.clean = false
            // Không rõ phím ấy của lần nào: ở lại (hay về) tiếng Việt. Chữ gõ ra số ở ứng dụng kế tiếp mà không biết vì sao thì tệ hơn phải bấm lại phím tắt.
            case .unclear: p.clean = !p.strict && (!p.fromVietnamese || p.applied)
            // Bộ gõ bị khựng, hay ứng dụng giao muộn mà quanh đó có gõ chữ: coi là phím tắt thật.
            case .unknown: p.clean = !p.strict
            }
            pendingTap = p
            DebugLog.mode("đối chiếu phím tắt: hệ thống đếm \(found.counted.map(String.init) ?? "?") phím, bộ gõ nhận \(found.seen)\(after ? ", ⌘ đã nhấn lại" : "")\(copied ? ", vừa có lệnh chép" : "") → \(found.verdict)")
        }
        let clean = p.clean ?? true
        if clean, !p.applied, unused.retrying(at: Self.now) {
            // ⌘ đã được nhấn lại: có thể đang mở bảng chuyển ứng dụng (`undoSlip`) — chờ xem.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.checkTap(serial) }
            return
        }
        defer { pendingTap = nil }              // (còn đó trong lúc `toggle`: giữ lúc nhả phím đã ghi ở `unused`)
        if clean {
            if !p.applied {
                toggle(byHotkey: true)
            } else if Settings.shared.playSwitchSound {
                NSSound.beep()
            }
            return
        }
        DebugLog.mode("có phím khác được bấm trong lúc giữ phím tắt: không phải lần đổi Anh/Việt\(p.applied ? " — đổi lại" : "")")
        unused.modeChanged()
        if p.applied, modeChanges == p.change { set(!vietnamese) }
    }

    private func isExcluded(_ bundleID: String) -> Bool {
        Settings.shared.excludedApps.contains(bundleID)
    }

    /// GTV được gắn vào một ô nhập liệu.
    func clientActivated(_ client: Client, bundleID: String) {
        clientBundleID = bundleID
        activatedAt = Self.now
        awaitingFirstReport = true
        contest.reset()
        keeper.moved()
        undoSlip(arrivedIn: bundleID)
        LiveInput.shared.keep(for: Self.activationWindow + 0.5)   // xem `userInput(since:)`
        clientExcluded = isExcluded(bundleID)
        if clientExcluded {
            if vietnamese {
                restoreVietnamese = true
                set(false)
            }
        } else if restoreVietnamese {
            restoreVietnamese = false
            // Người dùng tự rời GTV rồi tự chọn lại một chế độ của nó ở ứng dụng này: lựa chọn đó quyết định (`adopt`), không
            // khôi phục đè. Chưa có thông báo đổi bộ gõ nào từ lúc khởi động (bộ gõ khởi động lại — cập nhật — khi đang ở ứng
            // dụng loại trừ, hệ thống vẫn ở English (GTV) suốt) thì không phải trường hợp đó: khôi phục tiếng Việt, không thì
            // kẹt tiếng Anh ở mọi ứng dụng.
            if lastSourceIsGTV || leftGTVBySystem || !sourceNotified { set(true) }
        }
        // Vừa chọn lại GTV từ bộ gõ khác: chế độ người dùng (hoặc hệ thống) chọn tới ngay sau (setValue, thông báo đổi bộ
        // gõ) và `adopt` quyết định theo hay giữ; chọn lại chế độ cũ ngay ở đây sẽ đè lên lựa chọn của người dùng. Bộ gõ "cha"
        // được chọn (không chế độ nào) thì luôn chọn lại.
        let current = InputSources.currentID
        let parentSelected = InputSources.isGTVSelected
            && current != InputSources.vietnameseID && current != InputSources.englishID
        if lastSourceIsGTV || parentSelected { syncSystemMode() }
    }

    /// Khi chuyển ứng dụng, macOS có lúc chọn bộ gõ GTV "cha" thay vì một chế độ (biểu tượng không
    /// còn cho biết V hay E), hoặc chọn chế độ khác với trạng thái của GTV: chọn lại cho khớp.
    /// Chạy sau, ngoài lúc macOS đang báo sự kiện cho bộ gõ.
    private func syncSystemMode() {
        DispatchQueue.main.async { [self] in
            let mode = vietnamese ? InputSources.vietnameseID : InputSources.englishID
            if InputSources.isGTVSelected && InputSources.currentID != mode {
                select(mode)
            }
        }
    }

    /// macOS báo đổi chế độ (menu bộ gõ, phím 🌐, Ctrl+Space, hoặc do chính GTV gọi `selectMode`).
    func modeSelected(_ modeID: String, by bundleID: String) {
        // (Một ứng dụng khác báo thì không nói gì về ô đang gắn.)
        if bundleID.isEmpty || bundleID == clientBundleID {
            link.reported(modeID)
            silent[clientBundleID] = nil
        }
        if modeID == wantedID, Self.now - enteredAt < 0.85 {
            // GTV vừa đi ngang chế độ kia để ô được gắn (`enter`), và ứng dụng đã báo tới chế độ đang dùng: nó xử lý xong cả hai lời nhắn. Nguồn chung mà còn kẹt ở chế độ kia thì sửa
            // ngay, đừng để biểu tượng hiện E gần một giây.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                guard let self, self.linked != nil, InputSources.isGTVSelected, InputSources.currentID != self.wantedID else { return }
                self.syncSystemMode()
            }
        }
        if isPassing(modeID, reported: true) { return }
        let firstReport = awaitingFirstReport && Self.now - activatedAt < Self.firstReportWindow
        awaitingFirstReport = false
        if ownSelection(modeID) {
            ownSelectionArrived(modeID, from: "setValue")
            return
        }
        let on = modeID != InputSources.englishID
        // Ứng dụng đang nhận phím (như đường thông báo đổi bộ gõ), không nhất thiết là ứng dụng của ô gắn gần nhất.
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? clientBundleID
        if on && isExcluded(currentApp(front: front)) {
            // Ứng dụng loại trừ không gõ tiếng Việt: trả về tiếng Anh.
            if wantsVietnameseHere { restoreVietnamese = true }
            vietnamese = false
            syncSystemMode()
            return
        }
        adopt(on, from: "setValue", returning: !lastSourceIsGTV, firstReport: firstReport)
    }

    /// Người dùng chuyển Anh/Việt (phím tắt — `byHotkey` —, menu). `sound`: phát âm báo nếu người dùng bật.
    func toggle(byHotkey: Bool = false, sound: Bool = true) {
        if vietnamese, InputSources.isGTVSelected, lockedHere { return DebugLog.mode("đang khoá ở Tiếng Việt: phím tắt không có tác dụng") }
        if !byHotkey { pendingTap = nil }               // chọn trong menu: phím tắt còn chờ đối chiếu không còn nghĩa gì
        if !InputSources.isGTVSelected {
            // Menu biểu tượng V/E khi đang ở bộ gõ khác: mục "Gõ tiếng Việt" đang không tích, bấm vào là muốn gõ
            // tiếng Việt — chọn GTV ở chế độ tiếng Việt, không đổi ngầm chế độ đã nhớ.
            DebugLog.mode("toggle khi đang ở \(InputSources.currentID ?? "-"): chọn GTV tiếng Việt")
            restoreVietnamese = false
            set(true, updateSystem: false)
            enter()
            return
        }
        let app = currentApp
        if !vietnamese && isExcluded(app) { return }
        if !isExcluded(app) { restoreVietnamese = false }
        if sound, Settings.shared.playSwitchSound { NSSound.beep() }
        DebugLog.mode("toggle -> \(vietnamese ? "en" : "vi")")
        contest.reset()
        let guarded = byHotkey && vietnamese
        // (Phím tắt chờ đối chiếu: đã ghi từ lúc nhả phím — `tapped`.)
        if guarded, pendingTap == nil { watchForSlip(cleanTap) }
        set(!vietnamese, keepsUnused: guarded)
    }

    /// Kiểm tra lại sau một lúc: nếu hệ thống vẫn chưa ở đúng chế độ thì chọn lại.
    private func verifySystemMode(retries: Int, delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
            let mode = vietnamese ? InputSources.vietnameseID : InputSources.englishID
            guard InputSources.isGTVSelected, InputSources.currentID != mode else {
                DebugLog.mode("kiểm tra sau \(delay)s: khớp (\(InputSources.currentID ?? "-"))")
                return
            }
            DebugLog.mode("kiểm tra sau \(delay)s: CHƯA khớp (\(InputSources.currentID ?? "-")), chọn lại \(mode)")
            select(mode)
            if retries > 0 { verifySystemMode(retries: retries - 1, delay: 0.3) }
        }
    }

    /// Người dùng thêm/bỏ ứng dụng khỏi danh sách loại trừ.
    private func exclusionChanged() {
        guard !clientBundleID.isEmpty else { return }
        let was = clientExcluded
        clientExcluded = isExcluded(clientBundleID)
        if clientExcluded {
            if vietnamese {
                restoreVietnamese = true
                set(false)
            }
        } else if was, !vietnamese {
            // Vừa bỏ loại trừ chính ứng dụng đang dùng: người dùng muốn gõ tiếng Việt ở đây. (Thêm / bỏ ứng dụng KHÁC khi
            // đang tự chọn tiếng Anh ở ứng dụng này thì không đụng tới chế độ.)
            restoreVietnamese = false
            set(true)
        }
    }

    // MARK: - Khoá ở Tiếng Việt

    /// Người dùng bật "Khoá ở Tiếng Việt": chế độ tiếng Việt chỉ rời đi ở ứng dụng loại trừ. Không phím tắt, ứng dụng, công cụ hay chính macOS nào đổi được — một cú ⌘⇧ lúc điều khiển từ
    /// xa thì không có cách nào phân biệt chắc chắn với phím tắt thật, nên muốn không bao giờ nhảy thì không nghe nó nữa.
    private var locked: Bool { Settings.shared.vietnameseLock }
    /// Các lần vừa phải chọn lại chế độ Tiếng Việt cho hệ thống.
    private var bounces: [TimeInterval] = []
    private var keeper = SourceKeeper()
    private var keeperTimer: DispatchSourceTimer?

    private var lockedHere: Bool {
        locked && !isExcluded(currentApp(front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? clientBundleID))
    }

    func lockChanged() {
        DebugLog.mode(locked ? "bật khoá ở Tiếng Việt" : "bỏ khoá ở Tiếng Việt")
        guard locked else { return }
        pendingTap = nil
        unused.modeChanged()
        guard lockedHere else { restoreVietnamese = true; return }
        restoreVietnamese = false
        set(true)
        if InputSources.currentKind == .keyboard { keeper.sourceChanged(to: .keyboard, pushed: true); watchSource() }
    }

    /// Hệ thống hay một công cụ vừa chọn "English (GTV)" lúc đang khoá: chọn lại Tiếng Việt. Cứ bị chọn đi chọn lại thì thôi giành biểu tượng — GTV vẫn gõ tiếng Việt, dù thanh menu ghi gì.
    private func holdVietnamese() {
        let t = Self.now
        bounces.removeAll { t - $0 > 5 }
        guard bounces.count < 4 else { return }
        bounces.append(t)
        syncSystemMode()
    }

    /// Đang ở một bàn phím tiếng Anh mà người dùng không chọn (`SourceKeeper`): xem lại đều đặn tới khi về được GTV.
    private func watchSource() {
        guard keeper.watching else {
            keeperTimer?.cancel()
            keeperTimer = nil
            return
        }
        guard keeperTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.25, repeating: 0.25, leeway: .milliseconds(60))
        timer.setEventHandler { [weak self] in self?.lookAtSource() }
        keeperTimer = timer
        timer.resume()
    }

    private func lookAtSource() {
        let kind = InputSources.currentKind
        guard kind == .keyboard else {
            keeper.sourceChanged(to: kind, pushed: false)
            return watchSource()
        }
        guard keeper.look(busy: suspended || IsSecureEventInputEnabled() || Self.lockScreenShowing, at: Self.now) else { return }
        DebugLog.mode("còn ở \(InputSources.currentID ?? "-") mà người dùng không chọn: chọn lại GTV")
        gtvInUse = true
        select(vietnamese ? InputSources.vietnameseID : InputSources.englishID)
    }

    private func set(_ on: Bool, updateSystem: Bool = true, keepsUnused: Bool = false) {
        guard on != vietnamese else { return }
        guard on || !lockedHere else {
            DebugLog.mode("đang khoá ở Tiếng Việt: không sang tiếng Anh")
            return holdVietnamese()
        }
        vietnamese = on
        modeChanges &+= 1
        unattached = nil
        flips.forget()                                  // chế độ được đổi thật: lần đi qua đang dở cho chế độ cũ không còn nghĩa gì
        if !keepsUnused { unused.modeChanged() }
        // Lưu chế độ người dùng muốn: chế độ tiếng Anh tạm thời ở ứng dụng loại trừ không tính.
        UserDefaults.standard.set(on || restoreVietnamese, forKey: "vietnameseMode")
        if updateSystem {
            syncSystemMode()
            verifySystemMode(retries: 1, delay: 0.3)
        }
        NotificationCenter.default.post(name: .gtvSettingsChanged, object: nil)
    }
}
