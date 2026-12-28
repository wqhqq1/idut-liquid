import XCTest

@MainActor
final class DisplayTests: XCTestCase {
    func testFoldAndUnfold() throws {
        let device = XCUIDevice.shared
        let hinge = try XCTUnwrap(device.hinge)
        let initial = hinge.angle
        defer { hinge.angle = initial }
        let app = XCUIApplication()
        let demo = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-demo", "YES", "-demoNow", "2026-12-22T09:20"]

        func capture(_ name: String) {
            // 让系统完成屏幕切换、玻璃栏重新布局和图表入场。
            sleep(3)
            let image = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
            image.name = name
            image.lifetime = .keepAlways
            add(image)
            print("\(name) angle=\(hinge.angle) frame=\(app.frame)")
            XCTAssertEqual(app.state, .runningForeground)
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
        app.launchArguments = demo + ["-startTab", "timetable"]
        app.launch()
        capture("107-duo-timetable")
        hinge.angle = .pi / 2
        capture("111-duo-timetable-fold")
        hinge.angle = 0
        capture("108-duo-timetable-closed")

        app.launchArguments = demo + ["-startPage", "card"]
        app.launch()
        hinge.angle = .pi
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
