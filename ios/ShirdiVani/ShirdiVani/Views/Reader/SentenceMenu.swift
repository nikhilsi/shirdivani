import SwiftUI

/// What touch-and-hold on a paragraph offers (spec 3.7): keep a sentence in Favorites, or share it as a card. From
/// AmritBani's LineMenu, which acts on one line. A paragraph holds several sentences, and a paragraph is too long for a
/// card, so with more than one the menu lists them by their first words: under Favorites each is a checkmark, under
/// Share each opens the share sheet. A paragraph of one sentence (a note, the closing line) gets AmritBani's two items.
/// A tap on a sentence still plays from it.
///
/// VoiceOver gets the same choices as actions (step 9 review finding 8): Add to Favorites and Share on a one-sentence
/// block; on a longer paragraph, "Favorites and sharing" opens the sentences as a list (SentenceChooser). Labels that
/// would read the same get more words (FavoritesLogic.menuLabels; finding 7).
struct SentenceMenu: ViewModifier {
    /// The paragraph's sentences that can be kept (FavoritesLogic.canKeep). None: no menu.
    let units: [TextUnit]
    let chapterLine: String
    let settings: AppSettings
    let theme: AppTheme
    /// The reader's text size, for the preview.
    let fontSize: CGFloat
    @Binding var sharing: ShareItem?
    /// The sentence list for VoiceOver is open.
    @State private var choosing = false

    func body(content: Content) -> some View {
        if units.isEmpty {
            content
        } else {
            content.contextMenu {
                menu
            } preview: {
                preview
            }
            .accessibilityActions { actions }
            .sheet(isPresented: $choosing) {
                SentenceChooser(units: units, chapterLine: chapterLine, settings: settings, theme: theme)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        if units.count == 1, let unit = units.first {
            Button(settings.isFavorite(unit.id) ? String(localized: "Remove from Favorites") : String(localized: "Add to Favorites")) {
                settings.toggleFavorite(unit.id)
            }
            Button(String(localized: "Share")) { share(unit) }
        } else {
            Button(String(localized: "Favorites and sharing")) { choosing = true }
        }
    }

    @ViewBuilder
    private var menu: some View {
        if units.count == 1, let unit = units.first {
            Button {
                settings.toggleFavorite(unit.id)
            } label: {
                settings.isFavorite(unit.id)
                    ? Label("Remove from Favorites", systemImage: "heart.slash")
                    : Label("Add to Favorites", systemImage: "heart")
            }
            Button { share(unit) } label: { Label("Share", systemImage: "square.and.arrow.up") }
        } else {
            let labels = FavoritesLogic.menuLabels(units)
            Menu {
                ForEach(Array(units.enumerated()), id: \.element.id) { i, unit in
                    Toggle(isOn: Binding(get: { settings.isFavorite(unit.id) },
                                         set: { _ in settings.toggleFavorite(unit.id) })) {
                        Text(verbatim: labels[i])
                    }
                }
            } label: {
                Label("Favorites", systemImage: "heart")
            }
            Menu {
                ForEach(Array(units.enumerated()), id: \.element.id) { i, unit in
                    Button { share(unit) } label: { Text(verbatim: labels[i]) }
                }
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }

    /// The paragraph above the menu, cut short: some paragraphs are taller than the screen.
    private var preview: some View {
        Text(verbatim: units.map(FavoritesLogic.cardWords).joined(separator: " "))
            .font(.system(size: min(fontSize, 20), design: .serif))
            .foregroundStyle(theme.primaryTextColor)
            .lineLimit(10)
            .lineSpacing(3)
            .padding(18)
            .frame(width: 340, alignment: .leading)
            .background(theme.backgroundColor)
    }

    private func share(_ unit: TextUnit) {
        sharing = ShareItem.make(unit: unit, chapterLine: chapterLine, theme: theme)
    }
}

/// A paragraph's sentences as a list, each with Add to Favorites and Share: what the touch-and-hold menu offers, for
/// VoiceOver (step 9 review finding 8). Opened by the paragraph's "Favorites and sharing" action.
struct SentenceChooser: View {
    let units: [TextUnit]
    let chapterLine: String
    let settings: AppSettings
    let theme: AppTheme

    @Environment(\.dismiss) private var dismiss
    @State private var sharing: ShareItem?

    var body: some View {
        NavigationStack {
            List {
                ForEach(units) { unit in
                    let kept = settings.isFavorite(unit.id)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(verbatim: FavoritesLogic.cardWords(unit))
                            .font(.system(.body, design: .serif))
                            .foregroundStyle(theme.primaryTextColor)
                            .lineLimit(4)
                        HStack(spacing: 24) {
                            Button {
                                settings.toggleFavorite(unit.id)
                            } label: {
                                kept ? Label("Remove from Favorites", systemImage: "heart.fill")
                                     : Label("Add to Favorites", systemImage: "heart")
                            }
                            Button {
                                sharing = ShareItem.make(unit: unit, chapterLine: chapterLine, theme: theme)
                            } label: {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                        }
                        .buttonStyle(.borderless)
                        .font(.subheadline)
                        .tint(theme.accentColor)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.cardBackgroundColor)
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.backgroundColor)
            .navigationTitle(Text(verbatim: chapterLine))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $sharing) { ShareSheet(item: $0) }
        }
    }
}
