/// Ô web NUỐT phím: terminal vẽ trong một trang web (fx.sh — wterm; trang nào bắt keydown rồi tự gửi ký tự cho ứng dụng của
/// nó cũng vậy). Trang chặn sự kiện ngay ở keydown, ô nhập ẩn không bao giờ có chữ, nên trang KHÔNG báo gì về cho trình
/// duyệt — khác terminal của Orca (ô nhận chữ rồi bị xoá trắng, trang báo từng lần: `ForwardingTerminalWatch`).
///
/// Thứ bộ gõ đọc được ở ô như vậy chỉ là chữ Chromium tự đoán (render_widget_host_view_cocoa.mm, `insertText:`): mỗi lần
/// có chữ vào trong keyDown, nó chèn luôn chữ đó vào bộ đệm của mình tại `_markedRange.location` rồi đặt con trỏ ngay sau
/// chữ vừa chèn. Chỗ chèn đó KHÔNG phải chỗ con trỏ: nó là 0 lúc đầu, và đổi theo lần báo "vùng đang soạn" gần nhất của
/// trang (đo trên Helium 0.23, IME Lab 48754251328: sau một chuỗi 4 đơn vị bộ gõ đưa, mọi ký tự kế tiếp được chèn ở 4, con
/// trỏ bộ đệm đứng mãi ở 5). Trang báo chữ về thì cả bộ đệm bị thay bằng thứ trang báo. Ở ô nuốt phím không có lần báo nào,
/// nên bộ đệm chỉ là các lần chèn chồng lên nhau ở cùng một chỗ: lần mới nằm TRƯỚC lần cũ. Gõ "c", "h", "a": "a|hc".
///
/// Ô giữ chữ không bao giờ cho thấy như vậy SAU KHI trang đã trả lời: hai ký tự gõ liền nhau vào nó nằm đúng thứ tự, ký tự
/// trước đứng sát trước ký tự sau ("ha|"). Trang chưa kịp báo thì bộ đệm của ô thường trông y hệt ô nuốt phím (cũng chỉ là
/// chữ đoán) — nên kết luận nào cũng phải đứng sau một rào đồng bộ (`settled`: trang đã xử lý mọi phím gửi trước đó), và rào
/// phải xong trước lúc phím đang xét được BẤM (lý do: xem `ForwardingTerminalWatch.barrierMargin`).
///
/// Bằng chứng (`swallowed`) — thứ duy nhất cho phép gửi ký tự xoá vào ô — có hai dạng, đều cần rào xong sau phím trước:
/// - CẶP NGƯỢC: hai phím liền nhau (không phím nào xen giữa) mỗi phím đưa vào ô một lần chèn, P rồi L; bộ đệm cho thấy L
///   đứng sát trước con trỏ, P đứng sát SAU con trỏ, và P không đứng sát trước L. Ô giữ chữ thì P luôn sát trước L.
/// - CHUỖI CÒN NGUYÊN: đã từng có cặp ngược, và từ đó tới giờ ở mỗi phím bộ đệm đúng bằng bộ đệm của phím trước cộng lần
///   chèn của phím trước (hoặc y nguyên, nếu phím trước là ⏎ / ⌫ — không đưa gì vào ô) — tức chưa một lần nào trang báo
///   chữ về. Focus sang một ô giữ chữ thì ký tự đầu gõ vào đó được trang báo lại, bộ đệm bị thay, chuỗi đứt. Nhờ dạng này
///   mà từ đầu của dòng lệnh kế tiếp (sau ⏎) hay từ gõ lại sau ⌫ có bằng chứng ngay, kể cả khi phím thứ hai đã là phím dấu.
/// Mọi phím không ra chữ khác (⇥, ⎋, mũi tên: có thể đưa focus sang ô khác, kể cả ô ở một trang con mà rào không hỏi tới),
/// click / phím tắt bộ gõ không thấy, chuột dời chỗ, phím tắt ⌘: bỏ hết, cần một cặp ngược mới.
///
/// Một ngoại lệ của "trang không báo gì", đo trên Helium 0.23 và Chrome ở cả trang thử lẫn fx.sh thật (IME Lab 48770565685,
/// 48770578489): chuỗi bộ gõ đưa cho terminal (ký tự mồi + ký tự xoá + chữ mới) tới trang như chữ của bộ gõ, và trang báo
/// về trạng thái thoáng qua của ô nhập ngay sau khi nhận — đúng chuỗi đó, con trỏ ở cuối — trước khi tự xoá trắng ô (lần
/// xoá thì không được báo). Bộ đệm lúc đó chỉ còn đúng chuỗi vừa đưa. Khi chuỗi được đưa lúc đang có bằng chứng, bộ đệm
/// như vậy không làm đứt chuỗi còn nguyên: ô giữ chữ thì phải còn cả chữ đứng trước chuỗi.
///
/// Đọc bộ đệm: InputMethodKit trả về "không có" khi vùng hỏi dài hơn chữ bộ đệm đang có (IME Lab 48763424356: hỏi 64 đơn
/// vị đầu ở một bộ đệm 3 đơn vị — không đọc được gì), và không cho biết bộ đệm dài bao nhiêu. Nên bộ theo dõi chỉ hỏi vùng
/// nó biết chắc có: chữ từ đầu tới con trỏ, rồi — khi bộ đệm của phím trước cộng lần chèn nói rằng sau con trỏ phải còn
/// chữ — đúng đoạn đó. Ô thường gõ ở cuối văn bản chỉ tốn lần đọc đầu.
///
/// Bộ theo dõi KHÔNG tự đặt rào nào. Rào là của phiên gõ: nó đặt sau mỗi ký tự của một từ đang được hỏi (`Session`:
/// `webTerminalUndecided`), tức chỉ khi bộ đệm đã trông như ô nuốt phím (`plausible`). Một rào đặt ngoài nhịp đó — sau
/// mọi phím, giữa các từ — làm bộ đệm của ô thường mới hơn lúc phiên gõ tưởng, và đường ô web sửa nhầm chỗ ở trang chậm
/// (bài thử `testSwallowWatchLeavesPlainWebFieldsAlone`: "tôi đang" ra "đôi dang").
///
/// Lần sửa đầu của từ ĐẦU TIÊN sau khi focus rơi vào phím thứ hai ("d9…", "a1…") thì mới có một lần chèn — chưa có cặp,
/// và với một ký tự thì bộ đệm của ô nuốt phím giống hệt ô giữ chữ. Thứ phân biệt được lúc đó là CHỖ CON TRỎ TRÊN MÀN HÌNH
/// trình duyệt báo (GTVInput đọc ở đầu mỗi phím): ô giữ chữ thì con trỏ đã dời đi sau ký tự vừa gõ (đo trên Helium, IME
/// Lab 49489984585: ô nhập thường dời ở từng ký tự, trang kiểu wterm đứng yên suốt). Con trỏ ĐÃ DỜI: chắc chắn không phải ô
/// nuốt phím kiểu này — lần sửa đi đường ô web như mọi ô thường. Con trỏ ĐỨNG YÊN dù trang đã xử lý xong ký tự đó từ lâu
/// (`barrierAge` — rào xong đủ lâu để trang kịp vẽ lại): CHƯA NÓI ĐƯỢC, không phải bằng chứng (ô căn phải cũng đứng yên) —
/// phiên gõ không sửa kiểu nào cả, phím đi nguyên văn; nó là lần chèn thứ hai, có cặp ngay ("9|d" ở ô nuốt phím, "d9|" ở
/// ô giữ chữ). GTVInput xem lại bộ đệm ngay sau rào của phím đó (`recheck`): cặp ngược thì phiên gõ sửa cả từ trên dòng
/// lệnh (`Session.repairWebWord`), không thì đường ô web tự sửa phần nguyên văn như vẫn làm.
///
/// CHỖ CHÈN: có rào rồi thì biết được ngay ở phím ấy, chưa cần chữ thứ hai. `_markedRange.location` đọc được: GTVInput đặt một ký tự không bề
/// rộng làm phần soạn rồi bỏ nó đi ngay, TRONG lúc xử lý phím — Chromium đặt con trỏ bộ đệm về đúng chỗ ấy, và chỉ gửi phần soạn cho trang lúc hết
/// phím, nên trang không hề biết. Trang đã nhận chữ vừa gõ thì chỗ ấy đúng là con trỏ; nó còn ở trước chữ ấy thì trang đã xử lý phím mà không nhận
/// chữ nào (`landed`): bằng chứng như một cặp ngược. (Đo trên Helium — ô thường, Slate, wterm, xterm.js: IME Lab 51254352399.)
///
/// Phím dấu tới sớm hơn thế (chưa có rào, hay rào vừa xong): lần sửa đi đường ô web (thay chữ có vùng thay: Chromium gửi
/// thẳng cho trang, không chèn chữ đoán). Phím như vậy là "trong suốt" với cặp (`keyEnded(transparent:)`): ở ô nuốt phím
/// trang không báo gì nên bộ đệm đứng yên, và ký tự thường kế tiếp ("a") rơi TRƯỚC ký tự đầu ("d") — cặp ngược "a|d". Ô giữ
/// chữ thì trang báo chữ đã thay ("đ"), bộ đệm khác đi, mọi thứ đã ghi bị bỏ. Có cặp rồi thì phiên gõ cũng sửa lại cả từ.
///
/// Lần thay ấy tới terminal thì chữ thay được in như chữ gõ thêm rồi ô nhập bị xoá trắng: trang báo ô RỖNG (`rangesPrint`). Chưa phải
/// bằng chứng — ô thường mà trang tự lọc mọi chữ có dấu (tên đăng nhập, mã giảm giá) cũng cho thấy đúng như vậy — nhưng đủ để các
/// phím dấu sau đó đi nguyên văn: ở terminal chúng thành cặp ngược, ở ô lọc chữ thì đằng nào chữ có dấu cũng không vào được.
///
/// Từ mà phím ĐẦU đã là lần sửa (Telex "w" → "ư": chưa ký tự nào của từ vào ô): chỉ dựa vào CHUỖI CÒN NGUYÊN — phiên gõ đặt
/// rào sau phím kết thúc từ trước khi ô đã có bằng chứng (`proven`). Từ ĐẦU TIÊN sau khi click mà như vậy thì chưa có gì để
/// dựa vào: đi đường ô web như trước.
///
/// Không nhận ra được (ô đi đường ô web như trước, không tệ hơn): trình duyệt đang chèn chữ đoán ở đúng chỗ con trỏ (bộ đệm
/// trông như ô giữ chữ).
///
/// Ô giữ chữ mà cũng làm phím biến mất: ô có giới hạn độ dài (`maxlength`) đã ĐẦY, và ô số lọc phím ở keypress. Hai ký tự gõ vào ô
/// đầy cũng thành "cặp ngược" sau rào — bằng chứng giả, rồi ký tự xoá nằm lại trong ô thành chữ rác. Hai chốt chặn:
/// - `keepsText`: ô đã cho thấy hai ký tự gõ liền nhau nằm ĐÚNG thứ tự trong nó — ô giữ chữ, không cặp ngược nào sau đó được tính, tới
///   khi focus có thể đã đổi. Ô đầy nào cũng đã từng nhận chữ trước khi đầy. (Ở ô nuốt phím hai ký tự gõ liền nhau không bao giờ đúng
///   thứ tự: chỗ chèn đứng yên.) Biết vậy rồi thì ô không được đọc thêm gì ở các phím sau.
/// - `showsPlainText`: trang vừa báo chữ về mà không có ký tự xoá nào trong đó — không phải tiếng vọng của chuỗi bộ gõ đưa. Đang gõ
///   kiểu terminal thì thôi ngay ở phím này (ô đầy vừa bị ⌫ bớt, hay người dùng vừa click sang một ô thường cùng trang).
/// Lọt qua cả hai (ô số còn rỗng: hai chữ cái gõ nhầm bị bỏ, rồi chuỗi bộ gõ đưa thì ô lại nhận) thì ô giữ luôn ký tự xoá như chữ —
/// `stained`: chuỗi như vậy còn nằm trước con trỏ trong một ô vừa cho thấy nó giữ cả ký tự GÕ. GTVInput dọn ngay ở phím ấy. (Chỉ thấy
/// các chuỗi còn nằm đó thì chưa đủ: ô nhập ẩn của xterm.js cũng giữ mọi chuỗi bộ gõ đưa cho tới ⏎, dù không phím gõ nào vào nó.)
///
/// XTERM.JS: ô nhập ẩn của nó không bị xoá trắng, dấu cách, chữ hoa và mọi chuỗi bộ gõ đưa nằm lại trong đó (`XtermField`). Chữ trang báo
/// đúng là những thứ ấy mà thiếu các chữ thường gõ xen giữa thì cũng là bằng chứng (`keepsSome`); không thiếu gì thì chỉ giữ nguyên bằng
/// chứng đang có. Khớp rồi thì phần đó thành chữ cũ: mọi vị trí tính lại từ sau nó, và ô lại như một ô nuốt phím vừa trống.
///
/// TRÌNH SOẠN TỰ VẼ CHỮ (Google Docs, Slides…): ô nhận chữ ẩn của nó cũng luôn rỗng, nhưng nó không chặn phím ở keydown mà lấy ký tự ở
/// keypress, và trang BÁO ô rỗng sau từng ký tự — terminal thì không báo gì. Hai chữ cái liền nhau mà sau rào ô vẫn được báo là rỗng:
/// `drawsItself`. Ký tự xoá không có tác dụng gì ở đó, chữ thay có vùng thì không tới đâu: chỉ soạn từng từ mới gõ được dấu.
///
/// Ô TRÔNG NHƯ TERMINAL MÀ GIỮ CHỮ (`kept`): Google Docs vừa tải ở Chromium lấy ký tự ở keypress và không báo gì, bộ gõ thấy một ô trống nuốt phím y như terminal (đo trên trang thật ở
/// Helium, 29/12/2026: dấu "_" có sẵn trong ô mà trình duyệt không báo). Chuỗi kiểu terminal đầu tiên vào đó thì trang phơi cả đoạn văn ra, và trước con trỏ có đúng MỌI thứ đã đưa vào, kể
/// cả các chữ thường gõ thẳng — thứ không terminal nào giữ lại. Thấy vậy là dọn ngay, không đợi gõ thêm chữ nào: từ đầu tiên từng ra "dxđẳng".
///
/// GOOGLE DOCS, SLIDES (`placeholder`): ô nhận chữ ẩn là một EditContext lúc nào cũng chỉ có đúng dấu "_", con trỏ ở sau — trang không báo gì về các chữ
/// nó nhận, như terminal. Với bằng chứng thường lệ (ô nuốt phím) thì đó là Docs: sửa bằng cách thay ký tự ngay trước con trỏ (`EditWindow`), không bao giờ bằng ký tự
/// xoá — trang giữ U+007F lại như chữ. Riêng dấu "_" thì không nói lên gì: người dùng vừa gõ nó vào một ô thường cũng trông như vậy.
public struct SwallowedKeysWatch {
    /// Con trỏ bộ đệm ở xa hơn ngần này đơn vị UTF-16 thì chắc chắn là ô giữ chữ — không đọc gì: ở ô nuốt phím con trỏ không
    /// bao giờ ra xa hơn chỗ chèn cộng độ dài một chuỗi bộ gõ đưa.
    public static let window = 64
    /// Số đơn vị sau con trỏ được đối chiếu ở mỗi phím.
    private static let tail = 24

    private struct Snapshot {
        /// Phần đầu bộ đệm đã đọc: từ 0 tới con trỏ, và đoạn sau con trỏ đã đối chiếu.
        var known: [UInt16]
        var caret: Int
        /// Lúc ấy trang đã xử lý xong mọi phím trước đó.
        var settled = false
    }

    /// Bộ đệm ở lần xem gần nhất (đầu phím trước, hay lần `recheck` sau đó).
    private var previous: Snapshot?
    /// Các chuỗi được chèn vào ô (theo cách Chromium có đoán) từ lần xem đó tới giờ, theo thứ tự chèn; rỗng: không gì. Một phím có thể có
    /// hai lần chèn (chuỗi sửa của bộ gõ, rồi ký tự của chính phím): cả hai ở cùng một chỗ, lần sau nằm TRƯỚC lần đầu.
    private var pending: [[UInt16]] = []
    /// Hai lần chèn gần nhất không có phím nào khác xen giữa (trừ phím "trong suốt"), và từ đó bộ đệm chưa bị trang thay.
    private var last: [UInt16]?
    private var older: [UInt16]?
    /// Lần chèn cuối là ký tự gõ một mình trong phím của nó. Ký tự đi thẳng ở phím mà bộ gõ vừa đưa cả một chuỗi thì trang nhận chung một cục với chuỗi
    /// ấy: xterm.js cũng giữ nó lại, nên nó nằm đúng thứ tự trước ký tự sau chẳng nói gì về ô.
    private var lastAlone = true, olderAlone = true
    /// Lần chèn ấy là chữ bộ gõ đưa ("Ư" cho phím W): terminal nào cũng nhận nó vào ô, xterm.js còn giữ luôn nó ở đó.
    private var lastByUs = false, olderByUs = false
    /// Lúc phím của lần chèn cuối bắt đầu, trang đã chắc chắn xử lý xong lần chèn trước nó. Chữ sau mà rơi vào TRƯỚC chữ ấy thì khỏi đợi rào của chính nó: ô giữ chữ đã báo chữ
    /// trước rồi, và chữ sau phải nằm sau. (Trang Docs còn đang tải, khựng ngay sau chữ đầu: "to6" — phím dấu tới cùng lúc với "o", 29/12/2026.)
    private var beganSure = false, lastSettled = false
    /// Hai ký tự gõ gần nhất, liền nhau (không phím nào khác, không chuỗi nào của bộ gõ xen giữa) — không bị bỏ khi trang báo.
    private var prior: [[UInt16]] = []
    /// Đã có một cặp ngược và từ đó bộ đệm chưa lần nào bị trang thay.
    private var intact = false
    /// Ở lần xem gần nhất: rào sau phím trước đã xong.
    private var confirmed = false
    /// Phím (`keys`) đã đưa chuỗi có ký tự xoá gần nhất. `chunkUnread`: chưa có rào nào đặt từ phím ấy trở đi được trả lời.
    private var chunkKey = 0, chunkAt = -Double.infinity
    private var chunkUnread: Bool { chunkKey > 0 && (barrier?.key ?? -1) < chunkKey }
    /// Chỉ trong chừng này giây (giờ bấm phím): không ai kịp bấm sang ô khác rồi gõ tiếp trong ngần ấy; lâu hơn thì ô rỗng có thể là một ô khác vừa được focus.
    private static let unreadFor = 0.4
    /// Ô đã có bằng chứng ĐỦ RÀO trong chính dòng đang gõ (từ ⏎ gần nhất, không click / phím tắt / phím dời chỗ nào xen giữa). Từ đó, còn bằng chứng
    /// (`intact`: trang chưa một lần báo chữ về) thì các từ sau không đợi rào của từng phím nữa: trang chậm hơn tay gõ thì rào không bao giờ kịp,
    /// mà không có gì vừa xảy ra để focus sang chỗ khác. (Lỡ có, thì ô giữ chữ tự lộ ra ở phím sau: `stained`.)
    private var sure = false
    /// Số phím đã xử lý xong, và rào đồng bộ gần nhất: sau phím thứ mấy, lúc nào.
    private var keys = 0
    private var barrier: (key: Int, at: Double, sure: Bool)?
    private static let barrierMargin = 0.002
    /// Ở lần xem gần nhất: bộ đệm trông như ô nuốt phím, đáng để phiên gõ hỏi (và đặt rào sau từng ký tự của từ). Ô thường
    /// đang gõ giữa văn bản thì không bao giờ; ô thường mà trang chưa kịp báo phím trước thì có — câu hỏi sẽ được trả lời
    /// "không".
    public private(set) var plausible = false
    /// Ở lần xem gần nhất: có bằng chứng ô đang gõ nuốt phím.
    public private(set) var swallowed = false
    /// Ở lần xem gần nhất: bộ đệm KHÔNG còn là "lần xem trước cộng thứ vừa chèn" — trang đã báo gì đó về (ô giữ chữ vừa báo
    /// chữ mới, focus sang ô khác…).
    public private(set) var pageReported = false

