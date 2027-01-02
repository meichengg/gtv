/// Ô web NUỐT phím (terminal vẽ trong trang — fx.sh / wterm) trong trình duyệt Gecko (Firefox, Zen, LibreWolf).
///
/// Gecko trả lời bộ gõ từ một bộ đệm chỉ đổi khi TRANG báo về (không có chữ tự đoán như Chromium — `SwallowedKeysWatch`),
/// và không có câu hỏi đồng bộ nào sang trang. Ô nuốt phím không bao giờ báo gì: bộ đệm đứng yên ở "rỗng". Một ô thường
/// đang rỗng mà trang chưa kịp báo ký tự vừa gõ cũng trông y như vậy, nên "bộ đệm rỗng" không phải bằng chứng.
///
/// Bằng chứng lấy bằng CHÍNH KÝ TỰ NGƯỜI DÙNG VỪA GÕ: ở một chữ cái sắp đi thẳng vào ô còn rỗng, bộ gõ không trả phím cho
/// ứng dụng mà SOẠN (marked text) đúng chữ cái đó, để nó nằm `dwell` giây rồi CHỐT lại đúng chữ ấy, và đọc đầu ô:
/// - đầu ô chỉ có đúng chữ ấy (trang đã nhận phần soạn, trước nó không có gì), rồi ở một lần đọc sau — hay ở đầu phím kế
///   tiếp — ô lại RỖNG: trang đã nhận chữ rồi tự bỏ nó khỏi ô (terminal vẽ trong trang gửi chữ đã chốt cho ứng dụng trong
///   terminal rồi xoá trắng textarea ẩn) — ô nuốt phím;
/// - trong ô có chữ khác (ký tự gõ trước đó còn nằm lại): ô giữ chữ;
/// - không đọc được gì: chưa kết luận (trang chưa xử lý tới phần soạn, hoặc đã xử lý luôn cả lần chốt) — chữ cái kế tiếp thử
///   lại với thời gian soạn dài hơn, hai lần không được thì nghỉ `backoff` (soạn hộ liên tục ở một ô thường mà trang báo
///   rất chậm làm lần sửa của đường ô web phải chờ theo — bài thử `testSlowKeepingFieldNeverTypedTerminalStyle`).
/// Kết luận "nuốt phím" chỉ đến từ việc THẤY trang đã nhận chữ của mình rồi tự bỏ nó khỏi ô; không đọc được gì không bao
/// giờ là bằng chứng.
///
/// THẤY BẰNG HAI CÁCH. (1) Đọc được đúng chữ ấy một mình ở đầu ô, rồi ô rỗng lại — như trên. Cách này phải bắt đúng lúc:
/// tiến trình trang chỉ báo về trình duyệt theo NHỊP VẼ (`IMEContentObserver::IMENotificationSender::Dispatch` xếp lần báo
/// vào `nsRefreshDriver::AddEarlyRunner` — 60 Hz: 16,7 ms một lần), nên lần báo "đã xoá trắng ô" tới sau lần chốt từ 0 tới
/// một nhịp; lần đọc đầu của bộ gõ lại mất 3–6 ms mới tới trình duyệt (hai lượt đi-về của InputMethodKit). Cứ ba lần thì
/// một lần lần báo ấy tới TRƯỚC lần đọc đầu: bộ gõ không lần nào đọc được chữ của mình (IME Lab 50205313078, Firefox / Zen /
/// LibreWolf thật: 161 / 492 lần dò — cả dòng ra "d9a38ng ca61p"). (2) CON TRỎ: ngay lúc bộ gõ chốt, Gecko tự đặt con trỏ =
/// chỗ bắt đầu + độ dài chữ vừa chốt và trả lời bằng số đó cho tới khi TRANG báo vùng chọn đổi
/// (`IMEInputHandler::DispatchCompositionCommitEvent` — có trong mọi bản từ Firefox 52 tới nay: đã đọc mã của 52, 60, 78, 91,
/// 102, ESR 115 / 128 / 140 và bản hiện tại; lý do ghi ngay ở đó: bộ gõ có thể hỏi vùng chọn ngay sau khi chốt, còn trang
/// báo về không đồng bộ). Vậy SAU lần chốt mà ô rỗng VÀ con trỏ ở đầu ô thì chỉ có thể do trang vừa báo: trang chỉ báo vùng
/// chọn khi nó KHÁC lần báo trước, tức con trỏ của trang đã rời đầu ô (nó nhận chữ) rồi quay về (nó bỏ chữ đi). Dấu vết
/// này Ở LẠI — không phải bắt đúng lúc, không cần đã đọc được trạng thái ở giữa. Chỉ dùng khi lần dò bắt đầu lúc ô rỗng và
/// không có việc nào có thể làm RỖNG một ô thường vừa xảy ra (`caretSettle`): không còn lần báo "con trỏ về đầu ô" nào của
/// một việc trước đó đang trên đường tới. Ô rỗng mà con trỏ còn đứng sau đầu ô (`caretAhead`) là
/// "đã chốt, trang chưa báo gì": chưa nói được gì — trang kiểu fx.sh xử lý phần soạn và lần chốt trong cùng một nhịp thì
/// không báo gì cả (vùng chọn cuối nhịp không khác lần báo trước), ô thường mà trang chậm cũng trông y như vậy.
/// Con trỏ tự tính ấy cũng là thứ KHÔNG được đọc nhầm: trang kiểu fx.sh xử lý phần soạn và lần chốt trong cùng một nhịp thì
/// không báo gì, con trỏ ở lại sau đầu ô mãi dù ô rỗng (IME Lab 50118185040, Firefox: "sel={1, 0}" suốt cả trang — bản trước
/// coi đó là "ô có chữ", terminal bị gõ như ô thường tới hết phiên). "Ô rỗng" vì vậy tính theo CHỮ đọc được, không theo con
/// trỏ (GTVInput: `geckoCacheEmpty`).
/// Đo trên Firefox / Zen / LibreWolf thật (IME Lab 50101320351, 112 bài): ở terminal vẽ trong trang — trang thử kiểu wterm
/// và fx.sh thật — 76 / 76 lần chữ của mình đứng một mình trong ô ngay lúc chốt rồi ô rỗng lại sau 1–14 ms (trung vị 2,4;
/// một lần 93 ms — đầu phím kế tiếp bắt được); ở ô thường 19 / 19 lần nó ở lại. Chốt ngay trong phím (không để nó nằm lại
/// lúc nào) thì trang xử lý phần soạn và lần chốt liền nhau, bộ đệm không bao giờ cho thấy chữ ấy: phải có `dwell`.
/// Trong lúc đang soạn không có cách nào biết trang đã nhận phần soạn chưa khi trong ô chỉ có nó (InputMethodKit không trả
/// lời vùng dài hơn chữ đang có, vùng nằm trọn trong phần soạn thì Gecko trả lời bằng chuỗi nó tự nhớ). Nhưng ô có THÊM chữ
/// khác (ký tự gõ trước, trang báo về muộn) thì vùng hai ký tự đầu ô đọc được ngay lúc đang soạn: ô giữ chữ — chốt luôn,
/// không chờ hết `dwell` (`probeSawOtherText`).
///
/// VÌ SAO KHÔNG DÙNG KÝ TỰ LẠ LÀM DẤU MỐC (bản 1.15.6 soạn một ký tự không bề rộng U+200B rồi huỷ): phần đang soạn là chữ
/// thật với trang. Trang tự kết thúc lần soạn (chuyển focus trong trình xử lý `input` — ô nhập mã từng ký tự —, tự viết lại
/// `value`…) đúng lúc trình duyệt đã nhận lệnh huỷ của bộ gõ mà trang chưa xử lý tới thì tiến trình trang CHỐT luôn chuỗi nó
/// đang có (`TextComposition::RequestToCommit` khi `ContentCacheInParent::RequestIMEToCommitComposition` trả lời "đã chốt
/// rồi") — ký tự vô hình ở lại trong ô thành chữ thật (IME Lab 50069135202, trang ô một ký tự: "h|e|<U+200B>|l|l|o"). Soạn
/// đúng ký tự người dùng gõ thì mọi thứ tự xử lý đều cho cùng một kết quả: ô nhận đúng ký tự ấy, một lần — bộ gõ chốt nó,
/// trình duyệt tự chốt nó, hay trang chốt nó, đều là nó. Không ký tự nào người dùng không gõ được đưa vào trang.
///
/// Khi nào soạn (mọi điều kiện: phím là MỘT CHỮ CÁI đi thẳng, bộ đệm rỗng ở đầu phím, ô chưa cho thấy chữ kể từ lần bộ gõ
/// được gắn vào ô, chưa có bằng chứng):
/// - ô nhiều phần vẫn là terminal vừa có bằng chứng (`suspect` — bằng chứng hết vì ⏎, ngừng gõ lâu, click, chuột dời chỗ,
///   phím không ra chữ; bộ gõ chưa bị gắn lại): ngay ở chữ cái đầu tiên, để có kết luận trước phím thứ hai (từ bắt đầu
///   bằng "d9" / "dd" / "aa" sửa chữ ngay ở phím thứ hai);
/// - con trỏ của ô nằm đúng chỗ một terminal vẽ trong trang vừa có bằng chứng gần đây (`eager` — GTVInput nhớ các chỗ đó:
///   quay lại terminal sau khi sang ứng dụng khác, tải lại trang): cũng vậy;
/// - còn lại: chỉ khi một chữ gõ trước đó đã đi thẳng vào ô từ `secondKeyGap` giây trở lên mà bộ đệm VẪN rỗng (ô thường
///   báo chữ về trong 4–18 ms nên gần như không bao giờ tới đây), hoặc phiên gõ vừa phải sửa chữ ở một ô còn rỗng
///   (`keyEnded(asked:)`).
/// Chữ số, dấu câu, dấu cách không bao giờ được soạn: ô nhập mã xác nhận nhận phím y như khi không có bộ theo dõi.
///
/// Ô đã cho thấy chữ (`kept`) thì không soạn nữa cho tới khi bộ gõ được gắn lại. Phần soạn là chữ nhìn thấy được ở ô thường
/// (một chữ cái gạch chân trong `dwell` giây — chỉ ở ô đang không báo gì về, hay nằm đúng chỗ một terminal); ở terminal vẽ
/// trong trang textarea ẩn nên không thấy gì.
///
/// Có bằng chứng thì giữ nó (`latched`) cho các từ kế tiếp chừng nào ở mỗi phím bộ đệm vẫn rỗng. Nó hết hiệu lực khi: bộ đệm
/// có chữ; ⏎, ⇥, ⎋, mũi tên, phím tắt ⌘, click, chuột dời chỗ; ngừng gõ quá `idleLimit` — sau các việc đó ô chỉ còn là
/// "nhiều phần vẫn là terminal" (`suspect`), chữ cái kế tiếp lấy bằng chứng mới. Focus sang ô khác thì Gecko LUÔN gắn lại bộ
/// gõ (`IMEInputHandler::NotifyIMEOfFocusChangeInGecko`: mỗi lần một ô soạn được nhận focus, widget gọi
/// `[NSTextInputContext deactivate]` rồi `activate` — IME Lab 50069135202: trang ô một ký tự, mỗi lần nhảy ô là một lần
/// rời / gắn): chỉ khi đó mọi thứ đã biết về ô mới bị bỏ hẳn (`abandoned`, `reset`).
///
/// Vì sao phải có bằng chứng TRƯỚC lần sửa đầu của từ: ở Gecko chuỗi sửa kiểu terminal (ký tự mồi + ký tự xoá + chữ mới) chỉ
/// giữ được ký tự xoá khi được chèn ngay trong lúc xử lý một phím và không có gì đang soạn — khi đó Gecko phát từng ký tự như
/// một phím. Đi đường soạn chữ thì Gecko lọc mọi ký tự điều khiển (TextComposition::RemoveControlCharactersFrom). Phím dấu
/// tới TRƯỚC kết luận: lần sửa đầu của từ đi đường ô web y như khi không theo dõi (ô thường: đúng chữ ngay); ô hoá ra nuốt
/// phím thì dòng lệnh đang có rác của lần sửa kiểu ô web — phiên gõ sửa lại cả từ ở phím kế tiếp sau khi có kết luận
/// (`Session.webFieldSwallows`).
///
/// XTERM.JS (code-server, ttyd…: `XtermField`) cũng nuốt phím nhưng KHÔNG bỏ chữ bộ gõ đưa khỏi ô, nên cả hai cách trên đều không thấy gì. Ở đó
/// bằng chứng nằm ngay trong chữ trang báo: gõ "xin " mà ô chỉ có "i " (chữ "i" được soạn hộ, dấu cách nằm lại; "x", "n" không có — IME Lab
/// 50999840600). Gecko không tự đoán chữ và trang xử lý phím theo đúng thứ tự, nên thấy thứ gõ SAU mà không thấy chữ gõ TRƯỚC nó là chữ ấy
/// đã bị nuốt (`looksLikeXterm`). Biết rồi thì biết tới khi bộ gõ được gắn lại: không cần dò thêm lần nào. (Terminal kiểu wterm trong vài
/// mili giây trước khi xoá trắng ô cũng trông y như vậy: bằng chứng vẫn đúng, chỉ loại terminal là khác — ô tự trống lại thì biết.)
///
/// Chữ gõ trước cũng mất kiểu đó khi chính trang xoá trắng một ô THƯỜNG đúng một lần giữa hai phím (khung trang vừa nạp xong đặt lại ô). Nên
/// chữ thường (hay chữ số) đầu tiên gõ vào một ô chưa rõ được xem lại sau `letterLook` giây: nó hiện trong ô là ô giữ chữ. Và bằng chứng luôn bị một
/// chữ thường hiện trong ô bác bỏ — ô của xterm.js không bao giờ có chữ thường gõ bằng phím: thôi gõ kiểu terminal ngay, chuỗi có ký tự xoá
/// đã lỡ đưa vào thì dọn (`stained`).
public struct GeckoSwallowWatch {
    /// Chữ cái bộ gõ soạn hộ phím nằm trong ô bao lâu rồi được chốt (giây), ở lần thử thứ nhất, thứ hai kể từ lần bộ gõ được
    /// gắn vào ô. Trang phải báo phần soạn về TRƯỚC khi xử lý lần chốt thì mới có gì để thấy (chữ ấy một mình trong ô, hay
    /// con trỏ của trang ở sau nó). Máy lab: để 12 ms thì 9 / 67 lần trang chưa kịp báo (Zen, 49598502928); từ 20 ms, 770 lần
    /// dò ở trang kiểu wterm và fx.sh thật chỉ 1 lần trang xử lý phần soạn và lần chốt trong cùng một nhịp (50118193858,
    /// 50118185040). Lần thử sau — trang chậm hơn thế — để lâu gấp đôi. Cả hai còn được rút ngắn theo nhịp gõ
    /// (`probeWanted`): phím tới lúc chữ cái còn đang soạn không mất gì — bộ gõ chốt chữ cái ngay trong phím đó, ký tự
    /// thường thì bộ gõ tự đưa vào ô, ⏎ / ⌫ / mũi tên / ⎋ vẫn tới trang như thường (đo trên Firefox, Zen, LibreWolf — trang
    /// kiểu wterm, fx.sh thật, ô thường: IME Lab 50140540696) — nhưng phím ấy thành "phím của bộ gõ": nếu nó là phím dấu thì
    /// không gõ kiểu terminal được ngay trong phím đó. Trang xử lý một phím lâu hơn mức này thì không lấy được bằng chứng ở
    /// đó (gõ như khi không theo dõi, có kết luận sau thì dòng lệnh được sửa lại).
    public static let dwell: [Double] = [0.020, 0.040]
    /// … và khi ở dòng trước có lần dò chẳng thấy gì: trang vẽ mỗi khung hình lâu hơn thế (máy quá tải, fx.sh ở Firefox: IME Lab 51565730967).
    public static let slowDwell: [Double] = [0.040, 0.060]
    /// … và khi trang chậm hơn cả thế, ở một ô gần như chắc là terminal (`probeWanted`).
    public static let patientDwell = 0.15
    /// Các mốc hỏi "ô có thêm chữ khác không" trong lúc chữ cái còn đang soạn (giây kể từ lúc soạn).
    public static let ackSteps: [Double] = [0.003, 0.006, 0.009, 0.013, 0.018, 0.024, 0.031, 0.039, 0.048]
    /// Các mốc đọc lại đầu ô sau khi chốt (giây kể từ lúc chốt; lần đọc đầu tiên là ngay lúc chốt).
    public static let readSteps: [Double] = [0.002, 0.004, 0.007, 0.011, 0.016, 0.024, 0.036]
    /// Một chữ đã đi thẳng vào ô từ ngần này giây mà bộ đệm vẫn rỗng: chữ cái kế tiếp được soạn (trình duyệt chưa có bằng
    /// chứng nào gần đây). Hơn hai khung hình (60 Hz): ô thường hụt một hai khung hình cũng đã kịp báo.
    public static let secondKeyGap = 0.04
    /// Xem lại ô ngần này giây sau một ký tự (loại xterm.js không để lại trong ô: `tells`) đi thẳng vào ô chưa rõ (`undecided`).
    public static let letterLook = 0.04
    public static func tells(_ typed: String) -> Bool { typed.utf16.count == 1 && !XtermField.stays(typed.utf16.first!) }
    /// Có chữ thường đã gõ mà ô của xterm.js sẽ không giữ: dấu cách, chữ hoa gõ sau chúng mà hiện ra một mình là bằng chứng.
    public var owesLetters: Bool { !xterm.unknown && xterm.whole.count > xterm.kept.count }
    /// Phím tới sau phím trước chưa đầy ngần này giây là gõ lăn: không soạn hộ (xem `probeWanted`).
    public static let rollGap = 0.045
    /// Chữ cái của lần dò còn một mình trong ô lúc hết các lần đọc: "ô rỗng lại" ở đầu một phím sau đó chỉ là bằng chứng
    /// trong ngần này giây (terminal vẽ trong trang xoá ô nhập sau 1–14 ms, lâu nhất đo được 93 ms).
    public static let pendingFor = 0.5
    /// Ngừng gõ lâu hơn thế thì bằng chứng cũ không dùng nữa.
    public static let idleLimit = 3.0
    /// Sau khi thử hết các mức `dwell` mà vẫn chưa kết luận được: nghỉ ngần này giây.
    public static let backoff = 1.0
    /// Sau một việc có thể làm rỗng một ô thường (⌫, ⏎, ⇥, ⎋, phím tắt, click, chuột dời chỗ — không tính phím mũi tên):
    /// trong ngần này giây lần dò không dùng bằng chứng con trỏ (xem `probeWanted`).
    public static let caretSettle = 0.5
    /// Một lần soạn vừa KHÔNG cho kết luận "nuốt phím" (trang chưa báo gì, hay ô giữ chữ): trang đang chậm, hoặc đây là ô
    /// thường — trong ngần này giây không soạn SỚM (`eager`) nữa, kể cả sau ⏎ / click.
    public static let eagerQuiet = 5.0

