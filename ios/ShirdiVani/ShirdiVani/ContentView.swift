import SwiftUI

/// Where a tap in the app leads.
enum Route: Hashable {
    case settings, help, about, voices, downloads, parayan, favorites
    /// Settings, Family voices (#694).
    case familyVoices
    /// A chapter by its key: "11", "16-17", "E". It reads and writes Continue.
    case chapter(String)
    /// One of today's readings in the parayan with this ID: it reads and writes that parayan's own place (spec 3.5).
    case parayanChapter(String, parayan: String)
    /// A random passage: the chapter opened at the paragraph playing. It moves no place (spec 3.6).
    case passage(String, unit: String)
    /// A favorite: the chapter opened at the sentence, marked. Like a random passage, it moves no place (spec 3.7).
    /// A search result opens the same way (spec 3.1; #718).
    case favorite(String, unit: String)
}

struct ContentView: View {
    let dataService: DataService
    let themeManager: ThemeManager
    let settings: AppSettings
    let nowReading: NowReading
    let playback: PlaybackService

    @State private var navigationPath = NavigationPath()
    /// Bumped each time the house is tapped: going home also clears a search (#718, as in AmritBani). Back keeps it.
    @State private var homeResets = 0
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false
    /// A random passage is being picked (its chapters decode off the main thread the first time), so a second tap
    /// meanwhile does nothing.
    @State private var pickingPassage = false
    /// Said in the Random passage row when nothing could play (finding 2), gone after a few seconds.
    @State private var randomNote: String?
    @ScaledMetric(relativeTo: .body) private var dynamicTypeBase: CGFloat = 16
    #if DEBUG
    /// Test aid: the share card for a unit, shown as the image a share sends ("-SVCard <unit>").
    @State private var debugCard: String?
    /// Test aid: text at known contrasts for the UI tests' pixel check ("-SVOpen contrastCheck", ContrastCheckView).
    @State private var debugContrast = false
    #endif

