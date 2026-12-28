import SwiftUI

/// 开合时只调整同一组卡片的位置，让图表探针、打开的课程详情和按钮弹窗保留在原来的视图上。
struct HomeCardLayout: Layout {
    var cards: [HomeCard]
    var accessibility: Bool
    var fold: CGRect?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 340
        return CGSize(width: width, height: layout(width: width, subviews: subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = layout(width: bounds.width, subviews: subviews, origin: bounds.origin)
    }

    private func layout(width: CGFloat, subviews: Subviews, origin: CGPoint? = nil) -> CGFloat {
        var height: CGFloat = 0
        for column in HomeColumn.arrange(cards, width: width, accessibility: accessibility, fold: fold) {
            var y: CGFloat = 0
            var previous: [HomeCard] = []
            for row in column.rows {
                if !previous.isEmpty {
                    y += (previous + row).contains(where: \.isSection) ? 28 : 12
                }
                let tileWidth = row.count == 1 ? column.width : (column.width - 12) / 2
                let proposal = ProposedViewSize(width: tileWidth, height: nil)
                let tiles = row.compactMap { cards.firstIndex(of: $0) }.map { subviews[$0] }
                let rowHeight = tiles.map { $0.sizeThatFits(proposal).height }.max() ?? 0
                if let origin {
                    for (index, tile) in tiles.enumerated() {
                        let x = column.x + CGFloat(index) * (tileWidth + 12)
                        tile.place(at: CGPoint(x: origin.x + x, y: origin.y + y), anchor: .topLeading,
                                   proposal: ProposedViewSize(width: tileWidth, height: rowHeight))
                    }
                }
                y += rowHeight
                previous = row
            }
            height = max(height, y)
        }
        return height
    }
}
