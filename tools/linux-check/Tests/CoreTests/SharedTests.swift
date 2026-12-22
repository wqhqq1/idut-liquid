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
