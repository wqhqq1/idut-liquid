import AppIntents
import SwiftUI
import WidgetKit

/// 小组件里的用水码按钮：点一下就读取或申请今天的码，然后上岛；已经在岛上时点一下收掉。小组件上不显示码。
struct WaterCodeButton<Content: View>: View {
    var isShown = false
    @ViewBuilder var content: Content

    var body: some View {
        // 标签上不能加 invalidatableContent()：加了以后系统不会执行操作，点按会变成打开应用。
        Button(intent: ToggleWaterCodeIntent(closes: isShown)) { content }
            .buttonStyle(.plain)
            .accessibilityLabel(isShown ? "关闭灵动岛上的用水码" : "在灵动岛显示用水码")
    }
}

/// 锁屏上的圆形按钮。
///
/// 锁屏只认落在按钮标签上的点按，落在别处就会打开应用。系统底色放进标签里会让标签失效，
/// 所以底色垫在外面，标签自己撑满整个圆。
struct LockCircle<Action: AppIntent, Content: View>: View {
    /// 为空时只是一个圆，点按打开应用。
    var action: Action?
    var label: String
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let action {
                Button(intent: action) { filled }.buttonStyle(.plain).accessibilityLabel(label)
            } else {
                filled.accessibilityElement(children: .ignore).accessibilityLabel(label)
            }
        }
    }

    private var filled: some View {
        content
            .padding(5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
    }
}

/// 锁屏上的用水码按钮。
struct WaterCodeLockButton: View {
    /// 刚才没成功的原因。
    var notice: String?
    var isShown = false

    var body: some View {
        LockCircle(action: ToggleWaterCodeIntent(closes: isShown), label: isShown ? "关闭灵动岛上的用水码" : "在灵动岛显示用水码") {
            VStack(spacing: 2) {
                Image(systemName: isShown ? "xmark" : "shower.fill").font(.title3).widgetAccentable()
                Text(notice ?? (isShown ? "关闭" : "用水码"))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
    }
}
