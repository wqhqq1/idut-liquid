import Foundation

/// 登录体育平台时网页发过的一次请求。只在登录那几秒里留在内存中。
struct SportsCall: Equatable, Sendable {
    var address: String
    var method: String
    var body: String
    var reply: String
    /// 发的时候已经带着令牌了，那令牌就不是它给的。
    var hasToken: Bool
}

/// 体育平台的令牌是从哪来的。
///
/// 平台没有公开的登录接口，只有它自己的网页会登录。应用用网页登录成功一次，就把令牌的来处记下来，
/// 以后登录过期时，小组件不用网页也能照着再走一遍。
struct SportsRecipe: Codable, Equatable, Sendable {
    /// 请求里一个参数该填什么。
    enum Value: Codable, Equatable, Sendable {
        case fixed(String), visited(String), userID, studentNumber, clock, sign
    }

    struct Call: Codable, Equatable, Sendable {
        var address: String
        var isPost: Bool
        var isJSON: Bool
        var fields: [String: Value]
    }

    /// 令牌放进哪个请求头，前面要不要加字，从哪个参数或字段里取。
    struct Token: Codable, Equatable, Sendable {
        var header: String
        var prefix: String
        var name: String
    }

    /// 令牌要问这个接口才有。为空时令牌就在跳转的网址里。
    var call: Call?
    var tokens: [Token]

    // MARK: 学

    static func learn(
        pages: [URL], calls: [SportsCall], headers: [String: String], userID: String, studentNumber: String, now: Date
    ) -> SportsRecipe? {
        let visited = params(in: pages)
        if let tokens = tokens(headers, in: visited) { return SportsRecipe(call: nil, tokens: tokens) }
        for call in calls where !call.hasToken {
            guard let tokens = tokens(headers, in: leaves(of: call.reply)) else { continue }
            guard let template = template(call, visited, userID: userID, studentNumber: studentNumber, now: now) else { return nil }
            return SportsRecipe(call: template, tokens: tokens)
        }
        return nil
    }

    private static func tokens(_ headers: [String: String], in values: [String: String]) -> [Token]? {
        let found = headers.sorted { $0.key < $1.key }.compactMap { header, value -> Token? in
            let (prefix, bare) = split(value)
            guard bare.count >= 8 else { return nil }
            func name(of wanted: String) -> String? { values.filter { $0.value == wanted }.keys.min() }
            if let name = name(of: value) { return Token(header: header, prefix: "", name: name) }
            return name(of: bare).map { Token(header: header, prefix: prefix, name: $0) }
        }
        return found.isEmpty || found.count < headers.count ? nil : found
    }

    private static func template(_ call: SportsCall, _ visited: [String: String], userID: String, studentNumber: String, now: Date) -> Call? {
        let isPost = call.method.uppercased() == "POST"
        var address = call.address, isJSON = false
        var raw: [String: String] = [:]
        if isPost, let object = JSON(text: call.body)?.object {
            isJSON = true
            for (name, value) in object {
                guard !(value is [Any]), !(value is [String: Any]) else { return nil }
                raw[name] = JSON(value).string ?? ""
            }
        } else if isPost {
            raw = fields(in: call.body)
        } else if let mark = address.firstIndex(of: "?") {
            raw = fields(in: String(address[address.index(after: mark)...]))
            address = String(address[..<mark])
        }
        var fields: [String: Value] = [:]
        for (name, value) in raw {
            if value.isEmpty { fields[name] = .fixed("") }
            else if name == "sign", value.uppercased() == SportsPlatform.sign(raw) { fields[name] = .sign }
            else if value == studentNumber { fields[name] = .studentNumber }
            else if value == userID { fields[name] = .userID }
            else if let source = visited.filter({ $0.value == value }).keys.min() { fields[name] = .visited(source) }
            else if value.count == 13, let clock = Double(value), abs(clock / 1000 - now.timeIntervalSince1970) < 600 { fields[name] = .clock }
            else { fields[name] = .fixed(value) }
        }
        return Call(address: address, isPost: isPost, isJSON: isJSON, fields: fields)
    }

    // MARK: 用