    /// Đã có bằng chứng ô nuốt phím và từ đó tới lần xem gần nhất trang chưa báo gì về. Chưa đủ để gửi ký tự xoá — cần rào xong
    /// sau phím trước (`swallowed`) — nhưng đủ để biết đáng đặt rào đó (`TextClient.webSwallowProven`), và để phím dấu tới trước
    /// rào đi nguyên văn rồi được sửa ngay sau rào, thay vì sửa kiểu ô web (terminal nhận thêm chữ).
    public var proven: Bool { intact && !unechoed }
    /// Ô đã cho thấy nó GIỮ chữ (xem trên), từ lần cuối focus có thể đã đổi.
    public private(set) var keepsText = false
    /// Ứng dụng Claude (`LateChats`). Khung chat của nó là một EditContext: trang chặn chữ gõ thẳng lại, sửa mô hình của nó rồi TỰ ghi lại ở một khung hình sau. Lúc chưa có khung hình nào (trang vẽ nặng, cửa sổ bị che, màn hình tắt mà vẫn điều
    /// khiển từ xa) thì trang trả lời mọi câu hỏi mà bộ đệm không hề có chữ vừa gõ: y hệt một terminal nuốt phím, chỉ khác là con trỏ ĐỨNG YÊN — ô nhập ẩn của xterm.js thì đi theo con trỏ dòng lệnh, dời từng ô một dù trang không báo chữ nào
    /// (đo ở k56-a: 53 → 62 → 72 → 82). Chưa thấy nó dời thì không kết luận là terminal: "cu5" từng ra "cu‹U+E000›‹DEL›ụ" trong khung chat ấy (02/01/2027). Gõ kiểu ô thường ở một terminal còn im thì vô hại: vùng thay nằm ngoài ô nhập rỗng, trình
    /// duyệt bỏ cả lần thay, và dòng lệnh được sửa khi con trỏ dời (`Session.webLine`).
    public var wantsEcho = false
    /// Lúc này con trỏ đã dời sang phải từ lúc chữ gõ thẳng gần nhất bắt đầu. Chỉ nói lên điều gì khi chính chữ ấy không nằm lại trong ô: ở khung chat lúc thường con trỏ cũng dời, mà chữ thì có được báo.
    /// (Ghi trước một lần xem bộ đệm: chính lần xem ấy cho biết trang đã báo chữ về chưa.)
    public var caretFollows = false
    /// Đã có bằng chứng về terminal mà con trỏ dời theo, từ lần cuối focus có thể đã đổi.
    public private(set) var echoed = false
    /// Chỗ đang gõ chưa từng là một terminal (`LateChats.doubtful`): nó có thể là khung chat ấy.
    public var likePlain = false
    private var unechoed: Bool { wantsEcho && likePlain && !echoed && !hidesCaret && !caretFollows }
    /// Còn phải xem con trỏ có dời theo chữ gõ không.
    public var awaitsCaret: Bool { wantsEcho && likePlain && !echoed && !keepsText }
    /// Mọi thứ khác đã cho thấy một terminal, chỉ còn đợi con trỏ của nó dời (mạng chậm, trang vẽ chậm).
    public var awaitsEcho: Bool { unechoed && !keepsText && (swallowed || intact) }
    private mutating func noteEcho(at now: Double) {
        guard wantsEcho, intact, confirmed else { return }
        if caretFollows || rangeUnheard(at: now) { echoed = true }
    }
    /// Còn chưa biết ô ấy là khung chat báo chậm hay là một terminal: mọi lần sửa gửi lúc này cũng là một phép thử.
    /// (Ô đã giữ chữ trước một phím ⏎ thì sau phím ấy vẫn là nó: khung chat gửi tin đi, con trỏ không sang terminal nào.)
    public var untried: Bool { unechoed && !keepsText && !keptBefore && !wasBox }
    /// Chỗ con trỏ đang đứng vừa là một ô giữ chữ (`LateChats.wasBox`).
    public var wasBox = false
    private var keptBefore = false
    /// Phép thử ấy: EditContext nhận mọi lần thay có vùng và báo chỗ con trỏ mới NGAY, không đợi trang ghi lại gì; ô nhập trống của terminal thì trình duyệt bỏ cả lần thay, không ai hay. Nên trang đã trả lời xong sau lần thay mà bộ đệm vẫn không có
    /// gì mới thì ô là terminal — kể cả khi chương trình ở đó tự vẽ con trỏ của nó, con trỏ thật đứng yên một chỗ (Claude Code, vim…: người rà, 02/01/2027, 684 trên 714 phiên nằm nguyên con số lúc chỉ tin vào con trỏ).
    /// `tells`: con trỏ sau lần thay khác mọi chỗ trình duyệt có thể đã được báo lần cuối; trùng thì EditContext cũng chẳng có gì để báo.
    /// `to`: … và là chỗ này.
    private var rangeTest: (at: Double, tells: Bool, to: Int)?
    private var toldSpots: Set<Int> = []
    private static let rangeHeard = 0.016
    private func rangeUnheard(at now: Double) -> Bool {
        guard let rangeTest, rangeTest.tells, !toldSpots.isEmpty, let barrier, barrier.sure, barrier.at > rangeTest.at else { return false }
        return now - barrier.at >= Self.rangeHeard
    }
    /// Ở lần xem gần nhất: trang vừa báo chữ về, không phải tiếng vọng của chuỗi kiểu terminal (không có ký tự xoá nào).
    public private(set) var showsPlainText = false
    /// Vừa thấy ô giữ chữ (bằng chứng trước đó là giả) và chữ trước con trỏ có ký tự xoá bộ gõ đã đưa. nil: không.
    public private(set) var stained: String?
    /// Lấy `stained` ra để dọn, đúng một lần — lần xem thấy nó có khi là của một hẹn giờ, còn dọn thì phải ở đầu một phím.
    public mutating func takeStained() -> String? {
        defer { stained = nil }
        return stained
    }
    /// Các chuỗi bộ gõ đưa gần đây. Trang báo lại chúng có khi muộn — sau khi một hai phím nữa đã tới.
    private var given = GivenChunks()
    private var chunks: [GivenChunks.Chunk] { given.chunks }
    private var keptAt = 0.0
    /// Số lần thay CÓ vùng đã gửi mà trang chưa báo gì về chúng. (Trang vừa hết khựng thì mấy lần đi liền nhau, mỗi lần một báo cáo.)
    private var rangesAwaited = 0
    /// Phím vừa rồi là ⌫, trả cho trang. Ô giữ chữ thì mất một ký tự; bộ đệm mà y nguyên thì hoặc trang chưa kịp báo, hoặc chữ chưa bao giờ ở trong ô.
    private var erased = false
    /// Số phím ⌫ như vậy liền nhau, từ lần cuối trang báo gì.
    private var erases = 0
    /// Ở lần xem gần nhất có chữ đứng ngay SAU con trỏ.
    private var ahead = false
    /// Trong bộ đệm có thể đang có chữ trình duyệt tự đoán: có lần chèn nào sau lần báo gần nhất của trang. (Trang báo thì cả bộ đệm bị thay, chữ đoán mất.)
    private var guessing = false
    /// Từ lần cuối focus có thể đã đổi: một lần thay có vùng đã tới ô nhập, và ô nhập lại RỖNG ngay — terminal vẽ trong trang nhận chữ
    /// thay như chữ gõ thêm rồi xoá trắng ô (đo ở Helium, IME Lab 49489984585: bộ đệm từ "a|" thành rỗng, con trỏ 0, và dòng lệnh có
    /// thêm "â"). Không thấy vậy thì chữ thay chưa bao giờ ra dòng lệnh: trình duyệt bỏ cả lần thay (vùng nằm ngoài chữ của ô), hay ô
    /// nhập giữ nó lại (xterm.js).
    public private(set) var rangesPrint = false
    /// Thứ nằm lại trong ô nếu nó là của xterm.js. Mọi vị trí khác trong bộ theo dõi tính từ `xterm.base`.
    private var xterm = XtermField()
    /// Ở lần xem gần nhất, có bằng chứng: trang đã xử lý hết các phím mà ô không giữ cả những thứ xterm.js phải giữ (dấu cách, chữ hoa) — terminal kiểu
    /// wterm (fx.sh). Dòng lệnh của hai loại sau một lần thay có vùng khác nhau: sửa theo nhầm loại thì xoá mất chữ đứng trước ("X Ổ" chỉ còn "Ổ").
    public private(set) var keepsNothing = false
    /// Đã thấy ô chỉ giữ dấu cách, chữ hoa và chuỗi bộ gõ đưa: ô nhập ẩn của xterm.js. Nó bỏ chữ bộ gõ đưa NGOÀI phím khi còn phím đang giữ
    /// (`_inputEvent`: `_keyDownSeen`), và bỏ chuỗi đi cùng ⏎ (nó đọc ô sau một nhịp, mà ⏎ đã xoá trắng ô).
    public private(set) var keepsSome = false
    /// Ô nhận chữ ẩn của một trình soạn tự vẽ chữ (xem trên).
    public private(set) var drawsItself = false
    private var vanished = 0
    /// Ở lần báo gần nhất của trang ô chỉ có đúng "_", con trỏ ở sau (xem trên), và nó chưa cho thấy nó giữ chữ.
    public var placeholder: Bool { (showsPlace || window) && !keepsText }
    private var showsPlace = false
    /// Chắc chắn là ô ấy, lúc trang vừa tải và chưa phơi chữ ra: chữ gõ vào thì trang đã nhận (rào xong) mà ô chỉ có đúng dấu "_", thứ bộ gõ chưa hề đưa vào. Còn đúng chừng nào trong bộ
    /// đệm chỉ có dấu ấy và chữ trình duyệt đoán từ đó (`pile`); chữ của tài liệu thì `everything` biết.
    public private(set) var window = false
    private var pile: [UInt16] = []
    /// Các ký tự trình duyệt đã đoán từ lúc gắn, từng ký tự một: báo xong dấu "_" thì chữ gõ sau đó được chèn ngay sau dấu ấy, chữ sau đứng trước chữ trước.
    private var guesses: [UInt16] = []
    /// Trong bộ đệm chỉ có dấu "_", thứ bộ gõ chưa hề đưa vào, và mấy chữ đoán cuối cùng.
    private func placeOnly(caret: Int?, read: (Int, Int) -> String?) -> Bool {
        guard emptyAtFirst, !reported, !placeTyped, !keepsText, var caret, (1...3).contains(caret), read(0, 1) == String(decoding: [Self.place], as: UTF16.self), !everything.isEmpty,
              !everything.contains(where: { $0.unit == Self.place }) else { return false }
        var rest: [UInt16] = []
        while rest.count <= guesses.count + 1, let next = read(1 + rest.count, 1) { rest += next.utf16 }
        // (Ký tự của chính lần hỏi, lúc trang chưa kịp đặt lại dấu "_": "_\0", một nhịp sau mới là "_" — đo ở Helium, 29/12/2026.)
        if askedOnce || probedOnce, let i = rest.firstIndex(of: 0) {
            rest.remove(at: i)
            if i + 1 < caret { caret -= 1 }
        }
        return caret == (rest.isEmpty ? 1 : 2) && rest.count <= guesses.count && rest.elementsEqual(guesses.suffix(rest.count).reversed())
    }
    /// Ô trống trơn lúc bộ gõ được gắn vào: mọi phím đã gõ từ đó, và trong tài liệu có gì nếu ô ấy là Google Docs.
    public private(set) var story = KeyStory()
    public private(set) var paper = DocsPaper()
    /// Ô ấy chắc chắn là một ô GIỮ chữ, và chữ trước con trỏ là đúng những gì đã đưa vào đó (`paper`):
    /// - `hidden`: Google Docs còn giấu chữ — ô cho thấy dấu "_" không ai gõ, ngoài dấu ấy chỉ có những thứ đã được đưa vào. (Một ô có khuôn — "__/__/____" — thì còn có thứ khác.)
    /// - `shown`: cả đoạn văn phơi ra, chữ ấy bắt đầu ở `paper.base`.
    /// Khác với `window`: có đủ sổ để biết phải sửa gì, dù trước đó đã gửi nhầm những gì.
    public enum Docs { case hidden, shown }
    public private(set) var docs: Docs?
    private var landedText = false
    /// Phím đang xử lý được coi như sau một cú click chỉ vì bộ gõ vừa làm trang phơi chữ ra: hai sổ trên vẫn đúng.
    public var booksHold = false
    /// Dòng này bắt đầu bằng ⏎ ở một terminal, và các phím sau đó dồn cục tới trước khi ô kịp cho biết nó còn là terminal ấy hay trang đã đưa con trỏ sang một ô thường: chúng đã đi nguyên văn.
    public var owesLine = false
    /// Trên dòng ấy đang có gì, nếu ô là terminal: các phím đã đi thẳng và các chuỗi bộ gõ đưa. nil: không biết chắc (đã có lần thay có vùng — loại terminal nào in nó, loại nào không thì chưa rõ).
    public var line: String? { owesLine && story.known && !lineRanged ? given.lineText : nil }
    private var lineRanged = false
    /// Dòng ấy vừa được sửa cho đúng: phiên gõ theo nó từ đây.
    public mutating func lineSettled() { owesLine = false }
    /// Ô vừa cho thấy nó giữ chữ gõ thẳng (`landed`), mà trước đó đã nhận chuỗi kiểu terminal: các ký tự xoá ấy còn nằm trong nó.
    public private(set) var mustClean = false
    /// Phím đang xử lý tới giữa lúc bộ gõ đang đưa một chuỗi vào ô GIỮA hai phím: trình duyệt gom chuỗi ấy vào chính phím này.
    public var gathered = false
    /// Trang đã xử lý hết mọi phím, trước con trỏ là đúng mọi thứ đã đưa vào, đúng thứ tự, và trong đó có chữ thường gõ bằng phím (chưa tính thứ đưa vào cuối cùng): ô GIỮ chữ.
    /// Ô nhập ẩn của xterm.js không giữ chữ thường nào, của wterm thì không giữ gì. Còn trình duyệt thì chèn mọi thứ nó đoán vào đúng chỗ con trỏ trang báo lần cuối: từ thứ thứ hai trở đi chúng
    /// chồng ngược và nằm SAU con trỏ — "cac", "non" đọc ngược cũng vậy, chỉ là con trỏ không đứng sau chúng. Nên nhiều nhất thứ cuối cùng là đoán, mọi thứ trước nó là trang báo.
    /// (Dấu "_" của Docs có khi chưa kịp thấy: trang báo nó rồi báo luôn cả đoạn văn.)
    private mutating func noticeText(_ caret: Int, _ read: (Int, Int) -> String?) {
        almostText = false
        guard !landedText, paper.mirrored, paper.letteredBefore else { return }
        let units = paper.units, n = units.count
        guard caret >= n, let shown = read(caret - n, n), Self.alike(Array(shown.utf16)[...], units[...]) else { return }
        // (Sau con trỏ có gì thì phải có thứ chưa từng được gửi — hay ít ra không bắt đầu bằng thứ đưa vào ngay trước thứ cuối cùng: chữ đoán thì luôn chồng như vậy.)
        guard (read(caret, 1) ?? "").isEmpty || paper.inserts.dropLast().last.map({ read(caret, $0.utf16.count) != $0 }) ?? false || !(0..<12).allSatisfy({ k in read(caret + k, 1).map { Self.among(Array($0.utf16)[...], units[...]) } ?? true }) else { return }
        (landedText, almostText) = (confirmed, !confirmed)
    }
    /// … chỉ chưa chắc trang đã xử lý hết.
    private var almostText = false
    private mutating func lookForDocs(caret: Int?, read: (Int, Int) -> String?) {
        docs = nil
        guard story.known, paper.known, !story.isEmpty, !placeTyped, let caret, caret > 0 else { return }
        noticePlace(caret, read)
        noticeText(caret, read)
        if paper.mirrored {
            guard let base = paperBase(caret: caret, read: read) else { return }
            paper.base = base
            docs = .shown
        } else if showsOnlyPlace(caret: caret, read: read) {
            docs = .hidden
        }
    }
    /// Chữ trước con trỏ là đúng những gì đã đưa vào (`paper`), và chúng bắt đầu ở đâu trong ô. nil: chưa phải, hay chưa chắc ô giữ chữ.
    private func paperBase(caret: Int, read: (Int, Int) -> String?) -> Int? {
        // (Chỉ ở ô đã chắc là giữ chữ: Google Docs, hay một ô đã cho thấy điều đó theo cách khác. Chữ nằm đúng thứ tự trong bộ đệm thì chưa nói lên gì: trình duyệt chồng ngược các chữ nó đoán, mà
        // "cac", "toot", "non" đọc ngược vẫn thế.)
        let units = paper.units, n = units.count, from = max(0, caret - n)
        guard n > 0, docsEvident, let before = read(from, caret - from).map({ Array($0.utf16) }), before.count == caret - from else { return nil }
        // (Đã biết chỗ rồi thì chỉ nhận đúng chỗ ấy: ngay sau lần sửa, bộ đệm còn chữ cũ, mà cuối chữ cũ có khi trùng cả chữ mới — "Ư ␡␡Ư tu" và "Ư tu".)
        let known = paper.base
        func holds(_ at: Int, _ part: ArraySlice<UInt16>) -> Bool {
            at >= from && at + part.count <= caret && (known == nil || known == at) && Self.alike(before[(at - from)..<(at - from + part.count)], part)
        }
        let whole = holds(caret - n, units[...])
        let first = units.firstIndex(of: 0x7f)
        guard first != nil || isDocs && !paper.ofLine else {
            if whole { return caret - n }
            // (Ô vừa được đưa con trỏ tới còn trống trơn, và trang mới báo tới giữa dòng.)
            return owesLine && caret < n && (read(caret, 1) ?? "").isEmpty && holds(0, units[..<caret]) ? 0 : nil
        }
        // Trang đã xử lý hết mà trình duyệt vẫn chỉ biết chính chuỗi vừa đưa ("_␡đ"): con trỏ của đoạn văn tình cờ đúng là con số vừa được báo, nên trang phơi chữ ra mà trình duyệt không báo
        // gì thêm. (Phải chắc là nó không còn gì để báo: đoạn văn có sẵn chữ phía trước thì con số đã khác, chỉ là tin ấy chưa tới — sửa từ đầu ô lúc này là đè lên chữ có sẵn của người dùng:
        // "Nam |nay", "d9" từng ra "đ9nay" — người rà 01/01/2027, 1.23.0 cũng vậy.)
        if !paper.ofLine, saidAll, caret == n, (known ?? 0) == 0, before.first == Self.place { return 0 }
        // Trang có khi còn tụt lại: nó mới báo tới giữa sổ, phần còn lại đã gửi và đang tới sau. Lần sửa đi sau chúng nên tính cả sổ. Trong những gì nó báo chắc chắn đã có: đoạn đầu tới hết
        // chuỗi có ký tự xoá (thứ không lẫn với gì khác được), hay tới hết chuỗi đã làm Docs phơi đoạn văn ra. Sau đoạn đầu ấy chỉ được là các chữ đã gửi: trình duyệt đoán chữ vừa gõ vào ngay sau
        // những gì trang đã báo, dù giữa hai thứ còn phím trang chưa kịp báo ("toi␡␡ơi ng" mà bộ đệm là "toi␡␡ơi g"). (Sau con trỏ có gì cũng vậy: chữ có sẵn của tài liệu, hay chữ đoán.)
        let sure = first.map { i in (units[i...].firstIndex { $0 != 0x7f } ?? n - 1) + 1 } ?? max(min(paper.opened, n), 1)
        var found: Int?, at = caret - sure
        while at >= from {
            if holds(at, units[..<sure]), Self.among(before[(at - from + sure)...], units[sure...]) {
                // (Chữ có sẵn trước đó giống hệt chữ vừa gõ: chưa biết là chỗ nào. Trang làm xong hết rồi thì biết.)
                if found != nil { return whole && confirmed ? caret - n : nil }
                found = at
            }
            at -= 1
        }
        return found
    }
    /// Trang tự đổi vài ký tự vừa gõ mà không dời gì: Google Docs viết hoa chữ đầu câu khi từ ấy vừa hết ("của " thành "Của "), uốn cong dấu nháy, kéo dài dấu gạch. (Mặc định đều bật.)
    private static func plain(_ unit: UInt16) -> UInt16 {
        switch unit {
        case 0x41...0x5a: return unit + 0x20
        case 0x00...0x7f: return unit
        case 0xa0: return 0x20
        case 0x2018, 0x2019: return 0x27
        case 0x201c, 0x201d: return 0x22
        case 0x2013, 0x2014: return 0x2d
        default:
            guard let scalar = UnicodeScalar(unit) else { return unit }
            let small = String(Character(scalar)).lowercased().utf16
            return small.count == 1 ? small.first! : unit
        }
    }
    /// Cùng một đoạn chữ, không kể những chỗ trang có thể đã tự đổi.
    private static func alike(_ a: ArraySlice<UInt16>, _ b: ArraySlice<UInt16>) -> Bool { a.count == b.count && zip(a, b).allSatisfy { $0 == $1 || plain($0) == plain($1) } }
    /// `part` chỉ gồm những thứ có trong `all`, mỗi thứ không quá số lần nó có ở đó.
    private static func among(_ part: ArraySlice<UInt16>, _ all: ArraySlice<UInt16>) -> Bool {
        var left = Array(all)
        for unit in part {
            guard let i = left.firstIndex(where: { $0 == unit || plain($0) == plain(unit) }) else { return false }
            left.remove(at: i)
        }
        return true
    }
    /// Trong ô chỉ có dấu "_" không ai gõ, và những thứ trình duyệt đoán từ đó: chữ đã gõ, chữ của các lần sửa.
    private func showsOnlyPlace(caret: Int, read: (Int, Int) -> String?) -> Bool {
        guard !keepsText, caret <= Self.window, read(0, 1) == String(decoding: [Self.place], as: UTF16.self) else { return false }
        var sent: [UInt16] = paper.units, rest: [UInt16] = []
        for more in [given.sent, guesses, windowText, [0], Self.erased] as [[UInt16]] { sent += more }       // (cộng năm mảng một lượt thì trình biên dịch của Xcode tính kiểu quá lâu rồi bỏ cuộc)
        while rest.count <= Self.window, let next = read(1 + rest.count, 1), !next.isEmpty { rest += Array(next.utf16) }
        for unit in rest {
            guard let i = sent.firstIndex(of: unit) else { return false }
            sent.remove(at: i)
        }
        return true
    }
    /// Trang đã xử lý hết mọi phím và cho thấy chữ khác với sổ (nó tự sửa chữ vừa gõ…): sổ không còn nói lên gì.
    public var docsAstray: Bool { paper.known && paper.mirrored && docs == nil && confirmed && barrier?.sure == true }
    /// Còn đủ sổ, và còn đáng xem: đã có lần sửa nào đó đi vào ô mà chưa chắc trang nhận nó ra sao.
    /// (Ô thường đã cho thấy nó giữ chữ, và chưa bao giờ nhận một chuỗi nhiều ký tự nào trong phím: không còn gì phải xem.)
    public var docsOpen: Bool { paper.known && (paper.edited || owesLine) && story.known && !placeTyped && (paper.mirrored || !keepsText) }
    /// … và đã chắc ô giữ chữ: chỉ còn phải xem trong nó có gì.
    /// (Dấu "_" chỉ nói lên điều ấy cho những gì gõ từ lúc gắn: sổ mở ở ⏎ của một terminal là chuyện khác — đoạn dán "_layout.tsx" cũng mở đầu như vậy.)
    public var docsEvident: Bool { story.known && paper.known && paper.mirrored && !placeTyped && (isDocs && !paper.ofLine || landedText || keepsText) }
    /// Ô trống lúc gắn vào, chưa cho biết nó là gì, và đã nhận một chuỗi nhiều ký tự trong phím: nếu là Google Docs thì từ đó vùng thay tính từ đầu ĐOẠN VĂN, mà đoạn văn có gì trước chữ vừa gõ
    /// thì chưa ai biết. Lần sửa theo vị trí lúc này có thể đè lên chữ có sẵn của người dùng ("Mở đầu. |", "toiw nghix" từng ra "Mơi nghĩ…").
    /// (Người dùng đã gõ dấu "_" thì hai sổ không tìm gì nữa — `placeTyped` —, đợi cũng không thấy: "my_class" từng mất một chữ. Người rà, 02/01/2027.)
    /// (Chưa chắc là Google Docs mà ô đã cho thấy từ đầu nó chỉ có chữ vừa gõ: một ô thường vừa qua một lúc đứng hình, biết chỗ rồi.)
    public var placeUnknown: Bool { hidesPlace && (isDocs || !paper.opensField) }
    private var hidesPlace: Bool { story.known && paper.known && paper.mirrored && !paper.ofLine && paper.base == nil && !keepsText && !placeTyped }
    /// Ô chắc chắn là của Google Docs: đã thấy dấu "_" của nó, hay lúc gắn vào thì nó trống trơn mà nay trước chữ vừa gõ lại có chữ khác — ô thường không thể như vậy. Hay một ô mà ⏎ ở terminal vừa đưa con trỏ sang giữa
    /// lúc trang đứng hình: các phím đi nguyên văn ở đó chỉ là vì bộ gõ còn tưởng nó là terminal ấy.
    private var docsLike: Bool { paper.ofLine || isDocs || (paper.base ?? 0) > 0 }
    /// … và nó đúng là Google Docs: không lần sửa nào gửi lúc này đúng chỗ được — kiểu sửa lúc còn giấu chữ, vùng (0, 1), từ đó là ký tự ĐẦU của đoạn văn ("đẳng cấp |", "toiw nghix wowcs" từng ra
    /// "ớc  nghĩ ươc…"). Phím đi thẳng cả, thấy đoạn văn rồi thì sửa một lần.
    public var docsPending: Bool { isDocs && placeUnknown && !docsAstray }
    /// Trang đã trả lời xong mọi phím mà vẫn không cho thấy đoạn văn có những gì sổ ghi.
    public var docsNowhere: Bool { isDocs && docsAstray && saidAll }
    /// Đã có phím dấu đi nguyên văn chỉ vì thế: thấy đoạn văn rồi thì sửa theo sổ, dù nó không phải Google Docs.
    public var awaitsPlace = false
    /// Chỉ xem có phải nó không; không ghi nhận gì khác. `now`: lúc này.
    public mutating func glance(caret: Int?, now: Double, read: (Int, Int) -> String?) {
        confirmed = barrier.map { $0.key == keys && now - $0.at >= Self.barrierMargin } ?? false
        lookForDocs(caret: caret, read: read)
    }
    /// Vừa biết ô giữ chữ theo cách khác (`kept`), và trong nó từ `at` là đúng `shown`. true: hai sổ trên cũng ghi đúng như vậy.
    public mutating func place(_ shown: String, at: Int) -> Bool {
        guard story.known, paper.known, paper.text == shown, paper.mirrored ? paper.base.map({ $0 == at }) ?? true : true else { return false }
        if paper.mirrored { paper.base = at }
        return true
    }
    /// Chữ trong ô đúng rồi, và nó là một ô thường: không cần sổ nữa.
    public mutating func docsForgotten() {
        story.lost()
        paper.lost()
        (docs, awaitsPlace) = (nil, false)
    }
    /// Trang đã xử lý xong mọi phím trước phím này (ở lần xem gần nhất).
    public var calm: Bool { confirmed }
    /// Một phím gõ ở chế độ tiếng Anh: bộ gõ không xem ô, không hỏi câu nào, chỉ ghi là chữ ấy đã vào. Không ghi thì lúc quay lại tiếng Việt, chữ trình duyệt đoán chồng ngược không khớp gì với sổ: Google Docs
    /// còn giấu chữ trông như một terminal, và "Xin ok Này" nhận cả ký tự xoá (người rà, 01/01/2027). `text` nil: phím không ra chữ.
    public mutating func typedInEnglish(_ text: String?, enter: Bool = false, backspace: Bool = false) {
        guard !keepsText else { return }
        guard text != nil || enter || backspace else {
            // (⎋, mũi tên, Tab, ⌥⌫, phím tắt: nó không nói gì về ô, chỉ là các cặp chữ gõ trước nó thôi tính. Coi như con trỏ có thể đã sang ô khác thì mất luôn bằng chứng ô là terminal, mà ở chế độ này
            // không câu hỏi nào được đặt ra để thấy lại nó: "nam", ⎋, rồi "Ddawngr" ở xterm.js từng ra "DĐdawngr" — người rà, 01/01/2027.)
            (last, older, recent, prior, owesLine) = (nil, nil, [], [], false)
            forgetEverything()
            return docsForgotten()
        }
        let waiting = pending
        keyEnded(inserted: text, keepsFocus: enter || backspace, enter: enter)
        if text != nil { pending = waiting + pending }
        docsForgotten()
    }
    /// Trang đã làm xong mọi phím, và trong ô là đúng những gì sổ ghi, chỉ khác là nó tự viết hoa chữ đầu vài từ (Google Docs viết hoa đầu câu khi từ vừa hết). Phiên gõ so đúng từng chữ nên không nhận ra từ ấy nữa: phím dấu
    /// đã đi nguyên văn trong nó thì nằm lại mãi ("gif" thành "Gif" — bộ mô phỏng, 01/01/2027).
    private func recased(_ seen: String?) -> Bool { confirmed && barrier?.sure == true && asWritten(seen).map { !$0 } ?? false }
    /// Trong ô là đúng những gì sổ ghi, tới từng chữ (true), hay chỉ khác vài chữ đầu từ đã thành hoa (false). nil: còn khác nữa (ô viết hoa cả mã giảm giá, ô tự cắt hay tự chèn gì đó).
    private func asWritten(_ seen: String?) -> Bool? {
        guard let seen, let base = paper.base else { return nil }
        let have = Array(seen.utf16.dropFirst(base)), units = paper.units
        guard have.count == units.count else { return nil }
        if have == units { return true }
        return units.indices.allSatisfy { i in
            have[i] == units[i] || (0x61...0x7a).contains(units[i]) && have[i] == units[i] - 0x20 && (i == 0 || [0x20, 0xa0, 0x0a].contains(units[i - 1]))
        } ? false : nil
    }
    /// `seen`: chữ từ đầu ô tới con trỏ (`caret`) như bộ đệm đang cho thấy, nếu biết.
    /// (Ở một ô thường thì chỉ sửa khi trong đó có ký tự xoá bộ gõ đã lỡ đưa vào, hay phím dấu đã đi nguyên văn — cả dòng, hay lúc chờ biết chỗ: ngoài các trường hợp ấy chữ trong ô là do chính
    /// phiên gõ làm ra.)
    /// `idle`: tay đã nghỉ một lúc. Trang đã làm xong mọi phím mà trong ô vẫn còn phím thô thì không gì khác sửa nữa (trang chậm hơn nhịp gõ hai ba lần suốt cả câu: phiên gõ đã thôi theo các từ ấy).
    public func docsPlan(_ docs: Docs, caret: Int, seen: String?, idle: Bool = false, options: EngineOptions) -> DocsPlan? {
        guard paper.known, isDocs && !paper.ofLine || owesLine || awaitsPlace || paper.units.contains(0x7f) 
            || docsLike && (recased(seen) || idle && !story.erases && barrier?.key == keys && barrier?.sure == true && asWritten(seen) != nil), let meant = story.outcome(options: options) else { return nil }
        let have = Array(paper.text), base = paper.base ?? 0
        var want = Array(meant.text)
        // (Chữ hoa có trong sổ mà người dùng không gõ là do trang viết, một lần sửa trước đã theo nó: giữ. Không thì "Á cụ" bị viết lại thành "á cụ" — gõ thật ở Helium, 02/01/2027.)
        for i in 0..<min(have.count, want.count) where have[i] != want[i] {
            guard String(have[i]) == want[i].uppercased() else { break }
            want[i] = have[i]
        }
        var same = zip(have, want).prefix { $0 == $1 }.count, edit: (deleting: Int, at: Int, units: Int, new: String)?
        if have != want {
            // (Lúc còn giấu chữ mà chỉ phải thêm chữ thì vẫn thay ký tự cuối: chèn suông một ký tự cùng lúc với chữ của phím là trang thấy phím 229.)
            if docs == .hidden, same == have.count, same > 0 { same -= 1 }
            let at = String(have[..<same]).utf16.count
            edit = (have.count - same, base + at, paper.units.count - at, String(want[same...]))
        }
        // (Trang còn tụt lại thì trước khi tới lần sửa này nó còn báo về từng khúc của chữ cũ. `seen` tính từ đầu ô; phiên gõ thì theo chữ từ `base`. Cuối nó có khi chỉ là chữ trình duyệt đoán: trang mới
        // báo "n", bộ đệm "nh", rồi gõ tiếp "e" là bộ đệm "ne|h" — khúc nào của sổ cũng còn có thể thấy lại. "nhe1" gõ dồn ở ô vừa được đưa con trỏ tới từng ra "née": người rà, 01/01/2027.)
        // (Chữ nào trang đã tự đổi — chữ đầu câu viết hoa — thì phiên gõ theo đúng chữ đang có trong ô.)
        let old = Array((seen ?? "").utf16.dropFirst(base)), told = zip(old, paper.units).prefix { $0 == $1 || Self.plain($0) == Self.plain($1) }.count
        let units = old.prefix(told) + paper.units.dropFirst(told), still = min(told, String(have[..<same]).utf16.count)
        var rest = String(decoding: Array(String(want).utf16).dropFirst(still), as: UTF16.self)
        if let found = edit, still < told, still == found.at - base, old[still] != paper.units[still], String(decoding: [old[still]], as: UTF16.self).first?.isUppercase == true {
            // (Chính chữ trang vừa viết hoa nằm trong đoạn phải sửa: "a1 " trang đã đổi thành "A1 " thì phải ra "Á ".)
            rest = rest.prefix(1).uppercased() + rest.dropFirst()
            edit?.new = found.new.prefix(1).uppercased() + found.new.dropFirst()
        }
        let text = String(decoding: old.prefix(still), as: UTF16.self) + rest
        let passing = confirmed ? [String(decoding: units, as: UTF16.self)] : (1...max(units.count, 1)).suffix(40).map { String(decoding: units.prefix($0), as: UTF16.self) }
        return DocsPlan(shown: docs == .shown, whole: caret - base == paper.units.count, text: text, word: meant.word, base: base, edit: edit, stained: [String(decoding: old, as: UTF16.self)] + passing, inserts: confirmed ? [] : paper.inserts)
    }
    /// Từ lúc gắn đã có lần cho thấy chắc nó là Google Docs.
    public var isDocs: Bool { sawPlace || wasWindow }
    /// Chữ trong tài liệu đúng là chữ phải có, và phiên gõ đang theo nó. `shown`: từ đây nó là một ô thường. `done`: trang đã xử lý hết, không cần sổ nữa.
    public mutating func docsSettled(shown: Bool, now: Double, done: Bool) {
        let (story, paper) = (self.story, self.paper)
        (mustClean, stained, awaitsPlace) = (false, nil, false)         // (vừa sửa rồi: dọn thêm lần nữa theo lần xem ở đầu phím này là ăn vào chữ đứng sau con trỏ)
        if shown {
            if !keepsText { keepsTextNow(now) }
        } else if !window {
            (window, pile) = (true, guesses)
            (showsPlace, plausible, swallowed, intact, sure) = (true, true, true, true, true)
            (hasOwnMarks, keepsSome, xtermHere, nearXterm, rangesPrint, clearsItself, keepsNothing, drawsItself) = (false, false, false, false, false, false, false, false)
            xterm = XtermField()
            (previous, pending, last, older, prior, stained) = (Snapshot(known: [], caret: 0, settled: confirmed), [], nil, nil, [], nil)
        }
        if done { self.story.lost(); self.paper.lost() } else { (self.story, self.paper) = (story, paper) }
        docs = nil
    }
    /// Lúc bộ gõ được gắn vào, ô trống trơn; và từ đó trang đã báo gì về chưa.
    private var emptyAtFirst = false, reported = false
    /// Từ lúc gắn, chính người dùng đã gõ dấu "_": từ đó thấy nó trong ô không còn nói lên gì (xoá đi rồi thì trang chậm vẫn báo nó về muộn).
    private var placeTyped = false
    /// Đã hỏi (`mayProbe`), một lần mỗi lần gắn.
    private var probedOnce = false
    /// Trang đã xử lý các chữ gõ thẳng mà ô vẫn như trống: terminal, hay Google Docs vừa tải. Hai thứ ấy trông y hệt nhau, và hỏi được: đưa một ký tự vào một vùng không hề có trong ô.
    /// Ô nhập của terminal thì trình duyệt bỏ lần ấy, trang không hay biết; Docs thì đặt lại dấu "_" và trình duyệt được báo — chữ trong tài liệu không đổi gì.
    public var mayProbe: Bool { emptyAtFirst && !reported && !probedOnce && !placeholder && !keepsText && !keepsSome && !hasOwnMarks && !xtermHere && !nearXterm && !marked && known && !everything.isEmpty }
    /// … đáng xem lại bộ đệm ngay sau rào không, dù chưa có gì phải sửa: hai chữ gõ thẳng là đủ làm bằng chứng.
    public var mayTurn: Bool { emptyAtFirst && !reported && !probedOnce && !placeholder && !keepsText && !marked && everything.count >= 2 }
    /// `until`: câu trả lời tới trong chừng ấy, hay không bao giờ.
    public mutating func probed(until: Double = -.infinity) { (probedOnce, justProbed, answersUntil) = (true, true, until) }
    private var answersUntil = -Double.infinity
    /// Đã hỏi mà còn phải đợi câu trả lời bao lâu nữa; nil: không đợi gì.
    public func awaits(at now: Double) -> Double? { probedOnce && !placeholder && !keepsText && docs == nil && now < answersUntil ? answersUntil - now : nil }
    /// … hay hỏi ngay sau chữ đầu tiên, vừa khi trang xử lý xong nó, chưa cần bằng chứng nào: phím dấu hay tới liền sau chữ ấy ("d9"), đợi có bằng chứng rồi mới hỏi thì phím ấy phải
    /// đi trước câu trả lời, và con số lóe lên trong tài liệu. Chỉ ở chỗ từng là một tab Docs vừa mở (GTVInput: `DocsPlaces`).
    public var mayAsk: Bool {
        emptyAtFirst && !reported && !askedOnce && !probedOnce && !placeholder && !keepsText && !keepsSome && !hasOwnMarks && !xtermHere && !nearXterm && !marked && !everything.isEmpty && barrier?.key == keys
    }
    private var askedOnce = false, askedAt = -Double.infinity
    public mutating func asked(at now: Double) { (askedOnce, askedAt) = (true, now) }
    /// Câu trả lời của lần hỏi ấy tới sau một nhịp vẽ (đo ở Helium, 29/12/2026: 10–21 ms). Còn phải đợi nó bao lâu nữa; nil: không đợi gì.
    public func answerDue(at now: Double) -> Double? {
        guard askedOnce, emptyAtFirst, !reported, !probedOnce, !placeholder, !keepsText, now - askedAt < Self.answersWithin else { return nil }
        return Self.answersWithin - (now - askedAt)
    }
    private static let answersWithin = 0.03
    /// Đã hỏi, quá hạn mà không có câu trả lời.
    public var unanswered: Bool { askedOnce && !placeholder }
    /// Chỗ con trỏ trong sổ `everything`, và chữ từ một chỗ như thế tới con trỏ: đúng những gì đang nằm trong tài liệu. nil: sổ đã phải bỏ từ lúc ấy.
    public var ledgerMark: (epoch: Int, at: Int) { (epoch, cursor) }
    public func ledger(since mark: (epoch: Int, at: Int)) -> String? { window && mark.epoch == epoch && (0...cursor).contains(mark.at) ? text(mark.at..<cursor) : nil }
    private static let place: UInt16 = 0x5f
    private static let erased = Array(EditWindow.eraser.utf16)
    /// Chữ vừa đưa vào Docs theo cách ấy: trang có thể báo nó về một nhịp trước khi đặt lại "_".
    private var windowText: [UInt16] = []
    /// Bộ gõ vừa thay ký tự trước con trỏ của tài liệu bằng `text`.
    public mutating func gaveInWindow(_ text: String, deleting count: Int = 0) {
        let units = Array(text.utf16)
        paper.edited(deleting: count, with: text)
        if window, cursor >= count {
            everything.removeSubrange((cursor - count)..<cursor)
            everything.insert(contentsOf: units.map { ($0, false, false) }, at: cursor - count)
            cursor += units.count - count
        } else {
            forgetEverything()
        }
        windowText = units
        recent = []
    }
    /// Bộ gõ vừa làm trang phơi cả đoạn văn ra (`EditWindow`): từ phím này (0, 1) là ký tự đầu của đoạn văn, không còn là ký tự trước con trỏ.
    public mutating func windowOpened() {
        let held = booksHold
        booksHold = true
        focusMayHaveMoved()
        booksHold = held
        // (Từ đây tới lúc trang báo cả đoạn văn, bộ đệm vẫn chỉ có dấu "_" và chữ đoán: còn coi là lúc giấu chữ thì phím dấu kế tiếp sửa đúng chữ ĐẦU của đoạn — "tôi đang" ra "đôi dang".)
        (window, pile, emptyAtFirst) = (false, [], false)
        showsPlace = false
        wasWindow = true
        opening = keys + 1
        windowText = []
        recent = []
    }
    /// Từ lần gắn này ô đã có lúc là Google Docs.
    public private(set) var wasWindow = false
    /// Vừa gửi cách làm trang phơi chữ ra (sau phím thứ mấy), chưa thấy kết quả. Trang báo chính chuỗi vừa gửi trước đã, rồi cả đoạn văn cùng phím KẾ TIẾP (Helium): chuỗi
    /// ấy còn đó thì chưa nói lên gì. Báo lại đúng "_", hay phím kế tiếp đã xử lý xong mà không báo gì: cách ấy không còn tác dụng, thôi không thử nữa.
    private var opening: Int?
    public private(set) var openable = true
    /// Focus có thể đã đổi lúc đang ở ô như vậy: không còn bằng chứng, nhưng con trỏ ở xa đầu ô chưa nói lên rằng ô giữ chữ. (Tới khi có
    /// một ô cho thấy nó giữ chữ.)
    private var rebaseNext = false
    private var xtermHere = false
    /// Bộ gõ vừa được gắn lại mà con trỏ đứng đúng chỗ nó đứng lúc rời một ô xterm.js: nhiều phần vẫn là terminal ấy.
    private var nearXterm = false
    public mutating func backAtXterm() { nearXterm = true }
    /// Đoạn cuối của ô lúc đó (ô xterm.js, có ký tự xoá bộ gõ đã đưa): lần xem sau mà đúng đoạn ấy còn đứng trước con trỏ thì vẫn là ô đó
    /// — mũi tên, click trong chính terminal. Không ô thường nào có một đoạn như vậy: ở ô giữ chữ còn có các chữ thường đã gõ.
    private var signature: [UInt16] = []
    private var tailShown: [UInt16] = []
    /// Đoạn ấy kết thúc ở đâu trong ô.
    private var tailEnd = 0
    /// Ngay trước mốc của ô xterm.js không còn là chữ đã thấy ở đó: ô đã bị xoá trắng và có chữ mới, dài bằng (hay hơn) mốc cũ. ("Trời", ⏎, trang đưa con trỏ sang một ô thường, "na2" dồn một cục:
    /// con trỏ lại đúng là 3, trông như ô vừa trống — ký tự xoá từng vào ô ấy.)
    private func headChanged(_ read: (Int, Int) -> String?) -> Bool {
        let seen = tailShown.count - (tailEnd - xterm.base), n = min(seen, xterm.base)
        guard n > 0, seen <= tailShown.count else { return false }
        return read(xterm.base - n, n).map { Array($0.utf16) } != Array(tailShown[(seen - n)..<seen])
    }
    /// Con trỏ của ô lúc đó.
    private var oldEnd = 0
    /// Ở lần xem gần nhất: trước con trỏ có ký tự xoá bộ gõ đã đưa mà ô chưa cho thấy nó giữ chữ — ô nhập ẩn của một xterm.js đã gõ từ trước.
    /// Chưa phải bằng chứng cho phím này, nhưng đủ để không gửi chữ thay kiểu ô web vào đó.
    public private(set) var hasOwnMarks = false
    /// Terminal này TỰ XOÁ TRẮNG ô nhập sau mỗi chuỗi nhận được (wterm — fx.sh): ô chỉ còn đúng chuỗi vừa đưa, thứ xterm.js phải giữ từ trước
    /// đó đã mất. Lần xoá không được báo, nên bộ đệm của trình duyệt còn chuỗi ấy (`hasOwnMarks`) — ở đây nó không phải dấu hiệu của xterm.js:
    /// chuỗi sửa đi được cùng ⏎ và ⌫. (IME Lab 51071486616: nhầm hai loại thì `user⏎` mất ⏎.) Nhớ qua click, mũi tên: vẫn là terminal ấy.
    public private(set) var clearsItself = false
    /// Ngừng gõ lâu hơn thế thì trang có thể đã tự đưa focus sang chỗ khác mà không cần phím / click nào (nhập mã xong, trang mở
    /// terminal): `keepsText` phải được thấy lại.
    private static let keepsTextFor = 3.0

