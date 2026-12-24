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

    func testWidgetReadsAgainAfterTwentyMinutes() {
        var snapshot = WidgetSnapshot(balance: SampleData.balance, balanceReadAt: now, spending: SampleData.spending(now: now))
        XCTAssertFalse(snapshot.isDue(at: now.addingTimeInterval(18 * 60)))
        XCTAssertTrue(snapshot.isDue(at: now.addingTimeInterval(19 * 60)))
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
        let widget = WidgetSnapshot(balance: CardBalance(amount: "2.00"), balanceReadAt: later, spending: DaySpending(cents: 2, readAt: later))
        let merged = cached.keepingNewer(from: widget)
        XCTAssertEqual(merged.balance?.amount, "2.00"); XCTAssertEqual(merged.spending?.cents, 2)
        XCTAssertNotNil(merged.timetable)
        XCTAssertEqual(widget.keepingNewer(from: cached).balance?.amount, "2.00")
        var demo = cached; demo.isDemo = true
        XCTAssertEqual(demo.keepingNewer(from: widget).balance?.amount, "1.00")
        XCTAssertEqual(cached.keepingNewer(from: demo).balance?.amount, "1.00")
        let old = #"{"isDemo":false,"balance":{"amount":"3.00"}}"#
        XCTAssertEqual(try? JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8)).balance?.amount, "3.00")
    }

    /// 应用触发的、点出来的、没到点的都不算自动更新。
    func testOnlyScheduledReloadsCountAsAutomatic() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = ReloadLog(folder: folder)
        func visit(_ minutes: Double, _ widget: String = "home.medium") -> Bool {
            let time = now.addingTimeInterval(minutes * 60)
            return log.begin(.balance, widget: widget, at: time, next: time.addingTimeInterval(600))
        }
        XCTAssertFalse(log.isPlaced(.balance))
        XCTAssertFalse(visit(0), "刚放上去的第一次")
        XCTAssertTrue(log.isPlaced(.balance)); XCTAssertFalse(log.isPlaced(.sports))
        XCTAssertTrue(visit(10), "到点了")
        XCTAssertTrue(visit(47), "系统晚来也算")
        XCTAssertFalse(visit(50), "还没到点")
        log.askedByPerson(at: now.addingTimeInterval(75 * 60))
        XCTAssertFalse(visit(75.1), "过了点，但是应用叫的")
        XCTAssertFalse(visit(75.2, "lock.rect"))
        XCTAssertTrue(visit(86), "应用那次已经用掉了，下一次到点还是自动")
        XCTAssertTrue(visit(86, "lock.rect"))
        // 应用叫了但系统一直没理，隔得够久就不再算在应用头上。
        log.askedByPerson(at: now.addingTimeInterval(90 * 60))
        XCTAssertFalse(visit(100)); log.askedByPerson(at: now.addingTimeInterval(101 * 60))
        XCTAssertTrue(visit(117))
        // 每次来都记着，不管算不算自动。
        let visits = log.visits(.balance)
        XCTAssertEqual(visits.map(\.widget), ["home.medium", "lock.rect"])
        XCTAssertEqual(visits[0].visit.recent?.map(\.isAutomatic), [true, false, true, false, false, true, true, false])
        XCTAssertEqual(visits[0].visit.next, now.addingTimeInterval(127 * 60)); XCTAssertTrue(log.visits(.sports).isEmpty)
        // 上一版留下的文件没有这一项，也要读得出。
        XCTAssertNotNil(try? JSONDecoder().decode(ReloadLog.Visit.self, from: Data(#"{"at":1,"next":2}"#.utf8)))
    }

    func testReloadRecordKeepsNewestAndCountsToday() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = ReloadLog(folder: folder), night = Fixture.date(2026, 12, 22, 23, 50)
        XCTAssertEqual(log.record(.sports), .init())
        log.add(.sports, at: night, problem: "没读到")
        XCTAssertEqual(log.record(.sports).problem, "没读到")
        log.add(.sports, at: night.addingTimeInterval(1200), problem: nil)
        log.add(.sports, at: night.addingTimeInterval(2400), problem: nil)
        let record = log.record(.sports)
        XCTAssertEqual(record.times.first, night.addingTimeInterval(2400)); XCTAssertNil(record.problem)
        XCTAssertEqual(record.count(on: night.addingTimeInterval(3000)), 2); XCTAssertEqual(record.count(on: night), 1)
        for index in 0..<120 { log.add(.balance, at: now.addingTimeInterval(Double(index)), problem: nil) }
        XCTAssertEqual(log.record(.balance).times.count, ReloadLog.capacity)
        log.clear()
        XCTAssertEqual(log.record(.balance), .init()); XCTAssertEqual(log.record(.sports), .init())
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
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

    /// 用水码在岛上时按钮变成关闭，码失效了自己变回来。小组件自己存余额时不能把它弄丢。
    func testWaterButtonFollowsTheIsland() throws {
        var snapshot = WidgetSnapshot()
        XCTAssertFalse(snapshot.showsWater(at: now))
        snapshot.waterShownUntil = now + 60
        XCTAssertTrue(snapshot.showsWater(at: now)); XCTAssertFalse(snapshot.showsWater(at: now + 60))
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot)), snapshot)
        // 在不在岛上由应用说了算，存着的旧的不算。
        XCTAssertNil(WidgetSnapshot().keepingNewer(from: snapshot).waterShownUntil)
    }

    /// 码失效或者满八小时，哪个早就到哪个。在岛上时隔一会儿看一眼，消失以后再看一次。
    func testWaterLeavesTheIslandAfterEightHours() {
        let night = now + 14 * 3600
        XCTAssertEqual(WaterShow.end(expiresAt: night, since: now), now + 8 * 3600)
        XCTAssertEqual(WaterShow.end(expiresAt: now + 3600, since: now), now + 3600)
        XCTAssertEqual(WaterShow.end(expiresAt: night, since: nil), night)
        XCTAssertEqual(WaterShow.checks(since: now, until: now + 3600), [now + 300, now + 600, now + 1200, now + 2400, now + 3602])
        XCTAssertEqual(WaterShow.checks(since: now, until: now + 8 * 3600).count, 8)
        XCTAssertEqual(WaterShow.checks(since: nil, until: night), [night + 2])
    }

    /// 用水码一变，小组件先换按钮不等联网。应用靠记下的样子看哪个还没跟上。
    func testWidgetsCatchUpWithTheWaterCode() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = ReloadLog(folder: folder), name = ReloadLog.waterName("card", "medium")
        XCTAssertFalse(log.isForWater(at: now)); XCTAssertTrue(log.hasDrawn(nil, on: name, at: now), "没画过就是没在岛上的样子")
        log.askedForWater(at: now)
        XCTAssertTrue(log.isForWater(at: now + 59)); XCTAssertFalse(log.isForWater(at: now + 61))
        XCTAssertFalse(log.hasDrawn(night, on: name, at: now))
        log.drew(night, on: name)
        XCTAssertTrue(log.hasDrawn(night, on: name, at: now)); XCTAssertFalse(log.hasDrawn(nil, on: name, at: now)); XCTAssertTrue(log.hasDrawn(nil, on: "别的", at: now))
        XCTAssertTrue(log.hasDrawn(nil, on: name, at: night), "失效的那一刻小组件自己换好了")
        log.drew(nil, on: name)
        XCTAssertTrue(log.hasDrawn(nil, on: name, at: now)); XCTAssertFalse(log.isPlaced(.balance))
    }

    private var night: Date { Fixture.date(2026, 12, 22, 23, 50) }

    /// 先画了按钮的那次没联网，按上次读的时间接着来，不多等，也不会马上又来。
    func testQuickDrawKeepsTheUsualRhythm() {
        let noon = Fixture.date(2026, 12, 22, 12, 0), late = Fixture.date(2026, 12, 22, 23, 50)
        XCTAssertEqual(WidgetSnapshot.nextRefresh(after: noon, readAt: noon - 8 * 60), noon + 12 * 60)
        XCTAssertEqual(WidgetSnapshot.nextRefresh(after: noon, readAt: noon - 40 * 60), noon + 5 * 60)
        XCTAssertEqual(WidgetSnapshot.nextRefresh(after: noon, readAt: nil), noon + 5 * 60)
        XCTAssertEqual(WidgetSnapshot.nextRefresh(after: noon, readAt: noon), noon + 20 * 60)
        XCTAssertEqual(WidgetSnapshot.nextRefresh(after: late, readAt: late - 5 * 60), Fixture.date(2026, 12, 23, 6, 0))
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

    func testOnlyTheTapBalanceIsCovered() {
        var snapshot = WidgetSnapshot(balance: CardBalance(amount: "1.00"))
        XCTAssertTrue(BalancePlace.lock.covers(snapshot, at: now))
        XCTAssertFalse(BalancePlace.home.covers(snapshot, at: now))
        XCTAssertFalse(BalancePlace.protected.covers(snapshot, at: now), "带数据保护的那个全交给系统，自己不盖")
        snapshot.lockBalanceShownUntil = now + 30
        XCTAssertFalse(BalancePlace.lock.covers(snapshot, at: now)); XCTAssertTrue(BalancePlace.lock.covers(snapshot, at: now + 30))
        XCTAssertFalse(BalancePlace.lock.covers(WidgetSnapshot(), at: now), "还没读到余额时照实说")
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
