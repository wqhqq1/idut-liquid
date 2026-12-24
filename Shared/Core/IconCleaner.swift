import Foundation

/// 去掉学校图标的白底。只管画在白底上的单色标志，别的图原样不动。
enum IconCleaner {
    struct Pixels: Equatable {
        /// 每个点四个数：红、绿、蓝、不透明度。
        var bytes: [UInt8]
        var width: Int
        var height: Int
    }

    struct Ink: Equatable, Sendable {
        var red: Double, green: Double, blue: Double

        /// 换个深浅，让它在 `ground` 上看得清，色相不变。本来就看得清的不动。
        func readable(on ground: Ink, atLeast ratio: Double = 2.4) -> Ink {
            guard contrast(with: ground) < ratio else { return self }
            let (hue, saturation, brightness) = hsb
            // 深色底上先调亮，再调淡；浅色底上调深，同时浓一点，免得发灰。
            let isDark = ground.luminance < 0.2
            for step in 1...40 {
                let share = Double(step) / 20
                let tried = isDark
                    ? Ink(hue: hue, saturation: saturation * (1 - max(0, share - 1)), brightness: brightness + (1 - brightness) * min(share, 1))
                    : Ink(hue: hue, saturation: saturation + (1 - saturation) * share / 2, brightness: brightness * (1 - share / 2))
                if tried.contrast(with: ground) >= ratio { return tried }
            }
            return isDark ? Ink(red: 1, green: 1, blue: 1) : Ink(red: 0, green: 0, blue: 0)
        }

        private var hsb: (hue: Double, saturation: Double, brightness: Double) {
            let most = max(red, green, blue), range = most - min(red, green, blue)
            guard range > 0 else { return (0, 0, most) }
            let sixth = most == red ? (green - blue) / range : most == green ? (blue - red) / range + 2 : (red - green) / range + 4
            return ((sixth / 6 + 1).truncatingRemainder(dividingBy: 1), range / most, most)
        }

        init(red: Double, green: Double, blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }

        init(hue: Double, saturation: Double, brightness: Double) {
            func channel(_ offset: Double) -> Double {
                let place = (offset + hue * 6).truncatingRemainder(dividingBy: 6)
                return brightness * (1 - saturation * max(0, min(place, 4 - place, 1)))
            }
            self.init(red: channel(5), green: channel(3), blue: channel(1))
        }

        func contrast(with other: Ink) -> Double {
            let (a, b) = (luminance, other.luminance)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }

        var luminance: Double {
            func linear(_ value: Double) -> Double { value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }
    }

    /// 返回裁掉四周空白的标志和它的颜色。标志只留形状，颜色由显示的地方来上。不是白底单色的返回空。
    static func clean(_ picture: Pixels) -> (shape: Pixels, ink: Ink)? {
        let (width, height, bytes) = (picture.width, picture.height, picture.bytes)
        guard width > 4, height > 4, bytes.count == width * height * 4, isOnWhite(picture) else { return nil }

        // 离白色多远。边上的点是标志的颜色和白色混出来的，混了多少就有多不透明。
        let depth = (0..<width * height).map { Double(255 - min(bytes[$0 * 4], bytes[$0 * 4 + 1], bytes[$0 * 4 + 2])) / 255 }
        let marks = depth.filter { $0 > 0.2 }.sorted()
        guard marks.count > width * height / 50 else { return nil }
        let full = marks[marks.count * 3 / 4]

        let solid = depth.indices.filter { depth[$0] >= full * 0.92 }
        func average(_ channel: Int) -> Double { solid.reduce(0) { $0 + Double(bytes[$1 * 4 + channel]) } / Double(solid.count) / 255 }
        let ink = Ink(red: average(0), green: average(1), blue: average(2))
        // 压缩过的图，白底里会有一点点灰，也当作白。
        let alpha = depth.map { min(1, max(0, $0 - 0.06) / (full - 0.06)) }
        // 把混进去的白色去掉以后，应当都是同一种颜色。有好几种颜色的标志不能只留形状。
        let marked = alpha.indices.filter { alpha[$0] > 0.5 }
        let same = marked.filter { place in
            let share = min(1, depth[place] / full)
            func gap(_ channel: Int, _ own: Double) -> Double { abs(1 - (1 - Double(bytes[place * 4 + channel]) / 255) / share - own) }
            return gap(0, ink.red) + gap(1, ink.green) + gap(2, ink.blue) < 0.4
        }
        guard Double(same.count) > Double(marked.count) * 0.85 else { return nil }

        let shown = alpha.indices.filter { alpha[$0] > 0.15 }
        let columns = shown.map { $0 % width }, rows = shown.map { $0 / width }
        guard let left = columns.min(), let right = columns.max(), let top = rows.min(), let bottom = rows.max() else { return nil }
        var shape = Pixels(bytes: [], width: right - left + 1, height: bottom - top + 1)
        for row in top...bottom {
            for column in left...right {
                let level = UInt8((alpha[row * width + column] * 255).rounded())
                shape.bytes += [0, 0, 0, level]
            }
        }
        return (shape, ink)
    }

    /// 四个角都是不透明的白色，四边大半也是。
    private static func isOnWhite(_ picture: Pixels) -> Bool {
        func isWhite(_ column: Int, _ row: Int) -> Bool {
            let start = (row * picture.width + column) * 4
            return picture.bytes[start..<start + 4].allSatisfy { $0 >= 238 }
        }
        let (right, bottom) = (picture.width - 1, picture.height - 1)
        guard isWhite(0, 0), isWhite(right, 0), isWhite(0, bottom), isWhite(right, bottom) else { return false }
        let edge = (0...right).flatMap { [isWhite($0, 0), isWhite($0, bottom)] } + (0...bottom).flatMap { [isWhite(0, $0), isWhite(right, $0)] }
        return Double(edge.filter { $0 }.count) > Double(edge.count) * 0.6
    }
}
