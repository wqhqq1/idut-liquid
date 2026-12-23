import Foundation

/// 余额小组件放在哪。
enum BalancePlace: String, Sendable {
    case home
    /// 锁屏，点一下才显示一会儿。
    case lock
    /// 锁屏，手机锁着时由系统藏起来，解锁后一直显示。签名要带“数据保护”权限。
    case protected
}

/// 锁屏余额为什么没显示数字。
enum BalanceCover: Equatable, Sendable {
    /// 手机还锁着，系统只让画占位。
    case untilUnlocked
    case untilTapped
    /// 签名不带“数据保护”权限。锁着时系统不会帮忙藏，所以干脆不显示。
    case unsupported

    static func pick(for place: BalancePlace, _ snapshot: WidgetSnapshot, isProtected: Bool, at now: Date) -> BalanceCover? {
        switch place {
        case .home: nil
        case .lock: snapshot.showsLockBalance(at: now) ? nil : .untilTapped
        case .protected: isProtected ? nil : .unsupported
        }
    }

    var hint: String {
        switch self {
        case .untilUnlocked: "解锁后显示"
        case .untilTapped: "点一下显示"
        case .unsupported: "签名不支持"
        }
    }

    /// 时间上方那一行的说法。
    var line: String {
        switch self {
        case .untilUnlocked: "余额解锁后显示"
        case .untilTapped: "余额已隐藏"
        case .unsupported: "签名不支持，换一个"
        }
    }
}
