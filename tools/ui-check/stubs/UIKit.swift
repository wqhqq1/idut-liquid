@_exported import Foundation
@_exported import FoundationNetworking
func nope() -> Never { fatalError() }
public enum UIUserInterfaceStyle { case unspecified, light, dark }
public final class UITraitCollection { public var userInterfaceStyle: UIUserInterfaceStyle { nope() } }
public final class UIColor: @unchecked Sendable { public static let c = UIColor(red: 0, green: 0, blue: 0, alpha: 0)
    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}; public init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat, alpha: CGFloat) {}; public init(dynamicProvider: @escaping (UITraitCollection) -> UIColor) {}
    public static var systemGroupedBackground: UIColor { nope() }; public static var secondarySystemGroupedBackground: UIColor { nope() }; public static var systemOrange: UIColor { nope() }; public static var systemGray3: UIColor { nope() }; public static var separator: UIColor { nope() } }
public final class UIImage: @unchecked Sendable { public init?(data: Data) {} }
@MainActor open class UIResponder: NSObject { public nonisolated override init() { super.init() }; public nonisolated static let keyboardWillShowNotification = Notification.Name("kb") }
@MainActor open class UIView: UIResponder { public init(frame: CGRect) { super.init() }; public var alpha: CGFloat = 1; public var isUserInteractionEnabled = true; public var accessibilityElementsHidden = false; public func addSubview(_ v: UIView) {}; public func removeFromSuperview() {} }
@MainActor public final class UIWindow: UIView { public var isKeyWindow: Bool { nope() }; public var rootViewController: UIViewController? }
@MainActor open class UIViewController: UIResponder { public var presentedViewController: UIViewController? { nope() }; public func present(_ v: UIViewController, animated: Bool, completion: (() -> Void)? = nil) {} }
@MainActor public final class UIAlertAction: NSObject { public enum Style: Int { case `default`, cancel, destructive }; public init(title: String?, style: Style, handler: ((UIAlertAction) -> Void)? = nil) {} }
@MainActor public final class UIAlertController: UIViewController { public enum Style: Int { case actionSheet, alert }; public init(title: String?, message: String?, preferredStyle: Style) { super.init() }; public func addAction(_ a: UIAlertAction) {} }
@MainActor open class UIScene: UIResponder {}
@MainActor public final class UIWindowScene: UIScene { public var windows: [UIWindow] { nope() } }
@MainActor public final class UIApplication: UIResponder { public static var shared: UIApplication { nope() }; public var connectedScenes: Set<UIScene> { nope() }
    public struct OpenExternalURLOptionsKey: Hashable, Sendable {}
    public func open(_ url: URL, options: [OpenExternalURLOptionsKey: Any] = [:], completionHandler: (@MainActor @Sendable (Bool) -> Void)? = nil) {} }
@MainActor public final class UIDevice: NSObject { public static var current: UIDevice { nope() }; public var systemVersion: String { nope() }; public var model: String { nope() } }
public struct UITextContentType: Sendable { public static let username = UITextContentType(), password = UITextContentType() }
public enum UIKeyboardType: Int, Sendable { case `default`, asciiCapable, numberPad }
public struct CGAffineTransform: Sendable { public init(translationX: CGFloat, y: CGFloat) {}; public func rotated(by a: CGFloat) -> CGAffineTransform { self } }

// Linux 的 Foundation 没有异步通知序列。
extension NotificationCenter {
    public func notifications(named: Notification.Name, object: AnyObject? = nil) -> AsyncStream<Notification> { nope() }
}
