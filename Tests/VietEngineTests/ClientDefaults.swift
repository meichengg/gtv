import Foundation
@testable import VietEngine

/// Các ô giả không phải WebKit: lần soạn rồi chốt ngay thì như một lần chèn, hay một lần thay, thường. (Bộ gõ thật không có bản mặc định nào để dựa vào: xem `TextClient.replaceComposed`.)
extension TextClient {
    func replaceComposed(location: Int, length: Int, with text: String, hidden: Bool) {
        if length == 0 { insertText(text) } else { replaceText(location: location, length: length, with: text) }
    }
    func kitHit(before caret: Int) -> Int? { caret - 1 }
}
