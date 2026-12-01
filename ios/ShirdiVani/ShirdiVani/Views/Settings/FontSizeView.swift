import SwiftUI

/// AmritBani's text size slider, previewed with the book's closing line.
struct FontSizeView: View {
    @Bindable var settings: AppSettings
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Font size")
                .font(.headline)
                .foregroundStyle(theme.primaryTextColor)

            HStack {
                Text(verbatim: "A")
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(theme.secondaryTextColor)
                Slider(value: $settings.fontSize, in: AppSettings.fontSizeRange, step: 1)
                    .tint(theme.accentColor)
                    .accessibilityLabel("Font size")
                    .accessibilityValue(String(localized: "\(Int(settings.fontSize)) points"))
                Text(verbatim: "A")
                    .font(.system(size: 30, design: .serif))
                    .foregroundStyle(theme.secondaryTextColor)
            }

            Text(verbatim: "Bow to Shri Sai. Peace be to all.")
                .font(.system(size: settings.scaledFontSize, design: .serif))
                .foregroundStyle(theme.primaryTextColor)
            Text(String(localized: "Preview at \(Int(settings.fontSize)) points"))
                .font(.caption)
                .foregroundStyle(theme.secondaryTextColor)
        }
    }
}
