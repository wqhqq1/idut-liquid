import Foundation
import Security

/// 用学校登录接口的公钥加密密码。公钥是公开的，内置在官方客户端里。
struct SchoolEncryptor: PasswordEncryptor {
    private static let publicKey = "MIGJAoGBALnpZ1QFo2XDiFJaqZxwweT/W7UvgoZyHrR7DIHRN0sPzSE1+6g/x11e/5CXl17l+YyuUehf359KUKw7snT99w"
        + "OXYaOmCmAFPXB0Q8GKziwaYAbMAn6msgnGNdWakkWXeV3OrOoDYsYZL+cBI9k//P3OEoO/VnYEWPrZGM1KBciRAgMBAAE="

    func encrypt(_ password: String) throws -> String {
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecAttrKeySizeInBits as String: 1024
        ]
        guard let data = Data(base64Encoded: Self.publicKey),
              let key = SecKeyCreateWithData(data as CFData, attributes as CFDictionary, nil),
              let encrypted = SecKeyCreateEncryptedData(key, .rsaEncryptionPKCS1, Data(password.utf8) as CFData, nil)
        else { throw SchoolError.unavailable("密码加密失败") }
        return (encrypted as Data).base64EncodedString()
    }
}
