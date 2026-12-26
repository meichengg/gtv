/// Ô nhận chữ ẩn của Google Docs, Google Slides trên macOS: chữ của tài liệu do trang tự vẽ, ô ấy lúc nào cũng chỉ phơi ra MỘT ký tự giữ chỗ trước con trỏ.
///
/// Trang làm vậy để bảng dấu lúc giữ phím của macOS (giữ "e" rồi chọn "é") dùng được: bộ gõ chèn chữ kèm vùng thay (0, 1) thì trang đổi vùng ấy thành "ký tự đứng ngay trước con
/// trỏ của TÀI LIỆU" và thay nó. Chữ bộ gõ đưa vào được trang lọc: ký tự điều khiển và vùng dùng riêng (U+E000…U+F8FF) bị bỏ — thay (0, 1) bằng một ký tự như thế là xoá một ký
/// tự. Xoá mấy lần rồi thay lần cuối thì sửa được bao nhiêu ký tự trước con trỏ cũng được: chỉ InputMethodKit, không gạch chân, không phím giả. (Đọc mã nhập liệu của Docs,
/// 26/12/2026; DEL thì trang KHÔNG lọc, nên cách gõ của terminal trong trang ở đây ra rác.)
///
/// Chữ của tài liệu thì ô không bao giờ cho thấy: bộ gõ đi theo dòng đang gõ như ở một terminal (`Session.handleTerminal`, kiểu `.window`).
public struct EditWindow: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// Hai ký tự không bề rộng, con trỏ ở giữa: Gecko (Firefox, Zen, LibreWolf) và WebKit (Safari).
        case blanks
        /// EditContext của Chromium: "_", con trỏ sau nó. Người dùng gõ "_" vào một ô thường cũng trông như vậy: phải có bằng chứng (`provesContext`).
        case context
    }
    /// Ký tự trang lọc bỏ: thay một ký tự bằng nó là xoá.
    public static let eraser = "\u{E000}"

    /// Ô đang cho thấy gì: con trỏ, và tối đa ba đơn vị đầu ô.
    public static func kind(caret: Int, length: Int, head: String?) -> Kind? {
        guard caret == 1, length == 0, let head else { return nil }
        switch head {
        case "\u{200B}\u{200B}": return .blanks
        case "_": return .context
        default: return nil
        }
    }

    public private(set) var kind: Kind?
    /// Đã có bằng chứng (từ lúc bộ gõ được gắn vào ô): chữ gõ vào không nằm lại trong ô, mà ô vẫn y nguyên.
    public private(set) var proven = false
    /// Ký tự đi thẳng vào ô ở phím trước, lúc ô đang như thế.
    private var typed = false

    public init() {}

    /// Đầu một phím.
    public mutating func keyBegan(_ seen: Kind?) {
        if seen != kind { proven = seen == .blanks }
        kind = seen
        if seen == .blanks { proven = true }
        if seen == nil { typed = false }
    }
    /// Cuối phím ấy. `raw`: phím đưa một ký tự thường vào ô (đi thẳng).
    public mutating func keyEnded(raw: Bool) { if raw, kind != nil { typed = true } }

    /// Trang vừa trả lời sau MỌI phím đã gửi, và ô vẫn cho thấy `seen`: ký tự đã gõ không nằm trong ô thì ô không phải một ô thường có sẵn dấu "_".
    public mutating func answered(_ seen: Kind?) {
        guard seen == kind else {
            kind = seen
            proven = seen == .blanks
            return
        }
        if typed, seen != nil { proven = true }
    }
}
