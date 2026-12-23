import SwiftUI
import WidgetKit

/// 解锁后一直显示的锁屏余额，给签名带“数据保护”权限的人用。
///
/// 这项权限管的是整个扩展：手机锁着时，扩展里的小组件都只显示占位，解锁后才换成内容。
/// 所以它单独占一个扩展，点一下才显示的那个和别的小组件都不受影响。
@main
struct IDUTProtectedWidgets: WidgetBundle {
    var body: some Widget { ProtectedBalanceWidget() }
}

struct ProtectedBalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.protectedBalance, provider: BalanceTimeline(place: .protected)) { LockBalanceEntryView(entry: $0) }
            .configurationDisplayName("玉兰卡余额（解锁后显示）")
            .description(
                Provisioning.protectsBalance
                    ? "手机锁着时藏起数字，过了面容就一直显示，不用点。"
                    : "这次的签名不带“数据保护”权限，用不了。请选另一个“玉兰卡余额”。"
            )
            .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
