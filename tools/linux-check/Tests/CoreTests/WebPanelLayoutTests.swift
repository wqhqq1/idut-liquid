import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import Core

final class WebPanelLayoutTests: XCTestCase {
    func testPhoneAndMinimumSplit() {
        let phone = layout(466)
        XCTAssertEqual(phone.mode, .single)
        XCTAssertEqual(phone.web, phone.primary)
        XCTAssertEqual(layout(651, height: 600).mode, .single)
        let split = layout(652, height: 600)
        XCTAssertEqual(split.mode, .adjustable)
        XCTAssertEqual(split.primary.width, 320)
        XCTAssertEqual(split.web.width, 320)
    }

    func testWidthClampsAndRecovers() {
        XCTAssertEqual(layout(1024).web.width, 390)
        XCTAssertEqual(layout(1024, width: -100).web.width, 320)
        XCTAssertEqual(layout(1024, width: 1200).primary.width, 320)
        for window in stride(from: 652, through: 1600, by: 7) {
            let split = layout(CGFloat(window), height: 600, width: 523)
            XCTAssertEqual(split.primary.maxX, split.divider.minX)
            XCTAssertEqual(split.web.minX, split.divider.maxX)
            XCTAssertEqual(split.web.maxX, CGFloat(window))
            XCTAssertGreaterThanOrEqual(split.primary.width, 320)
            XCTAssertGreaterThanOrEqual(split.web.width, 320)
        }
        XCTAssertEqual(layout(1024, width: 523).web.width, 523)
    }

    func testOffCenterBookAndDesk() {
        let fold = CGRect(x: 410, y: -30, width: 34, height: 669)
        let book = layout(818, fold: fold, width: 500)
        XCTAssertEqual(book.mode, .book)
        XCTAssertEqual(book.primary.maxX, fold.minX)
        XCTAssertEqual(book.web.minX, fold.maxX)
        XCTAssertEqual(book.web.width, 374)
        let desk = layout(626, fold: CGRect(x: 0, y: 375, width: 626, height: 58))
        XCTAssertEqual(desk.mode, .desk)
        XCTAssertEqual(desk.primary.maxY, 375)
        XCTAssertEqual(desk.web.minY, 433)
        XCTAssertEqual(desk.web.maxY, 669)
        XCTAssertEqual(layout(818, width: 450).web.width, 450)
    }

    func testFoldOutsideWindowIsIgnored() {
        for fold in [CGRect(x: -42, y: 0, width: 20, height: 669),
                     CGRect(x: 420, y: 700, width: 30, height: 600), .zero] {
            XCTAssertEqual(layout(951, fold: fold).mode, .adjustable)
        }
    }

    func testPortraitDuoAndPadSplitWithoutHinge() {
        for size in [CGSize(width: 669, height: 835), CGSize(width: 626, height: 800),
                     CGSize(width: 820, height: 1180), CGSize(width: 1024, height: 1366)] {
            let split = WebPanelLayout(size: size, fold: nil, preferredWidth: 390)
            XCTAssertEqual(split.mode, .stacked)
            XCTAssertTrue(split.canResize)
            XCTAssertTrue(split.isVertical)
            XCTAssertEqual(split.web.width, size.width)
            XCTAssertEqual(split.primary.height, split.web.height)
            XCTAssertEqual(split.divider.midY, size.height / 2)
            XCTAssertEqual(split.primary.maxY, split.divider.minY)
            XCTAssertEqual(split.web.minY, split.divider.maxY)
            XCTAssertEqual(split.web.maxY, size.height)
        }
        XCTAssertEqual(layout(466, height: 678).mode, .single)
        XCTAssertEqual(layout(867, height: 635).mode, .adjustable)
    }

    func testHeightDragAndFoldRoundTrip() {
        let size = CGSize(width: 669, height: 912)
        let moved = WebPanelLayout(size: size, fold: nil, preferredWidth: 410,
                                   drag: CGSize(width: -100, height: 90))
        XCTAssertEqual(moved.web.height, 360)
        let ratio = moved.web.height / (size.height - moved.divider.height)
        let fold = CGRect(x: 0, y: 398, width: 669, height: 40)
        let desk = WebPanelLayout(size: size, fold: fold, preferredWidth: 410, heightFraction: ratio)
        XCTAssertFalse(desk.canResize)
        XCTAssertEqual(desk.divider, fold)
        XCTAssertEqual(desk.web.minY, 438)
        let landscape = WebPanelLayout(size: CGSize(width: 912, height: 669), fold: nil,
                                       preferredWidth: 410, heightFraction: ratio)
        XCTAssertEqual(landscape.web.width, 410)
        let back = WebPanelLayout(size: size, fold: nil, preferredWidth: 410, heightFraction: ratio)
        XCTAssertEqual(back.web, moved.web)
        for amount: CGFloat in [-10000, 10000] {
            let limit = WebPanelLayout(size: size, fold: nil, preferredWidth: 390,
                                       drag: CGSize(width: 0, height: amount))
            XCTAssertEqual(min(limit.primary.height, limit.web.height), 280)
            XCTAssertEqual(limit.web.maxY, size.height)
        }
    }

    private func layout(_ span: CGFloat, height: CGFloat = 669, fold: CGRect? = nil,
                        width: CGFloat = WebPanelLayout.defaultWidth) -> WebPanelLayout {
        WebPanelLayout(size: CGSize(width: span, height: height), fold: fold, preferredWidth: width)
    }
}
