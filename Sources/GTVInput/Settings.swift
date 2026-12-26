import AppKit
import VietEngine
import notify

extension Notification.Name {
    static let gtvSettingsChanged = Notification.Name("GTVSettingsChanged")
    static let gtvExcludedAppsChanged = Notification.Name("GTVExcludedAppsChanged")
}

/// Phím tắt chuyển Anh/Việt (nhấn rồi nhả tổ hợp phím bổ trợ).
enum ToggleHotkey: Int, CaseIterable {
    case none = 0, controlShift, optionShift, commandShift

    /// Thứ tự hiển thị trong menu.
    static let menuOrder: [ToggleHotkey] = [.commandShift, .controlShift, .optionShift, .none]

    var flags: NSEvent.ModifierFlags? {
        switch self {
        case .none: return nil
        case .controlShift: return [.control, .shift]
        case .optionShift: return [.option, .shift]
        case .commandShift: return [.command, .shift]
        }
    }

    var title: String {
        switch self {
        case .none: return "Không dùng"
        case .controlShift: return "⌃⇧  Control + Shift"
        case .optionShift: return "⌥⇧  Option + Shift"
        case .commandShift: return "⌘⇧  Command + Shift"
        }
    }
}

/// Cài đặt dùng chung cho mọi ô nhập liệu (lưu trong UserDefaults của bộ gõ).
final class Settings {
    static let shared = Settings()

    private let defaults = UserDefaults.standard

    /// Ứng dụng mặc định dùng chế độ gạch chân (marked text): các terminal không hỗ trợ
    /// thay thế văn bản đã nhập.
    static let defaultMarkedApps = [
        "com.apple.Terminal", "com.googlecode.iterm2", "net.kovidgoyal.kitty", "io.alacritty",
        "com.github.wez.wezterm", "dev.warp.Warp-Stable", "com.mitchellh.ghostty",
    ]

