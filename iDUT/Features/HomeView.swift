import SwiftUI
import UIKit

struct HomeView: View {
    @State private var atTop = true
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var bindable = model
        NavigationStack(path: $bindable.homePath) {
            GeometryReader { proxy in
                // 顶部由系统为 ScrollView 留出导航栏和状态栏的安全区。
                // 只有 Duo 的侧边栏需要横向延伸和单独的触控保护。
                let isPad = UIDevice.current.userInterfaceIdiom == .pad
                let insets = proxy.safeAreaInsets
                let margins = isPad ? EdgeInsets(top: insets.top, leading: 0, bottom: 0, trailing: 0) : insets
                let horizontalFold = proxy.activeFold.flatMap { $0.width > $0.height ? $0 : nil }
                page(insets: margins, width: proxy.size.width, isPad: isPad, horizontalFold: horizontalFold)
                    .ignoresSafeArea(.container, edges: isPad ? [] : .horizontal)
            }
            .navigationTitle("首页")
            .toolbarBackground(.hidden, for: .navigationBar)
            .softTopEdge()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                if model.mode == .demo {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("登录", systemImage: "person.crop.circle.badge.plus") { model.isSigningIn = true }.tint(Color.primary)
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("刷新", systemImage: "arrow.clockwise") { Task { await model.refreshAll() } }
                            .tint(Color.primary)
                            .disabled(model.timetable.isLoading)
                    }
                }
            }
            .navigationDestination(for: HomePage.self) { page in
                switch page {
                case .exams: ExamsView()
                case .card: CardView()
                case .baths: BathroomView()
                case .network: NetworkView()
                case .electricity: ElectricityView()
                case .lowBalance: LowBalanceView()
                case .about: AboutView()
                case .widgets: WidgetGuide()
                case .shortcuts: QuickActionEditor(place: .icon)
                case .homeActions: QuickActionEditor(place: .home)
                case .homeCards: HomeCardEditor()
                case .sportsReads: SportsReadHistory()
                case .widgetReads: WidgetReadHistory(source: .balance)
                case .sports: SportsView()
                case .reminders: ExamReminderView()
                case .classIsland: ClassIslandView()
                }
            }
        }
    }

    private func page(insets: EdgeInsets, width: CGFloat, isPad: Bool, horizontalFold: CGRect?) -> some View {
        TimelineView(.everyMinute) { context in
            let now = AppClock.adjust(context.date)
            ScrollView {
                VStack(spacing: 0) {
                    HomeHeader(now: now, insets: insets, width: width, isPad: isPad,
                               minimumHeight: horizontalFold?.minY ?? 0)
                    content(now: now)
                        .padding(.horizontal, 16)
                        .padding(.top, max(20, horizontalFold?.height ?? 0))
                        .padding(.bottom, 24)
                        .frame(maxWidth: 1100)
                        .padding(.leading, insets.leading)
                        .padding(.trailing, insets.trailing)
                }
            }
            .defaultScrollAnchor(UserDefaults.standard.bool(forKey: Preference.startAtBottom) ? .bottom : nil)
            .scrollEdgeEffectHidden(atTop, for: .top)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                // 内容起点要包括系统 inset，下拉刷新时也保持清晰。
                geometry.contentOffset.y + geometry.contentInsets.top <= 0.5
            } action: { _, isAtTop in
                atTop = isAtTop
            }
            .background(Palette.page)
            .refreshable { await model.pullToRefresh { await $0.refreshAll() } }
        }
    }

    /// 卡片的顺序由用户定。宽屏分两栏，窄屏一栏。
    @ViewBuilder
    private func content(now: Date) -> some View {
        VStack(spacing: 28) {
            HomeCardLayout(cards: model.homeCards, accessibility: typeSize.isAccessibilitySize, fold: fold) {
                ForEach(model.homeCards) { card in
                    interactiveTile(card, now: now).frame(maxWidth: .infinity)
                }
            }
            .onGeometryChange(for: CGRect?.self) { proxy in
                if let region = proxy.activeFold, region.height > region.width {
                    // 只关心横向范围，滚动不应反复触发布局。
                    return CGRect(x: region.minX, y: 0, width: region.width, height: 0)
                }
                return nil
            } action: { fold = $0 }
            Button("编辑首页", systemImage: "slider.horizontal.3") { model.homePath.append(.homeCards) }
                .buttonStyle(.glass)
                .font(.subheadline.weight(.medium))
        }
    }

    @State private var fold: CGRect?

    @ViewBuilder
    private func interactiveTile(_ card: HomeCard, now: Date) -> some View {
        if card == .trends {
            // 长按留给图表探针。
            tile(card, now: now)
        } else {
            tile(card, now: now)
                .contentShape(.contextMenuPreview, .rect(cornerRadius: 24, style: .continuous))
                .contextMenu {
                    Button("编辑首页", systemImage: "slider.horizontal.3") { model.homePath.append(.homeCards) }
                    Button("移出首页", systemImage: "minus.circle", role: .destructive) { withAnimation { model.toggle(card) } }
                }
        }
    }

    @ViewBuilder
    private func tile(_ card: HomeCard, now: Date) -> some View {
        switch card {
        case .trends: HomeTrends(now: now)
        case .today: TodaySection(now: now)
        case .balance: BalanceTile(now: now)
        case .exams: NextExamTile(now: now)
        case .network: NetworkTile(now: now)
        case .electricity: ElectricityTile(now: now)
        case .sports: SportsTile(now: now)
        case .services: PinnedSection()
        }
    }
}

