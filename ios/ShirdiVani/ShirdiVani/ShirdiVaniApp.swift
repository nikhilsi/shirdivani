import SwiftUI

@main
struct ShirdiVaniApp: App {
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
