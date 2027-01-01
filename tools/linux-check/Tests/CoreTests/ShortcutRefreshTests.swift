import Foundation
import XCTest
@testable import Core

final class ShortcutRefreshTests: XCTestCase {
    @MainActor private final class Requests {
        var balance = 0
        var trades = 0
        var other = 0
    }

    private let refresh = ShortcutRefresh(
        budget: .seconds(2), historyLimit: .milliseconds(150),
        otherLimit: .milliseconds(100), retryDelay: .milliseconds(10)
    )

    @MainActor
    func testWalletArrivesBeforePaymentOnlyRetriesCard() async throws {
        let calls = Requests()
        let result = try await refresh.run(previous: "18.00") {
            calls.balance += 1
            return .success(calls.balance == 1 ? "18.00" : "11.00")
        } trades: {
            calls.trades += 1
            return calls.trades == 1 ? .unchanged : .changed
        } other: {
            calls.other += 1
        }
        XCTAssertEqual(result, .init(amount: "11.00", readTrades: true))
        XCTAssertEqual(calls.balance, 2)
        XCTAssertEqual(calls.trades, 2)
        XCTAssertEqual(calls.other, 1)
    }

    @MainActor
    func testPostedPaymentFinishesInOnePass() async throws {
        let calls = Requests()
        let result = try await refresh.run(previous: "18.00") {
            calls.balance += 1
            return .success("11.00")
        } trades: {
            calls.trades += 1
            return .changed
        } other: {}
        XCTAssertEqual(result, .init(amount: "11.00", readTrades: true))
        XCTAssertEqual(calls.balance, 1)
        XCTAssertEqual(calls.trades, 1)
    }

    @MainActor
    func testBalanceCanLagBehindHistory() async throws {
        let calls = Requests()
        let result = try await refresh.run(previous: "18.00") {
            calls.balance += 1
            return .success(calls.balance == 1 ? "18.00" : "11.00")
        } trades: {
            calls.trades += 1
            return .changed
        } other: {}
        XCTAssertEqual(result.amount, "11.00")
        XCTAssertEqual(calls.balance, 2)
        XCTAssertEqual(calls.trades, 1)
    }

    @MainActor
    func testHistoryCanLagBehindBalance() async throws {
        let calls = Requests()
        let result = try await refresh.run(previous: "18.00") {
            calls.balance += 1
            return .success("11.00")
        } trades: {
            calls.trades += 1
            return calls.trades == 1 ? .unchanged : .changed
        } other: {}
        XCTAssertEqual(result, .init(amount: "11.00", readTrades: true))
        XCTAssertEqual(calls.balance, 1)
        XCTAssertEqual(calls.trades, 2)
    }

    @MainActor
    func testEmptyAmountDoesNotSucceedSilently() async {
        do {
            _ = try await refresh.run(previous: nil) {
                .success("")
            } trades: { .changed } other: {}
            XCTFail("读到空值不能返回成功")
        } catch {
            guard case .unavailable = error as? SchoolError else { return XCTFail("\(error)") }
        }
    }

    @MainActor
    func testFirstReadWithoutCacheCanReturnZeroEvenIfHistoryFails() async throws {
        let calls = Requests()
        let result = try await refresh.run(previous: nil) {
            calls.balance += 1
            return .success("0.00")
        } trades: { .unavailable } other: {}
        XCTAssertEqual(result, .init(amount: "0.00", readTrades: false))
        XCTAssertEqual(calls.balance, 1)
    }

    @MainActor
    func testFailedFollowUpKeepsFirstFreshReading() async throws {
        let calls = Requests()
        let result = try await refresh.run(previous: "11.00") {
            calls.balance += 1
            return calls.balance == 1 ? .success("11.00") : .failure(.network("暂时离线"))
        } trades: { .unchanged } other: {}
        XCTAssertEqual(calls.balance, 2)
        XCTAssertEqual(result, .init(amount: "11.00", readTrades: true))
    }

    @MainActor
    func testLoginErrorIsNotReplacedByCachedBalanceOrTimeout() async {
        do {
            _ = try await refresh.run(previous: "11.00") {
                .failure(.needLogin("请重新登录"))
            } trades: { .unavailable } other: {}
            XCTFail("不应返回旧余额")
        } catch {
            XCTAssertEqual(error as? SchoolError, .needLogin("请重新登录"))
        }
    }

    @MainActor
    func testSharedSlowRequestsCannotHoldUpAValidBalance() async throws {
        // 模拟同其他页面共用的任务，取消等待方不会取消那个任务。
        let slow = Task { try await Task.sleep(for: .seconds(4)) }
        defer { slow.cancel() }
        let start = ContinuousClock.now
        let result = try await refresh.run(previous: "18.00") {
            .success("11.00")
        } trades: {
            _ = await slow.result
            return .unchanged
        } other: {
            _ = await slow.result
        }
        XCTAssertLessThan(start.duration(to: .now), .seconds(1))
        XCTAssertEqual(result, .init(amount: "11.00", readTrades: false))
    }

    @MainActor
    func testBalanceDeadlineNeverReportsSuccessFromCache() async {
        let slow = Task { try await Task.sleep(for: .seconds(4)) }
        defer { slow.cancel() }
        let start = ContinuousClock.now
        do {
            _ = try await ShortcutRefresh(budget: .milliseconds(100)).run(previous: "18.00") {
                _ = await slow.result
                return .success("11.00")
            } trades: { .changed } other: {}
            XCTFail("超时应返回可读的错误")
        } catch {
            guard case .network = error as? SchoolError else { return XCTFail("\(error)") }
        }
        XCTAssertLessThan(start.duration(to: .now), .seconds(1))
    }

    @MainActor
    func testCancellationEndsAnInFlightRefresh() async {
        let slow = Task { try await Task.sleep(for: .seconds(4)) }
        defer { slow.cancel() }
        let start = ContinuousClock.now
        let task = Task { [refresh] in
            try await refresh.run(previous: nil) {
                _ = await slow.result
                return .success("11.00")
            } trades: { .unchanged } other: {}
        }
        try? await Task.sleep(for: .milliseconds(30))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("取消后不能返回成功")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertLessThan(start.duration(to: .now), .seconds(1))
    }

    func testLastRunKeepsOnlyTimeAndStatusAndClearsOnLogout() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = ReloadLog(folder: folder)
        let date = Date(timeIntervalSinceReferenceDate: 100)
        XCTAssertNil(log.lastShortcut)
        log.noteShortcut(.started, at: date)
        log.noteShortcut(.balanceOnly, at: date + 3)
        XCTAssertEqual(ReloadLog(folder: folder).lastShortcut, .init(at: date + 3, status: .balanceOnly))
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        let data = try Data(contentsOf: XCTUnwrap(files.first))
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(fields.keys), ["at", "status"])
        log.clear()
        XCTAssertNil(log.lastShortcut)
    }
}
