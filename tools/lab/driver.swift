// Gõ phím giả (như bàn phím thật, qua HID) vào ứng dụng đang ở trước. Chỉ dùng trong IME Lab (máy ảo CI).
//   driver <bundleID mong đợi> <ms giữa 2 phím> <chuỗi>
// Phím đặc biệt: {BS} {RET} {TAB} {ESC} {LEFT} {RIGHT} {UP} {DOWN} {CA} {CE} {CU} {CX} {CQ}=Ctrl+\ {CMDN} {OPTBS} {CMDBS} {CTRLBT}=Ctrl+`
// Lệnh: {WAIT<ms>}  {IS:vi} {IS:en} {IS:abc} (chọn input source)  {MS:<ms>} (đổi khoảng cách giữa 2 phím)
//       {TAPCMD} (nhấn-nhả ⌘ một mình: bắt đầu một ⌘Tab)  {CMDTAB:SHIFT} (giữ ⌘, bấm Tab, chạm ⇧, rồi nhả ⌘ — chuyển ứng dụng
//       rồi lùi một bước)  {CMDTAB} (giữ ⌘, bấm Tab, nhả ⌘)  {SWITCHBACK} (như CMDTAB:SHIFT ở bảng chuyển ứng dụng nuốt phím Tab)
//       {CMDSHIFT:<phím>} (phím tắt của ứng dụng: giữ ⌘, ⇧, bấm phím, nhả hết — như bàn phím thật, đủ mọi lần đổi phím bổ trợ)
//       {TOGGLE} (nhấn-nhả ⌘⇧)  {TOGGLE:<ms>} (như trên, giữ đủ hai phím bấy lâu)  {TAPCTRL} (nhấn-nhả ⌃: người dùng đổi bộ gõ, như ⌃Space)  {TAPSHIFT} (nhấn-nhả ⇧: không phải thao tác chọn bộ gõ)
//       {BUSYFRONT} (ứng dụng phía trước treo 1,2 giây: phím bấm lúc đó không tới bộ gõ)
//       {SECURE:on} {SECURE:off} (bật/tắt secure input như ô mật khẩu; tự tắt khi driver thoát)
//       {CLICK:x,y} (click chuột trái tại điểm màn hình, gốc trên-trái)  {MODLEAD:<ms>} (⌘ / ⌃ / ⌥ nhấn trước phím bao lâu;
//       mặc định 4 ms — người thật nhấn trước vài chục ms)  {MODTAIL:<ms>} (⌘ / ⌃ / ⌥ còn giữ bao lâu sau khi nhả phím;
//       mặc định 0 — người thật nhả phím bổ trợ sau phím cả trăm ms)
//       {IMESTALL:<ms>} (dừng tiến trình bộ gõ GTV bấy lâu rồi cho chạy tiếp: hệ thống làm bộ gõ khựng giữa hai phím)
// Dừng ngay (mã 3) nếu ứng dụng phía trước không phải <bundleID> ("-" = không kiểm tra).
import Carbon
import Cocoa

let args = CommandLine.arguments
guard args.count >= 4 else { print("usage: driver <bundleID|-> <ms> <keys>"); exit(2) }
let expected = args[1]
var delay = useconds_t((Int(args[2]) ?? 50) * 1000)

let keys: [Character: (CGKeyCode, Bool)] = {
    var m: [Character: (CGKeyCode, Bool)] = [:]
    let plain: [(String, CGKeyCode)] = [
        ("a", 0), ("s", 1), ("d", 2), ("f", 3), ("h", 4), ("g", 5), ("z", 6), ("x", 7), ("c", 8), ("v", 9),
        ("b", 11), ("q", 12), ("w", 13), ("e", 14), ("r", 15), ("y", 16), ("t", 17), ("1", 18), ("2", 19),
        ("3", 20), ("4", 21), ("6", 22), ("5", 23), ("=", 24), ("9", 25), ("7", 26), ("-", 27), ("8", 28),
        ("0", 29), ("]", 30), ("o", 31), ("u", 32), ("[", 33), ("i", 34), ("p", 35), ("l", 37), ("j", 38),
        ("'", 39), ("k", 40), (";", 41), ("\\", 42), (",", 43), ("/", 44), ("n", 45), ("m", 46), (".", 47),
        (" ", 49), ("`", 50),
    ]
    for (s, k) in plain { m[Character(s)] = (k, false) }
    for (s, k) in plain where s.first!.isLetter { m[Character(s.uppercased())] = (k, true) }
    let shifted: [(String, CGKeyCode)] = [
        ("!", 18), ("@", 19), ("#", 20), ("$", 21), ("%", 23), ("^", 22), ("&", 26), ("*", 28), ("(", 25),
        (")", 29), ("_", 27), ("+", 24), ("{", 33), ("}", 30), ("|", 42), (":", 41), ("\"", 39), ("<", 43),
        (">", 47), ("?", 44), ("~", 50),
    ]
    for (s, k) in shifted { m[Character(s)] = (k, true) }
    return m
}()

