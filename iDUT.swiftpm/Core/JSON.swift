import Foundation

/// 宽松的 JSON 读取器。学校接口的字段类型不固定（数字有时是字符串），
/// 所以每个取值方法都会尽量转换，取不到就返回 nil。
struct JSON {
    let raw: Any?

    init(_ raw: Any?) { self.raw = raw is NSNull ? nil : raw }

    init?(text: String) { self.init(data: Data(text.utf8)) }

    init?(data: Data) {
        guard let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        self.init(value)
    }

    subscript(key: String) -> JSON { JSON((raw as? [String: Any])?[key]) }

    var exists: Bool { raw != nil }
    var object: [String: Any]? { raw as? [String: Any] }
    var array: [JSON]? { (raw as? [Any])?.map { JSON($0) } }

    func has(_ key: String) -> Bool { object?.keys.contains(key) ?? false }

    /// 去掉首尾空白后的文本；空串算没有值。
    var string: String? {
        let text: String
        switch raw {
        case let value as String: text = value
        case let value as NSNumber: text = value.stringValue
        default: return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var int: Int? {
        switch raw {
        case let value as NSNumber: return value.intValue
        case let value as String: return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default: return nil
        }
    }

    var double: Double? {
        switch raw {
        case let value as NSNumber: return value.doubleValue
        case let value as String: return Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default: return nil
        }
    }

    var bool: Bool? {
        switch raw {
        case let value as Bool: return value
        case let value as NSNumber: return value.boolValue
        case let value as String: return ["true", "1"].contains(value.lowercased())
        default: return nil
        }
    }

    /// 依次尝试多个字段名，返回第一个有内容的文本。
    func firstString(_ keys: String...) -> String? {
        for key in keys { if let value = self[key].string { return value } }
        return nil
    }

    static func encode(_ value: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.withoutEscapingSlashes, .sortedKeys])
        else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
