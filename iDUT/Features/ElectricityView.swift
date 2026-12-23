import SwiftUI

/// 宿舍的剩余电量，和最近每天用了多少。
struct ElectricityView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = AppClock.adjust(context.date)
            ScrollView {
                VStack(spacing: 16) {
                    if let error = model.electricity.error { LoadIssue(error: error) { await model.refreshElectricity() } }
                    if let power = model.electricity.value {
                        money(power)
                        history(PowerUse(model.powerReadings, now: now, count: 14))
                        details(power, PowerUse(model.powerReadings, now: now), now)
                    } else if model.electricity.isLoading {
                        ProgressView("正在读取电量").frame(maxWidth: .infinity).padding(.vertical, 60)
                    }
                    Text("学校只给剩余电量，每天用多少是应用自己记下来算的。中间充过电的那一段不算。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                .padding(16)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.page)
        }
        .task { if model.electricity.value?.isDue(at: AppClock.now) != false { await model.refreshElectricity() } }
        .refreshable { await model.pullToRefresh { await $0.refreshElectricity() } }
        .navigationTitle("电费")
        .softTopEdge()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("打开网页版", systemImage: "safari") { model.web = model.cardRoute("电费充值", .electricity) }
            }
        }
    }

    private var tint: Color { model.isLow(.electricity) ? Palette.warning : Palette.power }

    private func money(_ power: Electricity) -> some View {
        HStack {
            PowerFigure(power: power, size: 52, isLow: model.isLow(.electricity))
            Spacer(minLength: 12)
            RechargeButton(kind: .electricity) { Text("充值").font(.body.weight(.semibold)).padding(.horizontal, 6) }
                .buttonStyle(.glassProminent)
                .tint(Palette.action)
                .controlSize(.large)
        }
        .card(padding: 20)
        .animation(.smooth, value: power)
    }

    private func history(_ use: PowerUse) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("最近两周").font(.headline)
            PowerBars(use: use, tint: tint, spacing: 6, showsDays: true).frame(height: 120)
        }
        .card(padding: 20)
    }

    private func details(_ power: Electricity, _ use: PowerUse, _ now: Date) -> some View {
        VStack(spacing: 12) {
            if let days = use.daysLeft(power.degrees), let last = SchoolCalendar.calendar.date(byAdding: .day, value: days, to: now) {
                row("还够用", days < 999 ? "约 \(days) 天，到 \(SchoolCalendar.monthDay(last))" : "很久")
                Divider()
            }
            if let perDay = use.perDay {
                row("最近每天约用", "\(Electricity.text(perDay)) 度")
                Divider()
            }
            if let today = use.days.last?.used {
                row("今天用了", "\(Electricity.text(today)) 度")
                Divider()
            }
            if let room = power.room {
                row("宿舍", room)
                Divider()
            }
            row("更新时间", model.electricity.isLoading ? "正在更新" : SchoolCalendar.time(power.readAt))
        }
        .card()
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).font(.body.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