    public enum KeyKind {
        /// Phím đưa vào ô đúng ký tự thường của nó (đi thẳng, hay được bộ gõ soạn hộ — `probeWanted`).
        case rawText
        /// Bộ gõ chèn chuỗi kiểu terminal.
        case chunk
        /// Không đưa chữ thường vào ô nhưng cũng không dời focus nếu ô là terminal: ⌫, lần thay chữ của đường ô web.
        case keepsFocus
        /// ⏎ không kèm phím bổ trợ, đi thẳng.
        case lineEnd
        /// Mọi phím khác: ⇥, ⎋, mũi tên, phím tắt.
        case other
    }

    public enum Verdict {
        case swallow, keeping
    }

    /// Có bằng chứng ô đang gõ nuốt phím và nó còn hiệu lực.
    public private(set) var latched = false
    /// Chữ cái của lần dò đang nằm trong ô (đang soạn).
    public private(set) var probing = false
    /// Từ lúc gắn, bộ gõ đã soạn hộ chữ nào vào ô chưa: wterm cũng cho thấy chữ ấy trong ô vài mili giây, nên thấy nó ở đó không nói lên gì.
    public private(set) var probedHere = false
    /// Chữ cái ấy vừa được chốt, đang đọc lại đầu ô.
    public private(set) var reading = false
    private var emptyAtKey = false
    /// Ở đầu phím đang xử lý ô rỗng và trình duyệt cho biết con trỏ ở đâu (đầu ô, hay chỗ Gecko tự tính sau một lần chốt
    /// trước mà trang chưa báo gì).
    private var caretKnown = false
    /// Ô đã cho thấy nó giữ chữ kể từ lần focus có thể đổi gần nhất.
    private var kept = false
    /// Số lần thử chưa kết luận được kể từ lần focus có thể đổi gần nhất.
    private var attempts = 0
    /// Bằng chứng vừa hết chỉ vì ⏎ / ngừng gõ lâu: ô nhiều phần vẫn là terminal ấy.
    private var suspect = false
    /// Ô vừa cho thấy nó giữ chữ, rồi ⏎ / ngừng gõ lâu (không có click, chuột dời chỗ hay phím nào khác): nhiều phần vẫn là ô
    /// thường ấy (ô chat sau khi gửi tin). Dù ở mức `eager` cũng KHÔNG soạn chữ cái đầu ở đó.
    private var calm = false
    private var lastKeyAt = -Double.infinity
    /// Phím đang xử lý tới sau phím trước bao lâu (giây).
    private var gapBefore = Double.infinity
    /// Phiên gõ đã tới lần sửa đầu của một từ lúc bộ đệm còn rỗng (`keyEnded(asked:)`) và chưa có kết luận nào từ đó: chữ
    /// cái kế tiếp được soạn.
    private var inquiring = false
    /// Chữ cái của lần dò (đang soạn, hay vừa chốt).
    private var own = ""
    /// Phím của nó tới lúc nào.
    private var ownAt = -Double.infinity
    /// Chữ cái của lần dò vừa được chốt và bộ đệm chưa cho thấy gì khác kể từ đó: nó có thể còn hiện một mình trong ô.
    private var ownEcho = false
    /// Sau khi chốt đã đọc thấy đúng chữ cái ấy đứng một mình trong ô.
    private var sawAlone = false
    /// … và nó còn đó tới hết các lần đọc: ô giữ nó, hoặc trang chưa xử lý tới lần chốt — đầu phím kế tiếp cho biết.
    private var aloneAtEnd = false
    /// Lúc `aloneAtEnd` được đặt.
    private var aloneAt = -Double.infinity
    /// Lần dò đang đọc bắt đầu lúc ô rỗng và con trỏ ở đầu ô: bằng chứng con trỏ dùng được (xem đầu file).
    private var caretProof = false
    /// Sau lần chốt đã thấy ô rỗng mà con trỏ đứng sau đầu ô (Gecko tự tính, trang chưa báo gì).
    private var sawAhead = false
    /// … và vẫn vậy tới hết các lần đọc: đầu phím kế tiếp cho biết (`keyBegan(caretAhead:)`).
    private var aheadAtEnd = false
    private var aheadAt = -Double.infinity
    /// Ở đầu phím trước ô trống và con trỏ đứng sau đầu ô, và phím ấy chỉ đưa chữ vào.
    private var aheadLast = false
    /// Lúc gần nhất có việc có thể làm rỗng một ô thường (xem `caretSettle`).
    private var emptierAt = -Double.infinity
    /// Phím gần nhất làm RỖNG được một ô thường (⏎ ở ô chat, ⌫, phím tắt) — không tính click.
    private var wipeAt = -Double.infinity
    /// ⏎ gần nhất: ô chat của trang chậm có thể tự xoá trắng SAU đó một lúc, cuốn theo các chữ vừa gõ tiếp.
    private var enterAt = -Double.infinity
    /// Lúc một ký tự thường đi thẳng vào ô đang rỗng mà chưa có kết luận gì (ký tự sớm nhất, kể từ lần ô có thể đã đổi).
    private var rawEmptyAt: Double?
    /// Từ lúc bộ gõ được gắn vào, đã có chữ đi vào ô mà ô chưa từng hiện chữ nào, cũng chưa có bằng chứng nó là terminal: trang có thể đang đứng hình, rồi báo dần từng phím.
    public var owesText: Bool { typedUnseen && !lettersSeen && !kept && !latched && !suspect && !keepsSome && !clearsItself }
    private var typedUnseen = false
    /// … và sau chữ ấy có phím làm rỗng được một ô thường (⌫, ⏎…): "ô rỗng, con trỏ ở đầu ô" thấy sau một lần dò có thể là của chính phím đó, đứng hình bao lâu cũng vậy ("wi", ⌫⌫,
    /// "uwf" ở ô thường của một trang khựng 1,5 giây từng ra "uwfx…ừ"); một chữ cái hiện ra một mình rồi mất cũng có thể là chữ gõ trước đó, hay bị ô chat tự xoá muộn sau ⏎. Khi ấy
    /// phải thấy HAI chữ cái liền nhau, mỗi chữ hiện ra một mình rồi mất (`vanishes`): ở ô thường chữ sau đứng sau chữ trước, không bao giờ một mình.
    private var emptiedUnseen = false, vanishes = 0
    /// Trang đã cho thấy đúng mọi thứ gõ vào ô tới giờ (chữ hoa, dấu cách: chưa nói được ô là gì), hay vừa tự xoá trắng ô sau đó: nó không còn nợ phím nào.
    private mutating func showedAll() { (typedUnseen, emptiedUnseen, vanishes) = (false, false, 0) }
    /// Lần dò gần nhất không thấy gì (`missedLast`); từ dòng sau (`lapse`) để chữ cái nằm lâu hơn ngay từ đầu (`slowDwell`).
    private var slowPage = false, missedLast = false
    private var quietUntil = -Double.infinity
    /// Không soạn SỚM trước lúc này (`eagerQuiet`). KHÔNG bị xoá khi focus có thể đã đổi: trang chậm thì ô nào của nó cũng
    /// chậm. `eagerQuietPending`: vừa có một lần dò không cho kết luận "nuốt phím" — mốc thời gian lấy ở phím kế tiếp.
    private var eagerQuietUntil = -Double.infinity
    private var eagerQuietPending = false