let special: [String: (CGKeyCode, CGEventFlags, String?)] = [
    "BS": (51, [], "\u{7f}"), "RET": (36, [], "\r"), "TAB": (48, [], "\t"), "ESC": (53, [], "\u{1b}"),
    "LEFT": (123, [], nil), "RIGHT": (124, [], nil), "DOWN": (125, [], nil), "UP": (126, [], nil),
    "CA": (0, .maskControl, "\u{01}"), "CE": (14, .maskControl, "\u{05}"), "CU": (32, .maskControl, "\u{15}"), "CW": (13, .maskControl, "\u{17}"),
    "CX": (7, .maskControl, "\u{18}"), "CQ": (42, .maskControl, "\u{1c}"), "CMDN": (45, .maskCommand, "n"),
    "CMDT": (17, .maskCommand, "t"), "CMDF": (3, .maskCommand, "f"), "CMDV": (9, .maskCommand, "v"), "CMDA": (0, .maskCommand, "a"), "CMDB": (11, .maskCommand, "b"), "CMDSP": (35, [.maskCommand, .maskShift], "P"),
    // ⌥⌫: xoá cả từ trước con trỏ (ô văn bản Cocoa, Swing).
    "OPTBS": (51, .maskAlternate, "\u{7f}"),
    // ⌘⌫: xoá từ đầu dòng tới con trỏ.
    "CMDBS": (51, .maskCommand, "\u{7f}"),
    // ⌃`: bật / tắt terminal tích hợp của VS Code.
    "CTRLBT": (50, .maskControl, "`"),
    // ⌘⌥A: bật / đưa focus vào terminal nổi của Orca.
    "CMDOPTA": (0, [.maskCommand, .maskAlternate], nil),
    // ⌘⇧M: ghi chú Markdown mới trong bảng nổi của Orca.
    "CMDSHIFTM": (46, [.maskCommand, .maskShift], "M"),
    // Dời con trỏ theo từ / về hai đầu dòng.
    "HOME": (115, [], nil), "END": (119, [], nil),
    "CMDLEFT": (123, .maskCommand, nil), "CMDRIGHT": (124, .maskCommand, nil),
    "OPTLEFT": (123, .maskAlternate, nil), "OPTRIGHT": (124, .maskAlternate, nil),
    // Bôi đen từng ký tự.
    "SHIFTLEFT": (123, .maskShift, nil), "SHIFTRIGHT": (124, .maskShift, nil),
    // ⌘P: bảng mở nhanh của VS Code.
    "CMDP": (35, .maskCommand, "p"),
    "CMDS": (1, .maskCommand, "s"),
    "CMDC": (8, .maskCommand, "c"),
    // ⌘K: bảng chuyển nhanh của RustCord (mở một kênh mà không cần chuột).
    "CMDK": (40, .maskCommand, "k"),
]

// Biến môi trường để dò cách phím giả đi qua bộ gõ: DRIVER_SOURCE=hid|combined|private,
// DRIVER_TAP=hid|session|annotated, DRIVER_UNICODE=1|0, DRIVER_KBTYPE=<số>
let env = ProcessInfo.processInfo.environment
let source = CGEventSource(stateID: ["combined": .combinedSessionState, "private": .privateState][env["DRIVER_SOURCE"] ?? ""]
                                    ?? .hidSystemState)
let tapLocation: CGEventTapLocation = ["session": .cgSessionEventTap, "annotated": .cgAnnotatedSessionEventTap][env["DRIVER_TAP"] ?? ""]
    ?? .cghidEventTap
let setUnicode = env["DRIVER_UNICODE"] == "1"   // phím có chuỗi unicode gắn sẵn đi vòng qua bộ gõ (IME Lab, lượt dò)
let keyboardType = env["DRIVER_KBTYPE"].flatMap { Int64($0) }

