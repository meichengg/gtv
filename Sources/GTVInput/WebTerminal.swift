import AppKit

/// Nhận ra ô web là terminal xterm.js trong một ứng dụng Electron (`AppToolkit.Profile.xterm`), cho `TextClient.webTerminal`.
/// Terminal ở đó là một textarea ẩn: chữ gõ vào không nằm lại trong ô mà đi thẳng xuống shell, nên thay chữ như ô web thì
/// shell nhận thêm chữ mới mà không xoá chữ cũ ("dđaẳng" — Orca 1.4.283, người dùng báo 2026-11-30).
///
/// Hai kiểu terminal, đo ở IME Lab trên ứng dụng thật (46366540560, 46370929074):
/// - xterm.js nguyên bản (VS Code, Cursor…): textarea ẩn hẳn — trang không có hình chữ nhật con trỏ nào cho nó, ô trả về
///   hình chữ nhật "không có" đặt ở góc trên trái của vùng web (287 / 287 lần hỏi; ô thường: 0 trong hơn 10 000 lần). Xem
///   `caretMissing`.
/// - Lớp nhận chữ riêng của Orca: textarea nằm ngay con trỏ terminal (có hình chữ nhật thật, cho cửa sổ gợi ý của bộ gõ
///   Trung / Nhật), mỗi lần nhận chữ xong là bị xoá trắng. Bộ đệm của Chromium vì thế luôn chỉ cho thấy ĐÚNG lần nhận gần
///   nhất (một ký tự vừa gõ, hay chuỗi bộ gõ vừa đưa), không bao giờ dài thêm. Xem `ForwardingTerminalWatch` (VietEngine).
enum WebTerminal {
    /// Hình chữ nhật con trỏ ô trả về là hình "không có": rộng 1, cao 12 (kích thước InputMethodKit đặt cho hình rỗng), đặt
    /// đúng mép trái và ngay mép trên một cửa sổ của ứng dụng (vùng web của ứng dụng Electron bắt đầu ở đó; cửa sổ có thanh
    /// tiêu đề thì thấp hơn một chút). Con trỏ thật không nằm ở đó: ô nào cũng có lề, và dòng đầu của nó ở dưới mép vùng web.
    static func caretMissing(_ rect: NSRect, pid: pid_t) -> Bool {
        guard rect.size.width == 1, rect.size.height == 12, rect.origin.x.isFinite, rect.origin.y.isFinite else { return false }
        guard let screen = NSScreen.screens.first?.frame.height else { return false }
        return windows(of: pid).contains { w in
            // Khung cửa sổ theo toạ độ CoreGraphics (gốc trên trái); hình chữ nhật của ô theo toạ độ Cocoa (gốc dưới trái).
            let top = screen - w.minY
            return abs(rect.minX - w.minX) <= 1 && rect.minY <= top + 1 && rect.minY >= top - 64
        }
    }

    private static var cached: (pid: pid_t, at: TimeInterval, frames: [CGRect])?

    /// Khung các cửa sổ thường đang hiện của tiến trình `pid` (không cần quyền gì: chỉ hỏi vị trí, không hỏi nội dung).
    private static func windows(of pid: pid_t) -> [CGRect] {
        let now = ProcessInfo.processInfo.systemUptime
        if let c = cached, c.pid == pid, now - c.at < 1 { return c.frames }
        var frames: [CGRect] = []
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        if let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] {
            for w in list {
                guard (w[kCGWindowOwnerPID as String] as? Int).map({ pid_t($0) }) == pid,
                      (w[kCGWindowLayer as String] as? Int) == 0,
                      let b = w[kCGWindowBounds as String] as? [String: Any],
                      let r = CGRect(dictionaryRepresentation: b as CFDictionary) else { continue }
                frames.append(r)
            }
        }
        cached = (pid, now, frames)
        return frames
    }
}
