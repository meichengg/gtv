import AppKit
import Darwin

/// Chương trình nào đang nhận chữ ở terminal người dùng đang gõ: con cháu của mọi tiến trình nằm trong gói ứng dụng (Tern chạy shell dưới một tiến trình nền riêng, `tern daemon`), ở terminal
/// vừa ĐỌC một phím. Chương trình tự soạn dòng đọc từng phím ngay lúc nó tới; chương trình đọc cả dòng một thì tới ⏎ mới đọc, và terminal nào chỉ đang in ra thì không đọc gì.
enum ProcessTree {
    struct Terminal: Equatable {
        /// Tên các chương trình đang chạy ở đó, và của (các) chương trình đang giữ bàn phím.
        var programs: Set<String> = [], front: Set<String> = []
        /// Chương trình đọc cả dòng một (`cat`, `read`…): nhân của hệ điều hành tự xử lý ⌫, không phải chương trình.
        var wholeLines = true
    }

    private static let shells: Set<String> = ["zsh", "bash", "fish", "sh", "dash", "ksh", "tcsh", "csh", "nu", "elvish", "xonsh", "pwsh"]
    /// Nối tới một nơi khác: ở đó đang chạy gì thì không biết.
    private static let remote: Set<String> = ["ssh", "mosh-client", "et", "telnet", "tmux", "screen", "zellij", "abduco", "dtach", "docker", "podman", "nerdctl", "kubectl", "k9s", "limactl", "colima", "orb",
                                              "orbctl", "vagrant", "multipass", "sudo", "su", "script", "expect"]
    /// Chữ gõ vào có thể là LỆNH (vim ở chế độ lệnh).
    private static let modal: Set<String> = ["vim", "nvim", "vi", "view", "vimdiff", "ex", "gvim", "neovim", "hx", "helix", "kak", "emacs", "emacsclient"]
    /// Các chương trình đã đo: ⌫ xoá cả cụm chữ (chữ kèm ký tự không bề rộng bám vào nó), hay nếu không thì con trỏ trên màn hình cho thấy như vậy.
    private static let lineEditors: Set<String> = ["zsh", "bash", "fish", "claude", "vim", "nvim", "vi", "view", "vimdiff"]
    private static var known: (bundleID: String, since: Double, terminal: Terminal?)?

    /// Chắc chắn chữ vừa gõ không phải một lệnh: ở đó chỉ có shell và chương trình thường.
    static func typesPlainText(_ bundleID: String, since: Double) -> Bool {
        guard let t = active(bundleID, since) else { return false }
        return !t.programs.isDisjoint(with: shells) && t.programs.isDisjoint(with: remote.union(modal))
    }
    /// Chắc chắn chương trình đang giữ bàn phím ở đó là một trong `lineEditors`, đang tự soạn dòng: con trỏ trên màn hình nói đúng dòng còn gì. Chương trình đọc cả dòng một (nhân tự xử lý ⌫), hay
    /// tự đọc từng phím mà xoá kiểu thô sơ, thì lùi con trỏ một ô cho mỗi mã chữ bị xoá, kể cả ký tự không bề rộng: màn hình đúng mà dòng sai (IME Lab 51962070927, 51966434762).
    static func editsItsLine(_ bundleID: String, since: Double) -> Bool {
        guard let t = active(bundleID, since) else { return false }
        return !t.wholeLines && !t.front.isEmpty && t.front.isSubset(of: lineEditors) && t.programs.isDisjoint(with: remote)
    }

    /// `since`: lúc phím vừa rồi được bấm (giờ máy chạy). Chỉ hỏi khi cần: một lần đọc danh sách tiến trình, chừng mười mili giây; nhớ kết quả cho đúng phím ấy.
    private static func active(_ bundleID: String, _ since: Double) -> Terminal? {
        if let known, known.bundleID == bundleID, known.since == since { return known.terminal }
        let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).flatMap {
            look(under: $0.resolvingSymlinksInPath().path + "/", within: ProcessInfo.processInfo.systemUptime - since + 0.03)
        }
        known = (bundleID, since, terminal)
        return terminal
    }

    /// `folder`: thư mục chứa file chạy của các tiến trình gốc. nil: không terminal nào ở đó đọc phím nào trong `limit` giây vừa rồi.
    static func look(under folder: String, within limit: Double) -> Terminal? {
        var pids = [pid_t](repeating: 0, count: 8192)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        guard count > 0 else { return nil }
        var children: [pid_t: [pid_t]] = [:], facts: [pid_t: (name: String, tty: UInt32, front: Bool)] = [:], roots: [pid_t] = []
        var path = [CChar](repeating: 0, count: Int(4 * MAXPATHLEN))
        for pid in pids.prefix(count) where pid > 0 {
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { continue }
            children[pid_t(info.pbi_ppid), default: []].append(pid)
            facts[pid] = (withUnsafeBytes(of: info.pbi_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }, info.e_tdev, info.e_tpgid != 0 && info.e_tpgid == info.pbi_pgid)
            if proc_pidpath(pid, &path, UInt32(path.count)) > 0, String(cString: path).hasPrefix(folder) { roots.append(pid) }
        }
        var programs: [UInt32: Set<String>] = [:], front: [UInt32: Set<String>] = [:], seen = Set(roots), queue = roots
        while let pid = queue.popLast() {
            for child in children[pid] ?? [] where seen.insert(child).inserted {
                queue.append(child)
                guard let fact = facts[child], fact.tty != 0, fact.tty != UInt32.max else { continue }
                let name = fact.name.hasPrefix("-") ? String(fact.name.dropFirst()) : fact.name
                programs[fact.tty, default: []].insert(name)
                if fact.front { front[fact.tty, default: []].insert(name) }
            }
        }
        var best: (at: Double, tty: UInt32, path: String)?
        for tty in programs.keys {
            guard let name = devname(dev_t(bitPattern: tty), S_IFCHR) else { continue }
            let device = "/dev/" + String(cString: name)
            var s = stat()
            guard stat(device, &s) == 0 else { continue }
            let at = Double(s.st_atimespec.tv_sec) + Double(s.st_atimespec.tv_nsec) / 1e9
            if best == nil || at > best!.at { best = (at, tty, device) }
        }
        guard let best, Date().timeIntervalSince1970 - best.at < limit else { return nil }
        var terminal = Terminal(programs: programs[best.tty] ?? [], front: front[best.tty] ?? [])
        let fd = open(best.path, O_RDONLY | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { return terminal }
        defer { close(fd) }
        var t = termios()
        if tcgetattr(fd, &t) == 0 { terminal.wholeLines = t.c_lflag & tcflag_t(ICANON) != 0 }
        return terminal
    }
}
