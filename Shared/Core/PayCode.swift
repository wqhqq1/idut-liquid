import Foundation

/// 玉兰卡“虚拟卡”页面给的一张付款码。请求和学校网页一致。
struct PayCode: Equatable, Sendable {
    /// 学校认的编号，查付款结果时要用。
    var id: String
    /// 学校画好的二维码图片。
    var image: Data

    /// 学校网页注明每分钟换一张。
    static let lasts: TimeInterval = 60

    static func parse(_ page: String) -> PayCode? {
        guard let id = HTMLInput.value(of: "code", in: page), !id.isEmpty,
              let source = HTMLTag.first("img", named: "qrcode", in: page)?["src"],
              let comma = source.range(of: "base64,") else { return nil }
        // 图片内容中间夹着换行，有时还写成转义字符。
        let text = source[comma.upperBound...].replacingOccurrences(of: "&#x?[0-9a-fA-F]+;", with: "", options: .regularExpression)
        guard let image = Data(base64Encoded: text, options: .ignoreUnknownCharacters), !image.isEmpty else { return nil }
        return PayCode(id: id, image: image)
    }
}

/// 一张码有没有被刷。
struct PayOutcome: Equatable, Sendable {
    var isUsed: Bool
    var isPaid: Bool
    /// 学校给的说明，原样显示。
    var message: String

    private static let undecided = ["未使用", "支付中", "处理中", "查询中", "等待"]

    /// 没刷时学校返回状态 5 和“付款码未使用”。其余状态的含义没有公开，以文字为准。
    static func parse(_ result: JSON) -> PayOutcome {
        let message = result["message"].string ?? ""
        let waiting = result["status"].string == "5" || message.isEmpty || undecided.contains(where: message.contains)
        return PayOutcome(isUsed: !waiting, isPaid: !waiting && message.contains("成功"), message: message)
    }
}

extension SchoolClient {
    func payCode() async throws -> PayCode {
        let page = try await cardPage("/virtualcard/openVirtualcard", [("displayflag", "1"), ("id", "19")])
        guard let code = PayCode.parse(page) else {
            throw SchoolError.unavailable("学校这次没有给付款码，请再试一次，或打开网页版")
        }
        return code
    }

    func outcome(of code: PayCode) async throws -> PayOutcome {
        PayOutcome.parse(try await askCard("/virtualcard/queryOrderStatus", ["paycode": code.id]))
    }
}
