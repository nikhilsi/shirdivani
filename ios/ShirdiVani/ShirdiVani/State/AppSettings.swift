import SwiftUI

/// Reading settings, the chosen voice, the places, the parayan running and the favorites, saved in UserDefaults
/// (spec 3.2, 3.4, 3.5, 3.7).
@Observable
class AppSettings {
    var fontSize: Double {
        didSet { UserDefaults.standard.set(fontSize, forKey: "fontSize") }
    }

    /// Settings, Highlight each word: light the word being read inside the lit sentence while a chapter plays
    /// (#716). On by default.
    var highlightWords: Bool {
        didSet { UserDefaults.standard.set(highlightWords, forKey: "highlightWords") }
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

    /// The voice chosen to read, by ID; nil until one is chosen, for the default voice. Set by the voice picker.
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

    /// The parayan running, if any (spec 3.5). One at a time.
    var parayan: Parayan? {
        didSet {
            if let parayan, let data = try? JSONEncoder().encode(parayan) {
                UserDefaults.standard.set(data, forKey: "parayan")
            } else {
                UserDefaults.standard.removeObject(forKey: "parayan")
            }
        }
    }

    private var places: PlaybackLogic.Places {
        PlaybackLogic.Places(continuePlace: continuePlace, parayanPlaces: parayanPlaces)
    }

    /// The place a play writes to (PlaybackLogic.PlaceTarget).
    func place(for target: PlaybackLogic.PlaceTarget) -> ContinuePlace? {
        places.place(for: target)
    }

    /// Moves only the target's place (PlaybackLogic.Places), and saves only what changed.
    func setPlace(_ place: ContinuePlace?, for target: PlaybackLogic.PlaceTarget) {
        var changed = places
        changed.set(place, for: target)
        if changed.continuePlace != continuePlace { continuePlace = changed.continuePlace }
        if changed.parayanPlaces != parayanPlaces { parayanPlaces = changed.parayanPlaces }
    }

    /// A family recording replaced or removed: its places pick up by unit (PlaybackLogic.Places.forgetSeconds).
    func forgetSeconds(voice: String, chapter: String) {
        var changed = places
        changed.forgetSeconds(voice: voice, chapter: chapter)
        if changed.continuePlace != continuePlace { continuePlace = changed.continuePlace }
        if changed.parayanPlaces != parayanPlaces { parayanPlaces = changed.parayanPlaces }
    }

    /// Start a parayan (spec 3.5). It replaces any parayan running, and the old one's place goes with it.
    func startParayan(_ schedule: ParayanSchedule, start: Date) {
        parayanPlaces = [:]
        parayan = Parayan(id: UUID().uuidString, schedule: schedule, start: ParayanLogic.dayString(start))
    }

    /// Stop the parayan running: its days done and its place are forgotten.
    func stopParayan() {
        parayan = nil
        parayanPlaces = [:]
    }

    /// Mark read: today is done (spec 3.5). The parayan's place goes too, so the next day starts at its top, even
    /// on Thursday to Thursday, where day 8 reads day 7's last reading again.
    func markParayanDayRead(days: [ParayanDay]) {
        guard let p = parayan else { return }
        parayan = ParayanLogic.markRead(p, days: days)
        setPlace(nil, for: .parayan(p.id))
    }

    /// Undo the most recent day done (ParayanLogic.undoLastDay). The parayan's place stays as it is.
    func undoParayanDay() {
        guard let p = parayan else { return }
        parayan = ParayanLogic.undoLastDay(p)
    }

    /// Favorite sentences by unit ID, the newest first (spec 3.7; FavoritesLogic).
    var favoriteUnits: [String] {
        didSet { FavoritesLogic.save(favoriteUnits, to: .standard) }
    }

    func isFavorite(_ id: String) -> Bool { favoriteUnits.contains(id) }

    func toggleFavorite(_ id: String) {
        favoriteUnits = FavoritesLogic.toggled(favoriteUnits, id)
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
        // bool(forKey:) also reads "-highlightWords NO", which arrives as a string; "as? Bool" ignored it (#716
        // and #717 review, finding 6). Unset means on.
        highlightWords = defaults.object(forKey: "highlightWords") != nil ? defaults.bool(forKey: "highlightWords") : true
        parayanPlaces = defaults.data(forKey: "parayanPlaces")
            .flatMap { try? JSONDecoder().decode([String: ContinuePlace].self, from: $0) } ?? [:]
        parayan = defaults.data(forKey: "parayan").flatMap { try? JSONDecoder().decode(Parayan.self, from: $0) }
        favoriteUnits = FavoritesLogic.load(from: defaults)
    }
}
