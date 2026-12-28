import XCTest
@testable import Core

final class HomeLayoutTests: XCTestCase {
    private let cards = HomeCard.allCases

    func testResizingKeepsRowsAndDoesNotSplitTheSmallCards() {
        for width: CGFloat in [358, 650, 790, 1068, 358] {
            let columns = HomeColumn.arrange(cards, width: width, accessibility: false, fold: nil)
            XCTAssertEqual(columns.count, width < 660 ? 1 : 2)
            XCTAssertEqual(Set(columns.flatMap(\.rows).flatMap { $0 }), Set(cards))
            XCTAssertTrue(columns.flatMap(\.rows).contains([.balance, .exams]))
            XCTAssertEqual(columns.last!.x + columns.last!.width, width)
        }
        XCTAssertEqual(HomeColumn.arrange(cards, width: 840, accessibility: true, fold: nil).count, 1)
        XCTAssertTrue(HomeColumn.arrange([], width: 740, accessibility: false, fold: nil).isEmpty)
    }

    func testAsymmetricFoldLeavesControlsClear() {
        let fold = CGRect(x: 409, y: 0, width: 32, height: 550)
        let pair = HomeColumn.arrange(cards, width: 800, accessibility: false, fold: fold)
        XCTAssertEqual(pair.map(\.width), [409, 359])
        XCTAssertEqual(pair.last?.x, fold.maxX)
        XCTAssertEqual(pair.first?.rows, [[.today]])
        let single = HomeColumn.arrange([.trends], width: 800, accessibility: false, fold: fold)
        XCTAssertEqual(single.map(\.width), [409])
        let narrow = HomeColumn.arrange(cards, width: 700, accessibility: false, fold: fold)
        XCTAssertEqual(narrow.count, 1)
        XCTAssertEqual(narrow[0].rows, HomeCard.rows(cards))
    }
}
