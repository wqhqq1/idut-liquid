import SwiftUI
import WidgetKit

/// 小组件的样子和添加方法。预览用的就是小组件自己的界面，数据也是真的。
struct WidgetGuide: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Preference.alwaysShowsLockBalance) private var alwaysShowsLockBalance = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = AppClock.adjust(context.date)
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    #if DEBUG
                    if let kind = UserDefaults.standard.string(forKey: Preference.startWidgetButtons) {
                        if kind == "charts" { charts(now) } else { WidgetButtonSamples(kind: kind, now: now) }
                    }
                    #endif
                    if !SharedStore().isAvailable {
                        Label("当前签名不支持共享数据，小组件无法显示课表和余额。", systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(Palette.warning)
                            .card()
                    }
                    section("主屏幕", "长按主屏幕空白处，轻点“编辑”，再搜索“i大工”。小组件约每 20 分钟更新一次，0:00 至 6:00 暂停，实际时间由系统决定。\n\n长按已添加的玉兰卡、校园网、每日流量或电费小组件，轻点“编辑小组件”，可设置按钮。") {
                        HStack(spacing: 14) {
                            tile(.systemSmall) { schedule(.systemSmall, now) }
                            tile(.systemSmall, art: true) { balance(.systemSmall, now) }
                        }
                        HStack(spacing: 14) {
                            tile(.systemSmall) { network(.systemSmall, now) }
                            tile(.systemSmall) { sports(.systemSmall, now) }
                        }
                        tile(.systemMedium) { network(.systemMedium, now) }
                        HStack(spacing: 14) {
                            tile(.systemSmall) { network(.systemSmall, now, daily: true) }
                            tile(.systemSmall) { electricity(.systemSmall, now) }
                        }
                        tile(.systemMedium) { network(.systemMedium, now, daily: true) }
                        tile(.systemLarge) { network(.systemLarge, now) }
                        tile(.systemMedium) { electricity(.systemMedium, now) }
                        tile(.systemMedium) { sports(.systemMedium, now) }
                        tile(.systemMedium) { schedule(.systemMedium, now) }
                        tile(.systemMedium, art: true) { balance(.systemMedium, now) }
                        tile(.systemLarge) { schedule(.systemLarge, now) }
                    }
                    section("玉兰卡支出和校园看板", "长按“玉兰卡支出”可切换日支出和年支出。年支出显示过去 12 个月的总额，每根柱子代表一个月。长按“校园看板”可选择四格内容和底部按钮，同一行只选一项会自动铺满。") {
                        charts(now)
                    }
                    section("锁屏", "长按锁屏，轻点“自定”，再轻点时间下方的区域。锁屏底部的按钮也可换成用水码。\n\n" + lockHint) {
                        VStack(spacing: 14) {
                            HStack(spacing: 6) {
                                schedule(.accessoryCircular, now).frame(width: 64, height: 64)
                                balance(.accessoryCircular, now).frame(width: 64, height: 64)
                                CoveredBalance(family: .accessoryCircular).frame(width: 64, height: 64)
                                WaterCodeLockButton(isShown: model.isWaterShown).frame(width: 64, height: 64)
                                sports(.accessoryCircular, now).frame(width: 64, height: 64)
                            }
                            // 和锁屏上的格子一样大，字放不放得下在这里就能看出来。
                            HStack(spacing: 14) {
                                balance(.accessoryRectangular, now).frame(maxWidth: 160).frame(height: 72)
                                sports(.accessoryRectangular, now).frame(maxWidth: 160).frame(height: 72)
                            }
                            HStack(spacing: 14) {
                                network(.accessoryRectangular, now).frame(maxWidth: 160).frame(height: 72)
                                network(.accessoryCircular, now).frame(width: 64, height: 64).frame(maxWidth: 160)
                            }
                            HStack(spacing: 14) {
                                electricity(.accessoryRectangular, now).frame(maxWidth: 160).frame(height: 72)
                                electricity(.accessoryCircular, now).frame(width: 64, height: 64).frame(maxWidth: 160)
                            }
                            // 藏起数字时的两种样子：点一下显示，和系统遮住的。
                            HStack(spacing: 14) {
                                CoveredBalance(family: .accessoryRectangular).frame(maxWidth: 160).frame(height: 72)
                                BalanceWidgetContent(balance: BalanceEntry.blank.balance, now: now, family: .accessoryRectangular).redacted(reason: .placeholder).frame(maxWidth: 160).frame(height: 72)
                            }
                        }
                        .padding(.vertical, 18)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(.white)
                        .background(LinearGradient(colors: DayPhase.night.sky, startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 24, style: .continuous))
                        .environment(\.colorScheme, .dark)
                        Toggle("始终显示“玉兰卡余额”", isOn: $alwaysShowsLockBalance)
                            .card()
                            .onChange(of: alwaysShowsLockBalance) { model.publish() }
                    }
                    section("用水码", "设置常用浴室后，锁屏和 Apple Watch 上的横条表示占用比例。灵动岛收起后，圆环中心显示已占用的位置数。" + (model.waterCode == nil ? "图中用水码为示例。" : "")) {
                        let code = model.waterCode ?? DemoData.waterCode(now: now)
                        WaterCodeBanner(code: code, bath: model.baths.forActivity)
                            .background(Color(red: 0.05, green: 0.15, blue: 0.29), in: .rect(cornerRadius: 24, style: .continuous))
                        // 以手表智能叠放中 352 × 144 像素的卡片为参照，实际布局随系统给出的尺寸调整。
                        WaterCodeCompactCard(code: code, bath: model.baths.forActivity)
                            .frame(width: 176, height: 72)
                            .background(Color(white: 0.1), in: .rect(cornerRadius: 13, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.12)) }
                            .environment(\.colorScheme, .dark)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .padding(16)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.page)
            .defaultScrollAnchor(UserDefaults.standard.bool(forKey: Preference.startAtBottom) ? .bottom : nil)
        }
        .navigationTitle("小组件和灵动岛")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
    }

    /// 锁屏余额有两种，第二种锁着时藏不藏，要看这次签名带没带“数据保护”权限。
    private var lockHint: String {
        let state = if Provisioning.protectsBalance {
            "当前签名支持。"
        } else if Provisioning.allowsDataProtection {
            "描述文件支持，但签名时未写入，锁定时也会显示。"
        } else {
            "当前签名不支持，锁定时也会显示。"
        }
        return "“玉兰卡余额”轻点后显示 30 秒。“玉兰卡余额（数据保护）”解锁后直接显示，锁定时由系统隐藏，需要签名带有“数据保护”权限。\(state)"
    }

    private func schedule(_ family: WidgetFamily, _ now: Date) -> some View {
        ScheduleWidgetContent(table: model.schedule, now: now, family: family)
    }

    private func balance(_ family: WidgetFamily, _ now: Date) -> some View {
        BalanceWidgetContent(balance: model.balance.value, readAt: model.balance.updatedAt, spending: model.trades.value?.spending, network: model.network.value, electricity: model.electricity.value, limits: model.lowLimits, now: now, family: family)
    }

    private func section<Content: View>(_ title: String, _ hint: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text(hint).font(.footnote).foregroundStyle(.secondary)
            }
            content()
        }
    }

    private func sports(_ family: WidgetFamily, _ now: Date) -> some View {
        SportsWidgetContent(count: model.sports.value, now: now, family: family)
    }

    private func network(_ family: WidgetFamily, _ now: Date, daily: Bool = false) -> some View {
        NetworkWidgetContent(usage: model.usage.value, fee: model.networkBalance, readings: model.trafficReadings, daily: daily, limits: model.lowLimits, now: now, family: family)
    }

    private func electricity(_ family: WidgetFamily, _ now: Date) -> some View {
        ElectricityWidgetContent(power: model.electricity.value, readings: model.powerReadings, isLow: model.isLow(.electricity), now: now, family: family)
    }

    private func charts(_ now: Date) -> some View {
        let snapshot = WidgetSnapshot(balance: model.balance.value, spending: model.trades.value?.spending, sports: model.sports.value,
                                      network: model.network.value, usage: model.usage.value, electricity: model.electricity.value,
                                      waterShownUntil: model.isWaterShown ? WaterCode.endOfDay(now) : nil, limits: model.lowLimits)
        let data = ChartData(snapshot: snapshot, history: model.spendingHistory, power: model.powerReadings, traffic: model.trafficReadings)
        return VStack(spacing: 14) {
            tile(.systemLarge) {
                DashboardContent(data: data, now: now, items: DashboardItem.usual, buttons: [.payCode, .waterCode, .networkFee, .electricity])
            }
            HStack(spacing: 14) {
                tile(.systemSmall) { ChartTile(item: .daily, data: data, now: now, wide: false, standalone: true) }
                tile(.systemSmall) { ChartTile(item: .annual, data: data, now: now, wide: false, standalone: true) }
            }
            tile(.systemMedium) { ChartTile(item: .daily, data: data, now: now, wide: true, standalone: true) }
        }
    }

    private func tile<Content: View>(_ family: WidgetFamily, art: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(height: family == .systemLarge ? 376 : 170)
            .frame(maxWidth: .infinity)
            .background { if art { MagnoliaArt() } else { Palette.card } }
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
    }
}

