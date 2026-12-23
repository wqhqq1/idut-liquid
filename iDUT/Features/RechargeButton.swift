import SwiftUI

/// 点一下，按钮变形成充值弹窗；关掉时再缩回按钮。用的是系统自带的变形动画。
///
/// 弹窗要由按钮自己用 `@State` 弹出。放在 `AppModel` 里由最外层弹时，系统找不到按钮，
/// 会退回普通的上滑动画（苹果论坛 804704、809806）。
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
                RechargeView(kind: kind).navigationTransition(.zoom(sourceID: "recharge", in: space))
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
