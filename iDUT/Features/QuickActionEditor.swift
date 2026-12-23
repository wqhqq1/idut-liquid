import SwiftUI

/// 自己挑首页那排按钮，或者长按图标时出现的功能。
struct QuickActionEditor: View {
    var place: ActionPlace
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                ForEach(model.actions(in: place)) { row($0, isChosen: true) }
                    .onMove { model.moveActions(in: place, from: $0, to: $1) }
            } header: {
                Text(heading)
            } footer: {
                Text(place.hint)
            }
            Section("常用功能") {
                ForEach(others.filter { if case .app = $0.target { true } else { false } }) { row($0, isChosen: false) }
            }
            Section("学校服务") {
                ForEach(others.filter { if case .service = $0.target { true } else { false } }) { row($0, isChosen: false) }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle(place.title)
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
    }

    private var heading: String {
        let count = model.actions(in: place).count
        return place.limit.map { "菜单里显示的（\(count)/\($0)）" } ?? "首页显示的（\(count)）"
    }

    private var others: [QuickAction] {
        let chosen = Set(model.actions(in: place).map(\.id))
        return model.availableQuickActions.filter { !chosen.contains($0.id) }
    }

    private func row(_ action: QuickAction, isChosen: Bool) -> some View {
        HStack(spacing: 12) {
            Button { withAnimation { model.toggle(action, in: place) } } label: {
                Image(systemName: isChosen ? "minus.circle.fill" : "plus.circle.fill").font(.title3).foregroundStyle(isChosen ? .red : .green)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isChosen ? "移出\(action.title)" : "添加\(action.title)")
            Image(systemName: action.symbol).foregroundStyle(Palette.accent).frame(width: 28)
            Text(action.title)
        }
    }
}
