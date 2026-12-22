import Foundation

/// 与官方客户端一致的参数编码：字母、数字和 `. - * _` 保留，空格写成 %20，其余按 UTF-8 逐字节转义。
/// 移植自 my-dut（GPL-3.0）的 util/Net.kt。
enum FormEncoding {
    static func encode(_ value: String) -> String {
        let hex = Array("0123456789ABCDEF")
        var out = ""
        for byte in value.utf8 {
            switch byte {
            case 0x61...0x7A, 0x41...0x5A, 0x30...0x39, 0x2E, 0x2D, 0x2A, 0x5F:
                out.append(Character(UnicodeScalar(byte)))
            default:
                out.append("%")
                out.append(hex[Int(byte >> 4)])
                out.append(hex[Int(byte & 0x0F)])
            }
        }
        return out
    }

    /// 参数顺序参与签名，所以用数组而不是字典。
    static func query(_ params: [(String, String)]) -> String {
        params.map { "\($0.0)=\(encode($0.1))" }.joined(separator: "&")
    }

    /// 给已有网址追加参数，保留 # 后面的片段。
    static func append(_ params: [(String, String)], to raw: String) -> String {
        guard !params.isEmpty else { return raw }
        let base: Substring
        let fragment: Substring
        if let index = raw.firstIndex(of: "#") {
            base = raw[..<index]
            fragment = raw[index...]
        } else {
            base = raw[...]
            fragment = ""
        }
        let separator: String
        if !base.contains("?") { separator = "?" }
        else if base.hasSuffix("?") || base.hasSuffix("&") { separator = "" }
        else { separator = "&" }
        return base + separator + query(params) + fragment
    }
}
