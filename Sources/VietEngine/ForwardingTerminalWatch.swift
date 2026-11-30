/// Terminal có lớp nhận chữ riêng trong một ô web (Orca): theo dõi bộ đệm của Chromium cho thấy ô GIỮ chữ hay KHÔNG giữ.
///
/// Ô terminal: mỗi lần nhận chữ xong là ô bị xoá trắng, nên bộ đệm chỉ cho thấy lần nhận gần nhất (ký tự vừa gõ, hay chuỗi
/// bộ gõ vừa đưa) — không bao giờ dài thêm. Ô thường: gõ tới ký tự thứ hai là bộ đệm cho thấy cả hai.
///
/// Chỉ khi có BẰNG CHỨNG mới nói là terminal (`terminalSeen`): hai ký tự thường đi thẳng liền nhau, và sau một rào đồng bộ
/// (trang đã xử lý cả hai) bộ đệm vẫn chỉ cho thấy ký tự sau. Không có rào thì chưa đủ — trang chậm thì bộ đệm của một ô
/// thường đang rỗng cũng chỉ có ký tự Chromium tự đoán cho phím vừa gõ, trông y hệt. Chưa có bằng chứng thì trả lời "chưa nói
/// được": bộ gõ không gửi ký tự xoá vào một ô mà nó chưa chắc là terminal. (1.14.2 coi ô chưa từng giữ chữ là terminal — ô
/// chat của Orca đang rỗng, từ đầu tiên "d9…" ra "d9 đa3 ả8 ẳn": người dùng báo 2026-11-30.)
///
/// Bằng chứng hết hiệu lực khi focus có thể đã sang ô khác: bộ đệm rỗng, có phím tắt ⌘ hay click (`focusMayHaveMoved`) — và
/// nó chỉ còn được dùng khi bộ đệm vẫn đúng là thứ vừa đi vào ô (`consistent`): Chromium KHÔNG cập nhật bộ đệm khi focus
/// sang một ô rỗng (IME Lab 46404865242: ghi chú mới của Orca vẫn báo "con trỏ 1" của terminal trước đó).
///
/// Bằng chứng "ô GIỮ chữ" không tính lần nhận cuối khi chưa có rào nào sau nó: thứ bộ đệm cho thấy ngay sau một phím là chữ
/// trang báo lần cuối CỘNG chữ Chromium tự đoán cho phím đó (không cộng dồn: phím kế tiếp thay chữ đoán cũ). Ứng dụng treo
/// rồi chạy lại, phím dồn ra liền nhau: terminal Orca báo "con trỏ 2, 'ie'" ("i" trang báo lần cuối + "e" đoán), ba phím
/// liền vẫn 2 — IME Lab 46415469052, bài vni-stall — trông như ô giữ chữ. Bỏ lần nhận cuối (`pending`) đi thì terminal không
/// bao giờ còn quá một ký tự, ô thường thì tới ký tự thứ ba là thấy hai ký tự nằm lại, có rào hay không.
public struct ForwardingTerminalWatch {
    /// Bộ đệm từng cho thấy chữ người dùng nằm lại trong ô: ô thường.
    public private(set) var plainSeen = false
    /// Đã có bằng chứng ô không giữ chữ — terminal.
    public private(set) var terminalSeen = false
    /// Các lần nhận gần nhất. "Nguyên văn": đúng một ký tự thường của phím (đi thẳng, hay bộ gõ đưa nguyên văn); còn lại là
    /// chuỗi bộ gõ đưa để sửa chữ (ký tự mồi + ký tự xoá + chữ mới).
    private var rawChunks: [String] = []
    private var engineChunks: [String] = []
    private var lastChunk: String?
    /// Số phím vừa xong liền nhau mà mỗi phím đưa vào ô đúng một ký tự thường của chính nó.
    private var rawRun = 0
    /// Số phím đã xử lý xong, và rào đồng bộ gần nhất: sau phím thứ mấy, lúc nào.
    private var keys = 0
    private var barrier: (key: Int, at: Double)?
    /// Số đơn vị UTF-16 của lần nhận cuối (phím đi thẳng, chuỗi bộ gõ đưa).
    private var lastGiven = 0
    /// Ở phím đang xử lý, bộ đệm chắc chắn là thứ TRANG báo: có một rào xong sau phím trước, và xong TRƯỚC LÚC PHÍM NÀY ĐƯỢC
    /// BẤM (`barrierMargin`).
    private var confirmed = false
    /// Rào xong rồi ứng dụng còn phải quay lại vòng lặp mới nhận các báo cáo của trang. Phím đã nằm sẵn trong hàng đợi của
    /// ứng dụng (bấm lúc ứng dụng còn treo, dồn ra khi nó chạy lại) được xử lý trước các báo cáo đó: IME Lab 46428809039, bài
    /// vni-stall — rào xong 1,3 ms trước khi phím kế tiếp TỚI, bộ đệm vẫn là chữ đoán ("i5", con trỏ 2). Nên so với lúc phím
    /// được BẤM (dấu thời gian của sự kiện), không phải lúc nó tới: phím bấm sau khi rào xong thì tới sau các báo cáo.
    private static let barrierMargin = 0.002
    /// Phần của bộ đệm có thể là chữ Chromium tự đoán cho lần nhận cuối (trang chưa xác nhận), tính bằng đơn vị UTF-16.
    private var pending: Int { confirmed ? 0 : lastGiven }