    public init() {}

    /// Bộ gõ vừa được gắn vào một ô.
    public mutating func reset() {
        // (Ô vừa rời đã cho thấy nó giữ chữ: chữ quanh con trỏ là chữ thật. Trang chưa xử lý xong lần chèn cuối: ô nào cũng còn chữ đoán chồng ngược.)
        let typed = keepsText || (barrier?.key ?? -1) < insertedAt ? [] : recent
        let held = placeholder
        self = SwallowedKeysWatch()
        carried = typed
        carriedPlace = held
    }
    /// Các lần chèn gần đây, cũ trước mới sau; và của lần gắn trước, chờ lần xem đầu tiên.
    private var recent: [[UInt16]] = []
    /// Lần chèn cuối là của phím thứ mấy (`keys`, sau khi phím ấy xong).
    private var insertedAt = 0
    private var carried: [[UInt16]] = []
    private var carriedPlace = false

    /// Vừa được gắn lại mà quanh con trỏ vẫn là các chữ gõ ở lần gắn TRƯỚC, chồng ngược lên nhau (lần chèn cuối đứng ngay trước con trỏ, lần trước nó
    /// đứng ngay sau): vẫn là ô ấy, trang chưa lần nào báo chữ về — ô nuốt phím, y như một cặp ngược. Coi "s" của "s|l" là chữ có sẵn trong ô thì "ls",
    /// ⏎, sang ứng dụng khác rồi về gõ "cha2o" ra "cha2ào".
    private func stillStacked(_ before: [UInt16], _ after: (Int) -> [UInt16]?) -> [UInt16]? {
        guard keys == 0, let last = carried.last, let older = carried.dropLast().last, last != older, before.count >= last.count,
              Array(before.suffix(last.count)) == last, after(older.count) == older,
              Array(before.dropLast(last.count).suffix(older.count)) != older else { return nil }
        return older
    }

    /// Rào đồng bộ vừa xong: trang đã xử lý mọi phím gửi trước đó.
    /// `sure`: nó đã trả lời đủ số việc còn nợ; không thì mới chỉ chắc là nó đã bắt đầu phím cuối (`landable` cần hơn thế).
    public mutating func settled(at now: Double, sure: Bool = true) {
        defer { justProbed = false }
        // (Câu trả lời sau `probed`: lần hỏi ấy không đưa chữ nào vào ô, rào của phím này đã xong từ trước. Tính lại từ đầu thì phím tới liền sau đó lại thấy "chưa có bằng chứng" — "DD" ⌫ ⌫ ở một
        // terminal chậm từng thừa một ký tự.)
        if justProbed, let barrier, barrier.key == keys, barrier.sure || !sure { return }
        barrier = (keys, now, sure)
        if sure { if let quiet, quiet.key == keys { self.quiet = (keys, quiet.from, now) } else { quiet = (keys, now, now) } }
    }
    /// Các câu trả lời đủ (`sure`) của trang từ phím cuối, không có gì được gửi thêm: câu đầu và câu cuối lúc nào.
    private var quiet: (key: Int, from: Double, to: Double)?
    /// Trang đã trả lời hai lần cách nhau ít nhất hai nhịp vẽ: có gì muốn báo về phím cuối thì nó đã báo. (Một câu trả lời thì chưa: việc báo chỉ đi ở nhịp vẽ kế tiếp.)
    private static let quietFor = 0.035
    private var saidAll: Bool { quiet.map { $0.key == keys && $0.to - $0.from >= Self.quietFor } ?? false }
    /// Chỉ còn phải biết trang đã xử lý hết chưa: trong ô là "_" cùng chính chuỗi vừa đưa, mà trang thì đã phơi đoạn văn ra (`paperBase`); hay phím dấu đã đi nguyên văn để chờ thấy chữ
    /// (`noticeText`). Hỏi trang thêm một câu.
    public var docsSilent: Bool { paper.known && !saidAll && (almostText || (isDocs || awaitsPlace) && paper.mirrored && !paper.ofLine && paper.base == nil) }
    /// Biết chữ đã gõ nằm ở đâu trong ô, mà trong đó còn phím thô.
    public func docsOwes(_ options: EngineOptions) -> Bool { docsEvident && docsLike && paper.base != nil && !story.erases && story.outcome(options: options).map { $0.text != paper.text } ?? false }
    private var justProbed = false
    /// Trang vừa trả lời thêm cho đủ, chưa có phím nào từ rào ấy.
    public mutating func settledSurely() { if barrier?.key == keys { barrier?.sure = true } }

