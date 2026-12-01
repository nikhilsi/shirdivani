import SwiftUI

/// The home screen (spec 3.1), in AmritBani's layout: the book's name, then what's now (Continue, today's
/// parayan, a random passage), then the 48 readings. Settings is the gear at the top right and Help the
/// question mark at the top left, as on AmritBani's home.
struct HomeView: View {
    let index: ChapterIndex
    let dataService: DataService
    let themeManager: ThemeManager
    let settings: AppSettings

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var headingSize: CGFloat = 30

    var theme: AppTheme { themeManager.currentTheme }

    var body: some View {
        List {
            Section {
                header
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

            // What's now. The parayan and the random passage are built in step 8 (#684); until then they
            // show where they will be, and can't be tapped.
            Section {
                if let place = settings.continuePlace, let summary = dataService.summary(key: place.chapter) {
                    NavigationLink(value: Route.chapter(summary.key)) {
                        HStack(spacing: 12) {
                            Image(systemName: "play.circle")
                                .font(.title2)
                                .foregroundStyle(theme.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Continue")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.accentColor)
                                Text(verbatim: summary.chapterLine)
                                    .font(.headline)
                                    .foregroundStyle(theme.primaryTextColor)
                                Text(verbatim: continueWords(place) ?? summary.title)
                                    .font(.footnote)
                                    .foregroundStyle(theme.secondaryTextColor)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                comingRow(icon: "calendar", title: String(localized: "Today's parayan"))
                comingRow(icon: "shuffle", title: String(localized: "Random passage"))
            }
            .listRowBackground(theme.cardBackgroundColor)

            Section {
                ForEach(index.chapters) { chapter in
                    NavigationLink(value: Route.chapter(chapter.key)) {
                        chapterRow(chapter)
                    }
                }
            }
            .listRowBackground(theme.cardBackgroundColor)
        }
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(theme.backgroundColor)
        // The title says you're home (AmritBani, phone test round 4).
        .navigationTitle("ShirdiVani")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: Route.help) {
                    Image(systemName: "questionmark.circle")
                }
                .accessibilityLabel("Help")
            }
        }
        .appToolbar(home: false)
    }

    private var header: some View {
        VStack(spacing: 12) {
            // The one picture in the app, where the printed book has its own: Shri Sai Baba before the first
            // chapter (Nikhil, Dec 1). A photograph from about 1915, public domain (credited in About).
            Image("Baba")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 260)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel("Shri Sai Baba")
            // The bar's title already says ShirdiVani, so VoiceOver skips this heading (AmritBani's final pass).
            Text("Shri Sai Satcharitra")
                .font(.system(size: headingSize, weight: .medium, design: .serif))
                .foregroundStyle(theme.primaryTextColor)
                .multilineTextAlignment(.center)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    /// The first words of the sentence where reading stopped (spec 3.1).
    private func continueWords(_ place: ContinuePlace) -> String? {
        dataService.chapter(key: place.chapter)?.units.first { $0.id == place.unit }
            .map { ReaderLogic.firstWords($0.text) }
    }

    /// A row for something not built yet: shown in its place, greyed, not a link.
    private func comingRow(icon: String, title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(theme.secondaryTextColor)
                .frame(width: 28)
            Text(verbatim: title)
                .font(.headline)
                .foregroundStyle(theme.secondaryTextColor)
            Spacer()
            Text("Not built yet")
                .font(.caption)
                .foregroundStyle(theme.secondaryTextColor)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    /// The reading's number at the left and its title. At the largest text sizes the number goes above the
    /// title, so neither squeezes the other (AmritBani's final pass, finding 1).
    @ViewBuilder
    private func chapterRow(_ chapter: ChapterSummary) -> some View {
        let number = Text(verbatim: chapter.number ?? "")
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(theme.accentColor)
        let title = Text(verbatim: chapter.title)
            .font(.headline)
            .foregroundStyle(theme.primaryTextColor)
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                if chapter.number != nil { number }
                title
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                number.frame(minWidth: 44, alignment: .leading)
                title
            }
            .accessibilityElement(children: .combine)
        }
    }
}
