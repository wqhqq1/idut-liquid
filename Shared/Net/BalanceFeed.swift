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
        guard store.loadSession() != nil else { return saved }
        let device = await MainActor.run {
            DeviceProfile(clientID: "", systemVersion: UIDevice.current.systemVersion, model: UIDevice.current.model)
        }
        // 系统留给小组件的时间不多，比应用里更早放弃。
        let client = SchoolClient(
            transport: URLSessionTransport(timeout: 10), store: store, encryptor: SchoolEncryptor(), device: device, cardCipher: CardCipher()
        )
        _ = await client.restore()

        let now = Date.now
        async let balance = result { try await client.cardBalance() }
        async let trades = result { try await client.cardTrades(from: now, to: now) }
        let (newBalance, newTrades) = await (balance, trades)

        // 读的时候用户可能退出了登录，那就什么也不留。
        guard store.loadSession() != nil, var snapshot = SharedStore().load() else { return nil }
        var problem: String?
        switch newBalance {
        case .success(let value): (snapshot.balance, snapshot.balanceReadAt) = (value, now)
        case .failure(let error): problem = SchoolError.describe(error)
        }
        switch newTrades {
        case .success(let list): snapshot.spending = TradeLog(trades: list, since: now, until: now).spending
        case .failure(let error): problem = problem ?? SchoolError.describe(error)
        }
        if isAutomatic { ReloadLog().add(.balance, at: now, problem: problem) }
        SharedStore().save(snapshot)
        return snapshot
    }

    private static func result<Value: Sendable>(_ work: @Sendable () async throws -> Value) async -> Result<Value, any Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }
}
