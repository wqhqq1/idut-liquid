import SwiftUI

/// 首页放哪些卡片，按什么顺序。
struct HomeCardEditor: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                ForEach(model.homeCards) { row($0, isShown: true) }
                    .onMove { model.moveHomeCards(from: $0, to: $1) }
            } header: {
                Text("首页显示的（\(model.homeCards.count)）")
            } footer: {
                Text("按住右边的把手拖动可以换顺序。玉兰卡和考试挨着时会并排放。")
            }
            let hidden = HomeCard.allCases.filter { !model.homeCards.contains($0) }
            if !hidden.isEmpty {
                Section("没有显示的") { ForEach(hidden) { row($0, isShown: false) } }
            }
            Section("首页的其他内容") {
                NavigationLink(ActionPlace.home.title) { QuickActionEditor(place: .home) }
                NavigationLink("首页常用服务") { PinEditor() }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("首页卡片")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ card: HomeCard, isShown: Bool) -> some View {
        HStack(spacing: 12) {
            Button { withAnimation { model.toggle(card) } } label: {
                Image(systemName: isShown ? "minus.circle.fill" : "plus.circle.fill").font(.title3).foregroundStyle(isShown ? .red : .green)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isShown ? "移出\(card.title)" : "添加\(card.title)")
            Image(systemName: card.symbol).foregroundStyle(Palette.accent).frame(width: 28)
            Text(card.title)
        }
    }
}
