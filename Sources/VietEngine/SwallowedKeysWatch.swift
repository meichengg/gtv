/// Ô web NUỐT phím: terminal vẽ trong một trang web (fx.sh — wterm; trang nào bắt keydown rồi tự gửi ký tự cho ứng dụng của
/// nó cũng vậy). Trang chặn sự kiện ngay ở keydown, ô nhập ẩn không bao giờ có chữ, nên trang KHÔNG báo gì về cho trình
/// duyệt — khác terminal của Orca (ô nhận chữ rồi bị xoá trắng, trang báo từng lần: `ForwardingTerminalWatch`).
///
/// Thứ bộ gõ đọc được ở ô như vậy chỉ là chữ Chromium tự đoán (render_widget_host_view_cocoa.mm, `insertText:`): mỗi lần
/// có chữ vào trong keyDown, nó chèn luôn chữ đó vào bộ đệm của mình tại `_markedRange.location` rồi đặt con trỏ ngay sau
/// chữ vừa chèn. Chỗ chèn đó KHÔNG phải chỗ con trỏ: nó là 0 lúc đầu, và đổi theo lần báo "vùng đang soạn" gần nhất của
/// trang (đo trên Helium 0.23, IME Lab 48754251328: sau một chuỗi 4 đơn vị bộ gõ đưa, mọi ký tự kế tiếp được chèn ở 4, con
/// trỏ bộ đệm đứng mãi ở 5). Trang báo chữ về thì cả bộ đệm bị thay bằng thứ trang báo. Ở ô nuốt phím không có lần báo nào,
/// nên bộ đệm chỉ là các lần chèn chồng lên nhau ở cùng một chỗ: lần mới nằm TRƯỚC lần cũ. Gõ "c", "h", "a": "a|hc".
///
/// Ô giữ chữ không bao giờ cho thấy như vậy SAU KHI trang đã trả lời: hai ký tự gõ liền nhau vào nó nằm đúng thứ tự, ký tự
/// trước đứng sát trước ký tự sau ("ha|"). Trang chưa kịp báo thì bộ đệm của ô thường trông y hệt ô nuốt phím (cũng chỉ là
/// chữ đoán) — nên kết luận nào cũng phải đứng sau một rào đồng bộ (`settled`: trang đã xử lý mọi phím gửi trước đó), và rào
/// phải xong trước lúc phím đang xét được BẤM (lý do: xem `ForwardingTerminalWatch.barrierMargin`).
///
/// Bằng chứng (`swallowed`) — thứ duy nhất cho phép gửi ký tự xoá vào ô — có hai dạng, đều cần rào xong sau phím trước:
/// - CẶP NGƯỢC: hai phím liền nhau (không phím nào xen giữa) mỗi phím đưa vào ô một lần chèn, P rồi L; bộ đệm cho thấy L
///   đứng sát trước con trỏ, P đứng sát SAU con trỏ, và P không đứng sát trước L. Ô giữ chữ thì P luôn sát trước L.
/// - CHUỖI CÒN NGUYÊN: đã từng có cặp ngược, và từ đó tới giờ ở mỗi phím bộ đệm đúng bằng bộ đệm của phím trước cộng lần
///   chèn của phím trước (hoặc y nguyên, nếu phím trước là ⏎ / ⌫ — không đưa gì vào ô) — tức chưa một lần nào trang báo
///   chữ về. Focus sang một ô giữ chữ thì ký tự đầu gõ vào đó được trang báo lại, bộ đệm bị thay, chuỗi đứt. Nhờ dạng này
///   mà từ đầu của dòng lệnh kế tiếp (sau ⏎) hay từ gõ lại sau ⌫ có bằng chứng ngay, kể cả khi phím thứ hai đã là phím dấu.
/// Mọi phím không ra chữ khác (⇥, ⎋, mũi tên: có thể đưa focus sang ô khác, kể cả ô ở một trang con mà rào không hỏi tới),
/// click / phím tắt bộ gõ không thấy, chuột dời chỗ, phím tắt ⌘: bỏ hết, cần một cặp ngược mới.
///
/// Một ngoại lệ của "trang không báo gì", đo trên Helium 0.23 và Chrome ở cả trang thử lẫn fx.sh thật (IME Lab 48770565685,
/// 48770578489): chuỗi bộ gõ đưa cho terminal (ký tự mồi + ký tự xoá + chữ mới) tới trang như chữ của bộ gõ, và trang báo
/// về trạng thái thoáng qua của ô nhập ngay sau khi nhận — đúng chuỗi đó, con trỏ ở cuối — trước khi tự xoá trắng ô (lần
/// xoá thì không được báo). Bộ đệm lúc đó chỉ còn đúng chuỗi vừa đưa. Khi chuỗi được đưa lúc đang có bằng chứng, bộ đệm
/// như vậy không làm đứt chuỗi còn nguyên: ô giữ chữ thì phải còn cả chữ đứng trước chuỗi.
///
/// Đọc bộ đệm: InputMethodKit trả về "không có" khi vùng hỏi dài hơn chữ bộ đệm đang có (IME Lab 48763424356: hỏi 64 đơn
/// vị đầu ở một bộ đệm 3 đơn vị — không đọc được gì), và không cho biết bộ đệm dài bao nhiêu. Nên bộ theo dõi chỉ hỏi vùng
/// nó biết chắc có: chữ từ đầu tới con trỏ, rồi — khi bộ đệm của phím trước cộng lần chèn nói rằng sau con trỏ phải còn
/// chữ — đúng đoạn đó. Ô thường gõ ở cuối văn bản chỉ tốn lần đọc đầu.
///
/// Bộ theo dõi KHÔNG tự đặt rào nào. Rào là của phiên gõ: nó đặt sau mỗi ký tự của một từ đang được hỏi (`Session`:
/// `webTerminalUndecided`), tức chỉ khi bộ đệm đã trông như ô nuốt phím (`plausible`). Một rào đặt ngoài nhịp đó — sau
/// mọi phím, giữa các từ — làm bộ đệm của ô thường mới hơn lúc phiên gõ tưởng, và đường ô web sửa nhầm chỗ ở trang chậm
/// (bài thử `testSwallowWatchLeavesPlainWebFieldsAlone`: "tôi đang" ra "đôi dang").
///
/// Không nhận ra được (ô đi đường ô web như trước, không tệ hơn): trình duyệt đang chèn chữ đoán ở đúng chỗ con trỏ (bộ đệm
/// trông như ô giữ chữ); từ đầu tiên sau khi click vào ô mà lần sửa đầu rơi vào ba phím đầu (chưa đủ hai lần chèn và một
/// rào).
public struct SwallowedKeysWatch {
    /// Con trỏ bộ đệm ở xa hơn ngần này đơn vị UTF-16 thì chắc chắn là ô giữ chữ — không đọc gì: ở ô nuốt phím con trỏ không
    /// bao giờ ra xa hơn chỗ chèn cộng độ dài một chuỗi bộ gõ đưa.
    public static let window = 64
    /// Số đơn vị sau con trỏ được đối chiếu ở mỗi phím.
    private static let tail = 24

