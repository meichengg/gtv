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
/// Bằng chứng "ô GIỮ chữ" (`plainSeen`) cũng hết hiệu lực y như vậy, và cũng chỉ lấy từ thứ trang báo SAU một ký tự vừa gõ:
/// focus sang một ô rỗng thì bộ đệm còn nguyên nội dung của ô TRƯỚC. 1.14.3 giữ "ô giữ chữ" qua ⌘T và tin nội dung cũ trong
/// bộ đệm: gõ ở ô chat rồi ⌘T mở terminal mới, từ đầu tiên đi đường ô thường — "dđaảng cấp tuyệt đối" (người dùng báo
/// 2026-12-01; nhật ký máy họ: không có lần gắn lại bộ gõ nào giữa ⌘T và phím đầu).
///
/// Chưa có rào thì thứ bộ đệm cho thấy ngay sau một phím là chữ trang báo lần cuối CỘNG chữ Chromium tự đoán cho phím đó
/// (không cộng dồn: phím kế tiếp thay chữ đoán cũ). Ứng dụng treo rồi chạy lại, phím dồn ra liền nhau: terminal Orca báo
/// "con trỏ 2, 'ie'" ("i" trang báo lần cuối + "e" đoán), ba phím liền vẫn 2 — IME Lab 46415469052, bài vni-stall — trông
/// như ô giữ chữ. Nên không có rào thì phải thấy BA ký tự vừa gõ liền nhau nằm cuối bộ đệm mới kết luận ô giữ chữ.
public struct ForwardingTerminalWatch {
    /// Bộ đệm từng cho thấy chữ người dùng nằm lại trong ô: ô thường. Chỉ được dùng khi rào của ký tự vừa gõ chưa xong
    /// (`unconfirmedPlain`); có rào thì luôn xem lại bộ đệm.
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
    /// Ở phím đang xử lý, bộ đệm chắc chắn là thứ TRANG báo về ô đang gõ: phím trước đưa chữ vào ô, có một rào xong sau nó,
    /// và xong TRƯỚC LÚC PHÍM NÀY ĐƯỢC BẤM (`barrierMargin`).
    private var confirmed = false
    /// Như trên nhưng yếu hơn: ô không đặt được rào (không cho biết chỗ con trỏ, điểm hỏi không rơi vào trang), và phím này
    /// được bấm đủ lâu sau lần thử đó (`softMargin`) — trang đang chạy bình thường thì đã báo xong. Chỉ dùng cho kết luận "ô
    /// giữ chữ" (sai thì chữ đi đường ô web, không ký tự xoá nào được gửi); KHÔNG bao giờ dùng cho "terminal".
    private var softConfirmed = false
    private var softBarrier: (key: Int, at: Double)?
    private static let softMargin = 0.05
    /// Rào xong rồi ứng dụng còn phải quay lại vòng lặp mới nhận các báo cáo của trang. Phím đã nằm sẵn trong hàng đợi của
    /// ứng dụng (bấm lúc ứng dụng còn treo, dồn ra khi nó chạy lại) được xử lý trước các báo cáo đó: IME Lab 46428809039, bài
    /// vni-stall — rào xong 1,3 ms trước khi phím kế tiếp TỚI, bộ đệm vẫn là chữ đoán ("i5", con trỏ 2). Nên so với lúc phím
    /// được BẤM (dấu thời gian của sự kiện), không phải lúc nó tới: phím bấm sau khi rào xong thì tới sau các báo cáo.
    private static let barrierMargin = 0.002
    /// Phím ngay trước có đưa chữ vào ô (phím đi thẳng ra chữ, hay chuỗi bộ gõ đưa).
    private var lastKeyGave = false

    public init() {}

    public mutating func reset() { self = ForwardingTerminalWatch() }

    /// Rào đồng bộ vừa xong: trang đã xử lý mọi phím gửi trước đó.
    public mutating func settled(at now: Double) { barrier = (keys, now) }

    /// Ô không đặt được rào (trả lời ngay "không hỏi được" — không phải trang treo).
    public mutating func settleFailed(at now: Double) { softBarrier = (keys, now) }

