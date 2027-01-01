// Ứng dụng thử: một WKWebView trỏ tới trang thử (cùng kiểu với các ứng dụng nhúng xterm.js trong WebKit). Chạy: GTVThuWebKit <url> [thư mục]
// Có thư mục thì nó mở một cổng điều khiển ở 127.0.0.1 (số cổng ghi vào <thư mục>/wk.port), mỗi dòng một lệnh JSON: {"go": url} hay {"js": biểu thức}; trả lời một dòng {"v": …} hay {"e": lỗi}.
// WKWebView không có cổng gỡ lỗi như Chromium, Gecko; nhờ vậy mới gõ và đọc lại được trên trang web thật. `window.__gtvX`, `__gtvY`: góc trên trái của trang trên màn hình.
import AppKit
import Network
import WebKit
final class D: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    var w: NSWindow!, v: WKWebView!, door: NWListener?
    func applicationDidFinishLaunching(_: Notification) {
        let c = WKWebViewConfiguration(); c.websiteDataStore = .nonPersistent()
        let args = Array(CommandLine.arguments.dropFirst()), wide = args.count > 1
        w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: wide ? 1200 : 900, height: wide ? 760 : 620), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        let o = w.contentRect(forFrameRect: w.frame), top = NSScreen.screens[0].frame.maxY
        if wide { c.userContentController.addUserScript(WKUserScript(source: "window.__gtvX = \(o.minX); window.__gtvY = \(top - o.maxY)", injectionTime: .atDocumentStart, forMainFrameOnly: true)) }
        v = WKWebView(frame: NSRect(origin: .zero, size: o.size), configuration: c)
        if wide { v.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Safari/605.1.15" }
        v.uiDelegate = self
        w.title = "GTV thử WebKit"; w.contentView = v; w.makeKeyAndOrderFront(nil); w.makeFirstResponder(v)
        let m = NSMenu(), i = NSMenuItem(), e = NSMenu(title: "Edit"); m.addItem(i); i.submenu = e
        for (t, s, k) in [("Select All", "selectAll:", "a"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Undo", "undo:", "z")] { e.addItem(withTitle: t, action: Selector((s)), keyEquivalent: k) }
        NSApp.mainMenu = m
        if let u = args.first(where: { $0.hasPrefix("http") }).flatMap(URL.init(string:)) { v.load(URLRequest(url: u)) }
        NSApp.activate(ignoringOtherApps: true)
        if wide { open(URL(fileURLWithPath: args[1]).appendingPathComponent("wk.port")) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
    // ("Rời trang?": luôn rời; hộp thoại khác của trang thì đóng.)
    func webView(_: WKWebView, runJavaScriptAlertPanelWithMessage _: String, initiatedByFrame _: WKFrameInfo, completionHandler: @escaping () -> Void) { completionHandler() }
    func webView(_: WKWebView, runJavaScriptConfirmPanelWithMessage _: String, initiatedByFrame _: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) { completionHandler(false) }

    private func open(_ note: URL) {
        let p = NWParameters.tcp; p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        guard let l = try? NWListener(using: p) else { return }
        door = l
        l.stateUpdateHandler = { s in if case .ready = s, let port = l.port { try? "\(port.rawValue)".write(to: note, atomically: true, encoding: .utf8) } }
        l.newConnectionHandler = { [weak self] k in k.start(queue: .main); self?.hear(k, Data()) }
        l.start(queue: .main)
    }
    private func hear(_ k: NWConnection, _ had: Data) {
        k.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] d, _, done, err in
            guard let self, err == nil, let d else { return }
            var all = had + d
            while let n = all.firstIndex(of: 10) {
                let line = Data(all[all.startIndex..<n]); all = Data(all[all.index(after: n)...])
                self.obey(k, line)
            }
            if !done { self.hear(k, all) }
        }
    }
    private func obey(_ k: NWConnection, _ line: Data) {
        func say(_ r: [String: Any]) {
            let d = (try? JSONSerialization.data(withJSONObject: r)) ?? Data("{\"e\":\"json\"}".utf8)
            k.send(content: d + Data([10]), completion: .contentProcessed { _ in })
        }
        guard let c = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { return say(["e": "lệnh"]) }
        if let u = (c["go"] as? String).flatMap(URL.init(string:)) { v.load(URLRequest(url: u)); return say(["v": true]) }
        guard let js = c["js"] as? String else { return say(["e": "lệnh"]) }
        v.evaluateJavaScript("JSON.stringify(\(js))") { r, e in say(e.map { ["e": "\($0)"] } ?? ["v": r ?? NSNull()]) }
    }
}
let app = NSApplication.shared, d = D(); app.delegate = d; app.setActivationPolicy(.regular); app.run()
