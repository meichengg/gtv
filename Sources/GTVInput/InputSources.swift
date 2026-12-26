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

    static var isGTVSelected: Bool { currentID?.hasPrefix(gtvID) ?? false }

    /// Đang ở GTV, ở một bàn phím thường (ABC, U.S.…), hay ở một bộ gõ khác.
    static var currentKind: SourceKeeper.Source {
        guard let cur = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return .otherMethod }
        if (string(cur, kTISPropertyInputModeID) ?? string(cur, kTISPropertyInputSourceID) ?? "").hasPrefix(gtvID) { return .gtv }
        return string(cur, kTISPropertyInputSourceType) == kTISTypeKeyboardLayout as String ? .keyboard : .otherMethod
    }

    /// Chọn một chế độ (input mode) của GTV.
    /// Chế độ người dùng đã gỡ khỏi danh sách nguồn đầu vào thì không chọn (TISSelectInputSource sẽ lỗi im lặng, biểu tượng
    /// lệch với chế độ của GTV) và không tự bật lại (đó là cấu hình của người dùng): GTV vẫn giữ chế độ V/E của nó.
    static func selectMode(_ id: String) {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let src = (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource])?.first
        else { return }
        if let p = TISGetInputSourceProperty(src, kTISPropertyInputSourceIsEnabled),
           !CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(p).takeUnretainedValue()) { return }
        TISSelectInputSource(src)
    }

    /// Chuyển về bàn phím tiếng Anh của macOS (ABC) — dùng khi thoát GTV.
    static func selectSystemKeyboard() {
        guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() else { return }
        TISEnableInputSource(src)
        TISSelectInputSource(src)
    }
}
