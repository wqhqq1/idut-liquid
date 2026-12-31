import Foundation

/// 上次读到的课表、考试等内容，让应用一打开就有东西看。
/// 不含任何凭据，设备锁屏时由系统加密，退出登录会全部删掉。
/// 锁屏时排课和更新用水码需要课表和常用浴室。寝室文字另存，锁屏时不可读。
struct LocalCache: Sendable {
    enum Key: String, CaseIterable, Sendable {
        case timetable, ownCourses, exams, balance, services, trades, waterCode, sports, sportsHistory, network, usage, electricity
        case dormitory, bathChoice
    }

    struct Entry<Value: Codable>: Codable {
        var savedAt: Date
        var value: Value
    }

    private var folder: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let folder = base.appendingPathComponent("SchoolCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func file(_ key: Key) -> URL? { folder?.appendingPathComponent(key.rawValue + ".json") }

    func load<Value: Codable>(_ key: Key, as type: Value.Type = Value.self) -> Entry<Value>? {
        guard let file = file(key), let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Entry<Value>.self, from: data)
    }

    func save<Value: Codable>(_ value: Value, _ key: Key, at date: Date) {
        guard let file = file(key), let data = try? JSONEncoder().encode(Entry(savedAt: date, value: value)) else { return }
        let needsLockScreen = key == .timetable || key == .ownCourses || key == .bathChoice
        try? data.write(to: file, options: [.atomic, needsLockScreen ? .completeFileProtectionUntilFirstUserAuthentication : .completeFileProtection])
    }

    /// 文件在，但现在读不了，说明手机正锁着。
    var isLocked: Bool {
        Key.allCases.contains { key in
            guard let file = file(key), FileManager.default.fileExists(atPath: file.path) else { return false }
            return (try? Data(contentsOf: file)) == nil
        }
    }

    func clear() {
        for key in Key.allCases { if let file = file(key) { try? FileManager.default.removeItem(at: file) } }
    }
}
