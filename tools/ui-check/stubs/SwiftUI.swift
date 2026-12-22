// 只用于类型检查的 SwiftUI 声明桩：列出应用用到的接口，签名对照 Apple 文档（iOS 26）。没有任何实现。
@_exported import Foundation
@_exported import UIKit
@_exported import Observation

func nope() -> Never { fatalError() }

// MARK: 基础
@MainActor @preconcurrency public protocol View { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency var body: Body { get } }
extension Never: View { public var body: Never { nope() } }
public struct Stub: View { public var body: Never { nope() }; nonisolated init() {} }
extension Optional: View where Wrapped: View { public var body: Never { nope() } }
public struct EmptyView: View { public nonisolated init() {}; public var body: Never { nope() } }
public struct TupleView<T>: View { public var body: Never { nope() } }
public struct Either<A, B>: View { public var body: Never { nope() } }
public struct AnyView: View { public init<V: View>(_ v: V) {}; public var body: Never { nope() } }
@resultBuilder public struct ViewBuilder {
    public static func buildExpression<C: View>(_ c: C) -> C { c }
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<C: View>(_ c: C) -> C { c }
    public static func buildBlock<each C: View>(_ c: repeat each C) -> TupleView<(repeat each C)> { nope() }
    public static func buildIf<C: View>(_ c: C?) -> C? { c }
    public static func buildEither<T: View, F: View>(first: T) -> Either<T, F> { nope() }
    public static func buildEither<T: View, F: View>(second: F) -> Either<T, F> { nope() }
}
@MainActor @preconcurrency public protocol ViewModifier { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency func body(content: Content) -> Body; typealias Content = ModifierContent<Self> }
public struct ModifierContent<M>: View { public var body: Never { nope() } }

// MARK: App / Scene
@MainActor @preconcurrency public protocol App { associatedtype Body: Scene; @SceneBuilder @MainActor @preconcurrency var body: Body { get }; @MainActor @preconcurrency init() }
extension App { @MainActor @preconcurrency public static func main() {} }
@MainActor @preconcurrency public protocol Scene {}
@resultBuilder public struct SceneBuilder { public static func buildBlock<C: Scene>(_ c: C) -> C { c } }
public struct WindowGroup<C: View>: Scene { public nonisolated init(@ViewBuilder content: () -> C) {} }

// MARK: 状态
public protocol DynamicProperty {}
@propertyWrapper public struct State<V>: DynamicProperty { public init(wrappedValue: V) {}; public init(initialValue: V) {}; public var wrappedValue: V { get { nope() } nonmutating set {} }; public var projectedValue: Binding<V> { nope() } }
extension State where V: ExpressibleByNilLiteral { public init() {} }
@propertyWrapper @dynamicMemberLookup public struct Binding<V> { public init(get: @escaping () -> V, set: @escaping (V) -> Void) {}; public var wrappedValue: V { get { nope() } nonmutating set {} }; public var projectedValue: Binding<V> { self }; public static func constant(_ v: V) -> Binding<V> { nope() }
    public subscript<S>(dynamicMember k: WritableKeyPath<V, S>) -> Binding<S> { nope() } }
@propertyWrapper @dynamicMemberLookup public struct Bindable<V> { public init(wrappedValue: V) where V: Observable, V: AnyObject {}; public var wrappedValue: V { get { nope() } set {} }; public var projectedValue: Bindable<V> { self } ; public subscript<S>(dynamicMember k: ReferenceWritableKeyPath<V, S>) -> Binding<S> where V: AnyObject { nope() } }
@propertyWrapper public struct Environment<V>: DynamicProperty { public init(_ k: KeyPath<EnvironmentValues, V>) {}; public init(_ t: V.Type) where V: AnyObject, V: Observable {}; public var wrappedValue: V { nope() } }
@propertyWrapper public struct AppStorage<V>: DynamicProperty { public init() where V == Never {}; public var wrappedValue: V { get { nope() } nonmutating set {} }; public var projectedValue: Binding<V> { nope() } }
extension AppStorage where V == Bool { public init(wrappedValue: Bool, _ key: String, store: UserDefaults? = nil) {} }
extension AppStorage where V: RawRepresentable, V.RawValue == String { public init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) {} }
@propertyWrapper public struct ScaledMetric<V: BinaryFloatingPoint>: DynamicProperty { public init(wrappedValue: V, relativeTo: Font.TextStyle) {}; public init(wrappedValue: V) {}; public var wrappedValue: V { nope() } }
@propertyWrapper public struct FocusState<V: Hashable>: DynamicProperty { public init<T>() where V == T?, T: Hashable {}; public init() where V == Bool {}; public var wrappedValue: V { get { nope() } nonmutating set {} }; public var projectedValue: Binding { nope() }; public struct Binding {} }
public struct Namespace { public struct ID: Hashable {} }
public struct EnvironmentValues {
    public var horizontalSizeClass: UserInterfaceSizeClass? { get { nope() } set {} }
    public var dynamicTypeSize: DynamicTypeSize { get { nope() } set {} }
    public var accessibilityReduceMotion: Bool { nope() }
    public var scenePhase: ScenePhase { get { nope() } set {} }
    public var dismiss: DismissAction { nope() }
    public var tabViewBottomAccessoryPlacement: TabViewBottomAccessoryPlacement? { nope() }
    public var editMode: Binding<EditMode>? { get { nope() } set {} }
    public var colorScheme: ColorScheme { get { nope() } set {} }
}
public enum UserInterfaceSizeClass { case compact, regular }
public enum DynamicTypeSize: Comparable { case large, xLarge, xxxLarge, accessibility1; public var isAccessibilitySize: Bool { nope() } }
public enum ScenePhase: Comparable { case background, inactive, active }
@MainActor public struct DismissAction { public func callAsFunction() {} }
public enum TabViewBottomAccessoryPlacement: Hashable { case inline, expanded }
public enum EditMode { case inactive, transient, active }
public enum ColorScheme: CaseIterable { case light, dark }

