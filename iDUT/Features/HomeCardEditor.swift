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
                Text("已显示（\(model.homeCards.count)）")
            } footer: {
                Text("拖动右侧把手调整顺序。玉兰卡和考试相邻时并排显示。")
            }
            let hidden = HomeCard.allCases.filter { !model.homeCards.contains($0) }
            if !hidden.isEmpty {
                Section("未显示") { ForEach(hidden) { row($0, isShown: false) } }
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
