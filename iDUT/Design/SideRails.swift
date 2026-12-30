import SwiftUI
import UIKit

extension View {
    func sideRails(_ insets: EdgeInsets, extendingTopBy topExtension: CGFloat = 0) -> some View {
        self
            .overlay(alignment: .trailing) {
                railBackground(width: insets.trailing, trailing: true, topExtension: topExtension)
            }
            .overlay(alignment: .leading) {
                railBackground(width: insets.leading, trailing: false, topExtension: topExtension)
            }
    }

    func railContentArea(_ insets: EdgeInsets) -> some View {
        contentShape(.interaction, RailContentArea(leading: insets.leading, trailing: insets.trailing))
    }

    // 侧栏位于滚动内容上方、系统工具栏下方。渐隐只影响绘制，整条侧栏都参与命中测试。
    @ViewBuilder
    private func railBackground(width: CGFloat, trailing: Bool, topExtension: CGFloat) -> some View {
        if width > 0 {
            Rectangle()
                .fill(.ultraThinMaterial)
                .frame(width: width)
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black.opacity(0.85), location: 0.55),
                        .init(color: .black, location: 1)
                    ], startPoint: trailing ? .leading : .trailing, endPoint: trailing ? .trailing : .leading)
                }
                // 只有模糊和渐变随背景延伸，触控拦截仍限于原来的内容区域。
                .padding(.top, -topExtension)
                .allowsHitTesting(false)
                .overlay { RailTouchShield() }
                .accessibilityHidden(true)
        }
    }
}

// 玻璃按钮在抬手前就会反馈触摸。用透明的原生控件接住最初的触点，
// 不在滚动内容上挂手势，也不覆盖 NavigationStack 自己的工具栏。
private struct RailTouchShield: UIViewRepresentable {
    func makeUIView(context: Context) -> UIControl {
        let control = UIControl()
        control.backgroundColor = .clear
        control.isAccessibilityElement = false
        return control
    }

    func updateUIView(_ control: UIControl, context: Context) {}
}

/// 横向滚动的内容可以延伸到侧栏下，但触摸从按下开始就只能命中未被遮挡的区域。
private struct RailContentArea: Shape {
    let leading: CGFloat
    let trailing: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX + leading, y: rect.minY,
                    width: max(0, rect.width - leading - trailing), height: rect.height))
    }
}