// MARK: 顶部

private struct HomeHeader: View {
    var now: Date
    var insets: EdgeInsets
    var width: CGFloat
    var isPad: Bool
    /// 桌面姿态让快捷按钮停在横向折痕上方。折痕坐标已相对安全区，无需再加顶栏高度。
    var minimumHeight: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var height: CGFloat = 236

    var body: some View {
        if isPad {
            header
        } else {
            header.sideRails(insets, extendingTopBy: insets.top)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(greeting)
                    .font(.largeTitle.weight(.bold))
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(dateLine).font(.headline.weight(.medium)).opacity(0.92).minimumScaleFactor(0.75)
            }
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            .padding(.leading, sideMargin + insets.leading)
            .padding(.trailing, sideMargin + 92 + insets.trailing)
            .foregroundStyle(.white)
            Spacer(minLength: 12)
            if isPad {
                actions
            } else {
                actions
                    .safeAreaPadding(.leading, 20 + insets.leading)
                    .safeAreaPadding(.trailing, 20 + insets.trailing)
                    .scrollClipDisabled()
                    .railContentArea(insets)
            }
        }
        .padding(.top)
        .padding(.bottom, 20)
        .frame(maxWidth: isPad ? .infinity : 1100 + insets.leading + insets.trailing, alignment: .leading)
        .frame(maxWidth: .infinity)
        .frame(height: max(min(height, 380), minimumHeight))
        .background {
            // 只向上延展画布，不改文字和按钮的布局边界。
            HomeSky()
                .backgroundExtensionEffect(isEnabled: isPad)
                .padding(.top, -insets.top)
                .allowsHitTesting(false)
        }
    }

    // 宽屏上只收进首尾内容，滚动视图本身始终贴着两侧。
    private var sideMargin: CGFloat { isPad ? 20 + max(0, (width - 1100) / 2) : 20 }

    private var greeting: String { "\(DayPhase.greeting(now))，\(model.name)" }

    private var dateLine: String {
        var parts = ["\(SchoolCalendar.monthDay(now)) \(SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: now)))"]
        if let week = model.schedule?.week(on: now) { parts.append("第 \(week) 周") }
        if model.mode == .demo { parts.append("演示数据") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func chip(_ action: QuickAction) -> some View {
        if case .app(let own) = action.target, let sheet = own.sheet {
            SheetButton(sheet: sheet) { Label(action.title, systemImage: action.symbol) }
        } else {
            let isWater = action.target == .app(.waterCode), closes = isWater && model.isWaterShown
            Button(closes ? "关闭用水码" : action.title, systemImage: closes ? "xmark" : action.symbol) {
                // 用水码在首页就地申请，不用跳到玉兰卡页面。
                if isWater { Task { await model.toggleWaterCode() } } else { model.run(action.id) }
            }
            .disabled(isWater && model.isFetchingWaterCode)
        }
    }

    /// 这排不能放进 GlassEffectContainer，放进去系统就找不到按钮，付款码和充值的弹窗没法从按钮变形出来。
    private var actions: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(model.actions(in: .home)) { action in
                    chip(action).contextMenu {
                        #if DEBUG
                        if model.mode == .demo {
                            Button("预览网页分栏", systemImage: "rectangle.split.2x1") { model.web = .expiredLogin }
                        }
                        #endif
                        Button("编辑快捷按钮", systemImage: "slider.horizontal.3") { model.homePath.append(.homeActions) }
                        Button("移出首页", systemImage: "minus.circle", role: .destructive) { withAnimation { model.toggle(action, in: .home) } }
                    }
                }
                Button("编辑快捷按钮", systemImage: "slider.horizontal.3") { model.homePath.append(.homeActions) }
                    .labelStyle(.iconOnly)
            }
            // 海面上的蓝字看不清，换成随玻璃明暗变化的黑白字。
            .buttonStyle(.glass)
            .tint(Color.primary)
            .controlSize(.large)
            .padding(.vertical, 6)
            .padding(.horizontal, isPad ? sideMargin : 0)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: 今日课程

private struct TodaySection: View {
    var now: Date
    @Environment(AppModel.self) private var model
    @State private var selected: CourseMeeting?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "今日课程") {
                Button("整周课表") { model.tab = .timetable }
            }
            if let error = model.timetable.error {
                LoadIssue(error: error) { await model.refreshTimetable() }
            }
            if let table = model.schedule {
                let sessions = table.sessions(on: now)
                if sessions.isEmpty {
                    empty(table)
                } else {
                    VStack(spacing: 0) {
                        ForEach(sessions) { session in
                            Button { selected = session.meeting } label: {
                                SessionRow(session: session, tint: table.tint(for: session.meeting.name), now: now)
                            }
                            .buttonStyle(PressScale())
                            if session.id != sessions.last?.id { Divider().padding(.leading, 78) }
                        }
                    }
                    .card(padding: 6)
                }
            } else if model.timetable.isLoading {
                PlaceholderRows()
            }
        }
        .sheet(item: $selected) { CourseDetail(meeting: $0) }
    }

    private func empty(_ table: Timetable) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "sun.horizon.fill").font(.title2).foregroundStyle(Palette.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("今天没有课").font(.headline)
                if let next = table.currentOrNext(after: now) {
                    Text("\(SchoolCalendar.relativeDay(next.start, now: now)) \(SchoolCalendar.time(next.start)) \(next.meeting.name)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .card()
    }
}

struct SessionRow: View {
    var session: ClassSession
    var tint: Palette.Tint
    var now: Date

    @Environment(\.dynamicTypeSize) private var typeSize

    private var isPast: Bool { session.end <= now }
    private var isCurrent: Bool { session.start <= now && now < session.end }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(SchoolCalendar.time(session.start)).font(.subheadline.weight(.semibold))
                Text(SchoolCalendar.time(session.end)).font(.caption).foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .frame(minWidth: 46, alignment: .trailing)
            Capsule().fill(tint.solid).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(session.meeting.name).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                Text([session.meeting.room, session.meeting.teachers].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 4)
            // 特大字号时课程名更要紧，“上课中”由底部的课程条来说。
            if isCurrent && !typeSize.isAccessibilitySize {
                Text("上课中")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(tint.fill, in: .capsule)
            } else if isPast {
                Image(systemName: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    .accessibilityLabel("已结束")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .opacity(isPast ? 0.55 : 1)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct PlaceholderRows: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 4) {
                    Text("课程名称占位").font(.body)
                    Text("教学楼和老师占位文字").font(.subheadline)
                }
            }
        }
        .redacted(reason: .placeholder)
        .card()
        .accessibilityLabel("正在读取")
    }
}

