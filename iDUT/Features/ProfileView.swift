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
                            Label("登录已过期，部分内容无法更新", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.warning)
                            Button("重新登录") { model.isSigningIn = true }
                        }
                    }
                    Section("显示") {
                        Picker("外观", selection: $appearance) {
                            ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                        }
                        Toggle("课表始终显示周末", isOn: $showWeekend)
                        Toggle("课表显示为列表", isOn: $asList)
                        NavigationLink("首页卡片") { HomeCardEditor() }
                        NavigationLink("首页常用服务") { PinEditor() }
                        ForEach(ActionPlace.allCases, id: \.self) { place in
                            NavigationLink(place.title) { QuickActionEditor(place: place) }
                        }
                        NavigationLink("小组件和灵动岛") { WidgetGuide() }
                        NavigationLink { DormitoryView() } label: {
                            LabeledContent("寝室与常用浴室", value: model.baths.dormitory.bath?.title ?? "未选择")
                        }
                        NavigationLink { ClassIslandView() } label: {
                            LabeledContent("课程灵动岛", value: model.showsClassIsland ? "提前 \(model.classIslandMinutes) 分钟" : "关")
                        }
                        NavigationLink { ExamReminderView() } label: {
                            LabeledContent("考试提醒", value: model.remindsExams ? model.examReminders.map(\.length).joined(separator: "、") : "关")
                        }
                        NavigationLink { LowBalanceView() } label: {
                            LabeledContent("余额与消费提醒", value: noticeStatus)
                        }
                    }
                    Section("内容更新时间") {
                        updated("课表", model.timetable.updatedAt)
                        updated("考试", model.exams.updatedAt)
                        updated("玉兰卡余额", model.balance.updatedAt)
                        updated("交易流水", model.trades.updatedAt)
                        updated("服务列表", model.services.updatedAt)
                        if model.usage.updatedAt != nil { updated("校园网流量", model.usage.updatedAt) }
                        if model.electricity.updatedAt != nil { updated("剩余电量", model.electricity.updatedAt) }
                        if model.sports.updatedAt != nil { updated("体育打卡", model.sports.updatedAt) }
                        if model.mode == .signedIn || UserDefaults.standard.bool(forKey: Preference.startAtBottom) { WidgetReadStatus() }
                        LabeledContent("锁屏余额", value: alwaysShowsLockBalance ? "始终显示" : "轻点后显示").id("锁屏余额")
                        LabeledContent("锁屏余额（数据保护）", value: Provisioning.protectsBalance ? "锁定时隐藏" : "锁定时也显示")
                    }
                    Section {
                        Button("录制网络自助", systemImage: "record.circle") { Task { await model.recordNetworkHelp() } }
                        Button("录制玉兰卡", systemImage: "record.circle") { Task { await model.recordCard() } }
                        Button("录制浴室查询", systemImage: "record.circle") { Task { await model.recordBaths() } }
                        if model.isRecordingPages {
                            Button("结束网页记录", systemImage: "stop.circle") { model.stopRecordingPages(); hasTrace = true; reviewsTrace = true }
                        } else if hasTrace { Button("查看上次记录", systemImage: "doc.text.magnifyingglass") { reviewsTrace = true } }
                        NavigationLink { SportsReadHistory() } label: { Label("体育打卡读取记录", systemImage: "figure.run") }
                    } header: {
                        Text("诊断")
                    } footer: {
                        Text("用于排查问题。记录会隐去个人信息，分享前可查看。")
                    }
                    Section {
                        NavigationLink { AboutView() } label: { LabeledContent("关于", value: AboutView.version) }
                        Button(model.mode == .demo ? "退出演示" : "退出登录", role: .destructive) { confirmsSignOut = true }
                            .confirmationDialog(
                                model.mode == .demo ? "退出演示？" : "退出登录？", isPresented: $confirmsSignOut, titleVisibility: .visible
                            ) {
                                Button(model.mode == .demo ? "退出演示" : "退出并清除本机数据", role: .destructive) { Task { await model.signOut() } }
                            } message: {
                                Text(model.mode == .demo ? "将返回登录页。" : "将删除本机保存的密码、登录凭据、课表、自行添加的课程和交易流水，不影响学校的数据。")
                            }
                    }
                }
                .task { if UserDefaults.standard.bool(forKey: Preference.startAtBottom) { proxy.scrollTo("锁屏余额", anchor: .center) } }
                .sheet(isPresented: $reviewsTrace, onDismiss: { hasTrace = PageRecorder.lastText != nil }) { TraceReview() }
                .onAppear { hasTrace = PageRecorder.lastText != nil }
                .task { await model.rereadFailed() }
                .onChange(of: model.web) { _, _ in hasTrace = PageRecorder.lastText != nil }
                .navigationTitle("我的")
                .softTopEdge()
            }
        }
    }

    private var noticeStatus: String {
        switch (model.notifiesLow, model.notifiesSpending) {
        case (true, true): "开"
        case (true, false): "仅余额不足"
        case (false, true): "仅消费"
        case (false, false): "关"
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
        LabeledContent(title, value: date.map { "\(SchoolCalendar.monthDay($0)) \(SchoolCalendar.time($0))" } ?? "暂无")
    }
}