// MARK: 文字与颜色
public struct LocalizedStringKey: ExpressibleByStringInterpolation { public init(stringLiteral v: String) {}; public init(_ v: String) {} }
public struct Text: View, Equatable { public nonisolated init(_ k: LocalizedStringKey) {}; @_disfavoredOverload public nonisolated init<S: StringProtocol>(_ s: S) {}; public nonisolated init(verbatim: String) {}; public var body: Never { nope() }
    public nonisolated func font(_ f: Font?) -> Text { self }; public nonisolated func foregroundStyle<S: ShapeStyle>(_ s: S) -> Text { self }; public nonisolated func monospacedDigit() -> Text { self } }
public struct Font: Hashable, Sendable {
    public enum TextStyle: CaseIterable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 }
    public struct Weight: Hashable, Sendable { public static let regular = Weight(), medium = Weight(), semibold = Weight(), bold = Weight() }
    public enum Design: Hashable, Sendable { case `default`, serif, rounded, monospaced }
    public static let largeTitle = Font(), title = Font(), title2 = Font(), title3 = Font(), headline = Font(), subheadline = Font(), body = Font(), callout = Font(), footnote = Font(), caption = Font(), caption2 = Font()
    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { Font() }
    public static func system(_ s: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font { Font() }
    public func weight(_ w: Weight) -> Font { self }; public func monospacedDigit() -> Font { self }
}
public protocol ShapeStyle: Sendable {}
public struct Color: ShapeStyle, View, Hashable { public var body: Never { nope() }
    public nonisolated init(red: Double, green: Double, blue: Double, opacity: Double = 1) {}; public nonisolated init(uiColor: UIColor) {}
    public nonisolated func opacity(_ o: Double) -> Color { self }
    public static let red = Color(uiColor: .c), white = red, black = red, clear = red, primary = red, secondary = red, green = red, orange = red }
extension ShapeStyle where Self == Color { public static var red: Color { nope() }; public static var white: Color { nope() }; public static var clear: Color { nope() }; public static var green: Color { nope() } }
public struct HierarchicalShapeStyle: ShapeStyle {}
extension ShapeStyle where Self == HierarchicalShapeStyle { public static var primary: HierarchicalShapeStyle { nope() }; public static var secondary: HierarchicalShapeStyle { nope() }; public static var tertiary: HierarchicalShapeStyle { nope() }; public static var quaternary: HierarchicalShapeStyle { nope() } }
public struct AnyShapeStyle: ShapeStyle { public init<S: ShapeStyle>(_ s: S) {} }
public struct Gradient: ShapeStyle, Hashable { public init(colors: [Color]) {} }
public struct LinearGradient: ShapeStyle, View { public nonisolated init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {}; public var body: Never { nope() } }
public struct UnitPoint: Hashable, Sendable { public static let top = UnitPoint(), bottom = UnitPoint(), topLeading = UnitPoint(), bottomTrailing = UnitPoint(), center = UnitPoint() }

