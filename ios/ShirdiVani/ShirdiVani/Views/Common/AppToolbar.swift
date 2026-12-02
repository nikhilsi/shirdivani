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
/// one tap (not on Home itself), and at the top right a heart for Favorites, filled once there are some (step 9),
/// and the gear for Settings.
struct AppToolbar: ViewModifier {
    var home = true
    var heart = true
    var gear = true
    @Environment(\.goHome) private var goHome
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
                        if heart {
                            NavigationLink(value: Route.favorites) {
                                Image(systemName: settings?.favoriteUnits.isEmpty == false ? "heart.fill" : "heart")
                            }
                            .accessibilityLabel("Favorites")
                        }
                        if gear {
                            NavigationLink(value: Route.settings) { Image(systemName: "gearshape") }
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
