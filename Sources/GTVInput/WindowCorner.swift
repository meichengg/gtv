import AppKit

/// Một chỗ trên màn hình nằm ở đâu so với góc trên bên trái cửa sổ của ứng dụng.
enum WindowCorner {
    /// `rect` (toạ độ màn hình, gốc ở dưới) nằm hẳn trong cửa sổ trước nhất của ứng dụng chứ không ở góc của nó. Không biết chắc thì false.
    static func isInside(_ rect: NSRect, _ bundleID: String) -> Bool {
        guard let app = ProcessImages.front(bundleID), let height = NSScreen.screens.first?.frame.height,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        for window in list where window[kCGWindowOwnerPID as String] as? pid_t == app.pid && window[kCGWindowLayer as String] as? Int == 0 {
            guard let bounds = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), bounds.width > 200 else { continue }
            let x = rect.minX - bounds.minX, y = height - rect.maxY - bounds.minY
            guard x >= -2, y >= -2, x < bounds.width, y < bounds.height else { return false }
            return x > 8 || y > 60          // (thanh thẻ của cửa sổ macOS, nếu bật, đẩy khung chính xuống chưa tới ngần ấy)
        }
        return false
    }
}