// MARK: 余额、考试、校园网与体育打卡

/// 卡片最下面那行更新时间。
private func updateLine<Value>(_ content: Loadable<Value>, now: Date) -> String {
    if content.error != nil { return "更新失败" }
    guard let date = content.updatedAt else { return "" }
    return SchoolCalendar.days(from: date, to: now) == 0
        ? "\(SchoolCalendar.time(date)) 更新" : "\(SchoolCalendar.monthDay(date))更新"
}

private struct BalanceTile: View {
    var now: Date
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink(value: HomePage.card) {
            VStack(alignment: .leading, spacing: 8) {
                Label("玉兰卡", systemImage: "creditcard.fill").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let balance = model.balance.value {
                    BalanceText(amount: balance.amount, size: 30, low: model.isLow(.card) ? Palette.warning : nil)
                    Text("今日支出 " + spent).font(.subheadline.weight(.medium)).monospacedDigit()
                    Text(updateLine(model.balance, now: now)).font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(model.balance.isLoading ? "读取中" : "读取失败").font(.title3.weight(.semibold))
                    if model.balance.error != nil { Text("轻点查看原因").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .card()
        }
        .buttonStyle(PressScale())
    }

    private var spent: String {
        if let amount = model.trades.value?.spending?.amount(on: now) { return amount }
        return model.trades.isLoading ? "读取中" : model.trades.error == nil ? "待更新" : "读取失败"
    }
}

private struct NextExamTile: View {
    var now: Date
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink(value: HomePage.exams) {
            VStack(alignment: .leading, spacing: 8) {
                Label("考试", systemImage: "pencil.and.list.clipboard").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let exam = model.exams.value?.upcoming(at: now).first {
                    Text(countdown(exam)).font(.system(.title, design: .rounded, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(exam.courseName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else if model.exams.value != nil {
                    Text("暂无安排").font(.title3.weight(.semibold))
                } else {
                    Text(model.exams.isLoading ? "读取中" : "读取失败").font(.title3.weight(.semibold))
                    if model.exams.error != nil { Text("轻点查看原因").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .card()
        }
        .buttonStyle(PressScale())
    }

    private func countdown(_ exam: Exam) -> String {
        guard let days = exam.daysLeft(from: now) else { return exam.start == nil ? "时间待定" : "进行中" }
        switch days {
        case 0: return "今天"
        case 1: return "明天"
        default: return "\(days) 天后"
        }
    }
}

/// 进度条可能在首屏下面。第一次滚动到它时才展开，之后只跟随数据变化。
private struct HomeProgress<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @Environment(\.chartCycle) private var cycle
    @State private var revealed: Int?
    @ViewBuilder var content: (Double) -> Content

    private var animation: Animation? {
        guard !reduceMotion else { return nil }
        #if DEBUG
        // 模拟器截图时放慢，检查进度展开的中间状态。
        if UserDefaults.standard.bool(forKey: "slowHomeProgress") { return .linear(duration: 45) }
        #endif
        return .smooth(duration: 0.75)
    }

    var body: some View {
        content(reduceMotion || revealed == cycle ? 1 : 0)
            .onScrollVisibilityChange(threshold: 0.4) { visible = $0 }
            .task(id: visible ? cycle : nil) {
                guard visible, revealed != cycle else { return }
                // 可见性回调可能和初次布局在同一帧，先让空跑道和流量条画出来。
                if !reduceMotion {
                    try? await Task.sleep(for: .milliseconds(80))
                    guard !Task.isCancelled else { return }
                }
                withAnimation(animation) { revealed = cycle }
            }
            .transaction { if reduceMotion { $0.animation = nil } }
    }
}

private struct NetworkTile: View {
    var now: Date
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationLink(value: HomePage.network) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Label("校园网", systemImage: "wifi").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    if model.usage.value != nil { Text(model.usage.isLoading ? "正在更新" : updateLine(model.usage, now: now)).font(.caption).foregroundStyle(.secondary) }
                }
                if let usage = model.usage.value, usage.isCurrent(at: now) {
                    pair(NetworkFigure(usage: usage, size: 30)) {
                        Text(usage.paceText).font(.subheadline.weight(.medium)).foregroundStyle(usage.pace == .fine ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.warning))
                    }
                    HomeProgress { reveal in
                        PaceBar(usage: usage, now: now, reveal: reveal)
                    }
                    pair(Text(usage.isOver ? "已用 \(NetworkUsage.text(usage.usedGB)) GB" : "日均可用 \(NetworkUsage.text(usage.dailyGB(at: now))) GB")) {
                        if let fee = model.networkBalance {
                            let isLow = model.isLow(.network)
                            HStack(spacing: 4) {
                                Text(NetworkFeeText.line(fee, now: now)).lineLimit(1)
                                if isLow { LowMark(size: 14) }
                            }
                            .foregroundStyle(isLow ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(.primary))
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                } else {
                    Text(status).font(.title3.weight(.semibold))
                    if !model.usage.isLoading, model.usage.error != nil { Text("轻点查看原因").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .animation(.smooth, value: model.usage.value)
            .card()
        }
        .buttonStyle(PressScale())
        .accessibilityElement(children: .combine)
    }

    /// 两句话分在左右两头，特大字号时上下排。
    private func pair<Second: View>(_ first: some View, @ViewBuilder _ second: () -> Second) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            first.frame(maxWidth: .infinity, alignment: .leading)
            second().layoutPriority(1)
        }
        .minimumScaleFactor(0.8)
    }

    private var status: String {
        if model.usage.isLoading { return "读取中" }
        if model.usage.error != nil { return "读取失败" }
        return model.usage.value == nil ? "尚未读取" : "本月待更新"
    }
}

private struct ElectricityTile: View {
    var now: Date
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationLink(value: HomePage.electricity) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Label("电费", systemImage: "bolt.fill").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    if model.electricity.value != nil { Text(model.electricity.isLoading ? "正在更新" : updateLine(model.electricity, now: now)).font(.caption).foregroundStyle(.secondary) }
                }
                if let power = model.electricity.value {
                    let use = PowerUse(model.powerReadings, now: now), isLow = model.isLow(.electricity)
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 16))
                    layout {
                        VStack(alignment: .leading, spacing: 6) {
                            PowerFigure(power: power, size: 30, isLow: isLow)
                            Text([PowerText.days(power, use), PowerText.perDay(use)].compactMap { $0 }.joined(separator: " · ")).font(.subheadline.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        DailyBars(days: use.days, metric: .power, tint: isLow ? Palette.warning : Palette.power, animates: true).frame(width: 104, height: 48)
                    }
                } else {
                    Text(model.electricity.isLoading ? "读取中" : model.electricity.error == nil ? "尚未读取" : "读取失败").font(.title3.weight(.semibold))
                    if !model.electricity.isLoading, model.electricity.error != nil { Text("轻点查看原因").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .animation(.smooth, value: model.electricity.value)
            .card()
        }
        .buttonStyle(PressScale())
        .accessibilityElement(children: .combine)
    }
}

private struct SportsTile: View {
    var now: Date
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationLink(value: HomePage.sports) {
            // 特大字号时跑道放到文字下面，免得两边都挤。
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(spacing: 16))
            layout {
                VStack(alignment: .leading, spacing: 8) {
                    Label("体育打卡", systemImage: "figure.run").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    if let count = model.sports.value {
                        Text(count.leftText).font(.title3.weight(.semibold)).monospacedDigit()
                        Text(model.sports.isLoading ? "正在更新" : updateLine(model.sports, now: now)).font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(status).font(.title3.weight(.semibold))
                        Text(hint).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HomeProgress { reveal in
                    TrackGauge(progress: (model.sports.value?.progress ?? 0) * reveal, lineWidth: 10) {
                        if let count = model.sports.value { SportsFigure(count: count, size: 28) }
                    }
                    .frame(width: 140, height: 76)
                    .animation(.smooth, value: model.sports.value)
                }
            }
            .card()
        }
        .buttonStyle(PressScale())
        .accessibilityElement(children: .combine)
    }

    private var status: String {
        if model.sports.isLoading { return "读取中" }
        return model.sports.error == nil ? "尚未读取" : "读取失败"
    }

    private var hint: String {
        if model.sports.isLoading { return "首次登录约需十几秒" }
        return model.sports.error == nil ? "轻点读取" : "轻点查看原因"
    }
}

// MARK: 常用服务

private struct PinnedSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "常用服务") {
                Button("全部") { model.tab = .services }
            }
            if !model.pinnedServices.isEmpty {
                ServiceGrid(services: model.pinnedServices).card()
            } else if let error = model.services.error {
                LoadIssue(error: error) { await model.refreshServices() }
            } else {
                Text(model.services.isLoading ? "正在读取服务列表" : "在“服务”中长按图标即可添加")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            }
        }
    }
}
