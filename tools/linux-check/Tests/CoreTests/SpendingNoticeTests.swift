import Foundation
import XCTest
@testable import Core

final class SpendingNoticeTests: XCTestCase {
    private let start = Fixture.date(2026, 12, 31, 23, 55)
    private let account = "student-for-test"
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var ledger: SpendingNoticeLog { SpendingNoticeLog(folder: folder) }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        ledger.configure(account: account, now: start)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func trade(_ seconds: Double, cents: Int = -580, shop: String = "一食堂") -> CardTrade {
        CardTrade(merchant: shop, cents: cents, date: start + seconds)
    }

    private func log(_ trades: [CardTrade], _ seconds: Double) -> TradeLog {
        TradeLog(trades: trades, since: TradeLog.start(before: start + seconds), until: start + seconds)
    }

    func testOneNoticePerExpenseAcrossMidnightAndNoPastOrIncomingTransactions() throws {
        let dinner = trade(12), snack = trade(620, cents: -7, shop: "校园超市")
        let history = log([snack, trade(25, cents: 0), trade(30, cents: 2000), dinner, trade(-600), trade(1300)], 1200)
        let notices = ledger.claim(history, account: account, allowed: true)
        XCTAssertEqual(notices.map(\.trade), [dinner, snack])
        XCTAssertEqual(notices.map(\.title), ["玉兰卡消费 ¥5.80", "玉兰卡消费 ¥0.07"])
        XCTAssertEqual(notices.map(\.body), ["12月31日 23:55:12 · 一食堂", "1月1日 00:05:20 · 校园超市"])
        XCTAssertTrue(notices.allSatisfy { $0.id.hasPrefix(SpendingNotice.prefix) })
        XCTAssertEqual(Set(notices.map(\.id)).count, 2)
        XCTAssertEqual(ledger.claim(log(history.trades, 1400), account: account, allowed: true).map(\.trade), [trade(1300)])
    }

    func testRelaunchAndWidgetDoNotRepeatSameSecondPurchases() {
        let one = trade(1), other = trade(1, shop: "超市")
        let first = ledger.claim(log([one, other], 120), account: account, allowed: true)
        XCTAssertEqual(first.count, 2)
        ledger.configure(account: account, now: start + 130)
        var uploaded = one
        uploaded.uploadedAt = start + 145
        let next = ledger.claim(log([other, uploaded, one], 150), account: account, allowed: true)
        XCTAssertEqual(next.count, 1)
        XCTAssertEqual(Set((first + next).map(\.id)).count, 3)
        XCTAssertTrue(ledger.claim(log([one, other, uploaded], 170), account: account, allowed: true).isEmpty)
    }

    func testLateUploadAndOutOfOrderResults() {
        let current = trade(40)
        var delayed = trade(10, cents: -1500)
        delayed.uploadedAt = start + 80
        XCTAssertEqual(ledger.claim(log([current], 60), account: account, allowed: true).count, 1)
        XCTAssertTrue(ledger.claim(log([trade(20)], 30), account: account, allowed: true).isEmpty)
        XCTAssertTrue(ledger.claim(TradeLog(trades: [trade(90)], since: start), account: account, allowed: true).isEmpty)
        XCTAssertEqual(ledger.claim(log([current, delayed], 100), account: account, allowed: true).map(\.trade), [delayed])
        XCTAssertTrue(ledger.claim(log([current, delayed], 110), account: account, allowed: true).isEmpty)
    }

    func testPermissionOffAccountChangeAndLogoutDoNotReplayHistory() throws {
        XCTAssertTrue(ledger.claim(log([trade(10)], 30), account: account, allowed: false).isEmpty)
        let sent = ledger.claim(log([trade(10), trade(40)], 60), account: account, allowed: true)
        XCTAssertEqual(sent.map(\.trade), [trade(40)])
        let id = try XCTUnwrap(sent.first?.id)
        XCTAssertEqual(ledger.configure(account: "another", now: start + 65), [id])
        XCTAssertFalse(ledger.contains(id))
        let fresh = log([trade(40), trade(70)], 80)
        XCTAssertTrue(ledger.claim(fresh, account: account, allowed: true).isEmpty)
        XCTAssertEqual(ledger.claim(fresh, account: "another", allowed: true).map(\.trade), [trade(70)])
        ledger.configure(account: nil)
        XCTAssertTrue(ledger.claim(log([trade(85)], 90), account: "another", allowed: true).isEmpty)
        ledger.configure(account: "another", now: start + 100)
        XCTAssertTrue(ledger.claim(log([trade(85)], 120), account: "another", allowed: true).isEmpty)
    }

    func testOnlyFailedNotificationIsRetried() throws {
        let values = [trade(1), trade(2)]
        let sent = ledger.claim(log(values, 30), account: account, allowed: true)
        let failed = try XCTUnwrap(sent.last)
        ledger.release(failed.id)
        XCTAssertFalse(ledger.contains(failed.id))
        XCTAssertEqual(ledger.claim(log(values, 60), account: account, allowed: true), [failed])
        XCTAssertTrue(ledger.contains(failed.id))
    }

    func testTappingFindsOnlyTheMatchingTransactionForThisAccount() throws {
        let one = trade(60), other = trade(60, shop: "打印店")
        let sent = ledger.claim(log([one, one, other], 120), account: account, allowed: true)
        XCTAssertEqual(sent.count, 3)
        for notice in sent {
            XCTAssertEqual(ledger.find(notice.id, account: account, in: [other, one, one]), notice)
            XCTAssertNil(ledger.find(notice.id, account: "another", in: [other, one, one]))
            XCTAssertNil(ledger.find(notice.id, account: account, in: [trade(61)]))
        }
        let id = try XCTUnwrap(sent.first?.id)
        ledger.configure(account: nil)
        XCTAssertNil(ledger.find(id, account: account, in: [other, one, one]))
    }

    func testOnlySuccessfulRecentReadsAdvanceAndOldReceiptsExpire() throws {
        let sale = trade(10)
        let first = ledger.claim(log([sale], 60), account: account, allowed: true)
        let id = try XCTUnwrap(first.first?.id)
        XCTAssertTrue(ledger.contains(id))
        let later = start + 32 * 86400
        let stale = TradeLog(trades: [sale], since: start, until: later)
        XCTAssertTrue(ledger.claim(stale, account: account, allowed: true).isEmpty)
        XCTAssertFalse(ledger.contains(id))
    }

    func testConcurrentReadersOnlyClaimEachExpenseOnce() async {
        let directory = folder, owner = account, fresh = log([trade(10), trade(10), trade(25)], 60)
        var delivered: [SpendingNotice] = []
        await withTaskGroup(of: [SpendingNotice].self) { group in
            for _ in 0..<12 {
                group.addTask {
                    SpendingNoticeLog(folder: directory).claim(fresh, account: owner, allowed: true)
                }
            }
            for await result in group { delivered += result }
        }
        XCTAssertEqual(delivered.count, 3)
        XCTAssertEqual(Set(delivered.map(\.id)).count, 3)
    }

    func testNoPlaintextDetailsInSharedFilesOrIdentifiers() throws {
        let sent = ledger.claim(log([trade(1, cents: -123456, shop: "测试商户")], 10), account: account, allowed: true)
        let request = try XCTUnwrap(sent.first)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let contents = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined() + request.id
        for detail in [account, "测试商户", "1234.56", "merchant", "cents"] {
            XCTAssertFalse(contents.contains(detail))
        }
    }
}