/// DRIVER_GUARD=1 (chạy trên máy thật): người dùng chạm phím, chuột hay cuộn là dừng ngay (mã 5) — không phím giả nào được rơi vào việc của họ. Chỉ nghe, không chặn gì; sự kiện của
/// chính driver (kể cả một driver khác đang gõ) mang mã tiến trình của nó, mọi sự kiện khác là của người dùng — cả khi họ điều khiển máy từ xa. DRIVER_GUARD=watch: chỉ canh, không gõ gì.
/// DRIVER_GUARD=window: người dùng đã giao hẳn máy, họ chạm vào cũng không dừng; vẫn không bao giờ gõ khi ứng dụng khác ở phía trước hay có cửa sổ lạ (`DRIVER_WINDOWS`).
let guarding = env["DRIVER_GUARD"]
if let guarding, !guarding.isEmpty, guarding != "window" {
    let mask = [CGEventType.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
    let started = DispatchSemaphore(value: 0)
    Thread.detachNewThread {
        let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask, callback: { _, type, event, _ in
            if type != .tapDisabledByTimeout, type != .tapDisabledByUserInput, !isDriver(pid_t(event.getIntegerValueField(.eventSourceUnixProcessID))) {
                FileHandle.standardError.write("NGƯỜI DÙNG đang chạm máy: dừng\n".data(using: .utf8)!)
                if ProcessInfo.processInfo.environment["DRIVER_GUARD"] != "watch" {
                    for code in [CGKeyCode(55), 56, 58, 59] { CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap) }
                }
                exit(5)
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: nil)
        guard let tap else { FileHandle.standardError.write("không nghe được sự kiện: không chạy trên máy đang có người\n".data(using: .utf8)!); exit(6) }
        CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        started.signal()
        CFRunLoopRun()
    }
    started.wait()
    if guarding == "watch" { print("đang canh"); fflush(stdout); while true { sleep(1000) } }
}
/// Tiến trình này, hay một tiến trình khác chạy cùng file chương trình.
func isDriver(_ pid: pid_t) -> Bool {
    if pid == getpid() { return true }
    guard pid > 0 else { return false }
    func path(_ pid: pid_t) -> String? { var b = [CChar](repeating: 0, count: 4096); return proc_pidpath(pid, &b, 4096) > 0 ? String(cString: b) : nil }
    return path(pid) != nil && path(pid) == path(getpid())
}

func front() -> String { NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "" }
/// "pid:<số>": một tiến trình cụ thể (chương trình không có gói, hay một bản chép của ứng dụng người dùng cũng đang có).
let expectedPID = expected.hasPrefix("pid:") ? pid_t(expected.dropFirst(4)) : nil

func check() {
    if expected != "-", expectedPID.map({ NSWorkspace.shared.frontmostApplication?.processIdentifier != $0 }) ?? (front() != expected) {
        FileHandle.standardError.write("ABORT: phía trước là \(front()), không phải \(expected)\n".data(using: .utf8)!)
        bail(3)
    }
    if let stranger {
        FileHandle.standardError.write("ABORT: \(stranger) vừa mở một cửa sổ, có thể đang giữ bàn phím\n".data(using: .utf8)!)
        bail(7)
    }
}

/// Máy thật (DRIVER_WINDOWS=<tệp>): một bảng nổi của ứng dụng khác (ô hỏi nhanh của Claude, Raycast, Spotlight) nhận phím mà KHÔNG lên phía trước — `front()` vẫn là ứng dụng thử. Cửa sổ
/// nào không phải của nó mà hiện ra sau lúc bắt đầu lượt thử (tệp ghi các cửa sổ lúc ấy; chưa có thì ghi) là dừng ngay. (26/12/2026: ⌥⌫ hai lần liền mở ô hỏi nhanh của Claude, chữ thử và
/// ⏎ đi vào đó. Hỏi AX "ứng dụng nào đang giữ bàn phím" thì không được trả lời: lỗi -25204.)
nonisolated(unsafe) var stranger: String?
let quietOwners = Set<String>(["com.apple.dock", "com.apple.notificationcenterui", "com.apple.controlcenter", "com.apple.systemuiserver", "com.apple.TextInputMenuAgent",
                                "com.apple.TextInputSwitcher", "com.apple.CursorUIViewService", "com.apple.WindowManager", "Window Server",
                                "com.theblackflagger.PowerMode-setapp"])         // (hiệu ứng khi gõ, không bao giờ nhận phím)
    // Riêng từng máy, không nằm trong mã: các ứng dụng chỉ vẽ thanh báo hay hình xem trước, không bao giờ nhận phím (mã ứng dụng, cách nhau bằng dấu phẩy).
    .union((ProcessInfo.processInfo.environment["DRIVER_QUIET"] ?? "").split(separator: ",").map(String.init))
/// Mã ứng dụng của một tiến trình. NSRunningApplication thỉnh thoảng không trả lời (PowerMode, máy bận): đọc từ gói của chương trình.
func ownerID(_ pid: pid_t) -> String? {
    if let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier { return id }
    var b = [CChar](repeating: 0, count: 4096)
    guard proc_pidpath(pid, &b, 4096) > 0 else { return nil }
    let path = String(cString: b)
    return path.range(of: ".app/Contents/MacOS/").flatMap { Bundle(path: path[..<$0.lowerBound] + ".app")?.bundleIdentifier }
}
func windowsOnScreen() -> [(id: Int, owner: String, pid: Int)] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w in
        guard let id = w[kCGWindowNumber as String] as? Int, let pid = w[kCGWindowOwnerPID as String] as? Int else { return nil }
        let b = w[kCGWindowBounds as String] as? [String: Any], size = ["Width", "Height"].map { (b?[$0] as? NSNumber)?.doubleValue ?? 0 }
        guard (w[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1 > 0, size[0] > 40, size[1] > 20 else { return nil }
        return (id, ownerID(pid_t(pid)) ?? w[kCGWindowOwnerName as String] as? String ?? "không rõ", pid)
    }
}
if guarding == "1" || guarding == "window", let file = env["DRIVER_WINDOWS"] {
    if !FileManager.default.fileExists(atPath: file) { try? windowsOnScreen().map { "\($0.id)" }.joined(separator: " ").write(toFile: file, atomically: true, encoding: .utf8) }
    guard let known = try? String(contentsOfFile: file, encoding: .utf8) else { FileHandle.standardError.write("không ghi được \(file)\n".data(using: .utf8)!); exit(6) }
    let base = Set(known.split(separator: " ").compactMap { Int($0) }), mine = expected
    func look() { if let w = windowsOnScreen().first(where: { !base.contains($0.id) && $0.owner != mine && $0.pid != expectedPID.map(Int.init) && !quietOwners.contains($0.owner) }) { stranger = w.owner } }
    look()
    Thread.detachNewThread { while stranger == nil { usleep(12_000); look() } }
}

/// Phím bổ trợ (mã phím, cờ) theo thứ tự nhấn, như bàn phím thật: nhấn ⌃ / ⌘ / ⌥ (flagsChanged) trước phím, nhả sau.
let modifierKeys: [(CGEventFlags, CGKeyCode)] = [(.maskControl, 59), (.maskAlternate, 58), (.maskCommand, 55), (.maskShift, 56)]

/// Phím bổ trợ được nhấn trước phím chính bao lâu (µs).
var modifierLead: useconds_t = 4000
/// Phím bổ trợ còn được giữ bao lâu sau khi nhả phím chính (µs).
var modifierTail: useconds_t = 0

/// Máy thật: không bao giờ bấm đúp một phím bổ trợ — Claude, Raycast, JetBrains… lấy đó làm phím tắt chung cho cả máy. Hai phím tắt liền nhau cùng phím bổ trợ thì giữ nó như tay người;
/// buông rồi bấm lại trong vòng `doubleTap` giây thì không bấm (mã 8, `thu.py` bỏ bài ấy).
let doubleTap = 1.5
let realMac = guarding == "1" || guarding == "window"          // (29/12/2026: chỉ xét "1", nên lượt chạy liền đã bấm đúp ⌥ và ô hỏi nhanh của Claude bật lên)
var stickyFlags: [(CGEventFlags, CGKeyCode)] = [], lastUp: [CGKeyCode: UInt64] = [:]
func dropSticky() {
    guard !stickyFlags.isEmpty else { return }
    var current = stickyFlags.reduce(into: CGEventFlags()) { $0.insert($1.0) }
    for (flag, code) in stickyFlags.reversed() { current.remove(flag); postFlags(code, current); lastUp[code] = now() }
    stickyFlags = []
}

/// Thôi giữa chừng: không phím nào được nằm lại.
func bail(_ code: Int32) -> Never { dropSticky(); releaseAll(); exit(code) }

func postFlags(_ code: CGKeyCode, _ flags: CGEventFlags) {
    guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true) else { return }
    e.type = .flagsChanged
    e.flags = flags
    e.post(tap: tapLocation)
    usleep(modifierLead)
}

