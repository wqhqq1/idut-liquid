import XCTest
@testable import Core

/// 去掉学校图标的白底。图是随手画的。
final class IconTests: XCTestCase {
    private typealias Color = (UInt8, UInt8, UInt8, UInt8)
    private let blue: Color = (22, 47, 140, 255), white: Color = (255, 255, 255, 255)

    private func picture(_ width: Int, _ height: Int, _ color: (Int, Int) -> Color) -> IconCleaner.Pixels {
        var bytes: [UInt8] = []
        for row in 0..<height { for column in 0..<width { let c = color(column, row); bytes += [c.0, c.1, c.2, c.3] } }
        return IconCleaner.Pixels(bytes: bytes, width: width, height: height)
    }

    func testRemovesWhiteGround() throws {
        // 40×50 的白底中间一个 20×16 的框，框里也是白的，左边一列是边缘混出来的半深色。
        let icon = picture(40, 50) { x, y in
            guard (10..<30).contains(x), (20..<36).contains(y) else { return (x + y) % 7 == 0 ? (250, 251, 250, 255) : white }
            if (16..<24).contains(x), (25..<31).contains(y) { return white }
            return x == 10 ? (139, 151, 198, 255) : blue
        }
        let (shape, ink) = try XCTUnwrap(IconCleaner.clean(icon))
        XCTAssertEqual([shape.width, shape.height], [20, 16], "四周的空白裁掉")
        func alpha(_ x: Int, _ y: Int) -> UInt8 { shape.bytes[(y * 20 + x) * 4 + 3] }
        XCTAssertEqual(alpha(5, 2), 255); XCTAssertEqual(alpha(10, 8), 0, "框里的白也去掉")
        XCTAssertTrue((100...140).contains(alpha(0, 0)), "边缘还是半透明的，不会有白边：\(alpha(0, 0))")
        XCTAssertEqual(ink.red, 22 / 255, accuracy: 0.02); XCTAssertEqual(ink.blue, 140 / 255, accuracy: 0.02)
    }

    func testLeavesOtherPicturesAlone() {
        let clear: Color = (0, 0, 0, 0), red: Color = (220, 40, 40, 255), green: Color = (60, 190, 60, 255)
        func inside(_ x: Int, _ y: Int) -> Bool { (8..<32).contains(x) && (8..<32).contains(y) }
        // 本来就透明的、颜色铺满的、有好几种颜色的、空白的，都原样显示。
        XCTAssertNil(IconCleaner.clean(picture(40, 40) { inside($0, $1) ? self.blue : clear }))
        XCTAssertNil(IconCleaner.clean(picture(40, 40) { _, _ in red }))
        XCTAssertNil(IconCleaner.clean(picture(40, 40) { inside($0, $1) ? ($0 < 20 ? red : green) : self.white }))
        XCTAssertNil(IconCleaner.clean(picture(40, 40) { _, _ in self.white }))
        XCTAssertNil(IconCleaner.clean(IconCleaner.Pixels(bytes: [255], width: 40, height: 40)))
    }

    func testKeepsInkReadable() {
        let light = IconCleaner.Ink(hue: 190 / 360, saturation: 0.17, brightness: 0.98), dark = IconCleaner.Ink(hue: 190 / 360, saturation: 0.55, brightness: 0.34)
        let navy = IconCleaner.Ink(red: 0.09, green: 0.18, blue: 0.55), sky = IconCleaner.Ink(red: 0.42, green: 0.77, blue: 0.94)
        XCTAssertEqual(navy.readable(on: light), navy); XCTAssertEqual(sky.readable(on: dark), sky, "看得清的不动")
        for (ink, ground) in [(navy, dark), (sky, light)] {
            let shown = ink.readable(on: ground)
            XCTAssertLessThan(ink.contrast(with: ground), 2.4); XCTAssertGreaterThanOrEqual(shown.contrast(with: ground), 2.4)
            XCTAssertEqual([shown.red, shown.green, shown.blue].max(), shown.blue, "还是蓝的")
        }
        let grey = IconCleaner.Ink(red: 0.3, green: 0.3, blue: 0.3).readable(on: dark)
        XCTAssertEqual(grey.red, grey.blue, accuracy: 0.001)
    }
}
