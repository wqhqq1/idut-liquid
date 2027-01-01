import Foundation

/// 小组件有没有自己更新的记录，给“我的”里那行统计用。
///
/// 系统来要新内容有几种原因：上次排好的时间到了，应用存了新内容叫它更新，或者用户点了小组件上的按钮。
/// 只有第一种算自动更新。每个小组件在自己的文件里记时间，互相不会覆盖。
struct ReloadLog: Sendable {
    enum Source: String, CaseIterable, Sendable {
        case balance, sports, network, electricity

        var title: String {
            switch self {
            case .balance: "余额"
            case .sports: "体育打卡"
            case .network: "校园网"
            case .electricity: "电费"
            }
        }
    }

    /// 系统来要了一次内容。
    struct Arrival: Codable, Equatable, Sendable {
        var at: Date
        var isAutomatic: Bool
    }

    /// 一个小组件上次准备内容的时间，和那次排好的下次时间。
    struct Visit: Codable, Equatable, Sendable {
        var at: Date
        var next: Date
        /// 最近每次来的时间，新的在前。不管是不是自动都记，好看出系统到底来没来。
        var recent: [Arrival]?
    }

    struct Record: Codable, Equatable, Sendable {
        /// 新的在前。
        var times: [Date] = []
        /// 最近一次没读全时的原因。
        var problem: String?

        func count(on day: Date) -> Int { times.filter { SchoolCalendar.days(from: $0, to: day) == 0 }.count }
    }

    /// 方便区分系统还没调用、刷新中断和已读到数据。不记录金额、流水或原始错误。
    struct Shortcut: Codable, Equatable, Sendable {
        enum Status: String, Codable, Sendable {
            case started = "已启动，尚无完成记录"
            case restoringSession = "已进入应用，正在恢复登录状态"
            case readingCard = "正在读取玉兰卡余额和流水"
            case balanceRead = "已读到余额，正在更新小组件"
            case completed = "余额和流水已刷新"
            case balanceOnly = "余额已刷新，流水待更新"
            case needsLogin = "请打开 i大工 检查登录状态"
            case cancelled = "刷新被中断"
            case failed = "未读到新余额，请检查网络后重试"
        }
        let at: Date
        let status: Status
    }

    var lastShortcut: Shortcut? { read("shortcut") }

    func noteShortcut(_ status: Shortcut.Status, at date: Date = .now) {
        write(Shortcut(at: date, status: status), "shortcut")
    }

    /// 应用叫了更新以后，这么久之内来的都算在应用头上。宁可少算一次，也不把应用触发的算进来。
    static let askLasts: TimeInterval = 15 * 60
    static let capacity = 100
    static let arrivals = 40

    private let folder: URL?

    init(folder: URL? = SharedStore.container) { self.folder = folder }

    /// 应用叫小组件更新，或者用户点了小组件上的按钮。要在真正更新之前记。
    func askedByPerson(at now: Date = .now) { write([now], "asked") }

    /// 应用因为用水码的变化叫小组件更新。
    func askedForWater(at now: Date = .now) { write([now], "water") }

    /// 刚因为用水码叫过更新。这时先照已有的内容画，不等联网，按钮才能马上变。
    func isForWater(at now: Date = .now) -> Bool {
        guard let last = (read("water") as [Date]?)?.first else { return false }
        return abs(now.timeIntervalSince(last)) < Self.waterLasts
    }

    static let waterLasts: TimeInterval = 60

    static func waterName(_ kind: String, _ family: String) -> String { "\(kind).\(family)" }

    /// 这个小组件现在画的用水码按钮，是不是照着这个状态画的。已经过了时间的和没在岛上一样。
    func hasDrawn(_ until: Date?, on widget: String, at now: Date = .now) -> Bool {
        func left(_ date: Date?) -> Date? { date.flatMap { $0 > now ? $0 : nil } }
        return left((read("drawn.\(widget)") as Drawn?)?.until) == left(until)
    }

    func drew(_ until: Date?, on widget: String) { write(Drawn(until: until), "drawn.\(widget)") }

    private struct Drawn: Codable { var until: Date? }

    /// 小组件开始准备新内容时调用，返回这次是不是它自己到点来的。
    func begin(_ source: Source, widget: String, at now: Date = .now, next: Date) -> Bool {
        let name = "visit.\(source.rawValue).\(widget)"
        let last: Visit? = read(name), asked: [Date]? = read("asked")
        let isAutomatic = Self.isAutomatic(at: now, last: last, askedAt: asked?.first)
        let recent = [Arrival(at: now, isAutomatic: isAutomatic)] + (last?.recent ?? [])
        write(Visit(at: now, next: next, recent: Array(recent.prefix(Self.arrivals))), name)
        return isAutomatic
    }

    /// 每个放上去的小组件最近来取内容的情况，按名字排好。
    func visits(_ source: Source) -> [(widget: String, visit: Visit)] {
        let start = Self.prefix + "visit.\(source.rawValue)."
        return files.map(\.lastPathComponent).filter { $0.hasPrefix(start) }.sorted().compactMap { name in
            let widget = String(name.dropFirst(start.count).dropLast(".json".count))
            return (read("visit.\(source.rawValue).\(widget)") as Visit?).map { (widget, $0) }
        }
    }

    static func isAutomatic(at now: Date, last: Visit?, askedAt: Date?) -> Bool {
        guard let last, now >= last.next.addingTimeInterval(-5) else { return false }
        guard let askedAt, askedAt > last.at else { return true }
        return now.timeIntervalSince(askedAt) > askLasts
    }

    func add(_ source: Source, at now: Date, problem: String?) {
        let old = record(source)
        write(Record(times: Array(([now] + old.times).prefix(Self.capacity)), problem: problem), source.rawValue)
    }

    func record(_ source: Source) -> Record { read(source.rawValue) ?? Record() }

    /// 桌面或锁屏上放过这种小组件。
    func isPlaced(_ source: Source) -> Bool { files.contains { $0.lastPathComponent.hasPrefix(Self.prefix + "visit.\(source.rawValue).") } }

    func clear() { files.forEach { try? FileManager.default.removeItem(at: $0) } }

    // MARK: 文件

    private static let prefix = "local.idut.reload."

    private var files: [URL] {
        guard let folder else { return [] }
        return ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix(Self.prefix) }
    }

    private func file(_ name: String) -> URL? { folder?.appendingPathComponent(Self.prefix + name + ".json") }

    private func read<Value: Decodable>(_ name: String) -> Value? {
        guard let file = file(name), let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write<Value: Encodable>(_ value: Value, _ name: String) {
        guard let file = file(name), let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: file, options: SharedStore.writing)
    }
}
