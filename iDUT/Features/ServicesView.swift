import SwiftUI

struct ServicesView: View {
    @Environment(AppModel.self) private var model
    @State private var filter: ServiceCategory?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    if let error = model.services.error {
                        LoadIssue(error: error) { await model.refreshServices() }
                    }
                    if let services = model.services.value {
                        ForEach(groups(services), id: \.category) { group in
                            VStack(alignment: .leading, spacing: 12) {
                                SectionTitle(text: group.category.rawValue)
                                ServiceGrid(services: group.services).card()
                            }
                        }
                    } else if model.services.isLoading {
                        ProgressView("正在读取学校的服务列表").frame(maxWidth: .infinity).padding(.top, 80)
                    }
                }
                .padding(16)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.page)
            .refreshable { await model.pullToRefresh { await $0.refreshServices() } }
            .safeAreaBar(edge: .top, spacing: 0) { filterBar }
            .navigationTitle("服务")
            .softTopEdge()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { PinEditor() } label: { Label("编辑首页常用", systemImage: "pin") }
                }
            }
        }
    }

    private func groups(_ services: [SchoolService]) -> [(category: ServiceCategory, services: [SchoolService])] {
        let grouped = Dictionary(grouping: services, by: ServiceCategory.of)
        return ServiceCategory.allCases.compactMap { category in
            guard filter == nil || filter == category, let list = grouped[category] else { return nil }
            return (category, list)
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    FilterChip(title: "全部", isOn: filter == nil) { filter = nil }
                    ForEach(ServiceCategory.allCases) { category in
                        FilterChip(title: category.rawValue, isOn: filter == category) {
                            filter = filter == category ? nil : category
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: filter)
    }
}

private struct FilterChip: View {
    var title: String
    var isOn: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(isOn ? .regular.tint(Color(red: 0.043, green: 0.373, blue: 0.745)).interactive() : .regular.interactive(), in: .capsule)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 调整首页常用服务的顺序，或移出不要的。
struct PinEditor: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                ForEach(model.pinnedServices) { service in
                    row(service, symbol: "minus.circle.fill", color: .red)
                }
                .onMove { model.movePins(from: $0, to: $1) }
            } header: {
                Text("首页显示的（\(model.pinnedServices.count)/\(AppModel.pinLimit)）")
            } footer: {
                Text("按住右边的把手拖动可以换顺序")
            }
            Section("可以添加的") {
                ForEach((model.services.value ?? []).filter { !model.pinned.contains($0.id) }) { service in
                    row(service, symbol: "plus.circle.fill", color: .green)
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("首页常用")
        .softTopEdge()
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ service: SchoolService, symbol: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Button { withAnimation { model.togglePin(service) } } label: {
                Image(systemName: symbol).font(.title3).foregroundStyle(color)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(model.pinned.contains(service.id) ? "移出\(service.name)" : "添加\(service.name)")
            ServiceIcon(service: service, size: 34)
            Text(service.name)
        }
    }
}
