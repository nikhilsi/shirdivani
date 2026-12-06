import SwiftUI

/// Going home from anywhere, and opening a screen: ContentView sets both.
private struct GoHomeKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
private struct NavigateKey: EnvironmentKey { static let defaultValue: (Route) -> Void = { _ in } }

extension EnvironmentValues {
    var goHome: () -> Void {
        get { self[GoHomeKey.self] }
        set { self[GoHomeKey.self] = newValue }
    }
    /// Opens a screen after putting the keyboard away (ContentView.navigate; search review finding 1).
    var navigateTo: (Route) -> Void {
        get { self[NavigateKey.self] }
        set { self[NavigateKey.self] = newValue }
    }
}

/// The same toolbar on every screen, as in AmritBani and GitaVani: at the top left a house that goes home in
/// one tap (not on Home itself), and at the top right a heart for Favorites, filled once there are some (step 9),
/// and the gear for Settings.
struct AppToolbar: ViewModifier {
    var home = true
    var heart = true
    var gear = true
    @Environment(\.goHome) private var goHome
    @Environment(\.navigateTo) private var navigateTo
    @Environment(AppSettings.self) private var settings: AppSettings?

    func body(content: Content) -> some View {
        content.toolbar {
            if home {
                ToolbarItem(placement: .topBarLeading) {
                    Button { goHome() } label: { Image(systemName: "house") }
                        .accessibilityLabel("Home")
                }
            }
            if heart || gear {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 16) {
                        // Buttons, not links: on Home the keyboard has to go before the push (search review finding 1).
                        if heart {
                            Button { navigateTo(.favorites) } label: {
                                Image(systemName: settings?.favoriteUnits.isEmpty == false ? "heart.fill" : "heart")
                            }
                            .accessibilityLabel("Favorites")
                        }
                        if gear {
                            Button { navigateTo(.settings) } label: { Image(systemName: "gearshape") }
                                .accessibilityLabel("Settings")
                        }
                    }
                }
            }
        }
    }
}

extension View {
    func appToolbar(home: Bool = true, heart: Bool = true, gear: Bool = true) -> some View {
        modifier(AppToolbar(home: home, heart: heart, gear: gear))
    }
}
