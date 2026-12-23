import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// 学校给的二维码图片不大，直接放大会糊。先读出内容，再按原样重画一张清楚的；读不出就用学校的原图。
///
/// 白底做成 HDR 的高光，屏幕只把这一块点得更亮，不改系统亮度，自动亮度照常工作。
/// 屏幕不支持或者开着低电量模式时，就是普通的白色。
enum PayCodeImage {
    /// 白底是普通白色的几倍亮。实际能到多少由屏幕当时的余量决定。
    private static let glow: CGFloat = 4
    private static let context = CIContext()

    static func sharp(_ data: Data) -> UIImage? {
        guard let source = CIImage(data: data) else { return nil }
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        let text = (detector?.features(in: source) ?? []).compactMap({ ($0 as? CIQRCodeFeature)?.messageString }).first
        return lit(text.flatMap(draw) ?? source) ?? UIImage(data: data)
    }

    /// 演示用的码，和学校给的一样是普通图片。
    static func sample(_ text: String) -> Data {
        draw(text).flatMap { context.createCGImage($0, from: $0.extent) }.flatMap { UIImage(cgImage: $0).pngData() } ?? Data()
    }

    private static func draw(_ text: String) -> CIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        return filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 14, y: 14))
    }

    /// 四周的白边画在同一张图里，这样和码一样亮，看不出接缝。
    private static func lit(_ code: CIImage) -> UIImage? {
        let frame = code.extent.insetBy(dx: -code.extent.width / 14, dy: -code.extent.height / 14).integral
        let filter = CIFilter.colorMatrix()
        filter.inputImage = code.composited(over: CIImage(color: .white).cropped(to: frame))
        filter.rVector = CIVector(x: glow, y: 0, z: 0, w: 0)
        filter.gVector = CIVector(x: 0, y: glow, z: 0, w: 0)
        filter.bVector = CIVector(x: 0, y: 0, z: glow, w: 0)
        guard let output = filter.outputImage, let space = CGColorSpace(name: CGColorSpace.itur_2100_PQ),
              let image = context.createCGImage(output, from: frame, format: .RGB10, colorSpace: space) else { return nil }
        let result = UIImage(cgImage: image)
        #if DEBUG
        NSLog("iDUT-HDR %@ headroom %.2f", result.isHighDynamicRange ? "yes" : "no", image.contentHeadroom)
        #endif
        return result
    }
}
