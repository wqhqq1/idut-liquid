import CryptoKit
import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// 只在准备本机通知时使用，不把流水明细写到共享目录。
struct SpendingNotice: Identifiable, Equatable, Sendable {
    static let prefix = "spending|"
    let id: String
    let trade: CardTrade

    var title: String { "玉兰卡消费 ¥" + Money.yuan(trade.cents) }
    var body: String {
        let merchant = trade.merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(SchoolCalendar.monthDay(trade.date)) \(trade.fullTime.suffix(8)) · \(merchant.isEmpty ? "玉兰卡" : merchant)"
    }
}

/// 应用和各个小组件共享同一个去重记录。每次重新开启、换号都从当前时刻开始。
struct SpendingNoticeLog: Sendable {
    private let file: URL?

    init(folder: URL? = SharedStore.container) {
        file = folder?.appendingPathComponent("local.idut.spending-notices.json")
    }

    private struct State: Codable {
        let salt: UUID
        let owner: String
        var since: Date
        var lastRead: Date
        var sent: [String: Date] = [:]

        init(account: String, now: Date) {
            salt = UUID()
            owner = Self.tag(account, salt: salt)
            since = now
            lastRead = now
        }

        /// 每次启用使用不同的标记，文件和通知标识中都不含学号、金额或商户。
        static func tag(_ value: String, salt: UUID) -> String {
            let key = SymmetricKey(data: Data(salt.uuidString.utf8))
            return Data(HMAC<SHA256>.authenticationCode(for: Data(value.utf8), using: key)).base64EncodedString()
        }

        func matches(_ account: String) -> Bool { owner == Self.tag(account, salt: salt) }

        mutating func claim(_ log: TradeLog, at end: Date, allowed: Bool) -> [SpendingNotice] {
            // 对照本次成功读到的记录。刷卡机可能在上次刷新后才上传较早的交易，
            // 所以要认出已经通知过的条目，不能仅按刷卡时间截断。
            lastRead = end
            since = max(since, TradeLog.start(before: end))
            sent = sent.filter { $0.value >= since }
            guard allowed else {
                since = end
                return []
            }
            let start = max(since, SchoolCalendar.calendar.startOfDay(for: log.since))
            let fresh = notices(in: log.trades, from: start, to: end).filter { sent[$0.id] == nil }
            for notice in fresh { sent[notice.id] = notice.trade.date }
            return fresh.sorted { $0.trade.date < $1.trade.date }
        }

        func notices(in trades: [CardTrade], from start: Date, to end: Date) -> [SpendingNotice] {
            var occurrences: [String: Int] = [:]
            var notices: [SpendingNotice] = []
            for trade in trades where trade.cents < 0 && trade.date >= start && trade.date <= end {
                // 同一秒、同一商户和金额也可能是真的两笔。补传时间变化不算新交易。
                let key = Self.tag("\(trade.date.timeIntervalSince1970)|\(trade.cents)|\(trade.merchant)", salt: salt)
                let ordinal = occurrences[key, default: 0] + 1
                occurrences[key] = ordinal
                let id = SpendingNotice.prefix + key + "|\(ordinal)"
                notices.append(SpendingNotice(id: id, trade: trade))
            }
            return notices
        }
    }

    /// 只有主应用能启用。返回上一个账号需要移除的通知。
    @discardableResult
    func configure(account: String?, now: Date = .now) -> [String] {
        withLock { url, state in
            if let account, !account.isEmpty {
                if state?.matches(account) == true { return [] }
                try Self.save(State(account: account, now: now), to: url)
            } else if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            return state.map { Array($0.sent.keys) } ?? []
        } ?? []
    }

    /// 只有成功刷新最近流水才调用。翻页、日期筛选和年支出补历史不会改变进度。
    func claim(_ log: TradeLog, account: String, allowed: Bool) -> [SpendingNotice] {
        guard let end = log.until else { return [] }
        return withLock { url, state in
            guard var state, state.matches(account), end >= state.lastRead else { return [] }
            let notices = state.claim(log, at: end, allowed: allowed)
            try Self.save(state, to: url)
            return notices
        } ?? []
    }

    func contains(_ id: String) -> Bool {
        withLock { _, state in state?.sent[id] != nil } ?? false
    }

    /// 点通知后从当前账号的流水还原详情，不把整笔交易放到通知附加数据中。
    func find(_ id: String, account: String, in trades: [CardTrade]) -> SpendingNotice? {
        withLock { _, state -> SpendingNotice? in
            guard let state, state.matches(account), let date = state.sent[id] else { return nil }
            return state.notices(in: trades, from: date, to: date).first { $0.id == id }
        } ?? nil
    }

    /// 系统拒收时让下一次成功刷新重试这一笔。
    func release(_ id: String) {
        _ = withLock { url, state in
            guard var state, state.sent.removeValue(forKey: id) != nil else { return }
            try Self.save(state, to: url)
        }
    }

    private static func save(_ state: State, to url: URL) throws {
        try JSONEncoder().encode(state).write(to: url, options: SharedStore.writing)
    }

    /// actor 只能保护单个进程。锁单独的文件，确保原子替换 JSON 时也只有一个进程能认领。
    private func withLock<T>(_ operation: (URL, State?) throws -> T) -> T? {
        guard let file else { return nil }
        let fd = open(file.appendingPathExtension("lock").path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { return nil }
        defer { flock(fd, LOCK_UN) }
        let state = try? JSONDecoder().decode(State.self, from: Data(contentsOf: file))
        return try? operation(file, state)
    }
}
