import SwiftUI

/// 原生的充值页面，给玉兰卡、网费和电费共用。这里只向学校开单，钱在微信、支付宝或银行那边付。
/// 只有用玉兰卡充网费和电费是当场扣卡里的钱，所以要先确认一次。
///
/// 半屏时是系统的液态玻璃弹窗，只放最常用的几样；往上拉满，系统会换成不透明的整页，这时显示全部内容。
struct RechargeView: View {
    var kind: RechargeKind
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage private var way: PayWay
    @State private var desk: RechargeDesk?
    @State private var chosen: Int?
    @State private var typed = ""
    @State private var problem: SchoolError?
    @State private var step = Step.choosing
    /// 学校说现在不办理。
    @State private var closed: ClosedNotice?
    @State private var before: Decimal?
    /// 用玉兰卡付会当场扣钱，先问一句。
    @State private var confirms = false
    @State private var isReadingBalance = false
    @State private var isLoading = false
    /// 半屏时要不要问校区。以前选过就不问。
    @State private var asksCampus: Bool?
    /// 去过付款应用了，回来就该查结果。
    @State private var hasLeft = false
    @State private var web: WebRoute?
    @State private var detent = UserDefaults.standard.bool(forKey: Preference.startExpanded) ? PresentationDetent.large : RechargeView.half
    @FocusState private var isTyping: Bool

    /// iPad 的弹窗本来就矮，一半高放不下，直接给够高度。
    private static let half: PresentationDetent = UIDevice.current.userInterfaceIdiom == .pad ? .height(450) : .medium

    init(kind: RechargeKind) {
        self.kind = kind
        _way = AppStorage(wrappedValue: kind == .card ? PayWay.wechat : .campusCard, Self.wayKey(kind))
        _chosen = State(initialValue: kind == .card ? 50 : 20)
        _isReadingBalance = State(initialValue: kind == .card)
    }

    private static func wayKey(_ kind: RechargeKind) -> String {
        switch kind {
        case .card: Preference.payWay
        case .network: Preference.networkPayWay
        case .electricity: Preference.electricPayWay
        }
    }

    private enum Step: Equatable {
        case choosing, ordering
        /// 付款应用已经打开，等人回来。
        case paying(RechargeOrder)
        case checking(RechargeOrder)
        case unsure(RechargeOrder, String?)
        case done(RechargeOrder)
    }

    private var amount: String? { chosen.map(String.init) ?? RechargeDesk.amount(typed, upTo: kind.largest) }
    /// 还没读到时先按上次的排，读到以后就不会多一行少一行。
    private var ways: [PayWay] { desk?.ways ?? RechargeMemory.ways(kind) ?? kind.ways }
    private var amounts: [Int] { desk?.amounts ?? RechargeMemory.amounts(kind) ?? kind.usualAmounts }
    private var isExpanded: Bool { detent == .large || sizeClass == .regular }

    /// 半屏只放几个常用金额，已经选中的一定在里面。
    private var fewAmounts: [Int] {
        let usual = amounts.filter { (kind == .card ? [20, 50, 100] : [10, 20, 50]).contains($0) }
        let few = usual.isEmpty ? Array(amounts.prefix(3)) : usual
        guard let chosen, !few.contains(chosen) else { return few }
        return (few + [chosen]).sorted()
    }

    /// 充的那边现在有多少钱，电费是还剩多少度。
    private var balance: String? { kind == .card ? model.balance.value?.amount : desk?.balance ?? lastBalance }

    /// 没到开放时间时查不了，先写上次读到的。
    private var lastBalance: String? {
        guard desk == nil, closedHint != nil else { return nil }
        return kind == .network ? model.network.value?.amount : model.electricity.value?.left
    }

