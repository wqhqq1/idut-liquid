import SwiftUI

struct DormitoryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Dormitory()
    @State private var initialized = false
    @State private var saving = false
    @State private var matching = false
    @State private var suggestion: BathChoice?
    @State private var message: String?

    private var building: String { draft.room.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section {
                TextField("例如 西山1舍", text: $draft.room)
                    .accessibilityLabel("所在寝室楼栋")
                    .onChange(of: draft.room) { _, _ in suggestion = nil; message = nil }
                Button("读取电费绑定的楼栋", systemImage: "bolt.fill") {
                    Task {
                        await model.refreshElectricity()
                        guard model.electricity.error == nil else {
                            message = "未读到电费信息，请手动选择浴室"
                            return
                        }
                        useBuilding()
                    }
                }
                .disabled(model.electricity.isLoading)
                if let message { Text(message).foregroundStyle(.secondary).font(.footnote) }
            } header: {
                Text("所在寝室")
            } footer: {
                Text("只需楼栋，不用填写房号。学校只提供房号时，请在下方手动选择浴室。")
            }

            Section {
                NavigationLink {
                    BathroomView(building: building, selected: draft.bath) { draft.bath = $0 }
                } label: {
                    LabeledContent("常用浴室", value: draft.bath?.title ?? "选择区域和浴室")
                }
                if let bath = draft.bath {
                    LabeledContent("区域", value: bath.area.name)
                }
                if matching { ProgressView("正在匹配楼栋") }
                if let suggestion, suggestion != draft.bath {
                    Button("使用匹配的\(suggestion.title)") { draft.bath = suggestion }
                }
                if draft.bath != nil {
                    Button("取消常用浴室", role: .destructive) { draft.bath = nil }
                }
            } header: {
                Text("用水码旁的空位")
            } footer: {
                Text("保存后，玉兰卡和用水码实时活动会显示常用浴室的名称、空位和更新时间。寝室信息只保存在本机，刷新电费不会改掉你的选择。")
            }
        }
        .navigationTitle("寝室与常用浴室")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    saving = true
                    let value = Dormitory(room: building, bath: draft.bath)
                    model.baths.save(value, in: model)
                    dismiss()
                }
                .disabled(saving || !initialized)
            }
        }
        .onAppear {
            guard !initialized else { return }
            initialized = true
            draft = model.baths.dormitory
            if draft.room.isEmpty && draft.bath == nil { useBuilding() }
        }
        .onChange(of: model.electricity.value?.building) { _, name in
            if name != nil, draft.room.isEmpty, draft.bath == nil { useBuilding() }
        }
        .task(id: building) {
            suggestion = nil
            matching = false
            let address = building
            guard Dormitory.building(in: address) != nil else { return }
            let campus = address == model.electricity.value?.building ? model.electricity.value?.campus : nil
            do {
                try await Task.sleep(for: .milliseconds(450))
                matching = true
                let report = try await model.baths.board(in: model, areaID: nil, room: address, campus: campus)
                guard !Task.isCancelled, address == building else { return }
                if let hall = report.recommendation(for: address, campus: campus) {
                    suggestion = BathChoice(area: report.area, title: hall.title)
                } else {
                    message = "未能唯一匹配这栋楼，请手动选择浴室"
                }
            } catch {
                guard !Task.isCancelled else { return }
                message = "暂时无法匹配楼栋，请手动选择浴室"
            }
            matching = false
        }
    }

    private func useBuilding() {
        // 不拿 room 字段兜底。房间号、楼层与楼号可能恰好相同。
        guard let name = model.electricity.value?.building, Dormitory.building(in: name) != nil else {
            message = "未读到楼栋，请手动选择区域和浴室"
            return
        }
        draft.room = name
    }
}