    /// Rào gần nhất xong SAU phím vừa xử lý: nó xong được bao lâu rồi (giây, tính tới `now`); nil: chưa có rào nào như vậy.
    public func barrierAge(at now: Double) -> Double? {
        guard let barrier, barrier.key == keys else { return nil }
        return now - barrier.at
    }

    /// Mọi thứ đã đưa vào ô từ lần gắn (hay lần cuối con trỏ dời tới một chỗ không biết), đúng như một ô giữ chữ phải có quanh con trỏ (`cursor`): phím gõ thẳng, và cả ký tự mồi, ký tự xoá của các chuỗi
    /// kiểu terminal. `typed`: chữ thường hay chữ số gõ bằng phím — thứ không bao giờ nằm lại trong ô nhập ẩn của một terminal (chuỗi bộ gõ đưa thì xterm.js giữ, dấu cách và chữ hoa cũng vậy). `tells`: … và gõ
    /// TRƯỚC một chuỗi như thế. (Chữ gõ ngay sau chuỗi thì chính trình duyệt đoán vào đúng chỗ ấy, ô là gì cũng vậy.)
    private var everything: [(unit: UInt16, typed: Bool, tells: Bool)] = []
    private var cursor = 0
    private var marked = false
    private var epoch = 0
    private mutating func forgetEverything() { (everything, cursor, marked, epoch) = ([], 0, false, epoch + 1) }
    /// `byLetter`: chữ bộ gõ đưa thay cho đúng một phím chữ thường ("ư" cho phím w): trình duyệt gửi nó như chữ của phím ấy, mà terminal đã in và chặn phím ngay ở keydown — nó cũng không bao giờ
    /// nằm lại trong ô nhập ẩn của một terminal. ("w tuw " ở tab Docs vừa mở: không chữ gõ thẳng nào đứng trước chuỗi kiểu terminal.)
    private mutating func noteEverything(_ units: [UInt16], byKey: Bool, byLetter: Bool = false) {
        if units.contains(0x7f) {
            marked = true
            for i in everything.indices where everything[i].typed { everything[i].tells = true }
        }
        if units.contains(Self.place) { placeTyped = true }
        everything.insert(contentsOf: units.map { ($0, byLetter || byKey && ((0x61...0x7a).contains($0) || (0x30...0x39).contains($0)), false) }, at: cursor)
        cursor += units.count
        if everything.count > 200 { forgetEverything() }
    }
    private func text(_ range: Range<Int>) -> String { String(decoding: everything[range].map(\.unit), as: UTF16.self) }
    /// Từ lúc gắn đã có ⌫, hay phím dời con trỏ: trong ô có thể còn thứ sổ không còn ghi.
    private var unsaid = false
    private mutating func eraseEverything() {
        unsaid = true
        guard let n = text(0..<cursor).last.map({ String($0).utf16.count }) else { return forgetEverything() }
        everything.removeSubrange((cursor - n)..<cursor)
        cursor -= n
    }
    private mutating func moveEverything(left: Bool) {
        unsaid = true
        let next = left ? text(0..<cursor).last : text(cursor..<everything.count).first
        guard let n = next.map({ String($0).utf16.count }) else { return forgetEverything() }
        cursor += left ? -n : n
    }
    /// Đáng xem `kept` ngay không: có cả hai thứ không bao giờ cùng nằm trong ô nhập ẩn của một terminal.
    /// (`keepsSome` thì vẫn phải xem: Docs vừa phơi cả đoạn văn ra, trong đó mới chỉ có dấu cách và chữ bộ gõ đưa, trông y hệt ô của xterm.js — "ư x␡␡␡ư t" nằm lại trong tài liệu, 29/12/2026.)
    /// (Chữ gõ thẳng duy nhất đã bị một lần thay có vùng đổi mất — "a" thành "á" lúc trang Docs đứng hình — thì dấu "_" không ai gõ mà ô từng cho thấy cũng nói lên điều ấy. Chỉ chừng nào sổ
    /// còn đủ từ lúc gắn: focus có thể đã đổi thì dấu ấy là của ô trước — dòng mã "_foo", đoạn dán "_layout.tsx".)
    public var mayKeep: Bool { marked && !keepsText && !notWindow && ((sawPlace && epoch == 0) || everything.contains(where: \.tells)) }
    /// … hay ô ấy là Google Docs lúc còn giấu chữ: sau chuỗi ấy nó chỉ đặt lại dấu "_".
    public var mayHide: Bool { marked && !keepsText && !keepsSome && !notWindow }
    /// Trang đã xử lý xong một chuỗi như thế và trong ô chỉ có đúng nó: ô nhập ẩn của một terminal thật (Docs thì đặt lại dấu "_", hay phơi cả đoạn văn ra).
    private var notWindow = false
    /// Quanh con trỏ có nguyên vẹn mọi thứ ấy: ô GIỮ chữ. Trả về đoạn trước con trỏ và chữ đúng ra phải ở đó; nil: không phải vậy (hay trang chưa báo).
    /// `inWindow`: ô ấy chỉ để lộ dấu "_" (Google Docs lúc chưa phơi đoạn văn ra: chuỗi ấy tới giữa hai phím) — chữ đã vào tài liệu, mà không đọc được.
    /// `at`: đoạn ấy bắt đầu ở đâu trong ô. `proven`: ô đã cho thấy nó giữ chữ theo cách khác (`stained`), chỉ còn cần biết trong nó có gì.
    public mutating func kept(caret: Int?, now: Double, proven: Bool = false, read: (Int, Int) -> String?) -> (dirty: String, clean: String, at: Int, inWindow: Bool)? {
        noticePlace(caret, read)
        guard proven ? marked : mayKeep || mayHide, let caret else { return nil }
        let rest = everything.count - cursor
        // Lúc được gắn vào, ô trống trơn, và sổ có đủ mọi thứ từ đó; nay trước chúng lại có chữ khác: trang vừa phơi cả đoạn văn của nó ra. Ô nhập ẩn của terminal không bao giờ có chữ nào
        // ngoài những gì đã được đưa vào. (Sau ⌫ thì không nói được: xterm.js bỏ qua phím ấy trong ô nhập, chữ hoa đã xoá vẫn nằm đó mà sổ thì đã quên.)
        let revealed = marked && !keepsText && !notWindow && emptyAtFirst && epoch == 0 && !unsaid && rest == 0 && caret > cursor && cursor > 2
        var inWindow = false, start = caret - cursor
        let settled = barrier.map({ $0.key == keys && now - $0.at >= Self.barrierMargin }) == true
        if settled, saidAll, holdsPlace(caret: caret, read: read) {
            // Đoạn văn đang có đúng một chữ trước chuỗi ấy: con trỏ của nó tình cờ là con số trình duyệt vừa được báo, nên trang phơi chữ ra mà trình duyệt không báo gì thêm. (Nhiều
            // hay ít hơn một chữ thì con số đã khác, và cả đoạn văn đã được báo.) Trong ô của trang giờ là chữ ấy rồi tới chuỗi ấy, từ đầu ô.
            start = 0
        } else if !(mayKeep || proven || revealed) || caret < cursor || read(caret - cursor, cursor) != text(0..<cursor) || (rest > 0 && read(caret, rest) != text(cursor..<everything.count)) {
            if mayKeep || proven, rest == 0, let shown = shownSoFar(caret: caret, proven: proven, read: read) {
                // Trang chậm: nó mới báo tới giữa sổ, phần còn lại đã gửi và đang tới sau. Lần dọn đi sau chúng nên tính cả sổ.
                start = caret - shown
            } else {
            guard !proven, mayHide, settled, caret == 1, read(0, 1) == String(decoding: [Self.place], as: UTF16.self), read(1, 1) == nil,
                  !everything.contains(where: { $0.unit == Self.place }) else { return nil }
            inWindow = true
            }
        }
        // Trong ô có đúng từng ấy ký tự: mỗi ký tự xoá bỏ thật ký tự đứng ngay trước nó. Xoá lẹm quá đầu đoạn này ("d" gõ đè lên phần bôi đen, rồi mới tới lúc bắt đầu ghi) thì chỉ khi trước đoạn ấy
        // đúng là chữ các chuỗi nhắm tới.
        var out: [UInt16] = [], excess = 0
        for (unit, _, _) in everything[..<cursor] { if unit != 0x7f { out.append(unit) } else if out.popLast() == nil { excess += 1 } }
        var dirty = text(0..<cursor)
        let clean = String(decoding: out, as: UTF16.self)
        if excess > 0 {
            let before = given.cleanedAll(everything[..<cursor].map(\.unit)).before
            if before.count == excess, inWindow || (start >= excess && read(start - excess, excess).map({ Array($0.utf16) }) == before) {
                dirty = String(decoding: before, as: UTF16.self) + dirty
                start -= excess
            }
        }
        if inWindow {
            // (Từ đây sổ có đúng thứ đang nằm trong tài liệu: nơi gọi dọn nó ngay — `gaveInWindow`.)
            for i in everything.indices { everything[i].tells = false }
            (marked, window, pile) = (false, true, [])
            return (dirty, clean, 0, true)
        }
        keepsTextNow(now)
        mustClean = false
        return (dirty, clean, max(start, 0), false)
    }
    /// Ô giữ chữ, chắc chắn: mọi bằng chứng ngược lại trước đó là giả.
    private mutating func keepsTextNow(_ now: Double) {
        forgetEverything()
        emptyAtFirst = false
        keepsText = true
        keptAt = now
        window = false
        (intact, swallowed, sure, plausible, pageReported) = (false, false, false, false, false)
        (rangesPrint, keepsSome, xtermHere, nearXterm, hasOwnMarks, showsPlace, showsPlainText) = (false, false, false, false, false, false, false)
        xterm = XtermField()
        (previous, pending, last, older, prior, stained) = (nil, [], nil, nil, [], nil)
    }
    /// Trước con trỏ (ở cuối ô) có đúng bao nhiêu đơn vị ĐẦU của sổ, gồm ít nhất một chuỗi kiểu terminal — và, chưa có bằng chứng nào khác, một chữ gõ thẳng đứng trước nó.
    /// (Chữ gõ thẳng ấy phải nằm trong phần khớp: xterm.js giữ chữ hoa, dấu cách và các chuỗi, nên cuối ô của nó có khi trùng đầu sổ — "D9␡␡Đ" — mà nó vẫn là terminal.)
    private func shownSoFar(caret: Int, proven: Bool, read: (Int, Int) -> String?) -> Int? {
        guard cursor > 2, let first = everything.firstIndex(where: { $0.unit == 0x7f }), read(caret, 1) == nil else { return nil }
        let n = min(caret, cursor - 1)
        guard n > first, let shown = read(caret - n, n).map({ Array($0.utf16) }), shown.count == n else { return nil }
        let units = everything[..<cursor].map(\.unit)
        return stride(from: n, to: first, by: -1).first { m in shown[(n - m)...].elementsEqual(units[..<m]) && (proven || everything[..<(units[..<m].lastIndex(of: 0x7f) ?? 0)].contains(where: \.typed)) }
    }

    /// Trong bộ đệm có đúng dấu "_" — thứ chỉ có trang Docs mới đặt vào — rồi tới chuỗi kiểu terminal vừa đưa cùng một phím, mà trước chuỗi ấy bộ gõ mới thấy một chữ gõ thẳng.
    /// Chờ trang trả lời xong (`kept`) là biết đoạn văn có gì.
    public func holdsPlace(caret: Int?, read: (Int, Int) -> String?) -> Bool {
        guard mayKeep, let caret, caret == everything.count, cursor == caret, caret > 2, (sawPlace && epoch == 0) || everything[0].tells, everything[0].unit != Self.place,
              everything[1...].allSatisfy({ !$0.typed && $0.unit != Self.place }), chunkKey == keys, read(caret, 1) == nil else { return false }
        return read(0, caret) == String(decoding: [Self.place] + everything[1...].map(\.unit), as: UTF16.self)
    }

    /// Bộ đệm chỉ gồm các chữ trình duyệt tự đoán, chồng ngược: trang đã xử lý chúng mà chưa một lần báo gì về, và từ đó bộ đệm chưa đổi. Mũi tên, ⇧ mũi tên không làm nó thành thật.
    private var guessesOnly = false
    /// Từ đứng ngay trước con trỏ trong bộ đệm ấy không phải từ thật đang ở đó: ở một ô như thế thì chỉ sổ các phím đã gõ (`everything`) mới cho biết. ("xin chao", ⇧← bốn lần, "w" ở
    /// Docs vừa tải: bộ đệm "o|ahc nix" từng cho ra "ơ".)
    public private(set) var misleads = false
    private static func lastWord(_ units: ArraySlice<UInt16>) -> String { String(String(decoding: units, as: UTF16.self).reversed().prefix(while: \.isLetter)) }

    /// Focus có thể đã sang ô khác mà bộ gõ không được gắn lại (phím tắt ⌘, click, chuột dời): những gì đã ghi là của ô trước.
    public mutating func focusMayHaveMoved() {
        forgetEverything()
        if !booksHold {
            story.lost()
            paper.lost()
            (owesLine, awaitsPlace) = (false, false)
        }
        (docs, landedText, mustClean) = (nil, false, false)
        (echoed, caretFollows, rangeTest, toldSpots, keptBefore) = (false, false, nil, [], false)
        reported = true                 // (`window` thì còn: mỗi lần xem bộ đệm đều phải thấy lại dấu "_" của nó)
        notWindow = false
        chunkKey = 0
        wholeShown = nil
        keepsText = false
        intact = false
        heldReleased = false
        provenHere = false
        last = nil
        older = nil
        prior = []
        given.lineEnded()
        rangesAwaited = 0
        rangesPrint = false
        rebaseNext = xtermHere
        sure = false
        oldEnd = 0
        if keepsSome, tailShown.contains(0x7f) { signature = tailShown }
        tailShown = []
        hasOwnMarks = false
        keepsSome = false
        xterm = XtermField()
        drawsItself = false
        vanished = 0
        plausible = false
        swallowed = false
        stained = nil
    }

    /// Con trỏ bộ đệm còn ở gần chỗ bộ theo dõi đang xét (xa hơn: ô giữ chữ).
    public func near(_ caret: Int) -> Bool { caret - xterm.base <= Self.window }

    /// Một phím vừa tới (chưa xử lý). `caret`: con trỏ bộ đệm báo (nil: ô không cho biết, hay đang có vùng chọn); `now`: lúc
    /// phím được BẤM; `read(location, length)`: chữ của bộ đệm ở vùng đó — nil nếu vùng vượt quá chữ đang có.
    public mutating func keyBegan(caret: Int?, now: Double, read: (Int, Int) -> String?) {
        let rested = now - pressedAt >= Self.pause
        pressedAt = now
        look(caret: caret, now: now, read: read)
        beganSure = confirmed && barrier?.sure == true
        if rested, !intact { xterm.paused() }
    }
    /// Tay nghỉ lâu hơn thế: trang có thể đã tự xoá trắng ô (`XtermField.fresh`).
    private static let pause = 0.25
    private var pressedAt = -Double.infinity
    /// ⏎ gần nhất: ô chat của trang chậm có thể tự xoá trắng SAU đó một lúc, cuốn theo các chữ vừa gõ tiếp — chữ mất kiểu đó trông y như chữ
    /// xterm.js không giữ, nên chữ gõ ngay sau ⏎ không làm bằng chứng.
    private var enterAt = -Double.infinity
    private static let clearsWithin = 0.5
    /// Chỉ vì thế mà không tính được trong ô có gì (`XtermField.trustFirst`).
    private var sinceEnter = false

    /// Ô đã biết là giữ chữ (`keepsText`, còn hiệu lực ở phím bấm lúc `now`): phím này không cần xem gì. Gọi thay `keyBegan`.
    public mutating func skips(now: Double) -> Bool {
        guard keepsText else { return false }
        if now - keptAt > Self.keepsTextFor {
            focusMayHaveMoved()
            return false
        }
        keptAt = now
        previous = nil
        pending = []
        rangesAwaited = 0
        pageReported = false
        showsPlainText = false
        return true
    }

    /// Trang vừa tự xoá trắng ô mà không báo (`TextClient.webFieldWasCleared`): các chữ gõ trước đó mất vì vậy, không phải vì ô nuốt chúng. Không bỏ chúng khỏi
    /// sổ thì "a", gửi đi, "Á" trông đúng như xterm.js chỉ giữ chữ hoa — và ký tự xoá vào ô chat.
    public mutating func fieldCleared() {
        guard !intact else { return }
        xterm = XtermField()
        last = nil
        older = nil
        prior = []
    }

    /// Con trỏ và chữ trước nó đúng như lần nghỉ tay trước ở một ô GIỮ chữ (`TextClient.webFieldIsSame`): vẫn là ô ấy, khỏi chờ thấy lại.
    public mutating func sameField(now: Double) {
        guard !intact, !hasOwnMarks, !rangesPrint, !keepsSome else { return }
        keepsText = true
        keptAt = now
        plausible = false
        swallowed = false
    }

    /// Chữ trước con trỏ (`stained`) sau khi dọn (`GivenChunks.cleaned`).
    public func cleaned(_ text: String) -> String { given.cleaned(text) }

    /// Từ lần xem gần nhất tới giờ trang chưa báo gì: bộ đệm vẫn đúng là lần đó cộng thứ vừa chèn. Chỉ đọc, không ghi nhận gì.
    public func silent(caret absolute: Int?, read absoluteRead: (Int, Int) -> String?) -> Bool {
        let start = xterm.base
        func read(_ location: Int, _ length: Int) -> String? { absoluteRead(start + location, length) }
        guard !keepsText, let previous, let caret = absolute.map({ $0 - start }), caret >= 0, caret <= Self.window,
              let before = caret == 0 ? [] : read(0, caret).map({ Array($0.utf16) }) else { return false }
        if chunks.contains(where: { $0.text == before }), read(caret, 1) == nil { return true }    // tiếng vọng của chuỗi bộ gõ đưa
        guard let expected = Self.expected(previous, pending, caret: caret), before == Array(expected.prefix(caret)) else { return false }
        let count = min(expected.count - caret, Self.tail)
        return count <= 0 || read(caret, count).map { Array($0.utf16) } == Array(expected[caret..<(caret + count)])
    }

    /// Bộ đệm phải là gì nếu từ lần xem `previous` tới giờ trang không báo gì: bộ đệm lúc đó, cộng chuỗi vừa chèn nằm ngay trước con
    /// trỏ hiện giờ (không chèn gì: y nguyên). nil: con trỏ ở chỗ không thể có.
    private static func expected(_ previous: Snapshot, _ pending: [[UInt16]], caret: Int) -> [UInt16]? {
        guard let final = pending.last else { return previous.caret == caret ? previous.known : nil }
        let at = caret - final.count
        guard at >= 0, at <= previous.known.count else { return nil }
        return Array(previous.known[..<at]) + pending.reversed().joined() + Array(previous.known[at...])
    }

    /// Xem lại bộ đệm giữa hai phím, sau rào của phím vừa rồi (`now`: lúc này): có bằng chứng chưa. Dùng khi một từ đang chờ
    /// được sửa lại trên dòng lệnh (`Session.webRepairPending`).
    public mutating func recheck(caret: Int?, now: Double, read: (Int, Int) -> String?) -> Bool {
        if let caret, caret > xterm.base, near(caret), read(xterm.base, caret - xterm.base) == nil {
            // Trang vừa báo ngay giữa hai câu hỏi (con trỏ, rồi chữ trước nó): con số ấy không còn đúng, chưa nói lên gì. Lần sau xem lại.
            pageReported = false
            return false
        }
        look(caret: caret, now: now, read: read)
        return swallowed && (!owesLine || provenHere) && !unechoed
    }

    /// Lần xem vừa rồi làm mất bằng chứng đã có (`before`: bộ theo dõi lúc trước nó), hay thấy trang báo chữ về.
    public func turned(from before: SwallowedKeysWatch) -> Bool { before.intact && !intact || pageReported || keepsText && !before.keepsText }

    /// Phím dấu đang bị giữ lại, chưa vào ô, mà con trỏ trên màn hình đi thêm đúng một ô bằng chữ trước nó: chính trang đã in phím ấy ở keydown. Ô nhập ẩn đi theo con
    /// trỏ của terminal như vậy là của xterm.js. (Từ mở đầu bằng chữ hoa — "Ừ", "Ở" — thì đây là bằng chứng duy nhất: xterm.js giữ chữ hoa trong ô như một ô thường.)
    public mutating func pagePrintedHeldKey() {
        guard !keepsText else { return }
        intact = true
        swallowed = true
        plausible = true
        sure = true
        keepsSome = true
        clearsItself = false
        xtermHere = true
    }
    /// Phím dấu đang bị giữ lại sắp được đưa vào ô nguyên văn vì con trỏ trên màn hình cho thấy ô có thể là terminal: chuỗi có nó là chuỗi kế tiếp.
    public mutating func releasesHeldKey() {
        heldReleased = true
        releasedLooksOdd = true
    }
    public private(set) var heldReleased = false
    /// Sau lúc ấy con trỏ trên màn hình vẫn như ở một terminal (GTVInput đặt trước mỗi lần xem). Ô thường vừa bị trang xoá trắng rồi nhận phím ấy cũng chỉ có đúng nó — nhưng
    /// con trỏ của nó thì đứng ngay sau một chữ.
    public var releasedLooksOdd = true

    /// Bộ gõ vừa chèn một chuỗi vào ô NGOÀI lúc xử lý phím (lần sửa lại cả từ), ngay sau một lần `recheck`.
    public mutating func insertedBetweenKeys(_ text: String) {
        let units = Array(text.utf16)
        guard !units.isEmpty else { return }
        quiet = nil
        noteEverything(units, byKey: false)
        paper.inserted(text, inKey: false)
        guessing = true
        pending.append(units)
        recent = Array((recent + [units]).suffix(4))
        (olderAlone, olderByUs) = (lastAlone, lastByUs)
        lastAlone = true
        lastByUs = true
        older = last
        last = units
        given.note(units)
        // (Ngoài phím thì trình duyệt đưa nó vào ô như chữ của bộ gõ, một ký tự cũng vậy: xterm.js giữ lại, terminal nào cũng báo nó về. Trong phím thì một ký tự đi như
        // một phím gõ thẳng.)
        xterm.inserted(units, composed: true)
    }

