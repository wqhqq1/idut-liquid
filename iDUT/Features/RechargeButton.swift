import SwiftUI

/// 点一下，按钮变形成充值弹窗；关掉时再缩回按钮。用的是系统自带的变形动画。
///
/// 两个前提：按钮不能放在 `GlassEffectContainer` 里，弹窗由按钮自己用 `@State` 弹出。
/// 不然系统找不到按钮，会退回普通的动画。
struct RechargeButton<Label: View>: View {
    var kind = RechargeKind.card
    @ViewBuilder var label: Label
    @Environment(AppModel.self) private var model
    @State private var isOpen = false
    @Namespace private var space

    var body: some View {
        Button { isOpen = true } label: { label }
            .matchedTransitionSource(id: "recharge", in: space)
            .sheet(isPresented: $isOpen) {
                RechargeView(kind: kind)
                    // 弹窗会继承按钮外面的样式，这里都换回默认的。
                    .buttonStyle(.automatic)
                    .controlSize(.regular)
                    .tint(Palette.accent)
                    .environment(\.font, nil)
                    .navigationTransition(.zoom(sourceID: "recharge", in: space))
            }
            .onChange(of: isOpen) { model.recharging = isOpen ? kind : nil }
            // 从长按图标的菜单点了别的，先把这个收起来。
            .onChange(of: model.recharging) { if model.recharging == nil { isOpen = false } }
            #if DEBUG
            .task {
                // 自动检查动画用：和点一下按钮做的事一样。
                guard UserDefaults.standard.string(forKey: Preference.startMorph) == kind.rawValue else { return }
                try? await Task.sleep(for: .seconds(4))
                isOpen = true
            }
            #endif
    }
}
