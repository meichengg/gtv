/// Ô web NUỐT phím (terminal vẽ trong trang — fx.sh / wterm) trong trình duyệt Gecko (Firefox, Zen).
///
/// Gecko trả lời bộ gõ từ một bộ đệm chỉ đổi khi TRANG báo về (không có chữ tự đoán như Chromium — `SwallowedKeysWatch`),
/// và không có câu hỏi đồng bộ nào sang trang. Ô nuốt phím không bao giờ báo gì: bộ đệm đứng yên ở "rỗng". Một ô thường
/// đang rỗng mà trang chưa kịp báo ký tự vừa gõ cũng trông y như vậy, nên "bộ đệm rỗng" không phải bằng chứng.
///
/// Bằng chứng lấy bằng một DẤU MỐC có thứ tự: bộ gõ soạn một ký tự không bề rộng (U+200B — không thấy gì trên màn hình,
/// gạch chân rộng 0), để nó nằm `dwell` giây rồi huỷ (soạn chuỗi rỗng), và NGAY SAU KHI HUỶ đọc ký tự đầu ô. Trang xử lý sự
/// kiện theo đúng thứ tự gửi, và phần đang soạn là thứ duy nhất ô nuốt phím có giữ lại và báo về:
/// - ký tự đầu ô là chính dấu mốc → trang đã xử lý tới dấu mốc mà không có gì đứng trước nó: các ký tự gõ trước không nằm
///   lại trong ô — ô nuốt phím;
/// - ký tự đầu ô là một chữ khác → ô giữ chữ;
/// - không có gì → chưa kết luận (trang chưa xử lý tới dấu mốc, hoặc đã xử lý luôn cả lần huỷ): đọc lại vài lần
///   (`readSteps`); hết, hay có phím tới, thì thôi — ký tự thường kế tiếp thử lại với dấu mốc nằm lâu hơn, ba lần không
///   được thì nghỉ `backoff`.
///
/// Vì sao phải đọc SAU khi huỷ (đo trên Firefox / Zen thật — IME Lab 49576467503, và mã nguồn
/// `IMEInputHandler::GetAttributedSubstringFromRange`): trong lúc đang soạn, câu hỏi về vùng nằm trọn trong phần đang soạn
/// được trả lời bằng chuỗi trình duyệt TỰ NHỚ — có ngay, trước khi trang xử lý bất cứ gì; mọi vùng khác được tính từ chỗ
/// phần đang soạn nằm trong trang, không hỏi được ký tự đứng trước nó khi bộ đệm đang rỗng; và vùng dài hơn chữ đang có thì
/// không được trả lời. Bản đầu của bộ theo dõi này đọc dấu mốc lúc đang soạn: ở trang chậm nó thấy dấu mốc "một mình" ngay
/// lập tức và kết luận nhầm ô thường là ô nuốt phím (IME Lab 49492805182, hàng `zenslow slow-dang-60`). Huỷ xong thì phần
/// đang soạn không còn, mọi câu hỏi đều là vị trí tuyệt đối trong chữ TRANG đã báo.
///
/// Kết luận "nuốt phím" chỉ đến từ một lần đọc THẤY dấu mốc ở đầu ô; không đọc được gì không bao giờ là bằng chứng. Ô nào
/// nhận kết luận ấy thì đường ô web vốn không gõ được dấu ở đó (nó thay chữ theo vị trí trong ô, mà ô không giữ chữ nào).
///
/// Dấu mốc chỉ được đặt khi có lý do: ô đang rỗng theo bộ đệm, vừa có một ký tự thường đi thẳng vào nó, và `probeDelay`
/// giây sau bộ đệm VẪN rỗng — ô thường báo chữ về trong vòng 4–18 ms nên gần như không bao giờ tới đây. Ô đã từng cho thấy
/// chữ (`kept`) thì không đặt nữa cho tới khi focus có thể đã đổi: ở trang chậm, một ô thường nhận nhiều nhất một dấu mốc.
/// Ô của con trỏ cũng phải còn ở chỗ cũ và bộ gõ chưa bị gắn lại (GTVInput): ô tự chuyển focus sang ô kế tiếp sau mỗi ký tự
/// (ô nhập mã từng số) cũng "rỗng sau khi gõ", mà ký tự vừa gõ thì nằm ở ô TRƯỚC.
///
/// Có bằng chứng thì giữ nó (`latched`) cho các từ kế tiếp chừng nào ở mỗi phím bộ đệm vẫn rỗng. Nó hết hiệu lực khi: bộ đệm
/// có chữ; phím không ra chữ khác ⌫ (⏎, ⇥, ⎋, mũi tên — focus có thể đổi theo); phím tắt ⌘, click, chuột dời chỗ; ngừng gõ
/// quá `idleLimit`; bộ gõ được gắn lại. Hết thì ký tự thường kế tiếp vào ô rỗng lại đặt một dấu mốc mới.
///
/// Vì sao phải có bằng chứng TRƯỚC lần sửa đầu của từ: ở Gecko chuỗi sửa kiểu terminal (ký tự mồi + ký tự xoá + chữ mới) chỉ
/// giữ được ký tự xoá khi được chèn ngay trong lúc xử lý một phím và không có gì đang soạn — khi đó Gecko phát từng ký tự như
/// một phím. Đi đường soạn chữ thì Gecko lọc mọi ký tự điều khiển (TextComposition::RemoveControlCharactersFrom).
public struct GeckoSwallowWatch {
    /// Ký tự không bề rộng dùng làm dấu mốc.
    public static let marker = "\u{200B}"
    /// Từ ký tự thường đi thẳng vào ô rỗng tới lúc đặt dấu mốc (giây).
    public static let probeDelay = 0.016
    /// Dấu mốc nằm trong ô lâu nhất bao lâu rồi huỷ (giây), ở lần thử thứ nhất, thứ hai, thứ ba kể từ lần focus có thể đổi
    /// gần nhất. Trang phải báo dấu mốc về TRƯỚC khi xử lý lần huỷ thì mới đọc thấy nó. GTVInput huỷ sớm hơn ngay khi ô của
    /// con trỏ theo bộ đệm đổi khác — trang vừa báo gì đó về, thường chính là dấu mốc (trang kiểu wterm dời ô nhập ẩn tới
    /// con trỏ của terminal lúc bắt đầu soạn; ô thường thì con trỏ đã qua ký tự vừa gõ). Đó chỉ là lúc để đọc, không phải bằng
    /// chứng. (IME Lab 49598502928: để cố định 12 ms thì 9 / 67 lần trang chưa kịp báo; 20 ms: 7 / 7 thấy ngay.)
    public static let dwell: [Double] = [0.020, 0.030, 0.045]
    /// Trong lúc dấu mốc còn đó, xem lại ô của con trỏ sau mỗi ngần này giây.
    public static let watchStep = 0.002
    /// Các mốc đọc lại ký tự đầu ô sau khi huỷ dấu mốc (giây kể từ lúc huỷ; lần đọc đầu tiên là ngay lúc huỷ).
    public static let readSteps: [Double] = [0.002, 0.004, 0.007, 0.011, 0.016, 0.024, 0.036]
    /// Ngừng gõ lâu hơn thế thì bằng chứng cũ không dùng nữa.
    public static let idleLimit = 3.0
    /// Sau khi thử hết các mức `dwell` mà vẫn chưa kết luận được: nghỉ ngần này giây. (Ô thường mà trang chậm thì trong lúc
    /// đó đã báo chữ về — `kept` — và không bị thử nữa; chỉ ô vẫn rỗng mãi mới được thử lại.)
    public static let backoff = 1.0

