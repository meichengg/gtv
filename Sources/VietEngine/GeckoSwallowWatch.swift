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
/// THẤY BẰNG HAI CÁCH. (1) Đọc được đúng chữ ấy một mình ở đầu ô, rồi ô rỗng lại — như trên. Cách này phải bắt đúng lúc: hai
/// lần trang báo về (đang soạn, rồi đã xoá trắng) có khi tới sát nhau hơn nhịp đọc, bộ gõ không lần nào đọc trúng trạng
/// thái ở giữa (IME Lab 50118193858 / 50118185040: 260 lần như vậy trong 770 lần dò). (2) CON TRỎ: ngay lúc bộ gõ chốt, Gecko
/// tự tính con trỏ = chỗ bắt đầu + độ dài chữ vừa chốt và trả lời bằng số đó (`IMEInputHandler::DispatchCompositionCommitEvent`:
/// "emulate the selection after committing composition") cho tới khi TRANG báo vùng chọn đổi. Ô rỗng theo bộ đệm mà con trỏ
/// đứng sau đầu ô (`caretAhead`) là đúng trạng thái "đã chốt, trang chưa báo gì"; sau đó ô vẫn rỗng mà con trỏ về đầu ô thì
/// chỉ có thể do trang báo: nó đã nhận chữ (con trỏ từng ở sau chữ) rồi bỏ chữ đi. Dấu vết này Ở LẠI — không phải bắt đúng
/// lúc. Chỉ dùng khi lần dò bắt đầu lúc ô rỗng VÀ con trỏ ở đầu ô (không còn lần báo "con trỏ về đầu ô" nào của một việc
/// trước đó đang trên đường tới), và chỉ khi đã thấy trạng thái "con trỏ đứng sau đầu ô" sau lần chốt này.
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
    /// Các mốc hỏi "ô có thêm chữ khác không" trong lúc chữ cái còn đang soạn (giây kể từ lúc soạn).
    public static let ackSteps: [Double] = [0.003, 0.006, 0.009, 0.013, 0.018, 0.024, 0.031, 0.039, 0.048]
    /// Các mốc đọc lại đầu ô sau khi chốt (giây kể từ lúc chốt; lần đọc đầu tiên là ngay lúc chốt).
    public static let readSteps: [Double] = [0.002, 0.004, 0.007, 0.011, 0.016, 0.024, 0.036]
    /// Một chữ đã đi thẳng vào ô từ ngần này giây mà bộ đệm vẫn rỗng: chữ cái kế tiếp được soạn (trình duyệt chưa có bằng
    /// chứng nào gần đây). Hơn hai khung hình (60 Hz): ô thường hụt một hai khung hình cũng đã kịp báo.
    public static let secondKeyGap = 0.04
    /// Phím tới sau phím trước chưa đầy ngần này giây là gõ lăn: không soạn hộ (xem `probeWanted`).
    public static let rollGap = 0.045
    /// Chữ cái của lần dò còn một mình trong ô lúc hết các lần đọc: "ô rỗng lại" ở đầu một phím sau đó chỉ là bằng chứng
    /// trong ngần này giây (terminal vẽ trong trang xoá ô nhập sau 1–14 ms, lâu nhất đo được 93 ms).
    public static let pendingFor = 0.5
    /// Ngừng gõ lâu hơn thế thì bằng chứng cũ không dùng nữa.
    public static let idleLimit = 3.0
    /// Sau khi thử hết các mức `dwell` mà vẫn chưa kết luận được: nghỉ ngần này giây.
    public static let backoff = 1.0
    /// Sau một việc có thể làm rỗng một ô thường (⌫, ⏎, phím không ra chữ, click, chuột dời chỗ): trong ngần này giây lần dò
    /// không dùng bằng chứng con trỏ (xem `probeWanted`).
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
    /// Chữ cái ấy vừa được chốt, đang đọc lại đầu ô.
    public private(set) var reading = false
    private var emptyAtKey = false
    /// Ở đầu phím đang xử lý ô rỗng VÀ con trỏ ở đầu ô (không phải chỗ Gecko tự tính sau một lần chốt trước).
    private var caretAtStart = false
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
    /// Lúc gần nhất có việc có thể làm rỗng một ô thường (xem `caretSettle`).
    private var emptierAt = -Double.infinity
    /// Lúc một ký tự thường đi thẳng vào ô đang rỗng mà chưa có kết luận gì (ký tự sớm nhất, kể từ lần ô có thể đã đổi).
    private var rawEmptyAt: Double?
    private var quietUntil = -Double.infinity
    /// Không soạn SỚM trước lúc này (`eagerQuiet`). KHÔNG bị xoá khi focus có thể đã đổi: trang chậm thì ô nào của nó cũng
    /// chậm. `eagerQuietPending`: vừa có một lần dò không cho kết luận "nuốt phím" — mốc thời gian lấy ở phím kế tiếp.
    private var eagerQuietUntil = -Double.infinity
    private var eagerQuietPending = false

    public init() {}

    public mutating func reset() { self = GeckoSwallowWatch() }

    /// Ở phím đang xử lý: ô được gõ kiểu terminal (bằng chứng còn hiệu lực, bộ đệm vẫn rỗng, không có gì đang soạn).
    public var swallowed: Bool { latched && emptyAtKey && !probing }

    /// Ô nhiều phần vẫn là terminal vừa có bằng chứng (hết chỉ vì ⏎ / ngừng gõ), chưa có bằng chứng mới và chưa thấy nó giữ
    /// chữ. Ở ô như vậy lần sửa đầu của từ không đi đường nào cả: phím đi nguyên văn, có kết luận thì từ được sửa lại ngay ở
    /// phím kế tiếp (`Session.webEdit`) — gửi chữ thay kiểu ô web vào terminal là thêm rác lên dòng lệnh.
    public var likely: Bool { suspect && !latched && !kept && emptyAtKey }

    /// Ở phím đang xử lý bộ đệm rỗng và ô chưa từng cho thấy nó giữ chữ: có thể là ô nuốt phím. Chưa phải bằng chứng gì — ô
    /// thường đang rỗng, hay trang chưa kịp báo, cũng vậy: phiên gõ vẫn đi đường ô web, nhưng nhớ lại để sửa nếu sau đó có
    /// bằng chứng (`Session.webFieldSwallows`).
    public var looksEmpty: Bool { emptyAtKey && !kept && !probing }

    /// Bỏ mọi thứ đã biết về ô (bộ gõ vừa rời ô / được gắn lại: focus đã sang ô khác).
    public mutating func focusMayHaveMoved() {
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
        rawEmptyAt = nil
        quietUntil = -.infinity
    }

    /// Có việc thường đi kèm đổi focus ở ứng dụng khác (click, chuột dời chỗ, phím tắt ⌘, phím bộ gõ không thấy) mà bộ gõ
    /// KHÔNG bị gắn lại: ở Gecko đó vẫn là ô cũ (xem đầu file) — bằng chứng thôi dùng, ô còn là "nhiều phần vẫn là terminal".
    public mutating func disturbed(now: Double? = nil) {
        if let now { emptierAt = now }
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
        let likely = latched || suspect
        let keeping = kept || calm
        focusMayHaveMoved()
        suspect = likely
        calm = keeping && !likely
    }

    /// Chữ cái của lần dò vừa chốt, chừng nào bộ đệm còn có thể đang cho thấy nó một mình trong ô (trang chưa báo gì sau lần
    /// chốt). GTVInput đọc đầu ô ở đầu mỗi phím và báo cho `keyBegan(ownAlone:)`.
    public var echoOwn: String? { ownEcho ? own : nil }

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
        caretAtStart = false
        guard let cacheEmpty else {
            emptyAtKey = false
            aloneAtEnd = waited
            aheadAtEnd = waitedAhead
            return nil
        }
        if !cacheEmpty, ownAlone, ownEcho {
            emptyAtKey = true
            aloneAtEnd = waited
            return nil
        }
        ownEcho = false
        emptyAtKey = cacheEmpty
        guard cacheEmpty else {
            keeps()
            return nil
        }
        caretAtStart = caretAhead == false
        if waited, !kept, !latched {
            apply(.swallow)
            return .swallow
        }
        if caretAhead == true {
            // Vẫn "đã chốt, trang chưa báo gì": chờ tiếp (trong hạn), chưa có gì mới.
            aheadAtEnd = waitedAhead
            return nil
        }
        guard waitedAhead, caretAhead == false, !kept, !latched else { return nil }
        apply(.swallow)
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
        caretAtStart = false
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
        if rawEmptyAt == nil { rawEmptyAt = now }      // chữ vừa chốt là một ký tự thường vào ô còn rỗng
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
    public mutating func probeWanted(_ ch: String, eager: Bool, asked: Bool = false, now: Double) -> Double? {
        // (`ownEcho`: chữ cái của lần dò trước có thể còn hiện một mình trong bộ đệm — lần dò mới sẽ đọc nhầm nó.)
        guard !latched, !probing, !reading, !kept, !aloneAtEnd, !ownEcho, emptyAtKey, now >= quietUntil,
              gapBefore >= Self.rollGap else { return nil }
        let stale = rawEmptyAt.map { now - $0 >= Self.secondKeyGap } ?? false
        if ch == " " {
            guard inquiring else { return nil }
        } else {
            guard suspect || inquiring || asked || stale || (eager && !calm && now >= eagerQuietUntil) else { return nil }
        }
        probing = true
        own = ch
        sawAlone = false
        aloneAtEnd = false
        sawAhead = false
        aheadAtEnd = false
        // Bằng chứng con trỏ: ô rỗng + con trỏ ở đầu ô lúc bắt đầu, và không có việc nào có thể làm RỖNG một ô thường (⌫, ⏎,
        // phím không ra chữ, click) vừa xảy ra — lần báo "ô rỗng, con trỏ về đầu ô" của việc đó có thể còn trên đường tới.
        // Ô vừa có bằng chứng nuốt phím trong chính lần gắn này (`suspect`) thì không có lần báo nào như vậy.
        caretProof = caretAtStart && (suspect || now - emptierAt >= Self.caretSettle)
        // Phím kế tiếp nhiều phần không tới sớm hơn nhịp vừa rồi: chốt trước lúc đó.
        return min(Self.dwell[min(attempts, Self.dwell.count - 1)], max(0.012, gapBefore * 0.6))
    }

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
    /// `backspace`: phím là ⌫ (làm rỗng được một ô thường — xem `caretSettle`).
    public mutating func keyEnded(_ kind: KeyKind, letter: Bool = false, unseen: Bool = false, asked: Bool = false,
                                  backspace: Bool = false, now: Double) {
        stamp(now)
        if unseen || backspace || kind == .other || kind == .lineEnd { emptierAt = now }
        if unseen || kind == .other || kind == .lineEnd { lapse() }
        // Chữ cái của lần dò đang chờ phím kế tiếp cho biết: chỉ một CHỮ CÁI gõ thêm mới chắc không làm ô thường tự bỏ chữ đang
        // có (⌫ xoá nó; dấu cách / dấu phẩy làm ô nhập thẻ, ô người nhận… gom chữ thành thẻ rồi tự xoá trắng).
        if !(kind == .rawText && letter) {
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
                // Chưa từng thấy chữ của mình, cũng chưa từng thấy con trỏ đứng sau đầu ô: trang chưa xử lý tới phần soạn
                // (hay trình duyệt này không tự tính con trỏ) — chưa nói được gì. Đã thấy con trỏ ở sau đầu ô mà giờ nó
                // về đầu ô, ô vẫn rỗng: trang đã báo — nó nhận chữ rồi bỏ chữ đi.
                guard sawAhead, caretAhead == false else { return nil }
            }
            reading = false
            apply(.swallow)
            return .swallow
        }
        if head == own {
            sawAlone = true
            return nil
        }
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
        let quiet = (eagerQuietUntil, eagerQuietPending)
        self = GeckoSwallowWatch()
        (eagerQuietUntil, eagerQuietPending) = quiet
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
            inquiring = false
            attempts = 0
            rawEmptyAt = nil
            sawAlone = false
            aloneAtEnd = false
            sawAhead = false
            aheadAtEnd = false
            ownEcho = false         // vừa thấy ô rỗng: chữ cái của lần dò không còn hiện trong bộ đệm nữa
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
        rawEmptyAt = nil
        kept = true
    }
}
