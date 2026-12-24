import CryptoKit
import SwiftUI
import UIKit

/// 学校给的小图。下过的会存着，下次一打开就有；还没有或者下不来时显示 `placeholder`。
struct SchoolImage<Placeholder: View>: View {
    var address: String?
    @ViewBuilder var placeholder: Placeholder
    /// 刚下好的，和它是哪个地址的。
    @State private var fresh: (address: String, image: UIImage)?

    private var image: UIImage? {
        guard let address else { return nil }
        return fresh?.address == address ? fresh?.image : SchoolImages.saved(address)
    }

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().transition(.opacity)
            } else {
                placeholder
            }
        }
        .animation(.smooth(duration: 0.25), value: image)
        .task(id: address) {
            guard let address, let image = await SchoolImages.load(address), !Task.isCancelled else { return }
            fresh = (address, image)
        }
    }
}

@MainActor
enum SchoolImages {
    private static let memory = NSCache<NSString, UIImage>()
    private static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "SchoolImages")

    private static func file(_ address: String) -> URL {
        folder.appending(path: SHA256.hash(data: Data(address.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined())
    }

    static func saved(_ address: String) -> UIImage? {
        if let image = memory.object(forKey: address as NSString) { return image }
        guard let data = try? Data(contentsOf: file(address)), let image = UIImage(data: data) else { return nil }
        memory.setObject(image, forKey: address as NSString)
        return image
    }

    /// 存了不到一周的直接用，太久的重新下，下不来就还用旧的。
    static func load(_ address: String) async -> UIImage? {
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
        memory.setObject(image, forKey: address as NSString)
        return image
    }

    /// 截图检查用：随手画的图，有方有扁，不是真的标志。
    static func samples(for ways: [PayWay]) -> [PayWay: String] {
        let sizes = [CGSize(width: 96, height: 96), CGSize(width: 120, height: 72)]
        var found: [PayWay: String] = [:]
        for (index, way) in ways.enumerated() {
            let size = sizes[index % sizes.count], address = "sample:\(way.rawValue)"
            let image = UIGraphicsImageRenderer(size: size).image { context in
                UIColor(hue: CGFloat(index) / CGFloat(ways.count), saturation: 0.7, brightness: 0.8, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 20).fill()
                UIColor.white.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: size.width / 2 - 18, y: size.height / 2 - 18, width: 36, height: 36))
            }
            memory.setObject(image, forKey: address as NSString)
            found[way] = address
        }
        return found
    }
}
