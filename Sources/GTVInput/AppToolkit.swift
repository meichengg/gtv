import AppKit
import VietEngine

/// Nhận biết bộ công cụ giao diện của ứng dụng để chọn cách gõ hợp (một lần cho mỗi ứng dụng, ở luồng nền):
/// - Qt (Telegram Desktop, OBS…): cách thay riêng khi chuỗi thay vào trùng phím vừa bấm (xem `Session.replace`).
/// - Qt trước 6.2 (VLC 3, KeePassXC, VirtualBox 6, ứng dụng PyQt5…): ô luôn báo con trỏ ở 0 và bỏ qua vùng cần thay
///   (qnsview_complextext.mm: `Q_UNUSED(replacementRange)` tới hết 6.1) — chỉ gõ được bằng marked text.
/// - LibreOffice (VCL): con trỏ luôn báo ở 0 — marked text.
/// - Emacs (bản NS): mỗi ký tự của chuỗi chèn vào là một phím gõ, ký tự xoá là ⌫ — gõ thẳng (`Profile.direct`). MacVim: bỏ qua vùng cần thay, và ký tự
///   xoá ở chế độ lệnh của vim là một lệnh — marked text.
/// - GTK (GIMP, CherryTree, Inkscape 1.x…, gdk/quartz): con trỏ giả, chỉ dùng ĐỘ DÀI vùng thay, mỗi phím chỉ giữ lần chèn chữ cuối cùng. Từ 3.24.24 nó xoá bấy nhiêu
///   ký tự trước con trỏ rồi chèn: gõ thẳng (`gtkDirect`). Bản cũ hơn, và GTK 4 tới 4.20: marked text, chữ chốt từ gửi cùng phím kết thúc từ (`combinedCommit`).
/// - winit (egui/eframe, iced, Alacritty…): bỏ chữ chèn khi không có marked text, nuốt phím ngay sau lần chốt — marked text,
///   `combinedCommit`, gỡ marked text sau mỗi lần chốt. View báo vùng chọn là {NSNotFound, 0}, và InputMethodKit trả lời
///   `markedRange` của nó là {NSNotFound, độ dài} khi đang có marked text (đo ở RustCord 0.4.45 — winit 0.30.13, egui 0.29.1 —
///   IME Lab 47781253010): bộ gõ không đọc được "ô còn marked text không", nên không suy "ô đã tự chốt" từ câu trả lời đó.
/// - SwiftTerm (Iruka, ứng dụng SSH / agent nhúng terminal): view terminal bỏ qua vùng thay, con trỏ là chỉ số ô màn hình —
///   marked text nếu không phải terminal đã kiểm chứng (bản mới khai báo thuộc tính như ô văn bản: xem `swiftTermView`).
/// - Flutter: ô văn bản thay đúng vùng, con trỏ thật (FlutterTextInputPlugin là NSTextView) nhưng không khai báo thuộc tính
///   marked text nào — không gõ từ đầu ở ô trống bằng marked text (flutter#194199); terminal xterm.dart thì có.
/// - Electron có terminal xterm.js (VS Code, Cursor, Antigravity, Windsurf, Hyper, Tabby…): terminal là một ô web (textarea ẩn của
///   xterm.js) không giữ chữ đã gõ — chữ đi thẳng xuống shell; thay chữ như ô web thì shell nhận thêm chữ mới mà không xoá chữ cũ
///   ("dđ"). Có xterm.js trong gói chưa nói ô nào là terminal (dấu hiệu "ô không có con trỏ trên màn hình" cũng không: ô chat thường của
///   ZCode cũng vậy), chỉ cho biết đáng theo dõi các ô web của nó như ở trình duyệt (`Profile.xterm`, `SwallowedKeysWatch`). Orca có lớp
///   nhận chữ riêng, trang báo từng lần nhận: theo mã ứng dụng, ở `InputController` (`ClientAdapter.xtermForwards`).
/// - SDL 3 (trò chơi, trình giả lập, Steam) và Tk từ 8.6.10 (IDLE, ứng dụng tkinter): một lần chèn có vùng thay là MỘT phím ⌫ rồi chữ — cách bảng dấu lúc giữ phím của
///   macOS sửa chữ. Gõ thẳng, mỗi ký tự phải xoá là một lần chèn. Tk tự xử lý ⌫ và mũi tên, không báo cho bộ gõ: đếm các lần nhấn như ở terminal (`KeyWatch`).
/// - SDL 2, Tk cũ, Wine / CrossOver và Blender: view tự vẽ bỏ qua vùng cần thay và không cho đọc chữ; con trỏ báo {0, 0} mãi (Tk, Wine) hay vùng chọn của lần soạn trước
///   (SDL, Blender) — marked text. Phiên gõ tự nhận ra một ô như vậy, nhưng chỉ sau khi từ đầu tiên đã đi nguyên văn; nhận ra bộ công cụ thì đúng ngay từ từ đầu.
///   (Godot, GLFW / ImGui báo con trỏ {NSNotFound, 0}: phiên gõ đã soạn từ từ đầu.)
/// Đọc mã nguồn từng bộ (IME toolkit audit 2026-11-05; SDL, Tk, Wine, Blender 2026-12-22; đường gõ thẳng của GTK, SDL 3, Tk, Emacs 2026-12-26).
///
/// Hồ sơ là của ứng dụng, nhưng cách gõ là của Ô: ứng dụng tự vẽ giao diện vẫn có ô của AppKit, WebKit hay trình duyệt nhúng trong
/// cửa sổ của nó (trang đăng nhập WKWebView của RustCord / Serein, ô tìm trong menu Trợ giúp…) — ở đó dùng `Profile.inStandardView`.
///
/// Dấu hiệu: framework / thư viện trong gói, hoặc chuỗi trong file chạy (Qt liên kết tĩnh như Telegram: tên lớp "QNSView";
/// Qt 5: "qt_version_tag_5"; GTK: đường dẫn thư viện; winit: lớp "WinitView"; SwiftTerm: "_TtC9SwiftTerm12TerminalView").
/// Chương trình không có gói (GTK / Qt cài bằng Homebrew), chương trình Python (mọi giao diện chung một mã "Python") và ô tự vẽ của
/// một gói không cho biết gì (thư viện nằm ngoài gói: IDLE, Steam, CrossOver…): xem thư viện nào đã được nạp vào chính tiến trình
/// (`scanProcess`).
/// Trong lúc chưa có kết quả thì coi như ứng dụng thường.
enum AppToolkit {
    struct Profile: Equatable, Sendable, CustomStringConvertible {
        var qt = false
        /// Chỉ gõ được bằng marked text (gạch chân), trừ khi có `direct`.
        var markedOnly = false
        /// `markedOnly` vì chính ứng dụng (`markedBundleIDs`), không phải vì bộ công cụ: đúng ở mọi ô của nó.
        var markedByID = false
        /// SDL, Tk, Wine: view tự vẽ của chúng chỉ gõ được bằng marked text. Chỉ dùng ở view không khai báo gì như ô văn bản
        /// (`ClientKind.terminalView`): ứng dụng có thể chỉ mượn SDL cho tay cầm, âm thanh, còn ô gõ là của bộ khác.
        var selfDrawn = false
        /// Chốt từ đang gạch chân cùng chữ của phím kết thúc từ trong một lần `insertText` (GTK, winit).
        var combinedCommit = false
        /// Sau khi chốt bằng phím không ra chữ (⏎, ⇥, mũi tên…), gỡ marked text để ô không nuốt phím đó (winit).
        var clearAfterCommit = false
        /// Ô báo đúng `hasMarkedText` ngay từ đầu: không còn marked text là ô đã tự chốt / bỏ nó (GTK). Không cho winit: từ
        /// 1.12 tới 1.14.4 cờ này bật cho winit theo mã nguồn của nó, nhưng câu trả lời bộ gõ nhận qua InputMethodKit luôn là
        /// "không có" — phím thứ hai của mọi từ làm bộ gõ bỏ từ đang soạn (RustCord: "đẳng cấp" ra "938 c").
        var trustMarked = false
        /// Chữ của phím không thuộc từ nào (dấu cách, dấu câu, số) cũng đưa vào ô bằng một lần chốt của bộ gõ (winit — xem
        /// `Session.handle(plainViaCommit:)`).
        var plainViaCommit = false
        var flutter = false
        /// Ứng dụng Flutter có terminal xterm.dart (ô terminal chốt rồi đặt lại về rỗng — gõ bằng marked text).
        var flutterTerminal = false
        var swiftTerm = false
        var gtk = false
        var winit = false
        /// Firefox, Zen, LibreWolf, Thunderbird (Gecko, XUL): ô web khai báo đúng 4 thuộc tính như Chromium và cũng trả lời bộ gõ
        /// từ một bộ đệm phía trình duyệt — đi đường `Session.handleWeb` với các khác biệt của Gecko (`Session.webGuessFree`).
        var gecko = false
        /// Ứng dụng tự khai là trình duyệt web: gói của nó nhận mở liên kết http / https (Info.plist, `CFBundleURLTypes`).
        /// Chrome, Brave, Edge, Arc, Vivaldi, Cốc Cốc, Helium, Firefox, Zen, LibreWolf… đều khai; ứng dụng Electron (VS Code,
        /// Claude, Zalo, Discord…) và Thunderbird thì không. Chỉ ở trình duyệt — và ứng dụng Electron có `xterm` — ô web mới được theo
        /// dõi xem có NUỐT phím không (terminal vẽ trong trang — `SwallowedKeysWatch`, `GeckoSwallowWatch`).
        var browser = false
        /// Ứng dụng Electron có terminal xterm.js trong gói (VS Code, Cursor, Antigravity, Hyper, Tabby, Claude…).
        var xterm = false
        /// VS Code và các ứng dụng cùng mã nguồn (Cursor, Windsurf, VSCodium…).
        var vscode = false
        /// Ô tự vẽ của bộ công cụ này nhận chữ sửa thẳng được, không cần soạn từng từ (không gạch chân), bằng cách này. nil: không có cách nào.
        /// - GTK 3.24.24 trở đi: `.before` (`gtkDirect`). SDL 3, Tk 8.6.10 trở đi: `.steps`. Emacs bản NS: nó đưa từng ký tự của chuỗi vào như phím gõ, ký tự xoá là phím ⌫ — `.inlineBare`.
        /// - SwiftTerm: chuỗi bộ gõ đưa xuống thẳng shell như ở mọi terminal — `.inline`.
        var direct: TerminalStyle?
        /// Ứng dụng GTK có nhúng terminal VTE: ô ấy bỏ qua lệnh xoá của bộ gõ (`im_delete_surrounding`: "FIXME: implement this"), và không có gì phân biệt nó với ô văn bản bên cạnh.
        var vte = false
        /// SDL 3, Tk 8.6.10 trở đi (`TerminalStyle.steps`).
        var steps = false

