import SwiftUI

struct HelpItem {
    let icon: String
    let title: String
    let description: String
}

/// How each part of the app works, in AmritBani's layout. Entries are added as each build step lands. The
/// text is a draft for Nikhil's OK (docs/app-text-for-review.md, H1 to H3).
struct HelpView: View {
    let theme: AppTheme

    private let items: [HelpItem] = [
        HelpItem(
            icon: "house",
            title: String(localized: "Going home"),
            description: String(localized: "Tap the house at the top left of any screen.")
        ),
        HelpItem(
            icon: "paintpalette",
            title: String(localized: "Themes and text size"),
            description: String(localized: "There are four themes. They are Sattva (light), Parchment (warm), Dusk (dark) and Lotus (saffron). Set the text size in Settings. ShirdiVani also follows your phone's text size.")
        ),
        HelpItem(
            icon: "envelope",
            title: String(localized: "Questions"),
            description: String(localized: "Write to support@shirdivani.app.")
        )
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("How ShirdiVani works")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(theme.primaryTextColor)
                    .padding(.bottom, 4)

                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.icon)
                            .font(.title3)
                            .foregroundStyle(theme.accentColor)
                            .frame(width: 32, alignment: .center)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.headline)
                                .foregroundStyle(theme.primaryTextColor)
                            Text(item.description)
                                .font(.subheadline)
                                .foregroundStyle(theme.secondaryTextColor)
                                .lineSpacing(3)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding()
        }
        .background(theme.backgroundColor)
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}
