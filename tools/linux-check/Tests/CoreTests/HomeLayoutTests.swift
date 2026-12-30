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
        XCTAssertEqual(pair.first?.rows, [[.today], [.sports], [.services]])
        XCTAssertEqual(pair.last?.rows.first, [.trends])
        let single = HomeColumn.arrange([.trends], width: 800, accessibility: false, fold: fold)
        XCTAssertEqual(single.map(\.width), [409])
        let narrow = HomeColumn.arrange(cards, width: 700, accessibility: false, fold: fold)
        XCTAssertEqual(narrow.count, 1)
        XCTAssertEqual(narrow[0].rows, HomeCard.rows(cards))
    }
}

extension HomeLayoutTests {
    func testDetailPanelsHandleSplitViewAndBothFoldDirections() {
        let narrow = PanelLayout(width: 416, fold: nil, accessibility: false)
        XCTAssertFalse(narrow.sideBySide)
        XCTAssertEqual(narrow.leading, 384)
        let tablet = PanelLayout(width: 1024, fold: nil, accessibility: false)
        XCTAssertTrue(tablet.sideBySide)
        XCTAssertEqual(tablet.leading, 480)
        XCTAssertFalse(PanelLayout(width: 1024, fold: nil, accessibility: true).sideBySide)

        let book = PanelLayout(width: 818, fold: CGRect(x: 410, y: 0, width: 34, height: 608), accessibility: false)
        XCTAssertTrue(book.sideBySide)
        XCTAssertEqual(book.leading + 16, 410)
        XCTAssertEqual(818 - 16 - book.trailing, 444)
        let desk = PanelLayout(width: 626, fold: CGRect(x: 0, y: 375, width: 626, height: 58), accessibility: false)
        XCTAssertFalse(desk.sideBySide)
        XCTAssertEqual(desk.topHeight, 359)
        XCTAssertEqual(desk.gap, 58)
    }

    func testFoldDividesDaysWithoutSplittingCourses() {
        let fold = CGRect(x: 359, y: 0, width: 42, height: 0)
        for count in [5, 7] {
            let days = DayColumns(width: 739, days: count, fold: fold)
            let columns = (1...count).map(days.range)
            XCTAssertEqual(columns.first?.minX, 0)
            XCTAssertEqual(columns.last!.maxX, 739, accuracy: 0.001)
            for column in columns {
                XCTAssertTrue(column.maxX <= fold.minX || column.minX >= fold.maxX)
            }
            XCTAssertEqual(columns.reduce(0) { $0 + $1.width }, 697, accuracy: 0.001)
        }
        XCTAssertEqual(DayColumns(width: 350, days: 7, fold: nil).range(5).minX, 200)
    }
}

extension HomeLayoutTests {
    func testWeekColumnsResizeFromLandscapeToPortraitAndBack() {
        for days in [5, 7] {
            for width: CGFloat in [867, 669, 382, 1024, 465, 867] {
                let grid = DayColumns(timetableWidth: width, days: days, fold: nil)
                XCTAssertEqual(grid.range(1).minX, 0)
                XCTAssertEqual(GridMetrics.rail + grid.range(days).maxX + DayColumns.trailingMargin,
                               width, accuracy: 0.001)
                for day in 1...days {
                    XCTAssertEqual(grid.range(day).width, (width - 50) / CGFloat(days), accuracy: 0.001)
                }
            }
        }
    }

    func testWeekFoldUsesTimeRailOrigin() {
        let fold = CGRect(x: 455, y: 0, width: 40, height: 669)
        let grid = DayColumns(timetableWidth: 867, days: 7, fold: fold)
        for day in 1...7 {
            let cell = grid.range(day).offsetBy(dx: GridMetrics.rail, dy: 0)
            XCTAssertTrue(cell.maxX <= fold.minX || cell.minX >= fold.maxX)
        }
        let sideways = CGRect(x: 0, y: 440, width: 669, height: 40)
        XCTAssertNil(DayColumns(timetableWidth: 669, days: 7, fold: sideways).fold)
        XCTAssertEqual(DayColumns(timetableWidth: 0, days: 7, fold: nil).width, 0)
    }
}
