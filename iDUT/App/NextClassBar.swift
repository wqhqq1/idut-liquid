import SwiftUI

/// 标签栏上方的课程条。它由系统画成液态玻璃，标签栏收起时会并进去。
struct NextClassBar: View {
    var model: AppModel
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = AppClock.adjust(context.date)
            let state = BarState(model: model, now: now)
            Button {
                if state.canRetry { Task { await model.refreshTimetable() } }
                model.tab = .timetable
            } label: {
                HStack(spacing: 12) {
                    BarIndicator(state: state)
                    if placement == .inline {
                        Text(state.compact).font(.footnote.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(state.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            if let detail = state.detail {
                                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 8)
                        if let trailing = state.trailing {
                            Text(trailing)
                                .font(.footnote.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct BarIndicator: View {
    var state: BarState

    var body: some View {
        ZStack {
            if let progress = state.progress {
                Circle().stroke(.quaternary, lineWidth: 3)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Palette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            } else {
                Image(systemName: state.symbol).font(.body.weight(.semibold)).foregroundStyle(Palette.accent)
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}

@MainActor
private struct BarState {
    var title: String
    var detail: String?
    var trailing: String?
    var compact: String
    var symbol = "book.closed.fill"
    var progress: Double?
    var canRetry = false

    init(model: AppModel, now: Date) {
        guard let table = model.timetable.value else {
            if model.timetable.isLoading {
                self.init(title: "正在读取课表", symbol: "arrow.triangle.2.circlepath")
            } else {
                self.init(title: "课表还没读到", detail: "点这里再试一次", symbol: "exclamationmark.circle")
                canRetry = true
            }
            return
        }
        guard let session = table.currentOrNext(after: now) else {
            self.init(title: "接下来一周没有课", symbol: "sun.max.fill")
            return
        }
        let name = session.meeting.name
        let place = session.meeting.room ?? "地点未公布"
        if session.start <= now {
            let left = max(1, Int((session.end.timeIntervalSince(now) / 60).rounded(.up)))
            let remaining = left > 60 ? "\(SchoolCalendar.time(session.end)) 下课" : "还有 \(left) 分钟"
            self.init(title: name, detail: "正在上课 · \(place)", trailing: remaining, compact: "\(name) · \(remaining)")
            progress = now.timeIntervalSince(session.start) / max(1, session.end.timeIntervalSince(session.start))
            return
        }
        let time = SchoolCalendar.time(session.start)
        let day = SchoolCalendar.relativeDay(session.start, now: now)
        if day == "今天" {
            let wait = Int((session.start.timeIntervalSince(now) / 60).rounded(.up))
            let text = wait < 60 ? "\(wait) 分钟后" : time
            self.init(title: name, detail: "下一节 · \(time) · \(place)", trailing: wait < 60 ? text : nil, compact: "\(name) · \(text)")
        } else {
            self.init(title: name, detail: "\(day) \(time) · \(place)", compact: "\(day) \(time) \(name)")
        }
    }

    private init(title: String, detail: String? = nil, trailing: String? = nil, compact: String? = nil, symbol: String = "book.closed.fill") {
        self.title = title
        self.detail = detail
        self.trailing = trailing
        self.compact = compact ?? title
        self.symbol = symbol
    }
}