        /// Hồ sơ dùng ở một ô CHUẨN của ứng dụng này — ô của AppKit, WebKit hay trình duyệt nhúng, thay chữ đúng vùng như ở mọi ứng
        /// dụng khác: bỏ hết những gì là của bộ công cụ tự vẽ. (Đường phím của winit mà chạy ở trang đăng nhập WKWebView thì trang nhận
        /// ⌫ giả.)
        var inStandardView: Profile {
            var p = Profile()
            p.gecko = gecko
            p.browser = browser
            p.xterm = xterm
            p.vscode = vscode
            p.markedByID = markedByID
            p.markedOnly = markedByID
            return p
        }

        /// Gói ứng dụng đã cho biết nó dùng bộ công cụ nào.
        var known: Bool { qt || gtk || winit || gecko || flutter || swiftTerm || selfDrawn || markedOnly }

        var description: String {
            "direct=\(direct?.rawValue ?? "-") qt=\(qt) gtk=\(gtk) winit=\(winit) gecko=\(gecko) browser=\(browser) xterm=\(xterm) markedOnly=\(markedOnly) selfDrawn=\(selfDrawn) combined=\(combinedCommit) flutter=\(flutter)/\(flutterTerminal) swiftTerm=\(swiftTerm)"
        }

        init() {}

