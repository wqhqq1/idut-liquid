import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// 系统折痕优先。平放时按窗口方向分栏，横屏记宽度，竖屏记网页所占比例。
struct WebPanelLayout {
    static let defaultWidth: CGFloat = 390
    private static let minimumWidth: CGFloat = 320
    private static let minimumHeight: CGFloat = 280
    private static let gutter: CGFloat = 12

    enum Mode { case single, adjustable, stacked, book, desk }
    let mode: Mode
    let primary: CGRect
    let web: CGRect
    let divider: CGRect

    var isVertical: Bool { mode == .stacked || mode == .desk }
    var canResize: Bool { mode == .adjustable || mode == .stacked }

    init(size: CGSize, fold: CGRect?, preferredWidth: CGFloat,
         heightFraction: CGFloat = 0.5, drag: CGSize = .zero) {
        let bounds = CGRect(origin: .zero, size: size)
        let width = size.width
        let height = size.height
        if let fold, fold.height > fold.width, fold.maxY > 0, fold.minY < height,
           fold.minX >= 280, width - fold.maxX >= 280 {
            mode = .book
            divider = CGRect(x: fold.minX, y: 0, width: fold.width, height: height)
        } else if let fold, fold.width > fold.height, fold.maxX > 0, fold.minX < width,
                  fold.minY >= 180, height - fold.maxY >= 180 {
            mode = .desk
            divider = CGRect(x: 0, y: fold.minY, width: width, height: fold.height)
        } else if height > width, width >= 540, height >= 2 * Self.minimumHeight + Self.gutter {
            // Duo 内屏竖放或 iPad 高窗。外屏和手机仍用单页。
            mode = .stacked
            let space = height - Self.gutter
            let bottom = Self.extent(space * heightFraction, movement: drag.height,
                                     available: space, minimum: Self.minimumHeight)
            divider = CGRect(x: 0, y: space - bottom, width: width, height: Self.gutter)
        } else if width >= 2 * Self.minimumWidth + Self.gutter {
            mode = .adjustable
            let space = width - Self.gutter
            let trailing = Self.extent(preferredWidth, movement: drag.width,
                                       available: space, minimum: Self.minimumWidth)
            divider = CGRect(x: space - trailing, y: 0, width: Self.gutter, height: height)
        } else {
            mode = .single
            primary = bounds
            divider = .zero
            web = bounds
            return
        }

        if mode == .stacked || mode == .desk {
            primary = CGRect(x: 0, y: 0, width: width, height: divider.minY)
            web = CGRect(x: 0, y: divider.maxY, width: width, height: height - divider.maxY)
        } else {
            primary = CGRect(x: 0, y: 0, width: divider.minX, height: height)
            web = CGRect(x: divider.maxX, y: 0, width: width - divider.maxX, height: height)
        }
    }

    /// 窗口缩小时从可见位置起拖，避免分界线跳回原来保存的值。
    private static func extent(_ preferred: CGFloat, movement: CGFloat,
                               available: CGFloat, minimum: CGFloat) -> CGFloat {
        func clamp(_ value: CGFloat) -> CGFloat { min(max(minimum, value), available - minimum) }
        return clamp(clamp(preferred) - movement)
    }
}
