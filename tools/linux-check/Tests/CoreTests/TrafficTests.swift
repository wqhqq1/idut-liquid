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

    func testDelayedResetRecomputesDailyAverageAndFees() throws {
        let old = [reading(-24, 103.28), reading(0, 107.28)]
        let stale = [reading(12.1, 107.28), reading(13, 107.29)]
        let today = [reading(18, 0), reading(23, 0.2)]
        for count in [7, 14] {
            let use = TrafficUse(old + stale + today, now: noon + 23 * 3600, count: count)
            XCTAssertEqual(try XCTUnwrap(use.days.last?.used), 0.2, accuracy: 0.00001)
            XCTAssertEqual(try XCTUnwrap(use.days[count - 2].used), 2, accuracy: 0.00001)
            XCTAssertEqual(try XCTUnwrap(use.perDay), 4.2 * 24 / 35, accuracy: 0.00001)
            XCTAssertEqual(use.fees.last?.used, 20.0 / 31)
        }
        let pending = TrafficUse(old + [stale[0]], now: stale[0].at)
        XCTAssertNil(pending.days.last?.used)
    }

    func testResetWithoutZeroReadingAndLateStaleSpike() throws {
        let latest = reading(23, 0.2)
        let delayed = [reading(10, 161), reading(12.2, 161.5), reading(13, 162), latest]
        for data in [delayed, Array(delayed.dropFirst()), [reading(13, 0.1), reading(14, 168), latest]] {
            let use = TrafficUse(data, now: latest.at)
            XCTAssertEqual(try XCTUnwrap(use.days.last?.used), 0.2, accuracy: 0.00001)
            XCTAssertEqual(use.fees.last?.used, 20.0 / 31)
        }
    }

    func testCachedReadingsBeforeDelayedResetRepairThemselves() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = TrafficLog(folder: folder)
        for reading in [reading(11, 107.2), reading(13, 107.28), reading(22, 0.2)] {
            log.add(NetworkUsage(used: reading.used * 1024, readAt: reading.at))
        }
        let use = TrafficUse(TrafficLog(folder: folder).load(), now: noon + 86400)
        XCTAssertEqual(use.days.last?.used, 0.2)
        XCTAssertEqual(log.load().count, 3)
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