    /// 按记下的样子拼出请求。需要的参数这次没有出现时为空。
    static func request(
        _ call: Call, pages: [URL], userID: String, studentNumber: String, now: Date
    ) -> (address: String, post: SchoolClient.Post?)? {
        let visited = params(in: pages)
        var values: [String: String] = [:]
        for (name, value) in call.fields {
            switch value {
            case .fixed(let text): values[name] = text
            case .visited(let source):
                guard let text = visited[source] else { return nil }
                values[name] = text
            case .userID: values[name] = userID
            case .studentNumber: values[name] = studentNumber
            case .clock: values[name] = String(Int(now.timeIntervalSince1970 * 1000))
            case .sign: break
            }
        }
        if call.fields["sign"] == .sign { values["sign"] = SportsPlatform.sign(values) }
        let list = values.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        guard call.isPost else { return (FormEncoding.append(list, to: call.address), nil) }
        let body = call.isJSON ? JSON.encode(values) ?? "{}" : FormEncoding.query(list)
        let type = call.isJSON ? "application/json;charset=UTF-8" : "application/x-www-form-urlencoded;charset=UTF-8"
        return (call.address, SchoolClient.Post(body: body, headers: ["Content-Type": type]))
    }

    /// 从跳转过的网址或接口的回应里取出令牌。`reply` 是接口的回应，令牌在网址里时为空。
    func headers(pages: [URL], reply: String?) -> [String: String]? {
        let values = reply.map(Self.leaves) ?? Self.params(in: pages)
        var headers: [String: String] = [:]
        for token in tokens {
            guard let value = values[token.name], value.count >= 8 else { return nil }
            headers[token.header] = token.prefix + value
        }
        return headers.isEmpty ? nil : headers
    }

    /// 还没记下来处时猜一次：跳转的网址里有名字像令牌的参数，就照原来的请求头换上。
    static func guess(pages: [URL], old: [String: String]) -> [String: String]? {
        let names: Set<String> = ["token", "tokenmobile", "accesstoken", "authorization", "satoken", "xtoken"]
        let hit = params(in: pages).sorted { $0.key < $1.key }.first { item in
            names.contains(item.key.lowercased().filter { $0.isLetter }) && split(item.value).bare.count >= 8
        }
        guard let hit, !old.isEmpty else { return nil }
        return old.mapValues { split($0).prefix + split(hit.value).bare }
    }

    // MARK: 拆

    /// 网址里问号和井号后面的参数都算。同名的以后来的为准。
    static func params(in pages: [URL]) -> [String: String] {
        pages.reduce(into: [:]) { all, url in
            let text = url.absoluteString
            for part in text.split(separator: "#") {
                guard let mark = part.firstIndex(of: "?") else { continue }
                all.merge(fields(in: String(part[part.index(after: mark)...])).filter { !$0.value.isEmpty }) { $1 }
            }
        }
    }

    private static func fields(in query: String) -> [String: String] {
        query.split(separator: "&").reduce(into: [:]) { all, pair in
            let halves = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard !halves[0].isEmpty else { return }
            let value = halves.count > 1 ? halves[1] : ""
            all[halves[0]] = value.removingPercentEncoding ?? value
        }
    }

    /// 回应里所有的文本和数字，按字段名摊平，浅的优先。
    static func leaves(of reply: String) -> [String: String] {
        guard let root = JSON(text: reply)?.raw else { return [:] }
        var found: [String: String] = [:], level: [(String, Any)] = [("", root)]
        for _ in 0..<6 {
            var next: [(String, Any)] = []
            for (name, value) in level {
                if let object = value as? [String: Any] { next += object.sorted { $0.key < $1.key }.map { ($0.key, $0.value) } }
                else if let list = value as? [Any] { next += list.prefix(20).map { (name, $0) } }
                else if let text = JSON(value).string, found[name] == nil { found[name] = text }
            }
            level = next
        }
        return found
    }

    private static func split(_ value: String) -> (prefix: String, bare: String) {
        guard value.lowercased().hasPrefix("bearer ") else { return ("", value) }
        return (String(value.prefix(7)), String(value.dropFirst(7)))
    }

    /// 有些跳转写在网页的脚本里。
    static func scriptedJump(in page: String) -> String? {
        let pattern = #"(?:location(?:\.href)?\s*=\s*|location\.(?:replace|assign)\(\s*)["']([^"']+)["']|http-equiv=["']?refresh["']?[^>]*url=['"]?([^"'>\s]+)"#
        guard page.count < 20_000, let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let hit = regex.firstMatch(in: page, range: NSRange(page.startIndex..., in: page)) else { return nil }
        let range = [1, 2].lazy.compactMap { Range(hit.range(at: $0), in: page) }.first
        return range.map { page[$0].replacingOccurrences(of: "&amp;", with: "&") }
    }
}
