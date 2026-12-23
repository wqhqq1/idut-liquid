import SwiftUI

/// 点一下，按钮变形成弹窗；关掉时再缩回按钮。用的是系统自带的变形动画，付款码和三种充值都用它。
///
/// 两个前提：按钮不能放在 `GlassEffectContainer` 里，弹窗由按钮自己用 `@State` 弹出。
/// 不然系统找不到按钮，会退回普通的动画。
struct SheetButton<Label: View>: View {
    var sheet: AppSheet
    @ViewBuilder var label: Label
    @Environment(AppModel.self) private var model
    @State private var isOpen = false
    @Namespace private var space

    var body: some View {
        Button { isOpen = true } label: { label }
            .matchedTransitionSource(id: sheet, in: space)
            .sheet(isPresented: $isOpen) {
                SheetPage(sheet: sheet)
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

/// 弹窗里的页面。从按钮打开和从小组件、图标菜单打开的是同一个。
struct SheetPage: View {
    var sheet: AppSheet

    var body: some View {
        switch sheet {
        case .payCode: PayCodeView()
        case .recharge: RechargeView(kind: .card)
        case .network: RechargeView(kind: .network)
        case .electricity: RechargeView(kind: .electricity)
        }
    }
}