    private struct Snapshot {
        /// Phần đầu bộ đệm đã đọc: từ 0 tới con trỏ, và đoạn sau con trỏ đã đối chiếu.
        var known: [UInt16]
        var caret: Int
    }

    /// Bộ đệm lúc phím trước tới.
    private var previous: Snapshot?
    /// Chuỗi phím trước đưa vào ô (nil: không gì), và của phím trước nữa — nil nếu phím đó không đưa gì, hay từ đó đã có
    /// click / phím tắt xen giữa.
    private var last: [UInt16]?
    private var older: [UInt16]?
    /// Đã có một cặp ngược và từ đó bộ đệm chưa lần nào bị trang thay.
    private var intact = false
    /// Số phím đã xử lý xong, và rào đồng bộ gần nhất: sau phím thứ mấy, lúc nào.
    private var keys = 0
    private var barrier: (key: Int, at: Double)?
    private static let barrierMargin = 0.002
    /// Ở phím đang xử lý: bộ đệm trông như ô nuốt phím, đáng để phiên gõ hỏi (và đặt rào sau từng ký tự của từ). Ô thường
    /// đang gõ giữa văn bản thì không bao giờ; ô thường mà trang chưa kịp báo phím trước thì có — câu hỏi sẽ được trả lời
    /// "không".
    public private(set) var plausible = false
    /// Ở phím đang xử lý: có bằng chứng ô đang gõ nuốt phím.
    public private(set) var swallowed = false

    public init() {}

    public mutating func reset() { self = SwallowedKeysWatch() }

    /// Rào đồng bộ vừa xong: trang đã xử lý mọi phím gửi trước đó.
    public mutating func settled(at now: Double) { barrier = (keys, now) }

