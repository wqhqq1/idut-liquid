// 用应用里真正画付款码的代码画一张，确认画得出来、够快、是 HDR，而且还能扫出原来的内容。
import CoreImage
import UIKit

let text = "idut-check-20261223"
let start = Date()
guard let picture = PayCodeImage.sharp(PayCodeImage.sample(text)), let image = picture.cgImage else { fatalError("没画出来") }
let seconds = Date().timeIntervalSince(start)
let plain = CIImage(cgImage: image)
let context = CIContext()
let flat = context.createCGImage(plain, from: plain.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])!
let found = (detector.features(in: CIImage(cgImage: flat)).first as? CIQRCodeFeature)?.messageString
print("画出 \(image.width)×\(image.height)，用时 \(String(format: "%.2f", seconds)) 秒，HDR \(picture.isHighDynamicRange)，最亮 \(image.contentHeadroom) 倍，扫出 \(found ?? "没扫出来")")
exit(found == text ? 0 : 1)
