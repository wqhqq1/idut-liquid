import Foundation
import XCTest
@testable import Core

final class TrafficTests: XCTestCase {
    private let noon = Fixture.date(2026, 12, 31, 12, 0)

    private func reading(_ hours: Double, _ gb: Double) -> TrafficReading {
        TrafficReading(at: noon + hours * 3600, used: gb, quota: 150)
    }

    func testSplitsAtMidnightAndChargesOnlyAfterCrossingQuota() {
        let use = TrafficUse([reading(-24, 147), reading(0, 151)], now: noon)
        XCTAssertEqual(use.days.count, 14)
        XCTAssertNil(use.days[11].used)
        XCTAssertNil(use.fees[11].used)
        XCTAssertEqual(use.days.suffix(2).compactMap(\.used), [2, 2])
        XCTAssertEqual(use.perDay, 4)
        XCTAssertEqual(use.fees[12].used, 20.0 / 31)
        XCTAssertEqual(use.fees[13].used, 20.0 / 31 + 1)
    }

    func testMonthResetAndMissingReadings() {
        let use = TrafficUse([reading(0, 155), reading(24, 3)], now: noon + 86400)
        XCTAssertNil(use.days[12].used)
        XCTAssertEqual(use.days[13].used, 3)
        XCTAssertEqual(use.fees[13].used, 20.0 / 31)
        XCTAssertNil(use.perDay)
        XCTAssertNil(TrafficUse([reading(0, 50)], now: noon).days.last?.used)
        XCTAssertNil(TrafficUse([reading(-2, 9), reading(0, 8)], now: noon).days.last?.used)
        XCTAssertEqual(TrafficUse([reading(-2, 9), reading(0, 9)], now: noon).days.last?.used, 0)
    }

    func testProbeSnapsAcrossGapsAndStopsAtEdges() {
        let days = DailyUse(now: noon, count: 14).days
        // 每柱 12 点，间距 6 点。
        func select(_ x: CGFloat) -> Date? {
            DailyUse.selection(in: days, x: x, width: 246, spacing: 6)
        }
        XCTAssertEqual(select(-30), days[0].date)
        XCTAssertEqual(select(14.9), days[0].date)
        XCTAssertEqual(select(15), days[1].date)
        for index in days.indices {
            XCTAssertEqual(select(CGFloat(index * 18 + 6)), days[index].date)
        }
        XCTAssertEqual(select(280), days[13].date)
        XCTAssertNil(DailyUse.selection(in: [], x: 0, width: 0, spacing: 6))
    }

    func testDemoMatchesMonthlyTotalAcrossReset() {
        let now = Fixture.date(2027, 1, 3, 10, 0)
        let use = TrafficUse(SampleData.traffic(now: now), now: now)
        XCTAssertEqual(use.days.suffix(3).compactMap(\.used).reduce(0, +), SampleData.usage(now: now).usedGB, accuracy: 0.001)
    }

    func testSharedHistory() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = TrafficLog(folder: folder)
        log.add(NetworkUsage(used: 0, readAt: noon - 16 * 86400))
        log.add(NetworkUsage(used: 2048, readAt: noon))
        log.add(NetworkUsage(used: 1024, readAt: noon - 60))
        XCTAssertEqual(TrafficLog(folder: folder).load(), [reading(0, 2)])
        log.clear()
        XCTAssertTrue(log.load().isEmpty)
    }
}