    private(set) var options: EngineOptions
    var alwaysMarked: Bool {
        didSet { defaults.set(alwaysMarked, forKey: "alwaysMarked") }
    }
    var hotkey: ToggleHotkey {
        didSet { defaults.set(hotkey.rawValue, forKey: "hotkey"); changed() }
    }
    private(set) var markedApps: Set<String>
    /// Ứng dụng winit (RustCord, Serein…): khi đã có quyền gửi phím thì gõ không soạn từ, sửa chữ bằng phím ⌫ + chữ. Tắt (hoặc
    /// không có quyền): soạn từng từ như trước.
    var winitKeys: Bool {
        get { defaults.object(forKey: "winitKeyRoute") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "winitKeyRoute") }
    }
    /// Đường phím: nán lại bấy nhiêu micro giây sau khi gửi phím sửa (xem `InputController.postKeyEdit`).
    var keySettleMicros: UInt32 {
        let v = defaults.integer(forKey: "keySettleMicros")
        return v > 0 ? UInt32(min(v, 20_000)) : 2_500
    }
    /// Phát âm báo của hệ thống khi người dùng chuyển Anh/Việt (phím tắt, menu).
    var playSwitchSound: Bool {
        didSet { defaults.set(playSwitchSound, forKey: "playSwitchSound") }
    }
    /// Khoá ở Tiếng Việt: không phím tắt, ứng dụng hay hệ thống nào đưa GTV sang tiếng Anh được (`Modes.locked`).
    var vietnameseLock: Bool {
        didSet { defaults.set(vietnameseLock, forKey: "vietnameseLock"); Modes.shared.lockChanged(); changed() }
    }
    /// GTV.app nằm trong "Mở khi đăng nhập": khi đăng nhập tự chọn GTV nếu đang ở bộ gõ khác.
    /// Gán (kể cả gán lại giá trị cũ) là người dùng vừa chọn trong menu: GTV.app đăng ký / gỡ mục đăng nhập, hoặc mở Cài
    /// đặt hệ thống nếu người dùng đã tắt nó ở đó.
    var selectAtLogin: Bool {
        didSet {
            defaults.set(selectAtLogin, forKey: "selectAtLogin")
            defaults.synchronize()
            Settings.runLauncher(["--sync-login-item"])
        }
    }

    /// Trạng thái thật của mục "Mở khi đăng nhập" (SMAppService của GTV.app), GTV.app ghi lại mỗi lần đồng bộ:
    /// "enabled", "requiresApproval" (người dùng tắt trong Cài đặt hệ thống), "notRegistered"; nil khi chưa biết.
    var loginItemStatus: String? { defaults.string(forKey: "loginItemStatus") }

    /// Dấu tích của mục menu: người dùng muốn, và macOS thật sự sẽ mở GTV.app khi đăng nhập.
    var selectsAtLogin: Bool { selectAtLogin && (loginItemStatus ?? "enabled") == "enabled" }

    /// Vị trí GTV.app. Ưu tiên bản trong Applications (máy phát triển còn có các bản build khác cùng
    /// bundle ID).
    static func launcherURL() -> URL? {
        let fm = FileManager.default
        let candidates = ["/Applications/GTV.app", fm.homeDirectoryForCurrentUser.path + "/Applications/GTV.app"]
            .map { URL(fileURLWithPath: $0) }.filter { fm.fileExists(atPath: $0.path) }
        return candidates.first ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.gtv.GTV")
    }

    /// GTV.app nằm cố định trong Applications: chỉ bản đó đăng ký mở khi đăng nhập (bản trong DMG, thư mục tải về hay
    /// thư mục build sẽ mất hoặc cũ đi; GTV.app tự kiểm như vậy).
    static func isInApplications(_ url: URL) -> Bool {
        let path = url.path
        return path.hasPrefix("/Applications/")
            || path.hasPrefix(FileManager.default.homeDirectoryForCurrentUser.path + "/Applications/")
    }

    /// Chạy GTV.app (launcher) với tham số — việc đăng ký "Mở khi đăng nhập" phải do chính GTV.app làm.
    /// Trả về false nếu không tìm thấy hay không chạy được GTV.app.
    @discardableResult
    static func runLauncher(_ arguments: [String]) -> Bool {
        guard let app = launcherURL(), let exe = Bundle(url: app)?.executableURL else {
            DebugLog.write("Không tìm thấy GTV.app để chạy \(arguments)")
            return false
        }
        let p = Process()
        p.executableURL = exe
        p.arguments = arguments
        do {
            try p.run()
        } catch {
            DebugLog.write("Không chạy được \(exe.path): \(error.localizedDescription)")
            return false
        }
        return true
    }

    /// Nhờ GTV.app ghi lại trạng thái thật của mục đăng nhập (`loginItemStatus`), lúc bộ gõ khởi động. GTV.app đời cũ coi tham số
    /// lạ là một lần mở thường (sẽ chọn GTV): chỉ gọi bản có khai báo.
    static func refreshLoginItemStatus() {
        guard let app = launcherURL(), isInApplications(app),
              Bundle(url: app)?.object(forInfoDictionaryKey: "GTVSupportsLoginItemStatus") as? Bool == true else { return }
        runLauncher(["--login-item-status"])
    }

    /// Biểu tượng V/E riêng của GTV (mặc định ẩn: menu bộ gõ của macOS đã có đủ).
    var showStatusIcon: Bool {
        didSet { defaults.set(showStatusIcon, forKey: "showStatusIcon"); changed() }
    }
    /// Ứng dụng không gõ tiếng Việt: GTV tự chuyển sang chế độ tiếng Anh (xem Modes).
    private(set) var excludedApps: Set<String>

    private init() {
        defaults.register(defaults: [
            "method": InputMethod.telex.rawValue,
            "charset": Charset.unicode.rawValue,
            "modernToneStyle": false,
            "autoRestore": true,
            "alwaysMarked": false,
            "hotkey": ToggleHotkey.commandShift.rawValue,
            "markedApps": [String](),
            "excludedApps": [String](),
            "showStatusIcon": false,
            "playSwitchSound": true,
            "selectAtLogin": true,
        ])
        alwaysMarked = defaults.bool(forKey: "alwaysMarked")
        hotkey = ToggleHotkey(rawValue: defaults.integer(forKey: "hotkey")) ?? .commandShift
        markedApps = Set(defaults.stringArray(forKey: "markedApps") ?? [])
        if !defaults.bool(forKey: "markedAppsDefaultsDropped") {
            // Bản cũ lưu cả danh sách gạch chân mặc định (Alacritty, Warp, các terminal) vào cài đặt của người dùng ngay lần đầu
            // bật / tắt gạch chân cho một ứng dụng. Ứng dụng nay được nhận ra theo bộ công cụ (Alacritty: winit) — bỏ các mục đó.
            markedApps.subtract(Settings.defaultMarkedApps)
            defaults.set(markedApps.sorted(), forKey: "markedApps")
            defaults.set(true, forKey: "markedAppsDefaultsDropped")
        }
        underlineTerminals = Set(defaults.stringArray(forKey: "underlineTerminals") ?? [])
        showStatusIcon = defaults.bool(forKey: "showStatusIcon")
        playSwitchSound = defaults.bool(forKey: "playSwitchSound")
        vietnameseLock = defaults.bool(forKey: "vietnameseLock")
        selectAtLogin = defaults.bool(forKey: "selectAtLogin")
        excludedApps = Set(defaults.stringArray(forKey: "excludedApps") ?? [])
        options = EngineOptions(
            method: InputMethod(rawValue: defaults.integer(forKey: "method")) ?? .telex,
            charset: Charset(rawValue: defaults.integer(forKey: "charset")) ?? .unicode,
            modernToneStyle: defaults.bool(forKey: "modernToneStyle"),
            autoRestore: defaults.bool(forKey: "autoRestore"))
        #if DEBUG
        // IME Lab: `defaults write …` rồi `notifyutil -p com.gtv.lab.reload` để đổi cài đặt mà không phải
        // tắt bộ gõ.
        var token: Int32 = 0
        notify_register_dispatch("com.gtv.lab.reload", &token, .main) { _ in Settings.shared.reloadForLab() }
        notify_register_dispatch("com.gtv.lab.select", &token, .main) { _ in LabSelect.run() }
        #endif
    }

    #if DEBUG
    private func reloadForLab() {
        defaults.synchronize()
        alwaysMarked = defaults.bool(forKey: "alwaysMarked")
        markedApps = Set(defaults.stringArray(forKey: "markedApps") ?? [])
        underlineTerminals = Set(defaults.stringArray(forKey: "underlineTerminals") ?? [])
        excludedApps = Set(defaults.stringArray(forKey: "excludedApps") ?? [])
        if vietnameseLock != defaults.bool(forKey: "vietnameseLock") { vietnameseLock.toggle() }
        options = EngineOptions(
            method: InputMethod(rawValue: defaults.integer(forKey: "method")) ?? .telex,
            charset: Charset(rawValue: defaults.integer(forKey: "charset")) ?? .unicode,
            modernToneStyle: defaults.bool(forKey: "modernToneStyle"),
            autoRestore: defaults.bool(forKey: "autoRestore"))
        Session.deferDelay = defaults.object(forKey: "deferDelayMs") == nil
            ? Session.defaultDeferDelay : defaults.double(forKey: "deferDelayMs") / 1000
        KeyWatch.shared.reloadCounterModeForLab()
        DebugLog.write("lab: nạp lại cài đặt, method=\(options.method), terminalStyle=\(terminalMode), markedApps=\(markedApps.count), deferDelay=\(Session.deferDelay), counterMode=\(KeyWatch.shared.counterMode.rawValue)")
    }
    #endif

    private func changed() {
        NotificationCenter.default.post(name: .gtvSettingsChanged, object: nil)
    }

    func update(_ change: (inout EngineOptions) -> Void) {
        change(&options)
        defaults.set(options.method.rawValue, forKey: "method")
        defaults.set(options.charset.rawValue, forKey: "charset")
        defaults.set(options.modernToneStyle, forKey: "modernToneStyle")
        defaults.set(options.autoRestore, forKey: "autoRestore")
    }

    /// Gạch chân (marked text): bật cho mọi ứng dụng, cho ứng dụng thường người dùng chọn (`markedApps`), hoặc
    /// cho terminal người dùng muốn gạch chân (`underlineTerminals`). Với terminal, `markedApps` (danh sách
    /// mặc định cũ) không còn tác dụng: terminal gõ thẳng không gạch chân, xem `terminalStyle(for:)`.
    func useMarked(for bundleID: String) -> Bool {
        if alwaysMarked { return true }
        return Self.knownTerminals.contains(bundleID) ? underlineTerminals.contains(bundleID) : markedApps.contains(bundleID)
    }

    /// Terminal đã kiểm chứng (IME Lab trên máy macOS thật và/hoặc đọc mã nguồn): gõ thẳng xuống shell, không
    /// gạch chân (xem `Session.handleTerminal`). Chỉ dùng cho terminal đã kiểm chứng: ở ứng dụng khác (vd. trình
    /// soạn thảo, hay terminal có ô nhập liệu riêng như Warp), ký tự xoá DEL sẽ thành chữ rác.
    static let knownTerminals: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "com.superlogical.rex",
        "com.muxy.app", "net.kovidgoyal.kitty", "com.github.wez.wezterm",
        // Herdr (GPUI + libghostty-vt, đọc mã nguồn herdrdev/herdr-app src/terminal.rs): insertText ghi nguyên chuỗi xuống
        // shell, bỏ qua vùng thay; phím in được tới bộ gõ trước (GPUI: nguồn nhập là bộ gõ).
        "dev.herdr.app",
        // Kaku: bản fork của WezTerm (cùng lớp cửa sổ macOS, đọc mã nguồn tw93/Kaku). Iruka: SwiftTerm — insertText ghi nguyên
        // chuỗi xuống shell (bản cũ báo con trỏ NSNotFound, bản mới là chỉ số ô màn hình: xem `InputController.refineKind`).
        "fun.tw93.kaku", "dorienherremans.com.Iruka",
        // Tern (đo trên app thật, IME Lab 51301521943): cách gõ riêng, `TerminalStyle.lastInsert`; khung soạn tệp và ô nhập của nó nhận chữ cùng một kiểu.
        "so.stencil.tern",
    ]

    /// Tiến trình của macOS chỉ có ô mật khẩu: màn hình khoá, hộp thoại xin quyền quản trị, hộp thoại Touch ID / mật khẩu. macOS 27
    /// để nguyên bộ gõ đang chọn ở đó (các bản trước chuyển sang ABC), nên phím mật khẩu đi qua GTV: ô không cho đọc chữ, bộ gõ
    /// giữ phím chữ lại rồi chèn sau còn phím số đi thẳng (gõ nhanh là đảo thứ tự), và Telex đổi hẳn "w" thành "ư" (máy người
    /// dùng, 12/2026). Ở đây GTV không xử lý phím nào và không ghi nhật ký phím nào — kể cả loại phím: chuỗi "chữ, số, chữ" là
    /// hình dạng của mật khẩu.
    static let passwordHosts: Set<String> = [
        "com.apple.loginwindow", "com.apple.SecurityAgent", "com.apple.LocalAuthenticationRemoteService",
    ]

    /// Mọi terminal (kể cả terminal chưa kiểm chứng, chỉ dùng gạch chân): khi gõ có gạch chân thì chốt sớm phần
    /// không còn đổi được để shell thấy chữ ngay (xem `Session.handle(earlyCommit:)`).
    static let terminalApps: Set<String> = knownTerminals.union(defaultMarkedApps)
        .union(["co.zeit.hyper", "org.tabby", "dev.warp.Warp-Preview"])

    /// Terminal có ô văn bản (thanh Find) mà khi gõ vào bộ gõ không được gắn lại (không có `activateServer`), nên không
    /// phân biệt được qua thuộc tính marked text; view terminal của chúng luôn báo con trỏ ở 0 (IME Lab, Muxy 2.3), ô văn
    /// bản thì báo vị trí thật.
    /// Herdr: view terminal báo con trỏ = độ dài marked text (0 khi gõ kiểu terminal), thanh Find / ô prompt là ô văn bản của
    /// gpui-kit báo vị trí thật.
    static let cursorlessTerminals: Set<String> = ["com.muxy.app", "dev.herdr.app"]

    /// Terminal tự xử lý phím lặp (giữ phím) mà không qua bộ gõ, và không cho biết vị trí con trỏ.
    static let repeatBypassTerminals: Set<String> = ["com.superlogical.rex", "com.muxy.app"]

    /// Thời gian giữ phím trước khi phím bắt đầu lặp (cài đặt bàn phím của macOS; đơn vị 15 ms).
    var keyRepeatDelay: Double {
        let v = UserDefaults.standard.double(forKey: "InitialKeyRepeat")
        return v > 0 ? v * 0.015 : 0.25
    }

    /// Terminal người dùng muốn gõ có gạch chân (như trước) thay vì gõ thẳng.
    private(set) var underlineTerminals: Set<String>

    /// Cách gõ trong terminal: nil nếu không phải terminal đã biết hoặc đang dùng gạch chân.
    func terminalStyle(for bundleID: String) -> TerminalStyle? {
        guard Self.knownTerminals.contains(bundleID), !useMarked(for: bundleID) else { return nil }
        switch terminalMode {
        case "marked", "direct": return nil
        case let mode: return TerminalStyle(rawValue: mode) ?? Self.defaultTerminalStyle(for: bundleID)
        }
    }

    /// Ghi đè cách gõ trong terminal (để thử nghiệm, IME Lab): "auto" (mặc định), "inline", "inlineBare",
    /// "deferred", "marked" (gạch chân), "direct" (thay chữ như ứng dụng thường).
    var terminalMode: String { defaults.string(forKey: "terminalStyle") ?? "auto" }

    /// Ghostty: trong keyDown bỏ chữ có ký tự điều khiển khi shell bật kitty keyboard protocol, nên dùng kiểu
    /// `.deferred`; terminal khác (kể cả Rex — Rex vẽ marked text rỗng thành một ô gạch chân) ghi nguyên chuỗi
    /// `.inline` một lần.
    static let ghosttyLikeTerminals: Set<String> = ["com.mitchellh.ghostty"]

    static func defaultTerminalStyle(for bundleID: String) -> TerminalStyle {
        if bundleID == "so.stencil.tern" { return .lastInsert }
        return ghosttyLikeTerminals.contains(bundleID) ? .deferred : .inline
    }

    func toggleMarked(for bundleID: String) {
        guard !bundleID.isEmpty else { return }
        if Self.knownTerminals.contains(bundleID) {
            if underlineTerminals.contains(bundleID) { underlineTerminals.remove(bundleID) } else { underlineTerminals.insert(bundleID) }
            defaults.set(underlineTerminals.sorted(), forKey: "underlineTerminals")
            return
        }
        if markedApps.contains(bundleID) { markedApps.remove(bundleID) } else { markedApps.insert(bundleID) }
        defaults.set(markedApps.sorted(), forKey: "markedApps")
    }

    func setExcluded(_ bundleIDs: [String], _ excluded: Bool) {
        for id in bundleIDs where !id.isEmpty {
            if excluded { excludedApps.insert(id) } else { excludedApps.remove(id) }
        }
        defaults.set(excludedApps.sorted(), forKey: "excludedApps")
        NotificationCenter.default.post(name: .gtvExcludedAppsChanged, object: nil)
    }
}

