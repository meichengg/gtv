import AppKit

/// Nhận biết bộ công cụ giao diện của ứng dụng để chọn cách gõ hợp (một lần cho mỗi ứng dụng, ở luồng nền):
/// - Qt (Telegram Desktop, OBS…): cách thay riêng khi chuỗi thay vào trùng phím vừa bấm (xem `Session.replace`).
/// - Qt trước 6.2 (VLC 3, KeePassXC, VirtualBox 6, ứng dụng PyQt5…): ô luôn báo con trỏ ở 0 và bỏ qua vùng cần thay
///   (qnsview_complextext.mm: `Q_UNUSED(replacementRange)` tới hết 6.1) — chỉ gõ được bằng marked text.
/// - LibreOffice (VCL): con trỏ luôn báo ở 0 — marked text.
/// - Emacs (bản NS) và MacVim: bỏ qua vùng cần thay — marked text.
/// - GTK 2 / 3 / 4 (GIMP, CherryTree, Inkscape 1.x…, gdk/quartz): con trỏ giả, chỉ dùng độ dài vùng thay, mỗi phím chỉ giữ lần chèn
///   chữ cuối cùng — marked text, chữ chốt từ gửi cùng phím kết thúc từ (`combinedCommit`).
/// - winit (egui/eframe, iced, Alacritty…): bỏ chữ chèn khi không có marked text, nuốt phím ngay sau lần chốt — marked text,
///   `combinedCommit`, gỡ marked text sau mỗi lần chốt. View báo vùng chọn là {NSNotFound, 0}, và InputMethodKit trả lời
///   `markedRange` của nó là {NSNotFound, độ dài} khi đang có marked text (đo ở RustCord 0.4.45 — winit 0.30.13, egui 0.29.1 —
///   IME Lab 47781253010): bộ gõ không đọc được "ô còn marked text không", nên không suy "ô đã tự chốt" từ câu trả lời đó.
/// - SwiftTerm (Iruka, ứng dụng SSH / agent nhúng terminal): view terminal bỏ qua vùng thay, con trỏ là chỉ số ô màn hình —
///   marked text nếu không phải terminal đã kiểm chứng (bản mới khai báo thuộc tính như ô văn bản: xem `swiftTermView`).
/// - Flutter: ô văn bản thay đúng vùng, con trỏ thật (FlutterTextInputPlugin là NSTextView) nhưng không khai báo thuộc tính
///   marked text nào — không gõ từ đầu ở ô trống bằng marked text (flutter#194199); terminal xterm.dart thì có.
/// - Electron có terminal xterm.js (Orca, VS Code, Cursor, Hyper, Tabby…): terminal là một ô web (textarea ẩn của xterm.js)
///   không giữ chữ đã gõ — chữ đi thẳng xuống shell; thay chữ như ô web thì shell nhận thêm chữ mới mà không xoá chữ cũ
///   ("dđ"). Không nhận ra được từ gói ứng dụng, cũng không từ dấu hiệu "ô không có con trỏ trên màn hình" (ô chat thường
///   của ZCode cũng vậy): chỉ Orca, nơi trang báo từng lần nhận, được gõ kiểu terminal — theo mã ứng dụng, ở
///   `InputController` (`ClientAdapter.xtermForwards`).
/// Đọc mã nguồn từng bộ (IME toolkit audit 2026-11-05).
///
/// Dấu hiệu: framework / thư viện trong gói, hoặc chuỗi trong file chạy (Qt liên kết tĩnh như Telegram: tên lớp "QNSView";
/// Qt 5: "qt_version_tag_5"; GTK: đường dẫn thư viện; winit: lớp "WinitView"; SwiftTerm: "_TtC9SwiftTerm12TerminalView").
/// Chương trình không có gói (GTK / Qt cài bằng Homebrew) và chương trình Python (mọi giao diện chung một mã "Python"): xem
/// thư viện nào đã được nạp vào chính tiến trình (`scanProcess`).
/// Trong lúc chưa có kết quả thì coi như ứng dụng thường.
enum AppToolkit {
    struct Profile: Equatable, Sendable, CustomStringConvertible {
        var qt = false
        /// Chỉ gõ được bằng marked text (gạch chân).
        var markedOnly = false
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
        /// Claude, Zalo, Discord…) và Thunderbird thì không. Chỉ ở trình duyệt ô web mới được theo dõi xem có NUỐT phím không
        /// (terminal vẽ trong trang — `SwallowedKeysWatch`, `GeckoSwallowWatch`).
        var browser = false