/// Click chuột trái tại `point` (toạ độ màn hình, gốc trên-trái): dời con trỏ tới đó, nhấn, nhả.
func click(_ point: CGPoint) {
    check()
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else { continue }
        e.post(tap: tapLocation)
        usleep(40_000)
    }
}

/// Phím ra chữ được giữ bao lâu trước khi nhả (µs), DRIVER_HOLD=<ms> hay {HOLD:<ms>}. Mặc định 6 ms như mọi lượt cũ; tay người giữ
/// 70–120 ms, và gõ lăn thì phím sau được nhấn lúc phím trước còn giữ. Có trang chỉ nhận chữ của bộ gõ khi không phím nào đang giữ
/// (xterm.js: `_keyDownSeen`).
var keyHold = useconds_t((env["DRIVER_HOLD"].flatMap { Int($0) } ?? 6) * 1000)
/// Các phím còn đang giữ: lúc phải nhả.
var pendingUps: [(at: UInt64, code: CGKeyCode, flags: CGEventFlags)] = []

func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

/// DRIVER_KEYLOG=<file>: ghi lúc bấm từng phím (giây từ 1970, mã phím) — để đo từ lúc bấm tới lúc chữ hiện (`run.py`: `timeline`).
let keyLog: FileHandle? = env["DRIVER_KEYLOG"].flatMap { path in
    if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
    let handle = FileHandle(forWritingAtPath: path)
    handle?.seekToEndOfFile()
    return handle
}
/// Các phím lượt này đã bấm.
var pressed = Set<CGKeyCode>()
/// Lần nhả gửi đi ngay trước khi thoát có lúc hệ thống không ghi nhận: phím ấy "đang nhấn" mãi tới lần bấm sau. (Máy ảo của phòng thử, 1.15.8–1.20: mười một hàng "GTV không thấy phím nào" là vì
/// ⏎ của lệnh trước kẹt như vậy, và GTV từ chối đúng luật mọi lần bấm ⌘⇧.) Đợi tới khi thấy nó được nhả; lâu quá thì nhả lại.
func waitForReleases() {
    for turn in 0..<60 {
        let stuck = pressed.filter { CGEventSource.keyState(.hidSystemState, key: $0) }
        guard !stuck.isEmpty else { return }
        if turn % 20 == 10 { stuck.forEach { release($0, []) } }
        usleep(5000)
    }
}
func logPress(_ code: CGKeyCode) {
    pressed.insert(code)
    keyLog?.write("\(Date().timeIntervalSince1970) \(code)\n".data(using: .utf8)!)
}

