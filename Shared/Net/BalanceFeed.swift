import Foundation
import UIKit

/// 小组件自己读余额和当天支出。系统来要新内容时才读，几个小组件同时来要也只读一次。
actor BalanceFeed {
    static let shared = BalanceFeed()

    private var reading: Task<WidgetSnapshot?, Never>?

    /// 应用刚读过就直接用，不重复打扰学校的服务器。
    func latest(isAutomatic: Bool) async -> WidgetSnapshot? {
        if let reading { return await reading.value }
        guard let saved = SharedStore().load(), !saved.isDemo, saved.isDue(at: .now) else { return SharedStore().load() }
        let task = Task { await Self.read(saved, isAutomatic) }
        reading = task
        defer { reading = nil }
        return await task.value
    }

    private static func read(_ saved: WidgetSnapshot, _ isAutomatic: Bool) async -> WidgetSnapshot? {
        let store = KeychainStore(.widget)
        guard let client = await SchoolClient.forWidget(store), let account = await client.session?.studentNumber else {
            return SharedStore().load()
        }
        let now = Date.now
        async let balance = result { try await client.cardBalance() }
        // 每天首次刷新时补上前几天的迟到流水，其余时间只查询今天。
        let start = saved.spending?.amount(on: now) == nil ? TradeLog.start(before: now) : now
        async let trades = result { try await client.cardTrades(from: start, to: now) }
        async let network = result { try await client.networkFee(in: saved.network?.campus, now: now) }
        async let electricity = result { () -> Electricity? in
            // 电费小组件刚读过就不重复读。
            if saved.electricity?.isDue(at: now) == false { return nil }
            return try await client.electricity(in: saved.electricity?.campus, now: now)
        }
        let (newBalance, newTrades, newNetwork, newPower) = await (balance, trades, network, electricity)

        // 读的时候用户可能退出了登录，那就什么也不留。
        guard store.loadSession()?.studentNumber == account, var snapshot = SharedStore().load(), !snapshot.isDemo else { return nil }
        var problem: String?
        var freshTrades: TradeLog?
        switch newBalance {
        case .success(let value): (snapshot.balance, snapshot.balanceReadAt) = (value, now)
        case .failure(let error): problem = SchoolError.describe(error)
        }
        switch newTrades {
        case .success(let list):
            let trades = TradeLog(trades: list, since: start, until: now)
            freshTrades = trades
            snapshot.spending = trades.spending
            SpendingHistory.save(list, in: TradeRange(from: start, to: now), now: now)
        case .failure(let error): problem = problem ?? SchoolError.describe(error)
        }
        // 网费和电费只是顺带显示，没读到就留着上次的。
        if case .success(let value) = newNetwork { snapshot.network = value }
        if case .success(let value?) = newPower { snapshot.keep(value) }
        if isAutomatic { ReloadLog().add(.balance, at: now, problem: problem) }
        SharedStore().save(snapshot)
        await LowAlarm.shared.check()
        if let freshTrades { await LowAlarm.shared.checkSpending(freshTrades, account: account) }
        return snapshot
    }

    static func result<Value: Sendable>(_ work: @Sendable () async throws -> Value) async -> Result<Value, any Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }
}

/// 几个小组件常常同时来更新，登录状态让它们排着队续，后面的直接用前面续好的。
private actor LoginKeeper {
    static let shared = LoginKeeper()

    private var last: Task<Void, Never>?

    func keep(_ client: SchoolClient) async {
        let previous = last
        let task = Task {
            await previous?.value
            await client.keepAlive(until: WidgetSnapshot.nextRefresh(after: .now))
        }
        last = task
        await task.value
    }
}

extension SchoolClient {
    /// 小组件里用的，登录会话来自共享的钥匙串，快过期时顺便续好。没登录时为空。
    static func forWidget(_ store: KeychainStore) async -> SchoolClient? {
        guard store.loadSession() != nil else { return nil }
        let device = await MainActor.run {
            DeviceProfile(clientID: "", systemVersion: UIDevice.current.systemVersion, model: UIDevice.current.model)
        }
        // 系统留给小组件的时间不多，比应用里更早放弃。
        let client = SchoolClient(
            transport: URLSessionTransport(timeout: 10), store: store, encryptor: SchoolEncryptor(), device: device, cardCipher: CardCipher()
        )
        _ = await client.restore()
        await LoginKeeper.shared.keep(client)
        return client
    }
}
