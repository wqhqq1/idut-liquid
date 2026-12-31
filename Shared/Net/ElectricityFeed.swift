import Foundation

/// 小组件自己读剩余电量。
actor ElectricityFeed {
    static let shared = ElectricityFeed()

    private var reading: Task<WidgetSnapshot?, Never>?

    func latest(isAutomatic: Bool) async -> WidgetSnapshot? {
        if let reading { return await reading.value }
        guard let saved = SharedStore().load(), !saved.isDemo, saved.electricity?.isDue(at: .now) != false else { return SharedStore().load() }
        let task = Task { await Self.read(saved, isAutomatic) }
        reading = task
        defer { reading = nil }
        return await task.value
    }

    private static func read(_ saved: WidgetSnapshot, _ isAutomatic: Bool) async -> WidgetSnapshot? {
        let store = KeychainStore(.widget)
        guard let client = await SchoolClient.forWidget(store) else { return SharedStore().load() }
        let now = Date.now
        let result = await BalanceFeed.result { try await client.electricity(in: saved.electricity?.campus, now: now) }

        // 读的时候用户可能退出了登录，那就什么也不留。
        guard store.loadSession() != nil, var snapshot = SharedStore().load() else { return nil }
        var problem: String?
        switch result {
        case .success(let value): snapshot.keep(value)
        case .failure(let error): problem = SchoolError.describe(error)
        }
        if isAutomatic { ReloadLog().add(.electricity, at: now, problem: problem) }
        SharedStore().save(snapshot)
        await LowAlarm.shared.check()
        return snapshot
    }
}

extension WidgetSnapshot {
    /// 记下新读到的电量，顺便记一笔读数，好算每天用多少。哪间宿舍不留在这里。
    mutating func keep(_ power: Electricity) {
        guard power.readAt > electricity?.readAt ?? .distantPast else { return }
        PowerLog().add(power)
        electricity = power
        electricity?.room = nil
        electricity?.building = nil
    }
}