    public enum KeyKind {
        /// Phím đi thẳng, đưa vào ô đúng ký tự thường của nó.
        case rawText
        /// Bộ gõ chèn chuỗi kiểu terminal.
        case chunk
        /// Không đưa chữ thường vào ô nhưng cũng không dời focus nếu ô là terminal: ⌫, lần thay chữ của đường ô web.
        case keepsFocus
        /// Mọi phím khác: ⏎, ⇥, ⎋, mũi tên, phím tắt.
        case other
    }

    public enum Verdict {
        case swallow, keeping
    }

    /// Có bằng chứng ô đang gõ nuốt phím và nó còn hiệu lực.
    public private(set) var latched = false
    /// Dấu mốc đang nằm trong ô (đang soạn).
    public private(set) var probing = false
    /// Dấu mốc vừa được huỷ, đang đọc lại ký tự đầu ô.
    public private(set) var reading = false
    private var emptyAtKey = false
    /// Ô đã cho thấy nó giữ chữ kể từ lần focus có thể đổi gần nhất.
    private var kept = false
    /// Số lần thử chưa kết luận được kể từ lần focus có thể đổi gần nhất.
    private var attempts = 0
    private var lastKeyAt = -Double.infinity
    private var serial = 0
    private var armed: Int?
    private var quietUntil = -Double.infinity

    public init() {}

    public mutating func reset() { self = GeckoSwallowWatch() }

    /// Ở phím đang xử lý: ô được gõ kiểu terminal (bằng chứng còn hiệu lực, bộ đệm vẫn rỗng, không có dấu mốc nào đang soạn).
    public var swallowed: Bool { latched && emptyAtKey && !probing }

    /// Focus có thể đã sang ô khác mà bộ gõ không được gắn lại.
    public mutating func focusMayHaveMoved() {
        latched = false
        reading = false
        kept = false
        attempts = 0
        armed = nil
        quietUntil = -.infinity
    }

