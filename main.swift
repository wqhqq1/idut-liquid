import SwiftUI

@main struct LabApp: App {
    var body: some Scene { WindowGroup { Root() } }
}

let variant = UserDefaults.standard.string(forKey: "variant") ?? "A"

struct Root: View {
    var body: some View {
        if variant.hasSuffix("0") {
            Page()
        } else {
            TabView {
                Tab("One", systemImage: "house") { NavigationStack { ScrollView { Page() }.navigationTitle(variant) } }
                Tab("Two", systemImage: "star") { Text("two") }
            }
        }
    }
}

struct Page: View {
    @State private var isOpen = false
    @Namespace private var space

    var body: some View {
        VStack {
            Color.blue.frame(height: 200)
            content
            Color.green.opacity(0.3).frame(height: 500)
        }
        .modifier(OuterSheet(isOn: variant.hasPrefix("H"), isOpen: $isOpen, space: space))
        .task {
            try? await Task.sleep(for: .seconds(2.5))
            isOpen = true
        }
    }

    @ViewBuilder var content: some View {
        switch variant.prefix(1) {
        case "A", "H": GlassEffectContainer(spacing: 10) { row { AnyView(plainButton.contextMenu { Button("x") {} }) }.buttonStyle(.glass) }
        case "B": row { AnyView(plainButton.contextMenu { Button("x") {} }) }.buttonStyle(.glass)
        case "C": GlassEffectContainer(spacing: 10) { row { AnyView(plainButton) }.buttonStyle(.glass) }
        case "D": GlassEffectContainer(spacing: 10) { row { AnyView(labelButton) }.buttonStyle(.glass) }
        case "E": GlassEffectContainer(spacing: 10) { row { AnyView(handGlass) } }
        case "F": plainButton.buttonStyle(.glass)
        case "G": GlassEffectContainer(spacing: 10) { row { AnyView(innerStyle) } }
        case "I": plainButton.buttonStyle(.borderedProminent)
        case "J": VStack { innerStyle }
        default: Text("?")
        }
    }

    func row(@ViewBuilder _ item: @escaping () -> AnyView) -> some View {
        ScrollView(.horizontal) {
            HStack {
                Button("Other") {}
                item()
                Button("More") {}
            }
            .controlSize(.large)
        }
        .scrollClipDisabled()
    }

    var plainButton: some View {
        Button("Recharge", systemImage: "plus") { isOpen = true }
            .matchedTransitionSource(id: "a", in: space)
            .modifier(InnerSheet(isOn: !variant.hasPrefix("H"), isOpen: $isOpen, space: space))
    }
    var innerStyle: some View {
        Button("Recharge", systemImage: "plus") { isOpen = true }
            .buttonStyle(.glass)
            .matchedTransitionSource(id: "a", in: space)
            .modifier(InnerSheet(isOn: true, isOpen: $isOpen, space: space))
    }
    var labelButton: some View {
        Button { isOpen = true } label: { Label("Recharge", systemImage: "plus").matchedTransitionSource(id: "a", in: space) }
            .modifier(InnerSheet(isOn: true, isOpen: $isOpen, space: space))
    }
    var handGlass: some View {
        Button { isOpen = true } label: { Label("Recharge", systemImage: "plus").padding().glassEffect(.regular.interactive(), in: .capsule) }
            .buttonStyle(.plain)
            .matchedTransitionSource(id: "a", in: space)
            .modifier(InnerSheet(isOn: true, isOpen: $isOpen, space: space))
    }
}

struct SheetBody: View {
    var space: Namespace.ID
    var body: some View {
        NavigationStack { Text("Sheet \(variant)").navigationTitle("Sheet").navigationBarTitleDisplayMode(.inline) }
            .presentationDetents([.medium, .large])
            .navigationTransition(.zoom(sourceID: "a", in: space))
    }
}
struct InnerSheet: ViewModifier {
    var isOn: Bool; @Binding var isOpen: Bool; var space: Namespace.ID
    func body(content: Content) -> some View { if isOn { content.sheet(isPresented: $isOpen) { SheetBody(space: space) } } else { content } }
}
struct OuterSheet: ViewModifier {
    var isOn: Bool; @Binding var isOpen: Bool; var space: Namespace.ID
    func body(content: Content) -> some View { if isOn { content.sheet(isPresented: $isOpen) { SheetBody(space: space) } } else { content } }
}
