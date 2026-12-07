import SwiftUI

/// Label colors for the system button styles, so they read in every theme. A disabled button keeps the system's
/// gray: the color applies only while it's enabled. AmritBani's (its #714 audit and review), copied for family voices'
/// buttons (#694).
struct ButtonLabel: ViewModifier {
    let color: Color
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if isEnabled {
            content.foregroundStyle(color)
        } else {
            content
        }
    }
}

extension View {
    /// For `.borderedProminent` tinted with the accent: black or white, whichever reads on the accent.
    func filledLabel(_ theme: AppTheme) -> some View {
        modifier(ButtonLabel(color: theme.onAccentColor))
    }

    /// For `.bordered`: the primary text color. The accent on the button's light tint of itself falls under
    /// 4.5:1 in Sattva, Parchment and Lotus.
    func borderedLabel(_ theme: AppTheme) -> some View {
        modifier(ButtonLabel(color: theme.primaryTextColor))
    }
}
