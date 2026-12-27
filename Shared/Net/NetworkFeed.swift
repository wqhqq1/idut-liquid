import Foundation

/// 小组件自己读本月流量，顺带把网费余额也更新了。
actor NetworkFeed {
    static let shared = NetworkFeed()

    private var reading: Task<WidgetSnapshot?, Never>?

    func latest(isAutomatic: Bool) async -> WidgetSnapshot? {
        if let reading { return await reading.value }
        guard let saved = SharedStore().load(), !saved.isDemo, saved.usage?.isDue(at: .now) != false else { return SharedStore().load() }
        let task = Task { await Self.read(saved, isAutomatic) }
        reading = task
        defer { reading = nil }
        return await task.value
    }

    private static func read(_ saved: WidgetSnapshot, _ isAutomatic: Bool) async -> WidgetSnapshot? {
        let store = KeychainStore(.widget)
        guard let client = await SchoolClient.forWidget(store) else { return SharedStore().load() }
        let now = Date.now
        async let usage = BalanceFeed.result { try await client.networkUsage() }
        async let fee = BalanceFeed.result { () -> NetworkFee? in
            // 余额小组件刚读过就不重复读。
            if let old = saved.network, now.timeIntervalSince(old.readAt) < WidgetSnapshot.refreshInterval - 60 { return old }
            return try await client.networkFee(in: saved.network?.campus, now: now)
        }
        let (newUsage, newFee) = await (usage, fee)

        // 读的时候用户可能退出了登录，那就什么也不留。
        guard store.loadSession() != nil, var snapshot = SharedStore().load() else { return nil }
        var problem: String?
        switch newUsage {
        case .success(let value):
            TrafficLog().add(value)
            snapshot.usage = value
        case .failure(let error): problem = SchoolError.describe(error)
        }
        if case .success(let value?) = newFee, value.readAt > snapshot.network?.readAt ?? .distantPast { snapshot.network = value }
        if isAutomatic { ReloadLog().add(.network, at: now, problem: problem) }
        SharedStore().save(snapshot)
        await LowAlarm.shared.check()
        return snapshot
    }
}