    var theme: AppTheme { themeManager.currentTheme }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            Group {
                if let index = dataService.index {
                    HomeView(index: index, dataService: dataService, themeManager: themeManager, settings: settings,
                             onRandomPassage: { openRandomPassage() }, randomNote: randomNote,
                             navigate: { navigate($0) }, homeResets: homeResets)
                } else if let error = dataService.loadError {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 48))
                            .foregroundStyle(theme.secondaryTextColor)
                        Text("Unable to load")
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.primaryTextColor)
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(theme.secondaryTextColor)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else {
                    ProgressView("Loading…")
                }
            }
            .navigationDestination(for: Route.self) { route in
                destination(route)
            }
        }
        #if DEBUG
        .fullScreenCover(isPresented: $debugContrast) { ContrastCheckView() }
        #endif
        // Every screen's toolbar can go home (AmritBani, phone test round 4), and its heart shows whether there are
        // favorites.
        .environment(\.goHome, {
            navigationPath = NavigationPath()
            homeResets += 1
        })
        .environment(\.navigateTo, { navigate($0) })
        .environment(settings)
        .tint(theme.accentColor)
        .preferredColorScheme(themeManager.isDarkTheme ? .dark : .light)
        #if DEBUG
        .sheet(item: Binding(get: { debugCard.map(DebugCard.init) }, set: { debugCard = $0?.id })) { card in
            if case .found(_, let chapterLine, let unit) = FavoritesLogic.entry(card.id, chapter: { dataService.chapter(key: $0) }),
               let image = ShareItem.make(unit: unit, chapterLine: chapterLine, theme: theme).image {
                Image(uiImage: image).resizable().scaledToFit().padding()
                    .accessibilityLabel(Text(verbatim: "Share card for \(card.id)"))     // the test aid's own view
            }
        }
        #endif
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                hasSeenOnboarding = true
                showOnboarding = false
            }
        }
        .onAppear {
            if !hasSeenOnboarding {
                showOnboarding = true
            }
            settings.dynamicTypeScale = dynamicTypeBase / 16.0
            // Tap a sentence to play from it (spec 3.3).
            nowReading.playFrom = { [playback] chapter, unit, target in playback.play(chapter: chapter, fromUnit: unit, target: target) }
        }
        .onChange(of: scenePhase) { _, phase in
            // The place survives the app being closed (spec 3.4), when it's playing. A paused player writes
            // nothing: the reader may have moved Continue since (player review finding 1).
            if phase != .active { playback.savePlace(on: .background) }
        }
        .onChange(of: dynamicTypeBase) { _, newValue in
            settings.dynamicTypeScale = newValue / 16.0
        }
        .onChange(of: dataService.isLoaded) { _, loaded in
            // Saved recordings this build no longer lists go (a voice dropped, a copy made again under a new
            // folder), as AmritBani does at launch. Family recordings are in their own folder, which this never reads.
            if loaded, let catalog = dataService.voices { playback.downloads.removeUnlisted(keeping: catalog.allFiles) }
            // Family voices (#694): the index read again if it couldn't be read yet, or rebuilt from the recordings if it
            // was lost; then whether this phone can time a recording, then any timing a closed app, a closed sheet or a
            // failure left undone (F3), one at a time.
            guard loaded else { return }
            Task {
                let family = playback.family
                await family.reopen(chapters: dataService.index?.chapters ?? [])
                await family.checkOffered()
                #if DEBUG
                await FamilyVoiceDebug.addIfAsked(family: family, data: dataService, playback: playback)
                #endif
                await family.timePending(data: dataService)
            }
        }
        #if DEBUG
        .onChange(of: dataService.isLoaded) { _, loaded in
            // Test aid for debug builds: launch with "-SVOpen <screen>" to open a screen, for screenshots and UI tests.
            // Screens: home, settings, help, about, voices, downloads, parayan, favorites, onboarding, chapter:<key>,
            // parayanChapter:<key>, favorite:<unit>, search:<words> (HomeView), voiceSheet:<key> (the voice picker over
            // a chapter, PlayerBar), card:<unit> (a share card) and contrastCheck (text at known contrasts for the UI
            // tests' pixel check, ContrastCheckView). "-hasSeenOnboarding YES" skips onboarding and
            // "-selectedTheme dusk" picks a theme, through UserDefaults' launch arguments. The UI tests' other aids
            // (#719): "-SVFresh YES" (ShirdiVaniApp), "-SVBaseURL" (DataService), "-SVToday" (ParayanView), and
            // "-SVSeed" and "-SVPassageNearEnd <seconds>" (PlaybackService: the random passage starts that long before
            // its paragraph's end). "-SVOnboardingPage <n>" (OnboardingView, from step 2) is the page onboarding
            // opens on, counted from 0. "-SVLandByEstimate YES" (ChapterView) makes a marked unit's first scroll go by
            // the estimate by characters, so a test can see the check land it again. Family voices (#694): familyVoices,
            // addFamilyVoice:<key> and familyRecord:<key> (Add a family voice over a chapter, at its first step or its
            // recording step), with FamilyVoiceDebug's aids.
            // "-SVPlace <unit>" sets the Continue place, as if reading had stopped there.
            // "-SVLight <unit>" highlights a unit as if it were being read (e.g. 11.12), and "-SVTapLights YES"
            // makes a tap on a sentence highlight it, standing in for the player's "play from here" (step 5).
            let args = ProcessInfo.processInfo.arguments
            // "-SVFavorites 11.42,2.10" sets the favorites; "-SVCard 11.42" shows that unit's share card (step 9).
            if loaded, let i = args.firstIndex(of: "-SVFavorites"), i + 1 < args.count {
                settings.favoriteUnits = args[i + 1].split(separator: ",").map(String.init)
            }
            if loaded, let i = args.firstIndex(of: "-SVCard"), i + 1 < args.count {
                debugCard = args[i + 1]
            }
            if loaded, let i = args.firstIndex(of: "-SVLight"), i + 1 < args.count {
                nowReading.light(args[i + 1])
            }
            if loaded, let i = args.firstIndex(of: "-SVPlace"), i + 1 < args.count,
               let chapter = ReaderLogic.chapterKey(ofUnit: args[i + 1]) {
                settings.continuePlace = ContinuePlace(chapter: chapter, unit: args[i + 1])
            }
            if loaded, UserDefaults.standard.bool(forKey: "SVTapLights") {
                nowReading.playFrom = { [nowReading] _, unit, _ in nowReading.light(unit) }
            }
            // "-SVBackAfter <seconds>" goes back one screen that long after launch, as Back does: after a search
            // result ("-SVQuery", HomeView), the search is still there (#718).
            if loaded, let i = args.firstIndex(of: "-SVBackAfter"), i + 1 < args.count, let seconds = Double(args[i + 1]) {
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                    if !navigationPath.isEmpty { navigationPath.removeLast() }
                }
            }
            // "-SVParayan <schedule>:<start day>:<days done>" sets a running parayan, for example
            // "saptah:2026-11-29:2" (step 8). Its ID is fixed, so its place carries over from one test launch to
            // the next. "-SVReportAfter <seconds>" prints the places that long after launch.
            if loaded, let i = args.firstIndex(of: "-SVParayan"), i + 1 < args.count {
                let parts = args[i + 1].split(separator: ":").map(String.init)
                if parts.count == 3, let schedule = ParayanSchedule(rawValue: parts[0]), let done = Int(parts[2]) {
                    settings.parayan = Parayan(id: "test-\(schedule.rawValue)", schedule: schedule, start: parts[1], daysDone: done)
                }
            }
            if loaded, let i = args.firstIndex(of: "-SVReportAfter"), i + 1 < args.count, let seconds = Double(args[i + 1]) {
                print("SVTest at launch: \(playback.placesForTests)")
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                    print("SVTest after \(Int(seconds)) s: \(playback.placesForTests); playing \(playback.isPlaying), \(playback.playlistForTests) "
                          + "at \(playback.time), lit \(nowReading.unit ?? "-"), \(playback.passageForTests)")
                }
            }
            if loaded, UserDefaults.standard.bool(forKey: "SVMute") { playback.muteForTests() }
            // "-SVRandom YES" taps Random passage (step 8); "-SVOffline YES" acts as if there were no internet.
            if loaded, UserDefaults.standard.bool(forKey: "SVRandom") {
                let started = Date()
                openRandomPassage {
                    print("SVTest random passage after \(Int(Date().timeIntervalSince(started) * 1000)) ms: "
                          + "\(playback.playlistForTests) at \(playback.time), \(playback.offlineForTests), note \(randomNote ?? "-"), "
                          + playback.passageForTests)
                }
                return
            }
            // "-SVParayanPlay <chapter>" opens one of today's readings in the running parayan and plays it;
            // "-SVSeek <seconds>" then jumps into it, for the end of the day (step 8).
            if loaded, let i = args.firstIndex(of: "-SVParayanPlay"), i + 1 < args.count, let id = settings.parayan?.id {
                let chapter = args[i + 1]
                navigationPath.append(Route.parayanChapter(chapter, parayan: id))
                playback.playChapter(chapter, target: .parayan(id))
                if let j = args.firstIndex(of: "-SVSeek"), j + 1 < args.count, let seconds = Double(args[j + 1]) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { playback.seek(to: seconds) }
                }
                print("SVTest parayan play: \(playback.playlistForTests) at \(playback.time)")
                afterPlayTestAids(args)
                return
            }
            // "-SVPlay <chapter>" opens a chapter and plays it; "-SVSeek <seconds>" then jumps into it. For the
            // simulator, which can't tap (step 5).
            if loaded, let i = args.firstIndex(of: "-SVPlay"), i + 1 < args.count {
                let chapter = args[i + 1]
                navigationPath.append(Route.chapter(chapter))
                playback.playChapter(chapter)
                if let j = args.firstIndex(of: "-SVSeek"), j + 1 < args.count, let seconds = Double(args[j + 1]) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { playback.seek(to: seconds) }
                }
                // "-SVMute YES" plays silently; "-SVVoiceAfter <seconds>:<voice id>" changes the voice that long
                // after, and "-SVPreviousAfter <seconds>" goes to the chapter before. Each prints the playlist, for
                // the voice change's test (voices review, finding 3).
                if let j = args.firstIndex(of: "-SVVoiceAfter"), j + 1 < args.count {
                    let parts = args[j + 1].split(separator: ":").map(String.init)
                    if parts.count == 2, let seconds = Double(parts[0]) {
                        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                            print("SVTest before voice change: \(playback.playlistForTests)")
                            playback.changeVoice(to: parts[1])
                            print("SVTest after voice change: \(playback.playlistForTests) at \(playback.time)")
                        }
                    }
                }
                if let j = args.firstIndex(of: "-SVPreviousAfter"), j + 1 < args.count, let seconds = Double(args[j + 1]) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                        playback.previousChapter()
                        print("SVTest after Previous: \(playback.playlistForTests), voice \(playback.voice?.id ?? "-")")
                    }
                }
                afterPlayTestAids(args)
                return
            }
            guard loaded, let i = args.firstIndex(of: "-SVOpen"), i + 1 < args.count else { return }
            let screen = args[i + 1]
            if screen == "onboarding" { showOnboarding = true }
            if screen == "contrastCheck" { debugContrast = true }
            if screen.hasPrefix("card:") { debugCard = String(screen.dropFirst("card:".count)) }
            if let route = testRoute(screen) { navigationPath.append(route) }
        }
        #endif
    }

    #if DEBUG
    /// The unit whose card the "-SVCard" test aid shows.
    private struct DebugCard: Identifiable { let id: String }

    /// Test aid: a screen named on the command line, such as "parayan" or "parayanChapter:1".
    private func testRoute(_ name: String) -> Route? {
        let parts = name.split(separator: ":").map(String.init)
        return switch parts.first {
        case "settings": .settings
        case "help": .help
        case "about": .about
        case "voices": .voices
        case "downloads": .downloads
        case "parayan": .parayan
        case "favorites": .favorites
        case "familyVoices": .familyVoices
        case "addFamilyVoice" where parts.count == 2, "familyRecord" where parts.count == 2: .chapter(parts[1])   // ChapterView opens the sheet
        case "favorite" where parts.count == 2: ReaderLogic.chapterKey(ofUnit: parts[1]).map { .favorite($0, unit: parts[1]) }
        case "chapter" where parts.count == 2: .chapter(parts[1])
        case "voiceSheet" where parts.count == 2: .chapter(parts[1])     // PlayerBar opens the picker
        case "parayanChapter" where parts.count == 2: settings.parayan.map { .parayanChapter(parts[1], parayan: $0.id) }
        default: nil
        }
    }

    /// Test aids after "-SVPlay" or "-SVParayanPlay", for the screens that share a chapter with another play
    /// (parayan review finding 1): "-SVPauseAfter <seconds>" pauses, and "-SVOpenAfter <seconds>:<screen>" then
    /// opens a screen over it, for example "4:parayanChapter:1".
    private func afterPlayTestAids(_ args: [String]) {
        if let j = args.firstIndex(of: "-SVPauseAfter"), j + 1 < args.count, let seconds = Double(args[j + 1]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { playback.pause() }
        }
        if let j = args.firstIndex(of: "-SVOpenAfter"), j + 1 < args.count {
            let parts = args[j + 1].split(separator: ":", maxSplits: 1).map(String.init)
            if parts.count == 2, let seconds = Double(parts[0]), let route = testRoute(parts[1]) {
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                    navigationPath.append(route)
                    let key: String? = switch route {
                    case .chapter(let k), .parayanChapter(let k, _): k
                    default: nil
                    }
                    let target: PlaybackLogic.PlaceTarget = if case .parayanChapter(_, let id) = route { .parayan(id) } else { .continueReading }
                    print("SVTest opened \(parts[1]): screen controls the loaded play \(key.map { playback.isLoaded($0, target: target) } ?? false), "
                          + "playing \(playback.isPlaying), \(playback.placesForTests)")
                }
            }
        }
    }
    #endif

    /// Every way off Home goes through here, and so do the toolbar's heart and gear on every screen: the keyboard goes
    /// away first, then the screen is pushed. With search's keyboard still up at the push, iOS switched search back on after the house
    /// (search review finding 1; AmritBani's navigation re-review, finding 1). Putting it away in the house's closure
    /// or when Home disappears was too late.
    private func navigate(_ route: Route) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        navigationPath.append(route)
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .settings:
            SettingsView(themeManager: themeManager, settings: settings, playback: playback)
                .appToolbar(gear: false)
        case .voices:
            VoicesView(playback: playback, theme: theme)
                .appToolbar()
        case .downloads:
            DownloadsView(dataService: dataService, downloads: playback.downloads, theme: theme)
                .appToolbar()
        case .help:
            HelpView(theme: theme, showsFamilyVoices: playback.family.isOffered)
                .appToolbar()
        case .about:
            AboutView(theme: theme, voices: dataService.voices?.voices ?? [])
                .appToolbar()
        case .chapter(let key):
            ChapterView(key: key, dataService: dataService, theme: theme, settings: settings, nowReading: nowReading,
                        playback: playback)
                .appToolbar()
        case .parayan:
            ParayanView(dataService: dataService, settings: settings, playback: playback, theme: theme)
                .appToolbar()
        case .parayanChapter(let key, let id):
            ChapterView(key: key, dataService: dataService, theme: theme, settings: settings, nowReading: nowReading,
                        playback: playback, placeTarget: .parayan(id))
                .appToolbar()
        case .passage(let key, let unit):
            ChapterView(key: key, dataService: dataService, theme: theme, settings: settings, nowReading: nowReading,
                        playback: playback, placeTarget: .nowhere, startUnit: unit)
                .appToolbar()
        case .favorites:
            FavoritesView(dataService: dataService, settings: settings, theme: theme)
                .appToolbar(heart: false)
        case .familyVoices:
            FamilyVoicesView(dataService: dataService, playback: playback, theme: theme)
                .appToolbar()
        case .favorite(let key, let unit):
            ChapterView(key: key, dataService: dataService, theme: theme, settings: settings, nowReading: nowReading,
                        playback: playback, placeTarget: .nowhere, startUnit: unit, markUnit: unit)
                .appToolbar()
        }
    }

    /// Random passage on the home screen (spec 3.6): it starts playing, and the screen opens at its paragraph.
    /// Without the internet and with no chapter on the phone, the row says so instead (finding 2); VoiceOver reads
    /// it out.
    private func openRandomPassage(then done: @escaping () -> Void = {}) {
        guard !pickingPassage else { return }
        pickingPassage = true
        Task {
            let outcome = await playback.playRandomPassage()
            pickingPassage = false
            switch outcome {
            case .started(let start):
                navigate(.passage(start.key, unit: start.unit))
            case .nothingOnPhone:
                // "iPhone" or "iPad", as DownloadsView words it (AmritBani breaker finding 12).
                let note = String(localized: "No chapter is on this \(UIDevice.current.model) to play without the internet.")
                randomNote = note
                AccessibilityNotification.Announcement(note).post()
                Task {
                    try? await Task.sleep(for: .seconds(5))
                    if randomNote == note { randomNote = nil }
                }
            case .nothing:
                break
            }
            done()
        }
    }
}
