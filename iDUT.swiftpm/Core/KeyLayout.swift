import Foundation

/// 应用自带键盘的按键排布。Swift Playground 里运行的应用叫不出系统键盘，登录时用它代替。
enum KeyLayout {
    enum Page { case lower, upper, symbols }

    static func rows(_ page: Page) -> [[String]] {
        let texts = switch page {
        case .lower: ["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm"]
        case .upper: ["1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
        case .symbols: ["!@#$%^&*()", "-_=+[]{}\\|", ";:'\",.<>/?", "`~"]
        }
        return texts.map { $0.map(String.init) }
    }
}
