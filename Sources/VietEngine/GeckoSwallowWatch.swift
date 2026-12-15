/// Ô web NUỐT phím (terminal vẽ trong trang — fx.sh / wterm) trong trình duyệt Gecko (Firefox, Zen).
///
/// Gecko trả lời bộ gõ từ một bộ đệm chỉ đổi khi TRANG báo về (không có chữ tự đoán như Chromium — `SwallowedKeysWatch`),
/// và không có câu hỏi đồng bộ nào sang trang. Ô nuốt phím không bao giờ báo gì: bộ đệm đứng yên ở "rỗng, con trỏ 0". Một ô
/// thường đang rỗng mà trang chưa kịp báo ký tự vừa gõ cũng trông y như vậy, nên "bộ đệm rỗng" không phải bằng chứng.
///
/// Bằng chứng lấy bằng một DẤU MỐC có thứ tự (đo trên Firefox / Zen thật, IME Lab 49487551741): bộ gõ soạn một ký tự không
/// bề rộng (U+200B — không thấy gì trên màn hình, gạch chân rộng 0). Trang xử lý sự kiện theo đúng thứ tự gửi, và phần đang
/// soạn là thứ duy nhất ô nuốt phím có giữ lại và báo về. Khi bộ đệm cho thấy dấu mốc thì mọi ký tự gõ TRƯỚC nó đã được
/// trang xử lý xong:
/// - bộ đệm chỉ có đúng dấu mốc → các ký tự gõ trước không nằm lại trong ô: ô nuốt phím;
/// - bộ đệm có chữ (kèm hay chưa kèm dấu mốc) → ô giữ chữ.
/// Đọc xong thì dấu mốc được huỷ (soạn chuỗi rỗng): ô thường mất đúng ký tự không bề rộng đó, ô nuốt phím không nhận gì.
///
/// Dấu mốc chỉ được đặt khi có lý do: ô đang rỗng theo bộ đệm, vừa có một ký tự thường đi thẳng vào nó, và `probeDelay`
/// giây sau bộ đệm VẪN rỗng — ô thường báo chữ về trong vòng 4–10 ms (đo ở ba kiểu ô) nên gần như không bao giờ tới đây;
/// trang chậm hơn thế thì có một lần soạn rồi huỷ ở từ đầu tiên, và kết luận vẫn đúng ("ô giữ chữ"). Ô của con trỏ cũng phải
/// còn ở chỗ cũ và bộ gõ chưa bị gắn lại (GTVInput): ô tự chuyển focus sang ô kế tiếp sau mỗi ký tự (ô nhập mã từng số)
/// cũng "rỗng sau khi gõ", mà ký tự vừa gõ thì nằm ở ô TRƯỚC.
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
    public static let probeDelay = 0.018
    /// Các mốc đọc lại bộ đệm sau khi đặt dấu mốc (giây); hết mà chưa thấy gì thì huỷ, không kết luận.
    public static let pollSteps: [Double] = [0.0015, 0.003, 0.005, 0.008, 0.012, 0.018, 0.026, 0.036]
    /// Ngừng gõ lâu hơn thế thì bằng chứng cũ không dùng nữa.
    public static let idleLimit = 3.0
    /// Sau một lần dấu mốc không được trả lời (trang quá chậm): không đặt dấu mốc mới trong ngần này giây.
    public static let backoff = 5.0
    /// Dấu mốc nằm trong ô lâu hơn thế mà trang chưa trả lời thì coi là trang chậm (ô nuốt phím trả lời trong 2–4 ms).
    public static let slowReply = 0.012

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
    private var emptyAtKey = false
    private var lastKeyAt = -Double.infinity
    private var serial = 0
    private var armed: Int?
    private var quietUntil = -Double.infinity
    private var probeStartedAt = 0.0

    public init() {}

    public mutating func reset() { self = GeckoSwallowWatch() }

    /// Ở phím đang xử lý: ô được gõ kiểu terminal (bằng chứng còn hiệu lực, bộ đệm vẫn rỗng, không có dấu mốc nào đang soạn).
    public var swallowed: Bool { latched && emptyAtKey && !probing }

    /// Focus có thể đã sang ô khác mà bộ gõ không được gắn lại.
    public mutating func focusMayHaveMoved() {
        latched = false
        armed = nil
    }

    /// Một phím vừa tới (chưa xử lý). `cacheEmpty`: bộ đệm báo ô không có chữ nào, không có gì đang soạn, không vùng chọn.
    public mutating func keyBegan(cacheEmpty: Bool, now: Double) {
        if now - lastKeyAt > Self.idleLimit { latched = false }
        lastKeyAt = now
        emptyAtKey = cacheEmpty
        if !cacheEmpty {
            latched = false
            quietUntil = -.infinity         // trang đang báo chữ về bình thường
        }
    }

    /// Một phím vừa tới lúc dấu mốc còn đang soạn; GTVInput đã `poll` lần cuối và huỷ dấu mốc ngay trong phím này. Bộ đệm lúc
    /// này còn cho thấy dấu mốc nên không đọc lại: ô coi như vẫn rỗng, trừ khi vừa biết nó giữ chữ. (Phím này GTVInput không
    /// cho gõ kiểu terminal dù vừa có bằng chứng: chuỗi có ký tự xoá chỉ đi được khi trong phím không có gì vừa soạn.)
    public mutating func keyBeganAfterProbe(verdict: Verdict?, now: Double) {
        lastKeyAt = now
        emptyAtKey = verdict != .keeping
    }

    /// Phím vừa xử lý xong. Trả về một số hiệu nếu nên hẹn đặt dấu mốc sau `probeDelay` giây (`probeDue`).
    public mutating func keyEnded(_ kind: KeyKind, unseen: Bool = false, now: Double) -> Int? {
        if unseen || kind == .other { focusMayHaveMoved() }
        guard kind == .rawText else {
            if kind != .chunk { armed = nil }       // ô vừa đổi theo cách khác: lần hẹn cũ không còn đúng ngữ cảnh
            return nil
        }
        guard !latched, !probing, emptyAtKey, armed == nil, now >= quietUntil else { return nil }
        serial += 1
        armed = serial
        return serial
    }

    /// Tới giờ hẹn: có đặt dấu mốc không. `cacheEmpty` như ở `keyBegan`, `composing`: ô đang có phần chữ đang soạn.
    public mutating func probeDue(_ number: Int, cacheEmpty: Bool, composing: Bool, now: Double) -> Bool {
        guard armed == number else { return false }
        armed = nil
        guard !latched, !probing, cacheEmpty, !composing else { return false }
        probing = true
        probeStartedAt = now
        return true
    }

    /// Đọc lại bộ đệm trong lúc dấu mốc còn đó. `text`: chữ đầu bộ đệm (nil / rỗng: chưa có gì).
    public mutating func poll(text: String?) -> Verdict? {
        guard probing, let text, !text.isEmpty else { return nil }
        if text == Self.marker {
            latched = true
            return .swallow
        }
        latched = false
        return .keeping
    }

    /// Dấu mốc đã được huỷ. `answered`: đã có kết luận. Chưa có mà dấu mốc đã nằm trong ô lâu hơn `slowReply` thì trang
    /// đang chậm — nghỉ `backoff` giây rồi mới thử lại, để không soạn rồi huỷ ở từng ký tự; huỷ sớm hơn thế (phím kế tiếp
    /// tới ngay sau khi đặt) thì ký tự thường kế tiếp hẹn lại.
    public mutating func probeEnded(answered: Bool, now: Double) {
        probing = false
        if !answered, now - probeStartedAt >= Self.slowReply { quietUntil = now + Self.backoff }
    }
}