    /// Chỗ con trỏ trên màn hình lúc ô còn trống mà chữ đầu tiên vừa được gửi vào; và lúc lần đầu thấy nó đã dời sang phải (`caretSeen`).
    private var home: (x: Double, y: Double, height: Double)?
    private var strayedAt: Double?
    /// Con trỏ dời mà ô vẫn trống: phải thấy như vậy hai lần cách nhau ngần này giây (hơn một nhịp vẽ — ô giữ chữ thì tới lúc đó đã báo chữ).
    public static let straySettle = 0.02

    /// Thứ nằm lại trong ô nếu nó là của xterm.js.
    private var xterm = XtermField()
    /// Đã biết trong ô có gì trước phím đầu tiên (`xterm.base`).
    private var xtermStarted = false
    /// Ô đã cho thấy các chữ thường vừa gõ: ô giữ chữ — thôi xét tới khi bộ gõ được gắn lại.
    public private(set) var lettersSeen = false
    /// Chưa thấy chữ thường nào của mình trong ô, mà đã chắc nó là một ô GIỮ chữ: con trỏ đứng đúng chỗ một ô từng chứng tỏ điều ấy (`GeckoPlainPlaces`), hay sau con trỏ có chữ — ô nhập ẩn của terminal thì con trỏ
    /// luôn đứng ở cuối. Có bằng chứng ngược lại rồi thì thôi. true: vừa nhận ra.
    public mutating func knownPlain() -> Bool {
        guard !lettersSeen, !keepsSome, !latched, !clearsItself, !probing, !reading, kindUnknownSince == nil else { return false }
        lettersSeen = true
        return true
    }
    /// Có lúc không khớp gì cả (phím không ra chữ, dán, trang tự sửa): mốc đọc lại có thể lấy lúc còn phím chưa được báo — phải khớp hai lần.
    private var xtermUnsure = false
    /// Ô là ô nhập ẩn của xterm.js.
    public private(set) var keepsSome = false
    /// Chưa biết ô giữ chữ thường hay không.
    public var undecided: Bool { !lettersSeen && !keepsSome && !clearsItself && !latched && kindUnknownSince == nil }
    /// Vừa thấy bằng chứng trước đó là giả, và chữ trong ô tới con trỏ có ký tự xoá bộ gõ đã đưa. nil: không.
    public private(set) var stained: String?
    /// Lấy `stained` ra để dọn, đúng một lần (`SwallowedKeysWatch.takeStained`).
    public mutating func takeStained() -> String? {
        defer { stained = nil }
        return stained
    }
    private var given = GivenChunks()
    /// `stained` sau khi dọn.
    public func cleaned(_ text: String) -> String { given.cleaned(text) }
    /// Ô nuốt phím mà tự xoá trắng (wterm): không phải xterm.js — tới khi thấy chữ nằm lại lâu ở đó (`stayingSince`).
    private var clearsItself = false
    private var stayingSince: Double?
    /// Số lần liền nhau chữ bộ gõ vừa đưa vào ô của xterm.js mà phím sau ô đã rỗng: một lần là trang xoá ô (dán chữ, trang tự dọn), hai lần
    /// là ô tự xoá.
    private var emptied = 0
    /// Bằng chứng mới chỉ là chữ BỘ GÕ đưa còn nằm trong ô (từ lúc này): terminal kiểu wterm cũng cho thấy vậy trong vài mili giây. Ô nuốt
    /// phím thì chắc rồi, còn là loại nào thì chờ xem chữ ấy có ở lại không.
    private var kindUnknownSince: Double?
    /// Chữ bộ gõ đưa còn trong ô lâu hơn thế thì coi như nó ở lại (wterm xoá sau 1–14 ms, một lần 93 ms).
    private static let staysAfter = 0.06
    /// Ở ô tưởng là tự xoá trắng: chữ còn nguyên lâu hơn thế thì không phải.
    private static let staysLong = 0.3

    public init() {}

    public mutating func reset() { self = GeckoSwallowWatch() }
    /// Phím cuối trước lần gắn này (`reattached`). Vừa gõ xong mà bộ gõ được gắn lại thì trang có thể còn đang báo dần chữ của ô trước: ô mới có sẵn chữ
    /// thì một lần khớp chưa đủ — "xin " đang được báo mà vừa gõ "6 " trông đúng như ô nhập ẩn của xterm.js chỉ giữ dấu cách.
    private var typedBefore = -Double.infinity
    /// … và lúc ấy trang chưa báo gì về các chữ đã gõ, mà cũng chưa có gì cho thấy ô là terminal: ô trống bây giờ có thể sắp hiện dần chúng ra. (Trang mất 120 ms mỗi phím: "DDaay", sang ứng dụng
    /// khác rồi về ngay, "ddsD": chữ "D" đầu tiên vừa được báo trông y như thứ xterm.js giữ lại của cụm sau.)
    private var owedBefore = false
    /// Phím cuối cách đây lâu hơn thế thì ô không còn gì chưa báo.
    private static let reportsWithin = 2.0

    /// Xem chữ trang đã báo (không có gì đang soạn) có đúng là những thứ xterm.js giữ lại không. `caret`: con trỏ, nil nếu không biết / đang có
    /// vùng chọn. true: ô là của xterm.js và không có gì trong đó ngoài những thứ ấy — với mọi câu hỏi khác ô đang RỖNG.
    public mutating func looksLikeXterm(caret: Int?, now: Double, read: (Int, Int) -> String?) -> Bool {
        let cleared = clearsItself
        let known = looks(caret: caret, now: now, read: read)
        guard let since = kindUnknownSince else { return known }
        guard known else {
            kindUnknownSince = nil
            if clearsItself, !cleared { apply(.swallow) }       // wterm: ô đã trống lại, bằng chứng vẫn còn
            return false
        }
        guard now - since > Self.staysAfter else {
            // (Đang gõ kiểu terminal sẵn rồi: loại nào thì chuỗi sửa cũng đi được, gõ tiếp như đang gõ.)
            if latched { return true }
            // Chưa biết loại nào thì chưa biết dòng lệnh đang có đúng những gì (`Session.webLine`): phím đi nguyên văn thêm một nhịp.
            suspect = true
            return false
        }
        kindUnknownSince = nil
        return true
    }