// MARK: 布局
public struct Alignment: Equatable, Sendable { public static let center = Alignment(), leading = Alignment(), trailing = Alignment(), top = Alignment(), bottom = Alignment(), topLeading = Alignment(), bottomLeading = Alignment(), topTrailing = Alignment(), bottomTrailing = Alignment() }
public struct HorizontalAlignment: Equatable, Sendable { public static let leading = HorizontalAlignment(), center = HorizontalAlignment(), trailing = HorizontalAlignment() }
public struct VerticalAlignment: Equatable, Sendable { public static let top = VerticalAlignment(), center = VerticalAlignment(), bottom = VerticalAlignment(), firstTextBaseline = VerticalAlignment() }
public enum Edge: Int8, CaseIterable, Sendable { case top, leading, bottom, trailing; public struct Set: OptionSet, Sendable { public let rawValue: Int8; public init(rawValue: Int8) { self.rawValue = rawValue }; public static let top = Set(rawValue: 1), bottom = Set(rawValue: 2), leading = Set(rawValue: 4), trailing = Set(rawValue: 8), all = Set(rawValue: 15), horizontal = Set(rawValue: 12), vertical = Set(rawValue: 3) } }
public enum VerticalEdge: Int8, Sendable { case top, bottom }
public enum HorizontalEdge: Int8, Sendable { case leading, trailing }
public struct EdgeInsets: Equatable, Sendable { public init() {}; public var top: CGFloat = 0, bottom: CGFloat = 0 }
public enum Axis: Int8, Sendable { case horizontal, vertical; public struct Set: OptionSet, Sendable { public let rawValue: Int8; public init(rawValue: Int8) { self.rawValue = rawValue }; public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) } }
public struct VStack<C: View>: View { public nonisolated init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public struct HStack<C: View>: View { public nonisolated init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public struct ZStack<C: View>: View { public nonisolated init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public struct LazyVStack<C: View>: View { public nonisolated init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public struct LazyHStack<C: View>: View { public nonisolated init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public struct GridItem: Sendable { public enum Size: Sendable { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }; public init(_ s: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {} }
public struct LazyVGrid<C: View>: View { public nonisolated init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public protocol Layout {}
public struct VStackLayout: Layout { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {} }
public struct HStackLayout: Layout { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {} }
public struct AnyLayout: Layout { public init<L: Layout>(_ l: L) {}; @MainActor public func callAsFunction<V: View>(@ViewBuilder _ c: () -> V) -> some View { Stub() } }
public struct Spacer: View { public nonisolated init(minLength: CGFloat? = nil) {}; public var body: Never { nope() } }
public struct Divider: View { public nonisolated init() {}; public var body: Never { nope() } }
public struct Group<C> {}
extension Group: View where C: View { public nonisolated init(@ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public struct ForEach<D: RandomAccessCollection, ID: Hashable, C> {}
public protocol DynamicViewContent: View {}
extension ForEach: View where C: View { public var body: Never { nope() }
    public nonisolated init(_ d: D, id: KeyPath<D.Element, ID>, @ViewBuilder content: @escaping (D.Element) -> C) {} }
extension ForEach where C: View, D.Element: Identifiable, ID == D.Element.ID { public nonisolated init(_ d: D, @ViewBuilder content: @escaping (D.Element) -> C) {} }
extension ForEach: DynamicViewContent where C: View {}
extension DynamicViewContent { public nonisolated func onMove(perform: ((IndexSet, Int) -> Void)?) -> some DynamicViewContent { ForEach([1], id: \.self) { _ in EmptyView() } } }
public struct GeometryProxy { public var size: CGSize { nope() }; public var safeAreaInsets: EdgeInsets { nope() } }
public struct GeometryReader<C: View>: View { public nonisolated init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {}; public var body: Never { nope() } }
public struct ScrollView<C: View>: View { public nonisolated init(_ a: Axis.Set = .vertical, @ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public struct List<S, C: View>: View { public var body: Never { nope() } }
extension List where S == Never { public nonisolated init(@ViewBuilder content: () -> C) {} }
public struct Form<C: View>: View { public nonisolated init(@ViewBuilder content: () -> C) {}; public var body: Never { nope() } }
public struct Section<P, C, F> {}
extension Section: View where P: View, C: View, F: View { public var body: Never { nope() }
    public nonisolated init(@ViewBuilder content: () -> C, @ViewBuilder header: () -> P, @ViewBuilder footer: () -> F) {} }
extension Section where P: View, C: View, F == EmptyView { public nonisolated init(header: P, @ViewBuilder content: () -> C) {} }
extension Section where P: View, C: View, F == EmptyView { public nonisolated init(@ViewBuilder content: () -> C, @ViewBuilder header: () -> P) {} }
extension Section where P == EmptyView, C: View, F: View { public nonisolated init(@ViewBuilder content: () -> C, @ViewBuilder footer: () -> F) {} }
extension Section where P == EmptyView, C: View, F == EmptyView { public nonisolated init(@ViewBuilder content: () -> C) {} }
extension Section where P == Text, C: View, F == EmptyView { public nonisolated init(_ t: LocalizedStringKey, @ViewBuilder content: () -> C) {} }

// MARK: 形状与绘制
public struct Path: Shape, Equatable, Sendable { public init() {}; public init(_ r: CGRect) {}; public init(ellipseIn r: CGRect) {}
    public mutating func move(to: CGPoint) {}; public mutating func addLine(to: CGPoint) {}; public mutating func closeSubpath() {}
    public mutating func addCurve(to: CGPoint, control1: CGPoint, control2: CGPoint) {}; public func applying(_ t: CGAffineTransform) -> Path { self }; public var body: Never { nope() } }
@preconcurrency public protocol Shape: View, Sendable {}
public protocol InsettableShape: Shape {}
public struct Rectangle: InsettableShape { public nonisolated init() {}; public var body: Never { nope() } }
public struct Circle: InsettableShape { public nonisolated init() {}; public var body: Never { nope() } }
public struct Capsule: InsettableShape { public nonisolated init(style: RoundedCornerStyle = .continuous) {}; public var body: Never { nope() } }
public enum RoundedCornerStyle: Sendable { case circular, continuous }
public struct RoundedRectangle: InsettableShape { public nonisolated init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}; public var body: Never { nope() } }
extension Shape where Self == Rectangle { public static var rect: Rectangle { nope() } }
extension Shape where Self == Capsule { public static var capsule: Capsule { nope() } }
extension Shape where Self == Circle { public static var circle: Circle { nope() } }
extension Shape where Self == RoundedRectangle { public static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { nope() } }
public struct StrokeStyle: Equatable, Sendable { public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt) {} }
public enum CGLineCap: Sendable { case butt, round, square }
extension Shape { public nonisolated func fill<S: ShapeStyle>(_ s: S) -> some View { Stub() }; public nonisolated func stroke<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { Stub() }; public nonisolated func stroke<S: ShapeStyle>(_ s: S, style: StrokeStyle) -> some View { Stub() }; public nonisolated func trim(from: CGFloat = 0, to: CGFloat = 1) -> some Shape { Circle() } }
public struct GraphicsContext { public struct Shading { public static func color(_ c: Color) -> Shading { nope() }; public static func linearGradient(_ g: Gradient, startPoint: CGPoint, endPoint: CGPoint) -> Shading { nope() }; public static func radialGradient(_ g: Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat) -> Shading { nope() } }
    public func fill(_ p: Path, with: Shading) {}; public func stroke(_ p: Path, with: Shading, lineWidth: CGFloat = 1) {} }
public struct Canvas<S>: View { public var body: Never { nope() } }
extension Canvas where S == EmptyView { public nonisolated init(opaque: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {} }
public protocol TimelineSchedule {}
public struct EveryMinuteTimelineSchedule: TimelineSchedule {}
public struct AnimationTimelineSchedule: TimelineSchedule {}
extension TimelineSchedule where Self == EveryMinuteTimelineSchedule { public static var everyMinute: EveryMinuteTimelineSchedule { nope() } }
extension TimelineSchedule where Self == AnimationTimelineSchedule { public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> AnimationTimelineSchedule { nope() } }
public struct TimelineViewDefaultContext { public let date: Date }
public struct TimelineView<S: TimelineSchedule, C: View>: View { public nonisolated init(_ s: S, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> C) {}; public var body: Never { nope() } }

// MARK: 控件
public struct Image: View { public nonisolated init(systemName: String) {}; public nonisolated init(uiImage: UIImage) {}; public nonisolated func resizable() -> Image { self }; public var body: Never { nope() } }
public struct AsyncImage<C: View>: View { public nonisolated init<I: View, P: View>(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I, @ViewBuilder placeholder: @escaping () -> P) where C == Either<I, P> {}; public var body: Never { nope() } }
public struct Label<T: View, I: View>: View { public nonisolated init(@ViewBuilder title: () -> T, @ViewBuilder icon: () -> I) {}; public var body: Never { nope() } }
extension Label where T == Text, I == Image { public nonisolated init(_ k: LocalizedStringKey, systemImage: String) {}; @_disfavoredOverload public nonisolated init<S: StringProtocol>(_ s: S, systemImage: String) {} }
public struct ButtonRole: Equatable, Sendable { public static let destructive = ButtonRole(), cancel = ButtonRole() }
public struct Button<L: View>: View { public nonisolated init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}; public nonisolated init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}; public var body: Never { nope() } }
extension Button where L == Text { public nonisolated init(_ k: LocalizedStringKey, action: @escaping @MainActor () -> Void) {}; @_disfavoredOverload public nonisolated init<S: StringProtocol>(_ s: S, action: @escaping @MainActor () -> Void) {}; public nonisolated init(_ k: LocalizedStringKey, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}; @_disfavoredOverload public nonisolated init<S: StringProtocol>(_ s: S, role: ButtonRole?, action: @escaping @MainActor () -> Void) {} }
extension Button where L == Label<Text, Image> { public nonisolated init(_ k: LocalizedStringKey, systemImage: String, action: @escaping @MainActor () -> Void) {}; @_disfavoredOverload public nonisolated init<S: StringProtocol>(_ s: S, systemImage: String, action: @escaping @MainActor () -> Void) {} }
public struct ButtonStyleConfiguration { public struct Label: View { public var body: Never { nope() } }; public let label: Label; public let isPressed: Bool }
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; @ViewBuilder func makeBody(configuration: Configuration) -> Body; typealias Configuration = ButtonStyleConfiguration }
@MainActor @preconcurrency public protocol PrimitiveButtonStyle {}
public struct GlassButtonStyle: PrimitiveButtonStyle {}; public struct GlassProminentButtonStyle: PrimitiveButtonStyle {}; public struct PlainButtonStyle: PrimitiveButtonStyle {}; public struct BorderlessButtonStyle: PrimitiveButtonStyle {}
extension PrimitiveButtonStyle where Self == GlassButtonStyle { public static var glass: GlassButtonStyle { nope() } }
extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle { public static var glassProminent: GlassProminentButtonStyle { nope() } }
extension PrimitiveButtonStyle where Self == PlainButtonStyle { public static var plain: PlainButtonStyle { nope() } }
extension PrimitiveButtonStyle where Self == BorderlessButtonStyle { public static var borderless: BorderlessButtonStyle { nope() } }
public struct Toggle<L: View>: View { public var body: Never { nope() } }
extension Toggle where L == Text { public nonisolated init(_ k: LocalizedStringKey, isOn: Binding<Bool>) {} }
extension Toggle where L == Label<Text, Image> { public nonisolated init(_ k: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>) {} }
public struct Picker<L: View, V: Hashable, C: View>: View { public var body: Never { nope() } }
extension Picker where L == Text { public nonisolated init(_ k: LocalizedStringKey, selection: Binding<V>, @ViewBuilder content: () -> C) {} }
public struct Menu<L: View, C: View>: View { public nonisolated init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {}; public var body: Never { nope() } }
extension Menu where L == Label<Text, Image> { public nonisolated init(_ k: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> C) {} }
public struct TextField<L: View>: View { public var body: Never { nope() } }
extension TextField where L == Text { public nonisolated init(_ k: LocalizedStringKey, text: Binding<String>) {} }
public struct SecureField<L: View>: View { public var body: Never { nope() } }
extension SecureField where L == Text { public nonisolated init(_ k: LocalizedStringKey, text: Binding<String>) {} }
public struct ProgressView<L: View, V: View>: View { public var body: Never { nope() } }
extension ProgressView where L == EmptyView, V == EmptyView { public nonisolated init() {}; public nonisolated init<N: BinaryFloatingPoint>(value: N?, total: N = 1.0) {} }
extension ProgressView where L == Text, V == EmptyView { public nonisolated init(_ k: LocalizedStringKey) {} }
public protocol ProgressViewStyle {}
public struct LinearProgressViewStyle: ProgressViewStyle {}
extension ProgressViewStyle where Self == LinearProgressViewStyle { public static var linear: LinearProgressViewStyle { nope() } }
public struct LabeledContent<L, C> {}
extension LabeledContent: View where L: View, C: View { public var body: Never { nope() } }
extension LabeledContent where L == Text, C == Text { public nonisolated init<S1: StringProtocol, S2: StringProtocol>(_ t: S1, value: S2) {} }
public struct ContentUnavailableView<L: View, D: View, A: View>: View { public nonisolated init(@ViewBuilder label: () -> L, @ViewBuilder description: () -> D = { EmptyView() }, @ViewBuilder actions: () -> A = { EmptyView() }) {}; public var body: Never { nope() } }
extension ContentUnavailableView where L == Label<Text, Image>, D == Text?, A == EmptyView { public nonisolated init(_ k: LocalizedStringKey, systemImage: String, description: Text? = nil) {} }
public struct SearchUnavailableContent { public struct Label: View { public var body: Never { nope() } }; public struct Description: View { public var body: Never { nope() } }; public struct Actions: View { public var body: Never { nope() } } }
extension ContentUnavailableView where L == SearchUnavailableContent.Label, D == SearchUnavailableContent.Description, A == SearchUnavailableContent.Actions { public static func search(text: String) -> ContentUnavailableView<L, D, A> { nope() } }

// MARK: 导航、标签与工具栏
public struct NavigationPath {}
public struct NavigationStack<D, R: View>: View { public var body: Never { nope() } }
extension NavigationStack where D == NavigationPath { public nonisolated init(@ViewBuilder root: () -> R) {} }
extension NavigationStack where D: MutableCollection, D: RandomAccessCollection, D: RangeReplaceableCollection, D.Element: Hashable { public nonisolated init(path: Binding<D>, @ViewBuilder root: () -> R) {} }
public struct NavigationLink<L: View, D: View>: View { public nonisolated init(@ViewBuilder destination: () -> D, @ViewBuilder label: () -> L) {}; public var body: Never { nope() } }
extension NavigationLink where D == Never { public nonisolated init<P: Hashable>(value: P?, @ViewBuilder label: () -> L) {} }
extension NavigationLink where L == Text { public nonisolated init(_ k: LocalizedStringKey, @ViewBuilder destination: () -> D) {} }
public struct TabRole: Hashable, Sendable { public static var search: TabRole { nope() } }
public struct DefaultTabLabel: View { public var body: Never { nope() } }
@MainActor @preconcurrency public protocol TabContent<TabValue> { associatedtype TabValue: Hashable }
public struct Tab<V, C, L> {}
extension Tab: TabContent where V: Hashable, C: View, L: View { public typealias TabValue = V }
extension Tab where V: Hashable, C: View, L == DefaultTabLabel { public nonisolated init(_ k: LocalizedStringKey, systemImage: String, value: V, @ViewBuilder content: () -> C) {}; public nonisolated init(value: V, role: TabRole?, @ViewBuilder content: () -> C) {} }
public struct TupleTabContent<V: Hashable>: TabContent { public typealias TabValue = V }
@resultBuilder public struct TabContentBuilder<V: Hashable> { public static func buildExpression<C: TabContent>(_ c: C) -> C where C.TabValue == V { c }; public static func buildBlock<each C: TabContent>(_ c: repeat each C) -> TupleTabContent<V> { nope() } }
public struct TabView<V, C>: View { public var body: Never { nope() } }
extension TabView where V: Hashable { public nonisolated init<T: TabContent>(selection: Binding<V>, @TabContentBuilder<V> content: () -> T) where C == TupleTabContent<V>, T.TabValue == V {} }
public protocol TabViewStyle {}
public struct SidebarAdaptableTabViewStyle: TabViewStyle {}
extension TabViewStyle where Self == SidebarAdaptableTabViewStyle { @MainActor public static var sidebarAdaptable: SidebarAdaptableTabViewStyle { nope() } }
public struct TabBarMinimizeBehavior: Hashable, Sendable { public static let onScrollDown = TabBarMinimizeBehavior() }
@MainActor @preconcurrency public protocol ToolbarContent {}
public struct ToolbarItemPlacement { public static let automatic = ToolbarItemPlacement(), bottomBar = ToolbarItemPlacement(), topBarLeading = ToolbarItemPlacement(), topBarTrailing = ToolbarItemPlacement(), principal = ToolbarItemPlacement() }
public struct ToolbarItem<ID, C: View>: ToolbarContent {}
extension ToolbarItem where ID == () { public nonisolated init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C) {} }
public struct ToolbarItemGroup<C: View>: ToolbarContent { public nonisolated init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C) {} }
public struct SpacerSizing: Hashable, Sendable { public static let flexible = SpacerSizing(), fixed = SpacerSizing() }
public struct ToolbarSpacer: ToolbarContent { public nonisolated init(_ s: SpacerSizing = .flexible, placement: ToolbarItemPlacement = .automatic) {} }
public struct ToolbarTuple: ToolbarContent {}
@resultBuilder public struct ToolbarContentBuilder { public static func buildExpression<C: ToolbarContent>(_ c: C) -> C { c }; public static func buildBlock<C: ToolbarContent>(_ c: C) -> C { c }; public static func buildBlock<each C: ToolbarContent>(_ c: repeat each C) -> ToolbarTuple { nope() }; public static func buildIf<C: ToolbarContent>(_ c: C?) -> ToolbarTuple { nope() }; public static func buildEither<C: ToolbarContent>(first: C) -> ToolbarTuple { nope() }; public static func buildEither<C: ToolbarContent>(second: C) -> ToolbarTuple { nope() } }
public struct ToolbarDefaultItemKind { public static let title = ToolbarDefaultItemKind(), sidebarToggle = ToolbarDefaultItemKind() }
public struct NavigationBarItem { public enum TitleDisplayMode: Sendable { case automatic, inline, large } }
public struct PresentationDetent: Hashable, Sendable { public static let medium = PresentationDetent(), large = PresentationDetent() }

// MARK: 液态玻璃
public struct Glass: Equatable, Sendable { public static var regular: Glass { nope() }; public static var clear: Glass { nope() }; public static var identity: Glass { nope() }; public func tint(_ c: Color?) -> Glass { self }; public func interactive(_ e: Bool = true) -> Glass { self } }
public struct DefaultGlassEffectShape: Shape { public nonisolated init() {}; public var body: Never { nope() } }
public struct GlassEffectContainer<C: View>: View { @MainActor @preconcurrency public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { nope() } }

// MARK: 动画
public struct Animation: Equatable, Sendable { public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation { nope() }; public static func easeOut(duration: TimeInterval) -> Animation { nope() }; public static let `default` = Animation() }
@MainActor public struct AnyTransition { public static let opacity = AnyTransition(); nonisolated init() {}; public static func move(edge: Edge) -> AnyTransition { nope() }; public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> AnyTransition { nope() }; public func combined(with o: AnyTransition) -> AnyTransition { self } }
public struct ContentTransition: Equatable, Sendable { public static func numericText(countsDown: Bool = false) -> ContentTransition { nope() } }
public func withAnimation<R>(_ a: Animation? = .default, _ b: () throws -> R) rethrows -> R { try b() }
public struct SensoryFeedback: Equatable, Sendable { public static let selection = SensoryFeedback(), success = SensoryFeedback() }
public struct Angle: Sendable { public static func degrees(_ d: Double) -> Angle { nope() } }

// MARK: 其他小类型
public struct ScrollIndicatorVisibility { public static var hidden: ScrollIndicatorVisibility { nope() } }
public protocol ScrollTargetBehavior {}
public struct PagingScrollTargetBehavior: ScrollTargetBehavior {}
extension ScrollTargetBehavior where Self == PagingScrollTargetBehavior { public static var paging: PagingScrollTargetBehavior { nope() } }
public struct RedactionReasons: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let placeholder = RedactionReasons(rawValue: 1) }
public enum ControlSize: Sendable { case mini, small, regular, large, extraLarge }
public enum TextAlignment: Sendable { case leading, center, trailing }
public enum ContentMode: Sendable { case fit, fill }
public enum Visibility: Sendable { case automatic, visible, hidden }
public struct SubmitLabel: Sendable { public static var next: SubmitLabel { nope() }; public static var go: SubmitLabel { nope() } }
public struct TextInputAutocapitalization: Sendable { public static var never: TextInputAutocapitalization { nope() } }
public struct AccessibilityChildBehavior: Sendable { public static let ignore = AccessibilityChildBehavior(), combine = AccessibilityChildBehavior(), contain = AccessibilityChildBehavior() }
public struct AccessibilityTraits: SetAlgebra, Sendable { public static let isHeader = AccessibilityTraits(), isSelected = AccessibilityTraits(), isButton = AccessibilityTraits(); public init() {}
    public typealias Element = AccessibilityTraits; public func contains(_ m: Self) -> Bool { nope() }; public func union(_ o: Self) -> Self { self }; public func intersection(_ o: Self) -> Self { self }; public func symmetricDifference(_ o: Self) -> Self { self }; public mutating func insert(_ n: Self) -> (inserted: Bool, memberAfterInsert: Self) { nope() }; public mutating func remove(_ m: Self) -> Self? { nil }; public mutating func update(with: Self) -> Self? { nil }; public mutating func formUnion(_ o: Self) {}; public mutating func formIntersection(_ o: Self) {}; public mutating func formSymmetricDifference(_ o: Self) {} }
public struct SearchFieldPlacement: Sendable { public static let automatic = SearchFieldPlacement() }
@MainActor @preconcurrency public protocol UIViewRepresentable: View where Body == Never { associatedtype UIViewType: UIView; func makeUIView(context: Context) -> UIViewType; func updateUIView(_ v: UIViewType, context: Context); typealias Context = UIViewRepresentableContext<Self> }
extension UIViewRepresentable { public var body: Never { nope() } }
public struct UIViewRepresentableContext<R> {}

// MARK: View 修饰符
extension View {
    public nonisolated func modifier<M: ViewModifier>(_ m: M) -> some View { Stub() }
    public nonisolated func environment<T: AnyObject & Observable>(_ o: T?) -> some View { Stub() }
    public nonisolated func environment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, _ v: V) -> some View { Stub() }
    public nonisolated func tint(_ c: Color?) -> some View { Stub() }
    public nonisolated func preferredColorScheme(_ c: ColorScheme?) -> some View { Stub() }
    public nonisolated func animation<V: Equatable>(_ a: Animation?, value: V) -> some View { Stub() }
    public nonisolated func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { Stub() }
    public nonisolated func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { Stub() }
    public nonisolated func background<S: ShapeStyle>(_ s: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { Stub() }
    public nonisolated func background<S: ShapeStyle, T: Shape>(_ s: S, in: T) -> some View { Stub() }
    public nonisolated func sheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { Stub() }
    public nonisolated func sheet<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { Stub() }
    public nonisolated func fullScreenCover<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { Stub() }
    public nonisolated func confirmationDialog<S: StringProtocol, A: View, M: View>(_ t: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { Stub() }
    public nonisolated func task(@_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { Stub() }
    public nonisolated func task<T: Equatable>(id: T, @_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { Stub() }
    public nonisolated func onAppear(perform: (() -> Void)? = nil) -> some View { Stub() }
    public nonisolated func onDisappear(perform: (() -> Void)? = nil) -> some View { Stub() }
    public nonisolated func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping (V, V) -> Void) -> some View { Stub() }
    public nonisolated func onSubmit(_ a: @escaping () -> Void) -> some View { Stub() }
    public nonisolated func submitLabel(_ l: SubmitLabel) -> some View { Stub() }
    public nonisolated func font(_ f: Font?) -> some View { Stub() }
    public nonisolated func monospacedDigit() -> some View { Stub() }
    public nonisolated func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { Stub() }
    public nonisolated func multilineTextAlignment(_ a: TextAlignment) -> some View { Stub() }
    public nonisolated func lineLimit(_ n: Int?) -> some View { Stub() }
    public nonisolated func minimumScaleFactor(_ f: CGFloat) -> some View { Stub() }
    public nonisolated func padding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { Stub() }
    public nonisolated func padding(_ l: CGFloat) -> some View { Stub() }
    public nonisolated func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { Stub() }
    public nonisolated func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { Stub() }
    public nonisolated func fixedSize(horizontal: Bool, vertical: Bool) -> some View { Stub() }
    public nonisolated func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { Stub() }
    public nonisolated func aspectRatio(_ r: CGFloat? = nil, contentMode: ContentMode) -> some View { Stub() }
    public nonisolated func scaledToFit() -> some View { Stub() }
    public nonisolated func clipped(antialiased: Bool = false) -> some View { Stub() }
    public nonisolated func clipShape<S: Shape>(_ s: S) -> some View { Stub() }
    public nonisolated func contentShape<S: Shape>(_ s: S) -> some View { Stub() }
    public nonisolated func opacity(_ o: Double) -> some View { Stub() }
    public nonisolated func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { Stub() }
    public nonisolated func rotationEffect(_ a: Angle, anchor: UnitPoint = .center) -> some View { Stub() }
    public nonisolated func transition(_ t: AnyTransition) -> some View { Stub() }
    public nonisolated func contentTransition(_ t: ContentTransition) -> some View { Stub() }
    public nonisolated func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T) -> some View { Stub() }
    public nonisolated func redacted(reason: RedactionReasons) -> some View { Stub() }
    public nonisolated func disabled(_ d: Bool) -> some View { Stub() }
    public nonisolated func allowsHitTesting(_ e: Bool) -> some View { Stub() }
    public nonisolated func id<I: Hashable>(_ i: I) -> some View { Stub() }
    public nonisolated func tag<V: Hashable>(_ t: V, includeOptional: Bool = true) -> some View { Stub() }
    public nonisolated func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { Stub() }
    public nonisolated func buttonStyle<S: PrimitiveButtonStyle>(_ s: S) -> some View { Stub() }
    public nonisolated func controlSize(_ s: ControlSize) -> some View { Stub() }
    public nonisolated func progressViewStyle<S: ProgressViewStyle>(_ s: S) -> some View { Stub() }
    public nonisolated func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View { Stub() }
    public nonisolated func ignoresSafeArea(edges: Edge.Set = .all) -> some View { Stub() }
    public nonisolated func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { Stub() }
    public nonisolated func safeAreaBar<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { Stub() }
    public nonisolated func refreshable(action: @escaping @Sendable () async -> Void) -> some View { Stub() }
    public nonisolated func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View { Stub() }
    public nonisolated func navigationTitle(_ k: LocalizedStringKey) -> some View { Stub() }
    @_disfavoredOverload public nonisolated func navigationTitle<S: StringProtocol>(_ s: S) -> some View { Stub() }
    public nonisolated func navigationSubtitle(_ k: LocalizedStringKey) -> some View { Stub() }
    @_disfavoredOverload public nonisolated func navigationSubtitle<S: StringProtocol>(_ s: S) -> some View { Stub() }
    public nonisolated func navigationBarTitleDisplayMode(_ m: NavigationBarItem.TitleDisplayMode) -> some View { Stub() }
    public nonisolated func navigationDestination<D: Hashable, C: View>(for: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View { Stub() }
    public nonisolated func toolbar<C: ToolbarContent>(@ToolbarContentBuilder content: () -> C) -> some View { Stub() }
    public nonisolated func toolbar(removing: ToolbarDefaultItemKind?) -> some View { Stub() }
    public nonisolated func toolbarTitleMenu<C: View>(@ViewBuilder content: () -> C) -> some View { Stub() }
    public nonisolated func tabViewStyle<S: TabViewStyle>(_ s: S) -> some View { Stub() }
    public nonisolated func tabBarMinimizeBehavior(_ b: TabBarMinimizeBehavior) -> some View { Stub() }
    public nonisolated func tabViewBottomAccessory<C: View>(@ViewBuilder content: () -> C) -> some View { Stub() }
    public nonisolated func glassEffect(_ g: Glass = .regular, in s: some Shape = DefaultGlassEffectShape()) -> some View { Stub() }
    public nonisolated func presentationDetents(_ d: Set<PresentationDetent>) -> some View { Stub() }
    public nonisolated func interactiveDismissDisabled(_ d: Bool = true) -> some View { Stub() }
    public nonisolated func scrollIndicators(_ v: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View { Stub() }
    public nonisolated func scrollClipDisabled(_ d: Bool = true) -> some View { Stub() }
    public nonisolated func scrollTargetLayout(isEnabled: Bool = true) -> some View { Stub() }
    public nonisolated func scrollTargetBehavior(_ b: some ScrollTargetBehavior) -> some View { Stub() }
    public nonisolated func scrollPosition(id: Binding<(some Hashable)?>, anchor: UnitPoint? = nil) -> some View { Stub() }
    public nonisolated func containerRelativeFrame(_ a: Axis.Set, alignment: Alignment = .center) -> some View { Stub() }
    public nonisolated func listRowInsets(_ i: EdgeInsets?) -> some View { Stub() }
    public nonisolated func listRowBackground<V: View>(_ v: V?) -> some View { Stub() }
    public nonisolated func focused<V: Hashable>(_ b: FocusState<V>.Binding, equals: V) -> some View { Stub() }
    public nonisolated func textContentType(_ t: UITextContentType?) -> some View { Stub() }
    public nonisolated func keyboardType(_ t: UIKeyboardType) -> some View { Stub() }
    public nonisolated func textInputAutocapitalization(_ a: TextInputAutocapitalization?) -> some View { Stub() }
    public nonisolated func autocorrectionDisabled(_ d: Bool = true) -> some View { Stub() }
    public nonisolated func accessibilityHidden(_ h: Bool) -> some View { Stub() }
    public nonisolated func accessibilityLabel(_ k: LocalizedStringKey) -> some View { Stub() }
    @_disfavoredOverload public nonisolated func accessibilityLabel<S: StringProtocol>(_ s: S) -> some View { Stub() }
    public nonisolated func dynamicTypeSize<R: RangeExpression>(_ r: R) -> some View where R.Bound == DynamicTypeSize { Stub() }
    public nonisolated func accessibilityValue<S: StringProtocol>(_ s: S) -> some View { Stub() }
    public nonisolated func truncationMode(_ m: Text.TruncationMode) -> some View { Stub() }
    public nonisolated func accessibilityAddTraits(_ t: AccessibilityTraits) -> some View { Stub() }
    public nonisolated func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { Stub() }
}
extension Array { public mutating func move(fromOffsets: IndexSet, toOffset: Int) {} }

extension Text { public enum TruncationMode { case head, middle, tail } }
public struct BarStub: ShapeStyle {}
extension ShapeStyle where Self == BarStub { public static var bar: BarStub { nope() } }

extension Font { public func monospaced() -> Font { self } }
public struct TextSelectionStub { }
extension TextSelectionStub { public static var enabled: TextSelectionStub { nope() } }
extension View { public nonisolated func textSelection(_ s: TextSelectionStub) -> some View { Stub() } }
extension Button where L == Label<Text, Image> { public nonisolated init(_ k: LocalizedStringKey, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) { nope() } }
public struct ShareLink<L: View>: View { public nonisolated init(item: URL, @ViewBuilder label: () -> L) {}; public var body: Never { nope() } }

extension ToolbarContentBuilder { public static func buildIf<C: ToolbarContent>(_ c: C?) -> C? { c } }
extension Optional: ToolbarContent where Wrapped: ToolbarContent {}
