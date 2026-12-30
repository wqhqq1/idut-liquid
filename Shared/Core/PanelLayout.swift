import Foundation

/// 以当前窗口的坐标划分两个内容区，折痕的 frame 已包含系统保留的间距。
struct PanelLayout {
    var leading: CGFloat
    var trailing: CGFloat
    var gap: CGFloat
    var sideBySide: Bool
    var topHeight: CGFloat?

    init(width: CGFloat, fold: CGRect?, accessibility: Bool, spacing: CGFloat = 16) {
        let available = max(0, width - 32)
        let column = min(480, max(0, (available - 20) / 2))
        let single = min(480, available)
        leading = single
        trailing = single
        sideBySide = false
        gap = spacing
        if let fold, fold.width > fold.height {
            // 桌面姿态。上半屏看图和操作，下半屏查明细。
            topHeight = max(0, fold.minY - 16)
            gap = max(spacing, fold.height)
        } else if let fold, fold.minX > 16, fold.maxX < width - 16 {
            leading = fold.minX - 16
            trailing = width - fold.maxX - 16
            gap = fold.width
            sideBySide = true
        } else if !accessibility && column >= 320 {
            leading = column
            trailing = column
            sideBySide = true
            gap = 20
        }
    }
}

/// 课表以日期为单位分到折痕两侧，周标题、课程块和当前时间线用同一个结果。
struct DayColumns {
    var width: CGFloat
    var days: Int
    var fold: CGRect?

    func range(_ day: Int) -> CGRect {
        let span = max(0, width)
        if let fold, fold.minX > 0, fold.maxX < span, days > 1 {
            let before = min(days - 1, max(1, Int((fold.midX / span * CGFloat(days)).rounded())))
            let left = fold.minX / CGFloat(before)
            let right = (span - fold.maxX) / CGFloat(days - before)
            if min(left, right) >= 38 {
                if day <= before { return CGRect(x: CGFloat(day - 1) * left, y: 0, width: left, height: 0) }
                return CGRect(x: fold.maxX + CGFloat(day - before - 1) * right, y: 0, width: right, height: 0)
            }
        }
        let column = span / CGFloat(max(1, days))
        return CGRect(x: CGFloat(day - 1) * column, y: 0, width: column, height: 0)
    }
}

extension DayColumns {
    static let trailingMargin: CGFloat = 6

    init(timetableWidth: CGFloat, days: Int, fold: CGRect?) {
        let span = max(0, timetableWidth - GridMetrics.rail - Self.trailingMargin)
        let gap = fold.flatMap { region -> CGRect? in
            guard region.height > region.width else { return nil }
            return region.offsetBy(dx: -GridMetrics.rail, dy: 0)
        }
        self.init(width: span, days: days, fold: gap)
    }
}
