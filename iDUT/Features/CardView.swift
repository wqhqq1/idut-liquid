import SwiftUI

struct CardView: View {
    @Environment(AppModel.self) private var model
    @State private var isFiltering = UserDefaults.standard.string(forKey: Preference.startTradeFilter) == "panel"

    var body: some View {
        @Bindable var model = model
        ScrollViewReader { proxy in
            page
                .onChange(of: isFiltering) { _, isOpen in
                    // 不指定位置时，只滚动到刚好能看全。
                    if isOpen { withAnimation(.spring(duration: 0.44, bounce: 0)) { proxy.scrollTo(TradeList.panel) } }
                }
                .task {
                    // 自动截图用。
                    guard UserDefaults.standard.string(forKey: Preference.startTradeFilter) != nil else { return }
                    try? await Task.sleep(for: .seconds(1))
                    proxy.scrollTo(TradeList.anchor, anchor: .top)
                }
        }
        .sheet(item: $model.openedSpending) { TradeDetail(trade: $0.trade) }
    }

    private var page: some View {
        DetailPanels(spacing: 20) {
            MagnoliaCard()
            if let code = model.waterCode { WaterCodePanel(code: code) }
            VStack(spacing: 0) {
                // 不放进 GlassEffectContainer，原因见首页那排按钮。
                VStack(spacing: 12) {
                    SheetButton(sheet: .payCode) {
                        Label("付款码", systemImage: "qrcode").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).tint(Palette.action)
                    HStack(spacing: 12) {
                        SheetButton(sheet: .recharge) {
                            Label("充值", systemImage: "plus.circle").frame(maxWidth: .infinity)
                        }
                        Button { Task { await model.toggleWaterCode() } } label: {
                            Label(waterTitle, systemImage: model.isWaterShown ? "xmark" : "shower.fill").frame(maxWidth: .infinity)
                        }
                        .disabled(model.isFetchingWaterCode)
                    }
                    .buttonStyle(.glass)
                    TimelineView(.everyMinute) { context in
                        if model.waterCode?.isValid(at: AppClock.adjust(context.date)) != true {
                            NavigationLink(value: HomePage.baths) {
                                HStack {
                                    Label("浴室空位", systemImage: "drop.circle.fill")
                                    if let bath = model.baths.forActivity {
                                        Spacer(minLength: 6)
                                        Text(bath.summary).font(.subheadline.weight(.medium))
                                            .accessibilityLabel("\(bath.name)，\(bath.summary)")
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                        }
                    }
                }
                .controlSize(.large)
                .font(.body.weight(.semibold))
                WaterHoursNote()
            }
            if let error = model.balance.error {
                LoadIssue(error: error) { await model.refreshBalance() }
            }
            TimelineView(.everyMinute) { context in
                let now = AppClock.adjust(context.date)
                UsageHistory(days: model.spendingHistory.days(at: now),
                             year: model.spendingHistory.year(at: now), tint: Palette.accent)
            }
            if model.readingMonths {
                ProgressView("正在补齐年支出").font(.footnote)
            } else if let error = model.monthsError {
                HStack {
                    Text("部分月份未更新，" + error).font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Button("重试") { Task { await model.fillSpendingHistory() } }.buttonStyle(.glass)
                }
            }
        } details: {
            TradeList(isFiltering: $isFiltering)
        }
        .background(Palette.page)
        .task { await model.baths.refresh(in: model) }
        .task {
            await model.checkWaterCode()
            await model.refreshTrades()
            await model.fillSpendingHistory()
        }
        .refreshable {
            await model.pullToRefresh { model in
                async let balance: Void = model.refreshBalance()
                async let baths: Void = model.baths.refresh(in: model, force: true)
                await model.checkWaterCode()
                await model.refreshTrades()
                await model.fillSpendingHistory()
                await model.reloadTradeRange()
                _ = await (balance, baths)
            }
        }
        .navigationTitle("玉兰卡")
        .softTopEdge()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("打开网页版", systemImage: "safari") { model.openPage("玉兰卡", SchoolLinks.cardHome) }
            }
        }
    }

    private var waterTitle: String {
        if model.isFetchingWaterCode { return "正在读取" }
        if model.isWaterShown { return "关闭用水码" }
        return model.waterCode?.isValid(at: AppClock.now) == true ? "显示在灵动岛" : "用水码"
    }
}

/// 浴室停用的时段，说明几点以后能申请。
private struct WaterHoursNote: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let notice = model.bathroom.closedNotice(at: AppClock.adjust(context.date)) {
                Label(notice, systemImage: "moon.zzz.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
            }
        }
    }
}

/// 今天的用水码和常用浴室最近一次的空位。
private struct WaterCodePanel: View {
    var code: WaterCode
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.everyMinute) { context in
            if code.isValid(at: AppClock.adjust(context.date)) {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("洗浴用水码", systemImage: "shower.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent)
                        WaterCodeDigits(code: code, size: 38)
                        Text("\(code.validityText)。按“确认”输入，再按“确认”暂停，按“取消”结束").font(.footnote).foregroundStyle(.secondary)
                    }
                    Divider()
                    HStack(spacing: 12) {
                        NavigationLink(value: HomePage.baths) {
                            HStack {
                                bathLabel
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            }
                            .contentShape(.rect)
                        }
                        if model.baths.dormitory.bath != nil {
                            Button("刷新浴室空位", systemImage: "arrow.clockwise") {
                                Task { await model.baths.refresh(in: model, force: true) }
                            }
                            .labelStyle(.iconOnly).buttonStyle(.glass)
                            .disabled(model.baths.isUpdating)
                        }
                    }
                }
                .card()
            }
        }
    }

    @ViewBuilder
    private var bathLabel: some View {
        if let reading = model.baths.forActivity {
            VStack(alignment: .leading, spacing: 3) {
                Text(reading.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                HStack(spacing: 6) {
                    Text(reading.summary).fontWeight(.semibold).foregroundStyle(Palette.accent)
                    if let date = reading.readAt { Text("\(SchoolCalendar.time(date)) 更新") }
                }
                .font(.footnote).foregroundStyle(.secondary)
                if model.baths.failed {
                    Text("空位未能更新，轻点查看其他浴室").font(.caption).foregroundStyle(Palette.warning)
                }
            }
            .multilineTextAlignment(.leading)
        } else {
            Label("查看浴室空位", systemImage: "drop.circle.fill").font(.subheadline.weight(.semibold))
        }
    }
}

/// 一张画着白玉兰的卡面，图案是代码画的。
private struct MagnoliaCard: View {
    @Environment(\.compactOverview) private var compact
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack(alignment: .topLeading) {
            MagnoliaArt()
            VStack(alignment: .leading, spacing: 4) {
                Text("玉兰卡").font(.headline)
                Spacer()
                if let balance = model.balance.value {
                    BalanceText(amount: balance.amount, size: 42, low: model.isLow(.card) ? Palette.warningOnArt : nil)
                } else {
                    Text(model.balance.isLoading ? "正在读取余额" : "余额读取失败").font(.title2.weight(.semibold))
                }
                Text(model.name + "  " + model.studentNumber).font(.footnote).opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(compact ? 16 : 22)
        }
        .aspectRatio(compact ? 2.8 : 1.586, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
