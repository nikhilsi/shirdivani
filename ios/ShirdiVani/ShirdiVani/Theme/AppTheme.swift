import SwiftUI

/// GitaVani's four themes by way of AmritBani, plus a highlight and a margin bar for the sentence being read (spec 3.2).
/// The page and text colors are AmritBani's. The highlights are stronger than AmritBani's: a lit sentence inside a long
/// paragraph is marked by its tint and its underline, not by the margin bar (reader review finding 2). Checked by
/// scripts/check_theme_contrast.py: text at least 4.5:1 on the page and on cards and 7:1 on the highlight, the
/// highlight at least 1.4:1 against the page, the bar and underline at least 3:1 against the highlight and the page.
/// On the marked tint (T20), text is at least 4.5:1 and the accent's underline 3:1. The tint is at least 1.2:1 against
/// the page and 1.15:1 against the highlight. It's also 10 or more from each in CIE Lab distance.
/// The accent colors text and icons too, so it passes 4.5:1 on the page and on cards. Apple's accessibility audit
/// found it below that in Sattva, Parchment and Lotus, and Parchment's secondary text at 4.48:1 on cards (#719,
/// Dec 5). The new accents and Parchment's secondary are AmritBani's of the same day (#714), so the apps stay alike.
struct AppTheme {
    let name: String
    let displayName: String
    let backgroundColor: Color
    let primaryTextColor: Color
    let secondaryTextColor: Color
    let accentColor: Color
    let cardBackgroundColor: Color
    /// Behind the sentence being read.
    let highlightColor: Color
    /// The bar in the margin of the block being read and the underline under the sentence being read, so the
    /// highlight never relies on the tint alone.
    let highlightBarColor: Color
    /// Behind the unit a search result or a favorite opens at, the marked one (spec 3.1, 3.7). Phone test T20: its
    /// underline alone was hard to find in a long paragraph. It's the accent at 16% over the page, rounded. That's
    /// softer than the highlight. In Dusk it's another hue too: a warm brown, not violet. Its underline is the accent.
    let markedColor: Color
}

extension AppTheme {
    static let sattva = AppTheme(
        name: "sattva",
        displayName: String(localized: "Sattva"),
        backgroundColor: Color(red: 1.0, green: 1.0, blue: 1.0),
        primaryTextColor: Color(red: 0.102, green: 0.102, blue: 0.102),
        secondaryTextColor: Color(red: 0.4, green: 0.4, blue: 0.4),
        accentColor: Color(red: 0.0, green: 0.484, blue: 0.484),
        cardBackgroundColor: Color(red: 0.96, green: 0.96, blue: 0.96),
        highlightColor: Color(red: 0.675, green: 0.877, blue: 0.87),
        highlightBarColor: Color(red: 0.0, green: 0.502, blue: 0.502),
        markedColor: Color(red: 0.84, green: 0.917, blue: 0.917)
    )

    static let parchment = AppTheme(
        name: "parchment",
        displayName: String(localized: "Parchment"),
        backgroundColor: Color(red: 0.961, green: 0.941, blue: 0.91),
        primaryTextColor: Color(red: 0.243, green: 0.173, blue: 0.11),
        secondaryTextColor: Color(red: 0.468, green: 0.388, blue: 0.316),
        accentColor: Color(red: 0.572, green: 0.356, blue: 0.068),
        cardBackgroundColor: Color(red: 0.929, green: 0.906, blue: 0.867),
        highlightColor: Color(red: 0.943, green: 0.762, blue: 0.476),
        highlightBarColor: Color(red: 0.62, green: 0.37, blue: 0.05),
        markedColor: Color(red: 0.899, green: 0.847, blue: 0.775)
    )

    static let dusk = AppTheme(
        name: "dusk",
        displayName: String(localized: "Dusk"),
        backgroundColor: Color(red: 0.11, green: 0.11, blue: 0.18),
        primaryTextColor: Color(red: 0.91, green: 0.894, blue: 0.863),
        secondaryTextColor: Color(red: 0.659, green: 0.596, blue: 0.502),
        accentColor: Color(red: 0.831, green: 0.659, blue: 0.263),
        cardBackgroundColor: Color(red: 0.157, green: 0.157, blue: 0.231),
        highlightColor: Color(red: 0.29, green: 0.243, blue: 0.435),
        highlightBarColor: Color(red: 0.831, green: 0.659, blue: 0.263),
        markedColor: Color(red: 0.225, green: 0.198, blue: 0.193)
    )

    static let lotus = AppTheme(
        name: "lotus",
        displayName: String(localized: "Lotus"),
        backgroundColor: Color(red: 1.0, green: 0.961, blue: 0.902),
        primaryTextColor: Color(red: 0.29, green: 0.11, blue: 0.11),
        secondaryTextColor: Color(red: 0.47, green: 0.37, blue: 0.27),
        accentColor: Color(red: 0.722, green: 0.277, blue: 0.0),
        cardBackgroundColor: Color(red: 0.976, green: 0.929, blue: 0.863),
        highlightColor: Color(red: 0.989, green: 0.766, blue: 0.577),
        highlightBarColor: Color(red: 0.74, green: 0.27, blue: 0.0),
        markedColor: Color(red: 0.956, green: 0.852, blue: 0.758)
    )

    static let all: [AppTheme] = [.sattva, .parchment, .dusk, .lotus]

    static func named(_ name: String) -> AppTheme {
        all.first { $0.name == name } ?? .parchment
    }
}

extension AppTheme {
    /// Text drawn on the accent color: black or white, whichever has more contrast with it (AmritBani breaker
    /// finding 9). Since the accents were deepened on Dec 5 (#719) it's white in Sattva, Parchment and Lotus, black
    /// in Dusk.
    var onAccentColor: Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(accentColor).getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        return luminance > 0.179 ? .black : .white
    }
}
