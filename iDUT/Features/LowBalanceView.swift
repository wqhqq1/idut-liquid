import SwiftUI
import UIKit

/// 玉兰卡、网费和电少到什么程度算不足，不足时发不发通知。
struct LowBalanceView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var permission = ExamAlarm.Permission.unknown

    var body: some View {
        List {
            Section {
                Toggle("不足时发通知", isOn: Binding { model.notifiesLow } set: { model.setNotifiesLow($0) })
                if model.notifiesLow, permission == .denied {
                    Label("系统里关掉了 i大工 的通知", systemImage: "bell.slash.fill").foregroundStyle(Palette.warning)
                    Button("去系统设置打开") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } footer: {
                Text("每次不足只提醒一条，充上以后重新算。晚上 11 点到早上 8 点之间读到的，早上 8 点再提醒。")
            }
            Section {
                picker("玉兰卡", \.card, LowLimits.cardChoices) { "少于 ¥\($0)" }
                picker("网费", \.networkDays, LowLimits.dayChoices) { "不够 \($0) 天" }
                picker("电费", \.electricity, LowLimits.electricityChoices) { "少于 \($0) 度" }
            } header: {
                Text("多少算不足")
            } footer: {
                Text("不足时，应用和小组件上的数字会变成橙色，旁边多一个小叹号。")
            }
        }
        .navigationTitle("余额不足提醒")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
        .task(id: scenePhase) { permission = await ExamAlarm.permission() }
        .onChange(of: model.notifiesLow) { _, isOn in if isOn { Task { permission = await ExamAlarm.ask() } } }
    }

    private func picker(_ title: String, _ path: WritableKeyPath<LowLimits, Int>, _ choices: [Int], _ name: @escaping (Int) -> String) -> some View {
        Picker(title, selection: Binding { model.lowLimits[keyPath: path] } set: { value in
            var limits = model.lowLimits
            limits[keyPath: path] = value
            model.setLowLimits(limits)
        }) {
            ForEach(choices, id: \.self) { Text(name($0)).tag($0) }
        }
    }
}