    /// Phần dọn của một lần sửa đúng cả hai khả năng (`replacedBothWays`) đi theo vị trí. Trang tự đổi chữ trong ô đúng lúc đó mà chưa kịp báo thì
    /// nó trượt, và ô giữ chữ còn lại ký tự mồi cùng các ký tự xoá. Thấy chúng nằm yên ở đó (`litterAfter`, tay đang nghỉ) thì trả về chữ từ đầu ô
    /// tới con trỏ (hay tới ký tự xoá cuối cùng ngay sau nó), để dọn (`cleaned`). Ô của xterm.js cũng có thể còn giữ các ký tự ấy: đó là một trong những thứ nó phải có — để yên.
    public mutating func litter(caret: Int?, now: Double, read: (Int, Int) -> String?) -> String? {
        guard mayLitter(now: now), let caret, caret <= 512, var all = caret == 0 ? [] : read(0, caret).map({ Array($0.utf16) }) else {
            litterSeen = nil
            return nil
        }
        // (Trang chậm còn đang nhận dần thì chưa dọn: mọi chữ trong ô phải đứng yên, dọn theo vị trí lúc nó còn đổi là dọn nhầm chỗ.)
        // (Con trỏ có thể đang đứng giữa các ký tự ấy: đọc tiếp vài ký tự sau nó, tới hết ký tự xoá cuối cùng.)
        var ahead: [UInt16] = []
        while ahead.count < 24, let unit = read(caret + ahead.count, 1).map({ Array($0.utf16) }), unit.count == 1 { ahead += unit }
        if let last = ahead.lastIndex(of: 0x7f) { all += ahead[...last] }
        guard all.contains(0x7f), !all.contains(Self.blank), lettersSeen || !xterm.held(all) else {
            litterSeen = nil
            return nil
        }
        guard let seen = litterSeen, seen.text == all else {
            litterSeen = (all, now)
            litterFrom = now                            // (trang còn tồn cả chục phím: chừng nào chúng còn đó mà chữ còn đổi thì còn phải xem lại)
            return nil
        }
        guard now - seen.since >= Self.litterAfter else { return nil }
        litterSeen = nil
        litterFrom = nil
        bothAt = nil
        if !xterm.unknown { lettersSeen = true }
        return String(decoding: all, as: UTF16.self)
    }
    /// Lần xem gần nhất còn thấy các ký tự xoá ấy trong ô.
    public var seesLitter: Bool { litterSeen != nil }
    /// Vừa có một lần sửa đúng cả hai khả năng ở ô chưa biết là gì.
    public func mayLitter(now: Double) -> Bool { litterFrom.map { now - $0 < Self.litterWithin } ?? false && !keepsSome && !clearsItself && !latched }
    /// Dòng này đã soạn hộ một chữ rồi (`probeWanted(bothWays:)`).
    private var askedOnce = false
    /// Lần cuối gửi một lần sửa đúng cả hai khả năng; và các ký tự xoá đang thấy trong ô, từ lúc nào. (`litterFrom`: như `bothAt`, nhưng còn đó cả khi trang vừa tự xoá
    /// trắng ô — ở trang chậm lần sửa ấy có thể tới SAU lần xoá, và phần dọn của nó trượt.)
    private var bothAt: Double?
    private var litterFrom: Double?
    private var litterSeen: (text: [UInt16], since: Double)?
    public static let litterAfter = 0.35
    /// Trang chậm hơn tay gõ thì tồn phím dần: nó có thể xử lý lần sửa ấy sau cả chục giây.
    private static let litterWithin = 15.0

    private mutating func looks(caret: Int?, now: Double, read ask: (Int, Int) -> String?) -> Bool {
        // (Ngoài phím, chữ trong ô có thể đổi giữa hai câu hỏi: cả lần xem dùng một câu trả lời.)
        var answers: [[Int]: String?] = [:]
        func read(_ location: Int, _ length: Int) -> String? {
            if let known = answers[[location, length]] { return known }
            let text = ask(location, length)
            answers[[location, length]] = .some(text)
            return text
        }
        looksKept = false
        guard !lettersSeen, let caret else { return keepsSome }
        // (Con trỏ của ô nhập ẩn đang ở đầu ô, trước một chuỗi có ký tự xoá bộ gõ đã đưa: như trên.)
        if caret == 0, !keepsSome, read(0, 2) == "x\u{7f}" { looksKept = true }
        // (Bộ gõ chưa từng đưa ký tự ấy vào ô: nó là của trang — vài trình soạn đặt nó ở đầu đoạn. Tới 1.21.0 ô như vậy bị coi là xterm.js, và chữ thô với ký tự xoá nằm lại trong đó.)
        if caret > 0, caret <= 64, let all = read(0, caret).map({ sentBlank ? Array($0.utf16) : $0.utf16.filter { $0 != Self.blank } }) {
            // Trang báo đúng lúc giữa một lần sửa đúng cả hai khả năng (`replacedBothWays`): ký tự không bề rộng của nó còn đó — chưa nói lên gì.
            if all.contains(Self.blank), sentBlank {
                looksKept = !keepsSome && xterm.base == 0
                return keepsSome
            }
            // (Cả ô chỉ có các chuỗi bộ gõ đưa, còn nguyên ký tự xoá: không ô thường nào như vậy, kể cả lúc không tính được nó phải có gì — vừa click.)
            if !keepsSome, xterm.base == 0 {
                looksKept = xterm.held(all) || given.isAll(all)
            } else if !keepsSome, !standing.isEmpty, all.starts(with: standing) {
                looksKept = all.count == standing.count || xterm.held(Array(all.dropFirst(standing.count)))
            }
            if xterm.base == 0, !xterm.unknown, all == xterm.whole { showedAll() }
            // (Chữ cái của lần dò thì hiện ra một mình rồi mất ở terminal kiểu wterm: không phải chữ của một ô vừa bị xoá — "tooi" ở fx.sh nằm nguyên.)
            if !all.contains(0x7f), xterm.passed(all), !echoes(String(decoding: all, as: UTF16.self)) { hadText = true }
        }
        if !keepsSome, latched, !clearsItself, caret > 0, caret <= 64, let all = read(0, caret).map({ Array($0.utf16) }),
           given.isAll(all, marked: false) || (xterm.base == 0 && !xterm.unknown && all != xterm.whole && xterm.held(all)) {
            // Đã biết là terminal nhờ con trỏ của nó, giờ trong ô có chuỗi bộ gõ đưa, dấu cách hay chữ hoa: xem chúng có ở lại không (`kindUnknownSince`).
            xterm.forget()
            xterm.base = caret
            xtermUnsure = false
            keepsSome = true
            kindUnknownSince = now
            return true
        }
        if clearsItself {
            guard caret > 0, !(read(0, 1) ?? "").isEmpty else { stayingSince = nil; return false }
            // Trong ô có đúng những chuỗi bộ gõ đưa (có ký tự xoá): vẫn là terminal ấy, chỉ chưa biết nó có tự xoá trắng không.
            let ours = caret <= 64 && read(0, caret).map { Array($0.utf16) }.map { $0.contains(0x7f) && xterm.held($0) } ?? false
            guard let since = stayingSince else { stayingSince = now; return ours }
            guard now - since > Self.staysLong else { return ours }
            clearsItself = false
            stayingSince = nil
            if ours {
                keepsSome = true
                return true
            }
            xterm.forget()
            xterm.base = caret
            return false
        }
        if !xtermStarted {
            xtermStarted = true
            // (Đã gõ gì đó trước lần xem đầu tiên này — lúc ấy trong ô đang có vùng chọn — thì không biết con trỏ đã tính cả nó chưa: bôi đen "2 giờ" rồi gõ
            // "3 gio72" trên trang chậm từng trông như ô chỉ giữ dấu cách, và ô thường nhận ký tự xoá.)
            if !xterm.whole.isEmpty || !xterm.kept.isEmpty { xterm.replaced() }
            xterm.base = caret          // chữ có sẵn trong ô
            if caret > 0 || owedBefore, now - typedBefore < Self.reportsWithin { xtermUnsure = true }
            return false
        }
        if xterm.base > 0, caret < xterm.base || (read(xterm.base - 1, 1) ?? "").isEmpty {
            // Chữ đã thấy không còn. Mới thấy nó một lần: ô tự xoá, tức terminal kiểu wterm. Nó đã nằm lại đủ lâu rồi mới mất: ⏎, ⌃C, hay
            // chính trang xoá trắng ô (dán chữ, trang dọn terminal) — vẫn là xterm.js.
            if keepsSome, kindUnknownSince != nil, !xterm.clearing, !xterm.unknown {
                keepsSome = false
                clearsItself = true
                return false
            }
            xterm.base = 0
            // (Ở một ô chưa rõ mà đã gõ thêm gì từ mốc đó thì không biết nó tới trước hay sau lần xoá: trang chậm.)
            let clean = keepsSome || (xterm.whole.isEmpty && xterm.kept.isEmpty)
            if !xterm.clearing { if caret == 0, clean { xterm.forget() } else { xterm.replaced() } }
            xterm.clearing = false
        } else if keepsSome, kindUnknownSince == nil, caret == 0, xterm.base == 0, !xterm.clearing, !xterm.unknown, !xterm.kept.isEmpty,
                  now - lastKeyAt > Self.staysLong, (read(0, 1) ?? "").isEmpty {
            // Chữ vừa đưa không có trong ô. (Trang bận 100 ms mỗi phím thì cũng vậy, chỉ là chưa tới lượt nó: phải đợi lâu.)
            xterm.forget()
            emptied += 1
            if emptied > 1 {
                emptied = 0
                keepsSome = false
                clearsItself = true
                return false
            }
        }
        if sinceEnter || sinceEmpty, xterm.unknown, !keepsSome, caret > 0, caret <= 64, let all = read(0, caret).map({ Array($0.utf16) }) {
            xterm.trustFirst(all)
            if !xterm.unknown {
                sinceEnter = false
                sinceEmpty = false
            }
        }
        // (Ô trống mà đã gõ thứ loại ô nào giữ chữ cũng phải cho thấy — chữ hoa, dấu cách: trang còn đang đứng hình, chưa nhận gì cả. Bỏ sổ lúc ấy thì "Nhe1 Sa2i" gõ
        // lúc trang khựng ở ⏎ ra "Nhé Saài".)
        if sinceEnter, xterm.unknown, !keepsSome, xterm.base == 0, now - enterAt >= Self.caretSettle, caret == 0 ? xterm.kept.isEmpty : looksKept {
            // Trang chậm thì mốc này lấy lúc còn phím chưa được báo: phải khớp hai lần — trừ khi có chữ đứng trước mốc làm chứng (dưới).
            standing = caret == 0 ? [] : read(0, caret).map { Array($0.utf16) } ?? []
            xterm.rebase(caret, after: nil)
            xtermUnsure = standing.isEmpty
            sinceEnter = false
            return false
        }
        // Có lúc không biết trong ô có gì (mũi tên, dán, lần thay có vùng) mà tay đã nghỉ đủ lâu cho cả trang chậm báo hết, giờ ô rỗng: lại
        // biết rồi. (Nghỉ ngắn thì ô chưa chắc rỗng: trang chậm 180 ms còn cả chữ cũ trên đường.)
        // (Biết đủ mà ô vẫn trống sau chừng ấy: nếu nó giữ chữ thì trang đã tự xoá trắng nó — từ đây một ô thường chỉ còn những gì gõ tiếp: `paused`.)
        if caret == 0, xterm.base == 0, now - lastKeyAt > Self.caretSettle, (read(0, 1) ?? "").isEmpty {
            if xterm.unknown { xterm.forget() } else if !keepsSome { xterm.paused() }
        }
        guard caret == 0 || xterm.base > 0 || !(read(0, 1) ?? "").isEmpty else { return keepsSome }     // con trỏ Gecko tự tính, ô rỗng
        let count = caret - xterm.base
        guard count > 0 else { return keepsSome }
        let before = count <= 64 ? read(xterm.base, count).map { Array($0.utf16) } ?? [] : []
        if before.count == count {
            // (Chữ thường gõ đã lâu mà chưa thấy trong ô thì KHÔNG phải bằng chứng, lâu bao nhiêu cũng vậy: trang chậm hơn nhịp gõ thì lần báo lùi xa dần — ô
            // thường nhận ký tự xoá như chữ. Chỉ thứ tự mới nói được: thấy thứ gõ SAU mà không thấy chữ gõ TRƯỚC nó.)
            if !standing.isEmpty, xterm.base != standing.count || read(0, standing.count).map({ Array($0.utf16) }) != standing {
                standing = []
                xtermUnsure = true
            }
            if let state = xterm.state(before), keepsSome || state.lacksLetters {
                xterm.rebase(count, after: state)
                if !keepsSome, xtermUnsure {
                    // (Mới khớp một lần: chưa phải bằng chứng, nhưng phần ấy đúng là thứ xterm.js giữ lại, không phải dấu hiệu ô giữ chữ.)
                    xtermUnsure = false
                    standing = caret <= 64 ? read(0, caret).map { Array($0.utf16) } ?? [] : []
                    looksKept = !standing.isEmpty
                    return false
                }
                if !keepsSome {
                    if state.typed { apply(.swallow) } else { kindUnknownSince = now }
                }
                keepsSome = true
                emptied = 0
                kept = false
                return true
            }
            // (Chữ cái của lần dò còn một mình trong ô thì chưa nói lên gì, dù dòng này cũng bắt đầu bằng đúng chữ ấy: "nha65n" ở fx.sh, "n" sau cùng được soạn hộ.)
            if echoes(String(decoding: before, as: UTF16.self)) { return keepsSome }
            if xterm.showsLetters(before) || contradicts(caret > 1 ? read(caret - 2, 2).map { Array($0.utf16) } ?? [] : before) {
                if keepsSome {
                    // Bằng chứng là giả (xem đầu file): bỏ nó, và các chuỗi có ký tự xoá đã đưa đang nằm trong ô như chữ.
                    keepsSome = false
                    kindUnknownSince = nil
                    keeps()
                    let all = caret <= 1024 ? read(0, caret) ?? "" : ""
                    if all.utf16.contains(0x7f) { stained = all }
                    litterFrom = max(now, lastKeyAt)        // (trang chậm: chuỗi vừa đưa còn trên đường, tay nghỉ thì dọn — `litter`)
                }
                lettersSeen = true
                return false
            }
            if !keepsSome, looksKept || (!xterm.unknown && (xterm.explains(before) || xterm.passed(before))) { return false }     // chưa đủ để nói gì
        }
        xterm.rebase(count, after: nil)
        xtermUnsure = true
        return keepsSome
    }