#if DEBUG
/// Bài thử "ứng dụng bận đúng lúc đổi chế độ": chọn chế độ theo từng cách, ngay trong tiến trình bộ gõ. `defaults write … labSelect "ask,tis:vi"` rồi `notifyutil -p com.gtv.lab.select`.
enum LabSelect {
    static var client: Client?
    static func run() {
        UserDefaults.standard.synchronize()
        let steps = (UserDefaults.standard.string(forKey: "labSelect") ?? "").split(separator: ",").map { $0.split(separator: ":").map(String.init) }
        for p in steps {
            let id = p.count > 1 ? (p[1] == "vi" ? InputSources.vietnameseID : InputSources.englishID) : ""
            let t = ProcessInfo.processInfo.systemUptime
            switch p[0] {
            case "tis": InputSources.selectMode(id)
            case "client": client?.selectMode(id)
            case "abc": InputSources.selectSystemKeyboard()
            case "toggle": Modes.shared.toggle(sound: false)
            case "join": InputSources.join(id)
            case "enter": Modes.shared.labEnter()
            case "ask": _ = client?.selectedRange()
            case "post": DistributedNotificationCenter.default().postNotificationName(NSNotification.Name(p[1]), object: nil, userInfo: nil, deliverImmediately: true)
            case "wait": usleep(useconds_t((Double(p[1]) ?? 0) * 1000))
            default: break
            }
            DebugLog.write("lab: \(p.joined(separator: ":")) mất \(Int((ProcessInfo.processInfo.systemUptime - t) * 1000)) ms")
        }
    }
}
#endif