/// Ngủ `us` µs, nhả các phím tới hạn đúng lúc của chúng.
func pause(_ us: useconds_t) {
    let end = now() + UInt64(us) * 1000
    while let next = pendingUps.first, next.at <= end {
        let t = now()
        if next.at > t { usleep(useconds_t((next.at - t) / 1000)) }
        release(next.code, next.flags)
        pendingUps.removeFirst()
    }
    let t = now()
    if end > t { usleep(useconds_t((end - t) / 1000)) }
}

func release(_ code: CGKeyCode, _ flags: CGEventFlags) {
    guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) else { return }
    e.flags = flags
    if let keyboardType { e.setIntegerValueField(.keyboardEventKeyboardType, value: keyboardType) }
    e.post(tap: tapLocation)
}

/// Nhả mọi phím còn giữ (trước một phím tắt, một lần chờ dài, hay lúc xong).
func releaseAll() {
    for up in pendingUps { release(up.code, up.flags) }
    pendingUps = []
}

/// Phím ra chữ với thời gian giữ như tay người: nhấn, còn nhả thì hẹn (`pause`).
func press(_ code: CGKeyCode, _ flags: CGEventFlags, _ text: String?) {
    guard keyHold > 6000 else { return post(code, flags, text) }
    dropSticky()
    check()
    if let i = pendingUps.firstIndex(where: { $0.code == code }) {         // cùng phím gõ hai lần: phải nhả rồi mới nhấn lại được
        release(code, pendingUps[i].flags)
        pendingUps.remove(at: i)
        usleep(4000)
    }
    guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true) else { return }
    e.flags = flags
    if let keyboardType { e.setIntegerValueField(.keyboardEventKeyboardType, value: keyboardType) }
    logPress(code)
    e.post(tap: tapLocation)
    pendingUps.append((now() + UInt64(keyHold) * 1000, code, flags))
}

