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

    /// Chọn chế độ `id` của GTV.
    static func selectMode(_ id: String) {
        if let src = mode(id) { TISSelectInputSource(src) }
    }

    /// Từ một bộ gõ khác về chế độ `id` của GTV, sao cho ứng dụng đang có bàn phím gắn GTV vào ô đang gõ của nó.
    ///
    /// Chọn thẳng một lần thì ô ấy không được gắn, hay được gắn rồi gỡ ra ngay: macOS đổi nguồn chung của máy trước rồi mới nhắn cho ứng dụng, ứng dụng mở lời nhắn thì thấy nguồn chung đã là nguồn
    /// mới, tưởng không có gì phải làm. Biểu tượng hiện V mà gõ ra số tới khi ô mất focus rồi có lại (đo trên macOS 27: gắn được 0 / 26 lần, ô rảnh hay bận cũng vậy; người dùng gặp sau mỗi lần mở
    /// khoá máy). Nên chọn hai lần LIỀN nhau, lần đầu là chính bộ gõ đang dùng: lúc ứng dụng mở lời nhắn thứ nhất thì nguồn chung đã đi tiếp, nên nó đổi thật, rồi lời nhắn thứ hai mở phiên của
    /// GTV (54 / 54 lần, sau chừng 30 mili giây ở Zen, Helium). Đã ở GTV rồi mà ô còn điếc thì phải rời ra trước (`park`).
    static func join(_ id: String) {
        // (Có sẵn cả hai rồi mới chọn: ứng dụng mà kịp mở lời nhắn thứ nhất trước lần chọn thứ hai thì lại hoá không có gì để làm.)
        guard let mode = mode(id) else { return }
        if let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() { TISSelectInputSource(current) }
        TISSelectInputSource(mode)
    }

    /// Tạm rời GTV sang một bàn phím của macOS để vào lại bằng `join`. Trả về ID của bàn phím ấy; nil: người dùng không bật cái nào.
    static func park() -> String? {
        guard let layout = enabledLayout() else { return nil }
        TISSelectInputSource(layout)
        return currentID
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
