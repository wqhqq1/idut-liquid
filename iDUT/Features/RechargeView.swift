import SwiftUI

/// 原生的充值页面。这里只向学校开单，钱在微信、支付宝或银行那边付。
///
/// 半屏时是系统的液态玻璃弹窗，只放最常用的几样；往上拉满，系统会换成不透明的整页，这时显示全部内容。
struct RechargeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage(Preference.payWay) private var way = PayWay.wechat
    @State private var desk: RechargeDesk?
    @State private var chosen: Int? = 50
    @State private var typed = ""
    @State private var problem: SchoolError?
    @State private var step = Step.choosing
    @State private var before: Decimal?
    /// 去过付款应用了，回来就该查结果。
    @State private var hasLeft = false
    @State private var web: WebRoute?
    @State private var detent = UserDefaults.standard.bool(forKey: Preference.startExpanded) ? PresentationDetent.large : RechargeView.half
    @FocusState private var isTyping: Bool

    /// iPad 的弹窗本来就矮，一半高放不下，直接给够高度。
    private static let half: PresentationDetent = UIDevice.current.userInterfaceIdiom == .pad ? .height(450) : .medium

    private enum Step: Equatable {
        case choosing, ordering
        /// 付款应用已经打开，等人回来。
        case paying(RechargeOrder)
        case checking(RechargeOrder)
        case unsure(RechargeOrder, String?)
        case done(RechargeOrder)
    }

    private var amount: String? { chosen.map(String.init) ?? RechargeDesk.amount(typed) }
    private var ways: [PayWay] { desk?.ways ?? PayWay.allCases }
    private var amounts: [Int] { desk?.amounts ?? RechargeDesk.usualAmounts }
    private var isExpanded: Bool { detent == .large || sizeClass == .regular }

    /// 半屏只放几个常用金额，已经选中的一定在里面。
    private var fewAmounts: [Int] {
        let usual = amounts.filter { [20, 50, 100].contains($0) }
        let few = usual.isEmpty ? Array(amounts.prefix(3)) : usual
        guard let chosen, !few.contains(chosen) else { return few }
        return (few + [chosen]).sorted()
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .choosing, .ordering: form
                case .paying(let order): status(order, "arrow.up.forward.app.fill", "付完款回到这里", "回来后会自动查结果") { checkButton(order) }
                case .checking(let order): status(order, nil, "正在查有没有到账", "一般几秒就好") { EmptyView() }
                case .unsure(let order, let reason): status(order, "clock.badge.questionmark.fill", "还没查到付款", unsureText(reason)) { checkButton(order) }
                case .done(let order): done(order)
                }
            }
            .navigationTitle("充值")
            .softTopEdge()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭", systemImage: "xmark") { dismiss() } }
                if isExpanded {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("更多", systemImage: "ellipsis") {
                            Button("自动充值设置", systemImage: "arrow.triangle.2.circlepath") { web = model.cardRoute("自动充值", .autoRecharge) }
                            Button("打开网页版", systemImage: "safari") { web = model.cardRoute("充值", .recharge) }
                        }
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { isTyping = false }
                }
            }
        }
        .presentationDetents([Self.half, .large], selection: $detent)
        .overlay(alignment: .top) { NoticeBanner() }
        .animation(.smooth(duration: 0.3), value: step)
        .animation(.smooth(duration: 0.3), value: isExpanded)
        .task { await load() }
        .fullScreenCover(item: $web, onDismiss: afterWeb) { WebPageView(route: $0) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { hasLeft = true }
            checkIfBack()
        }
        .onChange(of: step) { checkIfBack() }
        .sensoryFeedback(.success, trigger: step) { _, step in if case .done = step { true } else { false } }
    }

    // MARK: 选金额和付款方式

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: isExpanded ? 24 : 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(isExpanded ? "现在的余额" : "余额").foregroundStyle(.secondary)
                    Spacer()
                    if let balance = model.balance.value { BalanceText(amount: balance.amount, size: 28) } else { Text("读取中").foregroundStyle(.secondary) }
                }
                .padding(.horizontal, isExpanded ? 16 : 4)
                .padding(.vertical, isExpanded ? 16 : 0)
                .background { if isExpanded { surface } }
                if let problem { LoadIssue(error: problem) { await load() } }
                VStack(alignment: .leading, spacing: 12) {
                    if isExpanded { SectionTitle(text: "充多少") }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: isExpanded ? 3 : fewAmounts.count), spacing: 10) {
                        ForEach(isExpanded ? amounts : fewAmounts, id: \.self) { value in amountButton(value) }
                    }
                    amountField
                    if chosen == nil, !typed.isEmpty, amount == nil {
                        Text("填 0.01 到 1000 之间的金额，最多两位小数").font(.footnote).foregroundStyle(Palette.warning)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    if isExpanded { SectionTitle(text: "怎么付") }
                    VStack(spacing: 0) {
                        if isExpanded {
                            ForEach(ways) { way in
                                wayRow(way)
                                if way != ways.last { Divider().padding(.leading, 60) }
                            }
                        } else {
                            lastWay
                        }
                    }
                    .padding(isExpanded ? 6 : 0)
                    .background { surface }
                    if let notice = way.closedNotice(at: AppClock.now) {
                        Label(notice, systemImage: "moon.zzz.fill").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, isExpanded ? 16 : 20)
            .padding(.vertical, isExpanded ? 16 : 4)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) { payButton }
    }

    /// 半透明的底，放在玻璃上和不透明的整页上都看得清。
    private var surface: some View { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.fill.tertiary) }

    private var amountField: some View {
        HStack {
            Text("¥").font(.title3.weight(.semibold)).foregroundStyle(typed.isEmpty ? .tertiary : .primary)
            TextField("自己填，最多 1000", text: $typed)
                .keyboardType(.decimalPad)
                .focused($isTyping)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: isExpanded ? 54 : 50)
        .background { surface }
        .overlay { if chosen == nil { outline } }
        .onChange(of: isTyping) { _, isOn in if isOn { chosen = nil } }
    }

    /// 半屏时只显示上次用的付款方式，点一下拉满再换别的。
    private var lastWay: some View {
        Button { detent = .large } label: {
            HStack(spacing: 14) {
                wayIcon(way)
                Text(way.title).font(.body.weight(.medium))
                Spacer()
                Text("换一种").font(.subheadline).foregroundStyle(.secondary)
                Image(systemName: "chevron.up").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel("用\(way.title)付，点一下换一种")
    }

    private var outline: some View { RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Palette.accent, lineWidth: 2) }

    private func amountButton(_ value: Int) -> some View {
        Button {
            chosen = value
            isTyping = false
        } label: {
            Text("¥\(value)")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(chosen == value ? Palette.accent : .primary)
                .frame(maxWidth: .infinity, minHeight: isExpanded ? 54 : 48)
                .background { surface }
                .overlay { if chosen == value { outline } }
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(chosen == value ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: chosen == value)
    }

    private func wayRow(_ option: PayWay) -> some View {
        let isChosen = option == way
        return Button { way = option } label: {
            HStack(spacing: 14) {
                wayIcon(option)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title).font(.body.weight(.medium))
                    Text(option.paysInApp ? "跳到应用里付" : "在银行的网页里付").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isChosen ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.tertiary))
                    .accessibilityHidden(true)
            }
            .padding(10)
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func wayIcon(_ option: PayWay) -> some View {
        Image(systemName: option.symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(option.color, in: .rect(cornerRadius: 11, style: .continuous))
            .accessibilityHidden(true)
    }

    private var payButton: some View {
        Button { Task { await pay() } } label: {
            Group {
                if step == .ordering { ProgressView() } else { Text(amount.map { "用\(way.title)充 ¥\($0)" } ?? "先填金额").monospacedDigit() }
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: 440, minHeight: 28)
        }
        // 弹窗本身就是玻璃，按钮用实色，不再叠一层。
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(Palette.action)
        .controlSize(.large)
        .disabled(amount == nil || step == .ordering || (desk == nil && model.mode == .signedIn))
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private func load() async {
        problem = nil
        do {
            let desk = try await model.rechargeDesk()
            self.desk = desk
            if !desk.ways.contains(way), let first = desk.ways.first { way = first }
            if let chosen, !desk.amounts.contains(chosen) { self.chosen = desk.amounts.first }
        } catch is CancellationError {
        } catch { problem = error as? SchoolError ?? .unavailable(SchoolError.describe(error)) }
        if UserDefaults.standard.bool(forKey: Preference.startPaying) { step = .paying(RechargeOrder(way: .wechat, amount: "50", door: .page(""))) }
    }

    // MARK: 付款和查结果

    private func pay() async {
        guard let amount, step == .choosing else { return }
        guard model.mode == .signedIn, let desk else {
            model.notice = "演示模式不会真的充值"
            return
        }
        isTyping = false
        problem = nil
        step = .ordering
        hasLeft = false
        before = model.balance.value.flatMap { Decimal(string: $0.amount) }
        do {
            let order = try await model.openRecharge(amount, by: way, for: desk.holder)
            if way.paysInApp {
                if await PaymentDoor().open(order.door) {
                    step = .paying(order)
                } else {
                    step = .choosing
                    problem = .unavailable("没能打开\(way == .wechat ? "微信" : "支付宝")，确认手机上装了它，或者换一种付款方式。这笔没有付款，不会扣钱。")
                }
            } else if case .page(let page) = order.door {
                step = .paying(order)
                web = model.paymentRoute(way.title, page: page)
            }
        } catch {
            step = .choosing
            if !(error is CancellationError) { problem = error as? SchoolError ?? .unavailable(SchoolError.describe(error)) }
        }
    }

    private func checkIfBack() {
        guard hasLeft, scenePhase == .active, web == nil, case .paying(let order) = step else { return }
        hasLeft = false
        Task { await check(order) }
    }

    /// 银行的网页关掉以后，也查一次结果。
    private func afterWeb() {
        if case .paying(let order) = step { Task { await check(order) } }
    }

    /// 先看学校的付款结果，再看余额有没有变多，哪个先有就算到账。
    private func check(_ order: RechargeOrder) async {
        if case .checking = step { return }
        step = .checking(order)
        var reason: String?
        for attempt in 0..<8 {
            if attempt > 0 { try? await Task.sleep(for: .seconds(2)) }
            switch await model.result(of: order) {
            case .paid: return await finish(order)
            case .pending(let text): reason = text ?? reason
            }
            await model.refreshBalance()
            if let before, let now = model.balance.value.flatMap({ Decimal(string: $0.amount) }), now > before { return await finish(order) }
        }
        step = .unsure(order, reason)
    }

    private func finish(_ order: RechargeOrder) async {
        step = .done(order)
        await model.refreshMoney()
    }

    private func unsureText(_ reason: String?) -> String {
        "没付款的话不会扣钱，这笔单过几分钟自己作废。付过了就再查一次，学校到账有时会慢。" + (reason.map { "\n学校的说明：\($0)" } ?? "")
    }

    private func checkButton(_ order: RechargeOrder) -> some View {
        VStack(spacing: 12) {
            Button { Task { await check(order) } } label: { Text("查一下结果").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .tint(Palette.action)
            Button { step = .choosing } label: { Text("没付，重新选").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .font(.body.weight(.semibold))
    }

    private func status(_ order: RechargeOrder, _ symbol: String?, _ title: String, _ detail: String, @ViewBuilder actions: () -> some View) -> some View {
        ScrollView {
            VStack(spacing: isExpanded ? 16 : 10) {
                Group {
                    if let symbol { Image(systemName: symbol).font(.system(size: 60)).foregroundStyle(order.way.color) } else { ProgressView().controlSize(.extraLarge) }
                }
                .frame(height: 80)
                .padding(.top, isExpanded ? 48 : 0)
                Text(title).font(.title2.weight(.bold))
                Text("\(order.way.title)  ¥\(order.amount)").font(.body.weight(.medium)).monospacedDigit()
                Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                actions().padding(.top, isExpanded ? 20 : 8)
            }
            .padding(24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
        }
    }

    private func done(_ order: RechargeOrder) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 76))
                    .foregroundStyle(Palette.positive)
                    .padding(.top, isExpanded ? 48 : 8)
                Text("充好了 ¥\(order.amount)").font(.title2.weight(.bold)).monospacedDigit()
                if let balance = model.balance.value { Text("余额 ¥\(balance.amount)，学校更新可能慢一会儿").font(.subheadline).monospacedDigit().foregroundStyle(.secondary) }
                Button { dismiss() } label: { Text("好").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(Palette.action)
                    .controlSize(.large)
                    .padding(.top, 20)
            }
            .padding(24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
        }
    }
}

private extension PayWay {
    var symbol: String {
        switch self {
        case .wechat: "message.fill"
        case .alipay: "yensign"
        case .unionPay: "wave.3.right"
        case .ccb: "building.columns.fill"
        }
    }

    var color: Color {
        switch self {
        case .wechat: Color(red: 0.10, green: 0.62, blue: 0.33)
        case .alipay: Color(red: 0.09, green: 0.44, blue: 0.93)
        case .unionPay: Color(red: 0.80, green: 0.20, blue: 0.22)
        case .ccb: Color(red: 0.10, green: 0.29, blue: 0.60)
        }
    }
}
