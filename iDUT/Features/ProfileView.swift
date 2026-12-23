import SwiftUI

struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Preference.appearance) private var appearance = Appearance.system
    @AppStorage(Preference.showWeekend) private var showWeekend = false
    @AppStorage(Preference.timetableAsList) private var asList = false
    @AppStorage(Preference.alwaysShowsLockBalance) private var alwaysShowsLockBalance = false
    @State private var confirmsSignOut = false
    @State private var hasTrace = false
    @State private var reviewsTrace = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Section { identity }
                    if model.needsSignIn {
                        Section {
                            Label("登录状态失效了，有些内容更新不了", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.warning)
                            Button("重新登录") { model.isSigningIn = true }
                        }
                    }
                    Section("显示") {
                        Picker("外观", selection: $appearance) {
                            ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                        }
                        Toggle("课表总是显示周末", isOn: $showWeekend)
                        Toggle("课表用列表显示", isOn: $asList)
                        NavigationLink("首页常用服务") { PinEditor() }
                        ForEach(ActionPlace.allCases, id: \.self) { place in
                            NavigationLink(place.title) { QuickActionEditor(place: place) }
                        }
                        NavigationLink("小组件和灵动岛") { WidgetGuide() }
                        NavigationLink { ExamReminderView() } label: {
                            LabeledContent("考试提醒", value: model.remindsExams ? model.examReminders.map(\.length).joined(separator: "、") : "关")
                        }
                    }
                    Section("内容更新时间") {
                        updated("课表", model.timetable.updatedAt)
                        updated("考试", model.exams.updatedAt)
                        updated("玉兰卡余额", model.balance.updatedAt)
                        updated("交易流水", model.trades.updatedAt)
                        updated("服务列表", model.services.updatedAt)
                        if model.sports.updatedAt != nil { updated("体育打卡", model.sports.updatedAt) }
                        if model.mode == .signedIn || UserDefaults.standard.bool(forKey: Preference.startAtBottom) { WidgetReadStatus() }
                        LabeledContent("锁屏余额", value: Provisioning.hidesLockBalance ? "解锁后才显示" : alwaysShowsLockBalance ? "一直显示" : "点一下才显示").id("锁屏余额")
                    }
                    Section {
                        Button("录一次网费充值", systemImage: "record.circle") { Task { await model.recordCardPage(.netPay) } }
                        if hasTrace { Button("查看上次的记录", systemImage: "doc.text.magnifyingglass") { reviewsTrace = true } }
                    } header: {
                        Text("诊断")
                    } footer: {
                        Text("会自动进入“网费充值”。选好金额，把微信和支付宝各点一次，跳过去就返回，不用付款，再点“结束记录”。")
                    }
                    Section {
                        NavigationLink("关于") { AboutView() }
                        Button(model.mode == .demo ? "退出演示" : "退出登录", role: .destructive) { confirmsSignOut = true }
                            .confirmationDialog(
                                model.mode == .demo ? "退出演示？" : "退出登录？", isPresented: $confirmsSignOut, titleVisibility: .visible
                            ) {
                                Button(model.mode == .demo ? "退出演示" : "退出并清除本机数据", role: .destructive) { Task { await model.signOut() } }
                            } message: {
                                Text(model.mode == .demo ? "会回到开始页面。" : "本机保存的密码、登录凭据、课表和流水都会删除，学校那边的数据不受影响。")
                            }
                    }
                }
                .task { if UserDefaults.standard.bool(forKey: Preference.startAtBottom) { proxy.scrollTo("锁屏余额", anchor: .center) } }
                .sheet(isPresented: $reviewsTrace, onDismiss: { hasTrace = PageRecorder.lastText != nil }) { TraceReview() }
                .onAppear { hasTrace = PageRecorder.lastText != nil }
                .onChange(of: model.web) { _, _ in hasTrace = PageRecorder.lastText != nil }
                .navigationTitle("我的")
                .softTopEdge()
            }
        }
    }

    private var identity: some View {
        HStack(spacing: 14) {
            Text(String(model.name.prefix(1)))
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(LinearGradient(colors: DayPhase.day.sky, startPoint: .top, endPoint: .bottom), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name).font(.title3.weight(.semibold))
                Text(model.studentNumber).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if model.mode == .demo {
                Button("登录") { model.isSigningIn = true }.buttonStyle(.glassProminent).tint(Palette.action)
            }
        }
        .padding(.vertical, 4)
    }

    private func updated(_ title: String, _ date: Date?) -> some View {
        LabeledContent(title, value: date.map { "\(SchoolCalendar.monthDay($0)) \(SchoolCalendar.time($0))" } ?? "还没有")
    }
}