    /// Ở phím đang xử lý ô là của xterm.js (`looksLikeXterm`): gõ kiểu terminal, kể cả sau ⏎ / click / lúc nghỉ — ở Gecko focus sang ô khác
    /// thì bộ gõ luôn được gắn lại.
    public mutating func typesIntoXterm() {
        apply(.swallow)
        reading = false
        suspect = false
        kept = false
    }

    /// Phím vừa xử lý xong đưa `text` vào ô. `composed`: bộ gõ tự đưa (soạn hộ, hay chèn trong một phím Gecko đã coi là của bộ gõ).
    public mutating func received(_ text: String, composed: Bool) {
        let units = Array(text.utf16)
        guard !units.isEmpty else { return }
        given.note(units)
        if composed || units.count > 1 { ours.formUnion(units) }
        typed(units)
        if !lettersSeen, !latched { typedUnseen = true }
        xterm.inserted(units, composed: composed)
        // (Chữ mất vì ô chat xoá trắng muộn trông y như chữ xterm.js không giữ: chữ gõ ngay sau ⏎ không làm bằng chứng.)
        if !keepsSome, lastKeyAt - enterAt < Self.caretSettle {
            if !xterm.unknown { sinceEnter = true }
            xterm.replaced()
        }
    }
    /// Mọi ký tự bộ gõ đã tự đưa vào ô.
    private var ours = Set<UInt16>()
    /// Các chữ gõ gần đây, đúng thứ tự một ô giữ chữ có chúng, từ lần cuối chữ trong ô có thể đã đổi theo cách khác (dán, phím tắt, click, ⏎).
    private var sequence: [UInt16] = []
    private mutating func typed(_ units: [UInt16]) {
        // (Chuỗi kiểu terminal: chỉ phần chữ mới, sau ký tự xoá cuối cùng.)
        let new = units.lastIndex(of: 0x7f).map { Array(units[($0 + 1)...]) } ?? units
        sequence = Array((sequence + new).suffix(64))
    }
    /// Ngay trước con trỏ là một chữ thường / chữ số đã gõ THẲNG, đứng sau đúng thứ gõ trước nó: ô nhập ẩn của terminal không bao giờ có chữ như vậy. Trang chậm vài
    /// phím thì sổ (`xterm`) không khớp với gì cả, nhưng riêng điều này đã đủ để biết ô giữ chữ — và mọi bằng chứng trước đó là giả. (Một mình chữ ấy thì chưa đủ: xterm.js
    /// để lại trong ô cả chữ vừa DÁN, mà chữ dán thì có đủ mọi chữ cái.)
    /// `text`: hai đơn vị ngay trước con trỏ (một, nếu cả ô chỉ có chừng ấy).
    private func contradicts(_ text: [UInt16]) -> Bool {
        guard let last = text.last, last > 0x20, last < 0x7f, !XtermField.stays(last), !ours.contains(last) else { return false }
        guard text.count == 2 else { return text.count == 1 && sequence.first == last }
        return zip(sequence, sequence.dropFirst()).contains { $0 == text[0] && $1 == last }
    }
    /// Không tính được trong ô phải có gì chỉ vì vừa ⏎ (`received`). Qua lúc ấy thì tính lại từ chỗ con trỏ đang đứng (`looks`).
    private var sinceEnter = false
    /// Như vậy, vì một phím tắt / cú click lúc ô còn trống và chưa gõ gì.
    private var sinceEmpty = false
    /// Chữ đứng trước mốc ấy: còn nguyên thì ô không hề bị xoá trắng từ đó.
    private var standing: [UInt16] = []
    /// ⏎ / ⌫ không kèm phím bổ trợ.
    public mutating func lineEnded() {
        sequence = []
        given.lineEnded()
        xterm.entered()
    }
    public mutating func backspaced() {
        _ = sequence.popLast()
        given.backspaced()
        xterm.backspaced()
    }
    /// Bộ gõ vừa thay chữ có vùng.
    public mutating func replaced(at location: Int, length: Int, with text: String) {
        ours.formUnion(text.utf16)
        typed(Array(text.utf16))
        xterm.replaced(at: location, length: length, with: Array(text.utf16))
    }
    /// Bộ gõ vừa gửi một lần sửa đúng cả hai khả năng (`Session.webReplace`).
    /// `once`: bằng MỘT lần soạn đè lên cả đoạn vừa chèn rồi chốt bằng `text` (không thì: bỏ phần đứng trước `text`, rồi đưa con trỏ về sau nó).
    public mutating func replacedBothWays(at location: Int, length: Int, marks: String, with text: String, once: Bool = false) {
        xterm.replacedBothWays(at: location, length: length, marks: Array(marks.utf16), with: Array(text.utf16), once: once)
        given.note(Array((marks + text).utf16))
        ours.formUnion((marks + text).utf16)
        typed(Array(text.utf16))
        if !lettersSeen, !latched { typedUnseen = true }
        bothAt = lastKeyAt
        litterFrom = lastKeyAt
        sentBlank = true                // (phần dọn đi ngay sau nó)
        // (Chữ cái của lần dò vừa chốt: ô đã đổi thêm, đọc nữa không cho biết gì — nhưng trang báo chậm thì nó còn có thể hiện ra một mình.)
        if ownEcho || reading { interrupted() }
        if ownEcho, !late.contains(own) { late.append(own) }
    }
    /// Trong ô có đúng những thứ xterm.js giữ lại, mà chưa biết chắc ô là gì: là nó, hoặc ô giữ chữ mà trang chưa kịp báo chữ vừa gõ; hay đã biết ô
    /// nuốt phím nhưng chưa biết loại nào (`kindUnknownSince`). (Theo lần xem ô gần nhất.)
    public var maybeXterm: Bool { !lettersSeen && (kindUnknownSince != nil || (!keepsSome && looksKept)) }
    private var looksKept = false
    /// Ở phím đang xử lý ô trống trơn, mà lần xem trước nó có đúng chữ đã gõ: trang vừa tự xoá nó. (Chữ bộ gõ đưa hiện ra rồi mất ở wterm thì
    /// không: nó đi kèm ký tự xoá.)
    public private(set) var wiped = false
    private var hadText = false
    private static let blank: UInt16 = 0x200b
    /// Bộ gõ đã đưa một ký tự như thế vào ô từ lúc được gắn (dọn của một lần sửa đúng cả hai khả năng, lần dò lúc nghỉ tay, xoá một vùng).
    private var sentBlank = false
    public mutating func gaveBlank() { sentBlank = true }
    /// Ô trống, và chưa gì được gõ vào nó từ lần cuối biết chắc.
    public var untouched: Bool { looksEmpty && xterm.untouched && !latched }
    /// Chữ trong ô vừa đổi theo cách không tính được (phím không ra chữ, click, chữ đưa ngoài phím).
    /// `moves`: phím chỉ dời con trỏ — ở ô còn rỗng thì nó không làm gì cả.
    public mutating func changedOtherwise(moves: Bool = false) {
        if moves, xterm.untouched { return }
        sequence = []
        sinceEnter = false
        sinceEmpty = emptyAtKey && xterm.untouched
        xterm.replaced()
    }

    /// BẰNG CHỨNG CON TRỎ, không phải gửi gì cho trang: chữ đã gõ vào mà ô vẫn trống, trong khi con trỏ trên màn hình dời sang phải — ô nhập ẩn đi theo
    /// con trỏ của một terminal vẽ trong trang (xterm.js: sau mỗi lần terminal in lại; fx.sh: mỗi lần nhận chữ của bộ gõ). Ô giữ chữ thì chữ và chỗ con
    /// trỏ tới trong cùng một lần báo của trang (`IMEContentObserver`), nên không bao giờ thấy con trỏ dời mà chữ chưa có quá một nhịp vẽ.
    /// `empty`: ngay sau khi đọc chỗ con trỏ, bộ đệm vẫn cho thấy ô trống. Trả về `.swallow` nếu vừa đủ bằng chứng.
    public mutating func caretSeen(x: Double, y: Double, height: Double, empty: Bool, now: Double) -> Verdict? {
        guard empty, !echoShown, !kept, !latched, !probing, !reading, !lettersSeen, height > 0 else {
            home = nil
            strayedAt = nil
            return nil
        }
        guard let from = home, abs(from.height - height) < 0.5, abs(from.y - y) < 1, (-0.5...600).contains(x - from.x) else {
            home = (x, y, height)
            strayedAt = nil
            return nil
        }
        guard x - from.x >= 2 else {
            strayedAt = nil
            return nil
        }
        guard let since = strayedAt else {
            strayedAt = now
            return nil
        }
        guard now - since >= Self.straySettle else { return nil }
        home = nil
        strayedAt = nil
        apply(.swallow)
        return .swallow
    }

    /// Ở phím đang xử lý: ô được gõ kiểu terminal (bằng chứng còn hiệu lực, bộ đệm vẫn rỗng, không có gì đang soạn).
    public var swallowed: Bool { latched && emptyAtKey && !probing }