        init(bundleID: String) {
            markedByID = AppToolkit.markedBundleIDs.contains(bundleID)
            markedOnly = markedByID
        }
    }

    private static var cache: [String: Profile] = [:]
    private static var pending: Set<String> = []
    /// Ứng dụng đã được xem thư viện nạp trong tiến trình (`profileInSelfDrawnView`).
    private static var scanned: Set<String> = []
    /// Người dùng đang chờ gõ vào ứng dụng vừa mở: quét ở mức ưu tiên của thao tác người dùng (mức `.utility` có thể bị hệ
    /// thống hoãn cả giây lúc máy bận — từ đầu tiên đi nhầm đường "ứng dụng thường").
    private static let queue = DispatchQueue(label: "gtv.app-toolkit", qos: .userInitiated)

    /// Ứng dụng bỏ qua vùng cần thay, biết qua bundle ID.
    fileprivate static let markedBundleIDs: Set<String> = ["org.gnu.Emacs", "org.vim.MacVim", "org.blenderfoundation.blender"]

    /// Ứng dụng mà phím xoá cả từ (⌥⌫) chỉ coi chữ ASCII là chữ của từ: RustCord (egui 0.29.1 — `is_word_char` là
    /// `is_ascii_alphanumeric`; đọc mã nguồn và đo trên IME Lab). Chữ có dấu bị coi như dấu câu: "đẳng" ⌥⌫ còn "đẳ", "xin
    /// chào" còn "xin ch" — với mọi bộ gõ, cả chữ dán vào. Ở đường phím bộ gõ tự xoá cả từ (`KeyField.wordDelete`). Chỉ ứng
    /// dụng đã đo: egui bản mới (Serein, 0.37) tính chữ có dấu là chữ, ⌥⌫ ở đó đúng sẵn.
    static let asciiWordApps: Set<String> = ["dev.RustCord.RustCord"]

    /// Gói ứng dụng khai nhận liên kết http / https (xem `Profile.browser`).
    private static func opensWebLinks(_ app: URL) -> Bool {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let info = NSDictionary(contentsOf: plist), let types = info["CFBundleURLTypes"] as? [[String: Any]] else {
            return false
        }
        return types.contains { type in
            (type["CFBundleURLSchemes"] as? [String] ?? []).contains { ["http", "https"].contains($0.lowercased()) }
        }
    }

    /// Mã của trình thông dịch Python (Homebrew, python.org, Xcode): ứng dụng nào chạy bằng nó cũng mang mã này.
    private static let interpreters: Set<String> = ["org.python.python", "com.apple.python3"]
    private static var processes: [ProcessImages.Key: Profile] = [:]

