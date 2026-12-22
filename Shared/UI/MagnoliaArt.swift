import SwiftUI

/// 玉兰卡的卡面：底色加两朵代码画的白玉兰。应用和小组件共用。
struct MagnoliaArt: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.33, blue: 0.45), Color(red: 0.36, green: 0.29, blue: 0.47)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Canvas { graphics, size in
                magnolia(&graphics, center: CGPoint(x: size.width * 0.84, y: size.height * 0.42), radius: size.height * 0.46)
                magnolia(&graphics, center: CGPoint(x: size.width * 0.58, y: size.height * 1.02), radius: size.height * 0.27)
            }
        }
        .accessibilityHidden(true)
    }

    /// 六片花瓣加花心。
    private func magnolia(_ graphics: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        for index in 0..<6 {
            var petal = Path()
            petal.move(to: .zero)
            petal.addCurve(
                to: CGPoint(x: 0, y: -radius),
                control1: CGPoint(x: -radius * 0.52, y: -radius * 0.28), control2: CGPoint(x: -radius * 0.42, y: -radius * 0.86)
            )
            petal.addCurve(
                to: .zero,
                control1: CGPoint(x: radius * 0.42, y: -radius * 0.86), control2: CGPoint(x: radius * 0.52, y: -radius * 0.28)
            )
            let turn = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: Double(index) * .pi / 3 + 0.35)
            graphics.fill(petal.applying(turn), with: .radialGradient(
                Gradient(colors: [Color(red: 0.98, green: 0.86, blue: 0.90).opacity(0.5), .white.opacity(0.28)]),
                center: center, startRadius: 0, endRadius: radius
            ))
        }
        let core = radius * 0.13
        graphics.fill(
            Path(ellipseIn: CGRect(x: center.x - core, y: center.y - core, width: core * 2, height: core * 2)),
            with: .color(Color(red: 0.96, green: 0.85, blue: 0.55).opacity(0.8))
        )
    }
}
