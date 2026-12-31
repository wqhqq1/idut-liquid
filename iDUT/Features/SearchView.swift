import SwiftUI

/// 标签栏右侧的搜索：服务、课程和考试一起找。
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var selected: CourseMeeting?

    private var keyword: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            List {
                if keyword.isEmpty {
                    Section("常用服务") {
                        ForEach(model.pinnedServices) { serviceRow($0) }
                    }
                } else {
                    results
                }
            }
            .overlay {
                if !keyword.isEmpty && services.isEmpty && courses.isEmpty && exams.isEmpty {
                    ContentUnavailableView("没有找到“\(keyword)”", systemImage: "magnifyingglass", description: Text("请尝试其他关键词"))
                }
            }
            .navigationTitle("搜索")
            .softTopEdge()
        }
        .searchable(text: $query, prompt: Text("服务、课程、老师、教室"))
        .sheet(item: $selected) { CourseDetail(meeting: $0) }
    }

    @ViewBuilder
    private var results: some View {
        if !services.isEmpty {
            Section("服务") { ForEach(services) { serviceRow($0) } }
        }
        if !courses.isEmpty, let table = model.schedule {
            Section("课程") {
                ForEach(courses) { meeting in
                    Button { selected = meeting } label: {
                        HStack(spacing: 12) {
                            Capsule().fill(table.tint(for: meeting.name).solid).frame(width: 4)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meeting.name)
                                Text([
                                    "\(SchoolCalendar.weekdayName(meeting.weekday)) \(table.timeText(for: meeting))", meeting.room, meeting.teachers
                                ].compactMap { $0 }.joined(separator: " · "))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(.primary)
                }
            }
        }
        if !exams.isEmpty {
            Section("考试") {
                ForEach(exams) { exam in
                    Button {
                        model.tab = .home
                        model.homePath = [.exams]
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exam.courseName)
                            Text(exam.timeText).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
        }
    }

    private func serviceRow(_ service: SchoolService) -> some View {
        ServiceLink(service: service) {
            HStack(spacing: 12) {
                ServiceIcon(service: service, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(service.name)
                    if !service.summary.isEmpty {
                        Text(service.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
        .foregroundStyle(.primary)
    }

    private func matches(_ texts: String?...) -> Bool {
        texts.contains { $0?.localizedCaseInsensitiveContains(keyword) ?? false }
    }

    private var services: [SchoolService] {
        model.serviceList.filter { matches($0.name, $0.summary) || ($0.isBathQuery && matches("浴室空位", "洗浴位置空余情况", "洗澡", "智能水控")) }
    }

    private var courses: [CourseMeeting] {
        (model.schedule?.meetings ?? []).filter { matches($0.name, $0.teachers, $0.room) }
    }

    private var exams: [Exam] {
        (model.exams.value?.exams ?? []).filter { matches($0.courseName, $0.place) }
    }
}
