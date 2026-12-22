import CommonCrypto
import Foundation

struct CardCipher: CardEnvelope.Cipher {
    func encrypt(_ data: Data, key: String) -> Data? { run(CCOperation(kCCEncrypt), data, key) }
    func decrypt(_ data: Data, key: String) -> Data? { run(CCOperation(kCCDecrypt), data, key) }

    private func run(_ operation: CCOperation, _ data: Data, _ key: String) -> Data? {
        let key = Array(key.utf8), input = [UInt8](data)
        guard key.count == kCCKeySizeAES128 else { return nil }
        var output = [UInt8](repeating: 0, count: input.count + kCCBlockSizeAES128)
        var length = 0
        let status = CCCrypt(
            operation, CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding | kCCOptionECBMode),
            key, key.count, nil, input, input.count, &output, output.count, &length
        )
        return status == kCCSuccess ? Data(output.prefix(length)) : nil
    }
}
