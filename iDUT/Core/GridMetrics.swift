import Foundation

/// 格子里每一节的位置。上午、下午、晚上之间留一点空。
struct GridMetrics {
    var slots: [TimeSlot]
    var unit: CGFloat
    static let rail: CGFloat = 44
    static let pause: CGFloat = 12

    private func pauses(before index: Int) -> CGFloat {
        CGFloat(slots.indices.dropFirst().filter { $0 <= index && slots[$0].start - slots[$0 - 1].end >= 40 }.count) * Self.pause
    }

    private func position(_ number: Int) -> Int { slots.firstIndex { $0.index == number } ?? 0 }

    func top(_ number: Int) -> CGFloat {
        let index = position(number)
        return CGFloat(index) * unit + pauses(before: index)
    }

    func height(from start: Int, to end: Int) -> CGFloat { top(end) + unit - top(start) }

    var total: CGFloat { CGFloat(slots.count) * unit + pauses(before: slots.count - 1) }

    /// 某个钟点对应的高度；课间和休息时间按比例落在两节之间。
    func offset(minute: Int) -> CGFloat? {
        guard let first = slots.first, let last = slots.last, minute >= first.start, minute <= last.end else { return nil }
        for (index, slot) in slots.enumerated() {
            if minute <= slot.end {
                let base = top(slot.index)
                if minute >= slot.start { return base + unit * CGFloat(minute - slot.start) / CGFloat(max(1, slot.end - slot.start)) }
                let previous = slots[index - 1]
                let gapTop = top(previous.index) + unit
                return gapTop + (base - gapTop) * CGFloat(minute - previous.end) / CGFloat(max(1, slot.start - previous.end))
            }
        }
        return nil
    }
}