    public init() {}

    public mutating func reset() { self = ForwardingTerminalWatch() }

    /// Rào đồng bộ vừa xong: trang đã xử lý mọi phím gửi trước đó.
    public mutating func settled(at now: Double) { barrier = (keys, now) }

    /// Trang cho biết quanh con trỏ có chữ thật (hỏi thẳng trang, không qua bộ đệm): ô giữ chữ.
    public mutating func pageHasText() {
        plainSeen = true
        terminalSeen = false
        rawRun = 0
    }

    /// Focus có thể đã sang ô khác mà bộ gõ không được gắn lại (phím tắt ⌘, click): cần bằng chứng mới.
    public mutating func focusMayHaveMoved() {
        terminalSeen = false
        rawRun = 0
    }

    /// Chữ giải thích được bằng một chuỗi bộ gõ vừa đưa cho terminal: đúng chuỗi đó, hay chuỗi đó sau MỘT ký tự bộ đệm còn
    /// giữ từ trước (Chromium cộng chuỗi vừa nhận vào thứ nó đang nhớ — IME Lab 46404865242: "9" + chuỗi 6 đơn vị = 7). Chỉ
    /// xét hai chuỗi gần nhất: ô thường lỡ nhận một chuỗi như vậy thì tới ký tự kế tiếp là không còn khớp nữa.
    private func residue(_ text: String) -> Bool {
        for chunk in engineChunks {
            if text == chunk { return true }
            if text.hasSuffix(chunk), text.utf16.count == chunk.utf16.count + 1 { return true }
        }
        return false
    }

    /// Bộ đệm cho thấy chữ nằm lại trong ô: bỏ lần nhận cuối nếu trang chưa xác nhận (`pending`), còn từ hai
    /// đơn vị trở lên mà không phải phần còn lại của một chuỗi bộ gõ vừa đưa. (Ký tự xoá nằm trong chữ KHÔNG nói được gì: ô
    /// thường lỡ nhận chuỗi kiểu terminal thì giữ luôn cả ký tự xoá — ghi chú của Orca ở IME Lab 46404865242 báo
    /// "d9␡␡đa8␡␡ă…".)
    private func looksKept(_ caret: Int, _ text: String?) -> Bool {
        guard caret - pending >= 2 else { return false }
        guard let text else { return true }             // dài quá, không đọc: ô terminal không bao giờ dài vậy
        let units = Array(text.utf16)
        guard units.count >= pending else { return false }
        return !residue(String(decoding: units.dropLast(pending), as: UTF16.self))
    }

    /// Bộ đệm đúng là thứ vừa đi vào ô terminal: một ký tự thường gõ gần đây, hay phần còn lại của một chuỗi bộ gõ đưa.
    private func consistent(_ caret: Int, _ text: String?) -> Bool {
        guard caret >= 1, let text else { return false }
        return caret == 1 ? rawChunks.contains(text) : residue(text)
    }

    /// Nên đặt một rào đồng bộ sau phím vừa xong: chưa có kết luận nào về ô, hay kết luận đang có không khớp bộ đệm (ô
    /// "giữ chữ" mà bộ đệm không quá một ký tự; ô "không giữ chữ" mà bộ đệm không còn là thứ vừa đưa vào).
    public func wantsBarrier(caret: Int, text: String?) -> Bool {
        if terminalSeen { return !consistent(caret, text) }
        return !plainSeen || caret <= 1
    }

