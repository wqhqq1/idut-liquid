import SwiftUI

struct ExamsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let now = AppClock.now
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if let error = model.exams.error {
                    LoadIssue(error: error) { await model.refreshExams() }
                }
                if let board = model.exams.value {
                    let upcoming = board.upcoming(at: now), finished = board.finished(at: now)
                    if board.exams.isEmpty {
                        ContentUnavailableView("还没有考试安排", systemImage: "checkmark.seal", description: Text("学校公布后会出现在这里"))
                            .padding(.top, 60)
                    }
                    ForEach(upcoming) { ExamCard(exam: $0, now: now) }
                    if !finished.isEmpty {
                        SectionTitle(text: "已结束").padding(.top, 16)
                        ForEach(finished) { ExamCard(exam: $0, now: now).opacity(0.6) }
                    }
                } else if model.exams.isLoading {
                    ProgressView("正在读取考试安排，可能要十几秒").frame(maxWidth: .infinity).padding(.top, 80)
                }
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .refreshable { await model.pullToRefresh { await $0.refreshExams() } }
        .navigationTitle("考试安排")
        .softTopEdge()
        .navigationSubtitle(model.exams.value?.semesterName ?? "")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: HomePage.reminders) {
                    Label("考试提醒", systemImage: model.remindsExams ? "bell.badge" : "bell.slash")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("打开网页版", systemImage: "safari") {
                    model.openPage("考试安排", SchoolLinks.examArrange, agent: .desktop)
                }
            }
        }
    }
}

private struct ExamCard: View {
    var exam: Exam
    var now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(exam.courseName).font(.headline)
                Spacer(minLength: 8)
                if let days = exam.daysLeft(from: now) {
                    Text(days == 0 ? "今天" : days == 1 ? "明天" : "\(days) 天后")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(days <= 3 ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(Palette.accent))
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                FactLine(time, "clock")
                FactLine(exam.place ?? "地点待定", "mappin.and.ellipse")
                if let seat = exam.seat { FactLine("座位 \(seat)", "chair") }
                if let note = [exam.kind, exam.status, exam.remark].compactMap({ $0 }).first { FactLine(note, "info.circle") }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var time: String {
        guard let start = exam.start else { return exam.timeText }
        let day = "\(SchoolCalendar.monthDay(start)) \(SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: start)))"
        return "\(day) \(SchoolCalendar.time(start))" + (exam.end.map { " – \(SchoolCalendar.time($0))" } ?? "")
    }
}

/// 图标占同样的宽度，几行文字才能对齐。
private struct FactLine: View {
    var text: String
    var symbol: String

    init(_ text: String, _ symbol: String) {
        self.text = text
        self.symbol = symbol
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).frame(minWidth: 22).accessibilityHidden(true)
            Text(text)
        }
    }
}
