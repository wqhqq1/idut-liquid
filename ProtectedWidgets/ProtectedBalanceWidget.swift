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
                    ? "手机锁着时由系统藏起来，过了面容就一直显示，不用点。"
                    : "数字一直显示。这次的签名不带“数据保护”权限，锁着时系统不会藏。"
            )
            .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
