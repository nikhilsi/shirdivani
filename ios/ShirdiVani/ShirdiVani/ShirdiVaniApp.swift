import SwiftUI

@main
struct ShirdiVaniApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var dataService: DataService
    @State private var themeManager = ThemeManager()
    @State private var settings: AppSettings
    @State private var nowReading: NowReading
    @State private var playback: PlaybackService

    init() {
        let data = DataService()
        let settings = AppSettings()
        let nowReading = NowReading()
        _dataService = State(initialValue: data)
        _settings = State(initialValue: settings)
        _nowReading = State(initialValue: nowReading)
        _playback = State(initialValue: PlaybackService(data: data, settings: settings, nowReading: nowReading,
                                                        downloads: DownloadStore()))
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
