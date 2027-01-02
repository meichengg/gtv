import Cocoa
import InputMethodKit
import VietEngine

typealias Client = IMKTextInput & NSObjectProtocol

private let notFound = NSRange(location: NSNotFound, length: 0)

/// Trình duyệt đang có ô soạn thảo, trong lúc bộ gõ xử lý một phím của nó. Nó đứng chờ bộ gõ nên không gì trong nó đổi trừ khi chính bộ gõ gửi chữ, mà mỗi câu
/// hỏi là một lượt đi về: máy rảnh thì chưa tới một mili giây, máy nghẽn thì hàng chục — phím nào cũng trễ thêm ngần ấy, bằng chứng về trang cũng vậy (người rà
/// độc lập, 2026-12-23: mỗi câu 8–20 ms thì từ đầu tiên ở terminal trong trang bị lặp chữ). Nên trong một phím, mỗi câu chỉ hỏi một lần. Ngoài phím thì trang báo
/// lúc nào cũng được: hỏi lại như thường.
private final class KeyClient: NSObject, IMKTextInput {
    let app: Client
    var inKey = false { didSet { forget() } }
    /// Mọi lần gửi chữ cho ô đều qua đây, trong phím lẫn giữa hai phím: chữ, vùng thay (dài 0: không có), đang soạn hay chèn thẳng (`DocsLedger`).
    var onSend: ((String, (at: Int, length: Int), Bool) -> Void)?
    private func sent(_ string: Any!, _ range: NSRange, marked: Bool) {
        onSend?((string as? String) ?? (string as? NSAttributedString)?.string ?? "", range.location == NSNotFound ? (0, 0) : (range.location, range.length), marked)
    }
    private var selection: NSRange?, marked: NSRange?
    private var texts: [NSRange: NSAttributedString?] = [:]
    private var places: [Int: (line: NSRect, attributes: [AnyHashable: Any]?)] = [:]

    init(_ app: Client) { self.app = app }

    private func forget() {
        selection = nil
        marked = nil
        texts = [:]
        places = [:]
    }

    func selectedRange() -> NSRange {
        if let selection { return selection }
        let range = app.selectedRange()
        if inKey { selection = range }
        return range
    }
    func markedRange() -> NSRange {
        if let marked { return marked }
        let range = app.markedRange()
        if inKey { marked = range }
        return range
    }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        if let known = texts[range] { return known }
        let text = app.attributedSubstring(from: range)
        if inKey { texts[range] = .some(text) }
        return text
    }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        if let known = places[index] {
            lineRect?.pointee = known.line
            return known.attributes
        }
        var line = lineRect?.pointee ?? .zero
        let attributes = app.attributes(forCharacterIndex: index, lineHeightRectangle: &line)
        lineRect?.pointee = line
        if inKey { places[index] = (line, attributes) }
        return attributes
    }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        forget()
        sent(string, replacementRange, marked: false)
        app.insertText(string, replacementRange: replacementRange)
        forget()
    }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        forget()
        sent(string, replacementRange, marked: true)
        app.setMarkedText(string, selectionRange: selectionRange, replacementRange: replacementRange)
        forget()
    }
    /// (Câu này hỏi sang trang: trả lời xong thì trang có thể đã báo gì đó về.)
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode, inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int {
        defer { forget() }
        return app.characterIndex(for: point, tracking: mappingMode, inMarkedRange: inMarkedRange)
    }

    func length() -> Int { app.length() }
    func validAttributesForMarkedText() -> [Any]! { app.validAttributesForMarkedText() }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) { app.overrideKeyboard(withKeyboardNamed: keyboardUniqueName) }
    func selectMode(_ modeIdentifier: String!) { app.selectMode(modeIdentifier) }
    func supportsUnicode() -> Bool { app.supportsUnicode() }
    func bundleIdentifier() -> String! { app.bundleIdentifier() }
    func windowLevel() -> CGWindowLevel { app.windowLevel() }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { app.supportsProperty(property) }
    func uniqueClientIdentifierString() -> String! { app.uniqueClientIdentifierString() }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { app.string(from: range, actualRange: actualRange) }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { app.firstRect(forCharacterRange: aRange, actualRange: actualRange) }
}

/// InputMethodKit chờ câu trả lời của ứng dụng bằng cách chạy vòng lặp chính trong một chế độ riêng, và phím tới trong lúc ấy được xử lý ngay bên trong. Câu trả lời tới đúng lúc
/// đang xử lý phím lồng (hay đang ở câu hỏi của chính phím ấy) thì nó được ghi nhận, nhưng không gì làm vòng chờ bên ngoài thoát ra: máy hẹn giờ mà macOS đặt để làm việc
/// đó không phải là một "nguồn", nên `CFRunLoopRunInMode(…, returnAfterSourceHandled: true)` ngủ tiếp tới sự kiện kế tiếp, tức phím kế tiếp (đọc `invocationAwaitXPCReply` của
/// macOS 27.3, 27/12/2026). Mọi việc hẹn giờ của bộ gõ đứng theo: từ cuối nằm nguyên con số cho tới khi gõ thêm một phím ("cu5", thêm "t" mới ra "cụt"). Bảo vòng lặp dừng thì
/// vòng chờ xem lại: có câu trả lời rồi thì thoát, chưa thì chờ tiếp.
enum PendingQuestion {
    /// Số việc của bộ gõ đang dở trên luồng chính (xử lý phím, việc hẹn giờ): việc nào bắt đầu lúc đã có việc khác thì việc kia đang chờ một câu trả lời.
    private static var depth = 0
    /// Bắt đầu một việc có thể hỏi ứng dụng. Trả về: nó đang nằm giữa câu hỏi của một việc khác.
    static func enter() -> Bool {
        depth += 1
        return depth > 1
    }
    static func leave(_ nested: Bool) {
        depth -= 1
        guard nested else { return }
        #if DEBUG
        DebugLog.write("việc lồng giữa một câu hỏi\(UserDefaults.standard.bool(forKey: "labNoWake") ? "" : ": đánh thức vòng chờ bên ngoài")")
        if UserDefaults.standard.bool(forKey: "labNoWake") { return }          // lượt đối chứng
        #endif
        CFRunLoopStop(CFRunLoopGetMain())
    }
    static func asking(_ work: () -> Void) {
        let outer = enter()
        defer { leave(outer) }
        work()
    }
}

/// Chuyển IMKTextInput thành TextClient cho Session.
private final class ClientAdapter: TextClient {
    var client: Client?
    /// `KeyClient` của ô web đang gõ. Giữ lại giữa các phím: hẹn giờ của phiên gõ còn dùng nó.
    private var keyClient: KeyClient?
    /// Ô web: từ đây tới hết phím, hỏi `app` qua `KeyClient`.
    func beginKey(_ app: Client) -> Client {
        let key = keyClient.flatMap { $0.app === app ? $0 : nil } ?? KeyClient(app)
        if key.onSend == nil {
            key.onSend = { [weak self] text, range, marked in
                guard let self, self.windowInGecko, !self.window.known else { return }
                if marked, text == GeckoSwallowWatch.blankOwn { self.gecko.gaveBlank() }
                if marked { self.docs.marked(text, over: range) } else { self.docs.inserted(text, over: range) }
            }
        }
        keyClient = key
        key.inKey = true
        client = key
        return key
    }
    func endKey() {
        keyClient?.inKey = false
        handedSelection = nil
    }
    /// Một lần xem ô GIỮA hai phím: câu nào đã hỏi thì không hỏi lại — máy nghẽn thì mỗi câu là một lần chờ, và trong lúc chờ ấy trình duyệt cũng không nhận được báo cáo nào của trang.
    /// (Phím chen vào giữa chừng thì bắt đầu sổ của chính nó, xong là sổ này hết hiệu lực; nơi gọi xem `keySerial` như trước.)
    func looking<T>(_ work: () -> T) -> T {
        guard let key = keyClient, client === key, !key.inKey else { return work() }
        key.inKey = true
        defer { key.inKey = false }
        return work()
    }
    /// Ô Java (JDK gốc) có trợ thủ GTV trong máy ảo: vùng cần thay đi trong chính chuỗi gửi (`JavaWire`), vì AWT bỏ qua
    /// `replacementRange`.
    var javaHelper = false
    /// Ô trả lời được câu hỏi đồng bộ (`settle`): ô web của Chromium. Gecko trả lời mọi câu hỏi từ bộ đệm ở tiến trình cha — câu
    /// trả lời có về cũng không nói được gì về trang.
    var canSettle = false
    /// Ô web của ứng dụng có terminal mà bộ gõ nhận ra được bằng BẰNG CHỨNG (Orca: terminal có lớp nhận chữ riêng, trang báo
    /// từng lần nhận rồi xoá trắng ô — xem `ForwardingTerminalWatch`). Chỉ ở các ứng dụng này ô web mới có thể được gõ kiểu
    /// terminal.
    ///
    /// Terminal xterm.js nguyên bản (VS Code, Cursor, ZCode…) KHÔNG còn được nhận ra (1.14.2–1.14.3 nhận bằng dấu hiệu "ô
    /// không có con trỏ trên màn hình"): ô chat của ZCode — một ô thường — cũng trả lời y như vậy, và nhận ký tự xoá của
    /// kiểu gõ terminal ("loi6␡␡ôi4␡␡ỗi": người dùng báo 2026-12-07, nhật ký máy họ: 62 phím ở ô đó đi đường terminal).
    /// Bộ đệm của Chromium ở terminal xterm.js nguyên bản chỉ là chữ nó tự đoán (trang không báo gì), nên không có bằng
    /// chứng nào kiểu của Orca để thay cho dấu hiệu đó.
    var xtermForwards = false
    var forwarding = ForwardingTerminalWatch()
    /// Ô web của trình duyệt mà người dùng gõ ở terminal vẽ trong trang (fx.sh): theo dõi bộ đệm xem ô có NUỐT phím không
    /// (`SwallowedKeysWatch`). Chỉ có bằng chứng thì ô mới được gõ kiểu terminal; không thì mọi thứ y như không theo dõi.
    var swallowWatching = false
    var swallow = SwallowedKeysWatch()
    /// Trong phím đang xử lý bộ gõ đã thay chữ CÓ vùng thay: Chromium gửi thẳng cho trang, không chèn chữ đoán vào bộ đệm.
    var replacedInKey = false
    /// Rào đồng bộ gần nhất được trang trả lời sau bao lâu (giây); nil: chưa có lần nào ở ô này.
    var lastSettleTook: Double?
    /// Các phím trang Chromium còn phải xử lý (`PageQueue`): câu hỏi đồng bộ chỉ được tin khi hàng đã rỗng.
    var pageQueue = PageQueue()
    /// Tăng lúc một phím bắt đầu được xử lý, và mỗi lần gắn vào / rời ô. InputMethodKit chạy vòng lặp LỒNG NHAU trong lúc chờ ứng dụng trả lời
    /// một câu hỏi hay nhận một chuỗi: phím tới lúc đó được xử lý trọn vẹn ngay giữa chừng việc của một hẹn giờ (IME Lab, lượt gõ dồn: 54 phím
    /// trong 557 câu hỏi). Hẹn giờ nào hỏi ứng dụng rồi mới làm gì đó phải xem lại số này sau câu hỏi: đổi rồi thì thôi. Không làm vậy thì
    /// một lần sửa đi hai lượt, chữ của phím đứng trước chữ đang chờ chốt (`xin` ra `ixn`), và — khi hẹn giờ đang giữ một bộ theo dõi mà
    /// phím cũng dùng nó — Swift dừng cả tiến trình (IME Lab 51009927093: GTV chết giữa chừng ở Zen, `onCopy`).
    var keySerial = 0
    /// Ô nhận chữ ẩn của một trình soạn tự vẽ chữ (`InputController.inSelfDrawnEditor`), và chỗ của nó.
    var selfDrawn = SelfDrawnField()
    var selfDrawnRect = NSRect.zero
    /// Ô nhận chữ ẩn của Google Docs, Slides (`EditWindow`), và nó có ở trong một trình duyệt Gecko không.
    /// Gọi ngay sau mỗi rào đồng bộ được trang trả lời.
    var afterSettle: (() -> Void)?
    /// Chỗ con trỏ trên màn hình theo trình duyệt, đọc ở đầu phím trước — chỉ khi lúc đó nó chắc chắn đã là chỗ con trỏ THẬT
    /// của trang (phím đầu tiên từ khi gắn vào ô, đã ngừng gõ một lúc, hay trang đã xử lý xong phím trước nữa từ lâu); nil:
    /// không đọc / ô không cho biết / có thể còn cũ. Trang chậm mà lấy một chỗ con trỏ cũ làm mốc thì con trỏ đi rồi quay
    /// về đúng chỗ đó (← rồi gõ một chữ cùng bề rộng) trông như đứng yên — bài thử `testSwallowWatchLeavesPlainWebFieldsAlone`.
    var swallowCaretAtLastKey: NSRect?
    /// Lúc phím trước được bấm (nil: chưa có phím nào từ khi gắn vào ô).
    var swallowLastKeyAt: Double?
    /// Ngừng gõ lâu hơn thế thì chỗ con trỏ trình duyệt báo coi như đã là của trang.
    static let swallowCaretIdle = 0.3
    /// Ở phím đang xử lý: bộ đệm trông như ô nuốt phím, chưa có bằng chứng, và con trỏ trên màn hình vẫn ở đúng chỗ của
    /// đầu phím trước dù trang đã xử lý xong phím đó từ lâu (xem `SwallowedKeysWatch`): chưa nói được ô là gì.
    var swallowUnmoved = false
    /// Chỗ con trỏ ở đầu phím trước, bất kể trang đã kịp vẽ lại chưa; và ở phím đang xử lý nó vẫn đứng đúng chỗ ấy dù trang đã xử lý xong phím trước từ lâu.
    var swallowPlaceAtLastKey: NSRect?
    /// … và ở đầu phím trước nữa: trước khi chữ ngay trước phím này được gõ.
    var swallowPlaceBefore: NSRect?
    /// Chỗ con trỏ trên màn hình ở phím đầu tiên từ lúc gắn, trước khi có chữ nào (`DocsPlaces`), và nó đã được nhớ chưa.
    var swallowFirstPlace: NSRect?, docsPlaceNoted = false
    /// Con trỏ ấy đã dời sang phải trong lúc bộ đệm vẫn trông như ô nuốt phím: xem `TextClient.webCaretFollows`.
    var swallowCaretFollows = false
    /// Nó đi bao xa sau đúng một chữ gõ thẳng: bề rộng một ô chữ của terminal.
    var swallowCell: Double?
    /// Phím trước đưa đúng một ký tự, đi thẳng.
    var swallowTypedOne = false
    /// Chỗ con trỏ ở đầu phím này là chỗ SAU phím trước (trang đã xử lý xong và vẽ lại).
    var swallowPlaceFresh = false
    /// … và là chỗ sau MỌI phím trước, kể cả khi chữ do một máy ở xa in lại (`CaretEcho`).
    var echo = CaretEcho()
    static func echoPlace(_ rect: NSRect?) -> CaretEcho.Place? {
        rect.map { CaretEcho.Place(x: Double($0.origin.x), y: Double($0.origin.y), height: Double($0.size.height)) }
    }
    var webKeyPlace: (x: Double, y: Double, fresh: Bool)? {
        guard inSwallowKey else { return nil }
        return swallowPlaceAtLastKey.map { (Double($0.origin.x), Double($0.origin.y), (swallowPlaceFresh || swallowPlaceBefore == nil) && echo.current) }
    }
    func webColumns(since place: (x: Double, y: Double, fresh: Bool)) -> Int? {
        guard let span = webSpan(since: place) else { return nil }
        if abs(span.width) < 1 { return 0 }
        guard swallowCaretFollows, let cell = swallowCell else { return nil }
        let columns = span.width / cell
        guard columns > -0.3, abs(columns - columns.rounded()) < 0.3 else { return nil }
        return Int(columns.rounded())
    }
    func webSpan(since place: (x: Double, y: Double, fresh: Bool)) -> (width: Double, height: Double)? {
        guard swallowWatching, !swallowCaretHidden else { return nil }
        var now = swallowPlaceAtLastKey
        if inSwallowKey {
            guard swallowPlaceFresh, echo.current, given.isEmpty else { return nil }
        } else {
            guard let client, let age = swallow.barrierAge(at: ProcessInfo.processInfo.systemUptime), age >= 0.02 else { return nil }
            let sel = client.selectedRange()
            guard sel.location != NSNotFound else { return nil }
            var rect = NSRect.zero
            _ = client.attributes(forCharacterIndex: sel.location, lineHeightRectangle: &rect)
            guard let place = Self.echoPlace(rect), echo.holds(place, age: age) else { return nil }
            now = rect
        }
        guard let now, now.size.height > 0, !Self.noCaret(now), abs(Double(now.origin.y) - place.y) < 1 else { return nil }
        return (Double(now.origin.x) - place.x, Double(now.size.height))
    }
    var swallowStill = false
    /// Ở phím đang xử lý: trình duyệt không có chỗ con trỏ nào trên màn hình cho ô này — nó trả lời một ô 1×12 ở góc trang (ô nhập ẩn của
    /// xterm.js; vài ô thường có ô nhận chữ ẩn cũng vậy).
    var swallowCaretHidden = false
    /// Nếu ô là terminal thì nó chỉ chắc chắn nhận chuỗi bộ gõ đưa khi chuỗi đi trong một phím ra chữ: xterm.js bỏ chữ tới lúc còn phím
    /// đang giữ, và bỏ chuỗi đi cùng ⏎ / ⌫ (`SwallowedKeysWatch.keepsSome`).
    var swallowNeedsKey: Bool { !webIsWindow && (swallow.keepsSome || (swallow.hasOwnMarks && !swallow.clearsItself) || swallowCaretHidden) }
    /// Trang phải xử lý xong phím trước ít nhất ngần này giây thì "con trỏ đứng yên" mới có nghĩa: trình duyệt báo chỗ con
    /// trỏ mới sau khi trang vẽ lại, tức muộn hơn câu trả lời của rào tới một hai khung hình.
    static let swallowCaretSettleTime = 0.03
    /// Trình duyệt không có chỗ con trỏ nào cho ô này: nó trả lời một ô 1×12 ở góc trang (`swallowCaretHidden`).
    static func noCaret(_ rect: NSRect) -> Bool { rect.size.width <= 1 && rect.size.height == 12 }
    /// Chỗ con trỏ trên màn hình lúc phím đang xử lý bắt đầu, và lúc chữ gõ thẳng gần nhất bắt đầu (nil: đã có việc khác từ đó). Chỉ ghi ở ứng dụng Electron có xterm.js (`SwallowedKeysWatch.wantsEcho`).
    var beginPlace: NSRect?
    var untoldFrom: NSRect?
    var webUntold: Bool {
        guard swallowWatching, swallow.wantsEcho, swallow.likePlain, !swallowCaretHidden, let untoldFrom, !Self.noCaret(untoldFrom), settledAll, settledKey == (inSwallowKey ? keySerial - 1 : keySerial) || keyHeldBack,
              ProcessInfo.processInfo.systemUptime - settledAllAt >= Self.untoldAfter, let now = webCaretRect else { return false }
        return now == untoldFrom
    }
    var webUntried: Bool { swallowWatching && swallow.untried }
    var webTellsLate: Bool { swallowWatching && swallow.wantsEcho && swallow.likePlain && !swallow.echoed }
    /// Hơn hai khung hình ở 60 Hz.
    private static let untoldAfter = 0.04
    /// Phím gần nhất bị giữ lại, chưa đưa gì vào ô.
    var keyHeldBack = false
    /// Ở phím ngay trước, hay giữa hai phím, chính bộ gõ đã đưa chữ vào ô.
    var editedBefore = false
    /// Ô web của trình duyệt Gecko mà người dùng gõ ở terminal vẽ trong trang: bằng chứng ô nuốt phím lấy bằng cách soạn rồi
    /// chốt chính chữ cái người dùng vừa gõ (`GeckoSwallowWatch`).
    var geckoWatching = false
    var gecko = GeckoSwallowWatch()
    /// Chữ cái bộ gõ đang soạn hộ phím (lần dò của `GeckoSwallowWatch`), nil nếu không có gì đang soạn.
    var geckoOwn: String?
    /// Ô của con trỏ (toạ độ màn hình) ở đầu phím của lần dò gần nhất — trước khi chữ cái của nó vào ô: lần dò cho kết luận
    /// "nuốt phím" thì đây là chỗ con trỏ của terminal (`GeckoTerminalPlaces`).
    var geckoProbeRect = NSRect.zero
    /// Chỗ con trỏ của lần dò gần nhất được soạn SỚM vì nằm đúng chỗ một terminal đã biết (`GeckoTerminalPlaces`), chưa có
    /// kết luận: ô hoá ra giữ chữ thì chỗ đó bị gạch.
    var geckoEagerRect: NSRect?
    /// Tăng mỗi lần bộ gõ được gắn / rời / bị yêu cầu chốt: việc hẹn giờ của lần dò chỉ chạy khi số này chưa đổi.
    var geckoEpoch = 0
    /// Phím đang xử lý tới lúc chữ cái của lần dò còn đang soạn (bộ gõ vừa chốt nó trong phím này).
    var geckoCollision = false
    /// Đang ở trong lần xử lý phím vừa chốt chữ cái của lần dò (`geckoCollision`, tới hết phím): trang chưa thể đã xử lý nó.
    var geckoCancelledInKey = false
    /// Ở phím đang xử lý phiên gõ tới lần sửa đầu của một từ lúc bộ đệm còn rỗng và chưa có bằng chứng gì về ô.
    var geckoAsked = false
    /// Bộ gõ vừa chốt chữ cái của một lần dò và từ đó chưa thấy bộ đệm ở trạng thái nhất quán: con trỏ Gecko đang trả lời có
    /// thể là chỗ nó TỰ TÍNH lúc chốt (chỗ bắt đầu + 1), chưa phải thứ trang báo (`selectedRange`).
    /// Chỗ con trỏ trên màn hình ở phím chữ gần nhất gõ vào ô còn rỗng (nil: không có), và lúc phím ấy xong.
    var geckoKeyRect: (rect: NSRect, at: Double)?
    /// Lần đọc ô gần nhất chỉ thấy ký tự không bề rộng của chính bộ gõ (`InputController.geckoField`).
    var geckoBlankShown = false
    var geckoCaretEmulated = false {
        didSet { if !geckoCaretEmulated { geckoCaretShift = 0 } }
    }
    /// Chữ cái của lần dò vừa chốt, và chỗ đó Gecko tự tính SAI bao nhiêu: nó tính từ chỗ bắt đầu soạn mà nó còn nhớ — lúc ấy trang chưa
    /// báo các phím gõ ngay trước (trang bận từ phím đầu tiên) thì con số thiếu mấy đơn vị, và nó trả lời mãi con số đó tới khi trang
    /// báo một vùng chọn KHÁC. Chữ của lần dò không đứng ngay trước con trỏ được trả lời mà đứng sau nó `geckoCaretShift` đơn vị: đó là
    /// phần thiếu ("d9a38ng" ra "đa38ng": phiên gõ tưởng con trỏ đã bị dời).
    var geckoCommitted: String?
    var geckoCaretShift = 0
    private var geckoCaretAnswer = 0
    /// Vừa có kết luận "nuốt phím" ở chỗ `geckoProbeRect`: chỗ đó chỉ được nhớ khi kết luận còn nguyên ở đầu phím kế tiếp
    /// (ô tự chuyển focus sang một ô rỗng khác cũng trông như "nhận chữ rồi rỗng lại" trong vài mili giây trước khi Gecko
    /// gắn lại bộ gõ — lúc đó mọi thứ đã biết bị bỏ, chỗ này không được nhớ).
    var geckoPlacePending = false
    #if DEBUG
    /// Lượt đo của IME Lab (`labProbe` = "term"): mọi ô web đều được trả lời là terminal — xem trình duyệt làm gì với chuỗi
    /// kiểu terminal (ký tự mồi + ký tự xoá + chữ mới).
    var forceTerminal = false
    #endif
    /// Chỗ con trỏ chuột lúc phím trước (toạ độ màn hình): chuột đã dời thì có thể vừa có click sang ô khác.
    var pointerAtLastKey: NSPoint?
    /// Chuỗi bộ gõ đưa cho ô trong phím đang xử lý, và riêng phần chèn KHÔNG kèm vùng thay (Chromium chèn luôn phần này vào bộ đệm của
    /// nó; phần có vùng thay thì không).
    var given = ""
    var givenPlain = ""
    var plainParts: [String] = []
    /// Đang ở trong lần xử lý một phím (từ `beginSwallowKey` tới `noteSwallowKey`): chữ chèn trong đó được ghi cho bộ theo dõi lúc hết
    /// phím; chữ chèn ngoài đó (hẹn giờ của phiên gõ) thì ghi ngay.
    var inSwallowKey = false

    /// Bộ đệm của ô: con trỏ, và chữ từ đầu ô tới con trỏ nếu ngắn.
    func cacheHead() -> (caret: Int, text: String?)? {
        guard let client else { return nil }
        let sel = cachedSelection(client)
        guard sel.location != NSNotFound, sel.length == 0 else { return nil }
        let text = sel.location == 0 ? "" : sel.location <= 48 ? cachedText(client, 0, sel.location) : nil
        return (sel.location, text)
    }

    /// ⎋ đã được nhấn từ lần ⏎ gần nhất: shell gõ kiểu vi có thể đang ở chế độ lệnh.
    var escaped = false
    func commandModePossible(since: Double) -> Bool { escaped || host.isEmpty || !ProcessTree.typesPlainText(host, since: since) }
    func lineEditorSure(since: Double) -> Bool { !host.isEmpty && ProcessTree.editsItsLine(host, since: since) }
    /// Mã gói của ứng dụng đang gõ.
    var host = ""
    var drawsItself = false
    func forwardsNow() -> Bool {
        guard client != nil, xtermForwards, let head = cacheHead() else { return false }
        return forwarding.terminalNow(caret: head.caret, text: head.text, now: ProcessInfo.processInfo.systemUptime) { textAfterCaret(head.caret) }
    }

    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? {
        #if DEBUG
        if forceTerminal { return true }
        #endif
        if swallowWatching { return swallowAnswer(atWordStart: atWordStart, typedBefore: typedBefore) }
        if geckoWatching {
            // Đầu từ: còn bằng chứng — hay ô nhiều phần vẫn là terminal vừa có bằng chứng (`GeckoSwallowWatch.likely`) — thì
            // "chưa nói được", lần sửa đầu của từ hỏi lại. Lần sửa đầu: có bằng chứng → terminal; ô nhiều phần là terminal mà
            // chưa có bằng chứng mới, hay phím này vừa chốt chữ cái của lần dò (chuỗi có ký tự xoá không đi được trong phím đó) → vẫn
            // "chưa nói được": phím đi nguyên văn, phím sau sửa cả từ; còn lại → ô thường.
            // Chưa có bằng chứng nào mà bộ đệm đang rỗng ở một ô chưa từng cho thấy chữ (`looksEmpty`): đầu từ cũng "chưa nói
            // được" — để lần sửa đầu của từ hỏi lại; ở lần sửa đầu thì trả lời "ô thường" (lần sửa đi đường ô web y như khi
            // không theo dõi), nhưng ghi nhận là cần kết luận về ô (`geckoAsked`: chữ cái kế tiếp được soạn hộ để dò) — ô hoá ra
            // nuốt phím thì phiên gõ sửa lại từ ở phím kế tiếp (`Session.webFieldSwallows`).
            // Bộ đệm còn rỗng mà con trỏ trên màn hình đã dời theo chữ vừa gõ: ô nhập ẩn đi theo con trỏ của một terminal (`geckoCaretMoved`) —
            // cũng "chưa nói được": thay chữ kiểu ô web ở đó là thêm rác lên dòng lệnh.
            let open = gecko.swallowed || gecko.likely || (!atWordStart && typedBefore && gecko.looksEmpty && geckoCaretMoved())
            if atWordStart { return open || gecko.looksEmpty ? nil : false }
            // (`typedBefore` false: phím ĐẦU của từ đã phải sửa — chỉ hỏi bằng chứng còn hiệu lực không.)
            let answer: Bool? = gecko.swallowed && !geckoCollision ? true : open ? nil : false
            if answer != true, typedBefore, gecko.looksEmpty { geckoAsked = true }
            DebugLog.write("ô web Gecko (nuốt phím): lần sửa đầu của từ → \(answer.map { $0 ? "terminal" : "ô thường" } ?? "chưa nói được, phím đi nguyên văn")")
            return answer
        }
        guard client != nil, xtermForwards else { return false }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "labNoXterm") { return false }       // lượt đối chứng của IME Lab
        #endif
        guard let head = cacheHead() else { return false }
        // Ô có chữ sau con trỏ: ô giữ nội dung — ô thường, dù bằng chứng cũ nói gì (bằng chứng ấy có thể là của terminal mà
        // focus vừa rời đi; bộ gõ không được gắn lại, bộ đệm trước con trỏ trông y hệt).
        var asked = ""
        let answer = forwarding.answer(caret: head.caret, text: head.text, typedBefore: typedBefore, atWordStart: atWordStart) {
            guard textAfterCaret(head.caret) else { return false }
            asked = ", có chữ sau con trỏ"
            return true
        }
        DebugLog.write("ô web (lớp nhận chữ riêng): bộ đệm \(head.caret) \((head.text ?? "…").debugDescription), đã gõ trước: \(typedBefore), đầu từ: \(atWordStart), giữ chữ: \(forwarding.plainSeen), không giữ: \(forwarding.terminalSeen)\(asked) → \(answer.map { $0 ? "terminal" : "ô thường" } ?? "chưa nói được")")
        return answer
    }

    /// Gecko: từ phím chữ trước con trỏ trên màn hình đã dời sang ngang, dù trang chưa báo chữ nào vào ô. Ô giữ chữ thì chữ và chỗ con trỏ
    /// tới trong cùng một lần báo.
    private func geckoCaretMoved() -> Bool {
        guard let last = geckoKeyRect, let client, ProcessInfo.processInfo.systemUptime - last.at > 0.025 else { return false }
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        return rect.size.height > 0 && rect.size.height == last.rect.size.height && abs(rect.origin.y - last.rect.origin.y) < 1
            && (2...60).contains(rect.origin.x - last.rect.origin.x)
    }

    /// Ô web của trình duyệt (`swallowWatching`). Đầu từ: chưa ký tự nào của từ vào ô — "chưa nói được" nếu bộ đệm đang trông
    /// như ô nuốt phím (lần sửa đầu của từ hỏi lại), không thì "ô thường". Lần sửa đầu của từ: "terminal" chỉ khi có bằng
    /// chứng ngay ở phím này (`SwallowedKeysWatch.swallowed`). "Chưa nói được" (phím đi nguyên văn, sửa sau khi biết) khi:
    /// - ô đã có bằng chứng và từ đó trang chưa báo gì, chỉ thiếu rào sau phím ngay trước (hai phím dồn sát nhau: gõ nhanh, hay máy
    ///   vừa khựng rồi giao phím dồn cục) — sửa kiểu ô web ở đó là terminal nhận thêm chữ;
    /// - con trỏ trên màn hình không dời sau ký tự vừa gõ (`swallowUnmoved`), hay ô không có con trỏ nào trên màn hình
    ///   (`swallowCaretHidden`: ô nhập ẩn của xterm.js — ô thường kiểu ấy thì sau hai chữ cái là biết);
    /// - chữ thay lần trước tới ô mà ô vẫn rỗng (`SwallowedKeysWatch.rangesPrint`).
    /// Còn lại là "ô thường". Phím ĐẦU của từ đã phải sửa (`typedBefore` false): chưa ký tự nào của từ vào ô — con trỏ đứng yên không
    /// nói gì.
    /// Vì sao một ô bị coi là terminal, chỉ bằng số (khung chat của một ứng dụng từng bị coi như vậy, và nhật ký lúc ấy không nói được gì).
    private func swallowNumbers() -> String {
        let place = webCaretRect, kin = swallow.likePlain ? ", có thể là một ô giữ chữ\(swallow.echoed ? " mà đã tự chứng tỏ là terminal" : "")" : ", chỗ này vừa là một terminal"
        return "ô web: bằng chứng terminal — con trỏ trên màn hình \(place.map { "(\(Int($0.minX)),\(Int($0.minY))) cao \(Int($0.height))" } ?? "không có")\(place != nil && place == untoldFrom ? " đứng yên" : "")\(swallow.wantsEcho ? kin : "")"
    }
    private func swallowAnswer(atWordStart: Bool, typedBefore: Bool) -> Bool? {
        if atWordStart { return webCrowdedTerminal || swallow.window ? true : swallow.plausible || swallowCaretHidden ? nil : false }     // (`plausible`: kể cả `hasOwnMarks`)
        var answer = swallow.verdict(typedBefore: typedBefore, caretUnmoved: swallowUnmoved || swallowCaretHidden || heldReleasedAt == keySerial)
        if answer != true, typedBefore, given.isEmpty, swallow.landable(caretUnmoved: swallowStill && !swallowCaretHidden), let landed = landingSwallowed() {
            // (Ô giữ chữ mà đã lỡ nhận ký tự xoá: phím đi nguyên văn, dọn cả đoạn một lần ngay sau nó — `SwallowedKeysWatch.mustClean`.)
            answer = !landed && swallow.mustClean ? nil : landed
        }
        if answer == nil, typedBefore, given.isEmpty, holdsTextAhead() { answer = false }
        if answer == false, swallow.placeUnknown { (answer, swallow.awaitsPlace) = (nil, true) }           // (phím đi nguyên văn, thấy đoạn văn rồi mới sửa)
        DebugLog.write("ô web (nuốt phím): lần sửa đầu của từ → \(answer.map { $0 ? "terminal" : "ô thường" } ?? "chưa nói được (\(swallow.proven ? "rào chưa kịp" : swallow.rangesPrint ? "chữ thay không nằm lại" : swallow.hasOwnMarks ? "trong ô có ký tự xoá đã đưa" : "con trỏ đứng yên")), phím đi nguyên văn")")
        if answer == true { DebugLog.event(swallowNumbers()) }
        return answer
    }

    /// Chromium, CHỈ trong lúc xử lý một phím: chữ vừa gõ có vào ô không (`SwallowedKeysWatch`: chỗ chèn). true: không, ô nuốt phím. Ngoài phím thì phần
    /// soạn được gửi cho trang ngay, và câu trả lời là con trỏ chứ không phải chỗ chèn: dòng lệnh của terminal bị sửa như một ô thường ("ls", ⏎, "DDungs"
    /// ra "DDúng").
    func landingSwallowed() -> Bool? {
        guard let client, inSwallowKey else { return nil }
        if forgotten != nil, forgottenGuess(client.selectedRange()) != nil { return nil }           // (chính trình duyệt đang không biết chỗ ấy)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "labNoLanding") { return nil }            // lượt đối chứng của IME Lab
        #endif
        let caret = client.selectedRange()
        guard caret.location != NSNotFound, caret.length == 0 else { return nil }
        // (InputMethodKit tự trả lời `markedRange` chứ không hỏi trình duyệt; bỏ phần soạn đi thì con trỏ trình duyệt báo chính là chỗ ấy. Lần thay có
        // vùng của phím này cũng cần nó đã được bỏ: còn phần soạn thì vùng thay bị bỏ qua — IME Lab 51254352399.)
        client.setMarkedText("\u{200B}", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
        client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
        let next = client.selectedRange()
        noteForgotten(next.location)
        let landed = next.location == NSNotFound || next.length > 0 ? nil : swallow.landed(caret: caret.location, next: next.location)
        DebugLog.write("ô web (nuốt phím): con trỏ \(caret.location), chỗ chèn \(next.location) — \(landed.map { $0 ? "trang không nhận chữ vừa gõ" : "trang đã nhận chữ vừa gõ" } ?? "chưa nói được")")
        return landed
    }

    /// Chromium, chỉ trong lúc xử lý một phím: ô có chữ SAU con trỏ, và chữ ấy là trang báo (`SwallowedKeysWatch.mayHoldAhead`).
    private func holdsTextAhead() -> Bool {
        guard let client, inSwallowKey else { return false }
        if forgotten != nil, forgottenGuess(client.selectedRange()) != nil { return false }
        let caret = client.selectedRange()
        guard caret.location != NSNotFound, caret.length == 0, caret.location > 0,
              client.attributedSubstring(from: NSRange(location: caret.location, length: 1))?.string.isEmpty == false else { return false }
        let n = min(8, caret.location)
        guard let before = client.attributedSubstring(from: NSRange(location: caret.location - n, length: n))?.string, swallow.mayHoldAhead(before: before) else { return false }
        client.setMarkedText("\u{200B}", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
        client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
        let next = client.selectedRange()
        noteForgotten(next.location)
        guard next.location == caret.location, next.length == 0 else { return false }
        swallow.holdsAhead()
        DebugLog.write("ô web (nuốt phím): trang báo có chữ sau con trỏ \(caret.location) — ô giữ chữ")
        return true
    }

    /// Trang báo có chữ nằm SAU con trỏ: ô đang giữ nội dung — không phải textarea ẩn của terminal (ô đó bị xoá trắng sau
    /// mỗi lần nhận, không bao giờ có gì sau con trỏ: IME Lab 46415473942, 135 / 135 phím). Trình soạn kiểu ProseMirror /
    /// TipTap (ô chat, ghi chú của Orca) luôn có dấu xuống dòng cuối đoạn sau con trỏ, ngay từ ký tự đầu tiên gõ vào ô rỗng
    /// (cùng lượt lab: "d" rồi "\n"); ô soạn mã (EditContext) có phần còn lại của văn bản. textarea / input rỗng thì không
    /// có — ở đó không kết luận được gì từ câu này. (Câu hỏi "ký tự ở điểm này trên màn hình" từng dùng ở đây chưa lần nào
    /// trả lời "có chữ" ở ô thường — IME Lab 46415469052 — nên đã bỏ.)
    private func textAfterCaret(_ caret: Int) -> Bool {
        guard let client, let after = client.attributedSubstring(from: NSRange(location: caret, length: 1))?.string else {
            return false
        }
        return !after.isEmpty
    }
    /// Ô Java trả lời mỗi câu hỏi qua luồng sự kiện của nó (một vòng đi-về). Trong lúc xử lý một phím, vị trí con trỏ chỉ đổi
    /// khi chính bộ gõ gửi chữ: nhớ câu trả lời tới lúc đó.
    var remembersSelection = false {
        didSet { remembered = nil }
    }
    private var remembered: (location: Int, length: Int)??
    /// Vùng chọn trình duyệt trả lời lần gần nhất, chưa sửa gì.
    private var browserSelection: NSRange?
    /// Câu trả lời `readWindow` vừa nhận ở đầu phím, chưa ai dùng và chưa gửi gì từ lúc đó: bước kế tiếp khỏi hỏi lại.
    private var handedSelection: NSRange?

    func selectedRange() -> (location: Int, length: Int)? {
        if remembersSelection, let remembered { return remembered }
        sendHeld()
        var result: (location: Int, length: Int)?
        browserSelection = nil
        let answer = handedSelection ?? client?.selectedRange()
        handedSelection = nil
        if let r = answer, r.location != NSNotFound {
            browserSelection = r
            result = (r.location, r.length)
            if let guess = forgottenGuess(r) { result = (guess.place + guess.last, 0) } else if let at = doubledAt(r) { result = (at, 0) }
        }
        // Gecko, sau khi bộ gõ chốt chữ cái của một lần dò: con trỏ trình duyệt trả lời là chỗ nó tự tính (chỗ bắt đầu + 1)
        // cho tới khi trang báo vùng chọn đổi. Bộ đệm chưa có chữ nào thì con trỏ của BỘ ĐỆM vẫn ở đầu ô — đó mới là thứ
        // phiên gõ được đọc (y như khi không có lần dò): terminal vẽ trong trang không bao giờ báo lại, và ô thường mà trang
        // xoá trắng sau ⏎ trong lúc báo chậm thì chuỗi kế tiếp bắt đầu ở đầu ô chứ không phải ở chỗ tự tính ấy.
        // Ô đã có chữ: chữ của lần dò đứng ngay trước con trỏ được trả lời thì con số ấy đúng; đứng sau vài đơn vị thì bù phần thiếu.
        // (Cả khi không biết nó đang tự tính: ô trống theo lần xem ở đầu phím thì con trỏ phải ở đầu ô. Tin nhầm một chỗ cũ là chuỗi bắt đầu ở đó, và
        // từ đó không lần sửa nào gửi đi được nữa — fx.sh thật trên Firefox, IME Lab 51258270716.)
        if geckoWatching, geckoCaretEmulated || gecko.looksEmpty, let r = result, r.location > 0, r.length == 0, let client {
            func unit(_ at: Int) -> String? { client.attributedSubstring(from: NSRange(location: at, length: 1))?.string }
            if (unit(0) ?? "").isEmpty {
                let marked = client.markedRange()
                if marked.location == NSNotFound || marked.length == 0 { result = (0, 0) }
            } else if (unit(r.location - 1) ?? "").isEmpty {
                // Ô ngắn hơn chỗ Gecko tự tính (xterm.js không giữ các chữ thường đã gõ): con trỏ thật ở cuối ô.
                var end = r.location - 1
                while end > max(1, r.location - 24), (unit(end - 1) ?? "").isEmpty { end -= 1 }
                result = (end, 0)
            } else if geckoCaretEmulated, geckoCaretShift > 0, r.location == geckoCaretAnswer {
                result = (r.location + geckoCaretShift, 0)
            } else if geckoCaretEmulated, let own = geckoCommitted, unit(r.location - 1) != own,
                      let missing = (1...3).first(where: { unit(r.location + $0 - 1) == own }) {
                geckoCaretShift = missing
                geckoCaretAnswer = r.location
                result = (r.location + missing, 0)
            } else {
                geckoCaretEmulated = false          // con trỏ trình duyệt trả lời khớp với bộ đệm — thôi hỏi thêm
            }
        }
        if remembersSelection { remembered = .some(result) }
        return result
    }

    /// Chromium: hỏi chỗ chèn của chữ kế tiếp xong (`landingSwallowed`) thì trình duyệt không còn nhớ con trỏ ở đâu — từ chữ gõ kế tiếp tới lần trang báo sau đó nó thôi đoán chữ, và con số nó trả lời chỉ tính từ độ dài
    /// chữ vừa đưa: một ký tự là 0, chuỗi hai ký tự là 1 (`_markedRange.location` là NSNotFound cộng thêm độ dài, rồi bị cắt còn 32 bit; từ Chromium 160 thì đúng chỗ). Ở ô thường chỉ vài mili giây; trang đứng hình đúng lúc ấy thì phiên gõ thấy "chữ lạ" và bỏ từ ("Ừ nhỉ" ra "Ừ nhir"). Ở xterm.js thì trang không báo gì nữa, mà chính
    /// các chữ đoán chồng ngược lên nhau là bằng chứng: máy chủ xa in lại chậm, "Đúng" nằm nguyên "D9u1ng". Nhớ hộ nó: chỗ chèn lúc hỏi, chữ đứng trước chỗ ấy, và các chữ đi thẳng
    /// từ đó, đặt đúng kiểu Chromium vẫn đoán.
    private var forgotten: (place: Int, head: String, typed: [String], first: String)?, forgottenSpan = 1
    private func noteForgotten(_ place: Int) {
        forgotten = nil
        guard place != NSNotFound, let client else { return }
        if place == 0 {
            // Google Docs: chữ đoán được chèn ở ngay đầu ô, trước dấu giữ chỗ. Ô nhập ẩn trống trơn của một terminal cũng vậy. Trang báo lại thì chữ đứng đầu ô không còn là chữ đoán ấy nữa.
            guard let first = client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string, !first.isEmpty, first != "_" else { return }
            forgotten = (0, "", [], first)
            return
        }
        let n = min(place, 24)
        guard let head = client.attributedSubstring(from: NSRange(location: place - n, length: n))?.string, head.utf16.count == n else { return }
        forgotten = (place, head, [], "")
    }
    /// `span`: độ dài của lần đưa chữ cuối cùng trong phím ấy.
    func typedWhileForgotten(_ text: String, span: Int) {
        if forgotten != nil, !text.isEmpty { forgotten?.typed.append(text); forgottenSpan = max(span, 1) }
    }
    /// Con trỏ có thể vừa được dời (click, phím di chuyển, phím tắt): số 0 trình duyệt trả lời giờ có thể là chỗ thật.
    func forgetForgotten() { forgotten = nil }
    /// Những gì Chromium đáng lẽ đang đoán: chữ nào cũng vào đúng chỗ con trỏ trang báo lần cuối, nên chữ gõ sau đứng trước. nil: trang đã báo lại (hay không phải nhớ hộ).
    private func forgottenGuess(_ sel: NSRange) -> (place: Int, last: Int, text: String)? {
        guard let f = forgotten, let client else { return nil }
        if f.typed.isEmpty, sel.location == f.place, sel.length == 0 { return nil }         // (vẫn trong phím vừa hỏi: nó chỉ quên khi chữ kế tiếp đi)
        let n = f.head.utf16.count
        let known = n > 0 ? client.attributedSubstring(from: NSRange(location: f.place - n, length: n))?.string == f.head
            : client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string == f.first
        guard sel.location == forgottenSpan - 1, sel.length == 0, known else {
            forgotten = nil
            return nil
        }
        return (f.place, f.typed.last?.utf16.count ?? 0, f.typed.reversed().joined())
    }
    /// Con trỏ của bộ đệm, và chữ trong nó (`forgotten`).
    func cachedSelection(_ client: Client) -> NSRange {
        let sel = client.selectedRange()
        guard forgotten != nil, let guess = forgottenGuess(sel) else { return sel }
        return NSRange(location: guess.place + guess.last, length: 0)
    }
    func cachedText(_ client: Client, _ location: Int, _ length: Int) -> String? {
        func read(_ at: Int, _ count: Int) -> String? { client.attributedSubstring(from: NSRange(location: at, length: count))?.string }
        guard forgotten != nil, let guess = forgottenGuess(client.selectedRange()), !guess.text.isEmpty, location + length > guess.place else { return read(location, length) }
        let units = Array(guess.text.utf16), from = max(location - guess.place, 0), to = location + length - guess.place
        func part(_ at: Int, _ count: Int) -> [UInt16]? { count <= 0 ? [] : read(at, count).map { Array($0.utf16) } }
        guard let before = part(location, guess.place - location), let after = part(guess.place + max(from - units.count, 0), to - max(from, units.count)) else { return nil }
        return String(decoding: before + (from < units.count ? Array(units[from..<min(to, units.count)]) : []) + after, as: UTF16.self)
    }

    func text(location: Int, length: Int) -> String? {
        sendHeld()
        if forgotten != nil, let client { return cachedText(client, location, length) }
        if let doubled, let client, location + length > doubled.at, doubledAt(client.selectedRange()) != nil {
            // (Chữ thừa chỉ có trong bộ đệm: đọc như thể không có nó.)
            let n = doubled.text.utf16.count
            guard location < doubled.at else { return client.attributedSubstring(from: NSRange(location: location + n, length: length))?.string }
            guard let whole = client.attributedSubstring(from: NSRange(location: location, length: length + n))?.string else { return nil }
            let units = Array(whole.utf16), head = doubled.at - location
            return units.count == length + n ? String(decoding: units[..<head] + units[(head + n)...], as: UTF16.self) : nil
        }
        guard let text = client?.attributedSubstring(from: NSRange(location: location, length: length))?.string else { return nil }
        // Gecko: trình soạn có định dạng (ô soạn thư của Gmail…) giữ dấu cách cuối dòng là U+00A0 và báo ra đúng như thế, còn bộ gõ nhớ nó là dấu cách vừa
        // gõ: so ra "chữ lạ" nên "lớn", dấu cách, ←, 2 còn nguyên số. Chromium tự đổi sẵn.
        return holdsSends && !canSettle ? text.replacingOccurrences(of: "\u{a0}", with: " ") : text
    }

    /// Chữ cái của lần dò ở Gecko đang soạn, hay vừa được chốt ngay trong phím đang xử lý (`TextClient.webCacheUnsettled`):
    /// trong lúc đang soạn Gecko trả lời vùng đó bằng chuỗi nó tự nhớ chứ không phải thứ trang đã báo — phiên gõ không tính
    /// gì trên bộ đệm lúc này (lần sửa được giữ lại vài chục mili giây, `Session.webEdit`).
    var webCacheUnsettled: Bool { geckoWatching && (gecko.probing || geckoCancelledInKey || (geckoTail != nil && !inSwallowKey)) }

    /// Chromium: ô đã có bằng chứng là ô nuốt phím, trang chưa báo gì từ đó (`TextClient.webSwallowProven`).
    var webSwallowProven: Bool { swallowWatching && swallow.proven }
    var webSwallowsNow: Bool { swallowWatching ? swallow.provenNow : geckoWatching && gecko.swallowed && !geckoCollision }
    var webCrowded: Bool { swallowWatching && swallow.crowded }
    var webCrowdedTerminal: Bool { webCrowded && (swallow.known || enteredTerminal) }
    // (Chỉ hỏi ở ⏎ ⇥, cơ hội cuối để sửa dòng ấy: bằng chứng ở chính dòng này mà thiếu rào thì cũng dùng được, như ở `lastChance`.)
    var webCrowdUnproven: Bool { webCrowded && !swallow.known && !swallow.proven }
    /// ⏎ vừa gõ ở một terminal vẽ trong trang, và từ đó phím nào cũng tới dồn cục (`keysCrowd`, `keysClose`).
    var enteredTerminal = false
    /// Chromium: ô có thể là ô nuốt phím (`TextClient.webMayEatKeys`).
    func webMayEatKeys(typedBefore: Bool) -> Bool {
        swallowWatching && !swallow.keepsText && (swallow.plausible || swallowCaretHidden || !typedBefore)
    }
    var webRangesPrinted: Bool { swallowWatching && swallow.rangesPrint }
    var webKeepsNothing: Bool { swallowWatching && (swallow.keepsNothing || swallow.clearsItself) }
    var webCaretFollows: Bool { swallowWatching && (swallowCaretHidden || swallowCaretFollows) }
    func webRangePrints(location: Int, length: Int) -> Bool {
        guard swallowWatching, swallow.takesRange(at: location, length: length) else { return false }
        // Phím ngay trước còn đang bị giữ? (Cùng một phím gõ hai lần thì nó đã được nhả.) Ngoài lúc xử lý phím: chính phím cuối.
        guard let key = inSwallowKey ? previousKey : currentKey else { return true }
        if inSwallowKey, key == currentKey { return !keyRepeats }
        // (Phím chữ thì không biết được: coi như đã nhả. Con trỏ trên màn hình của xterm.js nói lại cho đúng: `webColumns`.)
        return !Self.isDown(key)
    }
    /// macOS chỉ trả lời thật với các phím KHÔNG ra chữ: ứng dụng không có quyền Input Monitoring thì phím chữ nào cũng "đang nhả". Với phím chữ phải tính
    /// giờ (`longestPress`).
    private static func isDown(_ key: UInt16) -> Bool { CGEventSource.keyState(.combinedSessionState, key: key) }
    /// Giữ một phím tới chừng này giây thì nó đã lặp.
    private static let longestPress = 0.3
    /// Phím gần nhất còn có thể đang bị giữ.
    var lastKeyMayBeHeld: Bool { (currentKey.map(Self.isDown) ?? false) || currentTime() - currentPressedAt < Self.longestPress }
    /// Phím đang xử lý (hay vừa xử lý), và phím ngay trước nó; lúc chúng được bấm.
    private var currentKey: UInt16?, previousKey: UInt16?, keyRepeats = false
    private var currentPressedAt = -Double.infinity
    /// Các phím đang tới dồn một cục, phím sau đang đứng ngay sau phím này: nó tới trễ và sát ngay sau phím trước, hay ứng dụng vừa đứng hình — nó trễ hơn hẳn phím trước, lâu tới mức ở nhịp
    /// đang gõ thì phím sau đã được bấm rồi. Máy chỉ chậm đều (phím nào cũng trễ như nhau, cách nhau như lúc bấm) thì không phải.
    /// (macOS 27 cho bộ gõ giờ của phím là lúc phím TỚI bộ gõ, không phải lúc bấm — đo 01/01/2027: trang thấy phím trễ 115 ms, bộ gõ thấy 0,7 —: ở đó phím nào cũng "không trễ".)
    private(set) var keysCrowd = false
    /// Phím này tới sát ngay sau phím trước — hay ngay sau khi bộ gõ chờ xong ở phím trước (`waitedUntil`), lúc nó đã đứng đợi sẵn —: dồn cục thật, hay chỉ là gõ rất nhanh.
    private(set) var keysClose = false
    private var waitedUntil = -Double.infinity
    /// Lúc trang vừa trả lời một câu sau khi bắt đợi lâu hơn `hang`: nó vừa đứng hình, và phím bấm trong lúc ấy đang xếp hàng.
    private var hungAt = -Double.infinity
    private static let hang = 0.08
    /// Hai phím tới sát nhau tới mức không tay nào gõ được.
    private static let queued = 0.015
    private func answeredAfter(_ took: Double) { if took > Self.hang { hungAt = ProcessInfo.processInfo.systemUptime } }
    private var arrivedAt = -Double.infinity, arrivedLate = 0.0
    private var pressGaps: [Double] = []
    private static let crowdGap = 0.035, crowdLate = 0.02, crowdJump = 0.03, quickestTyping = 0.045
    func keyArrived(_ event: NSEvent) {
        let now = ProcessInfo.processInfo.systemUptime, late = now - event.timestamp
        let pace = max(Self.quickestTyping, (pressGaps.min() ?? 0.1) * 0.8)
        keysCrowd = (0..<30).contains(late) && ((late > Self.crowdLate && now - arrivedAt < Self.crowdGap) || (late > pace && late - arrivedLate > Self.crowdJump))
        // (Gõ nhanh đều tay, 30 ms một phím, thì không phải: coi là vậy thì phím nào cũng phải đợi thêm một nhịp, chữ hiện ra muộn dần.)
        keysClose = now - arrivedAt < Self.queued || (keysClose || keysCrowd || now - hungAt < 0.5) && (now - arrivedAt < Self.crowdGap || now - waitedUntil < Self.crowdLate)
        (arrivedAt, arrivedLate) = (now, late)
        if currentPressedAt.isFinite, !event.isARepeat { pressGaps = Array((pressGaps + [event.timestamp - currentPressedAt]).suffix(5)) }
        let pointer = NSEvent.mouseLocation
        webPointerMoved = pointerAtKey.map { hypot($0.x - pointer.x, $0.y - pointer.y) > 8 } ?? false
        pointerAtKey = pointer
        keySerial &+= 1
        previousKey = currentKey
        currentPressedAt = event.timestamp
        currentKey = event.keyCode
        keyRepeats = event.isARepeat
        webKeyErases = event.keyCode == 51 || event.keyCode == 117
        keyMoves = Self.idleWhenEmpty(event, virgin: fieldVirgin)
    }
    var webKeepsText: Bool { geckoWatching && gecko.keepsSome }
    /// Gecko: lần sửa của phím đang xử lý phải đúng cho cả terminal lẫn ô thường (`TextClient.webFitsBoth`): ô còn trống theo bộ đệm mà chữ gần nhất đã
    /// vào ô hơn một nhịp vẽ trước (ô thường đang chạy bình thường thì đã báo), hay ô nhiều phần là terminal vừa có bằng chứng.
    var webFitsBoth: Bool {
        guard geckoWatching, inSwallowKey, !geckoCollision, given.isEmpty, !gecko.lettersSeen,
              gecko.looksEmpty || gecko.maybeXterm else { return false }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "labNoBothWays") { return false }          // lượt đối chứng của IME Lab
        #endif
        return true
    }
    var webUnproven: Bool { swallowWatching && !swallow.keepsText }
    /// Vừa quay lại đúng chỗ đã rời một terminal vẽ trong trang.
    var cameBack = false
    var webWasTerminal: Bool { webUnproven && (cameBack || swallow.clearsItself) }
    var webAmbiguous: Bool { webUnproven && swallowCaretHidden }
    /// VS Code và họ hàng, ô không có con trỏ trên màn hình: Chromium trả lời một ô 1×12 ở góc trên bên trái của KHUNG chứa ô (đo: terminal (0, 737), ô chat của extension (309, 672) — IME Lab
    /// 51943081633).
    var vscode = false
    var webInChildFrame: Bool {
        guard vscode, webAmbiguous, let rect = webCaretRect, Self.noCaret(rect) else { return false }
        return WindowCorner.isInside(rect, host)
    }
    var webLikelyTerminal: Bool { geckoWatching && gecko.likely }
    func webLookAgain() { lookAgain?() }
    var webAnswersLate: Bool {
        guard swallowWatching, !swallow.keepsText else { return false }
        return inSwallowKey ? swallowLate : swallow.barrierAge(at: ProcessInfo.processInfo.systemUptime) == nil
    }
    /// Ở phím đang xử lý: bộ đệm trông như ô nuốt phím, phím trước đã gõ hơn `swallowLateAfter` giây mà trang chưa xử lý xong nó. (Trang bình
    /// thường trả lời trong 17–21 ms.)
    var swallowLate = false
    static let swallowLateAfter = 0.035
    var lookAgain: (() -> Void)?
    /// Xem `TextClient.webNeverShown`. (Ở đầu phím đã đọc ô; giữa hai phím thì theo lần đọc ấy.)
    var webNeverShown: Bool { geckoWatching && !gecko.lettersSeen && (gecko.looksEmpty || gecko.maybeXterm) }
    var webOwesText: Bool { geckoWatching && gecko.owesText }
    var webWiped: Bool { geckoWatching && gecko.wiped }
    var webReportsAll: Bool { !canSettle }
    func webFieldWasCleared() { if swallowWatching { swallow.fieldCleared() } }
    func webFieldIsSame() {
        guard swallowWatching, !swallow.keepsText else { return }
        swallow.sameField(now: ProcessInfo.processInfo.systemUptime)
        if swallow.keepsText { swallowCaretHidden = false }
    }
    var webCaretStill: Bool {
        guard swallowWatching, !swallow.keepsText, !swallow.pageReported, let before = swallowPlaceBefore, let client else { return false }
        let sel = client.selectedRange()
        guard sel.location != NSNotFound else { return false }
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: sel.location, lineHeightRectangle: &rect)
        return rect == before
    }
    /// Chỗ con trỏ trước chữ đứng ngay trước phím dấu đang bị giữ lại; chữ ấy có rộng không (m, w).
    private var heldFrom: NSRect?
    /// … và lúc phím dấu ấy tới; ở phím nào.
    private var heldMid: NSRect?
    private var heldSerial = 0
    /// Từ đó đã có lúc thấy con trỏ dời: giờ nó lại ở chỗ cũ thì là vì trang vừa tự xoá trắng ô, không phải vì ô không có con trỏ thật.
    private var heldMoved = false
    /// Con trỏ đi bao xa kể từ trước chữ đứng ngay trước phím dấu ấy, theo chiều cao dòng. nil: không so được.
    private func heldTravel() -> Double? {
        guard let from = heldFrom, let client else { return nil }
        let sel = client.selectedRange()
        guard sel.location != NSNotFound else { return nil }
        var now = NSRect.zero
        _ = client.attributes(forCharacterIndex: sel.location, lineHeightRectangle: &now)
        guard now.size.height > 0, now.size.height == from.size.height, abs(now.origin.y - from.origin.y) < 1, !Self.noCaret(now) else { return nil }
        let moved = Double(now.origin.x - from.origin.x)
        if abs(moved) >= 1 { heldMoved = true }
        return abs(moved) < 1 ? 0 : moved / Double(now.size.height)
    }
    /// Phím bị giữ đã được đưa vào ô: con trỏ có còn như ở một terminal không (`SwallowedKeysWatch.releasedLooksOdd`).
    func noteReleasedCaret() {
        guard swallowWatching, swallow.heldReleased else { return }
        let travel = heldTravel()
        swallow.releasedLooksOdd = travel.map { $0 == 0 ? !heldMoved : $0 >= (heldAfterWide ? 0.95 : 0.72) } ?? false
    }
    /// Từ lúc bộ gõ được gắn vào ô, hay có click: chỗ con trỏ ở đầu mỗi phím, chừng nào phím nào cũng chỉ gõ thêm đúng một chữ. nil: đã có phím khác, không còn đếm được.
    private var stepPlaces: [NSRect]? = []
    /// `settled`: không còn chữ nào gõ trước đó mà trang chưa vẽ ra (ô vừa được gắn, hay trang đã xử lý xong phím cuối từ lâu). Còn thì chữ hiện ra muộn sẽ lẫn vào số đếm.
    func stepsRestart(settled: Bool = true) { stepPlaces = settled ? [] : nil }
    /// Phím vừa xử lý xong: gõ thêm đúng một chữ, bị giữ lại chưa đưa gì vào ô, hay gì khác.
    func stepEnded(typedOne: Bool, held: Bool) {
        guard !held else { return }
        guard typedOne, let place = swallowPlaceAtLastKey, let count = stepPlaces?.count, count < 12 else { stepPlaces = nil; return }
        stepPlaces?.append(place)
    }
    /// Bề rộng một ô, nếu từ chữ đầu tiên tới giờ (con trỏ đang ở `last`) MỖI chữ đã gõ đều đưa con trỏ đi đúng một ô như nhau, như trong terminal. Phải đếm đủ từng chữ:
    /// trang chậm thì con trỏ dời lúc này có thể là của chữ gõ TRƯỚC đó, và ô thường cũng có thể dùng phông chữ rộng đều.
    private func evenCell(upTo last: NSRect?) -> Double? {
        guard let last, let places = stepPlaces, let first = places.first, last.height > 0 else { return nil }
        let all = places + [last]
        let cell = Double(last.origin.x - first.origin.x) / Double(places.count)
        guard (0.38...0.66).contains(cell / Double(last.height)) else { return nil }
        for (i, place) in all.enumerated() {
            guard place.height == last.height, abs(place.origin.y - last.origin.y) < 1,
                  abs(Double(place.origin.x - first.origin.x) - Double(i) * cell) < 1 else { return nil }
        }
        return cell
    }
    var webCapitalsOnly: Bool {
        swallowWatching && inSwallowKey && !swallowCaretHidden && swallow.maybeXterm && evenCell(upTo: swallowPlaceAtLastKey) != nil
    }
    /// Phím dấu đang bị giữ lại mà con trỏ vẫn đi thêm đúng một ô nữa: trang đã in nó. (Ô giữ chữ thì con trỏ không thể đi quá số chữ đã gõ.)
    var heldKeyPrinted: Bool {
        guard swallowWatching, !swallow.keepsText, keySerial - heldSerial <= 1, let mid = heldMid, let cell = evenCell(upTo: mid), let client else { return false }
        let sel = client.selectedRange()
        guard sel.location != NSNotFound else { return false }
        var now = NSRect.zero
        _ = client.attributes(forCharacterIndex: sel.location, lineHeightRectangle: &now)
        return now.height == mid.height && abs(now.origin.y - mid.origin.y) < 1 && abs(Double(now.origin.x - mid.origin.x) - cell) < 1
    }
    private var heldAfterWide = false, heldAfterCapital = false
    /// Phím mà trong lúc xử lý nó (hay ngay sau nó) một phím bị giữ vừa được đưa vào ô nguyên văn vì con trỏ cho thấy ô có thể là terminal.
    private var heldReleasedAt: Int?
    func webHeldKeyReleased() {
        heldReleasedAt = keySerial
        swallow.releasesHeldKey()
    }
    func webHolds(_ key: Character, after letter: Character?) {
        // (Phím chữ hoa — "DD", "UW" — thì fx.sh in ở keydown, xterm.js thì không: đưa nó vào rồi cũng không biết dòng lệnh có mấy chữ.)
        heldFrom = swallowWatching && swallowTypedOne && !swallowCaretHidden && !key.isUppercase ? swallowPlaceBefore : nil
        heldMid = swallowPlaceAtLastKey
        heldMoved = false
        heldSerial = keySerial
        heldAfterWide = letter.map { "mwMW".contains($0) } ?? false
        heldAfterCapital = letter?.isUppercase ?? false
        if let from = heldFrom, let mid = heldMid, abs(mid.origin.x - from.origin.x) >= 1 { heldMoved = true }
    }
    var webCaretOddWhileHeld: Bool? {
        guard swallowWatching, !swallow.keepsText, heldFrom != nil, let travel = heldTravel() else { return false }
        if travel == 0 { return !heldMoved }
        // (Một chữ thường rộng nhất chừng nửa chiều cao dòng, m và w chừng tám phần mười; hai ô của terminal thì từ tám phần mười tới một lần ba.)
        // (Chữ hoa thì xterm.js giữ lại trong ô như một ô thường: đưa phím ấy vào cũng không biết thêm được gì.)
        // (… trừ khi nó vừa đi thêm đúng một ô: trang đã in phím ấy. Lần xem kế tiếp kết luận — `heldKeyPrinted`.)
        if (heldAfterWide ? 0.95 : 0.72)...1.5 ~= travel { return heldAfterCapital ? (heldKeyPrinted ? nil : false) : true }
        // Mới dời một chữ: của ô giữ chữ — hay terminal đã in phím dấu mà chưa vẽ lại. Trang vẽ lại ở khung hình kế tiếp sau khi nó trả lời.
        if !inSwallowKey, let age = swallow.barrierAge(at: ProcessInfo.processInfo.systemUptime), age < 0.02 { return nil }
        return false
    }
    var webCaretPlace: (x: Double, y: Double)? {
        guard let rect = webCaretRect, rect.size.height > 0, !Self.noCaret(rect) else { return nil }
        return (Double(rect.origin.x), Double(rect.origin.y))
    }
    var webCaretHidden: Bool { webCaretRect.map(Self.noCaret) ?? false }
    /// Con trỏ chuột đã dời quá 8 điểm từ phím ngay trước (cả khi máy đang được điều khiển từ xa, lúc macOS không đếm cú bấm nào).
    private(set) var webPointerMoved = false
    var webPointerAway: Bool {
        let now = NSEvent.mouseLocation
        return pointerAtKey.map { hypot($0.x - now.x, $0.y - now.y) > 8 } ?? false
    }
    private var pointerAtKey: NSPoint?
    /// (Một chữ rộng không quá chiều cao con trỏ.)
    var webCaretLeaped: Bool {
        guard let old = swallowPlaceAtLastKey, old.size.height > 0, !Self.noCaret(old), let now = webCaretRect, now.size.height > 0, !Self.noCaret(now) else { return false }
        return abs(now.origin.x - old.origin.x) > old.size.height * 1.2 || abs(now.origin.y - old.origin.y) > 4
    }
    /// `SwallowedKeysWatch.caretFollows`, theo chỗ con trỏ vừa đọc. Phải đọc nó TRƯỚC khi đọc bộ đệm: khung chat ghi lại chữ rồi mới tới con trỏ, nên con trỏ đã dời mà đọc chữ sau đó vẫn chưa có gì thì đúng là trang không báo gì.
    func caretFollows(_ now: NSRect?) -> Bool {
        guard swallow.awaitsCaret, let now, let from = untoldFrom, !Self.noCaret(from), !Self.noCaret(now), now.height == from.height, abs(now.minY - from.minY) < 1 else { return false }
        return now.minX - from.minX >= 2
    }
    var webCaretRect: NSRect? {
        guard canSettle, let client else { return nil }
        let sel = client.selectedRange()
        guard sel.location != NSNotFound else { return nil }
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: sel.location, lineHeightRectangle: &rect)
        return rect
    }
    var insertCaret: (x: Double, y: Double, height: Double)? {
        guard let client else { return nil }
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        guard rect.size.height > 0 else { return nil }
        return (Double(rect.origin.x), Double(rect.origin.y), Double(rect.size.height))
    }
    var webHoldsText: Bool {
        if swallowWatching {
            return swallow.keepsText || !(swallow.plausible || swallow.keepsSome || swallow.hasOwnMarks || swallow.proven || swallow.drawsItself || swallow.misleads)
        }
        if xtermForwards { return forwarding.plainSeen }
        return !geckoWatching || gecko.lettersSeen || !(gecko.looksEmpty || gecko.maybeXterm || gecko.keepsSome || gecko.latched)
    }
    var webKeyDoesNothing: Bool { geckoWatching && inSwallowKey && keyMoves && gecko.untouched }
    /// Mũi tên, Home, End, Page Up / Down, không kèm phím bổ trợ.
    private var keyMoves = false
    private(set) var webKeyErases = false
    static let moves: Set<UInt16> = [123, 124, 125, 126, 115, 119, 116, 121]
    /// Phím không làm gì được trong một ô trống trơn: mũi tên, Home, End…; ⌫, ⌦ (cả khi kèm ⌥, ⌘); ⌘A. (Người ta hay bấm ⌘A ⌫ trước khi gõ, ô có gì hay không cũng vậy. Coi đó là những phím không biết tác dụng thì từ đầu tiên
    /// phải chờ trang báo, và ở một trang còn đang tải con số nằm lộ ra 0,2 giây — Wikipedia, Gemini ở Zen, 02/01/2027.)
    /// `virgin`: chưa phím nào đưa gì vào ô từ lúc nó được gắn. ⌫, ⌦, ⌘A thì phải vậy: trang chậm còn cho thấy một ô trống trong lúc các chữ vừa gõ đang trên đường tới, và lúc ấy ⌫ xoá thật ("5_ddi" ⌫ ⌫ ở Gecko, trang bận 100 ms mỗi phím: mọi lần sửa
    /// sau đó lệch hai chỗ — mô phỏng, 02/01/2027).
    static func idleWhenEmpty(_ event: NSEvent, virgin: Bool) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if moves.contains(event.keyCode) { return flags.isEmpty }
        guard virgin else { return false }
        if event.keyCode == 51 || event.keyCode == 117 { return !flags.contains(.control) }
        return flags == .command && event.charactersIgnoringModifiers?.lowercased() == "a"
    }
    /// Trình duyệt này đã gặp terminal kiểu fx.sh có cùng chiều cao dòng với ô đang gõ (`GeckoTerminalPlaces.met`): không đợi gì cả, lần sửa đầu tiên
    /// đã phải đúng.
    var geckoMet = false
    /// Lúc phím gần nhất đưa chữ vào ô (Gecko) được xử lý xong.
    var geckoTyped: Double?
    /// Từ lúc ô còn trống, bộ gõ đã đưa chữ vào nó (không chỉ phím đi thẳng), và chỗ con trỏ lúc chữ đầu tiên được gửi.
    var geckoGave = false
    var geckoHome = NSRect.zero
    /// Chỗ con trỏ lúc chữ đầu tiên được gõ vào một ô rỗng chưa biết là gì (`GeckoPlainPlaces`).
    var geckoStart: NSRect?
    /// Chỗ vừa được nhớ là của terminal kiểu fx.sh trong lần gắn này (`GeckoTerminalPlaces.note`).
    var geckoNoted: NSRect?
    var webTakesTextBeforeReturn: Bool { !(swallowWatching && (swallowNeedsKey || returnTravels)) }
    /// ⏎ này sửa cả dòng lệnh ở một terminal chưa biết loại nào (`Session.repairWebLineAtReturn`), và có thể là xterm.js: chuỗi sửa phải mang luôn nó.
    var returnTravels = false
    /// `settleDocs` vừa hoãn lần sửa của nó, đợi trang cho thấy đủ chữ.
    var docsWaits = false
    /// Chromium: từ đầu phím gần nhất tới giờ trang chưa báo gì (`TextClient.webPageSilent`).
    func webPageSilent() -> Bool {
        guard swallowWatching, let client else { return false }
        sendHeld()
        let sel = cachedSelection(client)
        let watch = swallow             // (bản sao: xem `onCopy`)
        return watch.silent(caret: sel.location != NSNotFound && sel.length == 0 ? sel.location : nil) { cachedText(client, $0, $1) }
    }

    /// Chữ cái của lần dò vừa chốt mà bộ đệm còn có thể đang cho thấy một mình ở đầu ô (`TextClient.webEcho`).
    var webEcho: String? { geckoWatching ? gecko.echoOwn : nil }

    /// Chốt chữ cái bộ gõ đang soạn hộ phím — đúng ký tự người dùng đã gõ. Trình duyệt đã tự chốt nó rồi (không còn gì đang
    /// soạn) thì thôi: chèn nữa là ra hai lần.
    func commitGeckoOwn(_ client: Client) {
        guard geckoOwn != nil else { return }
        let marked = client.markedRange()
        // Phím có thể chen vào đúng lúc hỏi câu trên và tự chốt chữ này (`keySerial`): lấy nó ngay trước khi chèn, không hỏi gì ở giữa — không
        // thì chữ của phím ấy vào ô trước nó.
        guard let own = geckoOwn else { return }
        geckoOwn = nil
        guard marked.location != NSNotFound, marked.length > 0 else { return }
        if own == GeckoSwallowWatch.blankOwn {
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)       // (lần dò lúc nghỉ tay: không chữ nào của ai)
            geckoCommitted = nil
        } else {
            client.insertText(own, replacementRange: notFound)
            geckoCommitted = own
        }
        geckoCaretShift = 0
        geckoCaretEmulated = true
    }

    /// Lần dò đang chờ một trang chậm (`GeckoSwallowWatch.patientDwell`); và chữ của nó còn được giữ tới cuối phím đang xử lý.
    var geckoPatient = false, geckoHoldsOwn = false
    /// Chữ còn giữ ấy, để chốt chung một lần với `next`. Rỗng: không có.
    func takeHeldOwn(then next: String) -> String {
        guard geckoHoldsOwn, let own = geckoOwn else { return "" }
        geckoHoldsOwn = false
        geckoOwn = nil
        geckoCommitted = next
        geckoCaretShift = 0
        geckoCaretEmulated = true
        return own == GeckoSwallowWatch.blankOwn ? "" : own
    }

    /// Chữ cái của lần dò còn đang soạn mà bộ gõ sắp đưa chữ khác vào ô (hẹn giờ của phiên gõ): chốt nó trước, lần dò bỏ.
    private func commitGeckoProbeBeforeEdit() {
        geckoTailNow()
        if geckoHoldsOwn, let client {
            geckoHoldsOwn = false
            commitGeckoOwn(client)
            return
        }
        guard geckoWatching, gecko.probing, let client else { return }
        commitGeckoOwn(client)
        geckoEpoch &+= 1                 // hẹn giờ chốt của lần dò này không còn việc gì
        gecko.interrupted()
        DebugLog.event("ô web Gecko: bộ gõ sắp đưa chữ vào ô lúc chữ cái của lần dò còn đang soạn — chốt nó trước")
    }

    func replaceText(location: Int, length: Int, with text: String) {
        commitGeckoProbeBeforeEdit()
        remembered = nil
        given += text
        if carriesHidden, inSwallowKey, !text.isEmpty { return replaceHidingKey(location: location, length: length, with: text) }
        if !inSwallowKey { editedBefore = true }
        replacedInKey = true
        if swallowWatching { swallow.replaced(at: location, length: length, with: text, now: ProcessInfo.processInfo.systemUptime) }
        if geckoWatching { gecko.replaced(at: location, length: length, with: text) }
        if javaHelper {
            client?.insertText(JavaWire.encode(location: location, length: length, text: text), replacementRange: notFound)
            return
        }
        if text.isEmpty, geckoWatching { return erase(location, length) }       // (InputMethodKit không chuyển chuỗi rỗng đi)
        // Vùng thay trùng khít vùng chọn mà Gecko đang nhớ thì nó không bảo trang chọn lại, chỉ chèn chữ. Vùng chọn ấy có khi chỉ là lúc giữa chừng một lần sửa trước mà trang chậm
        // báo đúng khi đó: chữ rơi vào con trỏ thật của trang, thành thừa. Dời con trỏ Gecko nhớ đi trước đã.
        if geckoWatching, length > 0, browserSelection == NSRange(location: location, length: length) { erase(location, 0) }
        send { $0.insertText(text, replacementRange: NSRange(location: location, length: length)) }
    }

    func replaceBothWays(location: Int, length: Int, marks: String, with text: String) {
        remembered = nil
        given += text
        replacedInKey = true
        // xterm.js đọc ô nhập một nhịp (setTimeout 0) sau `compositionend`, và nếu lúc ấy một lần soạn khác đã bắt đầu thì nó lấy chữ tới một chỗ còn sót từ lần soạn nào trước đó: ký tự không bề rộng đang soạn, có khi cả chữ "x" còn nằm lại
        // trong ô, lọt lên dòng lệnh — "Đú‹200B›ng", "rô x‹200B›ồi" (Firefox, Zen, LibreWolf, 6 / 300 — IME Lab 53233149616; bắt được từng sự kiện ở Zen 02/01/2027). Hai lần soạn vì thế không được đi liền nhau: lần thứ hai, việc đưa con trỏ về
        // cuối, đợi lần thứ nhất xong hẳn (`geckoTail`).
        // (Gộp cả hai thành một lần soạn, chốt bằng đúng chữ phải còn lại, thì hỏng: phím kế tiếp mà tới ngay thì xterm.js gửi luôn phần chốt ấy, "Cấpấp"; và trong ô của nó không còn gì khác một ô thường, bộ gõ không nhận ra terminal nữa —
        // người rà, 02/01/2027.)
        if let tail = geckoTail, inSwallowKey, location >= tail.from, location + length == tail.at, tail.text.utf16.count == tail.at - tail.from {
            // Phím dấu tới trong lúc lần thứ hai ấy còn đang đợi: con trỏ đang đứng TRƯỚC chữ của lần sửa trước. Không được đưa nó về đã — sau một lần soạn thì mọi chữ chèn trong cùng phím cũng thành phần soạn, và Gecko bỏ các ký tự xoá trong đó
            // ("U72" ra "ƯỪ"). Chèn ngay ở đây, cả phần của lần trước, rồi bỏ hai đoạn thừa ở hai bên: con trỏ nằm đúng cuối, không còn gì phải đợi.
            geckoTail = nil
            let old = Array(tail.text.utf16), kept = String(decoding: old[..<(location - tail.from)], as: UTF16.self)
            let marks = marks + String(repeating: "\u{7F}", count: kept.count), text = kept + text
            gecko.replacedBothWays(at: tail.from, length: old.count, marks: marks, with: text)
            DebugLog.write("ô web Gecko: lần sửa đúng cả hai khả năng, gộp lần trước, thay \(old.count) đơn vị ở \(tail.from)")
            send { [notFound] in $0.insertText(marks + text, replacementRange: notFound) }
            erase(tail.from, marks.utf16.count)
            erase(tail.from + text.utf16.count, old.count)
        } else {
            geckoTailNow()
            gecko.replacedBothWays(at: location, length: length, marks: marks, with: text)
            DebugLog.write("ô web Gecko: lần sửa đúng cả hai khả năng, thay \(length) đơn vị ở \(location)")
            send { [notFound] in $0.insertText(marks + text, replacementRange: notFound) }
            erase(location, length + marks.utf16.count)
            let key = keySerial
            geckoTail = (location + text.utf16.count, key, location, text)
            // (Phím đang dồn cục thì không có lúc nào để đợi, mà lần soạn đặt ở đầu phím kế tiếp lại làm mất chữ của phím ấy: "af " ra "à" thiếu dấu cách — người rà, 02/01/2027.)
            if keysCrowd || keysClose { geckoTailNow() } else { schedule(after: Self.tailAfter) { [weak self] in if self?.geckoTail?.key == key { self?.geckoTailNow() } } }
        }
        // Con trỏ Gecko trả lời từ giờ là chỗ nó tự tính, tới khi trang báo (như sau lần chốt của một lần dò).
        geckoCommitted = nil
        geckoCaretShift = 0
        geckoCaretEmulated = true
    }

    /// Lần soạn thứ hai của `replaceBothWays` đang đợi: con trỏ phải về chỗ nào. Phím kế tiếp tới trước thì làm ngay đầu phím ấy. `from`, `text`: con trỏ đang đứng ở đâu, và các chữ đứng ngay sau nó, tới `at`.
    private var geckoTail: (at: Int, key: Int, from: Int, text: String)?
    private static let tailAfter = 0.012
    var geckoTailWaits: Bool { geckoTail != nil }
    @discardableResult
    func geckoTailNow() -> Bool {
        guard let tail = geckoTail else { return false }
        geckoTail = nil
        erase(tail.at, 0)
        return true
    }

    /// Gecko, WebKit: ô đang cho thấy đúng những gì ô nhận chữ ẩn của Google Docs, Slides cho thấy.
    func showsWindow() -> Bool {
        guard let client else { return false }
        let sel = client.selectedRange()
        if !(client is KeyClient) { handedSelection = sel }         // (ô web: `KeyClient` tự nhớ, và tự quên ở mỗi lần gửi)
        var watch = window              // (bản chép: một phím khác có thể được xử lý trọn vẹn trong lúc ô trả lời)
        let shows = watch.look(location: sel.location, length: sel.length, gecko: windowInGecko, head: { n in
            client.attributedSubstring(from: NSRange(location: 0, length: n)).flatMap { $0.length == n ? $0.string : nil }
        }, isOffstage: {
            var rect = NSRect.zero
            _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
            let frames = NSScreen.screens.map(\.frame)
            guard let low = frames.map(\.minY).min(), let high = frames.map(\.maxY).max(), rect.origin.y > high else {
                DebugLog.write("ô trống: con trỏ ở (\(Int(rect.origin.x)),\(Int(rect.origin.y)),\(Int(rect.size.height))) — trên màn hình")
                return false
            }
            let away = EditWindow.offstage(bottom: Double(rect.origin.y), height: Double(rect.size.height), screen: Double(low)...Double(high))
            DebugLog.write("ô trống: con trỏ ở (\(Int(rect.origin.x)),\(Int(rect.origin.y)),\(Int(rect.size.height))) — chỗ của ô ẩn Google Docs: \(away)")
            return away
        })
        window = watch
        return shows
    }
    var window = EditWindowWatch()
    var windowInGecko = false
    /// Gecko: trong tài liệu có gì, nếu ô đang gõ là ô ẩn của Google Docs mà chưa có gì cho biết điều đó.
    var docs = DocsLedger()
    /// Phím đầu tiên từ lúc bộ gõ được gắn: chỉ ô còn trống trơn mới có thể là ô ấy lúc vừa tải.
    func beginDocs(_ client: Client) {
        let sel = client.selectedRange()
        if sel.location == 0, sel.length == 0, (client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string ?? "").isEmpty { docs.begin() }
    }
    var windowEditsLeadKey: Bool { !windowInGecko }
    var webIsWindow: Bool { swallowWatching && swallow.placeholder }
    /// Chromium: phím vừa rồi đã làm trang phơi cả đoạn văn ra — phím này bắt đầu như sau một cú click.
    var windowJustOpened = false
    /// Vừa làm trang phơi chữ ra, từ lúc nào; chưa thấy nó đâu. Mọi vị trí lúc này đều là đoán: phím đi thẳng, thấy đoạn văn rồi thì sửa một lần (`settleDocs`).
    var docsOpenedAt: Double?
    static let docsPatience = 1.5
    /// Kiểu gõ của các phím đã ghi trong sổ (`KeyStory`): đổi giữa chừng thì sổ không tính lại được nữa.
    var storyOptions: EngineOptions?
    /// Phiên gõ đang theo đúng chữ trong tài liệu, lúc trang còn giấu nó (`GTVInputController.settleDocs`).
    var docsFollowing = false

    /// Google Docs ở Chromium: ký tự ngăn cách `typed` đi kèm một ký tự trang lọc bỏ (`EditWindow`).
    func openWindow(typing typed: String) {
        windowJustOpened = true
        docsFollowing = false
        docsOpenedAt = ProcessInfo.processInfo.systemUptime
        insertText(typed + EditWindow.eraser)
        swallow.windowOpened()
    }

    func replaceInWindow(deleting count: Int, with text: String) -> Bool {
        // Chỉ thêm chữ, và trang nhận nó như một phím gõ thẳng. (Chromium: nhiều ký tự một lần mà không kèm vùng thì trang thấy phím 229 và phơi cả đoạn văn ra giữa chừng.)
        if count == 0, windowInGecko || text.utf16.count == 1 {
            insertText(text)
            return true
        }
        if swallowWatching { swallow.gaveInWindow(text, deleting: count) }
        remembered = nil
        given += text
        replacedInKey = true
        guard count > 0 else {
            send { $0.insertText(text, replacementRange: NSRange(location: 1, length: 0)) }
            return true
        }
        windowEdits += Array(repeating: EditWindow.eraser, count: count - 1) + [text.isEmpty ? EditWindow.eraser : text]
        send { [weak self] in self?.sendWindowEdits($0) }
        return true
    }
    var webLedgerMark: (epoch: Int, at: Int)? { swallowWatching ? swallow.ledgerMark : nil }
    func webLedger(since mark: (epoch: Int, at: Int)) -> String? { swallowWatching ? swallow.ledger(since: mark) : nil }
    /// Đưa một ký tự (thứ Docs tự lọc bỏ) vào một vùng không hề có trong ô: xem `SwallowedKeysWatch.mayProbe`. Trang thấy một lần nhập ngoài ô: nó nhả focus rồi lấy lại, và trình duyệt được báo.
    /// (Ký tự ấy là U+0000: thanh địa chỉ, ô tìm trong trang… của trình duyệt bỏ qua vùng thay, nhưng lọc bỏ ký tự điều khiển.)
    func askOutside(waiting: Double) {
        swallow.probed(until: ProcessInfo.processInfo.systemUptime + waiting)
        settledKey = nil
        send { $0.insertText("\0", replacementRange: NSRange(location: 1_000_000_000, length: 1)) }
    }
    /// Hỏi như trên mà sớm hơn, chưa cần bằng chứng nào: xem `SwallowedKeysWatch.mayAsk`. Vùng dài 0 thì Docs coi như chữ gõ thêm, lọc bỏ rồi đặt lại dấu "_" ngay; vùng dài 1 thì nó nhả focus, câu trả lời muộn hơn vài
    /// chục mili giây. CHỈ ở chỗ đã từng là một tab Docs vừa mở (`DocsPlaces`): một trình soạn khác cũng dùng EditContext (Monaco đời mới, vscode.dev) nhận ký tự ấy như chữ gõ — "x\0in chào", đo ở Helium.
    /// (Không có cách nào nhắc trang báo lại ô mà không đưa gì vào: InputMethodKit bỏ mọi chuỗi rỗng, trừ khi kèm vùng thay, mà lần soạn rỗng ấy thì Docs không trả lời.)
    func askEarly() {
        swallow.asked(at: ProcessInfo.processInfo.systemUptime)
        send { $0.insertText("\0", replacementRange: NSRange(location: 1_000_000_000, length: 0)) }
    }
    /// Các lần thay còn phải gửi của một lần sửa, mỗi lần một ký tự trước con trỏ. Giữa hai phím thì InputMethodKit chạy vòng lặp lồng nhau trong lúc gửi: phím chen vào giữa
    /// phải tự gửi nốt phần còn lại trước khi được xử lý, không thì nó rơi vào giữa từ đang sửa dở.
    private var windowEdits: [String] = []
    func dropWindowEdits() { windowEdits = [] }
    func sendWindowEdits(_ client: Client) {
        while !windowEdits.isEmpty {
            var start = 0
            if windowInGecko {
                let now = client.selectedRange()
                start = EditWindow.editStart(location: now.location, length: now.length)
                guard !windowEdits.isEmpty else { return }          // (phím chen vào trong lúc hỏi đã gửi nốt)
            }
            client.insertText(windowEdits.removeFirst(), replacementRange: NSRange(location: start, length: 1))
        }
    }

    /// Bỏ `count` đơn vị từ `at` và để con trỏ lại đó: soạn một ký tự không bề rộng đè lên rồi bỏ ngay. (Chèn chuỗi rỗng có vùng thay thì
    /// InputMethodKit không chuyển đi. Đo trên Firefox — ô thường, wterm, xterm.js: IME Lab 51254346416.)
    func erase(_ at: Int, _ count: Int) {
        send { $0.setMarkedText("\u{200B}", selectionRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: at, length: count)) }
        send { [notFound] in $0.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound) }
    }

    /// Phần chữ đang soạn (marked text) gửi cho ô nhập liệu. Bộ gõ đưa chuỗi thường thì InputMethodKit tự gắn gạch chân mặc
    /// định. Đưa chuỗi có thuộc tính "không gạch chân" (kiểu 0, màu trong suốt) thì macOS KHÔNG chuyển nguyên thuộc tính đó cho
    /// ô: ô vẫn nhận NSUnderline = 2 kèm màu thường (IME Lab 44067817184, ô không khai báo thuộc tính nào) — phần đang soạn đi qua
    /// kiểu tô sáng của TSM chứ không phải thuộc tính của bộ gõ. Bản Debug thử được các cách gắn khác (`labComposing`) để đo ô
    /// thật sự nhận gì.
    private static func composing(_ text: String) -> Any {
        #if DEBUG
        if !text.isEmpty, let recipe = UserDefaults.standard.string(forKey: "labComposing") {
            switch recipe {
            case "zero":
                return NSAttributedString(string: text, attributes: [.underlineStyle: 0, .underlineColor: NSColor.clear,
                                                                     .markedClauseSegment: 0])
            case "none": return NSAttributedString(string: text)
            case "clause": return NSAttributedString(string: text, attributes: [.markedClauseSegment: 0])
            case "color": return NSAttributedString(string: text, attributes: [.underlineStyle: 1, .underlineColor: NSColor.clear])
            default: break
            }
        }
        #endif
        return text
    }

    func setMarkedText(_ text: String) {
        remembered = nil
        client?.setMarkedText(Self.composing(text), selectionRange: NSRange(location: text.utf16.count, length: 0),
                              replacementRange: notFound)
    }

    func insertText(_ text: String) {
        guard !text.isEmpty else {
            // Chuỗi rỗng: chỉ cần gỡ marked text (nếu có). Không gửi insertText rỗng: AWTView của Java đọc ký tự đầu tiên
            // của chuỗi (`characterAtIndex:0`) và văng lỗi.
            if hasMarkedText() { setMarkedText("") }
            return
        }
        commitGeckoProbeBeforeEdit()
        remembered = nil
        given += text
        givenPlain += text
        plainParts.append(text)
        if swallowWatching {
            // (Một ký tự trong phím thì trình duyệt gửi như một phím gõ thẳng: không có gì phải chờ. Hết phím mới biết: `chunkSent`.)
            if !inSwallowKey { chunkSent(text) }
        }
        if swallowWatching, !inSwallowKey {
            swallow.insertedBetweenKeys(text)
            editedBefore = true
        }
        if geckoWatching, !inSwallowKey { gecko.changedOtherwise() }
        warmUp(for: text)
        // Ô Java có trợ thủ: chuỗi một ký tự gửi trần thì AWT bỏ rồi phát lại phím gốc — luôn kèm phần đầu.
        let sent = javaHelper ? JavaWire.encode(location: nil, length: 0, text: text) : text
        let between = !inSwallowKey
        send { [weak self, notFound] in             // (việc hẹn giờ thì gửi sau, lúc nó xong: cờ phải bật đúng lúc gửi)
            let outer = self?.insertingBetweenKeys ?? false
            self?.insertingBetweenKeys = between
            $0.insertText(sent, replacementRange: notFound)
            self?.insertingBetweenKeys = outer
        }
    }
    /// Đang đưa một chuỗi vào ô giữa hai phím: phím nào chen vào lúc này thì trình duyệt gom cả hai làm một (`SwallowedKeysWatch.gathered`).
    private(set) var insertingBetweenKeys = false

    /// Chromium: chuỗi nhiều ký tự ĐẦU TIÊN của một trang tới nơi chậm hơn keydown của nó vài mili giây thay vì 0,2 ms (mọi thứ trên đường ấy còn chưa được nạp), mà xterm.js đọc
    /// ô của nó ngay một nhịp (setTimeout 0) sau keydown: nó đọc trước khi chữ vào, và lần sửa ấy mất hẳn — "chào" ra "chao" ở từ đầu tiên sau khi mở trình duyệt (IME Lab
    /// 51501806480: 2/12 lần, 1.15.7 cũng vậy; 504 lần sửa về sau không mất lần nào). Gửi trước nó, cùng đường, một ký tự vào chỗ không hề có trong ô: có vùng thay thì
    /// Chromium chuyển đi ngay, trước cả keydown; trang bỏ nó, còn chuỗi thật đi sau thì đã kịp. Chỉ ở terminal đã rõ (chuỗi có ký tự xoá), một lần mỗi lần gắn vào ô.
    private func warmUp(for text: String) {
        guard swallowWatching, inSwallowKey, !warm, text.utf16.count > 1, text.contains("\u{7F}"), !swallow.clearsItself, !swallow.keepsNothing, let client else { return }
        warm = true
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "labNoWarmUp") { return }         // lượt đối chứng của IME Lab
        #endif
        // (Một EditContext — ô của Google Docs — thì lại nhận nó ở con trỏ: ký tự Docs tự lọc bỏ. Tới 1.21.0 là chữ "x", nằm lại trong tài liệu.)
        client.insertText(EditWindow.eraser, replacementRange: NSRange(location: 1_000_000_000, length: 0))
    }
    private var warm = false
    func fieldAttached() { (warm, forgotten, fieldVirgin) = (false, nil, true) }
    /// Gecko: chưa phím nào đưa gì vào ô từ lúc nó được gắn.
    var fieldVirgin = true

    func replaceViaMarkedText(location: Int, length: Int, with text: String) {
        remembered = nil
        replacedInKey = true
        client?.setMarkedText(Self.composing(text), selectionRange: NSRange(location: text.utf16.count, length: 0),
                              replacementRange: NSRange(location: location, length: length))
        client?.insertText(text, replacementRange: notFound)
    }

    var kitField = false
    var kitPlace: KitPlace? {
        var line = NSRect.zero
        _ = client?.attributes(forCharacterIndex: 0, lineHeightRectangle: &line)
        return line.height > 0 ? (Double(line.minX), Double(line.minY), Double(line.height)) : nil
    }
    func kitHit(before caret: Int) -> Int? {
        guard let client else { return nil }
        var line = NSRect.zero
        _ = client.attributes(forCharacterIndex: caret, lineHeightRectangle: &line)
        guard line.height > 0 else { return nil }
        var inMarked: ObjCBool = false
        let hit = client.characterIndex(for: NSPoint(x: line.minX - 3, y: line.midY), tracking: kIMKNearestBoundaryMode, inMarkedRange: &inMarked)
        return hit == NSNotFound ? 0 : hit
    }
    func replaceComposed(location: Int, length: Int, with text: String, hidden: Bool) {
        remembered = nil
        let shown = hidden ? "\u{200B}" : text
        client?.setMarkedText(NSAttributedString(string: shown), selectionRange: NSRange(location: shown.utf16.count, length: 0), replacementRange: length > 0 ? NSRange(location: location, length: length) : notFound)
        client?.insertText(text, replacementRange: notFound)
    }
    /// Các ứng dụng (không phải trình duyệt) đã cho thấy terminal vẽ trong trang ở WebKit, và ô nhập ẩn của nó cao bao nhiêu (vài con số gần nhất: phóng to trang thì nó đổi). `kitApp`: ứng dụng đang gõ, nil: trình duyệt.
    private static let kitAppsKey = "kitTerminalApps"
    private static var kitApps = UserDefaults.standard.dictionary(forKey: kitAppsKey) as? [String: [Double]] ?? [:]
    var kitApp: String?
    var kitHeights: [Double] { kitApp.flatMap { Self.kitApps[$0] } ?? [] }
    func kitFound(height: Double) {
        guard let kitApp, !kitHeights.contains(where: { abs($0 - height) <= 0.6 }) else { return }
        Self.kitApps[kitApp] = (kitHeights + [height]).suffix(4)
        UserDefaults.standard.set(Self.kitApps, forKey: Self.kitAppsKey)
    }

    func hidesBackspace() -> Bool { (swallowWatching || geckoWatching) && inSwallowKey }
    /// `webIsCovered`. nil: chưa biết. Quên khi focus có thể đã đổi (`coverForgotten`).
    private var covered: Bool?
    private var coverSeen: (caret: Int, x: CGFloat)?
    private var coverSerial = 0
    /// Chỉ trong trình duyệt: ứng dụng Electron nào cũng tự biết nó dùng trình soạn gì, và khung chat của ứng dụng Claude thì tự ghi lại chữ muộn.
    var coverMatters = false
    /// Lúc báo cho `LateChats` chỗ của ô giữ chữ này lần gần nhất.
    var plainNotedAt = -Double.infinity
    func coverForgotten() {
        (covered, coverSeen, coverSerial, plainNotedAt) = (nil, nil, coverSerial &+ 1, -.infinity)
        untoldFrom = nil
    }
    var webCoverOpen: Bool { coverMatters && covered == nil }
    var webIsCovered: Bool { coverMatters && covered == true }
    func webNotCovered() { if coverMatters { covered = false } }
    func webAskCover(caret: Int) {
        guard webCoverOpen, canSettle, caret >= 2, let client else { return }
        var line = NSRect.zero
        _ = client.attributes(forCharacterIndex: caret, lineHeightRectangle: &line)
        guard [line.origin.x, line.origin.y, line.size.width, line.size.height].allSatisfy({ $0.isFinite && abs($0) < 1e7 }), line.height > 0, !Self.noCaret(line) else { return }
        // (Ace: dòng của ô khuất cao một điểm. Nó tự xử lý ⌫ mà vẫn ghi lại đủ chữ của dòng vào ô.)
        if line.height <= 2 { covered = false; return }
        let serial = coverSerial, start = ProcessInfo.processInfo.systemUptime
        var inMarked: ObjCBool = false
        let hit = client.characterIndex(for: NSPoint(x: line.minX - 3, y: line.midY), tracking: kIMKNearestBoundaryMode, inMarkedRange: &inMarked)
        guard serial == coverSerial, hit != NSNotFound, ProcessInfo.processInfo.systemUptime - start < 1 else { return }
        // (0 cũng là câu trả lời của một ô thường mà chỗ con trỏ vừa đọc còn là chỗ của lúc ô mới có một chữ: phải thấy nó ở hai chỗ, chỗ sau ở bên phải chỗ trước, ô có ít nhất ba chữ.)
        if hit > 0 { covered = false } else if let seen = coverSeen, caret >= 3, caret > seen.caret, line.minX >= seen.x + 2 { covered = true } else if coverSeen == nil { coverSeen = (caret, line.minX) }
        if let covered { DebugLog.write("ô web: \(covered ? "ô nhận chữ nằm khuất sau chữ trang tự vẽ" : "chữ thấy được là chữ của chính ô")") }
    }
    /// Chromium, sau `replaceHidingKey`: trang báo về phần soạn trước khi lần chốt tới được trình duyệt thì trình duyệt tưởng chữ ấy được chèn THÊM sau con trỏ, mà ô thì không đổi gì nên không có lần báo nào nữa để sửa lại. Bộ đệm cho thấy
    /// "lớớ", con trỏ sau chữ thừa, tới tận phím kế tiếp: phím dấu bấm ngay sau ⌫ ấy từng ra thô. `at`: chỗ con trỏ thật.
    private var doubled: (at: Int, text: String, key: Int)?
    private func doubledAt(_ sel: NSRange) -> Int? {
        guard let d = doubled, keySerial - d.key <= 1, sel.length == 0, sel.location == d.at + d.text.utf16.count, let client,
              client.attributedSubstring(from: NSRange(location: d.at - d.text.utf16.count, length: 2 * d.text.utf16.count))?.string == d.text + d.text else { return nil }
        return d.at
    }
    /// Phần soạn của `replaceHidingKey` chưa được chốt. Phím kế tiếp mà tới trước lúc ấy (máy khựng, các phím xếp hàng) thì chốt ngay đầu phím (`carryHidden`): trình duyệt gửi lần chốt ấy cho trang trước mọi thứ của phím này — trừ một lần thay có
    /// vùng, thứ nó gửi đi ngay lập tức, nên lần sửa của phím ấy cũng đi bằng đường soạn.
    private var hidden: (text: String, key: Int)?
    private var carriesHidden = false
    func carryHidden() {
        carriesHidden = false
        guard let hidden, swallowWatching, let client else { return }
        self.hidden = nil
        carriesHidden = true
        client.insertText(hidden.text, replacementRange: notFound)
    }
    /// Chromium: còn phần soạn lúc hết phím thì nó gửi cho trang keydown 229 thay cho ⌫, và trang không xử lý phím ấy nữa. Chốt ngay sau phím, trước khi có khung hình nào.
    /// Gecko: việc soạn là thứ đầu tiên bộ gõ làm trong phím thì keydown phát ra đã là "Process"; chốt luôn trong phím.
    func replaceHidingKey(location: Int, length: Int, with text: String) {
        let at = NSRange(location: location, length: length), end = NSRange(location: text.utf16.count, length: 0)
        remembered = nil
        replacedInKey = true
        if geckoWatching {
            commitGeckoProbeBeforeEdit()
            gecko.replaced(at: location, length: length, with: text)
            client?.setMarkedText(NSAttributedString(string: text), selectionRange: end, replacementRange: at)
            client?.insertText(text, replacementRange: notFound)
            (geckoCommitted, geckoCaretShift, geckoCaretEmulated) = (nil, 0, true)
            return
        }
        swallow.replaced(at: location, length: length, with: text)
        client?.setMarkedText(NSAttributedString(string: text), selectionRange: end, replacementRange: at)
        let key = keySerial
        hidden = (text, key)
        schedule(after: 0) { [weak self, notFound] in
            guard let self, self.hidden?.key == key else { return }
            self.hidden = nil
            self.client?.insertText(text, replacementRange: notFound)
            if self.keySerial == key { self.doubled = (location + text.utf16.count, text, key) }
        }
    }
    func composeOver(_ units: [(at: Int, text: String)], caretAt end: Int) {
        remembered = nil
        if swallowWatching { for u in units { swallow.replaced(at: u.at, length: u.text.utf16.count, with: u.text) } }
        send { [notFound] client in
            for u in units {
                let n = u.text.utf16.count
                client.setMarkedText(NSAttributedString(string: u.text), selectionRange: NSRange(location: n, length: 0), replacementRange: NSRange(location: u.at, length: n))
                client.insertText(u.text, replacementRange: notFound)
            }
            guard units.last.map({ $0.at + $0.text.utf16.count }) != end else { return }
            // (Con trỏ đang ở sau chữ vừa thay: soạn một ký tự không bề rộng ở cuối từ rồi bỏ nó đi.)
            client.setMarkedText("\u{200B}", selectionRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: end, length: 0))
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
        }
    }

    /// Ô web: chữ một việc hẹn giờ gửi đi chỉ thật sự được gửi khi việc ấy xong, hay khi nó đọc ô lần nữa — lúc đó phiên gõ đã ghi xong mọi
    /// thứ về lần gửi, nên phím chen vào giữa lúc gửi (`keySerial`) thấy đúng trạng thái sau nó.
    var holdsSends = false
    private var held: (serial: Int, sends: [(Client) -> Void])?
    private func send(_ work: @escaping (Client) -> Void) {
        settledKey = nil            // câu trả lời trước đó đứng trước lần gửi này
        handedSelection = nil
        if held != nil, canSettle { pageQueue.sentBetweenKeys(at: ProcessInfo.processInfo.systemUptime) }      // (trong một việc hẹn giờ)
        if let h = held, h.serial == keySerial {
            held?.sends.append(work)
        } else if let client {
            work(client)
        }
    }
    private func sendHeld() {
        guard let h = held, h.serial == keySerial, !h.sends.isEmpty, let client else { return }
        held?.sends = []
        h.sends.forEach { $0(client) }
    }

    /// Chạy `work` sau `delay` giây với chính ô nhập liệu hiện tại. Timer "strict": không bị hệ thống gộp với
    /// timer khác cho đỡ tốn pin (lần sửa chữ trong Ghostty hẹn vài mili giây, trễ hơn là thấy chữ chậm).
    /// Ô web nhân Chromium. Trình duyệt còn ở TRONG phím vừa rồi thêm một chút sau khi bộ gõ đã trả lời nó: thứ gửi tới đúng lúc ấy bị gom vào chính phím đó — lần soạn mất vùng thay của nó ("tie61nj" ⌫ ra "tie61njến"), lần thay có vùng thì đi trước
    /// cả chữ của phím ("đđẳng"), câu hỏi thì được trả lời trước khi trang nhận phím (CodeMirror 5 thật, IME Lab 02/01/2027: 3 trong 107 bài; bản 1.24.0 cũng vậy). Việc hẹn giờ nào rơi vào khoảng ấy thì đợi cho qua.
    var keyLingers = false
    /// Lúc bộ gõ trả lời xong phím gần nhất.
    static var keyAnsweredAt = -Double.infinity
    private static let keyLasts = 0.002
    func schedule(after delay: Double, _ work: @escaping () -> Void) { later(delay) { [weak self] in self?.whenKeyIsOver(work) } }
    private func whenKeyIsOver(_ work: @escaping () -> Void) {
        let left = Self.keyAnsweredAt + Self.keyLasts - ProcessInfo.processInfo.systemUptime
        if keyLingers, left > 0.00005 { later(left) { [weak self] in self?.whenKeyIsOver(work) } } else { work() }
    }
    private func later(_ delay: Double, _ work: @escaping () -> Void) {
        let target = client
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        timer.schedule(deadline: .now() + delay, leeway: .microseconds(500))
        timer.setEventHandler { [weak self] in
            timer.cancel()          // timer giữ chính nó tới lúc này
            guard let self, let target else { return }
            let saved = self.client, outer = self.held
            self.client = target
            self.held = self.holdsSends ? (self.keySerial, []) : nil
            #if DEBUG
            let from = ProcessInfo.processInfo.systemUptime, key = self.keySerial
            defer {
                let took = ProcessInfo.processInfo.systemUptime - from
                if took > 0.15 { DebugLog.write("việc hẹn giờ đứng \(Int(took * 1000)) ms, \(self.keySerial - key) phím lồng") }
            }
            #endif
            let outerWork = PendingQuestion.enter()
            defer { PendingQuestion.leave(outerWork) }
            work()
            let waiting = self.held?.sends ?? []
            self.held = outer
            waiting.forEach { $0(target) }
            self.client = saved
        }
        timer.resume()
    }

    func hasMarkedText() -> Bool {
        sendHeld()                      // (câu hỏi nào cũng là một dịp cho phím chen vào: chữ đang chờ gửi phải đi trước nó)
        guard let r = client?.markedRange() else { return false }
        return r.location != NSNotFound && r.length > 0
    }

    func currentTime() -> Double { ProcessInfo.processInfo.systemUptime }
    func pause(_ seconds: Double) { usleep(useconds_t(seconds * 1_000_000)) }

    func lateEditSafe() -> Bool { KeyWatch.shared.lateEditSafe() }

    /// Ô web của Chromium trả lời vị trí con trỏ / chữ từ một bộ đệm phía trình duyệt, nhưng câu hỏi "ký tự nào nằm ở điểm
    /// này trên màn hình" (`characterIndexForPoint:` — bộ gõ có cửa sổ gợi ý, tra từ điển vẫn hỏi) thì Chromium phải hỏi sang
    /// trang và chờ trả lời (text_input_client_mac.mm: `SyncGetCharacterIndexAtPoint`, hết hạn sau 1,5 s). Trang chỉ trả lời
    /// sau khi xử lý xong các phím / click đã nhận trước đó — nên có câu trả lời là biết chắc trang không còn phím nào chưa xử
    /// lý. Không gửi phím, không đổi gì trong trang; điểm hỏi là chỗ con trỏ (để chắc chắn nằm trong trang).
    func settle() -> Bool {
        sendHeld()
        guard let client, canSettle, !javaHelper else { return false }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "labNoSettle") { return false }      // lượt đối chứng của IME Lab
        let indexFirst = UserDefaults.standard.string(forKey: "labSettleProbe") == "index-first"
        #else
        let indexFirst = false
        #endif
        let serial = keySerial
        if swallowWatching, settledAll, settledKey == serial {
            // Trang đã trả lời đủ sau chính phím này. Hỏi lần nữa không biết thêm gì, mà mỗi câu có thể mất trọn một nhịp vẽ: ba việc cùng hỏi là bộ gõ bận gần
            // hết khoảng giữa hai phím gõ nhanh, phím nào cũng tới giữa một câu hỏi.
            afterSettle?()
            return true
        }
        settledAll = false
        let sel = client.selectedRange()
        guard sel.location != NSNotFound else { return false }
        let clock = { ProcessInfo.processInfo.systemUptime }
        let start = clock()
        var line = NSRect.zero
        var index = NSNotFound
        var lineTook = 0.0, indexTook = 0.0
        func askLine() {
            // Chỗ con trỏ trên màn hình (cách bộ gõ có cửa sổ gợi ý vẫn hỏi).
            let t = clock()
            var r = NSRect.zero
            _ = client.attributes(forCharacterIndex: sel.location, lineHeightRectangle: &r)
            line = r
            lineTook = clock() - t
        }
        func askIndex(_ point: NSPoint) {
            let t = clock()
            var inMarked: ObjCBool = false
            index = client.characterIndex(for: point, tracking: kIMKNearestBoundaryMode, inMarkedRange: &inMarked)
            indexTook = clock() - t
        }
        func usable(_ r: NSRect) -> Bool {
            [r.origin.x, r.origin.y, r.size.width, r.size.height].allSatisfy { $0.isFinite && abs($0) < 1e7 }
                && (r.origin != .zero || r.size != .zero)
        }
        if indexFirst, let last = lastLine {
            // Lượt đo của IME Lab: hỏi "ký tự ở điểm này" TRƯỚC (bằng điểm của lần hỏi trước) để biết chính câu đó có chờ trang.
            askIndex(NSPoint(x: last.midX, y: last.midY))
            askLine()
        } else {
            askLine()
            if hidden != nil, keySerial != serial { return false }          // (một phím vừa chen vào: lần chốt của nó đang chờ tới lượt sau việc này)
            guard usable(line) else {
                DebugLog.write("hỏi đồng bộ: ô không cho biết chỗ con trỏ trên màn hình (\(line)) \(Int(lineTook * 1_000_000)) µs")
                forwarding.settleFailed(at: clock())
                return false
            }
            askIndex(NSPoint(x: line.midX, y: line.midY))
        }
        if usable(line) { lastLine = line }
        let took = clock() - start
        answeredAfter(took)             // (kể cả khi Chromium đã bỏ cuộc sau hơn một giây: đó chính là những lần đứng hình dài nhất)
        DebugLog.write("hỏi đồng bộ: sel=\(sel.location) dòng=(\(Int(line.origin.x)),\(Int(line.origin.y)),\(Int(line.width)),\(Int(line.height))) \(Int(lineTook * 1_000_000)) µs; ký tự ở điểm=\(index == NSNotFound ? -1 : index) \(Int(indexTook * 1_000_000)) µs\(indexFirst ? " [hỏi điểm trước]" : "")")
        // Chromium bỏ cuộc sau 1,5 s nếu trang treo (trả về "không tìm thấy"), và trả về ngay "không tìm thấy" khi điểm hỏi không
        // rơi vào trang nào: cả hai đều không phải câu trả lời của trang.
        let ok = usable(line) && index != NSNotFound && took < 1.0
        if ok {
            lastSettleTook = took
            // (Có phím chen vào trong lúc chờ: câu trả lời không nói gì về phím đó.)
            if keySerial == serial { confirm(index: index, asked: start, at: clock(), point: NSPoint(x: line.midX, y: line.midY), extra: 0, fully: asksFully) }
        } else if took < 0.2 {
            forwarding.settleFailed(at: clock())        // trả lời ngay "không hỏi được" — không phải trang treo
        }
        return ok
    }
    /// `settle`, hỏi liền mấy câu tới khi chắc trang đã làm xong mọi phím (`PageQueue`: gõ liền cả câu dài thì một câu trả lời chưa đủ). Mỗi câu thêm chưa tới một mili giây khi trang rảnh; hỏi mỗi
    /// lượt một câu thì phím đang giữ phải chờ bốn lượt, chừng 70 ms.
    func settleFully(anew: Bool) -> Bool {
        if anew { settledKey = nil }
        asksFully = true
        defer { asksFully = false }
        return settle()
    }
    private var asksFully = false
    private var settledAll = false
    var webSettledAll: Bool { settledAll }
    private var settledAllAt = -Double.infinity
    /// Phím mà `webSettledAll` nói tới (`keySerial`).
    private var settledKey: Int?
    /// (Trang trả lời xong thì vài mili giây sau bộ đệm mới có lần báo cuối của nó.)
    var webAnsweredAll: Bool {
        guard swallowWatching, webSettledAll, let settledKey, chunk.map({ $0.at < settledAllAt }) ?? true else { return false }
        return settledKey == (inSwallowKey ? keySerial - 1 : keySerial) && ProcessInfo.processInfo.systemUptime - settledAllAt > 0.004
    }
    private var lastLine: NSRect?
    /// Một câu trả lời lâu hơn thế là một lần người dùng thấy trình duyệt khựng (nó đứng yên lúc chờ trang), và chữ đọc được sau đó càng cũ:
    /// bộ theo dõi thôi hỏi thêm cho riêng nó — chỉ còn các câu phiên gõ vẫn hỏi. (Helium trên máy người dùng trả lời sau 17–21 ms.)
    static let slowAnswer = 0.06
    var answersSlowly: Bool { (lastSettleTook ?? 0) > Self.slowAnswer }
    var webAnswerTook: Double { lastSettleTook ?? 0 }

    /// Trang vừa trả lời câu hỏi đồng bộ: ở `point` là ký tự thứ `index`. Bằng chứng "ô không giữ chữ" chỉ được dựa vào câu trả lời đứng sau
    /// MỌI phím đã gửi, mà trang trả lời ngay sau việc nó đang làm, các phím còn xếp hàng thì chưa (`PageQueue`): chưa chắc thì hỏi thêm vài
    /// câu — liền nhau khi trang trả lời nhanh (chưa tới một mili giây mỗi câu), cách một nhịp khi nó chậm. Chỉ khi còn cần bằng chứng, và
    /// có phím mới thì thôi. (Đường ô web dùng câu trả lời đầu theo cách khác: nó đối chiếu chữ.)
    private func confirm(index: Int, asked: Double, at now: Double, point: NSPoint, extra: Int, fully: Bool) {
        if pageQueue.answered(asked: asked, at: now) {
            settledAll = true
            settledKey = keySerial
            settledAllAt = now
            DebugLog.write("hỏi đồng bộ: trang đã xử lý mọi phím (hỏi thêm \(extra) câu)")
            forwarding.settled(at: now)
            swallow.settled(at: now, sure: pageQueue.leftover == 0)
            selfDrawn.answered(index: index)
            afterSettle?()
            if pageQueue.leftover > 0, swallowWatching, !swallow.keepsText, !swallow.proven, let client {
                // Hỏi nốt cho đủ, ngay lúc này: bằng chứng của phím sau dựa vào nó (`SwallowedKeysWatch.landable`).
                let serial = keySerial
                var inMarked: ObjCBool = false
                for _ in 0..<pageQueue.leftover where keySerial == serial {
                    guard client.characterIndex(for: point, tracking: kIMKNearestBoundaryMode, inMarkedRange: &inMarked) != NSNotFound else { return }
                }
                if keySerial == serial { swallow.settledSurely() }
            }
            return
        }
        guard extra < PageQueue.extraQuestions, now - asked < Self.slowAnswer, fully || (swallowWatching && !swallow.keepsText) || xtermForwards || selfDrawn.active else { return }
        let serial = keySerial
        let again = { [weak self] in
            guard let self, self.keySerial == serial, let client = self.client, !(self.settledAll && self.settledKey == serial) else { return }
            let start = ProcessInfo.processInfo.systemUptime
            var inMarked: ObjCBool = false
            let index = client.characterIndex(for: point, tracking: kIMKNearestBoundaryMode, inMarkedRange: &inMarked)
            let end = ProcessInfo.processInfo.systemUptime
            guard index != NSNotFound, end - start < 1.0, self.keySerial == serial else { return }
            self.confirm(index: index, asked: start, at: end, point: point, extra: extra + 1, fully: fully)
        }
        if pageQueue.slow { schedule(after: 0.003, again) } else { again() }
    }

    /// Chromium: lúc bộ gõ đưa chữ gần nhất vào ô có thể là terminal vẽ trong trang (`letChunkLand`).
    /// `edit`: chuỗi ấy có ký tự xoá — một lần sửa của terminal.
    /// `line`: … và mang luôn ⏎ của dòng ấy: phím sau mà vượt lên trước là hai dòng lệnh dính làm một.
    private var chunk: (at: Double, key: Int, edit: Bool, line: Bool)?
    func chunkSent(_ text: String) {
        chunk = (ProcessInfo.processInfo.systemUptime, keySerial, text.contains("\u{7F}"), text.contains("\r"))
        // Hỏi trang ngay trong khoảng nghỉ trước phím sau: nó trả lời đủ rồi thì phím sau không phải chờ gì (`letChunkLand`).
        let serial = keySerial
        schedule(after: 0.004) { [weak self] in
            guard let self, self.keySerial == serial, self.chunk != nil, !self.readsInOrder, !self.swallow.keepsText else { return }
            _ = self.settle()
        }
    }
    /// Terminal nhận mọi thứ đúng thứ tự (wterm — fx.sh): không có gì phải chờ.
    var readsInOrder: Bool { swallow.clearsItself || swallow.keepsNothing }
    /// Trang vẫn đang đứng hình (hai lần liền trả lời quá chậm): tới lúc này thì thôi chờ nó.
    private var chunkRestUntil = -Double.infinity
    private var slowLandings = 0
    /// Hai khung hình ở 60 Hz.
    private static let frameHold = 0.034
    /// Sau một phím Chromium hoãn mọi hẹn giờ của trang tới khung hình kế tiếp, nhưng không quá 50 ms kể từ lúc trang xử lý xong phím cuối (main_thread_scheduler: `kDiscreteInputResponseDeadline`). Qua lúc ấy, trang còn trả lời thêm một câu thì mọi hẹn giờ
    /// tới hạn trước câu ấy đã chạy: các việc cùng hàng được làm theo thứ tự.
    private static let timerHold = 0.052

    /// Phím tới sau một lần bộ gõ đưa chữ vào terminal vẽ trong trang: chờ chữ ấy tới nơi đã. xterm.js đọc nó một nhịp (setTimeout 0) SAU phím, mà phím thường
    /// thì nó gửi đi ngay: chữ của phím sau đi trước chuỗi sửa, hoặc hai lần sửa bị gộp và mất hẳn một ("dẳng", "tuờng" — IME Lab 51430871350).
    ///
    /// Trang tự khựng lúc nào cũng được, nên thời gian không thôi thì không nói lên gì: VS Code sau 1,2 giây đứng hình mất hơn 50 ms mới đọc tới chuỗi ấy (IME Lab 51461612997); ở Helium một lần
    /// khựng 130 ms giữa hai phím gõ nhịp thường cũng đủ cho "o" vượt lên trước ("chaà" — 51473868428). Trước hết phải có câu trả lời của trang đứng sau mọi phím đã gửi (`PageQueue`) — trang rảnh
    /// thì câu hỏi trong khoảng nghỉ đã được trả lời xong từ lâu (`chunkSent`) — rồi qua thêm một khung hình (`frameHold`), lúc các hẹn giờ của trang được chạy. Phím tới dồn cục thì chờ đủ hạn của trình duyệt (`timerHold`).
    /// true: không còn chuỗi nào trên đường. false: trang đang đứng hình, không chờ được — đang dồn cục thì các phím đi nguyên văn, hết cục mới sửa (`SwallowedKeysWatch.crowded`).
    /// (Tới 1.23.0 cục phím nào cũng đi nguyên văn như vậy, nên con số hiện ra tới lúc hết cục: trung bình 49 ms mỗi lần máy khựng ở bộ mô phỏng, có khi hơn 300.)
    func letChunkLand() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        guard let chunk, now - chunk.at < 2, canSettle, swallowWatching, !swallow.keepsText, let client, let line = lastLine else { return true }
        let close = chunk.edit && (keysCrowd || keysClose)
        guard now >= chunkRestUntil else { return false }
        self.chunk = nil
        if readsInOrder { return true }
        // Trang trả lời hết rồi cũng mới là đã NHẬN chuỗi ấy: hẹn giờ đọc nó còn bị trình duyệt hoãn tới khung hình kế tiếp, mà câu hỏi của bộ gõ thì không (đo trên trang thật: năm câu trả
        // lời trong 10 ms, hẹn giờ chạy 20–60 ms sau phím — IME Lab 51531591198). Gõ nhịp thường thì khoảng ấy đã qua từ lâu.
        func frame(after read: Double) {
            let left = read + (close ? Self.timerHold : Self.frameHold) - ProcessInfo.processInfo.systemUptime
            if left > 0 { pause(left) }
            if close { _ = answers() }
            if left > 0 || asks > 0 { waitedUntil = ProcessInfo.processInfo.systemUptime }
        }
        var asks = 0, landed = false
        func answers() -> Bool {
            asks += 1
            var inMarked: ObjCBool = false
            return client.characterIndex(for: NSPoint(x: line.midX, y: line.midY), tracking: kIMKNearestBoundaryMode, inMarkedRange: &inMarked) != NSNotFound
        }
        if settledAll, settledKey == chunk.key {
            frame(after: settledAllAt)
            return true
        }
        var until = now + Self.behindAnswer, woke = 0
        // Trang còn nhiều phím xếp hàng trước chuỗi ấy mà vẫn trả lời đều: nó không đứng hình, chỉ là chưa tới lượt. ("cd src Được" ⏎ rồi "nay" gõ dồn lúc mỗi phím làm trang bận 25 ms: "nay" từng vượt
        // lên trước cả ⏎ — người rà, 01/01/2027.)
        let most = now + (chunk.line ? 1.5 : chunk.edit ? 0.6 : Self.behindAnswer)
        while true {
            let asked = ProcessInfo.processInfo.systemUptime
            if asked >= until, asked < most, pageQueue.behind > 0 { until = min(asked + Self.behindAnswer, most) }
            guard asked < until, answers() else { break }
            let told = ProcessInfo.processInfo.systemUptime
            answeredAfter(told - asked)
            guard pageQueue.answered(asked: asked, at: told, strict: true) else {
                // (Câu này mất lâu: trang vừa tỉnh lại sau một lúc đứng hình, mà hẹn giờ đọc chuỗi thì còn chưa chạy. Nó đang trả lời nhanh: đợi nốt, bỏ lúc này thì phím thường vượt lên trước chuỗi — "tiếng.", "qua" ra "quaá", người rà 01/01/2027.)
                if told - asked > 0.1, woke < 3, chunk.edit { (until, woke) = (told + Self.behindAnswer, woke + 1) }
                continue
            }
            frame(after: told)
            landed = true
            break
        }
        let done = ProcessInfo.processInfo.systemUptime
        DebugLog.write("ô web: chờ trang đọc chuỗi vừa đưa (\(Int((now - chunk.at) * 1000)) ms trước): \(asks) câu, \(Int((done - now) * 10000)) × 0,1 ms")
        slowLandings = done - now > Self.behindAnswer ? slowLandings + 1 : 0
        if slowLandings > 1 { (chunkRestUntil, slowLandings) = (done + 1, 0) }
        return landed
    }
    /// Trang đứng hình lâu hơn thế thì thôi chờ nó.
    private static let behindAnswer = 0.25

    /// Cho một bộ theo dõi hỏi ứng dụng trên BẢN SAO của nó, xong mới ghi lại: không bao giờ giữ nó trong lúc chờ ứng dụng trả lời (`keySerial`).
    /// nil: có phím chen vào — bộ theo dõi đã đi tiếp cùng phím đó, bỏ lượt xem này.
    func onCopy<Watch, Result>(_ path: ReferenceWritableKeyPath<ClientAdapter, Watch>, _ look: (inout Watch) -> Result) -> Result? {
        let serial = keySerial
        var copy = self[keyPath: path]
        let result = look(&copy)
        guard keySerial == serial else { return nil }
        self[keyPath: path] = copy
        return result
    }

    /// Rào đồng bộ cho bộ theo dõi terminal kiểu Orca (`ForwardingTerminalWatch`), đặt sau một ký tự thường vừa đi thẳng vào
    /// ô: bằng chứng "ô không giữ chữ" phải qua một rào như vậy. Phiên gõ tự đặt rào khi từ đang gõ chưa biết ô là gì; đây
    /// là các lúc còn lại — chế độ tiếng Anh, hay phiên gõ đang coi ô là ô thường (để một kết luận sai tự sửa được).
    func scheduleWatchBarrier() {
        schedule(after: 0.006) { [weak self] in
            guard let self else { return }
            let saved = (self.canSettle, self.javaHelper)
            self.canSettle = true
            self.javaHelper = false
            _ = self.settle()
            (self.canSettle, self.javaHelper) = saved
        }
    }
}

/// Chỗ ô nhận chữ ẩn của các trình soạn tự vẽ chữ đã gặp (`SwallowedKeysWatch.drawsItself`), theo từng trình duyệt: lần sau mở lại tài liệu,
/// từ đầu tiên đã được soạn đúng cách — không thì phải mất hai chữ cái mới nhận ra, mà chữ đã vào tài liệu thì bộ gõ không sửa được. Nhớ
/// nhầm chỗ của một ô thường thì từ đầu tiên ở đó được soạn (gạch chân một từ), rồi ô có chữ là thôi. Chỗ tính từ góc trên trái của cửa sổ
/// chứa nó: ô ẩn nằm ngay dưới thanh công cụ của trang, cửa sổ dời đi đâu cũng vẫn chỗ ấy.
///
/// TẮT SẴN; bật để thử: `defaults write com.gtv.inputmethod.GTV composeInDrawnEditors -bool true` rồi mở lại bộ gõ. Mới thử trên một trang
/// chép cấu trúc của Google Docs, chưa thử trên trang thật; và ô chỉ nhận chữ số cũng "báo rỗng" khi gõ chữ vào, nên từ đầu tiên ở ô kế tiếp
/// bị soạn, có gạch chân (IME Lab 51072930287). Ở nhân Gecko thì không có cả khi bật: hai dấu hiệu đọc được ở đó (ô luôn rỗng, con trỏ đứng yên
/// suốt hai từ) đều đúng với fx.sh thật — cả phiên ở terminal ấy bị soạn có gạch chân (IME Lab 51115419117).
/// Chromium: chỗ con trỏ của ô nhập ẩn xterm.js lúc bộ gõ rời nó (sang ứng dụng khác, sang ô khác), theo ứng dụng. Được gắn lại mà con trỏ vẫn đứng đúng chỗ
/// ấy thì chữ hoa đầu tiên nằm trong ô chưa nói lên gì (`SwallowedKeysWatch.backAtXterm`).
enum XtermCarets {
    private static var left: [String: (rect: NSRect, keeps: Bool)] = [:]
    /// `keeps`: ô ấy là của xterm.js (giữ chữ hoa, chữ bộ gõ đưa); false: terminal kiểu wterm.
    static func left(_ bundleID: String, at rect: NSRect?, keeps: Bool) { left[bundleID] = rect.map { ($0, keeps) } }
    /// Đang đứng đúng chỗ rời một terminal như vậy: nó có phải của xterm.js không. nil: không phải chỗ ấy.
    static func at(_ bundleID: String, _ rect: NSRect) -> Bool? {
        guard let old = left[bundleID], abs(old.rect.minX - rect.minX) < 1, abs(old.rect.minY - rect.minY) < 1, abs(old.rect.height - rect.height) < 0.5 else { return nil }
        return old.keeps
    }
}

/// Ứng dụng Claude: khung chat của nó là một EditContext mà trang tự ghi lại chữ, chậm một phím (`SwallowedKeysWatch.wantsEcho`), nên ở đó một ô im lặng không nói lên gì: terminal phải tự chứng tỏ nó là terminal (`doubtful`). Chỉ ứng dụng này: ở mọi
/// ứng dụng khác có xterm.js, ô giữ chữ đều báo lại ngay, và bắt terminal chứng tỏ thì con số của từ đầu tiên lộ ra một phần bảy giây (người rà, 02/01/2027).
/// Terminal ở đó đã chứng tỏ một lần thì nhớ: con trỏ cao như nó mà chưa ô giữ chữ nào cao như vậy thì khỏi thử lại; cao bằng nhau thì chỉ trong vùng màn hình mà con trỏ của nó vừa đi qua, từ lúc bộ gõ chạy.
enum LateChats {
    static var apps: Set<String> = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "labLateChat") { return ["com.anthropic.claudefordesktop", "com.gtv.lab.electron"] }
        #endif
        return ["com.anthropic.claudefordesktop"]
    }()
    private static let keys = (plain: "lateChatCarets", terminal: "lateChatTerminals")
    private static var plain = stored(keys.plain), terminal = stored(keys.terminal)
    private static var regions: [String: [NSRect]] = [:], boxes: [String: [NSRect]] = [:]
    private static func stored(_ key: String) -> [String: [Double]] { UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]] ?? [:] }
    private static func met(_ all: [String: [Double]], _ bundleID: String, _ caret: NSRect) -> Bool { all[bundleID]?.contains { abs($0 - Double(caret.height)) <= 0.6 } == true }
    private static func add(_ caret: NSRect, _ bundleID: String, to all: inout [String: [Double]], key: String) {
        guard caret.height > 0, !met(all, bundleID, caret) else { return }
        all[bundleID] = ((all[bundleID] ?? []) + [Double(caret.height)]).suffix(8)
        UserDefaults.standard.set(all, forKey: key)
    }
    /// Con trỏ ấy cách vùng gần nhất bao xa: 0 là ở ngay trong nó, 1 là cách 160 điểm theo bề ngang hay hai dòng rưỡi theo chiều dọc. nil: xa hơn thế.
    private static func away(_ all: [String: [NSRect]], _ bundleID: String, _ caret: NSRect) -> CGFloat? {
        var best: CGFloat = .infinity
        for box in all[bundleID] ?? [] {
            let left: CGFloat = box.minX - caret.minX, right: CGFloat = caret.maxX - box.maxX
            let below: CGFloat = box.minY - caret.minY, above: CGFloat = caret.maxY - box.maxY
            let across: CGFloat = max(0, max(left, right)) / 160
            let along: CGFloat = max(0, max(below, above)) / (2.5 * caret.height)
            best = min(best, across + along)
        }
        return best <= 1 ? best : nil
    }
    private static func grow(_ all: inout [String: [NSRect]], _ bundleID: String, _ caret: NSRect) {
        var mine = all[bundleID] ?? []
        // (Cùng một dòng, hay dòng ngay cạnh: cùng một ô.)
        if let i = mine.lastIndex(where: { abs($0.midY - caret.midY) <= max($0.height, 40) }) { mine[i] = mine[i].union(caret) } else { mine.append(caret) }
        all[bundleID] = mine.suffix(4)
    }
    static func doubtful(_ bundleID: String, _ caret: NSRect) -> Bool {
        guard apps.contains(bundleID) else { return false }
        // (Chưa terminal nào cao như vậy thì nằm sát một terminal cũng không nói gì: khung chat có khi ở ngay trên nó.)
        guard met(terminal, bundleID, caret) else { return true }
        guard met(plain, bundleID, caret) else { return false }
        guard let here = away(regions, bundleID, caret) else { return true }
        return away(boxes, bundleID, caret).map { $0 <= here } ?? false
    }
    /// Chỗ này vừa là một ô giữ chữ (bấm nút Gửi rồi gõ tiếp thì con trỏ về đầu chính khung chat ấy): khỏi thử xem nó có phải terminal không.
    static func wasBox(_ bundleID: String, _ caret: NSRect) -> Bool {
        guard let here = away(boxes, bundleID, caret) else { return false }
        return away(regions, bundleID, caret).map { here <= $0 } ?? true
    }
    /// Ô đang gõ là một ô giữ chữ.
    static func notePlain(_ bundleID: String, _ caret: NSRect) {
        regions[bundleID]?.removeAll { $0.intersects(caret) }
        grow(&boxes, bundleID, caret)
        add(caret, bundleID, to: &plain, key: keys.plain)
    }
    static func noteTerminal(_ bundleID: String, _ caret: NSRect) {
        boxes[bundleID]?.removeAll { $0.intersects(caret) }
        grow(&regions, bundleID, caret)
        add(caret, bundleID, to: &terminal, key: keys.terminal)
    }
}

enum SelfDrawnEditors {
    static let enabled = UserDefaults.standard.bool(forKey: "composeInDrawnEditors")
    private static let key = "selfDrawnEditors"
    private static let lifetime: TimeInterval = 30 * 24 * 3600
    private static let limit = 12
    private static var places: [String: [String: Double]] = (UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Double]]) ?? [:]

    static func any(_ bundleID: String) -> Bool { places[bundleID]?.isEmpty == false }

    static func knows(_ bundleID: String, _ rect: NSRect) -> Bool {
        // (Danh sách cửa sổ tốn vài mili giây: chỉ hỏi khi có chỗ nào cùng chiều cao dòng — ở terminal trong trang câu này tới ở mỗi đầu từ.)
        guard let known = places[bundleID], known.keys.contains(where: { $0.hasSuffix(",\(Int(rect.height.rounded()))") }),
              let place = name(rect), let at = known[place] else { return false }
        return Date().timeIntervalSince1970 - at < lifetime
    }

    private static func name(_ rect: NSRect) -> String? {
        guard let place = GeckoTerminalPlaces.name(rect) else { return nil }
        guard let (point, bounds) = window(of: rect) else { return place }
        return "cửa sổ \(Int((point.x - bounds.minX).rounded())),\(Int((point.y - bounds.minY).rounded())),\(Int(rect.height.rounded()))"
    }
    /// Góc trên bên trái của `rect`, và khung cửa sổ của ứng dụng phía trước mà nó nằm trong (gốc toạ độ ở góc trên màn hình).
    fileprivate static func window(of rect: NSRect) -> (point: CGPoint, bounds: CGRect)? {
        let point = CGPoint(x: rect.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY)
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for window in windows where window[kCGWindowLayer as String] as? Int == 0 && window[kCGWindowOwnerPID as String] as? pid_t == pid {
            guard let box = window[kCGWindowBounds as String] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: box),
                  bounds.insetBy(dx: -2, dy: -2).contains(point) else { continue }
            return (point, bounds)
        }
        return nil
    }

    static func note(_ bundleID: String, _ rect: NSRect) {
        guard let place = name(rect) else { return }
        var all = places[bundleID] ?? [:]
        all[place] = Date().timeIntervalSince1970
        for old in all.sorted(by: { $0.value > $1.value }).dropFirst(limit) { all[old.key] = nil }
        places[bundleID] = all
        UserDefaults.standard.set(places, forKey: key)
    }

    /// Ô ở chỗ này hoá ra giữ chữ.
    static func forget(_ bundleID: String, _ rect: NSRect) {
        guard let place = name(rect), places[bundleID]?[place] != nil else { return }
        places[bundleID]?[place] = nil
        UserDefaults.standard.set(places, forKey: key)
    }
}

/// Các CHỖ trên màn hình (ô của con trỏ, theo từng trình duyệt Gecko) mà ở đó vừa có bằng chứng ô nuốt phím — con trỏ của
/// một terminal vẽ trong trang (fx.sh): textarea ẩn của terminal nằm đúng chỗ con trỏ của nó. Bộ gõ vừa được gắn vào một ô
/// rỗng có con trỏ nằm đúng một chỗ như vậy (quay lại terminal sau khi sang ứng dụng khác, đổi thẻ, tải lại trang) thì chữ
/// cái đầu tiên được soạn ngay để lấy bằng chứng (`GeckoSwallowWatch.probeWanted(eager:)`) — từ đầu tiên đúng ngay, không
/// rác nào hiện ra. Ô khác chỗ thì không: ô thường đang chạy bình thường không bao giờ bị soạn hộ ký tự nào. Đoán sai (một ô
/// thường nằm trùng đúng chỗ đó) chỉ là một chữ cái được soạn rồi chốt lại chính nó. Nhớ qua các lần chạy của bộ gõ.
/// Ngược lại: các chỗ mà ở đó một ô rỗng đã nhận chữ thường và cho thấy nó GIỮ chữ — ô chat, ô tìm kiếm. Bấm lại vào đúng chỗ ấy thì chữ đầu tiên dù viết hoa ("Đ": xterm.js cũng giữ lại chữ hoa) cũng ra dấu ngay,
/// không phải cho con số hiện ra trước để lấy bằng chứng. Chỉ trong bộ nhớ, và quên ngay khi ở chỗ ấy có bằng chứng là terminal.
enum GeckoPlainPlaces {
    private static let limit = 24, lifetime: TimeInterval = 12 * 3600
    private static var seen: [String: [(place: String, at: Double)]] = [:]
    static func note(_ bundleID: String, _ rect: NSRect) {
        guard let place = GeckoTerminalPlaces.name(rect) else { return }
        var list = (seen[bundleID] ?? []).filter { $0.place != place }
        list.append((place, ProcessInfo.processInfo.systemUptime))
        seen[bundleID] = Array(list.suffix(limit))
    }
    static func known(_ bundleID: String, _ rect: NSRect) -> Bool {
        guard let place = GeckoTerminalPlaces.name(rect) else { return false }
        return seen[bundleID]?.contains { $0.place == place && ProcessInfo.processInfo.systemUptime - $0.at < lifetime } ?? false
    }
    static func forget(_ bundleID: String, _ rect: NSRect) {
        guard let place = GeckoTerminalPlaces.name(rect) else { return }
        seen[bundleID]?.removeAll { $0.place == place }
    }
}

/// Chromium: các chỗ mà ở đó một ô trông như trống đã hoá ra là ô ẩn của Google Docs vừa mở. Cùng mức phóng thì con trỏ của tab Docs mới nào cũng đứng đúng chỗ ấy so với cửa sổ: chữ đầu tiên gõ ở đó thì hỏi ngay
/// (`ClientAdapter.askEarly`), để phím dấu tới liền sau nó đã biết, và con số không lóe lên trong tài liệu. Chỗ chưa gặp thì vẫn gõ đúng, chỉ là phím dấu đầu tiên có khi hiện ra vài chục mili giây. Nhớ qua các lần chạy.
enum DocsPlaces {
    private static let limit = 32, lifetime: TimeInterval = 60 * 24 * 3600, key = "docsPlaces"
    private static var seen: [String: [String: Double]] = (UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Double]]) ?? [:]
    static func note(_ bundleID: String, _ rect: NSRect) {
        guard let place = GeckoTerminalPlaces.name(rect) else { return }
        let now = Date().timeIntervalSinceReferenceDate, last = seen[bundleID]?[place]
        seen[bundleID, default: [:]][place] = now
        if let (x, y) = inWindow(rect) { seen[bundleID, default: [:]]["giữa \(x),\(y),\(Int(rect.height.rounded()))"] = now }
        if let all = seen[bundleID], all.count > limit { seen[bundleID] = Dictionary(uniqueKeysWithValues: all.sorted { $0.value > $1.value }.prefix(limit).map { ($0.key, $0.value) }) }
        if last.map({ now - $0 > 24 * 3600 }) ?? true { UserDefaults.standard.set(seen, forKey: key) }
    }
    static func known(_ bundleID: String, _ rect: NSRect) -> Bool {
        let now = Date().timeIntervalSinceReferenceDate
        guard let place = GeckoTerminalPlaces.name(rect), let all = seen[bundleID] else { return false }
        if let at = all[place] { return now - at < lifetime }
        // Cửa sổ đã dời hay đổi cỡ: trang Docs nằm giữa cửa sổ, nên tính từ giữa cửa sổ và từ mép trên của nó thì vẫn là chỗ ấy. (Danh sách cửa sổ tốn vài mili giây: chỉ hỏi khi đã gặp một tab Docs cùng mức phóng.)
        let height = Int(rect.height.rounded())
        let near = all.compactMap { name, at -> (x: Int, y: Int)? in
            guard name.hasPrefix("giữa "), now - at < lifetime else { return nil }
            let parts = name.dropFirst(5).split(separator: ",").compactMap { Int($0) }
            return parts.count == 3 && parts[2] == height ? (parts[0], parts[1]) : nil
        }
        guard !near.isEmpty, let (x, y) = inWindow(rect) else { return false }
        let same = near.contains { abs($0.x - x) <= 1 && abs($0.y - y) <= 1 }
        DebugLog.write("ô trống: cách giữa cửa sổ \(x), cách mép trên \(y) — chỗ của một tab Google Docs vừa mở: \(same)")
        return same
    }
    private static func inWindow(_ rect: NSRect) -> (x: Int, y: Int)? {
        SelfDrawnEditors.window(of: rect).map { (Int(($0.point.x - $0.bounds.midX).rounded()), Int(($0.point.y - $0.bounds.minY).rounded())) }
    }
}

enum GeckoTerminalPlaces {
    /// Ba ngày: người gõ ở terminal trong trang hằng ngày, nghỉ cuối tuần, vẫn được nhận ra ngay ở chữ đầu tiên.
    static let lifetime: TimeInterval = 3 * 24 * 3600
    /// Còn việc "trình duyệt này có gặp terminal kiểu fx.sh" thì nhớ hai tháng (`met`): biết sai cũng không hại gì ở ô thường.
    private static let metFor: TimeInterval = 60 * 24 * 3600
    private static let metKey = "geckoTerminalHeights"
    private static var heights: [String: [String: Double]] = (UserDefaults.standard.dictionary(forKey: metKey) as? [String: [String: Double]]) ?? [:]
    /// Số chỗ nhớ cho mỗi trình duyệt (dòng lệnh đầu trang, dòng cuối khi terminal đã cuộn, vài dòng giữa).
    static let limit = 32
    private static let key = "geckoTerminalPlaces"
    private static let refusedKey = "geckoNotTerminalPlaces"
    private static var seen: [String: [String: Double]] = (UserDefaults.standard.dictionary(forKey: key) as? [String: [String: Double]]) ?? [:]
    /// Các chỗ mà một ô ở đúng đó đã cho thấy nó GIỮ chữ (ô thường nằm trùng chỗ, hay trùng cột, với một terminal đã biết):
    /// không soạn sớm ở đó nữa — một ô thường chỉ bị soạn hộ một chữ cái đúng một lần.
    private static var refused: [String: [String: Double]] = (UserDefaults.standard.dictionary(forKey: refusedKey) as? [String: [String: Double]]) ?? [:]
    private static var savedAt = 0.0
    /// Chỗ con trỏ của terminal đứng yên sau lần gõ gần đây (giữa dòng lệnh đang gõ dở: chỗ nào cũng có thể), mới nhất ở cuối.
    /// Chỉ trong bộ nhớ: dùng một lần, lúc người dùng quay lại đúng chỗ ấy.
    private static var resting: [String: [String]] = [:]

    fileprivate static func name(_ rect: NSRect) -> String? {
        guard rect.size.height > 0, rect.size.height < 1e4, abs(rect.origin.x) < 1e7, abs(rect.origin.y) < 1e7 else { return nil }
        return "\(Int(rect.origin.x.rounded())),\(Int(rect.origin.y.rounded())),\(Int(rect.size.height.rounded()))"
    }

    /// Cùng CỘT và cùng chiều cao dòng với chỗ `place` ("x,y,cao"), ở hàng khác.
    private static func sameColumn(_ place: String, _ rect: NSRect) -> Bool {
        let parts = place.split(separator: ",")
        guard parts.count == 3, let x = Int(parts[0]), let h = Int(parts[2]) else { return false }
        return x == Int(rect.origin.x.rounded()) && h == Int(rect.size.height.rounded())
    }

    /// Cùng HÀNG với chỗ con trỏ dừng `place`, ở bên phải nó. fx.sh thật chỉ dời ô nhập ẩn tới con trỏ lúc ô được focus lại: chỗ đọc được lúc
    /// rời terminal là đầu đoạn vừa gõ, chỗ lúc quay lại là cuối đoạn ấy (IME Lab 51133874963: 202 → 278, cùng hàng 339).
    private static func alongRow(_ place: String, _ rect: NSRect) -> Bool {
        let parts = place.split(separator: ",")
        guard parts.count == 3, let x = Int(parts[0]), let y = Int(parts[1]), let h = Int(parts[2]) else { return false }
        let right = Int(rect.origin.x.rounded()) - x
        return y == Int(rect.origin.y.rounded()) && h == Int(rect.size.height.rounded()) && right > 0 && right < 1500
    }

    /// Chỗ này là chỗ con trỏ của một terminal vẽ trong trang đã biết: đúng chỗ đã nhớ, hay cùng cột + cùng chiều cao dòng
    /// với một chỗ đã nhớ (dấu nhắc lệnh của terminal ấy ở một HÀNG khác — sau mỗi lệnh dấu nhắc xuống một hàng, cột giữ
    /// nguyên) — `how` cho nhật ký. Trừ chỗ mà một ô thường đã cho thấy nó giữ chữ (`refuse`).
    static func match(_ bundleID: String, _ rect: NSRect) -> (known: Bool, how: String) {
        #if DEBUG
        // IME Lab: GECKO_PROOF=recent / none ép một mức cho cả lượt; bài có {COLD} ép "none" cho riêng bài đó.
        switch UserDefaults.standard.string(forKey: "labGeckoProof") {
        case "recent": return (true, "lab ép")
        case "none": return (false, "lab ép")
        default: break
        }
        #endif
        guard let place = name(rect) else { return (false, "không đọc được chỗ con trỏ") }
        let now = Date().timeIntervalSince1970
        func fresh(_ at: Double) -> Bool { now - at >= 0 && now - at < lifetime }
        if let at = refused[bundleID]?[place], fresh(at) { return (false, "ô ở chỗ này đã cho thấy nó giữ chữ") }
        if resting[bundleID]?.contains(place) == true { return (true, "đúng chỗ con trỏ dừng lần trước") }
        if resting[bundleID]?.last.map({ alongRow($0, rect) }) == true { return (true, "cùng hàng với chỗ con trỏ dừng lần trước") }
        guard let places = seen[bundleID] else { return (false, "chưa nhớ chỗ nào") }
        if let at = places[place], fresh(at) { return (true, "đúng chỗ đã nhớ") }
        if places.contains(where: { fresh($0.value) && sameColumn($0.key, rect) }) { return (true, "cùng cột với một chỗ đã nhớ") }
        return (false, "chỗ lạ")
    }

    static func known(_ bundleID: String, _ rect: NSRect) -> Bool { match(bundleID, rect).known }

    /// Trình duyệt này đã gặp terminal kiểu fx.sh (tự xoá trắng ô nhập) có cùng chiều cao dòng.
    static func met(_ bundleID: String, _ rect: NSRect) -> Bool {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "labGeckoProof") {
        case "recent": return true
        case "none": return false
        default: break
        }
        #endif
        let now = Date().timeIntervalSince1970, height = "\(Int(rect.size.height.rounded()))"
        if let at = heights[bundleID]?[height], now - at < metFor { return true }
        return seen[bundleID]?.contains { $0.key.hasSuffix("," + height) && now - $0.value < lifetime } ?? false
    }

    static func note(_ bundleID: String, _ rect: NSRect) {
        guard let place = name(rect) else { return }
        let now = Date().timeIntervalSince1970
        var places = seen[bundleID] ?? [:]
        let fresh = places[place] == nil
        places[place] = now
        let height = "\(Int(rect.size.height.rounded()))"
        if now - (heights[bundleID]?[height] ?? 0) > 24 * 3600 {
            heights[bundleID, default: [:]][height] = now
            UserDefaults.standard.set(heights, forKey: metKey)
        }
        places = places.filter { now - $0.value < lifetime }
        if places.count > limit {
            for old in places.sorted(by: { $0.value < $1.value }).prefix(places.count - limit) { places[old.key] = nil }
        }
        seen[bundleID] = places
        // Bằng chứng mới nhất thắng: chỗ từng bị gạch (một ô thường nằm trùng) nay lại có bằng chứng là terminal.
        if refused[bundleID]?[place] != nil {
            refused[bundleID]?[place] = nil
            UserDefaults.standard.set(refused, forKey: refusedKey)
        }
        guard fresh || now - savedAt > 60 else { return }      // chỗ đã biết: ghi xuống đĩa thưa thôi
        savedAt = now
        UserDefaults.standard.set(seen, forKey: key)
    }

    /// Terminal ở chỗ này hoá ra là xterm.js: soạn hộ chữ cái đầu ở đó không cho biết gì, chỉ để lại chữ ấy trong ô nhập ẩn của nó.
    static func forget(_ bundleID: String, _ rect: NSRect) {
        guard let place = name(rect) else { return }
        resting[bundleID]?.removeAll { $0 == place }
        guard seen[bundleID]?[place] != nil else { return }
        seen[bundleID]?[place] = nil
        UserDefaults.standard.set(seen, forKey: key)
    }

    /// Con trỏ của một terminal đã có bằng chứng đang đứng yên ở đây.
    static func rest(_ bundleID: String, _ rect: NSRect) {
        guard let place = name(rect) else { return }
        var places = resting[bundleID] ?? []
        places.removeAll { $0 == place }
        places.append(place)
        resting[bundleID] = places.suffix(8)
    }

    /// Ô ở chỗ này vừa cho thấy nó giữ chữ sau khi được soạn sớm một chữ cái: không soạn sớm ở đúng chỗ này nữa.
    static func refuse(_ bundleID: String, _ rect: NSRect) {
        guard let place = name(rect) else { return }
        resting[bundleID]?.removeAll { $0 == place }
        let now = Date().timeIntervalSince1970
        var places = (refused[bundleID] ?? [:]).filter { now - $0.value < lifetime }
        places[place] = now
        if places.count > limit {
            for old in places.sorted(by: { $0.value < $1.value }).prefix(places.count - limit) { places[old.key] = nil }
        }
        refused[bundleID] = places
        UserDefaults.standard.set(refused, forKey: refusedKey)
    }
}

/// Một controller cho mỗi ô nhập liệu.
///
/// Cách hoạt động (chế độ mặc định — không gạch chân), chi tiết trong `Session`:
/// - Phím không cần biến đổi được trả lại cho ứng dụng xử lý như bình thường.
/// - Khi cần thêm dấu, bộ gõ thay đúng đoạn chữ trước con trỏ bằng
///   `insertText(_:replacementRange:)` thay vì gửi phím Backspace giả, nên vùng gợi ý tự động
///   đang bôi đen (thanh địa chỉ, ô tìm kiếm) cũng bị thay luôn — không còn lỗi "dđ", "oô".
/// - Bộ gõ nhớ vị trí bắt đầu của từ; nếu con trỏ không còn ở đúng chỗ (Cmd+A, Cmd+Z, chuột...)
///   thì bỏ từ cũ và đọc lại từ trên màn hình.
///
/// Với các ứng dụng không hỗ trợ (terminal) thì dùng marked text như bộ gõ thông thường.
@objc(GTVInputController)
final class GTVInputController: IMKInputController {
    private let session: Session = {
        let s = Session()
        #if DEBUG
        s.log = { DebugLog.write("session: \($0)") }
        #else
        // Bản phát hành: chỉ các quyết định của bộ gõ (ô web, ô báo chậm), không kèm chữ người dùng gõ (ghi khi bật `trace`).
        s.trace = { DebugLog.event($0) }
        #endif
        return s
    }()
    private let adapter = ClientAdapter()
    private var bundleID = ""
    /// Số thứ tự của bộ nhận chữ này (macOS tạo một cái cho mỗi ứng dụng gắn bộ gõ).
    private let serial: Int = { GTVInputController.made += 1; return GTVInputController.made }()
    private static var made = 0
    /// Phím ngay trước là ⌫: lúc nó được bấm (thời điểm sự kiện).
    private var lastBackspaceStamp: Double?
    private var hotkeyArmedAt: TimeInterval?
    /// Lúc bộ gõ nhận lần nhấn đó (các lần đọc trạng thái phím bổ trợ của `LiveInput` theo đồng hồ này).
    private var hotkeyReceivedAt: TimeInterval = 0
    /// Ô đang gắn là ô văn bản hay view terminal (hỏi một lần lúc gắn); nil: chưa biết (ô tạm), hỏi lại ở phím kế tiếp.
    private var clientKind: ClientKind? {
        didSet { if clientKind == nil { chromiumWeb = false; webKitView = false; webKitField = false } }
    }
    /// Ô của AppKit (NSTextView, mọi ô NSTextField) hay của WebKit (WKWebView — Dorion và các ứng dụng Tauri khác, Safari): chỉ hai bộ
    /// này khai báo NSTextInsertionUndoable. WebKit gắn bộ gõ vào ô MUỘN khi ô được trang tự focus: ký tự đầu tiên người
    /// dùng gõ đi thẳng vào trang (`Session.resumeTypedBeforeAttach`).
    private var webKitView = false
    /// Ô của chính WebKit: AppKit còn khai báo `NSFont`, `WebViewImpl::validAttributesForMarkedText` thì không.
    private var webKitField = false
    /// Lúc bộ gõ được gắn vào ô đang gõ, có nút chuột nào đang bấm lúc đó không (gắn vì người dùng click vào ô), và số phím
    /// bộ gõ đã thấy từ lúc gắn.
    private var attachedAt = 0.0
    /// Terminal vẽ trong trang (Gecko): phím gần nhất, và đang có hẹn giờ chờ tay ngừng gõ chưa (`scheduleGeckoRest`).
    private var geckoKeyAt = 0.0
    private var geckoRestPending = false
    private var attachedByClick = false
    private var keysSinceAttach = 0
    /// WebKit gắn bộ gõ vào ô NGAY LÚC nó chuyển phím kế tiếp cho bộ gõ (đo: Dorion trên máy người dùng 23 và 39 ms từ lúc
    /// gắn tới lúc phím đó xử lý xong; Safari trên IME Lab 23 ms) — tức phím ấy được bấm TRƯỚC lúc gắn. Phím đầu tiên bấm
    /// muộn hơn lúc gắn quá ngần này giây thì ô được gắn vì việc khác (click vào ô rồi mới gõ): không đọc lại gì.
    private static let attachResumeWindow = 0.1
    /// Số chữ cái nhiều nhất có thể đã lọt ra ngoài trước khi ô được gắn.
    private static let attachResumeLetters = 3
    /// Ô web của Chromium (Chrome, Electron): gõ theo `Session.handleWeb` (bộ gõ tự giữ vị trí từ đang gõ, không bỏ dấu khi
    /// trang chậm).
    private var chromiumWeb = false
    /// RenderWidgetHostViewCocoa (render_widget_host_view_cocoa.mm) khai báo đúng 4 thuộc tính này (AppKit có thể thêm
    /// NSDictationHiliteMarkedText).
    private static let chromiumWebAttributes: Set<String> = [
        "NSUnderline", "NSUnderlineColor", "NSMarkedClauseSegment", "NSTextInputReplacementRangeAttributeName",
    ]
    /// Ô của ứng dụng Java chạy JDK gốc (AWT bỏ qua vùng thay chữ): chỉ soạn được bằng marked text, xem `JavaDetector`.
    /// Java chạy JetBrains Runtime nhận vùng thay chữ nên gõ trực tiếp như ô thường (false). nil: chưa biết.
    private var javaView: Bool?
    /// Ô Java chạy JetBrains Runtime: gõ trực tiếp (xem `commitComposition`).
    private var directJava = false
    /// Phím gần nhất gõ trực tiếp qua trợ thủ Java (`JavaHelper`): như `directJava`.
    private var helperRoute = false
    /// Phím gần nhất thật sự gõ trực tiếp ở ô Java (JetBrains Runtime hay trợ thủ) — không phải soạn từng từ, dù ô đó
    /// từng gõ trực tiếp (người dùng vừa bật "Soạn từng từ" cho ứng dụng). Xem `commitComposition`.
    private var directRoute = false
    /// Số lần đổi focus trợ thủ Java báo ở phím trước (xem `javaHelperDirect`).
    private var javaFocus: Int?
    /// Đã xét lại loại ô theo bộ công cụ của ứng dụng chưa (SwiftTerm bản mới, xem `refineKind`) — một lần cho mỗi lần gắn.
    private var kindRefined = false
    /// Ô Java, ô winit: chốt từ đang gạch chân sau một lúc không gõ (xem `scheduleIdleCommit`).
    private var idleCommit: DispatchWorkItem?
    /// Phím gần nhất đi đường soạn từ của ứng dụng winit (egui, iced… — không phải terminal): view coi mọi phím tới lúc đang có
    /// marked text là của bộ gõ. Xem `scheduleIdleCommit` và chỗ xử lý flagsChanged.
    private var winitRoute = false
    /// Đường phím (ứng dụng winit khi người dùng đã cấp quyền gửi phím): không soạn từ, sửa chữ bằng phím ⌫ + chữ (`KeyField`).
    private var keyRoute = false
    private lazy var keyField: KeyField = {
        let field = KeyField()
        field.post = { [weak self] batch in
            let replay = self?.keyReplay
            self?.keyReplay = nil
            return KeyPoster.shared.post(backspaces: batch.backspaces, thenKey: replay)
        }
        return field
    }()
    /// Phím / click bộ gõ không thấy, báo ở một phím của chính bộ gõ (đường phím): tính cho phím kế tiếp của người dùng.
    private var carriedGap: KeyGap = .none
    /// Lần sửa hoãn lại vì ứng dụng đang xử lý phím chậm hơn người gõ.
    private var keyFlush: DispatchWorkItem?
    /// Phím (⏎) gửi lại ngay sau lần sửa kế tiếp.
    private var keyReplay: CGKeyCode?
    /// Ký tự bộ gõ chốt vào ô để giữ phím của người dùng lại (winit chỉ không chuyển phím cho ứng dụng khi bộ gõ vừa chốt
    /// chữ): U+200B, không hiện gì và không chiếm chỗ (egui, cosmic-text coi là ký tự vô hình); lần sửa gửi kèm xoá nó ngay.
    private static let keyHold = "\u{200B}"
    /// Đo lần sửa gần nhất: lúc bộ gõ trả lời ứng dụng, lúc phím đầu / phím gần nhất của lần sửa quay lại, khoảng hở lớn nhất
    /// giữa hai phím liền nhau. Ứng dụng xử lý cả loạt phím trong một lượt — không vẽ khung hình nào giữa chừng — khi không
    /// có khoảng hở nào dài cỡ một khung hình.
    private var keyEdit: (returned: Double, first: Double?, last: Double?, maxGap: Double, minGap: Double)?
    /// Khoảng cách thường gặp giữa hai phím liền nhau của một lần sửa khi ứng dụng xử lý chúng liền một mạch (một lượt hỏi bộ
    /// gõ mỗi phím): trung bình trượt của khoảng nhỏ nhất trong mỗi lần sửa. Máy thật cỡ 0,3 – 0,6 ms; máy ảo của lab 2,5 ms.
    private static var keyStep = 0.0005
    /// Số micro giây bộ gõ nán lại sau khi gửi lần sửa (xem `postKeyEdit`): tăng khi đo thấy loạt phím tới rời rạc.
    private static var keySettle: UInt32 = 0
    /// Hai phím liền nhau của một lần sửa cách nhau quá chừng này (giây) so với nhịp thường gặp: ứng dụng đã kịp rảnh tay
    /// giữa chừng — có thể đã vẽ một khung hình với chữ mới xoá dở.
    private static var keyLate: Double { 0.002 + 3 * keyStep }
    /// Phím tới bộ gõ muộn hơn lúc bấm quá chừng này (giây): ứng dụng đang chậm, có thể còn phím của người dùng chờ trong hàng
    /// đợi trước các phím bộ gõ sắp gửi — hoãn lần sửa tới lúc ngừng tay.
    private static let keyLagLimit = 0.025
    private static let keyFlushAfter = 0.04
    /// Số lần sửa được phép cùng trên đường. Phím của người dùng tới lúc lần sửa trước chưa về hết (gõ hai phím dấu liền
    /// tay, ứng dụng vẽ một khung hình chậm) được giữ lại và sửa chồng lên một lần — chữ không nháy. Chồng tiếp nữa thì
    /// mỗi phím phải làm lại toàn bộ phần chữ từ lần sửa đầu còn dang dở: lần sau dài hơn lần trước một ký tự, hàng chục
    /// phím ⌫ và chữ chốt cùng nằm trên đường (nhật ký máy người dùng ở Serein, lúc ứng dụng khựng: 5 phím liền, 20 phím ⌫,
    /// 2 phím không bao giờ tới — cả từ biến mất). Quá giới hạn thì phím đi thẳng vào ô như phím thường, và khi các phím đã
    /// gửi tới hết bộ gõ gửi MỘT lần sửa cho tất cả.
    private static let keyStackLimit = 2
    /// Lý do ngắt báo ở một phím của chính bộ gõ (đi cùng `carriedGap`).
    private var carriedReason = ""
    /// Ứng dụng mà bộ gõ tự xoá cả từ ở ⌥⌫ (`AppToolkit.asciiWordApps`): còn chữ đang theo dõi trong ô thì đọc trạng thái nút
    /// chuột tiếp bấy nhiêu giây sau phím cuối (thường chỉ 5 s, `KeyWatch.observe`). Trên macOS 27 bộ đếm click của hệ thống
    /// chỉ công bố mỗi 0,5 s: đã ngừng đọc thì không biết được có click nào ngay trước phím này không, bộ gõ phải bỏ phần
    /// chữ đang theo dõi — gõ xong, ngừng đọc lại câu vài giây rồi ⌥⌫ thì từ có dấu lại chỉ bị xoá phần đuôi. Một lần đọc
    /// tốn khoảng 30 µs, mỗi 8 ms (đo trên máy người dùng: 0,6 % một nhân trong lúc đọc).
    private static let keyDraftWatch = 30.0
    /// Số hiệu lần xem lại bộ đệm đang hẹn cho ô nuốt phím (`scheduleSwallowRecheck`): phím mới tới là lần hẹn cũ bỏ.
    private var swallowRecheck = 0
    /// Phím trước đi đường ô web Chromium: mọi phím đặc biệt đều qua bộ gõ (sổ phím không coi phím chưa tới là phím đi vòng).
    private var webRoute = false

    // MARK: - Vòng đời

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]).rawValue)
    }

    override func activateServer(_ sender: Any!) {
        let outer = PendingQuestion.enter()
        defer { PendingQuestion.leave(outer) }
        // Đang giữ một phím chờ ô báo kịp mà bộ gõ được gắn lại, không qua `deactivateServer`: phím đó phải vào ô trước.
        if session.holding { commit(sender) }
        session.reset()
        session.fieldChanged()
        adapter.forwarding.reset()
        adapter.swallow.reset()
        adapter.stepsRestart()
        adapter.fieldAttached()
        adapter.swallowCaretAtLastKey = nil
        adapter.swallowLastKeyAt = nil
        adapter.swallowUnmoved = false
        adapter.swallowStill = false
        adapter.swallowPlaceAtLastKey = nil
        adapter.swallowPlaceBefore = nil
        adapter.echo = CaretEcho()
        adapter.swallowCaretFollows = false
        adapter.swallowCaretHidden = false
        adapter.afterSettle = { [weak self] in self?.swallowBarrierAnswered() }
        adapter.lookAgain = { [weak self] in
            guard let self else { return }
            if self.adapter.geckoWatching { self.lookAtGeckoAgain() } else { self.lookAtSwallowField() }
        }
        // Chữ cái của lần dò còn đang soạn mà bộ gõ được gắn lại (không qua lời yêu cầu chốt nào): chốt đúng chữ ấy trước.
        if adapter.gecko.probing, let client = sender as? Client { adapter.commitGeckoOwn(client) }
        adapter.gecko.reattached()
        adapter.geckoTyped = nil
        adapter.geckoGave = false
        adapter.geckoNoted = nil
        adapter.geckoMet = false
        adapter.geckoPlacePending = false
        adapter.geckoCaretEmulated = false
        adapter.geckoOwn = nil
        adapter.geckoStart = nil
        adapter.lastSettleTook = nil
        adapter.pageQueue = PageQueue()
        adapter.keySerial &+= 1
        adapter.selfDrawn = SelfDrawnField()
        adapter.windowJustOpened = false
        adapter.window = EditWindowWatch()
        adapter.docs = DocsLedger()
        (adapter.docsFollowing, adapter.docsOpenedAt, adapter.enteredTerminal) = (false, nil, false)
        adapter.dropWindowEdits()
        adapter.geckoEpoch &+= 1
        adapter.pointerAtLastKey = nil
        hotkeyArmedAt = nil
        Hotkey.attached()
        clientKind = nil
        kindRefined = false
        javaView = nil
        directJava = false
        helperRoute = false
        directRoute = false
        winitRoute = false
        leaveKeyRoute()
        javaFocus = nil
        idleCommit?.cancel()
        guard let client = sender as? Client else { return }
        bundleID = client.bundleIdentifier() ?? ""
        KeyWatch.shared.rebase()
        classify(client)                             // một lần cho mỗi lần gắn
        attachedAt = ProcessInfo.processInfo.systemUptime
        attachedByClick = NSEvent.pressedMouseButtons != 0
        keysSinceAttach = 0
        if clientKind == .textView { javaView = false }
        if clientKind == .terminalView, !Settings.knownTerminals.contains(bundleID) {
            JavaDetector.prefetch(bundleID)          // có kết quả trước phím đầu tiên
        }
        #if DEBUG
        // IME Lab: thuộc tính marked text ô nhập liệu nhận — phân biệt view terminal với ô văn bản thường (NSTextView).
        LabSelect.client = client
        DebugLog.write("activateServer \(bundleID) kind=\(clientKind.map { "\($0)" } ?? "-")\(chromiumWeb ? " web" : "") attrs=[\(Self.markedTextAttributes(client).joined(separator: ","))] sel=\(client.selectedRange()) len=\(client.length())")
        #else
        DebugLog.event("activateServer \(bundleID) kind=\(clientKind.map { "\($0)" } ?? "-")\(chromiumWeb ? " web" : "")\(webKitView ? " webkit" : "")\(attachedByClick ? " (đang bấm chuột)" : "")")
        #endif
        Modes.shared.attached(self, bundleID: bundleID)
        Modes.shared.clientActivated(client, bundleID: bundleID)
        _ = AppToolkit.profile(bundleID)   // kiểm tra trước ở luồng nền, có kết quả trước khi cần
    }

    private static func markedTextAttributes(_ client: Client) -> [String] {
        (client.validAttributesForMarkedText() as? [Any] ?? []).map { "\($0)" }
    }

    /// Byte terminal gửi xuống shell cho phím (kiểu cũ, không giao thức bàn phím kitty), cho các phím Ghostty nuốt khi
    /// đang có marked text: Enter, Tab, ⌫, Esc, ←, Home, End, PgUp, PgDn, ⌦, Ctrl+chữ. nil cho phím khác (Ghostty tự
    /// phát lại ↑ ↓ →) và phím có ⌘/⌥, ⇧ (trừ Esc).
    private static func legacyBytes(_ event: NSEvent, _ flags: NSEvent.ModifierFlags) -> String? {
        guard flags.isDisjoint(with: [.command, .option]) else { return nil }
        switch event.keyCode {
        case 53: return "\u{1b}"                                 // Esc
        case 36, 76: return flags.isEmpty ? "\r" : nil           // Return, Enter
        case 48: return flags.isEmpty ? "\t" : (flags == [.shift] ? "\u{1b}[Z" : nil)   // Tab, ⇧⇥
        case 51: return flags.isEmpty ? "\u{7f}" : nil           // Delete
        case 123: return flags.isEmpty ? "\u{1b}[D" : nil        // ←
        case 115: return flags.isEmpty ? "\u{1b}[H" : nil        // Home
        case 119: return flags.isEmpty ? "\u{1b}[F" : nil        // End
        case 116: return flags.isEmpty ? "\u{1b}[5~" : nil       // PgUp
        case 121: return flags.isEmpty ? "\u{1b}[6~" : nil       // PgDn
        case 117: return flags.isEmpty ? "\u{1b}[3~" : nil       // ⌦
        default:
            guard flags == [.control], let chars = event.characters, chars.unicodeScalars.count == 1,
                  let c = chars.unicodeScalars.first, c.value < 0x20 else { return nil }
            return chars                                         // Ctrl+chữ: ký tự điều khiển
        }
    }

    #if DEBUG
    /// IME Lab, ứng dụng chưa biết nó nhận chữ kiểu gì: mỗi phím số là một câu lệnh IMK, mọi phím khác đi thẳng; ghi lại những gì nó trả lời.
    private func labProbe(_ event: NSEvent, _ flags: NSEvent.ModifierFlags, _ client: Client) -> Bool {
        let none = NSRange(location: NSNotFound, length: NSNotFound)
        func state() -> String {
            var line = NSRect.zero
            _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &line)
            let sel = client.selectedRange(), marked = client.markedRange()
            return "sel=\(sel.location == NSNotFound ? "-" : "\(sel.location)"),\(sel.length) marked=\(marked.location == NSNotFound ? "-" : "\(marked.location)"),\(marked.length) len=\(client.length()) ô=(\(line.origin.x),\(line.origin.y),\(line.width),\(line.height))"
        }
        let chars = event.characters ?? ""
        let op = flags.isEmpty ? chars.first?.wholeNumberValue : nil
        DebugLog.write("LAB phím \(event.keyCode) \(chars.debugDescription) trước: \(state())")
        if UserDefaults.standard.integer(forKey: "labProbeSet") == 2, let op {
            // Tern: ký tự hai đơn vị UTF-16 mà shell coi là một chữ — thay trọn nó thì ô cho xoá bao nhiêu?
            let sets: [Int: (String, NSRange)] = [1: ("\u{1D5D1}", none), 2: ("ỏ", NSRange(location: 0, length: 2)), 3: ("\u{1D5D1}\u{1D5D1}\u{1D5D1}", none), 4: ("ếu", NSRange(location: 0, length: 6)),
                                                  5: ("\u{E0100}", none), 6: ("ữ", NSRange(location: 0, length: 2)), 7: ("\u{1F600}", none)]
            guard let (text, range) = sets[op] else { return false }
            client.insertText(text, replacementRange: range)
            DebugLog.write("LAB lệnh bộ 2/\(op) sau: \(state())")
            return true
        }
        if UserDefaults.standard.integer(forKey: "labProbeSet") == 3, let op {
            // Tern: dấu tổ hợp bám vào chữ đứng trước; trình soạn dòng xoá cả cụm chữ — thay lần chèn dấu ấy thì xoá được chữ gõ từ trước ⌫?
            let x = "\u{323}"
            let steps: [Int: [(String, Int)]] = [1: [(x, 0)], 2: [("ọ", 1)], 3: [(x, 1)], 4: [(x + x, 0)], 5: [("ọc", 2)], 6: [(x, 0), ("ọ", 1)], 7: [(x + x, 0), ("ọc", 2)], 8: [(x, 0), (x, 1), ("ọc", 1)], 9: [("ọc", 1)]]
            for (text, n) in steps[op] ?? [] {
                client.insertText(text, replacementRange: n == 0 ? none : NSRange(location: max(0, client.selectedRange().location - n), length: n))
                DebugLog.write("LAB lệnh bộ 3/\(op) sau \(text.unicodeScalars.map { String($0.value, radix: 16) }): \(state())")
            }
            return true
        }
        switch op {
        case 1: client.insertText("\u{7f}X", replacementRange: none)
        case 2: client.insertText("y\u{7f}\u{7f}X", replacementRange: none)
        case 3: client.insertText("X", replacementRange: NSRange(location: 0, length: 1))
        case 4: client.insertText("pqrs", replacementRange: none)
        case 5: client.insertText("XY", replacementRange: NSRange(location: 2, length: 2))
        case 6: client.insertText("", replacementRange: NSRange(location: 0, length: 1))
        case 7:
            client.setMarkedText("mn", selectionRange: NSRange(location: 2, length: 0), replacementRange: none)
            DebugLog.write("LAB đang soạn: \(state())")
            client.insertText("X", replacementRange: none)
        case 8: client.insertText("\u{8}X", replacementRange: none)
        case 9: client.insertText("ảẳ", replacementRange: none)
        default: return false
        }
        DebugLog.write("LAB lệnh \(op!) sau: \(state())")
        return true
    }
    #endif

    /// Loại ô (và ô web Chromium), từ một lần đọc thuộc tính marked text.
    private func classify(_ client: Client) {
        let attrs = Self.markedTextAttributes(client)
        let kind = ClientKind.classify(attrs)
        clientKind = kind == .placeholder ? nil : kind
        chromiumWeb = clientKind != nil
            && Set(attrs).subtracting(["NSDictationHiliteMarkedText"]) == Self.chromiumWebAttributes
        webKitView = clientKind == .textView && attrs.contains("NSTextInsertionUndoable")
        webKitField = webKitView && !attrs.contains("NSFont")
    }

    /// Hồ sơ bộ công cụ cho chính Ô đang gõ. Ứng dụng tự vẽ giao diện (Qt, GTK, winit…) vẫn có ô của AppKit, WebKit hay trình duyệt
    /// nhúng trong cửa sổ của nó — trang đăng nhập (WKWebView) của RustCord / Serein, ô tìm trong menu Trợ giúp: các ô đó thay chữ
    /// được như ở mọi ứng dụng khác.
    private func viewProfile(_ client: Client) -> AppToolkit.Profile {
        if clientKind == nil { classify(client) }
        if webKitView || chromiumWeb { return AppToolkit.profile(bundleID).inStandardView }
        return clientKind == .terminalView && !Settings.knownTerminals.contains(bundleID)
            ? AppToolkit.profileInSelfDrawnView(bundleID) : AppToolkit.profile(bundleID)
    }

    /// Ô tự vẽ mà GTV sửa chữ thẳng được, và cách sửa (`AppToolkit.Profile.direct`).
    private func directStyle(_ client: Client) -> TerminalStyle? {
        guard !Settings.knownTerminals.contains(bundleID), !Settings.shared.useMarked(for: bundleID) else { return nil }
        let toolkit = viewProfile(client)
        guard let direct = toolkit.direct, isSelfDrawn(client), !toolkit.vte || !AppToolkit.hasChildren(bundleID) else { return nil }
        return direct
    }

    private func isSelfDrawn(_ client: Client) -> Bool {
        if clientKind == nil { classify(client) }
        return clientKind == .terminalView
    }

    /// Loại ô; nil khi InputMethodKit chưa gắn ô thật (ô tạm).
    private static func kind(of client: Client) -> ClientKind? {
        let kind = ClientKind.classify(markedTextAttributes(client))
        return kind == .placeholder ? nil : kind
    }

    /// View terminal của SwiftTerm từ 04/2026 khai báo đúng [NSUnderline, NSMarkedClauseSegment, NSGlyphInfo] — trông như ô
    /// văn bản nhưng bỏ qua vùng thay và báo con trỏ là chỉ số ô màn hình. Chỉ tin bộ ba này ở ứng dụng có SwiftTerm.
    private func refineKind(_ client: Client, _ toolkit: AppToolkit.Profile) {
        guard !kindRefined, toolkit.swiftTerm, clientKind == .textView else { return }
        kindRefined = true
        let attrs = Set(Self.markedTextAttributes(client)).subtracting(["NSDictationHiliteMarkedText"])
        if attrs == ["NSUnderline", "NSMarkedClauseSegment", "NSGlyphInfo"] {
            clientKind = .terminalView
            javaView = false
        }
    }

    /// Ô của ứng dụng Java chạy JDK gốc (AWT, Swing, JavaFX): không khai báo thuộc tính marked text nào, trong tiến trình chạy
    /// máy ảo Java không nhận vùng thay chữ. Hỏi một lần cho mỗi ô (ô tạm của InputMethodKit: hỏi lại ở phím sau).
    private func isJavaView(_ client: Client) -> Bool {
        if let javaView { return javaView }
        if clientKind == nil { classify(client) }
        switch clientKind {
        case .terminalView?:
            guard let runtime = JavaDetector.runtime(bundleID, wait: 0.05) else { return false }   // chưa biết: hỏi lại sau
            javaView = runtime == .stock || runtime == .composing
            directJava = runtime == .replacing
            return javaView == true
        case .textView?:
            javaView = false
            return false
        default:
            return false
        }
    }

    /// Ô Java (JDK gốc): loại ô đang giữ focus theo trợ thủ GTV trong máy ảo (`JavaWire.Focus`); nil: máy ảo không có trợ thủ.
    /// Hỏi vị trí con trỏ trước khi đọc trạng thái: câu trả lời đi qua luồng sự kiện của Java, nên khi nó về thì mọi lần đổi
    /// focus xảy ra trước phím này đã được trợ thủ ghi lại.
    private func javaHelperFocus() -> JavaWire.Focus? {
        guard JavaDetector.helper(bundleID) != nil else {      // không có trợ thủ: khỏi hỏi ô
            javaFocus = nil
            JavaDetector.loadHelper(bundleID)                  // chưa nạp được (máy ảo đang bận): thử lại, có hạn
            return nil
        }
        adapter.remembersSelection = true
        _ = adapter.selectedRange()
        guard let state = JavaDetector.helper(bundleID) else { return nil }
        if let last = javaFocus, last != state.serial {
            // Con trỏ sang ô khác trong cùng cửa sổ Java (bộ gõ không được gắn lại): từ đang gõ thuộc về ô cũ.
            DebugLog.event("Java: ô giữ focus đổi (\(last) → \(state.serial)) — bắt đầu từ mới")
            idleCommit?.cancel()
            session.reset()
            session.fieldChanged()
        }
        javaFocus = state.serial
        return state.focus
    }

    /// Terminal mà view terminal luôn báo con trỏ ở 0 (`Settings.cursorlessTerminals`): báo vị trí khác 0 là đang gõ trong
    /// một ô văn bản của app (Muxy: thanh Find không làm bộ gõ được gắn lại nên không thấy qua `activateServer`).
    private static func inTextField(_ client: Client, _ bundleID: String) -> Bool {
        guard Settings.cursorlessTerminals.contains(bundleID) else { return false }
        let sel = client.selectedRange()
        return sel.location != NSNotFound && sel.location > 0
    }

    /// Hỏi ô một câu: ứng dụng trả lời được là đã hết bận (`LinkWatch`).
    func pokeField() { PendingQuestion.asking { _ = (client() as? Client)?.selectedRange() } }
    /// Chọn chế độ `id` từ BÊN TRONG ứng dụng đang gắn (cách của InputMethodKit), không phải từ tiến trình bộ gõ.
    func selectInApp(_ id: String) { PendingQuestion.asking { (client() as? Client)?.selectMode(id) } }

    override func deactivateServer(_ sender: Any!) {
        let outer = PendingQuestion.enter()
        defer { PendingQuestion.leave(outer) }
        DebugLog.event("deactivateServer \(bundleID)")
        Modes.shared.detached(self)
        if let client = sender as? Client {
            if chromiumWeb {
                let terminal = adapter.swallow.keepsSome || adapter.swallow.clearsItself || adapter.swallow.keepsNothing
                XtermCarets.left(bundleID, at: terminal ? Self.caretRect(client) : nil, keeps: adapter.swallow.keepsSome)
            }
        }
        adapter.keySerial &+= 1             // hẹn giờ đang hỏi ô này dở chừng không còn việc gì
        abandonGeckoMarker(sender)
        idleCommit?.cancel()
        leaveKeyRoute()
        commit(sender)
        LiveInput.shared.endTerminal()      // rời ô: không cần đọc trạng thái phím cho nó nữa (pin)
    }

    /// Ứng dụng (hay InputMethodKit) muốn chốt — không phải lúc mất focus (đó là `deactivateServer`). Gõ trực tiếp thì giữ
    /// từ đang gõ nếu nó vẫn nằm nguyên trước con trỏ, xem `Session.commitRequested`.
    override func commitComposition(_ sender: Any!) {
        let outer = PendingQuestion.enter()
        defer { PendingQuestion.leave(outer) }
        if !Settings.passwordHosts.contains(bundleID) { DebugLog.event("commitComposition \(bundleID)") }
        abandonGeckoMarker(sender)
        // Java: AWTView gọi abandonInput sau MỌI lần chèn chữ, kể cả chữ của phím đi thẳng — trước khi chữ đó vào văn bản. Ô
        // gõ trực tiếp (JetBrains Runtime) không có gì đang soạn: bỏ từ ở đây thì từ không bao giờ đủ dài để thêm dấu (IME Lab
        // 44067817184: mọi phím "đi thẳng"). Mỗi lần sửa vẫn đối chiếu lại với màn hình (`Session.lostTrack`, `replace`).
        if directRoute || keyRoute { return }        // đường phím: không có gì đang soạn
        let saved = adapter.client
        adapter.client = sender as? Client
        session.commitRequested(adapter.client == nil ? nil : adapter)
        adapter.client = saved
    }

    /// macOS báo chế độ Tiếng Việt / Tiếng Anh. InputMethodKit gọi hàm này cả ngay SAU mỗi lần gắn bộ gõ vào ô nhập liệu
    /// (`activateServer`), với chế độ đang chọn — có lúc sau cả phím đầu tiên: gõ ngay khi ô vừa hiện (TinyCast, Spotlight:
    /// ⌘Space rồi gõ liền "d9…"). Chế độ không đổi thì không đụng tới từ đang gõ — chốt từ ở đây làm quên chữ 'd' vừa gõ,
    /// "d9a38ng" thành "d9ẳng".
    override func setValue(_ value: Any!, forTag tag: Int, client sender: Any!) {
        let outer = PendingQuestion.enter()
        defer { PendingQuestion.leave(outer) }
        guard tag == Int(kTextServiceInputModePropertyTag), let mode = value as? String else {
            super.setValue(value, forTag: tag, client: sender)
            return
        }
        let wasVietnamese = Modes.shared.vietnamese
        Modes.shared.modeSelected(mode, by: bundleID)
        let changed = Modes.shared.vietnamese != wasVietnamese
        DebugLog.event("setValue \(mode) \(bundleID): \(changed ? "đổi chế độ" : "chế độ không đổi, giữ từ đang gõ")")
        guard changed else { return }
        commit(sender)
        KeyWatch.shared.rebase()             // phím đổi chế độ (🌐, ⌃Space…) không tới bộ gõ
        adapter.gecko.disturbed(now: ProcessInfo.processInfo.systemUptime)            // phím gõ ở chế độ kia bộ theo dõi không thấy
        adapter.swallow.docsForgotten()
    }

    /// Chốt từ đang gõ với ô `sender`. Giữ lại ô của phím đang xử lý nếu lời gọi lồng vào giữa `handle`.
    private func commit(_ sender: Any?, clicked: Bool = false) {
        let saved = adapter.client
        adapter.client = sender as? Client
        session.commit(adapter.client == nil ? nil : adapter, clicked: clicked)
        adapter.client = saved
    }

    // MARK: - Xử lý phím

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        let outer = PendingQuestion.enter()
        defer { PendingQuestion.leave(outer) }
        guard let event, let client = sender as? Client else { return false }
        defer { if event.type == .keyDown { ClientAdapter.keyAnsweredAt = ProcessInfo.processInfo.systemUptime } }
        // Bộ gõ khởi động lại khi ô nhập liệu đang mở (vd. sau khi cập nhật): không có activateServer cho ô đó.
        if bundleID.isEmpty { bundleID = client.bundleIdentifier() ?? "" }
        Modes.shared.eventArrived(self, bundleID: bundleID)
        // Ô mật khẩu của chính macOS: mọi phím đi thẳng, không dấu vết nào (`Settings.passwordHosts`).
        if Settings.passwordHosts.contains(bundleID) {
            hotkeyArmedAt = nil
            return false
        }
        let settings = Settings.shared
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        #if DEBUG
        if event.type == .keyDown, UserDefaults.standard.bool(forKey: "labProbe") { return labProbe(event, flags, client) }
        #endif

        switch event.type {
        case .flagsChanged:
            KeyWatch.shared.noteModifiers(flags)
            LiveInput.shared.eventReceived(at: event.timestamp)
            // Ô winit đang soạn dở một từ: phím tắt tới lúc đó bị view nuốt (phím có ⌘ thì AppKit không gọi doCommandBySelector,
            // winit không chuyển phím cho ứng dụng — IME Lab 47781268540: "việt" ⌘A ⌫ còn nguyên "việ"). Chốt từ ngay khi ⌘ / ⌃ /
            // ⌥ được nhấn, trước khi phím tắt tới.
            if winitRoute, session.composing, !flags.isDisjoint(with: [.command, .control, .option]) {
                DebugLog.event("winit: chốt từ đang soạn khi phím bổ trợ được nhấn (\(bundleID))")
                commit(client)
            }
            // Phím tắt chuyển Anh/Việt: nhấn rồi nhả tổ hợp phím bổ trợ, không kèm phím nào khác.
            if settings.vietnameseLock {
                hotkeyArmedAt = nil             // đang khoá ở Tiếng Việt: không nghe phím tắt
            } else if let hotkey = settings.hotkey.flags {
                let stamp = Hotkey.time(of: event)
                if !flags.isEmpty, Hotkey.modifiersChanged(flags, keyCode: event.keyCode, hotkey: hotkey, at: stamp) {
                    Modes.shared.hotkeyModifierPressed(at: stamp)
                }
                if flags == hotkey {
                    // Chỉ khi đi LÊN tới tổ hợp (phím vừa đổi là một phím của tổ hợp). Nhả ⌥ của ⌥⌘⇧V cũng về đúng ⌘⇧,
                    // nhưng chữ V đã bấm trước đó: tính từ lúc này thì lần nhả ⌘⇧ sau đó trông như nhấn "trơn" và chế độ
                    // tự đổi. Xét theo chính sự kiện (không nhớ trạng thái): phím nhả ở ứng dụng khác không làm kẹt gì.
                    if hotkeyArmedAt == nil, Hotkey.changedKeyBelongs(to: hotkey, keyCode: event.keyCode) {
                        hotkeyArmedAt = stamp
                        hotkeyReceivedAt = ProcessInfo.processInfo.systemUptime
                        Modes.shared.chordPressed()
                        Hotkey.heldAtArm = LiveInput.shared.anyHeld()
                        LiveInput.shared.trackHID(for: 3)        // phím / click lúc đang giữ: xem `Hotkey.tap`
                    }
                } else if flags.isEmpty {
                    // Phím tắt như ⌘⇧Z được ứng dụng xử lý trước, bộ gõ không thấy phím Z:
                    // hỏi hệ thống xem có phím/click nào xen vào không.
                    if let armed = hotkeyArmedAt {
                        let received = hotkeyReceivedAt
                        switch Hotkey.tap(since: armed, released: stamp) {
                        case .clean:
                            DebugLog.mode("phím tắt đổi Anh/Việt (\(bundleID); \(Hotkey.tapShape(armed: armed, released: stamp)))")
                            commit(client)
                            // Chọn chế độ ngoài lúc đang xử lý sự kiện phím.
                            let lead = Hotkey.lead(to: armed)
                            DispatchQueue.main.async { Modes.shared.tappedClean(receivedAt: received, lead: lead) }
                        case let verdict where verdict == .unknown || verdict == .unsure:
                            let quick = verdict == .unknown && stamp - armed <= Hotkey.quickTap
                            DebugLog.mode("phím tắt đổi Anh/Việt, chờ đối chiếu bộ đếm phím (\(bundleID); \(Hotkey.tapShape(armed: armed, released: stamp)))")
                            if quick { commit(client) }
                            Modes.shared.tapped(Hotkey.proof(releasedAt: stamp, armed: armed), receivedAt: received, quick: quick, lead: Hotkey.lead(to: armed), strict: verdict == .unsure)
                        default:
                            DebugLog.write("phím tắt: không trơn (\(Hotkey.whyNot(since: armed)); \(Hotkey.tapShape(armed: armed, released: stamp)))")
                        }
                    }
                    hotkeyArmedAt = nil
                } else if !hotkey.isSuperset(of: flags) {
                    hotkeyArmedAt = nil
                }
                if flags.isEmpty { Hotkey.modifiersReleased(at: stamp) }
            }
            return false
        case .keyDown:
            hotkeyArmedAt = nil
            Hotkey.keyDown()
            Modes.shared.keyTyped(plain: flags.isDisjoint(with: [.command, .control, .option]))
            // Ô mật khẩu của ứng dụng: phím đi thẳng, ở cả hai chế độ, không dòng nhật ký nào về phím. Vẫn vào sổ phím như mọi
            // phím bộ gõ nhận.
            if inPasswordField(client, event) {
                _ = KeyWatch.shared.observe(event, terminal: false, throughIME: true)
                leaveKeyRoute()
                commit(client)
                return false
            }
        default:                             // click chuột: con trỏ có thể đã đổi chỗ
            DebugLog.write("click: chốt từ đang gõ (\(bundleID))")
            leaveKeyRoute()
            commit(client, clicked: true)
            session.fieldChanged(clicked: true)
            KeyWatch.shared.rebase()
            adapter.gecko.disturbed(now: ProcessInfo.processInfo.systemUptime)
            return false
        }

        return handleKeyDown(event, client, flags: flags)
    }

    /// Ô Java: chốt từ đang gạch chân khi người dùng ngừng gõ một lúc. AWT nuốt phím không ra chữ (←, ⌘A, ⌘S, Esc…) nếu bộ gõ
    /// chốt từ ngay trong keyDown của chính phím đó (IME Lab: "việt←x" ra "việtx"); chốt sớm thì phím đó tới Java như thường.
    /// Đổi lại, dấu gõ sau khi đã dừng hơn `idleCommitAfter` giây không còn thêm được vào từ trước.
    /// Ô winit cũng vậy: egui 0.29 bỏ phím ← → ↑ ↓ ⌫ tới cùng khung hình với lần chốt (RustCord, IME Lab 47781268540: "việt←x"
    /// ra "việtx"); từ đã chốt thì các phím đó tới ứng dụng như thường.
    private static let idleCommitAfter = 1.0

    private func scheduleIdleCommit(_ client: Client) {
        idleCommit?.cancel()
        idleCommit = nil
        guard session.composing else { return }
        let item = DispatchWorkItem { [weak self, weak client] in
            guard let self, let client, self.session.composing else { return }
            DebugLog.event("chốt từ đang gạch chân sau \(Self.idleCommitAfter) s không gõ (\(self.bundleID))")
            self.commit(client)
        }
        idleCommit = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.idleCommitAfter, execute: item)
    }

    /// Ô đang nhận phím là ô mật khẩu. macOS chỉ cho dùng bộ gõ "Latin" ở đó, mà GTV được tính là Latin — nó vẫn nhận phím (đo
    /// trên macOS 27.3): Telex đổi `password` thành `passưord`, VNI đổi `Hoa123` thành `Hỏa`, và người dùng không thấy gì ngoài
    /// các dấu chấm.
    ///
    /// Nhận ra bằng chính ô, chỉ khi hệ thống đang bật nhập an toàn (ô mật khẩu nào của AppKit / WebKit cũng bật nó):
    /// - AppKit (NSSecureTextField) giấu con trỏ: NSNotFound — ô văn bản thường không bao giờ báo vậy;
    /// - WebKit (Safari, WKWebView) báo con trỏ thật nhưng không cho đọc chữ nào (`isInPasswordField`): nil. Ô thường có chữ trước con
    ///   trỏ thì trả chữ đó; ô thường RỖNG thì cũng nil — không phân biệt được với ô mật khẩu còn rỗng.
    /// Ở ô rỗng đó phím đầu tiên của từ đi thẳng dù theo đường nào, trừ mấy phím Telex ra chữ khác ngay từ đầu từ (w, [, ], {, }):
    /// chỉ chúng được giữ nguyên văn — mật khẩu "wow" không thành "ươ". (Ô thường, nhập an toàn đang bật vì việc khác: mất đúng một
    /// phím đó.) Từ phím thứ hai ô mật khẩu đã có chữ mà không cho đọc.
    /// Nhập an toàn cũng có thể đang bật vì việc khác ("Secure Keyboard Entry" của terminal, một ứng dụng quên tắt): view
    /// terminal, ô web Chromium / Gecko và các bộ công cụ tự vẽ (Java, Qt, winit…) không xét ở đây — ô mật khẩu của chúng
    /// không đưa phím cho bộ gõ.
    private func inPasswordField(_ client: Client, _ event: NSEvent) -> Bool {
        guard IsSecureEventInputEnabled() else { return false }
        let profile = viewProfile(client)
        guard clientKind == .textView, !chromiumWeb, !profile.markedOnly else { return false }
        let caret = client.selectedRange()
        if caret.location == NSNotFound { return true }
        guard webKitField,
              client.attributedSubstring(from: NSRange(location: max(caret.location - 1, 0), length: 1)) == nil else { return false }
        return caret.location > 0 || caret.length > 0
            || event.characters.map { $0.count == 1 && Engine.wordStartEdits.contains($0.first!) } ?? false
    }

    private func handleKeyDown(_ event: NSEvent, _ app: Client, flags: NSEvent.ModifierFlags) -> Bool {
        var client = app
        // (Xử lý xong thì `adapter.client` về nil, kể cả khi phím này được xử lý ngay giữa một câu hỏi mà một việc hẹn giờ đang hỏi ô (InputMethodKit lồng vòng lặp). Cố ý: từ đó việc ấy hỏi
        // gì cũng không có câu trả lời, gửi gì cũng không đi, nên nó dừng lại thay vì quyết định bằng những gì đọc được TRƯỚC phím này. Thử trả ô lại cho nó thì phần sửa đi hai lần: "ớ"
        // thành "ơ" ở fx.sh, "việ" thành "viêệ" ở xterm.js trong Zen — bộ mô phỏng, 27/12/2026.)
        adapter.keyArrived(event)
        let settings = Settings.shared

        // Đường phím: phím của chính bộ gõ quay lại (vào sổ phím như mọi phím bộ gõ nhận). ⌫ xoá chữ thì ứng dụng tự xử lý;
        // ⌫ mang chữ thì bộ gõ chốt chữ mới ngay ở phím này — ứng dụng nhận lần chốt thay cho phím.
        if let own = KeyPoster.shared.match(event, in: bundleID) {
            let g = KeyWatch.shared.observe(event, terminal: true, throughIME: true, everyKeyArrives: true)
            if g.drops {
                carriedGap = g
                carriedReason = KeyWatch.shared.lastReason
            }
            noteOwnKeyArrived()
            switch own {
            case .backspace:
                if let text = keyField.ownBackspace() {
                    adapter.client = client
                    adapter.setMarkedText(text)
                    adapter.insertText(text)
                    adapter.client = nil
                    #if DEBUG
                    DebugLog.write("đường phím: ⌫ mang chữ tới, chốt \(text.debugDescription) \(bundleID)")
                    #endif
                    if !keyField.inFlight {
                        finishKeyEdit()
                        keyFlightsLanded()
                    }
                    return true
                }
                #if DEBUG
                DebugLog.write("đường phím: ⌫ của bộ gõ tới \(bundleID)")
                #endif
                if !keyField.inFlight {
                    finishKeyEdit()
                    keyFlightsLanded()
                }
            case .key:
                // ⏎ bộ gõ đã giữ lại, nay tới sau lần sửa: ứng dụng xử lý nó (gửi tin, xuống dòng…) — hết từ.
                session.reset()
                keyField.reset()
                #if DEBUG
                DebugLog.write("đường phím: ⏎ gửi lại tới \(bundleID)")
                #endif
            }
            return false
        }
        let keys = keyRouteWanted(client)

        // Sổ phím: mọi keyDown bộ gõ nhận đều phải vào sổ, kể cả khi phím đi thẳng ngay dưới đây. Đường phím đọc trạng thái
        // nút chuột liên tục như terminal: click ở ứng dụng winit không tới bộ gõ.
        // Ô tự vẽ sửa chữ thẳng được cũng vậy, vì GTV không đọc được chữ trong ô: Tk tự xử lý ⌫ và mũi tên, không báo cho bộ gõ.
        let direct = directStyle(client)
        var gap = KeyWatch.shared.observe(event, terminal: Settings.knownTerminals.contains(bundleID) || keyRoute || direct != nil,
                                          throughIME: webRoute || winitRoute || keyRoute || session.kitTerminal,
                                          // Terminal trong trang: mũi tên, ⌫, ⏎ cũng đi qua bộ gõ — phím đã đếm mà chưa thấy là phím còn trên
                                          // đường (trình duyệt khựng rồi giao dồn cục), không phải phím đi vòng.
                                          everyKeyArrives: keyRoute || (webRoute && session.webTerminal) || session.kitTerminal,
                                          // (Nhiều ứng dụng chạy bằng một chương trình — python — thì chung mã gói, mà mỗi cái một bộ công cụ.)
                                          app: direct == nil ? bundleID : bundleID + "#" + String(serial))
        #if DEBUG
        // Thử trên máy thật: không cú click nào tới tai bộ gõ (như lúc điều khiển từ xa) — mọi thứ phải suy ra từ chính trang.
        if UserDefaults.standard.bool(forKey: "labBlind"), gap == .interrupted || gap == .bypassed { gap = .none }
        #endif
        if adapter.windowJustOpened {
            adapter.windowJustOpened = false
            if gap == .none {
                gap = .bypassed                         // (chữ quanh con trỏ của ô vừa đổi hết: đọc lại từ đầu)
                adapter.swallow.booksHold = true        // (… mà những gì đã gõ vào tài liệu thì vẫn biết)
            }
        }

        // Chế độ tiếng Anh, hoặc ứng dụng loại trừ: phím đi thẳng.
        guard Modes.shared.vietnamese, !settings.excludedApps.contains(bundleID) else {
            // Ứng dụng có lớp nhận chữ riêng cho terminal (Orca): ký tự gõ ở chế độ tiếng Anh cũng đi vào ô — bộ theo dõi phải
            // biết, không thì bộ đệm lúc quay lại tiếng Việt không còn khớp thứ nó đã ghi.
            if chromiumWeb, bundleID.hasPrefix("com.stablyai.orca") {
                adapter.client = client
                beginForwardingKey(event, unseen: gap == .interrupted || gap == .bypassed)
                noteForwardingKey(event, flags: flags, given: "", handled: false, sessionSettles: false)
                adapter.client = nil
            }
            adapter.keySerial &+= 1             // (phím này có khi chen vào giữa một việc hẹn giờ đang hỏi ô: việc ấy dừng ở đó, như gặp mọi phím khác)
            swallowRecheck &+= 1
            adapter.swallow.docsForgotten()
            if adapter.swallowWatching {
                adapter.client = client
                adapter.carryHidden()
                adapter.client = nil
                let plain = flags.isDisjoint(with: [.command, .control, .option]), unseen = gap == .interrupted || gap == .bypassed
                if unseen {
                    adapter.swallow.focusMayHaveMoved()
                    adapter.coverForgotten()
                }
                adapter.swallow.typedInEnglish(Self.typedCharacter(event, flags), enter: plain && [36, 76].contains(event.keyCode), backspace: plain && event.keyCode == 51)
            }
            adapter.gecko.disturbed(now: ProcessInfo.processInfo.systemUptime)        // phím gõ ở chế độ này bộ theo dõi ô nuốt phím của Gecko không thấy
            adapter.fieldVirgin = false
            #if DEBUG
            DebugLog.write("phím \(event.keyCode) '\(event.characters ?? "")' \(bundleID): chế độ E, đi thẳng")
            #else
            DebugLog.event("phím \(Self.keyClass(event, flags)) \(bundleID): chế độ E, đi thẳng")
            #endif
            leaveKeyRoute()
            commit(client)
            return false
        }

        let key: Key
        if !flags.isDisjoint(with: [.command, .control, .option]) {
            key = .other
        } else if event.keyCode == 51 {      // Delete
            key = .backspace
        } else if flags.contains(.shift), [36, 76, 48].contains(event.keyCode) {
            key = .other                     // ⇧⏎ (xuống dòng trong Claude Code…), ⇧⇥: không phải Enter / Tab thường
        } else if let chars = event.characters, chars.count == 1, let ch = chars.first {
            key = .char(ch)
        } else {
            key = .other
        }

        session.engine.capsLock = event.modifierFlags.contains(.capsLock)
        session.keyUnshifted = !flags.contains(.shift)
        if keys { return handleKeyRoute(event, client, key: key, flags: flags, gap: gap) }
        leaveKeyRoute()

        adapter.client = client
        adapter.javaHelper = false
        adapter.canSettle = false
        adapter.xtermForwards = false
        defer {
            adapter.endKey()
            adapter.client = nil
            adapter.remembersSelection = false
        }
        let toolkit = viewProfile(client)
        (adapter.host, adapter.vscode) = (bundleID, toolkit.vscode)
        adapter.drawsItself = direct != nil && !toolkit.swiftTerm
        refineKind(client, toolkit)
        var terminal = settings.terminalStyle(for: bundleID)
        var forceMarked = terminal == nil && (settings.useMarked(for: bundleID)
            || (Settings.knownTerminals.contains(bundleID) && settings.terminalMode == "marked"))
        var earlyCommit = forceMarked && Settings.terminalApps.contains(bundleID)
        if Settings.knownTerminals.contains(bundleID) {
            if clientKind == nil { classify(client) }
            if clientKind == .textView || (terminal != nil && Self.inTextField(client, bundleID)) {
                // Ô văn bản trong app terminal (thanh Find, command palette, đổi tên tab…): gõ như ứng dụng thường —
                // DEL của kiểu gõ terminal sẽ thành chữ rác ở đây.
                terminal = nil
                forceMarked = settings.alwaysMarked
                earlyCommit = false
            }
        } else if !forceMarked, let direct {
            // Ô tự vẽ của GTK, SDL 3, Emacs, SwiftTerm: nó nhận chữ sửa thẳng được, mỗi bộ một cách (`AppToolkit.Profile.direct`) — không soạn từng từ, không gạch chân.
            terminal = direct
        } else if !forceMarked {
            // Ứng dụng bỏ qua cách thay chữ trực tiếp (Java chạy JDK gốc, Qt 5, GTK, winit, LibreOffice, Emacs, MacVim, Blender, SDL,
            // Tk, Wine, terminal SwiftTerm / xterm.dart): soạn từ bằng marked text của InputMethodKit.
            forceMarked = toolkit.markedOnly || toolkit.flutterTerminal
                || ((toolkit.swiftTerm || toolkit.selfDrawn) && clientKind == .terminalView)
            if !forceMarked, isJavaView(client) {
                // Java chạy JDK gốc: có trợ thủ GTV trong máy ảo thì thay chữ trực tiếp qua nó, không thì soạn từng từ.
                let focus = javaHelperFocus()
                // Trợ thủ vừa có mặt (GTV tự nạp nó vào máy ảo đang chạy) giữa lúc một từ đang soạn dở kiểu cũ: soạn nốt từ
                // đó — đổi đường giữa từ thì phần đã soạn bị chốt và phần còn lại thành một từ mới, mất dấu.
                let finishing = !helperRoute && session.composing
                switch focus {
                case .direct? where !finishing:
                    adapter.javaHelper = true
                case JavaWire.Focus.none? where !finishing:
                    // Ô đang giữ focus không nhận chữ (bảng, cây, nút, ô chỉ đọc): phím là lệnh của ứng dụng. Soạn từ ở đó chỉ
                    // làm AWT nuốt phím và hiện cửa sổ soạn nổi.
                    session.reset()
                    helperRoute = false
                    DebugLog.event("phím \(Self.keyClass(event, flags)) \(bundleID) [Java: ô không nhận chữ]: đi thẳng")
                    return false
                default:
                    forceMarked = true
                }
            }
        }
        // Trình soạn tự vẽ chữ trong trang (Google Docs, Slides…): soạn từng từ, như các bộ công cụ bỏ qua vùng thay. Tắt sẵn (`SelfDrawnEditors`).
        if SelfDrawnEditors.enabled, chromiumWeb, !forceMarked, terminal == nil, toolkit.browser, !toolkit.gecko, inSelfDrawnEditor(client) { forceMarked = true }
        helperRoute = adapter.javaHelper
        directRoute = helperRoute || (directJava && !forceMarked && terminal == nil)
        session.cursorReliable = directRoute
        session.singleEditPerKey = directRoute
        if clientKind == nil { classify(client) }
        // Chữ phím này ra (⌥+chữ, dấu câu…) — chốt cùng từ đang gạch chân ở ô chỉ giữ một lần chèn mỗi phím (GTK, winit).
        let keyText = flags.isDisjoint(with: [.command, .control]) ? event.characters.flatMap { s in
            s.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7f && !(0xF700...0xF8FF).contains($0.value) } ? s : nil
        } : nil
        // Rex, Muxy tự lặp ⌫ mà không báo bộ gõ: ⌫ vừa rồi có thể đã xoá nhiều hơn một ký tự nếu nó bị giữ — trừ khi đã thấy nó được nhả sớm hơn
        // lúc bắt đầu lặp (`PressLog.repeated`): khi đó ngừng tay bao lâu sau ⌫ cũng vẫn gõ tiếp được từ ấy.
        var repeatDelay = Settings.repeatBypassTerminals.contains(bundleID) ? settings.keyRepeatDelay : nil
        if let delay = repeatDelay, let stamp = lastBackspaceStamp,
           LiveInput.shared.withLog({ $0.repeated(51, pressedAt: stamp, delay: delay) }) == false { repeatDelay = nil }
        lastBackspaceStamp = event.keyCode == 51 ? event.timestamp : nil
        // Ô web của Chromium (Chrome, Electron) và của Gecko (Firefox, Zen — cùng khai báo 4 thuộc tính đó): trình duyệt trả lời
        // bộ gõ từ một bộ đệm chỉ cập nhật khi trang báo về, nên bộ gõ tự giữ vị trí chuỗi đang gõ (`Session.handleWeb`).
        var web = chromiumWeb && !forceMarked && terminal == nil
        #if DEBUG
        if toolkit.gecko, UserDefaults.standard.bool(forKey: "labGeckoDirect") { web = false }   // lượt đối chứng của IME Lab
        #endif
        // Google Docs, Slides: ô nhận chữ ẩn chỉ phơi ra một ký tự trước con trỏ của tài liệu.
        // (Không câu hỏi nào thêm ở ô thường: câu trả lời về con trỏ được dùng lại cho bước ngay sau — máy nghẽn thì mỗi câu là một lần chờ.)
        if web { client = adapter.beginKey(client) }
        // (Lúc chữ cái của một lần dò ở Gecko còn đang soạn thì ô chắc chắn không phải nó: ở đó không lần dò nào bắt đầu. Chromium: xem `swallowWatching` bên dưới.)
        adapter.windowInGecko = web && toolkit.gecko
        if adapter.windowInGecko, keysSinceAttach == 0 { adapter.beginDocs(client) } else if gap == .interrupted || gap == .bypassed { adapter.docs.lost() }
        let wasWindow = adapter.window.seen
        let windowed = (web && toolkit.gecko && !adapter.gecko.probing) || (webKitView && !forceMarked && terminal == nil) ? adapter.showsWindow() : false
        if windowed {
            terminal = .window
            web = false
            if !wasWindow { turnIntoWindow() }
        }
        session.webGuessFree = web && toolkit.gecko
        adapter.kitField = webKitField && !web && terminal == nil && !forceMarked
        adapter.kitApp = toolkit.browser ? nil : bundleID
        adapter.sendWindowEdits(client)
        adapter.canSettle = web && !toolkit.gecko
        // Orca: terminal của nó là một ô web không giữ chữ — ô nào có bằng chứng như vậy thì gõ kiểu terminal (`Session` hỏi
        // `webTerminal` ở đầu mỗi từ và ở lần sửa đầu của từ). Ở mọi ứng dụng khác ô web chỉ đi đường ô web, như 1.14.1.
        adapter.holdsSends = web
        adapter.xtermForwards = web && bundleID.hasPrefix("com.stablyai.orca")
        #if DEBUG
        // IME Lab: coi mọi ô web như ô của Orca — ô thường nào cũng phải gõ y như cũ, không phím nào đi đường terminal.
        if web, UserDefaults.standard.bool(forKey: "labXtermForwards") { adapter.xtermForwards = true }
        #endif
        adapter.given = ""
        adapter.givenPlain = ""
        adapter.plainParts = []
        adapter.replacedInKey = false
        if adapter.xtermForwards {
            beginForwardingKey(event, unseen: gap == .interrupted || gap == .bypassed)
            // Bộ đệm vừa cho thấy ô không giữ chữ mà phiên gõ đang coi nó là ô thường: hỏi lại ở từ kế tiếp, không đợi.
            if adapter.forwarding.terminalSeen, !session.webTerminal { session.recheckWebTerminal() }
        }
        // Trình duyệt (ứng dụng khai nhận liên kết http / https — `AppToolkit.Profile.browser`) và ứng dụng Electron có terminal xterm.js
        // (`Profile.xterm`: VS Code, Cursor…): người dùng có thể đang gõ ở một terminal vẽ trong trang (fx.sh). Ô nào cho thấy nó NUỐT
        // phím thì được hỏi như ô của Orca; ô nào không thì phiên gõ không nhận `webTerminalStyle` — đúng đường ô web như trước, không
        // câu hỏi nào thêm.
        var swallowWatching = web && !adapter.xtermForwards && !toolkit.gecko && (toolkit.browser || toolkit.xterm)
        browser = toolkit.browser
        #if DEBUG
        // IME Lab: SWALLOW=all theo dõi mọi ô web Chromium (Chrome thay cho trình duyệt thật); SWALLOW=off là lượt đối chứng.
        switch UserDefaults.standard.string(forKey: "labSwallow") {
        case "all": swallowWatching = web && !adapter.xtermForwards && !toolkit.gecko
        case "off": swallowWatching = false
        default: break
        }
        #endif
        adapter.keyLingers = web && !toolkit.gecko
        if adapter.swallowWatching != swallowWatching {
            adapter.swallowWatching = swallowWatching
            adapter.swallow.reset()
            adapter.coverForgotten()
        }
        adapter.coverMatters = swallowWatching && toolkit.browser
        adapter.swallow.wantsEcho = swallowWatching && toolkit.xterm && !toolkit.browser && LateChats.apps.contains(bundleID)
        var geckoWatching = web && toolkit.gecko && toolkit.browser
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "labSwallow") {
        case "all": geckoWatching = web && toolkit.gecko
        case "off": geckoWatching = false
        default: break
        }
        #endif
        if adapter.geckoWatching != geckoWatching {
            if adapter.gecko.probing { adapter.commitGeckoOwn(client) }
            adapter.geckoWatching = geckoWatching
            adapter.gecko.reset()
            adapter.geckoStart = nil
            adapter.geckoOwn = nil
            adapter.geckoEagerRect = nil
            adapter.geckoEpoch &+= 1
        }
        session.webTerminalStrict = swallowWatching || geckoWatching
        var webTerminalStyle: TerminalStyle? = adapter.xtermForwards ? .inlineKeyed : nil
        var erasesInChunk = false
        // Gecko: chữ cái của lần dò còn đang soạn mà phím đã tới — phím này phải tự đưa chữ của nó vào ô (`beginGeckoSwallowKey`).
        var geckoCollision = false
        adapter.geckoCollision = false
        adapter.geckoCancelledInKey = false
        adapter.geckoAsked = false
        if geckoWatching {
            adapter.inSwallowKey = true
            geckoCollision = beginGeckoSwallowKey(event, client: client, unseen: gap == .interrupted || gap == .bypassed)
            adapter.geckoCollision = geckoCollision
            adapter.geckoCancelledInKey = geckoCollision
            if let stained = adapter.gecko.takeStained() { cleanStained(stained, to: adapter.gecko.cleaned(stained)) }
            if adapter.gecko.swallowed, !geckoCollision, session.webWordAwaitsVerdict {
                // Từ đang gõ (hay vừa gõ xong) đã đi đường ô web lúc chưa có bằng chứng, giờ đã có: sửa lại trên dòng lệnh
                // ngay ở phím này — trước mọi lần chèn khác của phím (chuỗi có ký tự xoá chỉ đi được như vậy).
                if session.webFieldSwallows(adapter, style: .inlineKeyed) {
                    DebugLog.event("ô web Gecko: có bằng chứng ô nuốt phím — sửa lại từ đang gõ trên dòng lệnh (trong phím)")
                }
            } else if !adapter.gecko.swallowed, !adapter.gecko.likely, !adapter.gecko.looksEmpty, !geckoCollision,
                      adapter.gecko.lettersSeen {
                session.webFieldKeeps()             // ô đã cho thấy chữ thường gõ bằng phím: không còn gì phải sửa kiểu terminal
            }
            // Ô trông như ô nuốt phím (có bằng chứng, vừa có bằng chứng, hay chỉ là bộ đệm rỗng ở một ô chưa từng cho thấy chữ):
            // phiên gõ được hỏi ô ở đầu từ và ở lần sửa đầu của từ. Ô đã cho thấy chữ thì không — đúng đường ô web như trước.
            let open = adapter.gecko.swallowed || adapter.gecko.likely || adapter.gecko.looksEmpty
            if open, !session.webTerminal { session.recheckWebTerminal() }
            // Phím vừa chốt chữ cái của lần dò không gõ kiểu terminal được: phiên gõ đang ở kiểu terminal thì rời nó ở phím này (không
            // đưa kiểu gõ); chưa thì vẫn đưa, để câu hỏi "ô có phải terminal không" còn đó — ô trả lời "chưa nói được".
            if open || session.webTerminal || session.webTerminalIsUndecided, !(geckoCollision && session.webTerminal) {
                webTerminalStyle = .inlineKeyed
            }
        }
        if swallowWatching {
            adapter.carryHidden()
            let landed = adapter.letChunkLand()
            // (Dòng mới của một terminal mà phím dồn cục ngay từ đầu: chưa gì cho biết ô còn là terminal ấy. Đi nguyên văn cả, hết cục thì biết — và sửa một lần.)
            let lumped = adapter.keysCrowd || adapter.keysClose
            if !lumped, !adapter.swallow.owesLine { adapter.enteredTerminal = false }
            adapter.swallow.crowded = (adapter.keysCrowd && !landed || adapter.enteredTerminal && !adapter.swallow.known) && !adapter.readsInOrder && !adapter.webIsWindow
            if adapter.swallow.crowded, adapter.enteredTerminal { adapter.swallow.owesLine = true }
            swallowRecheck &+= 1            // lần xem lại đang hẹn (nếu có) là của phím trước
            adapter.inSwallowKey = true
            if let old = adapter.storyOptions, old != settings.options { adapter.swallow.docsForgotten() }
            adapter.storyOptions = settings.options
            adapter.swallow.gathered = adapter.insertingBetweenKeys
            beginSwallowKey(event, unseen: gap == .interrupted || gap == .bypassed)
            // (Vừa có một cú click: dòng ấy không còn nói lên gì về chỗ con trỏ đang đứng.)
            if adapter.enteredTerminal, !lumped, !adapter.swallow.owesLine { (adapter.enteredTerminal, adapter.swallow.crowded) = (false, false) }
            if adapter.enteredTerminal, adapter.swallow.keepsText || adapter.swallow.showsPlainText {
                // (Trang đã đưa con trỏ sang một ô giữ chữ.)
                adapter.enteredTerminal = false
                adapter.swallow.crowded = adapter.keysCrowd && !landed && !adapter.readsInOrder && !adapter.webIsWindow
                if !settleDocs() { session.cancelWebRepair(keepsText: true) }
            } else { settleDocs() }
            // Dòng này bắt đầu giữa một cục phím nên chưa có gì cho biết ô CÒN là terminal ấy, và có chữ đã gõ từ đó: hỏi lại ngay ở phím này, như lần sửa đầu của một từ gõ nhịp thường. (Không hỏi khi bằng
            // chứng mất vì con trỏ chuột vừa dời đi: câu hỏi ấy làm Chromium quên chỗ con trỏ, mà cú bấm vào chính terminal thì nửa giây sau mới được báo — "cu3a" ⏎ "d9", bấm vào terminal, "nay d9a38ng"
            // ra "đnay d99aả388ng" ở wterm. Người rà, 01/01/2027.)
            var leftLine = false
            if adapter.swallow.owesLine, !lumped, Self.typedCharacter(event, flags) != nil, !adapter.swallow.keepsText, !adapter.webIsWindow {
                adapter.swallow.crowded = false
                switch adapter.webTerminal(typedBefore: true, atWordStart: false) {
                case true?:
                    adapter.enteredTerminal = false
                    if adapter.swallow.owesLine { settleLine() }
                case nil: adapter.swallow.crowded = true
                case false?:
                    (leftLine, adapter.enteredTerminal) = (true, false)
                    if !settleDocs() { session.cancelWebRepair(keepsText: true) }
                    adapter.swallow.lineSettled()
                }
            }
            if session.webHoldsMark, !adapter.swallow.provenNow, adapter.heldKeyPrinted {
                adapter.swallow.pagePrintedHeldKey()
                DebugLog.event("ô web: phím dấu đang bị giữ mà con trỏ đi thêm một ô — trang đã in nó, ô là terminal")
            }
            if !adapter.swallow.gathered {
                if let stained = adapter.swallow.takeStained() {
                    if !cleanKept(proven: true) { cleanStained(stained, to: adapter.swallow.cleaned(stained)) }
                } else { cleanKept(proven: adapter.swallow.mustClean) }
            }
            let awaiting = awaitParagraph()
            if [36, 76].contains(event.keyCode), flags.isEmpty, !awaiting, session.webRepairPending {
                // ⏎ tới mà trang chưa kịp cho biết ô là gì (phím dồn cục, trang đứng hình): không còn lúc nào khác để sửa dòng ấy, mà trong lúc xử lý một phím thì trình duyệt không nhận được tin nào của trang —
                // đợi cũng không biết thêm gì. Dòng trước là của một terminal, từ đó không có gì cho thấy khác: vẫn là nó.
                adapter.swallow.trustLine()
            }
            if !awaiting, adapter.swallow.window, !session.webRepairPending { session.webBecomesWindow(adapter) }
            // Có chữ đang chờ sửa lại (`Session.webRepairPending`) và phím này tới lúc đã có bằng chứng: sửa trước khi xử lý
            // phím — chuỗi sửa và chữ của phím này tới trang cùng một lần, đúng thứ tự. ⏎ (dòng lệnh được gửi đi) và ⌫ thì không đợi
            // được nữa: bằng chứng còn nguyên từ phím trước, chỉ thiếu rào của đúng phím vừa rồi, cũng sửa ngay.
            let lastChance = [36, 76, 51].contains(event.keyCode) && flags.isEmpty
            // (Chữ của phím vừa rồi không vào ô cũng là bằng chứng ngay ở phím này: `ClientAdapter.landingSwallowed`.)
            let typing = Self.typedCharacter(event, flags) != nil
            // (Vừa hỏi ô ấy là terminal hay Google Docs: sửa kiểu terminal trước câu trả lời là để ký tự xoá vào tài liệu.)
            let waits = !lastChance && adapter.swallow.awaits(at: ProcessInfo.processInfo.systemUptime) != nil
            let proof = session.webRepairPending && !session.webTerminal && !waits && (adapter.swallow.provenNow || (lastChance && adapter.swallow.proven)
                || (typing && adapter.swallow.landable(caretUnmoved: adapter.swallowStill && !adapter.swallowCaretHidden) && session.webNeedsRepair(adapter) && adapter.landingSwallowed() == true))
            // (⏎: xterm.js gửi nó đi ngay ở keydown, chuỗi sửa thì đọc sau. Chưa chắc là loại nào thì chuỗi ấy phải mang luôn ⏎ — phiên gõ làm việc đó.)
            if proof, !adapter.swallowNeedsKey || typing, ![36, 76].contains(event.keyCode) || adapter.readsInOrder || adapter.webIsWindow,
               session.repairWebWord(adapter) != nil {
                // (Chưa biết là loại terminal nào: xterm.js gửi ⌫ đi TRƯỚC chuỗi sửa cùng phím, nên ký tự xoá của nó đi luôn trong chuỗi — "wi", ⌫ từng ra "ưi".)
                erasesInChunk = event.keyCode == 51 && !adapter.swallow.clearsItself && !adapter.swallow.keepsNothing && !adapter.webIsWindow
                DebugLog.event("ô web: có bằng chứng ô nuốt phím — sửa lại từ đang gõ trên dòng lệnh (trong phím)")
            }
            adapter.returnTravels = false
            if proof, [36, 76].contains(event.keyCode), !session.webTerminal, session.repairWebLineAtReturn(adapter) {
                // (Ô nhập ẩn của wterm đứng yên một chỗ, của xterm.js thì đi theo con trỏ: đã dời, hay trang chưa kịp vẽ lại, thì coi là nó.)
                let age = adapter.swallow.barrierAge(at: ProcessInfo.processInfo.systemUptime) ?? 0
                adapter.returnTravels = age < ClientAdapter.swallowCaretSettleTime || adapter.swallowPlaceBefore != adapter.swallowPlaceAtLastKey
                DebugLog.event("ô web: có bằng chứng ô nuốt phím ở phím ⏎ — sửa cả dòng lệnh cùng nó")
            }
            // Trang đã báo chữ về sau lần sửa vừa rồi, hay ô đã cho thấy nó giữ chữ: không còn gì chờ sửa, và không rào nào được đặt thêm.
            if adapter.swallow.pageReported || adapter.swallow.keepsText { session.cancelWebRepair(keepsText: adapter.swallow.keepsText) }
            if adapter.swallow.plausible || adapter.swallowCaretHidden, !session.webTerminal { session.recheckWebTerminal() }
            // Đang gõ kiểu terminal mà trang vừa báo chữ thường về: người dùng đã sang một ô giữ chữ của cùng trang, hay ô chưa bao giờ
            // là terminal (ô đầy). Rời kiểu terminal NGAY ở phím này, không đợi hết từ — ký tự xoá gửi vào ô đó nằm lại thành chữ rác.
            let leaves = session.webTerminal && (adapter.swallow.showsPlainText || leftLine)
            if leaves { DebugLog.event("ô web: trang báo chữ thường về — ô này giữ chữ, thôi gõ kiểu terminal") }
            if !leftLine, adapter.swallow.plausible || adapter.swallowCaretHidden || (session.webTerminal && !leaves) || session.webTerminalIsUndecided {
                // (Đã biết ô là Google Docs mà nó không còn giấu chữ: một ô thường — ký tự xoá thì không bao giờ gửi vào đó.)
                webTerminalStyle = adapter.webIsWindow ? .window : adapter.swallow.wasWindow ? nil : .inlineKeyed
            }
        }
        #if DEBUG
        let labProbe = web ? UserDefaults.standard.string(forKey: "labProbe") : nil
        adapter.forceTerminal = labProbe == "term"
        if labProbe == "term" {
            webTerminalStyle = .inlineKeyed
            session.webTerminalStrict = false
        }
        if labProbe == "digits", flags.isDisjoint(with: [.command, .control, .option]),
           let ch = event.characters?.first, event.characters?.count == 1, ch.isNumber {
            runLabProbe(ch, client: client)
            return true
        }
        if labProbe == "own" {
            // Phím tới lúc ký tự của lần đo trước còn đang soạn: chốt nó trước (Gecko coi phím này là phím của bộ gõ).
            var collided = false
            if let own = labOwn {
                labOwn = nil
                collided = true
                client.insertText(own, replacementRange: notFound)
                let one = client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string
                let two = client.attributedSubstring(from: NSRange(location: 0, length: 2))?.string
                DebugLog.write("đo own \(own): phím \(event.keyCode) tới lúc còn đang soạn — chốt trong phím; (0,1)=\((one ?? "nil").debugDescription) (0,2)=\((two ?? "nil").debugDescription)")
            }
            if flags.isDisjoint(with: [.command, .control, .option]),
               let ch = event.characters?.first, event.characters?.count == 1, ch.isNumber {
                runOwnCharProbe(ch, client: client)
                return true
            }
            // Phím ra chữ tới lúc còn đang soạn: Gecko coi nó là phím của bộ gõ — bộ gõ tự đưa ký tự vào ô (như bản phát hành).
            // Phím không ra chữ (⏎, ⌫, mũi tên): để nó đi — xem trang có nhận không.
            if collided, flags.isDisjoint(with: [.command, .control]), let chars = event.characters, chars.count == 1,
               let v = chars.unicodeScalars.first?.value, v >= 0x20, v != 0x7f, !(0xF700...0xF8FF).contains(v) {
                client.insertText(chars, replacementRange: notFound)
                return true
            }
            if collided {
                DebugLog.write("đo own: phím \(event.keyCode) không ra chữ — để đi thẳng sau khi chốt")
                return false
            }
        }
        #endif
        #if DEBUG
        // Lượt đo của IME Lab: trang (không phải bộ đệm của Chromium) trả lời gì về ký tự quanh con trỏ — hỏi TRƯỚC khi xử lý
        // phím này, tức sau khi trang đã xử lý mọi phím trước.
        if web, UserDefaults.standard.bool(forKey: "labRectProbe") {
            let sel = client.selectedRange()
            if sel.location != NSNotFound {
                var parts: [String] = []
                for i in Array(max(0, sel.location - 2)...(sel.location + 1)) + [1_000_000, max(1, sel.location)] {
                    var r = NSRect.zero
                    let t = ProcessInfo.processInfo.systemUptime
                    _ = client.attributes(forCharacterIndex: i, lineHeightRectangle: &r)
                    let us = Int((ProcessInfo.processInfo.systemUptime - t) * 1_000_000)
                    parts.append("\(i)→(\(Int(r.origin.x)),\(Int(r.origin.y)),\(r.size.width),\(r.size.height)) \(us)µs")
                }
                let before = sel.location > 0 ? client.attributedSubstring(from: NSRange(location: max(0, sel.location - 3), length: min(3, sel.location)))?.string : ""
                DebugLog.write("đo ô: sel=\(sel) chữ trước con trỏ=\((before ?? "nil").debugDescription) ô: \(parts.joined(separator: " | "))")
                // Hỏi theo VÙNG ký tự (đi sang trang khi vùng hỏi không phải vùng chọn): ký tự ngay trước con trỏ có thật trong
                // ô không, nằm ở đâu, rộng bao nhiêu.
                var ranged: [String] = []
                let asks = [NSRange(location: max(0, sel.location - 1), length: 1), NSRange(location: 0, length: 1),
                            NSRange(location: sel.location, length: 1), NSRange(location: sel.location, length: 0)]
                for range in asks {
                    var actual = NSRange(location: NSNotFound, length: 0)
                    let t = ProcessInfo.processInfo.systemUptime
                    let r = client.firstRect(forCharacterRange: range, actualRange: &actual)
                    let us = Int((ProcessInfo.processInfo.systemUptime - t) * 1_000_000)
                    var actualString = NSRange(location: NSNotFound, length: 0)
                    let str = client.string(from: range, actualRange: &actualString)
                    ranged.append("\(range.location)+\(range.length)→(\(Int(r.origin.x)),\(Int(r.origin.y)),\(r.size.width),\(r.size.height)) thật=\(actual.location == NSNotFound ? "-" : "\(actual.location)+\(actual.length)") \(us)µs chữ=\((str ?? "nil").debugDescription)")
                }
                DebugLog.write("đo vùng: sel=\(sel) \(ranged.joined(separator: " | "))")
            }
        }
        #endif
        // Ô winit đang soạn dở một từ mà từ phím trước tới giờ có click / phím bộ gõ không thấy (click ở ứng dụng winit không
        // tới bộ gõ — IME Lab 47785162034): con trỏ của ô có thể đã ở chỗ khác, đặt lại marked text là dựng lại cả từ ở chỗ
        // mới ("xin chao", click về đầu ô, "đi" → "chaod9i xin chao"). Chốt từ trước khi xử lý phím này: ô còn giữ từ ở chỗ cũ
        // thì nhận lần chốt (chữ không đổi), ô đã dời con trỏ thì tự bỏ nó.
        let winitNow = forceMarked && toolkit.winit && terminal == nil && !Settings.knownTerminals.contains(bundleID)
        if winitRoute, winitNow, session.composing, gap.drops {
            DebugLog.event("winit: có click / phím bộ gõ không thấy, chốt từ đang soạn trước phím này (\(bundleID))")
            session.commit(adapter)
        }
        #if DEBUG
        // Lượt đo của IME Lab: ô còn báo marked text không — ở đầu phím, ngay sau khi xử lý phím, và vài mốc sau đó.
        let markedProbe = forceMarked && UserDefaults.standard.bool(forKey: "labMarkedProbe")
        if markedProbe { DebugLog.write("đo marked: đầu phím \(event.keyCode) marked=\(client.markedRange()) sel=\(client.selectedRange())") }
        #endif
        // WebKit gắn bộ gõ muộn vào ô được trang tự focus: ký tự đầu người dùng gõ đã đi thẳng vào trang. Phím đầu tiên bộ gõ
        // thấy sau khi gắn (không phải gắn vì một cú click đang bấm, và phím tới ngay sau đó) gõ tiếp vào chữ cái đứng ngay
        // trước con trỏ — xem `Session.resumeTypedBeforeAttach`.
        var resumesAttach = keysSinceAttach == 0 && webKitView && !web && terminal == nil && !forceMarked && !attachedByClick
            && event.timestamp - attachedAt <= Self.attachResumeWindow
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "labNoAttachResume") { resumesAttach = false }     // lượt đối chứng của IME Lab
        #endif
        if resumesAttach, case .char = key { session.resumeTypedBeforeAttach(maxLetters: Self.attachResumeLetters) }
        keysSinceAttach += 1
        // Lúc phím được bấm — chỉ khi con số dùng được (phím do ứng dụng khác gửi có thể không mang giờ).
        let delay = ProcessInfo.processInfo.systemUptime - event.timestamp
        session.keyPressedAt = (0...5).contains(delay) ? event.timestamp : nil
        if gap == .bypassed, terminal != nil, terminal == direct, KeyWatch.shared.onlyUncovered, session.caretRested(adapter) {
            gap = .unverified                       // (chỉ là đã lâu không gõ: con trỏ còn đứng đúng chỗ tay đã dừng)
        }
        if terminal == .lastInsert {
            for code in KeyWatch.shared.passedCodes + [event.keyCode] { if code == 53 { adapter.escaped = true } else if code == 36 || code == 76 { adapter.escaped = false } }
        }
        let selecting = terminal == direct && KeyWatch.shared.shiftSeen && (KeyWatch.shared.unseenKeys + KeyWatch.shared.doubtful).contains { $0 != .backspace }        // (⇧← chọn chữ)
        let doubtful = KeyWatch.shared.doubtful
        if gap == .bypassed, terminal != nil, terminal == direct, !selecting, Set(doubtful).count == 1, doubtful[0] != .right, session.drawnPresses(adapter) == doubtful.count {
            KeyWatch.shared.tookDoubtful()
            if session.pressedUnseen(doubtful, adapter, options: settings.options, quiet: 0, sure: true) { gap = .unverified }
        }
        if gap == .bypassed, terminal != nil, !forceMarked, !selecting, !KeyWatch.shared.unseenKeys.isEmpty,
           session.pressedUnseen(KeyWatch.shared.unseenKeys, adapter, options: settings.options, quiet: event.timestamp - KeyWatch.shared.unseenAt,
                                 sure: KeyWatch.shared.unseenSure) {
            DebugLog.event("terminal tự xử lý \(KeyWatch.shared.unseenKeys.count) lần ⌫ / ← / →: dòng lệnh theo đúng bấy nhiêu ký tự")
            gap = .unverified                       // màn hình (nếu đọc được) vẫn có tiếng nói cuối
        }
        // Google Docs vừa được bảo phơi chữ ra mà chưa phơi: phím ra chữ, và ⌫, đi thẳng. Phím khác, hay trang cho thấy một thứ khác, thì thôi đợi.
        var blind = false
        if let since = adapter.docsOpenedAt {
            blind = swallowWatching && adapter.swallow.docsOpen && !adapter.swallow.docsAstray && ProcessInfo.processInfo.systemUptime - since < ClientAdapter.docsPatience
                && (Self.typedCharacter(event, flags) != nil || (event.keyCode == 51 && flags.isEmpty))
            if !blind { adapter.docsOpenedAt = nil }
        }
        // Vừa đổi kiểu gõ (Telex ↔ VNI) mà từ trước còn bỏ dở: nó hết ở đây. Không thì từ kế tiếp vẫn gõ theo kiểu cũ — trang tự xoá ô rồi "cuj" nằm nguyên (IME Lab, 02/01/2027).
        if let typedMethod, typedMethod != settings.options.method { commit(client) }
        typedMethod = settings.options.method
        var handled = blind ? false : session.handle(key, adapter, options: settings.options, forceMarked: forceMarked,
                                     qtApp: toolkit.qt, terminal: terminal, repeatDelay: repeatDelay,
                                     earlyCommit: earlyCommit, gap: gap, legacy: Self.legacyBytes(event, flags),
                                     combinedCommit: toolkit.combinedCommit,
                                     clearAfterCommit: toolkit.clearAfterCommit, trustMarked: toolkit.trustMarked,
                                     plainViaCommit: winitNow && toolkit.plainViaCommit, keyText: keyText, web: web, webTerminalStyle: webTerminalStyle)
        if erasesInChunk, !handled {
            adapter.insertText("\u{7f}")
            handled = true
        }
        // Google Docs ở Chromium, từ đầu tiên vừa hết: từ đây trang phơi cả đoạn văn ra (`EditWindow`), và nó là một ô thường.
        if swallowWatching, !handled, webTerminalStyle == .window, adapter.swallow.known, adapter.swallow.openable, session.webTerminalBetweenWords,
           let typed = Self.typedCharacter(event, flags) {
            session.webWindowOpened()
            adapter.openWindow(typing: typed)
            handled = true
            DebugLog.event("Google Docs: đưa ký tự hết từ theo cách làm trang phơi cả đoạn văn ra")
        }
        if chromiumWeb {
            if !toolkit.gecko { adapter.pageQueue.sent(at: ProcessInfo.processInfo.systemUptime) }      // (kể cả phím bộ gõ giữ: trang vẫn nhận nó)
            if adapter.selfDrawn.active {
                adapter.selfDrawn.typed(adapter.given + (handled ? "" : Self.typedCharacter(event, flags) ?? ""))
                if !adapter.given.isEmpty, !toolkit.gecko { adapter.scheduleWatchBarrier() }        // từ vừa chốt có nằm lại trong ô không
            }
        }
        #if DEBUG
        if labProbe != nil, !handled, let ch = event.characters, ch.count == 1 {
            let start = ProcessInfo.processInfo.systemUptime
            labSnap("phím \(ch.debugDescription) đi thẳng", start: start)
            for delay in [0.002, 0.005, 0.01, 0.02, 0.04, 0.08] {
                adapter.schedule(after: delay) { [weak self] in self?.labSnap("phím \(ch.debugDescription) đi thẳng", start: start) }
            }
        }
        #endif
        #if DEBUG
        if markedProbe {
            let code = event.keyCode
            let start = ProcessInfo.processInfo.systemUptime
            DebugLog.write("đo marked: sau phím \(code) (\(handled ? "bộ gõ xử lý" : "đi thẳng")) marked=\(client.markedRange())")
            for delay in [0.002, 0.006, 0.012, 0.02, 0.035, 0.06] {
                adapter.schedule(after: delay) { [weak client] in
                    guard let client else { return }
                    let ms = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
                    DebugLog.write("đo marked: phím \(code) +\(ms) ms marked=\(client.markedRange())")
                }
            }
        }
        #endif
        if adapter.xtermForwards {
            noteForwardingKey(event, flags: flags, given: adapter.given, handled: handled,
                              sessionSettles: session.webTerminalIsUndecided)
        }
        if swallowWatching {
            noteSwallowKey(event, flags: flags, given: adapter.givenPlain, handled: handled,
                           unseen: gap == .interrupted || gap == .bypassed)
        }
        var geckoInsertedRaw = false
        if geckoWatching {
            geckoInsertedRaw = noteGeckoSwallowKey(event, client: client, flags: flags, given: adapter.given, handled: handled,
                                                   unseen: gap == .interrupted || gap == .bypassed, collision: geckoCollision)
            scheduleGeckoRest()
        }
        adapter.geckoCancelledInKey = false
        winitRoute = winitNow
        if (javaView == true && !helperRoute) || winitRoute { scheduleIdleCommit(client) }
        // Ô web Chromium: mọi phím đặc biệt (⌫, mũi tên, ⏎) đều qua bộ gõ.
        webRoute = web || windowed
        let route = windowed || webTerminalStyle == .window && session.webTerminal ? "Google Docs" : web ? (session.webTerminal ? "terminal trong ô web" : "web") : terminal != nil ? "terminal" : forceMarked ? "soạn (marked)"
            : helperRoute ? "trực tiếp (trợ thủ Java)" : "trực tiếp"
        #if DEBUG
        // Ô Java trả lời qua luồng sự kiện của nó — hỏi ở mỗi phím làm app chậm: không hỏi.
        let where_ = javaView == true ? "" : " sel=\(client.selectedRange()) len=\(client.length())"
        DebugLog.write("phím \(event.keyCode) '\(event.characters ?? "")' \(bundleID) [\(route)\(session.blindLatched ? ", ô mù" : "")\(javaView == true ? ", java" : "")]: \(handled ? "bộ gõ xử lý" : "đi thẳng")\(where_)")
        #else
        DebugLog.event("phím \(Self.keyClass(event, flags)) \(bundleID) [\(route)\(session.blindLatched ? ", ô mù" : "")\(javaView == true ? ", java" : "")]: \(handled ? "bộ gõ xử lý" : "đi thẳng")")
        #endif
        return handled || geckoInsertedRaw
    }

    // MARK: - Ô nuốt phím trong trình duyệt Gecko (soạn rồi chốt chính chữ cái vừa gõ — `GeckoSwallowWatch`)

    /// Bộ đệm của ô web Gecko. `empty`: ô không có chữ nào theo bộ đệm, không có gì đang soạn, không vùng chọn (nil: trình
    /// duyệt không trả lời câu hỏi về vùng chọn — không biết). Tính theo CHỮ đọc được, không theo con trỏ: sau mỗi lần chốt
    /// Gecko tự tính con trỏ = chỗ bắt đầu + độ dài chữ vừa chốt và trả lời bằng số đó cho tới khi trang báo vùng chọn đổi
    /// (`IMEInputHandler::DispatchCompositionCommitEvent`); terminal vẽ trong trang xử lý phần soạn và lần chốt trong cùng một
    /// nhịp thì không báo gì — con trỏ ở lại sau đầu ô dù ô rỗng (IME Lab 50118185040, Firefox: "sel={1, 0}" suốt cả trang;
    /// bản trước coi đó là "ô có chữ" và gõ terminal như ô thường tới hết phiên).
    /// `ahead`: ô rỗng mà con trỏ trình duyệt báo đứng SAU đầu ô — chỗ nó tự tính, trang chưa báo gì từ lần chốt; false: ô
    /// rỗng, con trỏ ở đầu ô; nil: ô không rỗng / không biết.
    /// Ô có chữ (ô thường đang gõ dở) chỉ tốn một câu hỏi mỗi phím.
    private func geckoField(_ client: Client) -> (empty: Bool?, ahead: Bool?) {
        // (Ô có chữ rồi thì con trỏ Gecko tự tính vẫn có thể còn sai — `ClientAdapter.selectedRange` xét.)
        adapter.geckoBlankShown = false
        if let first = client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string, !first.isEmpty {
            // Chỉ có ký tự không bề rộng của chính bộ gõ (trang báo giữa chừng một lần sửa: `replaceBothWays`): ô rỗng.
            if first == "\u{200B}", (client.attributedSubstring(from: NSRange(location: 1, length: 1))?.string ?? "").isEmpty {
                adapter.geckoBlankShown = true
                return (true, true)
            }
            return (false, nil)
        }
        let sel = client.selectedRange()
        guard sel.location != NSNotFound else { return (nil, nil) }
        guard sel.length == 0 else { return (false, nil) }
        let marked = client.markedRange()
        if marked.location != NSNotFound, marked.length > 0 { return (false, nil) }
        guard sel.location > 0 else {
            adapter.geckoCaretEmulated = false      // ô rỗng, con trỏ ở đầu ô: không còn chỗ tự tính nào đang được trả lời
            return (true, false)
        }
        // Con trỏ sau đầu ô mà không đọc được ký tự đầu: ký tự đầu có thể là nửa một cặp thay thế (emoji) — hỏi hai đơn vị.
        if let two = client.attributedSubstring(from: NSRange(location: 0, length: 2))?.string, !two.isEmpty {
            return (false, nil)
        }
        return (true, true)
    }

    /// Đầu ô theo bộ đệm: hai ký tự đầu nếu ô có từ hai ký tự (InputMethodKit không trả lời vùng dài hơn chữ đang có), không
    /// thì ký tự duy nhất; nil / rỗng: ô không có chữ nào. Chỉ có nghĩa khi KHÔNG có gì đang soạn: lúc đang soạn Gecko trả
    /// lời vùng đó bằng chuỗi nó tự nhớ, chưa qua trang (xem `GeckoSwallowWatch`).
    private func geckoHead(_ client: Client) -> String? {
        if let two = client.attributedSubstring(from: NSRange(location: 0, length: 2))?.string, two.utf16.count == 2 { return two }
        return client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string
    }

    /// Đầu ô và trạng thái "ô rỗng" trong MỘT lượt đọc, ít câu hỏi nhất (mỗi câu là một lượt đi-về sang trình duyệt, 2–3 ms
    /// trên máy lab): ô có chữ thì hai câu, ô rỗng thì ba bốn câu. Dùng cho các lần đọc sau khi chốt chữ cái của lần dò —
    /// đọc càng sớm càng dễ thấy trạng thái ở giữa (chữ của mình còn một mình trong ô, hay con trỏ còn ở chỗ Gecko tự tính).
    /// `head` như `geckoHead`; `empty` / `ahead` như `geckoField` (chỉ có nghĩa khi `head` rỗng).
    private func geckoSnapshot(_ client: Client) -> (head: String?, empty: Bool?, ahead: Bool?) {
        if let one = client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string, !one.isEmpty {
            if let two = client.attributedSubstring(from: NSRange(location: 0, length: 2))?.string, two.utf16.count == 2 {
                return (two, false, nil)
            }
            return (one, false, nil)
        }
        let sel = client.selectedRange()
        guard sel.location != NSNotFound else { return (nil, nil, nil) }
        guard sel.length == 0 else { return (nil, false, nil) }
        let marked = client.markedRange()
        if marked.location != NSNotFound, marked.length > 0 { return (nil, false, nil) }
        guard sel.location > 0 else {
            adapter.geckoCaretEmulated = false
            return (nil, true, false)
        }
        // Con trỏ sau đầu ô mà không đọc được ký tự đầu: ký tự đầu có thể là nửa một cặp thay thế (emoji) — hỏi hai đơn vị.
        if let two = client.attributedSubstring(from: NSRange(location: 0, length: 2))?.string, !two.isEmpty {
            return (two, false, nil)
        }
        return (nil, true, true)
    }

    /// Ô của con trỏ (toạ độ màn hình) theo bộ đệm.
    private func geckoCaret(_ client: Client) -> NSRect {
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        return rect
    }

    /// Bằng chứng "ô nuốt phím" trước đó là giả: ô này giữ chữ, và đang giữ cả các ký tự xoá bộ gõ đưa. Thay bằng đúng chữ định gõ.
    /// `stained`: chữ từ đầu ô (hay từ `at`) tới con trỏ.
    private func cleanStained(_ stained: String, to clean: String, at: Int = 0) {
        let old = Array(stained.utf16), new = Array(clean.utf16)
        var same = 0
        while same < min(old.count, new.count), old[same] == new[same] { same += 1 }
        adapter.replaceText(location: at + same, length: old.count - same, with: String(decoding: new[same...], as: UTF16.self))
        session.webFieldCleaned(clean, from: stained, at: at)
        DebugLog.event("ô web: ô này giữ chữ mà đã nhận ký tự xoá của kiểu gõ terminal — dọn lại \(old.count - same) đơn vị")
    }
    /// Ô đang được gõ kiểu terminal mà trước con trỏ có nguyên vẹn mọi thứ đã đưa vào nó (`SwallowedKeysWatch.kept`: Google Docs vừa tải ở Chromium): dọn ngay.
    @discardableResult
    private func cleanKept(proven: Bool = false) -> Bool {
        if settleDocs() { return true }
        guard adapter.swallowWatching, proven || adapter.swallow.mayKeep || adapter.swallow.mayHide, let client = adapter.client else { return false }
        let sel = adapter.cachedSelection(client)
        guard sel.location != NSNotFound, sel.length == 0, let kept = adapter.onCopy(\.swallow, { watch in
            watch.kept(caret: sel.location, now: ProcessInfo.processInfo.systemUptime, proven: proven) { adapter.cachedText(client, $0, $1) }
        }) ?? nil else { return false }
        noteDocsPlace()
        // (Biết mọi phím từ lúc ô trống thì biết luôn chữ nào phải có ở đó, không cần suy ra từ các chuỗi đã đưa.)
        if adapter.swallow.place(kept.dirty, at: kept.at) {
            adapter.docsWaits = false
            if settleDocs(kept.inWindow ? .hidden : .shown, caret: sel.location, client) { return true }
            // (Còn đợi trang cho thấy đủ chữ: `lookForDocs` sẽ sửa. Dọn ngay bây giờ theo cách dưới đây là gửi đúng cái vùng mà trang sắp bỏ.)
            if adapter.docsWaits { return true }
        }
        let paid = session.webPaid(kept.clean, from: kept.dirty)
        if kept.inWindow {
            // Ô ẩn của Google Docs lúc còn chỉ để lộ dấu "_": bỏ từng ký tự một trước con trỏ của tài liệu (`EditWindow`).
            let old = Array(kept.dirty.utf16), new = Array(paid.utf16), same = zip(old, new).prefix { $0 == $1 }.count
            guard old.count > same else { return true }
            _ = adapter.replaceInWindow(deleting: old.count - same, with: String(decoding: new[same...], as: UTF16.self))
            DebugLog.event("ô web: ô này là Google Docs mà đã nhận ký tự xoá của kiểu gõ terminal — dọn lại \(old.count - same) đơn vị")
            return true
        }
        cleanStained(kept.dirty, to: paid, at: kept.at)
        return true
    }
    /// Sau một chuỗi kiểu terminal vào một ô chưa chắc là terminal: xem ô có giữ nó lại không, ngay khi trang kịp báo — thường trước cả khung hình kế tiếp.
    private func lookForKept(_ step: Int = 0) {
        let sure = adapter.swallow.mayKeep || adapter.swallow.mustClean
        let looks = sure ? [0.002, 0.004, 0.007, 0.011, 0.016, 0.024, 0.04, 0.07, 0.12, 0.25, 0.5, 1] : [0.012, 0.045, 0.14]
        guard step < looks.count, sure || adapter.swallow.mayHide else { return }
        let serial = adapter.keySerial
        adapter.schedule(after: looks[step] - (step > 0 ? looks[step - 1] : 0)) { [weak self] in
            guard let self, self.adapter.keySerial == serial, !self.cleanKept(proven: self.adapter.swallow.mustClean), self.adapter.keySerial == serial else { return }
            // (Trang vừa phơi chữ ra mà trình duyệt không được báo: chỉ cần chắc trang đã xử lý xong chuỗi ấy — `SwallowedKeysWatch.holdsPlace`.)
            if let client = self.adapter.client, self.adapter.swallow.holdsPlace(caret: self.adapter.cachedSelection(client).location, read: { self.adapter.cachedText(client, $0, $1) }) {
                self.askAll()
                guard self.adapter.keySerial == serial else { return }
            }
            self.lookForKept(step + 1)
        }
    }

    private static func geckoVerdictText(_ verdict: GeckoSwallowWatch.Verdict?) -> String {
        switch verdict {
        case .swallow?: return "ô nuốt phím (gõ kiểu terminal)"
        case .keeping?: return "ô giữ chữ"
        case nil: return "chưa kết luận"
        }
    }

    /// Chữ trang báo có đúng là những thứ ô nhập ẩn của xterm.js giữ lại không (`GeckoSwallowWatch.looksLikeXterm`).
    private func geckoLooksLikeXterm(_ client: Client) -> Bool {
        // (Ngoài phím thì cả một phím có thể được xử lý trọn trong lúc chờ câu trả lời này: nó đã xem ô, và con số vừa nhận là của lúc trước nó — dùng để kết luận thì
        // "d9oi1" ở xterm.js ra "đoi1ó".)
        let serial = adapter.keySerial
        let sel = adapter.selectedRange()
        guard adapter.keySerial == serial else { return false }
        return adapter.onCopy(\.gecko) { watch in
            watch.looksLikeXterm(caret: sel?.length == 0 ? sel?.location : nil,
                                 now: ProcessInfo.processInfo.systemUptime) { location, length in
                // (Con trỏ ở đầu ô mà không có ký tự nào sau nó: ô rỗng, vùng dài hơn cũng rỗng. Câu ngắn ấy đằng nào cũng phải hỏi.)
                if location == 0, length > 1, sel?.location == 0, (client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string ?? "").isEmpty { return nil }
                return client.attributedSubstring(from: NSRange(location: location, length: length))?.string
            }
        } ?? false
    }

    /// Cuối một phím tới lúc chữ dò còn nằm chờ: chốt nó nếu chưa (phím không đưa gì vào ô), rồi mới đọc đầu ô — trang đã báo phần soạn về chưa, trong ô có gì khác không.
    private func settleHeldOwn(_ client: Client, now: Double) {
        if adapter.geckoHoldsOwn {
            adapter.geckoHoldsOwn = false
            adapter.commitGeckoOwn(client)
        }
        adapter.geckoPatient = false
        let snap = geckoSnapshot(client)
        let verdict = adapter.gecko.probeShown(head: snap.head, caretAhead: snap.ahead, now: now)
        DebugLog.event("ô web Gecko: phím tới lúc chữ dò còn nằm chờ trang chậm — chốt chung (\(verdict != nil ? Self.geckoVerdictText(verdict) : (snap.head ?? "").isEmpty ? "trang chưa báo gì" : "trang đã nhận nó, phím sau cho biết ô có giữ không"))")
    }

    /// Ô đang gõ hoá ra là ô nhận chữ ẩn của Google Docs, Slides: từ đang gõ đi tiếp ở đó, và những gì các lần sửa trước đó để lại sai trong tài liệu thì dọn ngay (`DocsLedger`).
    private func turnIntoWindow() {
        let have = adapter.windowInGecko ? adapter.docs.text : nil
        adapter.docs.lost()
        guard let fix = session.webTurnsIntoWindow(have: have) else { return }
        _ = adapter.replaceInWindow(deleting: fix.deleting, with: fix.text)
        DebugLog.event("ô web: ô này là Google Docs, trang vừa tải còn khựng — sửa lại \(fix.deleting) ký tự trong tài liệu")
    }
    /// Gecko, một ô trống chưa từng cho thấy chữ nào mà bộ gõ đã phải sửa ở đó: trang hết khựng mà nó hoá ra là ô ẩn của Google Docs thì dọn ngay, không đợi phím kế tiếp.
    private func watchForWindow(_ step: Int = 0) {
        let looks = [0.008, 0.016, 0.024, 0.04, 0.056, 0.08, 0.11, 0.15, 0.2, 0.26, 0.34, 0.45, 0.6, 0.8, 1.1, 1.5]
        guard step < looks.count, adapter.windowInGecko, adapter.docs.matters, !adapter.window.known, !adapter.gecko.lettersSeen else { return }
        let serial = adapter.keySerial
        adapter.schedule(after: looks[step] - (step > 0 ? looks[step - 1] : 0)) { [weak self] in
            guard let self, self.adapter.keySerial == serial else { return }
            let shows = !self.adapter.gecko.probing && !self.adapter.window.seen && self.adapter.showsWindow()
            guard self.adapter.keySerial == serial else { return }
            if shows { self.turnIntoWindow() } else { self.watchForWindow(step + 1) }
        }
    }

    /// Có bằng chứng ô nuốt phím: chỗ con trỏ của terminal lúc lần dò bắt đầu sẽ được nhớ (`GeckoTerminalPlaces`) — ở đầu
    /// phím kế tiếp, nếu kết luận còn nguyên (`ClientAdapter.geckoPlacePending`).
    private func noteGeckoTerminalPlace() {
        adapter.geckoPlacePending = true
    }

    /// Một phím vừa tới ô web Gecko đang được theo dõi, trước khi xử lý. Trả về true nếu chữ cái của lần dò còn đang soạn lúc
    /// phím tới: bộ gõ chốt nó ngay trong phím này (đúng ký tự người dùng đã gõ), và vì vậy Gecko coi phím là của bộ gõ — ký
    /// tự của phím (nếu đi thẳng) phải do bộ gõ tự đưa vào ô (`noteGeckoSwallowKey`), và phím này không được gõ kiểu terminal
    /// (chuỗi có ký tự xoá chỉ đi được khi không có gì vừa soạn trong phím).
    private func beginGeckoSwallowKey(_ event: NSEvent, client: Client, unseen: Bool) -> Bool {
        // (Phím tới trong lúc lần soạn đưa con trỏ về cuối còn đang đợi: nó đi ngay đầu phím, nên ký tự của phím cũng phải do bộ gõ chèn. Phím dấu của chính từ ấy thì để yên: lần sửa của nó gộp luôn lần trước — `replaceBothWays`.)
        let tailed = !(adapter.geckoTailWaits && session.webWouldEdit(Self.typedCharacter(event, event.modifierFlags.intersection([.command, .control, .option, .shift])))) && adapter.geckoTailNow()
        let pointer = NSEvent.mouseLocation
        let moved = adapter.pointerAtLastKey.map { hypot($0.x - pointer.x, $0.y - pointer.y) > 8 } ?? false
        adapter.pointerAtLastKey = pointer
        if adapter.gecko.probing, adapter.geckoPatient, Self.typedCharacter(event, event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .shift])) != nil {
            // Chữ dò nằm chờ trang chậm, và phím này cũng ra chữ: hai chữ được chốt trong MỘT lần, ở cuối phím (`settleHeldOwn`). Chốt riêng rồi mới chèn chữ của phím thì xterm.js
            // đánh rơi chữ sau (nó bỏ mọi chữ tới giữa lúc phím còn được giữ, trừ chữ của chính lần soạn).
            adapter.geckoHoldsOwn = true
            adapter.geckoEpoch &+= 1
            adapter.geckoPlacePending = false
            adapter.gecko.keyBeganDuringProbe(now: event.timestamp)
            if unseen || moved { adapter.gecko.disturbed(now: event.timestamp) }
            return true
        }
        if adapter.gecko.probing {
            // Chốt chữ cái ngay trong phím, rồi đọc đầu ô: trang đã báo phần soạn về chưa, trong ô có gì khác không.
            adapter.commitGeckoOwn(client)
            adapter.geckoEpoch &+= 1             // hẹn giờ chốt của lần dò này không còn việc gì
            adapter.geckoPlacePending = false
            let snap = geckoSnapshot(client)
            let head = snap.head
            let verdict = adapter.gecko.keyBeganDuringProbe(head: head, caretAhead: snap.ahead, now: event.timestamp)
            DebugLog.event("ô web Gecko: phím tới lúc chữ cái của lần dò còn đang soạn — chốt nó trong phím (\(verdict != nil ? Self.geckoVerdictText(verdict) : (head ?? "").isEmpty ? "trang chưa báo gì, phím sau xem lại" : "trang đã nhận nó, phím sau cho biết ô có giữ không"))")
            if unseen || moved { adapter.gecko.disturbed(now: event.timestamp) }
            return true
        }
        if adapter.gecko.reading {
            // Đã chốt, đang chờ trang báo: đọc thêm lần này; vẫn chưa có gì mới thì thôi (phím này sắp đổi ô).
            let snap = geckoSnapshot(client)
            let verdict = adapter.gecko.read(head: snap.head, empty: !(snap.head ?? "").isEmpty || snap.empty == true,
                                             caretAhead: snap.ahead)
            if verdict == nil { adapter.gecko.readsEnded(now: ProcessInfo.processInfo.systemUptime) }
            if verdict == .swallow { noteGeckoTerminalPlace() }
            DebugLog.event("ô web Gecko: lần dò (đọc ở đầu phím) → \(Self.geckoVerdictText(verdict))")
        }
        // Click, chuột dời chỗ, phím bộ gõ không thấy — mà bộ gõ không bị gắn lại: ở Gecko vẫn là ô cũ; bằng chứng thôi dùng,
        // chữ cái kế tiếp lấy bằng chứng mới.
        if unseen || moved { adapter.gecko.disturbed(now: event.timestamp) }
        // Chữ cái của lần dò trước còn một mình trong ô lúc hết các lần đọc: giờ nó còn đó một mình không.
        if unseen || moved {
            // (Trước khi bỏ sổ: trang báo gì về các chữ gõ TRƯỚC cú click thì vẫn là bằng chứng — "echo " mà ô chỉ có dấu cách là xterm.js.)
            if adapter.gecko.undecided { _ = geckoLooksLikeXterm(client) }
            adapter.gecko.changedOtherwise()
        }
        let xterm = geckoLooksLikeXterm(client)
        let ownAlone = !xterm && adapter.gecko.echoOwn != nil && geckoHead(client).map(adapter.gecko.echoes) ?? false
        let field: (empty: Bool?, ahead: Bool?) = xterm ? (true, false) : geckoField(client)
        let pendingPlace = adapter.geckoPlacePending
        adapter.geckoPlacePending = false
        let verdict = adapter.gecko.keyBegan(cacheEmpty: field.empty, ownAlone: ownAlone, caretAhead: field.ahead, now: event.timestamp)
        if xterm {
            if let rect = adapter.geckoNoted {
                adapter.geckoNoted = nil
                GeckoTerminalPlaces.forget(bundleID, rect)
            }
            if !adapter.gecko.swallowed { DebugLog.event("ô web Gecko: ô nhập ẩn của xterm.js — gõ kiểu terminal") }
            adapter.gecko.typesIntoXterm()
            if adapter.geckoStart != nil || adapter.geckoTyped != nil { GeckoPlainPlaces.forget(bundleID, adapter.geckoHome) }
            adapter.geckoStart = nil
        } else if verdict == .swallow {
            noteGeckoTerminalPlace()
            DebugLog.event("ô web Gecko: trang đã nhận chữ cái của lần dò rồi ô rỗng lại → ô nuốt phím (gõ kiểu terminal)")
        }
        if !xterm, verdict == nil, field.empty == false, adapter.gecko.maybeXterm {
            // Mới có một chữ hoa trong ô: xterm.js cũng giữ nó. Nhưng sau con trỏ là dấu xuống dòng (Ace để sẵn hai dấu ở đó) thì không phải ô nhập ẩn của terminal nào cả: ở đó ⏎ làm trống ô.
            // (Con trỏ phải là chỗ trang báo. Chỗ Gecko tự tính sau một lần chốt thì có khi đứng trước chính những thứ xterm.js đang giữ.)
            let sel = client.selectedRange()
            if sel.location != NSNotFound, sel.length == 0, !adapter.geckoCaretEmulated, client.attributedSubstring(from: NSRange(location: sel.location, length: 1))?.string == "\n",
               adapter.gecko.knownPlain() {
                DebugLog.event("ô web Gecko: có dấu xuống dòng ngay sau con trỏ — ô giữ chữ")
            }
        }
        if pendingPlace, verdict == nil, adapter.gecko.swallowed, !adapter.gecko.keepsSome {
            // Kết luận của lần dò còn nguyên ở phím này (bộ gõ không bị gắn lại, ô vẫn rỗng): nhớ chỗ của terminal.
            GeckoTerminalPlaces.note(bundleID, adapter.geckoProbeRect)
            GeckoPlainPlaces.forget(bundleID, adapter.geckoProbeRect)
        }
        if let rect = adapter.geckoEagerRect {
            if adapter.gecko.keeping {
                // Ô được soạn sớm vì nằm đúng chỗ một terminal đã biết hoá ra giữ chữ: một ô thường trùng chỗ — gạch chỗ đó.
                GeckoTerminalPlaces.refuse(bundleID, rect)
                adapter.geckoEagerRect = nil
                DebugLog.event("ô web Gecko: ô ở chỗ một terminal đã biết hoá ra giữ chữ — không soạn sớm ở chỗ này nữa")
            } else if adapter.gecko.latched {
                adapter.geckoEagerRect = nil
            }
        }
        return tailed
    }

    /// Phím vừa xử lý xong ở ô web Gecko đang được theo dõi. Trả về true nếu bộ gõ đã tự đưa ký tự của phím vào ô: phím vừa
    /// chốt chữ cái của lần dò trước (xem `beginGeckoSwallowKey`), hay chính phím này được soạn hộ — lần dò mới.
    private func noteGeckoSwallowKey(_ event: NSEvent, client: Client, flags: NSEvent.ModifierFlags, given: String,
                                     handled: Bool, unseen: Bool, collision: Bool) -> Bool {
        let plain = flags.isDisjoint(with: [.command, .control, .option])
        var typed: String?
        if plain, let chars = event.characters, chars.count == 1,
           let v = chars.unicodeScalars.first?.value, v >= 0x20, v != 0x7f, !(0xF700...0xF8FF).contains(v) {
            typed = chars
        }
        var insertedRaw = false
        adapter.inSwallowKey = false
        defer { if unseen || !ClientAdapter.idleWhenEmpty(event, virgin: adapter.fieldVirgin) { adapter.fieldVirgin = false } }
        // (Lần thay có vùng đã được ghi lúc gửi: `ClientAdapter.replaceText`.)
        if !adapter.givenPlain.isEmpty { adapter.gecko.received(adapter.givenPlain, composed: collision || adapter.replacedInKey) }
        if collision, !handled {
            // Ký tự của phím (kể cả ký tự gõ bằng ⌥) — trình duyệt không tự đưa nó vào ô nữa.
            var own = typed
            if own == nil, flags.isDisjoint(with: [.command, .control]), let chars = event.characters, chars.count == 1,
               let v = chars.unicodeScalars.first?.value, v >= 0x20, v != 0x7f, !(0xF700...0xF8FF).contains(v) {
                own = chars
            }
            if let own {
                client.insertText(adapter.takeHeldOwn(then: own) + own, replacementRange: notFound)
                adapter.gecko.received(own, composed: true)
                insertedRaw = true
            }
        }
        if collision, adapter.geckoPatient { settleHeldOwn(client, now: event.timestamp) }
        let kind: GeckoSwallowWatch.KeyKind
        // Phiên gõ đã đưa chữ vào một ô còn rỗng theo đường ô web (thay chữ, chèn chữ của phím đầu từ, trả phím đã giữ) lúc
        // chưa có bằng chứng gì về ô: cần kết luận, như khi nó hỏi ở lần sửa đầu của từ.
        let asked = adapter.geckoAsked || (!given.isEmpty && !session.webTerminal && adapter.gecko.looksEmpty)
        if !given.isEmpty {
            // Chuỗi kiểu terminal chỉ có khi phiên gõ đang gõ kiểu terminal; mọi lần đưa chữ khác là của đường ô web.
            kind = session.webTerminal && !adapter.replacedInKey ? .chunk : .keepsFocus
        } else if typed != nil {
            // Phím ra chữ mà bộ gõ giữ lại, chưa đưa gì vào ô (lần sửa đường ô web đang chờ trang báo): focus không đi đâu.
            kind = handled ? .keepsFocus : .rawText
        } else if plain, event.keyCode == 51 {
            kind = .keepsFocus
        } else if plain, !handled, [36, 76].contains(Int(event.keyCode)) {
            kind = .lineEnd
        } else {
            kind = .other
        }
        // Lần dò: phím này là MỘT CHỮ CÁI (hay dấu cách ngay sau một từ vừa sửa) sắp đi thẳng vào ô còn rỗng chưa có kết luận —
        // bộ gõ soạn chính nó rồi chốt lại sau `dwell` (xem `GeckoSwallowWatch`). Chữ số, dấu câu, phím lặp: đi thẳng như thường.
        var probed = false
        var keyRect: NSRect?
        if !collision, !handled, given.isEmpty, !event.isARepeat, !session.webTerminal, let typed, typed.utf16.count == 1,
           typed.first?.isLetter == true || typed == " ", adapter.gecko.looksEmpty {
            let rect = geckoCaret(client)
            keyRect = rect
            noteGeckoCaret(rect, empty: true)
            // (Ngay sau ⏎, ⌘V… mà chưa biết ô là gì: lần sửa kế tiếp không gửi được theo cách ấy, phải có bằng chứng trước.)
            var bothWays = session.webTrustsPlace || adapter.gecko.likely
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "labNoBothWays") { bothWays = false }
            #endif
            let place = GeckoTerminalPlaces.match(bundleID, rect)
            if !place.known, GeckoPlainPlaces.known(bundleID, rect), adapter.gecko.knownPlain() {
                DebugLog.event("ô web Gecko: đúng chỗ một ô từng giữ chữ — vẫn là ô ấy")
            }
            adapter.geckoMet = bothWays && GeckoTerminalPlaces.met(bundleID, rect)
            let eager = bothWays ? adapter.geckoMet : place.known
            let late = max(0, ProcessInfo.processInfo.systemUptime - event.timestamp)
            if !adapter.gecko.latched,
               let dwell = adapter.gecko.probeWanted(typed, eager: eager, asked: asked, bothWays: bothWays, late: late, now: event.timestamp) {
                client.setMarkedText(typed, selectionRange: NSRange(location: 1, length: 0), replacementRange: notFound)
                adapter.geckoOwn = typed
                adapter.geckoPatient = dwell == GeckoSwallowWatch.patientDwell
                adapter.geckoProbeRect = rect
                adapter.geckoEagerRect = eager && !bothWays ? rect : nil
                probed = true
                DebugLog.event("ô web Gecko: ô rỗng chưa có kết luận — soạn chính ký tự vừa gõ, lâu nhất \(Int(dwell * 1000)) ms\(eager ? " (đúng chỗ một terminal đã biết)" : "")")
                #if DEBUG
                DebugLog.write("ô web Gecko: chỗ con trỏ (\(Int(rect.origin.x.rounded())),\(Int(rect.origin.y.rounded())),\(Int(rect.size.height.rounded()))) — \(place.how)")
                #endif
                scheduleGeckoProbeCommit(dwell, slow: late > 0.012)
            }
        }
        adapter.geckoKeyRect = keyRect.map { ($0, ProcessInfo.processInfo.systemUptime) }
        if adapter.windowInGecko, !adapter.window.known {
            // (Mọi lần bộ gõ gửi chữ đã được ghi lúc gửi: `KeyClient.onSend`.)
            if let typed { if !handled, !insertedRaw, !probed { adapter.docs.typed(typed) } } else if plain, event.keyCode == 51 { if !handled { adapter.docs.backspaced() } } else { adapter.docs.lost() }
            watchForWindow()
        }
        let moves = ClientAdapter.moves
        // Ký tự của phím vào ô (`XtermField`); phím không ra chữ: không biết ô còn gì.
        if let typed, !handled {
            if !insertedRaw { adapter.gecko.received(typed, composed: probed || !given.isEmpty) }
        } else if plain, event.keyCode == 51 {
            if !handled { adapter.gecko.backspaced() }
        } else if kind == .lineEnd {
            adapter.gecko.lineEnded()
        } else if typed == nil, given.isEmpty {
            adapter.gecko.changedOtherwise(moves: ClientAdapter.idleWhenEmpty(event, virgin: adapter.fieldVirgin))
        }
        // Phím có thể làm rỗng một ô thường: ⌫ / ⌦, ⏎, và mọi phím không ra chữ trừ mũi tên, Home, End, Page Up / Down.
        let emptier = event.keyCode == 51 || event.keyCode == 117 || kind == .lineEnd
            || (kind == .other && !moves.contains(event.keyCode))
        adapter.gecko.keyEnded(kind, letter: typed?.first?.isLetter == true, held: handled && typed != nil && given.isEmpty && !adapter.replacedInKey, unseen: unseen, asked: asked,
                               emptier: emptier, now: event.timestamp)
        if flags.contains(.command) { adapter.gecko.disturbed(now: event.timestamp) }
        if kind == .rawText, !probed, !insertedRaw, let typed, GeckoSwallowWatch.tells(typed) || adapter.gecko.owesLetters, adapter.gecko.undecided { lookAtGeckoLetter() }
        let empty = adapter.gecko.looksEmpty
        // Ô rỗng lúc bắt đầu gõ nay đã cho thấy chính các chữ thường ấy: nhớ chỗ của nó.
        if adapter.gecko.lettersSeen, let home = adapter.geckoStart {
            GeckoPlainPlaces.note(bundleID, home)
            adapter.geckoStart = nil
        }
        if !empty { adapter.geckoGave = false }
        if !empty, !adapter.gecko.maybeXterm {
            adapter.geckoTyped = nil
        } else if typed != nil || !given.isEmpty {
            adapter.geckoTyped = adapter.currentTime()
            if empty {
                if !given.isEmpty { adapter.geckoGave = true }
                if !adapter.gecko.latched, !probed { lookAtGeckoCaret() }
            }
        }
        if adapter.gecko.mayLitter(now: event.timestamp) { lookForGeckoLitter() }
        if !probed { scheduleGeckoRestProbe() }
        return insertedRaw || probed
    }

    /// Trang chậm hơn tay gõ thì các lần dò trong lúc gõ không bao giờ kịp: tay nghỉ một chút giữa dòng thì dò lúc ấy (`GeckoSwallowWatch.restProbe`). Có phím mới thì thôi, hay chính phím ấy chốt.
    private func scheduleGeckoRestProbe() {
        let gecko = adapter.gecko
        guard adapter.geckoWatching, gecko.looksEmpty, !gecko.latched, !gecko.probing, gecko.restTries < GeckoSwallowWatch.restAfter.count else { return }
        let serial = adapter.keySerial, epoch = adapter.geckoEpoch
        adapter.schedule(after: GeckoSwallowWatch.restAfter[gecko.restTries]) { [weak self] in
            guard let self, self.adapter.keySerial == serial, self.adapter.geckoEpoch == epoch, let client = self.adapter.client, !self.adapter.gecko.probing, !self.adapter.gecko.reading,
                  !self.adapter.gecko.latched else { return }
            let field = self.adapter.looking { self.geckoField(client) }
            guard self.adapter.keySerial == serial, field.empty == true, let dwell = self.adapter.gecko.restProbe(caretAhead: field.ahead, now: ProcessInfo.processInfo.systemUptime) else { return }
            client.setMarkedText(GeckoSwallowWatch.blankOwn, selectionRange: NSRange(location: 1, length: 0), replacementRange: notFound)
            self.adapter.geckoOwn = GeckoSwallowWatch.blankOwn
            self.adapter.geckoPatient = true
            DebugLog.event("ô web Gecko: tay nghỉ ở một ô chưa từng cho thấy chữ nào, trang chậm — dò lúc nghỉ, \(Int(dwell * 1000)) ms")
            self.scheduleGeckoProbeCommit(dwell, slow: true)
        }
    }

    /// Vừa gửi một lần sửa đúng cả hai khả năng rồi tay nghỉ: ký tự mồi và ký tự xoá của nó có còn nằm trong ô không (`GeckoSwallowWatch.noteLitter`).
    private func lookForGeckoLitter(_ step: Int = 0) {
        // (Sau các mốc ấy: chỉ khi còn thấy ký tự xoá — trang rất chậm có khi mấy giây sau mới xử lý hết phím.)
        let looks = [0.12, 0.5, 0.9, 1.4, 2, 3, 4.5, 6.5, 9, 12]
        guard step < looks.count || (step < 40 && adapter.gecko.seesLitter) else { return }
        let serial = adapter.keySerial, epoch = adapter.geckoEpoch
        adapter.schedule(after: step >= looks.count ? 0.7 : looks[step] - (step == 0 ? 0 : looks[step - 1])) { [weak self] in
            guard let self, self.adapter.keySerial == serial, self.adapter.geckoEpoch == epoch, let client = self.adapter.client else { return }
            let sel = self.adapter.selectedRange()
            guard self.adapter.keySerial == serial else { return }
            let litter = self.adapter.onCopy(\.gecko) { watch in
                watch.litter(caret: sel?.length == 0 ? sel?.location : nil, now: ProcessInfo.processInfo.systemUptime) { location, length in
                    client.attributedSubstring(from: NSRange(location: location, length: length))?.string
                }
            }
            guard self.adapter.keySerial == serial, let litter else { return }
            guard let litter else { return self.lookForGeckoLitter(step + 1) }          // (chưa thấy gì thì trang có thể chỉ chậm)
            // Chỉ xoá, không chèn gì: ô nhập ẩn của xterm.js in mọi chữ được chèn vào nó.
            let clean = self.adapter.gecko.cleaned(litter), new = Array(clean.utf16)
            var kept = 0, cuts: [Range<Int>] = []
            for (i, unit) in litter.utf16.enumerated() {
                if kept < new.count, unit == new[kept] { kept += 1; continue }
                if let last = cuts.last, last.upperBound == i { cuts[cuts.count - 1] = last.lowerBound..<(i + 1) } else { cuts.append(i..<(i + 1)) }
            }
            for cut in cuts.reversed() { self.adapter.replaceText(location: cut.lowerBound, length: cut.count, with: "") }
            self.adapter.erase(new.count, 0)                    // con trỏ về lại sau chữ vừa gõ
            self.adapter.geckoCaretEmulated = true
            self.session.webFieldCleaned(clean)
            DebugLog.event("ô web Gecko: trong ô còn ký tự xoá của một lần sửa đi nhầm chỗ — dọn \(litter.utf16.count - new.count) đơn vị")
        }
    }

    /// Các mốc xem lại chỗ con trỏ (giây sau một phím đưa chữ vào ô còn trống) — terminal ở máy chủ xa in lại chữ sau 100–200 ms là thường.
    private static let caretLooks: [Double] = [0.018, 0.04, 0.062, 0.09, 0.13, 0.19, 0.27]
    /// Sau đó chỉ xem CHỮ thêm vài lần: trang có thể đang đứng hình (mới tải), chưa nhận chữ nào. Nó khởi động xong rồi tự xoá trắng ô thì các lần này là lúc duy
    /// nhất thấy được là ô có giữ chữ.
    private static let geckoLooks = caretLooks + [0.4, 0.6, 0.85, 1.2, 1.7]

    /// Một ô Gecko chưa rõ là gì vừa nhận chữ mà còn trống theo bộ đệm: xem con trỏ trên màn hình có dời đi không (`GeckoSwallowWatch.caretSeen`). Ô
    /// thường báo chữ về trong một hai nhịp vẽ — tới lúc đó thì thôi xem. `text`: đã thấy chữ mà chưa đủ để biết ô là gì (trang chậm đang ở giữa một lần
    /// sửa) — từ đó chỉ xem chữ, các lần báo sau cho thấy thêm.
    private func lookAtGeckoCaret(_ step: Int = 0, text: Bool = false) {
        guard step < Self.geckoLooks.count else { return }
        let serial = adapter.keySerial, epoch = adapter.geckoEpoch
        adapter.schedule(after: Self.geckoLooks[step] - (step == 0 ? 0 : Self.geckoLooks[step - 1])) { [weak self] in
            guard let self, self.adapter.keySerial == serial, self.adapter.geckoEpoch == epoch, let client = self.adapter.client,
                  !self.adapter.gecko.latched, !self.adapter.gecko.reading else { return }
            var text = text || step >= Self.caretLooks.count || !self.adapter.gecko.looksEmpty
            guard !text || (self.adapter.gecko.undecided && !self.adapter.gecko.probing) else { return }
            if !text {
                let rect = self.geckoCaret(client)
                let empty = self.adapter.looking { self.geckoField(client).empty == true }
                guard self.adapter.keySerial == serial else { return }
                if empty, self.noteGeckoCaret(rect, empty: true) { return }
                text = !empty
            }
            // (Chữ đã hiện ra: ghi nhận ngay — phím sau tới thì trang có thể đã xoá nó.)
            if text { _ = self.adapter.looking { self.geckoLooksLikeXterm(client) } }
            if self.adapter.keySerial == serial { self.lookAtGeckoCaret(step + 1, text: text) }
        }
    }

    /// Giữa hai phím, lúc một từ còn nằm nguyên văn: đọc lại ô ngay (`TextClient.webLookAgain`). Trang chậm báo chữ về sau mọi mốc xem ở trên.
    private func lookAtGeckoAgain() {
        guard adapter.geckoWatching, !adapter.gecko.probing, !adapter.gecko.reading, adapter.gecko.looksEmpty || adapter.gecko.maybeXterm,
              let client = adapter.client else { return }
        let serial = adapter.keySerial
        let empty = adapter.looking { () -> Bool? in
            _ = geckoLooksLikeXterm(client)
            return geckoField(client).empty
        }
        if adapter.keySerial == serial { adapter.gecko.lookedAgain(empty: empty) }
    }

    /// Chỗ con trỏ trên màn hình của một ô còn trống. Trả về true nếu vừa đủ bằng chứng ô là terminal vẽ trong trang.
    @discardableResult
    private func noteGeckoCaret(_ rect: NSRect, empty: Bool) -> Bool {
        if adapter.geckoTyped == nil {
            adapter.geckoHome = rect
            if empty, !adapter.gecko.lettersSeen { adapter.geckoStart = rect }
        }
        // (Trang đang ở giữa một lần sửa đúng cả hai khả năng: chữ thay vừa có mặt trong ô rồi bị dọn, con trỏ dời theo nó — không nói lên gì.)
        guard adapter.gecko.caretSeen(x: rect.origin.x, y: rect.origin.y, height: rect.size.height, empty: empty && !adapter.geckoBlankShown,
                                      now: ProcessInfo.processInfo.systemUptime) == .swallow else { return false }
        DebugLog.event("ô web Gecko: chữ đã gõ không vào ô mà con trỏ dời đi → ô là terminal vẽ trong trang (gõ kiểu terminal)")
        // Chữ bộ gõ đưa cũng không nằm lại: terminal kiểu fx.sh, không phải xterm.js — nhớ là trình duyệt này có gặp loại ấy.
        if adapter.geckoGave, !adapter.gecko.keepsSome {
            GeckoTerminalPlaces.note(bundleID, adapter.geckoHome)
            GeckoPlainPlaces.forget(bundleID, adapter.geckoHome)
            adapter.geckoNoted = adapter.geckoHome
        }
        return true
    }

    /// Một chữ thường hay chữ số vừa đi thẳng vào ô chưa rõ là gì: xem nó có hiện ra trong ô không, trước khi chính trang kịp xoá (`GeckoSwallowWatch`:
    /// đầu file). Có phím mới thì thôi: đầu phím nào cũng xem ô.
    private func lookAtGeckoLetter() {
        let serial = adapter.keySerial, epoch = adapter.geckoEpoch
        adapter.schedule(after: GeckoSwallowWatch.letterLook) { [weak self] in
            guard let self, self.adapter.keySerial == serial, self.adapter.geckoEpoch == epoch, let client = self.adapter.client,
                  self.adapter.gecko.undecided, !self.adapter.gecko.probing, !self.adapter.gecko.reading else { return }
            _ = self.geckoLooksLikeXterm(client)
        }
    }

    /// Trong lúc chữ cái của lần dò đang soạn: bộ đệm có cho thấy THÊM chữ khác trong ô không — hai ký tự đầu ô đọc được
    /// (vùng không nằm trọn trong phần soạn thì Gecko trả lời từ thứ trang đã báo; trong ô chỉ có phần soạn thì vùng hai ký
    /// tự không được trả lời — IME Lab 50101320351).
    private func geckoOtherTextDuringProbe(_ client: Client) -> Bool {
        client.attributedSubstring(from: NSRange(location: 0, length: 2))?.string.utf16.count == 2
    }

    /// Chữ cái của lần dò đang soạn: hết `cap` giây thì chốt đúng chữ ấy rồi đọc đầu ô; trong lúc chờ, ở các mốc `ackSteps`,
    /// ô cho thấy thêm chữ khác thì chốt ngay (ô giữ chữ). Chỉ khi bộ gõ chưa bị gắn lại / yêu cầu chốt và chưa có phím nào
    /// tới (các việc đó tự chốt nó).
    /// `slow`: trình duyệt trả lời chậm — chỉ hỏi một lần lúc chốt, mỗi câu hỏi giữa chừng lại làm lần chốt trễ thêm và phím kế tiếp chen vào trước nó.
    private func scheduleGeckoProbeCommit(_ cap: Double, slow: Bool = false, step: Int = 0, startedAt: Double? = nil) {
        let epoch = adapter.geckoEpoch
        let started = startedAt ?? ProcessInfo.processInfo.systemUptime
        let steps = GeckoSwallowWatch.ackSteps
        let last = slow || step >= steps.count || steps[step] >= cap
        let at = last ? cap : steps[step]
        // (Tính từ lúc bắt đầu soạn, không cộng dồn độ trễ của các lần hỏi trước: chữ cái không nằm quá `cap`.)
        adapter.schedule(after: max(0, started + at - ProcessInfo.processInfo.systemUptime)) { [weak self] in
            guard let self, let client = self.adapter.client, self.adapter.gecko.probing,
                  self.adapter.geckoEpoch == epoch else { return }
            let other = self.geckoOtherTextDuringProbe(client)
            guard self.adapter.gecko.probing, self.adapter.geckoEpoch == epoch else { return }      // phím chen vào đã tự chốt nó
            guard other || last else {
                self.scheduleGeckoProbeCommit(cap, step: step + 1, startedAt: started)
                return
            }
            if other { self.adapter.gecko.probeSawOtherText() }
            self.adapter.commitGeckoOwn(client)
            // (Lần chốt là một lần chờ trình duyệt: phím kế tiếp có khi đã được xử lý trọn trong lúc đó, và đã lo chữ này.)
            guard self.adapter.geckoEpoch == epoch, self.adapter.gecko.probing else { return }
            self.adapter.gecko.probeCommitted()
            let now = ProcessInfo.processInfo.systemUptime
            let ms = Int((now - started) * 1000)
            if other {
                DebugLog.event("ô web Gecko: lần dò, sau \(ms) ms ô cho thấy thêm chữ khác → ô giữ chữ; chốt")
                return
            }
            self.readGeckoProbe(step: 0, epoch: epoch, committedAt: now)
        }
    }

    /// Đầu ô sau khi chữ cái của lần dò đã được chốt: có kết luận thì xong; chưa thì đọc lại ở các mốc `readSteps`.
    private func readGeckoProbe(step: Int, epoch: Int, committedAt: Double) {
        // Không đọc được chữ nào chỉ là "ô rỗng" khi bộ đệm khẳng định vậy (không gì đang soạn, không vùng chọn); con trỏ
        // đứng sau đầu ô lúc đó là chỗ Gecko tự tính ở lần chốt — trang chưa báo gì (`GeckoSwallowWatch.read`).
        let serial = adapter.keySerial
        let field: (head: String?, empty: Bool?, ahead: Bool?) = adapter.client.map { client in adapter.looking { geckoSnapshot(client) } } ?? (nil, nil, nil)
        guard adapter.keySerial == serial else { return }           // phím chen vào đã đọc đầu ô thay cho lượt này
        let head = field.head
        let empty = !(head ?? "").isEmpty || field.empty == true
        let ms = Int((ProcessInfo.processInfo.systemUptime - committedAt) * 1000)
        #if DEBUG
        DebugLog.write("ô web Gecko: đọc \(ms) ms sau khi chốt (lần \(step)): đầu ô \((head ?? "").isEmpty ? (field.empty == true ? "rỗng" : "không trả lời") : (head ?? "").debugDescription), con trỏ \(field.ahead.map { $0 ? "sau đầu ô" : "ở đầu ô" } ?? "-")")
        #endif
        if let client = adapter.client, !(head ?? "").isEmpty {
            let xterm = geckoLooksLikeXterm(client)
            guard adapter.keySerial == serial else { return }
            if xterm {
                adapter.gecko.typesIntoXterm()
                noteGeckoTerminalPlace()
                DebugLog.event("ô web Gecko: lần dò, \(ms) ms sau khi chốt → chữ gõ trước nó không có trong ô: ô nuốt phím (gõ kiểu terminal)")
                return
            }
        }
        if let verdict = adapter.gecko.read(head: head, empty: empty, caretAhead: field.ahead) {
            if verdict == .swallow { noteGeckoTerminalPlace() }
            DebugLog.event("ô web Gecko: lần dò, \(ms) ms sau khi chốt → \(Self.geckoVerdictText(verdict))")
            return
        }
        let steps = GeckoSwallowWatch.readSteps
        guard step < steps.count else {
            adapter.gecko.readsEnded(now: ProcessInfo.processInfo.systemUptime)
            scheduleGeckoRestProbe()
            DebugLog.event("ô web Gecko: lần dò, \(ms) ms sau khi chốt → chưa kết luận (đầu ô lúc này: \((head ?? "").isEmpty ? (field.ahead == true ? "rỗng, con trỏ còn sau đầu ô" : "rỗng") : "chữ cái của lần dò"))")
            return
        }
        adapter.schedule(after: steps[step] - (step > 0 ? steps[step - 1] : 0)) { [weak self] in
            guard let self, self.adapter.client != nil, self.adapter.gecko.reading,
                  self.adapter.geckoEpoch == epoch else { return }
            self.readGeckoProbe(step: step + 1, epoch: epoch, committedAt: committedAt)
        }
    }

    /// Tay ngừng gõ ngần này giây trong terminal vẽ trong trang thì chỗ con trỏ được nhớ (`scheduleGeckoRest`).
    private static let geckoRestAfter = 0.15

    /// Ô có bằng chứng là terminal vẽ trong trang, một phím vừa xong: tay ngừng gõ thì nhớ chỗ con trỏ ĐANG đứng. Người dùng
    /// sang chỗ khác rồi quay lại (đổi thẻ, đổi ứng dụng, bấm ra ngoài rồi bấm lại vào terminal) thì con trỏ của terminal vẫn
    /// ở đó — chữ cái đầu tiên được soạn ngay để lấy bằng chứng, từ đầu tiên đúng ngay (`GeckoTerminalPlaces`). Các lần dò chỉ
    /// nhớ chỗ của CHỮ CÁI được dò (đầu từ đang gõ lúc đó), không phải chỗ con trỏ dừng lại sau khi gõ xong. Không đọc được
    /// lúc rời ô: khi Gecko yêu cầu chốt hay gỡ bộ gõ thì ô đã mất focus, chỗ con trỏ nó trả lời là (0, 0, 0)
    /// (IME Lab 50968110523: 164 lần trên 164).
    private func scheduleGeckoRest() {
        // (Không nhớ chỗ của xterm.js: soạn hộ chữ cái đầu ở đó không cho biết gì — nó nằm lại trong ô như ở ô thường.)
        guard remembersGeckoRest else { return }
        geckoKeyAt = ProcessInfo.processInfo.systemUptime
        guard !geckoRestPending else { return }
        geckoRestPending = true
        waitGeckoRest(Self.geckoRestAfter)
    }

    /// Chỗ con trỏ của terminal này đáng nhớ: loại tự xoá trắng ô nhập (fx.sh) — đã thấy ở ô này (kể cả chuỗi bộ gõ vừa đưa không nằm lại), hay trình duyệt này từng gặp nó với cùng
    /// chiều cao dòng.
    private var remembersGeckoRest: Bool {
        let gecko = adapter.gecko
        guard gecko.provenHere, !gecko.keepsSome else { return false }
        return gecko.clearsHere || adapter.geckoGave || GeckoTerminalPlaces.met(bundleID, adapter.geckoHome)
    }

    /// Terminal ở máy chủ xa (fx.sh) in lại chữ vừa gõ sau 150 ms là thường: con trỏ còn dời thêm sau lần nhớ đầu. Vẫn ngừng tay thì xem lại
    /// hai lần nữa (IME Lab 50994745052: nhớ con trỏ ở 192, lúc quay lại nó ở 241 — từ đầu tiên có rác rồi mới được sửa).
    private func lookAgainAtGeckoRest(_ last: NSRect, keyAt: Double, attached: Double, delays: [Double]) {
        guard let delay = delays.first else { return }
        adapter.schedule(after: delay) { [weak self] in
            guard let self, self.geckoKeyAt == keyAt, self.attachedAt == attached, self.adapter.geckoWatching,
                  self.remembersGeckoRest, let client = self.adapter.client else { return }
            let rect = self.geckoCaret(client)
            if rect != last { GeckoTerminalPlaces.rest(self.bundleID, rect) }
            self.lookAgainAtGeckoRest(rect, keyAt: keyAt, attached: attached, delays: Array(delays.dropFirst()))
        }
    }

    /// Một hẹn giờ cho cả quãng gõ liền: có phím mới thì chờ tiếp phần còn thiếu.
    private func waitGeckoRest(_ delay: Double) {
        let attached = attachedAt
        adapter.schedule(after: delay) { [weak self] in
            guard let self else { return }
            guard self.attachedAt == attached, self.adapter.geckoWatching, self.remembersGeckoRest, let client = self.adapter.client else {
                self.geckoRestPending = false       // đã rời ô, hay ô hoá ra giữ chữ
                return
            }
            let left = self.geckoKeyAt + Self.geckoRestAfter - ProcessInfo.processInfo.systemUptime
            guard left <= 0.005, !self.adapter.gecko.probing else {
                self.waitGeckoRest(max(left, 0.03))
                return
            }
            self.geckoRestPending = false
            // (Chuỗi vừa đưa có nằm lại trong ô không: xem lại lúc này — nằm lại là xterm.js.)
            if self.adapter.geckoGave { self.lookAtGeckoAgain() }
            guard self.remembersGeckoRest else { return }
            let rect = self.geckoCaret(client)
            GeckoTerminalPlaces.rest(self.bundleID, rect)
            self.lookAgainAtGeckoRest(rect, keyAt: self.geckoKeyAt, attached: attached, delays: [0.45, 1.2])
            #if DEBUG
            DebugLog.write("ô web Gecko: con trỏ của terminal đứng yên ở (\(Int(rect.origin.x.rounded())),\(Int(rect.origin.y.rounded())),\(Int(rect.size.height.rounded())))")
            #endif
        }
    }

    /// Bộ gõ sắp rời ô / bị yêu cầu chốt mà chữ cái của lần dò còn đang soạn: chốt đúng chữ ấy (trình duyệt đã tự chốt nó thì
    /// thôi). Mọi thứ đã biết về ô bỏ hết: focus sắp sang ô khác.
    private func abandonGeckoMarker(_ sender: Any!) {
        adapter.geckoEpoch &+= 1
        #if DEBUG
        if let own = labOwn {
            labOwn = nil
            // Số lẻ: bộ gõ tự chốt đúng ký tự đang soạn; số chẵn: để nguyên cho trình duyệt tự chốt.
            let explicit = (own.unicodeScalars.first?.value ?? 0) % 2 == 1
            if explicit, let client = sender as? Client { client.insertText(own, replacementRange: notFound) }
            DebugLog.write("đo own \(own): bị yêu cầu chốt / rời ô lúc còn đang soạn — \(explicit ? "bộ gõ chốt" : "để trình duyệt tự chốt")")
        }
        #endif
        if adapter.gecko.probing, let client = sender as? Client {
            adapter.commitGeckoOwn(client)
            DebugLog.event("ô web Gecko: rời ô / bị yêu cầu chốt lúc chữ cái của lần dò còn đang soạn — chốt nó")
        }
        adapter.geckoOwn = nil
        adapter.geckoPlacePending = false
        adapter.geckoEagerRect = nil
        adapter.gecko.abandoned()
    }

    // MARK: - Đường phím (winit + quyền gửi phím)

    /// Ứng dụng winit không phải terminal, người dùng đã cấp quyền gửi phím và không tắt đường phím.
    /// Chỉ ở view của winit: trang đăng nhập WKWebView trong cửa sổ của nó gõ như mọi ô web khác (`viewProfile`).
    private func keyRouteWanted(_ client: Client) -> Bool {
        let settings = Settings.shared
        guard settings.winitKeys, !Settings.knownTerminals.contains(bundleID), settings.terminalStyle(for: bundleID) == nil,
              !settings.useMarked(for: bundleID), viewProfile(client).winit else { return false }
        return KeyPoster.shared.available
    }

    /// Một phím của lần sửa vừa quay lại bộ gõ (ứng dụng vừa lấy nó khỏi hàng đợi).
    private func noteOwnKeyArrived() {
        guard var edit = keyEdit else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if edit.first == nil { edit.first = now }
        // (Khoảng có một phím của người dùng xen giữa — `last` đã bị xoá — không tính: thời gian đó là của phím ấy.)
        if let last = edit.last {
            edit.maxGap = max(edit.maxGap, now - last)
            edit.minGap = min(edit.minGap, now - last)
        }
        edit.last = now
        keyEdit = edit
    }

    /// Phím cuối của lần sửa đã tới: ghi số đo; phím tới muộn thì lần sau nán lâu hơn.
    private func finishKeyEdit() {
        guard let edit = keyEdit, let first = edit.first else { return }
        keyEdit = nil
        let wait = first - edit.returned
        // Loạt phím tới rời rạc: lần sau nán lâu hơn trước khi trả lời ứng dụng, cho cả loạt kịp vào hàng đợi của nó.
        let late = edit.maxGap > Self.keyLate
        if edit.minGap.isFinite { Self.keyStep += (min(edit.minGap, 0.005) - Self.keyStep) * 0.2 }
        if late, Self.keySettle < 6_000 {
            Self.keySettle = min(6_000, max(Self.keySettle, Settings.shared.keySettleMicros) * 2)
        }
        DebugLog.event("đường phím: lần sửa tới sau \(String(format: "%.1f", wait * 1000)) ms, hở \(String(format: "%.1f", edit.maxGap * 1000)) ms\(late ? " — RỜI, có thể đã nháy" : ""), nán \(max(Self.keySettle, Settings.shared.keySettleMicros)) µs, nấc \(KeyPoster.shared.tap.rawValue)")
    }

    private func leaveKeyRoute() {
        keyFlush?.cancel()
        keyFlush = nil
        carriedGap = .none
        keyEdit = nil
        guard keyRoute else { return }
        keyRoute = false
        keyField.reset()
    }

    /// Phím ở ô winit trên đường phím. Phím của người dùng LUÔN đi nguyên văn tới ứng dụng (winit chuyển mọi phím bộ gõ không
    /// soạn cho ứng dụng, bộ gõ không nuốt được); phiên gõ chạy như ở terminal không đọc được màn hình và ghi đích vào
    /// `keyField`, rồi bộ gõ gửi phần còn thiếu: ⌫ cho phím vừa đi nguyên văn cùng phần chữ khác, và một ⌫ mang chữ mới.
    private func handleKeyRoute(_ event: NSEvent, _ client: Client, key: Key, flags: NSEvent.ModifierFlags,
                                gap observed: KeyGap) -> Bool {
        var gap = observed
        var gapReason = KeyWatch.shared.lastReason
        if carriedGap.drops, !gap.drops {
            gap = carriedGap
            gapReason = carriedReason
        }
        carriedGap = .none
        keyEdit?.last = nil             // phím của người dùng xen giữa một lần sửa: khoảng này không phải khoảng hở của loạt phím
        keyFlush?.cancel()
        keyFlush = nil
        defer {
            if AppToolkit.asciiWordApps.contains(bundleID) {
                if keyField.ideal.isEmpty {
                    LiveInput.shared.capTerminal(to: 5)
                } else {
                    LiveInput.shared.keepTerminal(for: Self.keyDraftWatch)
                }
            }
        }
        if !keyRoute {
            // Vừa vào đường phím: từ đang soạn kiểu cũ (nếu có) được chốt như cũ.
            if session.composing {
                adapter.client = client
                session.commit(adapter)
                adapter.client = nil
            } else {
                session.reset()
            }
            idleCommit?.cancel()
            idleCommit = nil
            keyField.reset()
            keyRoute = true
            winitRoute = false
            webRoute = false
            helperRoute = false
            directRoute = false
            session.cursorReliable = false
            session.singleEditPerKey = false
            DebugLog.event("đường phím: bật (\(bundleID))")
        }
        if keyField.expired() {
            DebugLog.event("đường phím: phím đã gửi không tới, bỏ từ đang gõ (\(bundleID))")
            KeyPoster.shared.demote()
            session.reset()
            keyField.reset()
        } else if gap.drops {
            // Con trỏ có thể đã ở chỗ khác; phiên gõ tự bỏ từ khi thấy `gap`. Còn phím đã gửi trên đường thì để chúng tới trọn
            // vẹn rồi mới bỏ theo dõi (`KeyField.forget`).
            if !keyField.ideal.isEmpty || keyField.inFlight {
                DebugLog.event("đường phím: bỏ phần chữ đang theo dõi — \(gapReason.isEmpty ? "\(gap)" : gapReason)\(keyField.inFlight ? "; còn phím đã gửi trên đường, chờ chúng tới hết" : "") (\(bundleID))")
            }
            keyField.forget()
        }
        let lag = ProcessInfo.processInfo.systemUptime - event.timestamp
        let slow = lag > Self.keyLagLimit && lag < 5     // thời điểm của phím không dùng được (âm / quá xa): coi như không chậm
        // ⏎ ngay sau một từ phải sửa khi hết từ (từ không phải tiếng Việt được trả lại phím đã gõ): sửa TRƯỚC ⏎ — ⏎ đi trước
        // thì ứng dụng gửi tin với từ chưa sửa. Bộ gõ giữ ⏎ lại (`keyHold`), rồi gửi ⌫ + lần sửa + ⏎. Lúc ứng dụng đang
        // chậm / còn phím trên đường thì không: ⏎ đi thẳng như mọi phím.
        let isReturn = (event.keyCode == 36 || event.keyCode == 76) && flags.isEmpty
        let fixWithReturn = isReturn && !slow && !keyField.inFlight && !KeyPoster.shared.waiting
        let handled = session.handle(key, keyField, options: Settings.shared.options, forceMarked: false,
                                     terminal: .inlineBare, gap: gap, legacy: fixWithReturn ? "\r" : nil)
        if fixWithReturn, handled, keyField.dropTrailingReturn() {
            adapter.client = client
            adapter.setMarkedText(Self.keyHold)
            adapter.insertText(Self.keyHold)
            adapter.client = nil
            keyField.swallowedKey(.unknown, handled: true, placeholder: Self.keyHold)
            keyReplay = CGKeyCode(event.keyCode)
            postKeyEdit(settle: true)
            if keyReplay != nil {
                // Không có gì phải sửa (không thể xảy ra: dấu cách vừa chốt luôn phải xoá) — vẫn phải trả ⏎.
                keyReplay = nil
                DebugLog.event("đường phím: ⏎ giữ lại mà không gửi được lần sửa (\(bundleID))")
            }
            DebugLog.event("phím \(Self.keyClass(event, flags)) \(bundleID) [đường phím]: giữ ⏎, sửa từ rồi gửi lại ⏎")
            return true
        }
        // ⌥⌫ ở ứng dụng mà luật "một từ" chỉ tính chữ ASCII (`AppToolkit.asciiWordApps`): để phím đi thẳng thì từ có dấu chỉ
        // bị xoá phần đuôi không dấu ("đẳng" còn "đẳ"). Bộ gõ biết chữ trước con trỏ (`keyField`) nên tự xoá cả từ: giữ phím
        // lại như mọi phím phải sửa chữ, rồi gửi đủ số phím ⌫ thường. (Phím ⌫ bộ gõ gửi không mang cờ ⌥ — `KeyPoster` — và
        // winit lấy trạng thái phím bổ trợ theo từng sự kiện, nên ứng dụng xoá từng ký tự dù người dùng còn giữ ⌥.) Từ không
        // dấu thì ứng dụng tự xoá như trước, bộ gõ chỉ ghi lại phần nó xoá. Không biết chữ trước con trỏ (vừa click, vừa
        // dời con trỏ), hay ứng dụng đang chậm: phím đi thẳng như trước.
        // Đã đủ số lần sửa cùng trên đường (`keyStackLimit`), hay đang chờ bỏ theo dõi: không giữ phím, không gửi thêm lần sửa
        // nào cho tới khi các phím đã gửi tới hết — phím đi thẳng vào ô (xem `keyFlightsLanded`).
        let behind = slow || keyField.flightCount >= Self.keyStackLimit || keyField.forgetPending
        let wordDelete = !handled && event.keyCode == 51 && flags == [.option] && AppToolkit.asciiWordApps.contains(bundleID)
            ? keyField.wordDelete() : nil
        // (⌥⌫ không theo giới hạn chồng lần sửa: để nó đi thẳng lúc còn phím trên đường là ứng dụng xoá theo luật của nó trên
        // chữ còn sửa dở, rồi các phím đã gửi tới sau xoá tiếp vào phần chữ không còn biết.)
        if !slow, !keyField.forgetPending, case let .own(count)? = wordDelete {
            adapter.client = client
            adapter.setMarkedText(Self.keyHold)
            adapter.insertText(Self.keyHold)
            adapter.client = nil
            keyField.swallowedKey(.delete(count), handled: false, placeholder: Self.keyHold)
            let plan = keyField.plan()
            postKeyEdit(settle: true)
            #if DEBUG
            DebugLog.write("phím \(event.keyCode) ⌥⌫ \(bundleID) [đường phím]: giữ ⌥⌫, xoá từ \(count) ký tự (gửi xoá \(plan?.deletes ?? 0) + \(plan?.text.unicodeScalars.count ?? 0) chữ), trễ \(String(format: "%.1f", lag * 1000)) ms, sổ \(gap), đích \(String(String.UnicodeScalarView(keyField.ideal)).debugDescription)")
            #else
            DebugLog.event("phím \(Self.keyClass(event, flags)) \(bundleID) [đường phím]: giữ ⌥⌫, xoá từ \(count) ký tự, trễ \(Int(lag * 1000)) ms")
            #endif
            return true
        }
        let effect: KeyField.RawEffect
        if case let .app(count)? = wordDelete {
            effect = .delete(count)             // ứng dụng tự xoá đúng phần này
        } else if !flags.isDisjoint(with: [.command, .control]) {
            effect = .unknown
        } else if event.keyCode == 51 {
            effect = flags.contains(.option) ? .unknown : .backspace
        } else if event.keyCode == 123 || event.keyCode == 124, flags.isEmpty {
            effect = event.keyCode == 123 ? .left : .right
        } else if let chars = event.characters, !chars.isEmpty, chars.unicodeScalars.allSatisfy({
            $0.value >= 0x20 && $0.value != 0x7f && !(0xF700...0xF8FF).contains($0.value)
        }) {
            effect = .text(chars)
        } else {
            effect = .unknown
        }
        // Phím này phải kèm một lần sửa (phím dấu, trả lại từ…): bộ gõ GIỮ phím lại — chốt một ký tự không hiện gì thay cho
        // nó — rồi gửi lần sửa. Ứng dụng luôn vẽ một khung hình ngay sau phím của người dùng, trước khi lấy các phím bộ gõ
        // gửi ra khỏi hàng đợi (winit vẽ lại mỗi lần vòng lặp sự kiện sắp chờ): phím đi nguyên văn thì khung hình đó hiện
        // "viêt5" rồi mới thành "việt" — chữ giật ở mọi phím dấu (bản 1.15). Giữ phím lại thì khung hình đó y như trước khi
        // gõ, khung kế tiếp là chữ đã sửa xong.
        if !behind, !keyField.rawSuffices(effect, handled: handled) {
            adapter.client = client
            adapter.setMarkedText(Self.keyHold)
            adapter.insertText(Self.keyHold)
            adapter.client = nil
            keyField.swallowedKey(effect, handled: handled, placeholder: Self.keyHold)
            let plan = keyField.plan()
            postKeyEdit(settle: true)
            #if DEBUG
            DebugLog.write("phím \(event.keyCode) '\(event.characters ?? "")' \(bundleID) [đường phím]: giữ phím, sửa xoá \(plan?.deletes ?? 0) + \(plan?.text.unicodeScalars.count ?? 0) chữ, trễ \(String(format: "%.1f", lag * 1000)) ms, sổ \(gap), đích \(String(String.UnicodeScalarView(keyField.ideal)).debugDescription)")
            #else
            DebugLog.event("phím \(Self.keyClass(event, flags)) \(bundleID) [đường phím]: giữ phím, sửa xoá \(plan?.deletes ?? 0) + \(plan?.text.unicodeScalars.count ?? 0) chữ, trễ \(Int(lag * 1000)) ms")
            #endif
            return true
        }
        keyField.userKey(effect, handled: handled)
        var action = "đi thẳng"
        if let plan = keyField.plan() {
            if keyField.inFlight {
                // Lần sửa cho phím này gửi khi các phím đã gửi tới hết (`keyFlightsLanded`): gửi ngay là chồng thêm lên chúng.
                action = "đi thẳng, sửa xoá \(plan.deletes) + \(plan.text.unicodeScalars.count) chữ chờ phím đã gửi tới hết"
            } else if slow {
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.keyRoute else { return }
                    self.keyFlush = nil
                    guard !self.keyField.inFlight else { return }       // `keyFlightsLanded` sẽ gửi
                    self.postKeyEdit(settle: false)
                }
                keyFlush = item
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.keyFlushAfter, execute: item)
                action = "đi thẳng, sửa xoá \(plan.deletes) + \(plan.text.unicodeScalars.count) chữ hoãn (ứng dụng chậm)"
            } else {
                postKeyEdit(settle: true)
                action = "đi thẳng, sửa xoá \(plan.deletes) + \(plan.text.unicodeScalars.count) chữ"
            }
        } else if keyField.settle() {
            #if DEBUG
            DebugLog.write("đường phím: ô đã đúng đích, bỏ theo dõi \(bundleID)")
            #endif
        }
        #if DEBUG
        DebugLog.write("phím \(event.keyCode) '\(event.characters ?? "")' \(bundleID) [đường phím]: \(action), trễ \(String(format: "%.1f", lag * 1000)) ms, sổ \(gap), đích \(String(String.UnicodeScalarView(keyField.ideal)).debugDescription)")
        #else
        DebugLog.event("phím \(Self.keyClass(event, flags)) \(bundleID) [đường phím]: \(action), trễ \(Int(lag * 1000)) ms")
        #endif
        return false
    }

    /// Phím cuối của các lần sửa đã gửi vừa tới (đang trong keyDown của chính phím đó). Ô chưa đúng đích — có phím của người
    /// dùng đi thẳng vào ô trong lúc chờ — thì gửi một lần sửa cho tất cả; đã đúng thì bỏ theo dõi nếu đang chờ bỏ.
    private func keyFlightsLanded() {
        guard keyRoute else { return }
        if keyField.plan() != nil {
            keyFlush?.cancel()
            keyFlush = nil
            postKeyEdit(settle: true)
        } else if keyField.settle() {
            #if DEBUG
            DebugLog.write("đường phím: các phím đã gửi tới hết, bỏ theo dõi \(bundleID)")
            #endif
        }
    }

    /// Gửi lần sửa còn thiếu. `settle`: đang trong keyDown của ứng dụng (ứng dụng chờ bộ gõ trả lời) — nán lại một chút cho
    /// các phím vừa gửi vào tới hàng đợi của ứng dụng trước khi nó chạy tiếp: nó xử lý phím vừa gõ và cả lần sửa trong một
    /// lượt, không vẽ khung hình nào ở giữa (không thấy phím nguyên văn nháy lên).
    private func postKeyEdit(settle: Bool) {
        let wanted = keyField.plan() != nil
        guard let batch = keyField.reconcile() else {
            if wanted {
                DebugLog.event("đường phím: không gửi được phím, bỏ từ đang gõ (\(bundleID))")
                session.reset()
            }
            return
        }
        #if DEBUG
        DebugLog.write("đường phím: gửi ⌫×\(batch.backspaces) (xoá \(batch.deletes), chốt \(batch.text.debugDescription))\(settle ? "" : " (hoãn)") \(bundleID)")
        #endif
        if settle {
            usleep(max(Self.keySettle, Settings.shared.keySettleMicros))
            // (Lần sửa trước chưa tới hết thì giữ số đo của nó.)
            if keyEdit == nil {
                let now = ProcessInfo.processInfo.systemUptime
                keyEdit = (returned: now, first: nil, last: nil, maxGap: 0, minGap: .infinity)
            }
        }
    }

    /// IME Lab: giữ bằng chứng "ô không giữ chữ" qua phím tắt ⌘ / click / chuột dời — để đo riêng lớp "hỏi trang trước lần sửa
    /// đầu của từ" khi bằng chứng cũ còn nguyên (focus sang ô khác mà bộ gõ không biết).
    private var labKeepsProof: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "labKeepProof")
        #else
        return false
        #endif
    }

    /// Một phím vừa tới ô của ứng dụng có lớp nhận chữ riêng cho terminal (Orca), trước khi xử lý: cho bộ theo dõi
    /// (`ForwardingTerminalWatch`) xem bộ đệm; rồi nếu focus có thể đã sang ô khác từ phím trước — click / phím bộ gõ không
    /// thấy (`unseen`), hay con trỏ chuột đã dời chỗ (muốn click sang ô khác thì phải đưa chuột tới đó; bộ đếm click của
    /// macOS 27 chỉ công bố mỗi 0,5 s, cú chạm trackpad ngay trước phím này có thể chưa thấy) — thì bằng chứng cũ hết hiệu lực.
    private func beginForwardingKey(_ event: NSEvent, unseen: Bool) {
        if let head = adapter.cacheHead() {
            // (Lúc phím được bấm, không phải lúc nó tới bộ gõ: phím bấm trong lúc ứng dụng treo tới sau cả những rào xong
            // sau đó — xem `ForwardingTerminalWatch.barrierMargin`.)
            adapter.forwarding.keyBegan(caret: head.caret, text: head.text, now: event.timestamp)
        }
        let pointer = NSEvent.mouseLocation
        let moved = adapter.pointerAtLastKey.map { hypot($0.x - pointer.x, $0.y - pointer.y) > 8 } ?? false
        adapter.pointerAtLastKey = pointer
        if (unseen || moved), !labKeepsProof {
            adapter.forwarding.focusMayHaveMoved()
            // Phiên gõ cũng thôi dựa vào câu trả lời "ô thường" của mấy phím trước (gõ liền tay thì nó không hỏi lại).
            session.recheckWebTerminal()
        }
    }

    /// Phím vừa xử lý xong: ghi cho bộ theo dõi thứ nó đưa vào ô — chuỗi bộ gõ đưa (`given`), hay ký tự của phím đi thẳng.
    /// "Nguyên văn": đúng một ký tự thường của chính phím đó. Phím tắt có ⌘ (mở ô khác, đổi khung…): focus có thể đã đổi.
    /// `sessionSettles`: phiên gõ tự đặt rào đồng bộ sau phím này (từ đang gõ chưa biết ô là gì).
    private func noteForwardingKey(_ event: NSEvent, flags: NSEvent.ModifierFlags, given: String, handled: Bool,
                                   sessionSettles: Bool) {
        var typed: String?
        if flags.isDisjoint(with: [.command, .control, .option]), let chars = event.characters, chars.count == 1,
           let v = chars.unicodeScalars.first?.value, v >= 0x20, v != 0x7f, !(0xF700...0xF8FF).contains(v) {
            typed = chars
        }
        if !given.isEmpty {
            adapter.forwarding.keyEnded(chunk: given, raw: given == typed)
        } else {
            adapter.forwarding.keyEnded(chunk: handled ? nil : typed, raw: true)
        }
        if flags.contains(.command), !labKeepsProof {
            adapter.forwarding.focusMayHaveMoved()
            session.recheckWebTerminal()
        }
        // Chưa có kết luận về ô (hay kết luận không khớp bộ đệm): đặt rào sau thứ vừa đưa vào.
        if !given.isEmpty || (!handled && typed != nil), !sessionSettles,
           let head = adapter.cacheHead(), adapter.forwarding.wantsBarrier(caret: head.caret, text: head.text) {
            adapter.scheduleWatchBarrier()
        }
    }

    #if DEBUG
    /// Lượt đo `labProbe` = "own": ký tự bộ gõ đang soạn hộ phím (`runOwnCharProbe`), nil nếu không có gì đang soạn.
    private var labOwn: String?
    /// Lượt đo của IME Lab: bộ đệm của ô lúc này — vùng chọn, vùng đang soạn, chữ đầu bộ đệm (InputMethodKit không trả lời
    /// vùng dài hơn chữ đang có, nên hỏi ngắn dần).
    private func labSnap(_ label: String, start: Double) {
        guard let c = adapter.client else { return }
        let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
        let sel = c.selectedRange(), marked = c.markedRange()
        var text = "nil"
        for n in [32, 16, 8, 6, 5, 4, 3, 2, 1] {
            if let str = c.attributedSubstring(from: NSRange(location: 0, length: n))?.string {
                text = str.debugDescription
                break
            }
        }
        DebugLog.write(String(format: "đo +%.1f ms [%@]: sel=%@ marked=%@ đầu bộ đệm=%@", ms, label, NSStringFromRange(sel),
                              NSStringFromRange(marked), text))
    }

    /// Lượt đo của IME Lab (`labProbe` = "digits"): mỗi phím số chạy một thí nghiệm với ô web đang gõ và ghi bộ đệm ở các
    /// mốc sau đó. Trang thử ghi lại mọi sự kiện nó nhận (`?ev=1`).
    private func runLabProbe(_ digit: Character, client: Client) {
        let start = ProcessInfo.processInfo.systemUptime
        let chunk = "Q\u{7f}R"
        let zwsp = "\u{200B}"
        func later(_ delays: [Double], _ label: String) {
            for d in delays { adapter.schedule(after: d) { [weak self] in self?.labSnap("\(digit): \(label)", start: start) } }
        }
        func act(after delay: Double, _ label: String, _ work: @escaping (Client) -> Void) {
            adapter.schedule(after: delay) { [weak self] in
                guard let self, let c = self.adapter.client else { return }
                work(c)
                self.labSnap("\(digit): \(label)", start: start)
            }
        }
        labSnap("\(digit): trước", start: start)
        switch digit {
        // Các viên gạch của lần sửa đầu (`Session.webReplace`): chữ "b" ngay trước con trỏ phải thành "É".
        case "1":       // Gecko: ký tự mồi + ký tự xoá, chọn, rồi chữ mới — ba lệnh chèn không soạn gì
            let at = client.selectedRange().location - 1
            client.insertText("x\u{7f}\u{7f}", replacementRange: notFound)
            client.insertText("", replacementRange: NSRange(location: at, length: 4))
            client.insertText("É", replacementRange: notFound)
            later([0, 0.002, 0.01, 0.04, 0.08], "ba lệnh")
        case "2":       // Chromium: hỏi chỗ chèn rồi sửa kiểu terminal
            let caret = client.selectedRange()
            client.setMarkedText(zwsp, selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            DebugLog.write("đo 2: con trỏ \(caret), chỗ chèn \(client.markedRange())")
            client.insertText("x\u{7f}\u{7f}É", replacementRange: notFound)
            later([0, 0.002, 0.01, 0.04, 0.08], "hỏi chỗ chèn + chuỗi terminal")
        case "3":       // hỏi chỗ chèn rồi bỏ, không sửa gì
            let caret = client.selectedRange()
            client.setMarkedText(zwsp, selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            let next = client.markedRange()
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            DebugLog.write("đo 3: con trỏ \(caret), chỗ chèn \(next), sau khi bỏ \(client.selectedRange()) \(client.markedRange())")
            later([0, 0.002, 0.01, 0.04, 0.08], "hỏi chỗ chèn rồi bỏ")
        case "4":       // xoá bằng chuỗi rỗng có vùng thay, trong phím
            client.insertText("", replacementRange: NSRange(location: client.selectedRange().location - 1, length: 1))
            later([0, 0.002, 0.01, 0.04, 0.08], "chuỗi rỗng có vùng thay")
        case "5":       // như trên, ngoài phím
            act(after: 0.02, "chuỗi rỗng có vùng thay, ngoài phím") {
                $0.insertText("", replacementRange: NSRange(location: $0.selectedRange().location - 1, length: 1))
            }
            later([0.03, 0.06, 0.1], "chuỗi rỗng có vùng thay, ngoài phím")
        case "6":       // Chromium: chuỗi terminal trong phím, rồi ngay sau phím thay tất cả bằng chữ mới
            let at = client.selectedRange().location - 1
            client.insertText("x\u{7f}\u{7f}É", replacementRange: notFound)
            act(after: 0, "thay tất cả ngay sau phím") { $0.insertText("É", replacementRange: NSRange(location: at, length: 5)) }
            later([0.002, 0.01, 0.04, 0.08], "chuỗi terminal rồi thay tất cả")
        case "7":       // Gecko, không dùng chuỗi rỗng: chuỗi terminal, rồi hai lần soạn bị bỏ ngay (xoá phần thừa, đặt lại con trỏ)
            let at = client.selectedRange().location - 1
            client.insertText("x\u{7f}\u{7f}É", replacementRange: notFound)
            client.setMarkedText(zwsp, selectionRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: at, length: 4))
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            client.setMarkedText(zwsp, selectionRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: at + 1, length: 0))
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            later([0, 0.002, 0.01, 0.04, 0.08], "chuỗi terminal rồi hai lần soạn bị bỏ")
        case "8":       // Chromium: hỏi chỗ chèn rồi sửa kiểu ô web
            let caret = client.selectedRange()
            client.setMarkedText(zwsp, selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            DebugLog.write("đo 8: con trỏ \(caret), chỗ chèn \(client.markedRange())")
            client.insertText("É", replacementRange: NSRange(location: caret.location - 1, length: 1))
            later([0, 0.002, 0.01, 0.04, 0.08], "hỏi chỗ chèn + thay có vùng")
        case "9":       // Gecko: sau một lần sửa đúng cả hai khả năng, chỗ con trỏ THẬT của ô (không phải chỗ Gecko tự tính) hỏi được không
            let at = client.selectedRange().location - 1
            func rects(_ label: String) {
                let sel = client.selectedRange()
                var out: [String] = []
                for index in [0, -sel.location, -sel.location - 1, -1, 1, -1000, NSNotFound] {
                    var r = NSRect(x: -7, y: -7, width: -7, height: -7)
                    _ = client.attributes(forCharacterIndex: index, lineHeightRectangle: &r)
                    out.append("\(index == NSNotFound ? "NF" : "\(index)"):(\(Int(r.origin.x)),\(Int(r.origin.y)),\(Int(r.width))x\(Int(r.height)))")
                }
                DebugLog.write("đo 9 [\(label)] sel=\(sel.location) đầu ô=\((client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string ?? "nil").debugDescription) \(out.joined(separator: " "))")
            }
            rects("trước")
            client.insertText("x\u{7f}\u{7f}É", replacementRange: notFound)
            client.setMarkedText(zwsp, selectionRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: max(0, at), length: 4))
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            client.setMarkedText(zwsp, selectionRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: max(0, at) + 1, length: 0))
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            for d in [0.004, 0.03, 0.12] { adapter.schedule(after: d) { rects("+\(Int(d * 1000)) ms") } }
        case "0":  // dấu mốc, đọc KHÔNG qua chữ đoán của widget: vùng (S, 2) lúc đang soạn; huỷ rồi đọc tuyệt đối (0, 1)
            // "9": huỷ ngay khi trang báo dấu mốc về (hay sau 400 ms); "0": huỷ sau đúng 12 ms.
            let dwell: Double? = digit == "0" ? 0.012 : nil
            adapter.schedule(after: 0.016) { [weak self] in
                guard let self, let c = self.adapter.client else { return }
                let s = c.selectedRange().location
                let before = [(0, 1), (0, 2), (0, 3)].map { "(\($0.0),\($0.1))=\(Self.labRead(c, $0.0, $0.1))" }
                DebugLog.write("đo \(digit): trước dấu mốc \(Self.labStamp(start)) S=\(s) \(before.joined(separator: " "))")
                c.setMarkedText(zwsp, selectionRange: NSRange(location: 1, length: 0), replacementRange: notFound)
                let placed = ProcessInfo.processInfo.systemUptime
                DebugLog.write("đo \(digit): vừa đặt \(Self.labStamp(start)) sel=\(NSStringFromRange(c.selectedRange())) marked=\(NSStringFromRange(c.markedRange())) \(Self.labMarkerReads(c, s))")
                self.labPollMarker(digit, c, s: s, start: start, placed: placed, dwell: dwell, last: "")
            }
        default:
            break
        }
    }

    /// Lượt đo của IME Lab (`labProbe` = "own"): mỗi phím số được bộ gõ SOẠN (marked text) đúng ký tự của nó rồi chốt lại
    /// sau một lúc — không ký tự lạ nào vào trang. Ghi bộ đệm trước / trong / sau: ô thường giữ ký tự, ô nuốt phím (terminal
    /// vẽ trong trang) nhận nó lúc chốt rồi tự xoá trắng. Chữ số quyết định cách đo:
    /// - 1, 2: soạn đúng 20 ms, KHÔNG hỏi gì trong lúc soạn (thời gian thật như bản phát hành); 5, 6: đúng 40 ms;
    /// - 3, 4: giữ 150 ms, cứ 3 ms hỏi ô của ký tự thứ 1 trong phần soạn (`attributes(forCharacterIndex:)`) — trang báo phần
    ///   soạn về thì ô đó có dời không, sau bao lâu;
    /// - 7, 8: chốt NGAY khi ô đó dời (hay sau 60 ms) — đường "chờ trang nhận rồi mới chốt";
    /// - 9, 0: giữ 400 ms — phím kế tiếp tới lúc còn đang soạn (⏎, ⌫, mũi tên: bộ gõ chốt trong phím rồi để phím đi).
    /// Số lẻ / chẵn: trang đòi chốt giữa chừng thì bộ gõ tự chốt / để trình duyệt tự chốt (`abandonGeckoMarker`).
    private func runOwnCharProbe(_ digit: Character, client: Client) {
        let start = ProcessInfo.processInfo.systemUptime
        let own = String(digit)
        let epoch = adapter.geckoEpoch
        func show(_ r: NSRange) -> String { r.location == NSNotFound ? "-" : "\(r.location)+\(r.length)" }
        func box(_ c: Client, _ index: Int) -> String {
            var r = NSRect.zero
            _ = c.attributes(forCharacterIndex: index, lineHeightRectangle: &r)
            return String(format: "%.0f,%.0f,%.0fx%.0f", r.origin.x, r.origin.y, r.width, r.height)
        }
        // Đầu ô (như `geckoHead`) và hai ô ký tự — bốn vòng đi-về.
        func snap(_ label: String) {
            guard let c = adapter.client else { return }
            let one = c.attributedSubstring(from: NSRange(location: 0, length: 1))?.string
            let two = c.attributedSubstring(from: NSRange(location: 0, length: 2))?.string
            DebugLog.write("đo own \(own) \(Self.labStamp(start)) [\(label)]: sel=\(show(c.selectedRange())) marked=\(show(c.markedRange())) (0,1)=\((one ?? "nil").debugDescription) (0,2)=\((two ?? "nil").debugDescription) ô0=\(box(c, 0)) ô1=\(box(c, 1))")
        }
        func after(_ delays: [Double], _ label: String) {
            for d in delays { adapter.schedule(after: d) { snap(label) } }
        }
        func commit(_ why: String) {
            guard labOwn == own, adapter.geckoEpoch == epoch, let c = adapter.client else { return }
            labOwn = nil
            c.insertText(own, replacementRange: notFound)
            let at = ProcessInfo.processInfo.systemUptime - start
            snap("vừa chốt (\(why))")
            after([0.002, 0.004, 0.007, 0.011, 0.016, 0.024, 0.036, 0.06, 0.1, 0.18], "sau chốt \(Int(at * 1000)) ms")
        }
        snap("trước")
        client.setMarkedText(own, selectionRange: NSRange(location: 1, length: 0), replacementRange: notFound)
        labOwn = own
        let base = box(client, 1)
        DebugLog.write("đo own \(own) \(Self.labStamp(start)) [vừa soạn]: ô0=\(box(client, 0)) ô1=\(base) marked=\(show(client.markedRange()))")
        // Hỏi ô của ký tự thứ 1 cứ `every` giây tới `cap`; `gated`: thấy nó dời là chốt ngay.
        func poll(every: Double, cap: Double, gated: Bool, seen: Bool = false) {
            adapter.schedule(after: every) { [weak self] in
                guard let self, self.labOwn == own, self.adapter.geckoEpoch == epoch, let c = self.adapter.client else { return }
                let now = box(c, 1)
                var seen = seen
                if now != base, !seen {
                    seen = true
                    DebugLog.write("đo own \(own) \(Self.labStamp(start)) [ô1 dời]: \(base) → \(now) ô0=\(box(c, 0))")
                    if gated { commit("ô1 dời"); return }
                }
                if ProcessInfo.processInfo.systemUptime - start >= cap {
                    if !seen { DebugLog.write("đo own \(own) \(Self.labStamp(start)) [ô1 KHÔNG dời tới hết hạn]: \(now)") }
                    commit("hết \(Int(cap * 1000)) ms")
                    return
                }
                poll(every: every, cap: cap, gated: gated, seen: seen)
            }
        }
        switch digit {
        case "3", "4": poll(every: 0.003, cap: 0.150, gated: false)
        case "7", "8": poll(every: 0.003, cap: 0.060, gated: true)
        case "9", "0": poll(every: 0.010, cap: 0.400, gated: false)
        default:
            let dwell = digit == "5" || digit == "6" ? 0.040 : 0.020
            adapter.schedule(after: dwell) { commit("đúng \(Int(dwell * 1000)) ms") }
        }
    }

    private static func labStamp(_ start: Double) -> String {
        String(format: "+%.2f ms", (ProcessInfo.processInfo.systemUptime - start) * 1000)
    }

    private static func labRead(_ c: Client, _ location: Int, _ length: Int) -> String {
        c.attributedSubstring(from: NSRange(location: location, length: length))?.string.debugDescription ?? "nil"
    }

    /// Các vùng quanh dấu mốc đặt ở `s`: (s, 1) nằm trọn trong phần đang soạn (widget trả lời bằng chữ nó tự nhớ); các vùng
    /// khác đi tới bộ đệm của trang, tính từ chỗ phần đang soạn THẬT SỰ nằm trong trang.
    private static func labMarkerReads(_ c: Client, _ s: Int) -> String {
        var asks = [(s, 1), (s, 2), (s, 3)]
        if s > 0 { asks += [(s - 1, 1), (s - 1, 2)] }
        return asks.map { "(\($0.0),\($0.1))=\(labRead(c, $0.0, $0.1))" }.joined(separator: " ")
    }

    private func labPollMarker(_ digit: Character, _ c: Client, s: Int, start: Double, placed: Double, dwell: Double?,
                               last: String) {
        let reads = Self.labMarkerReads(c, s)
        if reads != last { DebugLog.write("đo \(digit): đang soạn \(Self.labStamp(start)) \(reads)") }
        let elapsed = ProcessInfo.processInfo.systemUptime - placed
        let wide = c.attributedSubstring(from: NSRange(location: s, length: 2))?.string
        let reported = wide?.unicodeScalars.first?.value == 0x200B
        guard dwell.map({ elapsed >= $0 }) ?? (reported || elapsed >= 0.4) else {
            adapter.schedule(after: 0.001) { [weak self] in
                self?.labPollMarker(digit, c, s: s, start: start, placed: placed, dwell: dwell, last: reads)
            }
            return
        }
        c.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
        let first = Self.labRead(c, 0, 1)
        let firstAt = Self.labStamp(start)
        let sel = c.selectedRange()
        let selAt = Self.labStamp(start)
        DebugLog.write("đo \(digit): huỷ (\(reported ? "trang đã báo dấu mốc" : "trang CHƯA báo dấu mốc") sau \(Int(elapsed * 1000)) ms) → (0,1)=\(first) \(firstAt), sel=\(NSStringFromRange(sel)) \(selAt), (0,2)=\(Self.labRead(c, 0, 2)) (0,3)=\(Self.labRead(c, 0, 3)) marked=\(NSStringFromRange(c.markedRange())) \(Self.labStamp(start))")
        labPollAfterCancel(digit, c, start: start, until: ProcessInfo.processInfo.systemUptime + 0.25, last: "")
    }

    private func labPollAfterCancel(_ digit: Character, _ c: Client, start: Double, until: Double, last: String) {
        let state = "(0,1)=\(Self.labRead(c, 0, 1)) (0,2)=\(Self.labRead(c, 0, 2)) (0,3)=\(Self.labRead(c, 0, 3)) sel=\(NSStringFromRange(c.selectedRange()))"
        if state != last { DebugLog.write("đo \(digit): sau huỷ \(Self.labStamp(start)) \(state)") }
        guard ProcessInfo.processInfo.systemUptime < until else { return }
        adapter.schedule(after: 0.001) { [weak self] in
            self?.labPollAfterCancel(digit, c, start: start, until: until, last: state)
        }
    }
    #endif

    /// Con trỏ đang ở ô nhận chữ ẩn của một trình soạn tự vẽ chữ (`SwallowedKeysWatch.drawsItself`): ô luôn rỗng, hay chỉ còn trong bộ đệm
    /// của trình duyệt chính chữ vừa đưa (`SelfDrawnField`). Người dùng sang ô tìm kiếm, ô bình luận cùng trang thì thôi. Chỉ đổi cách gõ
    /// giữa hai từ.
    private func inSelfDrawnEditor(_ client: Client) -> Bool {
        let was = adapter.selfDrawn.active
        guard session.betweenWords else { return was }
        let seen = !was && adapter.swallow.drawsItself
        guard was || seen || SelfDrawnEditors.any(bundleID) else { return false }
        let sel = client.selectedRange()
        var before: String?
        var atEnd = false
        if sel.length == 0, (0...256).contains(sel.location) {
            before = sel.location == 0 ? "" : client.attributedSubstring(from: NSRange(location: 0, length: sel.location))?.string
            atEnd = (client.attributedSubstring(from: NSRange(location: sel.location, length: 1))?.string ?? "").isEmpty
        }
        var rect = NSRect.zero
        if before == "", atEnd { _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect) }
        if was {
            if before == "", atEnd { adapter.selfDrawnRect = rect }
            adapter.selfDrawn.look(before: before, atEnd: atEnd)
            // Chữ nằm lại trong ô: chỗ ấy (nếu đang được nhớ) là của một ô thường.
            if !adapter.selfDrawn.active, adapter.selfDrawn.keeps { SelfDrawnEditors.forget(bundleID, adapter.selfDrawnRect) }
        } else if before == "", atEnd, seen || SelfDrawnEditors.knows(bundleID, rect) {
            adapter.selfDrawn.recognized()
            adapter.selfDrawnRect = rect
            if seen { SelfDrawnEditors.note(bundleID, rect) }
        }
        if adapter.selfDrawn.active != was {
            DebugLog.event("ô web: \(was ? "ô này giữ chữ — thôi soạn từng từ" : "trình soạn tự vẽ chữ (ô nhận chữ luôn rỗng) — soạn từng từ")")
        }
        return adapter.selfDrawn.active
    }

    private static func caretRect(_ client: Client) -> NSRect? {
        let sel = client.selectedRange()
        guard sel.location != NSNotFound else { return nil }
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: sel.location, lineHeightRectangle: &rect)
        return rect.size.height > 0 ? rect : nil
    }

    /// Một phím vừa tới ô web của trình duyệt đang được theo dõi (`ClientAdapter.swallowWatching`), trước khi xử lý: cho bộ
    /// theo dõi xem bộ đệm. Ô thường mà con trỏ đã ở xa đầu văn bản thì chỉ tốn một lần hỏi con trỏ; còn trong
    /// `SwallowedKeysWatch.window` thì thêm một lần đọc chữ trước con trỏ (xem cách đọc ở `SwallowedKeysWatch`). Click / phím
    /// bộ gõ không thấy, chuột dời chỗ: bỏ những gì đã ghi (như `beginForwardingKey`).
    private func beginSwallowKey(_ event: NSEvent, unseen: Bool) {
        let pointer = NSEvent.mouseLocation
        let moved = adapter.pointerAtLastKey.map { hypot($0.x - pointer.x, $0.y - pointer.y) > 8 } ?? false
        adapter.pointerAtLastKey = pointer
        if unseen || moved {
            adapter.stepsRestart(settled: adapter.swallowLastKeyAt == nil || (adapter.swallow.barrierAge(at: event.timestamp) ?? 0) >= 0.25)
            adapter.swallow.focusMayHaveMoved()
            adapter.coverForgotten()
            adapter.swallowCaretFollows = false
            adapter.echo = CaretEcho()
            adapter.forgetForgotten()
        }
        guard let client = adapter.client else { return }
        adapter.swallowLate = false
        if adapter.swallow.skips(now: event.timestamp) {
            // Ô đã cho thấy nó giữ chữ: không hỏi trình duyệt câu nào nữa.
            adapter.swallowUnmoved = false
            adapter.swallowStill = false
            adapter.swallowPlaceAtLastKey = nil
            adapter.swallowPlaceBefore = nil
            adapter.swallowCaretFollows = false
            adapter.swallowCaretHidden = false
            adapter.swallowCaretAtLastKey = nil
            adapter.swallowLastKeyAt = event.timestamp
            // (Chỉ khi còn phải biết chữ đang gõ nằm ở đâu: trình duyệt trả lời ngay từ lần báo cuối của trang. Và mỗi giây một lần: chỗ này là một ô giữ chữ.)
            let learns = adapter.swallow.wantsEcho && adapter.swallow.keepsText && event.timestamp - adapter.plainNotedAt > 1
            adapter.beginPlace = adapter.swallow.wantsEcho && (session.webAwaitsPlace || learns) ? adapter.webCaretRect : nil
            if learns, let place = adapter.beginPlace, !ClientAdapter.noCaret(place) {
                adapter.plainNotedAt = event.timestamp
                LateChats.notePlain(bundleID, place)
                (adapter.swallow.likePlain, adapter.swallow.wasBox) = (true, true)
            }
            return
        }
        if adapter.swallow.awaitsCaret { adapter.swallow.caretFollows = adapter.caretFollows(adapter.webCaretRect) }
        let answered = client.selectedRange(), sel = adapter.cachedSelection(client)
        let caret = sel.location != NSNotFound && sel.length == 0 ? sel.location : nil
        let firstLook = adapter.swallowLastKeyAt == nil
        #if DEBUG
        var reads: [String] = []
        #else
        let reads: [String] = []
        #endif
        adapter.noteReleasedCaret()
        // (Lúc phím được bấm, không phải lúc nó tới bộ gõ — xem `ForwardingTerminalWatch.barrierMargin`.)
        // Rào xong sau phím trước bao lâu rồi (hỏi trước `keyBegan`; tính tới lúc phím này được bấm).
        let barrierAge = adapter.swallow.barrierAge(at: event.timestamp)
        let hidden = adapter.swallowCaretHidden, late = adapter.answersSlowly
        adapter.onCopy(\.swallow) { watch in
            (watch.hidesCaret, watch.pageLate) = (hidden, late)
            watch.keyBegan(caret: caret, now: event.timestamp) { location, length in
                let text = adapter.cachedText(client, location, length)
                #if DEBUG
                reads.append("\(location)+\(length)=\(text.map { $0.debugDescription } ?? "nil")")
                #endif
                return text
            }
        }
        // Chỗ con trỏ trên màn hình: chỉ đọc khi con trỏ bộ đệm còn gần đầu văn bản (ô nuốt phím không bao giờ ra xa hơn).
        var screen: NSRect?
        if let caret, adapter.swallow.near(caret) {
            var rect = NSRect.zero          // (hỏi đúng chỗ trình duyệt vừa trả lời: hỏi chỗ khác là một câu hỏi tới trang)
            _ = client.attributes(forCharacterIndex: answered.location, lineHeightRectangle: &rect)
            let finite = [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height].allSatisfy { $0.isFinite && abs($0) < 1e7 }
            if finite, rect.origin != .zero || rect.size != .zero { screen = rect }
        }
        if adapter.swallow.wantsEcho, let screen, !ClientAdapter.noCaret(screen) {
            if adapter.swallow.keepsText { LateChats.notePlain(bundleID, screen) } else if adapter.swallow.echoed { LateChats.noteTerminal(bundleID, screen) }
            (adapter.swallow.likePlain, adapter.swallow.wasBox) = (LateChats.doubtful(bundleID, screen), LateChats.wasBox(bundleID, screen))
        }
        if firstLook {
            (adapter.swallowFirstPlace, adapter.docsPlaceNoted) = (screen, false)
            let known = screen.flatMap { XtermCarets.at(bundleID, $0) }
            adapter.cameBack = known != nil
            if known == true { adapter.swallow.backAtXterm() }
        }
        noteDocsPlace()
        let settledLongAgo = (barrierAge ?? -1) >= ClientAdapter.swallowCaretSettleTime
        adapter.swallowUnmoved = adapter.swallow.plausible && !adapter.swallow.swallowed && settledLongAgo
            && screen != nil && screen == adapter.swallowCaretAtLastKey
        // (Trang vẽ lại ở khung hình kế tiếp: hơn một nhịp 60 Hz là đủ để biết con trỏ có dời theo chữ ấy không.)
        let unmoved = screen != nil && screen == adapter.swallowPlaceAtLastKey
        adapter.swallowStill = (barrierAge ?? -1) >= 0.02 && unmoved
        let echoed = adapter.echo.current           // (ở đầu phím trước)
        adapter.echo.keyBegan(at: ClientAdapter.echoPlace(screen), age: barrierAge, idle: adapter.swallowLastKeyAt.map { event.timestamp - $0 } ?? .infinity, cell: adapter.swallowCell)
        if adapter.swallow.plausible, let screen, let old = adapter.swallowPlaceAtLastKey, old.height == screen.height,
           abs(old.origin.y - screen.origin.y) < 1, screen.origin.x - old.origin.x >= 2,
           // (Chỗ đọc ở đầu phím trước còn là của dòng trước — trang đang đứng hình lúc ⏎ — thì nó dời vì sang dòng mới: fx.sh, "ls" ⏎ "D9i" từng ra "DĐi".)
           echoed || screen.origin.x - old.origin.x <= screen.height * 1.2 {
            adapter.swallowCaretFollows = true
            if adapter.swallowTypedOne, echoed, adapter.swallowPlaceFresh, (barrierAge ?? -1) >= 0.02 { adapter.swallowCell = Double(screen.origin.x - old.origin.x) }
        }
        adapter.swallowPlaceFresh = (barrierAge ?? -1) >= 0.02 || adapter.swallowPlaceAtLastKey == nil
        adapter.swallowPlaceBefore = adapter.swallowPlaceAtLastKey
        adapter.swallowPlaceAtLastKey = screen
        adapter.beginPlace = screen
        let fresh = settledLongAgo
            || adapter.swallowLastKeyAt.map { event.timestamp - $0 >= ClientAdapter.swallowCaretIdle } ?? true
        // (Trang vừa trả lời xong mà chưa kịp vẽ lại thì cũng chưa biết gì hơn.)
        adapter.swallowLate = adapter.swallow.plausible && (barrierAge.map { $0 < 0.02 && unmoved }
            ?? adapter.swallowLastKeyAt.map { event.timestamp - $0 >= ClientAdapter.swallowLateAfter } ?? false)
        // (Con trỏ đã dời từ phím trước thì là con trỏ thật của một ô chữ nhỏ.)
        adapter.swallowCaretHidden = !adapter.swallow.keepsText && screen.map(ClientAdapter.noCaret) ?? false
            && (adapter.swallowCaretAtLastKey == nil || adapter.swallowCaretAtLastKey == screen)
        adapter.swallowCaretAtLastKey = fresh ? screen : nil
        adapter.swallowLastKeyAt = event.timestamp
        DebugLog.write("ô web (nuốt phím): con trỏ bộ đệm \(caret.map(String.init) ?? "-"), đọc \(reads.joined(separator: " ")), trông như nuốt phím: \(adapter.swallow.plausible)\(adapter.swallow.placeholder ? " (Google Docs)" : ""), bằng chứng: \(adapter.swallow.swallowed), con trỏ màn hình \(screen.map { "(\(Int($0.origin.x)),\(Int($0.origin.y)))" } ?? "-")\(adapter.swallowUnmoved ? " đứng yên" : "")\(adapter.swallowCaretHidden ? " (không có trên màn hình)" : "")\(adapter.swallow.keepsSome ? ", kiểu xterm.js" : ""), rào xong \(barrierAge.map { "\(Int($0 * 1000)) ms trước" } ?? "chưa")")
    }

    /// Phím vừa xử lý xong ở ô web đang được theo dõi: ghi thứ nó đưa vào ô theo cách Chromium có chèn chữ đoán — chuỗi bộ
    /// gõ chèn không kèm vùng thay (`given`), rồi ký tự của phím nếu nó đi thẳng, kể cả khi cùng phím đó còn có một lần thay có vùng
    /// (hết từ: thay chữ của từ, dấu cách đi thẳng). Lần thay có vùng, phím không ra chữ: không gì — và trừ ⏎ / ⌫
    /// không kèm phím bổ trợ (ở terminal chúng không đưa focus đi đâu) hay lần thay của chính bộ gõ, những gì đã ghi bị bỏ.
    /// Phím tắt ⌘: focus có thể đã đổi.
    private func noteSwallowKey(_ event: NSEvent, flags: NSEvent.ModifierFlags, given: String, handled: Bool, unseen: Bool) {
        adapter.inSwallowKey = false
        let plain = flags.isDisjoint(with: [.command, .control, .option])
        let typed = Self.typedCharacter(event, flags)
        let text = given + (handled ? "" : typed ?? "")
        let inserted = text.isEmpty ? nil : text
        // (Kể cả ký tự của chính phím đi thẳng cùng chữ bộ gõ vừa thôi giữ: "x" + "i" — trình duyệt gửi chúng thành một chuỗi, "exit" từng ra "ext xi".)
        if text.utf16.count > 1 { adapter.chunkSent(text) }
        adapter.typedWhileForgotten(text, span: (handled ? nil : typed)?.utf16.count ?? adapter.plainParts.last?.utf16.count ?? 1)
        let enter = event.keyCode == 36 || event.keyCode == 76
        let keepsFocus = plain && (enter || event.keyCode == 51)        // ⏎, ⏎ số, ⌫
        // (Phím ra chữ bộ gõ giữ lại mà chưa gửi gì — lần sửa chờ trang báo — không đưa focus đi đâu, như lần thay của chính bộ gõ.)
        // (← → cũng vậy: terminal chỉ dời con trỏ của nó, ô nhập ẩn không đổi gì; ô giữ chữ thì trang báo con trỏ mới.)
        let moved = plain && !handled && !flags.contains(.shift) && (event.keyCode == 123 || event.keyCode == 124)
        let ours = adapter.replacedInKey || (handled && typed != nil) || moved
        echoLooks = 0
        adapter.swallowTypedOne = !handled && typed != nil && given.isEmpty && !adapter.replacedInKey
        adapter.keyHeldBack = handled && given.isEmpty && !adapter.replacedInKey
        // (Khung chat báo chậm một phím: ngay sau một lần sửa của bộ gõ, chỗ con trỏ trình duyệt biết vẫn là chỗ của trước lần sửa; nó dời ở phím sau là vì thế, không phải vì chữ của phím ấy. "trow" ⌫ "wif" từng ra "trưi‹DEL›‹DEL›ừi" —
        // người rà, 02/01/2027.)
        // (Chữ hoa, dấu cách cũng vậy: ô ẩn của xterm.js giữ lại chúng, nên chúng có được báo về cũng không phân biệt được gì với khung chat.)
        if !adapter.keyHeldBack { adapter.untoldFrom = adapter.swallowTypedOne && !adapter.editedBefore && typed.map(SwallowedKeysWatch.leftToKeypress) == false ? adapter.beginPlace : nil }
        adapter.editedBefore = adapter.replacedInKey || !given.isEmpty
        if adapter.swallowTypedOne, adapter.swallow.awaitsCaret { watchCaret() }
        adapter.echo.keyEnded(adapter.swallowTypedOne ? .letter : handled && typed != nil && given.isEmpty && !adapter.replacedInKey ? .nothing : .other)
        adapter.stepEnded(typedOne: adapter.swallowTypedOne, held: handled && typed != nil && given.isEmpty && !adapter.replacedInKey && session.webHoldsMark)
        // (Bộ gõ chèn đúng ký tự của phím — phím đi nguyên văn — thì với trình duyệt cũng y như phím đi thẳng.)
        let own = typed != nil && given == typed && adapter.plainParts.count == 1 && !adapter.replacedInKey
        // (Từ cuối của dòng không phải sửa gì thì phiên gõ đã đi nó kiểu thường — "khoan" —, mà ô vẫn là terminal ấy.)
        let leaving = enter && plain && !unseen && (session.webTerminal || adapter.swallow.proven)
        adapter.swallow.keyEnded(inserted: inserted, parts: adapter.plainParts + (handled ? [] : [typed ?? ""]), keepsFocus: keepsFocus, transparent: ours, enter: enter,
                                 unseen: unseen, passed: !handled || own, arrow: moved, leftwards: event.keyCode == 123, byCapital: handled && typed.map(SwallowedKeysWatch.leftToKeypress) ?? false, typed: typed,
                                 newLine: leaving, capsLock: event.modifierFlags.contains(.capsLock))
        if enter { adapter.enteredTerminal = leaving } else if typed == nil, !keepsFocus { adapter.enteredTerminal = false }
        if flags.contains(.command) || (typed == nil && !keepsFocus) { adapter.coverForgotten() }
        if flags.contains(.command) {
            adapter.swallow.focusMayHaveMoved()
            let letter = event.charactersIgnoringModifiers?.lowercased() ?? ""
            if event.keyCode == 9 || letter == "v" { session.webPasted() }
            if ["b", "i", "u", "e"].contains(letter) || (flags.contains(.shift) && ["x", "s", "c"].contains(letter)) { session.webFormatted() }
        }
        if inserted == nil, !keepsFocus, !ours { adapter.forgetForgotten() }
        // (Trang đang trả lời chậm: mỗi câu hỏi làm cả trình duyệt đứng chờ — chỉ hỏi khi tay đã ngừng.)
        if inserted != nil || adapter.replacedInKey, session.webRepairPending || awaitsProof { scheduleSwallowRecheck(adapter.answersSlowly ? 4 : 0) }
        if adapter.swallow.mayKeep || adapter.swallow.mayHide || adapter.swallow.mustClean { lookForKept() }
        if browser, adapter.swallow.docsOpen { lookForDocs() }
    }
    /// Google Docs đang phơi cả đoạn văn ra mà bộ đệm chưa cho thấy nó (`SwallowedKeysWatch.docsPending`): từ đây tới lúc thấy, mọi phím đi thẳng và không lần sửa nào được gửi. true: đang như vậy.
    @discardableResult
    private func awaitParagraph() -> Bool {
        guard browser, adapter.swallowWatching, adapter.swallow.docsPending else { return false }
        if adapter.docsOpenedAt == nil {
            DebugLog.event("ô web: Google Docs đang phơi đoạn văn ra, chưa thấy nó ở đâu — phím đi thẳng, thấy rồi mới sửa")
            (adapter.docsOpenedAt, adapter.docsFollowing) = (ProcessInfo.processInfo.systemUptime, false)
            session.webPlaceLost()
        }
        return true
    }
    /// Giữa hai phím: hỏi trang tới khi chắc nó đã xử lý hết mọi phím.
    private func askAll() {
        let saved = (adapter.canSettle, adapter.javaHelper)
        (adapter.canSettle, adapter.javaHelper) = (true, false)
        _ = adapter.settleFully(anew: true)
        (adapter.canSettle, adapter.javaHelper) = saved
    }
    /// Ô trống lúc gắn vào đã nhận một lần sửa mà chưa cho biết nó là gì: xem bộ đệm (không hỏi trang câu nào) tới khi biết, hay có phím mới — phím ấy tự xem.
    private func lookForDocs(_ step: Int = 0) {
        // (Dòng mới gõ dồn cục sau ⏎ ở một terminal: chỉ xem khi tay đã nghỉ — xem giữa cục là thấy một ô nửa chừng.)
        let looks = adapter.swallow.owesLine ? [0.07, 0.14, 0.25, 0.4, 0.7, 1.2] : [0.008, 0.02, 0.035, 0.06, 0.1, 0.18, 0.3, 0.5, 0.9, 1.5]
        guard step < looks.count, adapter.swallow.docsOpen else { return }
        let serial = adapter.keySerial
        adapter.schedule(after: looks[step] - (step > 0 ? looks[step - 1] : 0)) { [weak self] in
            guard let self, self.adapter.keySerial == serial, self.adapter.swallowWatching, self.adapter.swallow.docsOpen else { return }
            // (Dòng mới gõ dồn cục sau ⏎ ở một terminal: chưa biết ô là gì thì phải xem cả thứ tự các chữ trong nó.)
            let idle = looks[step] >= 0.18
            if self.adapter.swallow.docsSilent || idle && !self.adapter.swallow.owesLine && self.adapter.swallow.docsOwes(Settings.shared.options) { self.askAll() }
            guard self.adapter.keySerial == serial else { return }
            if self.adapter.swallow.owesLine, !self.adapter.swallow.keepsText { self.lookAtSwallowField() } else {
                // (Trang đã trả lời hết mà không có gì như sổ ghi: thôi sổ ấy, kẻo phím nào cũng đi thẳng mãi.)
                if !self.settleDocs(idle: idle, patient: looks[step] < 0.9), self.adapter.swallow.docsNowhere { self.adapter.swallow.docsForgotten() }
            }
            guard self.adapter.keySerial == serial else { return }
            self.lookForDocs(step + 1)
        }
    }
    /// Ô giữ chữ (Google Docs vừa tải, hay một ô đã lỡ nhận ký tự xoá) mà biết đúng trong đó có gì (`SwallowedKeysWatch.docs`): khác chữ đúng ra phải có (`KeyStory`) thì sửa một lần, rồi phiên gõ theo
    /// đúng chữ ấy. Gọi ở đầu một phím (trước khi xử lý nó) hay giữa hai phím. true: phiên gõ vừa theo nó.
    @discardableResult
    private func settleDocs(idle: Bool = false, patient: Bool = true) -> Bool {
        // (Phím chen vào giữa lúc đưa một chuỗi: bộ đệm đã có chuỗi ấy, mà nó chỉ tới trang cùng chữ của phím này. Lần sửa nào đi trước nó là sửa nhầm vào chữ đứng trước.)
        guard browser, adapter.swallowWatching, !adapter.swallow.gathered, let client = adapter.client else { return false }
        // (Ở đầu một phím thì vừa xem ô xong: không hỏi thêm câu nào khi chưa có gì cho thấy nó là ô ấy.)
        let window = adapter.swallow.window && !adapter.docsFollowing
        guard adapter.swallow.docs != nil || window || adapter.swallow.docsOpen && (!adapter.inSwallowKey || adapter.swallow.docsEvident) else { return false }
        let serial = adapter.keySerial, now = ProcessInfo.processInfo.systemUptime
        let sel = adapter.cachedSelection(client), caret = sel.location != NSNotFound && sel.length == 0 ? sel.location : nil
        guard adapter.keySerial == serial, adapter.onCopy(\.swallow, { watch in watch.glance(caret: caret, now: now) { adapter.cachedText(client, $0, $1) } }) != nil,
              let docs = adapter.swallow.docs, let caret else { return false }
        // (Đang theo nó rồi: mỗi lần sửa của phiên gõ đi theo thứ tự, không cần xem lại.)
        if docs == .hidden, adapter.docsFollowing, session.webTerminal { return false }
        return settleDocs(docs, caret: caret, idle: idle, patient: patient, client)
    }
    private func settleDocs(_ docs: SwallowedKeysWatch.Docs, caret: Int, idle: Bool = false, patient: Bool = true, _ client: Client) -> Bool {
        let serial = adapter.keySerial, now = ProcessInfo.processInfo.systemUptime, watch = adapter.swallow
        let seen = caret <= 400 ? adapter.cachedText(client, 0, caret) : nil
        let after = docs == .shown ? [16, 8, 4, 2, 1].lazy.compactMap { self.adapter.cachedText(client, caret, $0) }.first { !$0.isEmpty } ?? "" : ""
        guard adapter.keySerial == serial else { return true }          // (phím chen vào giữa câu hỏi đã làm việc này)
        guard let plan = watch.docsPlan(docs, caret: caret, seen: seen, idle: idle, options: Settings.shared.options) else { return false }
        if plan.shown, plan.edit == nil, adapter.docsFollowing || session.webFollows(plan.text) || (!watch.isDocs && !session.webTerminal && !watch.owesLine) {
            // (Chữ trong ô đúng rồi. Đã phải sửa ở đây thì đợi trang xử lý hết các phím đã: lúc nó còn tụt lại, lần sửa kế tiếp cũng có thể lạc.)
            if !adapter.docsFollowing || watch.calm { adapter.swallow.docsForgotten() }
            return false
        }
        // (Giữa hai phím thì đợi tới khi trang cho thấy đủ chữ rồi hãy gửi: trang nào đặt lại ô của nó ở lượt sau thì lúc này vùng sửa còn dài hơn chữ nó biết, và nó bỏ cả lần sửa — "ư ␡␡ư tu…" nằm lại trong tài
        // liệu, Helium, 02/01/2027. Đợi lâu mà vẫn không đủ thì gửi, như ở đầu một phím.)
        if plan.shown, plan.edit != nil, !plan.whole, !adapter.inSwallowKey, patient {
            adapter.docsWaits = true
            return false
        }
        noteDocsPlace()
        if let edit = plan.edit {
            DebugLog.event("ô web: \(watch.isDocs ? "Google Docs vừa tải (\(plan.shown ? "đã phơi chữ" : "còn giấu chữ"))" : "ô này giữ chữ") — sửa \(edit.deleting) ký tự cuối thành \(edit.new.count)")
            if plan.shown { adapter.replaceText(location: edit.at, length: edit.units, with: edit.new) } else { _ = adapter.replaceInWindow(deleting: edit.deleting, with: edit.new) }
        }
        adapter.swallow.docsSettled(shown: plan.shown, now: now, done: plan.shown && plan.edit == nil && watch.calm)
        (adapter.docsFollowing, adapter.docsOpenedAt) = (true, nil)
        // (Phiên gõ vừa biết đúng đoạn văn có gì: khỏi đọc lại từ đầu ở phím kế tiếp như sau một cú click. Coi là vậy thì lúc trang tụt lại hơn tám phím, chữ trình duyệt đoán bị tưởng là chữ lạ, rồi lần sửa rơi nhầm
        // chỗ: "nay. tuye65t" từng ra "Ệt … ay. tuye" — bộ mô phỏng, 01/01/2027.)
        if plan.shown { adapter.windowJustOpened = false }
        if plan.shown { session.webAdoptField(plan.text, word: plan.word, stained: plan.stained, inserts: plan.inserts, at: plan.base, after: after, now: now) } else { session.webAdoptWindow(plan.text, word: plan.word, adapter) }
        return true
    }

    /// Ký tự phím này ra (nil: phím tắt, ⏎, mũi tên… — không ra chữ).
    private static func typedCharacter(_ event: NSEvent, _ flags: NSEvent.ModifierFlags) -> String? {
        guard flags.isDisjoint(with: [.command, .control, .option]), let chars = event.characters, chars.count == 1,
              let v = chars.unicodeScalars.first?.value, v >= 0x20, v != 0x7f, !(0xF700...0xF8FF).contains(v) else { return nil }
        return chars
    }

    /// Đang gõ kiểu terminal mà chưa có bằng chứng ô còn là terminal ấy: chưa có gì phải sửa, nhưng phím sau cần biết trang đã xử lý xong phím này chưa.
    private var awaitsProof: Bool {
        adapter.swallowWatching && session.webTerminal && !adapter.swallow.keepsText && !adapter.webIsWindow
            && adapter.swallow.owesLine && !adapter.swallow.known
    }
    /// Một từ đang chờ sửa lại nếu ô là ô nuốt phím, và một ký tự thường vừa đi thẳng vào ô (hay bộ gõ vừa thay chữ có vùng) lúc phiên gõ không tự đặt rào
    /// (lần sửa đầu đã đi đường ô web): đặt rào đồng bộ sau ký tự đó; trang trả lời thì `swallowBarrierAnswered` xem lại bộ
    /// đệm. Chỉ ở trạng thái hẹp đó mới có rào này (ô thường: từ đầu tiên của một ô rỗng mà lần sửa đầu rơi vào phím thứ
    /// hai — một rào, sau ký tự kế tiếp). Trang đang nghẽn (câu trả lời chưa nói được là nó đã xử lý hết phím) thì hỏi lại, tới khi nó rảnh
    /// hay có phím mới: người dùng ngừng tay mà chữ thô còn nằm đó thì không có phím nào tới để sửa nó.
    private func scheduleSwallowRecheck(_ attempt: Int = 0) {
        let waits = [0.006, 0.05, 0.08, 0.12, 0.2, 0.3, 0.5, 0.8, 1.2]
        guard attempt < waits.count else { return }
        let serial = swallowRecheck
        let epoch = adapter.geckoEpoch
        adapter.schedule(after: waits[attempt]) { [weak self] in
            guard let self, self.swallowRecheck == serial, self.adapter.geckoEpoch == epoch, self.session.webRepairPending || self.awaitsProof else { return }
            let saved = (self.adapter.canSettle, self.adapter.javaHelper)
            self.adapter.canSettle = true
            self.adapter.javaHelper = false
            let settled = self.adapter.settle() && self.adapter.webSettledAll
            (self.adapter.canSettle, self.adapter.javaHelper) = saved
            if !settled { self.scheduleSwallowRecheck(attempt + 1) }
        }
    }

    /// Một rào đồng bộ vừa được trang trả lời (của phiên gõ, hay của `scheduleSwallowRecheck`) lúc có một từ đang chờ sửa
    /// lại (`Session.webRepairPending`): một nhịp sau xem lại bộ đệm — có bằng chứng ô nuốt phím thì sửa từ ngay, không đợi
    /// phím kế tiếp. (Các báo cáo của trang tới ứng dụng sau câu trả lời của rào một nhịp — xem
    /// `ForwardingTerminalWatch.barrierMargin`.)
    private func swallowBarrierAnswered(after delay: Double = 0.004) {
        noteDocsPlace()
        if browser, adapter.swallowWatching, !session.webRepairPending, adapter.swallow.mayAsk, let place = adapter.swallowFirstPlace, DocsPlaces.known(bundleID, place) { askEarly() }
        guard adapter.swallowWatching, session.webRepairPending || (browser && adapter.swallow.mayTurn) else { return }
        let serial = swallowRecheck
        let epoch = adapter.geckoEpoch
        adapter.schedule(after: delay) { [weak self] in
            guard let self, self.swallowRecheck == serial, self.adapter.geckoEpoch == epoch, self.session.webRepairPending || self.adapter.swallow.mayTurn else { return }
            self.lookAtSwallowField()
        }
    }
    /// Chữ đầu tiên vừa vào một ô trống trơn, trang đã xử lý xong nó (`SwallowedKeysWatch.mayAsk`). Chỉ khi chưa có gì phải sửa: đã có thì việc ấy của `lookAtSwallowField`, không phím nào phải đợi thêm.
    private func askEarly() {
        let serial = adapter.keySerial, epoch = adapter.geckoEpoch
        adapter.schedule(after: 0.001) { [weak self] in
            guard let self, self.adapter.keySerial == serial, self.adapter.geckoEpoch == epoch, self.adapter.swallowWatching, !self.session.webRepairPending, self.adapter.swallow.mayAsk else { return }
            DebugLog.write("ô web (nuốt phím): chữ đầu tiên vào một ô trống, đúng chỗ của một tab Google Docs vừa mở — hỏi luôn có phải nó không")
            self.adapter.askEarly()
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "labAskTime") {
                let from = ProcessInfo.processInfo.systemUptime
                func look(_ n: Int) {
                    self.adapter.schedule(after: 0.002) { [weak self] in
                        guard let self, let client = self.adapter.client else { return }
                        let first = client.attributedSubstring(from: NSRange(location: 0, length: 1))?.string ?? ""
                        let ms = Int((ProcessInfo.processInfo.systemUptime - from) * 1000)
                        if first == "_" || n > 60 { DebugLog.write("ô web: câu trả lời của lần hỏi sớm: \(first.debugDescription) sau \(ms) ms") } else { look(n + 1) }
                    }
                }
                look(0)
            }
            #endif
        }
    }
    /// Ô trông như trống lúc gắn vào mà nay cho thấy dấu "_" của Google Docs: nhớ chỗ con trỏ lúc chưa gõ gì.
    private func noteDocsPlace() {
        guard browser, adapter.swallow.sawPlace, let place = adapter.swallowFirstPlace, !adapter.docsPlaceNoted else { return }
        adapter.docsPlaceNoted = true
        DocsPlaces.note(bundleID, place)
    }
    /// Ứng dụng là trình duyệt thật (không phải một ứng dụng Electron như VS Code: Google Docs không ở đó, mà trình soạn của nó cũng nhận chữ qua EditContext).
    private var browser = false
    /// Giữa hai phím: hỏi xem ô ấy là terminal hay Google Docs vừa tải, rồi xem lại ngay khi trang trả lời xong.
    private func probeWindow() {
        let serial = swallowRecheck, epoch = adapter.geckoEpoch
        // (Docs trả lời sau một, hai nhịp vẽ; terminal thì không bao giờ. Chỉ đợi ở chỗ từng là một tab Docs vừa mở: ở chỗ khác mỗi mili giây là con số còn nằm trên dòng lệnh, mà lỡ là Docs thì
        // tài liệu vẫn được sửa đúng ngay sau đó — `settleDocs`.)
        let patient = adapter.swallowFirstPlace.map { DocsPlaces.known(bundleID, $0) } == true
        adapter.askOutside(waiting: patient ? 0.1 : 0)
        adapter.schedule(after: 0.001) { [weak self] in
            guard let self, self.swallowRecheck == serial, self.adapter.geckoEpoch == epoch else { return }
            let saved = (self.adapter.canSettle, self.adapter.javaHelper)
            (self.adapter.canSettle, self.adapter.javaHelper) = (true, false)
            _ = self.adapter.settleFully(anew: true)
            (self.adapter.canSettle, self.adapter.javaHelper) = saved
            guard self.swallowRecheck == serial, self.adapter.geckoEpoch == epoch else { return }
            if patient {
                self.adapter.swallow.probed(until: ProcessInfo.processInfo.systemUptime + 0.045)
                return self.awaitAnswer(serial, epoch)
            }
            self.adapter.schedule(after: 0.004) { [weak self] in
                guard let self, self.swallowRecheck == serial, self.adapter.geckoEpoch == epoch else { return }
                self.lookAtSwallowField()
            }
        }
    }
    private func awaitAnswer(_ serial: Int, _ epoch: Int) {
        adapter.schedule(after: 0.003) { [weak self] in
            guard let self, self.swallowRecheck == serial, self.adapter.geckoEpoch == epoch, let client = self.adapter.client else { return }
            let first = self.adapter.cachedText(client, 0, 1)
            guard self.swallowRecheck == serial else { return }
            if first != "_", self.adapter.swallow.awaits(at: ProcessInfo.processInfo.systemUptime) != nil { return self.awaitAnswer(serial, epoch) }
            self.lookAtSwallowField()
        }
    }

    /// Chromium, giữa hai phím, lúc một từ còn nằm nguyên văn: xem lại bộ đệm ngay (sau một rào, hay theo hẹn giờ của phiên gõ —
    /// `TextClient.webLookAgain`). Ô giữ chữ thì phiên gõ tự sửa phần nguyên văn; ô nuốt phím thì sửa dòng lệnh ở đây.
    private var echoLooks = 0
    /// Kiểu gõ của phím tiếng Việt gần nhất.
    private var typedMethod: InputMethod?
    /// Ứng dụng Electron có xterm.js, ô có con trỏ cao như khung chat của nó: con trỏ có dời theo chữ vừa gõ không (`SwallowedKeysWatch.caretFollows`). Chỉ đọc thứ trình duyệt đã có sẵn, không hỏi trang.
    private func watchCaret() {
        let serial = swallowRecheck
        for delay in [0.022, 0.045, 0.07, 0.1] {
            adapter.schedule(after: delay) { [weak self] in
                guard let self, self.swallowRecheck == serial, self.adapter.swallowWatching, self.adapter.swallow.awaitsCaret, !self.adapter.swallow.caretFollows, let client = self.adapter.client else { return }
                if self.session.webRepairPending { return self.lookAtSwallowField() }
                let place = self.adapter.webCaretRect
                guard self.swallowRecheck == serial else { return }
                self.adapter.swallow.caretFollows = self.adapter.caretFollows(place)
                guard self.adapter.swallow.caretFollows else { return }
                // (Xem lại bộ đệm ngay: trang đã báo chữ về thì đây là một ô giữ chữ, con trỏ dời là phải.)
                let sel = self.adapter.cachedSelection(client), caret = sel.location != NSNotFound && sel.length == 0 ? sel.location : nil
                guard self.swallowRecheck == serial else { return }
                _ = self.adapter.onCopy(\.swallow) { watch -> Bool in
                    let before = watch
                    _ = watch.recheck(caret: caret, now: ProcessInfo.processInfo.systemUptime) { self.adapter.cachedText(client, $0, $1) }
                    if watch.turned(from: before), self.adapter.cachedSelection(client) != sel { watch = before }
                    return true
                }
            }
        }
    }
    private func lookAtSwallowField() {
        guard adapter.swallowWatching, !adapter.swallow.keepsText, let client = adapter.client else { return }
        let serial = swallowRecheck
        adapter.noteReleasedCaret()
        if adapter.swallow.awaitsCaret { adapter.swallow.caretFollows = adapter.caretFollows(adapter.webCaretRect) }        // (đọc trước bộ đệm)
        let sel = adapter.cachedSelection(client)
        let caret = sel.location != NSNotFound && sel.length == 0 ? sel.location : nil
        var torn = false
        guard swallowRecheck == serial, var proof = adapter.onCopy(\.swallow, { watch -> Bool in
            let before = watch
            let proof = watch.recheck(caret: caret, now: ProcessInfo.processInfo.systemUptime) { adapter.cachedText(client, $0, $1) }
            // (Trang báo về ngay giữa các câu hỏi ấy: con trỏ của lúc trước, chữ của lúc sau — trông như con trỏ vừa dời, và mất luôn bằng chứng đã có. Ở một trang chậm thì từ đó chữ nằm nguyên
            // con số. Coi như chưa xem.)
            guard !watch.turned(from: before) || adapter.cachedSelection(client) == sel else { (watch, torn) = (before, true); return false }
            return proof
        }) else { return }                          // phím chen vào đã xem bộ đệm
        if torn { return swallowBarrierAnswered(after: 0.002) }
        DebugLog.write("ô web (nuốt phím): xem lại giữa hai phím, con trỏ bộ đệm \(caret.map(String.init) ?? "-") → bằng chứng: \(proof)")
        if adapter.swallow.awaitsEcho, session.webRepairPending, echoLooks < 12 {
            // Còn đợi con trỏ của dòng lệnh dời: xem lại thưa dần, tới chừng hai giây. (Khung chat chưa kịp ghi lại chữ thì lúc ghi nó báo chữ về: hết đợi.)
            let wait = min(0.02 * pow(1.5, Double(echoLooks)), 0.6)
            echoLooks += 1
            swallowBarrierAnswered(after: wait)
        }
        if settleDocs() || awaitParagraph() { return }
        if let wait = adapter.swallow.awaits(at: ProcessInfo.processInfo.systemUptime) { return swallowBarrierAnswered(after: min(wait + 0.001, 0.004)) }
        if proof, browser, adapter.swallow.mayProbe {
            // (Đã hỏi sớm rồi: đợi câu trả lời ấy. Trang nhanh mà không trả lời thì là terminal, khỏi hỏi lần nữa.)
            if let wait = adapter.swallow.answerDue(at: ProcessInfo.processInfo.systemUptime) { return swallowBarrierAnswered(after: wait) }
            if !adapter.swallow.unanswered || adapter.answersSlowly { return probeWindow() }
            adapter.swallow.probed()
        }
        if adapter.swallow.window { DebugLog.write("ô web: ô này là Google Docs vừa tải, trong tài liệu từ lúc vào ô: \(adapter.swallow.ledger(since: (adapter.swallow.ledgerMark.epoch, 0)) ?? "-")") }
        if adapter.swallow.window, !session.webRepairPending { session.webBecomesWindow(adapter) }
        let owing = proof && !adapter.webIsWindow ? owedLine() : nil
        guard session.webRepairPending || session.webTerminal || session.webHoldsMark || owing != nil else { return }
        // (Cục phím dồn vừa hết ở một terminal đang gõ dở: như mọi lần sửa giữa từ, bằng chứng từ trước cục vẫn dùng được chừng nào ô chưa cho thấy điều ngược lại.)
        if !proof, session.webTerminal, adapter.swallow.known, !adapter.swallow.showsPlainText { proof = true }
        if !proof, session.webHoldsMark, adapter.heldKeyPrinted, swallowRecheck == serial {
            adapter.swallow.pagePrintedHeldKey()
            proof = true
            DebugLog.event("ô web: phím dấu đang bị giữ mà con trỏ đi thêm một ô — trang đã in nó, ô là terminal")
        }
        // Trang đã báo chữ về, hay hai ký tự vừa gõ nằm đúng thứ tự: ô giữ chữ — không còn gì để sửa lại kiểu terminal, đường ô
        // web tự sửa phần nguyên văn.
        if adapter.swallow.pageReported || adapter.swallow.keepsText { session.cancelWebRepair(keepsText: adapter.swallow.keepsText) }
        guard proof, session.webRepairPending || owing != nil else {
            if !proof, !adapter.webAnswersLate { session.webFieldIsPlain(adapter) }
            return
        }
        // xterm.js bỏ chữ tới lúc còn phím đang bị giữ (chuỗi sửa mất luôn, bộ gõ thì tưởng dòng lệnh đã đúng: "D9úng" — IME Lab 51346612972): đợi chắc phím đã
        // nhả, hay phím kế tiếp sửa. Terminal kiểu wterm thì nhận ngay.
        let swallow = adapter.swallow
        if session.webRepairUnsure, !adapter.swallowCaretHidden, !adapter.webIsWindow {
            // Xterm.js có in các lần thay có vùng không thì chỉ chỗ con trỏ trên màn hình cho biết: đợi trang vẽ lại đã.
            let settled = max(ClientAdapter.swallowCaretSettleTime, adapter.echo.patience)
            let age = swallow.barrierAge(at: ProcessInfo.processInfo.systemUptime) ?? settled
            if age < settled { return swallowBarrierAnswered(after: settled - age + 0.002) }
        }
        // (Vừa biết ô là terminal nhờ một lần thay không ai trả lời (`SwallowedKeysWatch.rangeUnheard`): ứng dụng ấy chỉ có xterm.js, dù con trỏ của nó đứng yên như ở wterm.)
        var waits = adapter.swallowNeedsKey || (swallow.wantsEcho && swallow.likePlain)
        if !waits, !swallow.rangesPrint, !swallow.keepsNothing, !swallow.clearsItself, !adapter.webIsWindow {
            // Chưa biết là loại nào: ô nhập ẩn của xterm.js đi theo con trỏ của terminal, của wterm thì đứng yên — trang vẽ lại rồi mới nói được.
            let age = swallow.barrierAge(at: ProcessInfo.processInfo.systemUptime) ?? 0
            if age < ClientAdapter.swallowCaretSettleTime, adapter.lastKeyMayBeHeld {
                return swallowBarrierAnswered(after: ClientAdapter.swallowCaretSettleTime - age + 0.002)
            }
            waits = adapter.swallowPlaceAtLastKey == nil || Self.caretRect(client) != adapter.swallowPlaceAtLastKey
            guard swallowRecheck == serial else { return }
        }
        if waits, adapter.lastKeyMayBeHeld {
            repairAfterRelease(serial, adapter.geckoEpoch)
        } else if let owing {
            if session.webRepairLine(owing.have, to: owing.text, word: owing.word, adapter) != nil {
                DebugLog.event("ô web: dòng mới gõ dồn cục sau ⏎ ở một terminal — sửa cả dòng")
                lookForKept()
            }
            adapter.swallow.lineSettled()
        } else if session.repairWebWord(adapter) != nil {
            DebugLog.event("ô web: có bằng chứng ô nuốt phím — sửa lại từ đang gõ trên dòng lệnh")
            lookForKept()
        }
    }

    /// Đầu một phím ra chữ, dòng gõ dồn cục sau ⏎ vừa có bằng chứng ô vẫn là terminal: sửa cả dòng theo sổ nếu nó còn khác (chuỗi ấy đi cùng chữ của phím), và phiên gõ theo đúng dòng ấy từ đây.
    private func settleLine() {
        if let have = adapter.swallow.line, let meant = adapter.swallow.story.outcome(options: Settings.shared.options),
           session.webRepairLine(have, to: meant.text, word: meant.word, adapter) != nil {
            DebugLog.event("ô web: dòng mới gõ dồn cục sau ⏎ ở một terminal — sửa cả dòng (trong phím)")
        }
        adapter.swallow.lineSettled()
    }
    /// Dòng gõ dồn cục sau ⏎ ở một terminal (`SwallowedKeysWatch.line`) mà còn khác chữ đúng ra phải có.
    private func owedLine() -> (have: String, text: String, word: Engine)? {
        guard let have = adapter.swallow.line, let meant = adapter.swallow.story.outcome(options: Settings.shared.options), meant.text != have else { return nil }
        return (have, meant.text, meant.word)
    }
    /// Đợi phím cuối được nhả, và trang nhận được lần nhả ấy, rồi xem lại ô và sửa (`swallowBarrierAnswered`). Có phím mới thì thôi: chính phím
    /// đó sửa.
    private func repairAfterRelease(_ serial: Int, _ epoch: Int, tries: Int = 0) {
        guard tries < 80 else { return }
        adapter.schedule(after: 0.006) { [weak self] in
            guard let self, self.swallowRecheck == serial, self.adapter.geckoEpoch == epoch, self.session.webRepairPending else { return }
            if self.adapter.lastKeyMayBeHeld {
                self.repairAfterRelease(serial, epoch, tries: tries + 1)
            } else {
                self.scheduleSwallowRecheck()       // (rào nữa: trang đã nhận lần nhả phím ấy)
            }
        }
    }

    /// Loại phím cho nhật ký sự kiện — không bao giờ ghi chính ký tự người dùng gõ.
    private static func keyClass(_ event: NSEvent, _ flags: NSEvent.ModifierFlags) -> String {
        if !flags.isDisjoint(with: [.command, .control, .option]) { return "phím tắt" }
        if event.keyCode == 51 { return "⌫" }
        guard let ch = event.characters?.unicodeScalars.first, event.characters?.unicodeScalars.count == 1 else { return "khác" }
        if ch == " " { return "cách" }
        if CharacterSet.letters.contains(ch) { return "chữ" }
        if CharacterSet.decimalDigits.contains(ch) { return "số" }
        if ch.value < 0x20 || ch.value == 0x7f || (0xF700...0xF8FF).contains(ch.value) { return "khác" }
        return "dấu"
    }

    // MARK: - Menu trong biểu tượng bộ gõ của macOS

    override func menu() -> NSMenu! {
        AppMenu.build(target: self, action: #selector(menuAction(_:)), appBundleID: bundleID, standalone: false)
    }

    @objc func menuAction(_ sender: Any?) {
        let item = (sender as? [String: Any])?[kIMKCommandMenuItemName] as? NSMenuItem
            ?? sender as? NSMenuItem
        guard let item else { return }
        // Chốt từ đang gõ TRƯỚC khi đổi chế độ / tuỳ chọn (theo kiểu gõ cũ; mục "Thoát GTV" kết thúc tiến trình ngay trong
        // `perform`). Chỉ bỏ trạng thái thì phần đang gạch chân bị phím sau thay mất.
        commit((sender as? [String: Any])?[kIMKCommandClientName] ?? client())
        AppMenu.perform(item, appBundleID: bundleID)
    }
}
