import AppIntents
import SwiftUI
import WidgetKit

/// 小组件里的用水码按钮：点一下就读取或申请今天的码，然后上岛。小组件上不显示码。
struct WaterCodeButton<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        // 标签上不能加 invalidatableContent()：加了以后系统不会执行操作，点按会变成打开应用。
        Button(intent: ShowWaterCodeIntent()) { content }
            .buttonStyle(.plain)
            .accessibilityLabel("用水码，放到灵动岛")
    }
}

/// 锁屏上的圆形用水码按钮。
struct WaterCodeLockButton: View {
    /// 刚才没成功的原因。
    var notice: String?

    var body: some View {
        WaterCodeButton {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 2) {
                    Image(systemName: "shower.fill").font(.title3).widgetAccentable()
                    Text(notice ?? "用水码")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(6)
            }
            .contentShape(.circle)
        }
    }
}
