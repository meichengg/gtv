/// Ô web NUỐT phím: terminal vẽ trong một trang web (fx.sh — wterm; trang nào bắt keydown rồi tự gửi ký tự cho ứng dụng của
/// nó cũng vậy). Trang chặn sự kiện ngay ở keydown, ô nhập ẩn không bao giờ có chữ, nên trang KHÔNG báo gì về cho trình
/// duyệt — khác terminal của Orca (ô nhận chữ rồi bị xoá trắng, trang báo từng lần: `ForwardingTerminalWatch`).
///
/// Thứ bộ gõ đọc được ở ô như vậy chỉ là chữ Chromium tự đoán (render_widget_host_view_cocoa.mm, `insertText:`): mỗi lần
/// có chữ vào trong keyDown, nó chèn luôn chữ đó vào bộ đệm của mình tại `_markedRange.location` — biến này bắt đầu là 0 và
/// chỉ thành "không có" khi một lần soạn (gạch chân) bị huỷ — rồi đặt con trỏ ngay sau chữ vừa chèn. Trang báo về thì cả bộ
/// đệm bị thay bằng thứ trang báo. Ở ô nuốt phím không có lần báo nào, nên bộ đệm là các lần chèn xếp NGƯỢC: lần mới nhất
/// nằm trước con trỏ, các lần trước nằm ngay sau con trỏ, mới trước cũ sau. Gõ "c", "h", "a": bộ đệm là "a|hc".
///
/// Ô giữ chữ không bao giờ cho thấy như vậy SAU KHI trang đã trả lời: hai ký tự gõ liền nhau vào nó nằm đúng thứ tự, cả hai
/// trước con trỏ ("ha|"). Trang chưa kịp báo thì bộ đệm của ô thường trông y hệt ô nuốt phím (cũng chỉ là chữ đoán) — nên
/// kết luận nào cũng phải đứng sau một rào đồng bộ (`settled`: trang đã xử lý mọi phím gửi trước đó), và rào phải xong trước
/// lúc phím đang xét được BẤM (lý do: xem `ForwardingTerminalWatch.barrierMargin`).
///
/// Bộ theo dõi KHÔNG tự đặt rào nào. Rào là của phiên gõ: nó đặt sau mỗi ký tự của một từ đang được hỏi (`Session`:
/// `webTerminalUndecided`), tức chỉ khi bộ đệm đã trông như ô nuốt phím (`plausible`). Một rào đặt ngoài nhịp đó — sau
/// mọi phím, giữa các từ — làm bộ đệm của ô thường mới hơn lúc phiên gõ tưởng, và đường ô web sửa nhầm chỗ ở trang chậm
/// (bài thử `testSwallowWatchLeavesPlainWebFieldsAlone`: "tôi đang" ra "đôi dang").
///
/// Bằng chứng (`swallowed`) — thứ duy nhất cho phép gửi ký tự xoá vào ô:
/// - phím ngay trước đưa vào ô một lần chèn L, có rào xong sau nó;
/// - bộ đệm trước con trỏ đúng là L, không hơn;
/// - ngay sau con trỏ là lần chèn liền trước L. Nếu giữa hai lần chèn có ⏎ / ⌫ (dòng lệnh gửi đi, xoá lùi — focus vẫn ở ô
///   đó, nhưng con trỏ của một ô thường có thể đã về đầu dòng) thì phải thấy HAI lần chèn trước đó, đúng thứ tự ngược.
/// Phím nào khác không ra chữ (mũi tên, ⇥, ⎋…), phím tắt ⌘, click hay chuột dời chỗ đều bỏ hết những gì đã ghi: gõ "o", ←,
/// "d" vào một ô thường cho đúng "d|o", không được coi là bằng chứng.
///
/// Không nhận ra được (ô đi đường ô web như trước, không tệ hơn): trình duyệt đang ở trạng thái "con trỏ đoán tiến dần" (sau
/// một lần soạn bị huỷ trong tab đó, bộ đệm trông như ô giữ chữ); từ đầu tiên sau khi click vào ô mà phím thứ hai đã là phím
/// dấu (chưa đủ hai lần chèn).
public struct SwallowedKeysWatch {
    private struct Insert {
        var text: String
        /// Giữa lần chèn trước và lần này có ⏎ / ⌫.
        var afterPause: Bool
    }

