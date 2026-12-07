import SwiftUI

struct HelpItem {
    let icon: String
    let title: String
    let description: String
}

/// How each part of the app works, in AmritBani's layout and order: the reading first, then the rest. The text is
/// a draft for Nikhil's OK (docs/app-text-for-review.md, H1 to H11). H4's Follow wording (#717) was approved by Nikhil on Dec 5.
/// H13, Search (#718), was approved by Nikhil on Dec 5. H14, Family voices (#694), was approved by Nikhil on Dec 6.
struct HelpView: View {
    let theme: AppTheme
    /// The phone can time a family recording (FamilyVoiceStore.isOffered): Help says how to add one. Elsewhere Add a
    /// family voice doesn't show, so neither does its entry.
    var showsFamilyVoices = false

    private var items: [HelpItem] {
        showsFamilyVoices ? Self.all : Self.all.filter { $0.title != Self.familyVoices.title }
    }

    // #694: Nikhil approved this entry on Dec 6, 2026. Right after Following along, before Highlight each word and
    // Voices, where AmritBani's Help has its Family voices entry.
    private static let familyVoices = HelpItem(
        icon: "person.wave.2",
        title: String(localized: "Family voices"),
        description: String(localized: "In a chapter, tap the voice name and choose Add a family voice. Record someone in your family, or choose a recording you have. ShirdiVani highlights each sentence as they read.")
    )

    private static let all: [HelpItem] = [
        HelpItem(
            icon: "play.circle",
            title: String(localized: "Following along"),
            description: String(localized: "Open a chapter and tap Play. The sentence being read is highlighted. The page moves with it. Tap any sentence to play from there. Turn off Follow to read on your own. The highlight stops and the page stays still.")
        ),
        familyVoices,
        // #716: Nikhil approved this entry on Dec 5, 2026.
        HelpItem(
            icon: "text.word.spacing",
            title: String(localized: "Highlight each word"),
            description: String(localized: "While a chapter plays, the word being read is highlighted inside its sentence. You can turn this off in Settings.")
        ),
        HelpItem(
            icon: "person.2",
            title: String(localized: "Voices"),
            description: String(localized: "Tap Voice under the player to choose a reader. If a reader's recording of a chapter is incomplete, that chapter plays in the Sai Anand Foundation's reading, or in Avani Pandya's. The voice list shows which chapters.")
        ),
        HelpItem(
            icon: "speedometer",
            title: String(localized: "Speed"),
            description: String(localized: "Tap 1x in the player. Choose any speed from 0.25x to 2x. The voice keeps its pitch.")
        ),
        HelpItem(
            icon: "calendar",
            title: String(localized: "Parayan"),
            description: String(localized: "Pick a schedule and a start day. Today's chapters show on the home screen. A day counts as read when its last chapter plays to the end from the parayan screen, or when you tap Mark read. Mark unread under the latest day takes it back.")
        ),
        HelpItem(
            icon: "shuffle",
            title: String(localized: "Random passage"),
            description: String(localized: "Tap Random passage on the home screen. It opens the book at a random paragraph and reads it. Your Continue place doesn't move.")
        ),
        // #718: Nikhil approved this entry on Dec 5, 2026. Just before Favorites, where AmritBani's Help has its Search.
        HelpItem(
            icon: "magnifyingglass",
            title: String(localized: "Search"),
            description: String(localized: "Tap the search bar on the home screen. Type words from the book, like Shama snake. A result opens the book at its sentence. Search works without the internet.")
        ),
        HelpItem(
            icon: "heart",
            title: String(localized: "Favorites and sharing"),
            description: String(localized: "Touch and hold a paragraph. Choose a sentence to keep in Favorites or to share as a picture. The heart at the top right opens your Favorites. To remove one, swipe it left there, or choose it again under Favorites.")
        ),
        HelpItem(
            icon: "arrow.down.circle",
            title: String(localized: "Without the internet"),
            description: String(localized: "A chapter is kept on your phone after it first plays. It then plays without the internet. Downloads in Settings keeps a voice's whole book.")
        ),
        HelpItem(
            icon: "bookmark",
            title: String(localized: "Continue"),
            description: String(localized: "ShirdiVani remembers where you stopped reading or listening. The home screen shows it under Continue.")
        ),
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
        .screenTitle("Help", theme: theme)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}
