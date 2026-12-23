import Foundation

/// 小组件自己读打卡次数。凭据是应用上次登录体育平台时留下的，过期了只有应用能重新登录。
actor SportsFeed {
    static let shared = SportsFeed()

    private var reading: Task<SportsCount?, Never>?

    func latest(isAutomatic: Bool) async -> SportsCount? {
        if let reading { return await reading.value }
        guard let saved = SharedStore().load() else { return nil }
        guard !saved.isDemo, let count = saved.sports, count.isDue(at: .now), let pass = KeychainStore(.widget).loadSports() else { return saved.sports }
        let task = Task { await Self.read(pass, count, isAutomatic) }
        reading = task
        defer { reading = nil }
        return await task.value
    }

    private static func read(_ pass: SportsPass, _ old: SportsCount, _ isAutomatic: Bool) async -> SportsCount? {
        let reader = SportsReader(transport: URLSessionTransport(timeout: 10)), now = Date.now
        let count: SportsCount
        do {
            count = try await reader.count(with: pass, required: old.required, now: now)
            if isAutomatic { ReloadLog().add(.sports, at: now, problem: nil) }
        } catch {
            var problem = "最近一次没读到：\(SchoolError.describe(error))"
            if case SchoolError.needLogin = error { problem += "，打开应用会重新登录" }
            if isAutomatic { ReloadLog().add(.sports, at: now, problem: problem) }
            return old
        }
        // 读的时候用户可能退出了登录，那就什么也不留。
        guard var snapshot = SharedStore().load(), snapshot.sports != nil else { return nil }
        snapshot.sports = count
        SharedStore().save(snapshot)
        return count
    }
}
