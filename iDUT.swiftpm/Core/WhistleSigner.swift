import CryptoKit
import Foundation

/// 学校接口的请求签名。每个请求都要带 nonce、timestamp、local_timestamp、version、a、sign，
/// 其中 sign = HMAC-SHA256(参数原文 + &timestamp=…&nonce=…)。缺签名时网关会把正确的密码也判成错误。
/// 移植自 my-dut（GPL-3.0）的 data/WhistleSigner.kt。
struct WhistleSigner {
    private static let keyTable = Array(
        "MFwwDQYJKoZIhvcNAQEBBQADSwAwSAJBAK6MFlsZVUZkfIqXK34Yp9feL+RQBwc5SpFDV7UlTyTk+H/1dp6rQ+R8jtv4JIODGZO4B0C/dVjSKdbiQKMGskcCAwEAAQ=="
    )
    private static let alphanumerics = Array("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    private static let specials = Array("~;<@#:>%^")

    /// 服务器时间校准：记下响应里的时间，以及当时本机的单调时钟。
    private var serverTimestamp = 0
    private var serverElapsed = 0

    private let origin = ContinuousClock.now
    private let originUptime = Int(ProcessInfo.processInfo.systemUptime)

    private var elapsed: Int {
        originUptime + Int(origin.duration(to: .now).components.seconds)
    }

    func headers(for rawParams: String, now: Date = Date()) -> [String: String] {
        let wall = Int(now.timeIntervalSince1970)
        let elapsed = self.elapsed
        let timestamp = serverTimestamp > 0 && elapsed >= serverElapsed
            ? serverTimestamp + (elapsed - serverElapsed)
            : wall
        let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let a = Self.randomSeed()
        return [
            "nonce": nonce,
            "timestamp": String(timestamp),
            "local_timestamp": "\(serverTimestamp)-\(elapsed)-\(serverElapsed)-\(wall)-\(timestamp)",
            "version": "0.1.0",
            "a": a,
            "sign": Self.sign(rawParams, timestamp: timestamp, nonce: nonce, seed: a)
        ]
    }

    mutating func calibrate(with response: JSON?) {
        guard let millis = response?["timestamp"].double, millis > 0 else { return }
        serverTimestamp = Int(millis / 1000)
        serverElapsed = elapsed
    }

    static func sign(_ rawParams: String, timestamp: Int, nonce: String, seed: String) -> String {
        let normalized = rawParams
            .replacingOccurrences(of: "+", with: "%20")
            .replacingOccurrences(of: "*", with: "%2A")
            .replacingOccurrences(of: ".", with: "%2E")
        let input = normalized + "&timestamp=\(timestamp)&nonce=\(nonce)"
        let key = SymmetricKey(data: Data(mutate(seed).utf8))
        return HMAC<SHA256>.authenticationCode(for: Data(input.utf8), using: key)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    /// 把奇数位字符换成码表里的字符，结果作为 HMAC 的密钥。
    static func mutate(_ seed: String) -> String {
        var chars = Array(seed)
        for index in stride(from: 1, to: chars.count, by: 2) {
            chars[index] = keyTable[Int(chars[index].asciiValue ?? 0) % keyTable.count]
        }
        return String(chars)
    }

    /// 7 到 12 位、至少含一个特殊字符的随机串。
    private static func randomSeed() -> String {
        let total = Int.random(in: 7...12)
        let specialCount = Int.random(in: 1...total)
        var chars = (0..<(total - specialCount)).map { _ in alphanumerics.randomElement()! }
        chars += (0..<specialCount).map { _ in specials.randomElement()! }
        return String(chars.shuffled())
    }
}
