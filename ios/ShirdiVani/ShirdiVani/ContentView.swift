import SwiftUI

/// Where a tap in the app leads.
enum Route: Hashable {
    case settings, help, about, voices, downloads, parayan
    /// A chapter by its key: "11", "16-17", "E". It reads and writes Continue.
    case chapter(String)
    /// One of today's readings in the parayan with this ID: it reads and writes that parayan's own place (spec 3.5).
    case parayanChapter(String, parayan: String)
    /// A random passage: the chapter opened at the paragraph playing. It moves no place (spec 3.6).
    case passage(String, unit: String)
}

struct ContentView: View {
    let dataService: DataService
    let themeManager: ThemeManager
    let settings: AppSettings
    let nowReading: NowReading
    let playback: PlaybackService

    @State private var navigationPath = NavigationPath()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false
    @ScaledMetric(relativeTo: .body) private var dynamicTypeBase: CGFloat = 16

    var theme: AppTheme { themeManager.currentTheme }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            Group {
                if let index = dataService.index {
                    HomeView(index: index, dataService: dataService, themeManager: themeManager, settings: settings,
                             onRandomPassage: openRandomPassage)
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
        // Every screen's toolbar can go home (AmritBani, phone test round 4).
        .environment(\.goHome, { navigationPath = NavigationPath() })
        .tint(theme.accentColor)
        .preferredColorScheme(themeManager.isDarkTheme ? .dark : .light)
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
            // folder), as AmritBani does at launch.
            if loaded, let catalog = dataService.voices { playback.downloads.removeUnlisted(keeping: catalog.allFiles) }
        }
        #if DEBUG
        .onChange(of: dataService.isLoaded) { _, loaded in
            // Test aid for debug builds: launch with "-SVOpen <screen>" to open a screen, for screenshots.
            // Screens: settings, help, about, voices, downloads, parayan, chapter:<key>, parayanChapter:<key>. "-hasSeenOnboarding YES" skips onboarding and
            // "-selectedTheme dusk" picks a theme, through UserDefaults' launch arguments.
            // "-SVPlace <unit>" sets the Continue place, as if reading had stopped there.
            // "-SVLight <unit>" highlights a unit as if it were being read (e.g. 11.12), and "-SVTapLights YES"
            // makes a tap on a sentence highlight it, standing in for the player's "play from here" (step 5).
            let args = ProcessInfo.processInfo.arguments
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
                    print("SVTest after \(Int(seconds)) s: \(playback.placesForTests); playing \(playback.isPlaying), \(playback.playlistForTests)")
                }
            }
            if loaded, UserDefaults.standard.bool(forKey: "SVMute") { playback.muteForTests() }
            // "-SVRandom YES" taps Random passage (step 8).
            if loaded, UserDefaults.standard.bool(forKey: "SVRandom") {
                openRandomPassage()
                print("SVTest random passage: \(playback.playlistForTests) at \(playback.time), \(playback.placesForTests)")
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
                return
            }
            guard loaded, let i = args.firstIndex(of: "-SVOpen"), i + 1 < args.count else { return }
            let parts = args[i + 1].split(separator: ":").map(String.init)
            let route: Route? = switch parts.first {
            case "settings": .settings
            case "help": .help
            case "about": .about
            case "voices": .voices
            case "downloads": .downloads
            case "parayan": .parayan
            case "chapter" where parts.count == 2: .chapter(parts[1])
            case "parayanChapter" where parts.count == 2: settings.parayan.map { .parayanChapter(parts[1], parayan: $0.id) }
            default: nil
            }
            if let route { navigationPath.append(route) }
        }
        #endif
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
            HelpView(theme: theme)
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
        }
    }

    /// Random passage on the home screen (spec 3.6): it starts playing, and the screen opens at its paragraph.
    private func openRandomPassage() {
        guard let start = playback.playRandomPassage() else { return }
        navigationPath.append(Route.passage(start.key, unit: start.unit))
    }
}