    /// Ô nhiều phần vẫn là terminal vừa có bằng chứng (hết chỉ vì ⏎ / ngừng gõ), chưa có bằng chứng mới và chưa thấy nó giữ
    /// chữ. Ở ô như vậy lần sửa đầu của từ không đi đường nào cả: phím đi nguyên văn, có kết luận thì từ được sửa lại ngay ở
    /// phím kế tiếp (`Session.webEdit`) — gửi chữ thay kiểu ô web vào terminal là thêm rác lên dòng lệnh. (Trong ô chỉ có những thứ xterm.js giữ lại —
    /// chữ hoa đầu dòng lệnh mới, dấu cách — thì cũng vậy.)
    public var likely: Bool { suspect && !latched && !kept && (emptyAtKey || maybeXterm) }

    /// Ở phím đang xử lý bộ đệm rỗng và ô chưa từng cho thấy nó giữ chữ: có thể là ô nuốt phím. Chưa phải bằng chứng gì — ô
    /// thường đang rỗng, hay trang chưa kịp báo, cũng vậy: phiên gõ vẫn đi đường ô web, nhưng nhớ lại để sửa nếu sau đó có
    /// bằng chứng (`Session.webFieldSwallows`).
    public var looksEmpty: Bool { emptyAtKey && !kept && !probing }
    /// Giữa hai phím, ô vừa được đọc lại (`TextClient.webLookAgain`): nó đã có chữ thì không còn trông như trống nữa.
    public mutating func lookedAgain(empty: Bool?) {
        if empty == false, !probing, !ownEcho { emptyAtKey = false }
    }

    /// Ô đã cho thấy nó GIỮ chữ kể từ lần bộ gõ được gắn vào (GTVInput: chỗ con trỏ của ô này không phải chỗ một terminal).
    public var keeping: Bool { kept }

    /// Ô có bằng chứng nuốt phím trong chính lần gắn này (còn hiệu lực, hay vừa hết vì ⏎ / ngừng gõ / click): lúc bộ gõ rời
    /// ô, chỗ con trỏ đang đứng là chỗ của terminal ấy (GTVInput nhớ nó — `GeckoTerminalPlaces`).
    public var provenHere: Bool { (latched || suspect) && !kept }
    /// … và đã thấy chữ bộ gõ đưa vào nó hiện ra rồi mất: loại tự xoá trắng ô nhập (wterm — fx.sh). Chỉ biết là terminal nhờ con trỏ của nó dời đi thì chưa rõ loại nào,
    /// mà soạn hộ chữ cái đầu ở xterm.js không cho biết gì: nó nằm lại trong ô như ở ô thường, và từ ấy nằm nguyên phím ("ls", ⏎, sang ứng dụng khác, về gõ "chaof").
    public var clearsHere: Bool { provenHere && !keepsSome && (clearsItself || vanished) }
    private var vanished = false

    /// Bằng chứng CHẮC ô này là terminal tự xoá trắng ô nhập: chữ cái của lần dò hiện ra một mình rồi mất, trong khi các chữ gõ trước nó trên cùng dòng cũng không có ở đó — ô giữ
    /// chữ mà trang tự xoá thì phải xoá đúng hai lần giữa một từ. Focus sang ô khác thì Gecko luôn gắn lại bộ gõ, nên tới lúc đó nó vẫn là ô này: ⏎, ngừng gõ, click không làm mất
    /// bằng chứng nữa. (Trang chậm hơn tay gõ thì lần dò ở dòng sau không bao giờ kịp: mọi dòng sau ⏎ đầu tiên nằm nguyên phím.) Ô cho thấy một chữ thường là hết.
    private var solid = false

    /// Bỏ mọi thứ đã biết về ô (bộ gõ vừa rời ô / được gắn lại: focus đã sang ô khác).
    public mutating func focusMayHaveMoved() {
        solid = false
        home = nil
        strayedAt = nil
        latched = false
        reading = false
        kept = false
        suspect = false
        attempts = 0
        inquiring = false
        calm = false
        sawAlone = false
        aloneAtEnd = false
        sawAhead = false
        aheadAtEnd = false
        ownEcho = false
        late = []
        rawEmptyAt = nil
        quietUntil = -.infinity
        askedOnce = false
    }

    /// Có việc thường đi kèm đổi focus ở ứng dụng khác (click, chuột dời chỗ, phím tắt ⌘, phím bộ gõ không thấy) mà bộ gõ
    /// KHÔNG bị gắn lại: ở Gecko đó vẫn là ô cũ (xem đầu file) — bằng chứng thôi dùng, ô còn là "nhiều phần vẫn là terminal".
    public mutating func disturbed(now: Double? = nil) {
        if let now { emptierAt = now }
        stained = nil
        lapse()
    }

    /// Một lần dò vừa không cho kết luận "nuốt phím".
    private mutating func probeWasNotASwallow() { eagerQuietPending = true }

    private mutating func stamp(_ now: Double) {
        guard eagerQuietPending else { return }
        eagerQuietPending = false
        eagerQuietUntil = now + Self.eagerQuiet
    }

    /// Bằng chứng hết vì một lý do không kèm dấu hiệu focus đổi (⏎, ngừng gõ lâu).
    private mutating func lapse() {
        if solid, latched, !kept { return }
        let likely = latched || suspect
        let keeping = kept || calm
        // (Chữ đã vào ô từ trước ⏎ mà ô chưa từng hiện chữ nào: điều ấy vẫn đúng ở dòng sau — chữ cái ĐẦU của nó đã được soạn hộ, không đợi chữ thứ hai.)
        let entered = keeping || lettersSeen ? nil : rawEmptyAt
        focusMayHaveMoved()
        suspect = likely
        calm = keeping && !likely
        rawEmptyAt = entered
        slowPage = missedLast
    }

    /// Chữ cái của lần dò vừa chốt, chừng nào bộ đệm còn có thể đang cho thấy nó một mình trong ô (trang chưa báo gì sau lần
    /// chốt). GTVInput đọc đầu ô ở đầu mỗi phím và báo cho `keyBegan(ownAlone:)`.
    public var echoOwn: String? { ownEcho ? own : late.last }
    /// `head` (cả ô chỉ có chừng ấy) là chữ cái của một lần dò mà trang chưa báo gì từ lúc nó được chốt.
    public func echoes(_ head: String) -> Bool { (ownEcho && head == own) || late.contains(head) }
    /// Các chữ cái ấy, sau khi đã qua một phím mà ô vẫn trống: trang báo chậm thì chúng còn hiện ra một mình sau lúc này. Quên chúng thì lúc ấy trông như ô giữ
    /// chữ ("tie6êê" ở terminal trên trang báo chậm).
    private var late: [String] = []
    /// Ở đầu phím đang xử lý trong ô có chữ (dù chỉ là chữ cái ấy): "con trỏ dời mà ô vẫn trống" (`caretSeen`) không dùng được — ở ô thường trên trang chậm, chữ cái
    /// ấy có thể chính là chữ vừa gõ đã vào ô.
    private var echoShown = false

    /// Một phím vừa tới (chưa xử lý). `cacheEmpty`: bộ đệm báo ô không có chữ nào, không có gì đang soạn, không vùng chọn;
    /// nil: trình duyệt không trả lời câu hỏi về vùng chọn — không biết gì ở phím này (không gõ kiểu terminal, không coi là ô
    /// giữ chữ).
    /// `ownAlone`: trong ô chỉ có đúng chữ cái của lần dò vừa chốt (`echoOwn`) — trang chưa báo gì sau lần chốt: ô nuốt phím
    /// thì sắp xoá nó, ô thường thì giữ. Chưa nói được gì thêm: với mọi câu hỏi khác ô vẫn là "rỗng" (ô không bị coi là "đã
    /// cho thấy chữ"), phím này không dò thêm, và phím sau xem lại.
    /// `caretAhead`: ô rỗng theo bộ đệm mà trình duyệt báo con trỏ đứng SAU đầu ô (chỗ nó tự tính sau lần chốt gần nhất,
    /// trang chưa báo gì — xem đầu file); false: con trỏ ở đầu ô; nil: không biết.
    /// Trả về `.swallow` nếu chính phím này mang lại bằng chứng: chữ cái ấy đã được thấy một mình trong ô — hay con trỏ đã
    /// được thấy đứng sau đầu ô lúc ô rỗng —, giờ ô rỗng và con trỏ ở đầu ô, và từ đó tới giờ (không quá `pendingFor`) chỉ có
    /// CHỮ CÁI được gõ thêm (không ⌫, không ⏎, không dấu cách / dấu câu, không click, không đổi chế độ gõ).
    @discardableResult
    public mutating func keyBegan(cacheEmpty: Bool?, ownAlone: Bool = false, caretAhead: Bool? = nil, now: Double) -> Verdict? {
        stamp(now)
        wiped = false
        gapBefore = now - lastKeyAt
        var waited = aloneAtEnd && now - aloneAt <= Self.pendingFor
        var waitedAhead = aheadAtEnd && now - aheadAt <= Self.pendingFor
        aloneAtEnd = false
        aheadAtEnd = false
        if now - lastKeyAt > Self.idleLimit {
            lapse()
            waited = false          // ngừng gõ lâu: ô rỗng lúc này không còn nói được gì về chữ cái ấy
            waitedAhead = false
        }
        lastKeyAt = now
        caretKnown = false
        guard let cacheEmpty else {
            emptyAtKey = false
            aloneAtEnd = waited
            aheadAtEnd = waitedAhead
            return nil
        }
        echoShown = !cacheEmpty
        if !cacheEmpty, ownAlone, ownEcho || !late.isEmpty {
            emptyAtKey = true
            aloneAtEnd = waited
            return nil
        }
        // (Ô vẫn trống mà con trỏ còn ở chỗ trình duyệt tự tính: trang chưa báo gì từ lần chốt.)
        if cacheEmpty, caretAhead == true {
            if ownEcho, !late.contains(own) { late.append(own) }
        } else {
            late = []
        }
        ownEcho = false
        emptyAtKey = cacheEmpty
        // (Ô của xterm.js mà lần sửa của bộ gõ vừa lấy đi hết chữ nó giữ thì cũng trống.)
        // (Ô đã biết là của xterm.js: "rỗng" ở đây chỉ là không có gì mới, dòng lệnh vẫn nguyên.)
        wiped = cacheEmpty && !keepsSome && !latched && caretAhead == false && hadText && (lettersSeen || (!xterm.unknown && !xterm.kept.isEmpty))
        if wiped {                                      // (ô trống thật: chữ gõ trước đó không còn là thứ nó phải có, và nó đã cho thấy chữ)
            xterm.forget()
            xtermUnsure = false
            rawEmptyAt = nil
            bothAt = nil
            showedAll()
        }
        guard cacheEmpty else {
            // (Mới chỉ thấy chữ hoa, dấu cách: ô nhập ẩn của xterm.js cũng giữ chúng.)
            if !maybeXterm { keeps() }
            return nil
        }
        hadText = false
        caretKnown = caretAhead != nil
        if waited, !kept, !latched { return letterVanished() }
        // Con trỏ lúc trước còn ở chỗ trình duyệt tự tính, giờ ở đầu ô mà ô vẫn trống, và từ đó chỉ có chữ được đưa vào: trang vừa nhận một phần soạn của bộ gõ (chữ dò, hay phần dọn của
        // lần sửa đúng cả hai khả năng) rồi bỏ nó. Ô giữ chữ thì báo chữ về, không báo một ô trống.
        let returned = aheadLast && caretAhead == false
        aheadLast = caretAhead == true
        if returned, !kept, !latched, !lettersSeen, !emptiedUnseen, rawEmptyAt != nil || bothAt != nil { return letterVanished() }
        if caretAhead == true {
            // Vẫn "đã chốt, trang chưa báo gì": chờ tiếp (trong hạn), chưa có gì mới.
            aheadAtEnd = waitedAhead
            return nil
        }
        guard waitedAhead, caretAhead == false, !kept, !latched else { return nil }
        return letterVanished()
    }

