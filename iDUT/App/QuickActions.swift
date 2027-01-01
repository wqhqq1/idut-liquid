import SwiftUI
import UIKit
import UserNotifications

/// 应用自带的常用功能。首页顶上的按钮和长按图标的菜单都用它。
enum AppAction: String, CaseIterable {
    case payCode, waterCode, baths, timetable, card, recharge, exams, sports, grades, map, network, traffic, electricity, power

    var title: String {
        switch self {
        case .payCode: "付款码"
        case .waterCode: "用水码"
        case .baths: "浴室空位"
        case .timetable: "课表"
        case .card: "玉兰卡和流水"
        case .recharge: "充值"
        case .exams: "考试"
        case .sports: "体育打卡"
        case .grades: "成绩"
        case .map: "校园地图"
        case .network: "网费"
        case .traffic: "校园网流量"
        case .electricity: "电费"
        case .power: "用电情况"
        }
    }

    var symbol: String {
        switch self {
        case .payCode: "qrcode"
        case .waterCode: "shower.fill"
        case .baths: "drop.circle.fill"
        case .timetable: "calendar"
        case .card: "creditcard.fill"
        case .recharge: "plus.circle.fill"
        case .exams: "pencil.and.list.clipboard"
        case .sports: "figure.run"
        case .grades: "chart.bar.fill"
        case .map: "map.fill"
        case .network: "wifi"
        case .traffic: "gauge.with.dots.needle.50percent"
        case .electricity: "bolt.fill"
        case .power: "chart.bar.xaxis"
        }
    }

    /// 点了以后弹出来的弹窗。为空的是换页面或者就地做的事。
    var sheet: AppSheet? {
        switch self {
        case .payCode: .payCode
        case .recharge: .recharge
        case .network: .network
        case .electricity: .electricity
        default: nil
        }
    }
}

/// 可以自己挑快捷操作的两个地方：首页顶上那排按钮，和长按应用图标的菜单。
enum ActionPlace: CaseIterable {
    case home, icon

    var title: String { self == .home ? "首页快捷按钮" : "图标长按菜单" }
    var key: String { self == .home ? Preference.homeActions : Preference.quickActions }

    /// 图标菜单系统最多显示四个，首页那排可以左右滑，不限。
    var limit: Int? { self == .home ? nil : 4 }

    var hint: String {
        switch self {
        case .home: "显示在首页顶部，可左右滑动。拖动右侧把手调整顺序。"
        case .icon: "长按主屏幕上的 i大工 图标时显示，最多 4 个。拖动右侧把手调整顺序。"
        }
    }

    var usual: [String] {
        let actions: [AppAction] = switch self {
        case .home: [.payCode, .waterCode, .recharge, .sports, .grades, .map, .network, .electricity]
        case .icon: [.payCode, .waterCode, .timetable, .card]
        }
        return actions.map { QuickAction.id(of: $0) }
    }
}

/// 一个快捷操作：应用自带的功能，或者学校的某个服务。
struct QuickAction: Identifiable, Equatable {
    enum Target: Equatable { case app(AppAction), service(SchoolService) }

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
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// 下课一分钟后，系统从这里把应用叫醒。
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        WakeCall.shared.finish = completionHandler
        WakeCall.shared.connect()
    }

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

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// 应用开着时也照样显示提醒。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    /// 消费通知打开玉兰卡流水，余额不足打开对应的充值。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let id = response.notification.request.identifier
        if id.hasPrefix(SpendingNotice.prefix) {
            QuickActionRelay.shared.pending = id
            return completionHandler()
        }
        let action: AppAction = if id.hasPrefix(ClassNotice.prefix) { .timetable } else if id.hasPrefix(LowAlarm.prefix) {
            switch Bill(rawValue: String(id.dropFirst(LowAlarm.prefix.count))) {
            case .network: .network
            case .electricity: .electricity
            default: .recharge
            }
        } else { .exams }
        QuickActionRelay.shared.pending = QuickAction.id(of: action)
        completionHandler()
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
