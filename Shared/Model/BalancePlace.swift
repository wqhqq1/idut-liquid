import Foundation

/// 余额小组件放在哪。
enum BalancePlace: String, Sendable {
    case home
    /// 锁屏，点一下才显示一会儿。
    case lock
    /// 锁屏，藏不藏全交给系统：签名带“数据保护”权限时锁着就遮住，不带时一直显示。
    case protected

    /// 要不要由应用自己把数字盖住。只有点一下才显示的那种要。
    func covers(_ snapshot: WidgetSnapshot, at now: Date) -> Bool {
        self == .lock && snapshot.balance != nil && !snapshot.showsLockBalance(at: now)
    }
}