    /// Focus có thể đã sang ô khác mà bộ gõ không được gắn lại (phím tắt ⌘, click, chuột dời): những gì đã ghi là của ô trước.
    public mutating func focusMayHaveMoved() {
        intact = false
        last = nil
        older = nil
        plausible = false
        swallowed = false
    }

    /// Một phím vừa tới (chưa xử lý). `caret`: con trỏ bộ đệm báo (nil: ô không cho biết, hay đang có vùng chọn); `now`: lúc
    /// phím được BẤM; `read(location, length)`: chữ của bộ đệm ở vùng đó — nil nếu vùng vượt quá chữ đang có.
    public mutating func keyBegan(caret: Int?, now: Double, read: (Int, Int) -> String?) {
        let confirmed = last != nil && (barrier.map { $0.key == keys && now - $0.at >= Self.barrierMargin } ?? false)
        plausible = false
        swallowed = false
        guard let caret, caret <= Self.window, let before = caret == 0 ? [] : read(0, caret).map({ Array($0.utf16) }),
              before.count == caret else {
            previous = nil
            intact = false
            return
        }
        // Bộ đệm phải là gì nếu từ phím trước tới giờ trang không báo gì: bộ đệm lúc đó, cộng lần chèn của phím trước nằm
        // ngay trước con trỏ hiện giờ (phím trước không đưa gì vào ô: y nguyên).
        var expected: [UInt16]?
        if let previous {
            if let last {
                let at = caret - last.count
                if at >= 0, at <= previous.known.count {
                    var joined = Array(previous.known[..<at])
                    joined.append(contentsOf: last)
                    joined.append(contentsOf: previous.known[at...])
                    expected = joined
                }
            } else if previous.caret == caret {
                expected = previous.known
            }
        }
        var known = before
        var unbroken = false
        if let expected, Array(expected.prefix(caret)) == before {
            let count = min(expected.count - caret, Self.tail)
            if count <= 0 {
                unbroken = true
            } else if let after = read(caret, count).map({ Array($0.utf16) }), after == Array(expected[caret..<(caret + count)]) {
                unbroken = true
                known += after
            }
        }
        // Trang vừa báo lại đúng chuỗi bộ gõ đưa cho terminal ở phím trước (xem trên): bộ đệm chỉ còn chuỗi đó.
        var echoed = false
        if !unbroken, intact, let last, last.count > 1, last.contains(0x7f), caret == last.count, before == last,
           read(caret, 1) == nil {
            echoed = true
        }
        func has(_ part: [UInt16], at start: Int) -> Bool {
            start >= 0 && start + part.count <= known.count && Array(known[start..<(start + part.count)]) == part
        }
        var reversed = false, landedBehind = false, alone = false
        if let last {
            let at = caret - last.count
            let shown = has(last, at: at)
            if let older {
                reversed = unbroken && shown && !has(older, at: at - older.count) && has(older, at: caret)
            }
            // Lần chèn không rơi vào chỗ con trỏ của phím trước (ô giữ chữ mà trang đã báo thì luôn rơi đúng đó), hoặc nó là
            // thứ duy nhất trước con trỏ (ký tự đầu của một ô rỗng — hay của một ô nuốt phím).
            landedBehind = unbroken && at != previous?.caret
            alone = shown && at == 0
        }
        let pair = confirmed && reversed
        intact = (intact && (unbroken || echoed)) || pair
        swallowed = pair || (confirmed && intact)
        plausible = intact || landedBehind || alone
        previous = Snapshot(known: known, caret: caret)
    }

    /// Phím vừa xử lý xong. `inserted`: chuỗi nó đưa vào ô theo cách Chromium có đoán (ký tự của phím đi thẳng, chuỗi bộ gõ
    /// chèn không kèm vùng thay); nil: không gì — phím không ra chữ, phím bị giữ, hay lần thay CÓ vùng (Chromium gửi thẳng
    /// cho trang, không đoán). `keepsFocus`: phím không đưa gì vào ô nhưng cũng không thể đưa focus đi đâu nếu ô là terminal
    /// (⏎, ⌫ không kèm phím bổ trợ; lần thay có vùng của chính bộ gõ). `unseen`: trước phím này có click / phím tắt bộ gõ
    /// không thấy.
    public mutating func keyEnded(inserted: String?, keepsFocus: Bool = false, unseen: Bool = false) {
        keys += 1
        plausible = false
        swallowed = false
        let text = inserted.flatMap { $0.isEmpty ? nil : Array($0.utf16) }
        if unseen || (text == nil && !keepsFocus) { focusMayHaveMoved() }
        older = last
        last = text
    }
}
