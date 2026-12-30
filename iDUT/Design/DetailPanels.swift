import SwiftUI

extension GeometryProxy {
    var activeFold: CGRect? {
        #if !LEGACY_SDK
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division).first?.frame
        }
        #endif
        return nil
    }
}

extension EnvironmentValues {
    @Entry var compactOverview = false
}

/// 窄窗顺序阅读，宽窗把概览和明细并排。沿用原来的滚动视图，开合时不重建图表和弹窗。
struct DetailPanels<Overview: View, Details: View>: View {
    var spacing: CGFloat = 16
    @ViewBuilder var overview: Overview
    @ViewBuilder var details: Details
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            let panels = PanelLayout(width: proxy.size.width, fold: proxy.activeFold,
                                     accessibility: typeSize.isAccessibilitySize, spacing: spacing)
            let compact = !typeSize.isAccessibilitySize && (panels.topHeight != nil || (panels.sideBySide && proxy.size.height < 700))
            let layout = panels.sideBySide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: panels.gap))
                : AnyLayout(VStackLayout(spacing: panels.gap))
            ScrollView {
                layout {
                    VStack(spacing: compact ? 12 : spacing) { overview }
                        .environment(\.compactOverview, compact)
                        .frame(width: panels.leading)
                        .frame(minHeight: panels.topHeight, alignment: .top)
                    VStack(spacing: spacing) { details }
                        .frame(width: panels.trailing)
                }
                .padding(16)
                .frame(maxWidth: .infinity)
            }
        }
    }
}
