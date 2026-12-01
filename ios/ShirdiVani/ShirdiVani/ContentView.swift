import SwiftUI

/// Where a tap in the app leads.
enum Route: Hashable {
    case settings, help, about, voices, downloads
    /// A chapter by its key: "11", "16-17", "E".
    case chapter(String)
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
                    HomeView(index: index, dataService: dataService, themeManager: themeManager, settings: settings)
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
            nowReading.playFrom = { [playback] chapter, unit in playback.play(chapter: chapter, fromUnit: unit) }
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
            // Screens: settings, help, about, voices, downloads, chapter:<key>. "-hasSeenOnboarding YES" skips onboarding and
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
                nowReading.playFrom = { [nowReading] _, unit in nowReading.light(unit) }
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
                if UserDefaults.standard.bool(forKey: "SVMute") { playback.muteForTests() }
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
            case "chapter" where parts.count == 2: .chapter(parts[1])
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
        }
    }
}
