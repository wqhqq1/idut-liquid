import SwiftUI
import UIKit

/// 课前上岛的设置：提前多久，接下来是哪几节，还能马上试一次。
struct ClassIslandView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var isAllowed = true
    @State private var isTesting = false
    /// 系统允许在后台叫醒应用。省电模式也会关掉它。
    @State private var canWake = true

    var body: some View {
        let upcoming = model.upcomingClasses(now: AppClock.now)
        List {
            Section {
                ClassBanner(alert: sample(upcoming.first), phase: .before, isSample: true)
                    .background(Color(red: 0.05, green: 0.15, blue: 0.29), in: .rect(cornerRadius: 24, style: .continuous))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            Section {
                Toggle("课前显示在灵动岛", isOn: Binding(get: { model.showsClassIsland }, set: { model.setShowsClassIsland($0) }))
                if model.showsClassIsland {
                    Picker("提前时间", selection: Binding(get: { model.classIslandMinutes }, set: { model.setClassIslandMinutes($0) })) {
                        ForEach(ClassAlert.choices, id: \.self) { Text("\($0) 分钟").tag($0) }
                    }
                }
            } footer: {
                Text("锁屏和 Apple Watch 上也会显示，下课一分钟后自动关闭。"
                    + (canWake ? "" : "\n“后台 App 刷新”已关闭，下课后可能需要手动关闭。"))
            }
            if model.showsClassIsland {
                if !isAllowed { denied }
                Section {
                    ForEach(upcoming.prefix(6)) { alert in row(alert) }
                    if upcoming.isEmpty { Text(model.schedule == nil ? "暂无课表" : "未来一周没有课").foregroundStyle(.secondary) }
                } header: {
                    Text("即将显示")
                } footer: {
                    if !upcoming.isEmpty { Text("受系统限制，仅预先安排最近几节课，其余在打开应用时补上，或改为通知。") }
                }
                Section {
                    Button(isTesting ? "8 秒后显示，可先锁屏" : "测试") { Task { await test() } }.disabled(isTesting || !isAllowed)
                } footer: {
                    Text("模拟一节课，依次显示课前、上课中和下课，全程约 5 分钟。")
                }
            }
            Section {
                Button("关闭所有实时活动", role: .destructive) { Task { await closeEverything() } }
            } footer: {
                Text("包括用水码。之后的课程不受影响。")
            }
        }
        .navigationTitle("课程灵动岛")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
        // 从系统设置回来时再看一眼。
        .onChange(of: scenePhase, initial: true) {
            isAllowed = ClassIsland.isEnabled || model.mode == .demo
            canWake = UIApplication.shared.backgroundRefreshStatus == .available
        }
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
        if model.islandWaiting.contains(where: { $0.id == alert.id }) { return "灵动岛" }
        return model.noticeWaiting.contains { $0.id == alert.id } ? "通知" : nil
    }

    private func closeEverything() async {
        let count = await ClassIslandKeeper.closeEverything()
        model.checkWaterShown()
        model.notice = count > 0 ? "已关闭 \(count) 个实时活动" : "没有正在显示的实时活动。如灵动岛仍有残留，请重启手机"
    }

    private var denied: some View {
        Section {
            Label("i大工 的实时活动未开启", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.warning)
            Button("前往设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
    }

    private func test() async {
        isTesting = true
        do { try await ClassIsland.test() } catch { model.notice = "暂时无法显示，请稍后重试" }
        try? await Task.sleep(for: .seconds(10))
        isTesting = false
    }
}
