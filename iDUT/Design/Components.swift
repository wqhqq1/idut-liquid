import SwiftUI

/// 内容卡片。内容层用实色，液态玻璃只留给按钮和导航，文字才清楚。
struct CardSurface: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: .rect(cornerRadius: 24, style: .continuous))
    }
}

extension View {
    /// 顶部用渐变淡出。iOS 27 起系统默认换成了整块模糊，要写明才会用渐变。
    func softTopEdge() -> some View { scrollEdgeEffectStyle(.soft, for: .top) }

    func card(padding: CGFloat = 16) -> some View { modifier(CardSurface(padding: padding)) }
}

struct SectionTitle<Trailing: View>: View {
    var text: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            trailing.font(.subheadline)
        }
        .padding(.horizontal, 4)
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(text: String) { self.init(text: text) { EmptyView() } }
}

/// 读取失败时的一行说明，附带能做的事。
struct LoadIssue: View {
    var error: SchoolError
    /// 半屏里地方小，不加底色和边距。
    var isCompact = false
    var retry: () async -> Void

    @Environment(AppModel.self) private var model

    /// 应用能自己重新登录的，再读一次就会去登录，不用叫人输密码。
    private var needLogin: Bool {
        if case .needLogin = error { return !model.canSignInAgain }
        return false
    }

    var body: some View {
        if isCompact { content.padding(.horizontal, 4) } else { content.card() }
    }

    private var content: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.warning)
            Text(error.message(canSignIn: !needLogin)).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            Button(needLogin ? "重新登录" : "重试") {
                if needLogin { model.isSigningIn = true } else { Task { await retry() } }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderless)
        }
    }
}

/// 服务图标：认识的服务用统一风格的符号，不认识的用学校给的图标。
struct ServiceIcon: View {
    var service: SchoolService
    var size: CGFloat = 52

    var body: some View {
        let style = ServiceStyle.of(service)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(style.tint.fill)
            if let symbol = style.symbol {
                glyph(symbol, style.tint)
            } else if let address = service.iconURL, let url = URL(string: address) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFit().padding(size * 0.14)
                } placeholder: {
                    glyph("square.grid.2x2.fill", style.tint)
                }
            } else {
                glyph("square.grid.2x2.fill", style.tint)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func glyph(_ symbol: String, _ tint: Palette.Tint) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint.solid)
    }
}

struct ServiceStyle {
    var symbol: String?
    var tint: Palette.Tint

    /// 关键词越具体越靠前。
    private static let rules: [(keywords: [String], symbol: String, tint: Int)] = [
        (["体质", "体测"], "heart.text.square.fill", 3),
        (["校园跑", "长跑", "健身", "运动", "体育"], "figure.run", 1),
        (["成绩", "绩点"], "chart.bar.fill", 4),
        (["考试"], "pencil.and.list.clipboard", 9),
        (["借阅", "图书借"], "book.fill", 2),
        (["图书馆", "座位", "阅览"], "books.vertical.fill", 2),
        (["班车", "校车"], "bus.fill", 6),
        (["地图", "导航"], "map.fill", 2),
        (["网络", "网费", "流量", "校园网"], "wifi", 0),
        (["邮箱", "邮件"], "envelope.fill", 0),
        (["报修", "维修"], "wrench.and.screwdriver.fill", 5),
        (["失物", "招领"], "magnifyingglass", 5),
        (["就业", "招聘", "实习"], "briefcase.fill", 4),
        (["活动", "报名", "讲座"], "ticket.fill", 8),
        (["志愿"], "hands.sparkles.fill", 3),
        (["奖", "助学", "资助"], "medal.fill", 5),
        (["请假"], "calendar.badge.clock", 1),
        (["学工", "学生工作"], "person.2.fill", 1),
        (["办事", "大厅", "审批", "流程", "申请"], "building.columns.fill", 6),
        (["玉兰卡", "一卡通", "校园卡", "饭卡"], "creditcard.fill", 3),
        (["付款", "支付", "缴费", "充值", "财务", "报销"], "yensign.circle.fill", 1),
        (["食堂", "餐"], "fork.knife", 1),
        (["宿舍", "公寓", "电费", "水费"], "house.fill", 5),
        (["医", "健康"], "cross.case.fill", 9),
        (["快递"], "shippingbox.fill", 1),
        (["通知", "公告", "新闻"], "megaphone.fill", 9),
        (["课", "教务", "教学", "选课", "培养"], "graduationcap.fill", 0),
        (["研究生", "论文", "科研"], "doc.text.fill", 4),
        (["会议"], "person.3.fill", 6),
        (["实验"], "flask.fill", 7)
    ]

    static func of(_ service: SchoolService) -> ServiceStyle {
        if service.isBathQuery { return ServiceStyle(symbol: "drop.circle.fill", tint: Palette.tint(0)) }
        if let rule = rules.first(where: { rule in rule.keywords.contains { service.name.contains($0) } }) {
            return ServiceStyle(symbol: rule.symbol, tint: Palette.tint(rule.tint))
        }
        let sum = service.name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return ServiceStyle(symbol: nil, tint: Palette.tint(sum))
    }
}

struct ServiceLink<Content: View>: View {
    var service: SchoolService
    @ViewBuilder var label: Content
    @Environment(AppModel.self) private var model

    var body: some View {
        if service.isBathQuery {
            NavigationLink { BathroomView() } label: { label }
        } else {
            Button { model.open(service) } label: { label }
        }
    }
}

struct ServiceTile: View {
    var service: SchoolService
    @Environment(AppModel.self) private var model

    var body: some View {
        ServiceLink(service: service) {
            VStack(spacing: 8) {
                ServiceIcon(service: service)
                Text(service.name)
                    .font(.caption)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .top)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .contextMenu {
            let isPinned = model.pinned.contains(service.id)
            Button(isPinned ? "移出首页" : "添加到首页", systemImage: isPinned ? "pin.slash" : "pin") { model.togglePin(service) }
        }
    }
}

/// 按下的瞬间轻轻缩小，松手弹回。
struct PressScale: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// 窄屏四列，宽屏自动加列；字号很大时减少列数。
struct ServiceGrid: View {
    var services: [SchoolService]
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 74

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: columnWidth), spacing: 8, alignment: .top)], spacing: 18) {
            ForEach(services) { ServiceTile(service: $0) }
        }
    }
}
