import Foundation

/// 一次网页操作的记录，用来弄清学校网页是怎么工作的。
/// 每一条在存进来之前就抹掉个人信息，原文从不保留。
struct PageTrace: Sendable {
    private(set) var lines: [String] = []
    private(set) var size = 0
    private var redactor: TraceRedactor
    private let limit: Int

    /// `used` 是接着上次的记录时，已经记了多少。
    init(secrets: [String], limit: Int = 1_200_000, used: Int = 0) {
        redactor = TraceRedactor(secrets: secrets)
        self.limit = limit
        size = used
    }

    /// 登录换过以后，新的凭据也要抹掉。
    mutating func hide(_ secrets: [String]) { redactor = TraceRedactor(secrets: secrets) }

    /// `isCode` 表示内容是网页自带的程序。程序里的短数字是逻辑的一部分，要留着。
    mutating func add(_ kind: String, at seconds: Double, _ text: String, isCode: Bool = false) {
        guard size < limit else { return }
        let clean = redactor.clean(text, isCode: isCode)
        lines.append("【\(kind)】 +\(String(format: "%.1f", seconds)) 秒\n\(clean)")
        size += clean.utf8.count
        if size >= limit { lines.append("【记录已满】后面的内容没有再记") }
    }

    var text: String { lines.joined(separator: "\n\n") }
}

/// 抹掉姓名、学号、凭据、长编号和当前有效的数字码，只留下看懂流程需要的结构。
struct TraceRedactor: Sendable {
    private let secrets: [String]
    /// 学校网页常把姓名写成“张*明”，这种也要认出来。
    private let patterns: [String]

    init(secrets: [String]) {
        patterns = secrets.filter { (2...6).contains($0.count) && $0.unicodeScalars.allSatisfy { $0.value > 0x2E80 } }.flatMap { name in
            let parts = name.map { NSRegularExpression.escapedPattern(for: String($0)) }
            let whole = "(?=[*＊]*[" + parts.joined() + "])" + parts.map { "(?:\($0)|[*＊])" }.joined()
            return [whole, parts[0] + "[*＊]+"]
        }
        let encoded = secrets.flatMap { [$0, $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0] }
        self.secrets = Set(encoded.filter { $0.count >= 2 }).sorted { $0.count > $1.count }
    }

    private static let sensitive = "openid|unionid|token|ticket|skey|verify|session|jsessionid|sign|secret|passw|pwd|phone|mobile|"
        + "tel|idcard|idserial|cert|account|acc|name|user|stu|card|cookie|key|captcha|balance|money|room"

