import SwiftUI

/// 自己加一门课，或者改以前加的。
struct CourseEditor: View {
    @State var course: OwnCourse
    /// 保存或删除以后再做的事。
    var onDone: () -> Void = {}

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var original: OwnCourse?
    @State private var confirmsDelete = false
    @FocusState private var typesName: Bool

    private var table: Timetable? { model.timetable.value }
    private var isNew: Bool { !model.ownCourses.contains { $0.id == course.id } }
    private var clashes: [String] {
        var names: [String] = []
        for meeting in model.schedule?.clashes(with: course) ?? [] where !names.contains(meeting.name) { names.append(meeting.name) }
        return names
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("课程名", text: $course.name).focused($typesName).submitLabel(.done)
                    TextField("老师（可以不填）", text: $course.teachers).submitLabel(.done)
                }
                ForEach($course.times) { $time in
                    Section {
                        TimeRows(time: $time, slots: table?.slots ?? TimeSlot.standard)
                        if course.times.count > 1 {
                            Button("去掉这个时段", role: .destructive) { withAnimation { course.times.removeAll { $0.id == time.id } } }
                        }
                    } header: {
                        Text(course.times.count > 1 ? "时段 \((course.times.firstIndex { $0.id == time.id } ?? 0) + 1)" : "上课时间")
                    }
                }
                Section {
                    Button("再加一个时段", systemImage: "plus") { withAnimation { addTime() } }
                } footer: {
                    if !clashes.isEmpty { Text("和\(clashes.prefix(3).map { "“\($0)”" }.joined(separator: "、"))撞时间，课表里会并排显示。") }
                }
                Section {
                    WeekPicker(weeks: $course.weeks, count: max(table?.weekCount ?? 18, course.weeks.max() ?? 0), current: table?.week(on: AppClock.now))
                } header: {
                    Text("哪几周上")
                } footer: {
                    if course.weeks.isEmpty { Text("至少选一周").foregroundStyle(Palette.warning) }
                }
                if !isNew {
                    Section {
                        Button("删除这门课", role: .destructive) { confirmsDelete = true }
                            .confirmationDialog("删除“\(course.name)”？", isPresented: $confirmsDelete, titleVisibility: .visible) {
                                Button("删除", role: .destructive) {
                                    model.remove(course)
                                    finish()
                                }
                            }
                    }
                }
            }
            .navigationTitle(isNew ? "加一门课" : "编辑课程")
            .softTopEdge()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", systemImage: "checkmark") {
                        model.save(course)
                        finish()
                    }
                    .disabled(!course.isReady)
                }
            }
        }
        // 填了一半时不让一划就没了。
        .interactiveDismissDisabled(original != nil && original != course)
        .onAppear {
            if original == nil { original = course }
            if isNew { typesName = true }
        }
    }

    private func finish() {
        dismiss()
        onDone()
    }

    private func addTime() {
        var time = course.times.last ?? .init(weekday: 1, startUnit: 1, endUnit: 2)
        time.id = UUID()
        time.weekday = time.weekday % 7 + 1
        course.times.append(time)
    }
}

private struct TimeRows: View {
    @Binding var time: OwnCourse.Time
    var slots: [TimeSlot]

    var body: some View {
        Picker("星期", selection: $time.weekday) {
            ForEach(1...7, id: \.self) { Text(SchoolCalendar.weekdayName($0)).tag($0) }
        }
        Picker("从", selection: Binding { time.startUnit } set: { unit in
            // 往后挪时长度不变，不用再改一次结束。
            let length = max(0, time.endUnit - time.startUnit)
            time.startUnit = unit
            time.endUnit = min(unit + length, slots.last?.index ?? unit)
        }) {
            ForEach(slots, id: \.index) { Text("第 \($0.index) 节  \($0.startText)").tag($0.index) }
        }
        Picker("到", selection: $time.endUnit) {
            ForEach(slots.filter { $0.index >= time.startUnit }, id: \.index) { Text("第 \($0.index) 节  \($0.endText)").tag($0.index) }
        }
        TextField("地点（可以不填）", text: $time.room).submitLabel(.done)
    }
}

/// 点一格选一周，上面几个按钮一次选好常用的。
private struct WeekPicker: View {
    @Binding var weeks: [Int]
    var count: Int
    var current: Int?

    private var picks: [(String, [Int])] {
        let all = Array(1...count)
        return [("全部", all), ("单周", all.filter { $0 % 2 == 1 }), ("双周", all.filter { $0 % 2 == 0 }), ("清空", [])]
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                ForEach(picks, id: \.0) { title, list in
                    Button(title) { weeks = list }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .tint(weeks == list && !list.isEmpty ? Palette.accent : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .font(.subheadline.weight(.medium))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(1...count, id: \.self) { week in
                    let isOn = weeks.contains(week)
                    Button { toggle(week) } label: {
                        Text("\(week)")
                            .font(.body.weight(isOn ? .semibold : .regular).monospacedDigit())
                            .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(isOn ? AnyShapeStyle(Palette.action) : AnyShapeStyle(.fill.tertiary), in: .rect(cornerRadius: 10))
                            .overlay { if week == current { RoundedRectangle(cornerRadius: 10).stroke(Palette.accent, lineWidth: 2) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("第 \(week) 周" + (week == current ? "，本周" : ""))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: weeks)
    }

    private func toggle(_ week: Int) {
        if let index = weeks.firstIndex(of: week) { weeks.remove(at: index) } else { weeks = (weeks + [week]).sorted() }
    }
}
