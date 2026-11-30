/// Terminal có lớp nhận chữ riêng (Orca): theo dõi, trong một lần gắn, bộ đệm có từng cho thấy ô GIỮ chữ không.
///
/// Ô terminal: bộ đệm luôn rỗng hoặc đúng bằng một lần nhận gần đây (`chunks`). Ô thường: gõ tới ký tự thứ hai là bộ đệm
/// cho thấy cả hai — nhiều hơn mọi lần nhận. Thấy vậy một lần thì ô là ô thường tới lần gắn sau (`plainSeen`); Orca gắn
/// lại bộ gõ mỗi lần focus về terminal. Bộ đệm báo chậm chỉ làm nó cho thấy lần nhận CŨ hơn, không bao giờ nhiều chữ hơn.
/// Chưa thấy ô giữ chữ thì coi là terminal: chỗ duy nhất không phân biệt được là từ đầu tiên gõ vào một ô thường đang
/// rỗng mà phím thứ hai đã là phím dấu ("d9") — bộ đệm lúc đó giống hệt terminal.
public struct ForwardingTerminalWatch {
    public private(set) var plainSeen = false

    public init() {}
    /// Các lần nhận gần nhất: ký tự đi thẳng, hay chuỗi bộ gõ đưa.
    private var chunks: [String] = []
    /// Số ký tự đi thẳng liên tiếp mà sau đó bộ đệm vẫn chỉ cho thấy đúng ký tự ấy (không dài thêm).
    private var flat = 0
    private var lastWasRaw = false

    public mutating func reset() { self = ForwardingTerminalWatch() }

    /// Một lần nhận: `raw` — ký tự của phím đi thẳng.
    public mutating func note(_ chunk: String, raw: Bool) {
        guard !chunk.isEmpty else { return }
        chunks.append(chunk)
        if chunks.count > 4 { chunks.removeFirst() }
        lastWasRaw = raw
        if !raw { flat = 0 }
    }

    /// Bộ đệm đúng bằng một lần nhận gần đây (hoặc rỗng). Chuỗi bộ gõ đưa có ký tự xoá (DEL): ô có thể giữ nguyên hay bỏ
    /// các ký tự điều khiển — khớp cả hai dạng.
    private func matches(_ caret: Int, _ text: String?) -> Bool {
        if caret == 0 { return true }
        return chunks.contains { chunk in
            if chunk.utf16.count == caret, chunk == text { return true }
            let bare = String(String.UnicodeScalarView(chunk.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7f }))
            return bare.utf16.count == caret && bare == text
        }
    }

    /// Bộ đệm lúc một phím vừa tới (trước khi xử lý nó): `caret` con trỏ, `text` chữ từ đầu ô tới con trỏ (nil: dài quá,
    /// không đọc).
    public mutating func observe(caret: Int, text: String?) {
        if caret >= 2, !matches(caret, text) {
            plainSeen = true
            flat = 0
        } else if lastWasRaw, caret == 1, chunks.last == text {
            flat += 1
            // Ô từng giữ chữ mà nay ba ký tự liền không dài thêm: focus đã về terminal mà bộ gõ không được gắn lại.
            if plainSeen, flat >= 3 { plainSeen = false }
        } else if caret == 0 {
            flat = 0
        }
        lastWasRaw = false
    }

    /// nil: ô rỗng và chưa có gì gõ vào — chưa nói được.
    public func isTerminal(caret: Int, text: String?, typedBefore: Bool) -> Bool? {
        if plainSeen || (caret >= 2 && !matches(caret, text)) { return false }
        return caret >= 1 || typedBefore ? true : nil
    }
}
