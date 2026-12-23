import Foundation

/// 用系统网络库发请求。关掉系统自带的 Cookie 和自动跳转，全部交给 SchoolClient 处理。
struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    init(timeout: TimeInterval = 25) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout * 1.8
        session = URLSession(configuration: configuration)
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method
        urlRequest.httpShouldHandleCookies = false
        if let timeout = request.timeout { urlRequest.timeoutInterval = timeout }
        for (key, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: key) }
        if let body = request.body { urlRequest.httpBody = Data(body.utf8) }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest, delegate: RedirectBlocker())
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw SchoolError.network(Self.describe(error))
        }
        guard let http = response as? HTTPURLResponse else { throw SchoolError.network("没有收到学校服务器的回应") }

        var fields: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            if let key = key as? String, let value = value as? String { fields[key] = value }
        }
        return HTTPResponse(
            status: http.statusCode,
            body: String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self),
            url: http.url ?? request.url,
            location: http.value(forHTTPHeaderField: "Location"),
            setCookies: HTTPCookie.cookies(withResponseHeaderFields: fields, for: http.url ?? request.url).map(StoredCookie.init)
        )
    }

    private static func describe(_ error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet, .dataNotAllowed: SchoolError.offline
        case .timedOut: "学校服务器响应太慢，请稍后重试"
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed: "连不上学校服务器，可能要用校园网"
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate: "学校服务器的安全证书有问题，已停止连接"
        default: "网络出了问题，请稍后重试"
        }
    }
}

private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) { completionHandler(nil) }
}
