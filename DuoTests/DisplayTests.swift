import XCTest

@MainActor
final class DisplayTests: XCTestCase {
    /// 用内嵌的演示网页，无需学校账号。折痕接管分栏，展开后恢复手调位置。
    func testWebPanel() throws {
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge)
        let initial = hinge.angle
        let device = XCUIDevice.shared
        let orientation = device.orientation
        defer {
            device.orientation = orientation
            hinge.angle = initial
        }
        device.orientation = .portrait
        hinge.angle = .pi
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-demo", "YES", "-startExpiredWeb", "YES"]
        app.launch()
        let divider = app.descendants(matching: .any)["webDivider"].firstMatch
        let close = app.buttons["closeWebPage"].firstMatch
        XCTAssertTrue(divider.waitForExistence(timeout: 20))
        XCTAssertTrue(close.exists)

        let start = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let before = divider.frame.midX
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: 48, dy: 0)))
        let adjusted = divider.frame.midX
        XCTAssertGreaterThan(adjusted, before + 20)

        hinge.angle = .pi / 2
        XCTAssertTrue(divider.waitForNonExistence(timeout: 10))
        XCTAssertTrue(close.exists)
        hinge.angle = .pi
        XCTAssertTrue(divider.waitForExistence(timeout: 10))
        XCTAssertEqual(divider.frame.midX, adjusted, accuracy: 3)

        // Duo 内屏旋转四分之一圈，完全展开也应上下排列。
        device.orientation = .landscapeLeft
        XCTAssertTrue(divider.wait(for: \.label, toEqual: "网页高度", timeout: 10))
        XCTAssertGreaterThan(divider.frame.width, divider.frame.height)
        let top = divider.frame.midY
        let grip = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grip.press(forDuration: 0.2, thenDragTo: grip.withOffset(CGVector(dx: 0, dy: 48)))
        let moved = divider.frame.midY
        XCTAssertGreaterThan(moved, top + 20)
        hinge.angle = .pi / 2
        XCTAssertTrue(divider.waitForNonExistence(timeout: 10))
        hinge.angle = .pi
        XCTAssertTrue(divider.waitForExistence(timeout: 10))
        XCTAssertEqual(divider.frame.midY, moved, accuracy: 3)
        device.orientation = .portrait
        hinge.angle = 0
        XCTAssertTrue(divider.waitForNonExistence(timeout: 10))
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 10))
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testFoldAndUnfold() throws {
        let device = XCUIDevice.shared
        let hinge = try XCTUnwrap(device.hinge)
        let initial = hinge.angle
        defer { hinge.angle = initial }
        let app = XCUIApplication()
        let demo = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-demo", "YES", "-demoNow", "2026-12-22T09:20"]

        // 系统切换显示器后，XCTest 的取屏对象可能仍绑定上次启动时的屏幕。
        // 连续开合用当前应用和控件做断言，内屏图片另从内屏启动后截取。
        func settle(_ name: String) {
            RunLoop.current.run(until: Date().addingTimeInterval(5))
            XCTAssertEqual(app.state, .runningForeground)
            print("\(name) angle=\(hinge.angle) frame=\(app.frame)")
        }

        func capture(_ name: String) {
            settle(name)
            let image = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
            image.name = name
            image.lifetime = .keepAlways
            add(image)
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
        settle("102-duo-open")
        XCTAssertGreaterThan(app.frame.width * app.frame.height, closed.width * closed.height)
        XCTAssertTrue(monthly.isSelected)
        hinge.angle = .pi / 2
        settle("103-duo-fold")
        XCTAssertTrue(monthly.isSelected)
        hinge.angle = 0
        capture("104-duo-return")
        XCTAssertTrue(monthly.isSelected)

        app.launchArguments = demo + ["-startSheet", "payCode"]
        app.launch()
        capture("105-duo-code")
        hinge.angle = .pi
        settle("106-duo-code-open")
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