        var description: String {
            "qt=\(qt) gtk=\(gtk) winit=\(winit) gecko=\(gecko) browser=\(browser) markedOnly=\(markedOnly) combined=\(combinedCommit) flutter=\(flutter)/\(flutterTerminal) swiftTerm=\(swiftTerm)"
        }
    }

    private static var cache: [String: Profile] = [:]
    private static var pending: Set<String> = []
    /// Người dùng đang chờ gõ vào ứng dụng vừa mở: quét ở mức ưu tiên của thao tác người dùng (mức `.utility` có thể bị hệ
    /// thống hoãn cả giây lúc máy bận — từ đầu tiên đi nhầm đường "ứng dụng thường").
    private static let queue = DispatchQueue(label: "gtv.app-toolkit", qos: .userInitiated)

    /// Ứng dụng bỏ qua vùng cần thay, biết qua bundle ID.
    private static let markedBundleIDs: Set<String> = ["org.gnu.Emacs", "org.vim.MacVim"]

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
            let p = Profile(markedOnly: markedBundleIDs.contains(bundleID))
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
        let hit = ProcessImages.first(pid) { path in
            let name = path[(path.lastIndex(of: "/").map(path.index(after:)) ?? path.startIndex)...]
            return isGTK(name) || isQtGui(name)
        }
        guard let hit else { return p }
        if isGTK(hit[(hit.lastIndex(of: "/").map(hit.index(after:)) ?? hit.startIndex)...]) {
            p.gtk = true
        } else {
            p.qt = true
            p.markedOnly = ignoresRange(qt: URL(fileURLWithPath: hit))
        }
        finish(&p)
        return p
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
        if p.gtk || p.winit {
            p.markedOnly = true
            p.combinedCommit = true
        }
        if p.gtk { p.trustMarked = true }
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
        var p = Profile(markedOnly: markedBundleIDs.contains(bundleID))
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
        for dir in [frameworks, contents + "Resources/lib/"] {
            let names = (try? fm.contentsOfDirectory(atPath: dir)) ?? []
            if names.contains(where: isGTK) { p.gtk = true }
        }
        finish(&p)
        return p
    }

    private static func detect(_ app: URL, bundleID: String) -> Profile {
        var p = Profile(markedOnly: markedBundleIDs.contains(bundleID))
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
        // GTK đóng gói bằng gtk-mac-bundler để thư viện ở Contents/Resources/lib.
        for dir in [frameworks, contents + "Resources/lib/"] {
            let names = (try? fm.contentsOfDirectory(atPath: dir)) ?? []
            if names.contains(where: isGTK) { p.gtk = true }
        }
        if fm.fileExists(atPath: frameworks + "SwiftTerm.framework") { p.swiftTerm = true }
        if let exe = bundle.executableURL {
            let found = search(exe, for: ["QNSView", "qt_version_tag_5", "libgtk-3.0", "libgdk-3.0", "libgtk-4.", "WinitView",
                                          "libgtk-quartz-2.", "_TtC9SwiftTerm12TerminalView"])
            if !p.qt, found.contains("QNSView") {
                p.qt = true
                if found.contains("qt_version_tag_5") { p.markedOnly = true }
            }
            if !found.isDisjoint(with: ["libgtk-3.0", "libgdk-3.0", "libgtk-4.", "libgtk-quartz-2."]) { p.gtk = true }
            if found.contains("WinitView") { p.winit = true }
            if found.contains("_TtC9SwiftTerm12TerminalView") { p.swiftTerm = true }
        }
        finish(&p)
        return p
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
        while found.count < patterns.count {
            guard let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty else { break }
            let data = carry + chunk
            data.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                for (name, bytes) in patterns where !found.contains(name) {
                    let hit = bytes.withUnsafeBytes { n in memmem(base, raw.count, n.baseAddress, n.count) != nil }
                    if hit { found.insert(name) }
                }
            }
            carry = data.suffix(overlap)
        }
        return found
    }
}
