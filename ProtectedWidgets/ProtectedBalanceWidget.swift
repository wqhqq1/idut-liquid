import SwiftUI
import WidgetKit

/// 藏不藏全交给系统的锁屏余额，给签名带“数据保护”权限的人用。
///
/// 这项权限管的是整个扩展：手机锁着时，扩展里的小组件都由系统遮住，解锁后才换成内容。应用只管把数字给它，自己不再盖一层。
/// 所以它单独占一个扩展，点一下才显示的那个和别的小组件都不受影响。
@main
struct IDUTProtectedWidgets: WidgetBundle {
    var body: some Widget { ProtectedBalanceWidget() }
}

struct ProtectedBalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.protectedBalance, provider: BalanceTimeline(place: .protected)) { LockBalanceEntryView(entry: $0) }
            .configurationDisplayName("玉兰卡余额（数据保护）")
            .description(
                Provisioning.protectsBalance
                    ? "余额和今日支出，锁定时由系统隐藏，解锁后显示。"
                    : "余额和今日支出。当前签名没有“数据保护”权限，锁定时也会显示。"
            )
            .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
