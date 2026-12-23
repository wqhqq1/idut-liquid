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
                    if let kind = UserDefaults.standard.string(forKey: Preference.startWidgetButtons) { WidgetButtonSamples(kind: kind, now: now) }
                    #endif
                    if !SharedStore().isAvailable {
                        Label("这次安装的签名不支持共享数据，小组件读不到课表和余额。灵动岛不受影响。", systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(Palette.warning)
                            .card()
                    }
                    section("桌面", "长按桌面空白处，点左上角“编辑”，搜索“i大工”。余额、流量、电量和体育打卡 20 分钟后算过期，会请系统来更新，夜里 0 点到 6 点不更新，具体多久由系统安排。\n\n长按已经放好的玉兰卡、校园网或电费小组件，点“编辑小组件”，可以选充值这些按钮。") {
                        HStack(spacing: 14) {
                            tile(.systemSmall) { schedule(.systemSmall, now) }
                            tile(.systemSmall, art: true) { balance(.systemSmall, now) }
                        }
                        HStack(spacing: 14) {
                            tile(.systemSmall) { network(.systemSmall, now) }
                            tile(.systemSmall) { sports(.systemSmall, now) }
                        }
                        tile(.systemMedium) { network(.systemMedium, now) }
                        tile(.systemMedium) { electricity(.systemMedium, now) }
                        tile(.systemMedium) { sports(.systemMedium, now) }
                        tile(.systemMedium) { schedule(.systemMedium, now) }
                        tile(.systemMedium, art: true) { balance(.systemMedium, now) }
                        tile(.systemLarge) { schedule(.systemLarge, now) }
                    }
                    section("锁屏", "长按锁屏，点“自定”，再点时间下面的位置。用水码点一下就上岛，锁着时要先过面容。锁屏底部的两个按钮也能换成用水码。\n\n" + lockHint) {
                        VStack(spacing: 14) {
                            HStack(spacing: 6) {
                                schedule(.accessoryCircular, now).frame(width: 64, height: 64)
                                balance(.accessoryCircular, now).frame(width: 64, height: 64)
                                CoveredBalance(family: .accessoryCircular, cover: .untilTapped).frame(width: 64, height: 64)
                                WaterCodeLockButton(isShown: model.isWaterShown).frame(width: 64, height: 64)
                                sports(.accessoryCircular, now).frame(width: 64, height: 64)
                            }
                            // 和锁屏上的格子一样大，字放不放得下在这里就能看出来。
                            HStack(spacing: 14) {
                                balance(.accessoryRectangular, now).frame(maxWidth: 160).frame(height: 72)
                                sports(.accessoryRectangular, now).frame(maxWidth: 160).frame(height: 72)
                            }
                            // 藏起数字时的两种样子：点一下显示，和解锁后显示（签名不支持时直接写出来）。
                            HStack(spacing: 14) {
                                CoveredBalance(family: .accessoryRectangular, cover: .untilTapped).frame(maxWidth: 160).frame(height: 72)
                                CoveredBalance(family: .accessoryRectangular, cover: Provisioning.protectsBalance ? .untilUnlocked : .unsupported).frame(maxWidth: 160).frame(height: 72)
                            }
                            HStack(spacing: 14) {
                                network(.accessoryRectangular, now).frame(maxWidth: 160).frame(height: 72)
                                network(.accessoryCircular, now).frame(width: 64, height: 64).frame(maxWidth: 160)
                            }
                            HStack(spacing: 14) {
                                electricity(.accessoryRectangular, now).frame(maxWidth: 160).frame(height: 72)
                                electricity(.accessoryCircular, now).frame(width: 64, height: 64).frame(maxWidth: 160)
                            }
                        }
                        .padding(.vertical, 18)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(.white)
                        .background(LinearGradient(colors: DayPhase.night.sky, startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 24, style: .continuous))
                        .environment(\.colorScheme, .dark)
                        Toggle("“玉兰卡余额”不用点，一直显示", isOn: $alwaysShowsLockBalance)
                            .card()
                            .onChange(of: alwaysShowsLockBalance) { model.publish() }
                    }
                    section("用水码", "拿到码后自动出现在灵动岛和锁屏上，Apple Watch 会用下面第二种大字布局。" + (model.waterCode == nil ? "图里的数字是示例。" : "")) {
                        let code = model.waterCode ?? DemoData.waterCode(now: now)
                        WaterCodeBanner(code: code)
                            .background(Color(red: 0.05, green: 0.15, blue: 0.29), in: .rect(cornerRadius: 24, style: .continuous))
                        WaterCodeCompactCard(code: code)
                            .frame(width: 176, height: 84)
                            .background(.black, in: .rect(cornerRadius: 20, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.18)) }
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

    /// 锁屏余额有两种，第二种能不能用要看这次签名带没带“数据保护”权限。
    private var lockHint: String {
        let state = if Provisioning.protectsBalance {
            "这次的签名带了，两种随便选。"
        } else if Provisioning.allowsDataProtection {
            "这次的描述文件允许，但签名工具没有写进去，所以还用不了。"
        } else {
            "这次的描述文件不带，所以用不了。"
        }
        return "余额有两种。“玉兰卡余额”点一下显示 30 秒，什么签名都能用。“玉兰卡余额（解锁后显示）”锁着时藏起数字，过了面容就一直显示，要签名带“数据保护”（Data Protection）权限。\(state)"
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

    private func network(_ family: WidgetFamily, _ now: Date) -> some View {
        NetworkWidgetContent(usage: model.usage.value, fee: model.networkBalance, limits: model.lowLimits, now: now, family: family)
    }

    private func electricity(_ family: WidgetFamily, _ now: Date) -> some View {
        ElectricityWidgetContent(power: model.electricity.value, readings: model.powerReadings, isLow: model.isLow(.electricity), now: now, family: family)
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
            if kind == "network" {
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
