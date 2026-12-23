import Foundation

enum SchoolError: Error, Equatable {
    /// 登录状态失效，需要重新登录。
    case needLogin(String)
    /// 学校要求输入图片验证码；内容是 Base64 图片，可能为空。
    case captchaRequired(String)
    /// 学号或密码被拒绝。
    case rejected(String)
    case network(String)
    case unavailable(String)

    var message: String {
        switch self {
        case .needLogin(let text), .rejected(let text), .network(let text), .unavailable(let text): text
        case .captchaRequired: "学校要求输入图片验证码"
        }
    }

    static let offline = "没有网络连接，请检查网络后重试"

    static func describe(_ error: Error) -> String {
        (error as? SchoolError)?.message ?? "出了点问题，请稍后重试"
    }
}
