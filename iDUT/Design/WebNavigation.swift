import SwiftUI

extension View {
    func webNavigation(_ route: Binding<WebRoute?>) -> some View {
        modifier(WebNavigation(route: route))
    }
}

/// 主页面和网页始终在同一层级，开合、转屏和拖动都不替换 WKWebView。
private struct WebNavigation: ViewModifier {
    @Binding var route: WebRoute?
    @SceneStorage("webPanelWidth") private var preferredWidth = Double(WebPanelLayout.defaultWidth)
    @SceneStorage("webPanelHeightFraction") private var heightFraction = 0.5
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: CGSize = .zero

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            let panels = layout(size, fold: proxy.activeFold, movement: drag)
            let primary = route == nil ? size : panels.primary.size
            let hidden = route != nil && panels.mode == .single
            ZStack(alignment: .topLeading) {
                content
                    .environment(\.horizontalSizeClass, route != nil && primary.width < 600 ? .compact : sizeClass)
                    .frame(width: primary.width, height: primary.height)
                    .allowsHitTesting(!hidden)
                    .accessibilityHidden(hidden)
                    .offset(x: hidden ? -size.width : 0)
                    .opacity(hidden ? 0 : 1)

                if let route {
                    WebPageView(route: route, isSingle: panels.mode == .single) {
                        self.route = nil
                    }
                    .id(route.id)
                    .environment(\.horizontalSizeClass, panels.web.width < 600 ? .compact : sizeClass)
                    .frame(width: panels.web.width, height: panels.web.height)
                    .offset(x: panels.web.minX, y: panels.web.minY)
                    .transition(reduceMotion ? .opacity : .move(edge: panels.isVertical ? .bottom : .trailing))

                    if panels.canResize {
                        divider(size: size, panels: panels)
                            .id(panels.isVertical)
                            .position(x: panels.divider.midX, y: panels.divider.midY)
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background { Palette.page.ignoresSafeArea() }
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: route != nil)
        }
        .overlay(alignment: .top) { NoticeBanner() }
    }

    private func layout(_ size: CGSize, fold: CGRect? = nil, movement: CGSize = .zero) -> WebPanelLayout {
        WebPanelLayout(size: size, fold: fold, preferredWidth: CGFloat(preferredWidth),
                       heightFraction: CGFloat(heightFraction), drag: movement)
    }

    private func divider(size: CGSize, panels: WebPanelLayout) -> some View {
        let vertical = panels.isVertical
        let extent = vertical ? panels.web.height : panels.web.width

        func save(_ value: CGFloat) {
            if vertical {
                heightFraction = Double(value / (size.height - panels.divider.height))
            } else {
                preferredWidth = Double(value)
            }
        }
        func reset() {
            if vertical { heightFraction = 0.5 }
            else { preferredWidth = Double(WebPanelLayout.defaultWidth) }
        }
        return ZStack {
            Color.clear
                .frame(width: panels.divider.width, height: panels.divider.height)
                .contentShape(Rectangle())
            Color(uiColor: .separator)
                .frame(width: vertical ? size.width : 1, height: vertical ? 1 : size.height)
                .allowsHitTesting(false)
            Capsule()
                .fill(drag == .zero ? Color.secondary : Palette.action)
                .frame(width: vertical ? 42 : 4, height: vertical ? 4 : 42)
                .frame(width: vertical ? 100 : 44, height: vertical ? 44 : 100)
                .contentShape(Rectangle())
        }
        .gesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { value in
                    let next = layout(size, movement: value.translation)
                    save(vertical ? next.web.height : next.web.width)
                }
        )
        .onTapGesture(count: 2, perform: reset)
        .accessibilityElement()
        .accessibilityIdentifier("webDivider")
        .accessibilityLabel(vertical ? "网页高度" : "网页宽度")
        .accessibilityValue("\(Int(extent)) 点")
        .accessibilityHint(vertical ? "上下拖动调整，双击恢复均分" : "左右拖动调整，双击恢复默认宽度")
        .accessibilityAdjustableAction { direction in
            let delta: CGFloat = direction == .increment ? -32 : 32
            let next = layout(size, movement: CGSize(width: delta, height: delta))
            save(vertical ? next.web.height : next.web.width)
        }
        .accessibilityAction(named: "恢复默认大小", reset)
    }
}