    /// Một phím vừa tới (chưa xử lý): `caret` con trỏ bộ đệm báo, `text` chữ từ đầu ô tới con trỏ (nil: dài quá, không đọc),
    /// `now` lúc phím được BẤM (dấu thời gian của sự kiện, cùng đồng hồ với `settled(at:)`).
    public mutating func keyBegan(caret: Int, text: String?, now: Double) {
        confirmed = barrier.map { $0.key == keys && now - $0.at >= Self.barrierMargin } ?? false
        if caret == 0 {
            // Ô rỗng: ô mới, hay ô vừa bị xoá trắng — bằng chứng cũ hết hiệu lực, và các ký tự gõ TRƯỚC đó không tính vào bằng
            // chứng mới (ô thường vừa gửi tin xong, gõ một ký tự: bộ đệm cũng chỉ có ký tự ấy).
            terminalSeen = false
            rawRun = 0
        } else if looksKept(caret, text) {
            plainSeen = true
            terminalSeen = false
            rawRun = 0
        } else if caret == 1, rawRun >= 2, lastChunk == text, confirmed {
            // (Rào xong sau phím trước, tức trang đã xử lý cả hai ký tự; báo cáo của trang về hai ký tự ấy được gửi trước câu
            // trả lời của rào, và ứng dụng đã nhận chúng trước khi phím này tới.)
            terminalSeen = true
            plainSeen = false
        }
    }

    /// Phím vừa xử lý xong. `chunk`: thứ nó đưa vào ô (nil: không gì — phím không ra chữ, phím bị giữ); `raw`: đó là đúng một
    /// ký tự thường của chính phím ấy. `unseen`: trước phím này có click / phím tắt bộ gõ không thấy.
    public mutating func keyEnded(chunk: String?, raw: Bool, unseen: Bool = false) {
        keys += 1
        if unseen { focusMayHaveMoved() }
        guard let chunk, !chunk.isEmpty else {
            rawRun = 0
            return
        }
        lastGiven = chunk.utf16.count
        confirmed = false
        lastChunk = chunk
        if raw {
            rawChunks.append(chunk)
            if rawChunks.count > 6 { rawChunks.removeFirst() }
        } else {
            engineChunks.append(chunk)
            if engineChunks.count > 2 { engineChunks.removeFirst() }
        }
        rawRun = raw ? rawRun + 1 : 0
    }

    /// Câu trả lời cho phiên gõ (`TextClient.webTerminal`). "Terminal" — câu trả lời duy nhất cho phép gửi ký tự xoá vào ô —
    /// chỉ có ở lần sửa đầu của một từ (`atWordStart` false), khi (1) có bằng chứng ô không giữ chữ, (2) bộ đệm vẫn đúng là
    /// ký tự vừa gõ, (3) đã có rào sau ký tự ấy — bộ đệm là thứ TRANG báo, không phải chữ Chromium tự đoán — và (4)
    /// `pageHolds`: trang không báo ô đang giữ nội dung (có chữ sau con trỏ).
    /// Ở đầu từ không bao giờ trả lời "terminal": chưa ký tự nào của từ vào ô, không có gì để xem ở trang; bằng chứng có từ
    /// trước có thể là của một ô khác (focus đổi mà bộ gõ không biết).
    /// Chưa có rào sau lần nhận cuối thì `pageHolds` cũng chưa dùng được: chữ đoán được chèn vào chỗ trang báo lần cuối, chữ
    /// đoán của phím trước còn nằm SAU con trỏ — terminal Orca lúc phím dồn sau khi ứng dụng treo báo "có chữ sau con trỏ"
    /// (IME Lab 46421240794, bài vni-stall).
    public mutating func answer(caret: Int, text: String?, typedBefore: Bool, atWordStart: Bool,
                                pageHolds: () -> Bool) -> Bool? {
        let seen = isTerminal(caret: caret, text: text)
        if seen == false { return false }
        guard typedBefore, confirmed else { return nil }
        if pageHolds() {
            pageHasText()
            return false
        }
        return seen == true && !atWordStart ? true : nil
    }

    /// Ô đang gõ có phải terminal không, theo bộ đệm lúc này. nil: chưa nói được.
    public func isTerminal(caret: Int, text: String?) -> Bool? {
        if looksKept(caret, text) || plainSeen { return false }
        return terminalSeen && consistent(caret, text) ? true : nil
    }
}
