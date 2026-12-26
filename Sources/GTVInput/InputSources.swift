import Carbon
import Foundation
import VietEngine

/// Thao tác với danh sách bộ gõ của macOS (Text Input Sources).
enum InputSources {
    static let gtvID = Bundle.main.bundleIdentifier ?? "com.gtv.inputmethod.GTV"
    static let vietnameseID = gtvID + ".vi"
    static let englishID = gtvID + ".en"

    private static func string(_ src: TISInputSource, _ key: CFString) -> String? {
        guard let p = TISGetInputSourceProperty(src, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
    }

    /// ID bộ gõ hiện tại; với GTV là ID của chế độ (macOS có lúc trả về bộ gõ cha, chế độ nằm ở
    /// thuộc tính InputModeID).
    static var currentID: String? {
        guard let cur = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return string(cur, kTISPropertyInputModeID) ?? string(cur, kTISPropertyInputSourceID)
    }

    /// (Bộ gõ khác có mã chỉ BẮT ĐẦU y như của GTV thì không phải GTV: coi là của mình thì GTV giành lại ngay mỗi khi người dùng chọn nó.)
    private static func own(_ id: String?) -> Bool { id.map { $0 == gtvID || $0.hasPrefix(gtvID + ".") } ?? false }
    static var isGTVSelected: Bool { own(currentID) }

    /// Đang ở GTV, ở một bàn phím thường (ABC, U.S.…), hay ở một bộ gõ khác.
    static var currentKind: SourceKeeper.Source {
        guard let cur = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return .otherMethod }
        if own(string(cur, kTISPropertyInputModeID) ?? string(cur, kTISPropertyInputSourceID)) { return .gtv }
        return string(cur, kTISPropertyInputSourceType) == kTISTypeKeyboardLayout as String ? .keyboard : .otherMethod
    }

    /// Một chế độ (input mode) của GTV, nil nếu người dùng đã gỡ nó khỏi danh sách nguồn đầu vào: chọn nó thì TISSelectInputSource lỗi im lặng, biểu tượng lệch với chế độ của GTV, và không
    /// tự bật lại (đó là cấu hình của người dùng) — GTV vẫn giữ chế độ V/E của nó.
    private static func mode(_ id: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let src = (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource])?.first else { return nil }
        if let p = TISGetInputSourceProperty(src, kTISPropertyInputSourceIsEnabled),
           !CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(p).takeUnretainedValue()) { return nil }
        return src
    }

    static func isEnabled(_ id: String) -> Bool { mode(id) != nil }

    /// Chọn chế độ `id` của GTV.
    static func selectMode(_ id: String) {
        if let src = mode(id) { TISSelectInputSource(src) }
    }

    /// Chọn chế độ `id` của GTV từ tiến trình bộ gõ, cho ứng dụng đang có bàn phím mà GTV chưa có phiên nhập nào ở đó (có rồi thì nhờ chính nó chọn: `Modes.enter`).
    ///
    /// Chọn thẳng `id` thì ô đang gõ điếc: biểu tượng hiện V mà gõ ra số, tới khi ô mất focus rồi có lại. macOS đổi nguồn chung của máy trước rồi mới nhắn cho ứng dụng. Ứng dụng mở lời nhắn thì
    /// nguồn chung đã là `id`: hoặc nó tưởng đã xong và không gắn gì; hoặc nó gắn, rồi đi dọn bảng của "các bộ gõ khác với bộ gõ đang dùng" theo con số nó còn nhớ (ABC), và gỡ luôn GTV vừa gắn.
    /// (Đọc và theo vết `_TSMSetInputSourceSelected`, `utHideBackgroundPalettes` của HIToolbox macOS 27.3, 27/12/2026; đo: gắn được 0 / 58 lần trên macOS 15, 26, 27.) Ô chỉ được gắn khi chính ứng
    /// dụng đổi thật, tức là lúc nó mở lời nhắn thì nguồn chung phải là một thứ khác. Nên chọn hai lần liền nhau, lần đầu là `other` (chế độ kia của GTV) hay một bàn phím của macOS: lúc nó mở lời
    /// nhắn thứ nhất thì nguồn chung đã đi tiếp. Máy ảo macOS 15, 26: 48 / 48; ứng dụng rảnh trên máy nhanh có khi mở kịp: chừng một nửa, thử lại là được.
    /// Trả về false: đã đi qua bàn phím của macOS.
    @discardableResult
    static func enter(_ id: String, through other: String?) -> Bool {
        // (Có sẵn cả hai rồi mới chọn, cho hai lần chọn sát nhau nhất.)
        guard let mode = mode(id) else { return false }
        let hop = other.flatMap { self.mode($0) }
        if let via = hop ?? enabledLayout() { TISSelectInputSource(via) }
        TISSelectInputSource(mode)
        return hop != nil
    }

    /// Bàn phím của macOS mà người dùng đang bật (ABC…): không bật thêm cái nào giúp họ.
    private static func enabledLayout() -> TISInputSource? {
        let filter = [kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as Any, kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary
        let enabled = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] ?? []
        guard let usual = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() else { return enabled.first }
        return enabled.first { CFEqual($0, usual) } ?? enabled.first
    }

    /// Chuyển về bàn phím tiếng Anh của macOS (ABC) — dùng khi thoát GTV.
    static func selectSystemKeyboard() {
        guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() else { return }
        TISEnableInputSource(src)
        TISSelectInputSource(src)
    }
}