#if DEBUG
/// 截图检查用：按钮选得多和少、网费快用完时，小组件排得下排不下。尺寸取小一号手机上的。
private struct WidgetButtonSamples: View {
    var kind: String
    var now: Date

    var body: some View {
        VStack(spacing: 14) {
            if kind == "sports" {
                DashboardContent(data: .sample(at: now), now: now, items: [.sports, .daily, .sports, .none],
                                 buttons: [.payCode, .waterCode, .networkFee, .electricity])
                    .padding(16)
                    .frame(width: 338, height: 354)
                    .background(Palette.card, in: .rect(cornerRadius: 26, style: .continuous))
                tile(338) { SportsWidgetContent(count: SampleData.sports(now: now), now: now, family: .systemMedium) }
            } else if kind == "network" {
                HStack(spacing: 14) {
                    tile(158) { network("3.20", offers: NetworkUsage.offersRecharge("3.20", always: false, whenLow: true, at: now), .systemSmall) }
                    tile(158) { network("36.50", offers: NetworkUsage.offersRecharge("36.50", always: false, whenLow: true, at: now), .systemSmall) }
                }
                tile(338) { network("3.20", offers: true, .systemMedium) }
                tile(338) { network("36.50", offers: false, .systemMedium) }
            } else if kind == "electricity" {
                HStack(spacing: 14) {
                    tile(158) { electricity("64.80", .systemSmall) }
                    tile(158) { electricity("8.20", .systemSmall) }
                }
                tile(338) { electricity("64.80", .systemMedium) }
                tile(338) { electricity("8.20", .systemMedium) }
            } else if kind == "low" {
                tile(338, art: true) { low(.systemMedium) }
                HStack(spacing: 14) {
                    tile(158, art: true) { low(.systemSmall) }
                    tile(158) { electricity("128.60", .systemSmall, offers: false, isNew: true) }
                }
                tile(338) { electricity("128.60", .systemMedium, isNew: true) }
            } else {
                tile(338, art: true) { balance([.payCode, .waterCode, .recharge, .networkFee]) }
                tile(338, art: true) { balance([.payCode, .waterCode, .recharge], showsWater: true) }
                HStack(spacing: 14) {
                    tile(158, art: true) { balance([], .systemSmall) }
                    tile(158, art: true) { balance([], .systemSmall, showsRecharge: false) }
                }
                tile(338, art: true) { balance([.recharge]) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 刚开始记的那天没有用量。
    private func electricity(_ left: String, _ family: WidgetFamily, offers: Bool = true, isNew: Bool = false) -> some View {
        ElectricityWidgetContent(
            power: Electricity(left: left, campus: "E002", readAt: now), readings: isNew ? [] : SampleData.readings(now: now), isLow: left == "8.20",
            offersRecharge: offers, now: now, family: family
        )
    }

    /// 三样都不足时的玉兰卡小组件。
    private func low(_ family: WidgetFamily) -> some View {
        BalanceWidgetContent(
            balance: CardBalance(amount: "12.30"), readAt: now, spending: SampleData.spending(now: now), network: NetworkFee(amount: "3.20", campus: "N001", readAt: now),
            electricity: Electricity(left: "8.20", campus: "E002", readAt: now), buttons: [.payCode, .waterCode, .networkFee, .electricity], now: now, family: family
        )
    }

    private func network(_ fee: String, offers: Bool, _ family: WidgetFamily) -> some View {
        NetworkWidgetContent(usage: SampleData.usage(now: now), fee: fee, offersRecharge: offers, now: now, family: family)
    }

    private func balance(_ buttons: [WidgetButton], _ family: WidgetFamily = .systemMedium, showsRecharge: Bool = true, showsWater: Bool = false) -> some View {
        BalanceWidgetContent(balance: SampleData.balance, readAt: now, spending: SampleData.spending(now: now), network: SampleData.network(now: now), electricity: SampleData.electricity(now: now), showsWater: showsWater, buttons: buttons, showsRecharge: showsRecharge, now: now, family: family)
    }

    private func tile<Content: View>(_ width: CGFloat, art: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(width: width, height: 158)
            .background { if art { MagnoliaArt() } else { Palette.card } }
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
    }
}
#endif
