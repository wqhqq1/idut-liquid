import XCTest
import UIKit

@MainActor
final class DisplayTests: XCTestCase {
    func testFoldAndUnfold() throws {
        let device = XCUIDevice.shared
        let hinge = try XCTUnwrap(device.hinge)
        let initial = hinge.angle
        defer { hinge.angle = initial }
        let app = XCUIApplication()
        let demo = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-demo", "YES", "-demoNow", "2026-12-22T09:20"]

        var outerPixels: Int?
        func capture(_ name: String) {
            // 开合后先让 XCTest 更新场景信息。main 可能仍指向已熄灭的外屏。
            XCTAssertEqual(app.state, .runningForeground)
            let frame = app.frame
            RunLoop.current.run(until: Date().addingTimeInterval(5))
            let screens = XCUIScreen.screens.map { $0.screenshot() }
            let inner = hinge.angle > 0
            let shot = screens.first { screenshot in
                guard let outerPixels, let image = screenshot.image.cgImage else { return false }
                return (min(image.width, image.height) > outerPixels) == inner
            } ?? XCUIScreen.main.screenshot()
            if let pixels = shot.image.cgImage {
                let shortSide = min(pixels.width, pixels.height)
                if outerPixels == nil { outerPixels = shortSide }
                if inner, shortSide == outerPixels {
                    print("XCTest 仍在截外屏，另行启动内屏截图：\(name)")
                    return
                }
            }
            let image = XCTAttachment(data: shot.pngRepresentation, uniformTypeIdentifier: "public.png")
            image.name = name
            image.lifetime = .keepAlways
            add(image)
            print("\(name) angle=\(hinge.angle) frame=\(frame)")
        }

        hinge.angle = 0
        app.launchArguments = demo
        app.launch()
        capture("101-duo-closed")
        let closed = app.frame.size
        let monthly = app.buttons["月支出"].firstMatch
        XCTAssertTrue(monthly.waitForExistence(timeout: 15))
        if monthly.isHittable { monthly.tap() }
        hinge.angle = .pi
        capture("102-duo-open")
        XCTAssertGreaterThan(app.frame.width * app.frame.height, closed.width * closed.height)
        XCTAssertTrue(monthly.isSelected)
        hinge.angle = .pi / 2
        capture("103-duo-fold")
        hinge.angle = 0
        capture("104-duo-return")
        XCTAssertTrue(monthly.isSelected)

        app.launchArguments = demo + ["-startSheet", "payCode"]
        app.launch()
        capture("105-duo-code")
        hinge.angle = .pi
        capture("106-duo-code-open")
        XCTAssertTrue(app.buttons["关闭"].firstMatch.exists)
        // 另测直接在内屏启动，与不重启的开合断言分开。
        app.launch()
        capture("116-duo-wide-code")
        app.launchArguments = demo
        app.launch()
        capture("117-duo-wide-home")
        hinge.angle = .pi / 2
        capture("118-duo-book-home")
        device.orientation = .landscapeLeft
        capture("119-duo-desk-home")
        device.orientation = .portrait
        hinge.angle = .pi
        app.launchArguments = demo + ["-startTab", "timetable"]
        app.launch()
        capture("107-duo-timetable")
        hinge.angle = .pi / 2
        capture("111-duo-timetable-fold")
        hinge.angle = 0
        capture("108-duo-timetable-closed")

        hinge.angle = .pi
        app.launchArguments = demo + ["-startPage", "card"]
        app.launch()
        capture("112-duo-card")
        hinge.angle = .pi / 2
        capture("113-duo-card-book")
        app.launchArguments = demo + ["-startPage", "network"]
        app.launch()
        capture("114-duo-network-book")
        let orientation = device.orientation
        device.orientation = .landscapeLeft
        capture("115-duo-network-rotated")
        device.orientation = orientation
    }
}
