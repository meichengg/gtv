// IME Lab: đọc chữ trong một vùng của từng khung hình của một đoạn quay màn hình.
// Dùng: frames <phim.mov> <x> <y> <rộng> <cao>   (điểm ảnh của màn hình 1x, gốc ở góc trên trái)
// In ra JSON: [{"t": giây, "text": chữ nhận ra}] — chỉ các khung hình mà vùng đó đổi so với khung trước.
// Để biết người dùng THẤY gì giữa hai phím: chữ cuối cùng đúng chưa đủ, phím dấu đi nguyên văn nháy lên một khung hình
// ("viêt5" rồi mới thành "việt") là thứ người gõ thấy giật.
import AVFoundation
import CoreImage
import Foundation
import Vision

let args = CommandLine.arguments
guard args.count == 6, let x = Double(args[2]), let y = Double(args[3]), let w = Double(args[4]), let h = Double(args[5]) else {
    FileHandle.standardError.write("dùng: frames <phim.mov> <x> <y> <rộng> <cao>\n".data(using: .utf8)!)
    exit(2)
}
let asset = AVURLAsset(url: URL(fileURLWithPath: args[1]))
guard let track = asset.tracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else {
    FileHandle.standardError.write("không đọc được phim\n".data(using: .utf8)!)
    exit(1)
}
let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
])
reader.add(output)
reader.startReading()
let context = CIContext()
var rows: [[String: Any]] = []
var lastBytes: Data?
var total = 0
while let sample = output.copyNextSampleBuffer() {
    guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
    total += 1
    let image = CIImage(cvPixelBuffer: buffer)
    // Phim có thể quay ở 2x: quy vùng theo bề rộng thật của khung hình (màn hình lab rộng 1024 điểm).
    let scale = image.extent.width / 1024
    let rect = CGRect(x: x * scale, y: image.extent.height - (y + h) * scale, width: w * scale, height: h * scale)
    let zoom = 3 / scale
    let crop = image.cropped(to: rect)
        .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        .transformed(by: CGAffineTransform(scaleX: zoom, y: zoom))
    guard let cg = context.createCGImage(crop, from: crop.extent), let bytes = cg.dataProvider?.data as Data? else { continue }
    if bytes == lastBytes { continue }
    lastBytes = bytes
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    request.recognitionLanguages = ["vi-VT", "en-US"]
    try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
    let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    rows.append(["t": (CMSampleBufferGetPresentationTimeStamp(sample).seconds * 1000).rounded() / 1000, "text": text])
}
let out: [String: Any] = ["frames": total, "changes": rows]
print(String(data: try! JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]), encoding: .utf8)!)
