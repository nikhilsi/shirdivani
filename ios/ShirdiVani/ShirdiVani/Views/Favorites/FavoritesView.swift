import SwiftUI

/// Favorite sentences, the newest first (spec 3.7; AmritBani's Favorites). A sentence opens the book there; swipe or
/// touch and hold to remove one; touch and hold to share it. A row shows up to four lines; the whole sentence is a tap
/// away (step 9 review finding 5). One whose ID is gone after a text change stays listed, marked as gone, so it can be
/// removed (FavoritesLogic.Entry), by swiping or touching and holding, or with VoiceOver's actions (finding 8).
struct FavoritesView: View {
    let dataService: DataService
    @Bindable var settings: AppSettings
    let theme: AppTheme

    @State private var sharing: ShareItem?

    var body: some View {
        // Looked up once per redraw: each chapter decodes once and is cached (DataService).
        let entries = settings.favoriteUnits.map { id in (id: id, entry: FavoritesLogic.entry(id, chapter: { dataService.chapter(key: $0) })) }
        Group {
            if entries.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "heart")
                        .font(.system(size: 44))
                        .foregroundStyle(theme.secondaryTextColor)
                        .accessibilityHidden(true)
                    Text("No favorites yet")
                        .font(.headline)
                        .foregroundStyle(theme.primaryTextColor)
                    Text("Touch and hold a paragraph. Then choose a sentence under Favorites.")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryTextColor)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(entries, id: \.id) { item in
                        row(item.entry)
                    }
                    .onDelete { offsets in
                        // By ID, not by place in the list (AmritBani review finding 2).
                        let gone = Set(offsets.map { entries[$0].id })
                        settings.favoriteUnits.removeAll { gone.contains($0) }
                    }
                    .listRowBackground(theme.cardBackgroundColor)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(theme.backgroundColor)
        .navigationTitle("Favorites")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(item: $sharing) { ShareSheet(item: $0) }
    }

    @ViewBuilder
    private func row(_ entry: FavoritesLogic.Entry) -> some View {
        switch entry {
        case .found(let chapter, let chapterLine, let unit):
            NavigationLink(value: Route.favorite(chapter, unit: unit.id)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: chapterLine)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.accentColor)
                    Text(verbatim: FavoritesLogic.cardWords(unit))
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(theme.primaryTextColor)
                        .lineLimit(4)
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
            .accessibilityIdentifier("favorites.row")     // for the UI tests (#719)
            .contextMenu {
                Button {
                    sharing = ShareItem.make(unit: unit, chapterLine: chapterLine, theme: theme)
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    settings.toggleFavorite(unit.id)
                } label: {
                    Label("Remove from Favorites", systemImage: "heart.slash")
                }
            }
        case .missing(let id, let chapterLine):
            VStack(alignment: .leading, spacing: 4) {
                if let chapterLine {
                    Text(verbatim: chapterLine)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.accentColor)
                }
                Text("This sentence changed when the text was updated, so it can't be shown. Swipe left or touch and hold to remove it.")
                    .font(.subheadline.italic())
                    .foregroundStyle(theme.secondaryTextColor)
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)
            .accessibilityAction(named: Text("Remove from Favorites")) { settings.toggleFavorite(id) }
            .contextMenu {
                Button(role: .destructive) {
                    settings.toggleFavorite(id)
                } label: {
                    Label("Remove from Favorites", systemImage: "heart.slash")
                }
            }
        }
    }
}
