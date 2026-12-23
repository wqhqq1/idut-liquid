import SwiftUI

/// 本学期的体育打卡次数和它的组成。
struct SportsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let error = model.sports.error {
                    LoadIssue(error: error) { await model.refreshSports() }
                    if model.mode == .signedIn {
                        Button("看看卡在哪一步", systemImage: "list.bullet.rectangle") { model.homePath.append(.sportsReads) }.font(.subheadline)
                        Button("录下打开体育平台的过程", systemImage: "record.circle") { Task { await model.recordSports() } }.font(.subheadline)
                    }
                }
                if let count = model.sports.value {
                    board(count)
                    if let runs = count.runs { parts(runs, count.clubs ?? 0, count.contests ?? 0) }
                } else if model.sports.isLoading {
                    ProgressView("正在登录体育平台，要十几秒").frame(maxWidth: .infinity).padding(.top, 80)
                } else if model.sports.error == nil {
                    ContentUnavailableView {
                        Label("还没读过打卡次数", systemImage: "figure.run")
                    } actions: {
                        Button("读一次") { Task { await model.refreshSports() } }.buttonStyle(.glass)
                    }
                    .padding(.top, 40)
                }
            }
            .padding(16)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .task { if model.sports.value?.isDue(at: AppClock.now) != false { await model.refreshSports() } }
        .refreshable { await model.pullToRefresh { await $0.refreshSports() } }
        .navigationTitle("体育打卡")
        .softTopEdge()
        .toolbar {
            if let entry = SportsPlatform.entry(in: model.services.value ?? []) {
                ToolbarItem(placement: .topBarTrailing) { Button("打开网页版", systemImage: "safari") { model.open(entry) } }
            }
        }
    }

    private func board(_ count: SportsCount) -> some View {
        VStack(spacing: 18) {
            TrackGauge(progress: count.progress, lineWidth: 22) { SportsFigure(count: count, size: 58) }
                .frame(height: 168)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("已完成 \(count.done) 次，要求 \(count.required) 次")
            VStack(spacing: 4) {
                Text(count.leftText).font(.title3.weight(.semibold))
                Text(updated(count)).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .card(padding: 20)
        .animation(.smooth, value: count)
    }

    private func updated(_ count: SportsCount) -> String {
        if model.sports.isLoading { return "正在更新" }
        let time = SchoolCalendar.time(count.readAt)
        return SchoolCalendar.days(from: count.readAt, to: AppClock.now) == 0 ? "\(time) 更新" : "\(SchoolCalendar.monthDay(count.readAt)) \(time) 更新"
    }

    private func parts(_ runs: Int, _ clubs: Int, _ contests: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            row("健身长跑", "figure.run", runs, nil)
            Divider()
            row("体育社团", "person.3.fill", clubs, SportsCount.largestCredit)
            Divider()
            row("体育竞赛", "trophy.fill", contests, SportsCount.largestCredit)
        }
        .card()
    }

    private func row(_ title: String, _ symbol: String, _ times: Int, _ limit: Int?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(TrackGauge<EmptyView>.clay).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let limit { Text("最多算 \(limit) 次").font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer()
            Text("\(times) 次").font(.body.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