func post(_ code: CGKeyCode, _ flags: CGEventFlags, _ text: String?) {
    check()
    releaseAll()
    // ⌃/⌥/⌘ (không tính ⇧ của chữ hoa) đi kèm flagsChanged như phím thật: GTV dựa vào đó để biết có phím tắt.
    let held = modifierKeys.filter { flags.contains($0.0) && $0.0 != .maskShift }
    var current = CGEventFlags()
    let again = realMac && !held.isEmpty && held.map(\.1) == stickyFlags.map(\.1)
    if again { stickyFlags = []; for (flag, _) in held { current.insert(flag) } } else {
        dropSticky()
        if realMac, held.contains(where: { m in lastUp[m.1].map { Double(now() - $0) / 1e9 < doubleTap } ?? false }) {
            FileHandle.standardError.write("BỎ: bài này bấm đúp một phím bổ trợ\n".data(using: .utf8)!)
            bail(8)
        }
        for (flag, mcode) in held { current.insert(flag); postFlags(mcode, current) }
    }
    for down in [true, false] {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
        e.flags = flags
        if let keyboardType { e.setIntegerValueField(.keyboardEventKeyboardType, value: keyboardType) }
        if setUnicode, let text {
            let u = Array(text.utf16)
            e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
        }
        if down { logPress(code) }
        e.post(tap: tapLocation)
        if down { usleep(6000) }
    }
    if !held.isEmpty, modifierTail > 0 { usleep(modifierTail) }
    if realMac { stickyFlags = held; return }
    for (flag, mcode) in held.reversed() { current.remove(flag); postFlags(mcode, current) }
}

/// Một chữ tới từ bàn phím điện thoại qua Chrome Remote Desktop (remoting/host/input_injector_mac.cc, `InjectTextEvent`): cặp phím CÁCH (mã 49) mang sẵn chữ ấy, không cờ nào, nhấn rồi nhả liền.
func postText(_ grapheme: String) {
    check()
    releaseAll()
    dropSticky()
    let u = Array(grapheme.utf16)
    for down in [true, false] {
        guard let e = CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: down) else { continue }
        e.flags = []
        e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
        if down { logPress(49) }
        e.post(tap: .cgSessionEventTap)
    }
}

func selectInputSource(_ id: String) {
    if id == "abc", let latin = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() {
        TISSelectInputSource(latin)     // bàn phím Latin của máy (ABC hoặc US)
        usleep(250_000)
        return
    }
    let gtv = env["GTV_ID"] ?? "com.gtv.inputmethod.GTV"
    let full = ["vi": gtv + ".vi", "en": gtv + ".en"][id] ?? id
    let list = TISCreateInputSourceList([kTISPropertyInputSourceID as String: full] as CFDictionary, true)?
        .takeRetainedValue() as? [TISInputSource] ?? []
    guard let s = list.first else {
        let all = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource] ?? []
        var info = ""
        for src in all {
            guard let p = TISGetInputSourceProperty(src, kTISPropertyInputSourceID) else { continue }
            let sid = Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
            guard sid.contains("gtv") else { continue }
            let en = TISGetInputSourceProperty(src, kTISPropertyInputSourceIsEnabled).map {
                Unmanaged<CFBoolean>.fromOpaque($0).takeUnretainedValue() == kCFBooleanTrue } ?? false
            info += " \(sid)(enabled=\(en))"
        }
        FileHandle.standardError.write("không thấy input source \(full); GTV đã cài:\(info)\n".data(using: .utf8)!)
        exit(4)
    }
    TISSelectInputSource(s)
    usleep(250_000)
}

/// ⌘⇧ + một phím (⌘⇧C chép địa chỉ trang, ⌘⇧Z…): ứng dụng bắt nó ở menu, bộ gõ chỉ thấy phím bổ trợ đổi.
func commandShift(_ character: Character) {
    check()
    guard let (code, _) = keys[character] else { print("không có phím cho '\(character)'"); exit(2) }
    func flagsEvent(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags, _ wait: useconds_t) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        e.type = .flagsChanged
        e.flags = flags
        e.post(tap: tapLocation)
        usleep(wait)
    }
    flagsEvent(55, true, .maskCommand, 70_000)
    flagsEvent(56, true, [.maskCommand, .maskShift], 50_000)
    for down in [true, false] {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
        e.flags = [.maskCommand, .maskShift]
        e.post(tap: tapLocation)
        usleep(down ? 70_000 : 30_000)
    }
    flagsEvent(56, false, .maskCommand, 20_000)
    flagsEvent(55, false, [], 20_000)
}

