/// Ô nhận chữ ẩn của Google Docs, Google Slides trên macOS: chữ của tài liệu do trang tự vẽ, ô ấy lúc nào cũng chỉ phơi ra MỘT ký tự giữ chỗ trước con trỏ.
///
/// Trang làm vậy để bảng dấu lúc giữ phím của macOS (giữ "e" rồi chọn "é") dùng được: bộ gõ chèn chữ kèm vùng thay (0, 1) thì trang đổi vùng ấy thành "ký tự ngay trước con
/// trỏ của TÀI LIỆU" và thay nó. Chữ bộ gõ đưa vào được trang lọc: ký tự điều khiển và vùng dùng riêng (U+E000…U+F8FF) bị bỏ — thay (0, 1) bằng một ký tự như thế là xoá một ký
/// tự. Xoá mấy lần rồi thay lần cuối thì sửa được bao nhiêu ký tự trước con trỏ cũng được: chỉ InputMethodKit, không gạch chân, không phím giả. (Đọc mã nhập liệu của trang
/// 26/12/2026; đo ở Zen, LibreWolf, Firefox, Safari với trang viết lại theo mã ấy: IME Lab 51937145496. DEL thì trang KHÔNG lọc, nên cách gõ của terminal trong trang ở đây ra rác.)
///
/// Ở Gecko và WebKit ô ấy là hai ký tự không bề rộng, con trỏ ở giữa: thấy vậy là biết, và chữ của tài liệu thì không bao giờ thấy được — bộ gõ đi theo dòng đang gõ như ở một
/// terminal (`Session.handleTerminal`, kiểu `.window`).
///
/// Ở Chromium nó là một EditContext chỉ có dấu "_" — ô thường mà người dùng vừa gõ "_" cũng trông như vậy, nên phải có bằng chứng (`SwallowedKeysWatch.placeholder`). Từ đầu tiên
/// được gõ như trên; hết từ thì bộ gõ đưa ký tự ngăn cách kèm `eraser`: chữ bộ gõ đưa hai ký tự trở lên trong một phím thì trang thấy phím 229, và từ đó tới khi tải lại nó phơi cả
/// đoạn văn ra như một ô thường — mọi từ trước con trỏ đều đọc được, kể cả từ có từ trước.
public enum EditWindow {
    /// Ký tự trang lọc bỏ: thay một ký tự bằng nó là xoá; đi kèm một ký tự khác thì không để lại gì.
    public static let eraser = "\u{E000}"
    static let blanks = "\u{200B}\u{200B}"

    /// Ô đang cho thấy đúng hai ký tự giữ chỗ ấy (con trỏ, và tối đa ba đơn vị đầu ô).
    /// `seen`: ở phím trước ô này đã là ô ấy. Trang chậm hơn tay gõ thì Gecko còn đang báo lúc giữa chừng của chính lần sửa trước — vùng thay vừa được chọn, con trỏ chưa về giữa:
    /// chữ vẫn là hai ký tự ấy thì vẫn là ô ấy. (1.16.0 tưởng đã sang ô khác nên sửa theo kiểu ô thường: "tuyeêệt".)
    public static func shows(caret: Int, length: Int, head: String?, seen: Bool = false) -> Bool {
        head == blanks && (caret == 1 && length == 0 || seen && (0...2).contains(caret) && (0...2 - caret).contains(length))
    }

    /// Chỗ bắt đầu của vùng thay (dài 1) cho lần sửa kế tiếp ở Gecko, khi nó đang nhớ vùng chọn (`location`, `length`). Vùng thay trùng vùng ấy thì Gecko không bảo trang chọn lại,
    /// chỉ chèn chữ — mà trang thì đã qua vùng đó rồi: chữ rơi vào con trỏ, thành thừa. Với trang, chọn ký tự giữ chỗ nào cũng là "ký tự ngay trước con trỏ của tài liệu".
    public static func editStart(location: Int, length: Int) -> Int { location == 0 && length == 1 ? 1 : 0 }
}
