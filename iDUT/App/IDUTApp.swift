import SwiftUI

@main
struct IDUTApp: App {
    @State private var model = AppModel()
    @AppStorage(Preference.appearance) private var appearance = Appearance.system

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Palette.accent)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
