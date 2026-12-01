import SwiftUI

/// Going home from anywhere: ContentView sets it.
private struct GoHomeKey: EnvironmentKey { static let defaultValue: () -> Void = {} }

extension EnvironmentValues {
    var goHome: () -> Void {
        get { self[GoHomeKey.self] }
        set { self[GoHomeKey.self] = newValue }
    }
}

/// The same toolbar on every screen, as in AmritBani and GitaVani: at the top left a house that goes home in
/// one tap (not on Home itself), and at the top right the gear for Settings. AmritBani's heart for Favorites
/// comes back with favorites in step 9.
struct AppToolbar: ViewModifier {
    var home = true
    var gear = true
    @Environment(\.goHome) private var goHome

    func body(content: Content) -> some View {
        content.toolbar {
            if home {
                ToolbarItem(placement: .topBarLeading) {
                    Button { goHome() } label: { Image(systemName: "house") }
                        .accessibilityLabel("Home")
                }
            }
            if gear {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.settings) { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
        }
    }
}

extension View {
    func appToolbar(home: Bool = true, gear: Bool = true) -> some View {
        modifier(AppToolbar(home: home, gear: gear))
    }
}
