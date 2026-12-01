import SwiftUI

/// Reading settings, the chosen voice and the places, saved in UserDefaults (spec 3.2, 3.4). The voice picker and
/// the parayan screens arrive with their steps; the player already reads and writes these.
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

    /// The voice chosen to read, by ID; nil for the default voice. The picker arrives in step 7 (#683).
    var voice: String? {
        didSet { UserDefaults.standard.set(voice, forKey: "voice") }
    }

    /// Each running parayan's own place, by the parayan's ID (spec 3.4, 3.5; step 8, #684). A parayan day
    /// moves its own place, not Continue.
    var parayanPlaces: [String: ContinuePlace] {
        didSet {
            if let data = try? JSONEncoder().encode(parayanPlaces) {
                UserDefaults.standard.set(data, forKey: "parayanPlaces")
            }
        }
    }

    /// The place a play writes to (PlaybackLogic.PlaceTarget).
    func place(for target: PlaybackLogic.PlaceTarget) -> ContinuePlace? {
        switch target {
        case .continueReading: continuePlace
        case .parayan(let id): parayanPlaces[id]
        case .nowhere: nil
        }
    }

    func setPlace(_ place: ContinuePlace?, for target: PlaybackLogic.PlaceTarget) {
        switch target {
        case .continueReading:
            if continuePlace != place { continuePlace = place }
        case .parayan(let id):
            if parayanPlaces[id] != place { parayanPlaces[id] = place }
        case .nowhere:
            break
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
        voice = defaults.string(forKey: "voice")
        parayanPlaces = defaults.data(forKey: "parayanPlaces")
            .flatMap { try? JSONDecoder().decode([String: ContinuePlace].self, from: $0) } ?? [:]
    }
}