    /// Các lần chèn gần nhất vào ô, cũ trước mới sau. Mỗi lần là đúng chuỗi một phím đưa vào: ký tự của phím đi thẳng, hay
    /// chuỗi bộ gõ đưa (ký tự mồi + ký tự xoá + chữ mới).
    private var inserts: [Insert] = []
    private static let kept = 6
    /// Từ lần chèn cuối đã có ⏎ / ⌫.
    private var paused = false
    /// Số phím đã xử lý xong, và rào đồng bộ gần nhất: sau phím thứ mấy, lúc nào.
    private var keys = 0
    private var barrier: (key: Int, at: Double)?
    private static let barrierMargin = 0.002
    private var lastKeyInserted = false
    /// Ở phím đang xử lý: phím trước có đưa chữ vào ô, và một rào đã xong sau nó, trước lúc phím này được bấm.
    private var confirmed = false
    /// Ở phím đang xử lý: bộ đệm trước con trỏ đúng là lần chèn cuối — ô trông như ô nuốt phím, đáng để hỏi. Ô thường đang gõ
    /// giữa văn bản thì không bao giờ; ô thường mà trang chưa kịp báo phím trước thì có (và câu hỏi sẽ được trả lời "không").
    public private(set) var plausible = false

    public init() {}

    public mutating func reset() { self = SwallowedKeysWatch() }

    /// Độ dài (đơn vị UTF-16) của lần chèn cuối: con trỏ bộ đệm phải đúng bằng số này thì mới cần đọc chữ trước con trỏ.
    public var expectedCaret: Int? { inserts.last?.text.utf16.count }

    /// Rào đồng bộ vừa xong: trang đã xử lý mọi phím gửi trước đó.
    public mutating func settled(at now: Double) { barrier = (keys, now) }

    /// Focus có thể đã sang ô khác mà bộ gõ không được gắn lại (phím tắt ⌘, click, chuột dời): những gì đã ghi là của ô trước.
    public mutating func focusMayHaveMoved() {
        inserts = []
        paused = false
        plausible = false
    }

    /// Một phím vừa tới (chưa xử lý). `caret`: con trỏ bộ đệm báo (nil: ô không cho biết, hay đang có vùng chọn); `before`:
    /// chữ từ đầu bộ đệm tới con trỏ (chỉ cần đọc khi `caret == expectedCaret`); `now`: lúc phím được BẤM.
    public mutating func keyBegan(caret: Int?, before: String?, now: Double) {
        confirmed = lastKeyInserted && (barrier.map { $0.key == keys && now - $0.at >= Self.barrierMargin } ?? false)
        if let last = inserts.last, caret == last.text.utf16.count, before == last.text {
            plausible = true
        } else {
            // Bộ đệm không phải là lần chèn cuối: trang đã báo thứ khác (ô giữ chữ), hay đây là ô khác.
            focusMayHaveMoved()
        }
    }

    /// Phím vừa xử lý xong. `inserted`: chuỗi nó đưa vào ô (nil: không gì). `keepsLine`: phím không ra chữ nhưng focus chắc
    /// chắn vẫn ở ô đang gõ nếu đó là terminal (⏎, ⌫ không kèm phím bổ trợ). `unseen`: trước phím này có click / phím tắt bộ
    /// gõ không thấy.
    public mutating func keyEnded(inserted: String?, keepsLine: Bool = false, unseen: Bool = false) {
        keys += 1
        confirmed = false
        plausible = false
        if unseen { focusMayHaveMoved() }
        guard let inserted, !inserted.isEmpty else {
            lastKeyInserted = false
            if keepsLine, !inserts.isEmpty { paused = true } else { focusMayHaveMoved() }
            return
        }
        lastKeyInserted = true
        inserts.append(Insert(text: inserted, afterPause: paused))
        paused = false
        if inserts.count > Self.kept { inserts.removeFirst() }
    }

    /// Có bằng chứng ô đang gõ nuốt phím, ở phím đang xử lý (sau `keyBegan`). `after(n)`: n đơn vị UTF-16 của bộ đệm ngay sau
    /// con trỏ (nil: không đọc được).
    public func swallowed(after: (Int) -> String?) -> Bool {
        guard confirmed, plausible, let last = inserts.last else { return false }
        let need = last.afterPause ? 2 : 1
        let older = inserts.dropLast()
        guard older.count >= need else { return false }
        let expected = older.suffix(need).reversed().map(\.text).joined()
        return after(expected.utf16.count) == expected
    }
}
