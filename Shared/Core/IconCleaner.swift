import Foundation

/// 去掉学校图标的白底。只管画在白底上的标志，别的图原样不动。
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

    /// 返回裁掉四周空白的标志。只有一种颜色的，标志只留形状，颜色另外给出，由显示的地方来上；
    /// 有好几种颜色的保留原来的颜色，`ink` 为空。不是画在白底上的返回空。
    static func clean(_ picture: Pixels) -> (shape: Pixels, ink: Ink?)? {
        let width = picture.width
        guard width > 4, picture.height > 4, picture.bytes.count == width * picture.height * 4, let ground = whiteGround(of: picture) else { return nil }

        /// 铺在白纸上看到的颜色，0 到 1。
        func seen(_ place: Int, _ channel: Int) -> Double {
            Double(min(255, Int(picture.bytes[place * 4 + channel]) + 255 - Int(picture.bytes[place * 4 + 3]))) / 255
        }
        // 离白色多远。边上的点是标志的颜色和白色混出来的，混了多少就有多不透明。
        let places = ground.rows.flatMap { row in ground.columns.map { row * width + $0 } }
        let depth = places.map { 1 - min(seen($0, 0), seen($0, 1), seen($0, 2)) }
        let marks = depth.filter { $0 > 0.2 }.sorted()
        guard marks.count > places.count / 100 else { return nil }
        let full = marks[marks.count * 3 / 4]
        // 压缩过的图，白底里会有一点点灰，也当作白。
        let alpha = depth.map { min(1, max(0, $0 - 0.06) / (full - 0.06)) }

        let solid = depth.indices.filter { depth[$0] >= full * 0.92 }
        func average(_ channel: Int) -> Double { solid.reduce(0) { $0 + seen(places[$1], channel) } / Double(solid.count) }
        let ink = Ink(red: average(0), green: average(1), blue: average(2))
        // 把混进去的白色去掉以后，都是同一种颜色才算单色。
        let marked = alpha.indices.filter { alpha[$0] > 0.5 }
        let same = marked.filter { index in
            let share = min(1, depth[index] / full)
            func gap(_ channel: Int, _ own: Double) -> Double { abs(1 - (1 - seen(places[index], channel)) / share - own) }
            return gap(0, ink.red) + gap(1, ink.green) + gap(2, ink.blue) < 0.4
        }
        let isPlain = Double(same.count) > Double(marked.count) * 0.85

        let across = ground.columns.count, shown = alpha.indices.filter { alpha[$0] > 0.15 }
        let columns = shown.map { $0 % across }, rows = shown.map { $0 / across }
        guard let left = columns.min(), let right = columns.max(), let top = rows.min(), let bottom = rows.max() else { return nil }
        var shape = Pixels(bytes: [], width: right - left + 1, height: bottom - top + 1)
        shape.bytes.reserveCapacity(shape.width * shape.height * 4)
        for row in top...bottom {
            for column in left...right {
                let index = row * across + column, level = alpha[index]
                for channel in 0..<3 {
                    let own = isPlain ? 0 : min(level, max(0, seen(places[index], channel) - (1 - level)))
                    shape.bytes.append(UInt8((own * 255).rounded()))
                }
                shape.bytes.append(UInt8((level * 255).rounded()))
            }
        }
        return (shape, isPlain ? ink : nil)
    }

    /// 白底在图里的范围。四周可以有一圈透明的边、一道细框，角可以是圆的；四条边各有大半是白的才算。
    private static func whiteGround(of picture: Pixels) -> (columns: ClosedRange<Int>, rows: ClosedRange<Int>)? {
        func start(_ column: Int, _ row: Int) -> Int { (row * picture.width + column) * 4 }
        func isOpaque(_ column: Int, _ row: Int) -> Bool { picture.bytes[start(column, row) + 3] > 200 }
        func isWhite(_ column: Int, _ row: Int) -> Bool { isOpaque(column, row) && picture.bytes[start(column, row)..<start(column, row) + 3].allSatisfy { $0 >= 230 } }

        let columns = (0..<picture.width).filter { column in (0..<picture.height).contains { isOpaque(column, $0) } }
        let rows = (0..<picture.height).filter { row in (0..<picture.width).contains { isOpaque($0, row) } }
        guard let left = columns.first, let right = columns.last, let top = rows.first, let bottom = rows.last,
              right - left > 8, bottom - top > 8 else { return nil }
        for inset in 0...max(2, min(right - left, bottom - top) / 25) {
            let across = (left + inset)...(right - inset), down = (top + inset)...(bottom - inset)
            func isMostlyWhite(_ side: [Bool]) -> Bool { side.filter { $0 }.count * 20 > side.count * 11 }
            if isMostlyWhite(across.map { isWhite($0, down.lowerBound) }), isMostlyWhite(across.map { isWhite($0, down.upperBound) }),
               isMostlyWhite(down.map { isWhite(across.lowerBound, $0) }), isMostlyWhite(down.map { isWhite(across.upperBound, $0) }) {
                return (across, down)
            }
        }
        return nil
    }
}
