import CryptoKit
import SwiftUI
import UIKit

/// 学校给的小图，放在 `tint` 的底色上。下过的会存着，下次一打开就有；还没有或者下不来时显示 `placeholder`。
struct SchoolImage<Placeholder: View>: View {
    var address: String?
    var tint: Palette.Tint
    @ViewBuilder var placeholder: Placeholder
    /// 刚下好的，和它是哪个地址的。
    @State private var fresh: (address: String, picture: SchoolPicture)?

    private var picture: SchoolPicture? {
        guard let address else { return nil }
        return fresh?.address == address ? fresh?.picture : SchoolImages.saved(address)
    }

    var body: some View {
        ZStack {
            if let picture {
                Image(uiImage: picture.image)
                    .renderingMode(picture.ink == nil ? .original : .template)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(picture.ink.map(color) ?? .primary)
                    .transition(.opacity)
            } else {
                placeholder
            }
        }
        .animation(.smooth(duration: 0.25), value: picture?.image)
        .task(id: address) {
            guard let address, let picture = await SchoolImages.load(address), !Task.isCancelled else { return }
            fresh = (address, picture)
        }
    }

    /// 标志本来的颜色。在底色上看不清时换个深浅，例如深蓝的标志在深色外观里要亮一些。
    private func color(_ ink: IconCleaner.Ink) -> Color {
        func shade(_ fill: (saturation: Double, brightness: Double)) -> UIColor {
            let shown = ink.readable(on: IconCleaner.Ink(hue: tint.hue, saturation: fill.saturation, brightness: fill.brightness))
            return UIColor(red: shown.red, green: shown.green, blue: shown.blue, alpha: 1)
        }
        return Palette.dynamic(light: shade(Palette.Tint.lightFill), dark: shade(Palette.Tint.darkFill))
    }
}

final class SchoolPicture {
    let image: UIImage
    /// 去掉了白底的单色标志只留形状，这是它原来的颜色。其他的图为空，照图本来的颜色显示。
    let ink: IconCleaner.Ink?

    init(_ original: UIImage) {
        if let cleaned = SchoolPicture.clean(original) { (image, ink) = cleaned } else { (image, ink) = (original, nil) }
    }

    private static func clean(_ original: UIImage) -> (UIImage, IconCleaner.Ink?)? {
        guard let source = original.cgImage, source.width > 0, source.height > 0 else { return nil }
        // 图标只有几十点大，太大的原图先缩小。
        let scale = min(1, 300 / CGFloat(max(source.width, source.height)))
        let (width, height) = (max(1, Int(CGFloat(source.width) * scale)), max(1, Int(CGFloat(source.height) * scale)))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let isRead = bytes.withUnsafeMutableBytes { space in
            guard let context = canvas(space.baseAddress, width, height) else { return false }
            context.interpolationQuality = .high
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isRead, let (shape, ink) = IconCleaner.clean(IconCleaner.Pixels(bytes: bytes, width: width, height: height)) else { return nil }
        var marks = shape.bytes
        let drawn = marks.withUnsafeMutableBytes { canvas($0.baseAddress, shape.width, shape.height)?.makeImage() }
        return drawn.map { (UIImage(cgImage: $0), ink) }
    }

    private static func canvas(_ space: UnsafeMutableRawPointer?, _ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: space, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}

@MainActor
enum SchoolImages {
    private static let memory = NSCache<NSString, SchoolPicture>()
    private static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "SchoolImages")

    private static func file(_ address: String) -> URL {
        folder.appending(path: SHA256.hash(data: Data(address.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined())
    }

    static func saved(_ address: String) -> SchoolPicture? {
        if let picture = memory.object(forKey: address as NSString) { return picture }
        guard let data = try? Data(contentsOf: file(address)), let image = UIImage(data: data) else { return nil }
        return keep(image, for: address)
    }

    private static func keep(_ image: UIImage, for address: String) -> SchoolPicture {
        let picture = SchoolPicture(image)
        memory.setObject(picture, forKey: address as NSString)
        return picture
    }

    /// 存了不到一周的直接用，太久的重新下，下不来就还用旧的。
    static func load(_ address: String) async -> SchoolPicture? {
        let old = saved(address), place = file(address)
        if let old {
            let savedAt = (try? place.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if savedAt.map({ Date.now.timeIntervalSince($0) < 7 * 86_400 }) ?? true { return old }
        }
        guard let url = URL(string: address) else { return old }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(WebAgent.campus.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              data.count < 1_000_000, let image = UIImage(data: data) else { return old }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: place, options: .atomic)
        return keep(image, for: address)
    }

    /// 截图检查用：随手画的图，不是真的标志。玉兰卡和建行卡的画在白底上，和学校给的一样。
    static func samples(for ways: [PayWay]) -> [PayWay: String] {
        var found: [PayWay: String] = [:]
        for (index, way) in ways.enumerated() {
            let isOnWhite = way == .campusCard || way == .ccb
            let size = CGSize(width: 100, height: isOnWhite ? 110 : 80), address = "sample:\(way.rawValue)"
            let format = UIGraphicsImageRendererFormat()
            // 学校的图有的很大，玉兰卡的照大的画。
            format.scale = way == .campusCard ? 12 : 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                if isOnWhite {
                    UIColor.white.setFill()
                    context.fill(CGRect(origin: .zero, size: size))
                }
                switch way {
                case .campusCard: UIColor(red: 0.42, green: 0.77, blue: 0.94, alpha: 1).set()
                case .ccb: UIColor(red: 0.09, green: 0.18, blue: 0.55, alpha: 1).set()
                default: UIColor(hue: CGFloat(index) / CGFloat(ways.count), saturation: 0.7, brightness: 0.8, alpha: 1).set()
                }
                let ring = UIBezierPath(ovalIn: CGRect(x: 25, y: size.height / 2 - 25, width: 50, height: 50))
                ring.lineWidth = 14
                ring.stroke()
                UIBezierPath(rect: CGRect(x: 44, y: size.height / 2 - 6, width: 12, height: 12)).fill()
            }
            _ = keep(image, for: address)
            found[way] = address
        }
        return found
    }
}
