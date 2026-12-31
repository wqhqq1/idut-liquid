import Foundation
import Observation

/// 寝室偏好只在当前账号的本机缓存里保存，空位只在内存里保留。
@Observable @MainActor
final class BathStore {
    private(set) var dormitory = Dormitory()
    private(set) var reading: BathReading?
    private(set) var isUpdating = false
    private(set) var failed = false
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var lastBoard: BathReport?
    @ObservationIgnored private var pending: Task<Void, Never>?

    func restore(from cache: LocalCache) {
        if let entry = cache.load(.dormitory, as: String.self) { dormitory.room = entry.value }
        if let entry = cache.load(.bathChoice, as: BathChoice?.self) { dormitory.bath = entry.value }
    }

    func reset() {
        generation = UUID()
        pending?.cancel()
        pending = nil
        isUpdating = false
        failed = false
        dormitory = Dormitory()
        reading = nil
        lastBoard = nil
    }

    var forActivity: BathReading? {
        guard let choice = dormitory.bath else { return nil }
        // 重新显示用水码或刷新失败时，不把很久以前的空位数当作当前读数。
        if let reading, let date = reading.readAt, AppClock.now.timeIntervalSince(date) < 300 { return reading }
        return BathReading(name: choice.title, isClosed: false)
    }

    func save(_ value: Dormitory, in model: AppModel) {
        guard model.mode != .signedOut else { return }
        let board = lastBoard
        reset()
        dormitory = value
        if model.mode == .signedIn {
            let cache = LocalCache()
            cache.save(value.room, .dormitory, at: AppClock.now)
            cache.save(value.bath, .bathChoice, at: AppClock.now)
        }
        if let choice = value.bath { reading = board?.reading(for: choice) }
        let stamp = generation
        Task {
            guard generation == stamp else { return }
            await WaterCodeActivity.updateBath(forActivity)
            if value.bath != nil, generation == stamp { await refresh(in: model) }
        }
    }

    /// 列表和用水码共用一次读数，查看其他区域时不改变常用浴室。
    func board(in model: AppModel, areaID: String?, room: String, campus: String?) async throws -> BathReport {
        let stamp = generation
        let result = try await model.readBathReport(areaID: areaID, room: room, campus: campus)
        try Task.checkCancellation()
        guard stamp == generation, model.mode != .signedOut else { throw CancellationError() }
        lastBoard = result
        if let choice = dormitory.bath, choice.area.id == result.area.id {
            await apply(result, for: choice)
        }
        return result
    }

    /// 正在显示用水码时可以更新数字，不会新建活动，也不会触发申请用水码。
    func refresh(in model: AppModel, force: Bool = false) async {
        guard let choice = dormitory.bath, model.mode != .signedOut else { return }
        if let pending { return await pending.value }
        guard force || failed || reading?.needsUpdate(at: AppClock.now) != false else { return }
        let stamp = generation
        isUpdating = true
        let task = Task {
            do {
                let board = try await model.readBathReport(areaID: choice.area.id, room: "", campus: nil)
                guard stamp == generation, !Task.isCancelled else { return }
                await apply(board, for: choice)
            } catch {
                guard stamp == generation, !Task.isCancelled else { return }
                failed = true
                await WaterCodeActivity.updateBath(forActivity)
            }
        }
        pending = task
        await task.value
        if stamp == generation {
            isUpdating = false
            pending = nil
        }
    }

    private func apply(_ board: BathReport, for choice: BathChoice) async {
        guard board.readAt >= reading?.readAt ?? .distantPast else { return }
        reading = board.reading(for: choice)
        failed = reading == nil || (reading?.free == nil && reading?.isClosed != true)
        await WaterCodeActivity.updateBath(forActivity)
    }
}

extension DemoData {
    static func bathReport(areaID: String?, room: String, campus: String?, now: Date) throws -> BathReport {
        let names = ["西山公寓", "北山公寓", "西部校区公寓", "开发区校区公寓", "盘锦校区公共浴池"]
        let areas = names.enumerated().map { BathArea(id: "demo-\($0.offset)", name: $0.element) }
        let area = try BathParser.choose(areas, id: areaID, room: room, campus: campus)
        let prefix = area.name.replacingOccurrences(of: "公寓", with: "")
        let halls = [
            BathHall(name: "\(prefix)1舍浴室", section: "男浴", status: "营业中", free: 8, total: 20),
            BathHall(name: "\(prefix)2舍浴室", section: "女浴", status: "营业中", free: 3, total: 16),
            BathHall(name: "\(prefix)3舍浴室", status: "营业中", free: 0, total: 18),
            BathHall(name: "\(prefix)4舍浴室", status: "维护中", total: 12)
        ]
        return BathReport(areas: areas, area: area, halls: halls, readAt: now)
    }
}
