import SwiftUI

/// The home screen (spec 3.1), in AmritBani's layout: the book's name, then what's now (Continue, today's
/// parayan, a random passage), then the 48 readings, and the search bar. Settings is the gear at the top right and
/// Help the question mark at the top left, as on AmritBani's home.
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
    /// Opens a screen after putting the keyboard away (ContentView.navigate). Every way off Home goes through it, so
    /// search's keyboard is never up at a push (search review finding 1).
    let navigate: (Route) -> Void
    /// Bumped each time the house is tapped: going home also clears a search, as in AmritBani. Back keeps it.
    var homeResets = 0

    @State private var query = ""
    @State private var searchPresented = false
    @State private var searchLogic: SearchLogic?
    @State private var results = SearchLogic.Results()
    /// The words whose results are in `results`.
    @State private var shownKey = ""
    /// The result VoiceOver is moved to when a search is submitted (search review finding 9), by its test name.
    @AccessibilityFocusState private var focusedResult: String?
    /// The search was submitted before its results were in: VoiceOver moves once they are.
    @State private var submitted = false
    /// "No sentences found" was said for the words as they are, so typing on stays quiet until something matches.
    @State private var saidNothingFound = false
    #if DEBUG
    @State private var debugQueryDone = false
    #endif

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var headingSize: CGFloat = 30
    /// One width for the "now" rows' icons, so their words line up.
    @ScaledMetric(relativeTo: .title2) private var iconWidth: CGFloat = 32

    var theme: AppTheme { themeManager.currentTheme }

    var body: some View {
        List {
            if searching {
                searchResults
            } else {
                Section {
                    header
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                // What's now: Continue, today's parayan and a random passage (spec 3.1).
                Section {
                    if let place = settings.continuePlace, let summary = dataService.summary(key: place.chapter) {
                        rowButton(.chapter(summary.key), id: "home.continue") {
                            nowRow(icon: "play.circle", caption: String(localized: "Continue"), headline: summary.chapterLine,
                                   footnote: continueWords(place) ?? summary.title, footnoteLines: 1)
                        }
                    }
                    rowButton(.parayan, id: "home.parayan") {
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
                        .accessibilityIdentifier("home.random")
                    }
                }
                .listRowBackground(theme.cardBackgroundColor)

                Section {
                    ForEach(index.chapters) { chapter in
                        rowButton(.chapter(chapter.key), id: "home.chapter.\(chapter.key)") { chapterRow(chapter) }
                    }
                }
                .listRowBackground(theme.cardBackgroundColor)
            }
        }
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(theme.backgroundColor)
        // Search on Home, as in AmritBani: the bar is at the bottom on iPhone with iOS 26 and later, at the top
        // elsewhere. One way to search, so no choices next to the field (#718).
        .searchable(text: $query, isPresented: $searchPresented, prompt: Text("Search the book"))
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .task(id: searchKey) { await runSearch() }
        .onSubmit(of: .search) {
            if shownKey == searchKey { submit(results) } else { submitted = true }
        }
        // The book's words are gathered when the search bar is tapped, not on the first letter.
        .task(id: searchPresented) { if searchPresented { await loadSearch() } }
        .onChange(of: homeResets) {
            query = ""
            searchPresented = false
        }
        // Old results stay only while the words are being changed, not for a new search after the field was cleared.
        .onChange(of: searching) {
            if !searching {
                results = SearchLogic.Results()
                shownKey = ""
                submitted = false
                saidNothingFound = false
            }
        }
        // The title says you're home (AmritBani, phone test round 4).
        .screenTitle("ShirdiVani", theme: theme)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { navigate(.help) } label: {
                    Image(systemName: "questionmark.circle")
                }
                .accessibilityLabel("Help")
            }
        }
        .appToolbar(home: false)
        #if DEBUG
        .task {
            // Test aid: launch with "-SVQuery <words>" (or "-SVOpen search:<words>") to search for them, and
            // "-SVQueryOpen <n>" to then open the nth sentence found, as its row's tap does (the simulator can't type
            // or tap). Once only, not each time Home comes back.
            let args = ProcessInfo.processInfo.arguments
            let asked = args.firstIndex(of: "-SVQuery").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
            let opened = args.firstIndex(of: "-SVOpen").flatMap { i -> String? in
                guard i + 1 < args.count, args[i + 1].hasPrefix("search:") else { return nil }
                return String(args[i + 1].dropFirst("search:".count))
            }
            guard !debugQueryDone, let words = asked ?? opened else { return }
            debugQueryDone = true
            searchPresented = true
            query = words
            guard let j = args.firstIndex(of: "-SVQueryOpen"), j + 1 < args.count, let n = Int(args[j + 1]) else { return }
            for _ in 0..<100 where shownKey != searchKey && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
            print("SVTest search \(searchKey.debugDescription): chapters \(results.chapters.map(\.key)), units \(results.units.map(\.unit.id))")
            if results.units.indices.contains(n - 1) { navigate(unitRoute(results.units[n - 1])) }
        }
        #endif
    }

    // MARK: Search (spec 3.1; #718)

    private var searching: Bool { !searchKey.isEmpty }

    /// The words searched: a search runs only when they change.
    private var searchKey: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder
    private var searchResults: some View {
        if results.isEmpty && shownKey == searchKey {
            Text("No sentences found")
                .foregroundStyle(theme.secondaryTextColor)
                .listRowBackground(Color.clear)
        } else if results.isEmpty {
            // Only before the first results: later searches keep the last results on screen while they run.
            ProgressView()
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
        } else {
            // Chapters whose titles match, as the chapter list shows them. They open as the list opens them.
            if !results.chapters.isEmpty {
                Section {
                    ForEach(results.chapters) { chapter in
                        rowButton(.chapter(chapter.key), id: "search.chapter.\(chapter.key)") { chapterRow(chapter) }
                            .accessibilityFocused($focusedResult, equals: "search.chapter.\(chapter.key)")
                    }
                }
                .listRowBackground(theme.cardBackgroundColor)
            }
            // Every unit found, in book order, as a favorite's row shows one. They open as a favorite does: at the
            // sentence, marked, moving no place (spec 3.7). There's no cap: a List builds only the rows on screen, 6 to
            // 9 of "sai"'s 421 at a time on an iPhone 17 Simulator (search review nit 5).
            if !results.units.isEmpty {
                Section {
                    ForEach(results.units, id: \.unit.id) { hit in
                        rowButton(unitRoute(hit), id: "search.result.\(hit.unit.id)") {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: hit.chapterLine)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.accentColor)
                                Text(verbatim: SearchLogic.rowWords(hit.unit))
                                    .font(.system(.body, design: .serif))
                                    .foregroundStyle(theme.primaryTextColor)
                                    .lineLimit(4)
                            }
                            .padding(.vertical, 2)
                            .accessibilityElement(children: .combine)
                        }
                        .accessibilityFocused($focusedResult, equals: "search.result.\(hit.unit.id)")
                    }
                }
                .listRowBackground(theme.cardBackgroundColor)
            }
        }
    }

    /// A result opens the book at its sentence the way a favorite does.
    private func unitRoute(_ hit: SearchLogic.UnitHit) -> Route { .favorite(hit.chapter, unit: hit.unit.id) }

    /// A row that opens a screen: a button, not a link, so the keyboard goes away before the push (`navigate`), with
    /// a link's chevron. `id` is its test name for the UI tests (#719).
    private func rowButton<Label: View>(_ route: Route, id: String, @ViewBuilder label: () -> Label) -> some View {
        Button {
            navigate(route)
        } label: {
            HStack {
                label()
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.secondaryTextColor.opacity(0.6))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }

    /// The book's words load once, off the main thread (DataService).
    private func loadSearch() async {
        guard searchLogic == nil else { return }
        searchLogic = await dataService.searchLogic()
    }

    /// Each search waits 200 ms after the last keystroke and runs off the main thread. Coming back to Home with the
    /// same words doesn't search again, so the list keeps its place.
    private func runSearch() async {
        guard searching, searchKey != shownKey else { return }
        await loadSearch()
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled, let logic = searchLogic else { return }
        let key = searchKey
        let found = await Task.detached(priority: .userInitiated) { logic.search(key) }.value
        guard !Task.isCancelled else { return }
        results = found
        shownKey = key
        // A moment for the list to build the new rows before VoiceOver is moved to one.
        try? await Task.sleep(for: .milliseconds(100))
        guard !Task.isCancelled else { return }
        if submitted {
            submitted = false
            submit(found)
        } else if found.isEmpty {
            if !saidNothingFound { sayNothingFound(quietly: true) }
        } else {
            saidNothingFound = false
        }
    }

    // VoiceOver hears the results in the screen's own words, no new ones (search review finding 9). While the person
    // types, VoiceOver stays in the field: moving it to a result after each letter talked over the letters and took
    // the person off the keyboard (#719 review M1). Only "No sentences found" is said then, once, at low priority, so
    // the letter's echo isn't cut off. When the search is submitted (the keyboard's Search key), VoiceOver moves to the
    // first result, as a layout change, and reads that row, or says "No sentences found".

    /// The search was submitted with these results on screen.
    private func submit(_ found: SearchLogic.Results) {
        if let first = found.chapters.first.map({ "search.chapter.\($0.key)" }) ?? found.units.first.map({ "search.result.\($0.unit.id)" }) {
            focusedResult = first
        } else {
            sayNothingFound(quietly: false)
        }
    }

    private func sayNothingFound(quietly: Bool) {
        var words = AttributedString(String(localized: "No sentences found"))
        if quietly { words.accessibilitySpeechAnnouncementPriority = .low }
        AccessibilityNotification.Announcement(words).post()
        saidNothingFound = true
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
