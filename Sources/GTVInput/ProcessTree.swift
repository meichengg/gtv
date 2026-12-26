import AppKit
import Darwin

/// Các chương trình đang chạy trong terminal của một ứng dụng: con cháu của mọi tiến trình nằm trong gói của nó. (Tern chạy shell dưới một tiến trình nền riêng, `tern daemon`.)
enum ProcessTree {
    private static let shells: Set<String> = ["zsh", "bash", "fish", "sh", "dash", "ksh", "tcsh", "csh", "nu", "elvish", "xonsh", "pwsh"]
    /// Ở các chương trình này chữ gõ vào có thể là LỆNH (vim ở chế độ lệnh), hay chúng nối tới nơi có thể đang chạy một chương trình như vậy.
    private static let modal: Set<String> = [
        "vim", "nvim", "vi", "view", "vimdiff", "ex", "gvim", "neovim", "hx", "helix", "kak", "emacs", "emacsclient",
        "ssh", "mosh-client", "et", "telnet", "tmux", "screen", "zellij", "abduco", "dtach", "docker", "podman", "nerdctl", "kubectl", "k9s", "limactl", "colima", "orb", "orbctl", "vagrant", "multipass",
    ]
    private static var known: (bundleID: String, at: Double, plain: Bool)?

    /// Chắc chắn không chương trình nào như thế đang chạy ở đó: thấy được shell của ứng dụng, và trong con cháu của nó không có cái nào. Chỉ hỏi khi cần (một lần đọc danh sách
    /// tiến trình, vài mili giây), nhớ kết quả một giây.
    static func onlyPlainPrograms(_ bundleID: String) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        if let known, known.bundleID == bundleID, now - known.at < 1 { return known.plain }
        let names = programs(bundleID)
        let plain = !names.isDisjoint(with: shells) && names.isDisjoint(with: modal)
        known = (bundleID, now, plain)
        return plain
    }

    static func programs(_ bundleID: String) -> Set<String> {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.resolvingSymlinksInPath().path else { return [] }
        var pids = [pid_t](repeating: 0, count: 8192)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        guard count > 0 else { return [] }
        var children: [pid_t: [pid_t]] = [:], names: [pid_t: String] = [:], roots: [pid_t] = []
        var path = [CChar](repeating: 0, count: Int(4 * MAXPATHLEN))
        for pid in pids.prefix(count) where pid > 0 {
            var info = proc_bsdshortinfo()
            let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size, info.pbsi_uid == getuid() || info.pbsi_ppid > 1 else { continue }
            children[pid_t(info.pbsi_ppid), default: []].append(pid)
            names[pid] = withUnsafeBytes(of: info.pbsi_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            if proc_pidpath(pid, &path, UInt32(path.count)) > 0, String(cString: path).hasPrefix(app + "/") { roots.append(pid) }
        }
        var out = Set<String>(), seen = Set(roots), queue = roots
        while let pid = queue.popLast() {
            for child in children[pid] ?? [] where seen.insert(child).inserted {
                queue.append(child)
                if let name = names[child] { out.insert(name.hasPrefix("-") ? String(name.dropFirst()) : name) }
            }
        }
        return out
    }
}
