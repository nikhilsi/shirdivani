import SwiftUI

/// Settings, as in AmritBani: theme and text size, the voice and downloads, then About and Help.
struct SettingsView: View {
    let themeManager: ThemeManager
    @Bindable var settings: AppSettings
    let playback: PlaybackService

    var theme: AppTheme { themeManager.currentTheme }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ThemePickerView(themeManager: themeManager)
                divider
                FontSizeView(settings: settings, theme: theme)
                divider
                // #716: Nikhil approved this row's words on Dec 5, 2026.
                toggleRow(String(localized: "Highlight each word"), detail: String(localized: "While a chapter plays"),
                          isOn: $settings.highlightWords)
                    .accessibilityIdentifier("settings.highlightWords")     // for the UI tests (#719)
                divider
                if let voice = playback.chosenVoice {
                    navRow(String(localized: "Voice"), detail: voice.name, route: .voices)
                    navRow(String(localized: "Downloads"), detail: String(localized: "Keep a voice's whole book on this \(UIDevice.current.model)"), route: .downloads)
                    divider
                }
                navRow(String(localized: "About ShirdiVani"), detail: String(localized: "Credits, sources and privacy"), route: .about)
                navRow(String(localized: "Help"), detail: String(localized: "How each part of the app works"), route: .help)
            }
            .padding()
        }
        .background(theme.backgroundColor)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var divider: some View {
        Divider().background(theme.secondaryTextColor.opacity(0.3))
    }

    /// A switch row in the same layout as the other rows, as AmritBani's Settings has them.
    private func toggleRow(_ title: String, detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(.headline)
                    .foregroundStyle(theme.primaryTextColor)
                Text(verbatim: detail)
                    .font(.caption)
                    .foregroundStyle(theme.secondaryTextColor)
            }
        }
        .tint(theme.accentColor)
    }

    private func navRow(_ title: String, detail: String, route: Route) -> some View {
        NavigationLink(value: route) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: title)
                        .font(.headline)
                        .foregroundStyle(theme.primaryTextColor)
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryTextColor)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryTextColor)
            }
        }
        .buttonStyle(.plain)
    }
}
