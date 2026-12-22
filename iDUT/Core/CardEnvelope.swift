import Foundation

/// 玉兰卡接口的包装。每次请求随机生成一把 AES 密钥，打乱顺序后放在密文前面一起发出去。
/// 规则与学校网页自己的程序一致。
struct CardEnvelope: Sendable {
    /// AES-128 ECB，PKCS7 补位。输入输出都是原始字节。
    protocol Cipher: Sendable {
        func encrypt(_ data: Data, key: String) -> Data?
        func decrypt(_ data: Data, key: String) -> Data?
    }

    var cipher: any Cipher

    func seal(_ text: String, key: String = CardEnvelope.randomKey()) -> String? {
        guard key.count == 16, let sealed = cipher.encrypt(Data(text.utf8), key: key) else { return nil }
        return Self.scramble(key) + sealed.base64EncodedString()
    }

    func open(_ envelope: String) -> String? {
        guard envelope.count > 16, let body = Data(base64Encoded: String(envelope.dropFirst(16)), options: .ignoreUnknownCharacters),
              let plain = cipher.decrypt(body, key: Self.unscramble(String(envelope.prefix(16)))) else { return nil }
        return String(data: plain, encoding: .utf8)
    }

    /// 请求体和回应体都是 `{"datajson": "..."}`。
    func openBody(_ body: String) -> String? {
        JSON(text: body)?["datajson"].string.flatMap(open)
    }

    static func randomKey() -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<16).map { _ in letters.randomElement()! })
    }

    /// 后 6 位挪到最前面，再整个倒过来。
    static func scramble(_ key: String) -> String { String((key.dropFirst(10) + key.prefix(10)).reversed()) }

    static func unscramble(_ text: String) -> String {
        let reversed = String(text.reversed())
        return String(reversed.dropFirst(6) + reversed.prefix(6))
    }
}
