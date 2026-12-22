import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// 学校给的二维码图片不大，直接放大会糊。先读出内容，再按原样重画一张清楚的；读不出就用学校的原图。
enum PayCodeImage {
    static func sharp(_ data: Data) -> UIImage? {
        if let source = CIImage(data: data),
           let text = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])?
               .features(in: source).lazy.compactMap({ ($0 as? CIQRCodeFeature)?.messageString }).first,
           let drawn = draw(text) { return drawn }
        return UIImage(data: data)
    }

    static func draw(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 14, y: 14)),
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}
