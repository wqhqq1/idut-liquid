import SwiftUI

/// 应用自带的英文键盘，直接改写绑定的文字，不经过系统输入法。
struct KeyPad: View {
    @Binding var text: String
    var doneTitle: String
    var done: () -> Void

    @State private var page = KeyLayout.Page.lower

    var body: some View {
        let rows = KeyLayout.rows(page)
        VStack(spacing: 8) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(spacing: 6) {
                    if index == rows.count - 1 { shiftKey }
                    ForEach(rows[index], id: \.self) { character in
                        key(character) { press(character) }
                    }
                    if index == rows.count - 1 { deleteKey }
                }
            }
            HStack(spacing: 6) {
                key(page == .symbols ? "ABC" : "#+=", label: page == .symbols ? "字母" : "符号", isPlain: false) {
                    page = page == .symbols ? .lower : .symbols
                }
                .frame(maxWidth: 96)
                key("空格", isPlain: false) { press(" ") }
                Button(action: done) {
                    Text(doneTitle).font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.glassProminent)
                .frame(maxWidth: 120)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var shiftKey: some View {
        key(page == .upper ? "⇪" : "⇧", label: "大写", isPlain: false) { page = page == .upper ? .lower : .upper }
            .opacity(page == .symbols ? 0 : 1)
            .disabled(page == .symbols)
    }

    private var deleteKey: some View {
        key("⌫", label: "删除", isPlain: false) { if !text.isEmpty { text.removeLast() } }
    }

    private func press(_ character: String) {
        text += character
        if page == .upper { page = .lower }
    }

    private func key(_ title: String, label: String? = nil, isPlain: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(isPlain ? .title3 : .body)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(isPlain ? Palette.card : Palette.key, in: .rect(cornerRadius: 9, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(KeyPress())
        .accessibilityLabel(label ?? title)
    }
}

private struct KeyPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.45 : 1)
    }
}
