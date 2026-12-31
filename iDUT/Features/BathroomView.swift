import SwiftUI

/// 查空位和选常用浴室用同一张列表。选中前只浏览，不会改动用水码。
struct BathroomView: View {
    var building: String?
    var selected: BathChoice?
    var pick: ((BathChoice) -> Void)?

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var areaID: String?
    @State private var last: BathReport?
    @State private var loading = false
    @State private var problem: SchoolError?
    @State private var request = UUID()
    @State private var availableOnly = false
    @State private var search = ""

    private var choice: BathChoice? { pick == nil ? model.baths.dormitory.bath : selected }
    private var room: String {
        if let building { return building }
        let saved = model.baths.dormitory.room
        return saved.isEmpty ? (model.electricity.value?.building ?? "") : saved
    }
    private var campus: String? { room == model.electricity.value?.building ? model.electricity.value?.campus : nil }
    private var target: String? {
        if let areaID { return areaID.isEmpty ? nil : areaID }
        return choice?.area.id
    }
    private var current: BathReport? {
        guard let last, target == nil || last.area.id == target else { return nil }
        return last
    }

    var body: some View {
        DetailPanels(spacing: 16) {
            if let last { selector(last) }
            if let problem {
                LoadIssue(error: problem) { await reload() }
                if last == nil, target != nil {
                    Button("重新选择区域") { areaID = "" }.buttonStyle(.glass)
                }
            }
            if let current {
                summary(current)
                if pick == nil {
                    NavigationLink {
                        DormitoryView()
                    } label: {
                        HStack {
                            Label("寝室与常用浴室", systemImage: "house.fill")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                        .padding(.horizontal, 4)
                    }
                    .buttonStyle(.glass).controlSize(.large)
                }
            } else if loading {
                ProgressView("正在查询浴室空位").padding(.vertical, 52)
            }
        } details: {
            if let current { rooms(current) }
        }
        .background(Palette.page)
        .navigationTitle(pick == nil ? "浴室空位" : "选择常用浴室")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "浴室名称或楼号")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("刷新", systemImage: "arrow.clockwise") { Task { await reload() } }
                    .disabled(loading)
                if model.mode == .signedIn {
                    Menu("更多", systemImage: "ellipsis") {
                        Button("打开网页版", systemImage: "safari") { model.web = model.cardRoute("浴室空位", .baths) }
                        Button("录制浴室查询", systemImage: "record.circle") { Task { await model.recordBaths() } }
                    }
                }
            }
        }
        .task(id: target) { await reload() }
        .refreshable { if !loading { await reload() } }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, !loading, let current,
                  AppClock.now.timeIntervalSince(current.readAt) >= 60 else { return }
            Task { await reload() }
        }
        .onDisappear { request = UUID() }
    }

    private func reload() async {
        let ticket = UUID(), requested = target
        request = ticket
        loading = true
        problem = nil
        defer { if request == ticket { loading = false } }
        do {
            let report = try await model.baths.board(in: model, areaID: requested, room: room, campus: campus)
            guard request == ticket, target == requested, !Task.isCancelled else { return }
            last = report
        } catch {
            guard request == ticket, !Task.isCancelled, !(error is CancellationError) else { return }
            problem = error as? SchoolError ?? .unavailable(SchoolError.describe(error))
        }
    }

    private func selector(_ report: BathReport) -> some View {
        let shown = target ?? report.area.id
        return Menu {
            Picker("区域", selection: Binding(get: { shown }, set: { code in
                areaID = code
                search = ""
            })) {
                ForEach(report.areas) { area in Text(area.name).tag(area.id) }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "building.2.fill").foregroundStyle(Palette.accent)
                Text(report.areas.first { $0.id == shown }?.name ?? "选择区域").font(.headline)
                Spacer(minLength: 0)
                if loading { ProgressView().controlSize(.small) }
                Image(systemName: "chevron.up.chevron.down").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 6)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityHint("切换浴室区域")
    }

    private func summary(_ report: BathReport) -> some View {
        let counts = report.halls.compactMap(\.available)
        let unknown = report.halls.filter { !$0.isClosed && $0.available == nil }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("区域空位", systemImage: "shower.fill").font(.headline)
                Spacer()
                if model.mode == .demo { Text("演示数据").font(.caption).foregroundStyle(Palette.warning) }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(counts.isEmpty ? "—" : String(counts.reduce(0, +)))
                    .font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Palette.accent).contentTransition(.numericText())
                Text("个空位").font(.headline)
            }
            .accessibilityElement(children: .combine)
            Text("共 \(report.halls.count) 间浴室，\(counts.filter { $0 > 0 }.count) 间有空位")
                .font(.subheadline)
            if unknown > 0 {
                Text("\(unknown) 间未提供空位数，未计入合计").font(.caption).foregroundStyle(Palette.warning)
            }
            Text("\(SchoolCalendar.time(report.readAt)) 更新").font(.footnote).foregroundStyle(.secondary)
        }
        .card(padding: 20)
    }

    @ViewBuilder
    private func rooms(_ report: BathReport) -> some View {
        let keyword = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let suggestion = report.recommendation(for: room, campus: campus)
        let visible = report.halls.filter {
            (!availableOnly || ($0.available ?? 0) > 0) && (keyword.isEmpty || $0.title.localizedCaseInsensitiveContains(keyword))
        }
        SectionTitle(text: "各浴室") {
            Toggle("只看有空位", isOn: $availableOnly).toggleStyle(.button).buttonStyle(.bordered)
        }
        if visible.isEmpty {
            ContentUnavailableView {
                Label(report.halls.isEmpty ? "该区域暂无浴室" : "没有符合条件的浴室", systemImage: "shower")
            } actions: {
                if !report.halls.isEmpty {
                    Button("显示全部") { availableOnly = false; search = "" }.buttonStyle(.glass)
                }
            }
        } else {
            LazyVStack(spacing: 12) {
                ForEach(Array(visible.enumerated()), id: \.offset) { _, hall in
                    let option = BathChoice(area: report.area, title: hall.title)
                    let isChosen = option == choice
                    let row = BathHallRow(hall: hall, chosen: isChosen, suggested: hall == suggestion && !isChosen)
                    if let pick {
                        Button {
                            pick(option)
                            dismiss()
                        } label: { row }
                            .buttonStyle(PressScale())
                            .accessibilityHint("设为常用浴室")
                    } else {
                        row
                    }
                }
            }
        }
    }
}

private struct BathHallRow: View {
    var hall: BathHall
    var chosen: Bool
    var suggested: Bool

    private var tint: Color {
        guard let free = hall.available else { return .secondary }
        return free > 0 ? Palette.positive : Palette.warning
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(hall.title).font(.headline).foregroundStyle(.primary)
                Spacer(minLength: 6)
                if chosen || suggested {
                    Text(chosen ? "常用" : "匹配寝室").font(.caption.weight(.semibold)).foregroundStyle(Palette.accent)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(hall.reading(at: nil).summary).font(.title3.bold()).foregroundStyle(tint)
                if let total = hall.total { Text("共 \(total) 位").font(.subheadline).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                if !hall.isClosed, let status = hall.status {
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            if let free = hall.available, let total = hall.total, total > 0 {
                ProgressView(value: Double(free), total: Double(total)).tint(tint)
                    .accessibilityHidden(true)
            }
            if let detail = hall.detail, !hall.isClosed {
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}