    /// Hồ sơ của ứng dụng; lần đầu thì bắt đầu kiểm tra ở luồng nền và tạm coi như ứng dụng thường.
    static func profile(_ bundleID: String) -> Profile {
        if bundleID.isEmpty || interpreters.contains(bundleID) { return processProfile(bundleID) }
        if let known = cache[bundleID] { return known }
        guard !pending.contains(bundleID) else { return Profile() }
        let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.bundleURL
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        guard let app else {
            // Không có gói (vd. tiến trình `java` chạy bằng script): nhớ luôn, khỏi tra LaunchServices ở mỗi phím.
            let p = Profile(bundleID: bundleID)
            cache[bundleID] = p
            return p
        }
        pending.insert(bundleID)
        // Kiểm tra bằng file (nhanh) ngay: phím đầu tiên đã đi đúng đường; quét chuỗi trong file chạy (chậm) ở luồng nền.
        let quick = detectFiles(app, bundleID: bundleID)
        cache[bundleID] = quick
        queue.async {
            let result = detect(app, bundleID: bundleID)
            DispatchQueue.main.async {
                cache[bundleID] = result
                pending.remove(bundleID)
                if result != Profile() { DebugLog.write("\(bundleID): \(result)") }
            }
        }
        return quick
    }

    /// Hồ sơ ở một ô TỰ VẼ (`ClientKind.terminalView`). Gói của ứng dụng không cho biết bộ công cụ nào thì thư viện có thể nằm ngoài gói
    /// (IDLE, Steam, CrossOver, gói bọc một chương trình Homebrew): xem những gì đã nạp vào tiến trình, một lần cho mỗi ứng dụng.
    static func profileInSelfDrawnView(_ bundleID: String) -> Profile {
        let bundle = profile(bundleID)
        guard !bundle.known, !bundleID.isEmpty, !interpreters.contains(bundleID), !pending.contains(bundleID),
              !scanned.contains(bundleID), let process = ProcessImages.front(bundleID) else { return bundle }
        scanned.insert(bundleID)
        queue.async {
            var result = scanProcess(process.pid)
            guard result.known else { return }
            DispatchQueue.main.async {
                result.browser = bundle.browser
                cache[bundleID] = result
                DebugLog.write("\(bundleID) (thư viện nạp ngoài gói): \(result)")
            }
        }
        return bundle
    }

    /// Hồ sơ của một chương trình không nhận ra được theo gói: theo tiến trình đang nhận phím.
    private static func processProfile(_ bundleID: String) -> Profile {
        guard let process = ProcessImages.front(bundleID) else { return Profile() }
        if let known = processes[process] { return known }
        processes[process] = Profile()          // tạm coi như ứng dụng thường, quét một lần
        queue.async {
            let result = scanProcess(process.pid)
            DispatchQueue.main.async {
                processes[process] = result
                if processes.count > 64 { processes = [process: result] }
                if result != Profile() { DebugLog.write("tiến trình \(process.pid) (\(bundleID.isEmpty ? "không có gói" : bundleID)): \(result)") }
            }
        }
        return Profile()
    }

    /// Bộ công cụ theo các thư viện đã nạp vào tiến trình.
    private static func scanProcess(_ pid: pid_t) -> Profile {
        var p = Profile()
        func name(_ path: String) -> Substring { path[(path.lastIndex(of: "/").map(path.index(after:)) ?? path.startIndex)...] }
        if let hit = ProcessImages.first(pid, where: { isGTK(name($0)) || isQtGui(name($0)) }) {
            if isGTK(name(hit)) {
                p.gtk = true
            } else {
                p.qt = true
                p.markedOnly = ignoresRange(qt: URL(fileURLWithPath: hit))
            }
        } else if ProcessImages.first(pid, where: { isSelfDrawn(name($0)) }) != nil {
            // (Sau GTK / Qt: ứng dụng Qt dùng SDL cho tay cầm vẫn là ứng dụng Qt.)
            p.selfDrawn = true
        }
        if p.gtk || p.selfDrawn {
            var files = Set<String>()
            _ = ProcessImages.first(pid) { if !$0.hasPrefix("/usr/lib/"), !$0.hasPrefix("/System/") { files.insert($0) }; return false }
            noteDirect(&p, files: files.map { URL(fileURLWithPath: $0) })
        }
        finish(&p)
        return p
    }

    // MARK: Ô tự vẽ nhận chữ sửa thẳng

    /// `files`: các file mã máy của ứng dụng (gói của nó, hay những gì tiến trình đã nạp).
    private static func noteDirect(_ p: inout Profile, files: [URL]) {
        func has(_ prefixes: [String]) -> [URL] { files.filter { f in prefixes.contains { f.lastPathComponent.hasPrefix($0) } } }
        if p.gtk {
            p.vte = !has(["libvte-"]).isEmpty
            if gtkDirect(files) { p.direct = .before }
        } else if p.selfDrawn, has(["winemac."]).isEmpty {
            let tk = has(["libtk8", "libtcl9tk"]) + files.filter { $0.lastPathComponent == "Tk" }, sdl = has(["SDL3", "libSDL3"])
            if !tk.isEmpty {
                // Tk 8.6.10 trở đi: vùng thay ở vị trí 0 là một lần xoá ký tự trước con trỏ (`<<TkAccentBackspace>>`), ký tự điều khiển thì không vào ô nào — cùng một cách với SDL 3.
                p.steps = sdl.isEmpty && tk.allSatisfy { !search($0, for: ["TkAccentBackspace"]).isEmpty }
            } else if !sdl.isEmpty {
                // SDL 2 thật thì bỏ qua vùng thay. (sdl2-compat: tên SDL 2, ruột là SDL 3 — không có lớp nhận chữ nào của riêng nó.)
                // Và chỉ khi ứng dụng gõ chữ QUA SDL: nhiều ứng dụng mượn nó cho tay cầm hay âm thanh, còn khung nhận chữ là của riêng họ, vốn không biết gì tới vùng thay.
                p.steps = has(["SDL2", "libSDL2"]).allSatisfy { search($0, for: ["SDLTranslatorResponder"]).isEmpty }
                    && files.contains { f in !sdl.contains(f) && !search(f, for: ["_SDL_StartTextInput"]).isEmpty }
            }
        }
    }

