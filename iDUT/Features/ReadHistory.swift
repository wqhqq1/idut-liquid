import SwiftUI
import UIKit

/// 小组件什么时候来取过内容。分清“系统没来叫”和“来了但没读到”。
struct WidgetReadHistory: View {
    var source: ReloadLog.Source
    @Environment(\.scenePhase) private var scenePhase
    @State private var record = ReloadLog.Record()
    @State private var visits: [(widget: String, visit: ReloadLog.Visit)] = []
    @State private var isSavingPower = false
    @State private var refreshes = true
    @State private var shortcut: ReloadLog.Shortcut?

    var body: some View {
        List {
            if source == .balance {
                Section("快捷指令") {
                    LabeledContent("刷新小组件", value: shortcut.map { shortcutTime($0.at) } ?? "暂无记录")
                    if let shortcut { Text(shortcut.status.rawValue).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            Section {
                if visits.isEmpty { Text("尚未添加此类小组件").foregroundStyle(.secondary) }
                ForEach(visits, id: \.widget) { widget, visit in
                    DisclosureGroup {
                        ForEach(Array((visit.recent ?? []).enumerated()), id: \.offset) { _, arrival in
                            LabeledContent(moment(arrival.at), value: arrival.isAutomatic ? "自动" : "应用或按钮").font(.subheadline)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Self.title(widget))
                            Text(state(visit)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("更新请求")
            } footer: {
                Text("小组件每 20 分钟请求更新一次，0:00 至 6:00 暂停，实际时间由系统决定。")
            }
            Section {
                LabeledContent("后台 App 刷新", value: refreshes ? "开" : "关")
                LabeledContent("低电量模式", value: isSavingPower ? "开" : "关")
            } header: {
                Text("系统设置")
            } footer: {
                Text("关闭后台 App 刷新或开启低电量模式后，小组件更新会减少。")
            }
            Section {
                if let problem = record.problem { Text(problem).font(.subheadline).foregroundStyle(Palette.warning) }
                if record.times.isEmpty { Text("暂无").foregroundStyle(.secondary) }
                ForEach(record.times, id: \.self) { time in
                    LabeledContent(SchoolCalendar.monthDay(time), value: SchoolCalendar.time(time))
                }
            } header: {
                Text("自动更新")
            } footer: {
                Text("仅统计小组件的自动更新，不含打开应用或轻点按钮触发的更新。")
            }
        }
        .monospacedDigit()
        .navigationTitle("\(source.title)自动更新")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ShareLink(item: report) } }
        .onAppear(perform: read)
        .onChange(of: scenePhase) { _, phase in if phase == .active { read() } }
    }

    private func read() {
        let log = ReloadLog()
        #if DEBUG
        // 模拟器桌面上没有小组件，截图时放几条假的。
        if UserDefaults.standard.string(forKey: Preference.startPage) == HomePage.widgetReads.rawValue, visits.isEmpty {
            for minutes in [95.0, 52, 31, 12] {
                let time = Date.now.addingTimeInterval(-minutes * 60)
                for widget in ["home.systemMedium", "lock.accessoryRectangular"] where log.begin(source, widget: widget, at: time, next: time + 600) {
                    if widget.hasPrefix("home") { log.add(source, at: time, problem: nil) }
                }
            }
        }
        #endif
        (record, visits) = (log.record(source), log.visits(source))
        if source == .balance { shortcut = log.lastShortcut }
        isSavingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        refreshes = UIApplication.shared.backgroundRefreshStatus == .available
    }

    private func state(_ visit: ReloadLog.Visit) -> String {
        let last = "上次 \(moment(visit.at))"
        guard visit.next < .distantFuture else { return last }
        return last + (visit.next > .now ? "，下次不早于 \(SchoolCalendar.time(visit.next))" : "，原定 \(SchoolCalendar.time(visit.next))，等待系统安排")
    }

    private func moment(_ date: Date) -> String {
        (SchoolCalendar.days(from: date, to: .now) == 0 ? "" : SchoolCalendar.monthDay(date) + " ") + SchoolCalendar.time(date)
    }

    private func shortcutTime(_ date: Date) -> String {
        moment(date) + String(format: ":%02d", SchoolCalendar.calendar.component(.second, from: date))
    }

    /// 发给别人看的文字版，只包含时间、运行状态和故障说明。
    private var report: String {
        var lines = ["\(source.title)自动更新", "后台 App 刷新：\(refreshes ? "开" : "关")，低电量模式：\(isSavingPower ? "开" : "关")"]
        if let shortcut { lines.append("快捷指令 \(shortcutTime(shortcut.at))，\(shortcut.status.rawValue)") }
        for (widget, visit) in visits {
            lines.append("\(Self.title(widget))：\(state(visit))")
            lines += (visit.recent ?? []).map { "  \(moment($0.at)) \($0.isAutomatic ? "自动" : "应用或按钮")" }
        }
        lines.append("自动更新时间：" + (record.times.isEmpty ? "没有" : record.times.map(moment).joined(separator: "、")))
        if let problem = record.problem { lines.append(problem) }
        return lines.joined(separator: "\n")
    }

    private static func title(_ widget: String) -> String {
        let sizes = [
            "systemSmall": "主屏幕小号", "systemMedium": "主屏幕中号", "systemLarge": "主屏幕大号",
            "accessoryInline": "锁屏时间上方", "accessoryCircular": "锁屏圆形", "accessoryRectangular": "锁屏长方形",
        ]
        let size = widget.split(separator: ".").last.map(String.init) ?? widget
        return (sizes[size] ?? size) + (widget.hasPrefix(BalancePlace.protected.rawValue + ".") ? "（数据保护）" : "")
    }
}

/// 最近几次读打卡次数的经过。
struct SportsReadHistory: View {
    @Environment(AppModel.self) private var model
    @State private var attempts: [SportsAttempt] = []

    var body: some View {
        List {
            if attempts.isEmpty { Text("暂无记录").foregroundStyle(.secondary) }
            ForEach(attempts) { attempt in
                Section {
                    ForEach(Array(attempt.steps.enumerated()), id: \.offset) { _, step in
                        LabeledContent { Text(Self.seconds(step.after)) } label: { Text(step.text).font(.subheadline) }
                    }
                } header: {
                    HStack {
                        Text(Self.moment(attempt.at))
                        Spacer()
                        Text(attempt.isDone ? "成功" : "失败").foregroundStyle(attempt.isDone ? Palette.action : Palette.warning)
                    }
                } footer: {
                    if let problem = attempt.problem { Text(problem) }
                }
            }
        }
        .monospacedDigit()
        .navigationTitle("体育打卡读取记录")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ShareLink(item: report).disabled(attempts.isEmpty) } }
        .onAppear { attempts = model.sportsHistory.attempts }
        .onChange(of: model.sports.isLoading) { attempts = model.sportsHistory.attempts }
    }

    /// 发给别人看的文字版。里面没有次数、学号和凭据。
    private var report: String {
        attempts.map { attempt in
            let steps = attempt.steps.map { "  \(Self.seconds($0.after)) \($0.text)" }
            return (["\(Self.moment(attempt.at)) \(attempt.isDone ? "成功" : "失败")"] + steps + [attempt.problem].compactMap { $0 }).joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }

    private static func seconds(_ value: TimeInterval) -> String { String(format: "%.1f 秒", value) }
    private static func moment(_ date: Date) -> String { "\(SchoolCalendar.monthDay(date)) \(SchoolCalendar.time(date))" }
}

extension SportsHistory {
    /// 演示模式里看的样子。
    static var sample: SportsHistory {
        let now = AppClock.now
        func attempt(_ minutes: Double, _ steps: [(TimeInterval, String)]) -> SportsAttempt {
            SportsAttempt(at: now.addingTimeInterval(-minutes * 60), steps: steps.map { .init(after: $0.0, text: $0.1) }, isDone: true)
        }
        return SportsHistory(attempts: [
            attempt(1, [(0.8, "沿用上次登录，读取成功")]),
            attempt(130, [
                (0.6, "沿用上次登录，读取失败：WebVPN 登录已过期（302）"), (3.1, "已通过 WebVPN"), (5.4, "已从学校入口进入平台"),
                (10.9, "停在 webvpn.dlut.edu.cn #/login"), (10.9, "第 1 次失败：体育平台登录失败"),
                (12.0, "已通过 WebVPN"), (13.2, "已从学校入口进入平台"), (16.9, "已获取数据"),
            ]),
        ])
    }
}