    func clean(_ text: String, isCode: Bool = false) -> String {
        var result = text
        for secret in secrets { result = result.replacingOccurrences(of: secret, with: "〔已抹掉〕") }
        result = replace(result, #"\d{2,}[*＊]{2,}\d*"#) { _ in "〔已抹掉〕" }
        for pattern in patterns { result = replace(result, pattern) { _ in "〔已抹掉〕" } }
        if !isCode {
            // 地址和表单里的敏感参数。
            result = replace(result, #"(?i)([?&;]|^|\s)([\w.\-]*(?:"# + Self.sensitive + #")[\w.\-]*|code|state)=([^&\s"'<>]+)"#) { groups in
                "\(groups[1])\(groups[2])=\(Self.mask(groups[3]))"
            }
            // JSON 里的敏感字段。
            result = replace(result, #"(?i)"([\w.\-]*(?:"# + Self.sensitive + #")[\w.\-]*)"\s*:\s*"([^"]*)""#) { groups in
                "\"\(groups[1])\":\"\(Self.mask(groups[2]))\""
            }
            // 输入框里预填的内容。
            result = replace(result, #"(?i)(<input\b[^>]*?\bvalue\s*=\s*["'])([^"']*)(["'])"#) { groups in
                "\(groups[1])\(Self.mask(groups[2]))\(groups[3])"
            }
        }
        if isCode {
            // 网页有时把个人参数和当前的码直接写在程序里。
            let names = "openid|unionid|token|ticket|skey|verify|session|secret|idserial|idcard|phone|mobile|account|username|passw"
            result = replace(result, #"(?i)\b(\w*(?:"# + names + #")\w*["']?\s*[:=]\s*)(["'])([^"'\n]{3,})\2"#) { groups in
                "\(groups[1])\(groups[2])\(Self.mask(groups[3]))\(groups[2])"
            }
            result = replace(result, #"(["'])(\d{4,6})\1"#) { groups in "\(groups[1])〔\(groups[2].count)位数字〕\(groups[1])" }
        }
        // 网络自助里会列出在线的设备。服务器自己的地址写在 // 后面，要留着。
        result = replace(result, #"(?i)(?<![0-9a-f])[0-9a-f]{2}([:\-])(?:[0-9a-f]{2}\1){4}[0-9a-f]{2}(?![0-9a-f])|(?<![\w.])(?:[0-9a-f]{4}\.){2}[0-9a-f]{4}(?![\w.])"#) { _ in "〔网卡地址〕" }
        result = replace(result, #"(?i)(?<![0-9a-z#])(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{12}(?![0-9a-z])"#) { _ in "〔网卡地址〕" }
        if !isCode {
            result = replace(result, #"(?<![\w./])(?:\d{1,3}\.){3}\d{1,3}(?![\w.])|(?i)(?<![\w:])(?:[0-9a-f]{1,4}:){4,7}[0-9a-f]{1,4}(?![\w:])"#) { _ in "〔IP 地址〕" }
        }
        // 邮箱，和单独写出来的邮箱名。
        for address in Set(matches(in: result, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)+"#)) {
            result = result.replacingOccurrences(of: address, with: "〔邮箱〕")
            let name = address.prefix { $0 != "@" }
            if !isCode, name.count >= 4 { result = result.replacingOccurrences(of: String(name), with: "〔邮箱名〕") }
        }
        result = replace(result, #"(?i)data:[\w/+.\-]+;base64,[A-Za-z0-9+/=]+"#) { _ in "〔内嵌图片〕" }
        result = replace(result, #"\b(?=[A-Za-z0-9+/_\-]*\d)(?=[A-Za-z0-9+/_\-]*[A-Za-z])[A-Za-z0-9+_\-]{24,}={0,2}"#) { "〔令牌\($0[0].count)位〕" }
        result = replace(result, #"(?<!\d)\d{7,}(?!\d)"#) { "〔\($0[0].count)位数字〕" }
        if !isCode {
            result = replace(result, #"(?<![\d.])\d+\.\d{2}(?![\d.])"#) { _ in "0.00" }
            // 流水里的消费时间也是隐私，只留格式。
            if result.range(of: "trade", options: .caseInsensitive) != nil {
                result = replace(result, #"\d{4}([-/.年])\d{1,2}([-/.月])\d{1,2}"#) { "2000\($0[1])01\($0[2])01" }
                result = replace(result, #"(?<!\d)\d{1,2}:\d{2}(:\d{2})?(?!\d)"#) { $0[1].isEmpty ? "00:00" : "00:00:00" }
            }
            // 四到六位的独立数字可能就是正在用的码。年份和像素这类不动。
            result = replace(result, #"(?<![\w.#:/\-])\d{4,6}(?![\w.%:/\-年])"#) { "〔\($0[0].count)位数字〕" }
        }
        return result
    }

    private func matches(in text: String, _ pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    private static func mask(_ value: String) -> String {
        if value.count <= 1 || value.hasPrefix("〔") { return value }
        return "〔\(value.count)个字符〕"
    }

    private func replace(_ text: String, _ pattern: String, _ transform: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let source = text as NSString
        var result = "", last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            result += source.substring(with: NSRange(location: last, length: match.range.location - last))
            result += transform((0..<match.numberOfRanges).map {
                let range = match.range(at: $0)
                return range.location == NSNotFound ? "" : source.substring(with: range)
            })
            last = match.range.location + match.range.length
        }
        return result + source.substring(from: last)
    }
}
