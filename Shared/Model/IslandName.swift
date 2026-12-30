import Foundation

/// 灵动岛收起时课名排成两行。
///
/// 系统不让两边差太多：短的一侧至少有长的一侧四分之三宽。课名排成一行，圆环那侧就会被撑宽，空出一截。
enum IslandName {
    /// 窄岛一行容纳三个 9 点汉字，两侧还要给圆角留白。
    static let narrowTextWidth: CGFloat = 27

    /// 两行用同一个字号，以较长的一行为准。
    static func fontSize(_ lines: [String], limitedWidth: Bool = false) -> CGFloat {
        let widest = lines.map { $0.reduce(0) { $0 + ($1.isASCII ? 1.3 : 2) } }.max() ?? 0
        let width: CGFloat = limitedWidth ? narrowTextWidth : 40
        return min(lines.count > 1 ? 11 : 12, max(8, 2 * width / max(widest, 1)))
    }

    /// `words` 是分词的位置，从第几个字开始是新词。尽量不在词中间断开。
    static func lines(_ name: String, words: Set<Int> = [], limitedWidth: Bool = false) -> String {
        let letters = Array(name), widths = letters.map { $0.isASCII ? 1 : 2 }
        func width(_ range: Range<Int>) -> Int { widths[range].reduce(0, +) }
        func text(_ range: Range<Int>) -> String { String(letters[range]).trimmingCharacters(in: .whitespaces) }
        let perLine = limitedWidth ? 3 : 4
        let count = letters.count, limit = perLine * 2
        guard width(0..<count) > 6 else { return name }
        guard width(0..<count) <= limit * 2 else {
            let first = (1...count).last { width(0..<$0) <= limit } ?? 1
            let second = (first...count).last { width(first..<$0) <= limit - 2 } ?? first
            return text(0..<first) + "\n" + text(first..<second) + "…"
        }
        func isBreakable(_ cut: Int) -> Bool {
            let (before, after) = (letters[cut - 1], letters[cut])
            if before.isASCII, after.isASCII, before.isLetter || before.isNumber, after.isLetter || after.isNumber { return false }
            return !"（(《“".contains(before) && !"）)》”、，：·".contains(after)
        }
        /// 两行里长的那行越短越好，断在词中间要多算一个半字，超过一行能放的尽量不要。
        func cost(_ cut: Int) -> Int {
            let longest = max(width(0..<cut), width(cut..<count))
            let isBetweenWords = words.contains(cut) || "（(《“ ".contains(letters[cut])
            return longest + (isBetweenWords ? 0 : 3) + (longest > limit ? 10 : 0)
        }
        // 一样好时选靠后的，第一行长一点。
        guard let cut = (1..<count).filter(isBreakable).min(by: { (cost($0), -$0) < (cost($1), -$1) }) else { return name }
        return text(0..<cut) + "\n" + text(cut..<count)
    }
}
