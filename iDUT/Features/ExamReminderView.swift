import SwiftUI
import UIKit

/// 考试提醒的设置：提前多久、响几次，以及接下来会响哪几条。
struct ExamReminderView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var permission = ExamAlarm.Permission.unknown
    @State private var addsOwn = false
    @State private var isTesting = false

    var body: some View {
        List {
            Section {
                Toggle("考试前提醒我", isOn: Binding(get: { model.remindsExams }, set: { model.setRemindsExams($0) }))
            } footer: {
                Text("提醒都排在这台手机里，不联网也会响。学校改了考试时间，应用更新后会跟着重排。")
            }
            if model.remindsExams {
                if permission == .denied { denied }
                Section("什么时候提醒") {
                    ForEach(model.examReminders) { reminder in
                        HStack {
                            Text(reminder.title)
                            Spacer()
                            Button("移除", systemImage: "minus.circle.fill") { withAnimation { remove(reminder) } }
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.red)
                                .buttonStyle(.borderless)
                                .accessibilityLabel("移除\(reminder.title)")
                        }
                    }
                    if model.examReminders.count < ExamReminder.limit { add }
                }
                Section {
                    ForEach(upcoming.prefix(8)) { alert in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(SchoolCalendar.monthDay(alert.at)) \(SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: alert.at))) \(SchoolCalendar.time(alert.at))")
                                .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Palette.accent)
                            Text(alert.title)
                            Text(alert.body).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if upcoming.isEmpty { Text(model.exams.value == nil ? "还没读到考试安排" : "没有要提醒的考试").foregroundStyle(.secondary) }
                } header: {
                    Text(upcoming.count > 8 ? "接下来（共 \(upcoming.count) 条，列出 8 条）" : "接下来")
                } footer: {
                    if waiting > 0 { Text("还有 \(waiting) 门考试没公布时间，公布后会自动加上。") }
                }
                Section {
                    Button(isTesting ? "5 秒后会响，可以先锁屏" : "试一条") { Task { await test() } }.disabled(isTesting || permission == .denied)
                }
            }
        }
        .navigationTitle("考试提醒")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $addsOwn) { OwnReminder { add($0) } }
        // 从系统设置回来时再看一眼权限。
        .task(id: scenePhase) { permission = await ExamAlarm.permission() }
        .onChange(of: model.remindsExams) { _, isOn in if isOn { Task { permission = await ExamAlarm.ask() } } }
    }

    private var upcoming: [ExamReminder.Alert] {
        ExamReminder.alerts(for: model.exams.value?.exams ?? [], model.examReminders, now: AppClock.now)
    }

    private var waiting: Int { (model.exams.value?.exams ?? []).filter { $0.start == nil }.count }

    private var denied: some View {
        Section {
            Label("系统里关掉了 i大工 的通知，提醒响不了", systemImage: "bell.slash.fill").foregroundStyle(Palette.warning)
            Button("去系统设置打开") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
    }

    private var add: some View {
        Menu {
            ForEach(ExamReminder.choices.filter { !model.examReminders.contains($0) }) { choice in
                Button(choice.title) { add(choice) }
            }
            Divider()
            Button("自己定时间", systemImage: "slider.horizontal.3") { addsOwn = true }
        } label: {
            Label("加一次提醒", systemImage: "plus")
        }
    }

    private func add(_ reminder: ExamReminder) {
        guard !model.examReminders.contains(reminder) else { return }
        withAnimation { model.setExamReminders(model.examReminders + [reminder]) }
    }

    private func remove(_ reminder: ExamReminder) { model.setExamReminders(model.examReminders.filter { $0 != reminder }) }

    private func test() async {
        if permission == .unknown { permission = await ExamAlarm.ask() }
        guard permission == .allowed else { return }
        isTesting = true
        await ExamAlarm.test(upcoming.first ?? .init(id: "test", at: .now, title: "示例考试", body: "明天 9:00 开考，还有 1 天。示例楼 A203，座位 37"))
        try? await Task.sleep(for: .seconds(6))
        isTesting = false
    }
}

/// 自己填提前多久。
private struct OwnReminder: View {
    var save: (ExamReminder) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var days = 0
    @State private var hours = 2
    @State private var minutes = 0

    private var total: Int { days * 1440 + hours * 60 + minutes }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    wheel("天", $days, Array(0...30))
                    wheel("小时", $hours, Array(0...23))
                    wheel("分钟", $minutes, Array(stride(from: 0, through: 55, by: 5)))
                }
                Text(total > 0 ? ExamReminder(minutes: total).title : "至少提前 5 分钟").font(.headline).foregroundStyle(total > 0 ? .primary : .secondary)
            }
            .padding(.horizontal, 16)
            .navigationTitle("自己定时间")
            .softTopEdge()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("加上", systemImage: "checkmark") { save(ExamReminder(minutes: total)); dismiss() }.disabled(total == 0)
                }
            }
        }
        .presentationDetents([.height(340)])
    }

    private func wheel(_ unit: String, _ value: Binding<Int>, _ choices: [Int]) -> some View {
        Picker(unit, selection: value) { ForEach(choices, id: \.self) { Text("\($0) \(unit)").tag($0) } }.pickerStyle(.wheel)
    }
}
