import SwiftUI

/// 点一下，按钮变形成弹窗；关掉时再缩回按钮。用的是系统自带的变形动画，付款码和三种充值都用它。
///
/// 两个前提：按钮不能放在 `GlassEffectContainer` 里，弹窗由按钮自己用 `@State` 弹出。
/// 不然系统找不到按钮，会退回普通的动画。
struct SheetButton<Label: View>: View {
    var sheet: AppSheet
    @ViewBuilder var label: Label
    @Environment(AppModel.self) private var model
    var sheetSize = SheetSize()
    @State private var isOpen = false
    @Namespace private var space

    var body: some View {
        Button { isOpen = true } label: { label }
            .matchedTransitionSource(id: sheet, in: space)
            .sheet(isPresented: $isOpen) {
                SheetPage(sheet: sheet, fullHeight: sheetSize.fullHeight)
                    // 弹窗会继承按钮外面的样式，这里都换回默认的。
                    .buttonStyle(.automatic)
                    .controlSize(.regular)
                    .tint(Palette.accent)
                    .environment(\.font, nil)
                    .navigationTransition(.zoom(sourceID: sheet, in: space))
            }
            .onChange(of: isOpen) { model.buttonSheet = isOpen ? sheet : nil }
            // 从长按图标的菜单点了别的，先把这个收起来。
            .onChange(of: model.buttonSheet) { if model.buttonSheet == nil { isOpen = false } }
            #if DEBUG
            .task {
                // 自动检查动画用：和点一下按钮做的事一样。
                guard UserDefaults.standard.string(forKey: Preference.startMorph) == sheet.rawValue else { return }
                try? await Task.sleep(for: .seconds(4))
                isOpen = true
            }
            #endif
    }
}

/// 读弹窗外的可用空间。展开后的内屏、窄分屏和横屏可能出现在同一部手机上。
struct SheetSize: DynamicProperty {
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height

    var fullHeight: Bool { width == .regular || height == .compact }
}

private struct PaymentHalf: CustomPresentationDetent {
    static func height(in context: Context) -> CGFloat? {
        // 短屏的半高放不下码和余额，给它留够空间。
        min(context.maxDetentValue, max(392, context.maxDetentValue / 2))
    }
}

/// 弹窗里的页面。从按钮打开和从小组件、图标菜单打开的是同一个。
struct SheetPage: View {
    var sheet: AppSheet
    var fullHeight: Bool
    @State private var web: WebRoute?
    @State private var expanded = UserDefaults.standard.bool(forKey: Preference.startExpanded)

    private var detent: Binding<PresentationDetent> {
        Binding(get: { fullHeight || expanded ? .large : .custom(PaymentHalf.self) },
                set: { if !fullHeight { expanded = $0 == .large } })
    }

    var body: some View {
        Group {
            switch sheet {
            case .payCode: PayCodeView(web: $web, isExpanded: fullHeight || expanded)
            case .recharge: RechargeView(kind: .card, detent: detent, web: $web)
            case .network: RechargeView(kind: .network, detent: detent, web: $web)
            case .electricity: RechargeView(kind: .electricity, detent: detent, web: $web)
            }
        }
        .presentationSizing(PaymentSizing(showsWeb: web != nil))
        .interactiveDismissDisabled(web != nil)
        .onChange(of: web) { if web != nil { expanded = true } }
        .presentationDetents(fullHeight ? [.large] : [.custom(PaymentHalf.self), .large], selection: detent)
    }
}

/// iPad 默认表单通常只够一栏。打开网页时向系统申请双栏宽度，实际分栏仍以窗口为准。
private struct PaymentSizing: PresentationSizing {
    var showsWeb: Bool

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        var size = AutomaticPresentationSizing.automatic.proposedSize(for: root, context: context)
        if showsWeb { size.width = max(size.width ?? 0, 820) }
        return size
    }
}
