/// Terminal có lớp nhận chữ riêng trong một ô web (Orca): theo dõi, trong một lần gắn, bộ đệm của Chromium cho thấy ô GIỮ
/// chữ hay KHÔNG giữ.
///
/// Ô terminal: mỗi lần nhận chữ xong là ô bị xoá trắng, nên bộ đệm chỉ cho thấy đúng lần nhận gần nhất (`chunks`: ký tự vừa
/// gõ, hay chuỗi bộ gõ vừa đưa) — không bao giờ dài thêm. Ô thường: gõ tới ký tự thứ hai là bộ đệm cho thấy cả hai.
///
/// Chỉ khi có BẰNG CHỨNG mới nói là terminal (`terminalSeen`): hai ký tự thường đi thẳng liền nhau, và sau một rào đồng bộ
/// (trang đã xử lý cả hai) bộ đệm vẫn chỉ cho thấy ký tự sau. Không có rào thì chưa đủ — trang chậm thì bộ đệm của một ô
/// thường đang rỗng cũng chỉ có ký tự Chromium tự đoán cho phím vừa gõ, trông y hệt. Chưa có bằng chứng thì trả lời "chưa nói
/// được": bộ gõ không gửi ký tự xoá vào một ô mà nó chưa chắc là terminal (bản 1.14.2 coi ô rỗng là terminal — ô chat của
/// Orca đang rỗng, từ đầu tiên "d9…" ra "d9 đa3 ả8 ẳn": người dùng báo 2026-11-30).
///
/// Bộ đệm rỗng (con trỏ 0) giữa chừng nghĩa là ô đã đổi hay vừa bị xoá trắng — terminal đang gõ không bao giờ như vậy: bằng
/// chứng cũ hết hiệu lực. Bộ đệm báo chậm ở terminal chỉ làm nó cho thấy lần nhận CŨ hơn, không bao giờ nhiều chữ hơn.
public struct ForwardingTerminalWatch {
    /// Bộ đệm từng cho thấy nhiều chữ hơn mọi lần nhận: ô giữ chữ — ô thường.
    public private(set) var plainSeen = false
    /// Đã có bằng chứng ô không giữ chữ — terminal.
    public private(set) var terminalSeen = false
    /// Các lần nhận gần nhất.
    private var chunks: [String] = []
    /// Số phím vừa xong liền nhau mà mỗi phím đưa vào ô đúng một ký tự thường của chính nó.
    private var rawRun = 0
    /// Số phím đã xử lý xong, và rào đồng bộ gần nhất: sau phím thứ mấy, lúc nào.
    private var keys = 0
    private var barrier: (key: Int, at: Double)?

    public init() {}

    public mutating func reset() { self = ForwardingTerminalWatch() }

    /// Rào đồng bộ vừa xong: trang đã xử lý mọi phím gửi trước đó.
    public mutating func settled(at now: Double) { barrier = (keys, now) }

    /// Trang cho biết quanh con trỏ có chữ thật (hỏi thẳng trang, không qua bộ đệm): ô giữ chữ.
    public mutating func pageHasText() {
        plainSeen = true
        terminalSeen = false
    }

    /// Bộ đệm đúng bằng một lần nhận gần đây. Chuỗi bộ gõ đưa có ký tự xoá (DEL): ô có thể giữ nguyên hay bỏ các ký tự điều
    /// khiển — khớp cả hai dạng.
    private func matches(_ caret: Int, _ text: String?) -> Bool {
        chunks.contains { chunk in
            if chunk.utf16.count == caret, chunk == text { return true }
            let bare = String(String.UnicodeScalarView(chunk.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7f }))
            return bare.utf16.count == caret && bare == text
        }
    }

    /// Một phím vừa tới (chưa xử lý): `caret` con trỏ bộ đệm báo, `text` chữ từ đầu ô tới con trỏ (nil: dài quá, không đọc).
    public mutating func keyBegan(caret: Int, text: String?, now: Double) {
        if caret == 0 {
            // Ô rỗng: ô mới, hay ô vừa bị xoá trắng — bằng chứng cũ hết hiệu lực, và các ký tự gõ TRƯỚC đó không tính vào bằng
            // chứng mới (ô thường vừa gửi tin xong, gõ một ký tự: bộ đệm cũng chỉ có ký tự ấy).
            terminalSeen = false
            rawRun = 0
        } else if caret >= 2, !matches(caret, text) {
            plainSeen = true
            terminalSeen = false
        } else if caret == 1, rawRun >= 2, chunks.last == text, let b = barrier, b.key == keys, now >= b.at {
            // (Rào xong sau phím trước, tức trang đã xử lý cả hai ký tự; báo cáo của trang về hai ký tự ấy được gửi trước câu
            // trả lời của rào, và ứng dụng đã nhận chúng trước khi phím này tới.)
            terminalSeen = true
            plainSeen = false
        }
    }

    /// Phím vừa xử lý xong. `chunk`: thứ nó đưa vào ô (nil: không gì — phím không ra chữ, phím bị giữ); `raw`: đó là đúng một
    /// ký tự thường của chính phím ấy (đi thẳng, hay bộ gõ đưa nguyên văn). `unseen`: trước phím này có click / phím tắt bộ gõ
    /// không thấy.
    public mutating func keyEnded(chunk: String?, raw: Bool, unseen: Bool = false) {
        keys += 1
        if unseen { rawRun = 0 }
        guard let chunk, !chunk.isEmpty else {
            rawRun = 0
            return
        }
        chunks.append(chunk)
        if chunks.count > 4 { chunks.removeFirst() }
        rawRun = raw ? rawRun + 1 : 0
    }

    /// Ô đang gõ có phải terminal không, theo bộ đệm lúc này. nil: chưa nói được.
    /// Đã có bằng chứng là terminal thì bộ đệm chỉ có một ký tự (ký tự gõ lúc bộ gõ đang ở chế độ tiếng Anh, bộ gõ không ghi
    /// lại) vẫn là terminal đó; bộ đệm rỗng thì không (`keyBegan`).
    public func isTerminal(caret: Int, text: String?) -> Bool? {
        if caret >= 2, !matches(caret, text) { return false }
        if plainSeen { return false }
        return terminalSeen && (caret == 1 || (caret >= 1 && matches(caret, text))) ? true : nil
    }
}
