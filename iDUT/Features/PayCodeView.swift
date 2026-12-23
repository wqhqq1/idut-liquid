import SwiftUI
import UIKit

/// 原生的付款码。每分钟自动换一张，刷成功以后马上显示结果。
///
/// 和充值页面一样分两种样子：半屏时是系统的液态玻璃弹窗，只放码、倒计时和余额；往上拉满变成整页，码更大，也能打开网页版。
struct PayCodeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var code: PayCode?
    @State private var image: UIImage?
    @State private var expiresAt = Date.distantPast
    @State private var problem: SchoolError?
    @State private var outcome: PayOutcome?
    /// 每加一就换一张新码。
    @State private var round = 0
    @State private var isLoading = false
    @State private var isReadingBalance = true
    @State private var web: WebRoute?
    @State private var detent = UserDefaults.standard.bool(forKey: Preference.startExpanded) || PayCodeView.isPad ? PresentationDetent.large : .medium

    /// iPad 的弹窗本来就矮，一半高放不下，只留整页。
    private static let isPad = UIDevice.current.userInterfaceIdiom == .pad

    private var isExpanded: Bool { detent == .large || sizeClass == .regular }

    /// 半屏时出了错，码的位置缩小一点，给说明让地方。
    private var side: CGFloat { isExpanded ? 288 : problem == nil ? 232 : 130 }

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if let outcome { result(outcome) } else { card }
                }
                .padding(.horizontal, isExpanded ? 16 : 20)
                .padding(.vertical, isExpanded ? 16 : 4)
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("付款码")
            .softTopEdge()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭", systemImage: "xmark") { dismiss() } }
                if isExpanded || problem != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("更多", systemImage: "ellipsis") {
                            Button("打开网页版", systemImage: "safari") { web = model.cardRoute("付款码", .payCode) }
                        }
                    }
                }
            }
        }
        .presentationDetents(Self.isPad ? [.large] : [.medium, .large], selection: $detent)
        .overlay(alignment: .top) { NoticeBanner() }
        .animation(.smooth(duration: 0.3), value: isExpanded)
        .animation(.smooth(duration: 0.3), value: outcome)
        .animation(.smooth(duration: 0.3), value: problem)
        .fullScreenCover(item: $web) { WebPageView(route: $0) }
        .task(id: Round(number: round, isActive: scenePhase == .active && web == nil)) { await run() }
        .task { await readBalance() }
        // 出示时不自动锁屏。不动系统亮度，免得打断自动亮度，白底靠 HDR 变亮。
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sensoryFeedback(.success, trigger: outcome?.isPaid == true) { _, isPaid in isPaid }
    }

    private struct Round: Hashable {
        var number: Int
        var isActive: Bool
    }

    /// 取码，然后每隔几秒问一次有没有被刷，到时间就换一张。
    private func run() async {
        guard scenePhase == .active, web == nil, outcome == nil else { return }
        if UserDefaults.standard.bool(forKey: Preference.startLoading) { try? await Task.sleep(for: .seconds(600)) }
        if UserDefaults.standard.bool(forKey: Preference.startPaying) { return outcome = PayOutcome(isUsed: true, isPaid: true, message: "支付成功") }
        while !Task.isCancelled {
            if code == nil || expiresAt <= .now { await load() }
            guard let code else { return }
            while expiresAt > .now {
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                if let found = await model.outcome(of: code), found.isUsed, !Task.isCancelled {
                    outcome = found
                    await model.refreshMoney()
                    return
                }
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        #if DEBUG
        let began = Date.now
        func mark(_ step: String) { NSLog("iDUT-PAY %@ %.1f still %d", step, Date.now.timeIntervalSince(began), UIAccessibility.isReduceMotionEnabled ? 1 : 0) }
        mark("begin")
        #endif
        do {
            let fresh = try await model.payCode()
            #if DEBUG
            mark("got")
            #endif
            // 画图放到后台，别卡住界面。
            let picture = await Task.detached { PayCodeImage.sharp(fresh.image) }.value
            #if DEBUG
            mark("drawn")
            #endif
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.25)) { (code, image, problem) = (fresh, picture, nil) }
            expiresAt = .now + PayCode.lasts
        } catch is CancellationError {
        } catch {
            (code, image) = (nil, nil)
            problem = error as? SchoolError ?? .unavailable(SchoolError.describe(error))
        }
    }

    /// 每次打开都重新读，读到之前放占位，数字出来时别处不动。
    private func readBalance() async {
        if UserDefaults.standard.bool(forKey: Preference.startLoading) { try? await Task.sleep(for: .seconds(600)) }
        await model.rereadBalance()
        isReadingBalance = false
    }

    private var card: some View {
        VStack(spacing: isExpanded ? 18 : 12) {
            VStack(spacing: isExpanded ? 16 : 10) {
                qrCode
                    .frame(width: side, height: side)
                    .background(.white)
                    .clipShape(.rect(cornerRadius: 26, style: .continuous))
                    .onTapGesture { renew() }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(image == nil ? "正在取付款码" : "付款码，给刷卡机扫")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("点一下换一张")
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let left = Int(expiresAt.timeIntervalSinceNow.rounded(.up))
                    Label(left > 0 && image != nil ? "\(left) 秒后自动换新" : "每分钟自动换新", systemImage: "arrow.clockwise")
                        .font(.subheadline)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .foregroundStyle(isExpanded ? .white : .secondary)
            }
            .padding(.vertical, isExpanded ? 26 : 0)
            .frame(maxWidth: .infinity)
            .background { if isExpanded { MagnoliaArt() } }
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
            if let problem { LoadIssue(error: problem) { renew() } }
            HStack(alignment: .firstTextBaseline) {
                Text(isExpanded ? "玉兰卡余额" : "余额").foregroundStyle(.secondary)
                Spacer()
                BalanceSlot(amount: isReadingBalance ? nil : model.balance.value?.amount, size: 28, low: model.isLow(.card) ? Palette.warning : nil, note: isReadingBalance ? nil : "没读到")
            }
            .padding(.horizontal, isExpanded ? 16 : 4)
            .padding(.vertical, isExpanded ? 16 : 0)
            .background { if isExpanded { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.fill.tertiary) } }
            if isExpanded, model.mode == .demo { Text("演示用的码，不能付款").font(.footnote).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var qrCode: some View {
        if let image {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .allowedDynamicRange(.high)
                .scaledToFit()
                // 切到后台时遮住，应用切换器里看不到。
                .blur(radius: scenePhase == .active ? 0 : 24)
                .opacity(isLoading ? 0.35 : 1)
        } else {
            let blank = Image(systemName: "qrcode").resizable().scaledToFit().padding(side * 0.18).foregroundStyle(.black.opacity(0.12))
            if problem == nil { blank.modifier(Breathing()) } else { blank }
        }
    }

    private func result(_ outcome: PayOutcome) -> some View {
        VStack(spacing: isExpanded ? 16 : 10) {
            Image(systemName: outcome.isPaid ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 76))
                .foregroundStyle(outcome.isPaid ? Palette.positive : Palette.warning)
                .symbolEffect(.bounce, value: outcome)
                .padding(.top, isExpanded ? 48 : 8)
            Text(outcome.message).font(.title2.weight(.bold)).multilineTextAlignment(.center)
            if let latest = model.trades.value?.trades.first, outcome.isPaid, AppClock.now.timeIntervalSince(latest.date) < 180 {
                Text("\(latest.merchant)  \(latest.amountText)").font(.body.weight(.medium)).monospacedDigit()
            }
            if let balance = model.balance.value {
                Text("余额 ¥\(balance.amount)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            resultButtons(outcome).padding(.top, isExpanded ? 20 : 8)
        }
        .padding(.horizontal, 8)
    }

    /// 刷成功了一般就关掉，没刷成才需要再出一张。
    private func resultButtons(_ outcome: PayOutcome) -> some View {
        HStack(spacing: 12) {
            if outcome.isPaid {
                Button { renew() } label: { Text("再出一张码").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                Button { dismiss() } label: { Text("好").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(Palette.action)
            } else {
                Button { renew() } label: { Text("再出一张码").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(Palette.action)
            }
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .font(.body.weight(.semibold))
    }

    private func renew() {
        guard !isLoading else { return }
        outcome = nil
        expiresAt = .distantPast
        round += 1
    }
}
