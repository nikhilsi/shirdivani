import SwiftUI

/// The home screen (spec 3.1), in AmritBani's layout: the book's name, then what's now (Continue, today's
/// parayan, a random passage), then the 48 readings. Settings is the gear at the top right and Help the
/// question mark at the top left, as on AmritBani's home.
struct HomeView: View {
    let index: ChapterIndex
    let dataService: DataService
    let themeManager: ThemeManager
    let settings: AppSettings
    /// Random passage: plays from a random paragraph and opens the book there (spec 3.6).
    let onRandomPassage: () -> Void
    /// Said in the Random passage row for a moment when nothing could play, such as without the internet and no
    /// chapter on the phone (parayan review finding 2).
    var randomNote: String? = nil

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var headingSize: CGFloat = 30
    /// One width for the "now" rows' icons, so their words line up.
    @ScaledMetric(relativeTo: .title2) private var iconWidth: CGFloat = 32

    var theme: AppTheme { themeManager.currentTheme }

    var body: some View {
        List {
            Section {
                header
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

            // What's now: Continue, today's parayan and a random passage (spec 3.1).
            Section {
                if let place = settings.continuePlace, let summary = dataService.summary(key: place.chapter) {
                    NavigationLink(value: Route.chapter(summary.key)) {
                        nowRow(icon: "play.circle", caption: String(localized: "Continue"), headline: summary.chapterLine,
                               footnote: continueWords(place) ?? summary.title, footnoteLines: 1)
                    }
                }
                NavigationLink(value: Route.parayan) {
                    nowRow(icon: "calendar", caption: String(localized: "Today's parayan"),
                           headline: parayanLines.headline, footnote: parayanLines.footnote)
                }
                // Only with recordings: a random passage plays (spec 3.6).
                if dataService.voices != nil {
                    Button(action: onRandomPassage) {
                        nowRow(icon: "shuffle", caption: nil, headline: String(localized: "Random passage"),
                               footnote: randomNote ?? String(localized: "Opens the book at a random paragraph and plays from there."))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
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
            .flatMap(ReaderLogic.continueWords)
    }

    /// The parayan row's words: today's readings and the day, a finished parayan, or the invitation to start one.
    private var parayanLines: (headline: String, footnote: String) {
        guard let p = settings.parayan else {
            return (String(localized: "Start a parayan"), String(localized: "Saptah, Thursday to Thursday, or a chapter a day"))
        }
        let days = ParayanLogic.days(p.schedule, order: index.chapters.map(\.key))
        let name = ParayanView.shortName(p.schedule)
        guard let today = ParayanLogic.today(p, days: days) else {
            return (String(localized: "Parayan complete"), String(localized: "\(name). All \(days.count) days are read."))
        }
        return (ParayanLogic.chaptersLine(today.keys), String(localized: "\(name) · Day \(today.number) of \(days.count)"))
    }

    /// A row in the "now" section, laid out as Continue is: an icon, a small caption, a headline and a footnote.
    /// At the accessibility text sizes the icon goes, so the words keep the width (as the chapter rows give it).
    private func nowRow(icon: String, caption: String?, headline: String, footnote: String, footnoteLines: Int? = nil) -> some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(theme.accentColor)
                    .frame(width: iconWidth)
            }
            VStack(alignment: .leading, spacing: 2) {
                if let caption {
                    Text(verbatim: caption)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.accentColor)
                }
                Text(verbatim: headline)
                    .font(.headline)
                    .foregroundStyle(theme.primaryTextColor)
                Text(verbatim: footnote)
                    .font(.footnote)
                    .foregroundStyle(theme.secondaryTextColor)
                    .lineLimit(footnoteLines.map { typeSize.isAccessibilitySize ? $0 + 1 : $0 })
            }
            Spacer(minLength: 0)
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
