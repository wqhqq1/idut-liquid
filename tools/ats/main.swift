import Foundation

// 看看原生请求连校内那个 IP 的 http 会不会被系统的 ATS 拦下（-1022），以及自己设的超时管不管用。
let address = "http://202.118.65.138:8081/mobilenew/"
var request = URLRequest(url: URL(string: address)!)
request.timeoutInterval = 4
let configuration = URLSessionConfiguration.ephemeral
configuration.timeoutIntervalForRequest = 25
let start = Date(), done = DispatchSemaphore(value: 0)
URLSession(configuration: configuration).dataTask(with: request) { _, response, error in
    let code = (error as NSError?)?.code ?? 0, status = (response as? HTTPURLResponse)?.statusCode ?? 0
    print("\(CommandLine.arguments.dropFirst().first ?? "?"): error \(code) status \(status) after \(String(format: "%.1f", Date().timeIntervalSince(start)))s, plist \(Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") != nil)")
    done.signal()
}.resume()
_ = done.wait(timeout: .now() + 40)
