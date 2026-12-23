import Foundation

struct HTTPRequest: Sendable {
    var url: URL
    var method = "GET"
    var headers: [String: String] = [:]
    var body: String?
    /// 最多等多久。为空时用默认的。
    var timeout: TimeInterval?
}

struct HTTPResponse: Sendable {
    var status: Int
    var body: String
    var url: URL
    var location: String?
    var setCookies: [StoredCookie] = []

    var isSuccess: Bool { (200..<300).contains(status) }

    /// 要跳去哪里，写成完整的地址。
    var destination: URL? { location.flatMap { URL(string: $0, relativeTo: url)?.absoluteURL } }
}

/// 只负责发一次请求，不跟随跳转。跳转由 SchoolClient 处理，因为统一认证的票据就藏在每一跳里。
protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}
