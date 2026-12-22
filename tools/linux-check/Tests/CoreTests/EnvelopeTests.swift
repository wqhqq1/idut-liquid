import XCTest
@testable import Core

/// 用 openssl 当独立的 AES 实现，和学校网页程序在 Node 里算出来的结果对照。
struct OpenSSLCipher: CardEnvelope.Cipher {
    func encrypt(_ data: Data, key: String) -> Data? { run(["-e"], data, key) }
    func decrypt(_ data: Data, key: String) -> Data? { run(["-d"], data, key) }

    private func run(_ mode: [String], _ data: Data, _ key: String) -> Data? {
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        process.arguments = ["enc", "-aes-128-ecb", "-K", key.utf8.map { String(format: "%02x", $0) }.joined()] + mode
        process.standardInput = input; process.standardOutput = output; process.standardError = Pipe()
        guard (try? process.run()) != nil else { return nil }
        input.fileHandleForWriting.write(data); try? input.fileHandleForWriting.close()
        let result = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? result : nil
    }
}

final class EnvelopeTests: XCTestCase {
    static let key = "ABCDEFGH12345678"
    static let text = #"{"beginDate":"2026-12-01","openid":"示例"}"#
    static let sealed = "21HGFEDCBA8765431xb2j97UXG6aJA5P176EeLA+f5hpUA0ojq1nJbVC3xo069Cfiktq8wmH0B78XpSo"

    func testKeyShuffleMatchesSchoolPage() {
        XCTAssertEqual(CardEnvelope.scramble(Self.key), "21HGFEDCBA876543")
        for _ in 0..<50 {
            let key = CardEnvelope.randomKey()
            XCTAssertEqual(key.count, 16)
            XCTAssertEqual(CardEnvelope.unscramble(CardEnvelope.scramble(key)), key)
        }
    }

    func testSealsAndOpensLikeSchoolPage() throws {
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: "/usr/bin/openssl"), "没有 openssl")
        let envelope = CardEnvelope(cipher: OpenSSLCipher())
        XCTAssertEqual(envelope.seal(Self.text, key: Self.key), Self.sealed)
        XCTAssertEqual(envelope.openBody(#"{"datajson":"\#(Self.sealed)"}"#), Self.text)
        XCTAssertNil(envelope.open("short"))
        XCTAssertNil(envelope.openBody("<html>"))
    }
}
