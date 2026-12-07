import SwiftUI

@main
struct ShirdiVaniApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var dataService: DataService
    @State private var themeManager: ThemeManager
    @State private var settings: AppSettings
    @State private var nowReading: NowReading
    @State private var playback: PlaybackService

    init() {
        #if DEBUG
        // Test aid: "-SVFresh YES" starts from a clean slate, with no place, parayan, favorites, settings or recordings
        // on the phone left by an earlier UI test (#719; test code review nit: a chapter that played is kept, and
        // the next one fetched, which changed what a later test's random passage could pick offline). Launch
        // arguments such as "-selectedTheme dusk" still apply.
        if UserDefaults.standard.bool(forKey: "SVFresh"), let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: DownloadStore.folder)
            try? FileManager.default.removeItem(at: FamilyVoiceStore.folder)      // family voices too (#694)
        }
        #endif
        _themeManager = State(initialValue: ThemeManager())
        let data = DataService()
        let settings = AppSettings()
        let nowReading = NowReading()
        // Family voices (#694): recordings a family made, kept on the phone. Their timings reach the reader through
        // DataService, and a timing done while its chapter is loaded lights it.
        let family = FamilyVoiceStore()
        data.family = family
        let playback = PlaybackService(data: data, settings: settings, nowReading: nowReading, downloads: DownloadStore(),
                                       family: family)
        family.onTimed = { [weak playback] in playback?.familyRecordingTimed($0) }
        _dataService = State(initialValue: data)
        _settings = State(initialValue: settings)
        _nowReading = State(initialValue: nowReading)
        _playback = State(initialValue: playback)
    }

    var body: some Scene {
        WindowGroup {
            ContentView(dataService: dataService, themeManager: themeManager, settings: settings,
                        nowReading: nowReading, playback: playback)
        }
    }
}

/// iOS wakes the app when background downloads finish while it's closed (spec 4.2): keep the completion until the
/// session has reported every file. AmritBani's, with one session.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        guard identifier == DownloadStore.sessionIdentifier else { return completionHandler() }
        if BackgroundDownloads.eventsFinishedEarly {
            BackgroundDownloads.eventsFinishedEarly = false
            completionHandler()
        } else {
            BackgroundDownloads.finishEvents = completionHandler
        }
    }
}
