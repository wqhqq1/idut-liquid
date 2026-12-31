import AppIntents
import SwiftUI
import WidgetKit

struct SpendingWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.spending, intent: SpendingOptions.self, provider: ChartProvider<SpendingOptions>()) { entry in
            ChartTile(item: entry.items.first ?? .daily, data: entry.data, now: entry.date, wide: entry.wide, standalone: true)
                .containerBackground(for: .widget) { Palette.card }
                .widgetURL(AppLink.card.url)
        }
        .configurationDisplayName("玉兰卡支出")
        .description("长按编辑，切换日支出和年支出。年支出显示过去 12 个月的总额。轻点查看流水。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct DashboardWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.dashboard, intent: DashboardOptions.self, provider: ChartProvider<DashboardOptions>()) { entry in
            DashboardContent(data: entry.data, now: entry.date, items: entry.items, buttons: entry.buttons)
                .containerBackground(for: .widget) { Palette.card }
        }
        .configurationDisplayName("校园看板")
        .description("自由组合四格图表和信息，底部可放四个快捷按钮。")
        .supportedFamilies([.systemLarge])
    }
}

private struct ChartEntry: TimelineEntry {
    var date: Date
    var data: ChartData
    var items: [DashboardItem]
    var buttons: [WidgetButton]
    var wide: Bool
}

private struct ChartProvider<Options: WidgetConfigurationIntent & ChartOptions>: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ChartEntry {
        ChartEntry(date: .now, data: .sample(at: .now), items: context.family == .systemLarge ? DashboardItem.usual : [.daily],
                   buttons: WidgetButton.usual, wide: context.family == .systemMedium)
    }

    func snapshot(for configuration: Options, in context: Context) async -> ChartEntry {
        entry(configuration, context, saved: SharedStore().load(), now: .now)
    }

    private func entry(_ options: Options, _ context: Context, saved: WidgetSnapshot?, now: Date) -> ChartEntry {
        let items = options.items
        let data: ChartData
        if saved?.isDemo == true || (context.isPreview && saved == nil) {
            data = .sample(at: now)
        } else if let saved {
            data = ChartData(snapshot: saved, history: items.contains(.daily) || items.contains(.annual) ? .load() : SpendingHistory(),
                             power: items.contains(.power) || items.contains(.powerLeft) ? PowerLog().load() : [],
                             traffic: items.contains(.traffic) || items.contains(.fee) ? TrafficLog().load() : [])
        } else {
            data = ChartData(snapshot: WidgetSnapshot(), history: SpendingHistory(), power: [], traffic: [])
        }
        return ChartEntry(date: now, data: data, items: items, buttons: options.buttons, wide: context.family == .systemMedium)
    }

    func timeline(for configuration: Options, in context: Context) async -> Timeline<ChartEntry> {
        let items = configuration.items, log = ReloadLog()
        let kind = context.family == .systemLarge ? WidgetKind.dashboard : WidgetKind.spending
        let widget = ReloadLog.waterName(kind, "\(context.family)")
        let quick = log.isForWater()
        let next = WidgetSnapshot.nextRefresh(after: .now)
        if !quick {
            if items.contains(where: { $0 != .none && $0.destination == .card }) {
                _ = await BalanceFeed.shared.latest(isAutomatic: log.begin(.balance, widget: widget, next: next))
                if items.contains(.annual) { await MonthlyFeed.shared.fillOneMonth() }
            }
            if items.contains(where: { $0.destination == .electricity }) {
                _ = await ElectricityFeed.shared.latest(isAutomatic: log.begin(.electricity, widget: widget, next: next))
            }
            if items.contains(where: { $0.destination == .network }) {
                _ = await NetworkFeed.shared.latest(isAutomatic: log.begin(.network, widget: widget, next: next))
            }
            if items.contains(.sports) {
                _ = await SportsFeed.shared.latest(isAutomatic: log.begin(.sports, widget: widget, next: next))
            }
        }
        let saved = SharedStore().load(), now = Date.now
        if kind == WidgetKind.dashboard { log.drew(saved?.waterShownUntil, on: widget) }
        let refresh = quick ? WidgetSnapshot.nextRefresh(after: now, readAt: saved?.moneyReadAt) : WidgetSnapshot.nextRefresh(after: now)
        var first = entry(configuration, context, saved: saved, now: now)
        var entries = [first]
        let changes = [WaterCode.endOfDay(now), saved?.waterNotice?.endsAt, saved?.waterShownUntil].compactMap { $0 }
        for date in Set(changes).sorted() where date > now && date <= refresh {
            first.date = date
            entries.append(first)
        }
        return Timeline(entries: entries, policy: .after(refresh))
    }
}

/// 只有选了年支出才补历史，每轮最多读一个月。应用里打开玉兰卡可一次补齐。
private actor MonthlyFeed {
    static let shared = MonthlyFeed()
    private var lastRead = Date.distantPast

    func fillOneMonth() async {
        let now = Date.now, store = KeychainStore(.widget)
        guard now.timeIntervalSince(lastRead) >= WidgetSnapshot.refreshInterval - 60,
              SharedStore().load()?.isDemo == false,
              let range = SpendingHistory.load().missing(at: now).first else { return }
        lastRead = now
        guard let client = await SchoolClient.forWidget(store),
              let list = try? await client.cardTrades(from: range.start, to: range.end),
              store.loadSession() != nil, SharedStore().load()?.isDemo == false else { return }
        SpendingHistory.save(list, in: range, now: now)
    }
}
