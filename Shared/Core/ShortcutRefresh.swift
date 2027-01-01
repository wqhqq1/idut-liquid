import Foundation

/// 钱包通知可能先于学校入账。只复查玉兰卡，并为系统启动和返回结果留出时间。
struct ShortcutRefresh: Sendable {
    enum Trades: Sendable { case changed, unchanged, unavailable }

    struct Output: Equatable, Sendable {
        let amount: String
        let readTrades: Bool
    }

    var budget: Duration = .seconds(16)
    var historyLimit: Duration = .seconds(7)
    var otherLimit: Duration = .seconds(5)
    var retryDelay: Duration = .seconds(3)

    @MainActor
    func run(
        previous: String?,
        balance: @escaping @MainActor @Sendable () async -> Result<String, SchoolError>,
        trades: @escaping @MainActor @Sendable () async -> Trades,
        other: @escaping @MainActor @Sendable () async -> Void
    ) async throws -> Output {
        try Task.checkCancellation()
        let start = ContinuousClock.now, deadline = start + budget
        async let secondary = Self.until(min(deadline, start + otherLimit), other)
        async let history = readHistory(until: min(deadline, start + historyLimit), trades)
        guard let result = await Self.until(deadline, balance) else {
            try Task.checkCancellation()
            throw SchoolError.network("刷新玉兰卡超时，请检查网络或打开 i大工 重试")
        }
        var amount = try result.get()
        guard !amount.isEmpty else { throw SchoolError.unavailable("未读到新余额，请稍后重试") }
        // 流水和余额可能先后更新。即使先读到了新流水，余额没变也要再查一次。
        if amount == previous, ContinuousClock.now + retryDelay < deadline {
            try await Task.sleep(for: retryDelay)
            if case .success(let latest)? = await Self.until(deadline, balance), !latest.isEmpty { amount = latest }
        }
        let readTrades = await history
        _ = await secondary
        try Task.checkCancellation()
        return Output(amount: amount, readTrades: readTrades)
    }

    /// 流水迟于扣款到账时，留一次补读的机会。两次读取共用一个时限。
    @MainActor
    private func readHistory(
        until deadline: ContinuousClock.Instant, _ trades: @escaping @MainActor @Sendable () async -> Trades
    ) async -> Bool {
        guard let status = await Self.until(deadline, trades), status != .unavailable else { return false }
        if status == .unchanged, ContinuousClock.now + retryDelay < deadline {
            try? await Task.sleep(for: retryDelay)
            _ = await Self.until(deadline, trades)
        }
        return true
    }

    /// 登录续期可能在等待另一个调用共用的任务。到时结束本次等待，不阻塞快捷指令返回。
    @MainActor
    private static func until<Value: Sendable>(
        _ deadline: ContinuousClock.Instant, _ work: @escaping @MainActor @Sendable () async -> Value
    ) async -> Value? {
        guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
        let (stream, continuation) = AsyncStream<Value>.makeStream()
        let reader = Task {
            guard !Task.isCancelled else { return }
            let value = await work()
            if !Task.isCancelled { continuation.yield(value) }
            continuation.finish()
        }
        let timer = Task {
            try await Task.sleep(until: deadline, clock: .continuous)
            continuation.finish()
        }
        defer {
            reader.cancel()
            timer.cancel()
            continuation.finish()
        }
        var iterator = stream.makeAsyncIterator()
        return await iterator.next()
    }
}