/// 小组件有没有在自己更新，一眼就能看出来。点开能看每一次的时间。
private struct WidgetReadStatus: View {
    @Environment(AppModel.self) private var model
    @State private var sources = [ReloadLog.Source.balance]
    @State private var records: [ReloadLog.Source: ReloadLog.Record] = [:]
    @State private var canRead = true

    var body: some View {
        ForEach(sources, id: \.self) { source in
            let record = records[source] ?? .init()
            NavigationLink {
                WidgetReadHistory(title: source.title, record: record)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("\(source.title)自动更新", value: canRead ? summary(record) : "签名不支持")
                    if let problem = record.problem { Text(problem).font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
        .onAppear {
            let log = ReloadLog()
            sources = ReloadLog.Source.allCases.filter { $0 == .balance || log.isPlaced($0) }
            records = Dictionary(uniqueKeysWithValues: sources.map { ($0, log.record($0)) })
            canRead = model.mode == .demo || KeychainStore(.widget).loadSession() != nil
        }
    }

    private func summary(_ record: ReloadLog.Record) -> String {
        guard let last = record.times.first else { return "还没有" }
        let count = record.count(on: .now)
        return count > 0 ? "今天 \(count) 次 · \(SchoolCalendar.time(last))" : "\(SchoolCalendar.monthDay(last)) \(SchoolCalendar.time(last))"
    }
}

/// 每一次自动更新的时间。
private struct WidgetReadHistory: View {
    var title: String
    var record: ReloadLog.Record

    var body: some View {
        List {
            Section {
                if let problem = record.problem { Text(problem).font(.subheadline).foregroundStyle(Palette.warning) }
                if record.times.isEmpty { Text("还没有").foregroundStyle(.secondary) }
                ForEach(record.times, id: \.self) { time in
                    LabeledContent(SchoolCalendar.monthDay(time), value: SchoolCalendar.time(time)).monospacedDigit()
                }
            } footer: {
                Text("只记小组件到时间自己更新的，打开应用和点小组件上的按钮带来的都不算。小组件请系统每 10 分钟更新一次，实际隔多久由系统决定。")
            }
        }
        .navigationTitle("\(title)自动更新")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AboutView: View {
    var body: some View {
        List {
            Section {
                Text("这是个人自用的非官方客户端，与大连理工大学没有隶属关系。数据都来自学校自己的系统，学校改接口后可能会失效。")
            }
            Section("账号安全") {
                Text("密码加密后只发给学校的登录接口。选了“记住密码”时，密码存在这台设备的钥匙串里，不会同步，也不会备份。")
                Text("登录凭据也只存在钥匙串里，余额小组件用它来自己更新，但读不到密码。学校网页的登录状态只留在内存中，关掉应用就没了。体育平台的凭据例外，也存在钥匙串里，好让小组件更新次数。")
            }
            Section("来源与许可") {
                Text("登录、课表、考试、余额、服务列表和体育平台的接口逻辑移植自 zhchmmx 的 my-dut，以 GPL-3.0 许可发布，所以本应用同样遵循 GPL-3.0。以后如果把它发给别人，要一并提供源代码。")
                Text("界面思路参考了 Loooif 的 Better-iDUT，没有使用它的代码。")
            }
        }
        .navigationTitle("关于")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
    }
}