/// Nhấn rồi nhả ⌘⇧ (phím tắt chuyển Anh/Việt của GTV), như người dùng thật. `hold`: giữ đủ hai phím bao lâu (µs).
func toggleHotkey(hold: useconds_t = 30_000, settle: useconds_t = 300_000) {
    check()
    let steps: [(CGKeyCode, Bool, CGEventFlags)] = [
        (55, true, .maskCommand), (56, true, [.maskCommand, .maskShift]),
        (56, false, .maskCommand), (55, false, []),
    ]
    for (code, down, flags) in steps {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
        e.type = .flagsChanged
        e.flags = flags
        e.post(tap: tapLocation)
        usleep(code == 56 && down ? hold : 30_000)
    }
    usleep(settle)
}

/// Một lần giữ ⌘ có bấm Tab (⌘Tab), và chạm ⇧ sau đó nếu `shift`. Tab là keyDown thật: macOS (hay bảng chuyển ứng dụng) bắt nó,
/// bộ gõ không thấy.
func commandTab(shift: Bool) {
    check()
    func flagsEvent(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        e.type = .flagsChanged
        e.flags = flags
        e.post(tap: tapLocation)
        usleep(40_000)
    }
    flagsEvent(55, true, .maskCommand)
    for down in [true, false] {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: 48, keyDown: down) else { continue }
        e.flags = .maskCommand
        e.post(tap: tapLocation)
        usleep(50_000)
    }
    usleep(150_000)
    if shift {
        flagsEvent(56, true, [.maskCommand, .maskShift])
        flagsEvent(56, false, .maskCommand)
    }
    flagsEvent(55, false, [])
    usleep(300_000)
}

/// Đi lùi một bước trong bảng chuyển ứng dụng loại nuốt phím Tab (BetterCmdTab): ⌘ giữ sẵn gần một giây, chạm ⇧, nhả hết — hệ thống không đếm phím nào. Đúng nhịp của cú làm chế độ
/// nhảy trên máy người dùng (24/12/2026: 992 ms, rồi 387 ms).
func switchBack() {
    check()
    let steps: [(CGKeyCode, Bool, CGEventFlags, useconds_t)] = [
        (55, true, .maskCommand, 960_000), (56, true, [.maskCommand, .maskShift], 350_000),
        (56, false, .maskCommand, 30_000), (55, false, [], 30_000),
    ]
    for (code, down, flags, pause) in steps {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
        e.type = .flagsChanged
        e.flags = flags
        e.post(tap: tapLocation)
        usleep(pause)
    }
}

/// Nhấn rồi nhả Shift (phím bổ trợ, không gõ ra chữ): như người dùng vừa thao tác.
func tapShift() { tapModifier(56, .maskShift) }

/// Nhấn-nhả ⌃ như lúc người dùng đổi bộ gõ bằng ⌃Space (GTV chỉ coi ⌃, 🌐, Caps Lock là thao tác chọn bộ gõ).
func tapControl() { tapModifier(59, .maskControl) }

func tapModifier(_ code: CGKeyCode, _ mask: CGEventFlags) {
    check()
    for (down, flags) in [(true, mask), (false, CGEventFlags())] {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
        e.type = .flagsChanged
        e.flags = flags
        e.post(tap: tapLocation)
        usleep(30_000)
    }
}

if ProcessInfo.processInfo.environment["DRIVER_VERBOSE"] != nil {
    FileHandle.standardError.write("AX trusted=\(AXIsProcessTrusted()) postEvent=\(CGPreflightPostEventAccess())\n".data(using: .utf8)!)
}

