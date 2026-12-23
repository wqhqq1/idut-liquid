import SwiftUI
import WidgetKit

/// 锁屏上点一下才显示一会儿的余额，什么签名都能用。
///
/// 解锁后一直显示的那个在 ProtectedWidgets 里。
@main
struct IDUTLockWidgets: WidgetBundle {
    var body: some Widget { LockBalanceWidget() }
}

struct LockBalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.lockBalance, provider: BalanceTimeline(place: .lock)) { LockBalanceEntryView(entry: $0) }
            .configurationDisplayName("玉兰卡余额")
            .description("余额和当天支出，点一下显示 30 秒，不会让旁人一眼看到数字。")
            .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
