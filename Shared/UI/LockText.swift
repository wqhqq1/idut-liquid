import SwiftUI

/// 锁屏小组件的格子大小是固定的，字号却跟着系统设置走。
/// 所以给字号定一个范围：边上的小字先占住位置，中间的大字用剩下的地方，放不下就自动缩小。
extension View {
    /// 边上的小字和图标。
    func lockEdge() -> some View { lineLimit(1).minimumScaleFactor(0.6).layoutPriority(1) }

    /// 中间的大字。
    func lockFigure() -> some View { lineLimit(1).minimumScaleFactor(0.4) }

    /// 长条最多放大到这一档，圆形的地方更小，保持标准字号。
    func lockRow() -> some View { dynamicTypeSize(...DynamicTypeSize.xLarge) }
    func lockRound() -> some View { dynamicTypeSize(...DynamicTypeSize.large) }
}

/// 锁屏长条底下的进度。系统自带的进度条会随字号变高，这条固定高度。
struct LockBar: View {
    var progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().opacity(0.25)
                Capsule().frame(width: max(proxy.size.width * progress, 6)).widgetAccentable()
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
