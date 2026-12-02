import SwiftUI

/// What touch-and-hold on a paragraph offers (spec 3.7): keep a sentence in Favorites, or share it as a card. From
/// AmritBani's LineMenu, which acts on one line. A paragraph holds several sentences, and a paragraph is too long for a
/// card, so with more than one the menu lists them by their first words: under Favorites each is a checkmark, under
/// Share each opens the share sheet. A paragraph of one sentence (a note, the closing line) gets AmritBani's two items.
/// A tap on a sentence still plays from it.
struct SentenceMenu: ViewModifier {
    /// The paragraph's sentences that can be kept (FavoritesLogic.canKeep). None: no menu.
    let units: [TextUnit]
    let chapterLine: String
    let settings: AppSettings
    let theme: AppTheme
    /// The reader's text size, for the preview.
    let fontSize: CGFloat
    @Binding var sharing: ShareItem?

    func body(content: Content) -> some View {
        if units.isEmpty {
            content
        } else {
            content.contextMenu {
                menu
            } preview: {
                preview
            }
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
            Menu {
                ForEach(units) { unit in
                    Toggle(isOn: Binding(get: { settings.isFavorite(unit.id) },
                                         set: { _ in settings.toggleFavorite(unit.id) })) {
                        Text(verbatim: FavoritesLogic.menuLabel(unit))
                    }
                }
            } label: {
                Label("Favorites", systemImage: "heart")
            }
            Menu {
                ForEach(units) { unit in
                    Button { share(unit) } label: { Text(verbatim: FavoritesLogic.menuLabel(unit)) }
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
