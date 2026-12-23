/// Ô web: các từ đã phải nằm nguyên văn trên trang ("d9a38ng") vì lúc gõ chúng trang chưa trả lời, và mọi chữ gõ tiếp ngay sau. Chuỗi đang gõ tự sửa phần
/// nó còn nợ khi có bằng chứng; chuỗi mà đứt giữa chừng (trang tự xoá trắng ô, báo cáo tới chậm cả giây) thì sổ này vẫn còn: tay đã nghỉ, trang đã báo đủ,
/// mà ngay trước con trỏ đúng là từng ấy chữ nguyên văn thì cả đoạn được sửa một lần. Chỉ sống qua các phím ra chữ gõ liền nhau.
struct RawDebt {
    /// Chữ trang phải đang có, và chữ ấy đáng ra phải là.
    private(set) var page = "", wanted = ""
    private static let limit = 96

    var isOwed: Bool { page != wanted }

    /// Trang vừa nhận thêm `page`, đáng ra là `wanted`. false: đã quá dài, bỏ.
    mutating func add(page more: String, wanted right: String) -> Bool {
        page += more
        wanted += right
        return page.utf16.count <= Self.limit
    }

    /// Phần cuối `raw` trên trang vừa được sửa thành `right`.
    mutating func paid(_ raw: String, _ right: String) {
        guard page.hasSuffix(raw) else { return }
        page = page.dropLast(raw.count) + right
    }
}