    /// Chữ cái của lần dò đã vào ô rồi không còn ở đó nữa.
    private mutating func letterVanished() -> Verdict? {
        missedLast = false
        vanishes += 1
        guard !emptiedUnseen || vanishes > 1 else { return nil }
        let earlier = rawEmptyAt.map { ownAt - $0 >= Self.secondKeyGap } ?? false
        apply(.swallow)
        vanished = true
        solid = earlier && !keepsSome
        return .swallow
    }

    /// Một phím vừa tới lúc chữ cái của lần dò còn đang soạn; GTVInput đã chốt chữ ấy ngay trong phím này rồi đọc đầu ô
    /// (`head`, như ở `read`). Trong ô có chữ khác: ô giữ chữ. Chỉ có đúng chữ cái ấy: trang đã nhận phần soạn — đầu phím sau
    /// cho biết ô có giữ nó không (`keyBegan`), miễn là phím này chỉ gõ THÊM chữ. Không có gì: trang chưa xử lý tới phần
    /// soạn — lần dò bỏ, không tính là một lần lỡ. Gecko coi phím này là phím của bộ gõ: nó không được gõ kiểu terminal
    /// (chuỗi có ký tự xoá chỉ đi được khi trong phím không có gì vừa soạn).
    /// `caretAhead`: như ở `read` — đọc ngay sau khi chốt.
    @discardableResult
    public mutating func keyBeganDuringProbe(head: String? = nil, caretAhead: Bool? = nil, now: Double) -> Verdict? {
        stamp(now)
        gapBefore = now - lastKeyAt
        lastKeyAt = now
        probing = false
        reading = false
        sawAlone = false
        sawAhead = false
        caretKnown = false
        let head = head ?? ""
        if !head.isEmpty, head != own {
            apply(.keeping)
            emptyAtKey = false
            return .keeping
        }
        aloneAtEnd = !head.isEmpty
        aloneAt = now
        // Ô rỗng, con trỏ đứng sau đầu ô: đã chốt, trang chưa báo gì — phím sau thấy ô rỗng mà con trỏ về đầu ô là bằng chứng.
        aheadAtEnd = head.isEmpty && caretAhead == true && caretProof
        aheadAt = now
        ownEcho = true              // chữ cái vừa được chốt: trang có thể báo nó về (một mình trong ô) sau lúc này
        emptyAtKey = true
        askedOnce = false           // (bị phím này cắt ngang: không có kết luận từ nó thì còn dò lần khác)
        if rawEmptyAt == nil { rawEmptyAt = now }      // chữ vừa chốt là một ký tự thường vào ô còn rỗng
        return nil
    }

    /// Như phần đọc đầu ô của `keyBeganDuringProbe`, cho phím chốt chữ dò ở CUỐI phím.
    @discardableResult
    public mutating func probeShown(head: String?, caretAhead: Bool?, now: Double) -> Verdict? {
        let head = head ?? ""
        if !head.isEmpty, head != own {
            apply(.keeping)
            emptyAtKey = false
            return .keeping
        }
        aloneAtEnd = !head.isEmpty
        aloneAt = now
        aheadAtEnd = head.isEmpty && caretAhead == true && caretProof
        aheadAt = now
        return nil
    }

    /// Phím đang xử lý sắp đi thẳng vào ô (phiên gõ không giữ, không sửa gì), ký tự của nó là `ch` — một CHỮ CÁI, hay một
    /// DẤU CÁCH: bộ gõ có nên SOẠN chính ký tự đó thay vì trả phím cho ứng dụng không. Trả về thời gian để nó nằm trong ô rồi
    /// chốt (giây); nil: phím đi thẳng như thường. `eager`: con trỏ của ô nằm đúng chỗ một terminal vẽ trong trang đã biết;
    /// `asked`: ở phím này phiên gõ tới lần sửa đầu của một từ lúc bộ đệm còn rỗng.
    /// Dấu cách chỉ được soạn khi đang cần kết luận cho một từ vừa sửa ở ô còn rỗng (`inquiring` — từ kết thúc ngay sau lần
    /// sửa: "a1 "); phím tới sát phím trước (gõ lăn, dưới `rollGap`) không được soạn: phím kế tiếp nhiều phần cũng tới trong
    /// lúc nó còn đang soạn, mà Gecko coi phím tới lúc đang soạn là phím của bộ gõ (phím dấu không gõ kiểu terminal được
    /// trong phím đó).
    /// `bothWays`: mọi lần sửa gửi được theo cách đúng cho cả terminal lẫn ô thường (`Session.webReplace`) — gõ đúng mà không cần biết ô là gì, nên không phím
    /// dấu nào phải đợi. Nhưng ngay sau ⏎ thì không gửi như vậy được nữa (trang đứng hình thì phần dọn theo vị trí xoá cả dòng trên), phải biết ô là gì: soạn hộ
    /// đúng MỘT chữ cái, ở dòng chưa có kết luận, khi chữ đã vào ô lâu hơn hai khung hình mà ô vẫn trống (ô thường thì đã báo).
    /// `late`: từ lúc phím được bấm tới giờ (giây) — máy nghẽn thì mỗi câu hỏi ăn bớt khoảng trống trước phím kế tiếp.
    public mutating func probeWanted(_ ch: String, eager: Bool, asked: Bool = false, bothWays: Bool = false, late: Double = 0, now: Double) -> Double? {
        // (`ownEcho`: chữ cái của lần dò trước có thể còn hiện một mình trong bộ đệm — lần dò mới sẽ đọc nhầm nó. `lettersSeen`: Gecko gắn
        // lại bộ gõ mỗi lần focus đổi, nên ô đã giữ chữ thường thì tới lúc đó vẫn là ô ấy.)
        guard !latched, !probing, !reading, !kept, !lettersSeen, !aloneAtEnd, !ownEcho, emptyAtKey, now >= quietUntil,
              gapBefore >= Self.rollGap else { return nil }
        // Vừa có phím làm RỖNG được một ô thường (⏎ ở ô chat): trang chậm thì ô ấy bị xoá SAU khi chữ cái của lần dò đã vào — chữ hiện ra
        // rồi mất y như ở terminal.
        guard suspect || now - wipeAt >= Self.caretSettle else { return nil }
        let stale = rawEmptyAt.map { now - $0 >= Self.secondKeyGap } ?? false
        // Ô đã có lần được thấy là terminal tự xoá trắng, mà lần dò trước chẳng thấy gì (trang chậm): được dò thêm, và để chữ nằm tới phím kế tiếp (`patientDwell`). Ô chưa biết là gì thì
        // không: phím kế tiếp hay là phím dấu, mà trong phím chốt chữ dò thì không sửa được gì (đo trên bộ mô phỏng: đúng thêm ở trang chậm, đổi lại có từ bị lặp chữ).
        let patient = (missedLast || slowPage) && suspect && (clearsItself || vanished)
        if bothWays, patient, ch != " " {
        } else if bothWays {
            // (Không đủ chỗ trước phím kế tiếp thì để chữ cái sau: phím ấy tới lúc chữ còn đang soạn thì không sửa ngay trong nó được. Đủ chỗ thì soạn ngay: gõ đều tay
            // thì chữ cái nào cũng chừng ấy chỗ, đòi rộng hơn là hết dòng vẫn chưa biết ô là gì và từ đầu của dòng sau ⏎ nằm nguyên phím.)
            guard ch != " ", !askedOnce, stale || bothAt.map({ now - $0 >= Self.secondKeyGap }) ?? false else { return nil }
            guard gapBefore >= Self.dwell[0] + 0.008 + 1.3 * late else { return nil }
            askedOnce = true
        } else if ch == " " {
            guard inquiring else { return nil }
        } else {
            guard inquiring || asked || suspect || stale || (eager && !calm && now >= eagerQuietUntil) else { return nil }
        }
        (probing, probedHere) = (true, true)
        own = ch
        ownAt = now
        sawAlone = false
        aloneAtEnd = false
        sawAhead = false
        aheadAtEnd = false
        // Bằng chứng con trỏ: ô rỗng lúc bắt đầu, và không có việc nào có thể làm RỖNG một ô thường (⌫, ⏎, phím không ra chữ,
        // click) vừa xảy ra — lần báo "ô rỗng, con trỏ về đầu ô" của việc đó có thể còn trên đường tới. Ô vừa có bằng chứng
        // nuốt phím trong chính lần gắn này (`suspect`) thì không có lần báo nào như vậy.
        // Con trỏ lúc bắt đầu ở đầu ô hay còn ở chỗ Gecko tự tính sau một lần chốt TRƯỚC (trang chưa báo gì từ đó: nó xử lý
        // phần soạn và lần chốt ấy trong cùng một nhịp) đều được: lần chốt này lại đặt con trỏ ra sau chữ (không bao giờ là
        // đầu ô), nên sau đó con trỏ ở đầu ô vẫn chỉ có thể do trang báo.
        caretProof = caretKnown && !emptiedUnseen && (suspect || now - emptierAt >= Self.caretSettle)
        // (Phím kế tiếp tự chốt nó. Chốt sớm hơn thì trang nhận phần soạn và lần chốt trong cùng một nhịp, không bao giờ có gì để thấy.)
        if patient { return Self.patientDwell }
        // Phím kế tiếp nhiều phần không tới sớm hơn nhịp vừa rồi: chốt trước lúc đó.
        return min((slowPage ? Self.slowDwell : Self.dwell)[min(attempts, Self.dwell.count - 1)], max(0.012, gapBefore * 0.6))
    }

