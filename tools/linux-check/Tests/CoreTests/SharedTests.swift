import XCTest
@testable import Core

final class SharedTests: XCTestCase {
    private let now = Fixture.date(2026, 12, 22, 9, 20)

    func testSnapshotRoundTripAndChangeDetection() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SharedStore(folder: folder)
        XCTAssertNil(store.load())
        let snapshot = WidgetSnapshot(timetable: SampleData.timetable(now: now), balance: SampleData.balance, balanceReadAt: now)
        XCTAssertTrue(store.save(snapshot))
        XCTAssertFalse(store.save(snapshot))
        XCTAssertEqual(store.load(), snapshot)
        store.clear()
        XCTAssertNil(store.load())
        XCTAssertFalse(SharedStore(folder: nil).save(snapshot))
    }

    func testPicksSameGroupWhateverTheOrder() {
        let groups = ["group.other.app", "group.local.idut.liquid.ABCDE12345", "group.a"]
        XCTAssertEqual(SharedStore.pick(groups).first, "group.local.idut.liquid.ABCDE12345")
        XCTAssertEqual(SharedStore.pick(groups), SharedStore.pick(groups.reversed()))
    }

    func testReadsEntitlementsFromProvisioningProfile() {
        let plist = #"<?xml version="1.0"?><plist version="1.0"><dict><key>Entitlements</key><dict><key>com.apple.security.application-groups</key><array><string>group.x</string></array></dict></dict></plist>"#
        let data = Data([0x30, 0x82, 0xFF, 0x00]) + Data(plist.utf8) + Data([0xA0, 0x01])
        let rights = Provisioning.parse(data)?["Entitlements"] as? [String: Any]
        XCTAssertEqual(rights?["com.apple.security.application-groups"] as? [String], ["group.x"])
        XCTAssertNil(Provisioning.parse(Data("no".utf8)))
    }

    func testMomentsFollowTheDay() {
        let table = SampleData.timetable(now: now)
        let morning = ScheduleMoment(table, at: now)
        XCTAssertEqual(morning.current?.meeting.name, "大学英语")
        XCTAssertEqual(morning.today.count, 4)
        XCTAssertEqual(morning.tomorrow.first?.meeting.name, "工科数学分析")
        let night = ScheduleMoment(table, at: Fixture.date(2026, 12, 22, 21, 0))
        XCTAssertTrue(night.today.isEmpty)
        XCTAssertEqual(night.next?.meeting.name, "工科数学分析")
        let dates = ScheduleMoment.dates(for: table, from: now)
        XCTAssertEqual(dates.first, now)
        XCTAssertEqual(dates, dates.sorted())
        XCTAssertTrue(dates.contains(Fixture.date(2026, 12, 22, 9, 35)))
        XCTAssertTrue(dates.contains(Fixture.date(2026, 12, 23, 0, 0)))
    }

    func testWidgetReadsAgainAfterHalfAnHour() {
        var snapshot = WidgetSnapshot(balance: SampleData.balance, balanceReadAt: now, spending: SampleData.spending(now: now))
        XCTAssertFalse(snapshot.isDue(at: now.addingTimeInterval(20 * 60)))
        XCTAssertTrue(snapshot.isDue(at: now.addingTimeInterval(25 * 60)))
        snapshot.spending = nil
        XCTAssertTrue(snapshot.isDue(at: now))
        let late = Fixture.date(2026, 12, 22, 23, 58)
        let night = WidgetSnapshot(balance: SampleData.balance, balanceReadAt: late, spending: SampleData.spending(now: late))
        XCTAssertFalse(night.isDue(at: late.addingTimeInterval(60)))
        XCTAssertTrue(night.isDue(at: late.addingTimeInterval(150)), "过了零点就该重读当天支出")
    }

    func testOlderCacheDoesNotReplaceWhatWidgetRead() {
        let later = now.addingTimeInterval(3600)
        let cached = WidgetSnapshot(timetable: SampleData.timetable(now: now), balance: CardBalance(amount: "1.00"), balanceReadAt: now, spending: DaySpending(cents: 1, readAt: now))
        let widget = WidgetSnapshot(balance: CardBalance(amount: "2.00"), balanceReadAt: later, spending: DaySpending(cents: 2, readAt: later), autoReadAt: later)
        let merged = cached.keepingNewer(from: widget)
        XCTAssertEqual(merged.balance?.amount, "2.00"); XCTAssertEqual(merged.spending?.cents, 2)
        XCTAssertNotNil(merged.timetable); XCTAssertEqual(merged.autoReadAt, later)
        XCTAssertEqual(widget.keepingNewer(from: cached).balance?.amount, "2.00")
        var demo = cached; demo.isDemo = true
        XCTAssertEqual(demo.keepingNewer(from: widget).balance?.amount, "1.00")
        XCTAssertEqual(cached.keepingNewer(from: demo).balance?.amount, "1.00")
        let old = #"{"isDemo":false,"balance":{"amount":"3.00"}}"#
        XCTAssertEqual(try? JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8)).balance?.amount, "3.00")
    }

    func testWaterButtonFollowsTheDay() {
        func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date { Fixture.date(2026, 12, day, hour, minute) }
        let code = WaterCode(digits: "482913", issuedAt: at(23, 21, 0), expiresAt: at(23, 23, 50))
        let snapshot = WidgetSnapshot(waterCode: code, bathroom: .usual)
        XCTAssertEqual(WaterCodeStatus(nil, at: at(23, 0, 19)), .closed(until: "00:30"))
        XCTAssertFalse(WaterCodeStatus(nil, at: at(23, 0, 19)).canPress)
        XCTAssertEqual(WaterCodeStatus(nil, at: at(23, 0, 30)), .available)
        XCTAssertEqual(WaterCodeStatus(snapshot, at: at(23, 21, 5)).title, "482 913")
        XCTAssertEqual(WaterCodeStatus(snapshot, at: at(23, 23, 50)), .closed(until: "00:30"))
        XCTAssertEqual(WaterCodeStatus(snapshot, at: at(24, 8, 0)), .available, "昨天的码不能留到今天")
        XCTAssertEqual(WaterCodeStatus.changes(snapshot, after: at(23, 21, 5)), [at(23, 23, 50), at(24, 0, 0), at(24, 0, 30), at(24, 23, 50)])
        let failed = WidgetSnapshot(waterFailedAt: at(23, 12, 0))
        XCTAssertEqual(WaterCodeStatus(failed, at: at(23, 12, 5)), .failed)
        XCTAssertEqual(WaterCodeStatus(failed, at: at(23, 12, 10)), .available)
        XCTAssertEqual(WaterCodeStatus.changes(failed, after: at(23, 12, 0)).first, at(23, 12, 10))
    }

    func testWaterCode() {
        let code = WaterCode(digits: "482913", issuedAt: now)
        XCTAssertEqual(code.spaced, "482 913")
        XCTAssertEqual(code.validityText, "今天有效")
        XCTAssertTrue(code.isValid(at: Fixture.date(2026, 12, 22, 23, 59)))
        XCTAssertFalse(code.isValid(at: Fixture.date(2026, 12, 23, 0, 0)))
        XCTAssertEqual(WaterCode(digits: "4829", issuedAt: now).spaced, "4829")
        XCTAssertEqual(WaterCode(digits: "48291357", issuedAt: now).spaced, "48 29 13 57")
        XCTAssertEqual(WaterCode(digits: "48291", issuedAt: now, expiresAt: Fixture.date(2026, 12, 22, 9, 50)).validityText, "9:50 前有效")
    }
}
