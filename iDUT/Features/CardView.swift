import SwiftUI

struct CardView: View {
    @Environment(AppModel.self) private var model
    @State private var isFiltering = UserDefaults.standard.string(forKey: Preference.startTradeFilter) == "panel"

    var body: some View {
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
    }

    private var page: some View {
        ScrollView {
            VStack(spacing: 20) {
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
                    UsageHistory(days: model.spendingHistory.series(at: now, monthly: false),
                                 months: model.spendingHistory.series(at: now, monthly: true), tint: Palette.accent)
                }
                if model.readingMonths {
                    ProgressView("正在补齐月支出").font(.footnote)
                } else if let error = model.monthsError {
                    HStack {
                        Text("部分月份未更新，" + error).font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Button("重试") { Task { await model.fillSpendingHistory() } }.buttonStyle(.glass)
                    }
                }
                TradeList(isFiltering: $isFiltering)
            }
            .padding(16)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .task {
            await model.checkWaterCode()
            await model.refreshTrades()
            await model.fillSpendingHistory()
        }
        .refreshable {
            await model.pullToRefresh { model in
                async let balance: Void = model.refreshBalance()
                await model.checkWaterCode()
                await model.refreshTrades()
                await model.fillSpendingHistory()
                await model.reloadTradeRange()
                await balance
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

/// 今天的用水码。上岛以后这里也一直看得到。
private struct WaterCodePanel: View {
    var code: WaterCode

    var body: some View {
        TimelineView(.everyMinute) { context in
            if code.isValid(at: AppClock.adjust(context.date)) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("洗浴用水码", systemImage: "shower.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent)
                        WaterCodeDigits(code: code, size: 38)
                        Text("\(code.validityText)。按“确认”输入，再按“确认”暂停，按“取消”结束").font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .card()
            }
        }
    }
}

/// 一张画着白玉兰的卡面，图案是代码画的。
private struct MagnoliaCard: View {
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
            .padding(22)
        }
        .aspectRatio(1.586, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