    /// GTK nhận "xoá n ký tự ngay trước con trỏ rồi chèn" từ vùng thay của bộ gõ (3.24.24 trở đi), và mọi ô nhận chữ của ứng dụng đều làm theo: ô nào tự xử lý chữ đang soạn mà không
    /// biết tới lệnh xoá ấy (ô chữ trên bản vẽ của Inkscape) thì chữ cũ sẽ nằm lại — ứng dụng có ô như vậy thì vẫn soạn từng từ.
    private static func gtkDirect(_ files: [URL]) -> Bool {
        var replaces = false
        for file in files {
            let name = file.lastPathComponent
            if isGTK(name) || name == "im-quartz.so" {
                if name.hasPrefix("libgdk") || name.hasPrefix("libgtk-4"), !search(file, for: ["tic-insert-text-replace-len"]).isEmpty { replaces = true }
                continue
            }
            if name.hasPrefix("im-") || name.hasPrefix("libvte-") || name.contains("mm-") { continue }          // (mô-đun gõ của chính GTK; terminal: `vte`; lớp bọc C++)
            let found = search(file, for: ["preedit-changed", "preedit_changed", "delete-surrounding", "delete_surrounding"])
            if !found.isDisjoint(with: ["preedit-changed", "preedit_changed"]), found.isDisjoint(with: ["delete-surrounding", "delete_surrounding"]) { return false }
        }
        return replaces
    }