    /// Tay đang nghỉ giữa dòng, ở một ô đã nhận một lần sửa đúng cả hai khả năng mà vẫn chưa cho thấy chữ nào, sau một lần dò chẳng thấy gì — trang chậm hơn tay gõ, chỉ lúc này nó mới đuổi
    /// kịp. Bộ gõ soạn một ký tự không bề rộng (`blankOwn`, như phần dọn của chính lần sửa ấy) rồi bỏ đi: ô giữ chữ thì lúc đó phải có cả các chữ đã gõ; ô chỉ có đúng nó, hay trống lại,
    /// là ô nuốt phím. Trả về thời gian để nó nằm trong ô (giây); nil: không dò. `caretAhead`: con trỏ đang ở chỗ trình duyệt tự tính (lần sửa ấy để lại).
    public mutating func restProbe(caretAhead: Bool?, now: Double) -> Double? {
        guard !latched, !probing, !reading, !kept, !lettersSeen, !keepsSome, !maybeXterm, emptyAtKey, missedLast || slowPage, bothAt != nil, !emptiedUnseen, caretAhead == true,
              restTries < Self.restDwell.count else { return nil }
        restTries += 1
        (probing, probedHere) = (true, true)
        own = Self.blankOwn
        sentBlank = true
        ownAt = now
        sawAlone = false
        aloneAtEnd = false
        sawAhead = false
        aheadAtEnd = false
        caretProof = true
        return Self.restDwell[restTries - 1]
    }
    public static let blankOwn = "\u{200B}"
    /// Nghỉ ngần này giây sau phím cuối thì dò lần thứ nhất, thứ hai…; và để ký tự ấy nằm trong ô bao lâu.
    public static let restAfter: [Double] = [0.2, 0.25, 0.4], restDwell: [Double] = [0.06, 0.13, 0.25]
    /// Số lần đã dò như vậy ở dòng này.
    public private(set) var restTries = 0

    /// Trong lúc chữ cái còn đang soạn, bộ đệm cho thấy ô có THÊM chữ khác (hai ký tự đầu ô đọc được): ô giữ chữ. GTVInput
    /// chốt chữ cái ngay sau lời gọi này.
    @discardableResult
    public mutating func probeSawOtherText() -> Verdict? {
        guard probing else { return nil }
        apply(.keeping)
        return .keeping
    }

    /// Phím vừa xử lý xong. `letter`: phím đưa vào ô đúng một chữ cái. `asked`: ở phím này phiên gõ tới lần sửa đầu của một
    /// từ lúc bộ đệm còn rỗng — dù phím đã đi đường nào (thay chữ kiểu ô web, giữ lại chờ trang, đi nguyên văn), cần kết luận
    /// về ô: chữ cái kế tiếp được soạn.
    /// `emptier`: phím có thể làm RỖNG một ô thường (⌫, ⏎, ⇥, ⎋, phím tắt — xem `caretSettle`); nil: suy từ `kind` (⏎ và mọi
    /// phím không ra chữ). Phím mũi tên / Home / End không làm rỗng ô nào: GTVInput báo false cho chúng.
    /// `held`: phím ra chữ mà bộ gõ giữ lại, chưa đưa gì vào ô.
    public mutating func keyEnded(_ kind: KeyKind, letter: Bool = false, held: Bool = false, unseen: Bool = false, asked: Bool = false,
                                  emptier: Bool? = nil, now: Double) {
        stamp(now)
        let wipes = emptier ?? (kind == .other || kind == .lineEnd)
        if wipes { wipeAt = now }
        if kind == .lineEnd { (enterAt, restTries) = (now, 0) }
        if unseen || wipes { emptierAt = now }
        if wipes, owesText { (emptiedUnseen, vanishes) = (true, 0) }
        if unseen || wipes || kind == .other || kind == .lineEnd { aheadLast = false }
        if unseen || kind == .other || kind == .lineEnd { lapse() }
        // Chữ cái của lần dò đang chờ phím kế tiếp cho biết: chỉ một CHỮ CÁI gõ thêm mới chắc không làm ô thường tự bỏ chữ đang
        // có (⌫ xoá nó; dấu cách / dấu phẩy làm ô nhập thẻ, ô người nhận… gom chữ thành thẻ rồi tự xoá trắng). Phím dấu còn bị giữ lại (`held`) thì ô chưa
        // nhận gì cả: bỏ bằng chứng ở đó thì lần sửa đang nợ được gửi như ở ô thường — "xaaus" ở fx.sh, "s" tới lúc "u" còn đang soạn, từng ra "xâuấu".
        if !(kind == .rawText && letter), !(held && kind == .keepsFocus) {
            aloneAtEnd = false
            aheadAtEnd = false
        }
        switch kind {
        case .rawText:
            // Ký tự thường vừa đi thẳng vào ô đang rỗng, chưa có kết luận gì: chữ cái sau đó mà bộ đệm vẫn rỗng thì được soạn.
            if emptyAtKey, !kept, !latched, !probing, rawEmptyAt == nil { rawEmptyAt = now }
        case .keepsFocus:
            // ⌫, lần thay chữ giữa từ: ô vừa đổi theo cách khác — "bộ đệm rỗng sau một ký tự đi thẳng" không còn nói được gì.
            if !asked { rawEmptyAt = nil }
        case .chunk, .lineEnd, .other:
            break
        }
        if asked, !latched, !kept, kind != .lineEnd, kind != .other { inquiring = true }
    }

    /// GTVInput vừa chốt chữ cái của lần dò (hết `dwell`): từ đây đọc đầu ô (`read`).
    public mutating func probeCommitted() {
        guard probing else { return }
        probing = false
        ownEcho = !kept
        reading = !kept                       // đã thấy chữ khác ngay lúc đang soạn thì không còn gì để đọc
        sawAlone = false
        sawAhead = false
    }

    /// Đầu ô, đọc sau khi chữ cái của lần dò đã được chốt: hai ký tự đầu nếu ô có từ hai ký tự, không thì ký tự duy nhất
    /// (nil / rỗng: không đọc được chữ nào). `empty`: bộ đệm khẳng định ô rỗng (con trỏ ở đầu ô, không vùng chọn, không gì
    /// đang soạn) — không đọc được chữ mà không có lời khẳng định ấy thì là trình duyệt chưa trả lời, không phải ô rỗng.
    /// `caretAhead`: ô rỗng theo bộ đệm mà trình duyệt báo con trỏ đứng SAU đầu ô — chỗ nó tự tính lúc bộ gõ chốt, trang
    /// chưa báo gì; false: con trỏ ở đầu ô; nil: không biết.
    public mutating func read(head: String?, empty: Bool = true, caretAhead: Bool? = nil) -> Verdict? {
        guard reading else { return nil }
        let head = head ?? ""
        if head.isEmpty {
            guard empty else { return nil }
            // Đã thấy chữ của mình một mình trong ô mà giờ ô rỗng: trang nhận chữ xong tự bỏ nó khỏi ô.
            if !sawAlone {
                if caretAhead == true {
                    // Đã chốt, trang chưa báo gì (con trỏ còn ở chỗ Gecko tự tính).
                    if caretProof { sawAhead = true }
                    return nil
                }
                // Ô rỗng, con trỏ ở đầu ô, SAU lần chốt: lúc chốt Gecko đã tự đặt con trỏ ra sau chữ, nên chỉ một lần báo của
                // trang mới đưa được nó về đầu ô — trang đã nhận chữ (con trỏ của nó từng rời đầu ô) rồi bỏ chữ đi. Không cần
                // đã ĐỌC được trạng thái ở giữa: trang báo theo nhịp vẽ, lần báo ấy có khi tới trước cả lần đọc đầu tiên
                // (xem đầu file). Chỉ khi lần dò bắt đầu lúc ô rỗng và không có việc nào vừa có thể làm rỗng một ô thường
                // (`caretProof`).
                guard caretProof, caretAhead == false else { return nil }
            }
            reading = false
            return letterVanished()
        }
        if head == own {
            sawAlone = true
            return nil
        }
        // (Ký tự không bề rộng của phần dọn một lần sửa trước, trang chậm giờ mới báo: của bộ gõ, không phải chữ ô giữ lại.)
        if head.utf16.allSatisfy({ $0 == Self.blank }) { return nil }
        reading = false
        apply(.keeping)
        return .keeping
    }

    /// Đã đọc hết các mốc (hay một phím vừa tới). Chữ của mình còn một mình trong ô: ô giữ nó, hoặc trang chưa xử lý tới lần
    /// chốt — đầu phím kế tiếp cho biết (`keyBegan`). Chưa từng thấy gì: lần thử sau — ở chữ cái kế tiếp — để phần soạn nằm
    /// lâu hơn; thử hết các mức thì nghỉ `backoff`.
    public mutating func readsEnded(now: Double) {
        guard reading else { return }
        reading = false
        if sawAlone {
            sawAlone = false
            aloneAtEnd = true
            aloneAt = now
        } else {
            // Con trỏ còn đứng sau đầu ô lúc hết các lần đọc: trang chưa báo gì — đầu phím kế tiếp xem lại (`keyBegan`); lần
            // thử này vẫn tính là chưa có kết luận.
            if sawAhead {
                aheadAtEnd = true
                aheadAt = now
            }
            sawAhead = false
            missed(now: now)
        }
    }

    private mutating func missed(now: Double) {
        missedLast = true
        probeWasNotASwallow()
        attempts += 1
        if attempts >= Self.dwell.count {
            attempts = 0
            quietUntil = now + Self.backoff
        }
    }

    /// GTVInput vừa chốt chữ cái đang soạn vì chính bộ gõ sắp đưa chữ khác vào ô: lần thử này bỏ, không kết luận gì, không
    /// tính là một lần lỡ.
    public mutating func interrupted() {
        probing = false
        reading = false
        sawAlone = false
        aloneAtEnd = false
        sawAhead = false
        aheadAtEnd = false
        ownEcho = true              // chữ cái vừa được chốt: trang có thể báo nó về (một mình trong ô) sau lúc này
    }

    /// Bộ gõ vừa được gắn vào một ô (focus đã sang ô khác): bỏ mọi thứ đã biết về ô cũ. Riêng hạn "không soạn sớm"
    /// (`eagerQuiet`) được giữ: trang chậm thì ô nào của nó cũng chậm.
    public mutating func reattached() {
        let quiet = (eagerQuietUntil, eagerQuietPending), typed = max(lastKeyAt, typedBefore)
        let owed = !lettersSeen && !keepsSome && !clearsItself && !latched && (owedBefore || !xterm.whole.isEmpty)
        // (Ô mới, hay vẫn ô ấy: chữ đầu gõ vào sau lần gắn này được tin như ở mọi ô vừa mở — không thì bấm lại vào fx.sh trên máy chậm, từ đầu nằm nguyên "cu5": IME Lab 51595236342.)
        let unseen = owesText && emptiedUnseen
        self = GeckoSwallowWatch()
        (eagerQuietUntil, eagerQuietPending) = quiet
        typedBefore = typed
        owedBefore = owed
        emptiedUnseen = unseen
    }

    /// Bộ gõ rời ô / bị yêu cầu chốt lúc chữ cái của lần dò còn đang soạn hay đang đọc: bỏ, không kết luận gì.
    public mutating func abandoned() {
        probing = false
        focusMayHaveMoved()
    }

    private mutating func apply(_ verdict: Verdict) {
        switch verdict {
        case .swallow:
            latched = true
            showedAll()
            inquiring = false
            attempts = 0
            rawEmptyAt = nil
            sawAlone = false
            aloneAtEnd = false
            sawAhead = false
            aheadAtEnd = false
            ownEcho = false         // vừa thấy ô rỗng: chữ cái của lần dò không còn hiện trong bộ đệm nữa
            late = []
        case .keeping:
            probeWasNotASwallow()
            keeps()
        }
    }

    private mutating func keeps() {
        latched = false
        reading = false
        suspect = false
        inquiring = false
        sawAlone = false
        aloneAtEnd = false
        sawAhead = false
        aheadAtEnd = false
        ownEcho = false
        late = []
        rawEmptyAt = nil
        kept = true
    }
}
