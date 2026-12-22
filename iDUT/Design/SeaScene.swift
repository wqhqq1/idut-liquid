import SwiftUI

/// 首页顶部的海：天色随时间变化，远处是跨海大桥的剪影。
/// 全部由代码画出，液态玻璃按钮就浮在它上面。
struct SeaScene: View {
    var phase: DayPhase
    /// 海平线的位置，0 是顶端，1 是底端。
    var horizon: CGFloat = 0.62
    /// 太阳或月亮的横向位置。清晨的太阳固定从左边升起。
    var sunX: CGFloat = 0.76

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion || scenePhase != .active)) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { graphics, size in
                drawSky(&graphics, size)
                drawBridge(&graphics, size)
                drawSea(&graphics, size, time: time)
            }
        }
        .accessibilityHidden(true)
    }

    private func drawSky(_ graphics: inout GraphicsContext, _ size: CGSize) {
        let bottom = size.height * (horizon + 0.06)
        graphics.fill(
            Path(CGRect(x: 0, y: 0, width: size.width, height: bottom)),
            with: .linearGradient(Gradient(colors: phase.sky), startPoint: .zero, endPoint: CGPoint(x: 0, y: bottom))
        )
        if phase == .night {
            for index in 0..<46 {
                let x = noise(index, 12.98) * size.width
                let y = noise(index, 78.23) * size.height * horizon * 0.8
                let radius = 0.5 + noise(index, 37.7) * 0.9
                graphics.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)),
                    with: .color(.white.opacity(0.25 + noise(index, 5.1) * 0.5))
                )
            }
        }
        let altitude: CGFloat = switch phase {
        case .dawn: 0.92
        case .day: 0.34
        case .dusk: 0.95
        case .night: 0.34
        }
        let center = CGPoint(x: size.width * (phase == .dawn ? 0.3 : sunX), y: size.height * horizon * altitude)
        let radius: CGFloat = phase == .night ? 15 : 21
        let glow = radius * 6
        graphics.fill(
            Path(ellipseIn: CGRect(x: center.x - glow, y: center.y - glow, width: glow * 2, height: glow * 2)),
            with: .radialGradient(
                Gradient(colors: [phase.light.opacity(0.55), phase.light.opacity(0)]),
                center: center, startRadius: radius * 0.6, endRadius: glow
            )
        )
        graphics.fill(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
            with: .color(phase.light)
        )
    }

    private func drawBridge(_ graphics: inout GraphicsContext, _ size: CGSize) {
        let deck = size.height * (horizon - 0.035)
        let height = min(size.height * 0.17, 62)
        let left = size.width * 0.28, right = size.width * 0.72
        let top = deck - height, sag = deck - height * 0.12
        let shade = GraphicsContext.Shading.color(.white.opacity(phase == .night ? 0.3 : 0.5))

        var lines = Path()
        lines.move(to: CGPoint(x: 0, y: deck))
        lines.addLine(to: CGPoint(x: size.width, y: deck))
        for x in [left, right] {
            lines.move(to: CGPoint(x: x, y: top))
            lines.addLine(to: CGPoint(x: x, y: size.height * (horizon + 0.02)))
        }
        graphics.stroke(lines, with: shade, lineWidth: 2)

        // 主缆是抛物线，吊杆沿着它等距垂下。
        func cable(_ x: CGFloat) -> CGFloat {
            if x < left { return top + (deck - top) * pow((left - x) / left, 1.35) }
            if x > right { return top + (deck - top) * pow((x - right) / (size.width - right), 1.35) }
            let t = (x - left) / (right - left) * 2 - 1
            return sag - (sag - top) * t * t
        }
        var cables = Path(), hangers = Path()
        cables.move(to: CGPoint(x: 0, y: cable(0)))
        for x in stride(from: CGFloat(4), through: size.width, by: 4) { cables.addLine(to: CGPoint(x: x, y: cable(x))) }
        let gap = max(10, (right - left) / 16)
        for x in stride(from: left.truncatingRemainder(dividingBy: gap), through: size.width, by: gap) {
            hangers.move(to: CGPoint(x: x, y: cable(x)))
            hangers.addLine(to: CGPoint(x: x, y: deck))
        }
        graphics.stroke(cables, with: shade, lineWidth: 1.4)
        graphics.stroke(hangers, with: .color(.white.opacity(phase == .night ? 0.12 : 0.22)), lineWidth: 0.7)
    }

    private func drawSea(_ graphics: inout GraphicsContext, _ size: CGSize, time: Double) {
        let start = size.height * horizon
        let colors = phase.sea
        for (index, color) in colors.enumerated() {
            let depth = CGFloat(index) / CGFloat(colors.count - 1)
            let base = start + (size.height - start) * pow(depth, 1.25) * 0.66
            let amplitude = 2 + depth * 6
            let length = 90 + Double(depth) * 170
            let drift = time * (6 + Double(depth) * 13) * (index % 2 == 0 ? 1 : -1)
            var wave = Path()
            wave.move(to: CGPoint(x: 0, y: size.height))
            for x in stride(from: CGFloat(0), through: size.width + 6, by: 6) {
                let angle = (Double(x) + drift) / length * 2 * .pi
                let lift = sin(angle) + 0.45 * sin(angle * 1.7 + Double(index) * 1.3)
                wave.addLine(to: CGPoint(x: x, y: base + amplitude * CGFloat(lift)))
            }
            wave.addLine(to: CGPoint(x: size.width + 6, y: size.height))
            wave.closeSubpath()
            graphics.fill(wave, with: .linearGradient(
                Gradient(colors: [color, index + 1 < colors.count ? colors[index + 1] : color]),
                startPoint: CGPoint(x: 0, y: base - amplitude), endPoint: CGPoint(x: 0, y: size.height)
            ))
        }
    }

    /// 固定的伪随机数，星星每帧都在同一个位置。
    private func noise(_ index: Int, _ seed: Double) -> CGFloat {
        let value = sin(Double(index + 1) * seed) * 43758.5453
        return CGFloat(value - value.rounded(.down))
    }
}