    /// 用玉兰卡充网费时，卡里的钱够不够。没读到余额就让学校去判断。
    private var isShort: Bool {
        guard way.paysAtOnce, let amount = amount.flatMap({ Decimal(string: $0) }), let card = model.balance.value.flatMap({ Decimal(string: $0.amount) }) else { return false }
        return amount > card
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .choosing, .ordering: form
                case .paying(let order): status(order, "arrow.up.forward.app.fill", "等待付款", "付款后返回此页，将自动查询结果") { checkButton(order) }
                case .checking(let order): status(order, nil, "正在查询充值结果", "通常只需几秒") { EmptyView() }
                case .unsure(let order, let reason): status(order, "clock.badge.questionmark.fill", order.way.paysAtOnce ? "充值结果未知" : "未查到付款", unsureText(order, reason)) { checkButton(order) }
                case .done(let order): done(order)
                }
            }
            .navigationTitle(kind.title)
            .softTopEdge()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭", systemImage: "xmark") { dismiss() } }
                if isExpanded {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("更多", systemImage: "ellipsis") {
                            if kind == .card { Button("自动充值设置", systemImage: "arrow.triangle.2.circlepath") { web = model.cardRoute("自动充值", .autoRecharge) } }
                            Button("打开网页版", systemImage: "safari") { web = model.cardRoute(kind.title, kind.page) }
                        }
                    }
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
            // 离开的时候可能已经到了开放时间。
            if phase == .active, desk == nil, closed != nil { Task { await load() } }
            checkIfBack()
        }
        .onChange(of: step) { checkIfBack() }
        .sensoryFeedback(.success, trigger: step) { _, step in if case .done = step { true } else { false } }
    }

    // MARK: 选金额和付款方式

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: isExpanded ? 24 : 14) {
                VStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(kind == .card && isExpanded ? "当前余额" : kind.balanceTitle).foregroundStyle(.secondary)
                        Spacer()
                        BalanceSlot(amount: isReadingBalance ? nil : balance, size: 28, unit: kind.unit, low: model.isLow(kind.bill) ? Palette.warning : nil, note: balanceNote)
                    }
                    if isExpanded, kind == .electricity {
                        HStack {
                            Text("宿舍").foregroundStyle(.secondary)
                            Spacer()
                            Text(desk?.room ?? model.electricity.value?.room ?? (closedHint == nil ? "正在查询" : "—"))
                        }
                        .frame(minHeight: 34)
                    }
                    if showsCampus { campusPicker }
                }
                .padding(.horizontal, isExpanded ? 16 : 4)
                .padding(.vertical, isExpanded ? 16 : 0)
                .background { if isExpanded { surface } }
                if let problem, showsProblem { LoadIssue(error: problem, isCompact: !isExpanded) { await load() } }
                VStack(alignment: .leading, spacing: 12) {
                    if isExpanded { SectionTitle(text: "充值金额") }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: isExpanded ? 3 : fewAmounts.count), spacing: 10) {
                        ForEach(isExpanded ? amounts : fewAmounts, id: \.self) { value in amountButton(value) }
                    }
                    amountField
                    if chosen == nil, !typed.isEmpty, amount == nil {
                        Text("请输入 0.01 至 \(String(kind.largest)) 之间的金额，最多两位小数").font(.footnote).foregroundStyle(Palette.warning)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    if isExpanded { SectionTitle(text: "支付方式") }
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
                }
            }
            .padding(.horizontal, isExpanded ? 16 : 20)
            .padding(.vertical, isExpanded ? 16 : 4)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) { bottomBar }
    }

    /// 当前的支付方式不在开放时间。
    private var closedHint: String? { way.closedNotice(at: AppClock.now) ?? closed?.message }

    /// 一次只留一条提示：没到开放时间读不出来，就只写开放时间。付款时出的错一定要写。
    private var showsProblem: Bool { problem != nil && (desk != nil || closedHint == nil) }

    /// 放在按钮上面，半屏时也不会被挤到看不见的地方。
    @ViewBuilder private var hint: some View {
        if let closedHint, !showsProblem {
            Label(closedHint, systemImage: "moon.zzz.fill").foregroundStyle(.secondary)
        } else if isShort {
            Label("玉兰卡余额不足，当前 ¥\(model.balance.value?.amount ?? "0")", systemImage: "exclamationmark.circle.fill").foregroundStyle(Palette.warning)
        }
    }

    /// 没有数字可显示时写什么。还在读的时候为空，只放占位。
    private var balanceNote: String? {
        if isReadingBalance { return nil }
        if closedHint != nil, desk == nil, !isLoading { return "暂未开放" }
        if problem != nil { return "读取失败" }
        return kind != .card && desk != nil && desk?.campus == nil ? "请选择校区" : nil
    }

    /// 半屏时只有还不知道校区才问。这一行出不出现，在读之前就定下来。
    private var showsCampus: Bool {
        guard kind != .card, desk?.campuses.isEmpty != true, desk != nil || closedHint == nil else { return false }
        return isExpanded || asksCampus ?? needsCampus
    }

    /// 电费会自己把校区找出来，只有网费第一次要问。
    private var needsCampus: Bool { kind == .network && model.knownCampus(kind) == nil }

    private var campusPicker: some View {
        HStack {
            Text("校区").foregroundStyle(.secondary)
            Spacer()
            if let desk {
                Picker("校区", selection: Binding { desk.campus } set: { campus in Task { await move(to: campus) } }) {
                    if desk.campus == nil { Text("请选择").tag(String?.none) }
                    ForEach(desk.campuses) { Text($0.name).tag(String?.some($0.id)) }
                }
                .labelsHidden()
                .disabled(isReadingBalance || step == .ordering)
            } else {
                Text("某某校区").redacted(reason: .placeholder).modifier(Breathing())
            }
        }
        .frame(minHeight: 34)
    }

    /// 半透明的底，放在玻璃上和不透明的整页上都看得清。
    private var surface: some View { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.fill.tertiary) }

    private var amountField: some View {
        HStack {
            Text("¥").font(.title3.weight(.semibold)).foregroundStyle(typed.isEmpty ? .tertiary : .primary)
            TextField("其他金额，最多 \(String(kind.largest))", text: $typed)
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
                Text("更换").font(.subheadline).foregroundStyle(.secondary)
                Image(systemName: "chevron.up").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel("支付方式：\(way.title)，轻点更换")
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
                    Text(hint(option)).font(.footnote).foregroundStyle(.secondary)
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

    private func hint(_ option: PayWay) -> String {
        if option.paysAtOnce { return "从玉兰卡扣款" + (model.balance.value.map { "，余额 ¥\($0.amount)" } ?? "") }
        return option.paysInApp ? "跳转到应用支付" : "在银行网页支付"
    }

    /// 和校园服务的图标一个样子：浅底色上放学校给的图，没有图时用符号。
    private func wayIcon(_ option: PayWay) -> some View {
        let size: CGFloat = 40
        return SchoolImage(address: desk?.icons[option] ?? RechargeMemory.icon(option), tint: option.tint) {
            Image(systemName: option.symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(option.tint.solid)
        }
        .padding(size * 0.14)
        .frame(width: size, height: size)
        .background(option.tint.fill, in: .rect(cornerRadius: size * 0.3, style: .continuous))
        .accessibilityHidden(true)
    }

    /// 键盘出来时，右边多一个对勾用来收起键盘，和充值按钮排在一起，下面留出空隙。
    private var bottomBar: some View {
        VStack(spacing: 10) {
            hint.font(.footnote).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                payButton
                if isTyping {
                    Button("完成", systemImage: "checkmark") { isTyping = false }
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .controlSize(.large)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, isTyping ? 14 : 10)
        .animation(.smooth(duration: 0.25), value: isTyping)
        .animation(.smooth(duration: 0.25), value: closedHint)
    }

    private var payButton: some View {
        Button { if way.paysAtOnce { confirms = true } else { Task { await pay() } } } label: {
            Group {
                if step == .ordering { ProgressView() } else { Text(amount.map { "用\(way.title)充值 ¥\($0)" } ?? "请输入金额").monospacedDigit() }
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: 440, minHeight: 28)
        }
        // 弹窗本身就是玻璃，按钮用实色，不再叠一层。
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(Palette.action)
        .controlSize(.large)
        .disabled(amount == nil || step == .ordering || isShort || isReadingBalance || (model.mode == .signedIn && (desk == nil || kind != .card && balance == nil)))
        .confirmationDialog("用玉兰卡支付 ¥\(amount ?? "") \(kind.fee)？", isPresented: $confirms, titleVisibility: .visible) {
            Button("支付 ¥\(amount ?? "")") { Task { await payFromCard() } }
        } message: {
            Text((OwnerCheck.name.map { $0 + "验证通过后" } ?? "确认后") + "立即扣款，无法撤回。")
        }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        problem = nil
        if asksCampus == nil { asksCampus = needsCampus }
        if UserDefaults.standard.bool(forKey: Preference.startTyping) { isTyping = true }
        if UserDefaults.standard.bool(forKey: Preference.startLoading) { try? await Task.sleep(for: .seconds(600)) }
        let card = Task { await readCard() }
        do {
            let desk = try await model.rechargeDesk(kind)
            self.desk = desk
            closed = nil
            if desk.campus == nil { asksCampus = true }
            RechargeMemory.keep(desk, for: kind)
            model.keep(desk)
            // 还没在这里选过的话，用学校记着的上次那种。
            if kind != .card, UserDefaults.standard.string(forKey: Self.wayKey(kind)) == nil, let last = desk.lastWay { way = last }
            if !desk.ways.contains(way), let first = desk.ways.first { way = first }
            if let chosen, !desk.amounts.contains(chosen) { self.chosen = desk.amounts.first }
        } catch is CancellationError {
        } catch SchoolError.closed(let notice) {
            closed = notice
        } catch { problem = error as? SchoolError ?? .unavailable(SchoolError.describe(error)) }
        await card.value
        if UserDefaults.standard.bool(forKey: Preference.startPaying) { step = .paying(RechargeOrder(way: .wechat, amount: "50", door: .page(""))) }
    }

    /// 充网费和电费时也要知道卡里够不够，只是不用占位等它。
    private func readCard() async {
        if kind == .card { isReadingBalance = true }
        await model.rereadBalance()
        if kind == .card { isReadingBalance = false }
    }

    /// 换个校区，网费余额或者剩余电量也要跟着换。
    private func move(to campus: String?) async {
        guard let campus, var moved = desk, moved.campus != campus else { return }
        (moved.campus, moved.balance, moved.meter, moved.room) = (campus, nil, nil, nil)
        desk = moved
        problem = nil
        isReadingBalance = true
        defer { isReadingBalance = false }
        do {
            let filled = try await model.filled(moved)
            desk = filled
            model.keep(filled)
        } catch is CancellationError {
        } catch { problem = error as? SchoolError ?? .unavailable(SchoolError.describe(error)) }
    }

    // MARK: 付款和查结果

    /// 面容 ID 看一眼就过，所以前面还有一步确认，免得手滑。没设锁屏密码的手机只有那一步。
    private func payFromCard() async {
        if model.mode == .signedIn, await OwnerCheck.ask("用玉兰卡支付 ¥\(amount ?? "") \(kind.fee)") == .refused {
            model.notice = "验证未通过，未扣款"
            return
        }
        await pay()
    }

    private func pay() async {
        guard let amount, step == .choosing else { return }
        guard model.mode == .signedIn, let desk else {
            model.notice = "演示模式不支持充值"
            return
        }
        isTyping = false
        problem = nil
        step = .ordering
        hasLeft = false
        before = balance.flatMap { Decimal(string: $0) }
        do {
            let order = try await model.openRecharge(amount, by: way, at: desk)
            if way.paysAtOnce {
                if order.door == .paid { await finish(order) } else { await check(order) }
            } else if way.paysInApp {
                if await PaymentDoor().open(order.door) {
                    step = .paying(order)
                } else {
                    step = .choosing
                    problem = .unavailable("无法打开\(way == .wechat ? "微信" : "支付宝")，请确认已安装，或更换支付方式。本次未扣款。")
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
            await readBalance()
            if let before, let now = balance.flatMap({ Decimal(string: $0) }), now > before { return await finish(order) }
        }
        step = .unsure(order, reason)
    }

    private func readBalance() async {
        if kind == .card { return await model.refreshBalance() }
        if let desk, let filled = try? await model.filled(desk) {
            self.desk = filled
            model.keep(filled)
        }
    }

    private func finish(_ order: RechargeOrder) async {
        step = .done(order)
        if kind != .card { await readBalance() }
        await model.refreshMoney()
    }

    private func unsureText(_ order: RechargeOrder, _ reason: String?) -> String {
        if order.way.paysAtOnce { return "学校没有响应，可能已经扣款。请勿重复充值，可稍后再查，或查看玉兰卡流水。" }
        return "未付款不会扣费，订单几分钟后自动失效。如已付款，到账可能有延迟，请稍后再查。" + (reason.map { "\n学校说明：\($0)" } ?? "")
    }

    private func checkButton(_ order: RechargeOrder) -> some View {
        VStack(spacing: 12) {
            Button { Task { await check(order) } } label: { Text("查询结果").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .tint(Palette.action)
            Button { step = .choosing } label: { Text(order.way.paysAtOnce ? "重新选择" : "未付款，重新选择").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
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
                Text("充值成功 ¥\(order.amount)").font(.title2.weight(.bold)).monospacedDigit()
                if let balance { Text("\(kind.balanceTitle) \(kind.unit == .yuan ? "¥\(balance)" : "\(balance) 度")，到账可能有延迟").font(.subheadline).monospacedDigit().foregroundStyle(.secondary) }
                Button { dismiss() } label: { Text("完成").frame(maxWidth: .infinity) }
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

private extension RechargeKind {
    var balanceTitle: String {
        switch self {
        case .card: "余额"
        case .network: "网费余额"
        case .electricity: "剩余电量"
        }
    }

    var fee: String { self == .electricity ? "电费" : "网费" }
    var unit: MoneyUnit { self == .electricity ? .degree : .yuan }

    var bill: Bill {
        switch self {
        case .card: .card
        case .network: .network
        case .electricity: .electricity
        }
    }

    var page: SchoolLinks.CardPage {
        switch self {
        case .card: .recharge
        case .network: .netPay
        case .electricity: .electricity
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
        case .campusCard: "creditcard.fill"
        }
    }

    var tint: Palette.Tint {
        switch self {
        case .wechat: Palette.tint(7)
        case .alipay: Palette.tint(0)
        case .unionPay: Palette.tint(9)
        case .ccb: Palette.tint(6)
        case .campusCard: Palette.tint(4)
        }
    }

    /// 等着付款时那个大符号的颜色。
    var color: Color { tint.solid }
}