    /// Một phím vừa tới (chưa xử lý). `cacheEmpty`: bộ đệm báo ô không có chữ nào, không có gì đang soạn, không vùng chọn.
    public mutating func keyBegan(cacheEmpty: Bool, now: Double) {
        if now - lastKeyAt > Self.idleLimit { focusMayHaveMoved() }
        lastKeyAt = now
        emptyAtKey = cacheEmpty
        if !cacheEmpty { keeps() }
    }

    /// Một phím vừa tới lúc dấu mốc còn đang soạn; GTVInput đã huỷ dấu mốc ngay trong phím này và đọc ký tự đầu ô (`first`).
    /// Chưa thấy gì thì đọc tiếp sau phím (`reading`): trang có thể báo dấu mốc về ngay sau đó — vẫn là bằng chứng, thứ phím
    /// này đưa vào ô tới trang SAU lần huỷ. (Phím này GTVInput không cho gõ kiểu terminal dù vừa có bằng chứng: chuỗi có ký
    /// tự xoá chỉ đi được khi trong phím không có gì vừa soạn.)
    public mutating func keyBeganDuringProbe(first: String?, now: Double) -> Verdict? {
        lastKeyAt = now
        probing = false
        let verdict = Self.verdict(first)
        if let verdict { apply(verdict) } else { reading = true }
        emptyAtKey = verdict != .keeping
        return verdict
    }

    /// Phím vừa xử lý xong. Trả về một số hiệu nếu nên hẹn đặt dấu mốc sau `probeDelay` giây (`probeDue`).
    public mutating func keyEnded(_ kind: KeyKind, unseen: Bool = false, now: Double) -> Int? {
        if unseen || kind == .other { focusMayHaveMoved() }
        guard kind == .rawText else {
            if kind != .chunk { armed = nil }       // ô vừa đổi theo cách khác: lần hẹn cũ không còn đúng ngữ cảnh
            return nil
        }
        guard !latched, !probing, !reading, !kept, emptyAtKey, armed == nil, now >= quietUntil else { return nil }
        serial += 1
        armed = serial
        return serial
    }

    /// Tới giờ hẹn: có đặt dấu mốc không — trả về thời gian để nó nằm trong ô (giây), nil: không đặt. `cacheEmpty` như ở
    /// `keyBegan` (và ô của con trỏ chưa đổi chỗ), `composing`: ô đang có phần chữ đang soạn.
    public mutating func probeDue(_ number: Int, cacheEmpty: Bool, composing: Bool) -> Double? {
        guard armed == number else { return nil }
        armed = nil
        guard cacheEmpty else {
            keeps()                                 // trang đã báo ký tự vừa gõ (hay focus đã sang ô khác): không phải ô nuốt phím
            return nil
        }
        guard !latched, !probing, !reading, !kept, !composing else { return nil }
        probing = true
        return Self.dwell[min(attempts, Self.dwell.count - 1)]
    }

    /// GTVInput vừa huỷ dấu mốc (hết `dwell`): từ đây đọc ký tự đầu ô (`read`).
    public mutating func markerCancelled() {
        guard probing else { return }
        probing = false
        reading = true
    }

    /// Ký tự đầu ô, đọc sau khi dấu mốc đã được huỷ (nil / rỗng: ô không có chữ nào).
    public mutating func read(first: String?) -> Verdict? {
        guard reading, let verdict = Self.verdict(first) else { return nil }
        reading = false
        apply(verdict)
        return verdict
    }

    /// Đã đọc hết các mốc (hay một phím vừa tới) mà ô vẫn không có gì: chưa kết luận được. Lần thử sau — ở ký tự thường
    /// kế tiếp — để dấu mốc nằm lâu hơn; thử hết các mức thì nghỉ `backoff`.
    public mutating func readsEnded(now: Double) {
        guard reading else { return }
        reading = false
        missed(now: now)
    }

    private mutating func missed(now: Double) {
        attempts += 1
        if attempts >= Self.dwell.count {
            attempts = 0
            quietUntil = now + Self.backoff
        }
    }

    /// Bộ gõ rời ô / bị yêu cầu chốt lúc dấu mốc còn đang soạn hay đang đọc: bỏ, không kết luận gì.
    public mutating func abandoned() {
        probing = false
        focusMayHaveMoved()
    }

    private static func verdict(_ first: String?) -> Verdict? {
        guard let first, !first.isEmpty else { return nil }
        return first == marker ? .swallow : .keeping
    }

    private mutating func apply(_ verdict: Verdict) {
        switch verdict {
        case .swallow:
            latched = true
            attempts = 0
        case .keeping:
            keeps()
        }
    }

    private mutating func keeps() {
        latched = false
        reading = false
        kept = true
    }
}