    /// Bộ gõ vừa gửi `text` thay `length` đơn vị ở `location` (tính từ đầu ô), trong hay ngoài lúc xử lý phím.
    /// `now`: chỉ cần khi ô còn phải thử (`untried`).
    public mutating func replaced(at location: Int, length: Int, with text: String, now: Double? = nil) {
        let units = Array(text.utf16)
        if untried, let now { rangeTest = (now, !toldSpots.contains(location + units.count), location + units.count) }
        paper.replaced(at: location, length: length, with: text)
        (lineRanged, quiet) = (true, nil)
        // (Google Docs lúc còn giấu chữ: trong ô chỉ có một dấu "_", nên thay (0, 1) là thay ký tự ngay trước con trỏ của tài liệu, vùng khác thì trang bỏ.)
        if location == 0, length == 1, cursor > 0 {
            everything.replaceSubrange((cursor - 1)..<cursor, with: units.map { (unit: $0, typed: false, tells: false) })
            cursor += units.count - 1
        }
        if intact, keepsSome, location + length <= xterm.base {
            xterm.base += units.count - length              // (dọn phần đã xem của ô xterm.js: phần sau nó chỉ dời đi)
            return
        }
        // (Ở một ô đã biết là giữ chữ thì không có gì phải chờ. Không vậy thì "chào em", ⏎ — ô chat trống lại — trông như chữ thay không ở lại, và từ đầu của tin
        // sau nằm nguyên phím: "U72".)
        rangesAwaited = keepsText ? 0 : min(rangesAwaited + 1, 8)
        recent = []                                 // (chữ vừa chèn đã bị thay: nó không còn là chữ đoán đứng quanh con trỏ — `stillStacked`)
        xterm.replacedInBlink(at: location, length: length, with: units)
    }

    /// Chưa biết ô là gì, mà trong ô có đúng những thứ xterm.js giữ lại (dấu cách, chữ hoa, chữ bộ gõ đưa) và trang vừa báo như vậy.
    public var maybeXterm: Bool {
        guard confirmed, !keepsText, !intact, let previous else { return false }
        return xterm.keeps(previous.known, upTo: previous.caret) && !xterm.mayBeCleared(previous.known)
    }

    /// Phím ra ký tự này thì xterm.js để cho keypress (chữ hoa A–Z, dấu cách).
    public static func leftToKeypress(_ key: String) -> Bool { key.utf16.count == 1 && XtermField.stays(key.utf16.first!) }

    /// Ô (nếu là của xterm.js) nhận được một lần thay `length` đơn vị ở `location`: vùng nằm trong chữ nó đang giữ.
    public func takesRange(at location: Int, length: Int) -> Bool { xterm.takesRange(at: location, length: length) }

    /// Phím đang xử lý tới dồn cục (GTVInput: `ClientAdapter.keysCrowd`): các phím sau đang đứng ngay sau nó. xterm.js đọc chuỗi bộ gõ đưa bằng một hẹn giờ mà trình duyệt hoãn tới khung
    /// hình kế tiếp, còn chữ gõ thẳng thì nó gửi đi ngay: sửa bây giờ là chữ sau vượt lên trước ("dẳng", "tuờng" — đo trên trang thật, IME Lab 51531591198).
    /// (Từ 1.24.0 chỉ còn khi trang đứng hình tới mức không chờ được: `ClientAdapter.letChunkLand`.)
    public var crowded = false
    /// Trang vừa trả lời câu hỏi gần nhất quá chậm (GTVInput đặt trước mỗi lần xem): lần báo tới lúc này có thể là của trước chuỗi vừa đưa.
    public var pageLate = false
    /// Chữ của ô ở lần trang báo gần nhất, nếu đó đúng là mọi chữ đã gõ vào một ô giữ chữ.
    private var wholeShown: [UInt16]?
    /// Trình duyệt không cho biết con trỏ của ô ở đâu trên màn hình (GTVInput đặt trước mỗi lần xem): ô nhập ẩn của xterm.js trong VS Code.
    public var hidesCaret = false
    /// Ở phím đang xử lý đủ bằng chứng để gõ kiểu terminal.
    public var provenNow: Bool { !crowded && known }
    /// Đã biết ô là terminal, dù lúc này có gửi được chuỗi sửa hay không.
    /// (Dòng mới gõ dồn cục sau ⏎: bằng chứng mang từ dòng trước sang thì chưa nói lên gì, trang có thể vừa đưa con trỏ sang một ô khác.)
    public var known: Bool { (swallowed || (sure && intact)) && (!owesLine || provenHere) && !unechoed }
    /// Dòng ấy sắp được gửi đi: chưa gì trái với việc ô vẫn là terminal của dòng trước thì coi như đúng vậy.
    public mutating func trustLine() {
        guard intact, !placeholder, !keepsText, !showsPlainText, !landedText, !pageReported, !unechoed else { return }
        (swallowed, sure, provenHere, crowded) = (true, true, true, false)
    }
    /// Từ ⏎ cuối (hay từ lần cuối con trỏ có thể đã dời) đã có bằng chứng MỚI: chữ gõ sau đó không nằm lại trong ô.
    private var provenHere = false

    /// Lần sửa đầu của từ (phím chưa xử lý, đã xem bộ đệm): true — terminal, sửa bằng ký tự xoá; nil — chưa nói được, phím đi nguyên văn
    /// rồi từ được sửa khi biết; false — ô thường. `typedBefore`: đã có ký tự nào của từ vào ô chưa; `caretUnmoved`: con trỏ trên màn
    /// hình đứng yên sau ký tự đó (xem trên).
    public func verdict(typedBefore: Bool, caretUnmoved: Bool) -> Bool? {
        if provenNow { return true }
        // Các chữ vừa gõ nằm lại đúng thứ tự trong ô: ô giữ chữ — con trỏ trên màn hình đứng yên hay không có (khung chat trong VS Code) cũng vậy.
        // Tới 1.15.7 ô như thế vẫn bị coi là "chưa rõ" ở phím dấu ĐẦU TIÊN, nên "cu5" nằm nguyên tới khi gõ thêm một phím nữa.
        // (`wantsEcho`, ô cao như một ô giữ chữ: trang vừa báo về một thứ không phải chữ trình duyệt đoán, cũng không phải thứ xterm.js để lại — nó đang cho thấy chữ gõ thẳng, chỉ là chậm một phím.)
        if keepsText || unechoed || (wantsEcho && likePlain && !echoed && !intact && previous != nil) { return false }
        if placeholder { return nil }
        // (Vừa gõ ở một xterm.js, chưa có gì cho thấy đã sang ô khác: một chữ hoa nằm trong ô không nói lên gì. Coi là ô thường thì "Đúng rồi" ra
        // "DĐ9uú1ng roĐôúĐồúi" — IME Lab 51335276728.)
        return intact || rangesPrint || hasOwnMarks || xtermHere || nearXterm || missesTyped || (typedBefore && caretUnmoved) ? nil : false
    }

    /// Ở lần xem gần nhất trang đã xử lý hết các phím mà trong ô chỉ có những thứ xterm.js giữ lại (và chữ trình duyệt đoán cho phím cuối), thiếu ký tự đã gõ
    /// xen giữa ("D9a" mà chỉ có "Da"). Chưa phải bằng chứng — ô tự bỏ chữ số cũng vậy —, nhưng đủ để chưa gọi nó là ô thường.
    private var missesTyped: Bool {
        guard confirmed, !keepsText, !intact, let previous, previous.known.count == previous.caret else { return false }
        return xterm.misses(previous.known, last: last)
    }

    /// Có nên hỏi chỗ chèn ở phím đang xử lý không: trang đã xử lý hết các phím trước, và chữ vừa gõ là thứ duy nhất chưa rõ trang có nhận không.
    /// (Trước rào thì không: câu hỏi ấy đưa con trỏ của bộ đệm về chỗ trang báo lần cuối, trang chậm thì đó là chỗ cũ.)
    /// Chữ hoa, dấu cách thì chỉ hỏi khi con trỏ trên màn hình đứng yên sau nó (`caretUnmoved`: fx.sh): xterm.js giữ lại những chữ ấy nên ở đó câu trả lời chẳng
    /// nói gì, mà hỏi xong thì trình duyệt không còn biết con trỏ ở đâu — các chữ gõ tiếp không làm thành cặp ngược được nữa ("Đúng" sau một cú click vào
    /// terminal ra "D9u11nà").
    public func landable(caretUnmoved: Bool) -> Bool {
        guard !unechoed, confirmed, barrier?.sure == true, !keepsText, !swallowed || owesLine && !provenHere, lastAlone, !lastByUs, let last, last.count == 1, last[0] != 0x7f else { return false }
        return placeholder || !XtermField.stays(last[0]) || (caretUnmoved && !hasOwnMarks && !keepsSome && !xtermHere)
    }

    /// Có chữ đứng SAU con trỏ: đáng hỏi chỗ chèn không. `before`: vài ký tự ngay trước con trỏ. Ở ô nuốt phím chữ sau con trỏ chỉ là các lần chèn cũ chồng lên
    /// nhau, và khi ấy ngay trước con trỏ luôn là lần chèn cuối.
    public func mayHoldAhead(before: String) -> Bool {
        guard !keepsText, !intact, !hasOwnMarks, !rangesPrint, !keepsSome, !xtermHere, !nearXterm, !before.isEmpty else { return false }
        return recent.last.map { !Array(before.utf16).reversed().starts(with: $0.reversed()) } ?? !guessing
    }
    /// Chỗ chèn đúng là con trỏ: chữ quanh nó là chữ trang báo, không phải chữ đoán. Ô nhập ẩn của terminal không bao giờ có gì sau con trỏ — đây là ô giữ chữ.
    /// (Khung chat của VS Code đang có sẵn "lúc họp", click sau "lúc", 5.)
    public mutating func holdsAhead() {
        keepsText = true
        keptAt = pressedAt
        plausible = false
        swallowed = false
    }

    /// Kết quả hỏi chỗ chèn: con trỏ bộ đệm, và chỗ chữ kế tiếp sẽ được chèn. true: ô nuốt phím; false: trang đã nhận chữ vừa gõ, mà chữ ấy xterm.js
    /// không giữ lại — ô giữ chữ; nil: chưa nói được.
    public mutating func landed(caret: Int, next: Int) -> Bool? {
        guard landable(caretUnmoved: true), let last else { return nil }
        if next == caret {
            guard placeholder || !last.allSatisfy(XtermField.stays) else { return nil }
            keepsText = true
            keptAt = pressedAt
            landedText = true
            mustClean = marked
            // (Bằng chứng mang từ dòng trước sang là của một ô khác.)
            (intact, swallowed, sure, plausible) = (false, false, false, false)
            return false
        }
        guard caret - next == last.count else { return nil }
        // Trình duyệt không báo lại một trạng thái y hệt lần báo trước: gửi đi tin nhắn "a" (trang tự xoá trắng ô, không báo), gõ lại "a" thì chỗ chèn vẫn là
        // của lần trước dù ô đã nhận chữ ấy.
        if let previous, next == last.count, previous.known.starts(with: last) { return nil }
        intact = true
        swallowed = true
        plausible = true
        sure = true
        provenHere = true
        noteEcho(at: -.infinity)
        guessesOnly = true
        // Bỏ cả chữ hoa, dấu cách — những thứ xterm.js giữ lại: ô tự xoá trắng (wterm). Loại ấy in cả phím bộ gõ đang giữ, ngay ở keydown.
        if !keepsSome, !xtermHere, last.contains(where: XtermField.stays) { clearsItself = true }
        // (Chữ hoa, dấu cách ấy đã chắc là không nằm trong ô: lát nữa mà thấy nó ở đó, trước một chuỗi kiểu terminal, thì trang vừa phơi chữ của nó ra.)
        if cursor > 0, last == [everything[cursor - 1].unit] { everything[cursor - 1].typed = true }
        return true
    }

    /// Từ lúc gắn ô đã có lần cho thấy dấu "_" ở đầu, thứ không ai gõ: Google Docs.
    public private(set) var sawPlace = false
    private mutating func noticePlace(_ caret: Int?, _ read: (Int, Int) -> String?) {
        if !sawPlace, emptyAtFirst, !placeTyped, !everything.isEmpty, let caret, caret > 0, read(0, 1) == String(decoding: [Self.place], as: UTF16.self) { sawPlace = true }
    }
    /// `window`: thấy ra nó, hay xem nó còn đó không. true: đúng là ô ấy, không cần xem gì thêm.
    private mutating func lookAtWindow(caret: Int?, read: (Int, Int) -> String?) -> Bool {
        noticePlace(caret, read)
        pile += pending.joined()
        if !window {
            guard placeOnly(caret: caret, read: read) else { return false }
            guard !marked else {
                // Vừa có một chuỗi kiểu terminal đi cùng phím mà trang chưa chắc đã xử lý: lần báo này là của lúc TRƯỚC nó, còn nó thì đang làm trang phơi cả đoạn văn ra. Cứ gõ tiếp như
                // đang gõ, trang báo rồi dọn một lần (`kept`). Coi là ô còn giấu chữ thì phím dấu kế tiếp sửa chữ ĐẦU đoạn. (Trang xử lý xong rồi mà vẫn vậy: xem `kept`.)
                guard !confirmed, intact else { return false }
                (plausible, swallowed) = (true, true)
                (previous, pending) = (nil, [])
                return true
            }
            (window, pile) = (true, guesses)
        } else {
            // Trong ô chỉ được có dấu "_" (hay ký tự, chữ bộ gõ vừa thay) và các chữ trình duyệt đoán.
            var allowed = pile + [Self.place, 0] + Self.erased + windowText
            guard let caret, caret <= Self.window, let before = caret == 0 ? [] : read(0, caret).map({ Array($0.utf16) }) else { window = false; return false }
            var all = before
            while all.count <= allowed.count, let next = read(all.count, 1) { all += next.utf16 }
            for unit in all {
                guard let i = allowed.firstIndex(of: unit) else { (window, showsPlace) = (false, false); return false }
                allowed.remove(at: i)
            }
            guard all.contains(Self.place) || all.contains(Self.erased[0]) || (!windowText.isEmpty && all.starts(with: windowText)) else { (window, showsPlace) = (false, false); return false }
            if all == [Self.place] { pile = [] }
        }
        (showsPlace, plausible, swallowed, intact, sure) = (true, true, true, true, true)
        (hasOwnMarks, keepsSome, xtermHere, nearXterm, rangesPrint, clearsItself, keepsNothing, drawsItself) = (false, false, false, false, false, false, false, false)
        xterm = XtermField()
        (previous, pending) = (Snapshot(known: [], caret: 0, settled: confirmed), [])
        return true
    }

