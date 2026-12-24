import SwiftUI
import UIKit

enum Palette {
    /// 海蓝，全应用唯一的强调色。
    static let accent = dynamic(light: UIColor(red: 0.043, green: 0.373, blue: 0.745, alpha: 1),
                                dark: UIColor(red: 0.353, green: 0.663, blue: 1, alpha: 1))
    /// 白字按钮的底色。深色模式下强调色太亮，白字会看不清，所以单独压暗。
    static let action = dynamic(light: UIColor(red: 0.043, green: 0.373, blue: 0.745, alpha: 1),
                                dark: UIColor(red: 0.075, green: 0.42, blue: 0.84, alpha: 1))
    static let page = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let warning = dynamic(light: UIColor(red: 0.70, green: 0.33, blue: 0, alpha: 1),
                                 dark: UIColor(red: 1, green: 0.66, blue: 0.25, alpha: 1))

    static let positive = dynamic(light: UIColor(red: 0, green: 0.44, blue: 0.31, alpha: 1),
                                  dark: UIColor(red: 0.38, green: 0.86, blue: 0.62, alpha: 1))

    /// 画着玉兰的深色卡面上，余额不足时的字色。
    static let warningOnArt = Color(red: 1, green: 0.80, blue: 0.42)
    /// 电费用的绿色。
    static let power = dynamic(light: UIColor(red: 0.16, green: 0.50, blue: 0.22, alpha: 1), dark: UIColor(red: 0.45, green: 0.83, blue: 0.46, alpha: 1))

    struct Tint: Hashable {
        var hue: Double

        /// 底色的浓淡和明暗。
        static let lightFill = (saturation: 0.17, brightness: 0.98), darkFill = (saturation: 0.55, brightness: 0.34)

        /// 底色和字色在浅色、深色下的对比度都在 5.5 以上。
        var fill: Color {
            dynamic(light: UIColor(hue: hue, saturation: Self.lightFill.saturation, brightness: Self.lightFill.brightness, alpha: 1),
                    dark: UIColor(hue: hue, saturation: Self.darkFill.saturation, brightness: Self.darkFill.brightness, alpha: 1))
        }
        var text: Color {
            dynamic(light: UIColor(hue: hue, saturation: 0.85, brightness: 0.42, alpha: 1),
                    dark: UIColor(hue: hue, saturation: 0.20, brightness: 0.98, alpha: 1))
        }
        var solid: Color {
            dynamic(light: UIColor(hue: hue, saturation: 0.72, brightness: 0.78, alpha: 1),
                    dark: UIColor(hue: hue, saturation: 0.55, brightness: 0.92, alpha: 1))
        }
    }

    private static let hues: [Double] = [212, 28, 160, 340, 265, 48, 190, 125, 305, 8].map { $0 / 360 }

    static func tint(_ index: Int) -> Tint { Tint(hue: hues[index % hues.count]) }

    static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

extension Timetable {
    /// 同一门课在整个学期里用同一种颜色，不同的课尽量错开。
    func tint(for name: String) -> Palette.Tint {
        // 自己加的排在后面，加一门课不会让别的课都换颜色。
        let school = Set(meetings.filter { $0.ownID == nil }.map(\.name))
        let names = school.sorted() + Set(meetings.map(\.name)).subtracting(school).sorted()
        return Palette.tint(names.firstIndex(of: name) ?? 0)
    }
}

/// 一天里的四段光线，决定首页海面的颜色。
enum DayPhase: CaseIterable {
    case dawn, day, dusk, night

    init(_ date: Date) {
        switch SchoolCalendar.calendar.component(.hour, from: date) {
        case 5..<8: self = .dawn
        case 8..<16: self = .day
        case 16..<19: self = .dusk
        default: self = .night
        }
    }

    static func greeting(_ date: Date) -> String {
        switch SchoolCalendar.calendar.component(.hour, from: date) {
        case 5..<9: "早上好"
        case 9..<12: "上午好"
        case 12..<14: "中午好"
        case 14..<18: "下午好"
        case 18..<23: "晚上好"
        default: "夜深了"
        }
    }

    var sky: [Color] {
        switch self {
        case .dawn: [rgb(0x2F4A86), rgb(0x8C7FB0), rgb(0xF3B49A)]
        case .day: [rgb(0x125AA8), rgb(0x3E8FD6), rgb(0xA9DCF2)]
        case .dusk: [rgb(0x342B66), rgb(0x9A4F7C), rgb(0xF29A6B)]
        case .night: [rgb(0x0A1733), rgb(0x14294F), rgb(0x2B4A78)]
        }
    }

    /// 由远到近的海浪颜色。
    var sea: [Color] {
        switch self {
        case .dawn: [rgb(0x9A8FBE), rgb(0x6D7DB6), rgb(0x44619F), rgb(0x2C4781)]
        case .day: [rgb(0x6DBBE6), rgb(0x3D97D3), rgb(0x1F76BC), rgb(0x12599B)]
        case .dusk: [rgb(0xB0668A), rgb(0x7B4A83), rgb(0x523A78), rgb(0x352C62)]
        case .night: [rgb(0x25406D), rgb(0x1B3159), rgb(0x132446), rgb(0x0C1935)]
        }
    }

    var light: Color {
        switch self {
        case .dawn: rgb(0xFFE3C7)
        case .day: rgb(0xFFF6D8)
        case .dusk: rgb(0xFFD0A0)
        case .night: rgb(0xEAF0FF)
        }
    }

    private func rgb(_ hex: UInt32) -> Color {
        Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
