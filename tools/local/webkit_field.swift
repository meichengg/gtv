// webkit_field <url> <thư mục hồ sơ> — một cửa sổ WKWebView (cùng nhân WebKit với Safari, Dorion và mọi ứng dụng Tauri trên máy này), không lưu gì. Safari của
// người dùng không bao giờ bị đụng tới; `thu.py webkit …` dựng và mở nó.
import AppKit
import WebKit

final class Field: NSObject, NSApplicationDelegate, WKNavigationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ note: Notification) {
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(NSMenuItem(title: title, action: Selector((action)), keyEquivalent: key))
        }
        let bar = NSMenu(), holder = NSMenuItem()
        bar.addItem(NSMenuItem())
        holder.submenu = edit
        bar.addItem(holder)
        NSApp.mainMenu = bar
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .nonPersistent()
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 980, height: 620), configuration: setup)
        page.navigationDelegate = self
        let window = NSWindow(contentRect: page.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "GTV Lab WebKit"
        window.contentView = page
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(page)
        self.window = window
        if let url = URL(string: CommandLine.arguments[1]) { page.load(URLRequest(url: url)) }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
}

let field = Field()
NSApplication.shared.delegate = field
NSApplication.shared.setActivationPolicy(.regular)
NSApplication.shared.run()