    private mutating func look(caret absolute: Int?, now: Double, read absoluteRead: (Int, Int) -> String?) {
        confirmed = barrier.map { $0.key == keys && now - $0.at >= Self.barrierMargin } ?? false
        let hadPrevious = previous != nil
        // (Xem lại giữa hai phím mà ô không đổi gì: điều đã thấy ở lần xem trước vẫn đúng.)
        let looked = plausible && pending.isEmpty
        plausible = false
        swallowed = false
        pageReported = false
        showsPlainText = false
        stained = nil
        hasOwnMarks = false
        var sameField = false, shrunk = false
        if !hadPrevious, keys == 0 {
            emptyAtFirst = absolute == 0 && absoluteRead(0, 1) == nil
            if emptyAtFirst { story.begin(); paper.begin() }
        }
        if lookAtWindow(caret: absolute, read: absoluteRead) { return }
        if let absolute {
            if !signature.isEmpty {
                sameField = absolute >= signature.count && absoluteRead(absolute, 1) == nil
                    && absoluteRead(absolute - signature.count, signature.count).map { Array($0.utf16) } == signature
                signature = []
            }
            if sameField || rebaseNext {
                // Con trỏ còn tính cả ký tự trình duyệt đoán (gõ ngay trước đó): chỗ chèn thật ở trước nó. Lấy mốc lùi lại một đoạn; có cặp
                // ngược thì biết đúng chỗ (dưới).
                xterm.base = max(0, absolute - 8)
                xterm.replaced()
            }
            if absolute < xterm.base || (xterm.clearing && headChanged(absoluteRead)) { xterm.base = 0 }         // ⏎ vừa xoá trắng ô (hay focus đã sang ô khác)
            if sameField { oldEnd = absolute } else { shrunk = absolute < oldEnd }
            if shrunk { oldEnd = 0 }
            rebaseNext = false
            // wterm: ô chỉ có đúng chuỗi vừa đưa, từ đầu ô — những gì trước đó đã bị nó xoá.
            // (Mốc đứng ngay SAU chính chuỗi ấy, và từ đó không có chuỗi nào như vậy được đưa thêm: nó là thứ đầu tiên vào ô sau ⏎, không có gì trước nó để mà xoá. Xterm.js từng bị coi là wterm ở
            // đó: "D9e5p" ⏎ "ve62" ra "vêề" — người rà, 01/01/2027. Mà chữ đứng trước mốc đã khác lúc lấy mốc, hay từ lúc ấy một chuỗi y như vậy đã được đưa thêm, thì nó là chuỗi MỚI, chỉ dài đúng
            // bằng chuỗi cũ: "ệ" rồi "đ" gõ nhanh ở wterm — Helium, cùng ngày.)
            if xterm.base > 0, absolute <= Self.window, let all = absoluteRead(0, absolute).map({ Array($0.utf16) }),
               absolute > xterm.base || pending.contains(all) || xterm.took(all) || headChanged(absoluteRead), chunks.contains(where: { $0.text == all }), absoluteRead(absolute, 1) == nil {
                // (… kể cả khi trước đó đã tưởng nó là xterm.js.)
                if !xterm.clearing, !xterm.unknown { (clearsItself, keepsSome, xtermHere, nearXterm) = (true, false, false, false) }
                xterm.base = 0
            }
        }
        if showsPlace { xterm.base = 0 }
        let start = xterm.base
        func read(_ location: Int, _ length: Int) -> String? { absoluteRead(start + location, length) }
        guard let caret = absolute.map({ $0 - start }), caret <= Self.window,
              let before = caret == 0 ? [] : read(0, caret).map({ Array($0.utf16) }), before.count == caret else {
            previous = nil
            pending = []
            last = nil
            older = nil
            intact = false
            keepsSome = false
            pageReported = hadPrevious
            // (Con trỏ ở xa đầu ô: ô giữ chữ. Đang có vùng chọn / không biết con trỏ thì chưa nói được gì.)
            showsPlainText = absolute.map { $0 - start > Self.window } ?? false
            return
        }
        // Từ đầu ô tới con trỏ là đúng những gì đã gửi, và trang đã báo ít nhất một chữ thường gõ thẳng trong đó (chỉ thứ đưa vào cuối cùng mới có thể là chữ đoán; dấu cách, chữ hoa, chuỗi của bộ gõ thì terminal
        // cũng giữ): trước chữ vừa gõ không có gì khác.
        if start == 0, paper.mirrored, paper.base == nil, !paper.ofLine, caret <= paper.units.count, before.elementsEqual(paper.units[..<caret]),
           paper.lettered(upTo: caret - (paper.inserts.last?.utf16.count ?? 1)) { paper.opensField = true }
        // (Không tốn câu hỏi nào ở ô khác: dấu "_" đứng đầu, hay ô đã cho thấy nó giữ chữ.)
        if docsEvident || start == 0 && before.first == Self.place {
            lookForDocs(caret: absolute, read: absoluteRead)
            if docs == .shown {
                // Ô giữ chữ, và trong đó có đúng mọi thứ đã đưa vào: còn gì sai thì GTVInput sửa ngay sau lần xem này (`docsSettled`).
                noticePlace(absolute, absoluteRead)
                keepsTextNow(now)
                showsPlainText = true
                return
            }
            if docs == .hidden, !window {
                // (GTVInput xem lại tài liệu ngay sau lần này. Mọi kết luận khác về ô đều thừa.)
                noticePlace(absolute, absoluteRead)
                plausible = true
                return
            }
        }
        xterm.starts(with: before)
        let expected = previous.flatMap { Self.expected($0, pending, caret: caret) }
        var known = before
        var unbroken = false
        let lastCarried = carried.last
        let stacked = stillStacked(before) { n in read(caret, n).map { Array($0.utf16) } }
        // (Vừa gắn lại: chữ đứng ngay trước con trỏ là chữ gõ cuối cùng ở lần gắn trước thì nó có thể vẫn chỉ là chữ đoán.)
        if keys == 0 { guessing = carried.last.map { !$0.isEmpty && Array(before.suffix($0.count)) == $0 } ?? false }
        if keys == 0, stacked == nil, let old = carried.last, old.count == 1, old[0] != 0x7f, before.last == old[0] {
            // Mới chỉ có một ký tự ấy (hay cùng một ký tự gõ nhiều lần): ô giữ chữ thì chữ kế tiếp nằm SAU nó, ô nuốt phím thì chữ kế tiếp nằm trước — cặp
            // ngược như mọi khi.
            last = old
            lastAlone = true
            lastByUs = false
        }
        carried = []
        if let expected, Array(expected.prefix(caret)) == before {
            let count = min(expected.count - caret, Self.tail)
            if count <= 0 {
                unbroken = true
            } else if let after = read(caret, count).map({ Array($0.utf16) }), after == Array(expected[caret..<(caret + count)]) {
                unbroken = true
                known += after
            }
        }
        // Trang vừa báo lại đúng một chuỗi bộ gõ đưa (xem trên) — chuỗi vừa đưa, hay chuỗi trước đó nếu các phím sau nó tới
        // trước lần báo: bộ đệm chỉ còn chuỗi đó. Chuỗi kiểu terminal thì bằng chứng còn nguyên. Chuỗi thường (phím bộ gõ đã giữ lại, chèn
        // cùng phím sau) thì chưa nói được gì: không giữ bằng chứng, nhưng cũng không phải chữ của trang.
        let atEnd = !unbroken && read(caret, 1) == nil
        // Docs: trang vừa báo lại đúng "_" (có thể kèm chữ gõ sau đó mà trình duyệt đoán — nó chèn chữ đoán ở TRƯỚC dấu ấy: đo ở Helium, IME Lab 51937157916), hay báo chữ
        // vừa thay trước khi đặt lại "_".
        let guessed = Array(pending.reversed().joined())
        /// … cũng vậy, sau nhiều phím gõ ở chế độ tiếng Anh: trước con trỏ chỉ có chữ cuối, các chữ trước nó chồng ngược phía sau.
        func piled() -> Bool {
            guard pending.count > 1, let final = pending.last else { return false }
            let rest = Array(pending.dropLast().reversed().joined()), after = read(caret, rest.count).map { Array($0.utf16) } ?? [], next = read(caret + rest.count, 1)
            guard after == rest else { return false }
            return (before.first == Self.place && Array(before.dropFirst()) == final && next == nil) || (before == final && next == "_" && read(caret + rest.count, 2) == nil)
        }
        // (Chuỗi kiểu terminal vừa vào sau dấu ấy: trang sắp phơi cả đoạn văn ra, mọi chỗ sẽ khác — `kept` xem tiếp.)
        let bare = start == 0 && !unbroken && !(mayKeep && before.contains(0x7f)) && (atEnd && before.first == Self.place && (caret == 1 || Array(before.dropFirst()) == guessed)
            || (!guessed.isEmpty && before == guessed && read(caret, 1) == "_" && read(caret, 2) == nil) || piled())
        let rests = placeholder && !unbroken && (bare || (atEnd && (before == Self.erased + guessed || (!windowText.isEmpty && before == windowText + guessed))))
        if !hadPrevious {
            showsPlace = (bare && caret == 1 && lastCarried != [Self.place]) || (stacked != nil && carriedPlace)
        } else if !unbroken {
            showsPlace = bare || rests
        }
        if !unbroken, !rests || bare { windowText = [] }
        if let since = opening {
            let echoes = before.contains(Self.erased[0])
            showsPlace = false
            if !unbroken && !echoes || unbroken && confirmed && keys > since {
                opening = nil
                if unbroken || bare { (showsPlace, openable) = (true, false) }
            }
        }
        let echo = atEnd && (chunks.contains { $0.text == before } || (heldReleased && lastByUs && last.map { $0 == before } ?? false))
        let echoed = echo && intact && before.contains(0x7f)
        if echo, confirmed, before.contains(0x7f) { notWindow = true }
        // (Dòng mới gõ dồn cục sau ⏎ ở một ô đã chắc là terminal, và giờ trang xử lý xong mọi phím: ô chỉ có những thứ xterm.js để lại, thiếu chữ đã gõ. Thiếu vì một lần xoá trắng nữa mà không ai hay thì
        // không phải chuyện có thật.)
        let lacking = owesLine && confirmed && !echo && !keepsText && !before.isEmpty && read(caret, 1) == nil && xterm.lacks(before)
        if lacking { xterm.trust() } else if sinceEnter, atEnd, start == 0, !before.isEmpty { xterm.trustFirst(before) }
        if !xterm.unknown { sinceEnter = false }
        // xterm.js (xem trên): chữ trang báo đúng là những thứ nó giữ lại. `proof`: một ô giữ chữ thì phải có chữ khác.
        // (Vừa nhận lại đúng ô ấy sau ⌘V: không biết trong ô có gì — nhưng xterm.js đã xoá trắng nó lúc dán mà trình duyệt không được báo, nên
        // lần báo kế tiếp chỉ có những thứ nằm lại từ lúc đó.)
        let stays = atEnd && !echo && !keepsText ? xterm.state(before, emptied: shrunk && intact) : nil
        // (Phím dấu bị giữ lại rồi được đưa vào ô — `heldReleased` —, "u" + "72": ô chỉ có đúng nó, thiếu chữ gõ thẳng trước nó, cũng vậy. Terminal loại nào thì chưa nói.)
        let proof = lacking || stays?.lacksLetters ?? (echo && heldReleased && releasedLooksOdd && !keepsText && !before.contains(0x7f) && xterm.plainLacks(before))
        // Đã có bằng chứng, chỉ không tính được xterm.js phải có gì (gõ ngay sau ⏎): trong ô toàn dấu cách, chữ hoa và chữ của các chuỗi bộ gõ đưa, có ký tự xoá.
        // Chưa có gì trái với nó cả ("Ba2", rồi "A5" ở terminal của VS Code từng ra "Bà A5").
        // (Phần tính từ mốc có khi chỉ là một dấu cách: "ẹp ", gõ nhầm, ⌫, từ kế tiếp, dấu cách. Các chuỗi ấy đứng ngay trước mốc.)
        func allOurs() -> Bool {
            if given.isAll(before) { return true }
            let length = min(start + caret, Self.tail)
            guard start > 0, length > caret else { return false }
            return absoluteRead(start + caret - length, length).map { given.isAll(Array($0.utf16)) } ?? false
        }
        let ours = atEnd && !echo && !unbroken && !keepsText && stays == nil && intact && allOurs()
        // Ô ấy vừa bị ⏎ xoá trắng (có thể kèm ký tự gõ sau đó mà trình duyệt đoán).
        let typedOnly = before.isEmpty || (pending.count == 1 && before == pending[0])
        let cleared = atEnd && !echo && stays == nil && !ours && xterm.clearing && intact && typedOnly
        // (Trang chậm: nó vừa đọc tới chuỗi cuối đưa TRƯỚC ⏎ — từ đó chưa có gì nằm lại được trong ô được đưa thêm. Lần xoá trắng còn chưa tới.)
        if !unbroken, !(xterm.clearing && xterm.kept.isEmpty && !before.isEmpty && (echo || ours)), !(atEnd && xterm.wasBeforeEnter(before)) { xterm.clearing = false }
        // Dòng mới gõ dồn cục sau ⏎, trang còn đang tới giữa nó: trong ô chỉ có đúng những thứ xterm.js để lại của khúc ấy ("git st", ô mới có " "). Chưa trái gì với việc nó vẫn là terminal ấy; coi là ô
        // thường thì phím dấu bị giữ lại, mà terminal đã in nó ở keydown rồi ("Ho66m").
        // (… hay trang còn chưa tới cả ⏎: nó vừa báo về một khúc của dòng TRƯỚC.)
        let late = atEnd && !echo && !before.isEmpty && xterm.wasBeforeEnter(before)
        let midLine = late || owesLine && atEnd && !echo && !before.isEmpty && (xterm.held(before) || xterm.kept.starts(with: before))
        // Lần thay có vùng vừa rồi tới một ô nhập không giữ chữ: trang báo ô rỗng (có thể kèm ký tự gõ sau đó mà trình duyệt đoán).
        let emptied = !unbroken && !echo && rangesAwaited > 0 && typedOnly && read(caret, 1) == nil
        // (Trong ô chỉ có đúng dấu cách / chữ hoa vừa gõ: xterm.js giữ lại chúng, mà lần thay có vùng thì nó không nhận — chưa nói được chữ thay có được in không.
        // Tưởng là có thì ":wq " sau một lúc trang khựng mất "wq".)
        if emptied, before.isEmpty || !before.allSatisfy(XtermField.stays) { rangesPrint = true }
        if !unbroken { rangesAwaited = emptied ? rangesAwaited - 1 : 0 }
        // Hai ký tự gõ liền nhau nằm đúng thứ tự ngay trước con trỏ (trang báo, hay trình duyệt đoán đúng chỗ): ô giữ chữ, bằng chứng nào
        // trước đó cũng là giả. (Ở terminal chỗ chèn chỉ dời khi trang báo lại một chuỗi bộ gõ đưa, mà lúc đó ký tự gõ trước đã mất
        // khỏi bộ đệm.) Ký tự trước còn đứng cả SAU con trỏ thì không kết luận: ở terminal chỗ chèn nằm ngay sau một chuỗi cũ, và chuỗi
        // ấy có thể tình cờ kết thúc bằng đúng ký tự đó ("…ờng" + "g" + " ": bộ đệm "…ờng |g" — IME Lab 50989204367, hàng burst-fresh).
        // Ký tự trước là dấu cách / chữ hoa thì cũng không: xterm.js giữ chúng, ký tự sau chỉ là chữ trình duyệt đoán ngay sau đó.
        // Ký tự trước đứng ngay sau một chuỗi có ký tự xoá bộ gõ vừa đưa thì chưa kết luận: phím ấy có thể đã chen vào đúng lúc chuỗi ấy được chèn, và Chromium gửi cả hai
        // như một lần chốt chữ — nó hiện trong ô nhập ẩn dù ô là terminal ("Nhé", dấu cách, "em" từng ra "Nhé emé em"). Chữ gõ sau nó nói cho biết.
        func afterOurChunk(_ count: Int) -> Bool {
            let rest = before.dropLast(count)
            return chunks.contains { $0.text.contains(0x7f) && rest.count >= $0.text.count && rest.suffix($0.text.count).elementsEqual($0.text) }
        }
        var inOrder = false
        if stays == nil, !ours, !cleared, let last, let older, olderAlone, !olderByUs, last.count <= 2, older.count <= 2, !last.contains(0x7f), !older.contains(0x7f),
           !older.allSatisfy(XtermField.stays),
           before.count >= older.count + last.count, Array(before.suffix(older.count + last.count)) == older + last,
           read(caret, older.count).map({ Array($0.utf16) }) != older, !afterOurChunk(older.count + last.count) {
            inOrder = true
        }
        // Trang chậm báo xen giữa từng phím thì hai lần chèn trên không bao giờ còn đủ (chúng bị bỏ ở mỗi lần báo): hai ký tự gõ liền nhau mà
        // lần BÁO này cho thấy đúng thứ tự cũng nói điều đó. (Ký tự trước có thể là chữ cuối của một chuỗi bộ gõ đưa thì không.)
        if !inOrder, !unbroken, !echo, !cleared, stays == nil, !ours, prior.count == 2, !prior[0].allSatisfy(XtermField.stays),
           before.count >= 2, Array(before.suffix(2)) == prior[0] + prior[1], read(caret, 1).map({ Array($0.utf16) }) != prior[0],
           !chunks.contains(where: { $0.text.last == prior[0].last }), !afterOurChunk(2) {
            inOrder = true
        }
        // Chữ vừa gõ rơi đúng chỗ con trỏ lúc trước — tức lúc ấy trong bộ đệm không có chữ đoán nào —, mà ngay sau con trỏ lúc ấy có chữ: chữ trang báo. Ô nhập ẩn
        // của terminal không bao giờ có gì sau con trỏ. (Khung chat của VS Code đang có sẵn "lúc họp": click sau "lúc" rồi 5.)
        if !inOrder, ahead, unbroken, !intact, pending.count == 1, pending[0].count == 1, pending[0][0] != 0x7f, let previous, caret == previous.caret + 1 {
            inOrder = true
        }
        // Trang vừa báo ô có đúng MỌI chữ đã gõ, kể cả chữ thường và lần thay có vùng lên chữ thường ấy ("Hà"): ô nhập ẩn của xterm.js chỉ có dấu cách, chữ hoa và các chuỗi bộ gõ đưa, của wterm
        // thì trống. Một ô thường; các phím sau đó mà nó không nhận thì là vì nó đã ĐẦY (`full`).
        if !unbroken {
            let whole = start == 0 && hadPrevious && atEnd && stays == nil && !ours && !echo && !cleared && !emptied && !rests && !xterm.unknown && !before.contains(0x7f)
                && before == xterm.whole && !before.allSatisfy(XtermField.stays)
            wholeShown = whole ? before : nil
        }
        // ⌫ vừa rồi xoá thật một ký tự trang đã báo từ trước: ô giữ chữ. Ô nhập ẩn của terminal không đổi gì ở ⌫ (xterm.js, wterm đều chặn phím ấy); nó chỉ tự
        // xoá trắng, nên ô thành RỖNG thì chưa nói lên gì. (Khung chat của VS Code đang có sẵn "chợ ": ⌫, 3 phải ra "chở" ngay — 1.15.7 làm được.)
        // (Chữ vừa gõ còn là chữ đoán mà lúc ⌫ tới trang đã xử lý xong nó, bộ đệm vẫn y nguyên: lần báo ngắn đi sau đó cũng chỉ có thể là do ⌫.)
        if !inOrder, erased, !guessing || (hidesCaret && previous?.settled == true), !unbroken, pending.isEmpty, !before.isEmpty, let previous, before.count < previous.caret,
           previous.known.starts(with: before),
           String(decoding: previous.known[before.count..<previous.caret], as: UTF16.self).count <= erases {
            inOrder = true
        }
        if rests { inOrder = false }           // (Docs vừa báo lại chính chữ bộ gõ đưa: "đẳng " có "g" rồi dấu cách đúng thứ tự, nhưng không phím gõ nào ở trong ô)
        if inOrder {
            keepsText = true
            keptAt = now
            rangesPrint = false
            keepsSome = false
            xtermHere = false
            nearXterm = false
            // (Chữ từ đầu ô, không phải từ `base`: nơi dọn tính vị trí từ đầu ô.)
            let all = start == 0 ? before : absoluteRead(0, start + caret).map { Array($0.utf16) } ?? []
            if all.contains(0x7f) { stained = String(decoding: all, as: UTF16.self) }
            xterm.base = 0
        }
        if !unbroken {
            // Trang đã báo (bộ đệm không còn là "lần trước cộng thứ vừa chèn"): các lần chèn đã ghi không còn nằm ở chỗ bộ
            // gõ nghĩ — cặp phải là hai lần chèn SAU lần báo này. (Chữ vừa gõ đang đứng ngay trước con trỏ thì vẫn biết nó ở đâu: ở ô giữ chữ, chữ
            // kế tiếp sẽ nằm sau nó; ở ô nuốt phím nó chỉ là chữ đoán, chữ kế tiếp nằm trước nó. Ô chat vừa tự xoá rồi gõ "d9" trong VS Code.)
            let stands = !echo && stays == nil && !ours && lastAlone && !before.isEmpty && last.map { $0.count == 1 && $0[0] != 0x7f && before.last == $0[0] } ?? false
            last = ((emptied || cleared) && !before.isEmpty) || stands ? last : nil
            older = nil
            // (`stays`: cả ô thường lẫn xterm.js đều có thể đang có đúng chữ đó — chưa nói lên gì.)
            pageReported = hadPrevious && !echo && !emptied && !cleared && stays == nil && !ours && !rests && !midLine
            // (Chuỗi có ký tự xoá vừa đưa mà trang chưa đọc tới — rào sau nó chưa xong —, và trước con trỏ chỉ có những thứ xterm.js giữ lại: lần báo này là của lúc
            // TRƯỚC chuỗi ấy, VS Code vừa mở còn đang nghẽn. Tưởng ô giữ chữ thì từ đầu tiên ra "đa5i": IME Lab 52038314418.)
            showsPlainText = pageReported && !before.contains(0x7f) && !(pageLate && chunkUnread && now - chunkAt < Self.unreadFor && before.allSatisfy(XtermField.stays))
        }
        if inOrder { showsPlainText = true }
        // (Dòng mới gõ dồn cục sau ⏎ ở một terminal, mà trang vừa báo về chữ thường: nó đã đưa con trỏ sang một ô giữ chữ.)
        if owesLine, showsPlainText, !before.allSatisfy(XtermField.stays) { landedText = true }
        if !unbroken {
            guessing = !pending.isEmpty
            erases = 0
        }
        func has(_ part: [UInt16], at start: Int) -> Bool {
            start >= 0 && start + part.count <= known.count && Array(known[start..<(start + part.count)]) == part
        }
        var reversed = false, landedBehind = false, alone = false
        if let last {
            let at = caret - last.count
            let shown = has(last, at: at)
            if let older {
                reversed = shown && !has(older, at: at - older.count) && has(older, at: caret)
            }
            // Lần chèn không rơi vào chỗ con trỏ của lần xem trước (ô giữ chữ mà trang đã báo thì luôn rơi đúng đó), hoặc nó
            // là thứ duy nhất trước con trỏ (ký tự đầu của một ô rỗng — hay của một ô nuốt phím).
            landedBehind = !pending.isEmpty && at != previous?.caret
            alone = shown && at == 0
        } else if unbroken, pending.count == 1, before == pending[0] {
            // Cú click đưa focus tới đây được báo muộn (chạm để click trên macOS 27: mỗi nửa giây công bố một lần) nên lần chèn vừa rồi đã bị bỏ
            // (`focusMayHaveMoved`), nhưng ký tự ấy vẫn là thứ duy nhất trước con trỏ. Như trên.
            alone = true
        }
        // (Ô đầy: "Hà " ở ô tối đa ba ký tự nuốt mọi phím sau, trông y như terminal. Tưởng là terminal thì ký tự xoá theo sang cả ô kế tiếp: "Ha2␡␡à". Trình duyệt chèn chữ đoán ở chỗ trang
        // báo lần cuối: mọi thứ đứng trước chỗ ấy là chữ trang đã nhận.)
        let full = start == 0 && last.map { last in wholeShown.map { known.prefix(max(0, caret - last.count)).starts(with: $0) } ?? false } ?? false
        // (Rào của phím trước là đủ — `lastSettled` — chỉ ở ô còn chưa biết gì: ở một xterm.js đã nhận ra thì mọi thứ vẫn đợi rào của chính phím cuối, giữa một cục phím dồn cũng vậy.)
        let early = lastSettled && lastAlone && olderAlone && !olderByUs && !lastByUs && !marked && !keepsSome && !xtermHere && !nearXterm
        let pair = (confirmed || early) && reversed && !keepsText && !full
        // Docs: trang đã xử lý xong một chữ gõ thẳng, và báo ô vẫn chỉ có "_".
        // Hay chữ ấy (trình duyệt đoán ở TRƯỚC "_") vẫn còn đứng trước nó: ô giữ chữ thì trang đã báo chữ nằm sau "_".
        let typedOne = pending.count == 1 && pending[0].count == 1 && lastAlone && !lastByUs
        // (Khung chat ghi lại chữ muộn một phím — `wantsEcho` — mà người dùng gõ "_d9i": dấu "_" ấy là của họ.)
        let refused = confirmed && placeholder && !(placeTyped && wantsEcho && likePlain) && typedOne && caret == 1 && (!unbroken || (before == pending[0] && before[0] != Self.place && read(1, 1) == "_"))
        if let stacked { known += stacked }
        intact = !keepsText && ((intact && (unbroken || echoed || emptied || cleared || stays != nil || ours || rests || midLine)) || refused || pair || proof || sameField || stacked != nil)
        swallowed = pair || refused || (confirmed && intact)
        sure = intact && (sure || swallowed)
        provenHere = intact && (provenHere || pair || refused || proof || echoed && chunkKey > 0 && !chunkUnread)
        if !hadPrevious || !unbroken, let absolute { (toldSpots, rangeTest) = ([absolute, absolute - max(1, last?.count ?? 1)], nil) }
        // (Con trỏ ở đúng chỗ lần thay phải để lại: nó đã được nhận và được báo. Để ngỏ thì một lần im lặng về sau lại thành "bằng chứng": năm ký tự xoá vào khung chat — người rà, 02/01/2027.)
        if let test = rangeTest, absolute == test.to { rangeTest = nil }
        // (Trang vừa báo một dấu cách hay chữ hoa mà thiếu hẳn các chữ thường gõ trước nó: khung chat thì báo cả, chỉ xterm.js mới để lại như vậy.)
        // (Chữ cuối là do bộ gõ chèn giữa hai phím thì không: khung chat nhận nó ngay vào trạng thái cũ của mình, trông cũng y như vậy — "a", giữ "1" lại rồi trả ra: trình duyệt chỉ thấy "1".)
        if wantsEcho, proof, intact, !lastByUs { self.echoed = true }
        noteEcho(at: now)
        if owesLine, paper.ofLine, intact, start == 0, before.count > 1, before == paper.units, !before.allSatisfy(XtermField.stays) {
            // Dòng mới gõ dồn cục sau ⏎ ở một terminal, mà trong ô có đúng mọi chữ của nó, đúng thứ tự: một ô giữ chữ cũng y như vậy. (Ở terminal thì chỉ khi các chữ trình duyệt đoán, chồng ngược
            // lên nhau, tình cờ đọc xuôi cũng thế: "cac". Phím kế tiếp là rõ.)
            (intact, swallowed, sure) = (false, false, false)
        }
        if hadPrevious, !unbroken, before.first != Self.place, !echo { reported = true }
        guessesOnly = !keepsText && unbroken && (guessesOnly || pair)
        misleads = guessesOnly && (everything.isEmpty || Self.lastWord(before[...]) != Self.lastWord(everything[..<cursor].map(\.unit)[...]))
        let tail = min(start + caret, Self.tail)
        tailShown = tail <= caret ? Array(before.suffix(tail)) : absoluteRead(start + caret - tail, tail).map { Array($0.utf16) } ?? []
        tailEnd = start + caret
        hasOwnMarks = !keepsText && tailShown.contains(0x7f)
        // (Gõ nhầm chữ đầu, ⌫, gõ lại "a1": không coi đây là ô còn chưa biết thì không có rào nào sau chữ ấy, và phím dấu đi kiểu ô thường.)
        let unerased = erased && unbroken && !before.isEmpty
        // ⌫ đã tới trang, trang đã xử lý xong mọi phím, mà chữ đứng ngay trước con trỏ còn nguyên: ô giữ chữ thì chữ ấy đã mất, và trang luôn báo. ("A", gõ nhầm "g", ⌫, 2 ở
        // terminal của VS Code từng nằm "A2": xterm.js giữ chữ hoa y như ô thường.) Chỉ ở ô không cho biết con trỏ: trình soạn tự xử lý ⌫ rồi viết lại ô bằng script thì trình duyệt
        // cũng không được báo, nhưng ô của chúng có con trỏ.
        if unerased, hidesCaret, confirmed, barrier?.sure == true, !keepsText, previous != nil { (intact, swallowed, sure) = (true, true, true) }
        // (Cả ô chỉ có dấu cách và chữ hoa: đúng những thứ xterm.js giữ lại của một dòng lệnh đã gõ. Click vào đó rồi gõ "d9a38ng" thì chưa gì cho thấy nó là
        // terminal cả, tới phím dấu đầu tiên phải hỏi.)
        let leftovers = !keepsText && start == 0 && !before.isEmpty && before.allSatisfy(XtermField.stays) && read(caret, 1) == nil
        plausible = !keepsText && (intact || placeholder || landedBehind || alone || hasOwnMarks || unerased || leftovers || (looked && unbroken))
        keepsNothing = pair && confirmed && unbroken && xterm.base == 0 && !xterm.unknown && !xterm.kept.isEmpty && !known.starts(with: xterm.kept)
        if wasWindow, !placeholder {
            // Docs đã phơi chữ ra: một ô thường. Trong lúc nó chưa kịp báo thì bộ đệm còn là chữ đoán, trông như ô nuốt phím — ký tự xoá thì không bao giờ gửi vào đây.
            (intact, swallowed, sure, plausible) = (false, false, false, false)
        }
        // Trình soạn tự vẽ chữ: trang đã xử lý xong một chữ cái gõ thẳng và báo ô rỗng (chữ trình duyệt đoán đã mất).
        if let letter = pending.first, pending.count == 1, letter.count == 1, (0x61...0x7a).contains(letter[0]) {
            if confirmed, atEnd, before.isEmpty, start == 0, !emptied, !cleared { vanished += 1 } else { vanished = 0 }
            if vanished >= 2 { drawsItself = true }
        }
        if !before.isEmpty { drawsItself = false }
        previous = Snapshot(known: known, caret: caret, settled: confirmed)
        pending = []
        ahead = !keepsText && !intact && !(read(caret, 1) ?? "").isEmpty
        // (Docs: dấu "_" không phải thứ nằm lại của một dòng lệnh. Mọi vị trí tính từ đầu ô.)
        if showsPlace {
            (keepsSome, xtermHere, nearXterm, hasOwnMarks) = (false, false, false, false)
            return
        }
        // Cặp ngược mà trước chỗ chèn còn có chữ — không phải tiếng vọng một chuỗi bộ gõ đưa: ô nuốt phím này giữ lại gì đó, là xterm.js.
        var holds = false
        if pair, !keepsSome, let last, start + caret > last.count, start + caret <= Self.window,
           let all = absoluteRead(0, start + caret - last.count).map({ Array($0.utf16) }) {
            // (Vừa được gắn lại thì không còn nhớ chuỗi nào đã đưa: cả ô chỉ là một chuỗi kiểu ấy thì wterm cũng để lại đúng như vậy trong bộ đệm. Tưởng là xterm.js thì từ đó phím dồn cục nằm nguyên con số — gõ ở wterm, một
            // ứng dụng khác chen ra trước rồi quay về: Helium thật, 02/01/2027.)
            holds = !chunks.contains { $0.text == all } && !Self.oneEdit(all)
        }
        if !unbroken, atEnd, !echo { xterm.reported(before) }
        if stays != nil || ours || cleared || sameField || holds, intact {
            keepsSome = true
            clearsItself = false
            xtermHere = true
        }
        if intact, let state = stays ?? (echo && keepsSome ? xterm.state(before) : nil) {
            xterm.rebase(caret, after: state)
            previous = Snapshot(known: [], caret: 0)
        } else if ours, intact {
            xterm.rebase(caret, after: nil)
            previous = Snapshot(known: [], caret: 0)
        } else if echo {
            if xterm.holdsOnly(before) { clearsItself = true }      // ô vừa bị xoá trắng trước chuỗi này (wterm), hay chưa từng có gì khác
        } else if emptied {
            xterm.forget()
        } else if pair, let last, caret > last.count {
            // Mọi thứ trước chỗ trình duyệt đang chèn chữ đoán là chữ cũ (chuỗi vừa đưa; ở xterm.js còn có thể là chữ thay lúc chưa biết ô
            // là gì): từ đây tính từ sau nó.
            let at = caret - last.count
            xterm.rebase(at, after: nil)
            previous = Snapshot(known: Array(known[at...]), caret: last.count)
        }
    }

