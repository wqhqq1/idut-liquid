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

    func testWaterNoticeGoesAwayByItself() throws {
        let notice = WaterNotice(text: "00:30 开放", at: now)
        XCTAssertNil(notice.text(at: now.addingTimeInterval(-1)))
        XCTAssertEqual(notice.text(at: now), "00:30 开放")
        XCTAssertEqual(notice.text(at: now.addingTimeInterval(59)), "00:30 开放")
        XCTAssertNil(notice.text(at: notice.endsAt))
        // 上一版的文件里还留着用水码，读进来再写出去就没有了。
        let old = #"{"isDemo":false,"waterCode":{"digits":"482913","issuedAt":0,"expiresAt":1}}"#
        let snapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8))
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self).contains("482913"))
    }

    func testReadsEntitlementsFromTheSignature() {
        func blob(_ value: String) -> Data {
            let plist = Data("<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>com.apple.developer.default-data-protection</key><string>\(value)</string></dict></plist>".utf8)
            return Data([0xFA, 0xDE, 0x71, 0x71, 0, 0, 0, UInt8(plist.count % 256)]) + plist
        }
        let code = Data((0..<4096).map { UInt8($0 % 251) })
        let signed = Provisioning.signed(in: code + blob("NSFileProtectionNone") + code + blob("NSFileProtectionComplete") + code)
        XCTAssertEqual(signed?["com.apple.developer.default-data-protection"] as? String, "NSFileProtectionComplete")
        XCTAssertNil(Provisioning.signed(in: code))
    }

    func testLockBalanceHidesAgain() {
        var snapshot = WidgetSnapshot(balance: CardBalance(amount: "1.00"))
        XCTAssertFalse(snapshot.showsLockBalance(at: now))
        snapshot.lockBalanceShownUntil = now.addingTimeInterval(30)
        XCTAssertTrue(snapshot.showsLockBalance(at: now))
        XCTAssertTrue(snapshot.showsLockBalance(at: now.addingTimeInterval(29)))
        XCTAssertFalse(snapshot.showsLockBalance(at: now.addingTimeInterval(30)))
        XCTAssertFalse(snapshot.showsLockBalance(at: now.addingTimeInterval(-3600)), "时间往回调也不能一直露着")
        XCTAssertEqual(WidgetSnapshot().keepingNewer(from: snapshot).lockBalanceShownUntil, snapshot.lockBalanceShownUntil)
        snapshot.alwaysShowsLockBalance = true
        XCTAssertTrue(snapshot.showsLockBalance(at: now.addingTimeInterval(3600)))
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
