import Cocoa
import InputMethodKit

// Việc cài đặt/đăng ký bộ gõ do GTV.app (Sources/GTVLauncher) đảm nhiệm.
let connectionName = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String
    ?? "com.gtv.inputmethod.GTV_Connection"
let server = IMKServer(name: connectionName, bundleIdentifier: Bundle.main.bundleIdentifier)

DebugLog.event("khởi động, phiên bản \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "?")")
_ = KeyPoster.shared.available          // ghi vào nhật ký: có quyền gửi phím (đường phím của ứng dụng winit) không
#if DEBUG
DebugLog.write("khởi động: trợ năng=\(AXIsProcessTrusted())")
#endif

let app = NSApplication.shared
app.setActivationPolicy(.accessory)   // không hiện trên Dock
StatusController.shared.start()
_ = Modes.shared
Updater.shared.start()
Settings.refreshLoginItemStatus()
JavaHelper.installJar()
withExtendedLifetime(server) {
    app.run()
}
