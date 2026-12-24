import Foundation

/// 用水码放上灵动岛以后的时间安排。
enum WaterShow {
    /// 系统最多让实时活动在岛上待八小时，到时候自己收掉。
    static let longest: TimeInterval = 8 * 3600

    /// 什么时候从岛上消失：码失效，或者系统到点收掉，哪个早算哪个。
    static func end(expiresAt: Date, since: Date?) -> Date { since.map { min(expiresAt, $0 + longest) } ?? expiresAt }

    /// 在锁屏上划掉，或者被系统收掉，睡着的应用收不到通知，所以隔一会儿醒来看一眼。放得越久看得越少。
    static func checks(since: Date?, until: Date) -> [Date] {
        let minutes: [Double] = since == nil ? [] : [5, 10, 20, 40, 80, 160, 320]
        return minutes.compactMap { since?.addingTimeInterval($0 * 60) }.filter { $0 < until } + [until + 2]
    }
}