    /// Đúng một chuỗi kiểu terminal: ký tự xoá (trước nó có thể có một ký tự mồi), rồi chữ mới — không có dấu cách nào.
    private static func oneEdit(_ text: [UInt16]) -> Bool {
        let rest = text.first == 0x7f ? text[...] : text.dropFirst(), word = rest.drop { $0 == 0x7f }
        return rest.first == 0x7f && !word.isEmpty && !word.contains(0x7f) && !word.contains(0x20)
    }

    /// Phím vừa xử lý xong. `inserted`: chuỗi nó đưa vào ô theo cách Chromium có đoán (ký tự của phím đi thẳng, chuỗi bộ gõ
    /// chèn không kèm vùng thay); nil: không gì. `transparent`: phím không chèn gì theo cách đó mà là một lần thay chữ CÓ
    /// vùng thay của chính bộ gõ (đường ô web) — nó không ngắt cặp (xem trên). `keepsFocus`: phím không đưa gì vào ô nhưng
    /// cũng không thể đưa focus đi đâu nếu ô là terminal (⏎, ⌫ không kèm phím bổ trợ) — giữ chuỗi còn nguyên, ngắt cặp.
    /// `unseen`: trước phím này có click / phím tắt bộ gõ không thấy.
    /// (Phím bộ gõ giữ lại mà chưa đưa gì vào ô — lần sửa còn chờ trang báo — cũng là "trong suốt".) `enter`: phím là ⏎ — ở một ô giữ
    /// chữ nó có thể đưa focus sang terminal: `keepsText` phải được thấy lại.
    /// `byCapital`: phím là chữ hoa A–Z (hay dấu cách) mà bộ gõ đưa ký tự khác thay nó ("W" ra "Ư"): xterm.js để phím ấy cho keypress, ký tự nằm lại trong ô.
    /// `parts`: các lần chèn làm nên `inserted`, theo thứ tự (nil: một lần). `passed`: phím được trả cho trang — ⌫ như vậy xoá thật, dù trong
    /// cùng phím bộ gõ đã thay chữ (⌫ giữa từ làm dấu thanh đổi chỗ). `arrow`: phím là ← hay → — bằng chứng còn đó, nhưng xterm.js có thể tự xoá trắng ô (mất
    /// focus rồi được focus lại) trước phím kế tiếp mà trình duyệt không báo: lần xem sau phải thấy lại đúng đoạn cuối của ô thì mới lấy mốc mới từ đó.
    public mutating func keyEnded(inserted: String?, parts: [String]? = nil, keepsFocus: Bool = false, transparent: Bool = false, enter: Bool = false,
                                  unseen: Bool = false, passed: Bool = true, arrow: Bool = false, leftwards: Bool = false, byCapital: Bool = false, typed: String? = nil,
                                  newLine: Bool = false, capsLock: Bool = false) {
        keys += 1
        let booksHold = self.booksHold
        defer { (self.booksHold, gathered) = (false, false) }
        if unseen && !booksHold || enter || arrow || (typed == nil && !keepsFocus) {
            (self.booksHold, owesLine, story, paper) = (false, false, KeyStory(), DocsPaper())
            // (⏎ ở một terminal: dòng mới trống trơn — hay con trỏ đã sang một ô khác của trang.)
            if newLine { story.begin(); paper.begin(ofLine: true); lineRanged = false }
        } else {
            // (Phím ⌫ bộ gõ làm thay trang, hay giữ lại, thì với người gõ vẫn là một lần ⌫.)
            if let typed { story.typed(typed, capsLock: capsLock) } else { story.backspaced() }
            if let inserted, !inserted.isEmpty { if inserted.utf16.count == 1 { paper.typed(inserted) } else { paper.inserted(inserted, inKey: true) } }
            if typed == nil, passed { paper.backspaced() }
            if gathered { paper.sentInKey() }
        }
        if arrow, intact, keepsSome, tailShown.contains(0x7f) { signature = tailShown }
        plausible = false
        swallowed = false
        erased = keepsFocus && !enter && passed && !unseen
        erases = erased ? erases + 1 : 0
        if enter {
            if keepsText { keptBefore = true }
            provenHere = false
            chunkKey = 0
            keepsText = false
            sure = false
            heldReleased = false
        }
        let text = inserted.flatMap { $0.isEmpty ? nil : Array($0.utf16) }
        if unseen || enter || (text == nil && !keepsFocus && !transparent) { forgetEverything() }
        if let text { noteEverything(text, byKey: text.count == 1 && passed, byLetter: text.count == 1 && typed.map { $0.utf16.count == 1 && (0x61...0x7a).contains($0.utf16.first!) } ?? false) }
        if erased { eraseEverything() }
        if arrow, !unseen { moveEverything(left: leftwards) }
        // (Con trỏ đã dời giữa hai lần chèn — mũi tên, click, ⌫, phím không rõ: ở ô thường chữ gõ trước đứng SAU chữ gõ sau là chuyện thường, không phải chữ đoán
        // chồng ngược. "a", ←, dấu cách, sang ứng dụng khác rồi về: ký tự xoá từng vào ô thường.)
        if unseen || arrow || (keepsFocus && !enter) || (text == nil && !keepsFocus && !transparent) { recent = [] }
        if unseen || (text == nil && !keepsFocus && !transparent) { focusMayHaveMoved() }
        pending = text == nil ? [] : (parts ?? [inserted!]).filter { !$0.isEmpty }.map { Array($0.utf16) }
        if pending.isEmpty || pending.contains(where: { $0.count != 1 || $0[0] == 0x7f }) || keepsFocus || !passed {
            prior = []
        } else {
            prior = Array((prior + pending).suffix(2))
        }
        if let text {
            guessing = true
            recent = Array((recent + pending).suffix(4))
            insertedAt = keys
            guesses = pending.allSatisfy({ $0.count == 1 && $0[0] != 0x7f }) ? Array((guesses + pending.joined()).suffix(64)) : []
            for part in pending {
                older = last
                (olderAlone, olderByUs) = (lastAlone, lastByUs)
                last = part
                lastAlone = pending.count == 1
            }
            lastSettled = beganSure && older != nil
            lastByUs = !passed
            given.note(text)
            if text.contains(0x7f) { (chunkKey, chunkAt) = (keys, pressedAt) }
            xterm.inserted(text, composed: byCapital)
            if !keepsSome, pressedAt - enterAt < Self.clearsWithin {
                if !xterm.unknown { sinceEnter = true }
                xterm.replaced()
            }
        }
        // (Có chữ được chèn cùng phím ⏎ / ⌫ thì chữ ấy vào ô TRƯỚC tác dụng của phím: ô chat có thể vừa bị xoá trắng — ký tự gõ sau đó không
        // làm thành cặp với nó: ô rỗng nhận lại đúng một ký tự như lần báo cuối thì trang không báo gì, trông y như ô nuốt phím.)
        if keepsFocus || (text == nil && !transparent) {
            older = nil
            last = nil
        }
        if keepsFocus, enter {                                  // ⏎: dòng mới; xterm.js xoá trắng ô nhập
            given.lineEnded()
            xterm.entered()
            enterAt = pressedAt
        } else if keepsFocus, passed {                          // ⌫
            given.backspaced()
            xterm.backspaced()
        }
    }
}

/// Các chuỗi dài hơn một đơn vị bộ gõ đưa gần đây, và dòng lệnh nếu ô là terminal: đủ để dọn một ô hoá ra GIỮ chữ mà đã nhận chuỗi kiểu
/// terminal (ký tự xoá + chữ mới, có khi trước đó là ký tự mồi) như chữ thường.
struct GivenChunks {
    /// `deletes`: những ký tự mà các ký tự xoá của chuỗi nhắm tới (theo thứ tự xoá, không tính ký tự mồi).
    typealias Chunk = (text: [UInt16], deletes: [UInt16])
    private(set) var chunks: [Chunk] = []
    /// Mọi thứ đã đưa vào ô từ lần cuối focus có thể đã đổi, như một terminal thấy.
    private var line: [UInt16] = []

    mutating func note(_ inserted: [UInt16]) {
        var deletes: [UInt16] = []
        for (i, unit) in inserted.enumerated() {
            if unit != 0x7f {
                line.append(unit)
            } else if let gone = line.popLast(), i > 1 || inserted[0] == 0x7f {        // (có ký tự mồi thì ký tự xoá đầu tiên là của nó)
                deletes.append(gone)
            }
        }
        if line.count > 128 { line.removeFirst(line.count - 128) }
        guard inserted.count > 1 else { return }
        chunks.append((inserted, deletes))
        // (Đủ cho đoạn cuối ô mà `SwallowedKeysWatch.allOurs` đối chiếu: chuỗi ngắn nhất chỉ hai đơn vị.)
        if chunks.count > 12 { chunks.removeFirst() }
    }
    mutating func backspaced() { _ = line.popLast() }
    mutating func lineEnded() { line = [] }
    var lineText: String { String(decoding: line, as: UTF16.self) }
    /// Mọi đơn vị của các chuỗi ấy.
    var sent: [UInt16] { chunks.flatMap(\.text) }

    /// `text` chỉ gồm các chuỗi có ký tự xoá bộ gõ đã đưa (chuỗi đầu có khi chỉ còn phần cuối; chuỗi cuối có khi mới vào được phần đầu: Gecko đưa từng ký tự một), dấu cách và chữ hoa. `marked`: phải có ký tự xoá.
    /// (Phải ghép được bằng từng CHUỖI. Tới 1.23.0 thì so từng ký tự: chữ "o" trình duyệt đoán ở cuối ô cũng được coi là của bộ gõ chỉ vì một chuỗi cũ có chữ "o" — "chào", →, từ kế tiếp nằm nguyên con số, IME Lab 53109990411.)
    func isAll(_ text: [UInt16], marked: Bool = true) -> Bool {
        guard !marked || text.contains(0x7f) else { return false }
        let ours = chunks.map(\.text).filter { $0.contains(0x7f) }
        var upTo = [true]
        for end in 1...max(1, text.count) where end <= text.count {
            upTo.append((XtermField.stays(text[end - 1]) && upTo[end - 1]) || ours.contains { chunk in
                chunk.count <= end ? upTo[end - chunk.count] && text[(end - chunk.count)..<end].elementsEqual(chunk) : chunk.suffix(end).elementsEqual(text[..<end])
            })
        }
        return upTo[text.count] || (1...max(1, text.count)).contains { n in n <= text.count && upTo[text.count - n] && ours.contains { $0.starts(with: text[(text.count - n)...]) } }
            // (Gecko báo chữ trước, con trỏ sau: con trỏ còn đứng giữa một chuỗi đã bị cắt đầu, "␡|Á".)
            || ours.contains { chunk in text.count < chunk.count && (0...(chunk.count - text.count)).contains { chunk[$0..<($0 + text.count)].elementsEqual(text) } }
    }

    /// `text` sau khi dọn: mỗi chuỗi kiểu terminal còn nằm trong đó được thay bằng phần chữ mới của nó, và chữ nó định xoá thì xoá thật — chỉ
    /// khi đúng ký tự ấy đang đứng ngay trước nó. Ô có thể chưa bao giờ nhận các ký tự ấy (ô số bỏ mọi chữ cái); xoá theo số đếm là xoá mất
    /// chữ có sẵn của người dùng.
    func cleaned(_ text: String) -> String { cleanedAll(Array(text.utf16)).text }
    /// `before`: các ký tự đứng ngay TRƯỚC `units` mà ký tự xoá trong đó còn nhắm tới (đúng thứ tự chữ).
    func cleanedAll(_ units: [UInt16]) -> (text: String, before: [UInt16]) {
        var out: [UInt16] = [], before: [UInt16] = []
        var i = 0
        while i < units.count {
            if let chunk = chunks.last(where: { c in
                c.text.contains(0x7f) && i + c.text.count <= units.count && Array(units[i..<(i + c.text.count)]) == c.text
            }) {
                for unit in chunk.deletes {
                    if out.isEmpty { before.insert(unit, at: 0) } else {
                        guard out.last == unit else { break }
                        out.removeLast()
                    }
                }
                out.append(contentsOf: chunk.text[(chunk.text.lastIndex(of: 0x7f)! + 1)...])
                i += chunk.text.count
            } else {
                if units[i] != 0x7f { out.append(units[i]) }
                i += 1
            }
        }
        return (String(decoding: out, as: UTF16.self), before)
    }
}

/// Ô nhập ẩn của XTERM.JS (code-server, ttyd, Cloud Shell, JupyterLab, trang quản trị máy chủ…): thứ gì NẰM LẠI trong đó.
///
/// Nó in và chặn phím ở keydown như mọi terminal vẽ trong trang, nhưng không xoá trắng ô nhập (mã nguồn 5.5 và bản chính:
/// `CoreBrowserTerminal._keyDown` / `_keyPress`, `CompositionHelper`): dấu cách và chữ hoa A–Z được xử lý ở keypress mà không chặn, nên ký tự
/// ấy vào ô và ở lại; mọi thứ bộ gõ đưa cũng vậy. ⏎, ⌃C, mất focus mới xoá trắng ô. Trang báo về sau mỗi thứ nằm lại: gõ "xin " thì ô ấy chỉ
/// có " " (Gecko, chữ "i" vừa được bộ gõ soạn hộ: "i " — IME Lab 50999840600), ô giữ chữ thì có trọn "xin ".
///
/// `kept`: ô phải có gì nếu là của xterm.js; `whole`: phải có gì nếu nó giữ chữ. Cả hai tính từ `base` — số đơn vị ở đầu ô đã khớp ở các
/// lần xem trước. Các trạng thái gần đây được nhớ (`past`): trang báo về có khi muộn một hai phím.
///
/// Ô giữ chữ còn có thể có sẵn chữ từ trước mốc (`standing`), và chữ ấy cũng bị ⌫, bị sửa: ô "an " gõ "A ", ⌫ ba lần rồi "6" thành "ân " —
/// không tính chữ có sẵn thì đúng là thứ xterm.js giữ lại, mà ô chỉ là một ô thường. Trang cũng có thể tự đổi chữ trong ô (xoá trắng nó giữa
/// chừng): ô giữ chữ thì từ đó có đúng những gì trang vừa báo cộng những gì gõ tiếp (`shown`). Bằng chứng phải trái với cả ba.
struct XtermField {
    struct State {
        let kept: [UInt16]
        let whole: [UInt16]
        /// Trong `kept` có ký tự gõ bằng phím (dấu cách, chữ hoa), không chỉ chữ bộ gõ đưa.
        var typed = false
        /// Không trạng thái nào gần đây của một ô GIỮ chữ là đúng chữ đó — nó phải có thêm các chữ thường đã gõ: bằng chứng ô nuốt phím.
        var lacksLetters = false
    }

    var base = 0
    /// Vừa ⏎ lúc ô (nếu là của xterm.js) còn giữ gì đó: lần báo kế tiếp có thể là ô vừa bị xoá trắng.
    var clearing = false
    private(set) var kept: [UInt16] = []
    /// Chữ của một ô giữ chữ, và mọi trạng thái gần đây của nó: trang chậm thì ô đang cho thấy một trong số đó, không phải trạng thái mới nhất.
    private struct Text {
        var now: [UInt16] = [] {
            didSet {
                recent.append(now)
                if recent.count > 40 { recent.removeFirst(recent.count - 40) }
            }
        }
        var recent: [[UInt16]] = []
    }
    private var plain = Text()
    var whole: [UInt16] { plain.now }
    /// Như `plain`, tính cả chữ có sẵn trong ô (nil: chưa xem, hay không có).
    private var standing: Text?
    /// Như `plain`, tính từ lần trang báo gần nhất.
    private var shown: Text?
    /// Như `plain`, nếu trang đã tự xoá trắng ô trong lúc tay nghỉ gần nhất: Chromium không báo việc ấy, chữ gõ trước đó không có trong ô thì chưa phải là
    /// bị nuốt ("d", trang xoá, rồi "Á": ô chỉ có "A", trông đúng như của xterm.js).
    private var fresh: Text?
    mutating func paused() { fresh = Text(now: [], recent: [[]]) }
    /// Ô chỉ có đúng những chữ gõ từ lúc nghỉ tay ấy, thiếu chữ gõ trước: một ô thường vừa bị xoá trắng cũng vậy, và mọi vị trí đã tính trước đó đều lệch.
    /// (Gõ lại đúng những chữ của lần báo trước thì trình duyệt không báo gì: "D" chồng lên "D" cũ có thể chỉ là một chữ "D".)
    func mayBeCleared(_ text: [UInt16]) -> Bool {
        guard let fresh, !fresh.now.isEmpty, fresh.now.count < whole.count else { return false }       // (chưa gõ gì trước lúc nghỉ thì không có gì để mất)
        return (text != whole && fresh.recent.contains(text)) || text == fresh.now + fresh.now
    }
    private var looked = false
    /// Vừa có lần thay có vùng: không biết trong ô còn gì.
    private(set) var unknown = false
    private var past: [State] = []
    private var typedKept = false
    /// Mọi thứ nằm lại đã qua, kể cả giữa những lần sửa đúng cả hai khả năng: trang chậm thì ô đang cho thấy một trong số đó.
    private var passing: [[UInt16]] = []

    /// Ký tự gõ bằng phím mà xterm.js để lại trong ô.
    static func stays(_ unit: UInt16) -> Bool { unit == 0x20 || (0x41...0x5a).contains(unit) }

    /// `units` vừa được đưa vào ô không kèm vùng thay. `composed`: bằng đường soạn / lệnh chèn chữ — nằm lại dù là ký tự gì.
    mutating func inserted(_ units: [UInt16], composed: Bool = false) {
        plain.now += units
        standing?.now += units
        shown?.now += units
        fresh?.now += units
        guard composed || units.count > 1 || Self.stays(units[0]) else { return }
        kept += units
        if !composed, units.count == 1 { typedKept = true }
        remember()
        if kept.count > 256 { unknown = true }              // (trang không báo gì suốt ngần ấy chữ: không phải xterm.js)
    }

    /// `before`: chữ từ đầu ô tới con trỏ, ở lần xem đầu tiên từ lần bỏ hết (hay ⏎) gần nhất.
    mutating func starts(with before: [UInt16]) {
        guard !looked else { return }
        looked = true
        guard base == 0, !unknown, before.count > whole.count else { return }
        guard Array(before.suffix(whole.count)) == whole else { return replaced() }
        let old = Array(before.dropLast(whole.count))
        standing = Text(now: before, recent: [old] + plain.recent.map { old + $0 })
    }

    /// Trang vừa báo ô có đúng `before` (từ `base` tới con trỏ, không gì sau nó).
    mutating func reported(_ before: [UInt16]) { shown = Text(now: before, recent: [before]) }

    mutating func replaced() { unknown = true }
    /// Từ mốc tới giờ `chunk` đã được đưa vào.
    func took(_ chunk: [UInt16]) -> Bool {
        kept.count >= chunk.count && (0...(kept.count - chunk.count)).contains { kept[$0..<($0 + chunk.count)].elementsEqual(chunk) }
    }
    /// Ô rỗng từ lần cuối biết chắc, và chưa gì được đưa vào từ đó.
    var untouched: Bool { base == 0 && !unknown && kept.isEmpty && whole.isEmpty }
    /// Thay `length` đơn vị ở `location` (tính từ đầu ô, theo chữ của một ô giữ chữ) bằng `units`; vùng nằm ngoài chữ đang có thì trình duyệt
    /// thu nó về cuối ô (Gecko: `SetSelectionEvent` rồi lệnh chèn chữ).
    mutating func replaced(at location: Int, length: Int, with units: [UInt16]) {
        guard location >= base else { return replaced() }
        let at = location - base
        func put(_ text: [UInt16]) -> [UInt16] {
            let from = min(at, text.count), to = min(at + length, text.count)
            return Array(text[..<from]) + units + Array(text[to...])
        }
        kept = put(kept)
        plain.now = put(whole)
        if let old = fresh?.now { fresh?.now = put(old) }
        remember()
    }
    /// Gecko, lần sửa đúng cả hai khả năng (`Session.webReplace`): `marks` + `units` vào ở con trỏ, rồi bỏ vùng gồm `length` đơn vị ở `location` và
    /// `marks`; con trỏ đặt lại sau `units`. (Mọi ký tự ấy đều tới bằng keypress: xterm.js in chúng mà không chặn, nên chúng cũng vào ô của nó.)
    mutating func replacedBothWays(at location: Int, length: Int, marks: [UInt16], with units: [UInt16]) {
        for unit in marks + units {                 // trang có thể báo ở bất cứ lúc nào giữa chừng
            kept.append(unit)
            passing.append(kept)
        }
        plain.now += marks + units
        fresh?.now += marks + units
        replaced(at: location, length: length + marks.count, with: [])
        if kept.count > location - base + units.count { unknown = true }        // con trỏ của xterm.js không ở cuối ô
    }
    /// Như trên, ở Chromium: Blink bỏ cả lần thay có vùng vượt quá chữ đang có (textarea rỗng còn một <br> giữ dòng: vùng trong [0, 1] hợp lệ).
    func takesRange(at location: Int, length: Int) -> Bool {
        !unknown && location >= base && location + length <= max(base + kept.count, 1)
    }
    mutating func replacedInBlink(at location: Int, length: Int, with units: [UInt16]) {
        guard location >= base else { return replaced() }
        let at = location - base, start = base
        func has(_ text: [UInt16]) -> Bool { location + length <= max(start + text.count, 1) }
        // Không ô giữ chữ nào có vùng ấy mà xterm.js thì có: bộ gõ sửa thứ nó thấy trong ô, nên cả hai cách tính đều đã sai.
        if has(kept), !has(whole), ![standing, shown, fresh].contains(where: { $0.map { has($0.now) } ?? false }) { return replaced() }
        func put(_ text: [UInt16]) -> [UInt16] {
            guard has(text) else { return text }
            return Array(text[..<min(at, text.count)]) + units + Array(text[min(at + length, text.count)...])
        }
        kept = put(kept)
        plain.now = put(whole)
        if let old = standing?.now { standing?.now = put(old) }
        if let old = shown?.now { shown?.now = put(old) }
        if let old = fresh?.now { fresh?.now = put(old) }
        remember()
    }
    private mutating func remember() {
        past.append(State(kept: kept, whole: whole, typed: typedKept))
        if past.count > 6 { past.removeFirst() }
        passing.append(kept)
        if passing.count > 60 { passing.removeFirst(passing.count - 60) }
    }
    mutating func backspaced() {
        // Xoá lùi quá mốc: chữ trước `base` của một ô thường cũng đổi — không còn tính được gì tới lần khớp sau.
        guard !whole.isEmpty || base == 0 else { return replaced() }
        plain.now = Array(whole.dropLast())         // (xterm.js chặn phím ấy: ô của nó không đổi)
        if let old = standing?.now { standing?.now = Array(old.dropLast()) }
        if let old = shown?.now { shown?.now = Array(old.dropLast()) }
        if let old = fresh?.now { fresh?.now = Array(old.dropLast()) }
        if !kept.isEmpty { remember() }
    }
    /// Ô (nếu là của xterm.js) đang có gì lúc ⏎ được gõ: trang chậm thì sau đó nó còn báo về từng khúc của dòng ấy.
    private var beforeEnter: [UInt16] = []
    func wasBeforeEnter(_ text: [UInt16]) -> Bool { clearing && !text.isEmpty && beforeEnter.starts(with: text) }
    mutating func entered() {
        clearing = !kept.isEmpty || base > 0
        beforeEnter = unknown ? [] : kept
        forget()
        looked = false                  // (⏎ ở một ô nhiều dòng chỉ thêm một dòng mới: chữ trước nó còn nguyên)
    }