    /// Các file mã máy trong gói (kể cả thư viện trong thư mục con của Resources/lib), trừ các thư mục chỉ có dữ liệu, script.
    private static func binaries(_ contents: String) -> [URL] {
        var out: [URL] = []
        for root in ["MacOS", "Frameworks", "Resources/lib"] {
            guard let walker = FileManager.default.enumerator(at: URL(fileURLWithPath: contents + root), includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            while let url = walker.nextObject() as? URL {
                let name = url.lastPathComponent, ext = url.pathExtension
                if ["python", "perl5", "girepository-1.0", "plug-ins", "locale", "gdk-pixbuf-2.0", "printbackends"].contains(where: { name.hasPrefix($0) }) { walker.skipDescendants(); continue }
                guard ["dylib", "so", ""].contains(ext), (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
                out.append(url)
                if out.count > 3000 { return out }
            }
        }
        return out
    }

    /// Ứng dụng GTK / SDL trong gói: tìm một lần cho mỗi bản của nó (các thư viện cộng lại có khi vài trăm MB), nhớ kết quả — lần sau biết ngay từ phím đầu.
    /// (Số cuối: đổi luật nhận biết thì tăng nó lên, để kết quả cũ không còn được dùng.)
    private static let directKey = "directApps.2"
    private static func knownDirect(_ app: URL) -> String? {
        guard let known = UserDefaults.standard.dictionary(forKey: directKey)?[app.path] as? String, known.hasPrefix(bundleVersion(app) + " ") else { return nil }
        return String(known.dropFirst(bundleVersion(app).count + 1))
    }
    private static func applyDirect(_ p: inout Profile, _ known: String) {
        if known.hasPrefix("before") { p.direct = .before; p.vte = known.hasSuffix("vte") }
        if known == "steps" { p.steps = true }
    }
    private static func findDirect(_ p: inout Profile, _ app: URL, _ contents: String) {
        guard p.gtk || p.selfDrawn else { return }
        if let known = knownDirect(app) { return applyDirect(&p, known) }
        noteDirect(&p, files: binaries(contents))
        var all = UserDefaults.standard.dictionary(forKey: directKey) ?? [:]
        if all.count > 200 { all = [:] }
        all[app.path] = bundleVersion(app) + " " + (p.direct == .before ? (p.vte ? "before vte" : "before") : p.steps ? "steps" : "-")
        UserDefaults.standard.set(all, forKey: directKey)
    }

    /// Có tiến trình con nào không: ứng dụng GTK nhúng VTE thì đó là shell của ô terminal.
    static func hasChildren(_ bundleID: String) -> Bool {
        guard let process = ProcessImages.front(bundleID) else { return true }
        return proc_listchildpids(process.pid, nil, 0) > 0 && {
            var pids = [pid_t](repeating: 0, count: 64)
            return proc_listchildpids(process.pid, &pids, Int32(pids.count * MemoryLayout<pid_t>.size)) > 0
        }()
    }

    /// Thư viện của các bộ có view tự vẽ chỉ gõ được bằng marked text: SDL (libSDL2-2.0.0.dylib, libSDL3.0.dylib, "SDL2" / "SDL3" trong
    /// framework), Tk (libtk8.6.dylib, libtcl9tk9.0.dylib, "Tk" trong framework), Wine (winemac.so, winemac.drv.so).
    private static func isSelfDrawn<S: StringProtocol>(_ name: S) -> Bool {
        ["SDL2", "SDL3", "Tk", "SDL2.framework", "SDL3.framework", "Tk.framework"].contains { name == $0 }
            || ["libSDL2", "libSDL3", "libtk8", "libtcl9tk", "winemac."].contains { name.hasPrefix($0) }
    }

    /// Các thư mục trong gói mà ứng dụng để thư viện dùng chung (gtk-mac-bundler: Resources/lib; PyInstaller cũ, Steam: MacOS).
    private static func libraryNames(_ contents: String) -> [String] {
        ["Frameworks/", "Resources/lib/", "MacOS/"].flatMap { (try? FileManager.default.contentsOfDirectory(atPath: contents + $0)) ?? [] }
    }

    private static func isGTK<S: StringProtocol>(_ name: S) -> Bool {
        ["libgtk-3", "libgdk-3", "libgtk-4", "libgtk-quartz-2", "libgdk-quartz-2"].contains { name.hasPrefix($0) }
    }

    /// Thư viện QtGui: file trong framework ("QtGui") hay thư viện rời (libQt5Gui.5.dylib, libQt6Gui.6.4.3.dylib).
    private static func isQtGui<S: StringProtocol>(_ name: S) -> Bool {
        name == "QtGui" || name.hasPrefix("libQt5Gui.") || name.hasPrefix("libQt6Gui.") || name.hasPrefix("libQt5Core.")
            || name.hasPrefix("libQt6Core.")
    }

    /// Bản Qt này bỏ qua vùng cần thay (trước 6.2). Không đọc được số hiệu bản: coi như bản mới.
    private static func ignoresRange(qt library: URL) -> Bool {
        guard let version = dylibVersion(library) else { return library.path.contains("/Versions/5") || library.lastPathComponent.hasPrefix("libQt5") }
        return version < (6, 2)
    }

    /// Số hiệu bản ghi trong thư viện (LC_ID_DYLIB, "current version"), của kiến trúc đầu tiên trong file.
    private static func dylibVersion(_ url: URL) -> (Int, Int)? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        func read(_ offset: UInt64, _ count: Int) -> Data? {
            guard (try? handle.seek(toOffset: offset)) != nil, let d = try? handle.read(upToCount: count), d.count == count else { return nil }
            return d
        }
        func word(_ d: Data, _ at: Int, big: Bool = false) -> UInt32? {
            guard at >= 0, at + 4 <= d.count else { return nil }
            let b = [UInt8](d[(d.startIndex + at)..<(d.startIndex + at + 4)])
            let v = b.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) }
            return big ? v.byteSwapped : v
        }
        guard let magic = read(0, 4) else { return nil }
        var base: UInt64 = 0
        if word(magic, 0, big: true) == 0xcafebabe, let fat = read(8, 20), let offset = word(fat, 8, big: true) {
            base = UInt64(offset)                       // file nhiều kiến trúc: lấy kiến trúc đầu
        }
        guard let header = read(base, 32), word(header, 0) == 0xfeedfacf, let count = word(header, 16),
              let size = word(header, 20), size < 1 << 20, let commands = read(base + 32, Int(size)) else { return nil }
        var at = 0
        for _ in 0..<min(count, 4096) {
            guard let command = word(commands, at), let length = word(commands, at + 4), length >= 8 else { return nil }
            if command == 0xd, let version = word(commands, at + 16) {      // LC_ID_DYLIB: tên, giờ dựng, current version
                return (Int(version >> 16), Int(version >> 8 & 0xff))
            }
            at += Int(length)
        }
        return nil
    }

    /// Qt trong thư mục thư viện của gói: framework (bản chính thức) hay thư viện rời (010 Editor, ứng dụng dựng bằng CMake / vcpkg).
    private static func bundledQt(_ frameworks: String) -> URL? {
        let fm = FileManager.default
        for name in ["QtGui", "QtCore"] where fm.fileExists(atPath: frameworks + name + ".framework") {
            return URL(fileURLWithPath: frameworks + name + ".framework/" + name)
        }
        let names = (try? fm.contentsOfDirectory(atPath: frameworks)) ?? []
        return names.first(where: isQtGui).map { URL(fileURLWithPath: frameworks + $0) }
    }

    /// Các cờ suy ra từ bộ công cụ đã nhận biết.
    private static func finish(_ p: inout Profile) {
        // Ứng dụng của một bộ khác chỉ mượn SDL (tay cầm, âm thanh): ô gõ là của bộ kia.
        if p.qt || p.gtk || p.winit || p.gecko || p.flutter || p.swiftTerm { p.selfDrawn = false }
        if p.gtk || p.winit {
            p.markedOnly = true
            p.combinedCommit = true
        }
        if p.gtk { p.trustMarked = true }
        if p.selfDrawn, p.steps { p.direct = .steps }
        if p.swiftTerm { p.direct = .inline }
        if p.winit {
            p.clearAfterCommit = true
            p.plainViaCommit = true
        }
        // xterm.dart: mỗi lần insertText là một lần cập nhật gửi lên Dart, ô chỉ đặt lại về rỗng sau đó (bất đồng bộ) — chốt từ
        // rồi để AppKit chèn dấu cách là hai lần cập nhật cùng gốc rỗng: shell nhận cả từ hai lần ("việtviệt").
        if p.flutterTerminal { p.combinedCommit = true }
    }

    /// Phần nhận biết chỉ cần xem file có trong gói không.
    private static func detectFiles(_ app: URL, bundleID: String) -> Profile {
        var p = Profile(bundleID: bundleID)
        let fm = FileManager.default
        let contents = app.path + "/Contents/"
        let frameworks = contents + "Frameworks/"
        if fm.fileExists(atPath: contents + "MacOS/XUL") { p.gecko = true }
        p.browser = opensWebLinks(app)
        if fm.fileExists(atPath: frameworks + "libvcllo.dylib") { p.markedOnly = true }
        if let qt = bundledQt(frameworks) {
            p.qt = true
            if ignoresRange(qt: qt) { p.markedOnly = true }
        }
        if fm.fileExists(atPath: frameworks + "FlutterMacOS.framework") { p.flutter = true }
        if fm.fileExists(atPath: frameworks + "SwiftTerm.framework") { p.swiftTerm = true }
        if fm.fileExists(atPath: frameworks + "Electron Framework.framework") {
            p.xterm = knownXterm(app, contents) ?? false
            p.vscode = fm.fileExists(atPath: contents + "Resources/app/out/vs")
        }
        noteLibraries(contents, &p)
        if let known = knownDirect(app) { applyDirect(&p, known) }
        finish(&p)
        return p
    }

    // MARK: xterm.js trong gói Electron

    /// Tên lớp CSS của textarea ẩn mà xterm.js nhận phím: có trong mã xterm.js dù đã gộp / rút gọn.
    private static let xtermMarker = "xterm-helper-textarea"
    /// Giới hạn đọc khi tìm nó (mã JavaScript của ứng dụng: file .asar và các file .js).
    private static let xtermScanBudget = 768 << 20
    /// Kết quả của lần tìm trước, theo đúng bản của ứng dụng: gói của nó có khi vài trăm MB, chỉ đọc một lần cho mỗi bản.
    private static let xtermKey = "xtermApps"

    private static func bundleVersion(_ app: URL) -> String {
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        return (info?["CFBundleShortVersionString"] as? String ?? "") + "/" + (info?["CFBundleVersion"] as? String ?? "")
    }

    /// Biết ngay, không phải đọc file nào của ứng dụng: họ VS Code để xterm.js nguyên thư mục trong gói, hay đã tìm ở lần trước.
    private static func knownXterm(_ app: URL, _ contents: String) -> Bool? {
        let fm = FileManager.default
        if ["@xterm/xterm", "xterm"].contains(where: { fm.fileExists(atPath: contents + "Resources/app/node_modules/" + $0) }) { return true }
        guard let known = UserDefaults.standard.dictionary(forKey: xtermKey)?[app.path] as? String else { return nil }
        let version = bundleVersion(app)
        return known == version + " có" ? true : known == version + " không" ? false : nil
    }

    private static func findXterm(_ app: URL, _ contents: String) -> Bool {
        if let known = knownXterm(app, contents) { return known }
        let found = hasXterm(resources: contents + "Resources")
        var all = UserDefaults.standard.dictionary(forKey: xtermKey) ?? [:]
        if all.count > 200 { all = [:] }
        all[app.path] = bundleVersion(app) + (found ? " có" : " không")
        UserDefaults.standard.set(all, forKey: xtermKey)
        return found
    }

    /// Tìm `xtermMarker` trong các file .asar / .js / .mjs / .cjs dưới Contents/Resources, tới khi thấy hoặc hết `xtermScanBudget`.
    private static func hasXterm(resources: String) -> Bool {
        guard let walker = FileManager.default.enumerator(at: URL(fileURLWithPath: resources),
                                                          includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                                                          options: [.skipsHiddenFiles]) else { return false }
        var budget = xtermScanBudget
        while let url = autoreleasepool(invoking: { walker.nextObject() as? URL }) {
            let ext = url.pathExtension.lowercased()
            if ext == "lproj" || ext == "app" || ext == "framework" {
                walker.skipDescendants()
                continue
            }
            guard ["asar", "js", "mjs", "cjs"].contains(ext),
                  let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true, let size = values.fileSize, size >= xtermMarker.utf8.count else { continue }
            if !search(url, for: [xtermMarker]).isEmpty { return true }
            budget -= size
            if budget <= 0 { return false }
        }
        return false
    }

    private static func noteLibraries(_ contents: String, _ p: inout Profile) {
        let names = libraryNames(contents)
        if names.contains(where: isGTK) { p.gtk = true }
        if names.contains(where: isSelfDrawn) { p.selfDrawn = true }
    }

    private static func detect(_ app: URL, bundleID: String) -> Profile {
        var p = Profile(bundleID: bundleID)
        guard let bundle = Bundle(url: app) else { return p }
        let fm = FileManager.default
        let contents = bundle.bundlePath + "/Contents/"
        let frameworks = contents + "Frameworks/"
        if fm.fileExists(atPath: contents + "MacOS/XUL") { p.gecko = true }
        p.browser = opensWebLinks(app)
        if fm.fileExists(atPath: frameworks + "libvcllo.dylib") { p.markedOnly = true }      // LibreOffice
        if let qt = bundledQt(frameworks) {
            p.qt = true
            if ignoresRange(qt: qt) { p.markedOnly = true }
        }
        if fm.fileExists(atPath: frameworks + "FlutterMacOS.framework") {
            p.flutter = true
            // Snapshot Dart (AOT) giữ tên gói; bản build --obfuscate thì không thấy (coi như không có terminal).
            p.flutterTerminal = !search(URL(fileURLWithPath: frameworks + "App.framework/App"), for: ["package:xterm/"]).isEmpty
        }
        noteLibraries(contents, &p)
        if fm.fileExists(atPath: frameworks + "Electron Framework.framework") {
            p.xterm = findXterm(app, contents)
            p.vscode = fm.fileExists(atPath: contents + "Resources/app/out/vs")
        }
        if fm.fileExists(atPath: frameworks + "SwiftTerm.framework") { p.swiftTerm = true }
        if let exe = bundle.executableURL {
            let found = search(exe, for: ["QNSView", "qt_version_tag_5", "libgtk-3.0", "libgdk-3.0", "libgtk-4.", "WinitView",
                                          "libgtk-quartz-2.", "_TtC9SwiftTerm12TerminalView",
                                          "SDLTranslatorResponder", "SDL3TranslatorResponder", "TKContentView"])
            if !p.qt, found.contains("QNSView") {
                p.qt = true
                if found.contains("qt_version_tag_5") { p.markedOnly = true }
            }
            if !found.isDisjoint(with: ["libgtk-3.0", "libgdk-3.0", "libgtk-4.", "libgtk-quartz-2."]) { p.gtk = true }
            if found.contains("WinitView") { p.winit = true }
            if found.contains("_TtC9SwiftTerm12TerminalView") { p.swiftTerm = true }
            if !found.isDisjoint(with: ["SDLTranslatorResponder", "SDL3TranslatorResponder", "TKContentView"]) { p.selfDrawn = true }
            // (SDL 3 nằm hẳn trong file chạy. Có giao diện dựng sẵn bằng nib / storyboard thì cửa sổ là của AppKit, SDL chỉ được mượn: Jump Desktop có hai khung nhận chữ riêng,
            // `BitmapView` và `MetalBitmapView`, bên cạnh SDL 3 — đọc file chạy của bản 10.15.46.)
            let nib = ["NSMainNibFile", "NSMainStoryboardFile"].contains { bundle.object(forInfoDictionaryKey: $0) != nil }
            if found.contains("SDL3TranslatorResponder"), !found.contains("SDLTranslatorResponder"), !found.contains("TKContentView"), !nib { p.steps = true }
        }
        findDirect(&p, app, contents)
        if bundleID == "org.gnu.Emacs", isEmacsNS(contents) { p.direct = .inlineBare }
        finish(&p)
        return p
    }

    /// Emacs bản NS (bản chính thức, emacsformacosx, Homebrew). Bản "mac port" có lớp nhận chữ khác, chèn nguyên cả ký tự xoá.
    private static func isEmacsNS(_ contents: String) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: contents + "MacOS")) ?? []
        let found = names.filter { $0.hasPrefix("Emacs") }.map { search(URL(fileURLWithPath: contents + "MacOS/" + $0), for: ["ns-working-text", "mac-ts-active-input-overlay"]) }
        return found.contains { $0.contains("ns-working-text") } && !found.contains { $0.contains("mac-ts-active-input-overlay") }
    }

    /// Tìm các chuỗi trong file, đọc theo từng khối 4 MB. Không map file vào bộ nhớ: file trên ổ ngoài bị ngắt, hay bị ghi đè
    /// lúc ứng dụng cập nhật, thì map sẽ làm bộ gõ chết vì SIGBUS; đọc thì chỉ ném lỗi.
    private static func search(_ url: URL, for needles: [String]) -> Set<String> {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        let patterns = needles.map { ($0, Array($0.utf8)) }
        let overlap = (patterns.map { $0.1.count }.max() ?? 1) - 1
        var found = Set<String>()
        var carry = Data()
        var more = true
        while more, found.count < patterns.count {
            // Mỗi khối là một đối tượng tự giải phóng của Foundation: không có vùng này thì cả file nằm lại trong bộ nhớ tới hết lần quét
            // (file chạy vài trăm MB là bộ gõ phình ra chừng đó).
            more = autoreleasepool {
                guard let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty else { return false }
                let data = carry + chunk
                data.withUnsafeBytes { raw in
                    guard let base = raw.baseAddress else { return }
                    for (name, bytes) in patterns where !found.contains(name) {
                        let hit = bytes.withUnsafeBytes { n in memmem(base, raw.count, n.baseAddress, n.count) != nil }
                        if hit { found.insert(name) }
                    }
                }
                carry = Data(data.suffix(overlap))      // chép riêng: phần cắt ra giữ cả khối 4 MB
                return true
            }
        }
        return found
    }
}
