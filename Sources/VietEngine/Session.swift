/// Ô nhập liệu mà bộ gõ làm việc cùng (InputMethodKit client, hoặc bản giả trong test).
/// Mọi vị trí tính theo UTF-16.
public protocol TextClient: AnyObject {
    /// nil nếu ứng dụng không cho biết vị trí con trỏ.
    func selectedRange() -> (location: Int, length: Int)?
    /// nil nếu ứng dụng không cho đọc văn bản.
    func text(location: Int, length: Int) -> String?
    func replaceText(location: Int, length: Int, with text: String)
    /// Trong lúc xử lý một phím: chèn `marks` + `text` ở con trỏ (cuối `length` đơn vị bắt đầu từ `location`), rồi bỏ `length` đơn vị ấy cùng `marks`
    /// ra khỏi ô — xem `Session.webReplace`.
    func replaceBothWays(location: Int, length: Int, marks: String, with text: String)
    /// Ô chỉ phơi ra một ký tự trước con trỏ (`EditWindow`): xoá `count` ký tự đứng ngay trước con trỏ của tài liệu rồi chèn `text`. false: chưa chắc ô là loại ấy, chưa gửi gì.
    func replaceInWindow(deleting count: Int, with text: String) -> Bool
    /// … và lần sửa gửi trong một phím tới trang TRƯỚC chính phím đó (Gecko thì phát phím trước khi hỏi bộ gõ).
    var windowEditsLeadKey: Bool { get }
    /// Ô web (Chromium) đang trông như ô nhận chữ ẩn của Google Docs: đã có bằng chứng ô nuốt phím thì sửa bằng `replaceInWindow`, không bằng ký tự xoá.
    var webIsWindow: Bool { get }
    func setMarkedText(_ text: String)
    func insertText(_ text: String)
    /// Thay một đoạn bằng `text` qua marked text rồi chốt ngay (dùng cho ứng dụng Qt, xem `replace`).
    func replaceViaMarkedText(location: Int, length: Int, with text: String)
    /// Ô web của Chromium, GIỮA hai phím: thay từng ký tự một bằng đường soạn, chốt ngay, rồi đưa con trỏ về `end`. Trang không chặn được việc ấy (`beforeinput` của phần soạn không huỷ được).
    func composeOver(_ units: [(at: Int, text: String)], caretAt end: Int)
    /// Trong lúc xử lý ⌫: bộ gõ tự làm lần xoá ấy — thay một đoạn bằng đường soạn, không gạch chân, chốt ngay khi phím xong — và trang chỉ thấy một phím "đang soạn" (keydown 229), không thấy ⌫. false: không làm được ở đây.
    func hidesBackspace() -> Bool
    func replaceHidingKey(location: Int, length: Int, with text: String)
    /// Chạy `work` sau `delay` giây (đúng hạn, không bị gộp với timer khác), với cùng ô nhập liệu.
    func schedule(after delay: Double, _ work: @escaping () -> Void)
    /// Đứng chờ `seconds` giây ngay trong phím đang xử lý, để các phím trước nó kịp vào ô.
    func pause(_ seconds: Double)
    /// Ô nhập liệu đang có marked text không.
    func hasMarkedText() -> Bool
    /// Đồng hồ đơn điệu (giây).
    func currentTime() -> Double
    /// Từ phím bộ gõ nhận gần nhất tới giờ không có phím tắt (⌘/⌃/⌥) hay click nào (GTVInput). Lần sửa gửi muộn (kiểu
    /// `.deferred`) chỉ gửi khi đúng như vậy; không thì để phím kế tiếp quyết định.
    func lateEditSafe() -> Bool
    /// Hỏi ô nhập liệu một câu mà nó chỉ trả lời được sau khi TRANG xử lý xong mọi phím / click đã gửi cho trang trước đó (ô
    /// web của Chromium: câu hỏi "ký tự ở điểm này trên màn hình" đi một vòng đồng bộ sang trang — như bộ gõ có cửa sổ gợi ý
    /// vẫn hỏi). true: trang đã trả lời. false: ô không hỏi được, hoặc trang không trả lời kịp.
    func settle() -> Bool
    /// Như `settle`, mà hỏi liền mấy câu tới khi chắc trang đã làm xong mọi việc bộ gõ gửi (`webSettledAll`). `anew`: luôn là một câu hỏi mới, dù trang vừa trả lời đủ sau chính phím này.
    func settleFully(anew: Bool) -> Bool
    /// Ô web đang giữ focus có phải terminal không (textarea ẩn của xterm.js trong ứng dụng Electron: chữ gõ vào không nằm lại
    /// trong ô mà đi thẳng xuống shell). `typedBefore`: phím ngay trước là một ký tự thường đi thẳng vào ô — hỏi được trang
    /// xem ký tự ấy có nằm lại không. `atWordStart`: hỏi ở chữ cái đầu của một từ (chưa ký tự nào của từ vào ô); false: hỏi
    /// ngay trước lần sửa đầu của từ, các ký tự đã gõ của chính từ đó đang ở trong ô. nil: chưa nói được — phím đi nguyên
    /// văn, hỏi lại khi có thêm ký tự (`Session.handle(webTerminalStyle:)`).
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool?
    /// Ô không cho đọc văn bản nhưng tự biết chữ đứng ngay trước con trỏ (đường phím của ứng dụng winit — `KeyField` ghi lại
    /// từng phím ứng dụng đã xử lý): từ đang nằm sát trước con trỏ, nil nếu không biết hoặc trước con trỏ không phải chữ.
    func knownWordBeforeCaret() -> String?
    /// Bộ đệm của ô web lúc này CHƯA PHẢI thứ trang đã báo, vì một việc bộ gõ vừa làm ngoài phiên gõ (Gecko: chữ cái của lần
    /// dò của `GeckoSwallowWatch` đang được soạn — trình duyệt trả lời vùng đó bằng chuỗi nó tự nhớ —, hay vừa được chốt ngay
    /// trong phím đang xử lý). Trang còn phản ứng với việc đó (ô có gợi ý tự điền điền lại và bôi đen gợi ý), nên lần thay
    /// chữ theo vị trí tính từ bộ đệm lúc này là tính trên trạng thái chưa thật (IME Lab 49998100221, hàng
    /// `firefoxac·coarse ac-tone`: "á xyz"). Phiên gõ giữ lần sửa lại tới khi bộ đệm yên (`Session.webEdit`).
    var webCacheUnsettled: Bool { get }
    /// Gecko, ô đang được dò (`GeckoSwallowWatch`): chữ cái của lần dò vừa chốt mà bộ đệm còn có thể đang cho thấy MỘT MÌNH ở
    /// đầu ô — ô nuốt phím (terminal vẽ trong trang) nhận nó rồi xoá trắng ô nhập, và giữa hai việc đó (tới một nhịp vẽ)
    /// bộ đệm cho thấy đúng chữ ấy. nil: không có. Xem `Session.webEchoTransient`.
    var webEcho: String? { get }
    /// Trình duyệt Chromium: ô này đã có bằng chứng là ô nuốt phím (terminal vẽ trong trang) và từ đó trang chưa báo gì về
    /// (`SwallowedKeysWatch.proven`). Phiên gõ đặt một rào đồng bộ sau phím kết thúc từ để phím ĐẦU của từ kế tiếp cũng có
    /// bằng chứng. Ô giữ chữ không bao giờ như vậy.
    var webSwallowProven: Bool { get }
    /// Ngay ở phím đang xử lý có đủ bằng chứng ô là terminal vẽ trong trang (như `webTerminal` trả lời true ở lần sửa đầu của từ), hỏi mà không để lại
    /// dấu vết gì.
    var webSwallowsNow: Bool { get }
    /// Các phím đang tới dồn một cục, và ô không phải loại terminal nhận mọi thứ đúng thứ tự: ở xterm.js một chuỗi sửa gửi lúc này bị chữ của phím sau vượt lên trước
    /// (`SwallowedKeysWatch.crowded`).
    var webCrowded: Bool { get }
    /// … và ô đã biết chắc là terminal.
    var webCrowdedTerminal: Bool { get }
    /// … mà trên dòng này nó chưa cho thấy lại điều đó (⏎ vừa xong): chưa gì được sửa bằng ký tự xoá.
    var webCrowdUnproven: Bool { get }
    /// Câu trả lời đồng bộ gần nhất (`settle`) chắc chắn đứng sau MỌI phím đã gửi (`PageQueue`): trang tụt lại vài phím thì nó chỉ đứng sau
    /// phím trang đang làm.
    var webSettledAll: Bool { get }
    /// Ô mà trang tự ghi lại chữ vừa gõ (khung chat của ứng dụng Claude — `SwallowedKeysWatch.wantsEcho`): trang đã xử lý xong chữ ấy từ lâu hơn hai khung hình mà chưa ghi lại gì, nên trình duyệt chưa hề được báo về nó. Bộ đệm lúc
    /// đó là trạng thái CŨ cộng chữ trình duyệt đoán, dù trông y như thật. Mọi ô khác: false.
    var webUntold: Bool { get }
    /// … và ô như vậy có khi lúc nào cũng được báo chậm đúng một phím (khung hình chỉ tới cùng phím kế tiếp): nghỉ tay bao lâu thì bộ đệm vẫn có thể là của một trạng thái cũ.
    var webTellsLate: Bool { get }
    /// … và lúc này còn chưa biết ô là khung chat ấy hay một terminal: lần sửa có vùng gửi đi là phép thử (`SwallowedKeysWatch.untried`).
    var webUntried: Bool { get }
    /// Chromium: … và từ đó chưa có gì được gửi thêm: bộ đệm đúng là những gì trang đang có.
    var webAnsweredAll: Bool { get }
    /// Trình duyệt Chromium: ô này có thể là ô nuốt phím — bộ đệm đang trông như vậy (`SwallowedKeysWatch.plausible`). `typedBefore`
    /// false: phím ĐẦU của từ đã phải sửa, chưa ký tự nào của từ vào ô để xem — chỉ cần chưa có gì cho thấy ô giữ chữ. Lần sửa đầu
    /// của một từ ở ô như vậy mở sổ dòng lệnh (`Session.webLine`).
    func webMayEatKeys(typedBefore: Bool) -> Bool
    /// Trình duyệt Chromium: từ đầu phím gần nhất tới giờ trang chưa báo gì — bộ đệm chỉ là chữ trình duyệt tự đoán
    /// (`SwallowedKeysWatch.silent`).
    func webPageSilent() -> Bool
    /// Trình duyệt Chromium: nếu ô là terminal thì chữ các lần thay có vùng đã ra dòng lệnh (`SwallowedKeysWatch.rangesPrint`).
    var webRangesPrinted: Bool { get }
    /// Trình duyệt Chromium: ô là terminal, và là loại không giữ lại gì (`SwallowedKeysWatch.keepsNothing`).
    var webKeepsNothing: Bool { get }
    /// Chromium: ô nuốt phím này dời con trỏ trên màn hình theo từng chữ gõ (ô nhập ẩn của xterm.js; của wterm thì đứng yên): lần thay có vùng nằm ngoài chữ nó
    /// đang giữ không tới đâu cả.
    var webCaretFollows: Bool { get }
    /// Chromium, ô nuốt phím: con trỏ trên màn hình đã đi bao nhiêu ô chữ kể từ `place` (`webKeyPlace` của một phím trước, cùng dòng) — 0: đứng yên một chỗ, là
    /// loại wterm. nil: không đo được (trang chưa vẽ xong phím vừa rồi, ô ẩn con trỏ…).
    func webColumns(since place: (x: Double, y: Double, fresh: Bool)) -> Int?
    /// Như vậy, tính bằng điểm trên màn hình, và con trỏ cao bao nhiêu: lúc chưa biết một ô chữ rộng chừng nào.
    func webSpan(since place: (x: Double, y: Double, fresh: Bool)) -> (width: Double, height: Double)?
    /// Chỗ con trỏ trên màn hình ở đầu phím đang xử lý, nếu đã đọc. `fresh`: trang đã vẽ xong phím trước lúc đọc.
    var webKeyPlace: (x: Double, y: Double, fresh: Bool)? { get }
    /// Trình duyệt Chromium: lần thay có vùng SẮP gửi, nếu ô là ô nhập ẩn của xterm.js, có ra dòng lệnh không. Có khi vùng nằm trong chữ ô ấy
    /// đang giữ (không thì Blink bỏ cả lần thay) và không phím nào còn đang bị giữ (`CoreBrowserTerminal._inputEvent`: `_keyDownSeen`).
    func webRangePrints(location: Int, length: Int) -> Bool
    /// Trình duyệt Chromium: terminal trong trang nhận chuỗi bộ gõ đưa ngay trước một phím ⏎ / ⇥ thật của cùng lần nhấn (wterm). xterm.js thì
    /// không: nó đọc ô nhập ẩn sau một nhịp, mà ⏎ đã xoá trắng ô (`SwallowedKeysWatch.keepsSome`).
    var webTakesTextBeforeReturn: Bool { get }
    /// Gecko: terminal trong trang là xterm.js (`GeckoSwallowWatch.keepsSome`) — nó in mỗi chữ đúng một lần (xem `Session.webLine`).
    var webKeepsText: Bool { get }
    /// Gecko, đang xử lý một phím: theo bộ đệm ô còn TRỐNG dù chữ của từ đã vào ô từ trước, và từ lúc bộ gõ được gắn vào ô chưa từng có chữ. Hoặc
    /// đó là terminal vẽ trong trang (chữ nằm trên dòng lệnh, không bao giờ vào ô), hoặc là một ô thường mà trang chưa kịp báo. Không cần biết là
    /// cái nào: lần sửa được gửi cho đúng ở cả hai (`Session.webReplace`).
    var webFitsBoth: Bool { get }
    /// Gecko, giữa hai phím: đọc lại ô ngay bây giờ — `webNeverShown` vốn theo lần đọc ở đầu phím gần nhất, trang có thể đã báo chữ từ đó.
    func webLookAgain()
    /// Chromium: ô còn có thể là ô nuốt phím, mà trang chưa xử lý xong phím trước dù nó đã được gõ từ lâu — trang đang chậm.
    var webAnswersLate: Bool { get }
    /// Chromium, ô nhận chữ ẩn của Google Docs lúc trang vừa tải (`SwallowedKeysWatch.window`): chỗ con trỏ trong sổ những gì đã vào tài liệu, và chữ từ một chỗ như thế tới con trỏ.
    var webLedgerMark: (epoch: Int, at: Int)? { get }
    func webLedger(since mark: (epoch: Int, at: Int)) -> String?
    /// Chromium: trang trả lời câu hỏi đồng bộ gần nhất sau bao nhiêu giây (0: chưa hỏi lần nào).
    var webAnswerTook: Double { get }
    /// Chromium, giữa hai phím: ô chưa cho thấy chữ nào, và con trỏ trên màn hình còn đứng đúng chỗ trước chữ vừa gõ. Trang đã xử lý chữ ấy rồi mà vẫn vậy thì
    /// nhiều phần ô là terminal vẽ trong trang (hay trang chưa kịp vẽ lại).
    var webCaretStill: Bool { get }
    /// Chromium: phím dấu `key` ngay sau `letter` đang bị giữ lại vì chưa biết ô là gì (`Session.webStillLate`).
    func webHolds(_ key: Character, after letter: Character?)
    /// … và con trỏ trên màn hình không ở chỗ nó phải ở nếu ô giữ chữ: từ trước `letter` tới giờ nó không hề dời (fx.sh), hay đã dời xa hơn một chữ dù phím dấu chưa vào ô —
    /// chính trang đã in phím ấy ở keydown (xterm.js). Thay chữ lúc này mà ô là terminal thì dòng lệnh nhận thêm chữ: "a5" ra "a5ạ". nil: trang chưa kịp vẽ lại từ
    /// lúc phím ấy được bấm, chưa nói được.
    var webCaretOddWhileHeld: Bool? { get }
    /// Chromium, ở phím đang xử lý: trong ô chỉ có chữ hoa / dấu cách, đúng như ô nhập ẩn của xterm.js, và con trỏ trên màn hình vừa đi một ô như trong terminal: giữ phím dấu
    /// một nhịp, con trỏ sẽ nói ô là gì (`SwallowedKeysWatch.pagePrintedHeldKey`).
    var webCapitalsOnly: Bool { get }
    /// Chromium: ô chưa cho thấy nó giữ chữ; và như vậy mà cũng không có con trỏ nào trên màn hình.
    var webUnproven: Bool { get }
    var webAmbiguous: Bool { get }
    /// Ô ấy nằm trong một khung nhúng của cửa sổ VS Code (ô chat của extension), không phải terminal của nó.
    var webInChildFrame: Bool { get }
    /// Chromium: chưa có bằng chứng ở lần này, nhưng chỗ này vừa là một terminal (fx.sh): click vào nó, hay rời đi rồi quay lại.
    var webWasTerminal: Bool { get }
    /// … nên nó sắp được đưa vào ô nguyên văn: tới phím sau, chưa có bằng chứng thì chưa gọi ô là ô thường.
    func webHeldKeyReleased()
    /// Gecko: ô vừa có bằng chứng là terminal vẽ trong trang, chỉ hết hiệu lực vì ⏎ hay ngừng gõ.
    var webLikelyTerminal: Bool { get }
    /// Gecko: từ lúc bộ gõ được gắn vào ô, ô chưa từng cho thấy chữ nào, và giờ vẫn trống — dù đã gõ gì vào nó.
    var webNeverShown: Bool { get }
    /// Gecko: từ lúc bộ gõ được gắn vào ô đã gõ chữ mà ô chưa từng hiện chữ nào, cũng chưa có bằng chứng nó là terminal.
    var webOwesText: Bool { get }
    /// Chromium: chỗ con trỏ trên màn hình (điểm ảnh), theo khung hình trang vẽ gần nhất. Trang xoá trắng ô bằng script (ô chat vừa gửi tin) thì Chromium
    /// không báo gì cho bộ gõ — con trỏ và chữ đọc được vẫn là của tin cũ —, nhưng con trỏ trên màn hình thì đã về đầu ô. nil: không biết, hay trình
    /// duyệt báo mọi thay đổi (Gecko).
    var webCaretPlace: (x: Double, y: Double)? { get }
    /// Từ đầu phím vừa rồi con trỏ trên màn hình đã đi xa hơn hẳn bề rộng một chữ, hay sang dòng khác.
    var webCaretLeaped: Bool { get }
    /// Chromium: ô không có con trỏ nào trên màn hình (`webCaretPlace` không bao giờ có).
    var webCaretHidden: Bool { get }
    /// Con trỏ chuột đã dời chỗ từ phím ngay trước: tay vừa rời bàn phím, và có thể đã bấm vào đâu đó mà chưa ai báo.
    var webPointerMoved: Bool { get }
    /// Giữa hai phím: con trỏ chuột, ngay lúc này, đã rời chỗ của nó ở phím gần nhất.
    var webPointerAway: Bool { get }
    /// Ô chỉ cho sửa trong lần chèn gần nhất (`TerminalStyle.lastInsert`): chỗ con trỏ trên màn hình và chiều cao dòng.
    var insertCaret: (x: Double, y: Double, height: Double)? { get }
    /// Orca, giữa hai phím: ô đang gõ là terminal, có đủ bằng chứng (`ForwardingTerminalWatch.terminalNow`).
    func forwardsNow() -> Bool
    /// Chữ gõ vào terminal này có thể đang là lệnh của một chương trình (vim ở chế độ lệnh)? `since`: lúc phím vừa rồi tới bộ gõ.
    func commandModePossible(since: Double) -> Bool
    /// Chắc chắn chương trình vừa nhận phím ấy tự soạn dòng và tự in lại nó: con trỏ trên màn hình nói đúng dòng còn gì.
    func lineEditorSure(since: Double) -> Bool
    /// Ô của một bộ công cụ tự vẽ (GTK, SDL, Tk, Emacs), không phải terminal: chỉ con trỏ trên màn hình cho biết ứng dụng đã tự làm gì với ô (`Session.drawnKey`).
    var drawsItself: Bool { get }
    /// Trình duyệt báo cho bộ gõ mọi thay đổi của ô, kể cả do script của trang (Gecko).
    var webReportsAll: Bool { get }
    /// Chromium: con trỏ và chữ trước nó đúng như lần nghỉ tay trước, ở một ô giữ chữ — vẫn là ô ấy (sang ứng dụng khác rồi về, nghỉ lâu rồi gõ tiếp).
    func webFieldIsSame()
    /// Chromium: con trỏ trên màn hình đã tự về đầu ô mà trình duyệt không báo gì — trang tự xoá trắng ô (tin nhắn vừa gửi).
    func webFieldWasCleared()
    /// Trình duyệt: chữ đọc được trước con trỏ là chữ của ô. false: ô có thể là ô nhập ẩn của một terminal vẽ trong trang — xterm.js còn giữ vài thứ đã
    /// gõ ở đó, không phải chữ đứng trước con trỏ của terminal.
    var webHoldsText: Bool { get }
    /// Gecko, ở phím đang xử lý: ô đã có lúc cho thấy chữ, giờ trống trơn (`GeckoSwallowWatch.wiped`).
    var webWiped: Bool { get }
    /// Gecko: phím đang xử lý chỉ dời con trỏ, mà ô trống và chưa gì được gõ vào nó — phím ấy không làm gì cả.
    var webKeyDoesNothing: Bool { get }
    /// Phím đang xử lý là ⌫ (kèm ⌥, ⌘… thì là một phím tắt): xoá thì không bao giờ rời ô.
    var webKeyErases: Bool { get }
    /// Ô của chính WebKit (WKWebView, Safari) mà GTV đang gõ thẳng: nó có thể là ô nhập ẩn của một terminal vẽ trong trang (`Session.kitTerminal`).
    var kitField: Bool { get }
    /// Chỗ ô ấy đứng trên màn hình, và một dòng ở đó cao bao nhiêu. nil: ô không cho biết — ô tạm lúc vừa được gắn, báo con trỏ {0, 0} y như một ô trống.
    var kitPlace: KitPlace? { get }
    /// Ở chỗ sát ngay trước con trỏ trên màn hình là ký tự thứ mấy của ô. Ô thường: đúng ký tự đứng trước con trỏ. Trình soạn mã tự vẽ chữ (CodeMirror 5, Monaco, Ace) nhận chữ ở một ô khuất phía sau: câu trả lời khi ấy là 0 (chỗ ấy không có ký tự nào của ô),
    /// hay một con số từ con trỏ trở đi. nil: ô không cho biết. (Không có bản mặc định, như `replaceComposed`.)
    func kitHit(before caret: Int) -> Int?
    /// Chromium, trình duyệt: còn chưa biết ô đang gõ có phải ô nhận chữ nằm khuất của một trình soạn tự vẽ chữ không (`webIsCovered`).
    var webCoverOpen: Bool { get }
    /// Hỏi trang một câu để biết điều đó, giữa hai phím; ô đang có đúng `caret` ký tự, con trỏ ở cuối. Hai câu trả lời ở hai chỗ khác nhau mới đủ.
    func webAskCover(caret: Int)
    /// Chữ thấy trên màn hình là do trang tự vẽ, còn ô nhận chữ thì nằm khuất phía sau (CodeMirror 5, Monaco): chỗ ngay trước con trỏ không thuộc về ký tự nào của ô.
    var webIsCovered: Bool { get }
    /// Ô ấy không phải ô khuất của một trình soạn: nó chặn lần thay, hay tự xoá trắng sau dấu cách (trang luyện gõ: chữ cũng do trang vẽ, ô cũng nằm khuất).
    func webNotCovered()
    /// Đưa `text` vào ô bằng một lần soạn rồi chốt ngay trong phím. Soạn và chốt là hai việc riêng ở trang, có khi một khung hình được vẽ đúng ở giữa: khung soạn của xterm.js kịp hiện "à" ngay sau "cha" chừng 16 mili giây (người dùng thấy nháy, 01/01/2027;
    /// đo được 5 trong 92 lần sửa). `hidden`: phần soạn chỉ là một ký tự không bề rộng, chữ thật tới lúc chốt — không có gì để thấy.
    /// (Không có bản mặc định: một lần viết lại đã làm rơi nó ở bộ gõ thật, bản mặc định chèn thường thay vào mà không gì báo — phím dồn thì xterm.js bỏ hết lần sửa, gõ thật 31/12/2026.)
    func replaceComposed(location: Int, length: Int, with text: String, hidden: Bool)
    /// Ứng dụng này (không phải trình duyệt) đã có lần cho thấy một terminal vẽ trong trang: ô nhập ẩn của nó cao bao nhiêu (`KitPlace.height`).
    var kitHeights: [Double] { get }
    /// Vừa biết chắc một terminal vẽ trong trang ở ứng dụng này.
    func kitFound(height: Double)
}

public typealias KitPlace = (x: Double, y: Double, height: Double)

public extension TextClient {
    func composeOver(_ units: [(at: Int, text: String)], caretAt end: Int) { for u in units { replaceText(location: u.at, length: u.text.utf16.count, with: u.text) } }
    func hidesBackspace() -> Bool { false }
    var webCoverOpen: Bool { false }
    func webAskCover(caret: Int) {}
    var webIsCovered: Bool { false }
    func webNotCovered() {}
    func replaceHidingKey(location: Int, length: Int, with text: String) { replaceText(location: location, length: length, with: text) }
    func knownWordBeforeCaret() -> String? { nil }
    var webCacheUnsettled: Bool { false }
    var webEcho: String? { nil }
    var webSwallowProven: Bool { false }
    var webSwallowsNow: Bool { false }
    var webCrowded: Bool { false }
    var webCrowdedTerminal: Bool { false }
    var webCrowdUnproven: Bool { false }
    var webSettledAll: Bool { true }
    var webUntold: Bool { false }
    var webTellsLate: Bool { false }
    var webUntried: Bool { false }
    var webAnsweredAll: Bool { false }
    func webMayEatKeys(typedBefore: Bool) -> Bool { false }
    func webPageSilent() -> Bool { false }
    var webRangesPrinted: Bool { false }
    var webKeepsNothing: Bool { false }
    var webCaretFollows: Bool { false }
    func webColumns(since place: (x: Double, y: Double, fresh: Bool)) -> Int? { nil }
    func webSpan(since place: (x: Double, y: Double, fresh: Bool)) -> (width: Double, height: Double)? { nil }
    var webKeyPlace: (x: Double, y: Double, fresh: Bool)? { nil }
    func webRangePrints(location: Int, length: Int) -> Bool { false }
    var webTakesTextBeforeReturn: Bool { true }
    var webKeepsText: Bool { false }
    var webFitsBoth: Bool { false }
    func webLookAgain() {}
    var webAnswersLate: Bool { false }
    var webLedgerMark: (epoch: Int, at: Int)? { nil }
    func webLedger(since mark: (epoch: Int, at: Int)) -> String? { nil }
    var webAnswerTook: Double { 0 }
    var webCaretStill: Bool { false }
    func webHolds(_ key: Character, after letter: Character?) {}
    var webCaretOddWhileHeld: Bool? { false }
    func webHeldKeyReleased() {}
    var webCapitalsOnly: Bool { false }
    var webUnproven: Bool { false }
    var webAmbiguous: Bool { false }
    var webInChildFrame: Bool { false }
    var webWasTerminal: Bool { false }
    var webLikelyTerminal: Bool { false }
    func replaceInWindow(deleting count: Int, with text: String) -> Bool { false }
    var windowEditsLeadKey: Bool { true }
    var webIsWindow: Bool { false }
    var webNeverShown: Bool { false }
    var webOwesText: Bool { false }
    var webWiped: Bool { false }
    var webHoldsText: Bool { true }
    var webCaretPlace: (x: Double, y: Double)? { nil }
    var webCaretLeaped: Bool { false }
    var webCaretHidden: Bool { false }
    var webPointerMoved: Bool { false }
    var webPointerAway: Bool { false }
    var webReportsAll: Bool { false }
    var insertCaret: (x: Double, y: Double, height: Double)? { nil }
    func forwardsNow() -> Bool { false }
    func commandModePossible(since: Double) -> Bool { true }
    func lineEditorSure(since: Double) -> Bool { false }
    var drawsItself: Bool { false }
    func webFieldIsSame() {}
    func webFieldWasCleared() {}
    var webKeyDoesNothing: Bool { false }
    var webKeyErases: Bool { false }
    var kitField: Bool { false }
    var kitPlace: KitPlace? { nil }
    func insertComposed(_ text: String) { replaceComposed(location: 0, length: 0, with: text, hidden: true) }
    var kitHeights: [Double] { [] }
    func kitFound(height: Double) {}
}

public extension TextClient {
    func replaceBothWays(location: Int, length: Int, marks: String, with text: String) {
        insertText(marks)
        replaceText(location: location, length: length + marks.utf16.count, with: text)
    }
    func schedule(after delay: Double, _ work: @escaping () -> Void) { work() }
    func pause(_ seconds: Double) {}
    func hasMarkedText() -> Bool { false }
    func currentTime() -> Double { 0 }
    func lateEditSafe() -> Bool { true }
    func settle() -> Bool { false }
    func settleFully(anew: Bool) -> Bool { settle() }
    func webTerminal(typedBefore: Bool, atWordStart: Bool) -> Bool? { false }
}

public enum Key: Equatable {
    case char(Character)
    case backspace
    /// Enter, Tab, mũi tên, tổ hợp Cmd/Ctrl/Option...: kết thúc từ.
    case other
}

/// Cách gõ trong terminal: chữ đã gửi xuống shell không sửa được bằng cách thay văn bản, nên bộ gõ gửi
/// kèm ký tự xoá (DEL, như phím Backspace) để shell tự xoá rồi gõ chữ mới — không gạch chân, phím tới shell ngay.
public enum TerminalStyle: String, CaseIterable, Sendable {
    /// Một lần `insertText`: ký tự vừa gõ + (n+1) DEL + chữ mới. Mở đầu bằng ký tự thường vì Ghostty, kitty
    /// bỏ chuỗi bắt đầu bằng ký tự điều khiển; terminal ghi cả chuỗi xuống shell một lần nên shell vẽ lại
    /// một lần (không nháy).
    case inline
    /// Một lần `insertText`: n DEL + chữ mới (không có ký tự mồi).
    case inlineBare
    /// Một lần `insertText`, luôn dài hơn một ký tự: n DEL + chữ mới; chỉ khi không phải xoá gì, hay ở Gecko, thì mới mở đầu bằng ký tự mồi rồi xoá nó.
    /// Cho terminal xterm.js trong Chromium (ứng dụng Electron): bộ gõ đưa đúng một ký tự thì Chromium gửi nó như một phím
    /// thường kèm sự kiện keydown của phím thật — xterm.js tự gõ ký tự của PHÍM (không phải chữ bộ gõ đưa) rồi chặn phần còn
    /// lại. Chuỗi dài hơn một ký tự thì Chromium báo keydown "đang qua bộ gõ" (mã 229): xterm.js không tự gõ gì, chỉ gửi
    /// xuống shell đúng chuỗi bộ gõ đưa.
    /// (Tới 1.23.0 chuỗi nào cũng mở đầu bằng chính phím vừa gõ. Shell in lại từng ký tự một, nên có lúc terminal vẽ đúng giữa con số ấy và ký tự xoá nó: "cha2" hiện ra một khung hình rồi mới thành "chà" — đo 01/01/2027.)
    case inlineKeyed
    /// Cho Ghostty (và terminal dùng lớp AppKit của Ghostty): trong keyDown Ghostty bỏ chữ có ký tự điều khiển
    /// khi shell bật kitty keyboard protocol (fish 4), và không giữ phím nếu bộ gõ không đưa chữ / marked text.
    /// Nên: đặt marked text rỗng (U+200B, không hiện, không gạch chân) để giữ phím, rồi ngay sau khi phím xử lý
    /// xong mới gửi n DEL + chữ mới — đường này Ghostty ghi nguyên văn xuống shell, một lần.
    case deferred
    /// Cho Tern (đo trên app thật, IME Lab 51301521943): chữ có ký tự điều khiển thì nó coi là dán mã lạ và bật hộp hỏi, ở khung soạn tệp thì in thành rác;
    /// ngược lại nó nhận vùng thay — nhưng chỉ ở phần cuối của LẦN CHÈN gần nhất, bằng cách gửi bấy nhiêu phím xoá rồi chữ mới cho nơi đang nhận phím.
    /// Nên: mỗi lần sửa là một lần thay trong lần chèn ấy; và phần cuối của từ mà phím sau còn đổi được thì chèn lại cùng chữ vừa gõ thành một lần chèn,
    /// khi chắc chữ đang vào dòng (`InsertEvidence`).
    case lastInsert
    /// Cho ô của GTK (3.24.24 trở đi): nó không cho đọc gì, con trỏ nó báo là giả, nhưng ĐỘ DÀI vùng thay thì nó nghe — xoá đúng bấy nhiêu ký tự ngay trước con trỏ rồi chèn
    /// (`delete-surrounding`). Mỗi phím nó chỉ giữ lần chèn cuối: mỗi lần sửa là đúng một lần chèn.
    case before
    /// Cho ô của SDL 3: lần chèn nào có vùng thay thì nó gửi cho ứng dụng một phím ⌫ rồi tới chữ; chữ mở đầu bằng ký tự điều khiển thì nó bỏ, chỉ còn phím ⌫ — xoá n ký tự là n lần
    /// chèn, lần cuối mang chữ.
    case steps
    /// Cho ô nhận chữ ẩn của Google Docs, Slides (`EditWindow`): thay từng ký tự một ngay trước con trỏ của tài liệu (`TextClient.replaceInWindow`).
    case window
    /// Cho terminal vẽ trong trang (xterm.js, wterm) ở WebKit: n DEL + chữ mới, đưa vào bằng một lần soạn rồi chốt ngay. WebKit đưa chữ bộ gõ chèn cho trang TRƯỚC keydown của chính phím ấy, và xterm.js bỏ
    /// mọi lần chèn thường tới lúc còn phím đang giữ hay ngay sau một dấu cách; phần soạn vừa chốt thì nó luôn đọc.
    case composed

    /// Ô không cho biết con trỏ và chữ thật của nó: những gì nó trả lời không nói gì về dòng đang gõ.
    var isBlind: Bool { self == .lastInsert || self == .window || self == .before || self == .steps || self == .composed }
}

/// Nối Engine với một ô nhập liệu: quyết định cho phím đi qua, thay văn bản hay dùng marked text,
/// và phát hiện khi văn bản bị thay đổi bởi thao tác mà bộ gõ không thấy (Cmd+A, Cmd+Z, chuột...).
public final class Session {
    public let engine = Engine()
    private var marked = false   // từ hiện tại dùng marked text (gạch chân)
    /// Chế độ gạch chân: phần đầu của từ đã nằm hẳn trong ô nhập liệu (với terminal: đã gửi xuống shell).
    /// Marked text chỉ là phần còn lại của từ. Xem `showMarked`.
    private var committed = ""
    /// Chế độ gạch chân: marked text đang hiện (phần sau `committed`).
    private var preedit = ""
    /// Chế độ gạch chân: từ đang gõ đã chốt vì không còn thay đổi được nữa; các chữ cái còn lại của từ đi thẳng.
    private var literalTail = false
    /// Chế độ gạch chân trong terminal: chốt sớm phần không còn đổi được (xem `handle(earlyCommit:)`).
    private var earlyCommit = false
    /// Số ký tự của từ đã chốt (`literalTail`) còn trên dòng.
    private var literalLength = 0
    /// Các phụ âm của từ đã chốt, khi cả từ chỉ có phụ âm và chưa xoá gì: chữ d gõ tiếp còn có thể thành đ (VNĐ, TGĐ). nil: không.
    private var literalConsonants: String?
    /// Terminal kiểu `.deferred`: chuỗi xoá + chữ mới chờ gửi sau keyDown; `pendingSerial` bỏ lần gửi đã cũ.
    /// Chỉ coi là xong khi marked text rỗng đã biến mất (ứng dụng đã nhận chuỗi): xem `settlePending`.
    private var pending: String?
    private weak var pendingClient: AnyObject?
    private var pendingSerial = 0
    /// Kiểu `.lastInsert`: phím đang xử lý đi đường này; chữ gõ ra có chắc đang vào dòng không; từ đang gõ đã được bộ gõ sửa một lần.
    private var lastInsertStyle = false
    /// Kiểu `.window`: phím đang xử lý đi đường này. Con trỏ ô báo là của ký tự giữ chỗ, không phải của tài liệu.
    private var windowStyle = false
    /// `TerminalStyle.isBlind` của phím đang xử lý.
    private var blindStyle = false
    private struct Spot {
        let x: Double, y: Double
        init(_ x: Double, _ y: Double) { (self.x, self.y) = (x, y) }
        func same(_ other: Spot) -> Bool { abs(x - other.x) < 1 && abs(y - other.y) < 1 }
    }
    /// Ô tự vẽ sửa chữ thẳng được (`.before`, `.steps`): con trỏ trên màn hình lúc phím trước tới, và lúc tay đã nghỉ sau nó. Xem `drawnKey`.
    private var drawnCaret: Spot?
    private var drawnRest: Spot?
    private var drawnSerial = 0
    private var drawnStyle = false
    /// Phím trước được bộ gõ xử lý (sửa chữ); từ phím trước tới giờ ứng dụng đã tự xử lý ⌫ hay mũi tên.
    private var drawnEdited = false
    private var drawnSlipped = false
    /// Con trỏ ấy đã thấy chạy theo chữ: ứng dụng báo chỗ thật của nó.
    private var drawnFollows = false
    /// Chỗ con trỏ lúc nó đứng trước ký tự thứ mấy của dòng, đo được khi gõ qua (nil: chưa đo được). Chữ rộng hẹp khác nhau thì đây là cách duy nhất biết con trỏ đã lùi mấy chữ.
    private var drawnPlaces: [Spot?] = []
    /// Số ký tự đứng trước con trỏ, kể từ đầu dòng.
    private var drawnColumn: Int { typedLine.trimmed + typedLine.text.unicodeScalars.count + (onLine ?? engine.displayed).unicodeScalars.count }
    /// Tới lúc này thì lời "chốt từ đang soạn" của ứng dụng chỉ là hệ quả của phím vừa rồi (`commitRequested`).
    private var drawnMoved = -Double.infinity
    private var insertEvidence = InsertEvidence()
    private var insertOwned = false
    /// Chữ của lần chèn gần nhất, theo bộ gõ; rỗng: không biết, hay nó không còn đứng ngay trước con trỏ.
    private var insertChunk = ""
    /// Mọi chữ bộ gõ đang theo dõi trên dòng đều gõ SAU lần ⌫ gần nhất: từ ấy bắt đầu lại ngay sau nó.
    private var insertAnew = false
    /// Phím (`insertSerial`) bỏ dở từ gần nhất.
    private var insertDropped = 0
    /// Con trỏ vừa dời bằng mũi tên tới một chỗ bộ gõ biết rõ chữ đứng trước nó (chỉ cho phím kế tiếp).
    private var insertMoved = false
    /// Chỗ trên màn hình của đầu dòng đang theo dõi (`typedLine`): cộng thêm số cột là chỗ con trỏ phải đứng.
    private var insertOrigin: (x: Double, y: Double)?
    /// Chỗ ấy đã được thấy lúc tay nghỉ (chương trình in lại xong): không chỉ suy ra từ một con trỏ có thể còn đang chạy theo tay gõ.
    private var insertFirm = false
    private var insertKeyAt = -Double.infinity
    private var insertSerial = 0
    /// Lúc bộ gõ ghi xuống shell lần cuối (terminal). Dùng để phân biệt "chữ chưa kịp in lại" với "con trỏ đã
    /// bị phím khác (không qua bộ gõ) dời đi" — xem `guardCursor`.
    private var termLastWrite = 0.0
    /// Lúc bấm Backspace gần nhất (terminal có phím lặp không qua bộ gõ), xem `handle(repeatDelay:)`.
    private var lastBackspaceAt: Double?
    /// Terminal: chữ của từ đang gõ thật sự nằm trên dòng, khi khác `engine.displayed` — phím đã đi nguyên văn vì
    /// chưa chắc có phím nào đi vòng bộ gõ không (`KeyGap.unsure`). nil nếu khớp.
    private var onLine: String?
    /// iTerm2 / Terminal.app, lúc sổ phím chưa chắc (`.unsure…`): hoặc không có phím nào đi vòng (từ cũ vẫn đúng), hoặc
    /// có (vd. ⌫ ở Terminal.app) và từ thật bắt đầu từ các ký tự gõ sau đó. Xem `Suspect`, `judgeSuspect`.
    private var suspect: Suspect?
    /// Màn hình đã cho thấy tác dụng của các phím chưa thấy (`judgeSuspect`): các phím sau mà sổ phím vẫn báo cùng số dư
    /// (`.unsureSteady`, không có phím chưa thấy mới) coi là chắc.
    private var suspectSettled = false
    /// Các từ đã gõ xong còn đứng trước con trỏ, kèm các phím đã gõ ra chúng — để ⌫ lùi về là gõ tiếp, đổi dấu được (`TypedLine`).
    private var typedLine = TypedLine()
    /// Terminal: ngay trước con trỏ là chữ của một từ không nạp lại được (dài quá…): các chữ gõ tiếp là gõ giữa từ đó, đi nguyên văn.
    private var literalWord = false

    /// Từ lúc sổ phím báo có phím chưa thấy: dòng lúc đó, và các ký tự đã đi nguyên văn kể từ đó.
    private struct Suspect {
        /// Chữ của từ nằm trước con trỏ ngay trước phím đầu tiên của lúc chưa chắc (nếu không có phím nào đi vòng).
        var oldLine: String
        /// Các ký tự đã đi nguyên văn từ đó (gồm cả ký tự của phím đó).
        var raw: [Character] = []
        /// Chắc chắn có phím đi vòng / click (`.bypassed`), không chỉ là sổ phím chưa biết: sổ phím báo sạch sau đó không
        /// chứng minh được từ cũ còn đúng — chỉ màn hình quyết định.
        var bypassKnown = false
        /// Chỉ các ký tự từ `raw[proofFrom]` là bằng chứng (`judgeSuspect`). Phím mà sổ phím báo có phím chưa thấy mới
        /// (`.unsure`): phím đi vòng bấm ngay sau phím đó (trước lúc bộ gõ đọc bộ đếm) được ứng dụng xử lý SAU nó — màn hình in
        /// lại ký tự của nó (và các ký tự trước) chưa chứng minh gì; phải có ký tự gõ sau đó. (`.bypassed`: phím đi vòng đã chắc
        /// là trước phím đó.)
        var proofFrom = 0
    }
    /// iTerm2 / Terminal.app: shell in lại chậm bao lâu, đo từ chính các lần gõ (`EchoClock`, `probeEcho`).
    private(set) var echo = EchoClock()
    /// Lịch đo thời gian in lại (`probeEcho`).
    private var probe = EchoProbe()
    /// Mỗi lần đo là hai lần hỏi ứng dụng (đồng bộ, ngoài keyDown): chỉ đo khi còn có ích.
    private struct EchoProbe {
        /// Chuỗi đo đang chạy (chuỗi cũ thấy khác thì thôi).
        var serial = 0
        var running = false
        /// Mốc đầu của chuỗi đang chạy, và mốc sẽ xem kế tiếp (các mốc từ `start` tới trước nó đã xem mà chưa thấy chữ).
        var start = 0, next = 0
        /// Mốc đầu của chuỗi sau: ngay dưới mốc gần nhất thấy chữ — khỏi xem lại các mốc chắc chắn chưa có gì.
        var from = 0
        /// Số chuỗi liền nhau không thấy chữ trong 32 ms, kể từ lần thấy gần nhất.
        var misses = 0
        /// Thôi đo cho tới khi `guardCursor` thấy màn hình khớp (ứng dụng toàn màn hình, ô mật khẩu, shell in rất chậm).
        var idle = false
        /// Không bắt đầu chuỗi mới trước lúc này.
        var notBefore = -Double.infinity
    }
    /// Terminal đã từng báo con trỏ thật (vị trí khác 0: iTerm2, Terminal.app). Chưa từng mà đã báo 0 / không biết nhiều lần
    /// (Ghostty, Rex, Muxy, kitty…) thì thôi hỏi — xem `readCursor`.
    private var screenSeen = false
    private var blindReads = 0
    private var blindSkips = 0
    /// Phím đang xử lý (`handleTerminal`) đã đọc con trỏ chưa, và màn hình có đọc được không: các bước sau của cùng phím dùng
    /// lại, khỏi hỏi lại ứng dụng (mỗi lần hỏi là một lần chờ ứng dụng trả lời trong keyDown).
    private var keyScreen: Bool?
    /// Thời gian ứng dụng xử lý xong một phím đi vòng bấm ngay sau phím trước (xem `judgeSuspect`).
    private static let processingMargin = 0.01
    /// Kiểu `.deferred` (Ghostty): gửi lần sửa sau bấy nhiêu giây kể từ lúc trả lời phím, không gửi ngay.
    /// Gửi ngay thì có lúc chuỗi tới Ghostty khi nó vẫn còn trong keyDown của chính phím đó (còn đang chờ trả
    /// lời của bộ gõ): chuỗi bị gom làm chữ của phím, rồi bị bỏ vì mở đầu bằng DEL — IME Lab: mất 4 trên ~90
    /// lần sửa khi gửi ngay, không mất lần nào khi gửi trễ ~1 ms. Phím kế tiếp tới trước hạn thì lần sửa được
    /// gửi ở đầu phím đó (`settlePending`), nên trễ này không làm sai thứ tự.
    public static let defaultDeferDelay = 0.005
    public static var deferDelay = defaultDeferDelay   // IME Lab đổi được (bản Debug)
    private var anchor = 0       // vị trí bắt đầu của từ đang gõ
    private var qtApp = false    // ô nhập liệu thuộc ứng dụng Qt (xem `replace`)
    private var inTerminal = false   // phím gần nhất được xử lý theo cách gõ terminal (`handle(terminal:)`)
    /// Vừa xoá lùi khi không có từ nào đang gõ (vd. "hoir " → xoá " " và "r" → còn "hoi"): ở phím chữ tiếp
    /// theo, đọc lại từ trước con trỏ để gõ tiếp (gõ "r" → "hỏi") thay vì bắt đầu từ mới.
    private var continueWordOnNextChar = false
    /// Từ đang gõ là một từ có sẵn trên màn hình, được nhận lại vì con trỏ vừa tới ngay sau nó bằng cách khác với gõ liền (mũi tên, click, Home / End,
    /// dán, ô vừa được focus): chữ của nó lúc ấy, và các phím gõ thêm từ đó — chừng nào chưa phím nào sửa vào nó. Phím dấu thì sửa nó như chưa hề
    /// rời đi ("lớn ", ←, 2 ra "lờn"). Gõ thêm chữ mà cả hai không còn là một âm tiết thì phần gõ thêm là một từ mới dính ngay sau nó ("xin" rồi
    /// "cha2o" ra "xinchào") — xem `process`.
    private var adopted: Adopted?
    /// `base`: chữ của từ lúc được nhận lại; `keys`: các chữ gõ thêm từ đó; `shown`: chữ đang trên màn hình — dấu thanh của `base` có thể đã dời theo chữ gõ
    /// thêm ("hòa" + "c" là "hoàc"). `split`: `keys` đã là một từ riêng đứng ngay sau `base`, từ phím kế tiếp chỉ còn theo dõi nó.
    private struct Adopted {
        let base: String
        var keys: String
        var shown: String
        var split = false
        init(_ base: String, keys: String = "") {
            self.base = base
            self.keys = keys
            shown = base + keys
        }
    }
    /// Phím ngay trước là một ký tự không thuộc từ nào (dấu cách, dấu câu): trước con trỏ chắc chắn không phải chữ của một từ, khỏi đọc ô.
    private var afterSeparator = false
    /// Con trỏ đứng ở đâu ngay trước khi ký tự ấy vào ô; nil: không biết. Từ kế tiếp bắt đầu ở chỗ khác thì con trỏ đã bị dời (click bộ gõ không thấy).
    private var separatorAt: Int?
    /// Gõ trực tiếp: con trỏ ô báo lúc phím gần nhất không ra chữ (mũi tên, phím tắt…) tới, trước khi ứng dụng xử lý nó, và lúc đó.
    private var leftAt: (location: Int, time: Double)?
    /// Phím sắp xử lý không kèm ⇧ (`handle` nhận ⇧← như ←). GTVInput đặt trước mỗi `handle`.
    public var keyUnshifted = true
    /// Bộ gõ vừa được gắn vào một ô mà ứng dụng gắn MUỘN (xem `resumeTypedBeforeAttach`): ở phím kế tiếp — và chỉ phím đó —
    /// đọc tối đa ngần này chữ cái đứng ngay trước con trỏ làm phần đầu của từ đang gõ.
    private var adoptBeforeCaret: Int?

    /// Phím sắp xử lý là phím ĐẦU TIÊN bộ gõ thấy ở một ô vừa được gắn, và ô thuộc loại gắn bộ gõ muộn: WebKit (WKWebView —
    /// Dorion và các ứng dụng Tauri khác, Safari) chỉ đưa phím cho bộ gõ khi tiến trình giao diện đã biết ô đang soạn được;
    /// ô được trang tự focus (Discord: chọn kênh xong ô soạn tin nhận focus) thì nó chỉ biết SAU ký tự đầu tiên người dùng gõ
    /// — ký tự đó đi thẳng vào trang, không qua bộ gõ nào (nhật ký máy người dùng 2026-12-16, Dorion: `activateServer` của ô
    /// tới 23–39 ms trước khi phím THỨ HAI xử lý xong; phím đầu không hề tới bộ gõ; "d9a38ng" ra "d9ẳng". IME Lab dựng lại
    /// được đúng chuỗi sự kiện đó ở Safari — `LATE_ATTACH_TESTS`). Bộ gõ nhận chữ cái đứng ngay trước con trỏ làm phần đầu
    /// của từ, như đã thấy nó được gõ: "d" + "9" → "đ". GTVInput chỉ gọi khi phím này được bấm trước lúc ô được gắn.
    ///
    /// Chỉ nhận khi đó là 1 tới `maxLetters` chữ cái ASCII đứng một mình (trước nó không phải chữ cái) và nạp được vào bộ máy
    /// gõ — phím lọt ra ngoài chỉ có thể là một hai phím gõ trong mấy chục mili giây trước khi ô được gắn. Dài hơn, có dấu sẵn,
    /// hay có chữ số: là chữ có từ trước, không đụng tới. Không sửa gì trên màn hình ở bước này; chỉ phím dấu người dùng gõ
    /// sau đó mới đổi chữ, như khi gõ liền một từ.
    public func resumeTypedBeforeAttach(maxLetters: Int) { adoptBeforeCaret = maxLetters }
    /// Ô nhập liệu đã từng báo đúng là đang có marked text của bộ gõ (`hasMarkedText`): từ đó, không thấy marked text nữa nghĩa
    /// là ứng dụng đã tự chốt / bỏ nó. Ô không báo (hay báo sai) thì không bao giờ dựa vào dấu hiệu này.
    private var markedReported = false
    /// Gõ trực tiếp: không còn biết chắc từ đang gõ nằm đâu (ô không cho biết con trỏ thật — Qt5 luôn báo 0; bộ đệm phía ứng
    /// dụng chưa cập nhật — Chromium / Electron khi trang xử lý chậm): các chữ còn lại của từ đi nguyên văn tới hết từ. Không
    /// đoán, nên không bao giờ thay sai chỗ (chữ ở giữa từ thành "ư", xoá mất chữ sau từ).
    private var untracked = false
    /// Cài đặt của phím gần nhất đi đường gõ trực tiếp / soạn từ (`resync`).
    private var directOptions: EngineOptions?
    /// Số ký tự của từ đã đi nguyên văn kể từ lúc bật `untracked`. ⌫ hết chừng đó ký tự thì người dùng đang gõ lại: gỡ cờ, gõ
    /// tiếp như thường (không thì xoá từ rồi gõ lại vẫn ra phím gõ thô).
    private var untrackedLength = 0
    /// Con trỏ ô báo lúc bật `untracked`. Ô báo chậm thì con trỏ nó báo chỉ có tiến: nghỉ tay một nhịp mà nó đứng TRƯỚC chỗ
    /// này là chữ đã bị xoá (gửi tin nhắn bằng ⏎ mà bộ gõ không thấy) hay con trỏ đã bị dời — từ đi nguyên văn không còn đó.
    private var untrackedFrom: Int?
    /// Gõ trực tiếp: phím kết thúc từ vừa rồi tới khi ô còn báo chậm (xem `lostTrack`), và con trỏ ô báo lúc đó. Đầu từ sau mà ô
    /// vẫn báo đúng con trỏ ấy thì nó chưa báo gì thêm — vị trí đọc được là của bản chụp cũ: từ đó đi nguyên văn. Ô đã báo
    /// con trỏ khác thì gõ như thường.
    /// Chỉ tin trong một nhịp gõ (`lagPause`): nghỉ tay rồi mà con trỏ vẫn đó thì nó là con trỏ thật (tin nhắn một chữ vừa gửi, ô
    /// lại rỗng như trước).
    private var staleAt: Int?
    /// Gõ trực tiếp: phím trước đi thẳng (ứng dụng tự chèn chữ) và vị trí con trỏ đọc được lúc đó — ở phím sau, con trỏ phải
    /// đã nhích.
    private var passedAt: Int?
    /// Lúc phím đó đi thẳng.
    private var passedWhen = 0.0
    /// Ô gõ trực tiếp báo chậm tới đâu thì còn tin là "chưa báo kịp": quá chừng này mà con trỏ vẫn ở chỗ cũ là chữ đã bị xoá thật
    /// (hay người dùng đã tự dời con trỏ — không ai click rồi gõ tiếp trong chừng đó).
    private static let directLag = 0.15
    /// Một đợt ô báo chậm (`laggyUntil`) kéo dài chừng này kể từ bằng chứng gần nhất; ngừng gõ `lagPause` thì từ sau lại được
    /// theo dõi (ô đã có thời gian báo).
    private static let lagEpisode = 1.0
    private static let lagPause = 0.3
    /// Lúc phím gần nhất của đường gõ trực tiếp.
    private var directKeyAt = -Double.infinity
    /// Ô vừa cho thấy nó đang báo chậm hơn phím (bằng chứng chắc: con trỏ không nhích sau phím đi thẳng, chữ ô cho đọc là một
    /// trạng thái cũ của từ…): tới lúc này, từ nào gõ liền tay ngay sau dấu cách của từ trước đều đi nguyên văn. Khi ô chậm đều
    /// vài phím, bản chụp cũ của nó tự khớp với chính nó — từ lặp lại ("ba ba2") trông y như đã báo kịp, sửa theo là sửa vào từ
    /// trước. Ngừng gõ một nhịp (`lagPause`) là hết.
    private var laggyUntil = -Double.infinity
    /// Từ bị bỏ dở vì ô báo chậm (`loseTrack`) và mọi phím gõ tiếp ngay sau nó, tất cả đã đi nguyên văn (xem `payDirectDebt`).
    private struct DirectDebt {
        /// Từ ấy ngay trước phím đầu tiên đi nguyên văn; các phím từ đó (nil: ⌫ xoá một chữ của từ ĐÁNG RA phải có, như lúc máy êm).
        private var base: Engine
        private var keys: [Character?] = []
        /// Chữ phải đang nằm ngay trước con trỏ khi mọi phím đã vào ô, và phần của nó đã có từ trước lúc bỏ dở.
        private(set) var page: String
        private let before: Int
        /// Con trỏ ô báo lúc ấy, và chỗ con trỏ thật phải đang đứng (nil: không biết).
        private(set) var from: Int
        private(set) var real: Int?
        /// Đã có ⌫, hay ô vừa bị xoá bớt: con trỏ không chỉ có tiến, nên chỗ nó đứng không còn nói được đủ phím hay chưa. Chưa gõ thêm được mấy chữ (`since`)
        /// thì chữ của sổ phải bắt đầu đúng ở đầu một từ mới là nó ("aaa" mà ⌫ còn trên đường cũng kết thúc bằng "aa").
        var erased = false
        private var since = 0
        /// Con trỏ ô báo lần gần nhất, và lúc nó nhích tới đó.
        var seen: Int
        var seenAt: Double
        let openedAt: Double
        /// Chữ của ô (từ đầu từ bị bỏ dở) sau mỗi phím trước phím cuối, và lúc phím cuối tới.
        private var past: [String]
        var lastKeyAt: Double

        init(_ word: Engine, reported: Int, real: Int?, past: [String], now: Double) {
            base = Engine()
            base.become(word)
            page = word.displayed
            before = page.utf16.count
            self.real = real
            from = min(reported, real ?? reported)
            erased = real.map { $0 < reported } ?? false
            seen = reported
            seenAt = now
            openedAt = now
            self.past = past
            lastKeyAt = now
        }

        /// Số đơn vị ô phải có thêm so với lúc bỏ dở, và chỗ con trỏ phải đứng (nil: không biết) khi mọi phím đã vào ô.
        private var added: Int { page.utf16.count - before }
        var end: Int? { real.map { $0 + added } }

        /// Con trỏ ô báo cho thấy mọi phím đã vào ô.
        func arrived(at caret: Int) -> Bool { erased || caret >= from + added }

        /// Ô từng cho thấy đúng từng ấy chữ ở một phím trước (gõ nhầm rồi ⌫, hay ⌫ rồi gõ lại đúng chữ vừa xoá): thấy nó chưa nói được các phím sau đó đã
        /// tới nơi.
        var ambiguous: Bool { past.contains(page) }

        mutating func add(_ ch: Character) {
            past.append(page)
            page.append(ch)
            keys.append(ch)
            since += 1
        }

        /// ⌫: ô xoá ký tự cuối của nó, từ đáng ra phải có thì mất chữ cuối của NÓ ("ho5" rồi ⌫ là "h", dù trong ô mới còn "ho"). false: không còn chữ nào của sổ.
        mutating func erase() -> Bool {
            guard !page.isEmpty else { return false }
            past.append(page)
            page.removeLast()
            erased = true
            since = 0
            let whole = text(keys)
            if let last = keys.last, last != nil, text(Array(keys.dropLast())) == String(whole.dropLast()) { keys.removeLast() } else { keys.append(nil) }
            return !page.isEmpty
        }

        /// Chữ phải có: của những từ đã hết (kèm dấu cách, dấu câu), và từ còn dở.
        func settled() -> (done: String, word: Engine) { settled(keys) }
        private func text(_ keys: [Character?]) -> String {
            let (done, word) = settled(keys)
            return done + word.displayed
        }
        private func settled(_ keys: [Character?]) -> (done: String, word: Engine) {
            let word = Engine()
            word.become(base)
            var done = ""
            for key in keys {
                if let ch = key {
                    guard word.process(ch) == nil else { continue }
                    done += word.finishWord().text
                    done.append(ch)
                } else if !word.isEmpty {
                    _ = word.backspace()
                } else if !done.isEmpty {
                    done.removeLast()
                }
            }
            return (done, word)
        }

        /// Chữ ô cho đọc ngay trước con trỏ `sel`, nếu nó đúng là chữ của sổ.
        func matches(_ sel: (location: Int, length: Int), _ client: TextClient) -> String? {
            let n = page.utf16.count
            guard n > 0, sel.length == 0, sel.location >= n, let shown = client.text(location: sel.location - n, length: n), Self.same(shown, page) else { return nil }
            if erased, since < 3, sel.location > n, client.text(location: sel.location - n - 1, length: 1)?.last.map({ Session.continuesWord($0) }) ?? true { return nil }
            return shown
        }

        /// (contenteditable: dấu cách cuối dòng là dấu cách không ngắt.)
        private static func same(_ shown: String, _ text: String) -> Bool {
            shown.utf16.count == text.utf16.count && zip(shown.utf16, text.utf16).allSatisfy { $0 == $1 || ($0 == 0xA0 && $1 == 0x20) }
        }

        /// Ngay trước con trỏ chỉ còn phần cuối của sổ, đứng trọn ở đó (đầu ô, hay sau một ký tự không thuộc từ nào): ô vừa bị xoá trắng (tin đã gửi, có khi
        /// cùng vài chữ đầu của tin sau), hay đã bỏ mất chữ đứng trước. Phải thấy đủ các chữ đi nguyên văn, hay ít nhất ba chữ cuối. nil: không phải thế, hay
        /// chưa chắc phím cuối đã tới nơi ("ba", ⏎, "aa" lúc mới có một "a").
        func remainder(at sel: (location: Int, length: Int), _ client: TextClient) -> String? {
            let all = Array(page), n = min(page.utf16.count + 1, sel.location)
            guard sel.length == 0, n > 0, arrived(at: sel.location), let near = client.text(location: sel.location - n, length: n).map(Array.init) else { return nil }
            var m = 0
            while m < all.count, m < near.count, Self.same(String(near[near.count - 1 - m]), String(all[all.count - 1 - m])) { m += 1 }
            guard m > 0, m < all.count, m >= min(max(added, 1), 3), m < near.count ? !Session.continuesWord(near[near.count - 1 - m]) : n == sel.location else { return nil }
            for less in 1...(all.count - m) where all[(all.count - less - m)..<(all.count - less)].elementsEqual(all.suffix(m)) { return nil }
            return String(all.suffix(m))
        }

        /// Trong ô chỉ còn `raw`, ngay trước con trỏ `caret`: các phím ấy là một chuỗi mới, gõ từ đầu.
        func startingOver(_ raw: String, at caret: Int) -> DirectDebt {
            let word = Engine(options: base.options)
            word.capsLock = base.capsLock
            var debt = DirectDebt(word, reported: caret - raw.utf16.count, real: nil, past: [], now: openedAt)
            debt.page = raw
            debt.keys = Array(raw)
            debt.erased = erased
            debt.since = since
            debt.seen = seen
            debt.seenAt = seenAt
            debt.lastKeyAt = lastKeyAt
            return debt
        }

        /// Con trỏ ô báo đang ở giữa chừng: một phần đầu của các chữ đi nguyên văn đã vào ô. nil: chưa chữ nào.
        func partly(at sel: (location: Int, length: Int), _ client: TextClient) -> Bool? {
            let landed = sel.location - (real ?? from)
            guard sel.location >= from, landed < added else { return false }
            if landed <= 0 { return nil }
            guard let shown = client.text(location: sel.location - landed, length: landed) else { return false }
            return page.hasPrefix(shown) || page.dropFirst(before).hasPrefix(shown) || String(page.prefix(before + landed)).hasSuffix(shown)
        }
    }
    private var directDebt: DirectDebt?
    /// Chữ của từ đang gõ trong ô sau mỗi phím của nó: ô cho thấy một trạng thái cũ thì nó đang báo chậm, không phải con trỏ bị dời.
    private var directStates: [String] = []
    /// Chỗ con trỏ thật phải đứng sau phím vừa rồi (dấu cách, dấu câu, ⌫, ← →), tính từ các phím chứ không từ con trỏ ô báo (nil: không biết); và chỗ ấy lúc
    /// phím đang xử lý vừa tới.
    private var directCaret: Int?
    private var caretAtKey: Int?
    /// Số phím vừa gõ liền tay có thể còn kéo con trỏ lùi lại (⌫, ←; phím tắt thì không biết bao xa), và số ấy lúc từ đang gõ bắt đầu.
    private var directBacks = 0
    private var backsBeforeWord = 0
    private static let farBack = 1_000_000
    /// Phím vừa rồi là ⏎: chỗ con trỏ thật đứng trước nó. Xuống dòng thì con trỏ đi quá chỗ ấy, gửi tin thì ô rỗng.
    private var directEntered: Int?
    private var directDebtSerial = 0
    private static let directDebtLimit = 400
    /// Từ đang gõ trước phím đang xử lý (gõ trực tiếp).
    private let wordBeforeKey = Engine()
    /// Chữ ô cho đọc ở lần thay vừa hỏng (đúng vị trí mà khác chữ bộ gõ nhớ), xem `perform`.
    private var replaceMismatch: String?
    /// Phím ngay trước là dấu cách kết thúc một từ đang theo dõi (dấu cách đó đi thẳng): ô đã báo kịp thì ngay trước con trỏ là
    /// chính dấu cách ấy. (Chỉ sau một TỪ: "- ", "1. ", "# " ở đầu dòng thì ô có thể tự đổi thành dấu đầu dòng / đề mục.)
    private var spaceMark = false
    /// Lần thay gần nhất của bộ gõ trong từ đang gõ: từ trước (`from`) và sau (`to`) lần thay. Bộ đệm phía ứng dụng chưa có
    /// lần thay đó thì vẫn cho đọc `from` (xem `staleWord`).
    private var lastEdit: (from: String, to: String)?
    /// Gõ trực tiếp: ⌫ đi thẳng khi không còn từ đang gõ, và vị trí con trỏ lúc đó — ở chữ sau, nếu con trỏ chưa lùi thì ô chưa
    /// xử lý xong ⌫: không đọc lại từ trước con trỏ (`continueWordOnNextChar`) từ bản chụp cũ.
    private var deletedAt: Int?
    /// Gạch chân: ô chỉ giữ một lần chèn chữ cho mỗi phím (GTK) hoặc nuốt phím ngay sau lần chốt (winit) — chốt từ cùng chữ của
    /// phím kết thúc từ trong một lần `insertText` (xem `handle(combinedCommit:)`).
    private var combinedCommit = false
    /// Gạch chân: ô báo đúng `hasMarkedText` ngay từ đầu (GTK) — không cần chờ thấy nó báo một lần (`markedReported`).
    private var trustMarked = false
    /// Gạch chân: sau mỗi lần chốt phải gỡ marked text, không thì ô nuốt phím kế tiếp (winit: trạng thái "vừa chốt" chỉ được
    /// dọn trong chính lần xử lý phím) — cả lần chốt ngoài lúc xử lý phím (`commit`: ngừng gõ, nhấn ⌘ / ⌃ / ⌥, đổi chế độ…).
    private var clearAfterCommit = false
    /// Gạch chân: chữ của phím gõ lúc không có từ nào đang soạn (dấu cách, dấu câu, số) cũng đưa vào ô bằng một lần chốt của bộ
    /// gõ, không để phím đi thẳng (xem `handle(plainViaCommit:)`).
    private var plainViaCommit = false
    /// Phím gần nhất được xử lý theo đường của ô web Chromium (`handleWeb`).
    private var inWeb = false
    /// Ô web đang gõ là terminal xterm.js (`TextClient.isWebTerminal`): gõ kiểu terminal, không đọc màn hình. Quyết định ở đầu
    /// mỗi từ — ứng dụng Electron có cả ô terminal lẫn ô web thường (ô chat, ô tìm), và focus đổi giữa chúng mà bộ gõ không
    /// được gắn lại.
    public private(set) var webTerminal = false
    /// Phím ra chữ gần nhất ở ô vừa trả lời là ô thường: gõ liền tay (chưa quá `webPlainFor` giây, không có phím không ra chữ
    /// hay click nào xen giữa) thì các từ kế tiếp không hỏi lại — mỗi lần hỏi là một lần chờ trang trả lời.
    private var webPlainKeyAt = -Double.infinity
    private static let webPlainFor = 0.7
    /// Đầu từ đang gõ, ô chưa nói được nó có phải terminal không (rỗng, chưa gõ gì vào): hỏi lại ở lần sửa đầu của từ, khi các
    /// ký tự đầu của chính từ này đã đi thẳng vào ô (`webEdit`).
    private var webTerminalUndecided: TerminalStyle?
    /// Ô web của trình duyệt (không phải Orca), lần sửa đầu của từ: có bằng chứng ô nuốt phím thì gõ kiểu terminal; không có dấu hiệu
    /// gì thì đi đường ô web ngay, đúng như khi không hỏi; có dấu hiệu mà chưa có bằng chứng (`SwallowedKeysWatch.verdict`,
    /// `GeckoSwallowWatch.likely`) thì phím đi nguyên văn rồi từ được sửa ngay khi biết.
    public var webTerminalStrict = false
    /// Từ đang gõ ở ô web đã có lần sửa (hay ⌫) đi đường ô web: chữ trên trang không còn chắc là đúng các phím đã gõ.
    private var webWordEdited = false
    /// Chữ định gõ của từ vừa thành "còn nợ" (`webShadowCarry`).
    private var webCarried: String?
    /// Chữ từ vừa kết thúc phải có (`endWebWord`).
    private var webEndedWord: String?

    /// Trình duyệt: SỔ DÒNG LỆNH của giả thuyết "ô này là terminal vẽ trong trang", cho các từ gõ từ lúc
    /// ô TRÔNG NHƯ ô nuốt phím mà chưa có kết luận. Mở ở lần sửa đầu tiên của một từ ở ô như vậy (`handleWeb`), sống qua
    /// nhiều từ, tới khi có kết luận (ô nuốt phím: sửa lại mọi thứ trên dòng lệnh — `webFieldSwallows` ở Gecko, `repairWebWord` ở
    /// Chromium; ô giữ chữ: bỏ — `webFieldKeeps`) hay có việc bộ gõ không biết tác dụng (⏎, ⇥, mũi tên, phím tắt, click).
    /// `line`: đúng những gì các từ đó đã để lại trên dòng lệnh nếu ô là terminal. Terminal vẽ trong trang (wterm của
    /// fx.sh) in mọi keydown có `key` dài một ký tự rồi CHẶN phím đó, và nhận thêm mọi chữ tới qua sự kiện nhập.
    ///
    /// Chromium (render_widget_host_view_cocoa.mm, `keyEvent:`; ghi lúc hết phím, `webLineEndKey`):
    /// - lần thay CÓ vùng: phím vẫn được phát như keydown thường, in ký tự của PHÍM; còn chữ thay thì tuỳ chỗ vùng bắt đầu. Blink đặt
    ///   vùng chọn trước rồi mới chèn, vùng nằm ngoài chữ của ô thì bỏ cả lần thay (`InputMethodController::ReplaceTextAndKeepSelection`).
    ///   Ô nhập ẩn của terminal (textarea) rỗng nhưng luôn có một dấu xuống dòng giữ chỗ không hiện ra: vùng bắt đầu ở 0 / 1 là hợp lệ
    ///   — chữ tới trang một lần ("d9" ra "dđ9") —, xa hơn thì không có gì tới (`webRangedReach`; đo ở trang chép và ở fx.sh thật, IME
    ///   Lab 48770565685, 50986529843, 50989204367: cùng một bản Helium in "dđ9a3ảẳ8ng" ở ô vừa mở, và chỉ in phím thô khi bộ đệm còn
    ///   chuỗi cũ nên vùng bắt đầu ở 5). Hợp lệ rồi thì terminal có in chữ ấy không còn tuỳ trang (xterm.js giữ nó trong ô nhập, không
    ///   in) — chỉ biết khi trang báo về (`TextClient.webRangesPrinted`). Nên sổ giữ hai bản: `line` có, `bare` không có các chữ ấy;
    /// - các lần chèn không vùng trong một phím, kể cả ký tự của chính phím nếu bộ gõ trả phím, được gom tới hết keyDown. Gom được từ
    ///   hai đơn vị trở lên: keydown mang mã 229 (terminal bỏ qua), chuỗi tới một lần. Một đơn vị: keydown thường — terminal in ký
    ///   tự của PHÍM và chặn, chữ vừa gom bị bỏ;
    /// - phím bộ gõ giữ lại mà không gửi gì: keydown thường — một lần;
    /// - lần gửi ngoài phím: một lần.
    ///
    /// Gecko:
    /// - phím đi thẳng: keydown của nó — một lần;
    /// - phím bộ gõ GIỮ lại mà không gửi gì trong phím: Gecko vẫn phát keydown thường — một lần (IME Lab 50118193858: phím
    ///   "2" bị giữ rồi chèn lại sau ra "cha22o");
    /// - lần gửi ĐẦU của bộ gõ trong một phím: Gecko phát keydown của phím với `key` = chính chuỗi đó (`KeyEventState::
    ///   InitKeyEvent(…, mInsertString)`). Chuỗi một ký tự: terminal in nó ở keydown và chặn phím — lần THAY có vùng còn tới
    ///   thêm qua lệnh chèn chữ (HAI lần: "dđđaảảẳẳng"), lần CHÈN không vùng đi đường keypress, bị bỏ theo keydown đã chặn
    ///   (một lần). Phím đã bị chặn thì tới hết phím: lần chèn không vùng không tới nữa, và ký tự của chính phím — nếu bộ
    ///   gõ trả phím — MẤT ("vie65t" ra "vie66t": "6" bị giữ, in ở keydown; chèn lại ở đầu phím "5", in lần nữa; "5" mất).
    ///   Chuỗi dài hơn một ký tự: terminal bỏ qua keydown ấy, chuỗi tới một lần, phím không bị chặn.
    ///   xterm.js cũng in nó ở keydown rồi chặn, nhưng bỏ qua sự kiện nhập tới lúc phím còn giữ: lần thay ấy chỉ ra MỘT lần (`bare`);
    /// - lần gửi ngoài phím (hẹn giờ), hay trong phím vừa chốt chữ cái của lần dò: một lần.
    /// (Đối chiếu từng hàng với lượt tắt theo dõi trên Firefox / Zen / LibreWolf thật — IME Lab 50205357959; mô hình của
    /// bài thử `testModelMatchesTheRealControlArm` dựng lại đúng các hàng đó.)
    /// `done`: chữ PHẢI có của phần đã xong — các từ đã hết kèm ký tự ngăn cách; `doneCount`: số ký tự (Unicode scalar) đầu
    /// của `line` thuộc phần đó. Phần còn lại của `line` là của từ đang gõ (chữ phải có của nó nằm ở `engine`).
    private struct WebTermLine {
        var line: String
        var bare: String
        /// Như `bare` mà không lần thay có vùng nào được in: xterm.js bỏ chúng khi còn phím chưa nhả, mà bộ gõ không biết được (trang vừa hết khựng).
        var typed: String
        var done: String
        var doneCount: Int
        /// Như `doneCount`, tính trên `bare`.
        var bareDone = 0
        /// Phím mở sổ (`webKeyCount`).
        var key: Int
        /// Chỗ bắt đầu của sổ này trong tài liệu, nếu ô là Google Docs (`TextClient.webLedgerMark`).
        var mark: (epoch: Int, at: Int)?
    }
    private var webLine: WebTermLine? {
        didSet { if oldValue == nil, webLine != nil { webLinePlace = webWordPlace } }
    }
    /// Con trỏ trên màn hình ở đầu từ đang gõ, và ở đầu phần `webLine` ghi (`TextClient.webKeyPlace`).
    private var webWordPlace: (x: Double, y: Double, fresh: Bool)?, webLinePlace: (x: Double, y: Double, fresh: Bool)?
    /// Chromium, phím đang xử lý: chữ bộ gõ đã gửi có vùng thay / không có vùng thay, và từ vừa kết thúc ở phím này.
    private var webKeyRanged = ""
    /// Phần của nó mà xterm.js cũng in (`TextClient.webRangePrints`).
    private var webKeyRangedBare = ""
    private var webKeyPlain = ""
    private var webKeyEndedWord: (intended: String, sep: Character)?
    /// Số lần phiên gõ đã gửi chữ cho ô trong phím đang xử lý (đường ô web).
    private var webKeySends = 0
    /// Trong phím đang xử lý đã gửi một lần sửa đúng cả hai khả năng (`webReplace`).
    private var webKeyBoth = false
    /// Gecko, phím đang xử lý: lần gửi ĐẦU của bộ gõ trong phím là một ký tự. Gecko phát keydown của phím với `key` = chính
    /// ký tự đó; terminal vẽ trong trang in nó ngay ở keydown và CHẶN phím — từ đó tới hết phím, mọi thứ đi đường keypress
    /// (lần chèn không kèm vùng thay, ký tự của chính phím nếu bộ gõ trả phím) không tới terminal nữa. Xem `webLine`.
    private var webKeyEaten = false
    /// Phím đang xử lý vừa chốt chữ cái của lần dò ở Gecko (`TextClient.webCacheUnsettled` lúc phím bắt đầu): Gecko coi nó là
    /// phím của bộ gõ — trang không nhận keydown ra chữ nào của phím này, mọi thứ bộ gõ gửi trong phím tới đúng một lần.
    private var webKeyComposed = false

    /// Nối `text` vào dòng lệnh giả định của `webLine`.
    private func webLineNote(_ text: String, ranged: Bool = false, bare: String? = nil) {
        guard var l = webLine else { return }
        l.line += text
        if !ranged {
            l.bare += bare ?? text
            l.typed += bare ?? text
        }
        webLine = l.line.unicodeScalars.count <= Self.webLineLimit ? l : nil
    }

    /// Vùng thay bắt đầu xa hơn chỗ này trong ô nhập ẩn rỗng của terminal thì Chromium bỏ cả lần thay (xem `webLine`).
    private static let webRangedReach = 1

    /// Phiên gõ sắp gửi `text` cho ô — `ranged`: thay chữ có vùng thay (bắt đầu ở `location`); không thì chèn tại con trỏ. Ghi vào sổ đúng những gì
    /// một terminal vẽ trong trang nhận được từ lần gửi đó (bảng ở `webLine`), và nhớ phím này đã bị terminal chặn chưa.
    /// `prints`: `TextClient.webRangePrints` của lần thay này.
    private func webLineSend(_ text: String, ranged: Bool, at location: Int = 0, prints: Bool = false) {
        if ranged, !webGuessFree {
            // wterm (`line`): vùng bắt đầu ở 0 / 1 thì in; xterm.js (`bare`): theo chữ ô đang giữ và phím đang giữ.
            let line = location <= Self.webRangedReach ? text : "", bare = prints ? text : ""
            if webInKey {
                webKeyRanged += line
                webKeyRangedBare += bare
            } else if var l = webLine {
                l.line += line
                l.bare += bare
                webLine = l
            }
            return
        }
        guard webInKey else {
            webLineNote(text, ranged: ranged)           // ngoài phím: tới đúng một lần
            return
        }
        guard webGuessFree else {                       // Chromium: tính lúc hết phím (`webLineEndKey`)
            webKeyPlain += text
            return
        }
        let first = webKeySends == 0
        webKeySends += 1
        if webKeyComposed {
            webLineNote(text)                           // phím vừa chốt chữ cái của lần dò: tới đúng một lần
        } else if first, text.unicodeScalars.count == 1 {
            webKeyEaten = true
            webLineNote(ranged ? text + text : text, bare: text)    // in ở keydown; lần thay có vùng còn tới thêm qua lệnh chèn chữ
        } else if first || ranged || !webKeyEaten {
            webLineNote(text)
        }                                               // (chèn không vùng thay sau khi phím đã bị chặn: không tới)
    }

    /// Ký tự của chính phím đang xử lý đi thẳng vào ô (bộ gõ trả phím): terminal vẽ trong trang nhận nó một lần — trừ khi
    /// nó đã chặn phím này ở keydown (`webKeyEaten`): ký tự đó mất.
    private func webLineOwnKey(_ ch: Character) {
        guard webGuessFree else { return }              // Chromium: `webLineEndKey`
        if webInKey, webKeyEaten { return }
        webLineNote(String(ch))
    }

    /// Chromium, vừa xử lý xong một phím: ghi vào sổ đúng những gì terminal vẽ trong trang nhận được từ phím đó (bảng ở `webLine`).
    private func webLineEndKey(_ key: Key, handled: Bool) {
        let ranged = webKeyRanged, rangedBare = webKeyRangedBare, ended = webKeyEndedWord
        var plain = webKeyPlain
        webKeyRanged = ""
        webKeyRangedBare = ""
        webKeyPlain = ""
        webKeyEndedWord = nil
        guard var l = webLine else { return }
        guard case let .char(ch) = key, Self.producesText(ch) else {
            webLine = nil                               // tác dụng lên dòng lệnh không biết
            return
        }
        if !handled { plain.append(ch) }
        // (Lần sửa đúng cả hai khả năng đã được ghi lúc gửi: `webLineBothWays`; terminal không in phím của nó.)
        let sent = webKeyBoth || plain.utf16.count > 1 ? plain : String(ch)
        l.line += ranged + sent
        // (xterm.js để dành chữ hoa và dấu cách cho keypress, mà phím bộ gõ đã giữ thì không có keypress: nó không in ký tự của phím ấy. Đếm cả nó thì lần sửa xoá
        // thừa một chữ — "OK DDungs" ra "OKĐúng".)
        let kept = handled && ch.utf16.count == 1 && XtermField.stays(ch.utf16.first!)
        l.bare += rangedBare + (kept ? plain : sent)
        l.typed += kept ? plain : sent
        if let ended {
            l.done += ended.intended + String(ended.sep)
            l.doneCount = l.line.unicodeScalars.count
            if l.line == l.done, l.bare == l.done {     // dòng lệnh đang đúng: không còn gì phải sửa
                webLine = nil
                return
            }
        }
        webLine = l.line.unicodeScalars.count <= Self.webLineLimit ? l : nil
    }

    /// Từ đang gõ vừa hết bằng `sep` (dấu cách, dấu câu — đi thẳng): chữ phải có của nó là `intended`.
    /// `sent`: ký tự ấy đã được bộ gõ gửi cùng lần sửa cuối từ (đã có trong sổ).
    private func webLineEndWord(_ intended: String, _ sep: Character, sent: Bool = false) {
        guard webGuessFree else {
            webKeyEndedWord = (intended, sep)
            return
        }
        guard var l = webLine else { return }
        if !sent, !(webInKey && webKeyEaten) {                  // phím đã bị terminal chặn: ký tự ngăn cách không tới
            l.line.append(sep)
            l.bare.append(sep)
            l.typed.append(sep)
        }
        l.done += intended + String(sep)
        l.doneCount = l.line.unicodeScalars.count
        l.bareDone = l.bare.unicodeScalars.count
        webLine = l.doneCount <= Self.webLineLimit ? l : nil
    }
    private static let webLineLimit = 64

    /// Chromium: có chữ sẽ phải sửa lại trên dòng lệnh nếu ô hoá ra là ô nuốt phím.
    public var webRepairPending: Bool { webTerminalStrict && !webGuessFree && (webTerminal ? crowdOwes && suspect == nil : webLine != nil) }

    /// Terminal xterm.js trong trang, phím tới dồn một cục (`TextClient.webCrowded`): phím nào cũng đi thẳng nên đúng thứ tự, hết cục thì dòng lệnh được sửa trong MỘT lần
    /// (`payCrowd`). Các từ đã hết trong cục ấy, kèm ký tự ngăn cách: dòng lệnh đang có gì, và phải là gì. (Từ đang gõ: `onLine` và `engine`.)
    private var crowdWords: [(have: String, want: String)] = []
    /// Từ đang gõ nằm nguyên phím trên dòng lệnh (`onLine`) vì cục ấy.
    private var crowdRaw = false
    private var crowdOwes: Bool { !crowdWords.isEmpty || (crowdRaw && onLine != nil) }
    private var crowdLine: (have: String, want: String) {
        (crowdWords.map(\.have).joined() + (onLine ?? engine.displayed), crowdWords.map(\.want).joined() + engine.displayed)
    }
    private func clearCrowd() { (crowdWords, crowdRaw) = ([], false) }

    /// Hết cục: sửa mọi thứ còn nguyên phím trên dòng lệnh. Trả về chuỗi đã chèn; nil: không có gì phải sửa.
    @discardableResult
    private func payCrowd(_ client: TextClient) -> String? {
        let line = crowdLine, have = Array(line.have.unicodeScalars), want = Array(line.want.unicodeScalars)
        clearCrowd()
        onLine = nil
        let same = zip(have, want).prefix(while: { $0 == $1 }).count
        guard same < have.count || same < want.count else { return nil }
        trace?("ô web: hết cục phím dồn — sửa cả đoạn trên dòng lệnh trong một lần")
        termLastWrite = client.currentTime()
        return retype(have.count - same, String(String.UnicodeScalarView(want[same...])), client)
    }

    /// Gecko: có từ sẽ phải sửa lại nếu ô hoá ra là ô nuốt phím — sổ dòng lệnh đang mở (`webLine`), hay một từ đang tạm đi
    /// nguyên văn vì chuỗi chưa có bằng chứng vị trí (`webShadow`).
    public var webWordAwaitsVerdict: Bool {
        webTerminalStrict && webGuessFree && !webTerminal && (webLine != nil || webShadow != nil)
    }

    /// Ô vừa cho thấy nó giữ chữ: không còn gì phải sửa lại kiểu terminal.
    public func webFieldKeeps() { webLine = nil }

    /// Ký tự ấy gõ tiếp vào từ đang gõ thì từ có đổi khác đi không (phím dấu), hay chỉ dài thêm đúng nó.
    public func webWouldEdit(_ typed: String?) -> Bool {
        guard let ch = typed?.first, !engine.isEmpty, let keys = engine.typedKeys else { return false }
        let probe = Engine(options: engine.options)
        (probe.capsLock, probe.codes) = (engine.capsLock, engine.codes)
        for key in keys { _ = probe.process(key) }
        let old = probe.displayed
        return probe.process(ch) != nil && probe.displayed != old + String(ch)
    }

    /// Gecko: ô vừa có bằng chứng là ô NUỐT phím (terminal vẽ trong trang — `GeckoSwallowWatch`), và có từ đã gõ lúc chưa có
    /// bằng chứng: dòng lệnh đang có các phím thô (và rác của những lần thay chữ kiểu ô web, nếu có). Gọi ở ĐẦU một phím
    /// (chuỗi có ký tự xoá chỉ đi được trong lúc xử lý phím, trước mọi lần chèn khác của phím đó): phiên gõ chuyển sang kiểu
    /// terminal và
    /// - các từ ĐÃ XONG nằm sai trên dòng lệnh: sửa ngay, một lần gửi (xoá tới chỗ sai đầu tiên rồi gõ lại);
    /// - từ còn đang gõ: nhớ dòng lệnh đang có gì của nó (`onLine`) — chính phím này sửa cả từ (`handleTerminal`).
    /// Trả về true nếu có gì được nhận sửa.
    @discardableResult
    public func webFieldSwallows(_ client: TextClient, style: TerminalStyle) -> Bool {
        guard webTerminalStrict, webGuessFree, !webTerminal else { return false }
        let now = client.currentTime()
        if let l = webLine {
            let scalars = Array((client.webKeepsText ? l.bare : l.line).unicodeScalars)
            let cut = min(client.webKeepsText ? l.bareDone : l.doneCount, scalars.count)
            let pre = String(String.UnicodeScalarView(scalars[..<cut]))
            let cur = String(String.UnicodeScalarView(scalars[cut...]))
            let inWord = !engine.isEmpty
            enterWebTerminal()
            inTerminal = true
            suspect = nil
            termLastWrite = now
            if pre != l.done {
                trace?("ô web: ô này nuốt phím (terminal trong trang) — sửa lại các từ đã gõ trên dòng lệnh")
                emit(pre + cur, l.done + cur, typed: "x", then: "", client, style)
            }
            repaired(l.done, inWord: inWord)
            if inWord {
                trace?("ô web: ô này nuốt phím (terminal trong trang) — từ đang gõ được sửa lại ở phím này")
                onLine = cur == engine.displayed ? nil : cur
            }
            return pre != l.done || onLine != nil
        }
        if let shown = webShadow {
            // (Không có sổ dòng lệnh — dòng quá dài, hay từ mà phím ĐẦU đã phải sửa: chữ đang đi nguyên văn trên trang là thứ
            // gần nhất với dòng lệnh mà phiên gõ còn biết.)
            let owed = webOwedValid
            enterWebTerminal()
            inTerminal = true
            suspect = nil
            termLastWrite = now
            if let owed {
                emit(owed.raw + shown, owed.intended + shown, typed: shown.first ?? "x", then: "", client, style)
            }
            trace?("ô web: ô này nuốt phím (terminal trong trang) — từ đang đi nguyên văn được sửa lại ở phím này")
            onLine = shown
            return true
        }
        return false
    }

    /// Dòng lệnh vừa được sửa: trước từ đang gõ (hay trước con trỏ, nếu không có từ nào) là đúng `done`. Sổ các từ còn nhớ đúng như vậy thì giữ — ⌫
    /// lùi về từ trước vẫn gõ tiếp được từ ấy; không thì chỉ còn biết chữ.
    private func repaired(_ done: String, inWord: Bool) {
        if !inWord { engine.reset() }
        onLine = nil
        suspect = nil
        let known = typedLine.text
        guard !known.hasSuffix(done), known.isEmpty || !done.hasSuffix(known) else { return }
        typedLine.clear()
        typedLine.append(done)
        literalWord = false
    }

    /// Chromium: trang vừa báo chữ về, hay ô đã cho thấy nó giữ chữ — không còn gì để sửa lại kiểu terminal.
    /// `keepsText`: ô đã cho thấy nó giữ chữ — chữ còn nguyên phím của một cục phím dồn (`crowdWords`) không nằm trên dòng lệnh nào cả.
    public func cancelWebRepair(keepsText: Bool = false) {
        guard !webGuessFree else { return }
        webLine = nil
        if keepsText, crowdOwes { resetTerminalWord() }
    }
    /// Phím ngay trước là một ký tự thường đi thẳng vào ô web đang gõ (không click / phím tắt nào xen giữa).
    private var webRawBefore = false
    /// Ô đã cho thấy không cho biết con trỏ thật (gõ trực tiếp: con trỏ nil / ở đầu văn bản): không thay chữ trực tiếp được ở
    /// đây — từ sau gõ bằng phần chữ đang soạn của InputMethodKit (`marked`), không đoán vị trí.
    public private(set) var blindLatched = false
    /// Con trỏ ô báo lúc bật `blindLatched`. Ô mù báo mãi một giá trị (nil, {0,0}, vùng chọn cũ của SDL); đầu từ sau mà ô báo con
    /// trỏ khác là ô thật (ô chậm vừa báo kịp, hay khung khác trong cùng view — terminal và editor của Zed): gỡ cờ.
    private var blindSel: (location: Int, length: Int)?

    /// Ô này (kể từ lần gắn / click gần nhất) đã từng báo con trỏ ở vị trí khác 0: nó báo con trỏ thật. Ô như vậy mà báo con trỏ
    /// ở đầu văn bản thì chữ đã bị xoá hay con trỏ đã bị dời thật — Telegram: ⏎ gửi tin được ứng dụng xử lý trước bộ gõ rồi
    /// xoá trắng ô (nhật ký máy người dùng 2026-11-26: từ đầu của tin kế tiếp đi nguyên văn, từ sau gạch chân). Ô "mù" (Qt 5,
    /// view tự vẽ) thì báo 0 mãi.
    private var sighted = false

    /// Độ dài (UTF-16) của phần chữ đang soạn gửi cho ô lần gần nhất. SDL 2 và các bản SDL 3 đầu báo mãi "con trỏ" đó, kể cả sau
    /// khi từ đã chốt (`echoesPreedit`).
    private var lastPreeditLength = 0

    /// Con trỏ ô báo chỉ là độ dài phần bộ gõ vừa soạn, và ô không cho đọc chữ nào: không phải con trỏ thật (SDL — ô chat trong
    /// game). Trước 1.15.7 bộ gõ tưởng ô đã báo con trỏ thật nên gõ thẳng từ kế tiếp: cứ một từ đúng lại một từ nguyên văn.
    private func echoesPreedit(_ sel: (location: Int, length: Int)?, _ client: TextClient) -> Bool {
        guard let sel, sel.length == 0, sel.location > 0, sel.location == lastPreeditLength else { return false }
        return client.text(location: sel.location - 1, length: 1) == nil
    }

    /// Bật cờ ô mù, nhớ con trỏ lúc đó.
    private func latchBlind(_ sel: (location: Int, length: Int)?) {
        if !blindLatched { trace?("gõ trực tiếp: ô không cho biết con trỏ — từ sau soạn bằng InputMethodKit") }
        blindLatched = true
        blindSel = sel
    }

    /// Bộ gõ được gắn vào ô khác / người dùng click: cờ ô mù không còn đúng.
    /// `clicked`: chỉ là một cú bấm chuột, bộ gõ không được gắn lại.
    public func fieldChanged(clicked: Bool = false) {
        turn &+= 1
        kitForget()
        (kitDrawn, kitStain) = (false, nil)
        if !clicked {
            if kitTrusted, let height = kitHeight, let area = kitArea { kitFormer = (height, area) }
            (webOwnsBack, kitHeight, kitArea, kitMoves, kitRun, kitMirrored) = (false, nil, nil, 0, nil, false)
            (kitTrusted, kitWalks, kitEdits, kitGlances, kitEmpties, kitBare) = (false, false, 0, 0, false, 0)
        }
        (drawnCaret, drawnRest) = (nil, nil)
        drawnSerial &+= 1
        webTerminal = false
        webBacks = .unknown
        webTookMarks = false
        webEchoed = nil
        webLine = nil
        webTerminalUndecided = nil
        webRawBefore = false
        webPlainKeyAt = -.infinity
        blindLatched = false
        blindSel = nil
        sighted = false
        holdMisses = 0
        laggyUntil = -Double.infinity
        directDebt = nil
        markedReported = false      // ô khác có thể không báo `hasMarkedText`: không suy "ô đã tự chốt" từ ô cũ
    }

    /// Gõ trực tiếp, giữa từ đầu tiên ở một ô chưa từng báo con trỏ thật (`sighted`), ô lại không cho biết con trỏ: nó vừa được
    /// gắn và còn trả lời tạm (gõ ngay lúc vừa mở Raycast / vừa chuyển ứng dụng — nhật ký máy người dùng 2026-11-26: phím thứ
    /// hai tới trước cả `setValue` của InputMethodKit), hoặc là ô mù thật. Phím không đi nguyên văn ngay mà được GIỮ lại cùng
    /// các chữ kế tiếp của từ; `engine` gõ tiếp từ định gõ. Ô trả lời thật — đúng chỗ, đúng chữ của phần đang có trên màn hình
    /// (`shown`) — thì phần đó được thay bằng cả từ trong một lần. Trong lúc giữ bộ gõ không gửi gì cho ô, nên thứ ô báo sau đó
    /// chỉ có thể là những gì đã gửi trước. Hết hạn (70 ms) hay hết từ mà ô vẫn vậy thì các phím đã giữ được chèn tại con trỏ
    /// thật của ô: đúng chữ có dấu nếu phần đang có trên màn hình không phải đổi, không thì đúng các phím đã gõ — không mất
    /// phím nào, không sửa nhầm chỗ; chèn xong mà con trỏ ô báo vẫn ở đầu văn bản thì đó là ô mù.
    /// Không dùng cho ô đã báo con trỏ thật mà báo CHẬM (bộ đệm phía ứng dụng): ở đó vị trí đầu từ đọc được cũng có thể cũ —
    /// phần còn lại của từ đi nguyên văn như trước (`loseTrack`); ô web Chromium / Gecko có đường riêng (`handleWeb`).
    private struct Hold {
        /// Từ như ô đang có: mọi thứ đã gửi cho ô trước khi giữ.
        var shown: String
        /// Các phím đang giữ.
        var keys: [Character]
        /// Từ ngay trước phím đầu tiên bị giữ.
        let base: Engine
    }
    private var hold: Hold?
    /// Đang giữ phím của người dùng, chưa đưa vào ô (chờ ô báo kịp): nơi gọi phải chốt trước khi bắt đầu lại phiên gõ.
    /// (`activateServer` commits first when something is held: a web edit that waits for the page, or a doubtful word that still lies raw.)
    public var holding: Bool { hold != nil || webPending != nil || (web?.doubted == true && webShadow != nil) }
    private var holdSerial = 0
    /// Số lần giữ phím mà ô không trả lời thật, kể từ lần gắn: đã một lần thì thôi giữ ở ô này.
    private var holdMisses = 0
    private var web: WebChain?
    /// Phím vừa rồi là ⌫ trong chuỗi và từ đang gõ trống: chữ sau gõ tiếp từ nằm ngay trước con trỏ (chữ của chuỗi).
    private var webResumeArmed = false
    /// Lần sửa đầu của một chuỗi chưa có bằng chứng vị trí, đang chờ trang báo (`deferWebEdit`).
    private var webPending: (old: String, new: String, typed: Character)?
    /// Lần sửa đang chờ bị giữ vì bộ đệm chưa yên (`TextClient.webCacheUnsettled`), không phải vì chuỗi thiếu bằng chứng vị
    /// trí: bộ đệm yên là quyết định lại như lúc thường (`webEditNow`), không chờ các mốc của lần sửa thiếu bằng chứng.
    private var webPendingHeld = false
    /// Lúc phím của lần sửa đang chờ bị giữ lại.
    private var webHeldAt = 0.0
    /// Lúc lần sửa bị giữ (`webPendingHeld`), bộ đệm có khớp chuỗi của bộ gõ không — tức là nếu không có lần dò của Gecko
    /// thì lần sửa đã được gửi ngay theo vị trí của bộ gõ.
    private var webPendingWasCurrent = false
    /// Từ đang gõ tạm đi nguyên văn ở ô web: chữ của nó hiện có trên trang (đúng các phím đã gõ — chưa lần sửa nào được gửi vì
    /// bộ gõ chưa chắc từ nằm ở đâu), trong khi `engine` vẫn giữ từ định gõ. Ngay khi bộ đệm cho thấy chắc chắn từ nằm ở đâu
    /// (`webCatchUp`) thì chữ nguyên văn được thay bằng từ định gõ trong một lần, rồi gõ tiếp như thường. nil: không có.
    private var webShadow: String?
    /// Các từ đã gõ xong trong lúc chưa có bằng chứng vị trí, còn nằm nguyên văn trên trang: `raw` là phần CUỐI của `webBefore`
    /// đúng như trang đang có (kèm ký tự ngăn cách), `intended` là chữ nó phải thành. Có bằng chứng thì được sửa trong cùng
    /// một lần thay với từ đang gõ (`applyWebEdit`) — không từ nào ở lại dạng thô chỉ vì trang báo chậm lúc gõ nó.
    private var webOwed: (raw: String, intended: String)?
    /// Lần đọc gần nhất mà bộ đệm cho thấy TRỌN chữ của chuỗi nằm ngay trước con trỏ của nó: chỗ đầu chuỗi suy ra, và độ dài
    /// chuỗi (đơn vị UTF-16) lúc đó. Xem `webProve`.
    private var webWitness: (at: Int, length: Int)?
    /// Đang trong lúc xử lý một phím của ô web (`handleWeb`).
    private var webInKey = false
    /// Trong phím đang xử lý, bộ gõ đã chèn chữ KHÔNG kèm vùng thay. Chromium gom chữ như vậy tới hết keyDown mới gửi cho
    /// trang (`textToBeInserted`), còn lần thay có vùng thì gửi ngay: thay chữ theo vị trí trong cùng phím đó sẽ tới trang
    /// TRƯỚC chữ vừa chèn (IME Lab 44236364944: chèn "9" rồi thay "d9" bằng "đ" — trang ra "đ9"). Xem `webCatchUp`.
    private var webInsertedInKey = false
    private weak var webPendingClient: TextClient?
    private var webSerial = 0
    /// Bộ đệm đang ở đúng trạng thái MỚI NHẤT của chuỗi và ô có vùng bôi đen bắt đầu ngay ở con trỏ (gợi ý tự điền): độ dài vùng
    /// đó, đọc ở `webRead`; chỉ dùng khi chưa có gì đổi từ lúc đọc (`webTailStates`). Xem `webReplace`.
    private var webTail = 0
    private var webTailStates = 0
    /// Độ dài vùng bôi đen sau từ lúc `webMoved` / `webResync` thấy từ nằm ở chỗ khác — `webMove` chuyển thành `webTail`.
    private var webMovedTail = 0
    /// Rào đồng bộ (`TextClient.settle`) vừa qua: trang đã xử lý xong mọi thứ gửi trước `at`; `states` là số trạng thái của
    /// chuỗi lúc đó (chưa gửi thêm gì từ đó). Sau một nhịp (`webSettleRead`) bộ đệm cho thấy đúng con trỏ thật của trang —
    /// không còn gì "có thể chưa báo", không có chữ tự đoán: đọc là biết chuỗi nằm ở đâu (`webTryAnchor`).
    private var webSettle: (states: Int, at: Double)?
    private var webSettleSerial = 0
    /// Trang không trả lời kịp câu hỏi đồng bộ (đang treo): thôi hỏi tới lúc này.
    private var webSettleRetryAt = -Double.infinity
    /// Ô này đã trả lời được câu hỏi đồng bộ ít nhất một lần.
    private var webSettles = false
    /// Lúc gần nhất có phím bộ gõ không biết tác dụng (⌥⌫, ⌘⌫, ⌫, mũi tên, phím tắt…) hay click bộ gõ không thấy.
    private var webUnknownAt = -Double.infinity
    /// ⏎ gần nhất gõ ở một terminal vẽ trong trang: nó xoá trắng ô nhập ẩn, và con trỏ trên màn hình nhảy về đầu dòng dưới.
    private var webEnteredAt = -Double.infinity
    /// Sau phím cuối chừng này giây thì đặt rào (phím đã rời keyDown, chữ của nó đã tới trang).
    private static let webSettleAfter = 0.006
    /// Từ lúc rào qua tới lúc đọc bộ đệm: ứng dụng cần quay lại vòng lặp của nó để nhận các báo cáo trang đã gửi.
    private static let webSettleRead = 0.008
    /// Phím ra chữ gần nhất mà ngay trước nó có một cú bấm chuột (hay phím tắt) bộ gõ không thấy.
    private var webDroppedKey = -1
    /// Trang có thể đẩy chữ / con trỏ mới sang Chromium ở khung hình kế tiếp sau khi xử lý phím (VS Code): rào đặt sớm hơn
    /// chừng này sau một phím không biết tác dụng thì chưa chắc thấy tác dụng của nó.
    private static let webPageSlack = 0.05

    public init() {}

    /// Đang có phần gạch chân của bộ gõ chưa chốt trong ô nhập liệu.
    public var composing: Bool { marked && !preedit.isEmpty }

    /// Không có từ nào đang gõ dở (đổi cách gõ ở đây thì không từ nào bị cắt đôi).
    public var betweenWords: Bool { engine.isEmpty && !marked && !literalTail }

    /// Ghi log chẩn đoán (bản Debug của bộ gõ gắn vào DebugLog).
    public var log: ((String) -> Void)?
    /// Sự kiện chẩn đoán KHÔNG chứa chữ người dùng gõ (chỉ vị trí, độ dài, quyết định của bộ gõ ở ô web và khi gõ trực tiếp mà
    /// ô báo chậm): bản phát hành ghi vào nhật ký sự kiện khi người dùng bật (`DebugLog.event`).
    public var trace: ((String) -> Void)?

    /// Ô web của Gecko (Firefox, Zen, LibreWolf…) — đi cùng đường `handleWeb` với Chromium, khác ở mấy điểm (ContentCache.cpp,
    /// TextInputHandler.mm, PBrowser.ipdl):
    /// - bộ đệm phía trình duyệt KHÔNG tự đoán: nó chỉ đổi khi trang báo về. Bộ đệm cho thấy một ký tự của chuỗi là trang đã
    ///   báo ký tự đó (ở Chromium một ký tự có thể chỉ là chữ tự đoán — phải thấy hai);
    /// - không hỏi đồng bộ sang trang được (`TextClient.settle`): mọi câu hỏi được trả lời từ bộ đệm ở tiến trình cha. Bù lại,
    ///   chính ký tự đầu của chuỗi làm rào: bộ đệm cho thấy nó là trang đã xử lý mọi phím / click trước nó (`webPollProof`);
    /// - lần thay có vùng là "đặt vùng chọn" rồi "chèn chữ", và bước đặt vùng chọn bị BỎ QUA khi vùng thay trùng vùng chọn
    ///   trình duyệt đang nhớ (xem `webReplace`);
    /// - bộ gõ sửa chữ trong keyDown của một phím tắt có ⌘ thì chính phím tắt đó bị nuốt (IME Lab 45776448337: gõ dở "tie61"
    ///   rồi ⌘⌫ — lần khôi phục "tiế" → "tie61" của bộ gõ làm ⌘⌫ không xoá gì): không sửa cuối từ ở phím không ra chữ.
    /// Phím và lần sửa vẫn tới trang theo đúng thứ tự (cùng một hàng đợi ưu tiên nhập liệu), như Chromium.
    public var webGuessFree = false

    /// Ô luôn báo đúng con trỏ và chữ tại lúc hỏi (ô Java gõ trực tiếp: mỗi câu hỏi đi qua luồng sự kiện của Java, sau mọi
    /// phím và lần sửa trước đó). Con trỏ ở chỗ khác chỗ bộ gõ nghĩ thì đơn giản là nó đã bị dời — vd. focus sang ô khác trong
    /// cùng cửa sổ Java (cả cửa sổ là một ô với bộ gõ, không có lần gắn lại nào): đọc lại từ ở chỗ mới, không suy ra "ô không
    /// cho biết con trỏ" hay "ô chưa xử lý xong phím" như với ô có bộ đệm chậm.
    public var cursorReliable = false

    /// Ô chỉ nhận trọn vẹn MỘT lần sửa của bộ gõ cho mỗi phím, và chỉ khi bộ gõ giữ phím đó (ô Java gõ trực tiếp):
    /// - JetBrains Runtime giữ chữ của lần `insertText` CUỐI trong lúc xử lý phím làm chữ của chính phím đó. Bộ gõ sửa từ rồi để
    ///   phím đi thẳng thì chữ của phím (dấu cách) đè mất chữ sửa, vùng đã chọn bị thay bằng dấu cách — IME Lab 44247794337:
    ///   Telex "keeper " ra "ke " (lần khôi phục cuối từ), cũng như "thuở " / "huơ ";
    /// - AWT gốc + trợ thủ Java: sau lần sửa, phím không ra chữ (⏎, ⌫, mũi tên) của chính lần bấm đó bị AWT bỏ.
    /// Ở các ô này: lần sửa cuối từ gộp chung chữ của phím kết thúc từ trong một lần thay và bộ gõ giữ phím; phím kết thúc từ
    /// không ra chữ thì bỏ lần sửa cuối từ (chữ để nguyên như đang hiện, không mất gì); ⌫ làm dời dấu thì bộ gõ tự xoá luôn ký
    /// tự cuối trong cùng lần thay.
    public var singleEditPerKey = false

    public func reset() {
        webCarryOver()
        turn &+= 1
        webDebt = nil
        directDebt = nil
        resetWeb()
        hold = nil
        holdSerial &+= 1
        engine.reset()
        adopted = nil
        afterSeparator = false
        leftAt = nil
        onLine = nil
        suspect = nil
        suspectSettled = false
        forgetLine()
        endMarkedWord()
        continueWordOnNextChar = false
        endDirectWord()
        staleAt = nil
    }

    /// Ô web của ứng dụng có xterm.js: phím này đi đường terminal không. Hỏi ô (`TextClient.webTerminal`) ở chữ cái đầu của
    /// mỗi từ mới; giữa từ và ở các phím khác thì giữ đường đang đi. Đang ở terminal thì từ nào cũng hỏi lại — gõ kiểu
    /// terminal vào một ô thường là chèn ký tự xoá vào văn bản của người dùng; ô thường thì xem `webPlainKeyAt`.
    /// Ô chưa nói được ở đầu từ (rỗng, chưa có gì gõ vào; hay terminal có lớp nhận chữ riêng — ở đó chỉ lần sửa đầu của từ
    /// mới quyết định, sau khi hỏi trang về chính các ký tự của từ): từ bắt đầu theo đường ô web, lần sửa đầu của nó hỏi lại
    /// (`webEdit`).
    private func chooseWebTerminal(_ key: Key, _ client: TextClient, gap: KeyGap, style: TerminalStyle, rawBefore: Bool) -> Bool {
        let now = client.currentTime()
        let dropped = gap == .interrupted || gap == .bypassed                    // click / phím tắt bộ gõ không thấy
        if dropped { webPlainKeyAt = -.infinity }
        if webTerminal, crowdOwes, !dropped { return true }                         // còn chữ phải sửa trên dòng lệnh ấy
        if !webTerminal, !webGuessFree, !dropped, webShadow == nil, webPending == nil, webFresh || webRested(client), let plain = webPlainField, plain.tail.contains(where: { (0x61...0x7a).contains($0) }),
           let sel = client.selectedRange(), sel.length == 0, sel.location == plain.caret,
           client.text(location: sel.location - plain.tail.count, length: plain.tail.count).map({ Array($0.utf16) == plain.tail }) == true {
            client.webFieldIsSame()
        }
        if let webTerminalStyleNow = webTerminalUndecided, !webTerminal, let shown = webShadow {
            // Từ đang tạm đi nguyên văn vì ô chưa nói được nó là gì (`webEdit`): giờ đã có thêm ký tự của từ vào ô.
            if !dropped, client.webCrowdedTerminal {
                // Biết chắc là terminal rồi, chỉ là phím đang tới dồn cục: theo dòng lệnh của nó, hết cục thì sửa.
                let owed = webOwedValid
                enterWebTerminal()
                if let owed { crowdWords = [(owed.raw, owed.intended)] }
                (onLine, crowdRaw, suspect) = (shown, true, nil)
                return true
            }
            switch client.webTerminal(typedBefore: !dropped, atWordStart: false) {
            case true?:
                // Terminal: các ký tự đã đi nguyên văn nằm trên dòng lệnh của shell — đường terminal sửa cả từ trong một lần
                // gửi, ngay ở phím này (`onLine`). Các từ trước còn nguyên văn (gõ liền tay, hết từ trước khi có bằng chứng)
                // được sửa trước, cùng lần gửi.
                let owed = webOwedValid
                enterWebTerminal()
                if let owed {
                    let style = webTerminalStyleNow
                    termLastWrite = now
                    emit(owed.raw + shown, owed.intended + shown, typed: shown.first ?? "x", then: "", client, style)
                }
                onLine = shown
                suspect = nil
                return true
            case false?:
                webTerminalUndecided = nil          // ô thường: đường ô web tự sửa phần còn nguyên văn (`webCatchUp`)
                webPlainKeyAt = now
            case nil:
                break
            }
        }
        var goesBack = false
        if case .backspace = key { goesBack = true }
        if case let .char(ch) = key, ch == Self.leftArrow || ch == Self.rightArrow { goesBack = keyUnshifted }
        // (Orca: hỏi như ở lần sửa đầu của một từ — chữ cái vừa gõ, từ đầu từ mới, có nằm lại trong ô không.)
        if goesBack, !webTerminal, !dropped, !untracked, webShadow == nil, webPending == nil, webLine == nil,
           !engine.isEmpty || !typedLine.isEmpty,
           webTerminalStrict ? client.webSwallowsNow : client.webTerminal(typedBefore: rawBefore, atWordStart: false) == true {
            // Trình duyệt: chữ vừa gõ đã chắc chắn vào một terminal mà chưa từ nào phải sửa. Từ phím này theo dòng lệnh của nó: ⌫ hay ← lùi về một
            // từ trước thì từ đó được gõ tiếp (ô nhập ẩn không có chữ nào để đọc lại, và sau phím này bằng chứng có thể hết hiệu lực).
            enterWebTerminal()
        }
        guard case let .char(ch) = key else {
            if case .other = key { webPlainKeyAt = -.infinity }                 // phím tắt: focus có thể đã đổi
            return webTerminal
        }
        // Phím không ra chữ mà tới đây dưới dạng ký tự (⏎ ⇥ ⎋, mũi tên…): focus cũng có thể đổi theo — ⏎ / ⎋ đóng một hộp nhập
        // (tìm kiếm, bảng lệnh) rồi focus về terminal. Câu trả lời "ô thường" của mấy phím trước không còn dùng được.
        if !Self.producesText(ch) {
            webPlainKeyAt = -.infinity
            return webTerminal
        }
        // (Vừa có cú click hay phím tắt giữa một từ ở terminal: từ ấy bị bỏ, phím này bắt đầu một từ mới — có thể ở một ô khác của cùng trang. Không hỏi lại thì ký tự xoá nằm lại trong ô ấy.)
        let wordStart = ch.isLetter && (engine.isEmpty || dropped && webTerminal && !webGuessFree)
            && (webTerminal ? onLine == nil || dropped && !webGuessFree : !untracked && webShadow == nil && webPending == nil)
        guard wordStart else {
            if !webTerminal, now - webPlainKeyAt <= Self.webPlainFor { webPlainKeyAt = now }     // vẫn đang gõ liền tay
            // Trình duyệt: từ bắt đầu lúc ô chưa cho thấy gì (từ đầu tiên gõ vào ô), giờ các ký tự đầu của nó đã vào ô và ô
            // trông như ô nuốt phím — lần sửa đầu của từ hỏi lại. Chỉ khi mọi phím của từ tới giờ đều đi thẳng: chữ trên
            // dòng lệnh đúng là các phím đã gõ.
            // (Hay từ ấy đã gõ xong, vừa được ⌫ lùi về: phím này gõ tiếp nó.)
            if webTerminalStrict, !webTerminal, webTerminalUndecided == nil, engine.isEmpty ? webResumeArmed : !webWordEdited, !untracked,
               webShadow == nil, webPending == nil, client.webTerminal(typedBefore: rawBefore && !dropped, atWordStart: true) == nil {
                webTerminalUndecided = style
            }
            return webTerminal
        }
        webTerminalUndecided = nil
        if !webTerminal, now - webPlainKeyAt <= Self.webPlainFor {
            webPlainKeyAt = now
            return false
        }
        let answer = client.webTerminal(typedBefore: rawBefore && !dropped, atWordStart: true)
        if answer == true, !webTerminal {
            let owed = webGuessFree ? nil : webLine
            enterWebTerminal()
            // (Các từ trước trong cục phím dồn này đã đi nguyên phím lúc ô còn được gõ như ô web.)
            if let owed, owed.bare != owed.done { crowdWords = [(owed.bare, owed.done)] }
        } else if answer != true, webTerminal {
            if answer == false { trace?("ô web: ô này không còn là terminal — gõ như ô web thường") }
            leaveWebTerminal(keepingLine: answer == nil)
        }
        if answer == false { webPlainKeyAt = now }
        if answer == nil { webTerminalUndecided = style }
        return webTerminal
    }

    /// Ô web: chưa biết chắc chữ đang gõ nằm ở đâu trong ô.
    public var webAwaitsPlace: Bool { web.map { !$0.proven } ?? true }
    /// Ô vừa cho thấy nó không giữ chữ trong lúc phiên gõ đang coi nó là ô thường (GTVInput: `ForwardingTerminalWatch`): từ kế
    /// tiếp hỏi lại, không dựa vào câu trả lời "ô thường" gần đây nữa.
    public func recheckWebTerminal() { webPlainKeyAt = -.infinity }

    /// Chromium: ô vừa có bằng chứng là ô nuốt phím, và sổ dòng lệnh đang mở (`webRepairPending`): từ đây ô được gõ kiểu terminal, và
    /// dòng lệnh được sửa thành đúng chữ phải có — xoá tới chỗ sai đầu tiên rồi gõ lại, trong MỘT lần chèn. Gọi giữa hai phím, hay ở
    /// đầu một phím (trước khi xử lý nó: Chromium gom chuỗi này cùng chữ của phím, đúng thứ tự). Trả về chuỗi đã chèn; nil: không có
    /// gì phải sửa.
    public func repairWebWord(_ client: TextClient) -> String? {
        if webTerminal { return webRepairPending ? payCrowd(client) : nil }
        guard webRepairPending, let l = webLine else { return nil }
        let inWord = !engine.isEmpty, mark = turn
        let (have, want) = webRepair(l, client)
        guard turn == mark else { return nil }          // (đo dòng lệnh là hỏi ô: phím chen vào giữa câu hỏi ấy đã tự sửa, hay đã đổi thứ phải sửa)
        enterWebTerminal()
        inTerminal = true
        suspect = nil
        termLastWrite = client.currentTime()
        repaired(l.done, inWord: inWord)        // (từ đang gõ: dòng lệnh sẽ đúng là chữ `engine` đang giữ)
        var same = 0
        while same < have.count, same < want.count, have[same] == want[same] { same += 1 }
        guard same < have.count || same < want.count else { return nil }
        trace?("ô web: ô này nuốt phím (terminal trong trang) — sửa lại chữ đã gõ trên dòng lệnh")
        return retype(have.count - same, String(String.UnicodeScalarView(want[same...])), client)
    }
    /// Như trên, mà phím đang xử lý là ⏎: chỉ ghi lại dòng lệnh đang là gì và phải là gì, ⏎ sẽ sửa cả dòng — chuỗi sửa đi trước nó, hay mang luôn nó ở loại terminal gửi ⏎ đi trước mọi chữ của cùng phím
    /// (`TextClient.webTakesTextBeforeReturn`). true: có gì phải sửa.
    public func repairWebLineAtReturn(_ client: TextClient) -> Bool {
        guard !webTerminal, webRepairPending, let l = webLine else { return false }
        let inWord = !engine.isEmpty, mark = turn
        let (have, want) = webRepair(l, client)
        guard turn == mark else { return false }
        enterWebTerminal()
        inTerminal = true
        suspect = nil
        termLastWrite = client.currentTime()
        repaired(l.done, inWord: inWord)
        guard have != want else { return false }
        crowdWords = [(String(String.UnicodeScalarView(have)), l.done)]
        if inWord { onLine = "" }
        return true
    }
    /// Chuỗi sửa cho terminal vẽ trong trang (`TerminalStyle.inlineKeyed`): dài hơn một ký tự. Ký tự mồi `lead` (bị xoá ngay) chỉ có mặt khi thiếu nó thì chuỗi không đủ dài, hay không có ký tự xoá nào.
    /// (Gecko thì luôn phải có nó: chuỗi mở đầu bằng ký tự điều khiển là Gecko bỏ cả chuỗi, trang nhận đúng phím vừa bấm — Firefox ở IME Lab 53109990411, 01/01/2027: mọi dấu thành con số.)
    private func keyed(_ deletes: Int, _ text: String, lead: Character) -> String {
        let chunk = String(repeating: "\u{7f}", count: deletes) + text
        return deletes > 0 && chunk.utf16.count > 1 && !webGuessFree ? chunk : String(lead) + "\u{7f}" + chunk
    }

    /// Đổi `deletes` ký tự cuối của dòng thành `text`.
    private func retype(_ deletes: Int, _ text: String, _ client: TextClient) -> String {
        if client.webIsWindow {
            _ = client.replaceInWindow(deleting: deletes, with: text)
            return text
        }
        let chunk = keyed(deletes, text, lead: "x")
        client.insertText(chunk)
        return chunk
    }

    /// Chromium, Google Docs: từ vừa hết, và ký tự ngăn cách nó sắp đi kèm `EditWindow.eraser`: từ đây trang phơi cả đoạn văn ra. Rời kiểu gõ theo dòng; chữ trước con trỏ sẽ
    /// được đọc từ ô, như sau một cú click.
    public func webWindowOpened() {
        guard webTerminal, engine.isEmpty else { return }
        leaveWebTerminal()
        resetWeb()
        engine.reset()
        forgetLine()
        webOpening = true
    }
    /// Chromium, Google Docs: một chuỗi vừa đưa trong phím đã làm trang phơi cả đoạn văn ra mà bộ gõ chưa biết đoạn ấy có gì trước chữ vừa gõ (`SwallowedKeysWatch.docsPending`). Bỏ mọi lần sửa còn
    /// chờ: vị trí nào cũng là đoán. Phím đi thẳng tới lúc thấy đoạn văn (`webAdoptField`).
    public func webPlaceLost() {
        turn &+= 1
        webDebt = nil
        if webTerminal { leaveWebTerminal() }
        webTerminalUndecided = nil
        resetWeb()
        engine.reset()
        forgetLine()
    }
    /// Bộ đệm còn đang cho thấy chính ký tự vừa đưa để mở: trang chưa báo gì từ lúc ấy, con số con trỏ không nói lên gì.
    private var webOpening = false
    private func webNoticeOpened(_ client: TextClient) {
        guard webOpening, let sel = client.selectedRange() else { return }
        if sel.length == 0, sel.location > 0, client.text(location: sel.location - 1, length: 1) == EditWindow.eraser { return }
        webOpening = false
        if web == nil { webFresh = true }           // trang vừa báo cả đoạn văn: con trỏ trong bộ đệm là thật, dù nó tình cờ vẫn là con số cũ
    }
    /// Gecko: ô đang gõ hoá ra là ô nhận chữ ẩn của Google Docs, Slides. Trang vừa tải thì ô ấy trống trơn tới lần đầu con trỏ của tài liệu dời đi (`EditWindow`), nên chữ đầu
    /// tiên đã đi đường ô web như ở một ô trống bất kỳ; rồi ô chỉ còn hai ký tự giữ chỗ — chữ ấy đã vào tài liệu, ngay trước con trỏ của nó. Gọi trước `handle` của phím đầu tiên
    /// thấy ô là ô ấy: từ đang gõ đi tiếp ở đó. (Tới 1.21.0 bộ gõ bắt đầu lại từ phím ấy: tab Docs vừa mở, "đẳng" ra "d9ẳng" — người dùng báo 2026-12-29.)
    /// Chuỗi không bắt đầu ở đầu ô, đã có lần sửa theo vị trí, hay chữ của nó đã có lúc nằm trong ô: không biết tài liệu đang có gì trước con trỏ, bắt đầu lại như trước.
    /// `have`: đúng những gì đang nằm trong tài liệu từ lúc vào ô (`DocsLedger`), nếu biết — trả về phần phải sửa ngay; nil: không có gì phải sửa.
    @discardableResult
    public func webTurnsIntoWindow(have: String? = nil) -> (deleting: Int, text: String)? {
        guard inWeb, !webTerminal else { return nil }
        let whole = web.map { $0.fromTop && $0.right.isEmpty } == true && !untracked
        let known = whole && web.map { !$0.edited && !$0.proven } == true && webOwed == nil
        let before = webBefore, lying = webShadow ?? webPending?.old ?? engine.displayed
        let intended = webOwedValid.map { String(before.dropLast($0.raw.count)) + $0.intended } ?? before
        webTerminalUndecided = nil
        webRawBefore = false
        inWeb = false
        resetWeb()
        endDirectWord()
        clearCrowd()
        if let have, whole {
            repaired(intended, inWord: !engine.isEmpty)
            return DocsLedger.fix(have, to: intended + engine.displayed)
        }
        guard known else {
            resetTerminalWord()
            return nil
        }
        repaired(before, inWord: !engine.isEmpty)
        if !engine.isEmpty, !Self.same(lying, engine.displayed) { onLine = lying }
        return nil
    }

    /// Chromium: ô đang gõ chắc chắn là ô ấy, lúc trang vừa tải (`SwallowedKeysWatch.window`). Những gì đã vào tài liệu từ lúc vào ô đúng là chuỗi bộ gõ đang nhớ thì từ đây gõ theo dòng ở đó, cả
    /// ⌫ lẫn ← →. Không khớp (còn chữ phải sửa, trang đã bỏ một lần sửa) thì `repairWebWord` lo.
    public func webBecomesWindow(_ client: TextClient) {
        guard inWeb, !webTerminal, webLine == nil, webPending == nil, webShadow == nil, webOwed == nil, hold == nil, !untracked, let chain = web, chain.right.isEmpty, chain.fromTop, chain.trimmed == 0,
              let mark = client.webLedgerMark, client.webLedger(since: (mark.epoch, 0)) == webBefore + engine.displayed else { return }
        let before = webBefore
        enterWebTerminal()
        inTerminal = true
        suspect = nil
        termLastWrite = client.currentTime()
        repaired(before, inWord: !engine.isEmpty)
    }

    /// Chromium: ô ấy là Google Docs lúc trang còn giấu chữ, và trong tài liệu từ đầu ô tới con trỏ giờ đúng là `text` (GTVInput vừa sửa cho đúng — `KeyStory`): gõ tiếp từ đang dở (`word`) ở đó.
    public func webAdoptWindow(_ text: String, word: Engine, _ client: TextClient) {
        turn &+= 1
        webDebt = nil
        enterWebTerminal()
        engine.become(word)
        inTerminal = true
        suspect = nil
        termLastWrite = client.currentTime()
        clearCrowd()
        typedLine.clear()
        literalWord = false
        repaired(String(text.dropLast(word.displayed.count)), inWord: !engine.isEmpty)
    }
    /// Chromium, ô chắc chắn là terminal: dòng lệnh từ đầu dòng đang là `have` mà phải là `text` — sửa trong một lần chèn, rồi gõ tiếp từ đang dở (`word`). Trả về chuỗi đã chèn.
    public func webRepairLine(_ have: String, to text: String, word: Engine, _ client: TextClient) -> String? {
        let old = Array(have.unicodeScalars), new = Array(text.unicodeScalars), same = zip(old, new).prefix { $0 == $1 }.count
        webAdoptWindow(text, word: word, client)
        guard same < old.count || same < new.count else { return nil }
        trace?("ô web: dòng mới gõ dồn cục sau ⏎ — sửa cả dòng lệnh trong một lần")
        return retype(old.count - same, String(String.UnicodeScalarView(new[same...])), client)
    }
    /// Như trên, mà trang đã phơi cả đoạn văn ra: một ô thường. `stained`: những gì bộ đệm còn có thể cho thấy tới khi trang làm xong lần sửa ấy, cũ trước mới sau.
    /// `now`: lúc này — các phím trước đi thẳng thì phiên gõ không biết giờ của chúng, mà tưởng tay vừa nghỉ là nó đem bộ đệm còn cũ ra so, rồi coi như con trỏ đã dời.
    /// `after`: chữ đứng ngay sau con trỏ, có sẵn trong ô. (Không biết nó thì chữ vừa gõ mà trang chưa báo, tình cờ giống chữ có sẵn ấy, trông như con trỏ vừa bị bấm lùi vào giữa từ: "tuyeetj" trước "toi" từng ra
    /// "tuyệ ttoi" — người rà, 01/01/2027.)
    public func webAdoptField(_ text: String, word: Engine, stained: [String], inserts: [String] = [], at: Int = 0, after: String = "", now: Double) {
        turn &+= 1
        webDebt = nil                   // (chữ nào còn nợ thì vừa được sửa cả rồi: nhớ lại là lát nữa "xin" thành "ngin")
        webLastKeyAt = max(webLastKeyAt, now)
        // (Trang đang tụt lại thì bộ đệm còn là một trạng thái cũ hơn nữa, cộng chữ trình duyệt đoán: vẫn phải nhận ra.)
        let old = inWeb && web?.start == at ? webHistory : [], seen = webSeen
        engine.become(word)
        webFieldCleaned(text, from: stained.last ?? "", at: at)
        if web == nil {
            // Không có từ nào đang dở: từ kế tiếp bắt đầu ở đúng chỗ ấy, không đọc lại từ bộ đệm (nó còn cho thấy chữ cũ).
            webBefore = text
            anchor = at + text.utf16.count
            web = WebChain(caret: anchor, start: at, proven: true, clean: true)
            webSetHistory(stained.last ?? "")
            webPush(text)
        }
        webInserts = inserts
        guard let first = webHistory.first else { return }
        webHistory = old + stained.dropLast().filter { !$0.isEmpty }.map { WebState(serial: first.serial, text: $0, key: first.key) } + webHistory
        if !old.isEmpty { webSeen = min(seen, webSeen) }
        webSuffix = after
    }
    /// Phiên gõ đang theo đúng `text` ở một ô thường, không còn lần sửa nào chờ.
    public func webFollows(_ text: String) -> Bool {
        inWeb && !webTerminal && web != nil && webPending == nil && webShadow == nil && webOwed == nil && webBefore + engine.displayed == text
    }

    /// Đang gõ kiểu terminal ở ô web và không có từ nào dở.
    public var webTerminalBetweenWords: Bool { webTerminal && engine.isEmpty && onLine == nil && !crowdOwes }

    /// Chưa chắc dòng lệnh đang có gì: phải đo sau khi trang vẽ lại (`webRepair`).
    public var webRepairUnsure: Bool { webLine.map { $0.typed != $0.bare } ?? false }
    /// Bề rộng một ô chữ đều so với chiều cao con trỏ.
    private static let webCellShape = 0.38...0.66
    /// Dòng lệnh đang có gì, và phải là gì.
    private func webRepair(_ l: WebTermLine, _ client: TextClient) -> (have: [Unicode.Scalar], want: [Unicode.Scalar]) {
        let want = Array((l.done + engine.displayed).unicodeScalars)
        // (Docs bỏ mọi lần thay theo vị trí, trừ vùng (0, 1): tài liệu có đúng các phím đã gõ thẳng, và những gì sổ của ô đã ghi.)
        if client.webIsWindow { return (Array((l.mark.flatMap { client.webLedger(since: $0) } ?? l.bare).unicodeScalars), want) }
        var columns = webLinePlace.flatMap { client.webColumns(since: $0) }
        if columns == nil, l.typed != l.bare, let place = webLinePlace, place.fresh, let span = client.webSpan(since: place), span.height > 0 {
            // Chưa gõ gì ở nhịp thường nên chưa biết một ô chữ rộng bao nhiêu: số chữ nào cho ra một ô có hình dạng của chữ đều thì là nó.
            let counts = Set([l.typed, l.bare].map { $0.unicodeScalars.count }).filter { $0 > 0 && Self.webCellShape.contains(span.width / Double($0) / span.height) }
            if counts.count == 1 { columns = counts.first }
        }
        let line = columns == 0 || ((client.webRangesPrinted || client.webKeepsNothing) && !client.webCaretFollows)
        let have = Array((line ? l.line : l.bare).unicodeScalars)
        // xterm.js in chữ thay có vùng hay không còn tuỳ lúc ấy có phím nào vừa nhả ra không, mà macOS không cho bộ gõ biết. Con trỏ của nó thì đi đúng một ô mỗi
        // chữ: dòng lệnh dài khác với sổ thì xoá đúng ngần ấy rồi gõ lại cả.
        if let columns, columns > 0, webLinePlace?.fresh == true, columns != have.count, columns <= Self.webLineLimit {
            let typed = Array(l.typed.unicodeScalars)
            if !line, columns == typed.count { return (typed, want) }       // (không lần thay có vùng nào được in)
            return (Array(repeating: "\u{0}", count: columns), want)
        }
        return (have, want)
    }
    /// Nếu ô là terminal thì dòng lệnh đang sai (`repairWebWord` sẽ có việc để làm).
    public func webNeedsRepair(_ client: TextClient) -> Bool {
        guard webRepairPending, let l = webLine else { return false }
        let line = webRepair(l, client)
        return line.have != line.want
    }

    /// `text` là thứ ô có sau khi dọn; các từ ở cuối nó còn nằm nguyên phím chờ sửa (`webOwed`, `webShadow`) thì ra luôn chữ định gõ.
    /// `dirty`: đoạn ấy trước khi dọn. Chuỗi sửa gửi đi lúc chưa biết ô là gì tính theo dòng lệnh của một terminal, thứ in cả lần thay ngay trước nó; Google Docs thì bỏ lần thay ấy, nên các ký tự xoá ăn lẹm vào chữ
    /// đứng trước ("lớn" còn "ớn", "Việt" còn "Vệt"). Sổ dòng lệnh biết chữ ấy: nó còn nguyên trong đoạn chưa dọn thì trả lại.
    public func webPaid(_ text: String, from dirty: String = "") -> String {
        if webTerminal {
            let meant = Array(typedLine.text + engine.displayed), left = Array(text), lost = meant.count - left.count
            guard typedLine.trimmed == 0, typedLine.ahead.isEmpty, (1...3).contains(lost) else { return text }
            let start = left.count - zip(meant.reversed(), left.reversed()).prefix { $0 == $1 }.count
            guard meant[..<start].elementsEqual(left[..<start]), dirty.hasPrefix(String(meant[..<(start + lost)])) else { return text }
            return String(meant)
        }
        guard inWeb else { return text }
        let owed = webOwedValid, raw = (owed?.raw ?? "") + (webShadow ?? engine.displayed), want = (owed?.intended ?? "") + engine.displayed
        return raw != want && text.hasSuffix(raw) ? text.dropLast(raw.count) + want : text
    }

    /// Chromium: ô đang được gõ kiểu terminal hoá ra là ô giữ chữ và đã nhận các ký tự xoá như chữ (`SwallowedKeysWatch.stained`);
    /// GTVInput đang thay phần chữ trước con trỏ đó bằng `text` (từ đầu ô tới con trỏ). Rời kiểu terminal và gõ tiếp từ đang dở ở đó
    /// như ô thường. Gọi ở đầu một phím, trước khi xử lý nó.
    /// `stained`: phần chữ ấy như trang còn đang có — bộ đệm còn cho thấy nó (và con trỏ ở cuối nó) tới khi trang làm xong lần thay.
    /// `at`: đoạn ấy bắt đầu từ đây trong ô (0: đầu ô).
    public func webFieldCleaned(_ text: String, from stained: String = "", at: Int = 0) {
        let word = engine.displayed, keys = engine.typedKeys ?? ""
        leaveWebTerminal()                  // (nó bỏ luôn từ đang gõ)
        resetWeb()
        guard !word.isEmpty, text.hasSuffix(word) else {
            engine.reset()
            return
        }
        let end = at + text.utf16.count
        webBefore = String(text.dropLast(word.count))
        web = WebChain(caret: end, start: at, proven: true, clean: true)
        anchor = end - word.utf16.count
        engine.reset()
        if !stained.isEmpty { for key in keys { _ = engine.process(key) } }
        if engine.displayed == word {
            // Từ ấy gõ tiếp ngay tại đó. ("uwcs to" gõ lúc trang mới mở còn đứng hình, "o": không nhớ nó thì phím kế tiếp đọc lại từ ở con trỏ cũ, sau các ký tự xoá — "too" nằm lại.)
            webSetHistory(stained)
            webPush(text)
        } else {
            engine.reset()
            webSetHistory(text)
        }
        trimWebChain()
    }

    /// Từ đang gõ chưa biết ô là terminal hay ô thường: phiên gõ tự đặt rào đồng bộ sau mỗi ký tự (xem `handle`).
    public var webTerminalIsUndecided: Bool { webTerminalUndecided != nil }

    private func enterWebTerminal() {
        trace?("ô web: ô này là terminal (chữ gõ vào không nằm lại trong ô) — gõ kiểu terminal")
        inWeb = false
        webLine = nil
        resetWeb()
        endDirectWord()
        webTerminalUndecided = nil
        webTerminal = true
    }

    /// `keepingLine`: ô vẫn có thể là terminal ấy (chỉ là đầu mỗi từ phải hỏi lại) — còn nhớ các từ đã gõ trên dòng lệnh.
    private func leaveWebTerminal(keepingLine: Bool = false) {
        webTerminal = false
        webLine = nil
        webTerminalUndecided = nil
        webRawBefore = false
        webPlainKeyAt = -.infinity
        let line = typedLine, literal = literalWord
        resetTerminalWord()
        if keepingLine {
            typedLine = line
            literalWord = literal
        }
    }

    /// Bỏ những gì biết về từ gõ trực tiếp (xem `untracked`, `passedAt`, `lastEdit`).
    private func endDirectWord() {
        untracked = false
        untrackedLength = 0
        untrackedFrom = nil
        passedAt = nil
        lastEdit = nil
        deletedAt = nil
        directStates.removeAll(keepingCapacity: true)
    }

    private func endMarkedWord() {
        marked = false
        committed = ""
        preedit = ""
        literalTail = false
    }

    /// Trả về true nếu bộ gõ đã xử lý phím (ứng dụng không cần xử lý nữa).
    /// `qtApp`: ứng dụng viết bằng Qt (Telegram Desktop…), cần cách thay riêng — xem `replace`.
    /// `terminal`: ô nhập liệu là terminal (xem `TerminalStyle`); khi có thì bỏ qua `forceMarked`.
    /// `repeatDelay`: với terminal tự xử lý phím lặp mà không qua bộ gõ (Rex, Muxy) — thời gian giữ phím trước
    /// khi phím lặp; sau Backspace mà phím kế tiếp tới muộn hơn thế thì có thể Backspace đã lặp: bắt đầu từ mới.
    /// `earlyCommit`: chế độ gạch chân trong terminal — chữ không còn đổi được thì chốt ngay cho shell thấy (xem
    /// `showMarked`). Ứng dụng thường giữ cả từ trong phần gạch chân để xoá lùi rồi thêm dấu vẫn đúng.
    /// `gap`: terminal — giữa phím trước và phím này có phím / click nào bộ gõ không thấy không (sổ phím của
    /// GTVInput, xem `KeyLedger`).
    /// `legacy`: terminal — byte terminal gửi xuống shell cho phím này khi không có bổ trợ (Enter "\r", Tab "\t", ⌫ DEL,
    /// Esc, ←, Ctrl+chữ); dùng để gửi kèm phím khi Ghostty sẽ nuốt nó (xem `handleTerminal`).
    /// `combinedCommit` (GTK, winit): phím kết thúc từ đang gạch chân mà ra chữ (`keyText`: dấu cách, dấu câu, ⌥+chữ…) thì chốt
    /// từ cùng chữ đó trong một lần `insertText` và bộ gõ giữ phím; phím không ra chữ (⏎, ⇥, mũi tên…) thì chốt từ rồi cho phím
    /// đi, kèm gỡ marked text nếu `clearAfterCommit` (winit nuốt phím ngay sau lần chốt khi còn trạng thái "vừa chốt").
    /// `trustMarked`: ô báo đúng `hasMarkedText` ngay từ đầu (GTK).
    /// `plainViaCommit` (winit): ô xử lý mọi sự kiện của bộ gõ trong một khung hình TRƯỚC chữ của phím đi thẳng (egui 0.29) — gõ
    /// dồn "Nam, đại" vào một khung hình thì dấu cách đi thẳng bị xếp sau phần đang soạn của từ kế tiếp, đè mất nó, và lần
    /// chốt từ đó bị ô bỏ (RustCord, IME Lab 47788049133: "Việt Nam, đại học" ra "Việt Nam, học"). Chữ của phím không thuộc từ
    /// nào cũng đi bằng một lần chốt của bộ gõ: mọi chữ vào ô theo đúng thứ tự gõ.
    public func handle(_ key: Key, _ client: TextClient, options: EngineOptions, forceMarked: Bool,
                       qtApp: Bool = false, terminal: TerminalStyle? = nil, repeatDelay: Double? = nil,
                       earlyCommit: Bool = false, gap: KeyGap = .none, legacy: String? = nil,
                       combinedCommit: Bool = false, clearAfterCommit: Bool = false,
                       trustMarked: Bool = false, plainViaCommit: Bool = false, keyText: String? = nil,
                       web: Bool = false, webTerminalStyle: TerminalStyle? = nil) -> Bool {
        var kit = client.kitField && terminal == nil && !web && !forceMarked && !marked && !literalTail
        if !kit, kitTerminal { kitForget() }
        // (Ở trang đã có terminal thì ⌘F, ⎋… cũng có thể vừa đưa con trỏ về lại terminal.)
        if kitPlain, gap.drops || (kitHeight != nil && (key == .other || key == .char("\u{1B}"))) { (kitPlain, kitHave) = (false, nil) }
        if kitPlain || kitDrawn { kit = false }
        kitCareful = false
        if kitTrial != nil {
            if client.kitField { kitLookTaken(client) } else { kitTrial = nil }
            // (⌫, ⌥⌫, ⏎, mũi tên tới trước khi kịp xem: lát nữa chữ cũ lại nằm đúng chỗ ấy cũng chỉ là người dùng xoá đi gõ lại.)
            if case let .char(ch) = key, Self.producesText(ch) {} else { kitTrial = nil }
        }
        if kitStain != nil { if client.kitField { kitCleanLater(client) } else { kitStain = nil } }
        var at: Int?, place: KitPlace?
        if kit {
            turn &+= 1
            if let handled = kitKey(key, client, options: options, gap: gap, legacy: legacy, caret: &at, place: &place) {
                if !handled { kitSettle(client) }
                return handled
            }
        }
        let handled = handleKey(key, client, options: options, forceMarked: forceMarked, qtApp: qtApp, terminal: terminal, repeatDelay: repeatDelay, earlyCommit: earlyCommit, gap: gap, legacy: legacy,
                                combinedCommit: combinedCommit, clearAfterCommit: clearAfterCommit, trustMarked: trustMarked, plainViaCommit: plainViaCommit, keyText: keyText, web: web, webTerminalStyle: webTerminalStyle)
        if kit {
            kitAfter(key, client, at: at, place: place, handled: handled)
            if !handled { kitSettle(client) }
        }
        if kitStain != nil {
            if handled { kitStain = (nil, "") } else if case let .char(ch) = key, Self.producesText(ch) { kitStain!.tail.append(ch) } else { kitStain = nil }
        }
        return handled
    }

    private func handleKey(_ key: Key, _ client: TextClient, options: EngineOptions, forceMarked: Bool, qtApp: Bool, terminal: TerminalStyle?, repeatDelay: Double?, earlyCommit: Bool, gap: KeyGap, legacy: String?,
                           combinedCommit: Bool, clearAfterCommit: Bool, trustMarked: Bool, plainViaCommit: Bool, keyText: String?, web: Bool, webTerminalStyle: TerminalStyle?) -> Bool {
        turn &+= 1
        if !web { engine.codes = false }
        let adopting = adoptBeforeCaret         // chỉ cho đúng phím này
        adoptBeforeCaret = nil
        let separated = afterSeparator
        if case let .char(ch) = key { afterSeparator = Self.producesText(ch) && !Self.continuesWord(ch) } else { afterSeparator = false }
        // Còn chữ nằm nguyên văn vì ô báo chậm: ô đã báo kịp thì sửa nó trước phím này. `paid`: con trỏ của ô sau lần sửa.
        var paid: Int?
        if directDebt != nil {
            if forceMarked || marked || web || terminal != nil {
                directDebt = nil
            } else if payDirectDebt(client) || payBeforeLeaving(key, client) {
                paid = anchor + engine.displayed.utf16.count
            }
        }
        if blindLatched || lastPreeditLength > 0, !forceMarked, terminal == nil, !web, engine.isEmpty, !marked, case .char = key {
            let sel = client.selectedRange()
            if echoesPreedit(sel, client) {
                latchBlind(sel)
            } else if blindLatched, sel?.location != blindSel?.location || sel?.length != blindSel?.length {
                log?("ô báo con trỏ \(String(describing: sel)) khác lúc nhận là ô mù (\(String(describing: blindSel))) — gõ lại như ô thường")
                let debt = directDebt
                fieldChanged()
                directDebt = debt
            }
        }
        // Ô mù (không cho biết con trỏ): không thay chữ trực tiếp được — soạn từ bằng InputMethodKit còn hơn chữ đi nguyên văn.
        let callerForcesMarked = forceMarked
        let forceMarked = forceMarked || (blindLatched && terminal == nil && !web)
        if web, let style = webTerminalStyle {
            let rawBefore = webRawBefore
            webRawBefore = false
            var handled = false
            if chooseWebTerminal(key, client, gap: gap, style: style, rawBefore: rawBefore) {
                if marked || literalTail { commit(client) }
                inTerminal = true
                if case .char("\r") = key { webEnteredAt = client.currentTime() }
                handled = handleTerminal(key, client, options: options, style: style, repeatDelay: nil, gap: gap, legacy: legacy)
            } else {
                inTerminal = false
                if marked || literalTail { commit(client) }
                inWeb = true
                handled = handleWeb(key, client, options: options, gap: gap)
            }
            // Ký tự thường (không phải ⏎ / ⇥: ô thường có thể tự xoá chữ khi nhận chúng) đi thẳng vào ô: bằng chứng cho lần hỏi sau.
            if !handled, case let .char(ch) = key, Self.producesText(ch) { webRawBefore = true }
            if webTerminalStrict, webTerminalUndecided != nil, engine.isEmpty, webShadow == nil {
                // (Gecko: từ vừa hết còn nằm nguyên văn chờ kết luận — `webEdit` — thì câu hỏi còn đó; ở đó không có rào nào.)
                // Trình duyệt: câu hỏi chỉ sống trong một từ. Từ đã hết (dấu cách, dấu câu, ⏎, phím không ra chữ) thì thôi hỏi
                // và KHÔNG đặt rào sau phím này: một rào ở đó làm từ kế tiếp của một ô thường bắt đầu với bộ đệm mới hơn lúc
                // đường ô web tưởng — ở trang chậm, từ một chữ cái ("o6") bị sửa nhầm chỗ (bài thử
                // `testSwallowWatchLeavesPlainWebFieldsAlone`). Bằng chứng ô nuốt phím không cần rào đó: nó cần rào sau ký tự
                // đứng ngay trước lần sửa, tức sau một ký tự của chính từ đang gõ.
                webTerminalUndecided = nil
            } else if webTerminalUndecided != nil, case .char = key {
                // Ô chưa nói được: sau mỗi ký tự vào ô, hỏi trang một câu đồng bộ — bộ đệm đọc ở phím kế tiếp khi đó đã có mọi
                // thứ trang báo về các ký tự ấy (`ForwardingTerminalWatch`: bằng chứng phải qua một rào như vậy).
                webBarrierSoon(client)
            } else if webTerminalUndecided != nil, key == .backspace, !engine.isEmpty {
                // ⌫ giữa từ cũng vậy: không hỏi thì phím sau có hai phím chưa chắc trang đã nhận, và mỗi câu hỏi bù là một nhịp vẽ (gõ nhanh: "Owt", ⌫, "r").
                webBarrierSoon(client)
            }
            if webTerminalStrict, !webGuessFree, engine.isEmpty, webTerminalUndecided == nil, case .char = key, client.webSwallowProven {
                // Ô đã có bằng chứng là terminal vẽ trong trang, từ vừa hết: rào sau phím này để phím ĐẦU của từ kế tiếp có bằng
                // chứng còn hiệu lực — từ mà phím đầu đã phải sửa (Telex "w" → "ư") được gõ kiểu terminal ngay. (Ô thường không
                // bao giờ có bằng chứng đó, nên không bao giờ có rào này.)
                webBarrierSoon(client)
            }
            return handled
        } else if webTerminalStrict, !webTerminal, webTerminalUndecided != nil {
            // Trình duyệt, câu hỏi còn treo mà ô không còn được hỏi nữa: bỏ câu hỏi — từ đang gõ đi tiếp như chưa từng hỏi.
            webTerminalUndecided = nil
            webRawBefore = false
        } else if webTerminal || webTerminalUndecided != nil {
            leaveWebTerminal()
        }
        if web {
            inTerminal = false
            if marked || literalTail { commit(client) }   // đang gạch chân: chốt phần đang soạn, không bỏ (mất chữ)
            inWeb = true
            return handleWeb(key, client, options: options, gap: gap)
        }
        if inWeb { inWeb = false; resetWeb() }
        self.qtApp = qtApp
        directOptions = options
        self.combinedCommit = combinedCommit
        self.trustMarked = trustMarked
        self.clearAfterCommit = clearAfterCommit
        self.plainViaCommit = plainViaCommit
        self.earlyCommit = earlyCommit
        inTerminal = terminal != nil
        if let terminal {
            if marked || literalTail { commit(client) }     // vừa đổi từ chế độ gạch chân: chốt phần đang soạn
            return handleTerminal(key, client, options: options, style: terminal, repeatDelay: repeatDelay, gap: gap,
                                  legacy: legacy)
        }
        if marked, !preedit.isEmpty {
            if client.hasMarkedText() {
                markedReported = true
            } else if markedReported || trustMarked {
                // Ứng dụng đã tự chốt / bỏ phần gạch chân mà bộ gõ không thấy (JetBrains Runtime tự chốt khi click, ứng dụng
                // đổi ô hay đổi chữ bằng chương trình…): phần đó không còn để sửa. Dựng lại cả từ ở chỗ mới sẽ thành chữ
                // đôi — bắt đầu từ mới.
                log?("marked text đã mất ngoài tầm bộ gõ: bỏ từ \(engine.displayed.debugDescription)")
                reset()
            }
        }
        let sinceKey = client.currentTime() - directKeyAt
        let spaceBefore = spaceMark
        spaceMark = false
        defer { directKeyAt = client.currentTime() }
        if hold != nil, !holdRelease(client) {
            // Ô vẫn chưa báo kịp: chữ kế tiếp của từ cũng được giữ; phím khác thì trả các phím đã giữ cho ô trước nó.
            if case let .char(ch) = key, Self.continuesWord(ch), engine.process(ch) != nil {
                hold?.keys.append(ch)
                holdWatch(client)
                return true
            }
            holdGiveUp(client)
        }
        if literalTail {
            // Từ đã chốt (xem `showMarked`): chữ cái gõ tiếp đi thẳng, phím khác kết thúc từ. Xoá lùi vẫn ở trong
            // từ đã chốt (không bắt đầu từ mới giữa từ: "shoq⌫w" phải ra "show", không phải "shoư").
            switch key {
            case let .char(ch) where ch == "d" || ch == "D":
                guard let word = literalConsonants else {
                    literalLength += 1
                    return false
                }
                // Từ viết tắt ("VN" + D): soạn tiếp từ chữ d này, phím gạch kế tiếp còn biến nó thành đ — như ở ô thường.
                literalTail = false
                literalConsonants = nil
                engine.reset()
                engine.options = options
                for c in word { _ = engine.process(c) }
                committed = engine.displayed
                preedit = ""
                marked = true
            case let .char(ch) where ch.isASCII && ch.isLetter:
                literalLength += 1
                literalConsonants = "aeiouyAEIOUY".contains(ch) ? nil : literalConsonants.map { $0 + String(ch) }
                return false
            case .char:
                reset()          // như khi từ kết thúc bằng dấu câu: phím đi thẳng
                return false
            case .backspace:
                literalConsonants = nil
                literalLength -= 1                     // terminal tự xoá
                if literalLength <= 0 { reset() }      // xoá hết từ: gõ tiếp là từ mới
                return false
            case .other:
                reset()          // ô nhập liệu tự xử lý (xem bên dưới)
            }
        }
        var endedWord = false
        defer {
            directDebtWatch(client)
            if !engine.isEmpty, !marked, !untracked, directStates.count < 64 { directStates.append(engine.displayed) }
        }
        if sinceKey >= Self.lagPause { directBacks = 0 }
        switch key {
        case .backspace: directBacks = min(directBacks + 1, Self.farBack)
        case .other: directBacks = Self.farBack
        case let .char(ch):
            if ch == Self.leftArrow { directBacks = keyUnshifted ? min(directBacks + 1, Self.farBack) : Self.farBack }
            if engine.isEmpty, Self.continuesWord(ch) { (backsBeforeWord, directBacks) = (directBacks, 0) }
        }
        let entered = directEntered
        directEntered = nil
        caretAtKey = paid ?? directCaret
        directCaret = nil
        if untracked, sinceKey >= Self.lagPause, let from = untrackedFrom, case .char = key,
           let at = client.selectedRange()?.location, at < from {
            log?("gõ trực tiếp: con trỏ (\(at)) đứng trước chỗ từ đi nguyên văn (\(from)) — từ đó không còn, gõ như thường")
            reset()
        }
        if untracked {
            // Từ không theo dõi được (xem `untracked`): chữ trong từ đi nguyên văn, phím khác kết thúc từ.
            endedWord = untrackedLength > 0
            switch key {
            case let .char(ch) where Self.continuesWord(ch):
                untrackedLength += 1
                oweDirect(ch)
                return false
            case .backspace:
                untrackedLength -= 1
                untrackedFrom = untrackedFrom.map { max(0, $0 - 1) }
                if directDebt != nil {
                    let word = oweBackspace()
                    if word > 0 {
                        untrackedLength = word
                        return false
                    }
                }
                if untrackedLength <= 0 || directDebt != nil {
                    // Đã xoá hết phần đi nguyên văn: người dùng gõ lại. Chữ sau đọc lại từ trước con trỏ (nếu còn chữ của từ)
                    // rồi gõ như thường, như sau mọi ⌫ khi không còn từ đang gõ.
                    let at = client.selectedRange()?.location, debt = directDebt
                    reset()
                    directDebt = debt
                    continueWordOnNextChar = true
                    deletedAt = at
                }
                return false
            case .char, .other:
                let debt = directDebt
                reset()
                directDebt = debt
            }
        }
        let left = leftAt
        leftAt = nil
        if !forceMarked, !marked {
            var moves = false
            if case let .char(ch) = key { moves = !Self.producesText(ch) } else if case .other = key { moves = true }
            if moves {
                let sel = client.selectedRange()
                leftAt = sel.map { ($0.location, client.currentTime()) }
                if case let .char(ch) = key {
                    directCaret = caretAfterArrow(ch, sel, sinceKey: sinceKey)
                    if ch == "\r" || ch == "\n" { directEntered = directDebt?.end ?? knownCaret(sel, sinceKey: sinceKey) }
                }
            }
        }
        switch key {
        case .other:
            directDebt = nil
            continueWordOnNextChar = false
            staleAt = nil
            if combinedCommit, marked, !engine.isEmpty {
                return endMarkedWord(with: keyText, client, clear: clearAfterCommit)
            }
            if singleEditPerKey, !marked {
                dropWord()                      // phím không ra chữ: không sửa gì trong phím này
            } else {
                breakWord(client)
            }
            forgetLine()
            return false
        case .backspace:
            staleAt = nil
            if directDebt != nil, engine.isEmpty {
                // Xoá dấu cách sau một từ còn nguyên văn: chữ gõ tiếp là chữ của từ ấy, vẫn nguyên văn cho tới khi ô báo kịp.
                let word = oweBackspace()
                if word > 0 {
                    forgetLine()
                    untracked = true
                    untrackedLength = word
                    return false
                }
            }
            if engine.isEmpty, !typedLine.backspace() { forgetLine() }
            let lastLetter = engine.displayed.count == 1, wasEmpty = engine.isEmpty
            let handled = kitBackspace(client) || backspace(client, sinceKey: sinceKey)
            if untracked { return handled }
            if engine.isEmpty && !marked {
                continueWordOnNextChar = true
                // Con trỏ trước khi ứng dụng xoá. Đang có vùng chọn thì ⌫ xoá vùng đó và con trỏ ở lại đúng đầu vùng: đứng yên
                // không có nghĩa là ứng dụng chưa xử lý.
                if !handled {
                    let sel = client.selectedRange()
                    deletedAt = sel.flatMap { $0.length == 0 ? $0.location : nil }
                    if let sel, sel.length > 0 {
                        directCaret = sel.location
                    } else if lastLetter {
                        directCaret = anchor
                    } else if wasEmpty, let known = knownCaret(sel, sinceKey: sinceKey) {
                        directCaret = max(0, known - 1)
                    }
                }
            }
            return handled
        case let .char(ch):
            var sel: (location: Int, length: Int)?
            if directDebt != nil, !Self.continuesWord(ch) {
                if Self.producesText(ch) { oweDirect(ch) } else { directDebt = nil }
            }
            if engine.isEmpty {
                engine.options = options
                let deleted = deletedAt
                endDirectWord()
                if forceMarked {
                    directDebt = nil
                    marked = true            // gạch chân: không cần vị trí con trỏ (bớt một lần hỏi ứng dụng)
                    anchor = 0
                    staleAt = nil
                } else {
                    sel = paid.map { ($0, 0) } ?? client.selectedRange()
                    kitFollow(client, sel)
                    if let sel, sel.location > 0 { sighted = true }
                    marked = sel == nil
                    anchor = sel?.location ?? 0
                    if let debt = directDebt, !debt.erased, let end = debt.end, let at = sel, at.length == 0, at.location >= end, Self.continuesWord(ch) {
                        // Con trỏ đã đi đủ mọi phím đã gõ: phím cuối vừa tới nơi giữa hai câu hỏi thì sửa ngay bây giờ. Chữ trước nó không phải như thế thì ô không
                        // chậm nữa, nó đã tự đổi chữ — thôi chờ, gõ như thường.
                        if payDirectDebt(client) {
                            sel = (anchor + engine.displayed.utf16.count, 0)
                            anchor = sel?.location ?? 0
                        }
                        directDebt = nil
                        staleAt = nil
                        laggyUntil = -Double.infinity
                    }
                    if let stale = staleAt, sinceKey < Self.lagPause, let sel, sel.location == stale, sel.length == 0 {
                        // Ô vẫn báo đúng con trỏ cũ của lúc phím kết thúc từ trước tới: chưa có gì mới từ ô.
                        if Self.continuesWord(ch) {
                            staleAt = nil
                            continueWordOnNextChar = false
                            laggyUntil = client.currentTime() + Self.lagEpisode
                            return loseTrack("ô chưa báo gì từ phím kết thúc từ trước (con trỏ \(stale))", at: sel.location, client, owes: ch)
                        }
                    } else {
                        staleAt = nil
                    }
                    if Self.continuesWord(ch), let sel, sel.length == 0 {
                        let now = client.currentTime()
                        // Ô đang trong một đợt báo chậm và từ này gõ liền sau dấu cách của từ trước: vị trí đầu từ đọc được không
                        // tin được. (Sau ⌫ / phím khác thì không: xoá từ đi nguyên văn rồi gõ lại phải ra dấu.)
                        if now < laggyUntil, spaceBefore, sinceKey < Self.lagPause {
                            laggyUntil = now + Self.lagEpisode
                            continueWordOnNextChar = false
                            return loseTrack("ô đang báo chậm (con trỏ \(sel.location))", at: sel.location, client, owes: ch)
                        }
                        // Con trỏ ô báo còn đứng trước chỗ nó phải tới sau các dấu cách, dấu câu vừa gõ: bắt đầu từ ở đó thì phím sau thấy con trỏ "bị dời" và
                        // bỏ mất chữ đầu của từ ("d9a38ng" ra "d9ẳng").
                        if directDebt == nil, let real = caretAtKey, sel.location != real, sinceKey < (sel.location < real ? Self.lagPause : Self.directLag),
                           !singleEditPerKey, !cursorReliable {
                            continueWordOnNextChar = false
                            return loseTrack("ô chưa báo hết các phím vừa rồi (con trỏ \(sel.location), phải là \(real))", at: sel.location, client, owes: ch)
                        }
                        if directDebt == nil, let entered, sel.location <= entered, sel.location > 0 || entered == 0, sinceKey < Self.directLag,
                           !singleEditPerKey, !cursorReliable, !afterPlaceholder(sel.location, client) {
                            continueWordOnNextChar = false
                            return loseTrack("ô chưa báo ⏎ vừa rồi (con trỏ \(sel.location))", at: sel.location, client, owes: ch)
                        }
                        // Dấu cách của từ trước vừa đi thẳng mà ngay trước con trỏ ô báo không phải dấu cách: ô chưa báo nó — vị
                        // trí đầu từ đọc được là của bản chụp cũ, từ bắt đầu ở đó sẽ bị sửa lệch ("ca61p" ra "cáp…6").
                        if spaceBefore, sinceKey < Self.directLag, sel.location > 0,
                           let shown = client.text(location: sel.location - 1, length: 1), shown != " ", shown != "\u{a0}" {
                            laggyUntil = now + Self.lagEpisode
                            continueWordOnNextChar = false
                            return loseTrack("ô chưa báo dấu cách vừa đi thẳng (con trỏ \(sel.location))", at: sel.location, client, owes: ch)
                        }
                    }
                    if directDebt != nil, Self.continuesWord(ch) {
                        if let sel, stillBehind(sel, client, sinceKey: sinceKey) {
                            continueWordOnNextChar = false
                            return loseTrack("ô chưa báo hết các chữ đã đi nguyên văn (con trỏ \(sel.location))", at: sel.location, client, owes: ch)
                        }
                        directDebt = nil        // từ này gõ theo vị trí ô báo: không còn chờ nó báo kịp
                    }
                }
                committed = ""
                preedit = ""
                if continueWordOnNextChar && !marked {
                    if let d = deleted, sel?.location == d {
                        log?("gõ trực tiếp: con trỏ chưa lùi sau ⌫ (\(d)) — không đọc lại từ trước con trỏ")
                    } else if !resync(client), Self.continuesWord(ch) {
                        return loseTrack("ngay trước con trỏ là chữ không nạp lại được", at: sel?.location)
                    }
                } else if let limit = adopting, !marked, Self.continuesWord(ch), let sel, sel.length == 0 {
                    adoptTypedBeforeAttach(sel.location, client, limit: limit)
                }
                if engine.isEmpty, !continueWordOnNextChar, !marked, Self.continuesWord(ch), let sel, sel.length == 0, sel.location > 0,
                          !separated || (sinceKey >= Self.directLag && separatorAt.map { sel.location != $0 && sel.location != $0 + 1 } ?? false),
                          cursorReliable || left.map({ $0.location != sel.location || client.currentTime() - $0.time >= Self.directLag }) ?? true {
                    // (Con trỏ còn nguyên chỗ cũ ngay sau một mũi tên: ô có thể chưa báo kịp — không đoán. Ô Java thì luôn báo đúng chỗ tại lúc hỏi, và AWT đưa mũi tên cho Java TRƯỚC khi bộ gõ
                    // thấy nó — `AWTView.performKeyEquivalent` —, nên chỗ ghi lúc ← đã là chỗ sau khi lùi: tới 1.19 "lớn", dấu cách, ←, 2 trong vòng 0,15 giây ra "lớn2" ở Burp.)
                    let len = min(sel.location, 16)
                    switch client.text(location: sel.location - len, length: len).map({ wordBefore($0, whole: len == sel.location) }) ?? .none {
                    case .none: break
                    case let .word(word):
                        anchor = sel.location - word.utf16.count
                        adopted = Adopted(word)
                        directStates = [word]
                        trace?("gõ trực tiếp: gõ tiếp từ \(word.count) chữ cái đang nằm ngay trước con trỏ")
                    case .foreign:
                        continueWordOnNextChar = false
                        return loseTrack("con trỏ đang ở cuối / giữa một từ không phải tiếng Việt", at: sel.location)
                    }
                }
                continueWordOnNextChar = false
            } else if !marked {
                sel = paid.map { ($0, 0) } ?? client.selectedRange()
                kitFollow(client, sel)
                if let sel, sel.location > 0 { sighted = true }
                if let sel { reanchor(sel, client) }
                // (Con trỏ đứng yên sau một chữ, ở một ô trống: có thể nó vừa sang ô nhập ẩn của một terminal. Ô đang có chữ thường thì chỉ là máy khựng.)
                if kitPlain, let sel, sel.length == 0, sel.location == passedAt, kitLooks(client, sel.location) { (kitPlain, kitHave) = (false, nil) }
                if let (reason, lag) = lostTrack(sel, now: client.currentTime()) {
                    if lag { laggyUntil = client.currentTime() + Self.lagEpisode }
                    guard Self.continuesWord(ch) else {
                        // Phím này kết thúc từ: không còn chữ nào của từ để đi nguyên văn. Bật `untracked` ở đây thì cả từ SAU
                        // (gõ ngay sau dấu cách / dấu ngoặc này) đi nguyên văn theo.
                        log?("gõ trực tiếp: \(reason) — bỏ từ \(engine.displayed.debugDescription), phím kết thúc từ đi thẳng")
                        if blindReason(sel) { latchBlind(sel) } else { oweDirectEnd(ch, at: sel?.location, client) }
                        engine.reset()
                        endDirectWord()
                        staleAt = sel?.location
                        return false
                    }
                    if blindReason(sel) {
                        // Ô chưa từng báo con trỏ thật mà nay không cho biết con trỏ: hoặc nó vừa được gắn, còn trả lời tạm (gõ
                        // ngay lúc vừa chuyển ứng dụng) — giữ phím một nhịp chờ nó trả lời thật (`Hold`); hoặc là ô mù — đã
                        // một lần chờ không được thì từ sau soạn bằng InputMethodKit. (Con trỏ giả kiểu SDL: `echoesPreedit`.)
                        if holdMisses == 0, holdStart(ch, client, reason: reason) { return true }
                        latchBlind(sel)
                    }
                    return loseTrack(reason, at: sel?.location, client, owes: ch)
                }
                if !inSync(sel) {
                    if let sel, sel.length == 0, !cursorReliable, let sure = staleInWord(sel, client, sinceKey: sinceKey) {
                        // Ô đang báo một trạng thái cũ của chính từ này (chậm hơn phím): đọc lại từ ở đó là đọc bản chụp cũ, sửa
                        // theo nó là sửa nhầm chỗ.
                        if sure { laggyUntil = client.currentTime() + Self.lagEpisode }
                        guard Self.continuesWord(ch) else {
                            oweDirectEnd(ch, at: sel.location, client)
                            engine.reset()
                            endDirectWord()
                            staleAt = sel.location
                            return false
                        }
                        return loseTrack("ô còn báo một trạng thái cũ của từ (con trỏ \(sel.location))", at: sel.location, client, owes: ch)
                    }
                    // Con trỏ đã bị dời (vị trí không đổi trong keyDown này): đọc lại từ ở chỗ mới.
                    if !resync(client), Self.continuesWord(ch) {
                        return loseTrack("ngay trước con trỏ là chữ không nạp lại được", at: sel?.location)
                    }
                }
            }
            let before = engine.displayed
            if !marked { wordBeforeKey.become(engine) }
            guard let action = process(ch, release: { anchor += $0.utf16.count }) else {
                guard !engine.isEmpty else {
                    // Không có từ nào bắt đầu (End, mũi tên, dấu câu… ở đầu ô): không giữ chế độ gạch chân vừa chọn cho từ.
                    // (Ô mù — `blindLatched` — cũng vậy: giữ cờ thì đầu từ sau không còn xét gỡ cờ ô mù.)
                    if !callerForcesMarked { marked = false }
                    if Self.producesText(ch) { typedLine.append(String(ch)) } else { forgetLine() }
                    if !marked, Self.producesText(ch) { directCaret = caretAtKey.map { $0 + ch.utf16.count } }
                    separatorAt = marked ? nil : sel?.location
                    spaceMark = endedWord && !marked && ch == " "      // dấu cách kết thúc một từ vừa đi nguyên văn
                    if plainViaCommit, marked, Self.producesText(ch) {
                        let text = keyText ?? String(ch)
                        client.setMarkedText(text)
                        client.insertText(text)
                        return true
                    }
                    return false
                }
                if combinedCommit, marked {
                    return endMarkedWord(with: Self.producesText(ch) ? keyText ?? String(ch) : nil, client,
                                         clear: clearAfterCommit)
                }
                if singleEditPerKey, !marked {
                    return breakWord(with: Self.producesText(ch) ? keyText ?? String(ch) : nil, client)
                }
                spaceMark = !marked && ch == " "          // dấu cách kết thúc một từ đang theo dõi: mốc cho đầu từ sau
                separatorAt = nil
                breakWord(client)
                if Self.producesText(ch) {
                    typedLine.append(String(ch))
                    directCaret = separatorAt.map { $0 + ch.utf16.count }
                } else {
                    forgetLine()
                }
                return false
            }
            if marked { return showMarked(ch, action, before: before, client) }
            let handled = perform(action, client, retry: ch, sel: sel)
            // Phím đi thẳng: ứng dụng tự chèn chữ, con trỏ phải nhích ở phím sau (`lostTrack`).
            passedAt = handled || engine.isEmpty ? nil : sel?.location
            passedWhen = client.currentTime()
            return handled
        }
    }

    /// Gõ trực tiếp, giữa từ, con trỏ ô báo không ở cuối từ: ô đang cho thấy một trạng thái CŨ của chính từ đang gõ (ô báo chậm
    /// hơn phím) chứ con trỏ không bị dời? nil: không. true: chắc chắn — con trỏ nằm giữa từ, chữ từ đầu từ tới đó đúng là
    /// phần đầu của từ, và phím trước mới gõ đây (người dùng không kịp click vào giữa từ rồi gõ tiếp). false: có thể — con trỏ
    /// ở ngay đầu từ, phím trước gõ chưa quá `directLag`: chưa chữ nào của từ được báo (lâu hơn thì từ đã bị xoá thật — ứng
    /// dụng tự xoá ô — và phím này bắt đầu từ mới ở đó).
    private func staleInWord(_ sel: (location: Int, length: Int), _ client: TextClient, sinceKey: Double) -> Bool? {
        let word = Array(engine.displayed.utf16)
        let k = sel.location - anchor
        if k == 0 { return !word.isEmpty && sinceKey < Self.directLag ? false : nil }
        // (Trước cả đầu từ, ngay sau phím trước, mà không xa hơn các ⌫, ← gõ TRƯỚC từ này: chúng giờ mới tới nơi. Không ai kịp dời con trỏ trong chừng đó.)
        if k < 0 { return !word.isEmpty && sinceKey < Self.directLag && -k <= backsBeforeWord && !singleEditPerKey ? false : nil }
        if k > 0, sinceKey < Self.lagEpisode / 2, directStates.contains(where: { $0.utf16.count == k }), let shown = client.text(location: anchor, length: k),
           directStates.contains(shown) { return true }
        guard k > 0, k < word.count, sinceKey < Self.lagEpisode / 2,
              let shown = client.text(location: anchor, length: k), Array(shown.utf16) == Array(word[..<k]) else { return nil }
        return true
    }

    /// Gõ trực tiếp: thôi theo dõi từ đang gõ — phím này và các chữ còn lại của từ đi nguyên văn (xem `untracked`).
    /// `owes`: phím này, khi lý do là ô báo chậm — ô báo kịp thì cả phần đi nguyên văn được sửa lại (`payDirectDebt`). `base`: từ ngay trước phím này.
    private func loseTrack(_ reason: String, at caret: Int?, _ client: TextClient? = nil, owes ch: Character? = nil, base: Engine? = nil) -> Bool {
        log?("gõ trực tiếp: \(reason) — các chữ còn lại của từ \(engine.displayed.debugDescription) đi nguyên văn")
        trace?("gõ trực tiếp: \(reason) — phần còn lại của từ đi nguyên văn")
        if let ch { oweDirect(ch, base: base ?? engine, at: caret, client) } else { directDebt = nil }
        engine.reset()
        forgetLine()
        untracked = true
        untrackedLength = 1
        untrackedFrom = caret
        return false
    }

    // MARK: Sửa lại phần đi nguyên văn, khi ô đã báo kịp

    /// Phím `ch` vào ô nguyên văn. `base`: từ đang gõ, lúc bắt đầu nợ; nil: chỉ ghi thêm vào sổ đang có.
    private func oweDirect(_ ch: Character, base: Engine? = nil, at caret: Int? = nil, _ client: TextClient? = nil) {
        if directDebt == nil {
            guard let base, !singleEditPerKey, !cursorReliable else { return }
            openDebt(base, at: caret, client)
        }
        directDebt?.add(ch)
        directDebt?.lastKeyAt = directKeyAt
        if let debt = directDebt, debt.page.utf16.count > Self.directDebtLimit { directDebt = nil }
    }

    private func openDebt(_ word: Engine, at caret: Int?, _ client: TextClient?) {
        var caret = caret
        if let at = caret, let client, at == 1 || afterPlaceholder(at, client) { caret = at - 1 }
        directDebt = DirectDebt(word, reported: caret ?? anchor, real: word.isEmpty ? caretAtKey : anchor + word.displayed.utf16.count,
                                past: word.isEmpty ? [] : directStates, now: directKeyAt)
    }

    /// Trình soạn kiểu Slate đang rỗng: ngay trước con trỏ là một ký tự giữ chỗ không hiện gì, chữ đầu tiên gõ vào thay nó — con trỏ đứng yên.
    private func afterPlaceholder(_ caret: Int, _ client: TextClient) -> Bool {
        caret > 0 && client.text(location: caret - 1, length: 1)?.unicodeScalars.first.map(Self.placeholders.contains) ?? false
    }
    private static let placeholders: Set<Unicode.Scalar> = ["\u{FEFF}", "\u{200B}", "\u{200C}", "\u{200D}", "\u{2060}", "\u{FFFC}"]

    /// ⌫ xoá chữ cuối của sổ. Trả về số chữ còn lại của từ cuối (0: đã xoá hết từ ấy, hay sổ không theo được nữa).
    private func oweBackspace() -> Int {
        guard directDebt?.erase() == true, let page = directDebt?.page else {
            directDebt = nil
            return 0
        }
        return page.reversed().prefix(while: Self.continuesWord).count
    }

    /// `ch` kết thúc từ lúc ô chưa báo kịp: từ còn phải đổi khi hết ("úer" → "user") thì nợ lần đổi ấy.
    private func oweDirectEnd(_ ch: Character, at caret: Int?, _ client: TextClient) {
        let word = Engine()
        word.become(engine)
        if Self.producesText(ch), case .replace = word.finishWord().action { oweDirect(ch, base: engine, at: caret, client) }
    }

    /// Đầu một từ mới mà ô chưa cho thấy đủ các chữ đã đi nguyên văn: nó còn đang báo chậm (vị trí đọc được không phải đầu từ này), hay nó đã đổi khác?
    /// Đang cho thấy một phần đầu của các chữ ấy: còn chậm. Con trỏ còn đúng chỗ lúc bỏ dở: chỉ khi gõ liền tay — nghỉ tay rồi mà vẫn thế thì có thể chữ
    /// đã bị xoá (tin nhắn vừa gửi).
    private func stillBehind(_ sel: (location: Int, length: Int), _ client: TextClient, sinceKey: Double) -> Bool {
        let now = client.currentTime()
        guard let debt = directDebt, sel.length == 0, now - (debt.erased ? debt.openedAt : debt.seenAt) < Self.behindLimit else { return false }
        // (Đúng chữ, đúng chỗ, mà ô từng như thế ở một phím trước: phím này vào ô rồi thì hết nhập nhằng.)
        let there = debt.matches(sel, client) != nil
        if there, debt.ambiguous { return true }
        let quick = sinceKey < Self.lagPause
        if debt.erased { return !there && quick }
        return debt.partly(at: sel, client) ?? quick
    }
    private static let behindLimit = 3.0
    /// Ngừng gõ chừng này: phím nào cũng đã tới nơi.
    private static let directSettled = 1.0

    /// Hỏi lại ô vài lần sau phím vừa rồi.
    private func directDebtWatch(_ client: TextClient) {
        guard directDebt != nil else { return }
        directDebtSerial &+= 1
        directDebtLook(client, serial: directDebtSerial, after: 0.015, left: 10)
    }

    private func directDebtLook(_ client: TextClient, serial: Int, after delay: Double, left: Double) {
        client.schedule(after: delay) { [weak self, weak client] in
            guard let self, let client, self.directDebtSerial == serial, self.directDebt != nil, !self.payDirectDebt(client),
                  self.directDebtSerial == serial, left > 0 else { return }
            self.directDebtLook(client, serial: serial, after: min(delay * 1.5, 0.25), left: left - delay)
        }
    }

    /// Chỗ con trỏ thật đứng lúc phím này tới. `sel`: ô báo, chỉ tin khi đã nghỉ tay.
    private func knownCaret(_ sel: (location: Int, length: Int)?, sinceKey: Double) -> Int? {
        engine.isEmpty ? caretAtKey ?? (sinceKey >= Self.lagPause ? sel?.location : nil) : anchor + engine.displayed.utf16.count
    }

    /// Chỗ con trỏ phải đứng sau một mũi tên ← → không kèm phím bổ trợ.
    private func caretAfterArrow(_ ch: Character, _ sel: (location: Int, length: Int)?, sinceKey: Double) -> Int? {
        guard keyUnshifted, ch == Self.leftArrow || ch == Self.rightArrow, sel?.length ?? 0 == 0, let known = knownCaret(sel, sinceKey: sinceKey) else { return nil }
        return ch == Self.leftArrow ? max(0, known - 1) : known + 1
    }

    /// ⏎, ⇥, ⎋, mũi tên: sau phím này phần nguyên văn không còn sửa được (tin nhắn đã gửi, con trỏ đã đi chỗ khác). Các phím vừa dồn cục tới thì chỉ
    /// vài chục mili giây nữa là vào ô: chờ chúng một chút.
    private func payBeforeLeaving(_ key: Key, _ client: TextClient) -> Bool {
        guard case let .char(ch) = key, !Self.producesText(ch), let debt = directDebt else { return false }
        let (done, word) = debt.settled()
        guard done + word.finishWord().text != debt.page else { return false }
        let mark = turn
        for _ in 0..<8 where turn == mark && directDebt != nil {
            client.pause(0.01)
            if payDirectDebt(client) { return true }
        }
        return false
    }

    /// Ngay trước con trỏ là đúng mọi chữ của sổ, và con trỏ đã tiến ít nhất ngần ấy phím kể từ lúc bỏ dở: ô có đủ mọi phím đã gõ, không còn phím nào
    /// trên đường. Thay cả đoạn bằng chữ phải có; từ còn dở được gõ tiếp như chưa hề đứt. false: ô chưa cho thấy thế.
    @discardableResult
    private func payDirectDebt(_ client: TextClient) -> Bool {
        guard directDebt != nil, engine.isEmpty, !marked, !inWeb, !inTerminal, hold == nil else { return false }
        let mark = turn
        guard let sel = client.selectedRange(), turn == mark, var debt = directDebt else { return false }
        if sel.location != debt.seen {
            debt.seen = sel.location
            debt.seenAt = client.currentTime()
        }
        // Con trỏ lùi về trước chỗ lúc bỏ dở: ô vừa bị xoá bớt (tin đã gửi, trang tự xoá trắng ô). Từ đây chỉ còn chữ nói được, không phải con trỏ.
        if sel.location < debt.from { debt.erased = true }
        var shown = debt.arrived(at: sel.location) ? debt.matches(sel, client) : nil
        if shown == nil, let raw = debt.remainder(at: sel, client) {
            debt = debt.startingOver(raw, at: sel.location)
            shown = debt.matches(sel, client)
        }
        guard turn == mark else { return false }
        directDebt = debt
        guard let shown, !debt.ambiguous || client.currentTime() - debt.lastKeyAt >= Self.directSettled else { return false }
        let n = shown.utf16.count, start = sel.location - n, (done, word) = debt.settled()
        // (contenteditable: dấu cách cuối dòng là dấu cách không ngắt, để nguyên nó.)
        let right = done.hasSuffix(" ") && word.isEmpty && shown.hasSuffix("\u{a0}") ? done.dropLast() + "\u{a0}" : done + word.displayed
        // Trạng thái mới đặt xong trước khi sửa ô: một phím có thể tới ngay giữa lần sửa.
        directDebt = nil
        directDebtSerial &+= 1
        endDirectWord()
        staleAt = nil
        laggyUntil = -Double.infinity
        sighted = true
        blindLatched = false
        blindSel = nil
        holdMisses = 0
        word.capsLock = engine.capsLock
        engine.become(word)
        if !word.isEmpty { directStates = [word.displayed] }
        anchor = start + done.utf16.count
        // Con trỏ ô còn báo như trước lần sửa này thì nó chưa có lần sửa (`staleWord`).
        let behind = sel.location - anchor
        if behind > 0, behind <= n { lastEdit = (from: String(decoding: Array(shown.utf16).suffix(behind), as: UTF16.self), to: word.displayed) }
        var (kept, insert) = Self.difference(shown, right)
        if insert.isEmpty, kept < n {
            // Chỉ còn phải xoá: ứng dụng bỏ qua một lần chèn rỗng, nên viết lại cả ký tự đứng ngay trước đó.
            guard let last = String(decoding: Array(shown.utf16.prefix(kept)), as: UTF16.self).last else {
                engine.reset()          // (không còn chữ nào của sổ đáng ở lại: để nguyên chúng, người dùng xoá tiếp)
                return true
            }
            kept -= last.utf16.count
            insert = String(last)
        }
        if kept == n, insert.isEmpty {
            log?("gõ trực tiếp: ô đã báo kịp — \(shown.debugDescription) đúng rồi, gõ tiếp")
            return true
        }
        log?("gõ trực tiếp: ô đã báo kịp — sửa \(shown.debugDescription) thành \(right.debugDescription)")
        trace?("gõ trực tiếp: ô đã báo kịp — sửa lại \(n) đơn vị đã đi nguyên văn")
        if kept == n { client.insertText(insert) } else { kitReplace(client, location: start + kept, length: n - kept, with: insert) }
        return true
    }

    /// Số đơn vị đầu giống nhau của hai chuỗi (trùng từng mã Unicode), và phần còn lại của chuỗi mới.
    private static func difference(_ old: String, _ new: String) -> (kept: Int, insert: String) {
        var kept = 0
        var oi = old.startIndex, ni = new.startIndex
        while oi < old.endIndex, ni < new.endIndex, old[oi].unicodeScalars.elementsEqual(new[ni].unicodeScalars) {
            kept += old[oi].utf16.count
            oi = old.index(after: oi)
            ni = new.index(after: ni)
        }
        return (kept, String(new[ni...]))
    }

    // MARK: Giữ phím khi ô báo chậm

    /// Bắt đầu giữ: `ch` là chữ kế tiếp của từ, ô chưa báo kịp phần đã gửi. false: `ch` không nối được vào từ (nơi gọi xử lý
    /// như trước).
    private func holdStart(_ ch: Character, _ client: TextClient, reason: String) -> Bool {
        let shown = engine.displayed, base = Engine()
        base.become(engine)
        guard engine.process(ch) != nil else { return false }
        log?("gõ trực tiếp: \(reason) — giữ phím, chờ ô báo kịp \(shown.debugDescription)")
        trace?("gõ trực tiếp: \(reason) — giữ phím, chờ ô báo kịp")
        hold = Hold(shown: shown, keys: [ch], base: base)
        passedAt = nil
        holdWatch(client)
        return true
    }

    /// Xem lại ô vài lần sau phím vừa giữ; lần cuối mà ô vẫn chưa trả lời thật thì trả phím cho ô (`holdGiveUp`).
    private func holdWatch(_ client: TextClient) {
        holdSerial &+= 1
        let serial = holdSerial
        let delays = [0.004, 0.012, 0.03, 0.07]
        for (i, delay) in delays.enumerated() {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.holdSerial == serial, self.hold != nil else { return }
                // (Phím chen vào trong lúc đọc ô đã xem lại nó: `turn`.)
                if self.holdRelease(client) || self.kitTakesHold(client) { return }
                if i == delays.count - 1, self.holdSerial == serial { self.holdGiveUp(client) }
            }
        }
    }

    /// Ô đã báo đúng chỗ và đúng chữ của phần đang có trên màn hình: thay nó bằng cả từ, hết giữ.
    private func holdRelease(_ client: TextClient) -> Bool {
        let mark = turn
        guard let h = hold, let sel = client.selectedRange(), sel.length == 0 else { return false }
        let n = h.shown.utf16.count
        guard sel.location == anchor + n, n == 0 || client.text(location: anchor, length: n) == h.shown, turn == mark else { return false }
        hold = nil
        holdSerial &+= 1
        holdMisses = 0
        if sel.location > 0 { sighted = true }
        log?("gõ trực tiếp: ô đã báo kịp — thay \(h.shown.debugDescription) bằng \(engine.displayed.debugDescription)")
        trace?("gõ trực tiếp: ô đã báo kịp — sửa \(h.keys.count) phím đã giữ")
        if !replace(h.shown, engine.displayed, client, sel: sel, verified: true) {
            // Chữ vừa đọc còn đúng mà không thay được: trả phím như khi ô không báo kịp.
            hold = h
            return false
        }
        return true
    }

    /// Ô vẫn không trả lời thật: trả các phím đã giữ cho ô. Chèn phím đầu tại con trỏ thật của ô (không cần biết vị trí) rồi xem
    /// con trỏ ô báo:
    /// - đã nhích khỏi đầu văn bản: ô báo con trỏ thật, trước đó chữ cũ đã bị xoá thật (hay ô vừa trả lời được) — đọc lại từ
    ///   đang nằm trước con trỏ, gõ nốt các phím còn giữ lên đó như thường (có dấu);
    /// - vẫn ở đầu văn bản: ô mù — các phím còn lại đi nguyên văn, từ sau soạn bằng InputMethodKit.
    private func holdGiveUp(_ client: TextClient) {
        guard let h = hold else { return }
        let mark = turn
        holdSerial &+= 1
        let rest = h.keys.dropFirst()
        if client.kitField, !kitPlain, kitRefused > 0, kitHave != nil {
            // (Chữ trước nó không vào ô, mà chưa chắc ô là terminal: đưa các phím đã giữ ra bằng đường soạn — xem `kitEdit` —; chữ kế tiếp sẽ cho biết, rồi cả từ được sửa.)
            (hold, kitPassed) = (nil, nil)                 // (từ đây con trỏ nhích là do chính các phím này)
            engine.reset()
            endDirectWord()
            (untracked, untrackedLength, kitRaw) = (true, h.keys.count, true)
            kitHave!.append(String(h.keys))
            kitOwn.formUnion(String(h.keys).unicodeScalars)
            kitUnread = true
            client.insertComposed(String(h.keys))
            return
        }
        if client.kitField, !kitPlain { kitOwn.formUnion(String(h.keys).unicodeScalars) }        // (xterm.js để lại chúng trong ô ẩn, dù có in ra hay không)
        if let first = h.keys.first {
            // (Phím chen vào giữa lúc hỏi ô thấy đúng những gì đã đưa và những gì còn giữ: chính nó lo nốt — `turn`.)
            hold = Hold(shown: h.shown + String(first), keys: Array(rest), base: h.base)
            client.insertText(String(first))
        }
        let after = client.selectedRange()
        guard turn == mark else { return }
        if client.kitField { kitHave = nil }
        hold = nil
        holdMisses += 1
        engine.reset()
        endDirectWord()
        if let after, after.location > 0, after.length == 0 {
            sighted = true
            log?("gõ trực tiếp: ô đã báo con trỏ thật (\(after.location)) — gõ lại \(rest.count) phím còn giữ")
            trace?("gõ trực tiếp: ô đã báo con trỏ thật — gõ lại \(h.keys.count) phím đã giữ")
            if resync(client) {
                let base = engine.displayed
                var ok = true
                for k in rest where ok { ok = engine.process(k) != nil }
                if ok {
                    if engine.displayed != base, !replace(base, engine.displayed, client) {
                        client.insertText(String(rest))
                        engine.reset()
                        untracked = !rest.isEmpty
                        untrackedLength = rest.count
                    }
                    return
                }
            }
            engine.reset()
        } else if !sighted {
            latchBlind(after)
        }
        log?("gõ trực tiếp: ô không trả lời thật — các phím \(String(h.keys).debugDescription) đi nguyên văn")
        trace?("gõ trực tiếp: ô không trả lời thật — \(h.keys.count) phím đã giữ đi nguyên văn")
        if !rest.isEmpty { client.insertText(String(rest)) }
        untracked = true
        untrackedLength = h.keys.count
        // (Ô vừa được gắn, máy đang bận: nó trả lời thật muộn hơn thì sửa lại lúc ấy.)
        let caret = after?.location ?? 0
        if !singleEditPerKey, !cursorReliable, turn == mark {
            directDebt = DirectDebt(h.base, reported: caret, real: nil, past: [], now: directKeyAt)
            for ch in h.keys { directDebt?.add(ch) }
            directDebtWatch(client)
        }
    }

    /// Ký tự còn nằm trong một từ (chữ, số — VNI dùng số làm dấu, `[ ] { }` — Telex dùng cho ư ơ).
    fileprivate static func continuesWord(_ ch: Character) -> Bool {
        ch.isLetter || ch.isNumber || "[]{}".contains(ch)
    }

    /// Gõ trực tiếp, giữa từ: ô nhập liệu cho thấy điều bộ gõ không thể đoán chắc — trả về lý do, khi đó không sửa gì nữa trong
    /// từ này. nil: theo dõi tiếp (kể cả khi con trỏ đã bị dời — `resync` đọc lại từ ở chỗ mới).
    /// - phím trước (chữ hay ⌫) đi thẳng mà con trỏ chưa nhích: ứng dụng chưa xử lý xong phím đó (Chromium / Electron khi trang
    ///   chậm: vị trí và chữ đọc được đến từ bộ đệm chưa cập nhật), hay không cho biết con trỏ thật (Qt5: luôn báo 0);
    /// - con trỏ ở đúng chỗ của từ trước lần thay gần nhất của bộ gõ (bộ đệm chưa có lần thay đó);
    /// - ô báo con trỏ ở đầu văn bản trong khi từ đang gõ nằm sau đó (Qt5).
    /// `lag`: lý do là bằng chứng chắc rằng ô đang báo chậm (xem `laggyUntil`).
    private func lostTrack(_ sel: (location: Int, length: Int)?, now: Double) -> (reason: String, lag: Bool)? {
        guard let sel else { return ("ô không còn cho biết vị trí con trỏ", false) }
        let expected = anchor + engine.displayed.utf16.count
        if sel.location == expected || cursorReliable { return nil }
        // (⌘A chọn từ 0 thì là dời con trỏ thật: đọc lại. Ô đã từng báo con trỏ khác 0 cũng vậy: chữ đã bị xoá / con trỏ đã bị
        // dời thật — đọc lại từ ở đầu ô, phím này bắt đầu từ mới.)
        if sel.location == 0, sel.length == 0, expected > 0, !sighted {
            return ("ô báo con trỏ ở đầu văn bản", false)
        }
        if let at = passedAt, sel.location == at {
            // Từ mới có một chữ mà con trỏ vẫn ở đầu từ sau một lúc lâu: không phải ô báo chậm — chữ đó đã bị xoá (Telegram: gửi
            // tin một chữ "k" bằng ⏎, ô bị xoá trắng mà bộ gõ không thấy ⏎). Đọc lại ở đó, phím này bắt đầu từ mới.
            if at == anchor, sighted, now - passedWhen >= Self.directLag { return nil }
            // Đã lâu hơn mọi ô báo chậm (cùng ngưỡng với `staleInWord`), hay đang có vùng chọn: chữ đó đã bị xoá / đang bị chọn
            // thật (⌘Z, ⌘A — bộ gõ không thấy). Đọc lại từ ở chỗ con trỏ đang đứng.
            if now - passedWhen >= Self.lagEpisode / 2 || (sel.length > 0 && now - passedWhen >= Self.directLag) { return nil }
            return ("con trỏ chưa nhích sau phím đi thẳng (\(at))", at != anchor)
        }
        if now - directKeyAt < Self.lagEpisode / 2, let stale = staleWord(engine.displayed),
           stale.utf16.count != engine.displayed.utf16.count, sel.location == anchor + stale.utf16.count {
            return ("ô chưa có lần thay trước của bộ gõ (con trỏ \(sel.location))", true)
        }
        return nil
    }

    /// Chữ của từ mà ô nhập liệu cho thấy nếu nó chưa có lần thay gần nhất của bộ gõ (`lastEdit`); các chữ đi thẳng sau lần
    /// thay đó nằm ở cuối cả hai.
    private func staleWord(_ word: String) -> String? {
        guard let edit = lastEdit, word.hasPrefix(edit.to) else { return nil }
        return edit.from + word.dropFirst(edit.to.count)
    }

    /// Ứng dụng / InputMethodKit muốn chốt (`commitComposition`) mà ô nhập liệu không mất focus: ứng dụng tự đổi văn bản hay
    /// vùng chọn, InputMethodKit gọi lại quanh lúc gắn bộ gõ… Gõ trực tiếp (không gạch chân, không phải terminal) thì không có
    /// gì để chốt: nếu từ đang gõ vẫn nằm nguyên ngay trước con trỏ thì giữ — mọi lần sửa sau đều đối chiếu lại với màn hình
    /// (`inSync`, `replace`). Bỏ từ ở đây làm các phím vừa gõ mất tác dụng (vd. 'd' của "d9" → "d9ẳng").
    public func commitRequested(_ client: TextClient?) {
        turn &+= 1
        if inWeb, let client {
            // Ô web: bộ gõ tự giữ từ đang gõ — chỉ bỏ khi trang cho thấy chữ đã bị đổi bởi thứ khác.
            if webPending != nil { flushWebPending(client, final: true) }
            if webNeedsProof { webCatchUp(client, settled: webSettled(client)) }
            if engine.isEmpty { return }
            if case .foreign = webRead(client, word: webShadow ?? engine.displayed) { commit(client) }
            return
        }
        if hold != nil { return }                       // đang giữ phím chờ ô báo: không có gì để chốt
        if let client, !marked, client.currentTime() < drawnMoved { return }
        // Còn chữ nằm nguyên văn chờ ô báo kịp: vừa gõ xong thì chờ tiếp. Đã nghỉ tay mà ô vẫn không cho thấy chúng thì có thể đây là một ô khác: bắt đầu lại.
        if directDebt != nil, let client, payDirectDebt(client) || client.currentTime() - directKeyAt < Self.lagPause { return }
        if !marked, !literalTail, !inTerminal, pending == nil, !engine.isEmpty, let client, wordOnScreen(client) {
            log?("commitComposition: gõ trực tiếp, từ \(engine.displayed.debugDescription) vẫn trước con trỏ — giữ")
            return
        }
        commit(client)
    }

    /// Gõ trực tiếp: từ đang gõ vẫn nằm ngay trước con trỏ, đúng như bộ gõ nhớ.
    private func wordOnScreen(_ client: TextClient) -> Bool {
        guard let sel = client.selectedRange(), sel.length == 0, inSync(sel) else { return false }
        let word = engine.displayed
        let n = word.utf16.count
        guard n > 0, sel.location >= n, let text = client.text(location: sel.location - n, length: n) else { return false }
        return text == word
    }

    /// Chốt từ đang gõ (khi ô nhập liệu mất focus, click chuột...).
    /// `clicked`: vì một cú click trong chính ô đang gõ. Gecko: trang đã báo mọi phím trước đó thì thứ duy nhất còn có thể chưa được báo là
    /// cú click ấy (`webLeft`) — nhớ điều đó, không thì từ gõ ngay sau click (chưa tới một giây sau phím cuối) hiện thô tới hết từ.
    public func commit(_ client: TextClient?, clicked: Bool = false) {
        if clicked { webCarry = nil } else { webCarryOver() }
        turn &+= 1
        if let client, hold != nil, !holdRelease(client) { holdGiveUp(client) }
        if let client, directDebt != nil { payDirectDebt(client) }
        if let client { webCheckLeave(client) }
        if let client, webPending != nil { flushWebPending(client, final: true) }
        if let client, webNeedsProof, !webCatchUp(client, settled: webSettled(client)) { _ = webPayDoubted(client) }
        if let client, pending != nil {
            if client.lateEditSafe() {
                settlePending(client)
            } else {
                // Có phím tắt / click sau lần sửa (vd. ⌘V): lần sửa có thể đã lỗi thời — bỏ, và gỡ luôn marked text rỗng
                // (U+200B) đang giữ phím ở Ghostty, không thì ⏎ / ⌫ / mũi tên kế tiếp bị nuốt.
                if pendingClient === client, client.hasMarkedText() { client.setMarkedText("") }
                clearPending()
            }
        }
        if marked, !engine.isEmpty, let client, !markedTextLost(client) {
            insertMarkedTail(engine.finishWord().text, client)
            if clearAfterCommit { client.setMarkedText("") }
        }
        var left: (pending: Set<Int>, final: Int, several: Bool)?
        if clicked, inWeb, webGuessFree, let client {
            if web != nil {
                webLeave(client, text: webHistory.last?.text ?? webBefore)
                left = webLeft
            } else {
                left = webLeftAgain(client, webLeft, idle: webRested(client))
            }
        }
        let caret = clicked && !inWeb && !inTerminal ? client?.selectedRange()?.location : nil
        reset()
        webLeft = left
        if let caret, let client { leftAt = (caret, client.currentTime()) }
    }

    /// Ô đã tự chốt / bỏ phần gạch chân của bộ gõ (ô vốn báo đúng `hasMarkedText`): chốt lại sẽ chèn chữ lần hai.
    private func markedTextLost(_ client: TextClient) -> Bool {
        (markedReported || trustMarked) && !preedit.isEmpty && !client.hasMarkedText()
    }

    // MARK: - Chế độ gạch chân

    /// Ô nhập liệu đang hiện `committed` (đã chốt) rồi tới `preedit` (gạch chân). Với terminal, chỉ phần đã
    /// chốt là đã tới shell, phần gạch chân thì chưa. Để shell thấy chữ ngay khi gõ (gợi ý lệnh, tự hoàn
    /// thành), chỉ gạch chân phần còn có thể đổi:
    /// - Phụ âm đầu từ không bao giờ bị sửa lại (xem `isStableInitial`): cho phím đi thẳng như bình thường.
    /// - Khi từ không còn đổi được nữa (không phải tiếng Việt: `ls`, `brew`, `status`…, hoặc vừa huỷ dấu)
    ///   thì chốt ngay; các chữ cái còn lại của từ đi thẳng.
    /// Gạch chân chỉ còn ở phần từ nguyên âm đầu tiên (hoặc `d`, `w`) tới hết từ, khi từ còn có thể là tiếng Việt.
    private func showMarked(_ ch: Character, _ action: Action, before: String, _ client: TextClient) -> Bool {
        let final = earlyCommit && engine.isFinal
        if earlyCommit, preedit.isEmpty, before == committed, action == .passThrough,
           final || Self.isStableInitial(ch) {
            committed = engine.displayed
            if final { enterLiteralTail() }
            return false
        }
        // Phần đã chốt chỉ gồm phụ âm đầu, không bao giờ đổi: bỏ qua đúng số ký tự đó.
        let tail = String(engine.displayed.dropFirst(committed.count))
        if final {
            client.insertText(tail)
            enterLiteralTail()
        } else {
            client.setMarkedText(tail)
            preedit = tail
            if !tail.isEmpty { lastPreeditLength = tail.utf16.count }
        }
        return true
    }

    private func enterLiteralTail() {
        literalLength = engine.displayed.count
        literalConsonants = engine.displayed.allSatisfy({ $0.isASCII && !"aeiouyAEIOUY".contains($0) }) ? engine.displayed : nil
        engine.reset()
        committed = ""
        preedit = ""
        literalTail = true
    }

    /// Chữ cái không bao giờ bị bộ gõ sửa lại khi nằm trong phụ âm đầu: mọi phụ âm, trừ `d` (dd, d9 → đ,
    /// kể cả gõ ở cuối từ) và `w` (Telex: w → ư). Dấu thanh, dấu mũ, dấu móc chỉ đặt lên nguyên âm; khi khôi
    /// phục từ không phải tiếng Việt, phụ âm đầu cũng giữ nguyên vì được gõ đúng như hiện.
    private static func isStableInitial(_ ch: Character) -> Bool {
        guard let a = ch.asciiValue else { return false }
        let lowered = a | 0x20
        guard lowered >= 97, lowered <= 122 else { return false }
        return !"aeiouydw".utf8.contains(lowered)
    }

    /// Chốt phần chưa chốt của từ (`text`: chữ cuối cùng của cả từ).
    private func insertMarkedTail(_ text: String, _ client: TextClient) {
        let tail = String(text.dropFirst(committed.count))
        if !tail.isEmpty || !preedit.isEmpty { client.insertText(tail) }
    }

    // MARK: - Terminal

    /// Terminal: phím nào không làm đổi chữ thì đi thẳng (shell thấy ngay, gợi ý lệnh hiện ngay); khi cần
    /// thêm dấu thì gửi một lần chuỗi xoá + chữ mới (`emit`). Không đọc được dòng lệnh của shell, nên bộ gõ
    /// chỉ dựa vào chính những gì nó đã gửi; mọi thao tác nó không theo dõi được (phím đặc biệt, click) kết
    /// thúc từ, không bao giờ xoá quá phần do nó gõ ra.
    ///
    /// Phím đi vòng bộ gõ (terminal tự xử lý: ⌘V, mũi tên / Ctrl+A ở iTerm2, Tab / Ctrl+A ở Muxy, mọi phím đặc biệt
    /// ở Terminal.app) và click / cuộn được sổ phím báo qua `gap`: `.interrupted` thì bỏ từ (con trỏ có thể đã đổi
    /// chỗ); `.unsure` thì chưa xoá gì, phím đi nguyên văn, phím sau khi đã chắc chắn sẽ sửa cả từ trong một lần.
    private func handleTerminal(_ key: Key, _ client: TextClient, options: EngineOptions,
                                style: TerminalStyle, repeatDelay: Double?, gap: KeyGap, legacy: String?) -> Bool {
        continueWordOnNextChar = false
        keyScreen = nil
        defer { keyScreen = nil }
        lastInsertStyle = style == .lastInsert
        windowStyle = style == .window
        blindStyle = style.isBlind
        var gap = gap
        drawnStyle = style == .before || style == .steps || client.drawsItself
        if drawnStyle { gap = drawnKey(key, client, gap) }
        if lastInsertStyle {
            // Tern đếm lại từ 0 ở mỗi ⌫. Nó đã quên lần chèn vừa rồi mà bộ gõ không thấy ⌫ nào: có lần nhấn bị đọc sót, chữ trước phím này không còn như bộ gõ nghĩ.
            if !gap.drops, !insertChunk.isEmpty, insertHave(client) == 0 { gap = .bypassed }
            beginInsertKey(key, client, dropped: gap.drops)
        }
        var carry: Character?
        if let text = pending, pendingClient === client {
            // Lần sửa trước (kiểu .deferred, Ghostty) luôn tới shell trước phím này.
            clearPending()
            if client.hasMarkedText() {
                // Nó chưa tới, và phím này tới khi marked text rỗng còn đó. Trong keyDown này Ghostty (nhánh A) chỉ ghi
                // chữ bộ gõ đưa — bỏ ký tự điều khiển đứng riêng — rồi chỉ phát lại ↑ ↓ →; phím khác bị nuốt.
                var printable: Character?
                if case let .char(ch) = key, Self.isPrintable(ch) { printable = ch }
                if gap.drops {
                    // Đã có phím tắt / click đi vòng bộ gõ sau lần sửa đó (vd. ⌘V): lần sửa lỗi thời (DEL sẽ xoá chữ
                    // dán), bỏ. Phím chữ thì tự gửi; phím có byte riêng (⏎, ⌫, ←, Home…) thì gửi các byte đó; phím không
                    // có (⇧⏎, ⌥…) chỉ gỡ marked text (Ghostty nuốt phím này — hiếm: lần sửa phải còn chờ đúng lúc đó).
                    log?("deferred: bỏ lần sửa chưa tới vì có phím / click đi vòng bộ gõ")
                    if let ch = printable {
                        carry = ch
                    } else {
                        resetTerminalWord()
                        if let legacy, legacy.unicodeScalars.count > 1 {
                            client.insertText(legacy)
                        } else if let legacy {
                            // Một byte (⏎ ⇥ ⌫ ⎋ Ctrl+chữ) đứng riêng là ký tự điều khiển, Ghostty bỏ: mở đầu bằng ký tự
                            // thường bị xoá ngay (như `fixLineWithKey`).
                            client.insertText("x\u{7f}" + legacy)
                        } else {
                            client.setMarkedText("")
                        }
                        return true
                    }
                } else if printable == nil, let legacy {
                    // Gửi phím kèm lần sửa trong một lần ghi (không còn là ký tự điều khiển đứng riêng).
                    log?("deferred: gửi lần sửa kèm phím \(legacy.debugDescription)")
                    // ⏎ ⇥ ⎋ chạy lệnh / hoàn thành ngay: từ không phải tiếng Việt được khôi phục trước phím, như khi không có
                    // lần sửa nào còn chờ (`fixLineWithKey`) — không thì "user" + ⏎ gõ liền tay chạy lệnh "ủe".
                    var fix = ""
                    if case .char = key, gap == .none, suspect == nil, onLine == nil, !engine.isEmpty,
                       legacy.unicodeScalars.count == 1 {
                        let old = engine.displayed
                        if case let .replace(_, new) = engine.finishWord().action, !Self.same(old, new) {
                            var oi = old.startIndex, ni = new.startIndex
                            while oi < old.endIndex, ni < new.endIndex, old[oi] == new[ni] {
                                oi = old.index(after: oi)
                                ni = new.index(after: ni)
                            }
                            fix = String(repeating: "\u{7f}", count: old[oi...].unicodeScalars.count) + String(new[ni...])
                            log?("deferred: khôi phục \(old.debugDescription) → \(new.debugDescription) cùng phím")
                        }
                    }
                    var sent = legacy
                    if key == .backspace, onLine == nil, suspect == nil, gap == .none {
                        if engine.isEmpty {
                            lineBackspace(options)
                        } else if case let .replace(old, new) = engine.backspace() {
                            // Bỏ phím gõ nhầm làm cả từ đổi ("cha2p", ⌫ ra "chà"): sửa cả từ thay cho phím xoá, cùng lần gửi này.
                            let same = zip(old.unicodeScalars, new.unicodeScalars).prefix(while: { $0 == $1 }).count
                            sent = String(repeating: "\u{7f}", count: old.unicodeScalars.count - same)
                                + String(String.UnicodeScalarView(new.unicodeScalars.dropFirst(same)))
                        }                       // (không thì từ vẫn khớp: shell xoá đúng ký tự cuối)
                    } else {
                        resetTerminalWord()
                    }
                    client.insertText(text + fix + sent)
                    return true
                } else {
                    log?("deferred: phím kế tiếp tới khi lần sửa chưa tới → gửi ngay trong keyDown")
                    client.insertText(text)
                }
            }
        }
        // Phím tắt / phím đi vòng / click: con trỏ có thể đã đổi chỗ — bỏ từ. Phím đi vòng / click ở terminal cho đọc màn
        // hình thì giữ lại làm giả thuyết, màn hình quyết định sau (`judgeSuspect`).
        if gap == .interrupted || (gap == .bypassed && !screenUsable(client)), !engine.isEmpty {
            log?("có phím / click bộ gõ không thấy: bỏ từ \((onLine ?? engine.displayed).debugDescription)")
            resetTerminalWord()
        }
        if gap.drops { forgetLine() }
        let writtenBefore = termLastWrite
        let handled = handleTerminalKey(key, client, options: options, style: style, repeatDelay: repeatDelay, gap: gap,
                                        legacy: legacy)
        drawnEdited = handled
        if termLastWrite != writtenBefore { probeEcho(client, sentAt: termLastWrite) }
        if lastInsertStyle, !handled { return passInsertKey(key, client, sure: gap == .none || gap == .unverified) }
        if let ch = carry, !handled {
            client.insertText(String(ch))
            return true
        }
        return handled
    }

    private func handleTerminalKey(_ key: Key, _ client: TextClient, options: EngineOptions,
                                   style: TerminalStyle, repeatDelay: Double?, gap: KeyGap, legacy: String?) -> Bool {
        // Terminal không cho đọc màn hình: phím đi vòng / click đã bỏ từ (`handleTerminal`), phím này bắt đầu từ mới.
        let bypassed = gap == .bypassed && screenUsable(client)
        var unsure = gap == .unsure || gap == .unsureSteady || bypassed
        // Có phím đi vòng chắc chắn mà chưa rõ nó làm gì với dòng (kể cả khi màn hình quyết định ngay ở phím này).
        let knownBypassAtEntry = suspect?.bypassKnown == true
        switch gap {
        case .unsureSteady:
            // Không có phím chưa thấy mới kể từ phím trước. Màn hình đã cho thấy tác dụng của các phím chưa thấy thì coi
            // là chắc; chưa thì xem màn hình bây giờ (iTerm2, Terminal.app).
            if suspectSettled || settleSuspect(client, options) { unsure = false }
        case .unsure:
            // Có phím chưa thấy mới: lúc chưa chắc bắt đầu lại từ phím này. Giả thuyết có phím đi vòng chắc chắn thì giữ, nhưng
            // ký tự của phím này (và các ký tự trước) không còn là bằng chứng: phím chưa thấy có thể bấm ngay sau nó.
            if suspect?.bypassKnown == true {
                var isChar = false
                if case .char = key { isChar = true }
                suspect!.proofFrom = suspect!.raw.count + (isChar ? 1 : 0)
            } else {
                suspect = nil
            }
            suspectSettled = false
        case .bypassed:
            // Có phím đi vòng / click trước phím này (hoặc chưa chắc trước hay sau: còn báo ở các phím sau). Không xem màn
            // hình ở phím này: phím đi vòng có thể chỉ vừa được xử lý.
            suspectSettled = false
            if suspect?.bypassKnown != true { suspect = nil }
        case .none:
            if suspect?.bypassKnown == true {
                // Sổ sạch không chứng minh được từ cũ: chỉ màn hình quyết định.
                unsure = !settleSuspect(client, options)
            } else {
                suspect = nil              // không có phím nào đi vòng: từ cũ đúng
                suspectSettled = false
            }
        case .interrupted, .unverified:
            suspect = nil
            suspectSettled = false
        }
        // Phím chắc chắn: đối chiếu với màn hình như thường (con trỏ đã bị dời, shell chưa in lại…). Đã rõ nhờ màn hình
        // thì như sổ phím sạch.
        let screenGap: KeyGap = gap == .unverified ? .unverified : .none
        let now = client.currentTime()
        if let repeatDelay, let bs = lastBackspaceAt, now - bs >= repeatDelay * 0.9 {
            resetTerminalWord()     // có thể Backspace đã được giữ (phím lặp không qua bộ gõ): không biết đã xoá bao nhiêu
        }
        lastBackspaceAt = nil
        // (Hết cục mà chưa có bằng chứng ở phím này thì vẫn chưa sửa được gì: cứ để nguyên phím.)
        let crowded = webTerminal && (client.webCrowded || (crowdOwes && !client.webSwallowsNow))
        if crowdOwes, !crowded, !unsure {
            if case let .char(ch) = key, Self.producesText(ch) { payCrowd(client) }
            if case .backspace = key {
                // xterm.js gửi ⌫ đi TRƯỚC chuỗi sửa cùng phím: ký tự bị xoá tính luôn trong chuỗi.
                let have = crowdLine.have
                var want = crowdWords.map(\.want).joined()
                if engine.isEmpty { lineBackspace(options); want = String(want.dropLast()) } else { _ = engine.backspace(); want += engine.displayed }
                clearCrowd()
                onLine = nil
                termLastWrite = now
                lastBackspaceAt = now
                return emit(have, want, typed: "x", then: "", client, style)
            }
        }
        switch key {
        case .other:
            resetTerminalWord()     // Enter, mũi tên, Ctrl+...: shell tự xử lý, không khôi phục từ sau phím này
            return false
        case .backspace:
            if bypassed {
                resetTerminalWord()      // không biết phím đi vòng đã làm gì với dòng: bỏ từ, ⌫ đi thẳng
                return false
            }
            guard !engine.isEmpty else {
                suspect = nil
                termLastWrite = client.currentTime()
                lastBackspaceAt = termLastWrite
                // (Chưa chắc có phím nào đi vòng không thì không biết trước con trỏ còn gì.)
                let owed = crowdWords
                if unsure { forgetLine() } else { lineBackspace(options) }
                if !owed.isEmpty, !unsure {
                    // (Chỉ tổng của mỗi bên là quan trọng: dòng đang có gì, và phải là gì.)
                    let have = owed.map(\.have).joined(), want = owed.map(\.want).joined()
                    guard !have.isEmpty, !want.isEmpty, want.dropLast().hasSuffix(engine.displayed) else {
                        resetTerminalWord()
                        return false
                    }
                    crowdWords = [(String(have.dropLast()), String(want.dropLast(engine.displayed.count + 1)))]
                    if !engine.isEmpty { (onLine, crowdRaw) = ("", true) }
                }
                return false
            }
            if !unsure { guardCursor(client, gap: screenGap) }
            guard !engine.isEmpty else { return false }
            termLastWrite = client.currentTime()
            lastBackspaceAt = termLastWrite
            if crowded, !unsure {
                // Shell xoá đúng ký tự cuối của dòng.
                let raw = onLine ?? engine.displayed
                _ = engine.backspace()
                if raw.isEmpty, !crowdWords.isEmpty {
                    // (Từ được lùi về: phần của nó trên dòng lệnh nằm chung trong `crowdWords`.)
                    crowdWords = [(String(crowdWords.map(\.have).joined().dropLast()), crowdWords.map(\.want).joined())]
                    (onLine, crowdRaw) = engine.isEmpty ? (nil, false) : ("", true)
                    return false
                }
                let rest = String(String.UnicodeScalarView(raw.unicodeScalars.dropLast()))
                onLine = Self.same(rest, engine.displayed) ? nil : rest
                if engine.isEmpty, let left = onLine {
                    // Từ ấy đã bị xoá hết, mà dòng lệnh còn phím thô của nó ("d9", ⌫ còn "d").
                    crowdWords.append((left, ""))
                    onLine = nil
                }
                crowdRaw = onLine != nil
                return false
            }
            if unsure, var s = suspect {
                // Shell xoá ký tự cuối của dòng, dù có phím đi vòng hay không: ký tự nguyên văn cuối (nếu còn), không thì
                // ký tự cuối của từ cũ.
                if !s.raw.isEmpty {
                    s.raw.removeLast()
                    s.proofFrom = min(s.proofFrom, s.raw.count)    // ký tự gõ sau ⌫ này vẫn là bằng chứng
                } else if !s.oldLine.isEmpty {
                    s.oldLine.removeLast()
                }
                suspect = s
            }
            if let line = onLine, !unsure, webTerminal, webGuessFree, let keys = engine.typedKeys, line == keys {
                // Từ đang hiện đúng các phím của nó (`Engine.endsRaw`): ⌫ bỏ phím cuối, phần còn lại vẫn là các phím đã gõ.
                let rest = String(keys.dropLast())
                onLine = nil
                if rest.isEmpty { engine.reset() } else { engine.resume(keys: rest, shown: rest) }
                return false
            }
            if let line = onLine {
                // Dòng đang khác từ của engine (phím đã đi nguyên văn lúc chưa chắc).
                guard !unsure else {
                    // Vẫn chưa chắc: shell xoá ký tự cuối của dòng; nạp lại phần còn lại (chữ dựng sẵn: mỗi chữ một code
                    // point) để gõ tiếp.
                    var rest = line.unicodeScalars
                    if !rest.isEmpty { rest.removeLast() }
                    let keep = suspect
                    resetTerminalWord()
                    suspect = keep
                    if !rest.isEmpty { engine.seed(String(rest)) }
                    return false
                }
                // Đã chắc: sửa cả từ trong một lần ghi, kể cả phím xoá này (như thể không có lúc chưa chắc).
                _ = engine.backspace()
                onLine = nil
                if windowStyle { return windowBackspace(line, engine.displayed, client, style) }
                if emit(line, engine.displayed, typed: "x", then: "", client, style) { return true }
                onLine = String(String.UnicodeScalarView(line.unicodeScalars.dropLast()))
                return false
            }
            let shown = engine.displayed
            let resumed = adopted?.shown == shown
            let undone = engine.backspace()
            // (Từ được nhận lại rồi ⌫ lẹm vào nó: chữ gõ thêm mà không hợp thành từ ấy vẫn là một từ mới.)
            if resumed { adopted = engine.isEmpty ? nil : Adopted(engine.displayed) }
            if case .passThrough = undone { return false }   // shell xoá 1 ký tự: vẫn khớp
            if !unsure, case let .replace(_, new) = undone {
                // Xoá làm từ đổi chỗ khác nữa: chữ gõ nhầm vừa mất thì phần còn lại lại là tiếng Việt ("tie61nj" ⌫ → "tiến"), dấu
                // thanh về chỗ đúng ("hoàn" ⌫ → "hòa"). Sửa cả từ trong một lần ghi, kể cả phím xoá này — như ô thường.
                if windowStyle { return windowBackspace(shown, new, client, style) }
                if emit(shown, new, typed: "x", then: "", client, style) { return true }
                onLine = String(String.UnicodeScalarView(shown.unicodeScalars.dropLast()))
                return false
            }
            engine.reset()          // chưa chắc dòng lệnh đang có gì: thôi theo dõi từ, xoá như thường
            suspect = nil
            return false
        case let .char(ch):
            if !unsure, !engine.isEmpty { guardCursor(client, gap: screenGap) }
            // ← / → mà dòng lệnh quanh con trỏ là chữ bộ gõ đã thấy gõ ra: biết con trỏ tới đâu.
            let arrow = keyUnshifted && !unsure && gap == .none && !knownBypassAtEntry && (ch == Self.leftArrow || ch == Self.rightArrow)
            let lineSoFar = typedLine
            if engine.isEmpty {
                engine.options = Self.terminalOptions(options)
                onLine = nil
                // Ô tự biết chữ trước con trỏ (đường phím): gõ tiếp vào từ đang nằm sát trước con trỏ, như ở ô đọc được — sau
                // khi xoá dấu cách / con số vừa gõ nhầm sau một từ, phím dấu kế tiếp vẫn vào đúng từ đó ("cấp2", ⌫, rồi 5 ra
                // "cập" chứ không phải "cấp5").
                if !unsure, !arrow, let word = client.knownWordBeforeCaret(), engine.seed(word) {
                    adopted = Adopted(word)
                    log?("gõ tiếp từ đang nằm trước con trỏ: \(word.debugDescription)")
                }
            }
            termLastWrite = client.currentTime()
            if literalWord {
                if ch.isLetter {
                    typedLine.append(String(ch))
                    if !crowdWords.isEmpty { crowdWords.append((String(ch), String(ch))) }
                    return false
                }
                literalWord = false
            }
            var line = onLine ?? engine.displayed      // chữ của từ đang nằm ngay trước con trỏ
            let strayed = onLine != nil
            onLine = nil
            if crowdOwes || crowdRaw, unsure || arrow {
                // Có thể có click xen vào, hay con trỏ sắp lùi vào giữa đoạn còn nguyên phím: thôi, để nguyên.
                resetTerminalWord()
                return false
            }
            if unsure {
                if suspect == nil {
                    suspect = Suspect(oldLine: line, bypassKnown: bypassed, proofFrom: gap == .unsure ? 1 : 0)
                }
                suspect!.raw.append(ch)
            }
            let owes = crowdRaw || !crowdWords.isEmpty
            guard process(ch, release: {
                typedLine.append($0)
                if owes { crowdWords.append((String(line.prefix($0.count)), $0)) }
                line = String(line.dropFirst($0.count))
            }) != nil else {
                // Hết từ (dấu cách, dấu câu…): khôi phục từ không phải tiếng Việt trước ký tự này. Lúc chưa chắc, chữ / số
                // làm hết từ cũ (từ cũ không còn là tiếng Việt) vẫn có thể là một phần của từ bắt đầu lại: giữ `suspect`.
                if !(unsure && (ch.isLetter || ch.isNumber)) { suspect = nil }
                let keys = engine.typedKeys, wordOptions = engine.options
                let finished = engine.finishWord()
                var target = finished.text
                if case let .replace(_, new) = finished.action { target = new }
                // Sổ dòng lệnh: từ này (đúng như nó nằm lại trên dòng) và ký tự kết thúc nó.
                func note(_ shown: String) {
                    if arrow {
                        typedLine = lineSoFar
                        typedLine.append(word: shown, keys: Self.same(shown, target) ? keys : nil, options: wordOptions)
                        return moveInLine(ch, options)
                    }
                    guard Self.producesText(ch) else { return forgetLine() }
                    typedLine.append(word: shown, keys: Self.same(shown, target) ? keys : nil, options: wordOptions)
                    typedLine.append(String(ch))
                }
                crowdRaw = false
                if crowded, !unsure, Self.producesText(ch), !crowdWords.isEmpty || !Self.same(line, target) {
                    // Phím dồn cục: từ này nằm nguyên phím, hết cục sẽ được sửa cùng các từ khác.
                    note(target)
                    crowdWords.append((line + String(ch), target + String(ch)))
                    return false
                }
                if client.webCrowdUnproven, !crowdWords.isEmpty || !Self.same(line, target) {
                    resetTerminalWord()
                    return false
                }
                if !crowdWords.isEmpty {
                    // ⏎ ⇥ ⎋ ngay sau cục ấy: cả đoạn được sửa cùng phím.
                    (line, target) = (crowdWords.map(\.have).joined() + line, crowdWords.map(\.want).joined() + target)
                    crowdWords = []
                }
                // ⏎ ⇥ ⎋ chạy lệnh / hoàn thành ngay, người dùng không kịp thấy dòng đã sửa: chỉ sửa kèm phím (từ còn phím đi
                // nguyên văn lúc chưa chắc, từ không phải tiếng Việt cần khôi phục) khi sổ phím chứng minh không có phím nào đi
                // vòng — không bao giờ dựa vào màn hình, kể cả khi màn hình vừa quyết định giả thuyết có phím đi vòng.
                if webTerminal, webTerminalStrict, !webGuessFree, client.webTakesTextBeforeReturn, ch == "\r" || ch == "\n" || ch == "\t" {
                    // Terminal vẽ trong trang, Chromium: gửi "\r" như chữ thì ô nhập ẩn chỉ nhận một dấu xuống dòng, không phải phím ⏎.
                    // Chromium phát chuỗi sửa rồi mới phát phím thật của cùng lần nhấn (`keyEvent:`, lệnh insertNewline: /
                    // insertTab:): sửa từ, phím đi thẳng. (xterm.js đánh rơi chuỗi đi trước ⏎: ở đó dấu xuống dòng đi cùng chuỗi — dòng
                    // lệnh vẫn chạy, ứng dụng chat trong terminal có thể coi là xuống dòng — còn hơn gửi đi một từ sai.)
                    if gap == .none, !unsure, !knownBypassAtEntry, !Self.same(line, target) {
                        emit(line, target, typed: "x", then: "", client, style)
                    }
                    forgetLine()
                    return false
                }
                if gap == .none, !unsure, !knownBypassAtEntry, !Self.isPrintable(ch),
                   let handled = fixLineWithKey(line, target, legacy: legacy, client, style) {
                    if arrow { note(target) } else { forgetLine() }
                    return handled
                }
                guard Self.isPrintable(ch), !unsure, !Self.same(line, target), emit(line, target, typed: ch, then: String(ch), client, style) else {
                    note(line)
                    return false
                }
                note(target)
                return true
            }
            // Gecko đưa ⏎ cho terminal của trang TRƯỚC mọi chữ bộ gõ chèn trong cùng phím ấy: từ phải trả về các phím đã gõ thì trả về ngay từ bây giờ ("user" rồi ⏎, tới 1.16.0 ra "ủe").
            let early = webTerminal && webGuessFree && !unsure && !crowded && engine.endsRaw
            let target = early ? engine.typedKeys ?? engine.displayed : engine.displayed
            if Self.same(line + String(ch), target) {                  // shell gõ đúng ký tự này
                crowdRaw = false
                if early { onLine = target }
                return false
            }
            if crowded, !unsure {
                (onLine, crowdRaw) = (line + String(ch), true)
                return false
            }
            if lastInsertStyle, !unsure, !strayed, ch.isLetter, !engine.isSyllable, engine.typedKeys == target {
                // Chữ này làm từ không còn là tiếng Việt: thường là gõ nhầm rồi ⌫ ngay, mà sau ⌫ thì Tern không cho sửa lại nữa. Để nó đứng sau từ đang có dấu; phím
                // kế tiếp không phải ⌫ thì mới trả cả từ về các phím đã gõ.
                onLine = line + String(ch)
                return false
            }
            if unsure {
                // Chưa chắc con trỏ còn ngay sau từ: không xoá gì, phím đi nguyên văn; khi chắc chắn thì sửa cả từ.
                onLine = line + String(ch)
                log?("chưa chắc có phím đi vòng bộ gõ không: \(ch) đi nguyên văn, dòng \(onLine!.debugDescription)")
                return false
            }
            if emit(line, target, typed: ch, then: "", client, style) {
                if early { onLine = target }
                return true
            }
            // (`.lastInsert`) Phải sửa xa hơn lần chèn gần nhất: phím đi thẳng, hiện ra đúng cột thì sửa (`tryReach`). Không làm vậy được thì cả từ để nguyên văn như đã gõ.
            // (Trả cả từ về các phím đã gõ thì không đáng xoá chữ cũ: để phím ấy đứng sau từ đang có dấu.)
            if mayReach(line), engine.typedKeys != target {
                onLine = line + String(ch)
                reachWaits = true
                lookForReach(client)
                return false
            }
            engine.reset()
            typedLine.append(line + String(ch))
            literalWord = true
            return false
        }
    }

    // MARK: Terminal vẽ trong trang ở WebKit

    /// Ô WebKit đang gõ là ô nhập ẩn của một terminal vẽ trong trang: xterm.js trong các ứng dụng nhúng WKWebView (trình quản lý SSH, ứng dụng Tauri), trang terminal mở bằng Safari, wterm.
    /// Trang in chữ thường và con số ngay ở keydown rồi chặn phím lại, nên chúng không bao giờ vào ô; xterm.js chỉ để lại trong ô dấu cách, chữ hoa và những gì bộ gõ chèn, tới ⏎ thì xoá sạch; wterm không để lại gì.
    /// Tới 1.22.0 GTV tưởng ô ấy báo con trỏ chậm: từ nằm nguyên con số, hay thừa chữ (người dùng, 31/12/2026).
    /// Câu hỏi về ô WebKit được chính trang trả lời, sau mọi phím đã tới nó. Chữ vừa bấm không vào ô, ô không có gì khác, mà ô lại nhích đúng một cột trên màn hình (xterm.js dời ô ẩn theo con trỏ của nó): chắc chắn là terminal.
    /// Ô không nhích (máy chủ ở xa chưa in chữ ấy lại, terminal không dời ô) thì phải hai chữ liền nhau như vậy: ô chỉ nhận chữ số cũng bỏ một chữ cái gõ nhầm vào đầu.
    public private(set) var kitTerminal = false
    /// Những gì phải có trong ô ấy từ đầu ô tới con trỏ.
    private var kitKept: [UInt16] = []
    /// Những trạng thái ngay trước đó của `kitKept`, và lúc chúng hết đúng. Phím tới dồn một cục thì có câu hỏi được trả lời trước khi trang nhận thứ vừa gửi (đo ở WKWebView 31/12/2026: 3 trong 40 cục phím; hỏi lại nửa mili giây sau
    /// là đúng): ô còn đứng ở một trạng thái vừa qua thì nó chỉ báo chậm, không phải một ô khác.
    private var kitEarlier: [(kept: [UInt16], until: Double)] = []
    private static let kitLate = 0.3
    /// Đã thấy ô của terminal này giữ thứ được đưa vào nó (xterm.js); wterm thì lúc nào cũng làm trống ô ngay.
    private var kitHolds = false
    /// Đã hai lần thấy ô trống trơn dù dấu cách, chữ hoa hay lần sửa vừa vào nó (`kitBare`), mà chưa lần nào thấy nó giữ gì: terminal kiểu wterm. Nó nhận chữ chèn thường, ở mọi lúc; còn soạn chữ thì nó mở ra một khung trắng.
    /// (Một lần thì chưa đủ: trang có thể vừa tự làm trống ô của xterm.js, mà ở đó chữ chèn thường thì mất khi còn phím đang giữ.)
    private var kitEmpties = false, kitBare = 0
    private func kitKeeps(_ kept: [UInt16], _ client: TextClient) {
        kitEarlier = (kitEarlier + [(kitKept, client.currentTime())]).suffix(4)
        kitKept = kept
    }
    /// Phím ra chữ vừa đi thẳng tới trang: con trỏ lúc ấy, lúc nào, có phải chữ mà xterm.js không bao giờ để vào ô không (chữ hoa thì nó để), và đã được tính là không vào ô chưa.
    private var kitPassed: (at: Int, when: Double, plain: Bool, counted: Bool)?
    /// Số chữ liền nhau đã không vào ô.
    private var kitRefused = 0
    /// Ô đứng ở đâu trên màn hình trước chữ đầu tiên chưa kết luận được gì, và từ đó đã có bao nhiêu chữ đi thẳng.
    private var kitStood: (place: KitPlace, keys: Int)?
    /// Các phím của từ đang gõ đã đi thẳng tới trang; nil: từ này đã có lần sửa kiểu ô thường — nếu ô là terminal thì không biết nó in ra gì. `kitRaw`: có phím không đi qua đường gõ thẳng (`engine` chưa biết nó).
    private var kitHave: String? = ""
    private var kitRaw = false
    /// Từ ấy mở đầu bằng một chữ bộ gõ chèn thường (Telex `w` → "ư"): wterm in nó rồi làm trống ô ngay; xterm.js để nó lại trong ô, mà có in hay không thì không biết.
    private var kitLoose = false
    /// Mọi phím từ đầu khoảng chưa chắc ấy, kể cả phím dấu; ở ô có thể là terminal (`kitCareful`) thì qua cả dấu cách: từ nào hết trước khi biết chắc thì lúc biết rồi vẫn được trả đủ dấu ("Ở đây" ngay sau ⌘F).
    private var kitKeys = ""
    private static let kitKeysLimit = 80
    /// Phím phải nằm yên chừng này rồi mới kết luận được là trang đã không nhận nó.
    private static let kitSettles = 0.03

    /// Ô đã cho thấy nó giữ chữ thường: khỏi hỏi nó thêm câu nào, tới khi đổi ô, có cú bấm chuột, hay con trỏ lại đứng yên sau một chữ (`lostTrack`).
    private var kitPlain = false
    /// Trang này đã có lần cho thấy một terminal: ô ẩn của nó cao bao nhiêu. Con số ấy không đổi dù trong ô có gì (đo ở WKWebView, macOS 27: xterm.js 12 ở mọi phím, wterm 21): ô cao khác là một ô khác. Ô cao bằng thì chưa chắc:
    /// xterm.js không đặt cỡ chữ cho ô ẩn, nên ở trang nào cho mọi ô theo cỡ chữ của trang (Bootstrap, Tailwind) thì ô thường cũng cao đúng như vậy.
    private var kitHeight: Double?
    /// … và vùng màn hình ô ấy đã từng đứng lúc chắc chắn là của terminal.
    private var kitArea: (left: Double, right: Double, low: Double, high: Double)?
    private func kitSeen(_ place: KitPlace) {
        let a = kitArea ?? (place.x, place.x, place.y, place.y)
        kitArea = (min(a.left, place.x), max(a.right, place.x), min(a.low, place.y), max(a.high, place.y))
    }
    private func kitInside(_ place: KitPlace) -> Bool { kitArea.map { Self.kitWithin($0, place) } ?? false }
    private static func kitWithin(_ a: (left: Double, right: Double, low: Double, high: Double), _ place: KitPlace) -> Bool {
        place.x >= a.left - 72 && place.x <= a.right + 72 && place.y >= a.low - 30 && place.y <= a.high + 30
    }
    /// Đúng ô ẩn đã gặp ở trang này: cao bằng nó, và đứng ở chỗ nó vẫn đứng.
    private func kitSame(_ place: KitPlace) -> Bool { kitHeight.map { abs($0 - place.height) <= 0.6 } ?? false && kitInside(place) }
    /// Ô cao đúng như ô ẩn của một terminal đã gặp ở trang này, hay ở ứng dụng này: có thể là nó.
    private func kitLike(_ place: KitPlace?, _ client: TextClient) -> Bool {
        guard let place else { return false }
        return ([kitHeight].compactMap { $0 } + client.kitHeights).contains { abs($0 - place.height) <= 0.6 }
    }
    /// Ở terminal: ô đứng đâu lúc phím trước được bấm, phím ấy có phải chữ thường không, có ra chữ không, và lúc nào.
    private var kitLast: (place: KitPlace, letter: Bool, prints: Bool, when: Double)?
    /// wterm làm trống ô sau mọi chữ nó nhận. Một trang tự vẽ chữ, hay chuyển phím cho một máy khác (màn hình từ xa trong trình duyệt), cũng có thể làm y như vậy — mà ở đó ký tự xoá là rác, và tới 1.22.0 GTV soạn từng từ, gõ đúng. Vài lần sửa đầu
    /// phân biệt được chúng (`kitIsTerminal`): terminal nhận một ký tự xoá và một chữ thì con trỏ đứng nguyên; trang vẽ thì nhích thêm một chữ; trang chuyển phím thì ô không bao giờ nhích. xterm.js để lại cả lần sửa trong ô: biết ngay.
    private var kitTrusted = false
    /// Ô đã có lần nhích theo chữ; số lần sửa đã gửi lúc còn chưa tin, lần đầu là lúc nào, và từ đó đã nhìn được chỗ của ô sau mấy phím.
    private var kitWalks = false, kitEdits = 0, kitFirstEdit = 0.0, kitGlances = 0
    /// Terminal đã tin gần đây nhất, nhớ qua lúc đổi ứng dụng: ô ẩn của nó cao bao nhiêu, từng đứng ở vùng nào. Quay lại đúng chỗ ấy thì khỏi xét lại từ đầu.
    private var kitFormer: (height: Double, area: (left: Double, right: Double, low: Double, high: Double))?
    private func kitWasHere(_ place: KitPlace) -> Bool { kitFormer.map { abs($0.height - place.height) <= 0.6 && Self.kitWithin($0.area, place) } ?? false }
    /// Mỗi lần tay nghỉ ở một terminal đã tin: ô ẩn của nó đứng đâu, nó có phải loại tự làm trống ô không (`kitEmpties`). Sang ứng dụng khác rồi quay lại, hay bấm chuột vào chính terminal ấy, mà ô đang gõ đứng ĐÚNG một trong những chỗ gần đây nhất, tới từng
    /// điểm, cao bằng nó, trong ô chỉ có những thứ terminal để lại: vẫn là nó, từ phím đầu tiên. (Tới 1.23.0 thì phải đợi một chữ thường không vào ô mới biết: từ đầu viết hoa ra dấu muộn một chữ, cả từ viết hoa thì nằm nguyên không dấu.)
    /// (Chỉ nơi ô ẩn cao như một ô trang chưa cho kiểu chữ nào: 12 điểm. Trang cho mọi ô cùng một phông thì ô thường cũng cao đúng bằng nó, và một ô nằm trùng chỗ sẽ nhận ký tự xoá.)
    private var kitRests: [(place: KitPlace, empties: Bool)] = []
    private static let kitUnstyled = 12.6
    private func kitAtRest(_ place: KitPlace?) -> (place: KitPlace, empties: Bool)? {
        guard let place else { return nil }
        return kitRests.last { abs(place.x - $0.place.x) < 1 && abs(place.y - $0.place.y) < 1 && abs(place.height - $0.place.height) <= 0.6 }
    }
    /// Một lúc sau phím cuối (máy chủ ở xa thì chữ được in lại muộn: xem lần nữa). Vừa có gì đó có thể đã đưa con trỏ sang ô khác thì thôi.
    private func kitRestSoon(_ client: TextClient) {
        kitSerial &+= 1
        let serial = kitSerial
        for delay in [0.35, 1.2] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.kitSerial == serial, self.kitTerminal, self.kitTrusted, !self.kitDoubts, client.kitField, client.lateEditSafe() else { return }
                // (Chỉ nhìn: một phím có thể được xử lý trọn vẹn giữa một câu hỏi, và khi ấy điều vừa thấy đã cũ.)
                let mark = self.turn, kept = self.kitKept, n = min(kept.count, 16)
                guard let place = client.kitPlace, place.height <= Self.kitUnstyled, self.kitSame(place), let sel = client.selectedRange(), sel.length == 0, sel.location == kept.count else { return }
                let shown = client.text(location: kept.count - n, length: max(n, 1)) ?? ""
                guard self.turn == mark, self.kitSerial == serial, self.kitTerminal,
                      kept.isEmpty ? shown.isEmpty : Array(shown.utf16).elementsEqual(kept.suffix(n), by: { $0 == $1 || ($0 == 0xA0 && $1 == 0x20) }) else { return }
                self.kitRests = (self.kitRests.filter { abs($0.place.x - place.x) >= 1 || abs($0.place.y - place.y) >= 1 } + [(place, self.kitEmpties)]).suffix(6)
            }
        }
    }
    /// Phím đầu tiên của một từ mới ở ô chưa biết là gì: ô ấy có phải terminal vừa rời đi không.
    private func kitReturns(_ client: TextClient) -> Bool {
        // (Từ đang gõ dở thì ô đã được xét từ đầu từ ấy. Bộ máy còn giữ một từ thì đó là từ gõ trước khi rời đi.)
        guard hold == nil, kitKeys.isEmpty, kitPassed == nil else { return false }
        let mark = turn, place = client.kitPlace
        guard let place, let rest = kitAtRest(place), let sel = client.selectedRange(), sel.length == 0, kitLooks(client, sel.location), turn == mark else { return false }
        let kept = sel.location > 0 ? Array((client.text(location: 0, length: sel.location) ?? "").utf16) : []
        guard turn == mark, kept.count == sel.location else { return false }
        kitForget()
        resetTerminalWord()
        endDirectWord()
        directDebt = nil
        (kitKept, kitHolds, kitEmpties, kitBare) = (kept, !kept.isEmpty, rest.empties && kept.isEmpty, 0)
        (kitTerminal, kitTrusted, kitHeight, kitArea) = (true, true, place.height, kitFormer?.area ?? kitArea)
        kitSeen(place)
        log?("ô WebKit: đúng chỗ terminal vừa rời đi (\(place)), trong ô \(kept.count) đơn vị — gõ kiểu terminal ngay")
        trace?("ô WebKit: đúng chỗ terminal vừa rời đi — gõ kiểu terminal ngay")
        return true
    }
    /// Ô này đã cho thấy nó không phải terminal: gõ như ở mọi ô không cho biết con trỏ, tới khi sang ô khác hay có cú bấm chuột.
    private var kitDrawn = false
    private func kitIsTerminal(_ now: KitPlace, _ t: Double) -> Bool {
        guard !kitTrusted else { return true }
        if kitKept.contains(0x7F) { kitTrusted = true; return true }
        guard let last = kitLast, last.prints, t - last.when >= 0.045 else { return true }
        // (Chỉ so cột: màn hình cuộn thì dòng đổi mà cột không. Chữ hẹp nhất — "i", "l" — cũng rộng hơn một điểm.)
        let dx = now.x - last.place.x
        if abs(now.y - last.place.y) > 4 { kitWalks = true }
        if abs(dx) < 1 {
            if kitWalks, kitEdits > 0 { kitTrusted = true; return true }
        } else {
            kitWalks = true
            if dx < 0 || dx > max(now.height, last.place.height) * 1.05 { return true }              // (con trỏ nhảy đi chỗ khác: phím này không nói lên điều gì)
        }
        if kitEdits > 0 { kitGlances += 1 }
        // (Máy chủ ở xa in lại muộn tới một phần ba giây: đủ lâu, đủ nhiều phím thì mới kết luận — nhầm một terminal thành thứ khác là chữ ở đó lại bị gạch chân.)
        // Và chỉ kết luận ở giữa hai từ: từ đang gõ dở thì gõ nốt theo kiểu cũ.
        return kitEdits < 3 || kitGlances < 8 || t - kitFirstEdit < 1.5 || !engine.isEmpty || onLine != nil
    }
    /// Lúc các phím ra chữ gần đây được bấm, và mấy phím trong đó có thể chưa được in ra lúc nhìn ô (máy chủ ở xa: tới một phần ba giây).
    private var kitFlying: [Double] = [], kitAhead = 0
    /// Con trỏ có thể đã sang một ô khác của trang mà không ai báo: ⌘F, ⌘K…, cú bấm chuột, hay ô bỗng đứng ngoài vùng của terminal (`kitArea`). Ô trống thì trông y như ô ẩn của terminal. Chữ thường tự nó chứng tỏ ngay ở phím sau
    /// (`kitStands`); chữ hoa và chữ bộ gõ chèn thì cả hai loại ô đều giữ, nên từ mở đầu bằng chúng phải được sửa cẩn thận (`kitCareful`), không gửi ký tự xoá nào.
    private var kitDoubts = false
    /// Số lần đã thấy ô nhích theo đúng chữ vừa gõ: chừng ấy lần rồi thì nhớ là ứng dụng này có terminal vẽ trong trang (`TextClient.kitFound`).
    private var kitMoves = 0
    private static let kitMovesToKnow = 6

    /// Chữ có dấu mà bộ gõ vừa đặt vào một ô chưa biết là gì: có nó trong ô thì ô ấy vẫn có thể là ô nhập ẩn của terminal.
    private var kitOwn: Set<Unicode.Scalar> = []
    /// Ô chưa biết là gì, mà cao đúng như ô ẩn của terminal đã gặp (`kitLike`): từ mở đầu bằng chữ hoa thì xem như ô thường cho tới chữ thường đầu tiên (xterm.js để chữ hoa lại trong ô). Lần sửa trong lúc ấy đi bằng đường
    /// soạn: ô thường nhận nó như mọi lần sửa, còn xterm.js thì chắc chắn không in gì — lần chèn thường thì nó lúc in lúc không, tuỳ phím trước đã được nhả ra chưa.
    private var kitCareful = false
    /// Ô đang đứng đúng chỗ của terminal đã gặp ở trang này, hay của terminal vừa gõ trước lúc đổi ứng dụng.
    private var kitHere = false

    /// CodeMirror 5 (HackMD, HedgeDoc, W3Schools, phpMyAdmin) nhận chữ ở một ô khuất chạy theo con trỏ nó tự vẽ, và xử lý ⌫ ngay ở keydown rồi làm trống ô ấy: chữ trước con trỏ không còn trong ô, dấu gõ sau đó không sửa được gì nữa ("tuye65t", ⌫ ⌫, 3 ra "tuy3" —
    /// gõ thật 01/01/2027, 1.23.0 cũng vậy). Nó chỉ nhìn những gì đổi trong ô, nên ở đó bộ gõ tự bỏ ký tự cuối bằng một lần thay như mọi lần sửa dấu, và trang thấy phím ấy là phím của bộ gõ (`kitBackspace`).
    /// Nhận ra nó bằng chỗ con trỏ đứng trên màn hình, kể từ lúc ô trống: chữ đầu tiên đẩy nó đi HAI bề rộng, chữ thứ hai không dời nó chút nào, từ chữ thứ ba thì mỗi chữ một bề rộng (ô khuất hẹp hơn một chữ nên trình duyệt cuộn nó theo chữ, muộn một nhịp —
    /// W3Schools thật, đo qua bộ gõ 02/01/2027: "tuyệ" ở 240 240 249 258, dòng cao 17). Ở mọi trình soạn khác đã đo (Monaco, Ace, CodeMirror 6, Slate, Quill, ProseMirror, Lexical, StackEdit) và ô của Google, chữ thứ hai đẩy nó đi 7–13 điểm; ô canh phải, ô đã đầy
    /// thì nó đứng yên ở MỌI chữ. Trình soạn làm trống ô sau mỗi lần con trỏ của nó dời (mũi tên, ⏎, cú bấm, xoá cả đoạn), nên lần nào ô trống cũng đo lại; ô thường chỉ tốn hai câu hỏi ở hai chữ đầu.
    /// Phải chắc: ở CodeMirror 6 mà bộ gõ tự bỏ ký tự cuối thì trình soạn xoá thêm một chữ nữa (trang thật 01/01/2027; người rà: 1.144 trong 1.517 phiên khi còn tin vào ô trống trơn sau ⌫).
    /// Con trỏ đứng đâu lần đầu thấy ô có một chữ, rồi hai chữ, kể từ lúc nó trống.
    private var kitRun: (one: KitPlace, two: KitPlace?)?
    /// Từ lúc gắn, trang đã có lần cho thấy nó là loại ấy: hai chữ đầu là đủ.
    private var kitMirrored = false
    /// Con trỏ vừa đọc ở phím này.
    private func kitFollow(_ client: TextClient, _ sel: (location: Int, length: Int)?) {
        guard client.kitField, !kitTerminal, let sel, sel.length == 0 else { return }
        let mark = turn
        switch sel.location {
        case 0: kitRun = nil
        case 1 where kitRun == nil: if let place = client.kitPlace, turn == mark { kitRun = (place, nil) }
        case 2: if let run = kitRun, run.two == nil, let place = client.kitPlace, turn == mark { kitRun = (run.one, place) }
        default: break
        }
    }
    private func kitMirrors(_ client: TextClient, _ at: Int) -> Bool {
        guard let run = kitRun, let two = run.two, abs(run.one.y - two.y) <= 4 else { return false }
        let still = abs(two.x - run.one.x)
        if kitMirrored { return still <= 1.6 }
        guard at >= 3, let place = client.kitPlace, abs(place.y - two.y) <= 4, abs(place.height - two.height) <= 1.6 else { return false }
        let step = (place.x - two.x) / Double(at - 2)
        guard (0.3...0.9).contains(step / place.height), still <= 0.2 * step else { return false }
        kitMirrored = true
        log?("ô WebKit: chữ thứ hai không dời con trỏ, mỗi chữ sau dời \(Int(step)) điểm, dòng cao \(Int(place.height)) — ô khuất chạy theo con trỏ trang tự vẽ")
        trace?("ô WebKit: ô khuất chạy theo con trỏ trang tự vẽ (CodeMirror 5) — bộ gõ tự làm ⌫ ở đó")
        return true
    }
    private func kitBackspace(_ client: TextClient) -> Bool {
        guard kitRun?.two != nil, client.kitField, !kitTerminal, !kitDrawn, !marked, !literalTail, !untracked, hold == nil, directDebt == nil, !singleEditPerKey, !cursorReliable else { return false }
        let mark = turn
        guard let sel = client.selectedRange(), sel.length == 0, sel.location >= 2, kitMirrors(client, sel.location), turn == mark else { return false }
        let word = engine.displayed, n = min(sel.location, max(16, word.utf16.count + 2))
        guard let shown = client.text(location: sel.location - n, length: n), turn == mark, let last = shown.last, let before = shown.dropLast().last,
              before.isLetter || before.isNumber, last.isLetter || last.isNumber || last == " " || last == "\u{A0}" else { return false }   // (ở đầu dòng, sau dấu ngoặc thì trình soạn có cách xoá riêng của nó)
        var old = String(last), new = ""
        if !engine.isEmpty {
            guard sel.location == anchor + word.utf16.count, shown.hasSuffix(word) else { return false }
            _ = engine.backspace()
            (old, new) = (word, engine.displayed)
        }
        // (InputMethodKit không chuyển đi một chuỗi rỗng: viết lại cả ký tự đứng ngay trước chỗ xoá.)
        var (kept, insert) = Self.difference(old, new), ahead = ""
        if insert.isEmpty {
            if let back = String(decoding: Array(old.utf16.prefix(kept)), as: UTF16.self).last { (kept, insert) = (kept - back.utf16.count, String(back)) } else { (ahead, insert) = (String(before), String(before)) }
        }
        let from = sel.location - old.utf16.count + kept - ahead.utf16.count
        kitReplace(client, location: from, length: sel.location - from, with: insert)
        if !engine.isEmpty { (lastEdit, passedAt) = ((from: old, to: new), nil) }
        return true
    }

    private func kitForget() {
        (kitTakes, kitTrial) = (nil, nil)
        (kitTerminal, kitKept, kitPassed, kitRefused, kitStood) = (false, [], nil, 0, nil)
        (kitHave, kitKeys, kitRaw, kitPlain, kitOwn, kitLast, kitDoubts) = ("", "", false, false, [], nil, false)
        (kitLoose, kitUnread, kitEarlier, kitTail, kitErased) = (false, false, [], "", false)
    }

    /// Ô này có nhận một lần thay thường không; nil: chưa biết. Trang luyện gõ (Monkeytype) huỷ mọi lần chèn đè lên một vùng (`beforeinput`): con số đã mất mà chữ vẫn chưa có dấu, và từ đó cả từ nằm nguyên con số (gõ thật ở WebKit 01/01/2027, 1.23.0 cũng vậy).
    /// Phần soạn thì trang không huỷ được: ở ô như vậy mọi lần sửa đi bằng đường soạn.
    private var kitTakes: Bool?
    /// Lần thay đầu tiên ở ô chưa biết ấy: chỗ nào, chữ cũ, chữ mới.
    private var kitTrial: (at: Int, old: String, new: String, when: Double)?
    private func kitTry(_ client: TextClient, at: Int, old: String, new: String) {
        // (Lần sửa sau thay đúng chỗ của lần trước khi chưa kịp xem lần ấy: chính bộ gõ vừa viết lại chữ cũ — "thưo" thành "thuơ" —, không phải trang đã bỏ nó.)
        kitTrial = nil
        guard client.kitField, kitTakes == nil, !old.isEmpty, old != new else { return }
        let when = client.currentTime()
        kitTrial = (at, old, new, when)
        for delay in [0.03, 0.09] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.kitTrial?.when == when, client.kitField else { return }
                self.kitLookTaken(client)
            }
        }
    }
    /// Lần thay ấy đã vào ô chưa. Trang trả lời sau khi đã làm xong mọi thứ gửi trước câu hỏi, nên chữ cũ còn nguyên là nó đã bỏ lần thay (vài trình soạn tự vẽ lại chữ muộn một nhịp: chỉ kết luận sau vài chục mili giây).
    private func kitLookTaken(_ client: TextClient) {
        guard let trial = kitTrial else { return }
        guard !kitTerminal, !marked, hold == nil, client.currentTime() - trial.when < 1.5 else { kitTrial = nil; return }
        guard client.currentTime() - trial.when >= 0.025 else { return }
        let mark = turn, n = trial.old.utf16.count
        guard let sel = client.selectedRange(), turn == mark else { return }
        if client.text(location: trial.at, length: trial.new.utf16.count) == trial.new { (kitTakes, kitTrial) = (turn == mark ? true : kitTakes, nil); return }
        guard sel.length == 0, sel.location >= trial.at + n, sel.location - trial.at <= 24, let shown = client.text(location: trial.at, length: sel.location - trial.at), turn == mark else { return }
        kitTrial = nil
        guard shown.hasPrefix(trial.old) else { return }
        // (Các chữ gõ sau nó đứng ngay tới con trỏ: soạn lại cả đoạn ấy, con trỏ ở lại cuối từ.)
        let tail = shown.dropFirst(trial.old.count)
        guard tail.allSatisfy({ $0.isLetter || $0.isNumber }) else { return }
        kitTakes = false
        client.replaceComposed(location: trial.at, length: sel.location - trial.at, with: trial.new + tail, hidden: false)
        log?("ô WebKit: trang bỏ lần thay \(trial.old.debugDescription) → \(trial.new.debugDescription) — từ đây sửa bằng đường soạn")
        trace?("ô WebKit: trang chặn lần thay chữ — từ đây sửa bằng đường soạn")
    }

    private func kitReplace(_ client: TextClient, location: Int, length: Int, with text: String) {
        kitTrial = nil
        if client.kitField, kitTakes == false, !kitTerminal { client.replaceComposed(location: location, length: length, with: text, hidden: false) } else { client.replaceText(location: location, length: length, with: text) }
    }

    /// Lần sửa của đường gõ thẳng ở một ô WebKit.
    private func kitEdit(_ client: TextClient, location: Int, length: Int, with text: String) -> Bool {
        if client.kitField, kitTakes == false, !kitTerminal, length > 0 {
            kitReplace(client, location: location, length: length, with: text)
            return true
        }
        guard client.kitField, !kitPlain else { return false }
        kitOwn.formUnion(text.unicodeScalars)
        // (Chỉ khi trong ô toàn những thứ xterm.js để lại. Slate trong WebKit — ô soạn tin của Discord — không chịu được lần thay bằng đường soạn lúc phím tới dồn: "đaảẳng", gõ thật 31/12/2026, 6/20 bài.)
        guard kitCareful, kitLooks(client, location + length) else { return false }
        // (Monaco: soạn đè lên một vùng thì chữ cũ của nó vẫn còn — "U7" ra "UƯ", trang thật 01/01/2027. Ô khuất của nó trả lời một con số từ con trỏ trở đi, ô ẩn của terminal thì không bao giờ.)
        if location + length > 0, let hit = client.kitHit(before: location + length), hit >= location + length { return false }
        kitUnread = true
        // (Đúng chỗ của terminal thì gần như chắc là nó: đừng để khung soạn của nó hiện ra. Ở chỗ khác thì gần như chắc là ô thường: chữ thật ngay từ lúc soạn, không thì chữ cũ biến mất một khung hình.)
        client.replaceComposed(location: location, length: length, with: text, hidden: kitHere)
        // (xterm.js đọc từ chỗ là cuối ô lúc bắt đầu soạn: nó chỉ in phần làm ô dài thêm.)
        let more = text.utf16.count - length
        if more > 0 { kitHave?.append(String(decoding: Array(text.utf16.suffix(more)), as: UTF16.self)) }
        return true
    }

    private static func kitPrints(_ ch: Character) -> Bool { ch.asciiValue.map { $0 > 0x20 && $0 < 0x7F } ?? false }

    private enum KitMove { case still, along, wide, slid, fell, jump }
    /// Ô từ chỗ `a` sang chỗ `b` sau `keys` chữ. `still`: đứng yên. `along`: nhích theo chữ. `wide`: nhích một bước rộng (terminal chữ to, hay dãy ô mã xác nhận hẹp). `slid`: nhích theo chữ mà dòng thì khác (màn hình vừa cuộn).
    /// `fell`: chỉ khác dòng (màn hình cuộn, hay hàng ô xếp dọc). `jump`: đã ở chỗ khác hẳn — một ô khác.
    private static func kitMove(_ a: KitPlace, _ b: KitPlace, keys: Int) -> KitMove {
        let line = max(a.height, b.height), dx = b.x - a.x, steps = Double(max(1, keys)), level = abs(a.y - b.y) <= 4
        if abs(dx) < line * 0.2 { return level ? .still : .fell }
        // (Chiều cao ấy là của ô ẩn, không theo cỡ chữ của terminal: xterm.js 16 px nhích 9 điểm một chữ, ô báo cao 12. Ô mã xác nhận hẹp nhất — rộng 1em, viền mặc định — cách nhau 22 điểm, dòng cao 19.)
        if dx > 0, dx <= min(line * 1.05, 24) * steps { return level ? .along : .slid }
        return level && dx > 0 && dx <= max(line * 1.3, 24) * steps ? .wide : .jump
    }

    /// Sắp gõ chữ đầu của một từ ở ô chưa biết là gì.
    private func kitOpenWord() {
        if kitCareful, kitHave != nil, let last = kitKeys.last, !Self.continuesWord(last) { return }             // (khoảng chưa chắc còn kéo dài)
        (kitHave, kitKeys, kitRaw, kitLoose) = ("", "", false, false)
    }

    private func kitAfter(_ key: Key, _ client: TextClient, at: Int?, place: KitPlace?, handled: Bool) {
        if key == .backspace, !kitKeys.isEmpty {             // (không còn biết chắc trên dòng lệnh có gì)
            (kitPassed, kitStood, kitHave) = (nil, nil, nil)
            return
        }
        guard case let .char(ch) = key, Self.continuesWord(ch) else {
            if case let .char(ch) = key, Self.producesText(ch), !handled, kitCareful, kitHave != nil, !kitKeys.isEmpty, kitKeys.count < Self.kitKeysLimit {
                (kitPassed, kitStood) = (nil, nil)
                kitHave!.append(ch)
                kitKeys.append(ch)
            } else {
                (kitPassed, kitHave, kitKeys, kitRaw, kitStood, kitRefused) = (nil, "", "", false, nil, 0)
            }
            return
        }
        kitKeys.append(ch)
        if handled, hold != nil { return }                 // (phím được giữ lại: chữ trước nó vẫn là chữ cuối cùng đi thẳng)
        kitPassed = nil
        guard !handled else {
            if !kitCareful { kitHave = nil }
            if at == 0, engine.displayed.count == 1, !untracked, kitHave == nil ? kitKeys.count == 1 : kitCareful && engine.displayed != String(ch) {
                if kitHave == nil { (kitHave, kitLoose) = (engine.displayed, true) }
                kitNote("A", at: 0, place: place, client)             // (như một chữ hoa: nằm trong ô thì chưa nói lên điều gì)
            }
            return
        }
        kitHave?.append(ch)
        guard let at else { return }
        kitNote(ch, at: at, place: place, client)
    }

    private func kitNote(_ ch: Character, at: Int, place: KitPlace?, _ client: TextClient) {
        kitFlying = kitFlying.suffix(8) + [client.currentTime()]
        kitPassed = (at, client.currentTime(), !(ch.isASCII && ch.isUppercase), false)
        if kitStood != nil { kitStood!.keys += 1 } else if let place { kitStood = (place, 1) }
        kitLookSoon(client)
    }

    /// Xem lại ngay sau chữ vừa đi thẳng, trước khi phím dấu tới: không con số nào kịp hiện ra. Máy chủ ở xa thì chữ được in lại muộn hơn, nên xem vài lần. (Ô thường thì chữ đầu tiên đã cho thấy nó giữ chữ, từ đó không xem nữa.)
    private var kitSerial = 0
    private func kitLookSoon(_ client: TextClient) {
        kitSerial &+= 1
        let serial = kitSerial
        for delay in [Self.kitSettles + 0.004, 0.07, 0.12, 0.2] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.kitSerial == serial, !self.kitTerminal, !self.kitPlain, client.kitField, case .terminal = self.kitVerdict(client), self.kitSerial == serial else { return }
                if self.kitBecome(client) { self.kitPay(client) }
            }
        }
    }

    /// Dòng lệnh còn các phím nguyên văn của từ đang gõ (gõ dồn, trước khi biết ô là terminal): sửa ngay.
    private func kitPay(_ client: TextClient) {
        guard let have = onLine, !engine.isEmpty else { return }
        onLine = nil
        emit(have, engine.displayed, typed: "x", then: "", client, .composed)
    }

    /// Ô có thể là ô nhập ẩn ấy không: trống, hay chỉ có những thứ nó để lại. (Ký tự xoá thì không ô thường nào có.)
    private func kitLooks(_ client: TextClient, _ at: Int) -> Bool {
        guard (client.text(location: at, length: 1) ?? "").isEmpty else { return false }
        guard at > 0 else { return true }
        guard at <= 4096, let shown = client.text(location: 0, length: at) else { return false }
        return shown.contains("\u{7F}") || shown.unicodeScalars.allSatisfy { $0 == " " || $0 == "\u{A0}" || $0 == "\n" || ("A"..."Z").contains($0) || kitOwn.contains($0) }
    }

    /// `none`: chưa nói được gì. `keeps`: ô giữ chữ. `elsewhere`: con trỏ đã ở một ô khác. `refused`: chữ ấy không vào ô, mà chưa đủ để kết luận. `mute`: cũng vậy, mà ô vừa sang dòng khác (màn hình cuộn, hay hàng ô xếp dọc) nên chữ ấy không được tính.
    private enum KitVerdict { case none, mute, keeps, elsewhere, refused, terminal }
    /// Chữ vừa đi thẳng đã ra sao. `caret`, `place`: vừa hỏi ở phím này.
    private func kitVerdict(_ client: TextClient, caret: Int? = nil, place known: KitPlace? = nil) -> KitVerdict {
        guard let passed = kitPassed, client.currentTime() - passed.when >= Self.kitSettles else { return .none }
        let mark = turn
        guard let at = caret ?? client.selectedRange().flatMap({ $0.length == 0 ? $0.location : nil }), turn == mark else { return .none }
        if at > passed.at { return passed.plain ? .keeps : .none }
        // (Ô không cho biết mình đứng ở đâu: ô tạm lúc vừa được gắn, báo {0, 0} y như một ô trống.)
        guard let place = known ?? client.kitPlace, turn == mark else { return .none }
        let move = kitStood.map { Self.kitMove($0.place, place, keys: $0.keys) } ?? .still, same = kitSame(place)
        // (Bước rộng ở một ô trống trơn thì là ô kế tiếp của dãy ô mã xác nhận; ở ô đã giữ lại dấu cách hay chữ hoa mà không nhận chữ thường thì là terminal chữ to.)
        if !same, move == .jump || (move == .wide && passed.at == 0) { return .elsewhere }
        // (Đã lâu mà chưa lần nào xem được nó vào ô hay không — `kitLookSoon` —: tin một chữ đã gửi đi rồi trang tự xoá ô trông cũng y như vậy.)
        guard passed.counted || (move == .fell && !same) || client.currentTime() - passed.when < 0.22 else { return .none }
        // (Chữ hoa: trình soạn kiểu Slate đang rỗng thay ký tự giữ chỗ bằng nó, con trỏ cũng đứng yên. Chỉ ô trống trơn mới nói lên điều gì.)
        guard at == passed.at, passed.plain || passed.at == 0, kitLooks(client, at), turn == mark else { return .none }
        // (Phím ấy có khi còn xếp hàng sau một phím nữa ở phía ứng dụng: trả lời xong câu vừa rồi thì nó đã tới trang.)
        let again = client.selectedRange()
        guard again?.length == 0, again?.location == at, turn == mark else { return .none }
        if !same, move == .fell { return .mute }
        if !passed.counted { (kitRefused, kitPassed!.counted) = (kitRefused + 1, true) }
        log?("ô WebKit: chữ vừa gõ không vào ô (\(kitRefused)), ô từ \(kitStood.map { "\($0.place)" } ?? "-") sang \(place): \(move)")
        // (Đúng ô đã gặp thì một chữ là đủ: con trỏ của chương trình cả màn hình có khi nằm yên, có khi nhảy khắp nơi.)
        return same || move == .along || move == .wide || kitRefused >= 2 ? .terminal : .refused
    }

    /// Ô ấy là terminal. `false`: trong lúc hỏi nốt đã có phím chen vào, và chính phím ấy đã lo.
    private func kitBecome(_ client: TextClient) -> Bool {
        let mark = turn, at = kitPassed?.at ?? 0
        let kept = at > 0 ? Array((client.text(location: 0, length: at) ?? "").utf16) : [], place = client.kitPlace
        guard turn == mark else { return false }
        (kitKept, kitEarlier, kitHolds) = (kept, [], !kept.isEmpty)
        if kitHolds { (kitEmpties, kitBare) = (false, 0) }
        if let place {
            if let h = kitHeight, abs(h - place.height) > 0.6 { (kitArea, kitTrusted, kitWalks, kitEdits, kitGlances, kitEmpties, kitBare) = (nil, false, false, 0, 0, false, 0) }
            if client.kitHeights.contains(where: { abs($0 - place.height) <= 0.6 }) { kitTrusted = true }
            if kitWasHere(place) { kitTrusted = true }
            if let stood = kitStood, Self.kitMove(stood.place, place, keys: stood.keys) != .still { kitWalks = true }
            kitHeight = place.height
            if let stood = kitStood, Self.kitMove(stood.place, place, keys: stood.keys) != .jump { kitSeen(stood.place) }
            kitSeen(place)
        }
        (kitTerminal, kitPassed, kitStood, kitRefused, kitLast) = (true, nil, nil, 0, nil)
        (directDebt, hold) = (nil, nil)
        holdSerial &+= 1
        log?("ô WebKit: chữ vừa gõ không vào ô — terminal vẽ trong trang; trên dòng lệnh đang có \((kitHave ?? "?").debugDescription), trong ô \(kitKept.count) đơn vị")
        trace?("ô WebKit: chữ vừa gõ không vào ô: terminal vẽ trong trang")
        guard let have = kitLoose && !kitKept.isEmpty ? nil : kitHave else {
            // Từ này đã bị sửa kiểu ô thường: không biết trang đã in gì. Phần còn lại của nó đi nguyên văn, từ sau thì đúng.
            engine.reset()
            literalWord = true
            (kitKeys, kitRaw) = ("", false)
            endDirectWord()
            return true
        }
        // Các từ đã hết trong khoảng chưa chắc, rồi từ đang gõ.
        let from = kitKeys.lastIndex { !Self.continuesWord($0) }.map { kitKeys.index(after: $0) } ?? kitKeys.startIndex
        let before = String(kitKeys[..<from]), current = String(kitKeys[from...])
        if untracked || engine.isEmpty || kitRaw || !before.isEmpty {
            engine.reset()
            if let directOptions { engine.options = Self.terminalOptions(directOptions) }
            for ch in current { _ = engine.process(ch) }
        }
        endDirectWord()
        if before.isEmpty {
            onLine = have == engine.displayed ? nil : have
        } else {
            // Trong ô thì các từ ấy đã đủ dấu, trên dòng lệnh thì chưa (`kitEdit`). Ô không còn giữ chúng thì chúng nằm ở một ô khác, con trỏ vừa rời đi: không nợ gì ở đây.
            // (Sau chúng trong ô chỉ có thể là vài chữ của từ đang gõ: "Ở Đ".)
            let want = retyped(before), left = want.filter { $0 == " " || !$0.isASCII || $0.isUppercase }
            let kept = String(decoding: kitKept, as: UTF16.self).replacingOccurrences(of: "\u{A0}", with: " ")
            if (0...min(current.count, kept.count)).contains(where: { kept.dropLast($0).hasSuffix(left) && !kept.suffix($0).contains(" ") }) {
                forgetLine()
                typedLine.append(want)
                let word = engine.displayed.isEmpty ? current : engine.displayed         // (từ mở đầu bằng con số: bộ máy không giữ nó)
                if want + word != have { emit(have, want + word, typed: "x", then: "", client, .composed) }
            } else {
                let line = have.lastIndex { !Self.continuesWord($0) }.map { String(have[have.index(after: $0)...]) } ?? have
                onLine = line == engine.displayed ? nil : line
            }
        }
        (kitHave, kitKeys, kitRaw) = ("", "", false)
        return true
    }

    /// Từ mở đầu bằng `ch` thì ô nào cũng giữ chữ đầu ấy: chữ hoa, hay phím ra chữ có dấu ngay (Telex `w`).
    private func kitOpens(_ ch: Character) -> Bool {
        Self.continuesWord(ch) && (ch.isUppercase || kitMarks(ch))
    }
    /// Phím `ch` đứng đầu từ thì ra một chữ có dấu (Telex `w`).
    private func kitMarks(_ ch: Character) -> Bool {
        let word = Engine()
        if let directOptions { word.options = Self.terminalOptions(directOptions) }
        return word.process(ch) != nil && word.displayed != String(ch)
    }
    /// `ch` chỉ nối vào từ đang gõ, không đổi chữ nào.
    private func kitAppends(_ ch: Character) -> Bool {
        let word = Engine()
        if let directOptions { word.options = directOptions }
        for c in kitKeys { _ = word.process(c) }
        let before = word.displayed
        return word.process(ch) != nil && word.displayed == before + String(ch)
    }

    /// Phím này gõ kiểu terminal: có xử lý thì trả về kết quả; nil: ô chưa hề cho thấy nó là terminal, gõ như mọi ô WebKit.
    private func kitKey(_ key: Key, _ client: TextClient, options: EngineOptions, gap: KeyGap, legacy: String?, caret: inout Int?, place: inout KitPlace?) -> Bool? {
        directOptions = options
        if !kitTerminal, !kitRests.isEmpty, case let .char(ch) = key, Self.producesText(ch) { _ = kitReturns(client) }
        if kitTerminal {
            let asked = client.currentTime()
            var now = client.kitPlace, state = kitStands(client, now, asked: asked)
            if state != .here, let changed = kitEarlier.last?.until, asked - changed < Self.kitLate {
                for wait in [0, 0.001, 0.003, 0.006] where state != .here {
                    if wait > 0 { client.pause(wait) }
                    now = client.kitPlace
                    state = kitStands(client, now, asked: asked)
                }
            }
            if let last = kitLast, let now, last.letter, Self.kitMove(last.place, now, keys: 1) == .along {
                kitMoves += 1
                if kitTrusted, kitMoves >= Self.kitMovesToKnow { client.kitFound(height: now.height) }
            }
            if state == .here, let now, !kitIsTerminal(now, asked) {
                log?("ô WebKit: \(kitWalks ? "lần sửa nào ô cũng nhích thêm một chữ" : "ô không bao giờ nhích") — không phải terminal, soạn từng từ")
                trace?("ô WebKit: nuốt phím mà không phải terminal: soạn từng từ")
                kitForget()
                kitDrawn = true
                resetTerminalWord()
                endDirectWord()
                latchBlind(client.selectedRange())
                return nil
            }
            let stands = state != .gone, inside = now.map(kitInside) ?? true
            // (Ngoài vùng ấy mà thẳng cột với lúc phím trước được bấm — hay lệch phải đúng bằng mấy chữ lúc ấy chưa được in ra —: màn hình vừa cuộn. Vẫn là nó, kèm một điều nghi ngờ.)
            let fell = now.flatMap { n in kitLast.map { [.fell, .slid].contains(Self.kitMove($0.place, n, keys: 1 + kitAhead)) } } ?? false
            // Chữ thường ở phím trước đã không vào ô, và ô ở đúng chỗ của terminal hay đã nhích theo chữ ấy: chắc chắn vẫn là nó. (Ô chỉ nhận chữ số ở chỗ khác của trang cũng bỏ một chữ thường.)
            if stands, let now, let last = kitLast, last.letter, inside || fell || Self.kitMove(last.place, now, keys: 1) == .along {
                kitDoubts = false
                kitSeen(now)
            }
            if (key == .other && legacy == nil) || gap.drops || (!inside && fell) { kitDoubts = true }
            if kitDoubts, stands, case .char = key, kitAtRest(now) != nil { kitDoubts = false }              // (⌘C rồi gõ tiếp: ô không hề nhúc nhích)
            if !stands {
                kitLeave(client)
            } else if engine.isEmpty, onLine == nil, case let .char(ch) = key, Self.continuesWord(ch), !(now.map(kitInside) ?? true) && !fell || (kitDoubts && kitOpens(ch)) {
                kitForget()
                resetTerminalWord()
                endDirectWord()
            } else if let now {
                var letter = false
                if case let .char(ch) = key { letter = Self.kitPrints(ch) && !ch.isUppercase }
                let t = client.currentTime()
                if case let .char(ch) = key { kitLast = (now, letter, Self.producesText(ch), t) } else { kitLast = (now, letter, false, t) }
                kitFlying.removeAll { t - $0 > 0.35 }
                kitAhead = min(3, kitFlying.count)
                if case let .char(ch) = key, Self.producesText(ch) { kitFlying.append(t) }
            }
        }
        if !kitTerminal {
            if gap.drops { (kitPassed, kitStood, kitRefused, kitHave, kitKeys, kitRaw, kitLoose) = (nil, nil, 0, "", "", false, false) }
            if hold != nil { guard kitTakesHold(client) else { return nil } } else {
                var letter: Character?
                if case let .char(ch) = key, Self.kitPrints(ch) { letter = ch }
                kitCareful = kitLike(kitStood?.place ?? (kitKeys.isEmpty || letter != nil ? nil : client.kitPlace), client)
                guard kitPassed != nil || letter != nil, let sel = client.selectedRange(), sel.length == 0 else { return nil }
                if kitPassed != nil || kitStood == nil { place = client.kitPlace }
                kitCareful = kitLike(place ?? kitStood?.place, client)
                kitHere = (place ?? kitStood?.place).map { kitSame($0) || kitWasHere($0) } ?? false
                caret = letter == nil ? nil : sel.location
                if let ch = letter, Self.continuesWord(ch), engine.isEmpty, !untracked { kitOpenWord() }
                guard let passed = kitPassed else { return nil }
                let verdict = kitVerdict(client, caret: sel.location, place: place)
                switch verdict {
                case .keeps:
                    kitPlain = true
                    if passed.at == 0, sel.location == 1, let place { kitRun = (place, nil) }          // (vừa đọc xong: `kitFollow` khỏi hỏi nữa)
                    if kitRaw {                         // (ô chỉ nhận chữ số: chữ cái gõ nhầm bị bỏ, con số thì vào — gõ tiếp từ thứ đang có trong ô)
                        engine.reset()
                        endDirectWord()
                        (sighted, continueWordOnNextChar) = (true, true)
                    }
                    (kitStood, kitRefused, kitHave, kitKeys, kitRaw) = (nil, 0, "", "", false)
                    return nil
                case .elsewhere:
                    let single = kitStood?.keys == 1
                    // (Từ đang gõ nằm ở ô trước; phím này mở đầu một từ ở ô mới. Coi nó là chữ kế tiếp của từ cũ thì đường gõ thẳng giữ nó lại chờ, rồi chèn vào — xem `holdGiveUp`.)
                    (kitPassed, kitStood, kitRefused, kitHave, kitKeys, kitRaw) = (nil, nil, 0, "", "", false)
                    engine.reset()
                    endDirectWord()
                    // (Dãy ô mã xác nhận, kiểu Telex: `w` ở ô kế tiếp là chữ `w` của mã, không phải "ư" mở đầu một từ. Là terminal thật thì lúc biết chắc nó vẫn thành "ư".)
                    // (Đã gõ hơn một chữ mà ô mới nhảy: không phải dãy ô mã, là trang đưa con trỏ sang một ô thường — ở đó "wf" là "ừ".)
                    guard single, let ch = letter, sel.location == 0, kitMarks(ch) else { return nil }
                    (untracked, untrackedLength, kitHave, kitKeys, kitRaw) = (true, 1, String(ch), String(ch), true)
                    kitNote(ch, at: 0, place: place, client)
                    return false
                case .none, .mute, .refused:
                    // Chữ trước chưa thấy trong ô, mà chưa đủ để kết luận. Để phím này đi thẳng như một phím thường: terminal in nó ra, vài chục mili giây nữa nó cũng không vào ô thì cả từ được sửa; ô chỉ nhận chữ số thì nhận nó;
                    // ô thường đang chậm thì nhận cả hai, đúng thứ tự. (Đường gõ thẳng thì giữ nó lại rồi chèn vào, mà chữ chèn lúc còn phím đang giữ thì xterm.js bỏ.)
                    // (Phím dấu ở nơi chưa biết có terminal thì gõ như mọi ô WebKit báo con trỏ chậm: giữ nó lại một nhịp.)
                    // (Chưa đủ lâu để biết thì cũng vậy: gõ dồn ở một ô thường thì đường gõ thẳng giữ phím tới lúc chữ trước hiện ra, rồi sửa cả từ.)
                    if verdict == .mute { kitStood = nil }
                    guard verdict != .none, passed.plain || passed.at == 0,
                          let ch = letter, Self.continuesWord(ch), kitHave != nil, sel.location == passed.at,
                          kitCareful || kitAppends(ch) || (verdict == .mute && passed.at == 0 && kitMarks(ch)), kitLooks(client, sel.location) else { return nil }
                    kitHave!.append(ch)
                    kitKeys.append(ch)
                    kitRaw = true
                    kitNote(ch, at: sel.location, place: place, client)
                    return false
                case .terminal: guard kitBecome(client) else { return nil }
                }
            }
        }
        inTerminal = true
        let handled = handleTerminal(key, client, options: options, style: .composed, repeatDelay: nil, gap: gap, legacy: legacy)
        if handled { kitTail = "" } else if case let .char(ch) = key, Self.producesText(ch) { kitTail = String((kitTail + String(ch)).suffix(32)) }
        kitErased = key == .backspace && !handled
        if !handled, case let .char(ch) = key {
            if ch == "\r" || ch == "\n" { kitKeeps([], client) } else if ch == " " || (ch.isASCII && ch.isUppercase) { kitKeeps(kitKept + Array(ch.utf16), client) }
        }
        if case let .char(ch) = key, Self.producesText(ch) || ch == "\r" { kitRestSoon(client) } else if key == .backspace { kitRestSoon(client) }
        return handled
    }

    /// Đang giữ phím (`Hold`) mà nay rõ là các chữ trước nó không vào ô: đưa cả từ ra dòng lệnh.
    private func kitTakesHold(_ client: TextClient) -> Bool {
        guard hold != nil, client.kitField, case .terminal = kitVerdict(client), kitBecome(client) else { return false }
        kitPay(client)
        return true
    }

    /// `here`: ô còn đúng những gì terminal để lại, chữ thường vừa gõ không vào nó. `late`: đúng như ở một trạng thái vừa qua (`kitEarlier`). `gone`: ô khác.
    private enum KitStand { case here, late, gone }
    private func kitStands(_ client: TextClient, _ place: KitPlace?, asked: Double) -> KitStand {
        if let place, let h = kitHeight, abs(h - place.height) > 0.6 { return .gone }
        guard let sel = client.selectedRange(), sel.length == 0 else { return .gone }
        func holds(_ kept: [UInt16]) -> Bool {
            guard sel.location == kept.count else { return false }
            guard !kept.isEmpty else { return (client.text(location: 0, length: 1) ?? "").isEmpty }
            let n = min(kept.count, 16)
            return client.text(location: kept.count - n, length: n).map { Array($0.utf16).elementsEqual(kept.suffix(n)) { $0 == $1 || ($0 == 0xA0 && $1 == 0x20) } } ?? false
        }
        if holds(kitKept) {
            if !kitKept.isEmpty { (kitHolds, kitEmpties, kitBare) = (true, false, 0) }
            kitEarlier = []
            return .here
        }
        // (wterm: ô trống là chuyện thường. Coi đó là ô báo chậm thì phím nào sau dấu cách, sau lần sửa cũng hỏi đi hỏi lại — 8 mili giây mỗi phím, người rà đo 31/12/2026.)
        if !kitHolds, let changed = kitEarlier.last?.until, asked - changed >= 0.03, holds([]) {
            if !kitKept.isEmpty { kitBare += 1 }
            if kitBare >= 2 { kitEmpties = true }
            (kitKept, kitEarlier) = ([], [])
            return .here
        }
        if kitEarlier.contains(where: { asked - $0.until < Self.kitLate && holds($0.kept) }) { return .late }
        guard sel.location == 0, holds([]) else { return .gone }
        (kitKept, kitEarlier) = ([], [])                 // (⏎, ⌃C, rời ô rồi quay lại: trang tự xoá ô; wterm thì lúc nào cũng vậy)
        return .here
    }

    /// Các phím ra chữ đã đi thẳng từ lần sửa trước, và có phải phím vừa rồi là ⌫ không.
    private var kitTail = "", kitErased = false
    /// Ô chỉ nhận chữ số lọc ở phím bấm mà vẫn nhận chữ của bộ gõ: hai chữ cái gõ nhầm bị bỏ, trông như terminal, rồi lần sửa kiểu terminal nằm lại trong đó cùng ký tự xoá ("so61 0912", Safari thật, 01/01/2027). Nay nó vừa giữ một chữ thường hay con số gõ
    /// thẳng, hay vừa ngắn đi vì ⌫ — ô ẩn của xterm.js không bao giờ như vậy —: dọn ngay, như thể ký tự xoá đã làm việc của nó.
    private func kitClean(_ client: TextClient) {
        guard kitKept.contains(0x7F) || kitEarlier.contains(where: { $0.kept.contains(0x7F) }), let (shown, page) = kitBefore(client), shown.contains("\u{7F}") else { return }
        let kept = ([kitKept] + kitEarlier.map(\.kept)).contains { state in
            if kitErased, page.count < state.count, state.starts(with: page) { return true }
            guard page.count > state.count, page.starts(with: state) else { return false }
            var rest = kitTail[...]
            return String(decoding: page[state.count...], as: UTF16.self).allSatisfy { ch in
                guard ch.isASCII, ch.isLowercase || ch.isNumber, let i = rest.firstIndex(of: ch) else { return false }
                rest = rest[rest.index(after: i)...]
                return true
            }
        }
        if kept { kitWipe(client, shown, page) } else { kitStain = (page, "") }
    }
    private func kitBefore(_ client: TextClient) -> (String, [UInt16])? {
        guard let sel = client.selectedRange(), sel.length == 0, (1...512).contains(sel.location), let shown = client.text(location: 0, length: sel.location) else { return nil }
        return (shown, Array(shown.utf16))
    }
    /// Rời kiểu terminal mà chưa có gì chắc là ô thường ("so61 ", nghỉ tay, rồi mới "0912"): nhớ thứ đang nằm trong ô (nil: bộ gõ vừa sửa, đọc lại ở phím sau), và các phím đi thẳng từ đó. Phím nào nằm lại ngay sau nó thì chắc.
    private var kitStain: (page: [UInt16]?, tail: String)?
    private func kitCleanLater(_ client: TextClient) {
        guard let stain = kitStain, stain.page == nil || !stain.tail.isEmpty else { return }
        guard let (shown, page) = kitBefore(client), page.contains(0x7F) else { kitStain = nil; return }
        guard let base = stain.page else { kitStain = (page, ""); return }
        kitStain = nil
        guard page == base + Array(stain.tail.utf16), stain.tail.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber) }) else { return }
        kitWipe(client, shown, page)
        engine.reset()
        endDirectWord()
        (sighted, continueWordOnNextChar) = (true, true)
    }
    private func kitWipe(_ client: TextClient, _ shown: String, _ page: [UInt16]) {
        var clean = ""
        for ch in shown { if ch == "\u{7F}" { clean = String(clean.dropLast()) } else { clean.append(ch) } }
        let (same, insert) = Self.difference(shown, clean)
        client.replaceText(location: same, length: page.count - same, with: insert)
        log?("ô WebKit: dọn ký tự xoá đã lọt vào một ô thường")
        trace?("ô WebKit: dọn ký tự xoá đã lọt vào một ô thường")
    }

    /// Con trỏ đã sang một ô giữ chữ: gõ tiếp như ở mọi ô WebKit, từ chữ đang nằm trước con trỏ.
    private func kitLeave(_ client: TextClient) {
        if let last = kitLast { kitRests.removeAll { abs($0.place.x - last.place.x) < 1 && abs($0.place.y - last.place.y) < 1 } }
        log?("ô WebKit: ô này giữ chữ — thôi gõ kiểu terminal")
        trace?("ô WebKit: ô này giữ chữ — thôi gõ kiểu terminal")
        kitClean(client)
        kitForget()
        resetTerminalWord()
        endDirectWord()
        sighted = true
        continueWordOnNextChar = true
    }

    /// Vừa gửi một lần sửa bằng đường soạn. xterm.js chỉ đọc nó ở một `setTimeout(0)` sau lần soạn (WebKit: sớm nhất một mili giây), mà một phím thường tới trang trước lúc ấy thì nó đọc ngay, bằng chỗ kết thúc của lần soạn TRƯỚC: lần sửa mất
    /// (`CompositionHelper.keydown`; đọc từ mã xterm.js 5 và dựng lại được trong mô hình, chưa thấy ở trang thật). Phím mà bộ gõ xử lý thì không sao: trang thấy nó là phím của bộ gõ và cứ đợi.
    private var kitUnread = false
    private static let kitReads = 0.0025
    /// Phím này sắp đi thẳng: đợi trang đọc xong lần sửa trước nó. Câu trả lời thứ nhất: lần sửa đã tới trang; vài mili giây sau thì việc hẹn giờ của nó đến hạn; trả lời thêm hai câu nữa thì trang đã qua trọn một vòng việc, trong đó có việc ấy.
    private func kitSettle(_ client: TextClient) {
        guard kitUnread else { return }
        kitUnread = false
        _ = client.kitPlace
        client.pause(Self.kitReads)
        _ = client.kitPlace
        _ = client.kitPlace
    }

    private func kitSend(_ text: String, _ client: TextClient) {
        guard !text.isEmpty else { return }
        if !kitTrusted {
            if kitEdits == 0 { kitFirstEdit = client.currentTime() }
            kitEdits += 1
        }
        if kitEmpties { client.insertText(text) } else {
            kitUnread = true
            client.insertComposed(text)
        }
        kitKeeps(kitKept + Array(text.utf16).map { $0 == 0x0D ? 0x0A : $0 }, client)
    }

    // MARK: Ô tự vẽ sửa chữ thẳng được (GTK, SDL 3, Tk)

    /// GTV không đọc được chữ trong các ô này, nên mọi lần sửa dựa vào chữ nó nhớ là vừa gõ. Ứng dụng tự xoá ô hay tự đưa con trỏ sang ô khác lúc tay đang nghỉ thì
    /// chữ nhớ ấy không còn ở đó: con trỏ trên màn hình không còn đứng chỗ tay đã dừng. Xoá theo trí nhớ lúc đó là chèn chữ của từ cũ vào ô mới.
    private func drawnKey(_ key: Key, _ client: TextClient, _ gap: KeyGap) -> KeyGap {
        drawnSerial &+= 1
        let serial = drawnSerial, rest = drawnRest, caret = client.insertCaret
        let place: Spot? = caret.map { Spot($0.x, $0.y) }
        var gap = gap
        if !gap.drops, let place, drawnColumn < drawnPlaces.count, let after = drawnPlaces[drawnColumn], !place.same(after), let back = drawnPresses(client),
           pressedUnseen(Array(repeating: .left, count: back), client, options: engine.options) {
            // Sau phím trước con trỏ đã đứng sau chữ cuối, nay nó đứng ở một chỗ đã đi qua: ứng dụng đã tự lùi nó (← hay ⌫ mà không lần đọc trạng thái phím nào thấy). Chữ TRƯỚC con trỏ thì
            // như nhau ở cả hai trường hợp.
            log?("con trỏ đã lùi \(back) chữ mà không thấy phím nào")
            gap = .unverified
        }
        if let last = drawnCaret, let place, abs(last.x - place.x) >= 1 { drawnFollows = true }
        (drawnCaret, drawnRest) = (place, nil)
        // Con trỏ đang đứng trước ký tự thứ mấy. Chỗ trước đã biết chắc, mà nay nó đứng xa hơn đúng tầm một chữ: chữ cuối cùng đã được vẽ (ứng dụng vẽ chậm thì nó còn đứng y chỗ cũ).
        // Chỗ ấy đã đo một lần rồi (vừa lùi về đó) thì nó phải đứng đúng chỗ cũ, trừ khi chính bộ gõ vừa sửa chữ (ơ rộng hơn o).
        let column = drawnColumn
        let known: Spot? = column < drawnPlaces.count ? drawnPlaces[column] : nil
        if drawnPlaces.count > column { drawnPlaces.removeLast(drawnPlaces.count - column) }
        while drawnPlaces.count < column { drawnPlaces.append(nil) }
        var sure = column == 0
        if let place, !sure {
            if let rest, place.same(rest) { sure = true }
            if let known, place.same(known) { sure = true }
            if !sure, let before = drawnPlaces[column - 1], abs(place.y - before.y) < 1 {
                let step = place.x - before.x, widest = max(1, (caret?.height ?? 0) * 1.3)
                sure = step >= 1 && step <= widest && (known == nil ? !drawnSlipped : drawnEdited)
            }
        }
        drawnPlaces.append(sure ? place : nil)
        drawnSlipped = false
        // GTK đặt lại ngữ cảnh bộ gõ sau mỗi phím dời con trỏ hay xoá chữ. Bộ gõ đã thấy phím ấy và đã tính nó (`moveInLine`, `lineBackspace`).
        let moves = key == .backspace || key == .char(Self.leftArrow) || key == .char(Self.rightArrow)
        drawnMoved = moves ? client.currentTime() + 0.15 : -Double.infinity
        for delay in [0.03, 0.08, 0.25, 0.5, 1.0] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.drawnSerial == serial, let now = client.insertCaret, self.drawnSerial == serial else { return }
                let here = Spot(now.x, now.y), column = self.drawnColumn
                if let place, abs(place.x - now.x) >= 1 { self.drawnFollows = true }
                if delay >= 0.25 { self.drawnRest = here }
                // Chữ cuối đã được vẽ: từ đây biết chỗ con trỏ đứng sau nó.
                if column > 0, self.drawnPlaces.count == column, let before = self.drawnPlaces[column - 1], abs(here.y - before.y) < 1, (1...max(1, now.height * 1.3)).contains(here.x - before.x) {
                    self.drawnPlaces.append(here)
                }
            }
        }
        guard drawnFollows, let rest, let place, !gap.drops, !engine.isEmpty || !typedLine.isEmpty else { return gap }
        // (Con trỏ đứng xa hơn về bên phải trên cùng một dòng thì chỉ là ứng dụng vẽ muộn chữ cuối cùng.)
        let back = place.x < rest.x - 1, elsewhere = abs(place.x - rest.x) >= 1 && abs(place.y - rest.y) >= 1
        guard back || elsewhere else { return gap }
        log?("con trỏ không còn ở chỗ tay đã dừng: ứng dụng tự đổi ô")
        return .bypassed
    }

    /// Con trỏ đã lùi qua mấy ký tự kể từ phím trước (← hay ⌫ mà ứng dụng tự xử lý, `UnseenKey`)? Nó đứng đúng chỗ đã đo được trước ký tự nào thì là bấy nhiêu; nil: không nói được.
    /// Ứng dụng đang đưa phím mới cho bộ gõ thì đã xử lý xong các phím trước đó, nên thấy nó đã lùi là bằng chứng các phím ấy được bấm trước; chưa thấy lùi thì không nói lên gì.
    public func drawnPresses(_ client: TextClient) -> Int? {
        guard drawnStyle, let now = client.insertCaret else { return nil }
        let column = drawnColumn
        for back in 1...41 where column - back >= 0 && column - back < drawnPlaces.count {
            guard let place = drawnPlaces[column - back] else { return nil }
            if place.same(Spot(now.x, now.y)) { return back }
            if place.x < now.x - 1 || abs(place.y - now.y) >= 1 { return nil }
        }
        return nil
    }

    /// Con trỏ còn đứng đúng chỗ lúc tay dừng sau phím cuối: chữ trước nó vẫn là chữ vừa gõ, dù đã lâu không gõ.
    public func caretRested(_ client: TextClient) -> Bool {
        guard drawnFollows, let rest = drawnRest, let now = client.insertCaret else { return false }
        return rest.same(Spot(now.x, now.y))
    }

    // MARK: Ô chỉ cho sửa trong lần chèn gần nhất

    /// Đầu mỗi phím: chữ của phím trước có đẩy con trỏ đúng một ô không.
    private func beginInsertKey(_ key: Key, _ client: TextClient, dropped: Bool) {
        if reach != nil { settleReach(client) }
        if reachWaits { tryReach(client); reachWaits = false }
        let now = client.currentTime(), place = client.insertCaret
        if dropped { insertEvidence.reset() }
        insertEvidence.key(place, now: now)
        let have = insertHave(client)
        if dropped { insertAnew = true } else if have == 0 { insertAnew = insertLine == 0 }
        if dropped { insertDropped = insertSerial &+ 1 }
        if dropped || have != insertChunk.utf16.count { insertChunk = "" }
        if dropped || insertLine == 0 { (insertOrigin, insertFirm) = (nil, false) }
        // Dòng chưa có gì, tay đã nghỉ từ phím trước: con trỏ đang đứng đúng ở đầu dòng.
        let rested = now - insertKeyAt > 0.25
        if let place, insertLine == 0, rested { (insertOrigin, insertFirm) = ((place.x, place.y), true) }
        insertKeyAt = now
        // (Đã thấy chắc đầu dòng ở đâu thì giữ. Một lần sửa hỏng đẩy con trỏ xa hơn dòng của bộ gõ: không được tính đó là đầu dòng mới.)
        if let place, let cell = insertEvidence.cell, !dropped, !insertFirm, reach == nil {
            // (Chữ in lại chậm thì con trỏ đứng lùi so với dòng, không bao giờ vượt lên trước: chỗ xa nhất là chỗ thật.)
            let x = place.x - Double(insertLine) * cell
            insertOrigin = insertOrigin.map { abs($0.y - place.y) < 1 ? (max($0.x, x), $0.y) : (x, place.y) } ?? (x, place.y)
        }
        insertSerial &+= 1
        let serial = insertSerial
        if let r = reach { if r.keys >= 4 { reach = nil } else { reach!.keys += 1; lookForReach(client) } }
        if rested, reach == nil, case let .char(ch) = key, Self.producesText(ch) { measureEcho(client) }
        switch key {
        case .backspace: break
        case let .char(ch) where Self.producesText(ch) || ((ch == Self.leftArrow || ch == Self.rightArrow) && insertLine > 0): break
        default: return insertEvidence.reset()
        }
        client.schedule(after: InsertEvidence.pause * 0.7) { [weak self, weak client] in
            guard let self, let client, self.insertSerial == serial else { return }
            let place = client.insertCaret
            guard self.insertSerial == serial else { return }
            self.insertEvidence.rest(at: place)
            if let origin = self.insertOrigin, self.reach == nil, self.insertColumn(client, origin) == self.insertLine { self.insertFirm = true }
        }
    }

    /// Sửa chữ gõ từ TRƯỚC lần chèn gần nhất (sau ⌫, hay lùi về một từ cũ). Tern chỉ cho thay trong lần chèn ấy, nhưng nó thay bằng phím xoá THẬT, mà trình soạn dòng thì xoá cả một CỤM
    /// chữ mỗi lần: chèn n ký tự không bề rộng bám vào chữ đứng trước (thành một cụm với nó) rồi thay đúng n ký tự ấy là n phím xoá, và n chữ cũ đi hết. Đo trên Tern thật (IME Lab
    /// 51949421908: 8/8 lượt trong zsh) và với zsh, bash 3.2 / 5, fish, vim, nvim trên máy.
    ///
    /// Xoá chữ cũ thì phải CHẮC dòng có đúng những gì bộ gõ nghĩ (⌫ do Tern tự xử lý, bộ gõ chỉ đếm các lần nhấn). Phím dấu đi thẳng trước đã: nó hiện ra đúng cột của nó thì mọi phím
    /// trước nó đã được chương trình xử lý, và đã được đếm đúng — thứ tự là bằng chứng, không phải thời gian (ssh trả lời chậm cả trăm mili giây).
    ///
    /// Chương trình đọc cả dòng một (`cat`, `read`; hay không biết là gì, qua ssh) thì không làm gì cả: nhân lùi con trỏ một ô cho mỗi mã chữ bị xoá, nên màn hình hiện "cháo" mà dòng là
    /// "chàoáo" (IME Lab 51962070927) — con trỏ không còn là bằng chứng (`TextClient.lineEditorSure`).
    ///
    /// Chương trình xoá từng MÃ chữ một (dòng lệnh của node, python) thì chỉ mất các ký tự không bề rộng, chữ cũ còn nguyên: con trỏ đứng xa hơn đúng ngần ấy ô. Thấy vậy thì trả lại như
    /// đã gõ (`settleReach`), và không làm thế nữa ở dấu nhắc ấy.
    static let reachMark = "\u{FE00}"
    /// `start`: số ký tự của dòng đứng trước chỗ sửa; `gone`: chữ cũ phải mất; `chunk`: chữ thay vào; `typed`: phần cuối của `raw` (từ lúc còn nguyên phím) mà lần chèn ấy đã nhận.
    private struct Reach { let origin: (x: Double, y: Double), start: Int, gone: String, chunk: String, typed: String, raw: String; var keys = 0 }
    private var reach: Reach?
    /// Dấu nhắc (cột bắt đầu dòng) của chương trình xoá từng mã chữ.
    private var reachRefused: Double?
    /// Dấu nhắc đã thấy cách ấy có tác dụng.
    private var reachWorks: Double?
    /// Từ đang nằm nguyên phím (`onLine`), chờ phím cuối của nó hiện ra đúng cột.
    private var reachWaits = false
    /// Lần sửa như vậy gần nhất.
    private var reachSentAt = 0.0
    /// Chương trình in lại một phím sau bao lâu, đo ở phím đầu sau mỗi lần nghỉ tay (lúc ấy màn hình không còn trạng thái cũ nào để nhầm). Màn hình chỉ được tin khi đã qua chừng ấy từ
    /// lần gửi gần nhất: gõ dồn thì cột của một trạng thái cũ ("hocx" bốn cột) trông y như cột đang chờ ("hoc5").
    private var insertEcho: [Double] = []
    private var insertEchoOf = -1
    private var echoBound: Double { insertEcho.isEmpty ? 0.25 : min(0.25, insertEcho.max()! * 2 + 0.008) }
    private static let reachLooks: [Double] = [0.006, 0.014, 0.024, 0.038, 0.06, 0.09, 0.13, 0.19, 0.28, 0.42, 0.7, 1.1]

    /// `line` (chữ của từ đang trên dòng) sửa được theo cách ấy không.
    private func mayReach(_ line: String) -> Bool {
        lastInsertStyle && insertFirm && (insertOwned || insertEvidence.proven) && line.unicodeScalars.count <= 16 && line.allSatisfy { $0.isLetter || $0.isNumber }
            && insertOrigin.map { o in reachRefused.map { abs($0 - o.x) > 1 } ?? true } ?? false
    }
    private func lookForReach(_ client: TextClient) {
        let serial = insertSerial
        for delay in Self.reachLooks {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.insertSerial == serial else { return }
                if self.reachWaits { self.tryReach(client) } else { self.settleReach(client) }
            }
        }
    }
    /// Phím vừa rồi là phím đầu sau một lần nghỉ: xem bao lâu thì nó hiện ra.
    private func measureEcho(_ client: TextClient) {
        guard let place = client.insertCaret else { return }
        let serial = insertSerial, from = client.currentTime()
        for delay in Self.reachLooks {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.insertSerial == serial, self.insertEchoOf != serial, let shown = client.insertCaret, shown.x > place.x + 3 || shown.y != place.y else { return }
                self.insertEchoOf = serial
                self.insertEcho = Array((self.insertEcho + [client.currentTime() - from]).suffix(5))
            }
        }
    }
    private func tryReach(_ client: TextClient) {
        guard reachWaits, client.currentTime() - max(insertKeyAt, reachSentAt) >= echoBound, let line = onLine, let origin = insertOrigin, let column = insertColumn(client, origin) else { return }
        let before = typedLine.text.unicodeScalars.count, target = engine.displayed, have = insertHave(client)
        guard column == before + line.unicodeScalars.count, have > 0, have <= line.unicodeScalars.count, insertChunk.unicodeScalars.count == have, line.hasSuffix(insertChunk) else { return }
        var oi = line.startIndex, ni = target.startIndex
        while oi < line.endIndex, ni < target.endIndex, line[oi] == target[ni] { oi = line.index(after: oi); ni = target.index(after: ni) }
        // (Phần của từ mà phím sau còn đổi được cũng nằm trọn trong lần chèn mới. Lần chèn mới phải dài hơn lần vừa rồi: bằng nhau thì con trỏ của một lần sửa hỏng đứng đúng chỗ nó đang
        // đứng lúc này, không phân biệt được với một chương trình chưa kịp in lại. Thiếu thì chèn lại cả ký tự đứng trước.)
        var from = min(oi, Self.insertFrom(String(line[..<oi])) ?? oi), lead = ""
        func chunk() -> String { lead + String(line[from..<oi]) + String(target[ni...]) }
        while chunk().unicodeScalars.count <= have, from > line.startIndex { from = line.index(before: from) }
        if chunk().unicodeScalars.count <= have, let c = typedLine.last, c == " " || c.properties.isAlphabetic { lead = String(Character(c)) }
        let older = lead.unicodeScalars.count + line[from...].unicodeScalars.count - have, chunk = chunk()
        guard older > 0, chunk.unicodeScalars.count > have || reachWorks.map({ abs($0 - origin.x) < 1 }) == true, !chunk.isEmpty else { return }
        // (Chữ mở đầu dòng có thể là lệnh "a" của vim: nó không nằm trên dòng, xoá tới nó là xoá chữ có sẵn.)
        guard before - lead.unicodeScalars.count + line[..<from].unicodeScalars.count >= InsertEvidence.firstText(in: typedLine.text + line) || !client.commandModePossible(since: insertKeyAt) else { return }
        reachWaits = false
        guard client.lineEditorSure(since: insertKeyAt) else { return }
        client.replaceText(location: 0, length: have, with: String(repeating: Self.reachMark, count: older))
        client.replaceText(location: 0, length: older, with: chunk)
        reach = Reach(origin: origin, start: before - lead.unicodeScalars.count + line[..<from].unicodeScalars.count, gone: lead + String(line[from...].dropLast(have)), chunk: chunk, typed: insertChunk, raw: line)
        (insertChunk, insertMoved, insertOwned, onLine) = (chunk, false, true, nil)
        reachSentAt = client.currentTime()
        lookForReach(client)
        log?("Tern: phím dấu đã hiện đúng cột — sửa \(line.debugDescription) thành \(target.debugDescription), \(older) chữ gõ từ trước")
    }
    /// Con trỏ trên màn hình đang ở cột nào, tính từ đầu dòng đang theo dõi.
    private func insertColumn(_ client: TextClient, _ origin: (x: Double, y: Double)) -> Int? {
        guard let cell = insertEvidence.cell, let place = client.insertCaret, abs(place.y - origin.y) < 1 else { return nil }
        let at = (place.x - origin.x) / cell
        return abs(at - at.rounded()) < 0.25 ? Int(at.rounded()) : nil
    }
    private func settleReach(_ client: TextClient) {
        guard let r = reach, client.currentTime() - max(insertKeyAt, reachSentAt) >= echoBound, let column = insertColumn(client, r.origin) else { return }
        if column == insertLine { (reach, reachWorks) = (nil, r.origin.x); return }
        guard column == insertLine + r.gone.unicodeScalars.count else { return }          // (chưa in lại xong)
        reach = nil
        (reachRefused, reachWorks) = (r.origin.x, nil)
        // Chữ cũ còn nguyên, đứng ngay trước lần chèn cuối. Mọi thứ gõ từ đó phải nằm trọn trong lần chèn ấy thì mới sửa được.
        let tail = String(String.UnicodeScalarView((typedLine.text + (onLine ?? engine.displayed)).unicodeScalars.dropFirst(r.start)))
        guard insertChunk == tail, insertHave(client) == tail.unicodeScalars.count else { return resetTerminalWord() }
        log?("Tern: chương trình xoá từng mã chữ — trả lại như đã gõ")
        if tail.hasPrefix(r.gone), tail.count > r.gone.count {
            // (Từ ấy vừa được trả về các phím đã gõ: phần đầu của nó chính là chữ cũ.)
            insertChunk = String(tail.dropFirst(r.gone.count))
            return client.replaceText(location: 0, length: tail.unicodeScalars.count, with: insertChunk)
        }
        // (Từ ấy hết ngay sau đó và bị trả về các phím đã gõ: chỉ còn giữ được dấu cách, dấu câu sau nó.)
        let word = tail.drop { !$0.isLetter && !$0.isNumber }.drop { $0.isLetter || $0.isNumber }
        guard tail.hasPrefix(r.chunk) || !word.contains(where: { $0.isLetter || $0.isNumber }) else { return resetTerminalWord() }
        let rest = String(tail.hasPrefix(r.chunk) ? tail.dropFirst(r.chunk.count) : word), ended = rest.contains { !$0.isLetter && !$0.isNumber }
        client.replaceText(location: 0, length: tail.unicodeScalars.count, with: r.typed + rest)
        engine.reset()
        onLine = nil
        typedLine.cut(to: r.start)
        typedLine.append(r.gone + r.typed + rest)
        (insertChunk, insertOwned, literalWord) = (r.typed + rest, false, !ended)
    }

    /// Số ký tự của dòng đang theo dõi đứng trước con trỏ.
    private var insertLine: Int { typedLine.text.unicodeScalars.count + (onLine ?? engine.displayed).unicodeScalars.count }

    /// Tern tự xử lý ⌫ / ← / →, bộ gõ chỉ đọc thấy các lần nhấn (`keys`) — máy nghẽn thì có thể thiếu. Con trỏ trên màn hình phải đứng đúng cột mà chúng dời nó
    /// tới; đứng xa hơn thì phím ấy đã được nhấn nhiều lần hơn. nil: không khớp, không biết gì.
    private func insertPresses(_ keys: [UnseenKey], _ client: TextClient, quiet: Double, sure: Bool) -> [UnseenKey]? {
        guard let column = insertPlace(client) else { return nil }
        let line = insertLine
        if column == keys.reduce(line, { $0 + ($1 == .right ? 1 : -1) }), sure || quiet >= Self.settledPresses { return keys }
        let settled = quiet >= min(Self.settledPresses, echoBound)
        // Tern chưa quên lần chèn gần nhất thì không có ⌫ nào: chữ trên dòng còn nguyên, và con trỏ nói rõ nó đang ở đâu dù có mấy lần ← → đọc sót (IME Lab 51962070927: ← ← ← → chỉ đọc thấy ← →).
        guard let key = keys.first else { return nil }
        let same = keys.allSatisfy { $0 == key }, count = key == .right ? column - line : line - column, end = line + typedLine.ahead.unicodeScalars.count
        if settled, !keys.contains(.backspace), !insertChunk.isEmpty, insertHave(client) == insertChunk.utf16.count, column >= 0, column <= end {
            // Toàn ← (hay toàn →) mà màn hình cho thấy ÍT hơn số lần nhấn đã đọc thấy, con trỏ chưa ở đầu (cuối) dòng: nó chưa in lại xong — qua ssh có lúc chậm hơn hẳn lần đo trước. Tin nó là thay
            // chữ ở chỗ sai: "hoan", ←, 2 với tiếng vọng 120 ms từng ra "oànn". (Lần nhấn nằm TRƯỚC chữ vừa gõ mà macOS 27 báo muộn một phím thì cũng không dời gì nữa.)
            guard !same || !(0..<keys.count).contains(count) || column == (key == .left ? 0 : end) || (count == 0 && insertDropped == insertSerial) else { return nil }
            return Array(repeating: column < line ? .left : .right, count: abs(column - line))
        }
        guard count > keys.count, count <= keys.count + (sure ? 12 : 80) else { return nil }
        if same, quiet >= Self.settledPresses { return Array(repeating: key, count: count) }
        // ← ← ⌫ mà chỉ đọc thấy ← ⌫: mỗi lần nhấn của cả hai phím bớt đúng một ký tự đứng TRƯỚC con trỏ, nên phần ấy là chừng ấy ký tự đầu của dòng dù lần bị sót là phím nào, và lần sửa chỉ đụng
        // tới phần ấy (IME Lab 52107423407). Chỉ ở dấu nhắc đã thấy sửa được chữ cũ: chương trình xoá từng mã chữ (node, python) thì cứ để nguyên văn.
        guard settled, !keys.contains(.right), let origin = insertOrigin, reachWorks.map({ abs($0 - origin.x) < 1 }) == true else { return nil }
        return Array(repeating: .left, count: count - keys.count) + keys
    }
    /// Con trỏ trên màn hình đang ở cột nào của dòng đang theo dõi.
    private func insertPlace(_ client: TextClient) -> Int? { insertOrigin.flatMap { insertColumn(client, $0) } }
    /// Ở phím vừa rồi (`serial`) suy ra (từ cột) được bao nhiêu lần nhấn hơn số đọc thấy: macOS 27 có khi báo một lần nhấn muộn một phím, lúc ấy nó đã được tính rồi. Chỉ đúng một phím thôi.
    private var insertCounted = (presses: 0, serial: 0)
    private var insertCountedNow: Int { insertSerial == insertCounted.serial &+ 1 ? insertCounted.presses : 0 }

    /// Lần chèn gần nhất dài bao nhiêu (ô trả lời bằng con trỏ của nó); 0: không sửa được gì.
    private func insertHave(_ client: TextClient) -> Int {
        guard let sel = client.selectedRange(), sel.length == 0, (1...64).contains(sel.location) else { return 0 }
        return sel.location
    }

    /// Phím mà phiên gõ cho đi thẳng. Chữ gõ thêm vào từ: chèn lại phần cuối của từ mà phím sau còn đổi được (từ nguyên âm đầu; cả từ nếu mở đầu bằng d)
    /// cùng với nó, để phần ấy nằm trọn trong MỘT lần chèn; dấu cách, dấu câu sau từ cũng vậy, để ⌫ rồi đổi dấu được. ⌫: thay lần chèn bằng chính nó bớt
    /// một ký tự (ô mà tự xoá thì nó quên lần chèn). false: để ô tự làm.
    private func passInsertKey(_ key: Key, _ client: TextClient, sure: Bool) -> Bool {
        var chunk = insertChunk
        let moved = insertMoved
        insertChunk = ""
        insertMoved = false
        switch key {
        case .backspace:
            guard sure, chunk.count >= 2 else { return false }
            insertChunk = String(chunk.dropLast())
            client.replaceText(location: 0, length: chunk.utf16.count, with: insertChunk)
            return true
        case let .char(ch) where Self.producesText(ch):
            insertEvidence.typed(ch)
            insertChunk = String(ch)
            // Tern chỉ đếm lần chèn gần nhất dài bao nhiêu: con trỏ đã lùi về một từ khác thì vẫn thay được ngần ấy ký tự đứng trước nó.
            if moved, chunk.isEmpty, ch.isLetter { chunk = String((onLine ?? engine.displayed).dropLast().suffix(insertHave(client))) }
            guard sure, insertOwned || insertEvidence.proven, let tail = Self.insertTail(chunk, before: ch, inWord: engine.isSyllable || onLine != nil) else {
                insertOwned = false
                return false
            }
            insertChunk = tail + String(ch)
            client.replaceText(location: insertHave(client) - tail.utf16.count, length: tail.utf16.count, with: insertChunk)
            return true
        case let .char(ch) where ch == Self.leftArrow || ch == Self.rightArrow:
            insertMoved = sure && !typedLine.isEmpty
            return false
        default:
            return false
        }
    }

    /// Phần cuối của `chunk` cần chèn lại cùng `ch`; nil: không cần.
    private static func insertTail(_ chunk: String, before ch: Character, inWord: Bool) -> String? {
        if ch.isLetter {
            let word = String(chunk.reversed().prefix(while: { $0.isLetter }).reversed())
            return inWord ? insertFrom(word).map { String(word[$0...]) } : nil
        }
        return chunk.count < 12 && insertFrom(chunk) != nil ? chunk : nil
    }

    /// Chỗ bắt đầu phần của từ mà phím sau còn đổi được; nil: chưa có gì đổi được.
    private static func insertFrom(_ word: String) -> String.Index? {
        if let first = word.first, "dDđĐ".contains(first) { return word.startIndex }
        return word.firstIndex(where: VTable.isVowel)
    }

    /// Bỏ từ đang gõ, và mọi thứ đã biết về dòng lệnh trước nó: có gì đó bộ gõ không biết tác dụng.
    private func resetTerminalWord() {
        engine.reset()
        onLine = nil
        suspect = nil
        forgetLine()
    }

    private func forgetLine() {
        typedLine.clear()
        literalWord = false
        clearCrowd()
    }

    /// Terminal, ⌫ lúc không có từ nào đang gõ: shell xoá ký tự đứng trước con trỏ. Lùi tới sát một từ đã gõ xong thì gõ tiếp đúng từ đó.
    private func lineBackspace(_ options: EngineOptions) {
        literalWord = false
        guard typedLine.backspace() else { return }
        resumeLineWord(options)
        if !engine.isEmpty { adopted = Adopted(engine.displayed) }
    }

    /// AppKit đưa ← / → tới như ký tự.
    public static let leftArrow: Character = "\u{F702}", rightArrow: Character = "\u{F703}"

    /// Con trỏ của dòng lệnh vừa dời qua một ký tự: gõ tiếp từ đứng ngay trước chỗ mới của nó.
    private func moveInLine(_ ch: Character, _ options: EngineOptions) {
        literalWord = false
        guard typedLine.move(left: ch == Self.leftArrow) else { return }
        resumeLineWord(options)
        if !engine.isEmpty { adopted = Adopted(engine.displayed) }
    }

    /// Phím terminal tự xử lý mà không đưa cho bộ gõ (`pressedUnseen`).
    public enum UnseenKey { case backspace, left, right }

    /// Terminal tự xử lý ⌫ / ← / →, không đưa cho bộ gõ (Terminal của Apple, iTerm2), mà GTVInput biết chắc đã có đúng các lần nhấn `keys` (theo thứ tự)
    /// và không gì khác xảy ra: dòng lệnh thay đổi đúng như vậy. Gọi trước khi xử lý phím kế tiếp. false: đang chưa chắc dòng lệnh có gì.
    /// `quiet`: phím kế tiếp được bấm sau lần nhấn cuối trong `keys` bao lâu (giây). `sure` false: có phím được giữ hay đọc sót nên không biết đã nhấn mấy lần — chỉ
    /// con trỏ thật trên màn hình mới nói được.
    public func pressedUnseen(_ keys: [UnseenKey], _ client: TextClient, options: EngineOptions, quiet: Double = .infinity, sure: Bool = true) -> Bool {
        guard suspect == nil, pending == nil, !marked else { return false }
        var keys = keys
        if lastInsertStyle {
            // (Các lần nhấn ấy cũng là phím: chương trình có thể còn chưa in lại xong.)
            // (Lần nhấn sau phím vừa rồi thì không phải là lần báo muộn của một lần đã tính. 0,03 giây: lúc luồng đọc phím thấy nó.)
            let early = client.currentTime() - quiet <= insertKeyAt + 0.03
            if quiet.isFinite { insertKeyAt = max(insertKeyAt, client.currentTime() - quiet) }
            if !insertChunk.isEmpty, insertHave(client) == insertChunk.utf16.count, keys.allSatisfy({ $0 == .backspace }) {
                // Lần chèn gần nhất còn nguyên: các lần ⌫ ấy nằm TRƯỚC chữ vừa gõ, macOS 27 báo muộn (hai phím sát nhau). Từ đã bắt đầu lại ở chữ ấy thì vẫn đúng;
                // không thì lúc đó đã đếm thiếu, bỏ từ.
                return insertAnew || keys.count <= insertCountedNow
            }
            // (… và các lần ← như vậy: con trỏ vẫn đứng đúng chỗ của dòng, không lần nhấn nào nữa.)
            if early, keys.count <= insertCountedNow, !insertChunk.isEmpty, insertPlace(client) == insertLine { return true }
            guard let all = insertPresses(keys, client, quiet: quiet, sure: sure) else { return false }
            // (Toàn mũi tên mà chỗ đứng lấy từ màn hình thì mọi lần nhấn trước đó đều đã nằm trong chỗ ấy.)
            insertCounted = (all == keys ? 0 : (keys + all).contains(.backspace) ? max(0, all.count - keys.count) : .max, insertSerial)
            keys = all
            insertChunk = ""
            insertMoved = !all.contains(.backspace)
            insertEvidence.rest(at: client.insertCaret)
        } else if drawnStyle {
            // (Con trỏ đã lùi xa hơn số lần nhấn đọc thấy: có lần bị đọc sót. Lùi ít hơn thì ứng dụng có thể chưa xử lý xong.)
            let same = keys.allSatisfy { $0 == keys[0] } && keys[0] != .right, done = drawnPresses(client)
            if same, let done, done > keys.count || (done < keys.count && quiet >= Self.settledPresses) {
                keys = Array(repeating: keys[0], count: done)
            } else if !sure, done != keys.count {
                return false
            }
        } else if screenUsable(client) {
            // (Chỉ có mũi tên thì chữ trên dòng còn nguyên, và chữ ở cả hai bên con trỏ nói rõ nó đang ở đâu: đợi đúng thời gian shell in lại là đủ.)
            let arrows = sure && !keys.contains(.backspace)
            let settled = quiet >= max(echo.bound, arrows ? Self.settledArrows : Self.settledPresses)
            switch pressesOnScreen(keys, client, sure: sure) {
            case .asSeen:
                guard sure || settled else { return false }
            case let .more(presses):
                // Màn hình cho thấy NHIỀU hơn các lần nhấn đã đọc thấy (chữ sau con trỏ là đuôi của dòng): có lần bị đọc sót, không phải chưa in lại xong.
                guard let presses, quiet >= max(echo.bound, Self.settledArrows) else { return false }
                trace?("terminal: đọc thấy \(keys.count) lần nhấn mà màn hình cho thấy \(presses.count): theo màn hình")
                keys = presses
            case let .other(presses):
                // Dòng ngắn hơn cũng có thể là chưa in lại hết chữ gõ trước đó: ngay sau ⌫ thì chưa nói được gì. Con trỏ đã lùi giữa dòng thì nói được.
                guard settled || (sure && keys[0] == .backspace) else { return false }
                if settled {
                    guard let presses else { return false }
                    trace?("terminal: con trỏ trên màn hình đã dời \(presses.count) chỗ, đọc thấy \(keys.count) lần nhấn: theo màn hình")
                    keys = presses
                }
            case .unlike:
                // Shell in lại chậm thì màn hình còn như trước các lần nhấn ấy. Đã đủ lâu mà vẫn khác: chúng làm gì khác với dòng, không biết là gì.
                guard sure, quiet < echo.mismatchLimit else { return false }
            }
        } else if !sure {
            return false
        }
        drawnRest = nil
        (drawnEdited, drawnSlipped) = (false, true)
        termLastWrite = client.currentTime() - min(quiet, 10)        // (màn hình có thể chưa cho thấy tác dụng của chúng: `guardCursor`)
        for key in keys {
            guard key == .backspace else {
                if !engine.isEmpty {
                    let shown = onLine ?? engine.displayed
                    typedLine.append(word: shown, keys: onLine == nil ? engine.typedKeys : nil, options: engine.options)
                }
                engine.reset()
                onLine = nil
                moveInLine(key == .left ? Self.leftArrow : Self.rightArrow, options)
                continue
            }
            guard !engine.isEmpty else {
                lineBackspace(options)
                continue
            }
            var rest = (onLine ?? engine.displayed).unicodeScalars
            guard rest.popLast() != nil else { return false }
            _ = engine.backspace()
            onLine = Self.same(String(rest), engine.displayed) ? nil : String(rest)
        }
        return true
    }

    private static let settledPresses = 0.2
    private static let settledArrows = 0.06

    private enum PressesOnScreen {
        /// Dòng trên màn hình đúng như sau các lần nhấn ấy.
        case asSeen
        /// Dòng trên màn hình đúng như sau các lần nhấn này — nhiều hơn số đọc thấy (nil: không rõ là mấy lần).
        case other([UnseenKey]?)
        /// Màn hình cho thấy nhiều hơn các lần nhấn ấy, và phần chữ sau con trỏ nói chắc điều đó (nil: không rõ là những lần nào).
        case more([UnseenKey]?)
        /// Chữ quanh con trỏ không khớp cách nào.
        case unlike
    }

    /// Máy nghẽn thì hai lần nhấn sát nhau của cùng một phím có thể chỉ đọc thấy một (lần nhả ở giữa không ai đọc kịp), mà sửa theo số đếm thiếu là sửa sai
    /// chỗ. Con trỏ thật trên màn hình cho biết `keys` có đủ không.
    private func pressesOnScreen(_ keys: [UnseenKey], _ client: TextClient, sure: Bool) -> PressesOnScreen {
        guard let cursor = readCursor(client)?.location else { return .unlike }
        let line = Array((typedLine.text + (onLine ?? engine.displayed)).unicodeScalars), ahead = Array(typedLine.ahead.unicodeScalars)
        // (Dòng lệnh dài bị ngắt làm nhiều hàng.)
        func scalars(_ text: String?) -> [Unicode.Scalar] { (text ?? "").unicodeScalars.filter { $0 != "\n" && $0 != "\r" } }
        var before: [Unicode.Scalar] = []
        for n in [24, 12, 6, 3, 2, 1] where n <= cursor && before.isEmpty { before = scalars(client.text(location: cursor - n, length: n)) }
        /// Ngay sau con trỏ là `text`. (Dấu cách cuối dòng thì terminal có thể không kể.)
        var asked: [Int: [Unicode.Scalar]] = [:]
        func follows(_ text: [Unicode.Scalar]) -> Bool {
            let end = text.lastIndex { $0 != " " }.map { min($0 + 1, 24) } ?? 0
            guard end > 0 else { return true }
            let want = String(String.UnicodeScalarView(text[..<end])), length = want.utf16.count
            let shown = asked[length] ?? scalars(client.text(location: cursor, length: length))
            asked[length] = shown
            return shown.elementsEqual(want.unicodeScalars)
        }
        /// Dòng sau các lần nhấn `presses`; nil: quá đầu / cuối dòng.
        func moved(_ presses: [UnseenKey]) -> (left: [Unicode.Scalar], right: [Unicode.Scalar])? {
            var left = line, right = ahead
            for press in presses {
                switch press {
                case .backspace: guard left.popLast() != nil else { return nil }
                case .left: guard let c = left.popLast() else { return nil }; right.insert(c, at: 0)
                case .right: guard !right.isEmpty else { return nil }; left.append(right.removeFirst())
                }
            }
            return (left, right)
        }
        func fits(_ presses: [UnseenKey]) -> Bool {
            guard let (left, right) = moved(presses) else { return false }
            let l = left.suffix(before.count)
            guard l.count >= min(left.count, 3), before.suffix(l.count).elementsEqual(l) else { return false }
            // (Dòng vừa trống: trước con trỏ là dấu nhắc, không phải chữ vừa bị xoá hay lùi qua.)
            if left.isEmpty, let c = before.last, c.properties.isAlphabetic { return false }
            return follows(right)
        }
        if fits(keys) { return .asSeen }
        guard let key = keys.first else { return .unlike }
        let limit = keys.count + (sure ? 12 : 80)
        var others: [[UnseenKey]] = []
        if keys.allSatisfy({ $0 == key }) {
            others = ((keys.count + 1)...limit).map { Array(repeating: key, count: $0) }
        } else if !keys.contains(.backspace) {
            // ← rồi →: chỉ chỗ con trỏ dừng lại là đáng kể.
            others = (1...limit).flatMap { n in [UnseenKey.left, .right].map { Array(repeating: $0, count: n) } }
        }
        others = others.filter(fits)
        if !others.isEmpty { return .other(others.count == 1 ? others[0] : nil) }
        // ← ← ⌫ mà chỉ đọc thấy ← ⌫: thêm từng lần nhấn vào mọi chỗ. Chỉ tin khi sau con trỏ đang là đuôi của dòng — dòng đã in hết, màn hình không thể cho thấy một
        // lần nhấn chưa xảy ra. (Đọc sót một lần từng làm phím dấu xoá nhầm chữ đứng trước: "echo lớn x", ← ← ⌫, 2 ra "echo ờn x" — IME Lab 52035096542.)
        // (Màn hình như lúc mới có vài lần nhấn đầu: shell chưa in lại xong.)
        guard keys.count <= 8, !(0..<keys.count).contains(where: { fits(Array(keys.prefix($0))) }) else { return .unlike }
        func shows(_ presses: [UnseenKey]) -> Bool { moved(presses).map { $0.right.contains { $0 != " " } } ?? false }
        var tried = [keys]
        for _ in 0..<3 {
            var next: [[UnseenKey]] = [], seen = Set<[UnseenKey]>()
            for one in tried {
                for at in 0...one.count {
                    for extra in [UnseenKey.left, .backspace, .right] {
                        var longer = one
                        longer.insert(extra, at: at)
                        if seen.insert(longer).inserted { next.append(longer) }
                    }
                }
            }
            let found = next.filter { shows($0) && fits($0) }
            if let first = found.first, let state = moved(first) {
                return .more(found.allSatisfy { moved($0).map { $0.left == state.left && $0.right == state.right } ?? false } ? first : nil)
            }
            tried = next
        }
        // Không tìm ra cách nào, nhưng sau con trỏ là một đoạn đuôi dài hơn các lần nhấn ấy giải thích được: con trỏ đã ở xa hơn về bên trái.
        if let right = moved(keys)?.right {
            let whole = line + ahead
            for more in 1...12 where right.count + more <= whole.count {
                let tail = Array(whole.suffix(right.count + more))
                if tail.contains(where: { $0 != " " }), follows(tail) { return .more(nil) }
            }
        }
        return .unlike
    }

    /// Lấy từ đứng sát trước con trỏ (nếu có) ra gõ tiếp.
    private func resumeLineWord(_ options: EngineOptions) {
        guard let word = typedLine.takeWord() else { return }
        engine.options = Self.terminalOptions(options)
        if let keys = word.keys, word.options == engine.options, engine.resume(keys: keys, shown: word.text) { return }
        if engine.seed(word.text) { return }
        // Không nạp lại được. Chữ tiếng Việt viết liền nhiều âm tiết thì âm tiết gõ thêm là từ mới, như ở ô văn bản (`resync`).
        engine.reset()
        typedLine.append(word.text)
        literalWord = !Self.vietnameseRun(word.text)
    }

    private static func vietnameseRun(_ word: String) -> Bool {
        word.contains(where: { !$0.isASCII }) && word.allSatisfy({ $0.isASCII || VTable.decompose[$0] != nil })
    }

    /// Các mốc xem lại màn hình (giây sau lần gửi), gấp đôi dần tới gần `EchoClock.cap`: shell qua ssh in lại chậm hơn 64 ms
    /// cũng đo được (lúc ngừng tay).
    private static let probeSteps = [0.004, 0.008, 0.016, 0.032, 0.064, 0.128, 0.256]
    /// Chuỗi đo xem tới mốc 32 ms mà chưa thấy chữ thì tính là một lần không thấy (`EchoProbe.misses`).
    private static let probeMissAfter = 4
    /// Đã có đủ số đo thì chỉ đo lại sau ngần này giây.
    private static let probeRest = 0.25

    /// iTerm2 / Terminal.app: sau lần gửi lúc `sentAt`, xem lại màn hình ở các mốc `probeSteps` cho tới khi thấy đúng chữ của
    /// từ đang gõ trước con trỏ — đo trực tiếp thời gian shell in lại (`EchoClock`). Có phím mới thì thôi. Không đo khi chẳng
    /// được gì: đã có đủ số đo và vừa đo xong; các chuỗi trước không thấy chữ (ứng dụng toàn màn hình, ô mật khẩu, shell in
    /// lại chậm hơn nhịp gõ) — thưa dần, rồi thôi hẳn cho tới khi `guardCursor` thấy màn hình khớp.
    private func probeEcho(_ client: TextClient, sentAt: Double) {
        if probe.running {
            // Chuỗi trước bị phím này cắt ngang: chuỗi sau bắt đầu từ mốc cuối nó đã xem.
            probe.running = false
            if probe.next > probe.start {
                probe.from = probe.next - 1
                if probe.next >= Self.probeMissAfter { probeMissed(at: sentAt) }
            }
        }
        // Từ chỉ gồm một chữ lặp lại ("ll"): màn hình chưa in lại phím này cũng đã kết thúc bằng từ đó — đo vậy là sai.
        guard !probe.idle, sentAt >= probe.notBefore, Set(onLine ?? engine.displayed).count > 1,
              screenUsable(client) else { return }
        probe.serial &+= 1
        probe.running = true
        probe.start = probe.from
        probe.next = probe.from
        probeStep(client, sentAt: sentAt, serial: probe.serial, step: probe.from)
    }

    private func probeStep(_ client: TextClient, sentAt: Double, serial: Int, step: Int) {
        let delay = Self.probeSteps[step] - (client.currentTime() - sentAt)
        client.schedule(after: max(0, delay)) { [weak self, weak client] in
            guard let self, let client else { return }
            // Mỗi lần hỏi là một lần chờ ứng dụng trả lời (đồng bộ): phím kế tiếp có thể được xử lý ngay trong lúc chờ — hỏi
            // xong thì xem lại chuỗi đo còn hiệu lực không rồi mới dùng câu trả lời.
            func live() -> Bool { self.probe.serial == serial && self.probe.running && self.termLastWrite == sentAt }
            guard live() else { return }
            let word = Array((self.onLine ?? self.engine.displayed).utf16)
            guard self.echo.tracking, !word.isEmpty, let sel = client.selectedRange(), live(),
                  sel.location >= word.count else {
                if live() { self.probe.running = false }
                return
            }
            let before = client.text(location: sel.location - word.count, length: word.count).map { Array($0.utf16) }
            guard live() else { return }
            let now = client.currentTime()
            if before == word {
                self.probe.running = false
                self.probe.misses = 0
                if step == 0 || step > self.probe.start {
                    // Mốc trước chưa thấy (hay đây là mốc đầu tiên): số đo sát thời gian in lại thật (không quá gấp đôi).
                    self.echo.measured(now - sentAt)
                    self.probe.from = max(0, step - 1)
                    if self.echo.measurements >= 4 { self.probe.notBefore = now + Self.probeRest }
                } else {
                    // Thấy ngay ở mốc đầu của chuỗi: có thể shell đã in lại sớm hơn nhiều — không ghi số đo, lần sau xem sớm hơn.
                    self.probe.from = max(0, step - 2)
                }
            } else if step + 1 < Self.probeSteps.count {
                self.probe.next = step + 1
                self.probeStep(client, sentAt: sentAt, serial: serial, step: step + 1)
            } else {
                self.probe.running = false
                self.probe.from = step
                self.probeMissed(at: now)
            }
        }
    }

    /// Một chuỗi đo không thấy chữ: chuỗi sau chờ lâu dần; hai lần liền thì thôi đo cho tới khi `guardCursor` thấy khớp.
    private func probeMissed(at now: Double) {
        probe.misses += 1
        probe.notBefore = now + Self.probeRest * Double(1 << min(probe.misses - 1, 4))
        if probe.misses >= 2 { probe.idle = true }
    }

    /// Terminal cho đọc màn hình (iTerm2, Terminal.app: con trỏ thật) và màn hình đang cho thấy chữ bộ gõ gửi.
    private func screenUsable(_ client: TextClient) -> Bool {
        guard echo.tracking else { return false }
        if let known = keyScreen { return known }
        return readCursor(client) != nil
    }

    /// Sau bấy nhiêu lần được trả lời 0 / không biết (chưa từng thấy con trỏ thật) thì thôi hỏi con trỏ; chỉ hỏi lại sau mỗi
    /// `blindRecheck` lần bỏ qua.
    private static let blindLimit = 8
    private static let blindRecheck = 32

    /// Vị trí con trỏ thật trên màn hình terminal; nil nếu terminal không cho biết (Ghostty, Rex, Muxy báo 0; kitty không
    /// báo). Terminal chưa từng báo vị trí khác 0 thì sau `blindLimit` lần không hỏi nữa — câu trả lời luôn là không, mà mỗi lần
    /// hỏi là một lần chờ ứng dụng trong keyDown. Đã từng thấy con trỏ thật (iTerm2, Terminal.app) thì luôn hỏi.
    private func readCursor(_ client: TextClient) -> (location: Int, length: Int)? {
        if webTerminal || blindStyle || drawnStyle {
            // Tern: ô báo độ dài lần chèn gần nhất, không phải con trỏ.
            // Ô tự vẽ (Emacs bản NS báo một con số khác 0 mà không cho đọc chữ nào): coi đó là màn hình thì tay dừng nửa giây giữa từ là từ ấy bị bỏ ("đả8ng").
            // Terminal xterm.js trong ô web: ô báo con trỏ của textarea ẩn (và chữ Chromium tự đoán), không phải màn hình.
            keyScreen = false
            return nil
        }
        if !screenSeen, blindReads >= Self.blindLimit, blindSkips < Self.blindRecheck {
            blindSkips += 1
            keyScreen = false
            return nil
        }
        blindSkips = 0
        guard let sel = client.selectedRange(), sel.location > 0 else {
            blindReads += 1
            keyScreen = false
            return nil
        }
        screenSeen = true
        keyScreen = true
        return sel
    }

    /// Kết luận về lúc chưa chắc từ màn hình (`judgeSuspect`). true: đã rõ (từ cũ đúng, hay từ bắt đầu lại từ các ký tự
    /// nguyên văn), phím này coi là chắc.
    private func settleSuspect(_ client: TextClient, _ options: EngineOptions) -> Bool {
        guard let s = suspect else { return false }
        switch judgeSuspect(s, client) {
        case .undecided:
            return false
        case .old:
            log?("màn hình cho thấy các phím chưa thấy không đổi dòng: giữ từ \((s.oldLine + String(s.raw)).debugDescription)")
        case .restart:
            restartWord(s.raw, options)
        }
        suspect = nil
        suspectSettled = true
        return true
    }

    private enum SuspectJudgement { case old, restart, undecided }

    /// Màn hình (iTerm2, Terminal.app) chỉ cho thấy những gì shell đã in lại. Phím đi vòng mà sổ phím đã đếm ở lần đọc phím
    /// trước được ứng dụng xử lý ngay sau phím đó (cả khi bấm ngay sau nó, trước lúc bộ gõ đọc): khi đã qua thời gian in lại
    /// (`EchoClock`) kể từ phím trước, màn hình cho thấy đủ tác dụng của chúng và mọi ký tự bộ gõ đã gửi. Lúc đó (và màn hình
    /// không thể là một lúc in dở của dòng cũ):
    /// - trước con trỏ là đúng từ cũ + các ký tự nguyên văn: các phím chưa thấy không đổi gì trước con trỏ (`.old`). Có phím
    ///   đi vòng chắc chắn (↑ gọi lại lệnh cũ…) thì từ cũ còn phải đứng đầu một từ trên màn hình: dòng lạ tình cờ kết thúc bằng
    ///   cùng các chữ đó ("…origin maf" sau "a", ↑, "f") không phải từ cũ — sửa theo nó là xoá chữ bộ gõ không gõ;
    /// - trước con trỏ là các ký tự nguyên văn, liền nhau: từ bắt đầu lại từ đó (`.restart`).
    /// Ứng dụng treo giữa lúc đó (phím đi vòng chỉ được xử lý ngay trước phím này) thì sổ phím không báo "không có gì mới"
    /// (phím này không tới ngay: xem `KeyLedger`).
    private func judgeSuspect(_ s: Suspect, _ client: TextClient) -> SuspectJudgement {
        guard s.raw.count > s.proofFrom, echo.tracking else { return .undecided }
        // Mọi phím chưa thấy (đã được đếm từ lần đọc phím trước) đã được ứng dụng xử lý ngay sau phím trước — kể cả phím
        // bấm ngay sau phím đó, được xử lý sau nó — và shell đã kịp in lại chúng cùng các ký tự bộ gõ đã gửi.
        guard client.currentTime() - termLastWrite >= echo.bound + Self.processingMargin else { return .undecided }
        guard let sel = readCursor(client) else { return .undecided }
        let cursor = sel.location
        let raw = String(s.raw)
        let full = Array((s.oldLine + raw).utf16)
        let rawUnits = Array(raw.utf16)
        // Đọc đủ dài cho từ cũ và ký tự ngay trước nó; dòng ngắn hơn thế (ô nhập liệu không cho đọc quá đầu) thì đọc đủ cho
        // các ký tự nguyên văn.
        var before: [UInt16] = []
        var from = cursor
        for len in [min(cursor, full.count + 1), min(cursor, rawUnits.count)] {
            if let text = client.text(location: cursor - len, length: len) {
                before = Array(text.utf16)
                from = cursor - len
                break
            }
        }
        guard !before.isEmpty else { return .undecided }
        func ends(_ x: [UInt16]) -> Bool { !x.isEmpty && before.count >= x.count && before.suffix(x.count).elementsEqual(x) }
        /// Trước từ cũ là đầu văn bản hay một ký tự không thuộc từ.
        func oldStartsWord() -> Bool {
            let i = before.count - full.count
            guard i > 0 else { return i == 0 && from == 0 }
            guard let c = Unicode.Scalar(before[i - 1]) else { return true }
            return !(Character(c).isLetter || Character(c).isNumber || c.properties.generalCategory == .nonspacingMark)
        }
        if ends(full), !s.bypassKnown || s.oldLine.isEmpty || oldStartsWord() { return .old }
        if ends(rawUnits) { return .restart }
        return .undecided
    }

    /// Từ thật bắt đầu từ các ký tự này (đã nằm nguyên văn, liền nhau, ngay trước con trỏ — `judgeSuspect`): nạp lại.
    private func restartWord(_ chars: [Character], _ options: EngineOptions) {
        resetTerminalWord()
        engine.options = Self.terminalOptions(options)
        var raw = ""
        for c in chars {
            guard engine.process(c) != nil else { resetTerminalWord(); return }
            raw.append(c)
        }
        if !Self.same(raw, engine.displayed) { onLine = raw }
        log?("màn hình cho thấy có phím đi vòng: từ bắt đầu lại từ \(raw.debugDescription)")
    }

    /// Phím chắc chắn (sổ phím) kết thúc từ mà không in được (⏎, ⇥, ⎋) khi dòng khác chữ cuối cùng của từ — còn giữ phím đi
    /// nguyên văn lúc chưa chắc (`onLine`), hay từ không phải tiếng Việt cần khôi phục ("nvm úe" → "nvm use"): sửa cả từ và
    /// gửi luôn byte của phím trong một lần ghi, bộ gõ giữ phím (iTerm2 coi phím đã xử lý khi có insertText trong keyDown). Mở đầu bằng ký tự thường: Ghostty bỏ chữ mở đầu bằng ký tự điều khiển trong keyDown,
    /// và với ⏎ thì ghi nguyên văn chữ đó (phím khác Ghostty tự mã hoá, bỏ chữ: từ giữ nguyên văn như trước).
    /// nil: không làm gì (phím đi thẳng, từ giữ nguyên văn).
    private func fixLineWithKey(_ old: String, _ new: String, legacy: String?, _ client: TextClient,
                                _ style: TerminalStyle) -> Bool? {
        guard !Self.same(old, new) else { return nil }
        if style == .before || style == .steps {
            _ = emit(old, new, typed: "x", then: "", client, style)        // rồi phím đi thẳng, sau lần sửa
            return false
        }
        guard let legacy, legacy.unicodeScalars.count == 1 else { return nil }
        var oi = old.startIndex, ni = new.startIndex
        while oi < old.endIndex, ni < new.endIndex, old[oi] == new[ni] {
            oi = old.index(after: oi)
            ni = new.index(after: ni)
        }
        let deletes = old[oi...].unicodeScalars.count
        let word = String(new[ni...])
        let dels = String(repeating: "\u{7f}", count: deletes)
        switch style {
        case .lastInsert, .before, .steps:
            _ = emit(old, new, typed: "x", then: "", client, style)        // (`.before`, `.steps`: ở trên)
            return false
        case .window:
            // (Gecko đã đưa ⏎ cho trang rồi: sửa bây giờ là sửa vào dấu xuống dòng.)
            if client.windowEditsLeadKey { _ = emit(old, new, typed: "x", then: "", client, style) }
            return false
        case .inlineBare:
            client.insertText(dels + word + legacy)
        case .composed:
            kitSend(dels + word + legacy, client)
        case .inlineKeyed where deletes > 0 && !webGuessFree:
            client.insertText(dels + word + legacy)
        case .inline, .inlineKeyed, .deferred:
            // (Không xoá gì thì `word` có ít nhất một ký tự: chuỗi vẫn dài hơn một ký tự — đủ cho `.inlineKeyed`.)
            client.insertText(deletes == 0 ? word + legacy : String(word.first ?? "x") + "\u{7f}" + dels + word + legacy)
        }
        log?("sửa \(old.debugDescription) → \(new.debugDescription) cùng phím \(legacy.debugDescription)")
        return true
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        a.unicodeScalars.elementsEqual(b.unicodeScalars)
    }

    /// Con trỏ có còn ngay sau từ bộ gõ đang theo dõi không (chỉ với terminal cho biết con trỏ và chữ trên
    /// màn hình: iTerm2, Terminal.app…; Ghostty báo con trỏ ở 0 — mọi phím đều qua bộ gõ nên không cần).
    /// Terminal tự xử lý một số phím mà không qua bộ gõ (iTerm2: mũi tên, Ctrl+A/E; Terminal.app: mọi phím đặc
    /// biệt kể cả Backspace); gửi DEL theo từ cũ khi đó sẽ xoá nhầm. Nguyên tắc: không bao giờ xoá mò.
    /// - Màn hình khớp từ, con trỏ ở cuối: bình thường.
    /// - Con trỏ nằm giữa từ đang hiện đầy đủ (mũi tên, Ctrl+A): đọc lại phần trước con trỏ rồi gõ tiếp.
    /// - Khác đi mà chữ vừa gửi đã đủ lâu (không phải đang chờ shell in lại): bắt đầu từ mới tại con trỏ — từ
    ///   đó chỉ xoá những gì gõ sau đó, luôn đúng dù shell in chậm.
    /// Kết quả đối chiếu từ đang theo dõi với màn hình (`guardCursor`).
    private enum ScreenCheck {
        /// Terminal không cho đọc màn hình (Ghostty, Rex, Muxy…).
        case unavailable
        /// Màn hình cho thấy đúng từ đang theo dõi nằm ngay trước con trỏ.
        case matches
        /// Con trỏ nằm giữa từ: đã nạp lại phần trước con trỏ (đúng như màn hình).
        case reseeded
        /// Không khớp (từ có thể đã bị bỏ).
        case unconfirmed
    }

    /// Đối chiếu từ đang theo dõi với màn hình (iTerm2, Terminal.app) ở phím chắc chắn. Màn hình chỉ cho thấy những gì
    /// shell đã in lại, nên lệch có thể chỉ vì chưa in kịp; tuỳ sổ phím (`gap`):
    /// - không có phím nào đi vòng (`.none`): lệch là chưa in kịp (chữ sau con trỏ có thể là gợi ý của fish) — chỉ bỏ từ
    ///   khi đã quá lâu không in lại (vim ở normal mode, ô mật khẩu);
    /// - sổ không dùng được (`.unverified`): như trước khi có sổ phím (con trỏ giữa từ thì nạp lại phần trước con trỏ).
    /// Lúc chưa chắc (`.unsure…`) thì không dùng hàm này (xem `judgeSuspect`).
    @discardableResult
    private func guardCursor(_ client: TextClient, gap: KeyGap) -> ScreenCheck {
        guard let sel = readCursor(client) else { return .unavailable }
        let word = Array((onLine ?? engine.displayed).utf16)
        let n = word.count, cursor = sel.location
        let beforeLen = min(n, cursor)
        let before = client.text(location: cursor - beforeLen, length: beforeLen).map { Array($0.utf16) } ?? []
        let sinceWrite = client.currentTime() - termLastWrite
        echo.observe(visible: before == word, after: sinceWrite)
        if before == word {
            probe.idle = false       // màn hình lại cho thấy chữ bộ gõ gửi: đo được
            return .matches
        }
        // Ứng dụng toàn màn hình vẽ con trỏ riêng (Claude Code, vim…): con trỏ thật ở chỗ khác, màn hình vô nghĩa.
        guard echo.tracking else { return .unavailable }
        // Đã qua thời gian in lại kể từ lần gửi cuối: màn hình đã in hết những gì bộ gõ gửi, lệch là do thứ khác.
        let settled = sinceWrite >= echo.bound
        switch gap {
        case .unverified:
            break
        case .unsure, .unsureSteady, .interrupted, .bypassed:
            return .unconfirmed      // không xoá gì, không đoán
        case .none:
            // Sổ phím chứng minh không có phím nào đi vòng: lệch chỉ có thể là shell in chậm (bận, ssh) hay không in lại
            // những gì gõ (vim ở normal mode, ô mật khẩu) — chỉ bỏ từ khi đã lâu (`EchoClock.mismatchLimit`).
            if sinceWrite >= echo.mismatchLimit { resetTerminalWord() }
            return .unconfirmed
        }
        let after = client.text(location: cursor, length: n).map { Array($0.utf16) } ?? []
        // Con trỏ nằm giữa (hoặc ngay trước) từ đang hiện đầy đủ: trước con trỏ là word[..<k], sau là word[k...].
        for k in stride(from: min(n - 1, before.count), through: 0, by: -1)
        where before.suffix(k).elementsEqual(word[..<k]) && after.prefix(n - k).elementsEqual(word[k...]) {
            resetTerminalWord()
            if k > 0 { engine.seed(String(decoding: word[..<k], as: UTF16.self)) }
            return .reseeded
        }
        if settled {
            // Có phím đi vòng đã đổi dòng (vd. ⌫ ở Terminal.app): gõ tiếp từ đang nằm trước con trỏ (nếu thấy trọn).
            resetTerminalWord()
            reseedFromScreen(client, cursor: cursor)
        }
        return .unconfirmed
    }

    /// Nạp từ đang nằm ngay trước con trỏ trên màn hình (chỉ khi thấy trọn: đứng sau ký tự không phải chữ).
    private func reseedFromScreen(_ client: TextClient, cursor: Int) {
        let len = min(cursor, 16)
        guard len > 0, let text = client.text(location: cursor - len, length: len) else { return }
        let word = String(text.reversed().prefix(while: { $0.isLetter }).reversed())
        // Chỉ chữ dựng sẵn (mỗi chữ một code point, như bộ gõ xuất): chữ tổ hợp (tên file dán từ Finder) thì một DEL của shell
        // xoá cả chữ lẫn dấu, đếm DEL theo code point sẽ xoá lố ra ngoài từ.
        guard !word.isEmpty, word.utf16.count < len, word.unicodeScalars.count == word.count else { return }
        if engine.seed(word) { log?("đọc lại từ trên màn hình: \(word.debugDescription)") }
    }

    /// ⌫ ở Google Docs làm từ đổi cả chỗ khác ("tie61nj", ⌫ ra "tiến"): trang tự xoá một ký tự khi thấy phím ấy ở keydown. Chromium, WebKit: các lần sửa tới
    /// trước phím — sửa thành `new` cộng ký tự sắp bị xoá, rồi trả phím lại. Gecko: phím tới trước, ngay lúc lần sửa đầu tiên được gửi — ký tự ấy đã mất;
    /// phím phải bị giữ, trả lại thì trang nhận nó thêm một lần nữa (đo ở Zen, LibreWolf, Firefox: IME Lab 51937145496).
    private func windowBackspace(_ shown: String, _ new: String, _ client: TextClient, _ style: TerminalStyle) -> Bool {
        let left = String(String.UnicodeScalarView(shown.unicodeScalars.dropLast()))
        guard !Self.same(left, new) else { return false }           // chỉ mất đúng ký tự cuối: trang tự làm
        let leads = client.windowEditsLeadKey
        guard emit(leads ? shown : left, leads ? new + String(shown.unicodeScalars.last!) : new, typed: "x", then: "", client, style) else {
            onLine = left
            return false
        }
        return !leads
    }

    /// Đổi `old` (đang nằm cuối dòng lệnh) thành `new` + `suffix`: một lần ghi xuống shell. false (chỉ kiểu `.lastInsert`): ô không cho sửa xa tới đó, chưa gửi gì.
    @discardableResult
    private func emit(_ old: String, _ new: String, typed ch: Character, then suffix: String,
                      _ client: TextClient, _ style: TerminalStyle) -> Bool {
        var oi = old.startIndex, ni = new.startIndex
        while oi < old.endIndex, ni < new.endIndex, old[oi] == new[ni] {
            oi = old.index(after: oi)
            ni = new.index(after: ni)
        }
        // Shell xoá từng code point một (chữ dựng sẵn: mỗi chữ là một code point).
        let deletes = old[oi...].unicodeScalars.count
        let insert = String(new[ni...]) + suffix
        let dels = String(repeating: "\u{7f}", count: deletes)
        switch style {
        case .lastInsert:
            // Chèn lại cả phần cuối của từ mà phím sau còn đổi được, nếu ô còn cho tới đó. (Chuỗi rỗng thì InputMethodKit không chuyển đi.)
            let have = insertHave(client)
            var from = min(oi, Self.insertFrom(old) ?? oi)
            if insert.isEmpty, from == oi, oi > old.startIndex { from = old.index(before: oi) }
            while from < oi, old[from...].utf16.count > have { from = old.index(after: from) }
            let count = old[from...].utf16.count, chunk = String(old[from..<oi]) + insert
            guard count <= have, !chunk.isEmpty else { return false }
            insertChunk = chunk
            insertMoved = false
            client.replaceText(location: have - count, length: count, with: chunk)
            insertOwned = true
        case .window:
            return client.replaceInWindow(deleting: deletes, with: insert)
        case .before:
            guard deletes > 0 else { client.insertText(insert); return true }
            // (Chuỗi rỗng thì InputMethodKit không chuyển đi: chèn lại ký tự đứng ngay trước chỗ sửa.)
            let kept = insert.isEmpty && oi > old.startIndex ? String(old[old.index(before: oi)]) : ""
            guard !(kept + insert).isEmpty else { return false }
            let count = deletes + kept.unicodeScalars.count
            client.replaceText(location: max(0, (client.selectedRange()?.location ?? 0) - count), length: count, with: kept + insert)
        case .steps:
            guard deletes > 0 else { client.insertText(insert); return true }
            for _ in 0..<(insert.isEmpty ? deletes : deletes - 1) { client.replaceText(location: 0, length: 1, with: "\u{1}") }
            if !insert.isEmpty { client.replaceText(location: 0, length: 1, with: insert) }
        case .inline:
            guard deletes > 0 else { client.insertText(insert); return true }
            // Ký tự mồi (bị xoá ngay): phím vừa gõ; khi hết từ thì không dùng dấu cách (fish mở abbreviation).
            let lead = suffix.isEmpty ? ch : (insert.first ?? "x")
            client.insertText(String(lead) + "\u{7f}" + dels + insert)
        case .inlineKeyed:
            client.insertText(keyed(deletes, insert, lead: suffix.isEmpty ? ch : (insert.first ?? "x")))
        case .inlineBare:
            let out = dels + insert
            if !out.isEmpty { client.insertText(out) }
        case .composed:
            kitSend(dels + insert, client)
        case .deferred:
            pending = dels + insert
            pendingClient = client
            pendingSerial &+= 1
            let serial = pendingSerial
            client.setMarkedText("\u{200B}")     // giữ phím lại (Ghostty), không hiện gì
            log?("deferred #\(serial): chờ \(pending!.debugDescription)")
            client.schedule(after: Self.deferDelay) { [weak self, weak client] in
                guard let self, let client else { return }
                self.sendPending(client, serial: serial, attempt: 1)
            }
        }
        return true
    }

    /// Gửi lần sửa đang chờ (ngoài keyDown) rồi kiểm tra: marked text rỗng còn đó nghĩa là ứng dụng đã bỏ chuỗi
    /// (Ghostty bỏ insertText khi không có sự kiện nào đang xử lý) — gửi lại, tối đa 3 lần; sau đó để phím kế tiếp
    /// gửi (`settlePending`). Ứng dụng nhận các lần gọi của bộ gõ theo thứ tự, nên lúc hỏi marked text thì chuỗi
    /// đã được xử lý xong: không bao giờ gửi trùng.
    private func sendPending(_ client: TextClient, serial: Int, attempt: Int) {
        guard let text = pending, pendingSerial == serial, pendingClient === client else { return }
        guard client.lateEditSafe() else {
            // Có phím tắt (⌘V…) / click sau phím này: lần sửa có thể đã lỗi thời. Để phím kế tiếp quyết định (gửi trong
            // keyDown của nó, hoặc bỏ nếu sổ phím báo có phím đi vòng).
            log?("deferred #\(serial): đã có phím tắt / click, để phím kế tiếp quyết định")
            return
        }
        log?("deferred #\(serial): gửi lần \(attempt) (ngoài keyDown)")
        client.insertText(text)
        client.schedule(after: 0.03) { [weak self, weak client] in
            guard let self, let client, self.pendingSerial == serial, self.pending != nil else { return }
            let marked = client.hasMarkedText()
            // Lần hỏi là một lần chờ ứng dụng trả lời (đồng bộ): phím kế tiếp có thể đã được xử lý ngay trong lúc chờ (đã lo
            // lần sửa này, có khi đã hẹn lần sửa mới) — câu trả lời không còn nói về lần sửa này.
            guard self.pendingSerial == serial, self.pending != nil else { return }
            if !marked {
                self.log?("deferred #\(serial): đã tới (mark đã mất)")
                self.clearPending()
            } else if attempt < 3 {
                self.log?("deferred #\(serial): mark còn sau 30ms → gửi lại")
                self.sendPending(client, serial: serial, attempt: attempt + 1)
            } else {
                self.log?("deferred #\(serial): chưa tới sau \(attempt) lần, chờ phím kế tiếp")
            }
        }
    }

    /// Trước phím kế tiếp / khi chốt: lần sửa còn chờ (marked text rỗng vẫn còn) thì gửi ngay — lúc này
    /// Ghostty đang xử lý phím bắt đầu khi còn marked text nên ghi nguyên văn; đã tới rồi thì thôi.
    private func settlePending(_ client: TextClient) {
        guard let text = pending, pendingClient === client else { return }
        let serial = pendingSerial
        let marked = client.hasMarkedText()
        guard pendingSerial == serial, pending != nil else { return }   // phím lồng vào lúc chờ đã lo lần sửa này
        log?("deferred #\(pendingSerial): phím kế tiếp tới, mark \(marked ? "còn → gửi ngay trong keyDown" : "đã mất → coi như đã tới")")
        clearPending()
        if marked { client.insertText(text) }
    }

    private func clearPending() {
        pending = nil
        pendingClient = nil
    }

    /// Terminal: luôn xuất chữ dựng sẵn. Với chữ tổ hợp (chữ gốc + dấu thanh U+0300…), một DEL của fish, bash, zsh
    /// mặc định xoá cả chữ lẫn dấu còn zsh -f chỉ xoá dấu — không có số DEL nào đúng cho mọi shell.
    static func terminalOptions(_ options: EngineOptions) -> EngineOptions {
        var o = options
        if o.charset == .unicodeCombining { o.charset = .unicode }
        return o
    }

    /// Phím ra chữ (không phải ký tự điều khiển — ⏎ ⇥ ⎋ — hay mã phím chức năng U+F700… của AppKit: mũi tên, Home, F1…).
    /// Mũi tên, Home, End, Page Up / Down (AppKit: ký tự phím chức năng).
    private static func movesCaret(_ ch: Character) -> Bool {
        guard let u = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        return (0xF700...0xF703).contains(u.value) || [0xF729, 0xF72B, 0xF72C, 0xF72D].contains(u.value)
    }

    private static func producesText(_ ch: Character) -> Bool {
        ch.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7f && !(0xF700...0xF8FF).contains($0.value) }
    }

    private static func isPrintable(_ ch: Character) -> Bool {
        guard let a = ch.asciiValue else { return false }
        return a >= 0x20 && a != 0x7f
    }

    // MARK: -

    /// Con trỏ có đang nằm ngay sau từ đang gõ không.
    private func inSync(_ sel: (location: Int, length: Int)?) -> Bool {
        guard let sel else { return false }
        return sel.location == anchor + engine.displayed.utf16.count
    }

    /// Gõ trực tiếp, giữa từ: con trỏ ô báo không khớp mốc đầu từ đã đọc, nhưng CHỮ ngay trước con trỏ đúng là từ đang gõ — ô
    /// chỉ đánh số lại vị trí, không chậm và con trỏ không bị dời khỏi từ. Lấy lại mốc đầu từ theo con trỏ.
    /// Ô soạn thảo Slate (ô soạn tin của Discord trong WebKit: Dorion): lúc rỗng nó giữ một ký tự không hiện gì trong trang và
    /// báo con trỏ ở 1; chữ đầu tiên gõ vào thay chỗ ký tự đó, con trỏ vẫn báo 1. Bộ gõ đọc mốc đầu từ là 1, phím sau thấy
    /// con trỏ "chưa nhích" nên cho là ô báo chậm và bỏ từ: từ đầu tiên của mọi tin (và từ gõ lại sau ⌘⌫) ra "d9ẳng" /
    /// "d9a38ng" — nhật ký máy người dùng: cả 8 lần bỏ từ ở Dorion đều ở con trỏ 1. Ô báo chậm thật thì chữ ngay trước con
    /// trỏ chưa phải là từ đang gõ (thiếu chữ vừa gõ), không qua được phép so này.
    /// Không bao giờ làm bộ gõ sửa ở chỗ nó chưa đọc thấy đúng từ đang gõ: lần sửa sau đó thay đúng đoạn chữ vừa so.
    @discardableResult
    private func reanchor(_ sel: (location: Int, length: Int), _ client: TextClient) -> Bool {
        let word = engine.displayed
        let n = word.utf16.count
        guard sel.length == 0, n > 0, sel.location >= n, sel.location != anchor + n,
              let shown = client.text(location: sel.location - n, length: n), Self.same(shown, word) else { return false }
        // Chỉ khi từ đứng trọn ở đó (đầu văn bản, hoặc ngay sau một ký tự không phải chữ) — như `resync` đọc lại từ. Chữ giống từ
        // đang gõ mà dính liền sau một chữ khác thì không chắc là từ này: để các phép kiểm tra cũ quyết định.
        let start = sel.location - n
        if start > 0 {
            guard let before = client.text(location: start - 1, length: 1), before.last?.isLetter != true else { return false }
        }
        log?("gõ trực tiếp: ô đánh số lại vị trí (đầu từ \(anchor) → \(sel.location - n)), từ \(word.debugDescription) vẫn nằm ngay trước con trỏ")
        trace?("gõ trực tiếp: ô đánh số lại vị trí, từ vẫn nằm ngay trước con trỏ")
        anchor = sel.location - n
        passedAt = nil
        return true
    }

    private func backspace(_ client: TextClient, sinceKey: Double = .infinity) -> Bool {
        guard !engine.isEmpty else { return false }
        if marked {
            _ = engine.backspace()
            if preedit.isEmpty {
                // Chữ trước con trỏ đã chốt (phụ âm đầu): ô nhập liệu tự xoá.
                committed = engine.displayed
                if engine.isEmpty { endMarkedWord() }
                return false
            }
            preedit = String(engine.displayed.dropFirst(committed.count))
            client.setMarkedText(preedit)
            if engine.isEmpty { endMarkedWord() }
            return true
        }
        let sel = client.selectedRange()
        guard let sel, inSync(sel) || reanchor(sel, client) else {
            if let sel, !singleEditPerKey, !cursorReliable, !blindReason(sel),
               lostTrack(sel, now: client.currentTime()) != nil || staleInWord(sel, client, sinceKey: sinceKey) == true {
                // Ô chưa báo kịp từ này: ⌫ xoá chữ cuối của nó trong ô, phần còn lại và chữ gõ tiếp thì nợ.
                log?("gõ trực tiếp: ⌫ lúc ô chưa báo kịp (con trỏ \(sel.location)) — các chữ còn lại của từ \(engine.displayed.debugDescription) đi nguyên văn")
                openDebt(engine, at: sel.location, client)
                let word = oweBackspace()
                engine.reset()
                endDirectWord()
                untracked = word > 0
                untrackedLength = word
                untrackedFrom = max(0, sel.location - 1)
                return false
            }
            engine.reset()          // văn bản đã đổi ngoài tầm bộ gõ (vd. Cmd+A): bỏ từ đang gõ
            return false
        }
        passedAt = nil
        if sel.length > 0 { return false }   // chỉ xoá phần gợi ý tự động đang bôi đen sau từ
        let old = engine.displayed
        guard case let .replace(_, new) = engine.backspace(), let last = old.last else {
            // Ứng dụng tự xoá ký tự cuối: ở phím sau con trỏ phải đã lùi (`lostTrack`).
            if !engine.isEmpty { passedAt = sel.location }
            passedWhen = client.currentTime()
            return false
        }
        if singleEditPerKey {
            // Ô chỉ nhận một lần sửa mỗi phím: bộ gõ xoá luôn ký tự cuối trong cùng lần thay và giữ phím ⌫ (để ⌫ đi thẳng sau
            // lần thay thì JetBrains Runtime xoá cả vùng vừa chọn, AWT gốc bỏ luôn phím ⌫).
            if replace(old, new, client, sel: sel) { return true }
            engine.reset()
            if untracked { untrackedLength = old.count - 1 }
            if untracked, untrackedLength <= 0 { untracked = false }
            return false
        }
        // Xoá lùi làm đổi chữ còn lại (kiểu dấu cũ: "hoàn" ⌫ → "hòa"): thay phần đổi nhưng GIỮ ký tự cuối, rồi để chính ứng
        // dụng xoá nó như mọi phím ⌫ — không trả lời "đã xử lý" cho ⌫. Chromium / Electron vẫn chạy ⌫ của nó sau lần thay
        // của bộ gõ (IME Lab: "hoafn⌫" ra "hò").
        let kept = new + String(last)
        if replace(old, kept, client, sel: sel) {
            // (Lần thay vào ô ngay, ⌫ thì có thể còn trên đường: ô còn cho thấy `kept`.)
            passedAt = anchor + kept.utf16.count
            passedWhen = client.currentTime()
            directStates.append(kept)
            return false
        }
        engine.reset()              // không thay được: ứng dụng xoá ký tự cuối, bỏ từ
        if untracked { untrackedLength = old.count - 1 }   // phần còn lại của từ trên màn hình
        if untracked, untrackedLength <= 0 { untracked = false }
        return false
    }

    /// Kết thúc từ đang gạch chân bằng một phím (`combinedCommit`): phím ra chữ thì chốt từ + chữ đó trong một lần `insertText`
    /// và bộ gõ giữ phím (true); không thì chốt từ, gỡ marked text nếu `clear`, rồi cho phím đi (false).
    private func endMarkedWord(with text: String?, _ client: TextClient, clear: Bool) -> Bool {
        let tail = String(engine.finishWord().text.dropFirst(committed.count))
        let hadPreedit = !preedit.isEmpty
        endMarkedWord()
        if let text, !text.isEmpty {
            client.insertText(tail + text)
            return true
        }
        if !tail.isEmpty || hadPreedit { client.insertText(tail) }
        if clear { client.setMarkedText("") }
        return false
    }

    /// Hết từ mà không sửa gì (`singleEditPerKey`, phím không ra chữ): chữ của từ để nguyên như đang hiện.
    private func dropWord() {
        guard !engine.isEmpty else { return }
        if case let .replace(old, new) = engine.finishWord().action {
            log?("hết từ bằng phím không ra chữ: không sửa \(old.debugDescription) → \(new.debugDescription) (ô chỉ nhận một lần sửa mỗi phím)")
        }
        untracked = false
        endMarkedWord()
    }

    /// Hết từ ở ô chỉ nhận một lần sửa mỗi phím (`singleEditPerKey`): lần sửa cuối từ (khôi phục từ không phải tiếng Việt, "thửo"
    /// → "thuở") đi cùng chữ `text` của phím kết thúc từ trong một lần thay — bộ gõ giữ phím (true). Không có gì để sửa thì
    /// phím đi thẳng như thường (false).
    private func breakWord(with text: String?, _ client: TextClient) -> Bool {
        guard !engine.isEmpty else { return false }
        guard let text, !text.isEmpty else { dropWord(); forgetLine(); return false }
        let keys = engine.typedKeys, options = engine.options
        let (word, action) = engine.finishWord()
        defer {
            endMarkedWord()
            typedLine.append(text)
        }
        guard case let .replace(old, new) = action else {
            typedLine.append(word: word, keys: keys, options: options)
            return false
        }
        let done = replace(old, new + text, client)
        if done { typedLine.append(word: new, keys: keys, options: options) } else { forgetLine() }
        untracked = false
        return done
    }

    private func breakWord(_ client: TextClient) {
        guard !engine.isEmpty else { return }
        let keys = engine.typedKeys, options = engine.options
        let (text, action) = engine.finishWord()
        if marked {
            insertMarkedTail(text, client)
        } else if case let .replace(old, new) = action {
            if replace(old, new, client) {
                typedLine.append(word: new, keys: keys, options: options)
                separatorAt = anchor + new.utf16.count
            } else {
                forgetLine()
            }
            untracked = false       // từ đã hết: cờ (bật khi ô chưa có lần thay trước) không kéo sang từ sau
        } else {
            typedLine.append(word: text, keys: keys, options: options)
            separatorAt = anchor + text.utf16.count
        }
        endMarkedWord()
    }

    private func perform(_ action: Action, _ client: TextClient, retry ch: Character?,
                         sel: (location: Int, length: Int)? = nil) -> Bool {
        guard case let .replace(old, new) = action else { return false }
        replaceMismatch = nil
        if replace(old, new, client, typed: ch, sel: sel) { return true }
        if untracked {
            if let ch { oweDirect(ch, base: wordBeforeKey, at: sel?.location, client) }
            engine.reset()          // ô chưa cập nhật (xem `replace`): phím đi nguyên văn
            untrackedLength = 1
            laggyUntil = client.currentTime() + Self.lagEpisode
            return false
        }
        if let seen = replaceMismatch, !cursorReliable, seen.lowercased() != old.lowercased() {
            // Con trỏ đúng chỗ mà chữ ô cho đọc khác hẳn chữ bộ gõ vừa gõ ở đó (không chỉ khác hoa / thường như khi ô tự viết hoa
            // đầu câu): ô đang cho đọc bản chụp cũ, chậm đều vài phím nên vị trí trông vẫn khớp. Đọc lại từ theo nó rồi sửa là
            // sửa vào chữ khác.
            laggyUntil = client.currentTime() + Self.lagEpisode
            return loseTrack("chữ ô cho đọc không phải chữ vừa gõ (con trỏ \(sel?.location ?? -1))", at: sel?.location, client, owes: ch, base: wordBeforeKey)
        }
        // Không khớp với màn hình: đọc lại từ trước con trỏ rồi xử lý phím này tiếp từ đó.
        trace?("gõ trực tiếp: chữ trong ô không khớp từ đang gõ (\(replaceMismatch == nil ? "con trỏ" : "chỉ khác hoa thường")) — đọc lại từ trước con trỏ")
        guard resync(client) else { return loseTrack("ngay trước con trỏ là chữ không nạp lại được", at: sel?.location) }
        guard let ch else { engine.reset(); return false }
        if let a = engine.process(ch), case let .replace(o, n) = a {
            if replace(o, n, client, typed: ch) { return true }
            engine.reset()
        }
        return false
    }

    /// Phím đầu tiên ở một ô gắn bộ gõ muộn (`resumeTypedBeforeAttach`): nhận 1 tới `limit` chữ cái ASCII đứng một mình ngay
    /// trước con trỏ làm phần đầu của từ đang gõ. Không đúng dạng đó thì không làm gì: từ bắt đầu ở con trỏ như mọi lần.
    private func adoptTypedBeforeAttach(_ caret: Int, _ client: TextClient, limit: Int) {
        guard caret > 0 else { return }
        let len = min(caret, limit + 1)
        guard let text = client.text(location: caret - len, length: len) else { return }
        let run = String(text.reversed().prefix(while: { $0.isLetter }).reversed())
        // Phải thấy trọn cụm chữ (đứng sau ký tự không phải chữ cái, hoặc ở đầu văn bản), ngắn, toàn chữ ASCII.
        guard !run.isEmpty, run.count <= limit, run.utf16.count < len || len == caret,
              run.allSatisfy({ $0.isASCII }) else { return }
        if let directOptions { engine.options = directOptions }
        guard engine.seed(run) else {
            engine.reset()
            return
        }
        anchor = caret - run.utf16.count
        trace?("gõ trực tiếp: ô được gắn sau khi đã có chữ gõ vào — gõ tiếp từ \(run.count) chữ cái ngay trước con trỏ")
    }

    private enum Before { case none, word(String), foreign }

    /// Chữ đứng sát trước con trỏ, ở cuối `text` (`whole`: `text` bắt đầu từ đầu ô). `.word`: `engine` đã nạp nó — chữ tiếng Việt viết liền nhiều âm
    /// tiết (#hànội) thì là âm tiết cuối. `.foreign`: một từ viết bằng chữ Latinh không nạp được (dài quá, có chữ ngoài bảng tiếng Việt): gõ tiếp là
    /// gõ thêm vào từ đó, không phải một âm tiết mới. Chữ Hán, chữ Nhật, chữ Thái… viết liền không dấu cách: như không có gì — từ mới bắt đầu ở con trỏ.
    private func wordBefore(_ text: String, whole: Bool) -> Before {
        let run = String(text.reversed().prefix(while: Self.isLatin).reversed())
        guard !run.isEmpty, engine.options.charset != .tcvn3 else { return .none }
        if let word = seedEnd(of: run, complete: run.utf16.count < text.utf16.count || whole) { return .word(word) }
        return Self.vietnameseRun(run) ? .none : .foreign
    }

    /// Nạp `run` để gõ tiếp; chữ tiếng Việt viết liền nhiều âm tiết ("chàobạn") thì nạp âm tiết cuối. Trả về phần đã nạp; nil: không nạp được gì.
    /// `complete`: `run` là trọn cụm chữ, không bị cắt ở đầu.
    private func seedEnd(of run: String, complete: Bool = true) -> String? {
        if complete, engine.seed(run), engine.isSyllable || !Self.vietnameseRun(run) { return run }
        if Self.vietnameseRun(run) {
            var syllable = Substring(run).dropFirst(complete ? 1 : 0)
            while !syllable.isEmpty {
                if engine.seed(String(syllable)), engine.isSyllable { return String(syllable) }
                syllable.removeFirst()
            }
        }
        engine.reset()
        return nil
    }

    private static func isLatin(_ ch: Character) -> Bool {
        ch.isLetter && ch.unicodeScalars.allSatisfy { u in
            u.isASCII || (0xC0...0x24F).contains(u.value) || (0x1E00...0x1EFF).contains(u.value) || (0x300...0x36F).contains(u.value)
        }
    }

    /// Phím `ch` chỉ thêm một chữ vào cuối `old`, dù dấu thanh có dời chỗ theo ("chào" + "b" ra "chaòb"): không phải phím dấu của từ ấy.
    private static func merelyAdds(_ ch: Character, to old: String, giving new: String) -> Bool {
        func split(_ s: String) -> (letters: [String], tones: [Tone]) {
            var tones: [Tone] = []
            let letters = s.map { c -> String in
                guard let d = VTable.decompose[c] else { return String(c) }
                if d.tone != .none { tones.append(d.tone) }
                return "\(d.char)"
            }
            return (letters, tones)
        }
        let a = split(old), b = split(new)
        return b.tones == a.tones && b.letters == a.letters + split(String(ch)).letters
    }

    /// `engine.process`, khi từ đang gõ có thể là một từ vừa được nhận lại (`adopted`). Phím sửa vào nó: đúng là nó. Gõ thêm mà cả hai còn là một âm
    /// tiết: chưa biết. Không còn là một âm tiết: phần gõ thêm là một từ mới — `release` nhận chữ được buông ra (đứng ngay trước từ mới).
    /// Từ nhận lại vốn không phải tiếng Việt thì gõ tiếp nó, nguyên văn.
    private func process(_ ch: Character, release: (String) -> Void) -> Action? {
        guard var word = adopted, engine.displayed == word.shown else {
            adopted = nil
            return engine.process(ch)
        }
        adopted = nil
        func retype(_ keys: String) {
            engine.reset()
            for key in keys { _ = engine.process(key) }
        }
        if word.split {
            retype(word.keys)
            release(word.base)
            return engine.process(ch)
        }
        let old = word.shown
        // (Kể cả khi chỉ có thanh cũ là chưa hợp: "bàn", nghỉ tay, ⌫, "c1" là "bác", không phải "bà" rồi tới "c1".)
        let vietnamese = engine.isSyllable || engine.awaitsTone
        let action = engine.process(ch)
        guard vietnamese, ch.isLetter || ch.isNumber, let action else { return action }
        var adds = true
        if case .replace = action { adds = Self.merelyAdds(ch, to: old, giving: engine.displayed) }
        if engine.isSyllable || engine.awaitsTone {
            if adds {
                word.keys.append(ch)
                word.shown = engine.displayed
                adopted = word
            }
            return action
        }
        // (Phím dấu: sửa vào chính từ ấy, hay bỏ dấu của nó.)
        if !adds, !(engine.typedKeys.map { Self.same(engine.displayed, $0) } ?? false) { return action }
        retype(word.keys)
        if engine.displayed == word.keys {
            if Self.same(old, word.base + word.keys) {
                release(word.base)
                return engine.process(ch)
            }
            // Các chữ gõ thêm đã kéo dấu thanh của từ cũ đi ("hòa" + "ch" là "hoàch"): phím này trả nó về, tách ra ở phím sau.
            _ = engine.process(ch)
            let part = word.keys + String(ch), whole = word.base + part
            if engine.displayed == part, engine.seed(whole) {
                word.keys = part
                word.shown = whole
                word.split = true
                adopted = word
                return .replace(old: old, new: whole)
            }
        }
        // (Không tách được: phần gõ thêm tự nó đã ra chữ khác — để nguyên văn.)
        engine.seed(old)
        return engine.process(ch)
    }

    /// Bỏ trạng thái hiện tại, nạp lại từ đang nằm ngay trước con trỏ (nếu đọc được).
    /// Trả về false khi ngay trước con trỏ là chữ của một từ không phải tiếng Việt mà không nạp lại được (dài quá, có chữ
    /// ngoài bảng tiếng Việt — "responsibilit", "naïv"): gõ tiếp là gõ giữa từ đó, không được bắt đầu âm tiết mới
    /// ("responsibilitié") — nơi gọi cho phần còn lại đi nguyên văn. Chữ tiếng Việt viết liền nhiều âm tiết (#hànội, tên miền)
    /// thì vẫn như trước: âm tiết gõ thêm là từ mới. Không đọc được ô thì coi như không có gì (true).
    @discardableResult
    private func resync(_ client: TextClient) -> Bool {
        engine.reset()
        directStates.removeAll(keepingCapacity: true)
        defer { if !engine.isEmpty { directStates.append(engine.displayed) } }
        // Từ nạp lại (hay từ mới bắt đầu ở phím này) gõ theo cài đặt hiện tại, như mọi từ mới. Không thì từ bắt đầu bằng lần đọc
        // lại này giữ kiểu gõ của từ trước nó — đổi VNI ↔ Telex lúc bộ gõ còn nhớ một từ mà ô đã tự xoá (IME Lab 48036138057:
        // "ddawngr" gõ bằng Telex đi nguyên văn vì từ được gõ theo VNI).
        if let directOptions { engine.options = directOptions }
        guard let sel = client.selectedRange() else { return true }
        anchor = sel.location
        guard sel.location > 0 else { return true }
        let len = min(sel.location, 16)
        guard let text = client.text(location: sel.location - len, length: len) else { return true }
        if let word = resumeKnownWord(in: text) {
            anchor = sel.location - word.utf16.count
            adopted = Adopted(engine.displayed)
            return true
        }
        // TCVN3: chữ có dấu là ký tự Latin-1, nhiều ký tự trong đó không phải "chữ cái" (« ® ¬ …) — vẫn là một phần của từ, không
        // thì "t«i" chỉ thấy "i" và dấu đặt lên nó.
        let tcvn3 = engine.options.charset == .tcvn3
        let run = String(text.reversed().prefix(while: { $0.isLetter || (tcvn3 && !$0.isASCII) }).reversed())
        guard !run.isEmpty else { return true }
        // Chỉ nạp khi thấy trọn từ (đứng sau ký tự không phải chữ, hoặc ở đầu văn bản).
        if run.utf16.count < len || len == sel.location, let word = seedEnd(of: run) {
            adopted = Adopted(word)
            anchor = sel.location - word.utf16.count
            return true
        }
        // TCVN3: chữ có dấu trên màn hình là ký tự Latin-1, không bao giờ nạp lại được — như trước.
        guard engine.options.charset != .tcvn3 else { return true }
        return Self.vietnameseRun(run)
    }

    /// Chữ ngay trước con trỏ (`text`) kết thúc bằng đúng từ gõ gần nhất còn trong sổ, đứng trọn ở đó: gõ tiếp nó từ các phím đã gõ ra nó. (Không
    /// thấy gì trước từ ấy cũng được: chính bộ gõ đã bắt đầu từ ở chỗ đó.) Trả về chữ của từ; nil: không phải — nơi gọi tự đọc từ ấy từ ô.
    private func resumeKnownWord(in text: String) -> String? {
        guard let word = typedLine.takeWord() else { return nil }
        guard let keys = word.keys, word.options == engine.options, text.utf16.count >= word.text.utf16.count,
              text.unicodeScalars.suffix(word.text.unicodeScalars.count).elementsEqual(word.text.unicodeScalars) else {
            forgetLine()
            return nil
        }
        let before = text.unicodeScalars.dropLast(word.text.unicodeScalars.count).last
        guard before.map({ ($0 == typedLine.last && !$0.properties.isAlphabetic) || (!Self.continuesWord(Character($0)) && ($0.isASCII || word.options.charset != .tcvn3)) }) ?? true,
              engine.resume(keys: keys, shown: word.text) else {
            forgetLine()
            return nil
        }
        return word.text
    }

    /// Lý do mất dấu của `lostTrack` là do ô không cho biết con trỏ thật (không phải ô đã đổi chữ / dời con trỏ).
    private func blindReason(_ sel: (location: Int, length: Int)?) -> Bool {
        // Ô không cho biết con trỏ (nil, {0,0}). Ô chậm (WebKit trả lời từ bộ đệm) cũng trông như vậy — cờ chỉ giữ tới khi ô báo
        // con trỏ khác (xem `blindSel`).
        guard !sighted else { return false }
        guard let sel else { return true }
        let expected = anchor + engine.displayed.utf16.count
        return sel.location == 0 && sel.length == 0 && expected > 0
    }

    // MARK: - Ô web: Chromium (Chrome, Electron) và Gecko (Firefox, Zen)

    /// Chuỗi gõ liền trong một ô web của Chromium (Chrome, Electron: VS Code, Zalo, Discord, Slack, Claude…) hay của Gecko
    /// (Firefox, Zen — các khác biệt: `webGuessFree`).
    ///
    /// Chromium trả lời vị trí con trỏ và chữ quanh nó từ một bộ đệm phía trình duyệt; trang chỉ cập nhật bộ đệm sau khi xử lý
    /// xong phím (trang bận thì chậm một hai phím), lần sửa của bộ gõ (insertText kèm vùng thay) không bao giờ vào bộ đệm, và
    /// phím đi thẳng làm bộ đệm tự đoán từ vị trí trang báo lần cuối. Nhưng phím và lần sửa tới trang theo đúng thứ tự (cùng
    /// một hàng đợi) và vùng thay được tính theo văn bản của trang lúc xử lý. Nên bộ gõ tự giữ chữ của cả chuỗi gõ liền (từ
    /// `start`) và sửa theo vị trí của nó; bộ đệm chỉ để nhận ra:
    /// - trạng thái cũ của chính chuỗi (trong vài phím gần nhất): trang chậm — sửa tiếp, không bỏ dấu;
    /// - từ đang gõ nằm nguyên ở chỗ khác: dời vị trí;
    /// - chữ lạ (trang tự xoá / đổi ô bằng JavaScript, dán bằng chuột…): các chữ còn lại của từ đi nguyên văn.
    /// Ngừng gõ quá `webIdleBreak` giây thì chuỗi kết thúc: từ sau đọc lại vị trí từ bộ đệm (trang đã có thời gian báo).
    private struct WebChain {
        /// Con trỏ của trang sau mọi phím / lần sửa bộ gõ biết.
        var caret: Int
        /// Vị trí đầu chuỗi: chữ của chuỗi (`webBefore` + từ đang gõ) nằm từ đây.
        var start: Int
        /// Vị trí của chuỗi được coi là thật chỉ nhờ một câu trả lời đồng bộ của trang (`webTryAnchor`), chưa lần sửa nào dựa vào nó. (`TextClient.webUntold`.)
        var onAnswer = false
        /// Chuỗi được dựng từ chữ có sẵn trong ô, đọc ngay sau khi con trỏ được dời (`webAdopt`).
        var adopted = false
        /// Trong chuỗi có chữ có sẵn đứng trước từ đang gõ: giữa chúng có thể là những thứ không đọc ra được (nhắc tên, biểu tượng), không được viết lại (`webFiller`).
        var reread = false
        /// Chuỗi bắt đầu ngay sau ⌘B, ⌘I… (`webFormatted`).
        var placed = false
        /// Mốc `evidenceFrom` trước đó, khi mốc ấy vừa phải dời vì một cú click tới muộn giữa mấy phím đi thô.
        var evidenceBefore: Int?
        /// Phím đầu của chuỗi sửa vào từ nhận lại ấy, mà không gì cho biết từ ấy còn ở đó: phím đi nguyên văn, trang báo rồi mới sửa. Trang đã tự
        /// xoá ô thì lần sửa rơi ra ngoài chữ của nó và mất luôn phím vừa gõ ("w" đầu tin nhắn mới — VS Code, IME Lab 51282487918).
        var rawFirst = false
        /// Con trỏ vừa được thấy dời tới đây từ chỗ khác (bấm chuột, mũi tên): trang vừa báo về chính chữ này, nó chưa tự xoá trắng ô.
        var visited = false
        /// Chromium: chuỗi bắt đầu vì trang vừa báo một trạng thái bộ gõ không ngờ tới — trạng thái đầu chuỗi là một lần báo, không phải chữ trình duyệt đoán (`webMatch`).
        var told = false
        /// Đang nghi đã sang ô khác (`webDoubt`), phím đầu ở đó đã đi nguyên văn: một chữ khớp chưa nói lên gì khi trang chưa xử lý hết các phím.
        var doubted = false
        /// … and the page has answered since, having handled every key: what it showed did not settle it.
        var heard = false
        /// Chuỗi bắt đầu ngay sau một từ có sẵn, lúc chưa chắc con trỏ thật đứng ở đó: chắc rồi thì ghép lại (`webJoinBefore`).
        var joins = false
        /// Số đơn vị ở đầu chuỗi đã bỏ bớt cho gọn (`trimWebChain`).
        var trimmed = 0
        /// Chữ của chuỗi mà con trỏ đã lùi qua, đang đứng ngay sau nó (`webMoveInside`).
        var right = ""
        /// Con trỏ của chuỗi lúc bấm → ở cuối dòng của một ô chưa từng hiện chữ: ô ấy là terminal thì phím đó có thể vừa nhận một gợi ý, chữ trước chỗ này không
        /// còn chắc là gì — không gõ tiếp vào nó. (⌫, ← lùi qua thì chỗ ấy lùi theo: `webAtWall`.)
        var wall: Int?
        /// Chuỗi bắt đầu ở đầu ô: ô có gì thì đều là chữ của chuỗi.
        var fromTop: Bool { start == trimmed }
        /// Đã có bằng chứng vị trí là thật (trang đã báo lại, hoặc đã sửa một lần): lần sửa đầu của chuỗi chưa có bằng chứng
        /// chờ trang báo (`deferWebEdit`) — bộ đệm có thể chỉ là lần đoán của Chromium từ một vị trí cũ (ô được trang tự focus).
        var proven: Bool
        /// Vị trí đầu chuỗi đọc từ bộ đệm lúc trang có thể chưa báo hết các phím trước (⏎, mũi tên, ⌫ ngay trước đó): bộ đệm cho
        /// thấy trạng thái "cũ" của chuỗi thì có thể chỉ là trùng hợp — lần sửa đầu chỉ làm khi bộ đệm khớp đúng chữ đang gõ.
        var trusted = true
        /// Chuỗi chưa xác minh: ký tự người dùng vừa gõ ngay trước đầu chuỗi (⏎ → "\n", ⇥ → "\t"); bộ đệm cho thấy đúng ký tự đó
        /// trước đầu chuỗi (hay đầu chuỗi là đầu ô) mới là bằng chứng vị trí. nil: không biết — chỉ ngừng tay lâu mới tin.
        var expectBefore: Character?
        /// Lúc chuỗi bắt đầu, không còn phím gõ nào trước đó mà trang chưa báo (đã ngừng gõ lâu, hay chuỗi trước kết thúc lúc bộ
        /// đệm đã theo kịp nó — `webLeft`). Thứ duy nhất bộ đệm có thể chưa có là tác dụng của phím / click ngay trước chuỗi.
        /// Khi đó bộ đệm đổi khác đi chỉ có thể do trang báo việc xảy ra SAU đó: dùng làm bằng chứng vị trí được (`webEvident`).
        /// Trang đang chậm (còn phím cũ chưa báo) thì không: bộ đệm còn "phát lại" các phím cũ, trông y như chữ đang gõ.
        var clean = false
        /// Số đơn vị UTF-16 của chuỗi (tính từ `start`) đã có lúc gần nhất con trỏ có thể bị dời mà bộ gõ không biết (đầu chuỗi:
        /// 0; click / phím tắt bộ gõ không thấy giữa chuỗi: độ dài chuỗi lúc đó). Chỉ chữ gõ SAU mốc này mới là bằng chứng vị
        /// trí, và phải thấy từ hai ký tự trở lên (một ký tự có thể chỉ là Chromium tự đoán trên bộ đệm cũ).
        var evidenceFrom = 0
        /// Đã thấy trang đổi hoa thường chữ của chuỗi này (`webRecased`): lần sửa thì xem chữ đang ở đó để viết theo (`webInPageCase`).
        var recased = false
        /// … và mọi chữ trang có đều là chữ hoa, từ hai chữ gõ thường trở lên (`webCaseNoted`).
        var capitals = false
        /// Chữ đứng ngay sau mốc ấy lúc đó: chữ gõ vào mà trùng với nó thì thấy nó ở đó chưa nói lên gì — có thể chính là chữ cũ, và con trỏ
        /// vừa được click ra sau nó. (Chữ cũ còn nguyên ngay sau con trỏ thì không phải.)
        var follows = ""
        /// Gecko: lúc chuỗi bắt đầu, ngay trước đầu chuỗi là ký tự giữ chỗ không bề rộng (U+FEFF) của một trình soạn đang RỖNG
        /// kiểu Slate (ô soạn tin Discord): chữ cái đầu gõ vào sẽ THAY ký tự đó, con trỏ vẫn báo ở chỗ cũ — chuỗi thật ra bắt
        /// đầu sớm hơn một ký tự. Không biết điều này thì lần sửa ở phím thứ hai rơi ra sau chữ cái đầu ("d9" ra "dđ" — IME
        /// Lab, Zen / Firefox / LibreWolf với Slate thật: 20 / 36 hàng). Chromium thì rào đồng bộ đã sửa vị trí (`webTryAnchor`).
        /// Đặt ở `startWebWord`.
        var hole = false
        /// Lúc chuỗi bắt đầu, và phím đầu của nó (đặt ở `startWebWord`).
        var since = -Double.infinity
        var firstKey = 0
        /// Đã có lần sửa nào gửi theo vị trí (`webReplace`).
        var edited = false
        /// Chromium: ngay trước chuỗi có chừng ấy ký tự vô hình của trang (`webFiller`), lúc chỗ của nó được xác nhận. Trang bỏ chúng đi thì cả chuỗi lùi lại chừng ấy.
        var filler = 0
        /// … và chúng là chỗ trang đặt sẵn cho chữ sắp gõ (`webPlaceholder`).
        var fillerIsPlace = false
    }

    /// Các phím của chuỗi tới dồn cục từ đầu tới giờ (máy khựng rồi giao phím cùng lúc — không tay người nào gõ nhanh cỡ này), và chưa có
    /// bằng chứng vị trí nào: trang chưa kịp báo gì. Đầu chuỗi đọc sau một lúc nghỉ tay thường là thật, nhưng trang mà tự xoá ô bằng script
    /// (ô chat vừa gửi tin) thì Chromium không bao giờ báo — thay theo vị trí cũ ấy là lần thay rơi ra ngoài ô và mất ("đẳng" ra "dang": IME
    /// Lab 50994751360). Lúc đó phím dấu đi nguyên văn; vài mili giây nữa trang báo là cả từ được sửa lại. (Ô có thể là terminal vẽ trong
    /// trang thì không: phím vừa giữ đã được nó in rồi, và sổ dòng lệnh — `webLine` — lo việc sửa.)
    private func webBursting(_ client: TextClient) -> Bool {
        guard !webGuessFree, webLine == nil, let chain = web, !chain.proven else { return false }
        return client.currentTime() - chain.since < Double(webKeyCount - chain.firstKey + 1) * 0.008
    }

    private enum WebRead { case current, lag, moved(Int), foreign }

    /// Chữ của chuỗi trước từ đang gõ (từ `web.start`).
    private var webBefore = ""
    private struct WebState {
        /// Số thứ tự (tăng dần suốt phiên).
        let serial: Int
        var text: String
        /// Phím tạo ra trạng thái này (`webKeyCount` lúc đó): một phím có thể tạo nhiều trạng thái (sửa + phím kết thúc từ…).
        var key = 0
        /// Chữ của chuỗi đứng SAU con trỏ lúc đó (`WebChain.right`).
        var right = ""
        /// Con trỏ đang ở giữa chừng một lần sửa (`webPushBothWays`): sau nó còn chữ.
        var passing = false
    }
    /// Số phím ô web đã xử lý.
    private var webKeyCount = 0
    /// Ký tự phím kết thúc chuỗi vừa gõ (⏎ / ⇥): chuỗi sau bắt đầu ngay sau nó (xem `WebChain.expectBefore`).
    private var webNextExpect: Character?
    /// Phím trước của chuỗi là ⌫.
    private var webLastWasBackspace = false { didSet { webBackspaces = webLastWasBackspace ? webBackspaces + 1 : 0 } }
    /// Mấy phím ⌫ liền nhau vừa rồi.
    private var webBackspaces = 0
    /// Chữ có sẵn ngay sau con trỏ (đọc lúc bộ đệm khớp đúng chuỗi, hay lúc bắt đầu chuỗi): gõ chèn trước nó thì chữ sau con trỏ
    /// trong bộ đệm cũ trùng phần chuỗi chưa báo không phải dấu hiệu click lùi.
    private var webSuffix = ""


    private func webNoteSuffix(_ client: TextClient, at location: Int) {
        let mark = turn
        var suffix = client.text(location: location, length: 16) ?? ""
        if suffix.isEmpty, let t = client.text(location: location, length: 1) { suffix = t }
        if turn == mark { webSuffix = suffix }
    }
    /// Tăng ở mỗi phím và mỗi lần chốt / bỏ từ. Trong lúc ứng dụng trả lời một câu hỏi, một phím có thể được xử lý TRỌN VẸN (vòng lặp lồng nhau
    /// của InputMethodKit — GTVInput: `ClientAdapter.keySerial`). Việc hẹn giờ nào đọc ô rồi mới sửa thì xem lại số này sau lần đọc cuối: đổi
    /// rồi là phím ấy đã quyết định thay — làm tiếp là sửa hai lượt.
    private var turn = 0
    /// Gecko, việc hẹn giờ đang chạy: vùng chọn đã đọc sẵn cho `webReplace`, để từ lúc quyết định tới lúc gửi không hỏi gì nữa.
    private var webSelectionRead: (location: Int, length: Int)?
    private var webSelectionTurn: Int?
    private var webLeadRead: (at: Int, text: String?)?
    /// Trạng thái mới nhất của chuỗi lúc sổ phím báo click / phím tắt bộ gõ không thấy: bộ đệm cho thấy trạng thái đó hay cũ hơn
    /// thì trang chưa báo gì sau click (trang chậm) — không dùng làm bằng chứng vị trí.
    private var webGapSerial: Int?
    /// Chữ của chuỗi (từ `web.start` tới con trỏ) sau mỗi phím / lần sửa, cũ trước mới sau.
    private var webHistory: [WebState] = []
    private var webStateCount = 0
    /// Trạng thái lúc chuỗi bắt đầu.
    private var webTopSerial = 0
    /// Trạng thái cũ nhất bộ đệm còn có thể cho thấy: trang báo theo đúng thứ tự xử lý, nên đã thấy trang báo một trạng thái
    /// thì bộ đệm không quay về trạng thái trước nó nữa — quay về là trang đã tự đổi chữ (Notion "->" → "→"…), không phải chậm.
    private var webSeen = 0
    /// Chữ các lần chèn không vùng thay gần đây trang nhận (phím đi thẳng, `insertText` của bộ gõ), cũ trước mới sau. Chromium
    /// đoán bộ đệm bằng cách chèn chữ đó vào vị trí trang báo lần cuối — các lần chưa báo chồng lên nhau ngay sau con trỏ.
    private var webInserts: [String] = []
    /// Phím của lần chèn gần nhất (`webKeyCount`).
    private var webInsertKey = 0
    private var webLastInsert: String? { webGuessFree ? nil : webInserts.last }
    /// Bộ đệm phải cho thấy bấy nhiêu đơn vị của chuỗi (gõ sau mốc) mới chắc là trang đã báo: Chromium tự đoán được một ký tự.
    private var webProofUnits: Int { webGuessFree ? 1 : 2 }

    private func webNoteInsert(_ text: String) {
        webInserts.append(text)
        webInsertKey = webKeyCount
        if webInserts.count > 16 { webInserts.removeFirst(webInserts.count - 16) }
    }
    /// Lúc phím gần nhất ở ô web được xử lý xong (chưa có phím nào: như đã lâu không gõ).
    private var webLastKeyAt = -Double.infinity
    /// Lúc phím sắp xử lý được BẤM (đồng hồ của `TextClient.currentTime()`); nil: không biết — coi như vừa bấm. Đặt trước mỗi `handle`.
    public var keyPressedAt: Double?
    /// Người gõ đã nghỉ tay quá `webIdleBreak` sau phím trước: trang đã có thời gian báo hết, bộ đệm là thật. Ở một phím thì tính tới lúc
    /// nó được BẤM, không phải lúc bộ gõ nhận nó — trình duyệt nghẽn cả giây (trang nặng, máy bận) thì phím gõ liền tay tới muộn cả
    /// giây, mà các báo cáo của trang còn đang trên đường: tin bộ đệm lúc đó là dựng chuỗi ở con trỏ cũ ("ư đôi" ra "ưđôi d").
    private func webRested(_ client: TextClient) -> Bool {
        // Đã gõ chữ vào mà ô vẫn chưa từng cho thấy gì: nghỉ bao lâu thì bộ đệm cũng không nói thêm được gì (terminal vẽ trong trang) — chỉ bộ gõ
        // biết trước con trỏ đang có gì.
        if webSilentField(client) { return false }
        let now = client.currentTime()
        let at = webInKey ? min(keyPressedAt ?? now, now) : now
        return at - webLastKeyAt > Self.webIdleBreak && !(client.webTellsLate && webStillBehind(client))
    }
    /// Gecko: bộ đệm đang ở một trạng thái CŨ của chuỗi mà trang chưa đi qua. Gecko không tự đoán chữ và báo theo thứ tự, nên nghỉ tay bao lâu thì đó vẫn là
    /// trang chậm (người rà độc lập, 2026-12-23: Firefox xử lý mỗi phím 150 ms, "sex⌫⌫", nghỉ một giây, "thaays" ra "táy ay").
    /// Chromium: chỉ ở ô báo chậm từng phím (`TextClient.webTellsLate`), và khi ô không cho thấy phần chữ sau con trỏ — có nó thì người dùng vừa bấm chuột lùi về. ("xin chao" trong khung chat của ứng dụng Claude, nghỉ một giây, ⌫, "o2": bộ đệm
    /// còn thiếu chữ cuối, dựng lại từ nó thì ra "xin chòo" — IME Lab, 02/01/2027.)
    private func webStillBehind(_ client: TextClient) -> Bool {
        guard webGuessFree || client.webTellsLate, let chain = web, let sel = client.selectedRange(), sel.length == 0 else { return false }
        if !webGuessFree { return webOneBehind(client) }
        // (Gõ "sex", ⌫⌫⌫: bộ đệm đúng như lúc này cũng có thể là lúc CHƯA gõ gì.)
        guard sel.location != chain.caret else { return webSeenBefore }
        return webCacheIsOlder(client, sel.location, chain: chain, model: webHistory.last?.text ?? webBefore)
    }
    /// `TextClient.webTellsLate`: chuỗi mới có đúng một chữ, gõ ngay sau khi trang tự đổi chữ trong ô (⏎ gửi tin rồi trang xoá ô, ⌘⌫, ⌥⌫, ⌘A): tới phím ấy trang mới báo ra ô như lúc TRƯỚC nó, nên chữ ấy nằm ngay chỗ con trỏ vừa được báo (hay thay cả
    /// vùng đang chọn). Không biết điều đó thì từ đầu của tin kế tiếp nằm nguyên "d9" tới chữ thứ tư, Telex thì ra hẳn "ddẳng" (mô phỏng, 02/01/2027). nil: không chắc.
    private func webToldBefore(_ client: TextClient, _ chain: WebChain, _ sel: (location: Int, length: Int)) -> Int? {
        let page = webShadow ?? webPending?.old ?? engine.displayed, mark = turn
        guard client.webSettledAll, webBefore.isEmpty, page.utf16.count == 1, chain.caret == chain.start + 1, sel.length > 0 || sel.location != chain.start else { return nil }
        // (Chữ ấy đã được báo, hay trình duyệt vừa đoán nó vào, thì nó đứng ngay trước con trỏ. Trang tự viết hoa nó cũng vậy.)
        if sel.location > 0 { guard let before = client.text(location: sel.location - 1, length: 1), turn == mark, before.lowercased() != page.lowercased() else { return nil } }
        return sel.location
    }
    /// … và khi chuỗi đã có chỗ của nó từ trước: trang tự xoá trắng ô mà không báo (bấm nút Gửi), tới phím vừa rồi mới báo ra ô như lúc TRƯỚC phím ấy, trống trơn. Chuỗi cũ không còn ở đó, chữ vừa gõ thì nằm ngay đầu ô. (Ô thường thì trang báo luôn cả
    /// chữ ấy: `webReclaim`. Chữ trình duyệt đoán thì luôn đẩy con trỏ quá chỗ được báo lần cuối, nên con trỏ ở 0 chắc chắn là một lần báo.)
    private func webNoticeLate(_ client: TextClient, dropped: Bool) {
        let mark = turn, was = webLateSeen, sel = client.selectedRange()
        webLateSeen = sel?.location
        guard !dropped, turn == mark, let sel, sel.location == 0, sel.length == 0, let was, was > 0, let chain = web, webPending == nil, webShadow == nil,
              let letter = webTyped.last, let newest = webHistory.last, newest.key == webKeyCount, newest.text.last == letter, chain.start > 0 || newest.text.count > 1 else { return }
        // (Ngay trước phím vừa rồi chuỗi vốn trống trơn: trang chỉ chậm đúng một phím như mọi khi. Xa hơn thế thì không: tin vừa gửi có khi chỉ là "ok".)
        if chain.start == 0, webHistory.reversed().prefix(while: { $0.key >= webKeyCount - 1 }).contains(where: { $0.text.isEmpty }) { return }
        log?("ô web: trang báo chậm một phím đã tự xoá trắng ô — \(String(letter).debugDescription) vừa gõ nằm ở đầu ô, chuỗi bắt đầu lại ở đó")
        trace?("ô web: trang báo chậm một phím tự xoá trắng ô: chuỗi bắt đầu lại từ chữ vừa gõ")
        client.webFieldWasCleared()
        webTyped = String(letter)
        webChainFrom(client, raw: String(letter), endingAt: 1)
        if web != nil { (web!.proven, web!.trusted, web!.clean) = (true, true, true) }
    }
    /// Con trỏ của bộ đệm ở đầu phím trước.
    private var webLateSeen: Int?
    /// `TextClient.webTellsLate`: bộ đệm là đúng trạng thái của chuỗi TRƯỚC phím cuối — không phải một trạng thái cũ hơn nữa: gửi tin bằng nút bấm rồi trang xoá trắng ô cũng đưa nó về lúc chưa gõ gì.
    private func webOneBehind(_ client: TextClient) -> Bool {
        guard client.webTellsLate, let chain = web, let newest = webHistory.last, let before = webHistory.last(where: { $0.key < newest.key && $0.text != newest.text }) else { return false }
        let mark = turn, n = before.text.utf16.count
        guard let sel = client.selectedRange(), sel.length == 0, sel.location == chain.start + n, n == 0 || webText(client, chain.start, n) == before.text, turn == mark else { return false }
        // (Phần chữ đã gõ còn đứng sau con trỏ: nó vừa được dời về đó, trang không chậm gì cả.)
        return n >= newest.text.utf16.count || !webShowsRest(client, sel.location, m: n, model: newest.text) && turn == mark
    }
    /// Gecko: chuỗi đã có chữ (kể cả đã ⌫ hết) mà ô chưa từng cho thấy chữ nào (`TextClient.webNeverShown`).
    private func webSilentField(_ client: TextClient) -> Bool {
        guard webGuessFree, web != nil, webHistory.contains(where: { !$0.text.isEmpty }) else { return false }
        return client.webNeverShown
    }
    /// Chuỗi trước vừa kết thúc bằng một phím bộ gõ không biết tác dụng (⌥⌫, ⌘⌫, mũi tên, ⏎, phím tắt…) đúng lúc bộ đệm đã theo
    /// kịp nó: con trỏ của bộ đệm lúc đó. Bộ đệm sau đó báo con trỏ ở chỗ khác thì trang đã báo tác dụng của phím ấy — đầu
    /// chuỗi kế tiếp đọc từ bộ đệm là thật. nil: không có / bộ đệm lúc đó còn chậm.
    /// `pending`: mọi vị trí con trỏ bộ đệm còn có thể cho thấy trong lúc trang báo nốt phần cuối của chuỗi đó (bộ đệm lúc ấy
    /// có thể đang chậm vài phím / lần sửa — kể cả lần sửa bộ gõ gửi ngay lúc kết thúc chuỗi); `final`: con trỏ của chuỗi khi
    /// trang đã báo hết chuỗi mà chưa báo tác dụng của phím kết thúc.
    /// `several`: từ trạng thái đó đã có hơn một phím không biết tác dụng (⌘⌫ bấm mấy lần liền, nhiều phím tắt): bộ đệm đổi khác
    /// chỉ cho biết ít nhất một phím đã được báo — đầu chuỗi sau chưa đáng tin, nhưng vẫn chắc không còn phím GÕ nào chưa báo.
    private var webLeft: (pending: Set<Int>, final: Int, several: Bool)?
    /// Lúc ấy ô đang có chữ bôi đen. Gecko không đoán gì: vùng ấy nay đã hết thì trang đã báo tác dụng của phím kết thúc (⌘A rồi ⌫).
    private var webLeftChosen = false
    /// Gecko: vùng chọn trong bộ đệm lúc một phím bộ gõ không biết tác dụng được bấm, và phím ấy là phím thứ mấy. Ngay sau nó mà bộ đệm lại có một vùng bôi đen trước đó không có thì phím
    /// ấy là ⌘A (hay ⇧ mũi tên), trang đã xử lý xong nó và báo về — cả cú bấm chuột đưa người dùng vào ô, vốn xảy ra trước.
    private var webOtherSel: (key: Int, location: Int, length: Int)?
    /// Gecko: phím gần nhất mà bộ gõ không biết tác dụng, và con trỏ trình duyệt đang báo lúc nó được bấm. Hai phím như thế liền nhau (⌘A, ⌘V) mà con trỏ chưa đổi thì lần báo kế tiếp có thể là của phím trước.
    private var webUnseen: (key: Int, location: Int, length: Int)?
    private func webNoteUnseen(_ client: TextClient) { webUnseen = webGuessFree ? client.selectedRange().map { (webKeyCount, $0.location, $0.length) } : nil }
    private func webChosenSince(_ sel: (location: Int, length: Int)) -> Bool {
        guard webGuessFree, sel.length > 0, let old = webOtherSel, old.key == webKeyCount - 1 else { return false }
        return old.location != sel.location || old.length != sel.length
    }
    /// Bộ đệm còn cho thấy một trạng thái cũ hơn chừng này phím thì là chữ lạ, không phải trang chậm. Rộng tay: máy hay trang quá tải thì
    /// phím dồn lại cả một hai giây, mà coi trạng thái cũ là chữ lạ thì chuỗi được dựng lại ở con trỏ CŨ — chữ gõ sau chui vào giữa chữ
    /// trước (tới 1.15.6 giới hạn là 8 phím). Vừa có click / phím tắt bộ gõ không thấy thì con trỏ cũ có thể là chỗ click: chỉ 8 phím.
    private var webLagLimit: Int { webGapSerial == nil ? webLagKeys : min(8, webLagKeys) }
    /// (Bài thử đặt lại 8 để dựng đúng những gì các bản tới 1.15.6 làm.)
    var webLagKeys = 40
    private static let webIdleBreak = 1.0
    /// Chữ giữ lại trước từ đang gõ (bộ đệm của Chromium chỉ có chừng ±100 ký tự quanh con trỏ).
    private static let webWindow = 48

    /// Các phím gõ liền tay ngay trước lúc bộ gõ được gắn lại, và lúc gõ phím cuối. Trang đang chuyển focus giữa một từ (Google Sheets mở ô soạn ở phím chữ đầu tiên) thì có phím tới đúng lúc
    /// trình duyệt không có con trỏ nào: nó đi thô. Gắn lại rồi mà ngay trước con trỏ đúng là chúng thì vẫn là từ ấy. ("d9ẳng" — gõ 40 ms một phím, 30/12/2026.)
    private var webKeysBefore: (typed: String, at: Double)?
    private static let webKeysLast = 0.4
    private func webCarryOver(_ client: TextClient, at location: Int) -> Bool {
        guard let before = webKeysBefore else { return false }
        webKeysBefore = nil
        guard client.currentTime() - before.at < Self.webKeysLast else { return false }
        let word = webSplit(before.typed).1, n = word.utf16.count, mark = turn
        guard n >= 2, location >= n, retyped(word) != word, client.text(location: location - n, length: n) == word, turn == mark else { return false }
        let front = location == n ? nil : client.text(location: location - n - 1, length: 1)?.last
        guard turn == mark, front.map({ !Self.continuesWord($0) }) ?? true else { return false }
        log?("ô web: vừa gắn lại giữa từ — \(word.debugDescription) trước con trỏ là các phím vừa gõ, gõ tiếp nó")
        trace?("ô web: vừa được gắn lại giữa một từ, gõ tiếp từ ấy")
        webChainFrom(client, raw: word, endingAt: location)
        return true
    }
    private func resetWeb() {
        web = nil
        webTwice = nil
        webBackCheck = nil
        webOtherSel = nil
        if !webTyped.isEmpty { webKeysBefore = ((webKeysBefore.map { webLastKeyAt - $0.at < Self.webKeysLast ? $0.typed : "" } ?? "") + webTyped, webLastKeyAt) }      // (gắn lại hai lần giữa hai phím cũng có)
        if !webKeepsFull { webFull = nil }
        webFresh = true
        webMovedTo = nil
        webCaughtUp = -1
        if let place = webPlace { webPlaceBefore = place }
        webPlace = nil
        (webTyped, webTypedWhole) = ("", true)
        webUnknownCaret = nil
        webEnded = nil
        webGapSerial = nil
        webBefore = ""
        webHistory = []
        webInserts = []
        webResumeArmed = false
        webPending = nil
        webPendingHeld = false
        webPendingClient = nil
        webShadow = nil
        webLine = nil
        webOwed = nil
        webWitness = nil
        webLeft = nil
        webSerial &+= 1
        webSettle = nil
        webSettleSerial &+= 1
        webCheck = nil
        webTopLeft = nil
        (webBackAsk, webBackEdit, webBlock) = (nil, nil, nil)
        webComposedKey = -9
    }

    private func webRecord() {
        webPush(webBefore + engine.displayed)
        web?.caret = anchor + engine.displayed.utf16.count
    }

    private func webPush(_ text: String) {
        webStateCount += 1
        webHistory.append(WebState(serial: webStateCount, text: text, key: webKeyCount, right: web?.right ?? ""))
        // Đếm theo PHÍM: một lần sửa đúng cả hai khả năng (`webReplace`) để lại cả chục trạng thái, đếm theo số trạng thái thì trang chậm hơn chục phím là chỗ
        // nó đang ở đã bị quên — trông như chữ lạ, bộ gõ đọc lại từ ở con trỏ cũ và chữ sau rơi vào giữa câu trước.
        let old = webHistory.count - 64
        guard old > 0 else { return }
        let gone = webHistory[..<old].prefix { $0.key < webKeyCount - 64 }.count
        webHistory.removeFirst(max(gone, webHistory.count - 1024))
    }

    /// Lịch sử mới chỉ có `text` — trạng thái bộ đệm vừa cho thấy.
    private func webSetHistory(_ text: String) {
        webGapSerial = nil
        webWitness = nil
        webHistory = []
        webPush(text)
        webSeen = webStateCount
    }

    /// Con trỏ vừa tới `location` bằng cách khác với gõ liền (mũi tên, click, Home / End, dán, ô vừa được focus), và ngay trước nó là chữ của một từ:
    /// chuỗi mới có sẵn phần chữ ấy, và từ đang gõ là chính từ đó. `trusted`: chỗ con trỏ là chỗ trang đã báo sau khi nó được dời — sửa được ngay.
    /// Chưa chắc (trang chậm: bộ đệm có thể còn là chữ người dùng vừa xoá) thì chỉ xét phím `ch` nào sửa vào từ ấy, và lần sửa chờ tới khi hỏi được trang
    /// (`flushWebPending`); phím khác bắt đầu từ mới như thường. false: không có gì để gõ tiếp.
    /// `asks`: chỗ ấy đọc được mà chưa chắc còn đúng; `ch` chỉ thêm chữ thì lần sửa sau nó chờ trang trả lời.
    /// `vouched`: con trỏ trên màn hình đứng đúng chỗ đã thấy lần trước — không thì phím sửa vào từ ấy đi nguyên văn trước (`WebChain.rawFirst`).
    private func webAdopt(_ client: TextClient, at location: Int, _ ch: Character, trusted: Bool, clean: Bool, asks: Bool = false,
                          vouched: Bool = true) -> Bool {
        guard location > 0, client.webHoldsText, webGuessFree || webBacks != .empties, client.selectedRange()?.length == 0 else { return false }     // (ô bị trang làm trống lặng lẽ: chữ trong bộ đệm là chữ cũ)
        // Gecko, trang đang báo chậm: chưa biết con trỏ đã thật sự tới đây chưa. Phím dấu hiện nguyên văn, trang cho thấy nó nằm đúng sau từ ấy thì mới sửa.
        let late = webGuessFree && !trusted && !webLive
        let len = min(location, Self.webWindow)
        guard let shown = client.text(location: location - len, length: len), shown.utf16.count == len,
              let last = shown.last, Self.isLatin(last) else { return false }
        if let ended = webEnded, ended.caret == location, !Array(shown.utf16).suffix(ended.tail.count).elementsEqual(ended.tail.suffix(len)) { return false }
        // (Cửa sổ không bắt đầu ở đầu ô: ký tự đầu có thể bị cắt giữa một cặp UTF-16 / một cụm.)
        var text = len < location ? String(shown.dropFirst()) : shown
        let word: String
        switch wordBefore(text, whole: len == location) {
        case .none: return false
        case let .word(w):
            word = w
            guard trusted || edits(ch) else {
                engine.reset()
                webDoubted = true               // (chắc chỗ con trỏ rồi mà từ đang gõ vẫn đứng sát nó thì ghép lại: `webJoinBefore`)
                return false
            }
        case .foreign:
            guard trusted else { return false }
            log?("ô web: con trỏ đang ở cuối / giữa một từ không phải tiếng Việt — gõ tiếp nó nguyên văn")
            untracked = true
            return true
        }
        // (Ký tự vô hình của trang ở đầu ô không phải chữ của chuỗi: trang bỏ nó đi lúc nào không báo — `webFiller`.)
        let hidden = webGuessFree ? 0 : text.utf16.prefix { Self.webFillers.contains($0) }.count
        if hidden > 0 { text = String(decoding: Array(text.utf16).dropFirst(hidden), as: UTF16.self) }
        let start = location - text.utf16.count
        let changes = asks && edits(ch), blind = (changes && !vouched) || late
        let known = trusted && (!asks || changes) && !blind
        web = WebChain(caret: location, start: start, proven: known, trusted: known || (trusted && !webSettles && !blind), clean: clean || trusted)
        web?.adopted = true
        web?.rawFirst = blind
        web?.evidenceFrom = text.utf16.count
        web?.filler = hidden
        web?.reread = text.count > word.count
        webNextExpect = nil
        anchor = location - word.utf16.count
        webBefore = String(text.dropLast(word.count))
        webSetHistory(text)
        webNoteSuffix(client, at: location)
        web?.follows = webSuffix
        adopted = Adopted(word)
        webDebtAdopted(word)
        log?("ô web: gõ tiếp từ \(word.debugDescription) đang nằm ngay trước con trỏ\(trusted ? "" : " (trang có thể chưa báo kịp)")")
        trace?("ô web: gõ tiếp từ \(word.count) chữ cái đang nằm ngay trước con trỏ\(trusted ? "" : " (trang có thể chưa báo kịp)")")
        return true
    }

    /// Từ có sẵn trước con trỏ đã nhận ra được, nhưng lúc chữ cái đầu tới chưa chắc con trỏ thật đứng ở đó (click giữa câu rồi ⌫).
    private var webDoubted = false
    /// Giờ trang đã trả lời: chuỗi nằm đúng ngay sau từ ấy, nên các chữ vừa gõ là phần cuối của nó — "tôi bàn rồi", click sau "bàn", ⌫, "o1" là "báo". Ghép lại
    /// mà không còn là một âm tiết thì các chữ ấy là một từ mới, như đang có. `page`: từ đang gõ, đúng như trang đang có (nguyên các phím của nó). Trả về cả từ đã
    /// ghép, như trang đang có; nil: không ghép.
    /// `held`: phím dấu đang được giữ lại, bộ gõ đã tính nó vào từ mà trang thì chưa có ("chào", ⌫, "o", bấm chuột, nghỉ, "3": "chảo", không phải "chàỏ").
    private func webJoinBefore(_ client: TextClient, page: String, held: Character? = nil) -> String? {
        guard let chain = web, chain.joins, chain.proven || chain.trusted || held != nil else { return nil }
        web?.joins = false
        let options = engine.options, mark = turn
        guard webPending == nil || held != nil, webOwedValid == nil, !untracked, webBefore.isEmpty, chain.start > 0, !page.isEmpty, let keys = engine.typedKeys, keys == page + (held.map(String.init) ?? "") else { return nil }
        let len = min(chain.start, 16)
        guard let shown = client.text(location: chain.start - len, length: len), shown.utf16.count == len, turn == mark else { return nil }
        let text = len < chain.start ? String(shown.dropFirst()) : shown
        if case let .word(word) = wordBefore(text, whole: len == chain.start) {
            for key in keys { _ = engine.process(key) }
            // (Chưa có gì phải sửa thì trang phải đang có đúng cả từ.)
            if engine.isSyllable || engine.awaitsTone, webShadow != nil || engine.displayed == word + page || held != nil {
                let units = text.utf16.count
                web?.start -= units
                web?.trimmed = max(0, chain.trimmed - units)
                web?.evidenceFrom += units
                for i in webHistory.indices { webHistory[i].text = text + webHistory[i].text }
                webBefore = String(text.dropLast(word.count))
                anchor = chain.start - word.utf16.count
                if webShadow == nil {
                    adopted = Adopted(word, keys: keys)
                    if held != nil { adopted?.shown = engine.displayed }
                } else {
                    webShadow = word + page
                }
                log?("ô web: \(page.debugDescription) gõ ngay sau \(word.debugDescription) — cùng một từ")
                return word + page
            }
        }
        engine.reset()
        engine.options = options
        for key in keys { _ = engine.process(key) }
        return nil
    }

    /// Trang đã báo trọn chuỗi — con trỏ lẫn chữ — sau phím cuối (`webStateCount` lúc thấy vậy). Từ đó bộ gõ chưa gửi gì, nên ở phím kế tiếp mà con
    /// trỏ đứng chỗ khác thì nó đã bị dời: click bộ gõ chưa biết (macOS 27 công bố muộn tới nửa giây), hay chính trang dời nó. Không phải trang chậm.
    private var webCaughtUp = -1
    /// … như trên, mà biết được nhờ trang vừa trả lời xong một câu hỏi (`webTryAnchor`), chưa đợi tới lúc nghỉ tay.
    private var webToldState = -1
    /// `webStateCount` của lần sửa (có xoá, có chèn) gần nhất, và nó có để con trỏ nguyên chỗ không ("u" thành "ụ").
    private var webEditState = -1, webEditSame = false
    /// Chỗ và chữ của lần sửa để con trỏ nguyên chỗ mà trang đã báo lại. Ô EditContext (ô soạn mã của VS Code, Monaco nhúng trong trang) không báo gì khi con trỏ không đổi: ở đó "chưa thấy
    /// chữ mới" không có nghĩa là lần sửa rơi ra ngoài. Chữ ấy còn nguyên trong ô thì vẫn là ô ấy.
    private var webEcho: (at: Int, text: [UInt16])? { didSet { if webEcho != nil { (webEchoSeen, webEchoed) = (true, true) } } }
    /// Trong cửa sổ này đã thấy một ô báo lại.
    private var webEchoSeen = false
    /// Lần sửa để con trỏ nguyên chỗ gần nhất: phím kế tiếp tới thì ô đã báo lại nó chưa. (Zalo: rồi. Ô soạn tin của ứng dụng Claude: không bao giờ — nhật ký ngày 28/12/2026, 9 trên 9 lần.) nil: chưa có lần nào.
    private var webEchoed: Bool?
    /// Trang có ngần ấy giây để báo lại một lần sửa mà vẫn im lặng: ô này không báo lại những lần như vậy.
    private static let webEchoTime = 0.05
    /// Phím kế tiếp tới mà con trỏ còn nguyên chỗ, và ô đã cho thấy lần sửa vừa rồi: ô này có báo lại. (Ô có con trỏ trên màn hình: chỉ hỏi tới lần đầu biết được.)
    private func webNoteEcho(_ client: TextClient) {
        guard !webGuessFree, webEditState == webStateCount, webEditSame, webCheck == nil, webShadow == nil, webPending == nil, let chain = web, let edit = lastEdit,
              webNoCaretToSee(client) || webEchoed == nil || (!webMuteSeen && !webEchoSeen) else { return }
        guard let sel = client.selectedRange(), sel.length == 0, sel.location == chain.caret else { return }
        let text = String(edit.to.dropFirst(zip(edit.from, edit.to).prefix { $0 == $1 }.count)), n = text.utf16.count
        guard n > 0, sel.location >= n, let shown = client.text(location: sel.location - n, length: n) else { return }
        if shown == text {
            (webEchoSeen, webEchoed) = (true, true)
        } else if client.currentTime() - webLastKeyAt >= Self.webEchoTime, client.webAnswerTook <= Self.webStalled, Self.sameLetters(shown, text) {
            webEchoed = false
        }
    }
    /// This very field, not only another one of the window (a page may hold a chat box and an embedded editor, both without a caret on the screen).
    private func webEchoesHere(_ client: TextClient) -> Bool {
        guard let echo = webEcho, let shown = client.text(location: echo.at, length: echo.text.count) else { return false }
        return Self.sameLetters(shown, String(decoding: echo.text, as: UTF16.self))
    }
    /// Một lần sửa để con trỏ nguyên chỗ mà ô vẫn cho thấy chữ cũ (`old`) dù trang đã làm xong mọi phím: chỗ của nó, và chữ đáng ra ở đó. Sau này chữ mới hiện ra ở đúng chỗ ấy thì ô này là một ô
    /// không báo lại những lần sửa như vậy. Ô ấy đặt lại con trỏ mỗi khi tự đổi chữ, nên nó không bao giờ lặng lẽ tự xoá trắng: khỏi phải dò gì sau một quãng nghỉ.
    private var webMuteAt: (at: Int, old: [UInt16], new: String)?
    /// … từng thấy một ô như vậy trong cửa sổ này. Ở ô có con trỏ trên màn hình thì chỉ cần thế: con trỏ ấy đã cho biết nó tự xoá.
    private var webMuteSeen = false
    private func webNeverSilent(_ client: TextClient) -> Bool {
        if webGuessFree { return true }
        if let mute = webMuteAt, let shown = client.text(location: mute.at, length: mute.old.count), Array(shown.utf16) != mute.old, Self.sameLetters(shown, mute.new) {
            webMuteSeen = true
            return true
        }
        return webMuteSeen && !webNoCaretToSee(client) && client.webCaretPlace != nil
    }
    /// Câu hỏi gần nhất của phiên gõ mà trang trả lời là đã làm xong mọi việc: sau phím nào, ở trạng thái nào của chuỗi, lúc nào.
    private var webHeard: (key: Int, states: Int, at: Double)?
    private func webNoteHeard(_ client: TextClient, _ ok: Bool) {
        webHeard = ok && client.webSettledAll ? (webKeyCount, webStateCount, client.currentTime()) : nil
        webNoteAnswer(client, ok)
    }
    private func webNoteAnswer(_ client: TextClient, _ ok: Bool) {
        guard ok else { return }
        webAnswers.append(client.webAnswerTook)
        if webAnswers.count > 24 { webAnswers.removeFirst() }
    }
    /// Như `TextClient.webAnsweredAll`, mà ứng dụng nào cũng có (Zalo: bộ gõ không theo dõi ô nuốt phím ở đó, nên không giữ hộ điều này): trang đã làm xong mọi thứ gửi cho nó, và đã có đủ thời gian để
    /// trình duyệt nhận lần báo cuối.
    private func webAnsweredFully(_ client: TextClient) -> Bool {
        if client.webAnsweredAll { return true }
        guard let heard = webHeard, heard.key == webKeyCount, heard.states == webStateCount, client.webSettledAll else { return false }
        return client.currentTime() - heard.at >= Self.webSettleRead - 0.0005
    }
    /// Tay vừa nghỉ sau một lần sửa để con trỏ nguyên chỗ mà ô vẫn cho thấy chữ cũ: trang chậm, hay ô không báo lại. Hỏi trang một câu; nó đã làm xong mọi phím mà vẫn vậy thì từ đây con trỏ có
    /// đổi là do ai đó dời ("cụ" ở VS Code, bấm sang chỗ khác mà macOS chưa báo, "d9": "d" từng bị nối vào "cụ").
    private func webLookMute(_ client: TextClient, states: Int, keys: Int, asked: Bool = false) {
        guard !webGuessFree, webEditState == states, webEditSame, webCheck == nil, webShadow == nil, webPending == nil, webTerminalUndecided == nil, client.webHoldsText,
              let chain = web, chain.proven || chain.trusted, chain.right.isEmpty else { return }
        let mark = turn, text = Array((webBefore + engine.displayed).utf16.suffix(16)), new = String(decoding: text, as: UTF16.self)
        guard !text.isEmpty, let sel = client.selectedRange(), sel.length == 0, sel.location == chain.caret, sel.location >= text.count,
              let shown = client.text(location: sel.location - text.count, length: text.count), turn == mark, Array(shown.utf16) != text, Self.sameLetters(shown, new) else { return }
        guard webAnsweredFully(client) else {
            // (Chỉ ở trang vẫn trả lời nhanh và trọn: hỏi một trang đang chậm giữa chừng thì bộ đệm đổi dở dang ngay trước phím kế tiếp.
            // Trang đã từng tự báo lại thì đây chỉ là nó đang khựng: hỏi lúc ấy là bắt cả trình duyệt đứng chờ, phím sau tới muộn.)
            guard !asked, webMuteSeen || webMuteAt != nil || !webEchoSeen, client.webSettledAll, client.webAnswerTook <= Self.webStalled, client.currentTime() >= webSettleRetryAt else { return }
            let t0 = client.currentTime(), heard = client.settle(), t1 = client.currentTime()
            if !heard, t1 - t0 > Self.webHang { webSettleRetryAt = t1 + Self.webHangPause }
            guard heard, turn == mark, webStateCount == states, webKeyCount == keys else { return }
            webNoteHeard(client, heard)
            client.schedule(after: Self.webSettleRead) { [weak self, weak client] in
                guard let self, let client, self.webStateCount == states, self.webKeyCount == keys else { return }
                self.webLookMute(client, states: states, keys: keys, asked: true)
            }
            return
        }
        webMuteAt = (sel.location - text.count, Array(shown.utf16), new)
        webEchoed = false
        webCaughtUp = states
        if webPlaceStates != states, let place = client.webCaretPlace, turn == mark {
            webNotePlace(sel.location, place, holds: true)
            webPlaceStates = states
        }
    }
    /// Đang ở ngay sau một câu trả lời của trang chứng tỏ nó đã xử lý mọi phím (`webSettleSoon`).
    private var webAsked = false
    /// Con trỏ trong bộ đệm, và chỗ của nó trên màn hình, ở lần gần nhất chắc chắn cả hai khớp nhau (`TextClient.webCaretPlace`).
    private var webPlace: (caret: Int, x: Double, y: Double)?
    /// Chromium: con trỏ và phần cuối của chữ vừa gõ lúc nghỉ tay, trong một ô vừa cho thấy đúng các chữ ấy: ô giữ chữ. Sống qua lần gắn lại bộ gõ.
    private var webPlainField: (caret: Int, tail: [UInt16])?
    /// Chromium: ở đúng chỗ ấy ô vẫn đang cho thấy đúng các chữ ấy, dù con trỏ đã ở chỗ khác. Ô nhập ẩn của một terminal không bao giờ có chữ thường gõ bằng phím, nên lúc trang đã trả lời
    /// xong thì đây vẫn là ô giữ chữ đó: người gõ vừa bấm chuột sang một từ khác của nó.
    private func webShowsPlain(_ client: TextClient) -> Bool {
        guard !webGuessFree, let plain = webPlainField, plain.caret >= plain.tail.count, let shown = client.text(location: plain.caret - plain.tail.count, length: plain.tail.count) else { return false }
        return Array(shown.utf16) == plain.tail
    }
    /// … hay ngay trước con trỏ là đúng mấy chữ thường vừa gõ bằng phím, dù giữa chúng có một cú bấm chuột báo muộn. Từ hai chữ: một chữ có thể do trình duyệt đoán vào bộ đệm. (`held`: phím
    /// cuối đang được giữ lại, chưa ở trong ô.)
    private func webShowsTyped(_ client: TextClient, held: Bool) -> Bool {
        let tail = String((held ? webTyped.dropLast() : webTyped[...]).reversed().prefix { $0.isASCII && $0.isLowercase }.reversed()), n = tail.utf16.count
        guard !webGuessFree, n >= 2, let sel = client.selectedRange(), sel.length == 0, sel.location >= n else { return false }
        return client.text(location: sel.location - n, length: n) == tail
    }
    /// Ô đang cho thấy nó giữ chữ gõ bằng phím. Các chữ thường vừa gõ nằm ngay trước con trỏ thì chắc. Dấu nhớ của ô (`webShowsPlain`) thì chỉ dùng khi từ cú bấm chuột tới giờ chưa gõ chữ nào: ô nhập
    /// ẩn của xterm.js giữ lại chữ DÁN, nên chép một dòng ở ô chat, dán vào terminal của cùng cửa sổ thì dấu nhớ ấy cũng khớp; gõ thêm một chữ thì không biết nó nằm trong ô hay chỉ là trình duyệt đoán.
    private func webShowsKept(_ client: TextClient, held: Bool) -> Bool {
        if webShowsTyped(client, held: held) { return true }
        guard webKeysSinceClick - (held ? 1 : 0) <= 0 else { return false }
        return webShowsPlain(client)
    }
    /// Số phím ra chữ đã gõ từ cú bấm chuột (hay phím tắt) gần nhất bộ gõ biết tới, không kể phím đang xử lý.
    private var webKeysSinceClick = 0
    /// Vừa dán (⌘V): chữ trong ô không còn chỉ là chữ gõ bằng phím.
    public func webPasted() { webPlainField = nil }
    /// Vừa bấm ⌘B, ⌘I, ⌘U…: trình soạn có thể đặt sẵn một ký tự vô hình ở chỗ con trỏ cho chữ sắp gõ (`webPlaceholder`).
    public func webFormatted() { webFormattedKey = webKeyCount }
    private var webFormattedKey = -9
    /// Ô chắc là giữ chữ: đã chứng tỏ, vừa cho thấy đúng chuỗi này lúc tay nghỉ, hay không có vẻ gì là terminal.
    private func webKeeps(_ client: TextClient) -> Bool {
        if !client.webUnproven || (webPlainField != nil && webPlainField?.caret == web?.caret) || !client.webMayEatKeys(typedBefore: true) { return true }
        // VS Code: ô ở trong một khung nhúng (ô chat của một extension), mà terminal của nó thì ở khung chính; và chữ của chuỗi đang nằm ngay trước con trỏ. (Bấm chuột ra sau một từ rồi gõ dấu ngay.)
        guard client.webInChildFrame, let chain = web, chain.caret > 0 else { return false }
        return webAtChainEnd(client, chain)
    }
    /// `webStateCount` lúc ghi `webPlace`.
    private var webPlaceStates = -1
    /// `webPlace` của lần gõ trước khi bộ gõ được gắn lại vào ô.
    private var webPlaceBefore: (caret: Int, x: Double, y: Double)?
    /// Con trỏ và phần cuối của chuỗi gần nhất lúc nó kết thúc, theo bộ gõ. VS Code (EditContext) không báo lại chữ khi lần sửa để con trỏ nguyên chỗ
    /// ("lo" thành "lơ"): con trỏ chưa đổi mà chữ đọc được khác thế thì nó là chữ cũ.
    private var webEnded: (caret: Int, tail: [UInt16])?
    /// Ngay sau khi gõ liền tay chỉ có các phím dời con trỏ: chúng không xoá gì, chữ vừa gõ vẫn còn đó.
    private var webArrowed = false
    /// Con trỏ trong bộ đệm lúc phím gần nhất mà bộ gõ không biết tác dụng tới — trước khi trang xử lý nó.
    private var webUnknownCaret: Int?
    /// Những chỗ con trỏ trong bộ đệm còn có thể đứng nếu trang chưa báo tác dụng của ⏎ vừa bấm; chưa gõ chữ nào từ đó. Sống qua lần gắn lại bộ gõ. Nghỉ
    /// bao lâu mà nó vẫn đứng đấy thì trang đã nhận ⏎ rồi tự xoá trắng ô không báo gì (ô chat), hay ô là terminal: chữ trước con trỏ không còn ở đó.
    private var webEntered: Set<Int> = []

    /// Con trỏ trong bộ đệm đứng yên ở `location` từ trước phím / click gần nhất mà bộ gõ không biết tác dụng (hay từ rất lâu): chữ trước nó có còn trong
    /// ô không. Gecko báo mọi thay đổi. Chromium thì không báo lúc trang tự xoá ô: con trỏ trên màn hình phải còn ở đúng chỗ đã thấy cùng con số ấy.
    private func webStillThere(_ client: TextClient, _ location: Int) -> Bool {
        // (Vừa dời con trỏ xong mà trang tự xoá trắng ô: con trỏ trên màn hình cho biết. "đẳng", →, trang xoá, "ddawngr" từng ra "dẳngdawngr" — IME Lab 51510763253.)
        if client.webReportsAll || (webArrowed && client.currentTime() - webUnknownAt < Self.webIdleBreak && webPlaceHolds(client, location) != false) { return true }
        guard let known = webPlace, known.caret == location, let place = client.webCaretPlace else { return false }
        return abs(place.x - known.x) < 1 && abs(place.y - known.y) < 1
    }

    /// Chromium: con trỏ trong bộ đệm ở `location` có đang đứng đúng chỗ đã thấy cùng con số ấy không. false: đã sang chỗ khác trên cùng dòng — trang tự
    /// xoá trắng ô (tin nhắn vừa gửi) mà bộ đệm vẫn là chữ cũ. nil: chưa từng thấy con số ấy, hay ô không cho biết chỗ con trỏ, hay nó ở dòng khác (có thể
    /// là một ô khác).
    private func webPlaceHolds(_ client: TextClient, _ location: Int) -> Bool? {
        guard let known = webPlace ?? webPlaceBefore, known.caret == location, let place = client.webCaretPlace, abs(place.y - known.y) < 1 else { return nil }
        if client.webHoldsText, Self.webFellBack(from: known, to: place) { return false }
        return webPlaceMoves ? abs(place.x - known.x) < 1 : nil
    }
    /// Hai con số khác nhau đã đứng ở hai chỗ khác nhau: ô này cho biết chỗ con trỏ thật (có ô con trỏ đứng yên một chỗ, gõ gì cũng vậy).
    private var webPlaceMoves = false
    /// … hay đã đứng ở cùng một chỗ: con trỏ của ô này không nói lên gì (các ô chữ trong VS Code).
    private var webPlaceStuck = false

    /// `holds`: ô giữ chữ (`TextClient.webHoldsText`). Ô nhập ẩn của terminal vẽ trong trang thì đứng yên lúc gõ và nhảy chỗ khi focus lại hay sang dòng mới, trong lúc bộ đệm vẫn một con số: chỗ
    /// của nó không nói gì về chữ trong ô. (fx.sh thật: "d", "9" ra "d9ẳng" vì tưởng trang vừa tự xoá trắng ô — IME Lab 51546813845.)
    private func webNotePlace(_ caret: Int, _ place: (x: Double, y: Double), holds: Bool) {
        guard holds else {
            webPlace = (caret, place.x, place.y)
            if webHome.map({ caret <= $0.caret }) ?? true { webHome = (caret, place.x, place.y) }
            return
        }
        // (Trang vừa tự xoá trắng ô mà bộ đệm chưa biết: con số ấy không phải của chỗ này. Giữ chỗ cũ, phím kế tiếp thấy nó không còn đúng.)
        if let old = webPlace, old.caret == caret, Self.webFellBack(from: old, to: place) { return }
        if let old = webPlace ?? webPlaceBefore {
            let moved = abs(old.x - place.x) >= 1, sameLine = abs(old.y - place.y) < 1
            if webPlace == nil, !sameLine {
                webPlaceMoves = false                       // lần thấy đầu từ khi bộ gõ được gắn lại, ở dòng khác: có thể là một ô khác
            } else if old.caret == caret {
                if webPlace == nil, moved { webPlaceMoves = false }
            } else if old.caret > 0, caret > 0 {
                webPlaceMoves = moved || !sameLine
                webPlaceStuck = !webPlaceMoves
            } else if old.caret == 0, caret > 3, sameLine, place.x - old.x >= 3 * Double(caret) {
                // (So với lúc ô rỗng thì phải đi xa đúng bằng ngần ấy chữ: ô chữ trong VS Code báo một chỗ lúc rỗng, rồi đứng yên mãi ở chỗ kế bên khi đã
                // có chữ.)
                (webPlaceMoves, webPlaceStuck) = (true, false)
            } else if old.caret == 0, caret > 0, sameLine, !moved {
                // Có chữ mà con trỏ vẫn ở chỗ của ô rỗng: con trỏ ô này đứng yên một chỗ, hay trang đã tự xoá trắng ô ngay sau phím cuối. Đằng nào cũng không dựa
                // vào nó được. ("chào", trang xoá, "D9" từng chỉ còn "9": chữ D đi trong một lần thay nằm ngoài ô.)
                webPlaceStuck = true
            }
        }
        // Đã biết con trỏ của ô đi theo chữ, mà giờ nó ở đúng đầu ô trong lúc bộ đệm nói trước nó có chữ: trang vừa tự xoá trắng ô. Mỗi chữ rộng ít nhất 3 điểm ảnh:
        // nhớ chỗ nó đáng lẽ phải ở, phím kế tiếp thấy nó không ở đó (`webCleared`).
        if webPlaceMoves, let home = webHome, home.caret < caret, abs(place.x - home.x) < 1, abs(place.y - home.y) < 1 {
            webPlace = (caret, home.x + 3 * Double(caret), place.y)
            return
        }
        webPlace = (caret, place.x, place.y)
        if webHome.map({ caret <= $0.caret }) ?? true { webHome = (caret, place.x, place.y) }
    }

    /// Tay vừa nghỉ sau một phím: xem trang đã báo kịp chưa (`webCaughtUp`). Có phím mới thì thôi.
    private func webLookAfter(_ client: TextClient) {
        let states = webStateCount, keys = webKeyCount
        for delay in [Self.webMoveReport, 0.45] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.webStateCount == states, self.webKeyCount == keys, self.webCaughtUp != states, let chain = self.web,
                      self.webPending == nil, self.webShadow == nil, !client.webCacheUnsettled else { return }
                // (Ô đã đầy thì chữ trong nó không bao giờ là chữ của chuỗi, nên nhớ chỗ con trỏ trước mọi phép so.)
                if !self.webGuessFree, chain.caret > 0, client.webHoldsText, let sel = client.selectedRange(), sel.location > 0, let place = client.webCaretPlace,
                   self.webKeyCount == keys { self.webKeyPlace = place }
                // (Gecko, trang chậm hơn mọi lần xem của phím cuối: giờ nó mới báo chữ. Không ghi nhận thì lát nữa trang tự xoá trắng ô cũng không biết.)
                if self.webSilentField(client) { client.webLookAgain() }
                guard self.webStateCount == states, self.webKeyCount == keys, !self.webSilentField(client) else { return }
                let mark = self.turn
                let text = Array((self.webBefore + self.engine.displayed).utf16.suffix(16))
                self.webLive = false
                guard let sel = client.selectedRange(), sel.length == 0, sel.location == chain.caret, self.turn == mark,
                      text.isEmpty || self.webText(client, sel.location - text.count, text.count).map({ Array($0.utf16) == text }) == true
                          || (delay > Self.webMoveReport && self.webShowsBare(client, sel.location - text.count, text)),
                      self.webRightShown(client, chain), self.turn == mark else {
                    if self.turn == mark, delay == Self.webMoveReport { self.webLookMute(client, states: states, keys: keys) }
                    return
                }
                // (Chromium tự chèn chữ đoán của phím cuối vào bộ đệm: một hai chữ khớp chưa phải là trang đã báo.)
                // Trừ khi thứ gửi cuối cùng là một lần SỬA: chữ ấy thì trình duyệt không đoán, nó hiện ra là trang đã báo, dù từ chỉ có hai chữ. (Tới 1.20 thì "cụ", bấm chuột sang chỗ
                // khác mà macOS chưa báo cú bấm, "d9": "d" bị nối vào "cụ", và con số nằm đó tới phím kế.)
                if self.webEditState == states, self.webEditSame, !self.webGuessFree, !text.isEmpty {
                    self.webEcho = (sel.location - text.count, text)
                }
                if self.webGuessFree || text.count > self.webProofUnits || self.webEditState == states, !self.webSeenBefore {
                    self.webCaughtUp = states
                    self.webLive = delay == Self.webMoveReport
                }
                // (Ô nhập ẩn của terminal không bao giờ có chữ thường gõ bằng phím, xếp đúng thứ tự.)
                if !self.webGuessFree, text.count >= 2, !client.webUnproven || text.contains(where: { (0x61...0x7a).contains($0) }), !text.contains(0x7f),
                   self.webTerminalUndecided == nil || self.webShowsTyped(client, held: false), client.webHoldsText { self.webPlainField = (sel.location, text) }
                // (Lần thấy ĐẦU sau phím cuối là thật: trang tự xoá ô ngay sau đó thì lần sau thấy con số cũ ở chỗ mới.)
                if self.webPlaceStates != states, let place = client.webCaretPlace, self.turn == mark {
                    self.webNotePlace(sel.location, place, holds: client.webHoldsText)
                    self.webPlaceStates = states
                }
            }
        }
    }

    /// Chromium: vừa bấm một phím dời con trỏ mà bộ gõ không tính được nó tới đâu (Home, End, ⌥←…). Trang báo xong thì nhớ con số ấy đứng ở đâu trên màn hình: lát nữa trang tự
    /// xoá trắng ô thì con trỏ không còn ở đó nữa.
    private func webLookAtCaret(_ client: TextClient) {
        let keys = webKeyCount
        client.schedule(after: Self.webMoveReport) { [weak self, weak client] in
            guard let self, let client, self.webKeyCount == keys, let sel = client.selectedRange(), sel.length == 0, let place = client.webCaretPlace,
                  self.webKeyCount == keys else { return }
            self.webNotePlace(sel.location, place, holds: client.webHoldsText)
        }
    }

    /// Chuỗi đang đúng như một trạng thái cũ hơn của nó mà trang còn có thể chưa đi qua (gõ "từ" rồi ⌫ hết): bộ đệm cho thấy đúng chữ ấy thì có thể mới tới
    /// trạng thái CŨ, trang còn chậm cả một từ.
    /// (Con trỏ đang ở giữa chữ vừa gõ thì chữ đứng sau nó đã phân biệt được: `webRightShown`.)
    private var webSeenBefore: Bool {
        guard web?.right.isEmpty ?? true, let now = webHistory.last?.text else { return false }
        return webHistory.dropLast().contains { $0.serial >= webSeen && $0.text == now }
    }

    /// Con trỏ đã lùi (←) giữa chữ vừa gõ: bộ đệm có cho thấy chữ đứng SAU nó không. Trang chậm mà chưa báo dấu cách vừa gõ thì "lớn|" trông y như "lớn| " vừa
    /// lùi xong — tưởng trang đã báo kịp thì lần báo kế tiếp lại thành "con trỏ bị ai đó dời đi".
    private func webRightShown(_ client: TextClient, _ chain: WebChain) -> Bool {
        let right = Array(chain.right.utf16.prefix(8))
        return right.isEmpty || webText(client, chain.caret, right.count).map { Array($0.utf16) } == right
    }

    /// Chromium, tay đã nghỉ: con trỏ trên màn hình đang ở đúng chỗ của ô rỗng trong lúc bộ đệm nói trước nó (`caret`) có chữ. Trang vừa tự xoá trắng ô (tin nhắn gửi bằng nút bấm), bộ đệm
    /// không được báo: chữ sửa muộn mà gửi vào đây là chữ rác trong tin kế tiếp. (Hay trang nghẽn còn chưa vẽ phím nào: cũng chưa sửa được.)
    private func webLooksEmptied(_ client: TextClient, _ caret: Int) -> Bool {
        guard !webGuessFree, !webPlaceStuck, let home = webHome, home.caret < caret, let now = client.webCaretPlace else { return false }
        return abs(now.x - home.x) < 1 && abs(now.y - home.y) < 1
    }

    /// Chưa phím nào được xử lý từ khi bộ gõ được gắn vào ô (hay con trỏ vừa được thấy ở chỗ mới): bộ đệm là thứ trang vừa báo.
    private var webFresh = true

    /// Chuỗi và từ đang gõ không còn đứng trước con trỏ.
    private func webStartOver() {
        engine.reset()
        endDirectWord()
        web = nil
        webOwed = nil
        webNextExpect = nil
        webResumeArmed = false
        webGapSerial = nil
        webCheck = nil
        forgetLine()
        webFresh = true
    }

    /// Chỗ con trỏ trên màn hình lần gần nhất tay nghỉ lúc ô có chữ trước nó (`webLookAfter`), hay lúc một phím tới sau một quãng nghỉ.
    private var webKeyPlace: (x: Double, y: Double)?
    /// Sau ⇥ hay một cú click chừng này giây thì chỗ con trỏ trên màn hình đã là của ô mới, dù trang chậm.
    private static let webFieldSettles = 0.4
    /// Chromium: con trỏ đang ở đầu một ô TRỐNG, trên một hàng khác hẳn lúc gõ chữ cuối: một ô khác của cùng trang (cú click có khi tới giờ vẫn chưa biết), hay ô chat vừa tự
    /// xoá trắng rồi thu lại. Chữ vừa gõ thì trình duyệt luôn đoán sẵn vào bộ đệm, nên ô trống ở đây không phải là trang chưa báo kịp. ("học si" ở một ô đã đầy, click sang ô kế
    /// tiếp, "d9i": từng ra "d9i", vì "d" bị nối vào "giỏi".)
    private func webNoticeOtherField(_ client: TextClient) {
        // (Vừa có ⇥, click hay phím không rõ tác dụng thì chuỗi đã bắt đầu lại từ đó, và ô mới mà trang chậm chưa báo chữ vừa gõ cũng trông y như vậy: phải chắc là trang đã xong phím trước — nó
        // đã trả lời sau phím ấy, hay phím ấy đủ lâu rồi so với chính tốc độ của trang. Tính tới lúc phím này được BẤM: trình duyệt nghẽn thì phím gõ liền tay cũng tới muộn.
        // Terminal vẽ trong trang thì ô nhập ẩn của nó hay trống và con trỏ đổi hàng là chuyện thường: chỉ ở ô trang đã cho thấy là giữ chữ. Gõ liền tay thì không hỏi gì cả: mỗi câu là một
        // lượt đi về.)
        guard !webGuessFree, let chain = web, chain.caret > 0, chain.proven, webLine == nil, webPending == nil, client.webHoldsText, !client.webUnproven,
              client.currentTime() - webUnknownAt >= Self.webFieldSettles,
              client.webAnsweredAll || min(keyPressedAt ?? .infinity, client.currentTime()) - webLastKeyAt >= max(Self.webMoveReport, 2 * client.webAnswerTook),
              let now = client.webCaretPlace else { return }
        let old = webKeyPlace
        webKeyPlace = now
        guard let old, abs(now.y - old.y) >= 8,
              let sel = client.selectedRange(), sel.location == 0, sel.length == 0, (client.text(location: 0, length: 1) ?? "").isEmpty else { return }
        log?("ô web: con trỏ đang ở đầu một ô trống trên hàng khác — từ mới bắt đầu ở đó")
        trace?("ô web: con trỏ đang ở đầu một ô trống trên hàng khác — từ mới bắt đầu ở đó")
        webStartOver()
        webShadowAbandon()
        webDebt = nil
        webMovedTo = 0                      // (trang đã báo xong ô này trống: đầu ô là chỗ thật)
    }

    /// Gecko: ngay trước chỗ `webMoved` vừa thấy từ đang gõ là một ký tự vô hình của trang (`WebChain.filler`).
    private var webMovedFiller = 0
    /// Gecko: trang vừa tự bỏ ký tự vô hình nó đặt trước chuỗi (Google Sheets, 250 ms sau khi tay ngừng): cả chuỗi còn nguyên, chỉ dời lại ngần ấy đơn vị. (Tưởng con trỏ bị dời đi chỗ khác thì
    /// "ô" nghỉ một lúc rồi "1" nằm nguyên "ô1", và "đả" gõ nhầm rồi ⌫ không trở lại được.)
    private func webFillerGone(_ client: TextClient, _ sel: (location: Int, length: Int)) -> Bool {
        guard webGuessFree, let chain = web, chain.filler > 0, chain.start >= chain.filler, chain.right.isEmpty, sel.length == 0, sel.location == chain.caret - chain.filler,
              let text = webHistory.last?.text, !text.isEmpty, chain.caret - chain.start == text.utf16.count else { return false }
        let mark = turn
        guard client.text(location: chain.start - chain.filler, length: text.utf16.count) == text, turn == mark else { return false }
        web?.start -= chain.filler
        web?.caret -= chain.filler
        web?.wall = chain.wall.map { $0 - chain.filler }
        web?.filler = 0
        anchor -= chain.filler
        log?("ô web: trang vừa bỏ ký tự vô hình trước chuỗi — cả chuỗi dời lại \(chain.filler)")
        return true
    }

    /// Con trỏ đã bị dời từ sau phím trước (`webCaughtUp`): từ đang gõ và chuỗi cũ không còn đứng trước nó.
    private func webNoticeMoved(_ client: TextClient) {
        let told = webCaughtUp == webStateCount || webToldState == webStateCount
        guard let chain = web, webPending == nil, webShadow == nil, webGuessFree || told || webPlaceStates == webStateCount, webCheck?.after.isEmpty ?? true,
              let sel = client.selectedRange(), !webShowsComposed(client, sel) else { return }          // (chính bộ gõ vừa đưa con trỏ đi: `webBlockLook`)
        if webGuessFree, chain.proven || chain.trusted, sel.length == 0, sel.location == chain.caret, chain.caret > chain.start,
           client.currentTime() - webLastKeyAt <= Self.webMoveReport, !webSeenBefore, webRightShown(client, chain) {
            webLive = true                      // trang vừa báo kịp phím trước trong ngần ấy thời gian
        }
        let cleared = webCleared(client, at: sel)
        if !cleared, sel.location != chain.caret, webFillerGone(client, sel) { return }
        guard cleared || (told && sel.location != chain.caret) else { return }
        if !cleared, webCaughtUp != webStateCount, webBefore.isEmpty, !engine.isEmpty, sel.length == 0 {
            let word = engine.displayed, n = word.utf16.count, mark = turn
            if sel.location == n, sel.location < chain.caret, client.text(location: 0, length: n) == word, turn == mark {
                webMovedTail = 0
                webMove(to: 0, word: word)
                return
            }
            guard turn == mark else { return }
        }
        log?(cleared ? "ô web: trang đã tự xoá trắng ô" : "ô web: con trỏ đã được dời từ \(chain.caret) sang \(sel.location) — bắt đầu lại ở đó")
        if cleared { client.webFieldWasCleared() }
        // (Ô vừa trống thì không phím nào gõ TRƯỚC quãng nghỉ còn ở trong nó: "ban", nút gửi, "1" ở một trang báo muộn từng bị `webReclaim` nhận là "ban1" — "1án cái". Các phím từ sau quãng nghỉ thì có thể đang nằm ở
        // một ô khác vừa bấm sang: còn phải tìm chúng.)
        if cleared { (webTyped, webTypedWhole) = (String(webTyped.suffix(max(0, webKeyCount + 1 - webAwayAt))), true) }
        trace?("ô web: con trỏ đã được dời đi chỗ khác — bắt đầu lại ở đó")
        webStartOver()
        webMovedTo = sel.length == 0 && !(cleared && sel.location == chain.caret) ? sel.location : nil
        webGoneAt = cleared && sel.length == 0 && sel.location == chain.caret ? sel.location : nil
    }
    /// Phím này vừa nhận ra trang đã tự xoá trắng ô mà bộ đệm còn nguyên chữ cũ, con trỏ ở đây: chữ đứng trước nó không còn trong ô, đừng gõ tiếp nó ("lờn", trang xoá, "Vieetj " từng nằm
    /// lại chữ thô).
    private var webGoneAt: Int?
    /// Chromium: trang tự xoá trắng ô bằng script (tin nhắn vừa gửi bằng nút bấm…) thì không báo gì: bộ đệm vẫn là từ đang gõ dở, chỉ có con trỏ trên màn hình
    /// đã về đầu ô. Không biết điều đó thì chữ gõ tiếp bị nối vào từ cũ: "cụ", xoá, "cu5" ra "cu5cu" (IME Lab 51303313534).
    private func webCleared(_ client: TextClient, at sel: (location: Int, length: Int)) -> Bool {
        guard !webGuessFree, webPlaceStates == webStateCount, sel.length == 0, client.webHoldsText, let chain = web,
              let last = webPlace, last.caret == chain.caret, let now = client.webCaretPlace else { return false }
        if sel.location == chain.caret, Self.webFellBack(from: last, to: now) { return true }
        guard let home = webHome, home.caret < chain.caret, abs(last.x - home.x) >= 1,
              sel.location == chain.caret || sel.location == home.caret else { return false }   // (con số sau: trang có báo, mà chuỗi quá ngắn để coi là đã thấy báo kịp)
        return abs(now.x - home.x) < 1
    }
    /// Chromium: ô không cho biết chỗ con trỏ thật trên màn hình. Trang tự xoá trắng ô (tin nhắn gửi bằng nút bấm) thì không gì cho bộ gõ biết cả.
    private func webNoCaretToSee(_ client: TextClient) -> Bool { !webGuessFree && (webPlaceStuck || client.webCaretHidden) }
    /// Phím sửa đầu tiên vào chữ đang có của chuỗi đi nguyên văn: trang phải báo chữ về, và chữ ấy cho biết phần trước nó còn hay không (`webRebase`).
    private func webRawFirst() {
        web?.rawFirst = true
        web?.proven = false
        web?.trusted = false
        web?.evidenceFrom = (webHistory.last?.text ?? webBefore).utf16.count
        web?.adopted = true
    }
    /// Con trỏ trong bộ đệm vẫn một con số mà trên màn hình nó đã lùi trên cùng dòng ít nhất bằng ngần ấy chữ (3 điểm ảnh mỗi chữ): trước nó không còn chữ nào.
    private static func webFellBack(from old: (caret: Int, x: Double, y: Double), to now: (x: Double, y: Double)) -> Bool {
        old.caret > 0 && abs(now.y - old.y) < 1 && old.x - now.x >= 3 * Double(old.caret)
    }
    /// Hoành độ của con trỏ lúc bộ đệm báo con số nhỏ nhất đã thấy (0: đầu ô).
    private var webHome: (caret: Int, x: Double, y: Double)?
    /// Phím này vừa thấy trang báo con trỏ ở đây, sau khi nó đã báo trọn chuỗi trước (`webNoticeMoved`): chỗ ấy là thật.
    private var webMovedTo: Int?

    private func startWebChain(at location: Int, trusted: Bool = true, clean: Bool = false, told: Bool = false) {
        trace?("ô web: chuỗi mới ở \(location): \(trusted ? "vị trí đáng tin" : clean ? "chưa đáng tin (chờ trang báo chữ đang gõ)" : "chưa đáng tin (bộ đệm có thể còn cũ)")")
        webSuffix = ""
        web = WebChain(caret: location, start: location, proven: false, trusted: trusted, expectBefore: webNextExpect,
                       clean: clean || trusted)
        web?.told = told
        webNextExpect = nil
        anchor = location
        webBefore = ""
        webSetHistory("")
        webTopSerial = webStateCount
        webInserts = []
    }

    private func handleWeb(_ key: Key, _ client: TextClient, options: EngineOptions, gap: KeyGap) -> Bool {
        webInKey = true
        webInsertedInKey = false
        webKeySends = 0
        webKeyBoth = false
        webKeyEaten = false
        webKeyComposed = client.webCacheUnsettled
        defer {
            webInKey = false
        }
        webKeyRanged = ""
        webKeyPlain = ""
        webKeyEndedWord = nil
        let handled = handleWebKey(key, client, options: options, gap: gap)
        guard webGuessFree else {
            webLineEndKey(key, handled: handled)
            return handled
        }
        // Gecko phát keydown THƯỜNG cho phím ra chữ mà bộ gõ giữ lại không đưa gì vào ô trong phím đó (lần sửa còn chờ trang
        // báo): ô thường không nhận gì, terminal vẽ trong trang in phím ngay (`webLine`). Trừ phím vừa chốt chữ cái của lần
        // dò — Gecko báo nó là phím của bộ gõ.
        if handled, webKeySends == 0, !webKeyComposed, case let .char(ch) = key, Self.producesText(ch) {
            webLineNote(String(ch))
        }
        return handled
    }

    private func handleWebKey(_ key: Key, _ client: TextClient, options: EngineOptions, gap: KeyGap) -> Bool {
        let dropped = gap == .interrupted || gap == .bypassed
        engine.codes = webTakesCodes(after: webBefore)
        // Gecko, phím dời con trỏ, ⌫, ⌘A trong ô trống chưa gõ gì vào từ lúc được gắn: không làm gì cả, từ gõ ngay sau nó vẫn là từ đầu của một ô vừa mở. (Mũi tên tính như một phím không biết
        // tác dụng thì ở fx.sh trên máy chậm cả dòng nằm nguyên "ddawngr caaps": IME Lab 51621118430.)
        if !dropped, client.webKeyDoesNothing {
            switch key {
            case .other, .backspace: return false
            case let .char(ch) where Self.movesCaret(ch): return false
            default: break
            }
        }
        if webTwice != nil { if dropped { webTwice = nil } else { webOnce(client) } }
        if webBackCheck != nil { if dropped { webBackCheck = nil } else { webBackChecked(client) } }
        webNoticeOpened(client)
        if webTopLeft != nil { if dropped { webTopLeft = nil } else { webTopLook(client) } }
        if webBackEdit != nil { if dropped { webBackEdit = nil } else { webBackEditLook(client) } }
        // (Nghỉ sau ⌫ rồi mới gõ tiếp thì cũng vậy: đủ để bấm nút gửi — `webBackAsk.rested`.)
        if dropped || client.webPointerMoved || min(keyPressedAt ?? .infinity, client.currentTime()) - webLastKeyAt >= Self.webHandAway {
            webSinceRest = true
            webBackAsk?.rested = true
        }
        if webBackAsk != nil, !dropped { webBackLook(client) }
        if let ask = webBackAsk, webKeyCount - ask.key >= 3 { webBackAsk = nil }           // (mấy chữ gõ sau ⌫ đã đủ cho chuỗi tự biết nó ở đâu)
        defer { if case let .char(ch) = key, Self.producesText(ch) { webSinceRest = false } }
        // (⏎ gửi tin rồi trang tự xoá ô: ô trống sau đó không nói gì về ⌫ trước nó.)
        switch key {
        case .other: webBackAsk = nil
        case let .char(ch) where !Self.producesText(ch) && !Self.movesCaret(ch):
            // (Ô khuất của một trình soạn tự vẽ chữ thì không phải khung chat: sau ⏎ mà nó trống thì là CodeMirror 5, Monaco vẫn để dòng trên ở lại.)
            let text = webHistory.last?.text ?? ""
            (webBackAsk, webBackCovered) = ((ch == "\r" || ch == "\n") && !text.isEmpty && webBacks == .unknown && client.webIsCovered ? (webKeyCount, "", text, nil, false) : nil, true)
        default: break
        }
        if dropped { (webBacks, webBackAsk) = (.unknown, nil); webComposedKey = -9 }
        (webDoubt, webBack, webTouched) = (false, false, dropped || client.webPointerMoved)
        // (Điều học được ở một ô không nói gì về ô khác: khung chat của VS Code báo lại mọi lần sửa, trình soạn của nó thì im lặng khi con trỏ đứng nguyên. Nhầm là lần sửa vào rồi mà vẫn đưa thêm cả con số ra: "nhà2 ở".)
        if webTouched { webEchoed = nil }
        if dropped { webTookMarks = false }
        if case .other = key { webEchoed = nil; if !client.webKeyErases { webTookMarks = false } }
        if dropped { webKeysSinceClick = 0 }
        if !webGuessFree, case let .char(ch) = key, Self.producesText(ch) {
            // (Cú click tới muộn, trang báo cũng muộn: xem ở vài phím đầu sau quãng nghỉ, không chỉ ở phím đầu.)
            if min(keyPressedAt ?? .infinity, client.currentTime()) - webLastKeyAt >= Self.webHandAway { (webAwayKeys, webBack, webAwayAt) = (3, true, webKeyCount + 1) } else if webAwayKeys > 0 { webAwayKeys -= 1 }
            if webAwayKeys > 0, !webShowsComposed(client), let chain = web, chain.proven, chain.firstKey < webAwayAt, webShadow == nil, webPending == nil, webLine == nil, client.webHoldsText,
               !client.webUnproven || webPlainField?.caret == chain.caret,       // (only a field that has shown it keeps text: in a terminal drawn in the page the text is never there)
               !webAtChainEnd(client, chain), !webShowsPart(client, chain) { webDoubt = true }
        }
        var enterCaret: Int?
        if case let .char(ch) = key, ch == "\r" || ch == "\n" { enterCaret = client.selectedRange()?.location }
        // Rào đồng bộ đặt sau phím trước: đọc lại vị trí trước mọi quyết định của phím này — trừ khi vừa có click / phím tắt bộ
        // gõ không thấy (rào không tính được nó).
        webKeyPrints = if case let .char(ch) = key { Self.producesText(ch) } else { false }
        if client.webTellsLate { webNoticeLate(client, dropped: dropped) } else { webLateSeen = nil }
        if !dropped { webTryAnchor(client) }
        webSettle = nil
        webSettleSerial &+= 1
        if !webKeyPrints, webCheck?.probe != nil, client.currentTime() >= webSettleRetryAt {
            // Phím đưa ra để hỏi (`webCheckProbe`) còn nằm trong ô, chưa biết nó là chữ đầu của tin mới hay phải rút ra, mà ⏎, ⌫, mũi tên thì không đợi: hỏi trang ngay bây giờ.
            let mark = turn
            if client.settleFully(anew: true), client.webSettledAll, turn == mark {
                client.pause(Self.webSettleRead)
                webCheckLook(client, now: true)
            }
            if turn == mark { webCheckLeave(client) }
        }
        // (⌫ too is never kept from the page: Chromium runs its own all the same — IME Lab, "hoafn⌫" gave "hò". A held edit goes in front of it, `flushWebPending`.)
        if case .backspace = key, !dropped, let p = webPending, webShadow == nil, !p.new.isEmpty, p.old.count == p.new.count, p.old.dropLast() == p.new.dropLast() {
            // Lần sửa còn chờ chỉ đổi chữ cuối, mà ⌫ này xoá đúng chữ ấy: khỏi gửi. (Gửi lúc chưa biết chắc từ nằm ở đâu là chữ ấy ra thêm một lần —
            // Discord ở Firefox, gõ dồn "ho5" ⌫.)
            webPending = nil
            webPendingHeld = false
            webPendingClient = nil
            webLateSince = nil
            webSerial &+= 1
        }
        webFillHole(client)
        if webPending != nil {                                          // lần sửa còn chờ: tới trang trước phím này
            webFlushing = true
            flushWebPending(client, final: true)
            webFlushing = false
        }
        webGoneAt = nil
        webTypedAsEdit = false              // (lần sửa vừa rồi là của phím trước)
        web?.visited = false                // (trang vừa báo về chính chữ này: chỉ đúng cho phím trước)
        webNoteEcho(client)
        webNoticeMoved(client)
        webNoticeOtherField(client)
        var movedInside = false
        webKeyCount += 1
        if webGuessFree {
            if client.webWiped, let chain = web, chain.proven || chain.trusted, webHistory.last?.text.isEmpty == false,
               !webHistory.dropFirst().contains(where: { $0.text.isEmpty && !$0.passing }) {
                // Trang vừa tự xoá trắng ô (tin nhắn đã gửi…; không phải người dùng ⌫ tới hết): chữ của chuỗi không còn ở đó, không vị trí nào
                // của nó còn đúng, và từ đang gõ dở cũng mất theo. (Chuỗi bắt đầu ngay sau ⏎, chưa biết nằm ở đâu, thì khác: ô trống là do chính ⏎ ấy, chữ
                // của chuỗi gõ sau nó còn đang trên đường.)
                log?("ô web: trang tự xoá trắng ô — bắt đầu lại từ ô trống")
                // (Phím vừa gõ có thể còn đang trên đường tới trang, sau lần xoá ấy: từ đang nằm nguyên văn thì vẫn nợ.)
                if webShadow != nil || webDebt != nil { webDebtAdd(page: webShadow ?? engine.displayed, wanted: engine.displayed, starts: true) }
                engine.reset()
                endDirectWord()
                resetWeb()
                forgetLine()
                webNextExpect = nil
                webResumeArmed = false
                if !webRested(client) { webUnknownAt = client.currentTime() }       // phím vừa gõ có thể còn đang trên đường tới trang
            }
        }
        defer {
            let now = client.currentTime()
            webLastKeyAt = now
            // Phím ra chữ thường thì bộ gõ biết tác dụng; ⏎ / ⇥ / mũi tên / ⌫ / phím tắt / click thì không.
            var known = movedInside
            if case let .char(ch) = key, Self.producesText(ch) { known = true }
            if !known || dropped { webUnknownAt = now }
            if dropped, known { webDroppedKey = webKeyCount }
            if case let .char(ch) = key, Self.producesText(ch) { webKeysSinceClick += 1 } else if case .other = key { webKeysSinceClick = 0 }
            if case let .char(ch) = key, ch == "\r" || ch == "\n" {
                webEntered = webLeft.map { $0.pending.union([$0.final]) } ?? Set([enterCaret].compactMap { $0 })
            } else if known {
                webEntered = []
            }
            if !known { webUnknownCaret = web == nil ? client.selectedRange()?.location : nil }
            webFresh = false
            webMovedTo = nil
            if !webTypedAsEdit { webNoteTyped(key) }
            webCheckKey(key, client)
            if !movedInside { webMovedHere = false }
            // Chuỗi chưa có bằng chứng vị trí: hỏi trang ngay sau phím này, để phím kế tiếp đã biết chắc vị trí.
            if case .char = key, let chain = web, !chain.proven || webDoubt { webSettleSoon(client) }
            if case let .char(ch) = key {
                // (Trang luyện gõ làm trống ô sau mỗi từ: chữ đầu tiên sau một dấu cách lại nằm ở đầu ô. CodeMirror 5, Monaco thì không.)
                if webAfterSpace, ch != " ", let chain = web, chain.start == 0, webBefore.isEmpty, (client.webCoverOpen || client.webIsCovered) { client.webNotCovered() }
                webAfterSpace = ch == " "
                if client.webCoverOpen { webCoverSoon(client) }
            } else {
                webAfterSpace = false
            }
            if web != nil { webLookAfter(client) }
            // (Vài phím mà vẫn không thấy đúng chữ ấy thì thôi: ô tự viết hoa, trang đổi chữ… thì không bao giờ khớp, và mỗi phím lại hỏi thêm cả chục câu.)
            if webTopLeft != nil { if known, webKeyCount - webTopKey < 3 { webTopWatch(client) } else { webTopLeft = nil } }
            if case let .char(ch) = key, Self.movesCaret(ch), !movedInside, !dropped, !webGuessFree { webLookAtCaret(client) }
            webCarry = nil
            if webDebt?.open != nil, known, case let .char(ch) = key, Self.continuesWord(ch), webDebt?.typed(ch) == false {
                log?("ô web: từ đang dở trong sổ không nhận \(String(ch).debugDescription), bỏ sổ")
                webDebt = nil
            }
            if known || webBackKept, !movedInside, !dropped { webDebtWatch(client) } else if webDebt != nil {
                log?("ô web: thôi nhớ các từ còn nguyên văn (\(webDebt!.page.debugDescription))")
                webDebt = nil
            }
            webBackKept = false
        }
        // `webLeft` chỉ nói về phím ngay trước phím này.
        let left = webLeft, leftChosen = webLeftChosen
        (webLeft, webLeftChosen) = (nil, false)
        let idle = webRested(client)
        if case let .char(ch) = key, Self.movesCaret(ch), !dropped { webArrowed = !idle && (web != nil || webArrowed) } else if !(engine.isEmpty && web == nil) || dropped { webArrowed = false }
        if engine.isEmpty, !untracked, dropped {
            // Có click / phím tắt bộ gõ không thấy (Chromium không đưa chuột cho bộ gõ; macOS 27 báo click muộn tới 0,5 s): con
            // trỏ có thể đã ở chỗ khác. Không bỏ chuỗi (trang chậm thì bộ đệm còn cũ — bắt đầu lại ở đó là sửa sai chỗ) mà coi
            // như chưa có bằng chứng vị trí: lần sửa đầu chờ bộ đệm xác nhận; không gõ tiếp từ trước sau ⌫.
            web?.proven = false
            if webGuessFree, client.webOwesText { web?.trusted = false }        // (trang đang đứng hình thì cú click ấy tới giữa chữ chưa hiện ra)
            web?.evidenceFrom = (webHistory.last?.text ?? webBefore).utf16.count
            web?.follows = webSuffix
            webWitness = nil                // lần thấy trước click không còn là bằng chứng
            webResumeArmed = false
        }
        if dropped, webClickedAway(client, idle: idle) {
            log?("ô web: click chỗ khác giữa lúc đang gõ dở một từ — từ mới bắt đầu ở chỗ click")
            trace?("ô web: click chỗ khác giữa từ: bắt đầu từ mới")
            engine.reset()
            web = nil
            webOwed = nil
            webNextExpect = nil
        }
        if dropped, web != nil { webGapSerial = webStateCount }
        if !engine.isEmpty, !untracked, !webShowsComposed(client), let chain = web {
            // Giữa từ mà có click / phím tắt bộ gõ không thấy, hay ngừng gõ lâu rồi bộ đệm (lúc này đã mới) báo con trỏ ở chỗ khác:
            // lần sửa sau của từ phải được bộ đệm xác nhận lại đúng chỗ — không thì phím đi nguyên văn.
            var moved = dropped
            /// Ô không cho biết chỗ con trỏ thật (hay cả lúc nghỉ ấy trang chưa lần nào cho thấy nó có đúng chữ vừa gõ): nó có thể vừa lặng lẽ tự xoá trắng.
            func unseen() -> Bool {
                !webGuessFree && webShadow == nil && webPending == nil && (webPlaceStuck || client.webCaretHidden || (webPlaceStates != webStateCount && client.webHoldsText && client.webCaretPlace != nil))
                    && !webNeverSilent(client)
            }
            if webBack, webTouched, unseen(), webKeeps(client) {
                // Vừa có một cú bấm chuột, hay con trỏ chuột vừa dời đi: có thể là nút gửi. ("ban" gửi bằng nút bấm ở Zalo, rồi "1 cái": tới 1.20 mất hẳn con số — lần sửa "ban" thành "bán" rơi ra ngoài
                // ô trống.)
                moved = true
                web?.rawFirst = true
                web?.adopted = true
            }
            if !moved, webRested(client), let sel = client.selectedRange() {
                moved = sel.length != 0 || sel.location != chain.caret
                // (Không ai đụng tới chuột từ phím trước thì ô không thể đã tự xoá trắng: sửa ngay, chỉ xem lại sau. Trừ khi câu hỏi gần nhất cho thấy trang đang tụt lại xa: lúc ấy chính đầu chuỗi có
                // khi còn là chỗ của ô trước — "đây", ⇥, "soos" ở một trang khựng 0,3 giây từng ra "soosố".)
                // (Lần sửa đụng tới chính chữ đầu tiên của ô thì ô đã trống cũng nhận nó, và trông y như thật: không cách nào xem lại được. Chuột nằm sẵn trên nút gửi, cú bấm chưa được báo — điều khiển từ
                // xa: không bao giờ —, "ờ" gửi đi rồi "1h" từng ra "o721h". Ở đó phím đi thô một nhịp như trước.)
                func fromTop() -> Bool {
                    guard anchor == 0, case let .char(ch) = key, Self.producesText(ch) else { return false }
                    guard let keys = engine.typedKeys else { return true }
                    return retyped(keys + String(ch)).utf16.first != engine.displayed.utf16.first
                }
                if !moved, webTouched || client.webAnswerTook > Self.webBehind || fromTop(), unseen() {
                    // Chromium, ô không cho biết chỗ con trỏ thật (hay cả lúc nghỉ ấy trang chưa lần nào cho thấy nó có đúng chữ vừa gõ): trang tự xoá trắng ô (tin nhắn gửi bằng nút
                    // bấm) thì không gì cho biết cả, mà lần sửa vào từ cũ rơi ra ngoài chữ của ô và mất luôn phím vừa gõ. Phím này đi nguyên văn, trang trả lời rồi mới sửa.
                    moved = true
                    web?.rawFirst = true
                    web?.adopted = true
                }
                if !moved, !webGuessFree, client.webAnsweredAll, let last = webHistory.last, last.serial > webSeen, last.text.isEmpty
                    || webText(client, chain.start, last.text.utf16.count) == last.text {
                    // Trang đã trả lời sau phím cuối, và ô có đúng chữ của chuỗi: mọi trạng thái trước đó đã qua. Từ đây ô mà chỉ còn chữ gõ sau thì nó vừa tự xoá trắng, không phải
                    // trang chậm ("ư", trang xoá, "chaof" từng ra "caof": chữ h đi trong một lần sửa rơi ra ngoài ô).
                    webSeen = last.serial
                }
            }
            if moved {
                // (Cú click tới muộn: mấy phím đã đi thô có khi là sau nó. Trang cho thấy chúng nằm liền nhau trước con trỏ thì tính cả chúng — `webRebase`.)
                if webShadow != nil, chain.adopted { web?.evidenceBefore = min(chain.evidenceBefore ?? chain.evidenceFrom, chain.evidenceFrom) }
                web?.proven = false
                web?.trusted = false
                web?.evidenceFrom = (webHistory.last?.text ?? webBefore).utf16.count
                web?.follows = webSuffix
                webWitness = nil
            }
        }
        if case .backspace = key, !dropped, webOwnBackspace(client) { return true }
        if case .backspace = key {
            // (Từ chưa phải sửa gì mà ⌫ đi thẳng: thứ nằm trên trang — hay trên dòng lệnh, nếu ô là terminal — vẫn đúng là các phím còn lại.)
            let raw = !webWordEdited && !engine.isEmpty && engine.typedKeys.map { Self.same($0, engine.displayed) } ?? false
            webWordEdited = true
            webLine = nil
            if client.webCacheUnsettled {
                // Bộ đệm chưa phải thứ trang đã báo (chữ cái của lần dò ở Gecko đang soạn / vừa chốt): không tính gì trên nó — ⌫ đi
                // thẳng, thôi theo dõi từ đang gõ (phần đang nguyên văn để nguyên).
                if webNeedsProof { webShadowAbandon() }
                untracked = false
                engine.reset()
                web = nil
                webNextExpect = nil
                webResumeArmed = false
                webLastWasBackspace = true
                return false
            }
            // Gecko: mọi thứ trước ⌫ này đã được báo chưa. (⌫ không để lại chuỗi nào thì đầu chuỗi kế tiếp dựa vào đây — tới 1.22 ⌘A, ⌫, "u72" ở ô tìm kiếm nằm nguyên con số hơn một giây.)
            var after: (pending: Set<Int>, final: Int, several: Bool)?, chosen = false
            if webGuessFree, !dropped, web == nil, let sel = client.selectedRange() {
                chosen = sel.length > 0
                after = webChosenSince(sel) ? ([sel.location], sel.location, false) : webLeftAgain(client, left, idle: idle)
            }
            webNoteUnseen(client)
            let handled = webBackspace(client, dropped: dropped, left: left)
            if !handled, !dropped { webBackSent(client, key: webKeyCount) }
            if raw, !handled, !engine.isEmpty, engine.typedKeys.map({ Self.same($0, engine.displayed) }) ?? false { webWordEdited = false }
            if !handled, web == nil, let after { (webLeft, webLeftChosen) = (after, chosen) }
            webLastWasBackspace = true
            return handled
        }
        webLastWasBackspace = false
        if webBacks == .empties, case let .char(ch) = key, Self.movesCaret(ch), !webGuessFree {
            // (CodeMirror 5: phím dời con trỏ cũng do trang tự làm, và ô nhập lại bị làm trống.)
            webBackEmptied(client)
            return false
        }
        if case let .char(ch) = key, ch == Self.leftArrow || ch == Self.rightArrow, keyUnshifted, !dropped,
           case let seen = webBacks == .unknown && !webGuessFree ? client.selectedRange()?.location : nil, webMoveInside(client, left: ch == Self.leftArrow) {
            movedInside = true
            // (Chưa biết trang có tự xử lý phím ấy rồi làm trống ô không: lần sửa đầu tiên sau nó phải xem lại — `webBackEdited`. "lớn", ←, 2 ở CodePen từng ra "lớnờn".)
            if !webGuessFree, webBacks == .unknown, client.webHoldsText { (webBackAsk, webBackCovered) = (webBefore.isEmpty ? nil : (webKeyCount, "", webBefore, seen, false), client.webIsCovered) }
            return false
        }
        let resume = webResumeArmed
        webResumeArmed = false
        if dropped {
            webLine = nil
            forgetLine()
        }
        switch key {
        case .other, .backspace:
            webLine = nil
            // Phím không ra chữ (⌥⌫, ⌘⌫, mũi tên, phím tắt…): từ đang đi nguyên văn kết thúc ở đây — từ gõ sau đó là từ mới, không
            // đi nguyên văn theo (nhật ký máy người dùng: gõ sai, ⌥⌫, gõ lại vẫn ra "tuye65t"). Gecko: không sửa gì trong
            // keyDown của phím này (phím tắt có ⌘ sẽ bị nuốt) — phần đang nguyên văn để nguyên.
            if webNeedsProof, webGuessFree || !webCatchUp(client, settled: webSettled(client)), !webPayBlind(client) { webShadowAbandon() }
            if untracked {
                untracked = false
                engine.reset()
                web = nil
            }
            let hadChain = web != nil
            let before = webUnseen
            webNoteUnseen(client)
            webOtherSel = webGuessFree && (idle || !(before.map { b in b.key == webKeyCount - 1 && webUnseen.map { $0.location == b.location && $0.length == b.length } ?? true } ?? false)) ? webUnseen : nil
            endWebWord(client, terminator: nil)
            if !hadChain, !dropped { webLeft = webLeftAgain(client, left, idle: idle) }
            return false
        case let .char(ch):
            if untracked {
                if Self.continuesWord(ch) { return false }
                untracked = false
                engine.reset()
                web = nil
            }
            // Chuỗi chưa có bằng chứng vị trí (đầu chuỗi đọc lúc bộ đệm có thể còn cũ, có từ đang nằm nguyên văn): xem bộ đệm
            // đã cho thấy chữ của chuỗi ở đâu chưa — trước cả khi quyết định chuỗi còn tiếp hay không.
            // (Từ còn lệch dấu chỉ vì ⌫ vừa rồi, trang chưa kịp báo: chữ này tới thì sửa luôn, đừng để tới ⏎ — `webPayBack`.)
            if webNeedsProof, !webCatchUp(client, settled: idle), Self.producesText(ch) { _ = webPayBack(client) }
            if web?.joins == true, !engine.isEmpty, webShadow == nil, case .current = webRead(client, word: engine.displayed) {
                _ = webJoinBefore(client, page: engine.displayed)
            }
            if engine.isEmpty {
                // (Sổ dòng lệnh — `webLine` — sống qua nhiều từ: chỉ phím không ra chữ mới bỏ nó.)
                if !Self.producesText(ch) { webLine = nil }
                webWordPlace = client.webKeyPlace
                startWebWord(client, ch, options: options, resume: resume, dropped: dropped, left: left, leftChosen: leftChosen)
                if untracked {
                    guard Self.continuesWord(ch) else {
                        untracked = false
                        return false
                    }
                    webLine = nil
                    return false
                }
                webWordEdited = !engine.isEmpty         // gõ tiếp một từ có sẵn trên trang: không phải chỉ các phím vừa gõ
            }
            if webShadow != nil || webOwed != nil, !Self.producesText(ch) { _ = webPayBlind(client) }
            if let shown = webShadow {
                // Vẫn chưa biết từ nằm đâu: phím này cũng đi nguyên văn, `engine` gõ tiếp từ định gõ.
                guard engine.process(ch) != nil else {
                    if Self.producesText(ch), webShadowCarry(ch) {
                        // Hết từ bằng dấu cách / dấu câu mà trang chưa cho thấy nó: từ đó còn nợ, sửa cùng từ sau khi có bằng chứng.
                        let paid = webPayOwed(client, String(ch))
                        if let intended = webCarried { webLineEndWord(intended, ch, sent: paid) } else { webLine = nil }
                        if paid { return true }
                        webNoteInsert(String(ch))
                        webShadowWatch(client)
                        return false
                    }
                    webLine = nil
                    webShadowAbandon()                   // ⏎ / ⇥ / mũi tên: tác dụng không biết — để nguyên văn
                    endWebWord(client, terminator: ch)
                    if Self.producesText(ch) { webNoteInsert(String(ch)) }
                    return false
                }
                webShadow = nil
                if webFitsBoth(client, shown, engine.displayed) {
                    trace?("ô web: ô còn trống dù đã gõ chữ vào — sửa cả từ đang nguyên văn, đúng cho cả terminal lẫn ô thường")
                    web?.proven = true
                    applyWebEdit(old: shown, new: engine.displayed, client)
                    return true
                }
                let page = shown + String(ch)
                webShadow = page
                webLineOwnKey(ch)
                webPush(webBefore + page)
                web?.caret = anchor + page.utf16.count
                webNoteInsert(String(ch))
                webShadowWatch(client)
                return false
            }
            guard let action = process(ch, release: { webBefore += $0; anchor += $0.utf16.count; webDebt?.released($0) }) else {
                // Từ kết thúc ở ký tự này (nó đi thẳng): sổ dòng lệnh đang mở thì nhớ chữ từ đó phải là, và ký tự này.
                let final = engine.displayed
                webEndedWord = nil
                let sent = endWebWord(client, terminator: ch)
                // (Lần sửa lúc hết từ — khôi phục từ tiếng Anh… — nếu có gửi thì đã được ghi vào sổ như mọi chuỗi bộ gõ gửi.)
                if webLine != nil, Self.producesText(ch) {
                    webLineEndWord(webEndedWord ?? final, ch, sent: sent)
                } else {
                    webLine = nil
                }
                if Self.producesText(ch) { webNoteInsert(String(ch)) }
                if webNeedsProof { webShadowWatch(client) }
                return sent
            }
            switch action {
            case .passThrough:
                webLineOwnKey(ch)
                webRecord()
                webNoteInsert(String(ch))
                if webNeedsProof { webShadowWatch(client) }
                return false
            case let .replace(old, new):
                // Từ đây ghi lại mọi thứ từ này đưa vào ô (`webLine`) — kể cả lần sửa bị giữ rồi gửi sau, lần sửa thứ hai, và từ mà
                // phím ĐẦU đã phải sửa (Telex "w" → "ư", `old` rỗng). Gecko: khi lần sửa này được hỏi "ô có phải terminal không".
                // Chromium: khi ô có thể là ô nuốt phím, và mọi phím trước của từ đều đi thẳng (`old` đúng là thứ đang nằm
                // trên dòng lệnh). Dòng này bắt đầu bằng ⏎ ở một terminal thì nó có thể vẫn là terminal ấy, dù ô vừa bị xoá trắng nên trông như một ô thường.
                if webTerminalStrict, webLine == nil, !webWordEdited,
                   webGuessFree ? webTerminalUndecided != nil : client.webMayEatKeys(typedBefore: !old.isEmpty) || webEnteredAt > webUnknownAt {
                    webLine = WebTermLine(line: old, bare: old, typed: old, done: "", doneCount: 0, key: webKeyCount,
                                          mark: client.webLedgerMark.flatMap { $0.at >= old.utf16.count ? ($0.epoch, $0.at - old.utf16.count) : nil })
                }
                let handled = webEdit(old: old, new: new, typed: ch, client)
                if webTerminal { webLine = nil }
                return handled
            }
        }
    }

    /// Đang gõ dở một từ (chưa có dấu cách) mà có click bộ gõ không thấy, và bộ đệm cho biết chắc từ đó KHÔNG còn đứng trước con trỏ: con
    /// trỏ đã sang chỗ khác, ở đầu một từ (đầu ô, sau dấu cách / dấu câu). Chữ gõ tiếp là một từ mới — giữ từ cũ thì cả từ mới đi
    /// nguyên văn ("mot hai ba hoc", click trước "hai", "d9i " ra "mot d9i hai…").
    private func webClickedAway(_ client: TextClient, idle: Bool) -> Bool {
        guard !engine.isEmpty, !untracked, webShadow == nil, webPending == nil, !client.webCacheUnsettled, let chain = web,
              let sel = client.selectedRange(), sel.length == 0 else { return false }
        if sel.location > 0 {
            guard let before = client.text(location: sel.location - 1, length: 1)?.last, !Self.continuesWord(before) else { return false }
        }
        switch webRead(client, word: engine.displayed) {
        case .foreign: return true
        case .lag: return idle && sel.location != chain.caret       // ngừng gõ lâu: bộ đệm không thể còn cũ
        case .current, .moved: return false
        }
    }

    /// Chuỗi đang cần bằng chứng vị trí: có từ đang đi nguyên văn, có từ còn nợ, hoặc đầu chuỗi chưa đáng tin và chưa xác minh.
    private var webNeedsProof: Bool {
        guard let chain = web else { return false }
        return webShadow != nil || webOwedValid != nil || (!chain.proven && !chain.trusted)
    }

    /// `webOwed` còn đúng (vẫn là phần cuối của `webBefore`); không thì bỏ.
    private var webOwedValid: (raw: String, intended: String)? {
        guard let owed = webOwed else { return nil }
        if !owed.raw.isEmpty, webBefore.hasSuffix(owed.raw) { return owed }
        webOwed = nil
        return nil
    }

    /// Thêm chữ vào cuối phần chuỗi trước từ đang gõ (từ vừa xong, ký tự ngăn cách); phần còn nợ dài ra theo.
    private func webAppendBefore(_ text: String) {
        let owed = webOwedValid
        webBefore += text
        if var owed {
            owed.raw += text
            owed.intended += text
            webOwed = owed.raw.utf16.count <= Self.webOwedLimit ? owed : nil
        }
    }

    /// Đã ngừng gõ quá `webIdleBreak`: trang đã có thời gian báo hết (như hẹn giờ cuối của `webShadowWatch`).
    private func webSettled(_ client: TextClient) -> Bool {
        webRested(client)
    }
    private static let webOwedLimit = 48

    /// Các từ còn nguyên văn trên trang, sống lâu hơn chuỗi của chúng (`RawDebt`).
    private var webDebt: RawDebt?
    private var webDebtSerial = 0

    private func webDebtAdd(page: String, wanted: String, starts: Bool = false) {
        guard var debt = webDebt ?? (starts ? RawDebt() : nil) else { return }
        webDebt = debt.add(page: page, wanted: wanted) ? debt : nil
    }

    /// ⌫ lúc còn chữ nguyên văn trên trang: đường gõ chính bỏ phần ấy ở phím này (sửa theo vị trí lúc trang chưa báo là đoán), sổ thì ghi tiếp — trang tự xoá đúng ký tự cuối, theo thứ tự
    /// như mọi phím. (Tới 1.17.0 sổ cũng bị bỏ: trang chậm thì từ có ⌫ nằm lại chữ thô mãi, "vieejt", "hoaf".) Gọi trước khi đường gõ chính xử lý; trả về phần từ nó đang theo dõi, nil:
    /// không có sổ nào.
    private func webDebtBackspace(dropped: Bool) -> String? {
        guard !dropped, !untracked, webPending == nil else { return nil }
        var debt = webDebt ?? RawDebt()
        if webDebt == nil, let owed = webOwedValid, !debt.add(page: owed.raw, wanted: owed.intended) { return nil }
        let word = webShadow ?? engine.displayed
        guard debt.backspace(current: word, keys: word.isEmpty ? nil : engine.typedKeys, options: engine.options) else {
            if webDebt != nil { log?("ô web: ⌫ không ghi vào sổ được (\(word.debugDescription), phím \((engine.typedKeys ?? "?").debugDescription)), bỏ sổ") }
            webDebt = nil
            return nil
        }
        webDebt = debt
        return word
    }
    /// Đường gõ chính vừa nhận lại từ `word` đang nằm ngay trước con trỏ (phím kế tiếp sau ⌫): phần ấy của từ đang dở trong sổ từ giờ do nó theo dõi.
    private func webDebtAdopted(_ word: String) {
        guard webDebt?.open != nil, webDebt?.adopted(word) == false else { return }
        log?("ô web: từ vừa nhận lại (\(word.debugDescription)) không khớp từ đang dở trong sổ, bỏ sổ")
        webDebt = nil
    }
    /// Phím ⌫ đang xử lý đã được ghi vào sổ.
    private var webBackKept = false

    /// Còn từ nguyên văn: xem lại khi tay đã nghỉ — sau lần xem cuối của chính chuỗi (`webShadowWatch`).
    private func webDebtWatch(_ client: TextClient) {
        guard webDebt != nil else { return }
        webDebtSerial &+= 1
        let serial = webDebtSerial
        // (Trang nghẽn thì báo đủ lúc nào không biết trước: xem lại đều, đừng để chữ thô nằm thêm cả giây sau khi nó đã rảnh.)
        for delay in [Self.webIdleBreak + 0.1, 1.6, 2.1, 2.6, 3.2, 4, 5.1, 7, 10.1, 15, 20] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.webDebtSerial == serial else { return }
                self.webPayDebt(client)
            }
        }
    }

    /// Tay đã nghỉ. Ngay trước con trỏ trang báo đúng là mọi chữ của sổ (`webDebt`) rồi tới từ đang gõ: sửa cả đoạn. Không đúng thế thì thôi.
    private func webPayDebt(_ client: TextClient) {
        guard let debt = webDebt, inWeb, !webInKey, !untracked, webPending == nil, !client.webCacheUnsettled, !webSilentField(client) else { return }
        let mark = turn, word = engine.displayed
        var (raw, right) = debt.full(webShadow ?? word, wanted: word)
        guard debt.isOwed || raw != right else {
            webDebt = nil
            return
        }
        guard webTerminalUndecided == nil || client.webTerminal(typedBefore: true, atWordStart: false) == false else { return }
        // (Ô không có con trỏ mà chữ nguyên văn chỉ gồm chữ hoa, dấu cách: xterm.js cũng giữ đúng những thứ ấy. Thay có vùng thì nó in thêm: "DD " ra "DD Đ ".)
        if client.webAmbiguous, raw.utf16.allSatisfy(XtermField.stays) { return }
        webReadSelection(client)
        let n = raw.utf16.count
        guard let sel = webCurrentSelection(client), sel.length == 0, turn == mark else { return }
        guard sel.location >= n, let shown = client.text(location: sel.location - n, length: n), shown.utf16.elementsEqual(raw.utf16) || webRecased(shown, raw, moved: false) else {
            log?("ô web: tay đã nghỉ, trước con trỏ (\(sel.location)) chưa phải là \(raw.debugDescription)")
            // (Sổ ghi theo từ ở ô cũ: các phím vừa gõ thật ra nằm ở đây, sau một chỗ khác.)
            guard turn == mark, webReclaim(client, at: sel.location, webTyped, all: false), turn == mark else { return }
            web?.proven = true
            web?.trusted = true
            _ = webCatchUp(client, settled: false)
            return
        }
        guard !webLooksEmptied(client, sel.location), turn == mark else { return }
        // (Ô tự viết hoa: con số dính liền chữ là một mã, xem `webCountCodes`.)
        var coded = false
        if sel.location == n, !shown.contains(where: { $0.isLowercase }), zip(shown, raw).filter({ $0 != $1 }).count >= 2, engine.options.method == .vni, retyped(raw, codes: false) == right {
            let again = retyped(raw, codes: true)
            (coded, right) = (again != right, again)
            guard right != raw else {
                webDebt = nil
                return
            }
        }
        log?("ô web: tay đã nghỉ, trang cho thấy \(raw.debugDescription) còn nguyên văn — sửa thành \(right.debugDescription)")
        trace?("ô web: tay đã nghỉ mà còn \(n) đơn vị nguyên văn trước con trỏ: sửa lại")
        let start = sel.location - n
        var common = 0
        var oi = raw.startIndex, ni = right.startIndex
        while oi < raw.endIndex, ni < right.endIndex, raw[oi] == right[ni] {
            common += raw[oi].utf16.count
            oi = raw.index(after: oi)
            ni = right.index(after: ni)
        }
        webDebt = nil
        webShadow = nil
        webOwed = nil
        webSerial &+= 1
        webTerminalUndecided = nil
        web = WebChain(caret: start + right.utf16.count, start: start, proven: true, trusted: true, clean: true)
        webBefore = debt.wanted
        if coded {
            engine.reset()
            webBefore = right
        } else if let o = debt.open {
            // Từ có ⌫ ở giữa: đường gõ chính nhận lại nó, gõ thêm thì vẫn là từ ấy.
            if !engine.resume(keys: o.word.typedKeys ?? "", shown: o.word.displayed), !engine.seed(o.word.displayed) {
                engine.reset()
                webBefore += o.word.displayed
            }
        }
        anchor = start + webBefore.utf16.count
        webSetHistory(raw)
        if shown != raw {
            web?.recased = true
            webCaseSeen = (start, Array(shown.utf16), Array(raw.utf16), turn)
        } else {
            webCaseSeen = nil                       // (chữ ở đó đang đúng như đã gõ)
        }
        webReplace(client, location: start + common, length: n - common, with: String(right[ni...]), before: raw[..<oi].last)
        webPush(webBefore + engine.displayed)
    }

    /// Phím `ch` sửa vào từ `engine` đang giữ (không chỉ thêm một chữ).
    private func edits(_ ch: Character) -> Bool {
        let trial = Engine(options: engine.options)
        trial.capsLock = engine.capsLock
        guard trial.seed(engine.displayed), case .replace? = trial.process(ch) else { return false }
        return trial.isSyllable || !Self.merelyAdds(ch, to: engine.displayed, giving: trial.displayed)
    }

    /// Từ đang gõ dở lúc bộ gõ bị gỡ khỏi ô, đúng như trang đang có nó, và lúc phím cuối của nó được gõ. Trang mở ô nhập ngay ở chữ đầu tiên (ô bảng tính của Google Sheets) thì macOS gắn lại bộ gõ giữa từ: ô vừa gắn
    /// có đúng từ ấy ngay trước con trỏ thì vẫn là nó, và trang vừa báo chữ ấy — không có gì phải hỏi, phím dấu kế tiếp sửa ngay. (Tới 1.21.0: "d9" hiện ra bốn phần trăm giây ở đầu mỗi ô.)
    private var webCarry: (text: String, at: Double)?
    private func webCarryOver() {
        guard inWeb, !webTerminal, web != nil, webPending == nil, !untracked else { return }
        let word = webShadow ?? engine.displayed
        if !word.isEmpty { webCarry = (word, webLastKeyAt) }
    }
    private func webCarried(_ client: TextClient, _ location: Int) -> Bool {
        guard webFresh, let c = webCarry, client.currentTime() - c.at < 1, let sel = client.selectedRange(), sel.length == 0, sel.location == location else { return false }
        let n = c.text.utf16.count
        guard location >= n, client.text(location: location - n, length: n) == c.text else { return false }
        return location == n || client.text(location: location - n - 1, length: 1)?.last?.isLetter != true
    }

    private func startWebWord(_ client: TextClient, _ ch: Character, options: EngineOptions, resume: Bool, dropped: Bool = false,
                              left: (pending: Set<Int>, final: Int, several: Bool)? = nil, leftChosen: Bool = false) {
        let started = web?.start, known = web != nil, chainEnd = web?.caret
        webDoubted = false
        defer {
            if web != nil, !known || web?.start != started {
                web?.since = client.currentTime()
                web?.firstKey = webKeyCount
                web?.placed = webFormattedKey == webKeyCount - 1
            }
        }
        engine.options = options
        endDirectWord()
        marked = false
        committed = ""
        preedit = ""
        continueWordOnNextChar = false
        if web != nil, webRested(client), !dropped, webStillBehind(client) {
            // Trang chậm hơn cả lúc nghỉ ấy: bộ đệm chưa phải là thật, chỉ bộ gõ biết trước con trỏ có gì. (Chưa chắc thì lần sửa đầu chờ trang cho thấy chữ
            // vừa gõ: ô tự bỏ một ký tự nó không nhận cũng trông như vậy.)
            web?.proven = false
            web?.trusted = false
            web?.evidenceFrom = (webHistory.last?.text ?? webBefore).utf16.count
            web?.follows = webSuffix
            webWitness = nil
        } else if web != nil, webRested(client) {
            web = nil
            // Vừa ⌫ lùi về một từ rồi ngừng gõ: bộ đệm đã có mọi phím — dựng lại chuỗi từ bộ đệm để gõ tiếp từ đó.
            if resume, !dropped, client.webHoldsText, let sel = client.selectedRange(), sel.length == 0 {
                if webRebuild(client, at: sel.location), webNoCaretToSee(client) { webRawFirst() }
            }
        }
        // Gecko, trình soạn kiểu Slate đang RỖNG ở chỗ con trỏ (`WebChain.hole`): ngay trước con trỏ là ký tự giữ chỗ không bề
        // rộng. Chuỗi cũ (nếu còn — bộ gõ không thấy trang tự xoá ô sau khi gửi tin) không thể đang nằm trước con trỏ: chuỗi mới
        // bắt đầu ở đây, và vị trí thật của nó sẽ lùi một ký tự khi chữ cái đầu vào ô. (Đo trên Zen thật, IME Lab
        // 49720325295: ô Slate rỗng báo con trỏ ở 2 — xuống dòng của đoạn, rồi ký tự giữ chỗ — và vẫn ở 2 sau chữ cái đầu.)
        // (Chuỗi vừa bắt đầu ở chính chỗ trống ấy mà trang chưa báo chữ nào của nó — gõ dồn, trang chậm: vẫn là chuỗi đó.)
        if webGuessFree, let sel = client.selectedRange(), sel.length == 0, sel.location >= 1, !(web.map { $0.hole && $0.start == sel.location } ?? false),
           client.text(location: sel.location - 1, length: 1) == "\u{FEFF}" {
            webNextExpect = nil
            startWebChain(at: sel.location, trusted: true, clean: true)
            web?.hole = true
            webNoteSuffix(client, at: sel.location)
            return
        }
        guard let chain = web else {
            // Đầu chuỗi đọc từ bộ đệm: tin khi đã ngừng gõ lâu và không có click / phím tắt bộ gõ không thấy ngay trước — hoặc khi
            // chuỗi trước kết thúc lúc bộ đệm đã theo kịp (`webLeft`) mà nay bộ đệm báo con trỏ ở chỗ khác: trang đã báo tác dụng
            // của phím kết thúc chuỗi đó (⌥⌫ / ⌘⌫ xoá chữ, mũi tên dời con trỏ…), không còn gì chưa báo.
            let chosen = client.selectedRange(), known = chosen?.location, location = known ?? 0
            // (Gecko, đã gõ chữ vào ô này mà nó chưa từng hiện chữ nào: con trỏ trong bộ đệm là chỗ từ TRƯỚC các phím ấy — trang đang đứng hình, tay nghỉ bao lâu
            // cũng vậy —, hay chẳng nói lên gì — terminal vẽ trong trang. Tin nó thì phần dọn của lần sửa rơi vào giữa chữ cũ, và ô giữ lại cả ký tự mồi.)
            if webFresh, !dropped, known != nil, chosen?.length == 0, webCarryOver(client, at: location) { return }
            let idle = webRested(client), blind = webGuessFree && (client.webOwesText || known == nil)
            var trusted = idle && !dropped && !blind
            var clean = idle && !blind
            if webMovedTo == location, !dropped {
                trusted = true
                clean = true
            }
            // Chromium, trình soạn kiểu Slate đang rỗng (`WebChain.hole`): chữ đầu tiên gõ vào thay ký tự giữ chỗ, đầu chuỗi lùi một ký tự. Rào sau chữ ấy cho biết
            // điều đó; phím dấu tới trước câu trả lời (5 ms sau) mà tin chỗ này thì "d9" ra "dđ" (IME Lab 51473883356, Helium).
            let holed = !webGuessFree && location >= 1 && client.text(location: location - 1, length: 1) == "\u{FEFF}"
            if let left {
                if !left.pending.contains(location) {
                    clean = true                                 // trang đã báo hết chuỗi cũ lẫn tác dụng của phím đó
                    if !dropped, !left.several { trusted = true }
                } else if location == left.final {
                    clean = true                                 // chỉ còn tác dụng của phím đó là có thể chưa báo
                    if leftChosen, !left.several, !dropped, chosen?.length == 0 { trusted = true }          // … và nó cũng đã được báo: chỗ bôi đen không còn
                } else if webGuessFree {
                    trusted = false                              // trang còn đang báo dở chuỗi cũ, dù tay đã nghỉ lâu: nó chậm hơn thế
                    clean = false
                }
            }
            // (⌘A rồi gõ đè lên: cả ô đang bôi đen từ đầu, chữ gõ vào chắc chắn đứng ở đầu ô.)
            if !dropped, location == 0, let chosen, webChosenSince(chosen) { (trusted, clean) = (true, true) }
            if holed { trusted = false }
            // (Gecko, bộ gõ vừa được gắn vào ô: các phím trước đó là của ô cũ, không phím nào của ô này còn trên đường tới trang. Gecko không đoán chữ, nên trang báo chữ đầu tiên của chuỗi là đủ
            // chắc chỗ của nó. Tới 1.20 bấm sang ô khác rồi gõ ngay thì "cu5" hiện ra tới tận phím kế tiếp.)
            if webGuessFree, webFresh, !dropped, !blind { clean = true }
            // Chữ sẵn có trước con trỏ: gõ tiếp nó, nếu nó thật sự còn ở đó — bộ gõ vừa được gắn vào ô, con trỏ trong bộ đệm đã đổi từ sau phím / click
            // không biết tác dụng gần nhất, hay chưa đổi mà chắc chữ vẫn còn.
            let moved = webFresh || (chainEnd ?? webUnknownCaret).map { $0 != location } ?? false
            // (Vừa được gắn vào ô ở Chromium: trang có thể đã tự xoá ô mà bộ đệm chưa biết. Con trỏ trên màn hình thường cho biết; không thì lần sửa đầu
            // sau một chữ gõ thêm chờ trang trả lời.)
            let placed = webGuessFree ? nil : webPlaceHolds(client, location)
            let unsure = !webGuessFree && webFresh, holds = unsure || placed == false ? placed : true, gone = holds == false || webGoneAt == location
            // (Nghỉ tay lâu ở một ô không cho biết con trỏ đang ở đâu trên màn hình: chữ ấy còn hay không thì chẳng gì cho biết. Phím sửa vào nó đi nguyên văn trước.)
            let unseen = idle && placed == nil && webNoCaretToSee(client)
            // (Sau ⏎ mà con trỏ còn ở giữa chuỗi vừa gõ thì trang chưa xử lý xong chuỗi ấy: chỗ đó không phải chỗ người dùng đang đứng.)
            let behind = webNextExpect == "\n" && left.map { $0.pending.contains(location) && $0.final != location } ?? false
            let carried = !dropped && webCarried(client, location)
            if carried || !gone, !behind, !webEntered.contains(location), moved || webStillThere(client, location),
               webAdopt(client, at: location, ch, trusted: carried || (trusted && moved) || webMoveReported(client), clean: clean || carried, asks: !carried && (unsure || unseen),
                        vouched: carried || (holds == true && !unseen)) {
                // (Hay nghỉ đã lâu mà con trỏ không ở cuối chuỗi vừa gõ: trang tự xoá trắng ô thì con số ấy không đổi.)
                web?.visited = webMovedTo == location || (idle && !webFresh && (chainEnd ?? webUnknownCaret).map { $0 != location } ?? false)
                return
            }
            // Chromium: đầu chuỗi đọc sau một lúc nghỉ, giữa một ô đã có chữ, mà không có gì cho thấy chữ ấy còn đó — trang tự xoá trắng ô bằng script
            // (tin nhắn vừa gửi) thì trình duyệt không được báo, bộ đệm vẫn là chữ cũ. Sửa theo vị trí ấy là lần sửa rơi ra ngoài ô và mất: "đẳng" ra
            // "dang" (IME Lab 51282505660, máy bận). Vị trí chưa đáng tin: chờ trang trả lời.
            // (Ngay sau ⏎ cũng vậy: ô chat nhận ⏎, báo con trỏ ở dòng mới, rồi mới tự xoá.)
            if trusted, !webGuessFree, location > 0, webMovedTo != location, (idle && left == nil) || webNextExpect == "\n", webSettles || gone,
               webGoneAt == location || webPlaceHolds(client, location) != true {
                trusted = false
            }
            if idle, !webGuessFree, (webPlace ?? webPlaceBefore)?.caret != location, let place = client.webCaretPlace { webNotePlace(location, place, holds: client.webHoldsText) }
            startWebChain(at: location, trusted: trusted, clean: clean, told: !webGuessFree && trusted && location > 0 && (idle || webMovedTo == location))
            web?.joins = webDoubted
            webNoteSuffix(client, at: location)
            web?.follows = webSuffix
            return
        }
        let text = webHistory.last?.text ?? webBefore
        // Gõ liền: từ mới bắt đầu ở con trỏ của bộ gõ — trừ khi trang báo con trỏ ở chỗ khác mà không phải trạng thái cũ của
        // chuỗi (trang chậm, kể cả trước các ⌫: con trỏ báo có thể ở SAU chỗ của bộ gõ): có chữ bộ gõ không biết (dán bằng
        // chuột, gợi ý được chọn…) hay người dùng đã click chỗ khác (Chromium không đưa click cho bộ gõ). Bắt đầu chuỗi mới ở
        // đó (chưa có bằng chứng: lần sửa đầu chờ trang báo).
        // (Chuỗi chưa đáng tin, chưa xác minh thì vị trí của nó có thể lệch — không so được với con trỏ bộ đệm báo: bộ đệm cho
        // thấy chính chữ của chuỗi, trọn hay một phần đầu, ngay trước con trỏ của nó thì vẫn là chuỗi này, trang chỉ đang báo
        // chậm — giữ chuỗi, có bằng chứng thì các từ còn nguyên văn của nó được sửa cả.)
        let sel = client.selectedRange()
        if let sel, sel.length == 0, sel.location == chain.caret { webNoteCaret(sel.location - chain.start) }
        if let sel, sel.length == 0, sel.location != chain.caret, !webSilentField(client),
           !webCacheIsOlder(client, sel.location, chain: chain, model: text),
           chain.proven || chain.trusted || (webSight(client, raw: text) == nil && !webBarelyIn(client, sel.location, raw: text)) {
            webNextExpect = nil
            // Bộ đệm không còn là một trạng thái của chuỗi cũ: trang đã báo một việc bộ gõ không biết — mà trang báo theo thứ tự,
            // nên mọi phím của chuỗi cũ đã được báo trước đó (không còn phím cũ nào chưa báo: `clean`). Chỉ đúng khi vị trí của
            // chuỗi cũ là thật: chuỗi cũ chưa đáng tin, chưa xác minh thì "không khớp" có thể chỉ vì chính nó nằm sai chỗ, bộ
            // đệm vẫn còn đang báo dần các phím cũ (trang chậm vài phím: "la2 a1" ra "lá a1" — dấu rơi vào từ trước).
            if webAdopt(client, at: sel.location, ch, trusted: webMoveReported(client), clean: chain.proven || chain.trusted) {
                web?.visited = true
                return
            }
            startWebChain(at: sel.location, trusted: chain.trusted && !dropped, clean: chain.proven || chain.trusted, told: !webGuessFree && (chain.proven || chain.trusted))
            web?.joins = webDoubted
            webNoteSuffix(client, at: sel.location)
            web?.follows = webSuffix
            return
        }
        // Chromium: đã gõ xong ít nhất một từ mà ô lại trống như lúc đầu. Trang đứng hình từ trước chữ đầu tiên, hay nó vừa tự đặt lại ô (trang luyện gõ)? Hỏi nó ngay sau phím này.
        if !webGuessFree, !dropped, !chain.told, let sel, sel.length == 0, sel.location == chain.start, chain.caret - chain.start >= 2, chain.right.isEmpty, webShadow == nil, webPending == nil { webDoubt = true }
        anchor = chain.caret
        webBefore = text
        if resume {
            // ⌫ vừa lùi tới cuối một từ (của chuỗi, bộ gõ biết chắc chữ): gõ tiếp từ đó. Chỉ khi thấy trọn từ (có ký tự không
            // phải chữ trước nó trong chuỗi, hay chuỗi bắt đầu ở đầu ô).
            var run = String(text.reversed().prefix(while: { $0.isLetter }).reversed())
            // (Qua `WebChain.wall` thì chỉ phần gõ sau nó là chắc; sổ các từ đã gõ cũng chỉ còn phần ấy.)
            let walled = webSilentField(client) && chain.wall.map({ chain.caret - run.utf16.count < $0 }) ?? false
            if walled, let wall = chain.wall { run = String(decoding: Array(run.utf16).suffix(max(0, chain.caret - wall)), as: UTF16.self) }
            if let known = resumeKnownWord(in: text) {
                anchor = chain.caret - known.utf16.count
                webBefore = String(text.dropLast(known.count))
                adopted = Adopted(known)                           // chữ gõ thêm mà không hợp thành từ ấy là một từ mới (`process`)
                webDebtAdopted(known)
                log?("ô web: gõ tiếp từ \(known.debugDescription) sau ⌫")
            } else if !run.isEmpty, walled || run.count < text.count || webStartsAtWord(client, chain), let word = seedEnd(of: run) {
                adopted = Adopted(word)
                anchor = chain.caret - word.utf16.count
                webBefore = String(text.dropLast(word.count))
                webDebtAdopted(word)
                log?("ô web: gõ tiếp từ \(word.debugDescription) sau ⌫")
            }
        }
        trimWebChain()
    }

    /// Ngay trước đầu chuỗi không có chữ nào (đầu ô, đầu dòng, sau dấu cách…): từ đầu tiên của chuỗi là trọn một từ. (Phím của chuỗi không đụng tới phần ấy, bộ đệm
    /// cũ vẫn đúng. Tới 1.15.7 chỉ biết đầu ô: từ đầu của dòng thứ hai trở đi mà ⌫ một chữ rồi gõ dấu là ra "lớ2".)
    private func webStartsAtWord(_ client: TextClient, _ chain: WebChain) -> Bool {
        guard chain.start > 0 else { return true }
        guard let before = client.text(location: chain.start - 1, length: 1)?.last else { return false }
        return !Self.continuesWord(before)
    }

    /// Gecko: việc gần nhất có thể đã dời con trỏ mà bộ gõ không tính được (mũi tên, click, phím tắt…) đã qua đủ lâu để trang báo chỗ mới của nó —
    /// chỉ khi vừa thấy trang này báo kịp trong ngần ấy thời gian (`webLive`). (Chromium thì hỏi được trang: `webSettleSoon`.)
    private func webMoveReported(_ client: TextClient) -> Bool {
        guard webGuessFree, webLive else { return false }
        let now = client.currentTime()
        return (webInKey ? min(keyPressedAt ?? now, now) : now) - webUnknownAt >= Self.webMoveReport
    }
    /// Trang bình thường báo trong một hai nhịp vẽ (17–33 ms).
    private static let webMoveReport = 0.15
    /// Ở lần xem gần nhất lúc tay nghỉ (`webLookAfter`), trang đã báo kịp phím cuối.
    private var webLive = false

    /// Trình soạn rỗng kiểu Slate (`WebChain.hole`), trang báo chậm vài phím: chỗ ký tự giữ chỗ giờ là đúng chữ cái đầu của chuỗi — nó đã thay ký tự ấy.
    /// Chuỗi bắt đầu ở đó, chắc chắn.
    private func webFillHole(_ client: TextClient) {
        guard let chain = web, chain.hole, chain.start > 0, let first = webHistory.last?.text.first.map({ String($0) }), first.utf16.count == 1 else { return }
        let mark = turn
        guard client.text(location: chain.start - 1, length: 1) == first, turn == mark else { return }
        log?("ô web: chữ cái đầu đã thay ký tự giữ chỗ — chuỗi bắt đầu ở \(chain.start - 1)")
        web?.start -= 1
        web?.caret -= 1
        web?.hole = false
        web?.proven = true
        anchor -= 1
    }

    /// Bỏ phần đầu chuỗi đã xa (giữ `webWindow` đơn vị UTF-16 trước từ đang gõ).
    private func trimWebChain() {
        guard var chain = web, webBefore.utf16.count > Self.webWindow else { return }
        var drop = 0, chars = 0
        for ch in webBefore {
            if webBefore.utf16.count - drop <= Self.webWindow { break }
            drop += ch.utf16.count
            chars += 1
        }
        let prefix = String(webBefore.prefix(chars))
        chain.start += drop
        chain.trimmed += drop
        chain.evidenceFrom = max(0, chain.evidenceFrom - drop)
        web = chain
        webBefore.removeFirst(chars)
        webHistory = webHistory.filter { $0.text.hasPrefix(prefix) }
        for i in webHistory.indices { webHistory[i].text.removeFirst(chars) }
    }

    // MARK: Trang tự đổi hoa thường

    /// `shown` là `ours` mà vài chữ đã đổi hoa thường, tất cả cùng một chiều (thường thành hoa: biểu mẫu "HỌ VÀ TÊN", ô họ tên viết hoa chữ đầu từ; hoa thành thường: ô tên đăng nhập).
    /// Hai chiều lẫn lộn thì có thể chỉ là chữ trình duyệt đoán, xếp ngược ("Aa" thấy thành "aA"); cùng một chiều thì số chữ hoa đã khác đi: chính trang đã đổi.
    private static func recased(_ shown: String, _ ours: String) -> Bool {
        guard shown.utf16.count == ours.utf16.count, shown.count == ours.count else { return false }
        var up = false, down = false
        for (page, mine) in zip(shown, ours) where page != mine {
            if String(page) == mine.uppercased() { up = true } else if String(page) == mine.lowercased() { down = true } else { return false }
        }
        return up != down
    }
    /// `moved`: tìm thấy ở một chỗ KHÁC chỗ bộ gõ nhớ. Ở đó có sẵn chữ chỉ khác một chữ hoa là chuyện thường ("đẳng", ⏎, "Nguyễn": "ng" của dòng trước từng bị nhận là "Ng" vừa gõ), nên phải đã thấy
    /// trang đổi hoa thường ngay ở chuỗi này, hay từ hai chữ trở lên cùng thành hoa.
    private func webRecased(_ shown: String, _ ours: String, moved: Bool) -> Bool {
        guard Self.recased(shown, ours) else { return false }
        if moved, web?.recased != true {
            let changed = zip(shown, ours).filter { $0 != $1 }
            guard changed.count >= 2, changed.allSatisfy({ String($0) == $1.uppercased() }) else { return false }
        }
        webCaseNoted(shown, ours)
        return true
    }
    private func webCaseNoted(_ shown: String, _ ours: String) {
        web?.recased = true
        web?.capitals = !shown.contains { $0.isLowercase } && zip(shown, ours).filter { $0 != $1 }.count >= 2
    }
    /// Từ đang gõ là từ ĐẦU của một ô viết hoa mọi chữ: chữ dính số ở đó thường là một mã ("giam20" ở ô mã giảm giá). Từ sau trở đi thì là tên, địa chỉ. (Trình soạn tự sửa "vn" thành "VN", hay
    /// viết hoa đầu câu, thì không phải ô như vậy.)
    private func webTakesCodes(after before: String) -> Bool { web.map { $0.capitals && $0.start == 0 } ?? false && !before.contains { $0.isLetter } }
    private func webMatches(_ shown: String, _ ours: ArraySlice<UInt16>, moved: Bool = true) -> Bool {
        Array(shown.utf16) == Array(ours) || webRecased(shown, String(decoding: ours, as: UTF16.self), moved: moved)
    }

    /// Chữ trang có ở đó, mà những chữ của CHUỖI trang chỉ đổi hoa thường thì trả về đúng như đã gõ. Ở Chromium trang đặt lại ô thành chữ hoa sau mỗi phím thì chữ trên trang không bao giờ là
    /// chữ bộ gõ nhớ, nên tới 1.19 phím dấu ở đó đi nguyên văn ("XIN CHA2O"). Gấp ngay ở chỗ đọc thì mọi phép so bên dưới vẫn là so bằng, và không phải nhớ gì về ô: con trỏ sang ô khác thì
    /// đọc ra chữ khác. Phải khớp TRỌN một trạng thái của chuỗi, từ đầu chuỗi; sau nó có thể còn chữ trình duyệt đoán, vẫn như đã gõ. Chữ đúng y một trạng thái (kèm chữ đoán) thì để nguyên: gõ "O",
    /// ⌫, "o" mà thấy "O" là trang chậm.
    private func webText(_ client: TextClient, _ location: Int, _ length: Int) -> String? {
        guard let shown = client.text(location: location, length: length) else { return nil }
        webCaseGone(shown, location)
        guard let chain = web, location >= chain.start, shown.contains(where: { $0.isCased }) else { return shown }
        let from = location - chain.start, to = from + shown.utf16.count
        let now = webBefore + (webShadow ?? webPending?.old ?? engine.displayed)
        func part(_ text: String) -> [UInt16]? {
            let all = Array(text.utf16)
            return all.count >= to ? Array(all[from..<to]) : nil
        }
        if part(now + chain.right) == Array(shown.utf16) { return shown }
        // (Đọc giữa chuỗi: chỉ khi đoạn ấy đúng là chữ của một trạng thái đã đổi hoa thường thì mới hỏi thêm từ đầu chuỗi. Ở ô thường không bao giờ có câu hỏi nào thừa.)
        if from > 0 {
            let whole = [now + chain.right] + webHistory.map { $0.text + $0.right }
            guard whole.contains(where: { part($0).map { Self.recased(shown, String(decoding: $0, as: UTF16.self)) } ?? false }) else { return shown }
        }
        guard let page = from == 0 ? shown : client.text(location: chain.start, length: to) else { return shown }
        let all = Array(page.utf16), guess = Array((webLastInsert ?? "").utf16)
        guard all.count == to else { return shown }
        // (Chữ của trạng thái, và độ dài phần đứng trước con trỏ.)
        let states = ([(now, chain.right)] + webHistory.reversed().map { ($0.text, $0.right) }).flatMap { text, right -> [(units: [UInt16], left: Int)] in
            let left = Array(text.utf16)
            return right.isEmpty ? [(left, left.count)] : [(left + Array(right.utf16), left.count), (left, left.count)]
        }.filter { !$0.units.isEmpty && $0.units.count <= to }
        if states.contains(where: { all.starts(with: $0.units) && ($0.units.count == to || Array(all[$0.units.count...]) == guess) }) { return shown }
        var caret: Int?
        for state in states.sorted(by: { $0.units.count > $1.units.count }) where Self.recased(String(decoding: all[..<state.units.count], as: UTF16.self), String(decoding: state.units, as: UTF16.self)) {
            // Chữ vừa gõ phải đứng TRƯỚC con trỏ. ("a" vừa gõ, trang chưa làm tới, mà ngay sau con trỏ có sẵn một chữ "A": từng tưởng là chữ ấy đã được viết hoa.)
            caret = caret ?? client.selectedRange().map { $0.location - chain.start } ?? -1
            // Mới có MỘT chữ thì chữ gõ sau mà trình duyệt đoán vào đúng chỗ ấy ("N", rồi "n" của "Nguyễn") trông y như vậy: chỉ khi chuỗi này đã có bằng chứng, hay trang đã làm xong mọi phím.
            // (Gecko không đoán chữ nào.)
            guard let caret, caret >= state.left, state.units.count > 1 || chain.recased || webGuessFree || client.webAnsweredAll else { continue }
            // (Gecko, ngay sau ⏎: trang chưa báo kịp thì đầu chuỗi còn là đầu của dòng TRƯỚC, mà dòng ấy có khi mở bằng đúng chữ ấy viết hoa — "Dạ", ⏎, "đúng" từng ra "Đúng rồi ạ⏎d". Ở đầu ô thì không
            // gì phân biệt được hai dòng; ở chỗ khác thì trang phải cho thấy dấu xuống dòng ngay trước nó.)
            if webGuessFree, chain.expectBefore == "\n", !chain.recased, chain.start == 0 || !webStartMatches(client, chain, at: chain.start) { continue }
            webCaseNoted(String(decoding: all[..<state.units.count], as: UTF16.self), String(decoding: state.units, as: UTF16.self))
            webCaseSeen = (chain.start, all, state.units + all[state.units.count...], turn)
            return String(decoding: (state.units + all[state.units.count...])[from..<to], as: UTF16.self)
        }
        return shown
    }
    /// Vừa biết ô viết hoa mọi chữ mà phần chữ còn nằm nguyên phím đã được tính như ở ô thường ("giam20" đáng ra "giam"): tính lại, con số ấy là một mã.
    private func webCountCodes() {
        guard engine.options.method == .vni else { return }
        if webShadow != nil, webTakesCodes(after: webBefore), let keys = engine.typedKeys, retyped(keys, codes: false) == engine.displayed, retyped(keys, codes: true) != engine.displayed {
            engine.reset()
            engine.codes = true
            for c in keys { _ = engine.process(c) }
        }
        if let owed = webOwedValid, webTakesCodes(after: String(webBefore.dropLast(owed.raw.count))), retyped(owed.raw, codes: false) == owed.intended {
            webOwed = (owed.raw, retyped(owed.raw, codes: true))
        }
    }
    /// Chữ trang và chữ đã gõ ở cùng một chỗ (từ `start`), đọc trong lượt `turn` này: chúng khác nhau ở hoa thường.
    private var webCaseSeen: (start: Int, page: [UInt16], mine: [UInt16], turn: Int)?
    /// Giờ trang cho thấy chữ khác ở đúng chỗ ấy (nó vừa báo kịp, hay con trỏ đã sang ô khác): lần thấy trước không còn nói lên gì. ("Ông áy", click lúc trang khựng, "ông" ở ô thường từng ra "Ông".)
    private func webCaseGone(_ shown: String, _ location: Int) {
        guard let seen = webCaseSeen else { return }
        let lo = max(location, seen.start), hi = min(location + shown.utf16.count, seen.start + seen.page.count)
        if lo < hi, !seen.page[(lo - seen.start)..<(hi - seen.start)].elementsEqual(Array(shown.utf16)[(lo - location)..<(hi - location)]) { webCaseSeen = nil }
    }
    /// Trang viết hoa mà còn bỏ luôn dấu (tên trên thẻ: "NGUYEN VAN A"): tay đã nghỉ mà ô vẫn vậy thì đó là trọn chữ của chuỗi, không phải trang chưa làm xong lần sửa cuối.
    private func webShowsBare(_ client: TextClient, _ location: Int, _ text: [UInt16]) -> Bool {
        guard web?.recased == true, let shown = client.text(location: location, length: text.count) else { return false }
        func bare(_ s: String) -> [Character] { s.lowercased().map { c in VTable.decompose[c].map { Character(UnicodeScalar($0.char.base)) } ?? c } }
        return bare(shown) == bare(String(decoding: text, as: UTF16.self))
    }
    /// `text` sắp thay cho [location, +length): chữ trang đang có ở đó đã bị trang đổi hoa thường thì chữ mới theo đúng kiểu ấy. (Ô chỉ viết hoa chữ đầu từ, bằng `\b\w`, không tự viết
    /// hoa "à", "đ" thay vào.) Theo chữ đã đọc lúc so trong chính lượt này: tới đây không hỏi ô gì nữa, phím chen vào giữa câu hỏi thì lần sửa đi hai lần.
    private func webInPageCase(_ text: String, _ location: Int, _ length: Int) -> String {
        guard let seen = webCaseSeen, seen.turn == turn, length > 0, location >= seen.start, location + length <= seen.start + seen.page.count else { return text }
        let range = (location - seen.start)..<(location - seen.start + length)
        let page = Array(String(decoding: seen.page[range], as: UTF16.self)), mine = Array(String(decoding: seen.mine[range], as: UTF16.self))
        guard page != mine, page.count == mine.count else { return text }
        // (Chữ mới dài hơn thì phần dư viết như đã gõ: "Á", rồi h: "Ash".)
        return text.enumerated().map { i, ch in
            i >= page.count || page[i] == mine[i] ? String(ch) : String(page[i]) == mine[i].uppercased() ? ch.uppercased() : ch.lowercased()
        }.joined()
    }

    /// So bộ đệm của Chromium với chữ của chuỗi (`webBefore` + từ đang gõ `word`).
    private func webRead(_ client: TextClient, word: String) -> WebRead {
        guard let chain = web, let sel = client.selectedRange() else { return .lag }

        let model = webBefore + word
        let base = chain.start
        webTail = 0
        webMovedTail = 0
        if chain.proven, webShowsComposed(client, sel) { return .lag }
        if sel.length == 0, webEchoTransient(client, at: sel.location, model: model) { return .lag }
        if sel.length > 0 {
            // Vùng bôi đen bắt đầu đúng ở con trỏ của chuỗi, chữ trước nó đúng là trọn chuỗi, và trong các trạng thái bộ đệm còn
            // có thể cho thấy chỉ trạng thái mới nhất có đúng chữ đó: trang đã báo kịp và đang bôi đen một gợi ý tự điền ngay
            // sau chữ vừa gõ. (Vùng bôi đen chỉ đến từ báo cáo của trang — Chromium tự đoán thì con trỏ không kèm vùng chọn.)
            if sel.location == chain.caret, sel.location - base == model.utf16.count,
               let t = model.isEmpty ? "" : webText(client, base, model.utf16.count), t == model,
               let last = webHistory.last, last.text == model,
               webHistory.filter({ $0.serial >= webSeen && $0.text == model }).count == 1 {
                webSeen = last.serial
                webGapSerial = nil
                webTail = sel.length
                webTailStates = webStateCount
                return .current
            }
            // Đang giữa lần sửa của bộ gõ (trang chọn vùng thay, chưa báo lần sau), hay gợi ý tự động bôi đen sau từ.
            let longest = max(webHistory.map { $0.text.utf16.count }.max() ?? 0, model.utf16.count)
            if sel.location >= base, sel.location <= base + longest { return .lag }
            return webMoved(client, sel, word)
        }
        if !webGuessFree, chain.filler > 0, !model.isEmpty, base >= chain.filler, sel.location == base - chain.filler + model.utf16.count,
           client.text(location: base - chain.filler, length: model.utf16.count) == model {
            // Trang đã bỏ các ký tự vô hình đứng trước chuỗi, và vừa báo lại trọn chuỗi ở chỗ mới.
            trace?("ô web: trang đã bỏ ký tự giữ chỗ trước chuỗi — chuỗi lùi lại \(chain.filler)")
            web?.start -= chain.filler
            web?.caret -= chain.filler
            anchor -= chain.filler
            web?.filler = 0
            webAccept(model)
            webGapSerial = nil
            return .current
        }
        let m = sel.location - base
        guard m >= 0 else { return webSilent(client) ? .lag : webMoved(client, sel, word) }
        if m == 0, model.isEmpty { return .current }
        guard let t = m == 0 ? "" : webText(client, base, m) else {
            return m == model.utf16.count ? .current : .lag
        }
        if t == model {
            if let gs = webGapSerial, (webHistory.last?.serial ?? 0) <= gs { return .lag }   // chưa có gì sau click
            webAccept(t)
            webNoteSuffix(client, at: sel.location)
            webGapSerial = nil
            return .current
        }
        // Trình soạn rỗng kiểu Slate (`WebChain.hole`): con trỏ vẫn ở đầu chuỗi mà ngay trước nó đã là đúng chữ của chuỗi —
        // chữ cái đầu đã thay ký tự giữ chỗ. Chuỗi bắt đầu ở đó. (Còn thấy ký tự giữ chỗ: trang chưa báo — "chậm" như thường.)
        if chain.hole, m == 0, webBefore.isEmpty, !word.isEmpty {
            let n = word.utf16.count
            if base >= n, client.text(location: base - n, length: n) == word {
                webMovedTail = 0
                return .moved(base - n)
            }
        }
        if webAcceptOlder(client, t, location: sel.location, m: m, model: model) { return .lag }
        // Gecko, sổ dòng lệnh đang mở (ô trông như ô nuốt phím từ đầu chuỗi, chưa có kết luận) và bộ đệm VẪN chưa có chữ nào:
        // trang chưa báo gì kể từ đầu chuỗi — "chậm", dù đã qua bao nhiêu phím (`webLagLimit` là cho trang có báo). Terminal vẽ
        // trong trang không bao giờ báo; coi là "chữ lạ" thì phiên gõ bỏ từ, bỏ luôn sổ, và các từ đã gõ không còn được sửa
        // lại khi có kết luận. Ô thường mà trang đứng hình lâu như vậy thì các lần sửa gửi theo thứ tự vẫn rơi đúng chỗ (đầu
        // chuỗi là đầu một ô rỗng).
        if webGuessFree, webLine != nil, base == 0, m == 0, (client.text(location: 0, length: 1) ?? "").isEmpty { return .lag }
        if webSilent(client) || webShowsBeforeShift(client, sel.location) { return .lag }
        return webMoved(client, sel, word)
    }

    /// Chromium, sổ dòng lệnh đã mở từ một phím TRƯỚC và từ đó trang chưa báo gì (trang báo thì sổ bị bỏ ở đầu phím sau; trong phím này
    /// thì hỏi bộ theo dõi): bộ đệm chỉ là chữ trình duyệt tự đoán — ở ô nuốt phím các lần chèn chồng lên nhau, lần mới nằm trước lần
    /// cũ, trông như chữ lạ. Đó là "chậm", không phải chữ người khác gõ: bỏ từ (đọc lại,
    /// đi nguyên văn) là mất luôn chữ định gõ, dòng lệnh không còn sửa lại được khi có bằng chứng.
    private func webSilent(_ client: TextClient) -> Bool {
        guard webTerminalStrict, !webGuessFree, let l = webLine, l.key < webKeyCount else { return false }
        return client.webPageSilent()
    }

    /// Gecko, ô đang được dò (`TextClient.webEcho`): bộ đệm cho thấy ĐÚNG chữ cái của lần dò vừa chốt, một mình ở đầu ô, con
    /// trỏ ngay sau nó — trong khi chuỗi của bộ gõ là chữ khác (có chữ gõ trước chữ cái ấy, hay sau nó). Trang báo theo thứ
    /// tự nên ô thường không ở trạng thái đó (chữ gõ trước phải nằm trước nó); terminal vẽ trong trang thì có, trong một nhịp
    /// vẽ giữa lúc nó nhận chữ cái và lúc nó xoá trắng ô nhập. Đó không phải "chữ lạ" để đọc lại từ (đọc lại là sửa trên
    /// chính chữ cái sắp biến mất: "to6i" ra "to6ôô", và sổ dòng lệnh bị bỏ — bài thử `testAnyTypingRhythmEndsWithACorrectLine`)
    /// mà là trang đang "chậm" như thường: phiên gõ làm đúng như khi không có lần dò.
    private func webEchoTransient(_ client: TextClient, at location: Int, model: String) -> Bool {
        guard webGuessFree, let echo = client.webEcho, !echo.isEmpty, location == echo.utf16.count, model != echo,
              client.text(location: 0, length: location) == echo,
              (client.text(location: location, length: 1) ?? "").isEmpty else { return false }
        return true
    }

    /// Bộ đệm (con trỏ ở `location`, khác chỗ của bộ gõ) cho thấy một trạng thái gần đây của chuỗi: trang chậm.
    /// (Kể cả các trạng thái trước lúc `webFiller` dời cả chuỗi: trang chậm thì bộ đệm còn cho thấy chúng, ở chỗ cũ.)
    private var webShifted: (start: Int, texts: [String], at: Double)?
    private func webShowsBeforeShift(_ client: TextClient, _ location: Int) -> Bool {
        guard let old = webShifted, client.currentTime() - old.at < 1.5, location >= old.start, let shown = location == old.start ? "" : client.text(location: old.start, length: location - old.start) else { return false }
        let guess = webLastInsert ?? ""
        return old.texts.contains { $0 == shown || (!guess.isEmpty && $0 + guess == shown) }
    }
    private func webCacheIsOlder(_ client: TextClient, _ location: Int, chain: WebChain, model: String) -> Bool {
        if webEchoTransient(client, at: location, model: model) || webShowsBeforeShift(client, location) { return true }
        let m = location - chain.start
        guard m >= 0 else { return false }
        guard let t = m == 0 ? "" : webText(client, chain.start, m) else { return true }
        return webAcceptOlder(client, t, location: location, m: m, model: model)
    }

    /// Bộ đệm có cả phần chuỗi SAU con trỏ (`model` từ vị trí `m`): trang đã xử lý những chữ đó nên không chậm — con trỏ lùi vì
    /// người dùng click / kéo chọn (Chromium không đưa chuột cho bộ gõ). Trang chậm thì sau con trỏ chỉ là chữ có sẵn từ trước.
    private func webShowsRest(_ client: TextClient, _ location: Int, m: Int, model: String) -> Bool {
        let mu = Array(model.utf16)
        guard m >= 0, m < mu.count, let after = webText(client, location, mu.count - m) else { return false }
        guard Array(after.utf16) == Array(mu[m...]) else { return false }
        // Chữ đó cũng là phần đầu của chữ có sẵn sau chỗ gõ: có thể chỉ là trang chậm (bộ đệm chưa có các chữ vừa gõ) — không chắc.
        return !webSuffix.hasPrefix(after)
    }

    /// Các trạng thái của chuỗi trong `webLagLimit` phím gần nhất (tính theo phím, không theo số trạng thái).
    private var webRecent: ArraySlice<WebState> {
        let from = webKeyCount - webLagLimit
        let i = webHistory.lastIndex { $0.key < from }.map { $0 + 1 } ?? webHistory.startIndex
        // Giữ ít nhất trạng thái mới nhất trước phím cũ nhất trong cửa sổ (trang chậm đúng `webLagLimit` phím).
        return webHistory[max(webHistory.startIndex, i - 1)...]
    }

    /// Chữ bộ đệm cho thấy (từ đầu chuỗi tới con trỏ) là một trạng thái gần đây của chuỗi, không cũ hơn `webSeen`: đúng một
    /// trạng thái (trang báo chậm — mỗi phím là một trạng thái, kể cả trước các ⌫), hay trạng thái + chữ của lần chèn gần nhất
    /// (Chromium tự đoán từ vị trí báo lần cuối). Trả về số thứ tự nhỏ nhất của trạng thái trang có thể đang ở. Không nhận "phần
    /// đầu của một trạng thái" (click lùi vào giữa văn bản cũng trông như vậy) hay trạng thái + chữ khác (trang tự đổi chữ).
    /// `guess`: khớp được theo dạng Chromium tự đoán (trạng thái + chữ chèn gần nhất).
    private func webMatch(_ t: String) -> (serial: Int, guess: Bool)? {
        let tu = Array(t.utf16)
        let g = webLastInsert.map { Array($0.utf16) }
        var found: Int?
        var guess = false
        // Chromium không báo hai lần liền một trạng thái y hệt. Đầu chuỗi đã là một lần báo, mà nay bộ đệm lại đúng như vậy dù từ đó đã có chữ được đoán vào: ở giữa trang đã báo một trạng
        // thái khác — nó xử lý xong mấy phím ấy rồi tự đặt lại ô (trang luyện gõ, hết mỗi từ), không phải đang báo chậm.
        let back = tu.isEmpty && !webGuessFree && web?.told == true && !webInserts.isEmpty ? webTopSerial : nil
        for s in webRecent where s.serial >= webSeen && s.serial != back {
            let su = Array(s.text.utf16)
            let exact = tu == su
            let guessed = g.map { tu.count == su.count + $0.count && tu.starts(with: su) && Array(tu[su.count...]) == $0 } ?? false
            if exact || guessed {
                if found == nil { found = s.serial }
                if guessed { guess = true }
            }
        }
        return found.map { ($0, guess) }
    }

    /// Bộ đệm cho thấy trạng thái cũ của chuỗi (trang chậm) — không phải người dùng click lùi (xem `webShowsRest`); ghi nhận
    /// trạng thái trang đã báo.
    private func webAcceptOlder(_ client: TextClient, _ t: String, location: Int, m: Int, model: String) -> Bool {
        guard let found = webMatch(t) else { return webCaretTrails(client, m: m) }
        let caretLate = webCaretMayTrail
        if let gs = webGapSerial, found.serial > gs { webGapSerial = nil }   // trang đã báo phím gõ sau click
        if !caretLate, webShowsRest(client, location, m: m, model: model), !webStackedGuesses(client, location, m: m, model: model),
           !webWasInside(client, t, at: location) {
            return false
        }
        if found.guess, let g = webLastInsert, model.hasSuffix(g), m >= g.utf16.count {
            // Khớp theo dạng đoán (chữ chèn gần nhất nằm ngay trước con trỏ): người dùng có thể đã click chỗ khác rồi gõ chữ đó —
            // bộ đệm khi ấy có cả phần chuỗi (không tính chữ đó) sau con trỏ.
            let base = String(model.dropLast(g.count)), mb = m - g.utf16.count
            // (Chưa lần soạn nào bị huỷ thì Chromium chèn chữ đoán vào ĐẦU bộ đệm: "đ" đã báo, "a" gõ lúc trang khựng, bộ đệm là "ađ". Trông như bấm về đầu ô rồi gõ chữ ấy, nhưng gõ liền tay thì
            // không kịp bấm gì: "đa3" từng ra "ẳa".)
            if webShowsRest(client, location, m: mb, model: base), !webStackedGuesses(client, location, m: mb, model: base),
               webAwayAt == webInsertKey || location != g.utf16.count {
                return false
            }
        }
        webSeen = max(webSeen, found.serial)
        return true
    }

    /// Gecko báo chữ trước, vị trí con trỏ sau (hai lần báo riêng, lúc máy bận cách nhau vài chục mili giây), và đưa mọi cú click cho bộ gõ: chưa có click nào thì con trỏ đứng giữa
    /// chữ vừa gõ chỉ là con trỏ báo trễ, không phải người dùng click lùi. (Tưởng là click thì từ bị bỏ giữa chừng: "đa" rồi 5 ra "đa5i" ở ô thường của Firefox — IME Lab 51582752714.)
    private var webCaretMayTrail: Bool { webGuessFree && webGapSerial == nil }
    /// … và phần đứng trước con trỏ ấy có khi không khớp trạng thái nào (chữ đã là "chào", con trỏ còn ở chỗ của "cha": thấy "chà"): từ đầu chuỗi ô có đúng chữ của một trạng thái gần
    /// đây, con trỏ đứng ở chỗ của một trạng thái trước đó.
    private func webCaretTrails(_ client: TextClient, m: Int) -> Bool {
        guard webCaretMayTrail, let chain = web, webHistory.contains(where: { $0.text.utf16.count == m }) else { return false }
        var asked = 0
        for state in webRecent.reversed() where state.serial >= webSeen && state.text.utf16.count > m {
            asked += 1
            guard asked <= 6 else { return false }
            let text = state.text + state.right
            guard webText(client, chain.start, text.utf16.count) == text else { continue }
            guard webHistory.contains(where: { $0.serial < state.serial && $0.text.utf16.count == m }) else { return false }
            webSeen = max(webSeen, state.serial)
            return true
        }
        return false
    }

    /// Con trỏ đã lùi (←) vào giữa chữ vừa gõ ở một trạng thái trước, và bộ đệm cho thấy đúng trạng thái ấy, kể cả chữ đứng sau con trỏ: trang chưa báo các
    /// phím sau đó — chậm, không phải người dùng click lùi (" ", ←, →, "keoj" trên trang Firefox chậm từng ra " kẹ o").
    private func webWasInside(_ client: TextClient, _ t: String, at location: Int) -> Bool {
        webRecent.contains { $0.serial >= webSeen && !$0.right.isEmpty && $0.text == t && webText(client, location, $0.right.utf16.count) == $0.right }
    }

    /// Chữ sau con trỏ trong bộ đệm có thể là các lần đoán chưa báo chồng lên nhau (lần chèn trước nằm sau lần chèn sau): trang
    /// chậm sau một lúc ngừng gõ, gõ hai ký tự giống nhau ("  ", "..") — trông như phần chuỗi sau con trỏ.
    private func webStackedGuesses(_ client: TextClient, _ location: Int, m: Int, model: String) -> Bool {
        let n = model.utf16.count - m
        guard !webGuessFree, n > 0, webInserts.count >= 2, let after = client.text(location: location, length: n) else { return false }
        let earlier = Array(webInserts.dropLast().reversed().joined().utf16), a = Array(after.utf16)
        if earlier.starts(with: a) { return true }
        // Các lần đoán chồng lên nhau rồi tới chữ có sẵn sau chỗ gõ ("qe|y" + "ét"): chữ ấy tình cờ nối được thành phần còn lại của chuỗi.
        let suffix = Array(webSuffix.utf16)
        return !suffix.isEmpty && (1..<max(a.count, 2)).contains { j in
            j <= earlier.count && Array(earlier[..<j]) == Array(a.prefix(j)) && suffix.starts(with: a.dropFirst(j))
        }
    }

    /// Bộ đệm báo con trỏ ở đơn vị thứ `m` của chuỗi, đúng chỗ bộ gõ đang nhớ: trang đã báo tới một trạng thái dài chừng đó (Chromium tự
    /// đoán thì kèm chữ của lần chèn gần nhất). Mọi trạng thái cũ hơn không còn là "trang chậm" được nữa — trang tự xoá trắng ô rồi
    /// người dùng gõ tiếp thì "d" vừa gõ trông y như đầu chuỗi cũ cộng một chữ đoán.
    private func webNoteCaret(_ m: Int) {
        let g = webLastInsert?.utf16.count
        for state in webHistory where state.serial >= webSeen {
            let n = state.text.utf16.count
            if n == m || g.map({ n + $0 == m }) == true {
                webSeen = state.serial
                return
            }
        }
    }

    /// `webMatch`, và ghi nhận trạng thái trang đã báo.
    @discardableResult
    private func webAccept(_ t: String) -> Bool {
        guard let found = webMatch(t) else { return false }
        webSeen = max(webSeen, found.serial)
        return true
    }

    /// Bộ đệm khớp mô hình ở vị trí cách đầu chuỗi từ 2 ký tự trở lên: chắc chắn trang đã báo (Chromium tự đoán thì con trỏ
    /// chỉ hơn vị trí báo lần cuối đúng một ký tự) — vị trí của bộ gõ là thật.
    private func webProvable(_ word: String) -> Bool {
        guard let chain = web else { return false }
        return anchor + word.utf16.count - chain.start - (chain.adopted ? chain.evidenceFrom : 0) >= webProofUnits
    }

    /// Từ đang gõ nằm nguyên ngay trước con trỏ trang báo, nhưng ở chỗ khác chỗ bộ gõ nhớ: bắt đầu chuỗi mới ở đó.
    private func webMoved(_ client: TextClient, _ sel: (location: Int, length: Int), _ word: String) -> WebRead {
        let n = word.utf16.count
        // Một ký tự trước con trỏ trùng chữ đang gõ không chứng minh được gì (chữ đó có thể là chữ có sẵn). Vùng bôi đen ngay sau
        // từ (gợi ý tự điền) thì lần sửa kế tiếp thay luôn (`webTail`).
        if n >= 2, sel.location >= n, let t = client.text(location: sel.location - n, length: n), t == word || webRecased(t, word, moved: true) {
            webMovedTail = sel.length
            return .moved(sel.location - n)
        }
        // … trừ ngay sau ⏎: chuỗi bắt đầu lúc trang chưa báo dấu xuống dòng, giờ bộ đệm cho thấy đúng dấu ấy ở đầu chuỗi rồi tới từ. Con trỏ đã
        // qua cả hai nên đó không thể là trạng thái cũ.
        if n == 1, sel.length == 0, webBefore.isEmpty, let chain = web, chain.expectBefore == "\n", sel.location == chain.start + 2,
           client.text(location: chain.start, length: 2) == "\n" + word {
            webMovedTail = 0
            return .moved(chain.start + 1)
        }
        // Gecko tính một dấu xuống dòng trước mỗi đoạn của trình soạn có định dạng. Lúc nó còn rỗng thì con trỏ được báo ở 0 (chưa đứng trong đoạn nào); chữ đầu tiên vào thì trang mở một đoạn, và chữ
        // ấy đứng sau dấu xuống dòng. Gecko không đoán chữ: thấy đúng hai thứ ấy từ đầu ô tới con trỏ thì đó là chỗ thật. (TinyMCE, Trix, Rooster ở Zen: dấu đầu tiên từng hiện chậm một phần mười giây.)
        // (Hay sau một ký tự vô hình trang vừa đặt vào ô: Google Sheets mở ô nhập ngay ở chữ đầu tiên. Tới 1.21.0 phím dấu nằm chờ, ⏎ tới trước nó: "a1", ⏎ ra hai ô "a", "á".)
        if n == 1, webGuessFree, sel.length == 0, sel.location == 2, webBefore.isEmpty, web?.start == 0, let t = client.text(location: 0, length: 2), t.hasSuffix(word), t.utf16.count == 2,
           t.first == "\n" || webFillers(t) {
            (webMovedTail, webMovedFiller) = (0, webFillers(t) ? 1 : 0)
            return .moved(1)
        }
        return .foreign
    }

    /// Bản thử: bộ đệm đang cho thấy gì mà không khớp trạng thái nào của chuỗi.
    private func webForeignNote(_ client: TextClient) -> String {
        guard let chain = web, let sel = client.selectedRange() else { return "" }
        let m = sel.location - chain.start, shown = m > 0 ? client.text(location: chain.start, length: m) : ""
        let states = webHistory.suffix(6).map { "\($0.serial):\(String($0.text.suffix(8)).debugDescription)" }.joined(separator: " ")
        return " — ô: \(sel.location)+\(sel.length) \((shown.map { String($0.suffix(12)) } ?? "?").debugDescription), chuỗi từ \(chain.start), đã thấy \(webSeen), gần đây \(states)"
    }

    /// Dời từ đang gõ (`word`) tới `at`: chuỗi mới bắt đầu ở đó.
    private func webMove(to at: Int, word: String) {
        web = WebChain(caret: at + word.utf16.count, start: at, proven: true, clean: true)
        web?.filler = min(webMovedFiller, at)
        webMovedFiller = 0
        anchor = at
        webBefore = ""
        webSetHistory(word)
        webTail = webMovedTail
        webTailStates = webStateCount
        webMovedTail = 0
    }

    private func webEdit(old: String, new: String, typed: Character, _ client: TextClient) -> Bool {
        if webGuessFree, webInKey, webShadow == nil, client.selectedRange() == nil {
            // Gecko không trả lời con trỏ ở đâu: lúc này nó cũng bỏ mọi chữ bộ gõ đưa (một bảng thông báo của nó đang mở trên trang — Zen, IME Lab 52449052754), còn phím thì vẫn tới trang. Giữ
            // phím này là mất hẳn nó: "đẳng" ra "dang". Phím đi thẳng, trang báo chữ về thì sửa.
            trace?("ô web: trình duyệt không nhận chữ của bộ gõ lúc này — phím đi thẳng")
            webShadowStart(client, old: old, typed: typed, insert: false)
            return false
        }
        // (Chỉ ở ô chắc là giữ chữ: đã chứng tỏ, vừa cho thấy đúng chuỗi này lúc tay nghỉ, hay không có vẻ gì là terminal. Ở terminal vẽ trong trang thì phím đi thẳng là đã in ra rồi.)
        if webCheck?.probe != nil, !old.isEmpty, webShadow == nil, webPending == nil {
            webDoubtChain(old)
            webShadowStart(client, old: old, typed: typed)
            return true
        }
        let keeps = webKeeps(client)
        if webBack, !webDoubt, !old.isEmpty, web?.rawFirst != true, webShadow == nil, webPending == nil, client.webHoldsText, webLine == nil, keeps, engine.typedKeys == new, !webStripped(client, old) {
            // Phím này làm từ cũ hết là tiếng Việt: trả nó về nguyên các phím. Ngay sau một quãng nghỉ thì thường là đã sang ô khác, hay tin nhắn vừa gửi bằng nút bấm (trang tự xoá ô,
            // trình duyệt không được báo), và phím này mở đầu một từ mới: thay chữ của từ cũ theo vị trí là mất chữ cái đầu ("quả" ra "ủa"). Hỏi trang trước.
            webDoubt = true
            if webSettles, client.currentTime() >= webSettleRetryAt {
                // Giữ phím tới khi trang trả lời (chừng mười mili giây): không chữ thô nào nháy ra. Phím kế tiếp tới mà trang vẫn chưa trả lời thì phím này mới đi thẳng (`flushWebPending`).
                deferWebEdit(old: old, new: new, typed: typed, client, inDoubt: true)
                return true
            }
        }
        if webDoubt, !old.isEmpty, webShadow == nil, webPending == nil, webTerminalUndecided == nil || !client.webSwallowsNow {
            if keeps, webSettles, client.webHoldsText, webLine == nil, webBack || (client.webSettledAll && client.webAnswerTook <= Self.webStalled), client.currentTime() >= webSettleRetryAt {
                // Trước con trỏ không phải từ ấy: nhiều phần là một ô khác, cú bấm chuột chưa ai báo. Giữ phím, hỏi trang; nó trả lời xong thì phím này là dấu của từ đang thật sự đứng đó
                // (`webTryAnchor`, `webResync`), không con số nào hiện ra trước.
                deferWebEdit(old: old, new: new, typed: typed, client, inDoubt: true)
                return true
            }
            // Có thể đã ở một ô khác: sửa từ cũ theo vị trí của nó là chèn thừa ("ys" + "dd" ở ô mới ra "ysdd"), hay nuốt luôn phím vừa gõ ("123" ra "").
            webDoubtChain(old)
            webShadowStart(client, old: old, typed: typed)
            return true
        }
        webCheckOpen = nil
        // (Trang còn chưa trả lời: chưa có gì để nghi, phím này sửa ngay như mọi khi. Trừ khi phím này trả từ về đúng chữ trước lần sửa kia, hay sửa từ đầu ô: khi ấy không còn gì để xem lại hai phím ấy có vào ô
        // không — "làm", nút gửi, "123" từng mất cả ba. Phím này đi thô, và nó làm chứng.)
        if let c = webCheck, c.soft, c.probe == nil {
            let blind = c.after.isEmpty && !old.isEmpty && webShadow == nil && webPending == nil
                && (anchor + zip(old.utf16, new.utf16).prefix(while: { $0 == $1 }).count == 0 || c.old.utf16.starts(with: new.utf16))
            if !blind { webCheck = nil; if c.after.isEmpty { webCheckOpen = c } }
        }
        if webCheck != nil, !old.isEmpty, webShadow == nil, webPending == nil {
            // Trang chưa xác nhận lần sửa vừa rồi (`webCheck`), mà phím này lại sửa tiếp: ô đã bị xoá trắng thì cả hai cùng mất ("123" mở đầu một tin mới ra "3"). Phím này đi thô: có nó trên
            // trang rồi thì thứ tự nói ngay lần trước có vào không.
            webDoubtChain(old)
            webShadowStart(client, old: old, typed: typed)
            return true
        }
        if let chain = web, chain.rawFirst {
            web?.rawFirst = false
            // (Từ lúc ấy đã gõ thêm chữ và trang đã trả lời — `webTryAnchor`: không còn gì phải dò. Tới 1.20 phím dấu đầu tiên vẫn đi thô.)
            if !chain.proven, webTerminalUndecided == nil || !client.webSwallowsNow {
                let mark = turn
                if keeps || webProvesPlain(client, old) || webShowsKept(client, held: false), turn == mark {
                    if new.hasPrefix(old), new.utf16.starts(with: old.utf16) {        // chỉ chèn ở con trỏ thật ("w" → "ư", "t", "w" → "tư"): ở đâu cũng đúng
                        applyWebEdit(old: old, new: new, client)
                        return true
                    }
                    if webSettles, webShadow == nil, webPending == nil, client.webHoldsText, client.currentTime() >= webSettleRetryAt {
                        // Giữ phím tới khi trang trả lời, rồi sửa và kiểm lại (`webEditThenCheck`): không con số nào nháy ra.
                        webDoubt = true
                        deferWebEdit(old: old, new: new, typed: typed, client, inDoubt: true)
                        return true
                    }
                }
                guard turn == mark else { return true }
                webShadowStart(client, old: old, typed: typed)
                return true
            }
        }
        if let style = webTerminalUndecided {
            // Đầu từ ô chưa nói được nó có phải terminal không. Giờ các ký tự đầu của từ (`old`) đã đi thẳng vào ô: ô thường
            // thì đang có chúng, terminal thì vẫn rỗng — chữ ấy nằm trên dòng lệnh của shell, sửa bằng ký tự xoá + chữ mới.
            // (Chữ đang có của từ, `old`, là các ký tự đã đi thẳng vào ô.) Phím ĐẦU của từ đã phải sửa (Telex "w" → "ư") thì chưa
            // có ký tự nào của từ làm bằng chứng: chưa nói được, dù vừa gõ ở terminal ngay trước đó — focus có thể đã sang ô
            // khác mà bộ gõ không biết (1.14.2 tin là vẫn ở terminal; ô chat nhận ký tự xoá). Trình duyệt thì có bằng chứng
            // riêng của nó (cặp ngược của Chromium, lần dò của Gecko), mất ngay khi focus đi đâu hay trang báo chữ về: còn hiệu
            // lực ở chính phím này thì tin được — `typedBefore: false` hỏi đúng điều đó, không suy đoán gì thêm.
            var answer: Bool? = old.isEmpty ? (webTerminalStrict ? client.webTerminal(typedBefore: false, atWordStart: false) : nil)
                : webShadow == nil && webPending == nil ? client.webTerminal(typedBefore: true, atWordStart: false) : false
            if answer == false, !old.isEmpty, webGuessFree, client.webNeverShown, let chain = web, !chain.proven, !chain.trusted {
                // Vừa ⏎… xong mà ô chưa từng cho thấy chữ nào: chưa chắc là ô thường. Giữ phím lại chờ trang báo thì terminal vẽ trong trang đã
                // in nó ở keydown rồi, gửi lại sau là ra hai lần ("d9938ng").
                answer = nil
            }
            if answer == nil, !old.isEmpty, !webGuessFree, webShadow == nil, webPending == nil, webSettles, client.webHoldsText, client.currentTime() >= webSettleRetryAt,
               client.webSettledAll, client.webAnswerTook <= Self.webStalled,         // (trang đang chậm thì giữ lại chẳng được gì: phím kế tiếp tới trước câu trả lời)
               !(engine.typedKeys == new && webStripped(client, old)), webShowsKept(client, held: false) {
                // Ô không có con trỏ trên màn hình, và vừa có một cú bấm chuột: có thể đã sang một terminal vẽ trong trang. Nhưng chữ gõ trước đó còn nguyên trong ô, đúng chỗ: giữ phím tới khi
                // trang trả lời (chừng mười mili giây), vẫn thấy chúng thì vẫn là ô ấy (`webTryAnchor`).
                webDoubt = true
                deferWebEdit(old: old, new: new, typed: typed, client, inDoubt: true)
                return true
            }
            let lumped = answer == false && !old.isEmpty && webRepairPending && webShadow == nil && webPending == nil && client.webAnswersLate
                && (client.currentTime() - webLastKeyAt < Self.webBurstGap || (webInKey && client.currentTime() - (keyPressedAt ?? .infinity) > Self.webLateKey))
            if lumped {
                // Trang vừa đứng hình, các phím tới dồn một cục (hay phím này bấm đã lâu mới tới, và các phím sau đang đợi ngay sau nó): chưa chữ nào của chúng hiện
                // ra, giữ phím lại chẳng giấu được gì mà terminal vẽ trong trang thì đã in nó rồi ("cooong", "O77i Ơi"). Đi nguyên văn, trang báo là sửa. (⏎, ⌫ tới trước
                // lúc đó: `webPayBlind`.)
                answer = nil
            }
            if client.webCrowdedTerminal, webShadow == nil, webPending == nil, webLine.map({ $0.bare.hasSuffix(old) }) ?? true {
                // Terminal đã biết chắc, phím tới dồn cục: từ đây theo dòng lệnh của nó. Phím này đi nguyên văn, hết cục thì sửa một lần (`payCrowd`).
                let owed = webLine.map { (have: String($0.bare.dropLast(old.count)), want: $0.done) }
                enterWebTerminal()
                if let owed, owed.have != owed.want { crowdWords = [owed] }
                (onLine, crowdRaw, suspect, inTerminal) = (old + String(typed), true, nil, true)
                termLastWrite = client.currentTime()
                return false
            }
            switch answer {
            case true?:
                // (Từ trước đã gõ xong lúc ô còn chưa nói được nó là gì, còn nằm nguyên văn trên dòng lệnh: sửa luôn trong lần gửi này.)
                let owed = webOwedValid
                enterWebTerminal()
                onLine = nil
                suspect = nil
                inTerminal = true
                termLastWrite = client.currentTime()
                emit((owed?.raw ?? "") + old, (owed?.intended ?? "") + new, typed: typed, then: "", client, style)
                return true
            case nil where old.isEmpty && webGuessFree && client.webNeverShown:
                break                               // chỉ chèn ở con trỏ, một ký tự: ở Gecko, terminal vẽ trong trang lẫn ô thường đều nhận đúng ký tự ấy
            case false? where old.isEmpty && client.webUnproven:
                break                               // phím đầu của từ đã ra chữ khác ("w" → "ư"): chỉ chèn ở con trỏ, chưa nói được gì — đừng coi là ô thường
            case _ where webFitsBoth(client, old, new):
                break                               // gửi được cho đúng ở cả hai: câu hỏi còn đó, lần sửa sau hỏi lại
            case nil where client.webAmbiguous && webShadow == nil && webPending == nil && !typed.isUppercase && !old.isEmpty && old.utf16.allSatisfy(XtermField.stays) && client.webInChildFrame:
                // Từ đầu mở bằng một chữ hoa, ô không có con trỏ trên màn hình: xterm.js giữ chữ hoa nên chữ trong ô chưa nói được gì. Nhưng ô ở trong một khung nhúng của VS Code, mà terminal của
                // nó thì ở khung chính: sửa như ô thường. (Đợi phím kế tiếp mới biết thì ô chat hiện "D9" một nhịp ở đầu mỗi câu.) Câu hỏi còn đó.
                trace?("ô web: từ đầu một chữ hoa, ở khung nhúng của VS Code — sửa như ô thường")
            case false? where !old.isEmpty && webRepairPending && webShadow == nil && webPending == nil && (client.webAnswersLate || (!typed.isUppercase && client.webCapitalsOnly)):
                // Chưa có gì cho thấy ô nuốt phím, nhưng trang đang chậm nên cũng chưa thể có. Thay chữ bây giờ mà ô là terminal vẽ trong trang thì nó in
                // thêm chữ ("cu5ụ"). Giữ lần sửa tới khi trang trả lời, hay tới phím kế tiếp: chữ vừa gõ cũng chưa hiện ra trước lúc đó.
                log?("ô web: trang đang chậm, chưa biết ô là gì — giữ lần sửa \(old.debugDescription) → \(new.debugDescription)")
                webLateSince = client.currentTime()
                webOddSince = nil
                client.webHolds(typed, after: old.last)
                deferWebEdit(old: old, new: new, typed: typed, client)
                webBarrierSoon(client)
                return true
            case false? where !webGuessFree && !old.isEmpty && webShadow == nil && webPending == nil && client.webUntried:
                // Sửa như ô thường, mà câu hỏi còn để ngỏ: là terminal thì trình duyệt bỏ lần sửa này, không báo gì, và dòng lệnh được sửa ngay sau đó. Trừ lần sửa nằm gọn ở ký tự đầu ô: ô nhập trống của terminal cũng nhận nó, và in thêm chữ ("aá").
                // Phím ấy đi nguyên văn trước, rồi cả hai ký tự được thay ngay sau phím — vùng hai ký tự thì ô trống không có.
                if (web?.start ?? 0) == 0, webBefore.isEmpty, old.utf16.count == 1 {
                    webShadowStart(client, old: old, typed: typed)
                    webTestSoon(client)
                    return true
                }
            case false?:
                webTerminalUndecided = nil
                webPlainKeyAt = client.currentTime()
            case nil:
                // Vẫn chưa nói được (ô rỗng lúc đầu từ, mới có một ký tự vào): không sửa kiểu nào cả — sửa như ô web thì
                // terminal nhận thêm chữ, sửa kiểu terminal thì ô thường nhận ký tự xoá. Phím này đi nguyên văn; ký tự thứ
                // hai vào ô là có bằng chứng (ô thường giữ cả hai, terminal chỉ còn ký tự sau), từ được sửa lại ngay sau đó:
                // ô thường do đường ô web (`webCatchUp`), terminal ở phím kế tiếp (`chooseWebTerminal`).
                // Gecko: phím đi thẳng THẬT (bộ gõ trả phím, không tự chèn ký tự của nó) — terminal vẽ trong trang bắt phím ở
                // keydown rồi lại nhận cả chữ bộ gõ chèn: chèn là ký tự ra hai lần ("d99" — IME Lab 49492798698).
                trace?("ô web: chưa rõ ô là terminal hay ô thường — phím đi nguyên văn, có bằng chứng thì sửa lại")
                // (Trình duyệt Chromium: nếu ô hoá ra nuốt phím thì GTVInput xem lại ngay sau rào của phím này và gọi
                // `repairWebWord`, không đợi phím kế tiếp.)
                webShadowStart(client, old: old, typed: typed, insert: !webGuessFree)
                if lumped { webBlindFrom = client.currentTime() }
                return !webGuessFree
            }
        }
        if webLine != nil, client.webRangesPrinted {
            // Chromium: chữ thay lần trước của từ đã tới ô mà ô vẫn rỗng — terminal vẽ trong trang (nó in chữ thay như chữ gõ thêm), hay ô
            // tự lọc mọi chữ có dấu. Thay nữa thì terminal lại in thêm, ô lọc chữ vẫn không nhận: phím đi nguyên văn. Có bằng chứng là
            // terminal thì cả dòng lệnh được sửa (`repairWebWord`).
            webShadowStart(client, old: old, typed: typed)
            return true
        }
        // (Phím đầu của từ ra ngay chữ khác — "w" → "ư": chỉ là một lần chèn, terminal thì in phím ấy như mọi phím thô. Lần sửa sau vẫn phải hỏi ô là gì.)
        webWordEdited = !(old.isEmpty && client.webUnproven)
        if webFitsBoth(client, old, new) {
            trace?("ô web: ô còn trống dù đã gõ chữ vào — gửi một lần sửa đúng cho cả terminal lẫn ô thường")
            web?.proven = true
            applyWebEdit(old: old, new: new, client)
            return true
        }
        if client.webCacheUnsettled {
            // Bộ đệm chưa phải thứ trang đã báo (chữ cái của lần dò ở Gecko đang soạn / vừa chốt): giữ lần sửa, bộ đệm yên thì
            // quyết định (`flushWebPending`).
            log?("ô web: bộ đệm chưa yên (lần dò của Gecko) — giữ lần sửa \(old.debugDescription) → \(new.debugDescription), chờ trang báo")
            trace?("ô web: bộ đệm chưa yên (lần dò của Gecko): giữ lần sửa, chờ trang báo")
            switch webRead(client, word: old) {
            case .current, .lag: webPendingWasCurrent = true
            case .moved, .foreign: webPendingWasCurrent = false
            }
            deferWebEdit(old: old, new: new, typed: typed, client, held: true)
            return true
        }
        return webEditNow(old: old, new: new, typed: typed, client)
    }

    /// Gecko: lần sửa của phím này được gửi theo cách đúng cả khi ô là terminal vẽ trong trang lẫn khi nó là ô thường mà trang chưa kịp báo
    /// (`webReplace`). `old`: chữ của từ đang nằm trên màn hình, ở cả hai khả năng. Ở ô thường vùng thay tính từ đầu ô: ô trống theo bộ đệm nên
    /// mọi chữ trong nó là của chuỗi này — trừ khi vừa có việc bộ gõ không biết tác dụng (⌘V, ⏎…) mà trang chưa kịp báo.
    private func webFitsBoth(_ client: TextClient, _ old: String, _ new: String) -> Bool {
        let common = zip(old.utf16, new.utf16).prefix(while: { $0 == $1 }).count
        let from = webOwedValid.map { anchor - $0.raw.utf16.count } ?? (anchor + common)
        return old.utf16.count > common && webFitsBoth(client, from: from, length: anchor + old.utf16.count - from)
    }
    private func webFitsBoth(_ client: TextClient, from location: Int, length: Int) -> Bool {
        // (Lần sửa còn nợ của phím TRƯỚC, gửi ở đầu phím này, thì không: nó có phần soạn, mà Gecko bỏ ký tự của phím đi thẳng ngay sau một lần soạn —
        // "D9u7o7c5" ra "Đưc".)
        guard webInKey, !webFlushing, webKeySends == 0, webShadow == nil, webPending == nil,
              engine.options.charset != .unicodeCombining, let chain = web, chain.fromTop, chain.caret == location + length,
              client.webFitsBoth else { return false }
        // (Sau ⏎, ⌘V… mà trang chưa báo gì thì ô trống theo bộ đệm chưa chắc là ô trống thật: trang có thể đang đứng hình, và phần dọn theo vị trí khi ấy xoá
        // cả dòng phía trên. Im bao lâu cũng vậy: đoán theo thời gian từng làm "chao", ⏎, "d9i" ra "i dxđ" ở Firefox khựng hơn một giây — người rà độc lập
        // tìm ra, 2026-12-23. Lúc đó chữ cái đầu của từ được soạn hộ để lấy bằng chứng: `webTrustsPlace`.)
        return chain.proven || chain.trusted || client.webLikelyTerminal
    }
    /// Đang gửi lần sửa còn chờ từ phím trước.
    private var webFlushing = false
    /// Lần sửa kế tiếp gửi được theo cách đúng cả hai khả năng (chỗ của từ đang gõ là thật). false: phải biết ô là gì trước đã.
    public var webTrustsPlace: Bool { web.map { $0.proven || $0.trusted } ?? true }

    /// Lần sửa của đường ô web khi đã biết ô là ô thường và bộ đệm yên: thay ngay, giữ phím chờ trang báo, hay cho phím đi
    /// nguyên văn — tuỳ bộ đệm cho thấy gì về chuỗi.
    /// `waiting`: lần sửa này đang là `webPending`, và việc gọi tới đây là của một hẹn giờ. Phím có thể chen vào giữa các câu hỏi dưới đây rồi tự
    /// quyết định nó: hỏi xong hết mới lấy nó ra, phím đã chen vào thì thôi.
    private func webEditNow(old: String, new: String, typed: Character, _ client: TextClient, waiting: Bool = false) -> Bool {
        let mark = turn
        func take() {
            guard waiting else { return }
            webPending = nil
            webPendingHeld = false
            webPendingClient = nil
            webSerial &+= 1
        }
        if old.isEmpty {
            // Phím ĐẦU của từ đã ra chữ khác (Telex "w" → "ư"): không thay gì, chỉ chèn ở con trỏ thật của trang — không cần biết vị trí
            // nào. Giữ phím lại chờ bằng chứng thì lần chèn sau đó đi theo vị trí bộ gõ nhớ, mà vị trí ấy có thể là chỗ cũ (ô chat vừa
            // tự xoá sau ⏎): "wf ban" gửi xong tin trước ra " ban".
            take()
            applyWebEdit(old: old, new: new, client)
            return true
        }
        if webInKey, !waiting, web?.onAnswer == true {
            // Vị trí của chuỗi chỉ dựa vào một câu trả lời của trang, mà tới giờ trang vẫn chưa ghi lại chữ vừa gõ: chỗ ấy đọc từ trạng thái trước ⏎, ⌘⌫, cú click… ("hellụ hello": dấu rơi lên dòng trên).
            let untold = client.webUntold
            guard turn == mark else { return true }
            web?.onAnswer = false
            if untold {
                log?("ô web: trang chưa ghi lại chữ vừa gõ — chưa biết chắc chuỗi nằm ở đâu")
                web?.proven = false
                web?.trusted = false
            }
        }
        let proven = web?.proven ?? false
        let trusted = web?.trusted ?? false
        enum Way { case edit, move(Int), wait, raw }
        var way = Way.edit
        var proves = false, trusts = false
        let seen = webRead(client, word: old)
        switch seen {
        case .foreign:
            // Chữ lạ trước con trỏ (trang tự đổi chữ, dán bằng chuột…): giữ phím, chờ trang báo rồi đọc lại từ ở đó. Ô chưa hề cho thấy chữ thường nào
            // thì không giữ: nó có thể là terminal, mà terminal đã nhận phím ở keydown — trả phím sau đó là ký tự ra hai lần ("ro66i").
            way = client.webNeverShown ? .raw : .wait
        case let .moved(at):
            way = trusted || webMovedConfirmed(client, at: at) ? .move(at) : .wait
        case .current where !proven && (trusted ? webProvable(old) : webStartConfirmed(client)):
            proves = true
            trusts = true
        case .current, .lag:
            if proven { break }
            if webEvident(client, word: old) {
                proves = true
                trusts = true
            } else if webGuessFree, trusted, !(web?.hole ?? false) {
                // Gecko: đầu chuỗi đáng tin là vị trí trang đã báo thật (bộ đệm không tự đoán) — sửa ngay theo vị trí của bộ
                // gõ, không giữ phím chờ (phím còn giữ mà gặp phím tắt kế tiếp thì phải trả trong keyDown của phím tắt đó).
                // (Trừ đầu chuỗi đứng sau ký tự giữ chỗ của một trình soạn rỗng — `WebChain.hole`: vị trí đó sẽ lệch
                // ngay khi trang báo chữ cái đầu; giữ phím chờ lần báo ấy.)
                proves = true
            } else if !trusted, webBefore.utf16.count + old.utf16.count < webProofUnits, !webSettles {
                // Đầu chuỗi chưa đáng tin mà trên trang mới có một ký tự của chuỗi: chờ cũng không có bằng chứng (cần hai ký
                // tự). Phím đi nguyên văn; có nó trên trang rồi thì trang báo là sửa lại được. (Ô trả lời được câu hỏi đồng
                // bộ thì giữ phím một nhịp — `webSettleSoon` cuối phím này — rồi sửa đúng chỗ, không cho chữ thô ra trang.)
                way = .raw
            } else {
                way = .wait
            }
        }
        // (Còn có thể là một terminal: nó đã in phím ấy ngay lúc bấm. Giữ lại rồi trả sau thì xterm.js bỏ — phím còn đang được nhấn —, mà sổ dòng lệnh đếm hai lần: "học" mất chữ đầu. Người rà, 02/01/2027: 143 trên 260 phiên.)
        if case .wait = way, client.webUntried { way = .raw }
        guard turn == mark else { return true }
        take()
        if proves { web?.proven = true }
        if trusts { web?.trusted = true }
        switch way {
        case .wait:
            if case .foreign = seen { log?("ô web: chữ trước con trỏ khác chuỗi của bộ gõ — chờ trang báo rồi đọc lại\(webForeignNote(client))") }
            deferWebEdit(old: old, new: new, typed: typed, client)
        case .raw:
            webShadowStart(client, old: old, typed: typed)
        case let .move(at):
            webMove(to: at, word: old)
            applyWebEdit(old: old, new: new, client)
        case .edit:
            if webBack, webInKey, !waiting, webEditThenCheck(client, old: old, new: new, typed: typed, soft: true) { return true }
            guard turn == mark else { return true }
            applyWebEdit(old: old, new: new, client)
            webBackEdited(client, old: old, new: new, typed: typed)
            if webInKey, !waiting, webCheck == nil, let c = webCheckOpen { webCheckBoth(client, c, new: new, typed: typed) }
        }
        return true
    }

    /// Bộ đệm cho thấy đúng TRỌN chữ của chuỗi (`webBefore` + từ đang có trên trang `word`) từ đầu chuỗi tới con trỏ của nó, dài
    /// hơn mốc `evidenceFrom` (đầu chuỗi, hay chỗ chuỗi đang ở lúc có click / phím tắt bộ gõ không thấy) từ hai đơn vị trở lên, và
    /// không còn click nào trang chưa báo: trang chắc chắn đã báo ít nhất một ký tự gõ SAU mốc đó (Chromium tự đoán chỉ đẩy con
    /// trỏ quá vị trí báo lần cuối đúng một ký tự). Trang báo theo đúng thứ tự xử lý, nên mọi thứ xảy ra trước chuỗi (⌥⌫, ⌘⌫,
    /// click, mũi tên…) đã có trong bộ đệm: đầu chuỗi là thật, kể cả khi lúc đọc nó chưa đáng tin (`WebChain.trusted`).
    /// Phải là trọn chuỗi, không phải một trạng thái cũ của nó: đầu chuỗi đọc được lúc trang chưa báo tác dụng của phím trước
    /// (⌥⌫) là vị trí CŨ; trang báo xong, gõ lại dài hơn từ đã xoá thì vùng từ vị trí cũ ấy tới con trỏ là đuôi của từ mới —
    /// vài ký tự của nó trùng một trạng thái cũ của chuỗi là chuyện thường ("t " trùng "t" + dấu cách tự đoán), trùng trọn
    /// chuỗi thì không thể (vùng đó ngắn hơn chuỗi).
    /// Chỉ khi lúc chuỗi bắt đầu không còn phím cũ nào chưa được báo (`WebChain.clean`).
    private func webEvident(_ client: TextClient, word: String) -> Bool {
        // (Vùng bôi đen bắt đầu ở con trỏ — gợi ý tự điền sau chữ vừa gõ — không ảnh hưởng: chỉ xét chữ từ đầu chuỗi tới đó. Vùng
        // thay của chính bộ gõ mà trang chưa chèn chữ thì bắt đầu trước cuối chuỗi: không khớp độ dài.)
        guard let chain = web, chain.clean, webGapSerial == nil, let sel = client.selectedRange() else { return false }
        let model = webBefore + word
        let m = sel.location - chain.start
        guard m == model.utf16.count, m - chain.evidenceFrom >= webProofUnits else { return false }
        if webGuessFree, chain.follows.utf16.starts(with: model.utf16.dropFirst(chain.evidenceFrom)),
           client.text(location: sel.location, length: chain.follows.utf16.count) != chain.follows { return false }
        return webText(client, chain.start, m) == model
    }

    /// Một rào đồng bộ ngay sau phím vừa rồi (câu hỏi "ô là terminal hay ô thường" cần nó). Trang đang treo thì mỗi lần hỏi làm đứng cả
    /// trình duyệt tới khi Chromium bỏ cuộc (1,5 giây): thôi hỏi một lúc, như `webSettleSoon`.
    private func webBarrierSoon(_ client: TextClient) {
        guard client.currentTime() >= webSettleRetryAt else { return }
        client.schedule(after: Self.webSettleAfter) { [weak self, weak client] in
            guard let self, let client else { return }
            let t0 = client.currentTime()
            guard t0 >= self.webSettleRetryAt, !client.settle() else { return }
            let t1 = client.currentTime()
            if t1 - t0 > Self.webHang { self.webSettleRetryAt = t1 + Self.webHangPause }
        }
    }
    /// Giữ một phím dấu lại để hỏi trang nhiều nhất chừng này giây.
    private static let webAsksFor = 0.35
    /// Một câu hỏi đồng bộ không được trả lời mà mất hơn thế: trang treo — thôi hỏi trong `webHangPause` giây.
    private static let webHang = 0.25
    private static let webHangPause = 3.0

    /// Chuỗi chưa có bằng chứng vị trí: ngay sau phím vừa rồi (khi chữ của nó đã tới trang) hỏi trang một câu đồng bộ
    /// (`TextClient.settle`). Trang trả lời nghĩa là nó đã xử lý xong mọi phím / click gửi trước đó — kể cả ⌥⌫ / ⌘⌫ / click
    /// ngay trước chuỗi mà bộ gõ không biết tác dụng; một nhịp sau bộ đệm cho thấy đúng con trỏ thật (`webTryAnchor`). Người
    /// gõ không phải chờ gì: việc này nằm gọn trong khoảng giữa hai phím, phím dấu kế tiếp sửa được ngay — không có chữ thô
    /// nào ra trang rồi mới được sửa lại.
    /// Sau một phím không biết tác dụng thì chờ thêm `webPageSlack`: trang có thể đẩy chữ / con trỏ mới sang Chromium ở
    /// khung hình kế tiếp chứ không ngay lúc xử lý phím.
    private func webSettleSoon(_ client: TextClient) {
        webSettle = nil
        webSettleSerial &+= 1
        let serial = webSettleSerial
        if webGuessFree {
            // Gecko: không hỏi đồng bộ được, nhưng bộ đệm không tự đoán — nó cho thấy trọn chuỗi (có ít nhất một ký tự gõ sau
            // mốc) là trang đã báo ký tự đó, tức đã xử lý mọi thứ trước nó (`webEvident`). Trang báo trong vài mili giây: xem
            // lại bộ đệm mấy lần ngay sau phím, để phím dấu kế tiếp sửa được ngay.
            for delay in [0.003, 0.008, 0.02, 0.045] {
                client.schedule(after: delay) { [weak self, weak client] in
                    guard let self, let client, self.webSettleSerial == serial, let chain = self.web, !chain.proven else { return }
                    if self.webPending != nil {
                        self.flushWebPending(client, check: 1)
                    } else {
                        self.webCatchUp(client, settled: false)
                    }
                }
            }
            return
        }
        let now = client.currentTime()
        guard now >= webSettleRetryAt else { return }
        // (Đang giữ chính phím vừa cho biết có một cú bấm chuột: cú bấm ấy xảy ra TRƯỚC phím này ít nhất bằng thời gian đưa tay về bàn phím, trang đã báo xong từ lâu. Đợi thêm 50 ms thì dấu thứ hai của
        // từ — cách dấu đầu 60–80 ms — tới trước câu trả lời, và con số hiện ra.)
        let since = webDroppedKey == webKeyCount && webPending != nil ? -.infinity : webUnknownAt
        let delay = max(Self.webSettleAfter, since + Self.webPageSlack - now)
        client.schedule(after: delay) { [weak self, weak client] in
            guard let self, let client, self.webSettleSerial == serial, let chain = self.web, !chain.proven || self.webDoubt else { return }
            let t0 = client.currentTime()
            let ok = self.webPending != nil || self.webDoubt ? client.settleFully(anew: false) : client.settle()
            let t1 = client.currentTime()
            self.log?("ô web: hỏi trang (đồng bộ) \(ok ? "được" : "không được") sau \(Int((t1 - t0) * 1000)) ms")
            guard ok else {
                // Trang treo: mỗi lần hỏi là một lần chờ hết hạn của Chromium — thôi hỏi một lúc.
                if t1 - t0 > Self.webHang { self.webSettleRetryAt = t1 + Self.webHangPause }
                return
            }
            self.webSettles = true
            guard self.webSettleSerial == serial else { return }   // có phím tới trong lúc chờ trang trả lời
            self.webSettle = (self.webStateCount, t1)
            self.webNoteHeard(client, ok)
            client.schedule(after: Self.webSettleRead) { [weak self, weak client] in
                guard let self, let client, self.webSettleSerial == serial else { return }
                let doubted = self.webHeldInDoubt, anchored = self.webTryAnchor(client)
                if !anchored, doubted, self.webPending != nil, let typed = self.webPending?.typed, client.webSettledAll, self.webCheck == nil {
                    // Trang đã xử lý mọi phím, mà trước con trỏ không phải từ cũ, cũng không phải mấy phím vừa gõ: đang ở một chỗ khác. Phím đang giữ là của từ đứng ngay trước con trỏ ở đó.
                    self.webAsked = true
                    self.webResync(client, typed: typed)
                    self.webAsked = false
                    return
                }
                if !anchored, self.web?.adopted == true, self.webPending != nil, client.webSettledAll {
                    self.webAsked = true                // trang đã xử lý mọi phím: bộ đệm là thật, con trỏ không ở chỗ bộ gõ tưởng
                    self.flushWebPending(client, check: 1)
                    self.webAsked = false
                    return
                }
                guard anchored else {
                    guard self.webPending != nil else { return }
                    let waited = client.currentTime() - self.webHeldAt
                    if !client.webSettledAll, waited < Self.webAsksFor {
                        // Trang có trả lời nhưng chưa chắc đã làm xong phím đang giữ (mỗi phím nó bận cả chục mili giây): hỏi tiếp. Đưa phím ra nguyên văn lúc này thì
                        // từ ngắn ("ạ") nằm thô tới khi nghỉ tay cả giây.
                        self.webSettleSoon(client)
                    } else if waited > 0.07 {
                        self.flushWebPending(client, check: 2)
                    }
                    return
                }
                if self.webPending != nil {
                    self.flushWebPending(client, check: 1)
                } else {
                    self.webCatchUp(client, settled: false)
                }
            }
        }
    }

    /// Trang đã xử lý mọi phím mà ô đang có con trỏ rỗng không, con trỏ trên màn hình thì đã đi xa hơn hẳn chữ vừa gõ: dãy ô một ký tự (mã xác nhận, ô chữ), trang vừa tự nhảy sang ô kế tiếp.
    /// Chữ vừa gõ nằm ở ô trước; phím kế tiếp mở đầu một từ mới ở ô này. (Chromium không gắn lại bộ gõ khi trang tự dời focus. Coi vẫn là một từ thì lần sửa rơi ra ngoài ô mới và mất cả chữ
    /// vừa gõ: Telex "aaddoo" từng chỉ còn "adoo".) Ô nhập ẩn của terminal vẽ trong trang cũng hay rỗng, nhưng con trỏ của nó chỉ nhích từng ô chữ.
    /// (⏎ ở chính terminal ấy thì con trỏ của nó nhảy về đầu dòng dưới, ô ẩn lại trống: phím dồn cục ngay sau ⏎ mà coi là "ô kế tiếp" thì từ đầu dòng nằm nguyên con số — "sang1", bộ mô phỏng 01/01/2027.)
    private func webNoticeNextBox(_ client: TextClient, _ sel: (location: Int, length: Int), turn mark: Int) {
        // (Khung chat báo chậm một phím: nó chỉ chưa cho thấy chữ ấy — `webToldBefore`.)
        guard !webGuessFree, !client.webTellsLate, webPending == nil, sel.location == 0, sel.length == 0, client.webSettledAll, webLastKeyAt - max(webUnknownAt, webEnteredAt) >= Self.webFieldSettles,
              client.text(location: 0, length: 1) == nil, client.webCaretLeaped, turn == mark else { return }
        log?("ô web: ô đang có con trỏ rỗng, chữ vừa gõ nằm ở ô trước: từ mới bắt đầu ở đây")
        trace?("ô web: trang tự nhảy sang ô kế tiếp")
        engine.reset()
        endDirectWord()
        web = nil
        webOwed = nil
        webShadow = nil
        webDebt = nil
        webNextExpect = nil
        webResumeArmed = false
        forgetLine()
    }

    /// Sau rào đồng bộ (`webSettleSoon`) và một nhịp cho ứng dụng nhận báo cáo của trang, chưa gửi thêm gì: con trỏ của bộ
    /// đệm là con trỏ THẬT của trang sau mọi phím bộ gõ biết. So với con trỏ bộ gõ đang nhớ:
    /// - trùng, và chữ trước con trỏ đúng là chuỗi: vị trí của chuỗi là thật;
    /// - lệch mà trọn chữ của chuỗi nằm ngay trước con trỏ thật: đầu chuỗi đọc lúc bộ đệm còn cũ (trang chưa kịp báo ⌥⌫ / ⌘⌫ /
    ///   click) — dời cả chuỗi về chỗ thật;
    /// - lệch, chỉ phần gõ SAU lúc con trỏ có thể bị dời (`evidenceFrom`) nằm trước con trỏ thật: người dùng đã click chỗ khác
    ///   giữa chuỗi — chuỗi mới bắt đầu từ phần đó;
    /// - không khớp gì: không có bằng chứng (các đường cũ lo).
    @discardableResult
    private func webTryAnchor(_ client: TextClient) -> Bool {
        guard let s = webSettle else { return false }
        webSettle = nil
        if webCheck != nil { return false }             // (`webCheckLook` xem trước: nó biết phím nào có thể đã mất)
        // (Ô đang bôi đen một gợi ý tự điền ngay sau chữ vừa gõ thì vùng chọn bắt đầu ở con trỏ: vẫn là con trỏ thật.)
        let mark = turn
        guard var chain = web, !chain.proven || webDoubt, s.states == webStateCount,
              client.currentTime() - s.at >= Self.webSettleRead - 0.0005,
              let sel = client.selectedRange(), turn == mark else { return false }
        if !chain.proven, client.webTellsLate {
            if let start = webToldBefore(client, chain, sel), turn == mark {
                anchor += start - chain.start
                (chain.start, chain.caret) = (start, start + 1)
                (chain.proven, chain.trusted, chain.clean, chain.doubted) = (true, true, true, false)
                web = chain
                log?("ô web: trang báo chậm một phím, vừa báo ô như lúc trước chữ đầu tiên của chuỗi — chuỗi bắt đầu ở \(start)")
                trace?("ô web: trang báo chậm một phím: chuỗi bắt đầu ở chỗ vừa được báo")
                return true
            }
            guard turn == mark else { return false }
            if webOneBehind(client) {
                // Ô lúc nào cũng được báo chậm đúng một phím, và nó vừa cho thấy các chữ trước đó của chính chuỗi này nằm đúng ở đầu chuỗi: chỗ ấy là thật. Đợi thấy trọn chữ thì không bao giờ có.
                guard turn == mark, let newest = webHistory.last, let before = webHistory.last(where: { $0.key < newest.key && $0.text != newest.text }), before.text.utf16.count > chain.evidenceFrom else { return false }
                (chain.proven, chain.trusted, chain.clean, chain.doubted) = (true, true, true, false)
                web = chain
                log?("ô web: trang báo chậm một phím mà đã cho thấy \(before.text.debugDescription) ở \(chain.start) — vị trí chắc chắn")
                trace?("ô web: trang báo chậm một phím: vị trí chắc chắn")
                return true
            }
            if client.webUntold || turn != mark { return false }
        }
        let doubted = webDoubt || (webInKey && webHeldInDoubt && webPending != nil)
        if client.webSettledAll, web?.doubted == true { web?.heard = true }
        webDoubt = false
        /// Vẫn chưa biết từ ấy còn đó không: phím đang giữ còn phải chờ.
        var open = false
        if doubted, webPending != nil, !client.webSettledAll { (webDoubt, open) = (!webInKey, true) }       // (trang mới xử lý được một phần: hỏi tiếp, vẫn giữ phím)
        // (Trong lúc hỏi ô ở dưới, một phím khác có thể được xử lý trọn: nó phải thấy phím đang giữ còn chưa chắc. "cu", nghỉ, "5" rồi ⏎ tới đúng lúc ấy: "5" từng rơi vào tin kế tiếp.)
        webHeldInDoubt = doubted && webPending != nil
        defer { if turn == mark { webHeldInDoubt = open && webPending != nil } }
        /// Chuỗi vừa được dựng lại từ các phím đang nằm ở đây. Đang giữ một phím thì nó được gõ tiếp lên từ vừa dựng lại.
        func reclaimed(over n: Int = 0) -> Bool {
            let held = webPending
            guard turn == mark, sel.length == 0, held == nil || (!webPendingHeld && webTyped.last == held?.typed),
                  webReclaim(client, at: sel.location, held == nil ? webTyped : String(webTyped.dropLast()), then: held?.typed, all: client.webSettledAll, over: n), turn == mark else { return false }
            web?.proven = true
            web?.trusted = true
            web?.clean = true
            if let held {
                webPending = nil
                webPendingClient = nil
                webSerial &+= 1
                let page = webShadow ?? engine.displayed
                _ = engine.process(held.typed)
                webShadow = nil
                applyWebEdit(old: page, new: engine.displayed, client, atPosition: true)
            }
            // (Hỏi ô sau cùng: phím khác có thể được xử lý ngay giữa câu hỏi, mà từ thì đang dựng dở.)
            webNoteSuffix(client, at: sel.location)
            return turn == mark
        }
        // Từ đang gõ, đúng như trang đang có (lần sửa còn chờ thì trang chưa có nó — chỉ dùng khi trang chắc đã xử lý hết: ở trang tụt lại
        // vài phím, một hai chữ thô ấy trùng với một trạng thái cũ là chuyện thường).
        let page = webShadow ?? (client.webSettledAll ? webPending?.old : nil) ?? engine.displayed
        let units = Array((webBefore + page).utf16)
        func shows(_ n: Int) -> Bool {
            guard n > 0 else { return true }
            guard sel.location >= n, let t = client.text(location: sel.location - n, length: n), turn == mark else { return false }
            webCaseGone(t, sel.location - n)
            if Array(t.utf16) == Array(units.suffix(n)) { return true }
            // (Ô EditContext không báo lại lần sửa để con trỏ nguyên chỗ, ô tên đăng nhập bỏ hết dấu: cùng những chữ cái ấy, đúng chỗ, chỉ khác dấu. "as", nghỉ, "k" ở VS Code: "ask" chứ không
            // phải "ák".)
            if doubted, webPending != nil, sel.location == chain.caret, client.webSettledAll, Self.sameLetters(t, String(decoding: units.suffix(n), as: UTF16.self)), webMayShow(t, units, at: chain.caret) { return true }
            // (Khớp trọn chuỗi mà phải bỏ qua hoa thường: ký tự đứng trước nó cũng phải đúng. "xong rồi", ⏎, "Rồi" lúc trang khựng: "rồi" của dòng trên từng bị nhận là từ vừa gõ.)
            guard n < units.count || webStartMatches(client, chain, at: sel.location - n), turn == mark else { return false }
            // (Trang đã làm xong mọi phím, và từ đầu ô tới con trỏ chỉ có đúng chuỗi này: ô viết hoa mọi chữ thì một chữ "D" cũng đủ là "d" vừa gõ.)
            return webMatches(t, units.suffix(n), moved: sel.location != chain.caret && !(client.webSettledAll && n == units.count && sel.location == n))
        }
        let delta = sel.location - chain.caret
        if delta == 0, chain.evidenceFrom >= units.count, webPlaceHolds(client, sel.location) == false {
            // Từ lúc con trỏ có thể đã bị dời chưa có chữ nào thêm vào, nên bộ đệm còn nguyên chữ cũ chưa nói lên gì: trang tự xoá trắng ô (tin nhắn gửi bằng nút bấm) thì trình duyệt không được
            // báo. Con trỏ trên màn hình thì đã không còn ở cuối chuỗi.
            guard turn == mark, let p = webPending else { return false }
            log?("ô web: con trỏ trên màn hình không còn ở cuối chuỗi — \(p.typed.debugDescription) đi nguyên văn trước")
            webShadowStart(client, old: p.old, typed: p.typed)
            return false
        }
        if delta == 0, shows(units.count) {
            // đúng chỗ bộ gõ đang nhớ, đúng chữ
            // … trừ khi ngay trước chuỗi vừa có ⏎ mà ở đây chưa thấy nó, và trang còn chưa làm xong mọi phím: chữ cái vừa gõ là do trình duyệt đoán vào sau tin vừa gửi. (Telex "uwc" ngay sau ⏎, trang
            // bận một phần năm giây: từng ra "uức".)
            guard client.webSettledAll || chain.proven || webStartMatches(client, chain, at: chain.start) else { return false }
        } else if delta == 0 {
            // Con trỏ trùng số mà chữ trước nó không phải chuỗi này: người dùng click qua lại rồi về đúng một con số cũ (click bộ gõ
            // chưa thấy). Coi là thật thì lần sửa kế tiếp đè lên chữ khác ("cấp" + "khóa" ra "cấoas…").
            return reclaimed()
        } else if chain.caret - chain.start == units.count, shows(units.count) {
            log?("ô web: trang cho thấy chuỗi bắt đầu ở \(chain.start + delta) (bộ gõ đang nhớ \(chain.start))")
            chain.start += delta
            chain.caret += delta
            anchor += delta
        } else {
            if reclaimed() { return true }
            if doubted, chain.proven, turn == mark, client.webSettledAll {
                // Trang đã xử lý mọi phím mà chuỗi không còn ở đây, và mới thấy một chữ gõ sau đó: chưa biết đủ để dựng lại. Hỏi tiếp sau phím kế.
                web?.proven = false
                web?.trusted = false
                web?.adopted = true
                web?.evidenceFrom = max(0, units.count - 1)
                web?.doubted = true
                return false
            }
            guard !doubted || !chain.proven, !chain.doubted || client.webSettledAll, turn == mark, webRebase(units, at: sel.location, page: page, shows: shows), let rebased = web else {
                webNoticeNextBox(client, sel, turn: mark)
                return false
            }
            chain = rebased
        }
        if delta == 0, client.webSettledAll, chain.joins, !webPendingHeld, let p = webPending {
            // Các chữ vừa gõ đứng sát ngay sau một từ có sẵn, giờ đã chắc: phím đang giữ là dấu của cả từ ấy.
            if let joined = webJoinBefore(client, page: p.old, held: p.typed) { webPending = (joined, engine.displayed, p.typed) }
            guard turn == mark, let now = web else { return false }
            chain = now
        }
        if doubted, delta == 0, let p = webPending, client.webSettledAll {
            webGapSerial = nil              // (trang đã làm xong cả cú bấm chuột vừa rồi, và con trỏ vẫn ở đây)
            if webTerminalUndecided != nil {
                // Ô không có con trỏ trên màn hình, vừa bấm chuột vào: cú bấm ấy có thể đã sang một terminal vẽ trong trang. Trang đã trả lời xong, và chữ gõ trước đó còn nguyên trong ô: vẫn là nó.
                let same = webShowsKept(client, held: true)
                guard turn == mark else { return false }
                if same {
                    webTerminalUndecided = nil
                    webLine = nil
                    webPlainKeyAt = client.currentTime()
                    client.webFieldIsSame()
                } else if !webKeeps(client) {
                    guard turn == mark else { return false }
                    webDoubtChain(p.old)
                    webShadowStart(client, old: p.old, typed: p.typed)
                    return false
                }
            }
        }
        if doubted, delta == 0, let p = webPending {
            // Chuỗi vẫn ở chỗ của nó: phím đang giữ thì sửa được rồi — nếu con trỏ trên màn hình cũng còn đứng đúng chỗ ấy. Bộ đệm thì chưa nói lên gì: chưa có chữ nào gõ sau quãng nghỉ, mà trang tự
            // xoá trắng ô không báo cho trình duyệt. Trang vừa đứng hình thì con trỏ ấy cũng chưa kịp vẽ lại. Không chắc thì phím ấy đi thẳng.
            let stands = client.webAnswerTook <= Self.webStalled && (webPlaceHolds(client, sel.location) == true || (turn == mark && (webStandsStill(client) || webBeyondHome(client, sel.location) || webNeverSilent(client)
                // (Đang gõ liền tay, và các chữ vừa gõ nằm ngay trước con trỏ: ô chưa tự xoá trắng.)
                || (client.webSettledAll && webAwayAt != webKeyCount && webShowsTyped(client, held: true)))))
            guard turn == mark else { return false }
            guard stands else {
                if client.webSettledAll, turn == mark {
                    // Con trỏ trên màn hình không nói gì được (ô không cho biết, hay vừa bấm chuột vào sau một từ có sẵn), nhưng trang đã xử lý hết mọi thứ trước phím này mà bộ đệm vẫn là
                    // chuỗi ấy: chỉ còn chuyện trang lặng lẽ xoá trắng ô. Sửa, rồi kiểm lại.
                    if webEditThenCheck(client, old: p.old, new: p.new, typed: p.typed) { return true }
                    guard turn == mark else { return false }
                }
                if webInKey, !webKeyPrints { open = true; return false }          // (`flushWebPending`, in front of this key)
                webDoubtChain(p.old)
                webShadowStart(client, old: p.old, typed: p.typed)
                return false
            }
        }
        if doubted, chain.proven, delta == 0 { return webPending != nil }          // (chuỗi vẫn ở chỗ của nó: chỉ là trang chậm)
        (chain.recased, chain.capitals) = (web?.recased ?? false, web?.capitals ?? false)           // (vừa thấy ở các phép so trên)
        if !chain.proven, !chain.trusted { chain.onAnswer = true }
        chain.proven = true
        chain.trusted = true
        chain.clean = true
        (chain.doubted, chain.heard) = (false, false)
        webGapSerial = nil
        webWitness = nil
        web = chain
        // Chuỗi mới bắt đầu ở sau mấy phím đã lỡ tính vào ô cũ: chúng vẫn nằm nguyên văn ngay trước nó.
        if webTyped.utf16.count > units.count, chain.start > 0, webShadow == nil, reclaimed(over: units.count) { return true }
        guard turn == mark else { return false }
        webNoteSuffix(client, at: sel.location)
        guard turn == mark else { return false }        // (một phím vừa được xử lý ngay giữa câu hỏi ấy: phần còn lại là việc của nó)
        // (Nó đã làm xong mọi phím và ô đang đúng như chuỗi: từ đây con trỏ có đổi là do ai đó dời nó — dù chuỗi mới có một chữ, và cú bấm chuột chưa ai báo.)
        // (`webAnsweredAll`: and has had the time to report. Another question may have been answered a moment ago: the browser still shows the message just sent, "u" of the next one stood behind it — "uwcs": "uức".)
        if webAnsweredFully(client), webPending == nil, webShadow == nil { webToldState = webStateCount }
        // (Chữ vừa gõ đứng sát ngay sau một từ có sẵn: ghép ngay lúc này. Đợi tới phím sau thì một quãng nghỉ hay cú bấm chuột ở giữa làm chỗ ấy lại chưa chắc, "lớ" + "n", nghỉ, "2" ra "lớn2".)
        if web?.joins == true, webPending == nil, webShadow == nil, !engine.isEmpty {
            _ = webJoinBefore(client, page: engine.displayed)
            guard turn == mark else { return false }
        }
        if delta != 0 {
            webNoteFiller(client)
            guard turn == mark else { return false }
        }
        log?("ô web: trang đã trả lời — vị trí chắc chắn\(delta == 0 ? "" : " (lệch \(delta))")")
        trace?("ô web: trang đã trả lời: vị trí chắc chắn")
        return true
    }

    /// Con trỏ đã bị dời giữa chuỗi (người dùng click chỗ khác, trang tự xoá ô…): trước con trỏ thật, ở `location`, chỉ có phần gõ SAU lúc đó
    /// (`evidenceFrom`) — chuỗi mới bắt đầu từ phần đó. `units`: chữ của chuỗi; `page`: từ đang gõ, đúng như trang đang có.
    private func webRebase(_ units: [UInt16], at location: Int, page: String, shows: (Int) -> Bool) -> Bool {
        guard let chain = web else { return false }
        var since = units.count - chain.evidenceFrom
        let mark = turn
        if let before = chain.evidenceBefore, before < chain.evidenceFrom, units.count - before < units.count, shows(units.count - before) { since = units.count - before }
        guard turn == mark, since >= 0, since < units.count, page.utf16.count <= since || chain.adopted, shows(since) else { return false }
        let kept = String(decoding: units.suffix(since), as: UTF16.self)
        var page = page
        if !kept.hasSuffix(page) {
            // Từ đang gõ là từ nhận lại từ chữ trong ô (`webAdopt`) cộng các phím vừa gõ, mà chữ ấy không còn ở đó: gõ lại riêng các phím ấy.
            // (Đang giữ một phím thì lần sửa của nó tính theo từ cũ: để `webResync` đọc lại.)
            guard chain.adopted, webPending == nil, !kept.isEmpty, page.hasSuffix(kept) else { return false }
            let word = Engine(options: engine.options)
            word.capsLock = engine.capsLock
            guard kept.allSatisfy({ word.process($0) != nil }) else { return false }
            engine.reset()
            for ch in kept { _ = engine.process(ch) }
            adopted = nil
            page = kept
            webShadow = engine.displayed == kept ? nil : kept
        }
        log?("ô web: con trỏ đã bị dời giữa chuỗi — chuỗi mới ở \(location - since)")
        webBackRestarted(found: since, at: location)
        var moved = WebChain(caret: location, start: location - since, proven: false)
        (moved.recased, moved.capitals) = (web?.recased ?? false, web?.capitals ?? false)           // (vừa thấy lúc so)
        web = moved
        webBefore = String(kept.dropLast(page.count))
        anchor = location - since + webBefore.utf16.count
        webSetHistory(kept)
        let owed = webOwed
        if webOwedValid == nil {
            // Phần còn nợ có cả chữ không còn ở đó. Phần còn lại toàn phím đi nguyên văn: chữ đáng ra phải là do chính các phím ấy gõ nên.
            let raw = webBefore, typed = !raw.isEmpty && (owed?.raw.hasSuffix(raw) ?? false)
            let right = typed ? retyped(raw) : raw
            webOwed = right != raw ? (raw, right) : nil
            webDebt = nil
            if right != raw { webDebtAdd(page: raw, wanted: right, starts: true) }
        }
        return true
    }

    /// Phím gần nhất mà sau nó `webCatchUp` đã phải hỏi trang.
    private var webAskedAt = -1
    /// Chuỗi dài bao nhiêu ngay trước phím đầu tiên đi nguyên văn (`webShadow`).
    private var webShadowFrom = 0

    // MARK: Sửa ngay, rồi kiểm lại

    /// Chromium, ô không cho biết con trỏ đứng ở đâu trên màn hình (`webNoCaretToSee`; ô chat của Zalo). Sau một quãng nghỉ, trang có thể đã tự xoá trắng nó — tin nhắn gửi bằng nút bấm — mà
    /// không gì báo cho bộ gõ: bộ đệm vẫn là chữ cũ. Từ 1.15.8 tới 1.20 phím dấu đầu tiên ở đó đi thô để dò, trang trả lời rồi mới thành dấu: con số nháy ra hai khung hình ở mọi chỗ người gõ
    /// dừng tay giữa một từ (người dùng báo 28/12/2026; đo: 40% phiên gõ có nghỉ tay).
    /// Nay phím dấu được giữ lại chừng một khung hình, hỏi trang (cú click sang ô khác, trang đang khựng: `webTryAnchor` lo), rồi sửa như ở mọi ô khác. Ô đã bị xoá trắng thì vùng thay nằm ngoài chữ của nó, trang bỏ cả lần sửa: trả lời xong mọi phím mà vẫn không thấy chữ mới đâu là biết, và chỉ khi đó phím
    /// mới được đưa ra thô (`webCheckLost`).
    private struct WebCheck {
        /// (`typed`: one key, or the marks that came right behind each other before anything could be known.)
        let old: String, typed: String, key: Int
        /// Chữ lần sửa đặt vào ô, và chỗ của nó.
        let insert: String, start: Int
        /// Chữ của chuỗi ngay trước lần sửa, và cả đoạn cuối của chuỗi tới hết từ cũ, đọc lúc sửa (nhiều nhất tám đơn vị): từ hết rồi thì không suy lại được nữa.
        let front: [UInt16], word: [UInt16]
        /// Lần sửa để con trỏ nguyên chỗ; và ô chưa từng báo lại lần nào như vậy (`webEcho`): không thấy nó thì chưa nói lên gì, tới khi có phím sau nó.
        let same: Bool, mute: Bool
        /// Phím ấy không tới sau một quãng nghỉ dài: phím kế tiếp không phải đợi phép kiểm này.
        let soft: Bool
        /// `webTouched` at that key.
        let touched: Bool
        /// When the edit was sent.
        let at: Double
        /// Nothing came after it, so the key itself was put at the caret to make the box report what it holds (it is then the first of `after`): what it put there ("w" shows as "ư" at the start of a word).
        var probe: String?
        /// Các phím ra chữ đã đi thẳng từ lúc ấy.
        var after = ""
        /// … và chúng nằm trên trang thành chữ gì.
        var onPage: String { probe.map { $0 + after.dropFirst(typed.count) } ?? after }
        /// Trang đã trả lời sau phím thứ mấy, lúc nào; và mấy lần riêng biệt.
        var answered: (key: Int, at: Double)?, answers = 0
    }
    private var webCheck: WebCheck?
    private var webCheckSerial = 0
    /// Trang trả lời xong mà từng này giây sau vẫn chưa báo chữ mới: nó không nhận lần sửa.
    private static let webCheckFor = 0.03
    /// A page with nothing to do answers at once (1-2 ms). One that took longer was still at work, perhaps with the edit behind that work: look and ask again instead of showing the key.
    private static let webIdleAnswer = 0.004
    /// How long the last answers took: the quickest of them came from an idle page (Zalo on the user's Mac: 2 to 5 ms, VS Code under one).
    private var webAnswers: [Double] = []
    /// No key for this long after an edit: the hand has stopped (people type 60-200 ms apart).
    private static let webHandStops = 0.13

    /// Ô chưa chứng tỏ gì (mới có một chữ cái, rồi nghỉ tay) mà hỏi ngay trong phím này thì biết nó giữ chữ.
    private func webProvesPlain(_ client: TextClient, _ old: String) -> Bool {
        let mark = turn
        guard webInKey, !webGuessFree, !old.isEmpty, webShadow == nil, webPending == nil, client.webTerminal(typedBefore: true, atWordStart: false) == false, turn == mark else { return false }
        webTerminalUndecided = nil
        webLine = nil
        webPlainKeyAt = client.currentTime()
        return true
    }

    /// `soft`: lần sửa đi ngay trong phím, không giữ phím nào: tay chỉ vừa ngưng chưa đầy một giây, mà ngần ấy cũng đủ để bấm nút gửi rồi gõ tiếp. Chỉ thêm phép kiểm.
    private func webEditThenCheck(_ client: TextClient, old: String, new: String, typed: Character, soft: Bool = false) -> Bool {
        guard !webGuessFree, webShadow == nil, webOwedValid == nil, webLine == nil, webGapSerial == nil, client.webHoldsText, let chain = web else { return false }
        if soft { guard webSettles, webPending == nil, webCheck == nil, !chain.visited, webNoCaretToSee(client), !webNeverSilent(client) else { return false } }
        let a = Array(old.utf16), b = Array(new.utf16), common = zip(a, b).prefix(while: { $0 == $1 }).count, start = anchor + common
        // (Lần sửa ở ngay đầu ô: ô trống cũng nhận nó và trông y như thật, kiểm lại không biết được. "ờ" gửi bằng nút bấm, "1 cái" từng ra "ớ cái".)
        guard a.count > common, b.count > common, start > 0 || chain.visited else { return false }
        let tail = Array((webBefore + old).utf16.suffix(8)), mark = turn
        guard let sel = client.selectedRange(), sel.length == 0, sel.location == chain.caret, sel.location >= tail.count,
              let shown = client.text(location: sel.location - tail.count, length: tail.count), turn == mark,
              webMatches(shown, tail[...], moved: false) || (webEditState == webStateCount && Self.sameLetters(shown, String(decoding: tail, as: UTF16.self))) else { return false }
        let mute = a.count == b.count && !webEchoesHere(client)
        guard turn == mark else { return false }
        log?("ô web: ô không cho biết con trỏ ở đâu — sửa \(old.debugDescription) → \(new.debugDescription), kiểm lại sau")
        trace?("ô web: \(soft ? "ngay trong phím" : "đã giữ phím và hỏi trang"): sửa \(a.count - common) đơn vị ngay, kiểm lại sau")
        webPending = nil                // (tới đây mới lấy ra: phím chen vào giữa các câu hỏi trên thì tự gửi nó)
        webPendingClient = nil
        webSerial &+= 1
        applyWebEdit(old: old, new: new, client, atPosition: !soft)
        web?.proven = true
        web?.trusted = true
        // (Con trỏ vừa được người gõ dời tới chính từ này, và trang vừa báo thế: nó còn sống, không có gì phải kiểm lại. Ô soạn mã của VS Code không báo lại lần sửa ấy, kiểm lại thì phải đưa phím ra để hỏi.)
        if chain.visited { return true }
        webCheck = WebCheck(old: old, typed: String(typed), key: webKeyCount, insert: String(decoding: b[common...], as: UTF16.self), start: anchor + common,       // (`webFiller`: chuỗi có thể vừa lùi lại)
                            front: Array((webBefore.utf16 + a[..<common]).suffix(8)), word: tail, same: a.count == b.count, mute: mute, soft: soft, touched: webTouched, at: client.currentTime())
        webCheckSerial &+= 1
        // (Hỏi trang ở lần xem đầu; các lần sau chỉ đọc bộ đệm. "1", ⏎ cách nhau 60 ms ở một ô vừa tự xoá trắng: con số phải kịp ra trước ⏎.)
        webCheckSoon(client, serial: webCheckSerial, looks: soft ? [0.01, 0.015, 0.025, Self.webHandStops - 0.05, 0.03, 0.01, 0.05, 0.15, 0.4, 1.2] : [0.01, 0.008, 0.01, 0.0125, 0.015, 0.05, 0.15, 0.4, 1.2])
        return true
    }

    /// Another mark came before anything could be known about the edit before it (`c`, sent at once): it was edited at once as well, as 1.20.0 did, and one check stands for both. In a box that had emptied itself both fell
    /// outside ("ban", the send button, "15h": "h").
    private func webCheckBoth(_ client: TextClient, _ c: WebCheck, new: String, typed: Character) {
        let a = Array(c.old.utf16), b = Array(new.utf16), common = zip(a, b).prefix(while: { $0 == $1 }).count
        // (Hai phím ấy hợp lại chỉ là gõ thêm vào cuối từ cũ thì cũng thế: "ban", nút gửi, "sao" từng mất cả ba chữ.)
        guard b.count > common, anchor + common > 0 else { return }
        webCheck = WebCheck(old: c.old, typed: c.typed + String(typed), key: webKeyCount, insert: String(decoding: b[common...], as: UTF16.self), start: anchor + common,
                            front: Array((webBefore.utf16 + a[..<common]).suffix(8)), word: c.word, same: a.count == b.count, mute: a.count == b.count && c.mute, soft: true, touched: c.touched || webTouched, at: client.currentTime())
        webCheckSerial &+= 1
        webCheckSoon(client, serial: webCheckSerial, looks: [0.01, 0.015, 0.025, Self.webHandStops - 0.05, 0.03, 0.01, 0.05, 0.15, 0.4, 1.2])
    }
    /// The unanswered check of the mark right before this key.
    private var webCheckOpen: WebCheck?

    private func webCheckSoon(_ client: TextClient, serial: Int, looks: [Double]) {
        guard let delay = looks.first else { webCheck = nil; return }
        client.schedule(after: delay) { [weak self, weak client] in
            guard let self, let client, self.webCheckSerial == serial, self.webCheck != nil else { return }
            self.webCheckLook(client)
            guard self.webCheckSerial == serial, self.webCheck != nil else { return }
            self.webCheckSoon(client, serial: serial, looks: Array(looks.dropFirst()))
        }
    }

    /// `now`: hỏi ngay trong một phím; trang vừa trả lời xong.
    private func webCheckLook(_ client: TextClient, now: Bool = false) {
        guard let c = webCheck, now || !webInKey, web != nil, webShadow == nil || !c.after.isEmpty, webPending == nil else { return }
        let mark = turn, n = c.insert.utf16.count
        if c.probe == nil, let taken = webTaken(client, c), turn == mark {
            webCheck = nil
            log?("ô web: ô đã tự xoá trắng mà vẫn nhận lần sửa vừa rồi, trả phím ấy về: các phím vừa rồi là của một từ mới")
            trace?("ô web: lần sửa vừa rồi rơi vào một ô đã tự xoá trắng: trả phím ấy về")
            // (Hai việc: Blink giữ con trỏ ở chỗ cũ khi nó đứng trước vùng thay (`ReplaceTextAndKeepSelection`), mà ở ô vừa trống nó đứng ở đầu ô: chữ gõ tiếp sẽ rơi vào TRƯỚC phím này, "ao s". Chèn phím ấy ở con
            // trỏ rồi thay cả đoạn, kể cả nó, thì con trỏ đứng sau chữ dù trước đó nó ở đầu hay ở cuối. Và InputMethodKit không chuyển chuỗi rỗng đi: không có cách nào chỉ xoá.)
            client.insertText(c.typed)
            client.webFieldWasCleared()
            webChainTyped(client, keys: c.typed + c.after, over: c.typed + c.insert + c.after, at: taken.own)          // (Telex: "w" mở đầu tin mới thì ra "ư")
            return
        }
        guard turn == mark else { return }
        let there = client.text(location: c.start, length: n)
        guard turn == mark else { return }
        if let there, webMatches(there, Array(c.insert.utf16)[...], moved: false) {
            // (Ô đã tự xoá trắng mà còn giữ một ký tự của riêng nó — chỗ giữ chỗ, dấu xuống dòng — thì nhận cả lần sửa ở ngay sau ký tự ấy: đứng trước lần sửa khi ấy không phải chữ của từ.)
            if !c.front.isEmpty, c.start >= c.front.count {
                let front = client.text(location: c.start - c.front.count, length: c.front.count)
                guard turn == mark else { return }
                if let front, !webMatches(front, c.front[...], moved: false), !Self.sameLetters(front, String(decoding: c.front, as: UTF16.self)) {
                    webCheck = nil
                    trace?("ô web: lần sửa vừa rồi rơi vào một ô đã tự xoá trắng: trả phím ấy về")
                    let whole = c.typed + c.after
                    client.replaceText(location: c.start, length: n, with: c.typed)
                    webChainFrom(client, raw: whole, endingAt: c.start + whole.utf16.count)
                    return
                }
            }
            if c.probe != nil { webCheckTakeBack(client, c); return }
            webCheck = nil                                              // trang đã nhận
            // (Con trỏ còn nguyên chỗ: có ai vừa dời nó thì chính lần dời ấy làm trang báo lại cả chữ.)
            if c.same, c.after.isEmpty, c.key == webKeyCount, let sel = client.selectedRange(), sel.length == 0, sel.location == web?.caret, turn == mark {
                webEcho = (c.start, Array(there.utf16))
            }
            guard turn == mark else { return }
            if webShadow != nil {
                web?.proven = true
                web?.trusted = true
                webCatchUp(client, settled: false)
            }
            return
        }
        if now { return }                                               // (không thấy lần sửa: ô đã trống, phím ấy đúng là chữ của tin mới)
        // (Nothing was held for this one: 1.20.0 edited here and went on. While the hand is still typing the next key will tell; a question now may fall into a stall of the page and hold that key up, and a witness
        // key would stand in the box when return, an arrow or ⌫ comes. Only when the hand has stopped.)
        if c.soft, c.after.isEmpty, client.currentTime() - c.at < Self.webHandStops { return }
        guard let answered = c.answered, answered.key == webKeyCount else {
            // Hỏi trang. (Nó còn đang bận thì chưa nói lên gì; ô không hỏi được thì thôi: lần sửa coi như đã vào.)
            let now = client.currentTime()
            guard webSettles, now >= webSettleRetryAt else { return }
            let heard = client.settleFully(anew: c.answers > 0), after = client.currentTime()
            webNoteAnswer(client, heard)
            guard turn == mark else { return }
            if heard, client.webSettledAll {
                webCheck?.answered = (webKeyCount, after)
                webCheck?.answers += 1
            } else if !heard, after - now > Self.webHang { webSettleRetryAt = after + Self.webHangPause }
            return
        }
        // (Trả lời xong thì vài mili giây sau bộ đệm mới có lần báo cuối. Đã có phím đi sau lần sửa mà trang xử lý xong cả nó thì thứ tự nói đủ rồi, không phải đợi thêm.)
        let since = client.currentTime() - answered.at
        // (Chuột đã dời đi từ phím gần nhất: người dùng có thể vừa bấm sang ô khác. Lần sửa đã vào ô cũ trước đó rồi; đưa phím nào ra lúc này là gõ vào một ô không liên quan.)
        if client.webPointerAway { webCheck = nil; return }
        if c.mute, c.after.isEmpty {
            // Ô không báo lại, hay đã tự xoá trắng: chưa biết. Nhưng trang đã làm xong mọi thứ, nên từ đây con trỏ có đổi là do ai đó dời nó (hay do phím kế tiếp, lúc ấy phép kiểm này trả lời).
            if since >= Self.webSettleRead - 0.0005, let sel = client.selectedRange(), sel.length == 0, sel.location == web?.caret, turn == mark { webCaughtUp = webStateCount }
            // (Không cú bấm chuột nào, con trỏ chuột đứng yên từ phím trước: không gì có thể đã xoá trắng ô. Đây là một ô không báo lại — ô soạn tin của ứng dụng Claude —, đưa phím ra để hỏi thì con số nháy
            // lên vô ích. Phím kế tiếp sẽ cho thấy.)
            if turn == mark, since >= Self.webCheckFor, c.touched || webEchoed != false { webCheckProbe(client, c) }
            return
        }
        guard since >= (c.after.isEmpty && c.answers < 2 ? Self.webCheckFor : Self.webSettleRead - 0.0005) else { return }
        if c.after.isEmpty, c.answers < 2 {
            // Chưa có phím nào đi sau lần sửa để làm chứng, mà trang có việc riêng của nó chen vào thì một câu trả lời có khi vẫn đứng trước lần sửa. Hỏi thêm một câu nữa rồi mới kết luận: nhầm ở đây là
            // thừa hẳn một con số.
            let asked = client.currentTime()
            guard asked >= webSettleRetryAt else { return }
            let heard = client.settleFully(anew: true), after = client.currentTime()
            webNoteAnswer(client, heard)
            guard turn == mark else { return }
            if heard, client.webSettledAll {
                webCheck?.answered = (webKeyCount, after)
                webCheck?.answers += 1
                webCheckSerial &+= 1
                webCheckSoon(client, serial: webCheckSerial, looks: [Self.webSettleRead, 0.03, 0.1, 0.4, 1.2])
            } else if !heard, after - asked > Self.webHang { webSettleRetryAt = after + Self.webHangPause }
            return
        }
        // (However many answers: a page with a queue of its own may still have the edit before it. Only a key behind the edit is a witness, the page takes them in order. "tie", a rest, "6" while it had three
        // jobs of 50 ms to do: "tiê6".)
        if c.after.isEmpty { webCheckProbe(client, c) } else { webCheckLost(client, c) }
    }

    /// Ô của một trình soạn — ProseMirror (ứng dụng Claude), Lexical, Quill, Slate (Discord); đo trên VS Code thật ngày 28/12/2026 — lúc trống vẫn giữ một hai ký tự của riêng nó (dấu xuống dòng, U+FEFF), nên lần
    /// sửa ở chữ thứ hai, thứ ba của từ cũ không rơi ra ngoài mà được chèn vào: "ban", nút gửi, "sao" từng ra "ao án". Khi ấy cả ô chỉ có đúng chữ vừa đặt vào, cùng các phím gõ sau đó — con trỏ có khi đứng trước nó
    /// —, thiếu hẳn phần đứng trước của từ. Trả về số ký tự riêng ở đầu ô, và độ dài phần phải thay.
    private func webTaken(_ client: TextClient, _ c: WebCheck) -> (own: Int, length: Int)? {
        // (Trước lần sửa chỉ có ký tự giữ chỗ của chính ô ấy thì không thiếu gì cả: "d", "9" ở một ô bảng tính của Google Sheets từng ra "9".)
        guard c.start > 0, c.front.contains(where: { !Self.webFillers.contains($0) && $0 != 0x0A && $0 != 0x0D }) else { return nil }
        let both = [c.insert + c.after, c.after + c.insert].map { Array($0.utf16) }, n = both[0].count
        for own in 0...1 {
            guard own == 0 || client.text(location: 0, length: 1).map({ $0 == "\u{FEFF}" || $0 == "\n" }) ?? false else { return nil }
            guard let shown = client.text(location: own, length: n).map({ Array($0.utf16) }), both.contains(shown),
                  client.text(location: own + n, length: 1).map({ $0.allSatisfy { $0.isNewline || $0 == "\u{FEFF}" } }) ?? true else { continue }
            // (Ô còn sống thì con trỏ đứng sau hết mọi chữ của nó: dòng đầu đọc giống hệt chữ vừa sửa — "ôi", xuống dòng, "thôi" — thì chưa phải một ô đã trống.)
            guard let sel = client.selectedRange(), sel.length == 0, sel.location <= own + n else { return nil }
            return (own, n)
        }
        return nil
    }

    /// The page has handled everything and the edit is still not to be seen: the box has emptied itself, or it keeps quiet about edits that leave the caret in place. No further key has come to tell which, and
    /// waiting for one loses this key ("1", return) or shows nothing for as long as the hand rests. The key itself, put at the caret, moves the caret: then both kinds of box report what they hold.
    private func webCheckProbe(_ client: TextClient, _ c: WebCheck) {
        guard client.webAnswerTook <= max(Self.webIdleAnswer, 2.5 * (webAnswers.min() ?? 0)) else { webCheck?.answered = nil; return }
        let mark = turn, sel = client.selectedRange()
        guard turn == mark else { return }
        // (The caret is neither where this word ends nor at the start of an emptied box: the user is in another field, and the page took the edit before that.)
        guard let sel, sel.length == 0, sel.location == anchor + c.old.utf16.count || sel.location == web?.caret || sel.location == 0 else { webCheck = nil; return }
        log?("ô web: không thấy lần sửa vừa rồi, cũng chưa có phím nào sau nó: đưa chính phím ấy ra để hỏi")
        trace?("ô web: không thấy lần sửa vừa rồi, cũng chưa có phím nào sau nó: đưa chính phím ấy ra để hỏi")
        let probe = retyped(c.typed)
        webCheck?.probe = probe
        webCheck?.after = c.typed
        webCheck?.answered = nil
        webCheck?.answers = 0
        client.insertText(probe)
        webNoteInsert(probe)
        webCheckSerial &+= 1
        webCheckSoon(client, serial: webCheckSerial, looks: [Self.webSettleAfter, 0.008, 0.012, 0.03, 0.1, 0.3, 1, 3])
    }
    /// The edit is there after all: the probing key goes out again, and this field is known to keep quiet.
    private func webCheckTakeBack(_ client: TextClient, _ c: WebCheck) {
        log?("ô web: lần sửa vẫn ở trong ô, ô này không báo lại: rút phím hỏi ra")
        trace?("ô web: lần sửa vẫn ở trong ô, ô này không báo lại: rút phím hỏi ra")
        webCheck = nil
        client.replaceText(location: c.start, length: c.insert.utf16.count + c.onPage.utf16.count, with: c.insert + c.after.dropFirst(c.typed.count))
        webMuteAt = (c.start, Array(c.old.utf16.suffix(c.insert.utf16.count)), c.insert)
        if c.same { webEchoed = false }
        (webCaughtUp, webToldState) = (-1, -1)          // (trang lại vừa nhận thêm việc: con trỏ nó đang báo còn đứng sau phím hỏi)
        // (Phím dấu gõ trong lúc chờ đã đi thô: chỗ của từ nay đã chắc, sửa luôn cùng lúc.)
        web?.proven = true
        web?.trusted = true
        if let raw = webShadow, webOwedValid == nil {
            webShadow = nil
            webSerial &+= 1
            applyWebEdit(old: raw, new: engine.displayed, client, atPosition: true)
        } else if webNeedsProof {
            webShadowWatch(client)
        }
    }

    /// Trang đã xử lý hết mọi phím mà lần sửa không ở trong ô: ô vừa tự xoá trắng. Phím ấy mở đầu một từ mới ở đó.
    private func webCheckLost(_ client: TextClient, _ c: WebCheck) {
        trace?("ô web: trang không nhận lần sửa vừa rồi (ô đã tự xoá trắng): đưa phím ấy ra")
        // Đã gõ tiếp: các phím ấy đang ở trong ô, thiếu phím này ở trước chúng.
        let raw = Array(c.onPage.utf16), mark = turn
        guard let sel = client.selectedRange(), sel.length == 0, sel.location >= raw.count,
              let shown = client.text(location: sel.location - raw.count, length: raw.count), turn == mark, webMatches(shown, raw[...], moved: false) else {
            // (Keys the page has not reported yet stand in the wrong order there: look again.)
            if turn == mark { if c.answers < 3 || c.probe != nil { webCheck?.answered = nil } else { webCheck = nil } }
            return
        }
        let at = sel.location - raw.count, whole = c.probe != nil ? c.after : c.typed + c.after
        if at == c.start, !c.front.isEmpty, at >= c.front.count, let front = client.text(location: at - c.front.count, length: c.front.count), Self.sameLetters(front, String(decoding: c.front, as: UTF16.self)) {
            guard turn == mark else { return }
            if c.answers < 3 { webCheck?.answered = nil } else if c.probe != nil { webCheckTakeBack(client, c) } else { webCheck = nil }
            return
        }
        guard turn == mark else { return }
        // (Từ ấy vẫn đứng ngay trước chúng, chỉ là không có dấu: ô bỏ hết dấu — tên đăng nhập — đã nhận lần sửa.)
        let n = c.word.count
        if at >= n, n > 0, let front = client.text(location: at - n, length: n), Self.sameLetters(front, String(decoding: c.word, as: UTF16.self)) {
            guard turn == mark else { return }
            // (Or the page has not reported yet: the browser puts a key it has just sent behind the text it last heard of. Three answers, each with time for a report, before believing it.)
            if c.answers < 3 { webCheck?.answered = nil; return }
            webCheck = nil
            if c.probe != nil, c.same, let last = c.insert.last.map(String.init) { client.replaceText(location: at - last.utf16.count, length: last.utf16.count + raw.count, with: last + c.after.dropFirst(c.typed.count)) }
            return
        }
        guard turn == mark else { return }
        webCheck = nil
        log?("ô web: ô đã tự xoá trắng: các phím vừa rồi là của một từ mới")
        client.webFieldWasCleared()
        webChainTyped(client, keys: whole, over: c.onPage, at: at)
    }

    /// Chuỗi mới: các phím `keys` gõ từ `at`, đang nằm trên trang thành `page`. Đặt thẳng chữ đúng của chúng vào chỗ ấy.
    private func webChainTyped(_ client: TextClient, keys: String, over page: String, at: Int) {
        webChainFrom(client, raw: keys, endingAt: at + keys.utf16.count)
        let done = retyped(webBefore, codes: webTakesCodes(after: "")), text = done + engine.displayed
        (webBefore, webShadow, webOwed, webDebt) = (done, nil, nil, nil)
        anchor = at + done.utf16.count
        web?.caret = at + text.utf16.count
        webSetHistory(text)
        if text != page { client.replaceText(location: at, length: page.utf16.count, with: text) }
        web?.proven = true
        web?.trusted = true
        (webTyped, webTypedWhole) = (text == keys ? keys : "", true)
    }

    /// Một phím đã giữ lại mở đầu một từ mới ở con trỏ (`at`). `sure`: chỗ ấy là thật.
    private func webBeginWord(_ client: TextClient, _ typed: Character, at: Int, sure: Bool) {
        endDirectWord()
        forgetLine()
        // (`webDebt` stays: words still raw right before this caret are repaired when the hand rests, on proof (`webPayDebt`); in another field they never match.)
        (webShadow, webOwed, webNextExpect, webResumeArmed) = (nil, nil, nil, false)
        startWebChain(at: at, trusted: sure, clean: true)
        if sure { web?.proven = true }
        engine.codes = false
        switch engine.process(typed) {
        case let .replace(old, new)?: applyWebEdit(old: old, new: new, client)
        case .passThrough?:
            client.insertText(String(typed))
            webNoteInsert(String(typed))
            webRecord()
        case nil:
            client.insertText(String(typed))
            webNoteInsert(String(typed))
            webDebtAdd(page: String(typed), wanted: String(typed))
            webAppendBefore(String(typed))
            webPush(webBefore)
            web?.caret += String(typed).utf16.count
        }
        (webTyped, webTypedWhole) = (String(typed), true)
    }

    /// Phím đưa ra để hỏi còn nằm trong ô mà không hỏi được nữa (một phím không ra chữ, ô mất focus): rút nó ra, theo vị trí. Ô đã tự xoá trắng thì chỗ ấy ở ngoài chữ của nó, trang bỏ lần
    /// thay. ("cụ5" từng nằm lại khi sang ứng dụng khác ngay sau phím dấu.)
    private func webCheckLeave(_ client: TextClient) {
        guard let c = webCheck, c.probe != nil, c.start > c.onPage.utf16.count else { return }
        webCheck = nil
        client.replaceText(location: c.start, length: c.insert.utf16.count + c.onPage.utf16.count, with: c.insert + c.after.dropFirst(c.typed.count))
    }

    /// Phím vừa xử lý xong nói gì với phép kiểm đang chờ.
    private func webCheckKey(_ key: Key, _ client: TextClient) {
        guard let c = webCheck, c.key != webKeyCount else { return }
        // (Chuột dời đi giữa lần sửa và phím này: phím này có thể đã ở một ô khác, không làm chứng được gì cho lần sửa ở ô cũ. "cu", nghỉ, "j", bấm sang ô kế, "1": "j" từng hiện ra ở ô ấy. Một cú bấm
        // vừa được báo thì không nói lên điều đó: nó có thể là cú bấm nút gửi TRƯỚC lần sửa, macOS báo muộn — "nghiêng", nút gửi, "gia2": "g" từng mất.)
        if client.webPointerMoved, c.probe == nil { webCheck = nil; return }
        guard case let .char(ch) = key, Self.producesText(ch), !webTypedAsEdit, web != nil, webPending == nil else { webCheck = nil; return }
        webCheck?.after.append(ch)
        webCheck?.answers = 0                   // (ba câu trả lời SAU phím này, mỗi câu đủ thời gian cho trang báo: các câu trước nó không nói gì về nó)
        webCheckSerial &+= 1
        webCheckSoon(client, serial: webCheckSerial, looks: [Self.webSettleAfter, 0.008, 0.012, 0.03, 0.1, 0.3, 1])
    }

    // MARK: Bấm sang ô khác mà bộ gõ chưa biết

    /// Các phím ra chữ vừa gõ liền nhau vào ô web, nguyên như đã bấm — qua cả những cú click. Bấm sang ô khác lúc từ ở ô cũ còn dở, gõ ngay trước khi macOS công bố cú click (macOS 27: tới
    /// nửa giây; điều khiển từ xa: không bao giờ) thì mấy phím đầu bị tính vào từ cũ và nằm lại nguyên văn: "cu5", "D9úng", "Nguyê4n". Trang trả lời xong thì nó cho thấy phím nào nằm ở ô
    /// này (`webReclaim`).
    /// Chỉ các phím từ sau lần sửa gần nhất: phần đã sửa không còn nằm nguyên văn trên trang nữa, mà trang báo chậm thì trông như vẫn còn — sửa lại lần hai là hỏng chữ.
    private var webTyped = ""
    private static let webTypedLimit = 40
    /// Chính phím đang xử lý đã thành một lần sửa.
    private var webTypedAsEdit = false
    /// Sổ có đủ mọi phím ra chữ từ phím dời con trỏ / lúc vào ô gần nhất (chưa bị cắt ở một lần sửa hay vì dài quá).
    private var webTypedWhole = true
    /// Phím này tới sau một quãng nghỉ đủ để bấm sang ô khác, mà trước con trỏ không phải chuỗi của bộ gõ: trang chậm, hay đã ở một ô khác. Hỏi trang ngay sau phím này.
    private var webDoubt = false
    /// Từ phím trước tới phím này ngần ấy giây thì tay đã có thể rời bàn phím để bấm chuột.
    private static let webHandAway = 0.3
    /// Còn mấy phím nữa thì thôi xem trước con trỏ có còn là chuỗi không.
    private var webAwayKeys = 0
    /// Phím đầu sau quãng nghỉ là phím thứ mấy: chỉ chuỗi có từ trước đó mới có thể đã bị bỏ lại.
    private var webAwayAt = 0
    /// Phím đang xử lý là phím đầu sau quãng nghỉ ấy.
    private var webBack = false
    /// Trước phím đang xử lý (hay phím gần nhất) có một cú bấm chuột, hay con trỏ chuột đã dời đi: chỉ khi ấy một ô mới có thể đã tự xoá trắng (nút gửi) hay đã là ô khác mà không phím nào cho biết.
    private var webTouched = false

    private func webNoteTyped(_ key: Key) {
        switch key {
        case let .char(ch) where Self.producesText(ch):
            webTyped.append(ch)
            if webTyped.count > Self.webTypedLimit { (webTyped, webTypedWhole) = (String(webTyped.suffix(Self.webTypedLimit)), false) }
        case .backspace: if webTyped.isEmpty { webTypedWhole = false } else { webTyped.removeLast() }
        default: (webTyped, webTypedWhole) = ("", true)
        }
    }

    /// Phím đang giữ là phím đầu sau quãng nghỉ, chờ trang trả lời xem từ ấy còn đó không.
    private var webHeldInDoubt = false
    /// Một câu hỏi được trả lời lâu hơn thế: trang vừa đứng hình.
    private static let webStalled = 0.03
    /// … và lâu hơn thế: nó tụt lại nhiều phím. (Zalo lúc thường trả lời trong 2 tới 52 ms.)
    private static let webBehind = 0.1

    /// Phím đang xử lý có ra chữ không; và lần sửa đang chờ được quyết định vì hết giờ chờ (không phải vì phím kế tiếp hay ô mất focus).
    private var webKeyPrints = false, webFlushByTimer = false
    /// The word as it stood when the doubt began.
    private var webDoubtOld = ""

    /// Không còn chắc chuỗi (tới hết `old`) nằm trước con trỏ: chỉ chữ gõ từ đây mới là bằng chứng.
    private func webDoubtChain(_ old: String) {
        webDoubtOld = old
        web?.evidenceFrom = (webBefore + old).utf16.count
        web?.proven = false
        web?.trusted = false
        web?.adopted = true
        web?.doubted = true
    }

    /// Con trỏ trên màn hình cách đầu dòng ít nhất bằng ngần ấy chữ (3 điểm ảnh mỗi chữ), ở ô mà nó đi theo chữ: trước nó còn chữ, trang chưa tự xoá trắng ô. (Bấm chuột vào giữa câu thì chưa từng
    /// thấy con số này đứng ở đâu.)
    private func webBeyondHome(_ client: TextClient, _ location: Int) -> Bool {
        guard webPlaceMoves, !webPlaceStuck, let home = webHome, home.caret < location, let now = client.webCaretPlace, abs(now.y - home.y) < 1 else { return false }
        return now.x - home.x >= 3 * Double(location - home.caret)
    }
    /// The caret on the screen stands where it was seen when the hand came to rest after the last key (`webLookAfter`). Enough for the first word of an empty field, where nothing yet shows that
    /// this caret follows the text (`webPlaceMoves` needs two places, or more than three letters).
    private func webStandsStill(_ client: TextClient) -> Bool {
        guard !webPlaceStuck, webPlaceStates == webStateCount, let known = webPlace, known.caret == web?.caret, let now = client.webCaretPlace else { return false }
        return abs(now.x - known.x) < 1 && abs(now.y - known.y) < 1
    }

    /// Trước con trỏ của bộ đệm có đúng chữ cuối của chuỗi không (chỉ đọc, không ghi nhận gì).
    private func webAtChainEnd(_ client: TextClient, _ chain: WebChain) -> Bool {
        guard let sel = client.selectedRange(), sel.length == 0, sel.location == chain.caret else { return false }
        let tail = Array((webBefore + engine.displayed).utf16.suffix(8))
        guard !tail.isEmpty else { return true }
        guard sel.location >= tail.count, let shown = client.text(location: sel.location - tail.count, length: tail.count) else { return false }
        return webMatches(shown, tail[...], moved: false) || Self.sameLetters(shown, String(decoding: tail, as: UTF16.self))
    }
    /// The page has taken the marks off this very word: it is still here, and what stands there will never be what was typed.
    private func webStripped(_ client: TextClient, _ old: String) -> Bool {
        guard let chain = web, let sel = client.selectedRange(), sel.length == 0, sel.location == chain.caret else { return false }
        let tail = String(decoding: (webBefore + old).utf16.suffix(8), as: UTF16.self)
        guard !tail.isEmpty, sel.location >= tail.utf16.count, let shown = client.text(location: sel.location - tail.utf16.count, length: tail.utf16.count) else { return false }
        return !webMatches(shown, Array(tail.utf16)[...], moved: false) && Self.sameLetters(shown, tail)
    }
    /// `shown` has the letters of the chain but not its marks. An EditContext still shows an older state, a user-name field has no marks at all. A field that has already shown these very marks here, or one that has marks
    /// nobody typed, is another field with the same word at the same place ("tô", a click nobody reported, "to", "1": "tố" where "tó" was meant).
    private func webMayShow(_ shown: String, _ units: [UInt16], at caret: Int) -> Bool {
        if let echo = webEcho, echo.at + echo.text.count == caret, units.suffix(echo.text.count).elementsEqual(echo.text) { return false }
        return webHistory.contains { $0.text.hasSuffix(shown) } || shown.allSatisfy { $0.isASCII }
    }
    /// The same letters, whatever marks and case (a field that takes the marks away: user names, card names).
    private static func sameLetters(_ a: String, _ b: String) -> Bool {
        func bare(_ s: String) -> [Character] { s.lowercased().map { c in VTable.decompose[c].map { Character(UnicodeScalar($0.char.base)) } ?? c } }
        return a.utf16.count == b.utf16.count && bare(a) == bare(b)
    }

    /// Bộ đệm đang cho thấy một phần chữ của chính chuỗi này (một trạng thái trước đó của nó, không rỗng): vẫn là ô ấy, trang chỉ báo chậm.
    private func webShowsPart(_ client: TextClient, _ chain: WebChain) -> Bool {
        guard let sel = client.selectedRange(), sel.length == 0, sel.location > chain.start, let shown = webText(client, chain.start, sel.location - chain.start) else { return false }
        return webMatch(shown) != nil
    }

    /// Đoạn dài nhất các phím vừa gõ (`typed`) đang nằm NGUYÊN VĂN ngay trước `location`, bắt đầu ở đầu một từ (đầu ô, sau dấu cách / xuống dòng). Rỗng: không có, hay chưa chắc.
    /// Trang tự đổi hoa thường (biểu mẫu "HỌ VÀ TÊN") thì so như mọi chuỗi (`webMatches`). `all`: trang đã xử lý mọi phím; chưa thì chữ nó đang có có thể là một đoạn gõ TRƯỚC trùng với đoạn
    /// cuối ("as a" mới tới "a" đầu) — chỉ nhận đoạn không trùng đoạn nào.
    private func webTypedHere(_ client: TextClient, at location: Int, _ typed: String, all: Bool) -> String {
        let keys = Array(typed.utf16), mark = turn, len = min(location, keys.count + 1)
        guard len > 0, !keys.isEmpty, let shown = client.text(location: location - len, length: len), shown.utf16.count == len, turn == mark else { return "" }
        let page = Array(shown.utf16), low = Array(typed.lowercased().utf16), seen = Array(shown.lowercased().utf16)
        guard low.count == keys.count, seen.count == page.count else { return "" }
        func blank(_ u: UInt16) -> Bool { u == 0x20 || u == 0xA0 || u == 0x0A || u == 0x0D || u == 0x09 }
        var n = 0
        while n < min(keys.count, len), low[keys.count - 1 - n] == seen[len - 1 - n] { n += 1 }
        // (Trọn cả sổ nằm ở đây, gõ nối vào giữa một từ có sẵn — vừa lùi ← vào đó —, thì đoạn ấy là trọn chuỗi, không cần bắt đầu ở đầu từ.)
        if !(webTypedWhole && n == keys.count) { while n > 0, !(location == n || (n < len && blank(page[len - 1 - n]))) || blank(keys[keys.count - n]) { n -= 1 } }
        guard n > 0, webMatches(String(decoding: page.suffix(n), as: UTF16.self), keys.suffix(n)) else { return "" }
        // (Một chữ có thể chỉ là chữ trình duyệt đoán: trên bộ đệm cũ, hay ở một terminal vẽ trong trang — nó không báo gì, hay tự xoá ô sau mỗi phím (Orca), trước con trỏ luôn chỉ có một chữ.)
        if n < webProofUnits {
            // … trừ khi trang đã làm xong mọi phím và cả ô chỉ còn đúng chữ ấy, nơi chuỗi dài hơn: trình duyệt đoán thì chỉ chèn thêm, không bao giờ bớt đi — trang đã tự báo là ô trống trước phím này. (Tin vừa
            // gửi bằng nút bấm, rồi "ạ": dấu từng hiện chậm một phần tư giây.)
            guard all, n == 1, location == 1, !client.webUnproven, (webBefore + (webShadow ?? engine.displayed)).utf16.count > 1,
                  client.text(location: 1, length: 1).map({ $0.isEmpty || $0 == "\n" }) ?? true, turn == mark else { return "" }
        }
        // (Ô chưa chứng tỏ nó giữ chữ: ô ẩn của xterm.js cũng giữ chữ hoa và dấu cách — "DD" ở terminal của VS Code —, phải thấy hai chữ nó không bao giờ giữ.)
        if client.webUnproven, keys.suffix(n).filter({ !XtermField.stays($0) }).count < webProofUnits { return "" }
        if !all, keys.count > n, (1...(keys.count - n)).contains(where: { keys.dropLast($0).suffix(n).elementsEqual(keys.suffix(n)) }) { return "" }
        return String(decoding: keys.suffix(n), as: UTF16.self)
    }

    /// Trang đã trả lời, và trước con trỏ `location` không phải chuỗi của bộ gõ mà là đúng các phím người dùng vừa gõ (`webTypedHere`): chuỗi dựng lại từ đầu đoạn ấy — từ cuối là từ đang gõ, chữ nào
    /// đáng ra phải có dấu thì còn nợ. `typed`: sổ phím, trừ phím còn đang giữ (`held`: nó phải gõ tiếp được lên từ cuối). `all`: trang đã trả lời sau phím cuối của sổ. `over`: chỉ khi đoạn ấy dài hơn ngần này.
    private func webReclaim(_ client: TextClient, at location: Int, _ typed: String, then held: Character? = nil, all: Bool, over: Int = 0) -> Bool {
        // (Gecko không đoán chữ, báo theo thứ tự và đưa mọi cú click cho bộ gõ: ở đó không có chuyện này.)
        guard !webGuessFree, webLine == nil, client.webHoldsText, !typed.isEmpty else { return false }        // (Ô còn chưa chắc là giữ chữ: lần sửa sau đó tự chờ câu trả lời, `webCatchUp`.)
        let mark = turn
        // (⏎ and ⇥ begin the journal anew. While the page is behind, what it shows may be the same word from BEFORE that key — "dạ", ⏎, "dạ em": only behind the very character that key made.)
        func behindItsBreak(_ n: Int) -> Bool { all || web?.expectBefore == nil || (location > n && web.map { webStartMatches(client, $0, at: location - n) } == true) }
        if let debt = webDebt, held == nil {
            // Sổ nợ (`webDebt`) còn khớp với trang thì dựng theo nó: nó biết nhiều hơn các phím (cả những chữ đã ⌫).
            let page = webShadow ?? engine.displayed, wanted = engine.displayed, owed = debt.full(page, wanted: wanted), n = owed.page.utf16.count
            // (xterm.js keeps capitals and spaces in its hidden box: see `webTypedHere`.)
            let told = !client.webUnproven || owed.page.utf16.filter { !XtermField.stays($0) }.count >= webProofUnits
            let here = told && n >= webProofUnits && n <= location ? client.text(location: location - n, length: n) == owed.page && behindItsBreak(n) : false
            guard turn == mark else { return false }
            if here {
                guard n > over, owed.page.hasSuffix(page), owed.wanted.hasSuffix(wanted) else { return false }
                log?("ô web: các chữ còn nợ (\(owed.page.debugDescription)) nằm ở \(location - n) — chuỗi bắt đầu ở đó")
                let before = String(owed.page.dropLast(page.count)), right = String(owed.wanted.dropLast(wanted.count)), (recased, capitals) = (web?.recased ?? false, web?.capitals ?? false)
                adopted = nil
                webBefore = before
                web = WebChain(caret: location, start: location - n, proven: false)
                (web!.recased, web!.capitals) = (recased, capitals)
                anchor = location - page.utf16.count
                webSetHistory(owed.page)
                webShadow = page == wanted ? nil : page
                webShadowFrom = before.utf16.count
                (webGapSerial, webWitness, webNextExpect, webResumeArmed) = (nil, nil, nil, false)
                webOwed = right != before ? (before, right) : nil
                return true
            }
        }
        let raw = webTypedHere(client, at: location, typed, all: all)
        let (recased, capitals) = (web?.recased ?? false, web?.capitals ?? false)          // (vừa thấy lúc so)
        guard raw.utf16.count > over, turn == mark, behindItsBreak(raw.utf16.count), turn == mark, held == nil || web?.start != location - raw.utf16.count else { return false }      // (chuỗi đã ở đúng đó thì phím đang giữ có đường của nó)
        if let held {
            let (_, last) = webSplit(raw), probe = Engine(options: engine.options)
            probe.capsLock = engine.capsLock
            for ch in last { _ = probe.process(ch) }
            guard probe.process(held) != nil else { return false }
        }
        log?("ô web: các phím vừa gõ (\(raw.debugDescription)) nằm ở \(location - raw.utf16.count) — chuỗi bắt đầu ở đó")
        trace?("ô web: con trỏ đang ở một chỗ khác, các phím vừa gõ nằm ngay trước nó: chuỗi bắt đầu lại từ chúng")
        webBackRestarted(found: raw.utf16.count, at: location)
        webChainFrom(client, raw: raw, endingAt: location, recased: recased, capitals: capitals)
        return true
    }

    /// Các phím `raw`: phần đã xong, và từ đang gõ ở cuối. (Từ cuối có dấu câu, dấu nháy… ở giữa: chỉ phần sau cùng là từ đang gõ.)
    private func webSplit(_ raw: String) -> (before: String, last: String) {
        let word = raw.reversed().prefix(while: { !$0.isWhitespace }).reversed(), probe = Engine(options: engine.options)
        probe.capsLock = engine.capsLock
        var before = String(raw.dropLast(word.count)), last = ""
        for ch in word {
            if probe.process(ch) == nil { before += last; before.append(ch); last = ""; _ = probe.finishWord(); probe.reset() } else { last.append(ch) }
        }
        return (before, last)
    }

    /// Chuỗi mới: các phím `raw` nằm nguyên văn trong ô, kết thúc ở `location`. Phần đáng ra phải có dấu thì còn nợ.
    private func webChainFrom(_ client: TextClient, raw: String, endingAt location: Int, recased: Bool = false, capitals: Bool = false) {
        let (before, last) = webSplit(raw)
        engine.reset()
        endDirectWord()
        forgetLine()
        adopted = nil
        webBefore = before
        web = WebChain(caret: location, start: location - raw.utf16.count, proven: false)
        (web!.recased, web!.capitals) = (recased, capitals)
        engine.codes = webTakesCodes(after: webBefore)          // (vừa sang một ô viết hoa mọi chữ: "giam20" là mã)
        for ch in last { _ = engine.process(ch) }
        anchor = location - last.utf16.count
        webSetHistory(raw)
        webShadow = last.isEmpty || engine.displayed == last ? nil : last
        webShadowFrom = webBefore.utf16.count
        webGapSerial = nil
        webWitness = nil
        webNextExpect = nil
        webResumeArmed = false
        webDebt = nil
        let right = retyped(webBefore, codes: webTakesCodes(after: ""))
        webOwed = right != webBefore ? (webBefore, right) : nil
        if right != webBefore { webDebtAdd(page: webBefore, wanted: right, starts: true) }
        // (Không còn phím nào tới nữa, mà lần sửa ngay sau đây chưa gửi được — ô chưa nói nó có giữ chữ không —, thì xem lại lúc tay nghỉ.)
        if webShadow != nil || webOwed != nil {
            webShadowWatch(client)
            webDebtWatch(client)
        }
    }

    /// Các phím `raw` (chữ, số, dấu cách, dấu câu) gõ liền nhau từ đầu thì ra chữ gì. `codes`: con số dính liền từ đầu là mã (`webTakesCodes`).
    private func retyped(_ raw: String, codes: Bool = false) -> String {
        let word = Engine(options: engine.options)
        word.capsLock = engine.capsLock
        word.codes = codes
        var text = ""
        for ch in raw where word.process(ch) == nil {
            let (shown, action) = word.finishWord()
            if case let .replace(_, new) = action { text += new } else { text += shown }
            text.append(ch)
            if text.contains(where: { $0.isLetter }) { word.codes = false }
        }
        return text + word.displayed
    }

    /// Không đặt được lần sửa (chưa chắc từ nằm ở đâu): phím đã giữ lại đi nguyên văn, và từ tạm đi nguyên văn (`webShadow`) —
    /// không bỏ từ: bộ gõ vẫn giữ từ định gõ, trang cho thấy chỗ của nó là sửa lại.
    /// `insert`: bộ gõ tự chèn ký tự của phím (và giữ phím); false: phím được trả cho ứng dụng, ký tự của nó vào ô sau khi
    /// phím này xử lý xong — không đối chiếu bộ đệm ngay trong phím.
    private func webTestSoon(_ client: TextClient) {
        let key = webKeyCount
        client.schedule(after: 0) { [weak self, weak client] in
            guard let self, let client, self.webKeyCount == key, let page = self.webShadow, self.webPending == nil, let chain = self.web, chain.start == 0, chain.proven || chain.trusted, client.webUntried else { return }
            // (Không đọc bộ đệm trước đã: nó chưa có gì để nói. Đọc thì hai chữ giống nhau, "DD", trông như ô vừa tự xoá trắng.)
            self.webShadow = nil
            self.webSerial &+= 1
            self.web?.proven = true
            self.applyWebEdit(old: page, new: self.engine.displayed, client)
        }
    }
    private func webShadowStart(_ client: TextClient, old: String, typed: Character, insert: Bool = true) {
        if webOwed == nil { webBlindFrom = nil }
        webPending = nil
        webPendingClient = nil
        if insert {
            webLineSend(String(typed), ranged: false)
            client.insertText(String(typed))
            if webInKey { webInsertedInKey = true }
        } else {
            webLineOwnKey(typed)                // phím đi thẳng thật
        }
        webNoteInsert(String(typed))
        let page = old + String(typed)
        if webShadow == nil { webShadowFrom = webBefore.utf16.count + old.utf16.count }
        log?("ô web: chưa chắc vị trí — \(page.debugDescription) tạm đi nguyên văn, chờ trang báo để sửa thành \(engine.displayed.debugDescription)")
        trace?("ô web: chưa có bằng chứng vị trí: phím đi nguyên văn, chờ trang báo để sửa lại")
        webShadow = page
        webPush(webBefore + page)
        web?.caret = anchor + page.utf16.count
        let mark = turn
        if !insert || !webCatchUp(client, settled: false), turn == mark { webShadowWatch(client) }
        // (Đưa ra giữa hai phím: không còn phím nào hỏi trang hộ nữa.)
        if insert, !webInKey, !webGuessFree, webNeedsProof, turn == mark { webSettleSoon(client) }
    }

    /// Xem lại bộ đệm sau khi trang có thời gian báo (30 / 70 / 250 ms), không cần đợi phím kế tiếp; các lần cuối — đã ngừng gõ quá
    /// `webIdleBreak` — coi như trang đã báo xong (`settled`). Trang rất chậm (mỗi phím bận vài trăm mili giây) lúc người dùng gõ xong câu
    /// còn cả chục phím chưa xử lý: IME Lab 51007543681, từ cuối nằm nguyên văn mãi vì lần xem cuối tới trước khi trang làm xong.
    private func webShadowWatch(_ client: TextClient) {
        webSerial &+= 1
        let serial = webSerial
        for delay in [0.03, 0.07, 0.25, Self.webIdleBreak + 0.05, 2.5, 5, 10] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.webSerial == serial, self.webNeedsProof else { return }
                client.webLookAgain()
                guard self.webSerial == serial, self.webNeedsProof else { return }
                // (Terminal của Orca: phím nào còn đang giữ thì chưa gửi gì; một phần tư giây thì mọi phím đã được nhả.)
                if delay >= 0.25, self.webRepairForwarded(client) { return }
                guard self.webSerial == serial, self.webNeedsProof else { return }
                self.webCatchUp(client, settled: delay > Self.webIdleBreak)
            }
        }
    }

    /// Terminal có lớp nhận chữ riêng (Orca), từ đang gõ nằm nguyên phím vì lúc gõ chưa đủ bằng chứng (ứng dụng khựng), và không còn phím nào tới: sửa nó trên dòng lệnh, giữa hai phím.
    private func webRepairForwarded(_ client: TextClient) -> Bool {
        guard !webGuessFree, !webTerminal, !webInKey, !engine.isEmpty, let raw = webShadow, webOwedValid == nil, webPending == nil, !Self.same(raw, engine.displayed) else { return false }
        let mark = turn
        guard client.forwardsNow(), turn == mark else { return false }
        let have = Array(raw.unicodeScalars), want = Array(engine.displayed.unicodeScalars)
        let same = zip(have, want).prefix { $0 == $1 }.count
        enterWebTerminal()
        inTerminal = true
        suspect = nil
        onLine = nil
        termLastWrite = client.currentTime()
        log?("terminal có lớp nhận chữ riêng: đã đủ bằng chứng, tay đã nghỉ — sửa \(raw.debugDescription) thành \(engine.displayed.debugDescription) trên dòng lệnh")
        _ = retype(have.count - same, String(String.UnicodeScalarView(want[same...])), client)
        return true
    }

    /// Chuỗi chưa có bằng chứng vị trí: thử lấy bằng chứng từ bộ đệm; có rồi thì sửa ngay mọi thứ còn nằm nguyên văn trên trang
    /// (từ đang gõ `webShadow`, các từ trước còn nợ `webOwed`) thành chữ định gõ trong một lần thay theo vị trí — mọi phím
    /// nguyên văn đã tới trang trước nó — rồi gõ tiếp như thường. `settled`: đã ngừng gõ đủ lâu để trang báo xong.
    @discardableResult
    private func webCatchUp(_ client: TextClient, settled: Bool) -> Bool {
        guard let chain = web else { return false }
        // Chữ vừa chèn trong phím này chưa tới trang (Chromium gửi nó khi hết keyDown): lần thay theo vị trí phải đợi sau phím —
        // hẹn giờ (`webShadowWatch`) hay đầu phím kế tiếp.
        if webInKey, webInsertedInKey { return false }
        // Bộ đệm chưa phải thứ trang đã báo (chữ cái của lần dò ở Gecko đang soạn / vừa chốt): chưa đọc gì trên nó — hẹn giờ
        // (`webShadowWatch`) hay phím kế tiếp xem lại.
        if client.webCacheUnsettled { return false }
        // Gecko, ô vẫn chưa từng cho thấy chữ nào: thay theo vị trí ở đây mà ô là terminal vẽ trong trang thì nó in thêm chữ. Lần sửa kế tiếp gửi được
        // cho đúng ở cả hai khả năng (`webFitsBoth`) sửa luôn phần còn nợ.
        if webSilentField(client) { return false }
        if !webInKey, webRested(client), let at = client.selectedRange()?.location, webLooksEmptied(client, at) { return false }
        webFillHole(client)
        guard let chain = web else { return false }
        let mark = turn
        var page = webShadow ?? engine.displayed            // từ đang gõ, đúng như trang đang có
        if !chain.proven {
            var proven = false
            switch webRead(client, word: page) {
            case .current, .lag: proven = webEvident(client, word: page)
            case .moved, .foreign: break
            }
            if !proven { proven = webProve(client, raw: webBefore + page, settled: settled) }
            if !proven, settled, chain.doubted, (webBefore + page).utf16.count > chain.evidenceFrom, turn == mark, let sel = client.selectedRange(), sel.length == 0, sel.location == chain.caret {
                // Tay đã nghỉ, và ô vẫn có đúng trọn chuỗi, kể cả phím đã cho đi thẳng: không sang ô nào cả, trang chỉ chậm. (Chưa có phím nào từ lúc nghi thì chưa nói lên gì: trang tự xoá trắng ô không
                // báo. "ờ" gửi bằng nút bấm, rồi "1 cái" từng ra "ớ cái".)
                let units = webBefore + page
                proven = webText(client, chain.start, units.utf16.count) == units && turn == mark
            }
            if !proven, settled, !webGuessFree || chain.adopted, turn == mark, let sel = client.selectedRange(), sel.length == 0 {
                // Tay đã nghỉ, bộ đệm là thật: mọi thứ gõ từ lúc con trỏ có thể đã bị dời nằm ngay trước con trỏ — nó đã bị dời thật.
                // (Gecko: từ nhận lại lúc trang còn đang báo chậm hoá ra không còn ở đó nữa, tin nhắn vừa gửi đi.)
                let units = Array((webBefore + page).utf16)
                proven = units.count - chain.evidenceFrom >= 2 && turn == mark && webRebase(units, at: sel.location, page: page) { n in
                    guard sel.location >= n, let t = client.text(location: sel.location - n, length: n) else { return false }
                    self.webCaseGone(t, sel.location - n)
                    return turn == mark && self.webMatches(t, units.suffix(n))
                }
            }
            guard proven, turn == mark else { return webFull != nil && webGuessFree && turn == mark && webRepairFull(client, page: page) }
            web?.proven = true
            web?.trusted = true
            web?.doubted = false
            web?.heard = false
            page = webShadow ?? engine.displayed            // (`webRebase` có thể vừa bỏ phần không còn ở đó)
        }
        guard webShadow != nil || webOwedValid != nil else { return true }
        if web?.joins == true, webShadow != nil, let joined = webJoinBefore(client, page: page) { page = joined }
        guard turn == mark else { return false }
        if webTerminalUndecided != nil || (webTerminalStrict && !webGuessFree && (client.webRangesPrinted || client.webMayEatKeys(typedBefore: true))) {
            // Ô chưa nói được nó là terminal hay ô thường: sửa theo vị trí ở terminal là gõ thêm chữ xuống shell — chỉ sửa khi ô
            // đã cho thấy nó giữ chữ. (Hết từ rồi mới có câu trả lời của trang thì câu hỏi ấy không còn mở, mà bộ đệm vẫn trông như ô nuốt phím:
            // "D9ung1 ro6i2 anh " gõ dồn trên máy chậm từng ra thêm "úng rồi anh".)
            guard client.webTerminal(typedBefore: true, atWordStart: false) == false else { return false }
            webTerminalUndecided = nil
        }
        if chain.proven, webShadow != nil, client.webAnsweredAll || (!webGuessFree && webSettles) {
            let before = (webSeen, webGapSerial), seen = webRead(client, word: page)
            guard turn == mark else { return false }
            if !client.webAnsweredAll {
                (webSeen, webGapSerial) = before            // (chỉ xem: trang còn đang báo dở thì chưa ghi nhận gì)
                // Trang chưa làm xong các phím vừa rồi. Đang ở một trạng thái cũ của chuỗi thì chỉ là chậm, mọi phím thô đã đi trước lần sửa này. Còn chữ khác hẳn thì con trỏ có thể đã bị dời (cú
                // bấm chuột chưa biết): hỏi trang đã. ("á4", bấm về cuối ô, "c": tới 1.20 dấu cách bị nuốt, "ãchie62u".)
                switch seen {
                case .current, .lag: break
                case .moved, .foreign:
                    // (Mỗi phím hỏi một lần, và không hỏi một trang đang khựng: cả trình duyệt đứng chờ câu trả lời.)
                    if !webInKey, webAskedAt != webKeyCount, client.webAnswerTook <= Self.webStalled, client.currentTime() >= webSettleRetryAt {
                        webAskedAt = webKeyCount
                        _ = client.settle()
                    }
                    return false
                }
            } else if case .current = seen {} else {
                // Trang đã xử lý hết mọi phím mà trước con trỏ không phải chữ của chuỗi: nó vừa tự xoá trắng ô, trình duyệt nhân Chromium không báo. Sửa theo vị trí thì chữ cũ hiện
                // lại ("ư", trang xoá, gõ "xin" ra "wxin" — IME Lab 51595540290, 51611051880, máy bận). Từ đang gõ chỉ còn là các phím gõ sau đó, nếu ô có đúng chúng.
                web?.proven = false
                web?.trusted = false
                web?.evidenceFrom = webShadowFrom
                web?.adopted = true
                let units = Array((webBefore + page).utf16)
                guard let sel = client.selectedRange(), sel.length == 0, turn == mark else { return false }
                func shows(_ n: Int) -> Bool {
                    guard sel.location >= n, let t = client.text(location: sel.location - n, length: n) else { return false }
                    webCaseGone(t, sel.location - n)
                    return turn == mark && webMatches(t, units.suffix(n))
                }
                let delta = sel.location - chain.caret
                if delta != 0, chain.caret - chain.start == units.count, shows(units.count), webStartMatches(client, chain, at: sel.location - units.count), turn == mark {
                    // Cả chuỗi nằm ngay trước con trỏ, chỉ là ở một chỗ khác (ô đã tự xoá trắng ngay TRƯỚC chữ đầu của nó).
                    web?.start += delta
                    web?.caret += delta
                    anchor += delta
                } else {
                    guard turn == mark, webRebase(units, at: sel.location, page: page, shows: shows) else { return false }
                }
                web?.proven = true
                web?.trusted = true
                page = webShadow ?? engine.displayed
                guard webShadow != nil || webOwedValid != nil else { return true }
            }
        }
        webReadSelection(client)
        guard turn == mark else { return false }
        webCountCodes()
        let new = engine.displayed
        log?("ô web: trang cho thấy chuỗi nằm ở \(web?.start ?? -1) — sửa phần còn nguyên văn (\((webOwedValid?.raw ?? "").debugDescription) + \(page.debugDescription)) thành \(((webOwedValid?.intended ?? "") + new).debugDescription)")
        trace?("ô web: đã có bằng chứng vị trí: sửa lại \((webOwedValid?.raw.utf16.count ?? 0) + page.utf16.count) đơn vị còn nguyên văn")
        // Phím kết thúc phần nguyên văn ("Ne6") hoá ra là phím dấu của chính từ ấy ("Nê"): từ chưa hết, chữ kế tiếp gõ tiếp vào nó — không thì "Nếu" ra "Nêú".
        let unfinished = engine.isEmpty && webOwedValid.map { $0.intended.last?.isLetter == true && $0.raw.last?.isLetter == false } ?? false
        webShadow = nil
        webSerial &+= 1
        applyWebEdit(old: page, new: new, client, atPosition: true)
        if unfinished { webResumeArmed = true }
        return true
    }

    /// Ô chỉ chứa được bấy nhiêu ký tự (maxlength). Bằng chứng là thứ tự: sau một phím ⌫ trang báo chữ NGẮN hơn những gì đã gõ, tức mọi phím trước ⌫ đã được xử lý mà vài phím không vào
    /// được. nil: chưa thấy gì như vậy.
    private var webFull: Int?
    private var webKeepsFull = false

    /// Ô đã đầy, mấy phím cuối không vào được, nên không bao giờ thấy trọn các phím đã gõ: ngay trước con trỏ là đúng các phím ấy trừ vài phím cuối, và sau con trỏ không còn gì. Từ cuối
    /// đang nằm nguyên phím thì sửa nó; mấy phím không vào được coi như chưa gõ. (Gõ tràn, ⌫⌫ rồi gõ lại "a1": tới 1.16.0 ở Firefox, Safari ra "a1".)
    private func webRepairFull(_ client: TextClient, page: String) -> Bool {
        let all = Array((webBefore + page).utf16), mark = turn
        guard webShadow != nil || webOwedValid != nil, all.count >= 3, let sel = client.selectedRange(), sel.length == 0, sel.location == webFull,
              (client.text(location: sel.location, length: 1) ?? "").isEmpty, turn == mark else { return false }
        for cut in 1...min(4, all.count - 2) where sel.location >= all.count - cut {
            let n = all.count - cut
            guard let shown = client.text(location: sel.location - n, length: n), Array(shown.utf16) == Array(all.prefix(n)) else { continue }
            guard turn == mark else { return false }
            let word = String(shown.reversed().prefix { $0.isLetter || $0.isNumber }.reversed())
            // Chữ định gõ, kể cả các phím không vào được: sửa xong ngắn đi thì lại vừa ("a1 " thành "á ").
            var want = ""
            let typed = Engine()
            typed.options = engine.options
            for c in word + String(decoding: all.suffix(cut), as: UTF16.self) where typed.process(c) == nil {
                let done = typed.finishWord()
                if case let .replace(_, new) = done.action { want += new } else { want += done.text }
                want.append(c)
                typed.reset()
            }
            want = String((want + typed.displayed).prefix(word.count))           // (mọi ký tự ở đây là một đơn vị UTF-16)
            guard !word.isEmpty, want.utf16.count <= word.utf16.count, !Self.same(want, word) else { return false }
            log?("ô web: ô đã đầy, \(cut) phím cuối không vào được — sửa \(word.debugDescription) thành \(want.debugDescription)")
            engine.reset()
            webKeepsFull = true
            resetWeb()
            webKeepsFull = false
            webSerial &+= 1
            client.replaceText(location: sel.location - word.utf16.count, length: word.utf16.count, with: want)
            return true
        }
        return false
    }

    /// Bằng chứng vị trí bằng NỘI DUNG, cho chuỗi mà đầu chuỗi đọc được lúc bộ đệm có thể còn cũ (ngay sau ⌥⌫ / ⌘⌫ / click khi
    /// trang chưa kịp báo): TRỌN chữ của chuỗi trên trang (`raw`, từ đầu chuỗi tới con trỏ — toàn phím đi thẳng) nằm ngay trước
    /// con trỏ của bộ đệm, và
    /// - thấy vậy ở CÙNG một chỗ trong hai lần đọc mà giữa đó trang đã báo thêm chữ của chuỗi (phần chắc chắn do trang báo ở
    ///   lần sau dài hơn mọi thứ đã thấy ở lần trước): trang đang báo kịp chính các phím của chuỗi ở đó — chỗ đó là thật. Bộ đệm cũ đứng yên không làm được vậy (Chromium tự đoán chỉ chèn chữ của lần chèn gần nhất vào
    ///   vị trí báo lần cuối), bộ đệm đang "phát lại" một từ cũ giống hệt (trang chậm cả từ) cũng không: nó chỉ trùng trọn
    ///   chuỗi được một lần; hoặc
    /// - (`settled`) đã ngừng gõ quá `webIdleBreak` — trang đã có thời gian báo hết. Không dùng mốc ngắn hơn: trang chậm thì bộ
    ///   đệm lúc đó còn là chữ Chromium tự đoán chồng lên trạng thái cũ.
    /// Chỉ chữ gõ SAU lúc con trỏ có thể đã bị dời (`evidenceFrom`) mới tính, và nếu biết ký tự đứng ngay trước đầu chuỗi
    /// (`expectBefore`: "\n" sau ⏎…) thì chỗ thấy phải đứng sau đúng ký tự đó.
    /// Thấy một phần đầu của chuỗi (trang báo chậm vài phím) thì chưa là bằng chứng — bộ đệm đang "phát lại" một từ cũ giống
    /// hệt cũng trông như vậy.
    private func webProve(_ client: TextClient, raw: String, settled: Bool) -> Bool {
        let mark = turn
        guard var chain = web, !chain.proven, let s = webSight(client, raw: raw) else { return false }
        let length = raw.utf16.count
        var proven = false
        // (Gecko không tự đoán: tay đã nghỉ thì hai chữ cũng là thật.)
        let enough = settled && webGuessFree ? 2 : 3
        // (Từ có sẵn được nhận lại, rồi một phím dấu đi nguyên văn: lúc nhận con trỏ còn ở cuối từ, giờ trang báo đúng phím ấy đứng ngay sau nó.)
        let fresh = settled && webGuessFree && chain.adopted ? 1 : 2
        let whole = s.full && s.reported >= chain.evidenceFrom + fresh && length >= enough && webStartMatches(client, chain, at: s.at)
        guard turn == mark else { return false }
        if whole {
            if settled {
                proven = true
            } else if let seen = webWitness, seen.at == s.at {
                // Phần chắc chắn do trang báo ở lần này phải dài hơn TOÀN BỘ những gì đã thấy ở lần trước: chuỗi dài thêm chỉ
                // nhờ chữ Chromium tự đoán (trang chưa báo gì mới) thì chưa là gì — bộ đệm đang dừng ở một từ cũ giống hệt
                // cũng "dài thêm" kiểu đó ("a1 " của từ trước + "c" tự đoán trùng "a1 c" của chuỗi này).
                proven = s.reported > seen.length
            } else {
                webWitness = (s.at, length)
            }
        }
        guard proven else { return false }
        if s.at != chain.start {
            log?("ô web: bộ đệm cho thấy chuỗi bắt đầu ở \(s.at) (bộ gõ đang nhớ \(chain.start))")
            let delta = s.at - chain.start
            chain.start += delta
            chain.caret += delta
            anchor += delta
        }
        chain.clean = true
        webGapSerial = nil
        webWitness = nil
        (chain.recased, chain.capitals) = (web?.recased ?? false, web?.capitals ?? false)
        web = chain
        return true
    }

    /// Chuỗi biết ký tự đứng ngay trước đầu chuỗi (`expectBefore`): chỗ `at` phải đứng sau đúng ký tự đó.
    private func webStartMatches(_ client: TextClient, _ chain: WebChain, at: Int) -> Bool {
        guard let expect = chain.expectBefore else { return true }
        // Đầu ô cũng là một đầu dòng: ô tự xoá khi ⏎ (ô chat gửi tin), ô kế tiếp sau ⇥. (Như `webStartConfirmed` vẫn nhận ở
        // đường giữ phím. Không nhận thì từ đầu của tin kế tiếp, nếu phải đi nguyên văn chờ bằng chứng, nằm nguyên văn mãi:
        // bài thử `testAnyTypingRhythmNeverMakesAKeepingFieldWorse`.)
        if at == 0 { return expect == "\n" || expect == "\t" }
        guard at >= 1, let t = client.text(location: at - 1, length: 1) else { return false }
        return t == String(expect) || (expect == "\n" && t == "\r")
    }

    /// `raw` (chữ của chuỗi trên trang, từ đầu chuỗi tới con trỏ) nằm ngay trước con trỏ của bộ đệm: trọn chuỗi (`full`), hoặc —
    /// trang báo chậm vài phím — `j` đơn vị đầu của nó (từ hai trở lên), có hay không kèm chữ của lần chèn gần nhất mà Chromium
    /// tự đoán. Trả về chỗ đầu chuỗi theo bộ đệm và số đơn vị đầu chắc chắn do trang báo (không tính chữ có thể là tự đoán).
    private func webSight(_ client: TextClient, raw: String) -> (at: Int, reported: Int, full: Bool)? {
        guard let sel = client.selectedRange(), sel.length == 0 else { return nil }
        let all = Array(raw.utf16)
        let skip = max(0, all.count - 64)                    // chuỗi dài: chỉ so phần cuối
        let u = Array(all[skip...])
        let n = u.count, c = sel.location
        guard n >= 2, c >= 2 else { return nil }
        let len = min(n, c)
        guard let t = client.text(location: c - len, length: len) else { return nil }
        let w = Array(t.utf16)
        guard w.count == len else { return nil }
        let g = webLastInsert.map { Array($0.utf16) } ?? []
        func ends(_ tail: [UInt16]) -> Bool { tail.count <= len && webMatches(String(decoding: w[(len - tail.count)...], as: UTF16.self), tail[...]) }
        if ends(u) {
            // Phần cuối trùng lần chèn gần nhất có thể chỉ là Chromium tự đoán.
            let guessed = !g.isEmpty && g.count < n && Array(u[(n - g.count)...]) == g ? g.count : 0
            return (c - n - skip, n - guessed, true)
        }
        var j = n - 1
        while j >= 2 {
            if ends(Array(u[..<j])) { return (c - j - skip, j, false) }                               // trang đã báo j đơn vị đầu
            if !g.isEmpty, ends(Array(u[..<j]) + g) { return (c - j - g.count - skip, j, false) }      // … kèm chữ tự đoán
            j -= 1
        }
        return nil
    }

    /// Trang vừa tự xoá trắng ô mà đang chậm: từ đầu ô tới con trỏ bộ đệm mới có nhiều nhất chữ cái đầu của chuỗi (kèm chữ của lần chèn gần nhất mà
    /// Chromium tự đoán). Còn quá ít để làm bằng chứng (`webSight`), mà cũng không có gì trái với nó: vẫn là chuỗi này, trang chưa báo hết.
    private func webBarelyIn(_ client: TextClient, _ location: Int, raw: String) -> Bool {
        guard let first = raw.first.map({ Array(String($0).utf16) }) else { return false }
        let guess = webLastInsert.map { Array($0.utf16) } ?? []
        guard location <= first.count + guess.count else { return false }
        let shown = location == 0 ? [] : client.text(location: 0, length: location).map { Array($0.utf16) }
        return shown == [] || shown == first || shown == guess || shown == first + guess
    }

    /// Hết từ bằng ký tự `ch` (dấu cách, dấu câu) mà trang vẫn chưa cho thấy từ đang đi nguyên văn nằm ở đâu: từ đó thành "còn
    /// nợ" (`webOwed`) — chuỗi gõ tiếp, có bằng chứng thì nó được sửa cùng từ sau.
    private func webShadowCarry(_ ch: Character) -> Bool {
        guard let page = webShadow, web != nil else { return false }
        let finished = engine.finishWord()
        var intended = finished.text
        if case let .replace(_, new) = finished.action { intended = new }
        let sep = String(ch)
        webCarried = intended
        var owed = webOwedValid ?? ("", "")
        owed.raw += page + sep
        owed.intended += intended + sep
        webShadow = nil
        webBefore += page + sep
        anchor += (page + sep).utf16.count
        webOwed = owed.raw.utf16.count <= Self.webOwedLimit && owed.raw != owed.intended ? owed : nil
        webDebtAdd(page: page + sep, wanted: intended + sep, starts: page != intended)
        webPush(webBefore)
        web?.caret = anchor
        webNextExpect = nil
        log?("ô web: hết từ mà trang chưa cho thấy \(page.debugDescription) — còn nợ \(intended.debugDescription)")
        return true
    }

    /// Vừa hết một từ còn nguyên văn bằng `sep` (`webShadowCarry`), và giờ đã gửi được một lần sửa đúng cả hai khả năng: sửa mọi thứ còn nợ ngay ở
    /// phím này, cùng ký tự của nó. false: chưa gửi được, ký tự đi thẳng.
    private func webPayOwed(_ client: TextClient, _ sep: String) -> Bool {
        guard let owed = webOwedValid, let chain = web else { return false }
        let common = zip(owed.raw.utf16, owed.intended.utf16).prefix(while: { $0 == $1 }).count
        let start = anchor - owed.raw.utf16.count, length = owed.raw.utf16.count - sep.utf16.count - common
        guard length > 0 else { return false }
        web?.caret = start + common + length                 // (ký tự của phím này chưa tới ô)
        guard webFitsBoth(client, from: start + common, length: length) else {
            web?.caret = chain.caret
            return false
        }
        trace?("ô web: ô còn trống dù đã gõ chữ vào — hết từ, sửa phần còn nguyên văn, đúng cho cả terminal lẫn ô thường")
        webOwed = nil
        webDebt?.paid(owed.raw, owed.intended)
        web?.proven = true
        webHistory.removeLast()                              // (trạng thái có ký tự của phím này đi thẳng: không bao giờ có)
        webSendBothWays(client, location: start + common, length: length, String(decoding: Array(owed.intended.utf16)[common...], as: UTF16.self))
        webBefore = String(webBefore.dropLast(owed.raw.count)) + owed.intended
        anchor = start + owed.intended.utf16.count
        webPush(webBefore)
        web?.caret = anchor
        return true
    }

    /// Từ đang nằm nguyên văn chỉ vì các phím tới dồn một cục sau lúc đứng hình (`webEdit`), từ lúc nào. nil: vì lý do khác.
    private var webBlindFrom: Double?
    private static let webBlindFor = 0.3
    /// ⏎, ⌫, mũi tên tới ngay trong cục phím ấy, trước khi trang kịp báo gì: đợi thêm thì tin nhắn đã gửi đi với chữ thô ("vaang"). Sửa ngay, theo vị trí đầu
    /// chuỗi — thật, vì tay đã nghỉ lúc chuỗi bắt đầu, và mọi chữ thô đã được gửi trước lần sửa này. Chỉ khi không có gì cho thấy ô là terminal.
    private func webPayBlind(_ client: TextClient) -> Bool {
        if webPayDoubted(client) { return true }
        guard webInKey, !webGuessFree, let from = webBlindFrom, client.currentTime() - from < Self.webBlindFor, webShadow != nil || webOwedValid != nil,
              web?.trusted == true, !client.webAmbiguous, !client.webWasTerminal, client.webTerminal(typedBefore: true, atWordStart: false) == false else { return false }
        let page = webShadow ?? engine.displayed
        log?("ô web: phím dồn cục, chưa kịp thấy \(page.debugDescription) — sửa theo vị trí đầu chuỗi thành \(engine.displayed.debugDescription) trước phím này")
        webBlindFrom = nil
        webShadow = nil
        webSerial &+= 1
        web?.proven = true
        applyWebEdit(old: page, new: engine.displayed, client)
        return true
    }

    /// A word went out raw only because somebody might have clicked elsewhere (`webDoubt`), and ⏎, ⌫, a shortcut, another app… comes before the page has answered: nothing says so (what stands
    /// before the caret is this chain, or an older state of it), so the word gets its edit at its place now, in front of it. Left raw it is sent, erased or journalled as something the page
    /// never was meant to have ("wifi" ⏎ went out as "ừii"; "wifi" ⌫ "i" became "ừiwifi").
    /// Only while the doubtful key is all that lies raw, and no click is known: exactly the edit 1.20 sent at that key. Later, with more raw keys on the page, a composer that has cleared itself would get
    /// the old word written into the new message.
    private func webPayDoubted(_ client: TextClient) -> Bool {
        guard !webGuessFree, let chain = web, chain.doubted, !chain.heard, webPending == nil, let page = webShadow, webOwedValid == nil, webGapSerial == nil,
              page.count == webDoubtOld.count + 1, page.hasPrefix(webDoubtOld), !(webInKey && webInsertedInKey), !client.webUnproven || client.webHoldsText, webTerminalUndecided == nil else { return false }
        switch webRead(client, word: page) {
        case .current, .lag: break
        case .moved, .foreign: return false
        }
        log?("ô web: chưa kịp nghe trang trả lời, không có gì cho thấy đã sang ô khác — sửa \(page.debugDescription) thành \(engine.displayed.debugDescription) trước phím này")
        webShadow = nil
        webSerial &+= 1
        (web!.proven, web!.trusted, web!.doubted) = (true, true, false)
        applyWebEdit(old: page, new: engine.displayed, client, atPosition: true)
        return true
    }

    /// Phím có tác dụng bộ gõ không biết (⌫, ⏎, mũi tên, phím tắt…) tới lúc trang vẫn chưa cho thấy chuỗi nằm ở đâu: những gì
    /// đang nằm nguyên văn để nguyên như đã gõ.
    private func webShadowAbandon() {
        if webOwed != nil || webShadow != nil {
            trace?("ô web: phím có tác dụng không biết tới lúc chưa có bằng chứng vị trí: phần đang nguyên văn để nguyên")
        }
        webOwed = nil
        guard let page = webShadow else { return }
        log?("ô web: hết từ mà trang chưa cho thấy \(page.debugDescription) — để nguyên văn")
        webShadow = nil
        webSerial &+= 1
        engine.reset()
        webBefore += page
        anchor += page.utf16.count
    }

    /// Lần sửa đầu của chuỗi chưa có bằng chứng vị trí: giữ phím lại, xem bộ đệm sau khi trang có thời gian báo (30 / 70 /
    /// 120 ms) hay ở phím kế tiếp, rồi mới sửa (đúng thứ tự: phím kế tiếp luôn quyết định lần sửa này trước).
    /// `held`: giữ vì bộ đệm chưa yên (`TextClient.webCacheUnsettled`) — xem lại dày hơn (lần dò của Gecko xong trong một
    /// hai khung hình), yên là quyết định ngay.
    private func deferWebEdit(old: String, new: String, typed: Character, _ client: TextClient, held: Bool = false, inDoubt: Bool = false) {
        webHeldInDoubt = inDoubt                // (never left over from a held key that went away with its field)
        // (Phím bị giữ ở đây mà cả phím không gửi gì cho ô: `handleWeb` ghi keydown của nó vào sổ `webLine`.)
        if webPending == nil, webLateSince.map({ $0 < client.currentTime() }) ?? false { webLateSince = nil }
        webPending = (old, new, typed)
        webHeldAt = client.currentTime()
        webPendingHeld = held
        webPendingClient = client
        webSerial &+= 1
        let serial = webSerial
        var checks: [(Double, Int)] = held ? [(0.006, 0), (0.014, 0), (0.03, 0), (0.07, 1), (0.25, 2)]
            : [(0.03, 0), (0.07, 1), (0.25, 2)]
        if webGuessFree, webLive, let chain = web, chain.adopted, !chain.proven {
            checks.append((max(0, webUnknownAt + Self.webMoveReport - client.currentTime()) + 0.001, 1))
        }
        for (delay, check) in checks {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.webSerial == serial, self.webPending != nil else { return }
                self.webFlushByTimer = true
                self.flushWebPending(client, check: check)
                self.webFlushByTimer = false
            }
        }
    }

    /// Lần sửa đang chờ là vì trang chậm, chưa biết ô là terminal hay ô thường: từ lúc nào.
    private var webLateSince: Double?
    private static let webLateLimit = 1.5

    /// GTVInput vừa xem lại một ô Chromium sau câu trả lời của trang, và nó không phải terminal: lần sửa đang chờ chỉ vì điều đó thì gửi đi được rồi.
    public func webFieldIsPlain(_ client: TextClient) {
        guard webLateSince != nil, webPending != nil, !webInKey, !webLooking else { return }
        let mark = turn, plain = !client.webCaretStill && client.webCaretOddWhileHeld == false
        guard turn == mark, webLateSince != nil, webPending != nil else { return }        // (phím vừa chen vào giữa hai câu hỏi ấy)
        guard plain else {
            if webOddSince == nil { flushWebPending(client, check: 2) }         // (đợi trang vẽ lại từ lúc này: `webStillLate`)
            return
        }
        webFieldDecided(client)
        flushWebPending(client, check: 2)
    }
    /// Phím dấu đang bị giữ lại vì chưa biết ô là gì.
    public var webHoldsMark: Bool { webLateSince != nil && webPending != nil }
    private static let webBurstGap = 0.02
    /// Phím tới bộ gõ sau lúc bấm chừng này giây: ứng dụng vừa đứng hình.
    private static let webLateKey = 0.03
    /// `webStillLate` đang nhờ GTVInput xem lại ô.
    private var webLooking = false
    private func webFieldDecided(_ client: TextClient) {
        webLateSince = nil
        webTerminalUndecided = nil
        webPlainKeyAt = client.currentTime()
    }

    /// Trang đã trả lời và đã vẽ lại mà con trỏ vẫn cho thấy ô có thể là terminal, từ lúc nào; đợi thêm chừng ấy giây rồi thôi giữ phím.
    private var webOddSince: Double?
    private static let webOddLimit = 0.05
    /// Không giữ phím dấu thêm được nữa mà ô vẫn có thể là terminal: phím đi nguyên văn. Có nó trong ô rồi thì thứ tự các chữ cho biết ô là gì, và từ được sửa đúng
    /// cách của nó.
    private func webReleaseHeld(_ client: TextClient) {
        guard let p = webPending else { return }
        log?("ô web: con trỏ trên màn hình không như ở một ô giữ chữ — thôi giữ phím, chờ bằng chứng")
        webLateSince = nil
        webOddSince = nil
        web?.proven = false                 // (chữ đọc được trước con trỏ mới chỉ là chữ trình duyệt đoán)
        web?.trusted = false
        client.webHeldKeyReleased()
        webShadowStart(client, old: p.old, typed: p.typed)
        webBarrierSoon(client)
    }

    /// Còn phải chờ trang trả lời không (`webLateSince`). Hẹn giờ nào tới trước thì hỏi lại trang: nó vừa rảnh thì câu trả lời tới ngay.
    private func webStillLate(_ client: TextClient) -> Bool {
        guard let since = webLateSince else { return false }
        let mark = turn
        if client.webSwallowProven {
            // Đã rõ là terminal. Giữa hai phím: dòng lệnh được sửa ngay khi phím dấu được nhả (xterm.js bỏ chữ tới lúc còn phím đang giữ), chỉ việc đợi. Phím này (⏎, ⌫)
            // không mang theo lần sửa được, hay đợi đã quá lâu: trang đã in phím dấu ấy ở keydown rồi, không đưa gì vào nữa.
            if !webInKey, client.currentTime() - since < Self.webLateLimit {
                webCheckAgain(client, after: 0.02)
                return true
            }
            webLateSince = nil
            webOddSince = nil
            webPending = nil
            webPendingClient = nil
            webSerial &+= 1
            return true
        }
        if webInKey, client.webCaretOddWhileHeld == true {
            webReleaseHeld(client)
            return true
        }
        if !webInKey, client.currentTime() - since < Self.webLateLimit {
            if client.webAnswersLate {
                let serial = webSerial
                client.schedule(after: 0.03) { [weak self, weak client] in
                    guard let self, let client, self.webSerial == serial, self.webPending != nil, self.webLateSince != nil else { return }
                    _ = client.settle()                 // (trả lời được thì `webFieldIsPlain`, hay chính dòng lệnh đã được sửa)
                    guard self.webSerial == serial, self.webPending != nil, self.webLateSince != nil else { return }
                    self.flushWebPending(client, check: 2)
                }
                return true
            }
            webLooking = true
            client.webLookAgain()
            webLooking = false
            guard turn == mark, !webTerminal, webPending != nil, webLateSince != nil else { return true }
            let still = client.webCaretStill, odd = client.webCaretOddWhileHeld
            // (Hai câu hỏi ấy cũng là hai dịp cho phím kế tiếp chen vào và tự quyết định lần sửa này: đi tiếp với nó là dòng lệnh mất chữ, "Ở nhà" còn "nhà".)
            guard turn == mark, !webTerminal, webPending != nil, webLateSince != nil else { return true }
            if still || odd != false {
                // Chưa gì cho thấy ô giữ chữ: thay chữ bây giờ mà nó là terminal thì dòng lệnh nhận thêm chữ ("D9Đay"). Đợi trang vẽ lại, hay phím kế tiếp.
                if odd == true {
                    let now = client.currentTime(), began = webOddSince ?? now
                    webOddSince = began
                    if now - began >= Self.webOddLimit {
                        webReleaseHeld(client)
                        return true
                    }
                }
                webCheckAgain(client, after: 0.012)
                return true
            }
        }
        webFieldDecided(client)
        return false
    }
    private func webCheckAgain(_ client: TextClient, after delay: Double) {
        let serial = webSerial
        client.schedule(after: delay) { [weak self, weak client] in
            guard let self, let client, self.webSerial == serial, self.webPending != nil, self.webLateSince != nil else { return }
            self.flushWebPending(client, check: 2)
        }
    }

    /// Quyết định lần sửa đang chờ (`final`: phím kế tiếp, chốt từ — quyết định luôn).
    private func flushWebPending(_ client: TextClient, final: Bool) {
        let outer = webLeaving
        webLeaving = !webInKey
        defer { webLeaving = outer }
        flushWebPending(client, check: 2)
    }
    /// The field is being left: whatever is held goes out now or never.
    private var webLeaving = false

    /// `check` 0: chỉ khi trang đã cho thấy từ nằm chỗ khác / chữ lạ; 1: thêm khi bộ đệm khớp và chứng minh được trang đã báo;
    /// 2: quyết định luôn, theo vị trí của bộ gõ.
    private func flushWebPending(_ client: TextClient, check: Int) {
        guard webPending != nil else { return }
        let c = webPendingClient ?? client
        webFillHole(c)
        guard let p = webPending else { return }
        if webHeldInDoubt {
            guard check == 2 else { return }            // (còn chờ câu trả lời: `webTryAnchor`)
            if !webInKey, webFlushByTimer, webSettle != nil, !webLeaving { return }       // (trang đứng hình vừa trả lời xong: vài mili giây nữa là biết)
            webHeldInDoubt = false
            if webFlushing ? webKeyPrints : !webInKey && webFlushByTimer {
                // Phím ra chữ kế tiếp đã tới, hay đã chờ lâu, mà trang vẫn chưa trả lời: không đoán từ cũ còn đó hay không.
                webDoubtChain(p.old)
                webShadowStart(c, old: p.old, typed: p.typed)
                return
            }
            // (⏎, mũi tên, phím tắt, ô mất focus: chữ chèn trong lượt phím ấy có khi bị trình duyệt bỏ, hay nuốt luôn phím ấy. Sửa theo chỗ bộ gõ đang nhớ, như mọi lần sửa khác — kể cả từ vừa
            // nhận lại: "tie", nghỉ, "6" lúc trang khựng rồi ⏎ thì "tiê" phải đi trước ⏎, không phải rơi vào tin kế tiếp.)
            if web?.adopted == true, web?.proven == false {
                web?.proven = true
                web?.trusted = true
            }
        }
        if webLateSince != nil, check < 2 && !webInKey || webStillLate(c) { return }
        // Trang (chậm) vừa trả lời câu hỏi đồng bộ: một nhịp nữa là đọc được con trỏ thật (`webSettleSoon`) — hẹn giờ nào tới đúng lúc này thì nhường.
        if !webInKey, webSettle != nil, !webLeaving { return }
        let held = webPendingHeld
        let mark = turn
        webReadSelection(c)
        guard turn == mark else { return }
        if held {
            // Lần sửa này, nếu không có lần dò, đã được gửi ngay theo vị trí của bộ gõ (chuỗi đáng tin, bộ đệm lúc đó khớp):
            // không bao giờ để việc chờ làm nó tệ hơn thế.
            let wouldHaveGone = webPendingWasCurrent && webGuessFree && (web?.trusted ?? false)
            var fresh = false
            if check < 2 {
                if c.webCacheUnsettled { return }       // chữ cái của lần dò còn đang soạn
                // Bộ đệm đã yên. Nó cho thấy đúng chuỗi của bộ gõ: quyết định như lúc thường, với vùng bôi đen (gợi ý tự
                // điền) trang vừa báo. Nó cho thấy thứ khác mà lần sửa vốn đã đi: trang đang CHẬM — bộ đệm là một trạng thái
                // cũ (trang chậm 200 ms: tin nhắn trước còn nằm đó; bài thử `testSlowKeepingFieldsWithoutProof`).
                switch webRead(c, word: p.old) {
                case .current, .lag: fresh = true
                case .moved, .foreign: fresh = !wouldHaveGone
                }
                guard turn == mark else { return }
                if fresh {
                    _ = webEditNow(old: p.old, new: p.new, typed: p.typed, c, waiting: true)
                    return
                }
            }
            // Phải quyết định (phím kế tiếp đã tới, hay hết hạn chờ) mà trang chưa báo xong, hoặc bộ đệm là một trạng thái
            // cũ: làm đúng như khi không có lần dò — thay theo vị trí của bộ gõ.
            webPendingHeld = false
            if wouldHaveGone {
                webPending = nil
                webPendingClient = nil
                webSerial &+= 1
                web?.proven = true
                applyWebEdit(old: p.old, new: p.new, c, atPosition: true)
                return
            }
        } else if check < 2, c.webCacheUnsettled {
            return                                      // lần sửa chờ vì lý do khác: cũng không đọc bộ đệm lúc nó chưa yên
        }
        if let chain = web, chain.adopted, !chain.proven, !chain.trusted {
            // Từ nhận lại từ chữ trong ô (`webAdopt`), đọc lúc trang có thể chưa báo chỗ mới của con trỏ: đợi tới khi chắc nó đã báo. Vẫn vậy thì đúng
            // là từ đó; con trỏ ở chỗ khác thì đọc lại từ đứng trước nó. Không bao giờ chắc được (trang chậm) thì phím đi nguyên văn.
            let sure = webAsked || webMoveReported(c)
            guard check == 2 || sure else { return }
            let seen = webRead(c, word: p.old)
            guard turn == mark else { return }
            guard sure else {
                if !webInKey, webSettles, c.currentTime() - webHeldAt < Self.webLateLimit {
                    // Trang vẫn trả lời các câu hỏi đồng bộ, chỉ là đang chậm, mà tay đã ngừng: đợi nó, chưa có gì phải vội.
                    let serial = webSerial
                    c.schedule(after: 0.1) { [weak self, weak c] in
                        guard let self, let c, self.webSerial == serial, self.webPending != nil else { return }
                        self.webSettleSoon(c)
                        self.flushWebPending(c, check: 2)
                    }
                    return
                }
                webShadowStart(c, old: p.old, typed: p.typed)
                return
            }
            guard case .current = seen else {
                webResync(c, typed: p.typed)
                return
            }
            web?.proven = true
            web?.trusted = true
        }
        var trusted = web?.trusted ?? false
        var check = check
        if let chain = web, !chain.proven, !trusted {
            // Đầu chuỗi chưa đáng tin: trang báo dần chữ của chuỗi ở đâu thì đó là bằng chứng (`webProve`).
            if webProve(c, raw: webBefore + p.old, settled: webSettled(c)) {
                web?.proven = true
                web?.trusted = true
                trusted = true
            } else if check == 1, chain.expectBefore == nil {
                // Không có ký tự biết trước nào để chờ: không giữ phím lâu — phím đi nguyên văn, trang báo là sửa lại.
                check = 2
            }
        }
        let seen = webRead(c, word: p.old)
        guard turn == mark else { return }
        switch seen {
        case .current:
            // Chuỗi chưa xác minh: thấy đúng ký tự biết trước ngay trước đầu chuỗi thì vị trí đã chắc (khớp một ký tự cũng đủ).
            let provable = webEvident(c, word: p.old) || (web?.proven ?? false)
                || (trusted ? webProvable(p.old) : webStartConfirmed(c))
            if check < (provable ? 1 : 2) || turn != mark { return }
            if !provable, webBursting(client) { webShadowStart(c, old: p.old, typed: p.typed); return }
            // Đầu chuỗi đọc từ bộ đệm có thể cũ: bộ đệm khớp có thể chỉ là trùng hợp trên vị trí cũ (dòng trên, chữ cũ).
            if !trusted, !provable { webShadowStart(c, old: p.old, typed: p.typed); return }
        case .lag:
            if check < 2 { return }
            // Bộ đệm vẫn chưa cho thấy chữ đang gõ mà đầu chuỗi chưa xác minh, hay trang chưa báo gì từ lúc có click: không
            // đoán vị trí.
            // (Đầu một trình soạn rỗng kiểu Slate — `WebChain.hole`: vị trí ấy chắc chắn còn lệch.)
            if !trusted || webGapSerial != nil || webBursting(client) || (web?.hole ?? false) { webShadowStart(c, old: p.old, typed: p.typed); return }
        case let .moved(at):
            let confirmed = trusted || webMovedConfirmed(c, at: at)
            guard turn == mark else { return }
            if !confirmed {
                if check < 2 { return }
                // Từ trùng ở chỗ khác có thể là chữ có sẵn: chưa sửa ở đó, chờ thấy lại cùng chỗ sau phím kế tiếp.
                webShadowStart(c, old: p.old, typed: p.typed)
                return
            }
            webMove(to: at, word: p.old)
        case .foreign:
            if check < 2 { return }                    // còn chờ trang báo
            // Bộ đệm có thể vẫn cũ: đọc lại từ là đọc chữ đã xoá.
            if !trusted || webBursting(client) { webShadowStart(c, old: p.old, typed: p.typed); return }
            log?("ô web: vẫn là chữ khác\(webForeignNote(c))")
            webResync(c, typed: p.typed)
            return
        }
        if !webInKey, webRepairPending {
            // Chromium, ô chưa cho thấy nó giữ chữ, và trang vừa có thời gian xử lý hết các phím: xem lại lần cuối trước khi thay theo vị trí —
            // ô hoá ra là terminal thì chính dòng lệnh đã được sửa ở đó.
            c.webLookAgain()
            guard turn == mark, !webTerminal, webPending != nil else { return }
        }
        webPending = nil
        webSerial &+= 1
        web?.proven = true
        web?.trusted = true
        applyWebEdit(old: p.old, new: p.new, c, atPosition: true)
    }

    /// Chuỗi chưa xác minh, từ đang gõ nằm nguyên ở `at`: trước nó đúng là phần chuỗi trước từ và ký tự biết trước (hay đầu ô).
    private func webMovedConfirmed(_ client: TextClient, at: Int) -> Bool {
        guard let chain = web, let expect = chain.expectBefore else { return false }
        let n = webBefore.utf16.count
        guard at - n - 1 >= 0, let t = client.text(location: at - n - 1, length: n + 1) else { return false }
        return t == String(expect) + webBefore || (expect == "\n" && t == "\r" + webBefore)
    }

    /// Chuỗi chưa xác minh: bộ đệm cho thấy đúng ký tự biết trước ngay trước đầu chuỗi (hay đầu chuỗi là đầu ô).
    private func webStartConfirmed(_ client: TextClient) -> Bool {
        guard let chain = web, let expect = chain.expectBefore else { return false }
        if chain.start == 0 { return true }
        guard let t = client.text(location: chain.start - 1, length: 1) else { return false }
        return t == String(expect) || (expect == "\n" && t == "\r")
    }

    /// Chữ trước con trỏ không còn là chuỗi của bộ gõ: đọc lại từ đang nằm trước con trỏ (bộ đệm, sau khi trang đã có thời gian
    /// báo) rồi gõ phím đã giữ lại lên đó; không đọc được thì gõ phím đó nguyên văn.
    private func webResync(_ client: TextClient, typed: Character) {
        // (Hỏi ô xong mới lấy lần sửa đang chờ ra: phím chen vào giữa chừng thì chính nó quyết định — `turn`.)
        let mark = turn
        if !webInKey, !webGuessFree, webRepairPending {
            // Chromium, ô chưa cho thấy nó giữ chữ: "chữ khác" ấy có khi chỉ là dấu "_" của Google Docs vừa tải, hay ô nhập ẩn của một terminal — ở đó phím đang giữ được sửa theo cách của nó.
            client.webLookAgain()
            guard turn == mark, !webTerminal, webPending != nil else { return }
        }
        let sel = client.selectedRange()
        let len = min(sel?.location ?? 0, 16)
        let before = sel.flatMap { len > 0 ? client.text(location: $0.location - len, length: len) : nil }
        guard turn == mark else { return }
        // (Asked before the held key is taken out, like the questions above.)
        let reclaimed = sel.map { $0.length == 0 && webTyped.last == typed && webReclaim(client, at: $0.location, String(webTyped.dropLast()), then: typed, all: client.webAnsweredAll) } ?? false
        guard turn == mark else { return }
        webPending = nil
        webSerial &+= 1
        if reclaimed {
            let page = webShadow ?? engine.displayed
            if engine.process(typed) != nil {
                webShadow = nil
                web?.proven = true
                applyWebEdit(old: page, new: engine.displayed, client, atPosition: true)
                return
            }
        }
        webLine = nil
        engine.reset()
        if webAsked, !webGuessFree, let sel, sel.length == 0, sel.location == 0 || before?.last.map({ !Self.continuesWord($0) }) ?? false {
            // Trang đã xử lý mọi phím trước phím này, và con trỏ đang ở đầu một từ: phím đang giữ mở đầu một từ mới ở đây.
            log?("ô web: con trỏ đang ở chỗ khác, đầu một từ — \(typed.debugDescription) mở đầu từ mới ở \(sel.location)")
            webBeginWord(client, typed, at: sel.location, sure: true)
            return
        }
        if let sel {
            if let text = before {
                let word = String(text.reversed().prefix(while: { $0.isLetter }).reversed())
                if !word.isEmpty, word.utf16.count < len || len == sel.location, engine.seed(word) {
                    webMovedTail = sel.length           // gợi ý tự điền đang bôi đen sau từ: lần sửa thay luôn
                    webMove(to: sel.location - word.utf16.count, word: word)
                    log?("ô web: đọc lại từ \(word.debugDescription) trước con trỏ")
                    if let action = engine.process(typed) {
                        switch action {
                        case .passThrough:
                            webLineSend(String(typed), ranged: false)
                            client.insertText(String(typed))
                            webNoteInsert(String(typed))
                            webRecord()
                        case let .replace(old, new):
                            applyWebEdit(old: old, new: new, client)
                        }
                        return
                    }
                }
            }
        }
        webLineSend(String(typed), ranged: false)
        client.insertText(String(typed))               // phím đã giữ lại: gõ nguyên văn
        webNoteInsert(String(typed))
        trace?("ô web: chữ trước con trỏ không còn là chuỗi của bộ gõ và không đọc lại được: phần còn lại của từ đi nguyên văn")
        engine.reset()
        untracked = true
        web = nil
    }

    /// `atPosition`: chèn theo vị trí (lần sửa đã chờ, gửi trong keyDown của phím sau: chèn tại con trỏ thì Chromium gửi nó SAU
    /// lần thay có vùng của chính phím đó — sai thứ tự).
    private func applyWebEdit(old: String, new: String, _ client: TextClient, atPosition: Bool = false) {
        (webTyped, webTypedAsEdit, webTypedWhole) = ("", true, false)
        if let owed = webOwedValid, let chain = web {
            // Còn từ nằm nguyên văn trước từ đang gõ: sửa chung một lần thay, kết thúc ở con trỏ (con trỏ của trang ở lại cuối).
            webOwed = nil
            webDebt?.paid(owed.raw, owed.intended)
            let keep = String(webBefore.dropLast(owed.raw.count))
            let fullOld = owed.raw + old, fullNew = owed.intended + new
            var common = 0
            var oi = fullOld.startIndex, ni = fullNew.startIndex
            while oi < fullOld.endIndex, ni < fullNew.endIndex, fullOld[oi] == fullNew[ni] {
                common += fullOld[oi].utf16.count
                oi = fullOld.index(after: oi)
                ni = fullNew.index(after: ni)
            }
            let deleteLen = fullOld.utf16.count - common
            let insert = String(fullNew[ni...])
            if deleteLen > 0 || !insert.isEmpty {
                webReplace(client, location: chain.start + keep.utf16.count + common, length: deleteLen, with: insert,
                           before: (keep + fullOld[..<oi]).last)
            }
            webBefore = keep + owed.intended
            anchor = (web?.start ?? chain.start) + webBefore.utf16.count          // (lần sửa vừa rồi có thể đã dời cả chuỗi: `webFiller`)
            lastEdit = (from: old, to: new)
            webPush(webBefore + new)
            web?.caret = anchor + new.utf16.count
            return
        }
        var common = 0
        var oi = old.startIndex, ni = new.startIndex
        while oi < old.endIndex, ni < new.endIndex, old[oi] == new[ni] {
            common += old[oi].utf16.count
            oi = old.index(after: oi)
            ni = new.index(after: ni)
        }
        let deleteLen = old.utf16.count - common
        let insert = String(new[ni...])
        if deleteLen == 0, !atPosition {
            if !insert.isEmpty {
                webLineSend(insert, ranged: false)
                client.insertText(insert)                       // chèn tại con trỏ thật của trang, đúng thứ tự
                webNoteInsert(insert)
            }
        } else if deleteLen > 0 || !insert.isEmpty {
            let top = webGuessFree && anchor + common == 0 && deleteLen > 0 && client.selectedRange().map { $0.length == 0 && (client.text(location: $0.location, length: 1) ?? "").isEmpty } == true
            webReplace(client, location: anchor + common, length: deleteLen, with: insert, before: (webBefore + old[..<oi]).last)
            if top, !webKeyBoth { webTopSoon(client, left: String(old[oi...])) }
        }
        lastEdit = (from: old, to: new)
        webPush(webBefore + new)
        web?.caret = anchor + new.utf16.count
        if deleteLen > 0, !insert.isEmpty {
            (webEditState, webEditSame) = (webStateCount, insert.utf16.count == deleteLen)
            webBlockWatch(client, at: anchor + common, old: String(old[oi...]), new: insert)
        }
    }

    /// Lần thay vừa gửi mà trang có thể đã CHẶN (`beforeinput` bị huỷ). Trình duyệt chọn vùng thay trước rồi mới hỏi trang, nên khi ấy chữ cũ còn nguyên và đang bị bôi đen: dấu mất, và chữ
    /// gõ kế tiếp đè luôn mấy chữ ấy. (Monkeytype: từ cuối dòng đã đủ chữ thì chữ thay bị coi là chữ gõ THÊM, sẽ tràn dòng — "thay62" ra "thây", đo trên trang thật ở Helium, 29/12/2026.)
    private var webBlock: (states: Int, at: Int, old: String, new: String, asked: Bool)?
    /// Từ lúc gắn ô, nó đã từng nhận một lần thay có dấu: trang chặn lần này vì lý do khác, không phải vì nó không nhận chữ có dấu.
    private var webTookMarks = false
    private var webBlockReadyAt = -Double.infinity
    private func webBlockWatch(_ client: TextClient, at: Int, old: String, new: String) {
        guard !webGuessFree, !old.isEmpty, webTerminalUndecided == nil, webLine == nil else { webBlock = nil; return }
        webBlock = (webStateCount, at, old, new, false)
        webBlockReadyAt = -.infinity
        webBlockSoon(client, [0.005, 0.014, 0.03, 0.06])
    }
    private func webBlockSoon(_ client: TextClient, _ delays: [Double]) {
        for delay in delays { client.schedule(after: delay) { [weak self, weak client] in
            guard let self, let client else { return }
            self.webBlockLook(client)
        } }
    }
    private func webBlockLook(_ client: TextClient) {
        guard let b = webBlock else { return }
        let mark = turn, n = b.old.utf16.count
        guard b.states == webStateCount, !webInKey, let chain = web, webPending == nil, webShadow == nil, webCheck == nil else { webBlock = nil; return }
        guard let sel = client.selectedRange(), turn == mark else { return }
        guard sel.location == b.at, sel.length == n else {
            // Con trỏ đã ở sau chữ mới, và chữ ấy có đó: trang đã nhận.
            if sel.length == 0, sel.location == chain.caret, client.text(location: b.at, length: b.new.utf16.count) == b.new, turn == mark {
                webBlock = nil
                if b.new.unicodeScalars.contains(where: { !$0.isASCII }) { webTookMarks = true }
            }
            return
        }
        guard client.text(location: b.at, length: n) == b.old, turn == mark else { return }
        guard b.asked else {
            // (Có khi trang chỉ mới làm xong nửa đầu của lần thay. Nó trả lời rồi mà vẫn vậy thì mới chắc.)
            webBlock?.asked = true
            guard client.currentTime() >= webSettleRetryAt, client.settleFully(anew: true), client.webSettledAll, turn == mark else { return }
            webBlockReadyAt = client.currentTime() + Self.webSettleRead - 0.0005
            webBlockSoon(client, [Self.webSettleRead])
            return
        }
        // (Mấy lần xem hẹn sẵn từ lúc sửa có thể tới ngay sau câu trả lời, trước lần báo cuối của trang.)
        guard client.currentTime() >= webBlockReadyAt else { return }
        webBlock = nil
        // (Từng ký tự một: phần soạn từ hai chữ trở lên thì Monkeytype bỏ cả đi rồi tự thêm lại từng chữ, mỗi chữ lại qua phép chặn kia — "sống" chỉ còn "s", mà trình duyệt có khi không được báo.)
        let was = Array(b.old.utf16), now = Array(b.new.utf16)
        guard webTookMarks, was.count == now.count else { return }
        log?("ô web: trang chặn lần thay \(b.old.debugDescription) → \(b.new.debugDescription) — đặt lại từng chữ bằng đường soạn")
        trace?("ô web: trang chặn lần thay — đặt lại bằng đường soạn")
        client.webNotCovered()
        client.composeOver(now.indices.filter { now[$0] != was[$0] }.map { (b.at + $0, String(decoding: [now[$0]], as: UTF16.self)) }, caretAt: b.at + now.count)
        if turn == mark { (webComposedKey, webComposedAt, webComposedEnd) = (webKeyCount, b.at, b.at + now.count) }
    }
    /// Phím mà ngay sau nó (giữa nó và phím kế) chữ được đặt lại bằng đường soạn. Lúc ấy trang vừa trả lời hết, nên chỗ của chuỗi là thật; còn trình duyệt thì chưa được báo gì cho tới khi trang xử lý xong phím kế tiếp,
    /// và tới lúc đó nó cho thấy một thứ không có trên trang: chữ mới chèn thêm vào cạnh chữ cũ ("thâay"), con trỏ ở sau chữ vừa soạn.
    private var webComposedKey = -9
    private var webComposedAt = 0, webComposedEnd = 0
    private func webShowsComposed(_ client: TextClient, _ seen: (location: Int, length: Int)? = nil) -> Bool {
        guard webKeyCount - webComposedKey <= 1, let chain = web, let sel = seen ?? client.selectedRange() else { return false }
        return sel.location >= webComposedAt && sel.location + sel.length <= max(chain.caret, webComposedEnd) + 1
    }

    /// Gecko: lần sửa vừa gửi thay `left` ở đúng đầu ô, lúc sau con trỏ chưa có gì. Trang có thể bọc chữ ấy vào một đoạn đúng lúc này — CKEditor 4 ở keydown của chính phím vừa bấm, Trix ở khung hình kế
    /// tiếp —: Gecko tính một dấu xuống dòng trước đoạn, mọi chỗ lùi đi một, vùng thay rơi vào dấu ấy, và chữ mới đứng TRƯỚC chữ cũ ("đd", cả câu gõ sau nằm trước chữ "d"). Trang báo về mà ngay sau con trỏ là đúng
    /// chữ đáng ra đã mất thì bỏ nó đi.
    /// `tries`: số lần đã dọn (trang có thể bọc lại lần nữa đúng lúc ấy: xem lại tới khi thấy sạch).
    private var webTopLeft: (text: String, tries: Int)?
    private var webTopKey = 0
    private func webTopSoon(_ client: TextClient, left: String) {
        webTopLeft = (left, 0)
        webTopKey = webKeyCount
        if !webInKey { webTopWatch(client) }             // (trong một phím thì hẹn ở cuối phím ấy, và ở cuối mỗi phím sau nó tới khi biết)
    }
    private func webTopWatch(_ client: TextClient) {
        let keys = webKeyCount
        for delay in [0.006, 0.012, 0.02, 0.034, 0.055, 0.09, 0.16] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.webTopLeft != nil, self.webKeyCount == keys else { return }
                self.webTopLook(client)
            }
        }
    }
    private func webTopLook(_ client: TextClient) {
        guard let (left, tries) = webTopLeft, let chain = web, chain.start <= 1, webPending == nil, webShadow == nil, !client.webCacheUnsettled else { return }
        let model = Array((webBefore + engine.displayed).utf16), mark = turn
        guard let last = String(decoding: model, as: UTF16.self).last.map(String.init), let sel = client.selectedRange(), sel.length == 0,
              sel.location - model.count == 0 || sel.location - model.count == 1, let shown = client.text(location: 0, length: sel.location), turn == mark,
              Array(shown.utf16).suffix(model.count).elementsEqual(model), sel.location == model.count || shown.hasPrefix("\n") else { return }
        // Trang đã báo xong mọi thứ gửi cho nó: chữ đứng sau con trỏ là chữ thật.
        let n = left.utf16.count, at = sel.location, base = at - model.count
        let stays = client.text(location: at, length: n) == left && client.text(location: at + n, length: 1).map { $0.isEmpty || $0 == "\n" } ?? true
        guard turn == mark else { return }
        webTopLeft = stays && tries < 4 ? (left, tries + 1) : nil
        guard stays, tries < 4 else { return }
        log?("ô web: trang vừa mở một đoạn đúng lúc sửa — bỏ \(n) đơn vị chữ cũ còn sót sau con trỏ \(at)")
        trace?("ô web Gecko: chữ cũ còn sót sau lần sửa ở đầu ô — bỏ đi")
        if base != chain.start {
            web?.start = base
            web?.caret = at
            anchor += base - chain.start
        }
        client.replaceText(location: at - last.utf16.count, length: last.utf16.count + n, with: last)
        if webInKey { webKeySends += 1 } else { webTopWatch(client) }
        webPush(webBefore + engine.displayed)
    }

    /// Lần thay theo vị trí của ô web: thay `length` đơn vị từ `location` — kết thúc ở con trỏ của chuỗi — bằng `text`.
    /// `before`: ký tự của chuỗi đứng ngay trước `location` (nil: `location` là đầu chuỗi).
    /// - Ô đang có vùng bôi đen ngay sau con trỏ (gợi ý tự điền của thanh địa chỉ / ô tìm kiếm — `webTail`): thay luôn cả vùng
    ///   đó, như khi người dùng gõ đè lên gợi ý. Không thì gợi ý mất bôi đen và dính lại thành chữ thật ("áxyz").
    /// - Gecko bỏ bước đặt vùng chọn khi vùng thay TRÙNG vùng chọn nó đang nhớ (TextInputHandler.mm:
    ///   `!NSEqualRanges(SelectedRange(), *aReplacementRange)`), rồi chèn chữ vào vùng chọn của trang lúc xử lý. Vùng chọn nó
    ///   nhớ có thể là trạng thái giữa chừng của chính lần thay trước (trang đã chọn vùng, chưa chèn chữ): tới lượt, trang đã
    ///   chèn xong lần trước, con trỏ nằm sau chữ đó — chữ mới bị chèn thêm chứ không thay ("â" rồi "ấ" ra "âấ"). Gặp vậy thì
    ///   nới vùng thay sang trái một ký tự đã biết (ghi lại y nguyên) để Gecko buộc phải đặt vùng chọn.
    private func webReplace(_ client: TextClient, location: Int, length: Int, with text: String, before: Character?) {
        var location = location, length = length, text = text
        // (Chỉ thay đúng ký tự cuối, ở đầu ô: ở ô ẩn của Google Docs cũng ra đúng như vậy — `webTurnsIntoWindow`.)
        if length != 1 || location > 1 || location + length != web?.caret { web?.edited = true }
        if webTail > 0, webTailStates == webStateCount {
            length += webTail
        } else if webGuessFree, length > 0, let sel = webCurrentSelection(client), sel.location == location, sel.length == length {
            var lead = before.map(String.init)
            if lead == nil, location > 0 {
                let t = webSelectionTurn == turn && !webInKey && webLeadRead?.at == location ? webLeadRead?.text
                    : client.text(location: location - 1, length: 1)
                if let t, t.count == 1 { lead = t }
            }
            if let lead {
                location -= lead.utf16.count
                length += lead.utf16.count
                text = lead + text
            }
        }
        webTail = 0
        if !webGuessFree, length > 0, location + length == web?.caret, let filler = webFiller(client) {
            // Từ đang gõ đứng ngay sau ký tự vô hình trang đặt sẵn: thay luôn từ ký tự ấy (`webFiller`).
            let model = Array((webHistory.last?.text ?? webBefore).utf16), chain = web!, lead = max(0, filler.at + filler.count - chain.start), kept = location - chain.start
            if kept >= lead, kept <= model.count {
                text = String(decoding: model[lead..<kept], as: UTF16.self) + text
                (location, length) = (filler.at, location + length - filler.at)
                let shift = filler.count
                if lead > 0 { webBefore = String(decoding: Array(webBefore.utf16).dropFirst(lead), as: UTF16.self) }
                web?.start = filler.at
                web?.caret -= shift
                anchor -= shift
                webShifted = (chain.start, webHistory.suffix(24).map(\.text), client.currentTime())
                webSetHistory(String(decoding: model.dropFirst(lead), as: UTF16.self))
                trace?("ô web: từ đang gõ đứng sau ký tự giữ chỗ của trang — thay luôn cả nó")
            }
        }
        text = webInPageCase(text, location, length)
        if !text.isEmpty, length > 0, webFitsBoth(client, from: location, length: length) {
            // Hai việc liền nhau trong cùng phím: ký tự mồi, đủ số ký tự xoá và chữ mới (chuỗi kiểu terminal); rồi bỏ phần chữ cũ cùng ký tự mồi và
            // các ký tự xoá ra khỏi ô.
            // - Terminal vẽ trong trang nhận chuỗi như phím gõ: xoá chữ cũ rồi in chữ mới. Việc sau chỉ đụng tới ô nhập ẩn của nó, dù ô ấy trống
            //   (wterm) hay còn giữ những chữ bộ gõ từng đưa (xterm.js).
            // - Ô thường: chuỗi ấy vào sau chữ cũ, rồi chỉ còn chữ mới — trong cùng lượt xử lý, không khung hình nào kịp vẽ phần thừa.
            // Không cần biết ô là loại nào. (Ký tự mồi: xterm.js in rồi CHẶN phím nếu cả chuỗi chỉ có một ký tự.)
            webSendBothWays(client, location: location, length: length, text)
            return
        }
        webLineSend(text, ranged: true, at: location, prints: webLine != nil && client.webRangePrints(location: location, length: length))
        client.replaceText(location: location, length: length, with: text)
        // Lần sửa giữa hai phím: chuỗi có trạng thái mới, xem lại lúc nghỉ tay từ trạng thái ấy. (Gecko cũng cần: trang tự xoá trắng một trình soạn có định dạng thì trong ô còn một dấu
        // xuống dòng, chỉ biết được nhờ đã thấy trang báo kịp trạng thái này.)
        if !webInKey {
            client.schedule(after: 0.02) { [weak self, weak client] in
                guard let self, let client, self.web != nil else { return }
                self.webLookAfter(client)
            }
        }
    }

    /// Chỗ của chuỗi vừa được trang xác nhận: ghi lại ngay trước nó có ký tự vô hình nào của trang không.
    private func webNoteFiller(_ client: TextClient) {
        guard !webGuessFree, let chain = web, chain.start > 0, webBefore.isEmpty || !webFillers(webBefore) else { return }
        let n = min(chain.start, 8), mark = turn
        guard let t = client.text(location: chain.start - n, length: n), turn == mark else { return }
        let place = webPlaceholder(Array(t.utf16), whole: n == chain.start) > 0        // (đọc `web`: phải xong trước khi ghi vào nó)
        web?.filler = t.utf16.reversed().prefix { Self.webFillers.contains($0) }.count
        web?.fillerIsPlace = place
    }
    /// Số ký tự vô hình ở cuối `before` (chữ đứng ngay trước chuỗi; `whole`: từ đầu ô) mà trang đặt sẵn cho chữ sắp gõ: thay luôn chúng thì không mất gì. Slate (Discord), Quill (Slack) cũng dùng U+FEFF, nhưng
    /// đặt nó TRONG và quanh một mục liền khối (nhắc tên, biểu tượng riêng): vùng thay bắt đầu từ đó thì cả mục ấy bị xoá theo. Ở đó trước nó là chữ của mục ("@Bob"), hay một ký tự như thế nữa. Nên chỉ nhận: đúng bảy
    /// ký tự (CKEditor 4, 5), hay một ký tự duy nhất ở đầu ô, đầu dòng, hay hiện ra ngay sau ⌘B, ⌘I… mà trước nó là dấu cách.
    private func webPlaceholder(_ before: [UInt16], whole: Bool) -> Int {
        let run = before.reversed().prefix { Self.webFillers.contains($0) }.count
        if run == 7, before.suffix(7).allSatisfy({ $0 == before.last && $0 != 0xFEFF }) { return 7 }
        guard run == 1 else { return 0 }
        guard before.count > 1 else { return whole || web?.placed == true ? 1 : 0 }
        let last = before[before.count - 2]
        return last == 0x0A || (web?.placed == true && (last == 0x20 || last == 0xA0)) ? 1 : 0
    }
    private func webFillers(_ text: String) -> Bool { text.utf16.first.map { Self.webFillers.contains($0) } ?? false }

    /// Chromium: ngay trước chuỗi là các ký tự vô hình trang tự đặt để giữ định dạng ở chỗ con trỏ (U+FEFF: ô bảng tính của Google Sheets, TinyMCE; U+2060: CKEditor 5; U+200B), và sau con trỏ không còn gì. Có chữ rồi thì
    /// trang tự bỏ chúng bằng script — Sheets thì 250 ms sau khi tay ngừng —, trình duyệt không được báo, và mọi vị trí lệch đi ("cu", nghỉ, "5": "cuụ"). Thay từ chính các ký tự ấy tới con trỏ thì đúng dù chúng còn hay
    /// không: vùng thay dài quá chữ đang có thì Blink cắt ở cuối ô. Sau lần ấy không còn gì để lệch nữa.
    private static let webFillers: Set<UInt16> = [0xFEFF, 0x2060, 0x200B]
    private func webFiller(_ client: TextClient) -> (at: Int, count: Int)? {
        // (Ô còn chưa rõ là gì — sổ dòng lệnh đang mở, trong ô mới có một chữ hoa — cũng vậy: không ô nhập ẩn của terminal nào có các ký tự ấy.)
        guard let chain = web, webOwed == nil, webShadow == nil, !chain.reread else { return nil }
        let mark = turn, inside = webBefore.utf16.prefix { Self.webFillers.contains($0) }.count
        if !webInKey {
            // (Giữa hai phím thì không hỏi gì ở đây: một phím khác có thể được xử lý trọn ngay trong câu hỏi, còn lần sửa này đã tính xong chỗ của nó. Dùng những gì đã ghi lại lúc chỗ của chuỗi được xác nhận.)
            return chain.filler > 0 && chain.fillerIsPlace && inside == 0 && chain.start >= chain.filler && webSuffix.allSatisfy(\.isNewline) ? (chain.start - chain.filler, chain.filler) : nil
        }
        var found: (at: Int, count: Int)?
        guard inside == 0 else { return nil }           // (nằm trong phần đầu của chuỗi: chữ đọc lại từ ô, giữa chúng và từ đang gõ có thể là một mục liền khối)
        if chain.start > 0 {
            let n = min(chain.start, 8)
            guard let t = client.text(location: chain.start - n, length: n).map({ Array($0.utf16) }), t.count == n, turn == mark else { return nil }
            let k = webPlaceholder(t, whole: n == chain.start)
            if k > 0 { found = (chain.start - k, k) }
        }
        guard let found, client.text(location: chain.caret, length: 1).map({ $0.isEmpty || $0 == "\n" }) ?? true, turn == mark else { return nil }
        return found
    }

    private func webSendBothWays(_ client: TextClient, location: Int, length: Int, _ text: String) {
        let marks = "x" + String(repeating: "\u{7f}", count: length + 1)
        webLineBothWays(length, text)
        webKeyBoth = true
        webPushBothWays(location: location, length: length, marks: marks, text: text)
        client.replaceBothWays(location: location, length: length, marks: marks, with: text)
        webKeySends += 2
    }

    /// Trang có thể báo về ở giữa một lần sửa đúng cả hai khả năng: mọi trạng thái ô thường đi qua là "chậm", không phải chữ lạ.
    private func webPushBothWays(location: Int, length: Int, marks: String, text: String) {
        guard let last = webHistory.last?.text, let chain = web, location >= chain.start, location - chain.start <= last.utf16.count else { return }
        let before = String(decoding: Array(last.utf16)[..<(location - chain.start)], as: UTF16.self)
        var growing = last
        for ch in (marks + text).unicodeScalars {
            growing.unicodeScalars.append(ch)
            webPush(growing)
        }
        // (Con trỏ Gecko tự tính có thể đứng sau chữ thật: trạng thái ấy được đọc tới cuối ô.)
        webPush(before + "\u{200B}")
        webPush(before + "\u{200B}" + text)
        webPush(before)
        webHistory[webHistory.count - 1].passing = true
        webPush(before + text + "\u{200B}")
    }

    /// Sổ dòng lệnh (`webLine`) sau một lần sửa đúng cả hai khả năng: terminal nào cũng xoá rồi in chữ mới.
    private func webLineBothWays(_ deletes: Int, _ text: String) {
        guard var l = webLine else { return }
        l.line = String(String.UnicodeScalarView(l.line.unicodeScalars.dropLast(deletes))) + text
        l.bare = String(String.UnicodeScalarView(l.bare.unicodeScalars.dropLast(deletes))) + text
        l.typed = String(String.UnicodeScalarView(l.typed.unicodeScalars.dropLast(deletes))) + text
        webLine = l
    }

    /// Gecko, đầu một việc hẹn giờ có thể sẽ thay chữ: đọc sẵn vùng chọn, và ký tự đứng trước từ nếu bộ gõ không nhớ nó (`webReplace` cần).
    private func webReadSelection(_ client: TextClient) {
        guard webGuessFree else { return }
        let mark = turn
        let sel = client.selectedRange()
        webSelectionRead = sel
        webLeadRead = webBefore.isEmpty && anchor > 0 ? (anchor, client.text(location: anchor - 1, length: 1)) : nil
        webSelectionTurn = turn == mark ? mark : nil
    }
    private func webCurrentSelection(_ client: TextClient) -> (location: Int, length: Int)? {
        webSelectionTurn == turn && !webInKey ? webSelectionRead : client.selectedRange()
    }

    /// Trả về true nếu bộ gõ đã tự gửi luôn ký tự kết thúc từ (`ch`) cùng lần sửa: phím không được đi thẳng nữa.
    @discardableResult
    private func endWebWord(_ client: TextClient, terminator ch: Character?) -> Bool {
        continueWordOnNextChar = false
        webNextExpect = ch == "\r" || ch == "\n" ? "\n" : ch == "\t" ? "\t" : nil
        let continues = ch.map { Self.producesText($0) } ?? false
        defer { if !continues { forgetLine() } }
        guard !engine.isEmpty else {
            if continues, let ch {
                typedLine.append(String(ch))
                webDebtAdd(page: String(ch), wanted: String(ch))
            }
            if continues, web != nil, let ch {
                webAppendBefore(String(ch))
                webPush(webBefore)
                web!.caret += String(ch).utf16.count
            } else {
                webNoteArrow(ch, text: webBefore)
                webLeave(client, text: webBefore)
                webEnded = web.map { ($0.caret, Array(webBefore.utf16.suffix(16))) } ?? webEnded
                web = nil
            }
            return false
        }
        var final = engine.displayed, sent = false
        // Chữ bộ đệm còn cho thấy nếu vừa gửi một lần sửa ở đây (lần sửa có vùng thay không vào bộ đệm trước khi trang báo).
        var shown: String?
        let keys = engine.typedKeys, wordOptions = engine.options
        let (text, action) = engine.finishWord()
        // Chữ từ này PHẢI có sau khi hết từ (từ không phải tiếng Việt được khôi phục…), dù lần sửa đó có gửi được hay không.
        webEndedWord = text
        if case let .replace(_, new) = action { webEndedWord = new }
        // (Gecko: sửa chữ trong keyDown của phím không ra chữ làm chính phím đó bị nuốt — xem `webGuessFree`; chữ để nguyên như
        // đang hiện.)
        // (Bộ đệm chưa yên vì lần dò của Gecko — `TextClient.webCacheUnsettled`: cũng để nguyên, không thay theo vị trí.)
        // (Ô không có con trỏ, chưa biết là gì, mà từ hết bằng ⏎: thay chữ kiểu nào cũng có một loại ô bị hỏng — để nguyên như đang hiện.)
        if case let .replace(old, new) = action, web.map({ $0.proven || $0.trusted }) ?? false, continues || !(webGuessFree || client.webAmbiguous),
           !client.webCacheUnsettled {
            // Khôi phục từ tiếng Anh / sửa "ươ" khi hết từ.
            if continues, let ch, webFitsBoth(client, old, new) {
                // (Gecko: ký tự của phím không đi thẳng được sau lần sửa này — nó đi cùng.)
                applyWebEdit(old: old, new: new + String(ch), client)
                final = text
                sent = true
            } else { switch webRead(client, word: old) {
            case .foreign:
                web = nil
            case let .moved(at):
                webMove(to: at, word: old)
                shown = webBefore + old
                applyWebEdit(old: old, new: new, client)
                final = text
            case .current, .lag:
                shown = webBefore + old
                applyWebEdit(old: old, new: new, client)
                final = text
            } }
        }
        if continues, let ch {
            typedLine.append(word: final, keys: final == webEndedWord ? keys : nil, options: wordOptions)
            typedLine.append(String(ch))
            webDebtAdd(page: final + String(ch), wanted: (webEndedWord ?? final) + String(ch))
        }
        if continues, web != nil, let ch {
            webAppendBefore(final + String(ch))
            webPush(webBefore)
            web!.caret = anchor + final.utf16.count + String(ch).utf16.count
        } else {
            webNoteArrow(ch, text: webBefore + final)
            webLeave(client, text: webBefore + final, shown: shown)
            webEnded = web.map { _ in (anchor + final.utf16.count, Array((webBefore + final).utf16.suffix(16))) }
            web = nil
        }
        return sent
    }

    /// Thêm một phím không ra chữ (hay một cú click) khi không có chuỗi nào: ô vừa được gắn, hay việc ngay trước cũng như vậy — ⌥⌫ hai lần
    /// liền, mũi tên rồi click. Vẫn biết bộ đệm không còn gì chưa báo ngoài tác dụng của lần này nếu đã ngừng gõ lâu, hoặc bộ đệm vừa cho
    /// thấy tác dụng của lần trước (`left`).
    private func webLeftAgain(_ client: TextClient, _ left: (pending: Set<Int>, final: Int, several: Bool)?, idle: Bool)
        -> (pending: Set<Int>, final: Int, several: Bool)? {
        // (Gecko không đoán gì: đang có vùng chọn thì đó cũng là thứ trang đã báo.)
        guard let sel = client.selectedRange(), sel.length == 0 || webGuessFree else { return nil }
        if idle { return ([sel.location], sel.location, false) }
        if let left, !left.pending.contains(sel.location) { return ([sel.location], sel.location, left.several) }
        // Bộ đệm vẫn ở đúng trạng thái "mọi phím gõ đã được báo, chỉ tác dụng của lần trước có thể chưa" (⌘⌫ lần hai không còn gì để xoá —
        // con trỏ đứng yên): thêm lần này cũng vậy.
        if let left, sel.location == left.final { return ([sel.location], sel.location, true) }
        return nil
    }

    /// Chuỗi (chữ `text` từ đầu chuỗi) sắp kết thúc bằng một phím bộ gõ không biết tác dụng (⌥⌫, ⌘⌫, mũi tên, ⏎, phím tắt…):
    /// ghi lại con trỏ của bộ đệm (`webLeft`) nếu sau đó thứ duy nhất trang còn có thể chưa báo là phím cuối / lần sửa cuối của
    /// chuỗi và tác dụng của chính phím kết thúc — tức là:
    /// - đầu chuỗi đã được xác minh là thật (đáng tin từ đầu, hay đã có bằng chứng) và lúc chuỗi bắt đầu không còn phím cũ nào
    ///   chưa báo; và
    /// - bộ đệm đang cho thấy một trạng thái của chính chuỗi đó (trọn chuỗi, hay chậm vài phím / lần sửa — lần sửa có vùng thay
    ///   bộ gõ vừa gửi ở đây chưa thể có trong bộ đệm).
    private func webLeave(_ client: TextClient, text: String, shown: String? = nil) {
        webLeft = nil
        guard let chain = web, chain.clean, webGapSerial == nil, let sel = client.selectedRange() else { return }
        guard sel.length == 0, chain.trusted || chain.proven else {
            // Gecko, mũi tên hai lần liền (hay đang có vùng chọn): chuỗi rỗng vừa bắt đầu ở chính phím này. Vẫn chỉ có tác dụng của các phím
            // đó là có thể chưa báo.
            if webGuessFree, text.isEmpty, sel.location == chain.start { webLeft = ([sel.location], sel.location, true) }
            return
        }
        let m = sel.location - chain.start
        guard m >= 0 else { return }
        var read = m == 0 ? "" : webText(client, chain.start, m)
        if read == nil, webGuessFree {
            // Gecko không trả lời một vùng dài hơn chữ bộ đệm đang có: con trỏ nó báo đang đứng TRƯỚC chữ trang đã báo — chỗ nó
            // tự tính lúc bộ gõ chốt chữ cái của lần dò (`GeckoSwallowWatch`), trang chưa báo kịp (trang chậm, ⏎ tới ngay sau
            // chữ cái đó). Bộ đệm đang cho thấy trạng thái nào của chuỗi thì đọc theo CHỮ: đúng chữ của trạng thái đó từ đầu
            // chuỗi, và không còn gì sau nó. (Không đọc được thì chuỗi sau thành "chưa đáng tin" — ở ô tự xoá khi ⏎ thì từ
            // đầu của dòng kế tiếp nằm nguyên văn: bài thử `testAnyTypingRhythmNeverMakesAKeepingFieldWorse`.)
            var tries = 0
            for state in webHistory where state.serial >= webSeen {
                let n = state.text.utf16.count
                guard n < m else { continue }
                tries += 1
                if tries > 8 { break }
                if n == 0 || webText(client, chain.start, n) == state.text,
                   (client.text(location: chain.start + n, length: 1) ?? "").isEmpty {
                    read = state.text
                    break
                }
            }
        }
        guard let cached = read else { return }
        // Trạng thái cũ nhất của chuỗi mà bộ đệm có thể đang cho thấy (đúng chữ của nó, hay kèm chữ của lần chèn gần nhất mà
        // Chromium tự đoán): từ đó tới hết chuỗi là những gì trang còn có thể báo trước khi báo tác dụng của phím kết thúc.
        let cu = Array(cached.utf16)
        let g = webLastInsert.map { Array($0.utf16) } ?? []
        var first: Int?
        for (i, state) in webHistory.enumerated() where state.serial >= webSeen {
            let su = Array(state.text.utf16)
            if cu == su || (!g.isEmpty && cu == su + g) {
                first = i
                break
            }
        }
        guard let first else {
            trace?("ô web: hết chuỗi: bộ đệm không khớp trạng thái nào của chuỗi")
            return
        }
        trace?("ô web: hết chuỗi: bộ đệm ở trạng thái cách cuối \(webHistory.count - 1 - first) bước")
        let final = chain.start + text.utf16.count
        // Bộ đệm chỉ đi tới: từ đây nó còn có thể cho thấy con trỏ hiện tại (có thể kèm chữ tự đoán) rồi lần lượt các trạng
        // thái SAU trạng thái đó (trang báo thì chữ tự đoán mất). Không tính con trỏ của chính trạng thái cũ nhất ấy: xoá một
        // từ một ký tự ("d9" rồi ⌥⌫) đưa con trỏ về đúng chỗ đó — tính vào thì tác dụng của phím xoá trông như chưa được báo.
        var pending: Set<Int> = [final, sel.location]
        for state in webHistory[(first + 1)...] { pending.insert(chain.start + state.text.utf16.count) }
        webLeft = (pending, final, false)
    }

    /// ← / → kết thúc chuỗi: ký tự ngay trước con trỏ mới là ký tự biết trước (của chuỗi, hay chữ có sẵn ngay sau con trỏ) —
    /// bằng chứng vị trí cho chuỗi sau (xem `WebChain.expectBefore`).
    private func webNoteArrow(_ ch: Character?, text: String) {
        guard web != nil else { return }
        switch ch {
        case "\u{F702}":                                      // ←
            let chars = Array(text)
            webNextExpect = chars.count >= 2 ? chars[chars.count - 2] : nil
        case "\u{F703}":                                      // →
            webNextExpect = webSuffix.first
        default:
            break
        }
    }

    /// ⌫ ở ô web. Chuỗi tự theo dõi mọi ⌫ (trang xoá đúng ký tự trước con trỏ, theo thứ tự); lùi qua đầu chuỗi thì đọc ký tự
    /// trước đó từ bộ đệm — phím của chuỗi không đụng tới phần đó, bộ đệm cũ vẫn đúng. Chỉ dựng chuỗi mới từ bộ đệm khi chắc bộ
    /// đệm đã có mọi phím trước (lâu không gõ, hay bộ đệm cho thấy người dùng đã click lùi); không thì ⌫ đi thẳng, từ sau không
    /// gõ tiếp chữ trước con trỏ (mất dấu còn hơn sửa sai chỗ).
    /// `left`: phím ngay trước đã kết thúc một chuỗi (`webLeft`) — trang đã báo tác dụng của nó thì chỗ con trỏ là thật.
    private func webBackspace(_ client: TextClient, dropped: Bool, left: (pending: Set<Int>, final: Int, several: Bool)? = nil) -> Bool {
        webResumeArmed = false
        // Sổ các từ đã gõ mất đúng ký tự cuối, dù chuỗi còn theo dõi được hay không. Từ đang gõ dở không có trong sổ: nó bị bỏ giữa chừng thì
        // không còn biết trước con trỏ có gì.
        let letters = engine.displayed.count, whole = engine.isEmpty && !untracked && !dropped
        if whole ? !typedLine.backspace() : untracked || dropped { forgetLine() }
        defer { if letters > 1, engine.isEmpty { forgetLine() } }
        var tracked: String?
        defer {
            if let tracked, webDebt != nil {
                webBackKept = webDebt?.handBack(now: untracked ? "" : webShadow ?? engine.displayed, before: tracked) == true
                if !webBackKept {
                    log?("ô web: sau ⌫ đường gõ chính theo dõi \((webShadow ?? engine.displayed).debugDescription), không khớp sổ: bỏ sổ")
                    webDebt = nil
                }
            }
        }
        if webNeedsProof, !webCatchUp(client, settled: webSettled(client)), dropped || !webPayBack(client), !webPayBlind(client) {
            tracked = webDebtBackspace(dropped: dropped)
            webShadowAbandon()
        } else if webDebt != nil {
            tracked = webDebtBackspace(dropped: dropped)
        }
        if untracked {
            untracked = false
            engine.reset()
            web = nil
            return false
        }
        var current = webRested(client) && (dropped || !webStillBehind(client))
        if let chain = web, !current, !dropped, let sel = client.selectedRange(), sel.length == 0, sel.location > chain.start,
           let shown = webText(client, chain.start, sel.location - chain.start) {
            webAccept(shown)                             // (chữ sắp bị xoá mà trang đã báo rồi thì các trạng thái trước nó đều đã qua: `webSeenBefore`)
        }
        if let chain = web {
            if current || dropped {
                // Lâu không gõ (dựng lại từ bộ đệm), hay có click / phím tắt bộ gõ không thấy: bỏ cả từ đang gõ.
                engine.reset()
                web = nil
            } else if !webSilentField(client), let sel = client.selectedRange(), sel.length == 0, sel.location != chain.caret {
                let text = webHistory.last?.text ?? webBefore
                let m = sel.location - chain.start
                if m < 0 {
                    // Bộ đệm báo con trỏ trước cả đầu chuỗi: người dùng đã click về trước (trang chậm không báo vậy). Không dựng lại
                    // từ bộ đệm (có thể chưa có mọi phím): ⌫ đi thẳng.
                    log?("ô web: ⌫ — bộ đệm báo con trỏ \(sel.location) trước đầu chuỗi \(chain.start)")
                    engine.reset()
                    web = nil
                } else if !webCaretMayTrail, webShowsRest(client, sel.location, m: m, model: text),
                   !webStackedGuesses(client, sel.location, m: m, model: text) {
                    log?("ô web: ⌫ — bộ đệm cho thấy con trỏ đã được click về \(sel.location)")
                    engine.reset()
                    web = nil
                    // Trang đã có cả phần chuỗi sau con trỏ: không chậm — trừ khi phím trước cũng là ⌫ (đã áp vào chuỗi cũ sau
                    // click, bộ đệm có thể chưa có nó).
                    current = !webLastWasBackspace
                } else if !webCacheIsOlder(client, sel.location, chain: chain, model: text) {
                    // Bộ đệm cho thấy chữ không có trong chuỗi (⌫ trước đã áp vào chỗ cũ sau một click trang báo muộn…): bỏ chuỗi.
                    log?("ô web: ⌫ — bộ đệm khác chuỗi của bộ gõ, bỏ chuỗi")
                    // (Chữ đang có là đầu của chuỗi, cụt mất phần đuôi: ô đầy. Trừ các phím ⌫ ngay trước phím này, ô dài đúng bằng giới hạn của nó.)
                    if webGuessFree, webLastWasBackspace, m > 0, m < text.utf16.count, let shown = client.text(location: chain.start, length: m), text.hasPrefix(shown),
                       (client.text(location: sel.location, length: 1) ?? "").isEmpty { webFull = sel.location + webBackspaces }
                    engine.reset()
                    web = nil
                }
            }
        }
        if web == nil {
            engine.reset()
            webNextExpect = nil                          // ⌫ đi thẳng: không còn biết ký tự trước con trỏ
            if !current, let left, !left.several, let at = client.selectedRange()?.location, !left.pending.contains(at) { current = client.webHoldsText }
            // (Ở terminal vẽ trong trang, chữ trong bộ đệm chỉ là chữ trình duyệt đoán chồng lên nhau, không phải chữ đứng trước con trỏ: "nào rau", sang ứng dụng khác
            // rồi về, ⌫, 1 từng ra "nào áo".)
            guard current, !dropped, client.webHoldsText, webBacks != .empties, let sel = client.selectedRange(), sel.length == 0 else { return false }
            guard webRebuild(client, at: sel.location) else { return false }
        }
        guard engine.isEmpty else { return webBackspaceInWord(client) }
        if webBefore.isEmpty, !webExtendBack(client) {
            web = nil                                    // không đọc được chữ trước chuỗi: thôi theo dõi
            return false
        }
        guard let last = webBefore.last else { return false }   // đầu ô: ⌫ không xoá gì
        guard Self.webSimpleChar(last) else {
            // ⌫ của Blink xoá từng dấu tổ hợp / cả cụm emoji — khác ký tự của Swift: thôi theo dõi.
            web = nil
            return false
        }
        webBefore.removeLast()
        webPush(webBefore)
        web!.caret -= String(last).utf16.count
        webResumeArmed = !webAtWall(client)
        return false
    }
    /// Con trỏ đang ở `WebChain.wall`, hay vừa lùi qua nó (nó lùi theo): chữ trước con trỏ không chắc là gì, từ gõ tiếp là từ mới.
    private func webAtWall(_ client: TextClient, moved: Bool = false) -> Bool {
        guard let chain = web, let wall = chain.wall else { return false }
        guard webSilentField(client) else {
            web!.wall = nil                                 // ô đã hiện chữ: nó giữ đúng chữ của chuỗi
            return false
        }
        guard moved || chain.caret <= wall else { return false }
        web!.wall = chain.caret
        return true
    }

    /// ← / → trong chữ vừa gõ: bộ gõ biết chữ ấy nên biết con trỏ dời qua ký tự nào, và từ đứng trước chỗ mới của nó được gõ tiếp như sau ⌫ — không
    /// phải đợi trang báo (máy lag: IME Lab lẫn bộ mô phỏng, trang báo chậm 150 ms thì phím dấu bấm ngay sau ← ra thô), và ở terminal vẽ trong
    /// trang thì chẳng bao giờ đọc được. Trang báo con trỏ ở chỗ khác thì theo nó, như mọi chuỗi. false: không tính được (chuỗi đã lùi hết, ký tự
    /// ghép, còn chữ nguyên văn chờ sửa, đang bôi đen…): như một phím không biết tác dụng, từ đứng trước con trỏ đọc lại từ ô (`webAdopt`).
    private var webMovedHere = false
    private func webMoveInside(_ client: TextClient, left: Bool) -> Bool {
        guard let chain = web, webShadow == nil, webPending == nil, webOwedValid == nil, !untracked, !client.webCacheUnsettled else { return false }
        let unknown = webSilentField(client) || (!webGuessFree && !client.webHoldsText)        // chưa biết ô giữ chữ hay là terminal
        if !unknown {
            let mark = turn
            guard chain.proven || chain.trusted, client.selectedRange()?.length == 0 else { return false }
            switch webRead(client, word: engine.displayed) {
            case .current: break
            case .lag: if webRested(client) { return false }
            case .moved, .foreign: return false
            }
            guard turn == mark else { return false }
        }
        let shown = webBefore + engine.displayed
        // Gecko, → ở cuối dòng của một ô trống từ lúc được gắn mà chưa hiện chữ nào: terminal, hay ô giữ chữ của một trang đang đứng hình. Ô ấy chỉ có đúng chữ vừa gõ nên
        // phím này không đổi gì cả: từ hết ở đây, còn chỗ của chuỗi vẫn là thật. (Bỏ chuỗi rồi đọc lại con trỏ thì ở terminal Gecko trả lời mãi một con số cũ, chỗ ấy không
        // bao giờ đáng tin, và trang vẽ chậm thì từ sau nằm nguyên "cu5": fx.sh thật trên Firefox, IME Lab 51565730967.)
        if unknown, webGuessFree, !left, !shown.isEmpty, chain.right.isEmpty, webSuffix.isEmpty, chain.fromTop, chain.proven || chain.trusted, webGapSerial == nil {
            if !engine.isEmpty {
                if let keys = engine.typedKeys {
                    let trial = Engine(options: engine.options)
                    guard trial.resume(keys: keys, shown: engine.displayed) else { return false }
                    if case .replace = trial.finishWord().action { return false }
                }
                engine.reset()
            }
            webBefore = shown
            anchor = chain.caret
            web!.wall = chain.caret
            webPush(webBefore)
            webLine = nil
            webResumeArmed = false
            forgetLine()
            return true
        }
        // (→ ra khỏi chữ vừa gõ, ở ô giữ chữ: ký tự kế tiếp là chữ có sẵn sau con trỏ — không có thì con trỏ đứng yên ở cuối ô.)
        let ahead = chain.right.first ?? (unknown ? nil : webSuffix.first)
        let atEnd = !left && ahead == nil && !unknown && !shown.isEmpty
        guard let next = left || atEnd ? shown.last : ahead, Self.webSimpleChar(next) else { return false }
        if !engine.isEmpty {
            // (Từ hết ở đây mà phải trả về phím thô — từ tiếng Anh: để đường thường làm.)
            let keys = engine.typedKeys, options = engine.options
            if let keys {
                let trial = Engine(options: options)
                guard trial.resume(keys: keys, shown: engine.displayed) else { return false }
                if case .replace = trial.finishWord().action { return false }
            }
            typedLine.append(word: engine.displayed, keys: keys, options: options)
            engine.reset()
        }
        if atEnd {
            webBefore = shown
            anchor = chain.caret
            let placed = webPlaceStates == webStateCount
            webPush(webBefore)
            if placed { webPlaceStates = webStateCount }        // (con trỏ không đi đâu: chỗ đã thấy vẫn là của nó)
            webLine = nil
            webResumeArmed = true
            webMovedHere = true
            return true
        }
        // (Trước `WebChain.wall` thì sổ các từ đã bỏ, chuỗi vẫn biết từng ký tự.)
        let beforeWall = chain.wall.map { chain.caret <= $0 } ?? false
        if !typedLine.move(left: left), !beforeWall, chain.right.isEmpty == false || left { return false }
        webBefore = left ? String(shown.dropLast()) : shown + String(next)
        web!.right = left ? String(next) + chain.right : String(chain.right.dropFirst())
        web!.caret = chain.caret + (left ? -1 : 1) * String(next).utf16.count
        anchor = web!.caret
        webSuffix = left ? String((String(next) + webSuffix).prefix(24)) : String(webSuffix.dropFirst())
        webPush(webBefore)
        webLine = nil
        webResumeArmed = !webAtWall(client, moved: beforeWall)          // (→ đi lại qua phần không chắc: vẫn không chắc)
        webMovedHere = true
        if unknown, !webGuessFree { webBarrierSoon(client) }         // Chromium: phím dấu kế tiếp phải biết ô có phải terminal không
        return true
    }

    /// Dựng chuỗi từ bộ đệm (đã chắc là mới) với chữ trước con trỏ `location`. Cửa sổ không bắt đầu ở đầu ô thì bỏ ký tự đầu (có
    /// thể bị cắt giữa một cặp UTF-16 / một cụm).
    private func webRebuild(_ client: TextClient, at location: Int) -> Bool {
        let len = min(location, Self.webWindow)
        guard let text = len == 0 ? "" : client.text(location: location - len, length: len), text.utf16.count == len else {
            return false
        }
        var before = text
        if len < location, let first = before.first { before.removeFirst(); _ = first }
        web = WebChain(caret: location, start: location - before.utf16.count, proven: false)
        anchor = location
        webBefore = before
        webSetHistory(before)
        webNoteSuffix(client, at: location)
        return true
    }

    /// Ký tự ⌫ của Blink xoá đúng một lần như Swift: một mã Unicode trong BMP, không phải dấu tổ hợp / ký tự nối / chọn biến thể.
    private static func webSimpleChar(_ ch: Character) -> Bool {
        let scalars = Array(ch.unicodeScalars)
        guard scalars.count == 1, let u = scalars.first, u.value < 0x10000, u.value != 0xFFFD else { return false }
        let cat = u.properties.generalCategory
        return cat != .nonspacingMark && cat != .spacingMark && cat != .enclosingMark && cat != .format
            && cat != .surrogate && !(0xFE00...0xFE0F).contains(u.value)
    }

    /// Lùi đầu chuỗi (đọc từ bộ đệm) cho ⌫ sắp xoá vào phần trước chuỗi: thêm ký tự ngay trước đầu chuỗi, cùng cả từ đứng trước nó
    /// và một ký tự ngăn cách trước từ đó (gõ tiếp từ đó sau ⌫ thấy trọn từ). Phím của chuỗi không đụng phần này — bộ đệm cũ vẫn
    /// đúng. Mọi trạng thái trong lịch sử thêm phần đó ở đầu. false nếu không đọc được / gặp ký tự ⌫ của Blink xoá khác Swift.
    /// Ở đầu ô thì không cần gì.
    private func webExtendBack(_ client: TextClient) -> Bool {
        guard var chain = web else { return false }
        guard chain.start > 0 else { return true }
        let len = min(chain.start, 32)
        guard let t = client.text(location: chain.start - len, length: len), t.utf16.count == len else { return false }
        var chars = Array(t)
        if len < chain.start, !chars.isEmpty { chars.removeFirst() }    // ký tự đầu cửa sổ có thể bị cắt
        guard let ch = chars.popLast(), Self.webSimpleChar(ch) else { return false }
        var add = [ch]
        let word = chars.reversed().prefix(while: { $0.isLetter && Self.webSimpleChar($0) })
        if !word.isEmpty, word.count < chars.count, let sep = chars.dropLast(word.count).last, !sep.isLetter, Self.webSimpleChar(sep) {
            add = [sep] + word.reversed() + add
        } else if !word.isEmpty, word.count == chars.count, len == chain.start {
            add = word.reversed() + add                       // từ bắt đầu ở đầu ô
        }
        let c = String(add)
        chain.start -= c.utf16.count
        chain.trimmed = max(0, chain.trimmed - c.utf16.count)
        chain.reread = true
        web = chain
        webBefore = c + webBefore
        for i in webHistory.indices { webHistory[i].text = c + webHistory[i].text }
        return true
    }

    /// Ô ra sao sau một phím ⌫ giữa chữ vừa gõ, từ lúc được gắn hay từ cú bấm chuột gần nhất. `keeps`: nó xoá ký tự cuối rồi báo lại, như mọi ô thường. `empties`: trang tự xử lý phím ấy rồi làm trống ô nhập
    /// ẩn (CodeMirror 5: HackMD, HedgeDoc, W3Schools — ô ấy chỉ giữ những gì gõ từ lần cuối con trỏ dời). Chữ gõ trước ⌫ không còn với tới được: thay theo vị trí ở đó là chèn thừa ("đảng ẳ", "d9a3đả8ng").
    private enum WebBacks { case unknown, keeps, empties }
    private var webBacks = WebBacks.unknown {
        didSet { if webBacks == .empties { webOwnsBack = true } else if webBacks == .keeps { webOwnsBack = false } }
    }
    /// Từ lúc gắn, trang đã có lần cho thấy nó thuộc loại `empties`. Cú bấm chuột làm quên `webBacks` (có thể đã sang ô khác), điều này thì không: ở ô nào bộ gõ tự làm ⌫ cũng ra đúng chữ
    /// (`webOwnBackspace`), còn để trang làm thì từ ấy hết sửa được.
    private var webOwnsBack = false
    /// ⌫ vừa rồi chưa được xem: phím thứ mấy, chữ của chuỗi trước và sau nó.
    /// `seen` (mũi tên): con trỏ trong bộ đệm lúc phím ấy được bấm. Ô thường thì nó phải đổi khác đi; đứng yên mà tình cờ đúng chỗ (← rồi →) thì trang chưa nói gì cả.
    /// `rested`: từ lúc tay nghỉ (hay chuột được đụng tới) tới phím ấy chưa chữ nào được gõ, hay tay nghỉ ngay sau nó — đủ để đã bấm nút gửi, và trang tự xoá ô thì trông y như thế.
    private var webBackAsk: (key: Int, before: String, after: String, seen: Int?, rested: Bool)?
    private var webSinceRest = false
    /// Phím ấy có đủ để kết luận trang thuộc loại `empties` không: chỉ ⌫ gõ liền tay. Mũi tên thì không bao giờ: gửi tin bằng ⏎ rồi trang tự xoá ô cũng trông y như vậy.
    /// (… trừ khi ô đã cho thấy nó là ô khuất của một trình soạn tự vẽ chữ: `webBackCovered`.)
    private func webBackTeaches(_ ask: (key: Int, before: String, after: String, seen: Int?, rested: Bool)) -> Bool { webBackCovered || (ask.seen == nil && !ask.rested) }
    private var webBackCovered = false

    /// Vừa để ⌫ đi thẳng tới trang (`webBackspace`): chưa từng thấy ô này ra sao sau phím ấy thì xem.
    private func webBackSent(_ client: TextClient, key: Int) {
        webBackAsk = nil
        guard webBacks != .keeps, !webTerminal, let chain = web, webPending == nil, webHistory.count >= 2, let after = webHistory.last?.text, !after.isEmpty, client.webHoldsText else { return }
        let before = webHistory[webHistory.count - 2].text
        guard before.dropLast() == after, chain.caret == chain.start + after.utf16.count else { return }
        // (Gecko: lúc này trang phải đã báo đủ chữ trước ⌫. Chưa thì lát nữa thấy ô trống cũng chỉ là nó còn chậm.)
        if webGuessFree, webBacks == .unknown, webText(client, chain.start, before.utf16.count) != before { return }
        if webBacks == .empties {
            webBackEmptied(client)
            return
        }
        (webBackAsk, webBackCovered) = ((key, before, after, nil, webSinceRest), client.webIsCovered)
        func look(_ delays: [Double]) {
            for delay in delays {
                client.schedule(after: delay) { [weak self, weak client] in
                    guard let self, let client, self.webBackAsk?.key == key, self.webKeyCount == key else { return }
                    self.webBackLook(client)
                }
            }
        }
        look([0.006, 0.014, 0.03, 0.06])
    }

    /// Trong ô có nhiều chữ hơn số phím bấm từ sau phím `key`: chắc chắn có chữ gõ từ TRƯỚC phím ấy, vậy trang đã không làm trống ô.
    private func webBackHolds(_ model: String, since key: Int) -> Bool { model.utf16.count > webKeyCount - key }

    /// Trang đã trả lời sau mọi phím, và lần báo cuối của nó đã tới nơi: thứ đang thấy là thật. Chưa hỏi sau phím này thì hỏi (ngoài phím), lát nữa xem lại. Ô không hỏi được thì đành tin thứ đang thấy.
    /// (Gecko chỉ nói những gì trang đã báo.)
    private func webBackSure(_ client: TextClient) -> Bool {
        if webGuessFree || !webSettles { return true }
        if webAnsweredFully(client), let heard = webHeard, client.currentTime() - heard.at >= Self.webSettleRead - 0.0005 { return true }
        guard !webInKey, webBackAsked != webKeyCount, client.currentTime() >= webSettleRetryAt else { return false }
        webBackAsked = webKeyCount
        let key = webKeyCount, t0 = client.currentTime(), heard = client.settleFully(anew: true), t1 = client.currentTime()
        if !heard, t1 - t0 > Self.webHang { webSettleRetryAt = t1 + Self.webHangPause }
        guard webKeyCount == key else { return false }                 // (một phím chen vào giữa câu hỏi: câu trả lời không nói về nó)
        webNoteHeard(client, heard)
        client.schedule(after: Self.webSettleRead) { [weak self, weak client] in
            guard let self, let client, self.webKeyCount == key else { return }
            if self.webBackEdit != nil { self.webBackEditLook(client) } else if self.webBackAsk != nil { self.webBackLook(client) }
        }
        return false
    }
    private var webBackAsked = -1

    private func webBackLook(_ client: TextClient) {
        guard webBackAsk != nil, let chain = web, webPending == nil, let model = webHistory.last?.text, !model.isEmpty, !client.webCacheUnsettled else { return }
        let mark = turn
        guard let sel = client.selectedRange(), sel.length == 0, turn == mark else { return }
        let n = model.utf16.count
        if sel.location == chain.start + n, webText(client, chain.start, n) == model {
            // (Mũi tên mà con trỏ đứng yên thì trang chưa nói gì. Mọi chữ thấy được đều có thể gõ từ SAU phím ấy — nghỉ tay, trang tự xoá ô, chuỗi bắt đầu lại — cũng vậy: ô nào chẳng giữ chữ vừa gõ.)
            guard let ask = webBackAsk, ask.seen != sel.location, webBackHolds(model, since: ask.key) else { return }
            // (Xoá một chữ là về đúng một trạng thái đã có trước khi gõ chữ ấy: ở trang chậm, thứ đang thấy có khi là lần báo CŨ — "tiếnk"⌫ thấy "tiến" của lúc chưa gõ "k".)
            guard turn == mark, webBackSure(client) else { return }
            (webBacks, webBackAsk) = (.keeps, nil)
            return
        }
        // (Gecko chỉ nói những gì trang đã báo. Chromium thì không báo những gì trang tự sửa bằng script: im lặng sau ⌫ chưa nói lên gì — trình soạn tự quản như CKEditor 5 vẫn còn đủ chữ —, phím kế tiếp mới cho biết:
        // `webBackEditLook`, hay chuỗi phải bắt đầu lại từ các chữ gõ sau ⌫, `webBackRestarted`.)
        // Nhưng nó vừa báo là ô chỉ có đúng các chữ gõ SAU phím ấy, từ đầu ô, không cú bấm chuột nào xen giữa: những chữ trước đã bị chính phím ấy cuốn đi.
        if !webGuessFree, let ask = webBackAsk, !ask.after.isEmpty, chain.start == 0, !webTouched, model.hasPrefix(ask.after) {
            let typed = String(model.dropFirst(ask.after.count)), k = typed.utf16.count
            if k > 0, sel.location == k, client.text(location: 0, length: k) == typed, client.text(location: k, length: 1).map({ $0.isEmpty || $0 == "\n" }) ?? true, turn == mark {
                (webBacks, webBackAsk) = (webBackTeaches(ask) ? .empties : .unknown, nil)
                trace?("ô web: trang tự xử lý phím vừa rồi và làm trống ô nhập ẩn: trong ô chỉ còn \(typed.debugDescription)")
            }
        }
        guard webGuessFree, chain.start == 0, sel.location == 0, (client.text(location: 0, length: 1) ?? "").isEmpty, turn == mark else { return }
        webBacks = .empties
        log?("ô web: trang tự xử lý ⌫ rồi làm trống ô nhập — chữ gõ trước nó không còn trong ô")
        trace?("ô web: trang tự xử lý ⌫ và làm trống ô nhập ẩn: từ sau nó là từ mới")
        webBackEmptied(client)
    }
    /// Trang tự xử lý ⌫ rồi làm trống ô nhập ẩn của nó (`WebBacks.empties`: CodeMirror 5 — HackMD, HedgeDoc, CodePen, phpMyAdmin): để nó làm vậy thì các chữ đứng trước con trỏ không còn trong ô,
    /// không sửa dấu được nữa. Nó chỉ nhìn vào những gì đổi trong ô, nên bộ gõ tự bỏ chữ cuối ngay trong ô, và phím ⌫ thì trang không thấy. Còn đúng một chữ thì để trang làm: ô nào cũng trống.
    /// … và cả lúc chưa từng thấy ô ra sao sau ⌫, nếu ô là ô khuất của một trình soạn tự vẽ chữ (`TextClient.webIsCovered`): ở CodeMirror 5 thì ⌫ ĐẦU TIÊN mà để trang làm là từ ấy hết sửa được ("tuye65t", ⌫ ⌫, 3 ra "tuy3" ở CodePen,
    /// W3Schools, HackMD — gõ thật 02/01/2027). Ô khuất ấy cũng có thể là của Monaco, nên lúc chưa biết thì không được soạn: Monaco gõ mọi phần soạn vào con trỏ của nó, không hay là trình duyệt đã chọn sẵn một vùng ("tiếng" ⌫ ra "tiếngn" — IME Lab,
    /// 02/01/2027). Thay thường thì trình soạn nào cũng hiểu: bỏ ký tự ấy cùng hai chữ trước nó, rồi đưa lại hai chữ ấy — chuỗi hai chữ thì trình duyệt báo cho trang là phím của bộ gõ, trang không tự xoá thêm. Ngắn hơn thế thì để trang làm như mọi ô.
    private func webOwnBackspace(_ client: TextClient) -> Bool {
        let known = webBacks == .empties || (webBacks == .unknown && webOwnsBack)
        guard known || (webBacks == .unknown && client.webIsCovered), client.hidesBackspace(), let chain = web, chain.start == 0, chain.right.isEmpty, webShadow == nil, webPending == nil, webOwedValid == nil, !untracked else { return false }
        let old = webBefore + engine.displayed, mark = turn
        // (Trang chậm chưa báo mấy phím vừa rồi thì đành để nó tự xoá: trong một phím trình duyệt không nhận thêm lần báo nào — hỏi rồi chờ 118 ms, ô vẫn y như trước, đo ở Helium 31/12/2026.)
        guard let last = old.last, Self.webSimpleChar(last), old.count > (known ? 1 : 2), let sel = client.selectedRange(), sel.length == 0, sel.location == chain.caret, webText(client, 0, chain.caret) == old, turn == mark else { return false }
        // (Hai chữ đưa lại phải là hai đơn vị, và là chữ: đầu dòng, sau dấu ngoặc thì trình soạn có cách xoá riêng của nó.)
        let simple = old.suffix(4).allSatisfy({ String($0).utf16.count == 1 && ($0.isLetter || $0.isNumber || $0 == " ") }) && (last != " " || old.dropLast().last.map { $0.isLetter || $0.isNumber } == true)
        if !known {
            guard simple, (client.text(location: chain.caret, length: 1) ?? "").isEmpty, turn == mark else { return false }
            // (Từ đang hiện đúng các phím đã gõ, "wxin", bỏ chữ cuối có khi thành chữ có dấu, ngắn đi hẳn: "ữi".)
            let word = engine.isEmpty ? "" : engine.typedKeys.map { retyped(String($0.dropLast())) } ?? String(engine.displayed.dropLast())
            guard (engine.isEmpty ? webBefore.count - 1 : webBefore.count) + word.count >= 2 else {
                // … mà chỉ còn đúng chữ ấy thì phải để trang xoá, và từ đó ô trống trơn, không sửa lại được nữa: "expr" ⌫ ⌫ mà ra "ẽ" thì "press" gõ tiếp thành "ẽpress". Để nguyên các phím đã gõ, thôi theo dõi từ này.
                if !engine.isEmpty, !engine.displayed.hasPrefix(word) {
                    engine.reset()
                    web = nil
                }
                return false
            }
            // (Nghỉ tay rồi mới ⌫ thì từ ấy đọc lại từ ô, như ở mọi ô khác: `webBackspace`.)
            if webRested(client) {
                engine.reset()
                web = nil
                webNextExpect = nil
                guard webRebuild(client, at: sel.location), turn == mark, web?.start == 0, webBefore == old else { return false }
            }
        }
        if engine.isEmpty {
            if !typedLine.backspace() { forgetLine() }
            webBefore.removeLast()
            webResumeArmed = true
        } else {
            _ = engine.backspace()
            if engine.isEmpty { webResumeArmed = true }
        }
        let new = webBefore + engine.displayed
        let a = Array(old.utf16), b = Array(new.utf16)
        guard known || b.count >= 2 else {
            // (Không lường được: thôi theo dõi từ này, trang tự xoá.)
            engine.reset()
            web = nil
            return false
        }
        // Ba chữ trở lên thì loại nào cũng đi trọn trong một phím, không cần tới phần soạn nào. (Gecko: soạn rồi chốt ngay trong phím là đủ.)
        let whole = !known || (simple && b.count >= 3 && !webGuessFree)
        let same = max(0, min(zip(a, b).prefix { $0 == $1 }.count, b.count - (whole ? 3 : 1)))
        anchor = webBefore.utf16.count
        if !known, b.count == 2 {
            // (Chỉ còn đúng hai chữ: phải để lại một chữ cho lần thay — chuỗi rỗng thì InputMethodKit không chuyển đi —, nên chữ đầu đứng hai lần tới hết phím này.)
            client.replaceText(location: 0, length: a.count, with: String(decoding: b[..<1], as: UTF16.self))
            client.insertText(new)
            webNoteInsert(new)
            webTwice = String(decoding: b[..<1], as: UTF16.self)
            for passing in [String(decoding: b[..<1], as: UTF16.self), String(decoding: b[..<1], as: UTF16.self) + new] { webPush(passing); webHistory[webHistory.count - 1].passing = true }
            client.schedule(after: 0) { [weak self, weak client] in if let self, let client { self.webOnce(client) } }
        } else if !whole {
            client.replaceHidingKey(location: same, length: a.count - same, with: String(decoding: b[same...], as: UTF16.self))
        } else {
            client.replaceText(location: same, length: a.count - same, with: String(decoding: b[same..<(b.count - 2)], as: UTF16.self))
            let tail = String(decoding: b[(b.count - 2)...], as: UTF16.self)
            client.insertText(tail)
            webNoteInsert(tail)
            // (Trang khựng đúng lúc này thì trình duyệt chỉ kịp biết chặng giữa: nó cũng là một trạng thái của chuỗi, không phải chữ lạ. "tra3" ⌫ rồi "a1" ở Monaco từng ra "táa" — người rà, 02/01/2027.)
            webPush(String(decoding: b[..<(b.count - 2)], as: UTF16.self))
            webHistory[webHistory.count - 1].passing = true
            if !known, b.count - 2 > same {
                webBackCheck = (webKeyCount, same, String(decoding: b[same..<(b.count - 2)], as: UTF16.self), tail)
                for delay in [0.018, 0.045, 0.09] { client.schedule(after: delay) { [weak self, weak client] in if let self, let client { self.webBackChecked(client) } } }
            }
        }
        webPush(new)
        web?.caret = b.count
        webWordEdited = true
        webLastWasBackspace = true
        return true
    }
    /// `webOwnBackspace`, ở một ô khuất chưa biết là loại nào: trang chặn lần thay thứ nhất (trang luyện gõ không cho từ dài quá) thì vùng vừa chọn bị chính hai chữ đưa lại đè lên, mất các chữ ở giữa: "nhỏn" ⌫ ra "hỏ". Thấy đúng như vậy thì đặt lại,
    /// và ở ô ấy từ nay để trang tự xoá.
    private var webBackCheck: (key: Int, at: Int, middle: String, tail: String)?
    private func webBackChecked(_ client: TextClient) {
        guard let c = webBackCheck else { return }
        let mark = turn, n = c.at + c.tail.utf16.count
        guard webKeyCount - c.key <= 1, let chain = web, chain.start == 0, webShadow == nil, webPending == nil, let model = webHistory.last?.text else { webBackCheck = nil; return }
        guard let sel = client.selectedRange(), turn == mark, sel.length == 0 else { return }
        if sel.location == model.utf16.count { webBackCheck = nil; return }
        guard webKeyCount == c.key, sel.location == n, client.text(location: c.at, length: c.tail.utf16.count) == c.tail, (client.text(location: n, length: 1) ?? "").isEmpty, turn == mark,
              c.at == 0 || client.text(location: 0, length: c.at).map({ model.hasPrefix($0) }) == true, turn == mark else { return }
        webBackCheck = nil
        log?("ô web: trang chặn cách xoá của bộ gõ — đặt lại \((c.middle + c.tail).debugDescription), từ nay để trang tự xoá")
        trace?("ô web: trang chặn cách xoá của bộ gõ — đặt lại, để trang tự xoá")
        client.webNotCovered()
        client.replaceText(location: c.at, length: c.tail.utf16.count, with: c.middle + c.tail)
    }
    /// `webOwnBackspace`: chữ đầu ô còn đứng hai lần; bỏ một ngay sau phím ấy, hay đầu phím kế tiếp nếu nó tới trước.
    private var webTwice: String?
    private func webOnce(_ client: TextClient) {
        guard let first = webTwice else { return }
        webTwice = nil
        client.replaceText(location: 0, length: 2, with: first)
    }
    /// Hỏi `webAskCover` trong khoảng nghỉ sau một chữ, khi ô chỉ có đúng các chữ vừa gõ: ô thường trả lời xong ngay câu đầu (ở chữ thứ hai), ô khuất thì cần hai câu.
    private func webCoverSoon(_ client: TextClient) {
        guard !webGuessFree, webBacks == .unknown, !webOwnsBack, !webTerminal, webPending == nil, webShadow == nil, let chain = web, chain.start == 0, chain.caret >= 2, chain.right.isEmpty else { return }
        let key = webKeyCount
        // (Trang bận hơn chục mili giây mỗi phím thì lần đầu nó còn chưa báo chữ ấy.)
        for delay in [0.012, 0.03, 0.055] { client.schedule(after: delay) { [weak self, weak client] in
            guard let self, let client, self.webKeyCount == key, self.webCoverAsked != key, client.webCoverOpen, self.webPending == nil, self.webShadow == nil, client.currentTime() >= self.webSettleRetryAt,
                  let chain = self.web, chain.start == 0, let model = self.webHistory.last?.text, let sel = client.selectedRange(), sel.length == 0, sel.location == model.utf16.count, sel.location >= 2, self.webKeyCount == key,
                  client.text(location: 0, length: sel.location) == model, (client.text(location: sel.location, length: 1) ?? "").isEmpty, self.webKeyCount == key else { return }
            self.webCoverAsked = key
            client.webAskCover(caret: sel.location)
        } }
    }
    private var webCoverAsked = -1
    /// Phím ngay trước là dấu cách.
    private var webAfterSpace = false
    /// Không cú bấm chuột nào, mà sau ⌫ trước con trỏ chỉ còn các chữ gõ sau nó: trang đã làm trống ô ở chính phím ấy.
    /// (Sau mũi tên thì không: gửi tin bằng ⏎ rồi trang tự xoá ô cũng trông y như vậy. Nhầm CKEditor 5 — Teams — là loại trang ấy thì bộ gõ tự làm ⌫ ở đó, và phần soạn của nó có lúc không thay được chữ cũ: "tieesnk" ⌫ ra
    /// "tieesnkến" — IME Lab 52601618597.)
    /// `found`: số đơn vị chữ thấy ngay trước con trỏ ở `location`. Chúng phải bắt đầu từ đầu ô, và không nhiều hơn số phím bấm từ sau ⌫ ấy: thấy cả chữ gõ TRƯỚC nó thì ô chẳng hề bị làm trống. ("xin ", ⌫, nghỉ một giây, "?" ở
    /// CKEditor 5: trình soạn tự bỏ dấu cách mà trình duyệt không được báo, nên chuỗi phải dựng lại — người rà độc lập, 30/12/2026.)
    private func webBackRestarted(found: Int, at location: Int) {
        guard let ask = webBackAsk else { return }
        webBackAsk = nil
        guard location == found, found <= webKeyCount - ask.key, webBackTeaches(ask) else { return }
        webBacks = .empties
        trace?("ô web: trang tự xử lý ⌫ và làm trống ô nhập ẩn")
    }
    /// Chromium: lần sửa đầu tiên sau một ⌫ mà trang chưa báo gì. Cứ sửa — trong trình soạn tự quản chữ vẫn còn đủ —, rồi xem ô: chỉ có đúng chữ vừa đặt vào, thiếu hẳn phần đứng trước nó, thì trang đã làm trống ô từ
    /// lúc ⌫. Con trỏ khi ấy còn đứng TRƯỚC chữ ấy, cả câu gõ sau sẽ nằm trước nó ("đảng ẳ"): trả phím ấy về, ngay tại chỗ.
    /// (Từ hai chữ đứng trước trở lên thì chỗ sửa rơi hẳn ra ngoài ô trống, trang bỏ cả lần sửa: ở một ô vẫn báo lại mọi lần sửa mà nay trang đã trả lời xong vẫn không thấy gì đổi thì là vậy, phím ấy phải được đưa ra.)
    private var webBackEdit: (since: Int, made: Double, start: Int, insert: String, typed: Character, seen: (at: Int, text: String?), asked: Bool)?
    private func webBackEdited(_ client: TextClient, old: String, new: String, typed: Character) {
        let a = Array(old.utf16), b = Array(new.utf16), common = zip(a, b).prefix { $0 == $1 }.count
        guard let ask = webBackAsk, webBacks == .unknown, !webGuessFree, a.count > common, b.count > common, anchor + common > 0 else { return }
        let at = client.selectedRange()?.location ?? -1
        webBackEdit = (ask.key, client.currentTime(), anchor + common, String(decoding: b[common...], as: UTF16.self), typed, (at, at > 0 ? client.text(location: 0, length: min(at, 64)) : ""), false)
        let key = webKeyCount
        for delay in [0.006, 0.012, 0.02, 0.034, 0.06, 0.12] {
            client.schedule(after: delay) { [weak self, weak client] in
                guard let self, let client, self.webBackEdit != nil, self.webKeyCount == key else { return }
                self.webBackEditLook(client)
            }
        }
    }
    private func webBackEditLook(_ client: TextClient) {
        // (Trang treo hơn một giây: từ đó tới giờ có khi đã là một tin khác.)
        if let e = webBackEdit, client.currentTime() - e.made > 1 { webBackEdit = nil }
        guard let e = webBackEdit, let chain = web, webPending == nil, webShadow == nil, let model = webHistory.last?.text else { return }
        let mark = turn, n = e.insert.utf16.count
        guard let sel = client.selectedRange(), sel.length == 0, turn == mark else { return }
        if webText(client, chain.start, model.utf16.count) == model, turn == mark {
            guard webBackSure(client) else { return }
            // (Từ ấy bắt đầu lại từ sau phím kia — trang tự xoá ô, "a1" gõ ngay sau "đẳng" —: lần sửa đã vào, mà không nói gì về phím kia. CodeMirror 5 từng bị coi là ô thường ở đây, và từ đó mọi dấu sau ⌫ mất hẳn.)
            if webBackHolds(model, since: e.since) { (webBacks, webBackAsk) = (.keeps, nil) }
            webBackEdit = nil
            return
        }
        // (Trang chậm thì ô còn đang cho thấy các trạng thái CŨ của nó, có khi giống hệt: "đ" của từ trước. Trang phải trả lời xong mọi phím đã.)
        guard e.asked else {
            guard !webInKey else { return }
            webBackEdit?.asked = true
            if client.currentTime() >= webSettleRetryAt { webNoteHeard(client, client.settleFully(anew: true)) }
            return
        }
        guard webAnsweredFully(client), turn == mark, webHeard.map({ client.currentTime() - $0.at >= Self.webSettleRead - 0.0005 }) ?? true else { return }
        // (Trang trả lời ngay mà tới khung hình sau trình duyệt mới được báo về lần sửa — 16 ms, có trang 33 ms: chưa thấy nó thì chưa nói lên gì. "đi", ← →, "a1" từng ra "đi á1": người rà độc lập, 31/12/2026.)
        if webEchoed == true, !webMuteSeen, client.currentTime() - e.made >= 0.055, sel.location == e.seen.at, sel.location == 0 || client.text(location: 0, length: min(sel.location, 64)) == e.seen.text, turn == mark {
            guard !webInKey else { return }
            log?("ô web: trang đã làm trống ô nhập từ lúc ⌫, nó bỏ lần sửa vừa rồi — đưa phím \(String(e.typed).debugDescription) ra")
            trace?("ô web: trang tự xử lý ⌫ và làm trống ô nhập ẩn: đưa phím vừa rồi ra")
            if webBackAsk.map(webBackTeaches) ?? true { webBacks = .empties }
            webBackEmptied(client)
            webBeginWord(client, e.typed, at: 0, sure: false)
            return
        }
        guard chain.start == 0, sel.location <= n, client.text(location: 0, length: n) == e.insert, client.text(location: n, length: 1).map({ $0.isEmpty || $0 == "\n" }) ?? true, turn == mark else { return }
        (webBacks, webBackAsk, webBackEdit) = (webBackAsk.map(webBackTeaches) ?? true ? .empties : .unknown, nil, nil)
        log?("ô web: trang đã làm trống ô nhập từ lúc ⌫, lần sửa vừa rồi rơi vào ô trống — trả phím \(String(e.typed).debugDescription) về")
        trace?("ô web: trang tự xử lý ⌫ và làm trống ô nhập ẩn: trả phím vừa rồi về")
        client.insertText(String(e.typed))
        webChainTyped(client, keys: String(e.typed), over: String(e.typed) + e.insert, at: 0)
    }
    private func webBackEmptied(_ client: TextClient) {
        (webBackAsk, webBackEdit) = (nil, nil)
        webShadowAbandon()
        webDebt = nil
        webStartOver()
        (webTyped, webTypedWhole) = ("", true)
        webUnknownAt = client.currentTime()             // (Chromium: chữ trong bộ đệm từ giờ là chữ cũ)
    }

    /// Từ tạm nằm lệch dấu vì ⌫ vừa đi thẳng (`webShadow` do chính `webBackspaceInWord` đặt): chuỗi bắt đầu ở đâu, từ ấy lúc đó trên trang.
    private var webBackRaw: (start: Int, page: String)?
    /// … mà một ⌫ nữa tới trước khi trang kịp báo: gửi lần sửa ấy ngay trước nó. ("Ãin" lùi hai lần liền tay: dấu đang nằm ở chữ vừa bị xoá, bỏ không sửa nữa thì còn "A" trơ.)
    /// Không làm vậy ở ⏎: Gecko phát keydown của ⏎ cho trang trước rồi mới đưa chữ vào, và phát thêm một keydown nữa sau đó (đo ở Zen, 29/12/2026) — ô chat gửi đi chữ còn thô rồi gửi thêm phần sửa.
    private func webPayBack(_ client: TextClient) -> Bool {
        guard webGuessFree, webInKey, let raw = webBackRaw, let page = webShadow, page.hasPrefix(raw.page), web?.start == raw.start, webOwedValid == nil, webPending == nil, webBacks != .empties,
              !client.webCacheUnsettled else { return false }
        log?("ô web: chưa kịp thấy \(page.debugDescription) sau ⌫ — sửa thành \(engine.displayed.debugDescription) trước phím này")
        (webBackRaw, webShadow) = (nil, nil)
        webSerial &+= 1
        web?.proven = true
        applyWebEdit(old: page, new: engine.displayed, client)
        return true
    }
    /// Bộ đệm đã cho thấy trọn chuỗi `text`, con trỏ ngay sau nó.
    private func webCaughtUp(_ client: TextClient, _ text: String) -> Bool {
        guard let chain = web, let sel = client.selectedRange(), sel.length == 0, sel.location == chain.start + text.utf16.count else { return false }
        return webText(client, chain.start, text.utf16.count) == text
    }
    /// ⌫ khi đang có từ.
    private func webBackspaceInWord(_ client: TextClient) -> Bool {
        let old = engine.displayed, typed = engine.typedKeys
        guard case let .replace(_, new) = engine.backspace(), let last = old.last else {
            // Ứng dụng tự xoá ký tự cuối.
            webRecord()
            if engine.isEmpty { webResumeArmed = true }
            return false
        }
        if client.webAmbiguous, let typed, typed == old, typed.count > 1 {
            // Chưa biết ô là gì (ô nhập ẩn của terminal VS Code trông như ô thường): thay kiểu ô thường thì terminal in thêm chữ ("OwLX", ⌫, ⌫ ra "OwLƠ"). Chữ đang
            // hiện đúng là các phím đã gõ: để ô tự xoá phím cuối, từ có dấu lại ở phím kế tiếp.
            engine.resume(keys: String(typed.dropLast()), shown: String(typed.dropLast()))
            webRecord()
            return false
        }
        if webGuessFree, webBacks != .keeps, webShadow == nil, webPending == nil, old.count > 1, client.webHoldsText, webTerminalUndecided == nil, webLine == nil, !webSilentField(client), webCaughtUp(client, webBefore + old) {
            // Gecko phát keydown của ⌫ cho trang TRƯỚC khi chữ của bộ gõ tới nơi: trang tự xử lý phím ấy (`WebBacks.empties`) thì lúc đó đã xoá xong và làm trống ô nhập: chữ sửa thành chữ thừa ("hoàòa").
            // Chưa từng thấy ô này ra sao sau ⌫ thì để phím đi thẳng, trang báo chữ còn lại rồi mới sửa (một khung hình sau). Chỉ khi trang đang theo kịp tay: nó còn nợ các phím trước thì lần
            // sửa ấy phải đợi lâu, ⏎ hay ⌫ nữa tới trước là chữ lệch dấu được gửi đi ("tiến" ra "tie61n") — ở đó cứ sửa ngay như mọi ô.
            let page = String(old.dropLast())
            webShadow = Self.same(page, new) ? nil : page
            webBackRaw = web.map { ($0.start, page) }
            webShadowFrom = webBefore.utf16.count
            webPush(webBefore + page)
            web?.caret = anchor + page.utf16.count
            web?.proven = false
            web?.trusted = false
            web?.evidenceFrom = 0
            if webShadow != nil { webShadowWatch(client) }
            return false
        }
        // Xoá lùi làm đổi chữ còn lại (kiểu dấu cũ: "hoàn" ⌫ → "hòa"): thay phần đổi nhưng giữ ký tự cuối để chính ứng dụng xoá
        // nó (Chromium chạy ⌫ của nó sau lần thay — xem `backspace`).
        if case .foreign = webRead(client, word: old) {
            engine.reset()
            web = nil
            return false
        }
        applyWebEdit(old: old, new: new + String(last), client)
        webRecord()
        return false
    }

    /// `typed`: ký tự của phím vừa bấm (nếu việc thay đổi do phím đó gây ra). `known`: vị trí con trỏ vừa đọc trong cùng
    /// keyDown (chưa gửi lần sửa nào kể từ đó) — khỏi hỏi lại ứng dụng.
    /// `verified`: chữ trước con trỏ cũng vừa đọc, đúng là `old`.
    private func replace(_ old: String, _ new: String, _ client: TextClient, typed: Character? = nil,
                         sel known: (location: Int, length: Int)? = nil, verified: Bool = false) -> Bool {
        let oldLen = old.utf16.count
        guard let sel = known ?? client.selectedRange(), sel.location >= oldLen, sel.location == anchor + oldLen else {
            log?("thay \(old.debugDescription): con trỏ \(client.selectedRange().map { "\($0)" } ?? "-"), cần \(anchor + oldLen)")
            return false
        }
        if oldLen > 0, !verified, let current = client.text(location: sel.location - oldLen, length: oldLen), current != old {
            if let stale = staleWord(old), current == stale {
                // Ô vẫn cho đọc từ trước lần thay gần nhất của bộ gõ: bộ đệm phía ứng dụng chưa cập nhật (Chromium / Electron
                // khi trang chậm). Đọc lại từ đó rồi thay sẽ tính sai chỗ — không sửa gì nữa trong từ này.
                log?("thay \(old.debugDescription): ô chưa có lần thay trước (\(current.debugDescription)) — các chữ còn lại đi nguyên văn")
                untracked = true
                return false
            }
            log?("thay \(old.debugDescription): trước con trỏ lại là \(current.debugDescription)")
            replaceMismatch = current
            return false
        }
        // Chỉ thay phần khác nhau để ứng dụng phải làm ít việc nhất. "Giống" là trùng từng code point: chữ đọc lại từ màn hình
        // ở dạng tổ hợp (NFD — tên file của Finder: "u" + U+031B) bằng chữ dựng sẵn theo so sánh của String nhưng dài khác —
        // để nguyên nó thì từ trên màn hình dài khác từ bộ gõ nhớ, phím sau bị coi là "ô chưa cập nhật" và đi nguyên văn.
        let (common, insert) = Self.difference(old, new)
        let deleteLen = oldLen - common
        let start = sel.location - deleteLen
        // Vùng đang bôi đen sau từ (gợi ý tự động) cũng bị thay luôn.
        let length = deleteLen + sel.length
        if deleteLen == 0 {
            // Chỉ chèn thêm (Telex "w" đầu từ → "ư", "nhw" → "như"): chèn tại con trỏ thật của ứng dụng (thay cả vùng đang bôi
            // đen), không theo vị trí đọc được — ô có bộ đệm chậm (Chromium) sẽ chèn trước phím còn chờ ("nưh").
            if !kitEdit(client, location: start, length: length, with: insert) { client.insertText(insert) }
        } else if qtApp, let typed, insert == String(typed), length > 0 {
            // Chuỗi thay vào trùng ký tự phím vừa bấm (vd. "ơ" + "[" -> "[", "ư" + "w" -> "w"): ứng dụng Qt
            // (Telegram...) coi đó là nhấn phím thường, bỏ qua vùng cần thay (và bỏ qua cả lệnh thay bằng
            // chuỗi rỗng) -> "ơ[". Đi qua marked text thì Qt xử lý theo đường của bộ gõ.
            // Chỉ dùng cho Qt: ô nhập liệu trong trang web (Chrome, Electron) lại bỏ qua vùng cần thay
            // của marked text, còn cách thay trực tiếp thì đúng.
            client.replaceViaMarkedText(location: start, length: length, with: insert)
        } else if !kitEdit(client, location: start, length: length, with: insert) {
            client.replaceText(location: start, length: length, with: insert)
            if client.kitField, sel.length == 0 { kitTry(client, at: start, old: String(decoding: Array(old.utf16.dropFirst(common)), as: UTF16.self), new: insert) }
        }
        lastEdit = (from: old, to: new)
        return true
    }
}