/// 小组件有没有在自己更新，一眼就能看出来。点开能看每一次的时间。
private struct WidgetReadStatus: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var sources = [ReloadLog.Source.balance]
    @State private var records: [ReloadLog.Source: ReloadLog.Record] = [:]
    @State private var canRead = true
    @State private var canSignIn = true

    var body: some View {
        ForEach(sources, id: \.self) { source in
            let record = records[source] ?? .init()
            NavigationLink {
                WidgetReadHistory(source: source)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("\(source.title)自动更新", value: canRead ? summary(record) : "签名不支持")
                    if let problem = record.problem { Text(problem).font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("登录过期时", value: canSignIn ? "自动重新登录" : "需手动登录")
            if !canSignIn { Text("登录时开启“记住密码”，即可自动重新登录。").font(.footnote).foregroundStyle(.secondary) }
        }
        .onAppear(perform: read)
        // 停在这一页切出去再回来，数字也要跟着变。
        .onChange(of: scenePhase) { _, phase in if phase == .active { read() } }
    }

    private func read() {
        let log = ReloadLog()
        sources = ReloadLog.Source.allCases.filter { $0 == .balance || log.isPlaced($0) }
        records = Dictionary(uniqueKeysWithValues: sources.map { ($0, log.record($0)) })
        canRead = model.mode == .demo || KeychainStore(.widget).loadSession() != nil
        canSignIn = model.canSignInAgain
    }

    private func summary(_ record: ReloadLog.Record) -> String {
        guard let last = record.times.first else { return "暂无" }
        let count = record.count(on: .now)
        return count > 0 ? "今天 \(count) 次 · \(SchoolCalendar.time(last))" : "\(SchoolCalendar.monthDay(last)) \(SchoolCalendar.time(last))"
    }
}

struct AboutView: View {
    /// 比如 0.8.7（29）。括号里是第几次打包。
    static let version: String = {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "?")（\(info["CFBundleVersion"] as? String ?? "?")）"
    }()

    var body: some View {
        List {
            Section { LabeledContent("当前版本", value: Self.version).monospacedDigit() }
            Section {
                Text("非官方客户端，仅供个人使用，与大连理工大学无隶属关系。数据来自学校系统，学校调整接口后部分功能可能失效。")
            }
            Section("账号安全") {
                Text("密码加密后仅发送至学校的登录接口。开启“记住密码”后，密码保存在本机钥匙串中，不会同步或备份，用于登录过期后自动重新登录。")
                Text("登录凭据（含体育平台）保存在本机钥匙串中，供小组件更新使用。其他学校网页的登录状态仅保留在内存中，关闭应用后清除。")
            }
            Section("来源与许可") {
                Text("登录、课表、考试、余额、服务列表和体育平台的接口逻辑移植自 zhchmmx 的 my-dut（GPL-3.0）。本应用同样遵循 GPL-3.0，分发时需一并提供源代码。")
                Text("界面参考了 Loooif 的 Better-iDUT，未使用其代码。")
            }
        }
        .navigationTitle("关于")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
    }
}
