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
    /// 学校收到了请求，明确说没办成。
    case refused(String)
    /// 学校现在不办理，过一会儿才开放。重新登录也没用。
    case closed(ClosedNotice)

    var message: String {
        switch self {
        case .needLogin(let text), .rejected(let text), .network(let text), .unavailable(let text), .refused(let text): text
        case .captchaRequired: "请输入图片验证码"
        case .closed(let notice): notice.message
        }
    }

    /// 应用存着密码、能自己重新登录时，不叫人去登录，只请人再试一次。
    func message(canSignIn: Bool) -> String {
        canSignIn ? message.replacingOccurrences(of: "请重新登录", with: "请重试") : message
    }

    /// 学校的话听着像是没认出登录，例如“openid无效”。这样的请求学校没有受理，重新登录以后可以再发。
    static func soundsLikeLogin(_ text: String) -> Bool {
        func has(_ words: [String]) -> Bool { words.contains { text.range(of: $0, options: .caseInsensitive) != nil } }
        return has(["openid", "登录", "登陆", "会话", "session", "token", "令牌"])
            && has(["无效", "失效", "过期", "超时", "未", "请", "重新", "错误", "不存在", "为空", "invalid", "expired"])
    }

    static let offline = "无网络连接，请检查网络后重试"

    static func describe(_ error: Error) -> String {
        (error as? SchoolError)?.message ?? "发生错误，请稍后重试"
    }
}
