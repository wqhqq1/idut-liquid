import AppIntents
import SwiftUI
import WidgetKit

/// 一圈跑道。从终点线出发，和真的跑步一样逆时针往前走。
struct Track: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let left = CGPoint(x: rect.minX + radius, y: rect.midY), right = CGPoint(x: rect.maxX - radius, y: rect.midY)
        var path = Path()
        path.move(to: CGPoint(x: right.x, y: rect.midY + radius))
        path.addArc(center: right, radius: radius, startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
        path.addLine(to: CGPoint(x: left.x, y: rect.midY - radius))
        path.addArc(center: left, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(-270), clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// 用跑道画的进度，次数写在操场中间。
struct TrackGauge<Label: View>: View {
    var progress: Double
    var lineWidth: CGFloat
    @ViewBuilder var label: Label

    /// 跑道的砖红色。
    static var clay: Color { Palette.dynamic(light: UIColor(red: 0.80, green: 0.33, blue: 0.20, alpha: 1), dark: UIColor(red: 0.95, green: 0.48, blue: 0.33, alpha: 1)) }

    var body: some View {
        ZStack {
            Track().stroke(Self.clay.opacity(0.2), lineWidth: lineWidth)
            Track().trim(from: 0, to: progress)
                .stroke(Self.clay, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .widgetAccentable()
            label.padding(lineWidth)
        }
        .padding(lineWidth / 2)
    }
}

/// 体育打卡小组件的内容。
struct SportsWidgetContent: View {
    var count: SportsCount?
    var now: Date
    var family: WidgetFamily
    /// 看板格子整体是跳转链接，里面不再嵌套刷新按钮。
    var inDashboard = false

    var body: some View {
        if let count {
            switch family {
            case .accessoryInline: line(count)
            case .accessoryCircular: circle(count)
            case .accessoryRectangular: rectangle(count)
            case .systemMedium: medium(count)
            default: small(count)
            }
        } else {
            WidgetNotice(family: family, symbol: "figure.run", title: "暂无打卡次数")
        }
    }

    private func small(_ count: SportsCount) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("体育打卡").font(.subheadline.weight(.semibold))
                Spacer()
                if !inDashboard { refresh }
            }
            Spacer(minLength: inDashboard ? 2 : 6)
            TrackGauge(progress: count.progress, lineWidth: inDashboard ? 8 : 10) {
                SportsFigure(count: count, size: inDashboard ? 24 : 30)
            }
            .frame(maxWidth: .infinity)
            .frame(height: inDashboard ? 52 : 66)
            Spacer(minLength: inDashboard ? 2 : 6)
            Text(count.leftText).font(.caption.weight(.semibold))
            Text(updated(count)).font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func medium(_ count: SportsCount) -> some View {
        HStack(spacing: inDashboard ? 14 : 20) {
            VStack(alignment: .leading, spacing: 0) {
                Text("体育打卡").font(.subheadline.weight(.semibold)).frame(height: inDashboard ? 20 : 30)
                Spacer(minLength: 4)
                TrackGauge(progress: count.progress, lineWidth: inDashboard ? 9 : 11) {
                    SportsFigure(count: count, size: inDashboard ? 28 : 32)
                }
                .frame(height: inDashboard ? 64 : 76)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(count.leftText).font(.subheadline.weight(.semibold))
                    Spacer()
                    if !inDashboard { refresh }
                }
                Spacer(minLength: 4)
                if let runs = count.runs {
                    VStack(spacing: inDashboard ? 3 : 5) {
                        part("健身长跑", "figure.run", runs)
                        part("体育社团", "person.3.fill", count.clubs ?? 0)
                        part("体育竞赛", "trophy.fill", count.contests ?? 0)
                    }
                    Spacer(minLength: 4)
                }
                Text(updated(count)).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func part(_ title: String, _ symbol: String, _ times: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.caption2).foregroundStyle(TrackGauge<EmptyView>.clay).frame(width: 20).widgetAccentable()
            Text(title).font(.caption)
            Spacer(minLength: 4)
            Text("\(times) 次").font(.caption.weight(.semibold)).monospacedDigit()
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var refresh: some View {
        Button(intent: RefreshSportsIntent()) {
            Image(systemName: "arrow.clockwise").font(.footnote.weight(.semibold)).frame(width: 30, height: 30).background(.fill.tertiary, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("刷新打卡次数")
    }

    /// 时间上方的一行不能改字号，放不下时换短一点的说法。
    private func line(_ count: SportsCount) -> some View {
        ViewThatFits(in: .horizontal) {
            Label("体育打卡 \(count.done)/\(count.required)", systemImage: "figure.run")
            Label("打卡 \(count.done)/\(count.required)", systemImage: "figure.run")
            Label("\(count.done)/\(count.required)", systemImage: "figure.run")
        }
    }

    private func circle(_ count: SportsCount) -> some View {
        Gauge(value: count.progress) {
            Image(systemName: "figure.run")
        } currentValueLabel: {
            Text("\(count.done)").font(.system(.title3, design: .rounded).weight(.semibold)).lockFigure()
        }
        .gaugeStyle(.accessoryCircular)
        .lockRound()
        .accessibilityElement()
        .accessibilityLabel("体育打卡 \(count.done) 次，要求 \(count.required) 次")
    }

    private func rectangle(_ count: SportsCount) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("体育打卡", systemImage: "figure.run").font(.caption.weight(.medium)).lockEdge()
            Text("\(count.done)/\(count.required) 次").font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit().lockFigure().widgetAccentable()
            LockBar(progress: count.progress).padding(.bottom, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lockRow()
    }

    private func updated(_ count: SportsCount) -> String {
        let day = SchoolCalendar.days(from: count.readAt, to: now) == 0 ? "" : SchoolCalendar.monthDay(count.readAt) + " "
        return "\(day)\(SchoolCalendar.time(count.readAt)) 更新"
    }
}

/// 操场中间的数字：大的是完成了几次，小的是要求几次。
struct SportsFigure: View {
    var count: SportsCount
    var size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("\(count.done)").font(.system(size: size, weight: .bold, design: .rounded)).contentTransition(.numericText())
            Text("/\(count.required)").font(.system(size: size * 0.46, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}
