import SwiftUI

/// Settings, as in AmritBani: theme and text size, then About and Help. Voices and downloads join in steps
/// 6 and 7.
struct SettingsView: View {
    let themeManager: ThemeManager
    @Bindable var settings: AppSettings

    var theme: AppTheme { themeManager.currentTheme }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ThemePickerView(themeManager: themeManager)
                divider
                FontSizeView(settings: settings, theme: theme)
                divider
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
