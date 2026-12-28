import SwiftUI

struct CourseDetail: View {
    var meeting: CourseMeeting
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var editing: OwnCourse?

    var body: some View {
        let table = model.schedule
        let tint = table?.tint(for: meeting.name) ?? Palette.tint(0)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(meeting.name).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: 14) {
                        row("clock", "\(SchoolCalendar.weekdayName(meeting.weekday)) \(table?.timeText(for: meeting) ?? "")", meeting.unitsText)
                        row("mappin.and.ellipse", meeting.room ?? "地点未公布", nil)
                        row("person", meeting.teachers ?? "老师未公布", nil)
                        row("calendar", meeting.weeksText, nil)
                        if meeting.ownID != nil { row("hand.point.up.left", "自行添加", nil) }
                    }
                    WeekDots(weeks: Set(meeting.weeks), count: table?.weekCount ?? 18, current: table?.week(on: AppClock.now), tint: tint)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭", systemImage: "xmark") { dismiss() }
                }
                if let own = model.ownCourse(of: meeting) {
                    ToolbarItem(placement: .topBarLeading) { Button("编辑", systemImage: "pencil") { editing = own } }
                }
            }
        }
        // 改完以后这一页的内容就旧了，一起收掉。
        .sheet(item: $editing) { course in CourseEditor(course: course) { dismiss() } }
        .presentationDetents([.medium, .large])
    }

    private func row(_ symbol: String, _ text: String, _ note: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 24)
            Text(text).font(.body)
            if let note { Text(note).font(.subheadline).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 整个学期哪几周有这门课。
private struct WeekDots: View {
    var weeks: Set<Int>
    var count: Int
    var current: Int?
    var tint: Palette.Tint

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 34), spacing: 8)], spacing: 8) {
            ForEach(1...count, id: \.self) { week in
                let held = weeks.contains(week)
                Text("\(week)")
                    .font(.footnote.weight(held ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(held ? AnyShapeStyle(tint.text) : AnyShapeStyle(.tertiary))
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(held ? AnyShapeStyle(tint.fill) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 10))
                    .overlay {
                        if week == current { RoundedRectangle(cornerRadius: 10).stroke(tint.solid, lineWidth: 2) }
                    }
            }
        }
        .accessibilityHidden(true)
    }
}