var s = Substring(args[3])
while let c = s.first {
    if c == "{", let end = s.firstIndex(of: "}") {
        let name = String(s[s.index(after: s.startIndex)..<end])
        s = s[s.index(after: end)...]
        if name.hasPrefix("WAIT") { dropSticky(); pause(useconds_t(Int(name.dropFirst(4)) ?? 0) * 1000); continue }
        if name.hasPrefix("TEXT:") { for g in name.dropFirst(5) { postText(String(g)); pause(delay) }; continue }
        if name.hasPrefix("HOLD:") { keyHold = useconds_t((Int(name.dropFirst(5)) ?? 6) * 1000); continue }
        if name.hasPrefix("MS:") { delay = useconds_t((Int(name.dropFirst(3)) ?? 50) * 1000); continue }
        if name.hasPrefix("IS:") { selectInputSource(String(name.dropFirst(3))); continue }
        if name == "TOGGLE" { toggleHotkey(); continue }
        if name.hasPrefix("TOGGLE:") {
            toggleHotkey(hold: useconds_t((Int(name.dropFirst(7)) ?? 30) * 1000), settle: 40_000)
            continue
        }
        if name.hasPrefix("CMDSHIFT:"), let c = name.last { commandShift(c); continue }
        if name == "TAPSHIFT" { tapShift(); continue }
        if name == "TAPCTRL" { tapControl(); continue }
        if name == "TAPCMD" { tapModifier(55, .maskCommand); continue }
        if name == "SWITCHBACK" { switchBack(); continue }
        if name == "CMDTAB" || name == "CMDTAB:SHIFT" { commandTab(shift: name.hasSuffix("SHIFT")); continue }
        // Ứng dụng phía trước bận 1,2 giây (không giao phím nào cho bộ gõ), như khi nó đang nạp trang / dựng giao diện.
        if name == "BUSYFRONT" {
            guard let app = NSWorkspace.shared.frontmostApplication else { print("BUSYFRONT: không có ứng dụng phía trước"); exit(2) }
            kill(app.processIdentifier, SIGSTOP)
            let wake = Process()
            wake.executableURL = URL(fileURLWithPath: "/bin/sh")
            wake.arguments = ["-c", "sleep 1.2; kill -CONT \(app.processIdentifier)"]
            try? wake.run()
            continue
        }
        if name == "SECURE:on" { _ = EnableSecureEventInput(); usleep(100_000); continue }
        if name == "SECURE:off" { _ = DisableSecureEventInput(); usleep(100_000); continue }
        if name.hasPrefix("MODLEAD:") { modifierLead = useconds_t((Int(name.dropFirst(8)) ?? 4) * 1000); continue }
        if name.hasPrefix("MODTAIL:") { modifierTail = useconds_t((Int(name.dropFirst(8)) ?? 0) * 1000); continue }
        if name.hasPrefix("IMESTALL:") {
            let ms = Int(name.dropFirst(9)) ?? 100
            guard let ime = NSRunningApplication.runningApplications(withBundleIdentifier: "com.gtv.inputmethod.GTV").first else {
                print("IMESTALL: không thấy tiến trình bộ gõ"); exit(2)
            }
            kill(ime.processIdentifier, SIGSTOP)
            usleep(useconds_t(ms * 1000))
            kill(ime.processIdentifier, SIGCONT)
            continue
        }
        if name.hasPrefix("WIN:") {
            // {WIN:0.6,0.5}: click vào chỗ ấy (tỉ lệ) của cửa sổ lớn nhất của tiến trình "pid:<số>".
            let at = name.dropFirst(4).split(separator: ",").compactMap { Double($0) }
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
            let boxes = list.filter { $0[kCGWindowOwnerPID as String] as? Int == expectedPID.map(Int.init) }.compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
            guard at.count == 2, let box = boxes.max(by: { $0.width * $0.height < $1.width * $1.height }) else { print("WIN: không thấy cửa sổ"); exit(2) }
            click(CGPoint(x: box.minX + box.width * at[0], y: box.minY + box.height * at[1]))
            continue
        }
        if name.hasPrefix("CLICK:") {
            let xy = name.dropFirst(6).split(separator: ",").compactMap { Double($0) }
            guard xy.count == 2 else { print("CLICK cần x,y: \(name)"); exit(2) }
            click(CGPoint(x: xy[0], y: xy[1]))
            continue
        }
        guard let (k, f, t) = special[name] else { print("phím lạ: \(name)"); exit(2) }
        if f.isEmpty { press(k, f, t) } else { post(k, f, t) }
    } else {
        s = s.dropFirst()
        guard let (k, shift) = keys[c] else { print("không có phím cho '\(c)'"); exit(2) }
        press(k, shift ? .maskShift : [], String(c))
    }
    pause(delay)
}
dropSticky()
releaseAll()
waitForReleases()
if env["DRIVER_VERBOSE"] != nil { print("cửa sổ lạ: \(stranger ?? "không")") }
