// Ứng dụng thử: một WKWebView trỏ tới trang thử (cùng kiểu với các ứng dụng nhúng xterm.js trong WebKit). Chạy: GTVThuWebKit <url>
import AppKit
import WebKit
final class D: NSObject, NSApplicationDelegate, WKNavigationDelegate {
    var w: NSWindow!, v: WKWebView!
    func applicationDidFinishLaunching(_: Notification) {
        let c = WKWebViewConfiguration(); c.websiteDataStore = .nonPersistent()
        v = WKWebView(frame: NSRect(x: 0, y: 0, width: 900, height: 620), configuration: c)
        w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 900, height: 620), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = "GTV thử WebKit"; w.contentView = v; w.makeKeyAndOrderFront(nil); w.makeFirstResponder(v)
        let m = NSMenu(), i = NSMenuItem(), e = NSMenu(title: "Edit"); m.addItem(i); i.submenu = e
        for (t, s, k) in [("Select All", "selectAll:", "a"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Undo", "undo:", "z")] { e.addItem(withTitle: t, action: Selector((s)), keyEquivalent: k) }
        NSApp.mainMenu = m
        if let u = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("http") }).flatMap(URL.init(string:)) { v.load(URLRequest(url: u)) }
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
}
let app = NSApplication.shared, d = D(); app.delegate = d; app.setActivationPolicy(.regular); app.run()
