import Foundation

enum WebAgent: Sendable {
    /// 学校 App 的网页容器。玉兰卡等页面会检查这个标记，没有就不让进。
    case campus
    case desktop

    static let containerVersion = "3.3.12"

    var userAgent: String {
        switch self {
        case .campus:
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 "
                + "(KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1 weishao(3.3.12.75026)"
        case .desktop:
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                + "(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36"
        }
    }
}
