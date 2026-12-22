import SwiftUI
import UIKit

/// 原生的付款码。每分钟自动换一张，刷成功以后马上显示结果。
struct PayCodeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var code: PayCode?
    @State private var image: UIImage?
    @State private var expiresAt = Date.distantPast
    @State private var problem: SchoolError?
    @State private var outcome: PayOutcome?
    /// 每加一就换一张新码。
    @State private var round = 0
    @State private var isLoading = false
    @State private var web: WebRoute?
    @State private var screen = ScreenGlow()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let outcome { result(outcome) } else { card }
                }
                .padding(20)
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Palette.page)
            .navigationTitle("付款码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("打开网页版", systemImage: "safari") { web = model.cardRoute("付款码", .payCode) }
                }
            }
        }
        .presentationDetents([.large])
        .overlay(alignment: .top) { NoticeBanner() }
        .fullScreenCover(item: $web) { WebPageView(route: $0) }
        .task(id: Round(number: round, isActive: scenePhase == .active && web == nil)) { await run() }
        .onAppear { screen.brighten() }
        .onDisappear { screen.restore() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { screen.brighten() } else { screen.restore() } }
        .sensoryFeedback(.success, trigger: outcome?.isPaid == true) { _, isPaid in isPaid }
    }

    private struct Round: Hashable {
        var number: Int
        var isActive: Bool
    }

    /// 取码，然后每隔几秒问一次有没有被刷，到时间就换一张。
    private func run() async {
        guard scenePhase == .active, web == nil, outcome == nil else { return }
        while !Task.isCancelled {
            if code == nil || expiresAt <= .now { await load() }
            guard let code else { return }
            while expiresAt > .now {
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                if let found = await model.outcome(of: code), found.isUsed, !Task.isCancelled {
                    withAnimation(.smooth) { outcome = found }
                    await model.refreshMoney()
                    return
                }
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fresh = try await model.payCode()
            // 画图放到后台，别卡住界面。
            let picture = await Task.detached { PayCodeImage.sharp(fresh.image) }.value
            guard !Task.isCancelled else { return }
            (code, image, problem) = (fresh, picture, nil)
            expiresAt = .now + PayCode.lasts
        } catch is CancellationError {
        } catch {
            (code, image) = (nil, nil)
            problem = error as? SchoolError ?? .unavailable(SchoolError.describe(error))
        }
    }

    private var card: some View {
        VStack(spacing: 18) {
            VStack(spacing: 16) {
                qrCode
                    .frame(width: 252, height: 252)
                    .padding(18)
                    .background(.white, in: .rect(cornerRadius: 26, style: .continuous))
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
            }
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity)
            .foregroundStyle(.white)
            .background { MagnoliaArt() }
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
            if let problem { LoadIssue(error: problem) { renew() } }
            HStack {
                Label("玉兰卡余额", systemImage: "creditcard.fill").foregroundStyle(.secondary)
                Spacer()
                Text(model.balance.value.map { "¥" + $0.amount } ?? "读取中").font(.body.weight(.semibold)).monospacedDigit()
            }
            .card()
            if model.mode == .demo { Text("演示用的码，不能付款").font(.footnote).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var qrCode: some View {
        if let image {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                // 切到后台时遮住，应用切换器里看不到。
                .blur(radius: scenePhase == .active ? 0 : 24)
                .opacity(isLoading ? 0.35 : 1)
        } else if problem == nil {
            ProgressView().controlSize(.large).tint(.black)
        } else {
            Image(systemName: "qrcode").font(.system(size: 90)).foregroundStyle(.black.opacity(0.15))
        }
    }

    private func result(_ outcome: PayOutcome) -> some View {
        VStack(spacing: 18) {
            Image(systemName: outcome.isPaid ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 76))
                .foregroundStyle(outcome.isPaid ? Palette.positive : Palette.warning)
                .symbolEffect(.bounce, value: outcome)
                .padding(.top, 40)
            Text(outcome.message).font(.title2.weight(.bold)).multilineTextAlignment(.center)
            if let latest = model.trades.value?.trades.first, outcome.isPaid, AppClock.now.timeIntervalSince(latest.date) < 180 {
                Text("\(latest.merchant)  \(latest.amountText)").font(.body).monospacedDigit().foregroundStyle(.secondary)
            }
            if let balance = model.balance.value {
                Text("余额 ¥\(balance.amount)").font(.body).monospacedDigit().foregroundStyle(.secondary)
            }
            Button { renew() } label: { Text("再出一张码").frame(maxWidth: .infinity) }
                .buttonStyle(.glass)
                .controlSize(.large)
                .padding(.top, 20)
        }
    }

    private func renew() {
        guard !isLoading else { return }
        outcome = nil
        expiresAt = .distantPast
        round += 1
    }
}

/// 出示付款码时把屏幕调亮、不自动锁屏，离开时恢复原样。
@MainActor
private final class ScreenGlow {
    private var before: CGFloat?

    private var screen: UIScreen? { UIApplication.shared.activeWindow?.windowScene?.screen }

    func brighten() {
        guard before == nil, let screen else { return }
        before = screen.brightness
        screen.brightness = max(screen.brightness, 0.9)
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func restore() {
        guard let before else { return }
        screen?.brightness = before
        self.before = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
