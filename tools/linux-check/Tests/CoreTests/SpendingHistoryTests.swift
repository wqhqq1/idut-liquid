import Foundation
import XCTest
@testable import Core

final class SpendingHistoryTests: XCTestCase {
    private let now = Fixture.date(2028, 3, 2, 12, 0)

    func testOnlyExpensesAndNoDuplicates() {
        let start = Fixture.date(2028, 3, 1, 0, 0)
        let trades = [-1234, 10000, -1, 0].map { CardTrade(merchant: "食堂", cents: $0, date: now) }
        var history = SpendingHistory()
        for _ in 0..<2 { history.record(trades, in: TradeRange(from: start, to: now)) }
        let days = history.series(at: now, monthly: false)
        XCTAssertNil(days[11].used)
        XCTAssertEqual(days[12].used, 0)
        XCTAssertEqual(days[13].used, 12.35)
        XCTAssertEqual(history.series(at: now, monthly: true).last?.used, 12.35)
        history.record([], in: TradeRange(from: now, to: now))
        XCTAssertEqual(history.series(at: now, monthly: true).last?.used, 0)
    }

    func testMissingDaysAndLeapMonth() {
        var history = SpendingHistory()
        let ranges = history.missing(at: now)
        XCTAssertEqual(ranges.map(\.dayCount), [2, 29, 31, 31, 30, 31, 30, 31, 31, 30, 31, 30])
        XCTAssertEqual(ranges.last?.start, Fixture.date(2027, 4, 1, 0, 0))
        let leap = Fixture.date(2028, 2, 29, 23, 59)
        let list = [CardTrade(merchant: "超市", cents: -515, date: leap)]
        history.record(list, in: TradeRange(from: leap, to: now))
        XCTAssertNil(history.series(at: now, monthly: true).dropLast().last?.used)
        XCTAssertEqual(history.missing(at: now).first?.dayCount, 28)
        for piece in history.missing(at: now) { history.record([], in: piece) }
        XCTAssertEqual(history.series(at: now, monthly: true).compactMap(\.used), Array(repeating: 0, count: 10) + [5.15, 0])
        XCTAssertTrue(history.missing(at: now).isEmpty)
        let tomorrow = now + 86400
        XCTAssertNil(history.series(at: tomorrow, monthly: false).last?.used)
        XCTAssertNil(history.series(at: tomorrow, monthly: true).last?.used)
    }

    func testExistingSixMonthsOnlyNeedOlderHalf() {
        var history = SpendingHistory()
        let october = Fixture.date(2027, 10, 1, 0, 0)
        let trade = CardTrade(merchant: "食堂", cents: -1250, date: october)
        history.record([trade], in: TradeRange(from: october, to: now))
        let missing = history.missing(at: now)
        XCTAssertEqual(missing.map(\.start), (4...9).reversed().map { Fixture.date(2027, $0, 1, 0, 0) })
        let months = history.series(at: now, monthly: true, count: 7)
        XCTAssertEqual(months.count, 12)
        XCTAssertTrue(months.prefix(6).allSatisfy { $0.used == nil })
        XCTAssertEqual(months.suffix(6).compactMap(\.used), [12.5, 0, 0, 0, 0, 0])
    }

    func testMonthEndAndYearRollover() {
        let december = Fixture.date(2028, 12, 31, 23, 59)
        let history = SpendingHistory.demo(at: december)
        let months = history.series(at: december, monthly: true)
        XCTAssertEqual(months.map(\.date), (1...12).map { Fixture.date(2028, $0, 1, 0, 0) })
        XCTAssertTrue(months.allSatisfy { $0.used != nil })
        let january = Fixture.date(2029, 1, 1, 0, 0)
        let next = history.series(at: january, monthly: true)
        XCTAssertEqual(Array(next.dropLast()), Array(months.dropFirst()))
        XCTAssertEqual(next.last?.date, january)
        XCTAssertNil(next.last?.used)
        XCTAssertEqual(history.missing(at: january), [TradeRange(from: january, to: january)])
    }

    func testHomeChartCanMoveAndStayHidden() {
        XCTAssertEqual(HomeCard.parse(nil).first, .trends)
        let cards = HomeCard.parse(["today", "trends", "trends", "balance", "exams"])
        XCTAssertEqual(HomeCard.rows(cards), [[.today], [.trends], [.balance, .exams]])
        XCTAssertEqual(HomeCard.columns(cards), [[[.today]], [[.trends], [.balance, .exams]]])
        XCTAssertEqual(HomeCard.parse(["balance"]), [.balance])
    }

    func testDemoAndCurrentMonthAgree() {
        let history = SpendingHistory.demo(at: now)
        XCTAssertTrue(history.missing(at: now).isEmpty)
        XCTAssertEqual(history.series(at: now, monthly: true).last?.used, Double(DemoData.trades(now: now).spentThisMonth(now: now)) / 100)
        XCTAssertEqual(history.series(at: now, monthly: false, count: 7).count, 7)
    }
}
