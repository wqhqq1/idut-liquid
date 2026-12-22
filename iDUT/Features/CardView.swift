import SwiftUI

struct CardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MagnoliaCard()
                GlassEffectContainer(spacing: 12) {
                    VStack(spacing: 12) {
                        Button { open("付款码", .payCode) } label: {
                            Label("付款码", systemImage: "qrcode").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent).tint(Palette.action)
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

/// 一张画着白玉兰的卡面，图案是代码画的。
private struct MagnoliaCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.33, blue: 0.45), Color(red: 0.36, green: 0.29, blue: 0.47)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Canvas { graphics, size in
                magnolia(&graphics, center: CGPoint(x: size.width * 0.84, y: size.height * 0.42), radius: size.height * 0.46)
                magnolia(&graphics, center: CGPoint(x: size.width * 0.58, y: size.height * 1.02), radius: size.height * 0.27)
            }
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

    /// 六片花瓣加花心。
    private func magnolia(_ graphics: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        for index in 0..<6 {
            var petal = Path()
            petal.move(to: .zero)
            petal.addCurve(
                to: CGPoint(x: 0, y: -radius),
                control1: CGPoint(x: -radius * 0.52, y: -radius * 0.28), control2: CGPoint(x: -radius * 0.42, y: -radius * 0.86)
            )
            petal.addCurve(
                to: .zero,
                control1: CGPoint(x: radius * 0.42, y: -radius * 0.86), control2: CGPoint(x: radius * 0.52, y: -radius * 0.28)
            )
            let turn = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: Double(index) * .pi / 3 + 0.35)
            graphics.fill(petal.applying(turn), with: .radialGradient(
                Gradient(colors: [Color(red: 0.98, green: 0.86, blue: 0.90).opacity(0.5), .white.opacity(0.28)]),
                center: center, startRadius: 0, endRadius: radius
            ))
        }
        let core = radius * 0.13
        graphics.fill(
            Path(ellipseIn: CGRect(x: center.x - core, y: center.y - core, width: core * 2, height: core * 2)),
            with: .color(Color(red: 0.96, green: 0.85, blue: 0.55).opacity(0.8))
        )
    }
}