    mutating func forget() {
        kept = []
        plain = Text()
        standing = nil
        shown = nil
        fresh = nil
        past = []
        passing = []
        unknown = false
        typedKept = false
    }

    /// Trang báo ô chỉ có đúng `chunk` (từ `base`). true: xterm.js thì phải còn thứ khác đứng trước nó.
    mutating func holdsOnly(_ chunk: [UInt16]) -> Bool {
        let known = kept.count >= chunk.count && Array(kept.suffix(chunk.count)) == chunk
        let lost = known && kept.count > chunk.count && base == 0 && !unknown && !clearing
        // (Trang chậm: nó mới đọc tới chuỗi này, thứ đưa sau nó còn đang tới.)
        let coming = !known && !unknown && kept.starts(with: chunk) ? Array(kept.dropFirst(chunk.count)) : []
        forget()
        // (Chuỗi mang luôn ⏎ của dòng trước: trang không thấy phím ⏎ nào, nên xterm.js không xoá trắng ô — chuỗi ấy còn đứng đầu dòng mới.)
        if known || !coming.isEmpty || chunk.last == 0x0d { inserted(chunk, composed: true) }
        if !coming.isEmpty { inserted(coming, composed: true) }
        return lost
    }

    /// Trạng thái mà ở đó xterm.js có đúng `before` (chữ từ `base` tới con trỏ, không có gì sau nó). `emptied`: ô vừa ngắn lại — mọi thứ
    /// trong nó là mới, dù trước đó không biết nó có gì.
    func state(_ before: [UInt16], emptied: Bool = false) -> State? {
        guard !unknown || emptied, !before.isEmpty, var found = past.last(where: { $0.kept == before }) else { return nil }
        // (Sau ⌫ một ô thường cũng có thể đang có đúng chữ đó: " á" rồi ⌫ còn " ".)
        found.lacksLetters = found.kept != found.whole && !plain.recent.contains(before)
            && !(standing?.recent.contains(before) ?? false) && !(shown?.recent.contains(before) ?? false) && !(fresh?.recent.contains(before) ?? false)
        return found
    }

    /// Một ô GIỮ chữ không có lúc nào gần đây chỉ có đúng `before`: nó phải có thêm chữ đã gõ trước.
    func plainLacks(_ before: [UInt16]) -> Bool {
        !unknown && !before.isEmpty && before.count < whole.count && !plain.recent.contains(before)
            && ![standing, shown, fresh].contains { $0?.recent.contains(before) ?? false }
    }

    /// `before` là một trạng thái đã qua (hay sắp tới) của cả hai giả thuyết: chưa nói được ô là gì.
    func explains(_ before: [UInt16]) -> Bool { kept.starts(with: before) && whole.starts(with: before) }

    /// `before` là một trạng thái đã qua của ô, dù nó là loại nào: trang chậm, chưa nói được gì.
    func passed(_ before: [UInt16]) -> Bool { held(before) || plain.recent.contains(before) }

    /// `before` cho thấy một ô GIỮ chữ: nó là phần đầu của những gì đã gõ, có cả chữ mà xterm.js không để lại.
    func showsLetters(_ before: [UInt16]) -> Bool {
        !unknown && !before.isEmpty && whole.starts(with: before) && !kept.starts(with: before)
    }

    /// `text` (cả ô) thiếu ký tự đã gõ, mà có đúng những thứ nằm lại — thêm lần chèn cuối `last` nếu trình duyệt đoán nó ngay sau chúng.
    func misses(_ text: [UInt16], last: [UInt16]?) -> Bool {
        guard !unknown, base == 0, !kept.isEmpty, text != whole, !mayBeCleared(text) else { return false }
        return text == kept || last.map { text == kept + $0 } ?? false
    }

    /// Vừa ⏎ (hay một phím tắt lúc ô trống) xong nên chưa tính được trong ô có gì (`unknown`: ô chat của trang chậm có thể tự xoá trắng muộn, cuốn theo chữ vừa gõ
    /// tiếp). Nhưng ký tự ĐẦU TIÊN gõ sau đó còn đứng đầu ô thì từ lúc nó được gõ ô không hề bị xoá: lại tính được như thường — chữ gõ sau nó mà thiếu, trong khi thứ
    /// gõ sau nữa lại có, là vì ô không giữ chữ. Không thì: ô giữ chữ bị xoá trắng lúc nào thì cũng phải còn TRỌN mọi thứ gõ từ lúc ấy — trong ô có đúng thứ
    /// xterm.js giữ lại mà không phải phần cuối của những gì đã gõ thì không lần xoá nào giải thích được.
    mutating func trustFirst(_ text: [UInt16]) {
        guard unknown, base == 0, let first = whole.first else { return }
        if text.first == first, !whole.dropFirst().contains(first), passed(text) {
            unknown = false
        } else if held(text), !plain.recent.contains(where: { $0.count >= text.count && $0.suffix(text.count).elementsEqual(text) }) {
            unknown = false
        }
    }
    /// Trong ô có đúng mọi thứ xterm.js để lại, và chỉ chúng: thiếu chữ đã gõ.
    func lacks(_ text: [UInt16]) -> Bool { text == kept && text != whole }
    mutating func trust() { unknown = false }
    /// Trong ô có đúng những thứ nằm lại, lúc này hay ở một trạng thái gần đây (trang chưa kịp báo).
    func held(_ text: [UInt16]) -> Bool { text == kept || past.contains { $0.kept == text } || passing.contains(text) }
    /// Trong ô (chữ `text`, con trỏ ở `caret`, không gì sau nó) có đúng những thứ nằm lại.
    func keeps(_ text: [UInt16], upTo caret: Int) -> Bool {
        !unknown && base == 0 && !kept.isEmpty && text.count == caret && text == kept
    }

    /// `count` đơn vị kể từ `base` là chữ đã nằm lại: tính lại từ sau nó. `state`: trạng thái vừa khớp (nil: không rõ).
    mutating func rebase(_ count: Int, after state: State?) {
        base += count
        let shown = state.map { s in plain.recent.filter { $0.starts(with: s.whole) }.map { Array($0.dropFirst(s.whole.count)) } } ?? []
        var rest: State?
        if let state, kept.starts(with: state.kept), whole.starts(with: state.whole) {
            rest = State(kept: Array(kept.dropFirst(state.kept.count)), whole: Array(whole.dropFirst(state.whole.count)), typed: typedKept)
        }
        forget()
        guard let rest else { return }
        kept = rest.kept
        plain = Text(now: rest.whole, recent: shown)
        if !kept.isEmpty {
            typedKept = rest.typed
            past = [rest]
        }
    }
}

/// Trang (Chromium) còn phím nào chưa xử lý không.
///
/// Câu hỏi đồng bộ của bộ gõ (`TextClient.settle`) đi một đường riêng: trang trả lời ngay sau việc nó ĐANG làm, không phải sau mọi phím đã
/// nhận — phím xếp hàng ở chỗ khác. Trang theo kịp nhịp gõ thì hàng luôn rỗng và câu trả lời đúng là "đã xử lý hết"; trang chậm hơn nhịp
/// gõ thì không: IME Lab 50994751360, mỗi phím làm trang bận 220 ms, trang tụt lại hơn chục phím mà câu hỏi nào cũng được trả lời sau
/// 217–440 ms — bộ gõ tưởng trang đã xong, chữ đoán của trình duyệt thành "bằng chứng ô nuốt phím", ký tự xoá vào ô thường.
///
/// Nhịp gõ bình thường thì một câu là đủ: chỉ có đúng một phím chưa chắc đã xong, và câu trả lời tới sớm so với nhịp gõ. Để biết "chỉ có một
/// phím": mỗi phím làm trang bận nhiều nhất chừng nào thì đo được (từ lúc nó được gửi tới lúc có câu trả lời, khi nó là phím duy nhất), nhân
/// ra cho các phím trước đó thì biết hàng đã rỗng lúc phím cuối được gửi chưa.
///
/// Không được vậy thì thời gian của MỘT câu trả lời không nói lên gì: nó chỉ là phần còn lại của việc trang đang làm. Hai điều vẫn chắc:
/// - mỗi câu trả lời là trang đã xong ít nhất một việc, nên sau đủ số câu trả lời thì mọi phím đã gửi đều xong;
/// - câu hỏi đặt ngay sau một câu trả lời mà còn việc đang chờ thì phải đợi TRỌN việc kế tiếp. Mấy câu liền nhau đều được trả lời nhanh hơn
///   hẳn nhịp gõ, đủ cho mọi việc của một phím (việc nặng có thể chỉ là một trong số đó), là không có hàng nào cả: trang làm một phím
///   nhanh như vậy thì hàng không thể đã dài ra.
/// Nên lúc đó hỏi thêm vài câu nữa liền sau nó (trang rảnh: chưa tới một mili giây mỗi câu).
public struct PageQueue {
    /// Sau câu hỏi đầu, hỏi thêm nhiều nhất ngần này câu.
    public static let extraQuestions = 4
    /// Mỗi phím là hai việc đưa được chữ vào ô: keydown, rồi ký tự (hay chuỗi bộ gõ đưa).
    private static let tasksPerKey = 2
    /// Trang rảnh trả lời trong chừng này (Chrome, Helium, Brave trên IME Lab: 1–2 ms).
    private static let quickAnswer = 0.003
    /// Chưa đo được gì: một phím có thể làm trang bận tới chừng này (bình thường: vài mili giây).
    private static let unknownCost = 0.3
    /// Phép đo có thể dừng ở giữa hai việc của phím.
    private static let costMargin = 2.2
    /// Phép đo cũ hơn thế không còn nói gì về trang lúc này.
    private static let memory = 5.0

    /// Các phím đã gửi từ lần cuối biết chắc hàng rỗng.
    private var keys: [Double] = []
    /// Số việc trang có thể còn phải làm.
    private var waiting = 0
    public private(set) var leftover = 0
    /// Trọn thời gian của một phím, đo lúc nó là phím duy nhất.
    private var costs: [(at: Double, took: Double)] = []
    /// Có câu trả lời chậm lúc còn nhiều phím (chỉ thấy phần đuôi của một việc, không biết trọn nó bao lâu): các số đo trên không còn dùng được.
    private var lagging = false
    /// Các câu trả lời nhanh liền nhau, chưa có phím nào xen giữa: từng câu mất bao lâu, và câu đầu tới bao lâu sau phím cuối.
    private var quick: [Double] = []
    private var quickSince = 0.0
    private var gaps: [Double] = []
    private var lastKey: Double?
    /// Câu trả lời vừa rồi chậm: câu kế tiếp nên đợi một nhịp.
    public private(set) var slow = false

    public init() {}

    /// Một phím vừa được gửi cho trang.
    public mutating func sent(at now: Double) {
        if let lastKey {
            gaps.append(now - lastKey)
            if gaps.count > 6 { gaps.removeFirst() }
        }
        lastKey = now
        keys.append(now)
        if keys.count > 64 { keys.removeFirst() }
        waiting = min(waiting + Self.tasksPerKey, 300)
        quick = []
    }

    /// Bộ gõ vừa gửi một lần sửa GIỮA hai phím (một việc hẹn giờ): thêm một việc cho trang. Không phải một nhịp gõ, nên không tính vào nhịp.
    public mutating func sentBetweenKeys(at now: Double) {
        keys.append(now)
        if keys.count > 64 { keys.removeFirst() }
        waiting = min(waiting + 1, 300)
        quick = []
    }

    /// Trang vừa trả lời câu hỏi đặt lúc `asked`. true: chữ của mọi phím đã gửi chắc đã vào ô trước khi phím kế tiếp tới.
    /// `strict`: trang phải trả lời đủ số việc nó còn nợ, một câu nhanh sau một phím lẻ thì chưa. Không `strict` mà được tin nhờ câu nhanh ấy thì `leftover` là số việc còn
    /// thiếu: trang khựng đúng giữa keydown và ký tự của nó là ô thường cũng "chưa nhận chữ", nên bằng chứng "ô nuốt phím" phải đợi hỏi thêm ngần ấy câu.
    public mutating func answered(asked: Double, at now: Double, strict: Bool = false) -> Bool {
        guard (keys.last ?? asked) <= asked else { return false }       // phím được gửi sau câu hỏi
        let beat = 0.4 * min(gaps.min() ?? 0.1, 0.125)
        let since = keys.last.map { now - $0 } ?? 0
        slow = now - asked > max(Self.quickAnswer, beat)
        if keys.count == 1 { costs.append((now, since)) } else if slow { lagging = true }
        costs.removeAll { now - $0.at > Self.memory }
        waiting = max(0, waiting - 1)
        if slow {
            quick = []
        } else {
            if quick.isEmpty { quickSince = since }
            quick.append(now - asked)
        }
        // (Bốn câu: câu đầu có thể chỉ là phần đuôi của một việc dài, rồi ký tự của phím ấy và keyup của phím trước.)
        let idle = quick.count > 3
        guard waiting == 0 || idle || (!strict && alone && since <= beat) else { return false }
        if costs.isEmpty, !keys.isEmpty {
            // Chưa đo được phím nào: từ lúc gửi phím cuối tới giờ là trọn thời gian của nó. Trang đã rảnh từ câu đầu thì tính tới câu ấy, cộng
            // phần các câu sau lâu hơn một câu lúc rảnh. (Thời gian của riêng câu vừa rồi không nói gì về phím.)
            let least = quick.min() ?? 0
            let cost = idle ? quickSince + quick.dropFirst().reduce(0) { $0 + $1 - least } : since
            if cost <= Self.unknownCost { costs.append((now, max(cost, Self.quickAnswer))) }
        }
        leftover = idle ? 0 : waiting
        keys = []
        waiting = 0
        lagging = false
        quick = []
        return true
    }
    /// Trang còn nợ bấy nhiêu việc, theo những gì đã biết.
    public var behind: Int { waiting }

    /// Lúc phím cuối được gửi, trang đã làm xong mọi phím trước nó.
    private var alone: Bool {
        guard let last = keys.last else { return true }
        let each = lagging ? Self.unknownCost : costs.map(\.took).max().map { $0 * Self.costMargin } ?? Self.unknownCost
        var busy = -Double.infinity
        for t in keys.dropLast() { busy = max(busy, t) + each }
        return busy <= last
    }
}

/// Ô nhận chữ ẩn của một trình soạn tự vẽ chữ, từ lúc nó được nhận ra (`SwallowedKeysWatch.drawsItself`): người dùng còn đang ở đó không?
///
/// Ô ấy rỗng, nhưng không phải lúc nào trang cũng báo thế: từ vừa soạn xong bị trang lấy đi mà bộ đệm của trình duyệt còn nguyên (IME Lab
/// 51010829687, Chrome, Brave, Helium: `dong ` nằm lại đó tới chữ cái kế tiếp). Chữ trước con trỏ mà đúng là chữ vừa đưa thì chưa nói lên gì
/// — trang tự nói bằng câu trả lời "ký tự nào ở chỗ con trỏ": ô rỗng thì 0, ô giữ chữ thì cuối chữ. Chữ khác thì chắc chắn là một ô khác.
public struct SelfDrawnField {
    public private(set) var active = false
    /// Chữ đã đưa vào (chuỗi bộ gõ chốt, ký tự đi thẳng) từ lần cuối thấy ô rỗng.
    private var given: [UInt16] = []
    /// Trang cho biết chữ vừa đưa nằm lại trong ô.
    public private(set) var keeps = false

    public init() {}

    /// Vừa nhận ra ô này (hay nhớ ra chỗ của nó).
    public mutating func recognized() {
        active = true
        given = []
        keeps = false
    }

    /// Một phím vừa đưa `text` vào ô.
    public mutating func typed(_ text: String) {
        guard active else { return }
        given += Array(text.utf16)
        if given.count > 256 { given.removeFirst(given.count - 256) }
    }

    /// Đầu một từ. `before`: chữ từ đầu ô tới con trỏ (nil: không đọc được, có vùng chọn, hay con trỏ ở quá xa); `atEnd`: sau con trỏ không
    /// còn chữ.
    public mutating func look(before: String?, atEnd: Bool) {
        guard active else { return }
        guard let before, atEnd else { active = false; return }
        let text = Array(before.utf16)
        if text.isEmpty {
            given = []
            keeps = false
        } else if keeps || text.count > given.count || Array(given.suffix(text.count)) != text {
            active = false
        }
    }

    /// Trang đã xử lý mọi phím và trả lời: ở chỗ con trỏ là ký tự thứ `index`.
    public mutating func answered(index: Int) {
        if active, index > 0 { keeps = true }
    }
}

/// Chỗ con trỏ trên màn hình của một terminal đã gồm mọi chữ gõ trước đó chưa. Con trỏ đi theo tiếng vọng của shell: máy ở xa (ssh trong một terminal vẽ trên trang web) thì
/// nó tới sau phím cả trăm mili giây, và trang có trả lời xong hết việc cũng không nói gì về nó. Đo dòng lệnh bằng con trỏ lúc ấy là xoá thiếu chữ ("O7Ở3 Ở nhà").
///
/// Bằng chứng là thứ tự: ở đầu phím trước con trỏ đã đúng chỗ, và từ đó nó đã dời — tiếng vọng về theo thứ tự gõ. Không dời sau một chữ gõ thẳng thì nó đang chậm; nó đúng lại khi
/// đã đi đủ số chữ đã gõ, hay sau khi người dùng ngừng tay. Lần thay có vùng thì terminal có khi không in gì: con trỏ đứng yên chỉ nói được điều đó khi đã đợi lâu hơn hẳn lần vọng
/// đã thấy ở chính ô này.
public struct CaretEcho {
    /// Phím vừa rồi đưa vào ô: không gì (phím dấu bị giữ lại), đúng một chữ gõ thẳng, hay thứ có thể không làm con trỏ dời (thay chữ có vùng, chuỗi có ký tự xoá, ⌫, ←…).
    public enum Sent { case nothing, letter, other }
    public struct Place {
        let x, y, height: Double
        public init(x: Double, y: Double, height: Double) { (self.x, self.y, self.height) = (x, y, height) }
        func same(_ other: Place) -> Bool { abs(x - other.x) < 1 && abs(y - other.y) < 1 }
    }
    /// Ở đầu phím đang (hay vừa) xử lý, con trỏ đã ở đúng chỗ của nó.
    public private(set) var current = true
    /// Lần vọng nhanh nhất đã thấy: tính từ lúc trang xử lý xong phím.
    private var took: Double?
    private var last: Place?, base: Place?
    /// Số chữ gõ thẳng từ `base`; nil: không đếm được.
    private var letters: Int? = 0
    private var sent = Sent.nothing
    private static let redraw = 0.02, idle = 1.0
    /// Một ô chữ đều so với chiều cao con trỏ.
    private static let cellShape = 0.38...0.66

    public init() {}

    /// `age`: trang xử lý xong phím trước bao lâu rồi; `idle`: phím trước cách bao lâu; `cell`: bề rộng một ô, nếu đã biết.
    public mutating func keyBegan(at place: Place?, age: Double?, idle: Double, cell: Double?) {
        guard let place else { self = CaretEcho(); return }
        defer { last = place }
        guard let last, let base, idle < Self.idle else {
            (current, self.base, letters) = (true, place, 0)
            return
        }
        if current {
            if !place.same(last) {
                if sent != .nothing, let age, age > 0 { took = min(took ?? age, age) }
            } else {
                current = stands(age: age)
            }
        }
        if !current, let letters, letters > 0, abs(place.y - base.y) < 1 {
            let travel = place.x - base.x
            if let cell { current = abs(travel - Double(letters) * cell) < 1 }
            else { current = letters <= 3 && Self.cellShape.contains(travel / Double(letters) / max(place.height, 1)) }
        }
        if current { (self.base, letters) = (place, 0) }
    }
    public mutating func keyEnded(_ sent: Sent) {
        self.sent = sent
        switch sent {
        case .nothing: break
        case .letter: letters = letters.map { $0 + 1 }
        case .other: letters = nil
        }
    }
    /// Con trỏ không dời từ đầu phím vừa rồi: phím ấy không in gì (true), hay tiếng vọng chưa về.
    private func stands(age: Double?) -> Bool {
        switch sent {
        case .nothing: return true
        case .letter: return false
        case .other: return took.map { (age ?? 0) >= max(Self.redraw, $0 * 1.5) } ?? false
        }
    }
    /// Giữa hai phím: con trỏ đang ở `place` đã gồm mọi thứ của phím vừa rồi chưa.
    public func holds(_ place: Place, age: Double) -> Bool {
        guard current, let last else { return false }
        return !place.same(last) || stands(age: age)
    }
    /// Đợi tới lúc này sau câu trả lời của trang thì con trỏ đứng yên mới nói được gì.
    public var patience: Double { current && sent == .other ? min((took ?? 0) * 1.5, 0.25) : 0 }
}
