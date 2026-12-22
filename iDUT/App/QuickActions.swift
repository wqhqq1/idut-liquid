import SwiftUI
import UIKit

/// 应用自带的常用功能。首页顶上的按钮和长按图标的菜单都用它。
enum AppAction: String, CaseIterable {
    case payCode, waterCode, timetable, card, recharge, exams, grades, map, network

    var title: String {
        switch self {
        case .payCode: "付款码"
        case .waterCode: "用水码"
        case .timetable: "课表"
        case .card: "玉兰卡和流水"
        case .recharge: "充值"
        case .exams: "考试"
        case .grades: "成绩"
        case .map: "校园地图"
        case .network: "网费"
        }
    }

    var symbol: String {
        switch self {
        case .payCode: "qrcode"
        case .waterCode: "shower.fill"
        case .timetable: "calendar"
        case .card: "creditcard.fill"
        case .recharge: "plus.circle.fill"
        case .exams: "pencil.and.list.clipboard"
        case .grades: "chart.bar.fill"
        case .map: "map.fill"
        case .network: "wifi"
        }
    }
}

/// 长按图标菜单里的一项：应用自带的功能，或者学校的某个服务。
struct QuickAction: Identifiable, Equatable {
    enum Target: Equatable { case app(AppAction), service(SchoolService) }

    static let limit = 4
    static let usual = [AppAction.payCode, .waterCode, .timetable, .card].map { id(of: $0) }

    var target: Target

    static func id(of action: AppAction) -> String { "app:" + action.rawValue }
    static func id(of service: SchoolService) -> String { "service:" + service.id }

    var id: String {
        switch target {
        case .app(let action): Self.id(of: action)
        case .service(let service): Self.id(of: service)
        }
    }

    var title: String {
        switch target {
        case .app(let action): action.title
        case .service(let service): service.name
        }
    }

    var symbol: String {
        switch target {
        case .app(let action): action.symbol
        case .service(let service): ServiceStyle.of(service).symbol ?? "square.grid.2x2.fill"
        }
    }
}

/// 从图标菜单点进来的那一项，等界面准备好了再执行。
@MainActor
@Observable
final class QuickActionRelay {
    static let shared = QuickActionRelay()
    var pending: String?
}

/// SwiftUI 没有图标菜单的接口，要经过系统的旧入口。
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        // 应用没在运行时，点的那一项从这里来。
        if let item = options.shortcutItem { QuickActionRelay.shared.pending = item.type }
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void
    ) {
        QuickActionRelay.shared.pending = shortcutItem.type
        completionHandler(true)
    }
}
