import SwiftUI
import UIKit

/// 课前上岛的设置：提前多久，接下来是哪几节，还能马上试一次。
struct ClassIslandView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var isAllowed = true
    @State private var isTesting = false

    var body: some View {
        let upcoming = model.upcomingClasses(now: AppClock.now)
        List {
            Section {
                ClassBanner(alert: sample(upcoming.first), hasBegun: false, isOver: false, isSample: true)
                    .background(Color(red: 0.05, green: 0.15, blue: 0.29), in: .rect(cornerRadius: 24, style: .continuous))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            Section {
                Toggle("上课前自动上灵动岛", isOn: Binding(get: { model.showsClassIsland }, set: { model.setShowsClassIsland($0) }))
                if model.showsClassIsland {
                    Picker("提前多久", selection: Binding(get: { model.classIslandMinutes }, set: { model.setClassIslandMinutes($0) })) {
                        ForEach(ClassAlert.choices, id: \.self) { Text("\($0) 分钟").tag($0) }
                    }
                }
            } footer: {
                Text("到点由系统放上去，应用不用开着，锁屏和 Apple Watch 上也有。上一节还没下课时，等下课再换下一节。不想看了随时按叉关掉，下一节照常。")
            }
            if model.showsClassIsland {
                Section {
                    Toggle("下课一分钟后自动收掉", isOn: Binding(get: { model.closesClassIsland }, set: { model.setClosesClassIsland($0) }))
                } footer: {
                    Text(model.closesClassIsland ? "到时系统会叫醒应用来收掉，灵动岛会先弹一下，没有声音。下一节接着上岛时直接换成下一节。这也要占名额，一次能排的课会少一两节。"
                         : "下课时只清空内容，剩下的黑条等下一节上岛或打开应用时再收掉。")
                }
                if !isAllowed { denied }
                Section {
                    ForEach(upcoming.prefix(6)) { alert in row(alert) }
                    if upcoming.isEmpty { Text(model.schedule == nil ? "还没读到课表" : "接下来一周没有课").foregroundStyle(.secondary) }
                } header: {
                    Text("接下来")
                } footer: {
                    if !upcoming.isEmpty { Text("系统不让一次排太多，先排最近几节，每次打开应用或运行快捷指令“刷新小组件”时接着往后排。来不及排的课，到点改发一条普通通知，点开就会上岛。") }
                }
                Section {
                    Button(isTesting ? "8 秒后上岛，可以先锁屏或回到桌面" : "试一次") { Task { await test() } }.disabled(isTesting || !isAllowed)
                } footer: {
                    Text("假装 40 秒后上课，一分半后下课，再过一分钟收掉。橙色一圈走完就是上课，蓝色走满就是下课。")
                }
            }
            Section {
                Button("收掉正在显示的实时活动", role: .destructive) { Task { await closeEverything() } }
            } footer: {
                Text("岛上和锁屏上正在显示的都会收掉，用水码也算。排在后面的课不受影响。")
            }
        }
        .navigationTitle("课前上岛")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
        // 从系统设置回来时再看一眼。
        .onChange(of: scenePhase, initial: true) { isAllowed = ClassIsland.isEnabled || model.mode == .demo }
    }

    /// 最上面那张样子：借最近一节课的名字和教室，时间当作刚上岛。
    private func sample(_ next: ClassAlert?) -> ClassAlert {
        let start = Date.now + Double(model.classIslandMinutes) * 60
        return ClassAlert(name: next?.name ?? "大学物理", room: next?.room ?? "示例楼 A203", teachers: next?.teachers,
                          start: start, end: start + 95 * 60, showsAt: .now)
    }

    private func row(_ alert: ClassAlert) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(alert.name)
                Text("\(SchoolCalendar.relativeDay(alert.start, now: AppClock.now)) \(SchoolCalendar.time(alert.start)) – \(SchoolCalendar.time(alert.end)) · \(alert.room ?? "地点未公布")")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            if let way = way(of: alert) {
                Text("\(SchoolCalendar.time(alert.showsAt)) \(way)").font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Palette.accent)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func way(of alert: ClassAlert) -> String? {
        if model.islandWaiting.contains(where: { $0.id == alert.id }) { return "上岛" }
        return model.noticeWaiting.contains { $0.id == alert.id } ? "通知" : nil
    }

    private func closeEverything() async {
        let count = await ClassIslandKeeper.closeEverything()
        model.notice = count > 0 ? "收掉了 \(count) 个" : "系统里已经没有正在显示的了。岛上还留着黑条的话，重启手机就没了"
    }

    private var denied: some View {
        Section {
            Label("系统里关掉了 i大工 的实时活动，上不了岛", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.warning)
            Button("去系统设置打开") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
    }

    private func test() async {
        isTesting = true
        do { try await ClassIsland.test(closes: model.closesClassIsland) } catch { model.notice = "这次没排上，过一会儿再试" }
        try? await Task.sleep(for: .seconds(10))
        isTesting = false
    }
}
