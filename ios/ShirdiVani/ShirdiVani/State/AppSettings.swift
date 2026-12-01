import SwiftUI

/// Reading settings and the Continue place, saved in UserDefaults (spec 3.2, 3.4). Voices, speed and the
/// parayan places arrive with their steps.
@Observable
class AppSettings {
    var fontSize: Double {
        didSet { UserDefaults.standard.set(fontSize, forKey: "fontSize") }
    }

    /// Where daily reading stopped: a chapter key and a unit ID (spec 3.4). Nil until the reader sets it in
    /// step 3; the home screen shows Continue only when there is one.
    var continuePlace: ContinuePlace? {
        didSet {
            if let place = continuePlace, let data = try? JSONEncoder().encode(place) {
                UserDefaults.standard.set(data, forKey: "continuePlace")
            } else {
                UserDefaults.standard.removeObject(forKey: "continuePlace")
            }
        }
    }

    /// Dynamic Type scale factor, set from ContentView's @ScaledMetric. Not saved.
    var dynamicTypeScale: Double = 1.0

    /// Font size adjusted for the system Dynamic Type setting.
    var scaledFontSize: Double { fontSize * dynamicTypeScale }

    static let fontSizeRange: ClosedRange<Double> = 16...34

    func changeFontSize(by step: Double) {
        fontSize = min(max(fontSize + step, Self.fontSizeRange.lowerBound), Self.fontSizeRange.upperBound)
    }

    init() {
        let defaults = UserDefaults.standard
        let defaultFontSize: Double = UIDevice.current.userInterfaceIdiom == .pad ? 24.0 : 20.0
        // double(forKey:) also reads a launch argument such as "-fontSize 34", which arrives as a string
        // (reader review finding 1); "as? Double" ignored it.
        let saved = defaults.object(forKey: "fontSize") != nil ? defaults.double(forKey: "fontSize") : defaultFontSize
        fontSize = min(max(saved > 0 ? saved : defaultFontSize, Self.fontSizeRange.lowerBound), Self.fontSizeRange.upperBound)
        continuePlace = defaults.data(forKey: "continuePlace").flatMap { try? JSONDecoder().decode(ContinuePlace.self, from: $0) }
    }
}
