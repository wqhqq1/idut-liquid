import Foundation
import XCTest
@testable import Core

/// 电费：查电量、开单、算用量，和余额不足的提醒。
final class PowerTests: XCTestCase {
    private let now = Fixture.date(2026, 12, 23, 15, 0)

    private func hours(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3600) }

    // MARK: 学校的接口

    func testReadsTheMeter() {
        let bare = JSON(text: #"{"comAddress":"000000000001","piplineName":"示例楼","roomName":"312","remaining":"64.80"}"#)!
        XCTAssertEqual(ElectricMeter(bare)?.room, "示例楼 312"); XCTAssertEqual(ElectricMeter(bare)?.left, "64.80"); XCTAssertEqual(ElectricMeter(bare)?.number, "000000000001")
        let full = JSON(text: #"{"comAddress":1,"buildingName":"一楼","floorName":"三层","roomName":"312","remaining":5.5}"#)!
        XCTAssertEqual(ElectricMeter(full)?.room, "一楼 三层 312"); XCTAssertEqual(ElectricMeter(full)?.left, "5.5")
        XCTAssertNil(ElectricMeter(JSON(text: "{}")!))
        let noBuilding = JSON(text: #"{"comAddress":"1","buildingName":"","floorName":"3楼","roomName":"312","remaining":12}"#)!
        XCTAssertNil(ElectricMeter(noBuilding)?.building)
    }

    func testBathRecommendationRequiresOneBuildingInOneArea() {
        let west = BathArea(id: "01", name: "西山公寓")
        let north = BathArea(id: "02", name: "北山公寓")
        let hall = BathHall(name: "西山1舍浴室", section: "男浴", status: "营业中", free: 7, total: 12)
        var board = BathReport(areas: [west, north], area: west, halls: [hall, BathHall(name: "西山11舍浴室")], readAt: now)
        XCTAssertEqual(board.recommendation(for: "西山公寓１号楼", campus: "E002"), hall)
        XCTAssertNil(board.recommendation(for: "312", campus: "E002"))
        XCTAssertNil(board.recommendation(for: "1舍", campus: "E002"))
        XCTAssertNil(board.recommendation(for: "北山1舍", campus: nil))
        board.halls.append(BathHall(name: "西山1舍浴室", section: "女浴"))
        XCTAssertNil(board.recommendation(for: "西山1舍", campus: nil))
        XCTAssertEqual(board.reading(for: BathChoice(area: west, title: hall.title))?.free, 7)
        XCTAssertNil(board.reading(for: BathChoice(area: north, title: hall.title)))
    }

    func testBathroomCountLabelsAndClosedState() {
        func hall(_ labels: [String], status: String = "营业中") -> BathHall {
            BathParser.hall(name: "示例浴室", section: nil, status: status, metrics: labels, detail: labels.joined(separator: " "))
        }
        XCTAssertEqual(hall(["全部位置 18", "空余位置 0"]).available, 0)
        XCTAssertEqual(hall(["18 个全部", "4 个空闲"]).available, 4)
        XCTAssertEqual(hall(["总数 18", "剩余 4"]).total, 18)
        XCTAssertNil(hall(["总数 18", "使用中 10"]).available)
        XCTAssertNil(hall(["总数 18", "剩余 19"]).available)
        XCTAssertNil(hall(["总数 18", "剩余 15"], status: "暂停营业").available)
    }

    func testWaterActivityShowsOccupiedPlacesAndShare() {
        func reading(_ free: Int?, _ total: Int?, closed: Bool = false) -> BathReading {
            BathReading(name: "示例浴室", free: free, total: total, isClosed: closed, readAt: now)
        }
        let partial = reading(8, 20)
        XCTAssertEqual(partial.occupancy?.used, 12)
        XCTAssertEqual(partial.occupancy?.fraction, 0.6)
        XCTAssertEqual(partial.occupancyText, "占用 12/20")
        XCTAssertEqual(partial.summary, "空余 8 位")
        XCTAssertEqual(reading(23, 25).occupancyText, "占用 2/25")
        XCTAssertEqual(reading(23, 25).occupancy?.fraction, 0.08)
        XCTAssertEqual(reading(0, 20).occupancy?.fraction, 1)
        XCTAssertEqual(reading(0, 20).occupancy?.used, 20)
        XCTAssertEqual(reading(20, 20).occupancy?.fraction, 0)
        XCTAssertEqual(reading(20, 20).occupancy?.used, 0)
        XCTAssertEqual(reading(8, nil).occupancyText, "占用数未知")
        XCTAssertNil(reading(8, nil).occupancy)
        XCTAssertNil(reading(nil, 20).occupancy)
        XCTAssertNil(reading(0, 0).occupancy)
        XCTAssertNil(reading(-1, 20).occupancy)
        XCTAssertNil(reading(21, 20).occupancy)
        XCTAssertNil(reading(8, 20, closed: true).occupancy)
    }

    // MARK: 用量

    func testKeepsOnlyUsefulReadings() {
        var list: [PowerReading] = []
        for minute in stride(from: 0.0, through: 180, by: 20) { list = PowerLog.adding(PowerReading(at: now.addingTimeInterval(minute * 60), left: 50 - minute / 60), to: list) }
        XCTAssertEqual(list.first?.left, 50); XCTAssertEqual(list.last?.left ?? 0, 47, accuracy: 0.001)
        XCTAssertLessThanOrEqual(list.count, 6)
        // 充了电的那一刻要留着，旧的和倒着来的不要。
        list = PowerLog.adding(PowerReading(at: hours(3.1), left: 90), to: list)
        list = PowerLog.adding(PowerReading(at: hours(3.2), left: 89.9), to: list)
        XCTAssertEqual(list.suffix(3).map(\.left), [47, 90, 89.9])
        XCTAssertEqual(PowerLog.adding(PowerReading(at: hours(1), left: 1), to: list), list)
        XCTAssertEqual(PowerLog.adding(PowerReading(at: hours(24 * 30), left: 1), to: list).count, 1)
    }

    func testCountsDailyUse() {
        // 昨天中午到今天中午用了 24 度，平均摊到两天里；中间充电那段不算用。
        let use = PowerUse([PowerReading(at: hours(-27), left: 60), PowerReading(at: hours(-3), left: 36), PowerReading(at: hours(-2.5), left: 136), PowerReading(at: now, left: 135)], now: now)
        XCTAssertEqual(use.days.count, 7); XCTAssertNil(use.days[4].used)
        XCTAssertEqual(use.days[5].used ?? 0, 12, accuracy: 0.001); XCTAssertEqual(use.days[6].used ?? 0, 13, accuracy: 0.001)
        XCTAssertEqual(use.perDay ?? 0, 25.0 / 27 * 24, accuracy: 0.001)
        XCTAssertEqual(use.daysLeft(135), 6); XCTAssertEqual(use.daysLeft(0), 0)
        // 才记了几个小时，或者一直没用电，就不猜。
        XCTAssertNil(PowerUse([PowerReading(at: hours(-5), left: 60), PowerReading(at: now, left: 58)], now: now).perDay)
        XCTAssertNil(PowerUse([], now: now).perDay)
        XCTAssertNil(PowerUse([PowerReading(at: hours(-48), left: 60), PowerReading(at: now, left: 60)], now: now).daysLeft(60))
        let sample = PowerUse(SampleData.readings(now: now), now: now)
        XCTAssertEqual(sample.days.map { ($0.used ?? 0).rounded() }, [6, 4, 8, 6, 3, 6, 2])
        XCTAssertEqual(sample.daysLeft(64.8), 12)
    }

    func testKeepsReadingsInAFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = PowerLog(folder: folder)
        log.add(Electricity(left: "20.5", campus: "E002", readAt: now)); log.add(Electricity(left: "看不懂", campus: "E002", readAt: hours(1)))
        XCTAssertEqual(PowerLog(folder: folder).load(), [PowerReading(at: now, left: 20.5)])
        log.clear()
        XCTAssertEqual(log.load(), [])
    }

    // MARK: 余额不足

    private func snapshot(card: String?, fee: String?, power: String?) -> WidgetSnapshot {
        WidgetSnapshot(
            balance: card.map { CardBalance(amount: $0) }, network: fee.map { NetworkFee(amount: $0, campus: "N001", readAt: now) },
            electricity: power.map { Electricity(left: $0, campus: "E002", readAt: now) }
        )
    }

    func testKnowsWhatIsLow() {
        var saved = snapshot(card: "19.99", fee: "3.20", power: "9.9")
        XCTAssertEqual(Bill.allCases.map { saved.isLow($0, at: now) }, [true, true, true])
        saved.limits = LowLimits(card: 10, networkDays: 3, electricity: 5)
        XCTAssertEqual(Bill.allCases.map { saved.isLow($0, at: now) }, [false, false, false])
        XCTAssertEqual(Bill.allCases.map { snapshot(card: nil, fee: nil, power: nil).isLow($0, at: now) }, [nil, nil, nil])
        // 透支时是负数，也算不足。
        XCTAssertEqual(snapshot(card: "20", fee: nil, power: "-1.2").isLow(.electricity, at: now), true)
    }

    func testTellsOncePerShortage() {
        let low = snapshot(card: "12.30", fee: "36.50", power: "8.2"), use = PowerUse(SampleData.readings(now: now), now: now)
        let first = LowNotice.review(low, told: [], use: use, now: now)
        XCTAssertEqual(first.send.map(\.bill), [.card, .electricity]); XCTAssertEqual(first.recovered, [.network])
        XCTAssertEqual(first.send.last?.body, "剩余 8.2 度，约可用 1 天，轻点充值")
        XCTAssertEqual(LowNotice.review(low, told: [.card, .electricity], use: use, now: now).send, [])
        // 没读到的保持原样，不当成充过了。
        XCTAssertEqual(LowNotice.review(snapshot(card: nil, fee: nil, power: "60"), told: [.card, .electricity], use: use, now: now).recovered, [.electricity])
        XCTAssertNil(LowNotice.postpones(at: now)); XCTAssertNil(LowNotice.postpones(at: Fixture.date(2026, 12, 23, 8, 0)))
        XCTAssertEqual(LowNotice.postpones(at: Fixture.date(2026, 12, 23, 23, 10)), Fixture.date(2026, 12, 24, 8, 0))
        XCTAssertEqual(LowNotice.postpones(at: Fixture.date(2026, 12, 23, 6, 5)), Fixture.date(2026, 12, 23, 8, 0))
    }

    func testAddsNewHomeCardOnce() {
        XCTAssertEqual(HomeCard.adding(.electricity, after: .network, to: [.today, .network, .sports]), [.today, .network, .electricity, .sports])
        XCTAssertEqual(HomeCard.adding(.electricity, after: .network, to: [.today]), [.today, .electricity])
        XCTAssertEqual(HomeCard.adding(.electricity, after: .network, to: [.electricity, .today]), [.electricity, .today])
    }
}
