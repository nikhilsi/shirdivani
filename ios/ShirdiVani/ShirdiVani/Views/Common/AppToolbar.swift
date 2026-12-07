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

extension View {
    /// A screen's title in the top bar, on one line or two smaller ones instead of being cut off with "...". Between
    /// the back, home, heart and gear buttons an iPhone has about 125 points, and "Chapters XLIII & XLIV" read
    /// "Chapters XLIII & X..." at every text size (the sweep, Dec 5, #719). From AmritBani's AppToolbar (#714). The
    /// navigation title stays set, for VoiceOver, the back button and its menu. The text stops growing at the largest
    /// standard size, as the system's own does.
    func screenTitle(_ key: LocalizedStringKey, theme: AppTheme) -> some View {
        navigationTitle(key)
            .navigationBarTitleDisplayMode(.inline)
            .modifier(ScreenTitleBar(text: Text(key), theme: theme))
    }

    /// A title already in words (a chapter's line), shown as it is. Disfavored, as SwiftUI's own is, so a plain
    /// "Settings" in code takes the localized version above.
    @_disfavoredOverload
    func screenTitle<S: StringProtocol>(_ title: S, theme: AppTheme) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .modifier(ScreenTitleBar(text: Text(title), theme: theme))
    }
}

/// Draws the title in the bar's middle. The system's title stays underneath, not drawn, for VoiceOver and the back
/// button (which reads the screen's name), so this one is hidden from VoiceOver: with both read, AmritBani's said the
/// title twice (its second sweep review, Dec 5). iOS 18's toolbar(removing: .title) took this one out of the bar too,
/// so it isn't used.
private struct ScreenTitleBar: ViewModifier {
    let text: Text
    let theme: AppTheme

    func body(content: Content) -> some View {
        content.toolbar { ToolbarItem(placement: .principal) { ScreenTitle(text: text, theme: theme) } }
    }
}

private struct ScreenTitle: View {
    let text: Text
    let theme: AppTheme

    var body: some View {
        // One line at the bar's usual size when it fits; else two smaller lines, which the bar's height holds (from
        // AmritBani's 80384e9 and its review). One line shrunk to 60% cut the long chapter lines off ("Chapters XLIII
        // &...") at XXL and up on a 375-point iPhone (Dec 6, on an iPhone SE Simulator). The two lines stay at the
        // standard size: grown with the text, AmritBani's long names were still cut off there. lineLimit(2) alone did
        // nothing, as the bar gives the title one line's height.
        ViewThatFits(in: .horizontal) {
            text
                .font(.headline)
                .lineLimit(1)
            text
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .dynamicTypeSize(...DynamicTypeSize.large)
        }
            .foregroundStyle(theme.primaryTextColor)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
    }
}