    /// Trang cho biết quanh con trỏ có chữ thật (hỏi thẳng trang, không qua bộ đệm): ô giữ chữ.
    public mutating func pageHasText() {
        plainSeen = true
        terminalSeen = false
        rawRun = 0
    }

    /// Focus có thể đã sang ô khác mà bộ gõ không được gắn lại (phím tắt ⌘, click, chuột dời): mọi kết luận về ô — không giữ
    /// chữ, hay giữ chữ — đều là của ô trước; cần bằng chứng mới.
    public mutating func focusMayHaveMoved() {
        terminalSeen = false
        plainSeen = false
        rawRun = 0
        // Những gì đã gõ là gõ vào ô trước: không được dùng để giải thích bộ đệm của ô này.
        rawChunks = []
        engineChunks = []
        lastChunk = nil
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

    /// Bộ đệm cho thấy chữ nằm lại trong ô ĐANG GÕ. Chỉ kết luận từ thứ nói về ô này, lúc này:
    /// - đã có rào sau một ký tự vừa đưa vào ô (`confirmed`): bộ đệm là thứ trang báo sau khi nhận ký tự ấy — từ hai đơn vị
    ///   trở lên mà không phải phần còn lại của một chuỗi bộ gõ đưa cho terminal thì ô có giữ chữ (terminal lúc này chỉ có
    ///   đúng lần nhận cuối);
    /// - chưa có rào (ô không trả lời câu hỏi đồng bộ, gõ nhanh hơn rào): ba ký tự thường vừa gõ liền nhau đều nằm cuối bộ
    ///   đệm — chữ Chromium tự đoán chỉ là ký tự cuối, hai ký tự trước là trang báo.
    /// Nội dung có sẵn trong bộ đệm mà chưa ký tự nào của ta được trang xác nhận thì KHÔNG nói được gì: nó có thể là của ô
    /// trước. (Ký tự xoá nằm trong chữ cũng không nói được gì: ô thường lỡ nhận chuỗi kiểu terminal thì giữ luôn cả ký tự
    /// xoá — ghi chú của Orca ở IME Lab 46404865242 báo "d9␡␡đa8␡␡ă…".)
    private func looksKept(_ caret: Int, _ text: String?) -> Bool {
        if confirmed || softConfirmed {
            guard caret >= 2 else { return false }
            guard let text else { return true }         // dài quá, không đọc: ô terminal không bao giờ dài vậy
            return !residue(text)
        }
        guard rawRun >= 3, caret >= 3, let text else { return false }
        return text.hasSuffix(rawChunks.suffix(3).joined())
    }

    /// Bộ đệm đúng là thứ vừa đi vào ô terminal: một ký tự thường gõ gần đây, hay phần còn lại của một chuỗi bộ gõ đưa.
    private func consistent(_ caret: Int, _ text: String?) -> Bool {
        guard caret >= 1, let text else { return false }
        return caret == 1 ? rawChunks.contains(text) : residue(text)
    }

    /// Nên đặt một rào đồng bộ sau phím vừa đưa chữ vào ô: câu trả lời ở phím kế tiếp phải dựa trên thứ trang báo. Chỉ thôi
    /// khi đang ở terminal đã có bằng chứng và bộ đệm vẫn đúng là thứ vừa đưa vào (đang gõ dở một từ kiểu terminal).
    public func wantsBarrier(caret: Int, text: String?) -> Bool {
        !(terminalSeen && consistent(caret, text))
    }

    /// Một phím vừa tới (chưa xử lý): `caret` con trỏ bộ đệm báo, `text` chữ từ đầu ô tới con trỏ (nil: dài quá, không đọc),
    /// `now` lúc phím được BẤM (dấu thời gian của sự kiện, cùng đồng hồ với `settled(at:)`).
    public mutating func keyBegan(caret: Int, text: String?, now: Double) {
        confirmed = lastKeyGave && (barrier.map { $0.key == keys && now - $0.at >= Self.barrierMargin } ?? false)
        softConfirmed = lastKeyGave && (softBarrier.map { $0.key == keys && now - $0.at >= Self.softMargin } ?? false)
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
        confirmed = false
        softConfirmed = false
        if unseen { focusMayHaveMoved() }
        guard let chunk, !chunk.isEmpty else {
            lastKeyGave = false
            rawRun = 0
            return
        }
        lastKeyGave = true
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

    /// Câu trả lời cho phiên gõ (`TextClient.webTerminal`). Mọi câu trả lời đều lấy từ thứ trang báo về ô ĐANG gõ, sau một
    /// ký tự vừa đưa vào nó — không từ kết luận có từ trước (có thể là của ô khác: focus đổi bằng ⏎ đóng một hộp nhập, ⎋,
    /// click… mà bộ gõ không được gắn lại) và không từ nội dung có sẵn trong bộ đệm (focus sang ô rỗng thì bộ đệm còn nguyên
    /// nội dung ô trước).
    /// - "Ô thường": bộ đệm cho thấy chữ nằm lại (`looksKept`), hay trang báo ô đang giữ nội dung (`pageHolds`: có chữ sau con
    ///   trỏ).
    /// - "Terminal" — câu trả lời duy nhất cho phép gửi ký tự xoá vào ô — chỉ ở lần sửa đầu của một từ (`atWordStart`
    ///   false), khi có bằng chứng ô không giữ chữ, bộ đệm đúng là ký tự vừa gõ, đã có rào sau ký tự ấy, và trang không báo
    ///   ô đang giữ nội dung. Ở đầu từ không bao giờ: chưa ký tự nào của từ vào ô.
    /// - Rào của ký tự vừa gõ chưa xong (gõ nhanh hơn rào): nếu ô đã được biết là giữ chữ và bộ đệm vẫn dài thì "ô thường"
    ///   — hai ký tự gõ liền nhau thì focus không đổi được ở giữa. Chữ đoán của phím trước còn nằm SAU con trỏ lúc này
    ///   (terminal Orca lúc phím dồn báo "có chữ sau con trỏ": IME Lab 46421240794), nên `pageHolds` chưa dùng được.
    /// - Còn lại: chưa nói được — phím đi nguyên văn, có bằng chứng thì sửa lại.
    public mutating func answer(caret: Int, text: String?, typedBefore: Bool, atWordStart: Bool,
                                pageHolds: () -> Bool) -> Bool? {
        if looksKept(caret, text) { return false }
        guard confirmed || softConfirmed else { return unconfirmedPlain(caret, text) ? false : nil }
        guard typedBefore else { return nil }
        if pageHolds() {
            pageHasText()
            return false
        }
        return terminalSeen && confirmed && !atWordStart && consistent(caret, text) ? true : nil
    }

    /// Giữa hai phím, tay đã nghỉ, rào sau phím cuối đã xong: ô có phải terminal không — đúng các bằng chứng mà phím kế tiếp sẽ có nếu nó tới lúc này. (Ứng dụng khựng đúng lúc gõ từ cuối:
    /// lúc nó tỉnh lại đã đủ bằng chứng, mà không còn phím nào để hỏi.)
    public func terminalNow(caret: Int, text: String?, now: Double, pageHolds: () -> Bool) -> Bool {
        var next = self
        next.keyBegan(caret: caret, text: text, now: now)
        return next.answer(caret: caret, text: text, typedBefore: true, atWordStart: false, pageHolds: pageHolds) == true
    }

    /// Rào sau phím vừa đưa chữ vào ô chưa xong, mà ô đã được biết là giữ chữ và bộ đệm vẫn dài.
    private func unconfirmedPlain(_ caret: Int, _ text: String?) -> Bool {
        lastKeyGave && plainSeen && caret >= 2 && (text.map { !residue($0) } ?? true)
    }

    /// Điều bộ theo dõi nói được mà không hỏi trang, ở lần sửa đầu của một từ. nil: chưa nói được.
    public func isTerminal(caret: Int, text: String?) -> Bool? {
        if looksKept(caret, text) { return false }
        guard confirmed || softConfirmed else { return unconfirmedPlain(caret, text) ? false : nil }
        return terminalSeen && confirmed && consistent(caret, text) ? true : nil
    }
}
