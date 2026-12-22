import SwiftUI

/// 自己挑长按图标时出现的功能，做法和“首页常用”一样。
struct QuickActionEditor: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                ForEach(model.quickActions) { row($0, isChosen: true) }
                    .onMove { model.moveQuickActions(from: $0, to: $1) }
            } header: {
                Text("菜单里显示的（\(model.quickActions.count)/\(QuickAction.limit)）")
            } footer: {
                Text("在桌面上长按 i大工 的图标就能看到。系统最多显示 \(QuickAction.limit) 个，按住右边的把手拖动可以换顺序。")
            }
            Section("常用功能") {
                ForEach(others.filter { if case .app = $0.target { true } else { false } }) { row($0, isChosen: false) }
            }
            Section("学校服务") {
                ForEach(others.filter { if case .service = $0.target { true } else { false } }) { row($0, isChosen: false) }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("长按图标的菜单")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var others: [QuickAction] {
        let chosen = Set(model.quickActions.map(\.id))
        return model.availableQuickActions.filter { !chosen.contains($0.id) }
    }

    private func row(_ action: QuickAction, isChosen: Bool) -> some View {
        HStack(spacing: 12) {
            Button { withAnimation { model.toggleQuickAction(action) } } label: {
                Image(systemName: isChosen ? "minus.circle.fill" : "plus.circle.fill").font(.title3).foregroundStyle(isChosen ? .red : .green)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isChosen ? "移出\(action.title)" : "添加\(action.title)")
            Image(systemName: action.symbol).foregroundStyle(Palette.accent).frame(width: 28)
            Text(action.title)
        }
    }
}
