import SwiftUI

@main
struct ShirdiVaniApp: App {
    @State private var dataService = DataService()
    @State private var themeManager = ThemeManager()
    @State private var settings = AppSettings()
    @State private var nowReading = NowReading()

    var body: some Scene {
        WindowGroup {
            ContentView(dataService: dataService, themeManager: themeManager, settings: settings, nowReading: nowReading)
        }
    }
}
