import SwiftUI

struct CardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MagnoliaCard()
                if let code = model.waterCode { WaterCodePanel(code: code) }
                GlassEffectContainer(spacing: 12) {
                    VStack(spacing: 12) {
                        Button { open("付款码", .payCode) } label: {
                            Label("付款码", systemImage: "qrcode").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent).tint(Palette.action)
                        Button { Task { await model.requestWaterCode() } } label: {
                            Label(model.isFetchingWaterCode ? "正在读取用水码" : "用水码", systemImage: "shower.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .disabled(model.isFetchingWaterCode)
                        HStack(spacing: 12) {
                            Button { open("充值", .recharge) } label: {
                                Label("充值", systemImage: "plus.circle").frame(maxWidth: .infinity)
                            }
                            Button { open("交易流水", .transactions) } label: {
                                Label("流水", systemImage: "list.bullet.rectangle").frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.glass)
                    }
                    .controlSize(.large)
                    .font(.body.weight(.semibold))
                }
                if let error = model.balance.error {
                    LoadIssue(error: error) { await model.refreshBalance() }
                }
                Text("付款码、充值和流水都在学校的玉兰卡网页里完成，本应用只读取余额。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(16)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .refreshable { await model.pullToRefresh { await $0.refreshBalance() } }
        .navigationTitle("玉兰卡")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("打开网页版", systemImage: "safari") { model.openPage("玉兰卡", SchoolLinks.cardHome) }
            }
        }
    }

    private func open(_ title: String, _ page: SchoolLinks.CardPage) {
        model.openPage(title, SchoolLinks.cardHome, cardPage: page)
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
                        Text(code.validityText).font(.footnote).foregroundStyle(.secondary)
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
                    BalanceText(amount: balance.amount, size: 42)
                } else {
                    Text(model.balance.isLoading ? "正在读取余额" : "余额没读到").font(.title2.weight(.semibold))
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
