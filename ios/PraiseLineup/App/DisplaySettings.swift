import ChordDiagrams
import Observation
import SwiftUI

enum PLAppearance: String, CaseIterable, Identifiable {
    case automatic = "Automatic"
    case light = "Light"
    case dark = "Dark"
    var id: String { rawValue }
    var colorScheme: ColorScheme? {
        switch self {
        case .automatic: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Stage mode's look (PLS-666): the app's own Appearance unless this person chose dark or light for the stage.
enum PLStageAppearance: String, CaseIterable, Identifiable {
    case sameAsApp = "Same as app"
    case dark = "Dark"
    case light = "Light"
    var id: String { rawValue }

    /// The scheme stage mode forces, or nil to leave the app's own alone: Same as app on Automatic follows iOS live, so the stage
    /// sets no scheme of its own.
    func colorScheme(appearance: PLAppearance) -> ColorScheme? {
        switch self {
        case .sameAsApp: appearance.colorScheme
        case .dark: .dark
        case .light: .light
        }
    }
}

/// My part (PRD 7.3, design decision 2): what song screens and stage mode show this person.
enum PLPart: String, CaseIterable, Identifiable {
    case chords = "Chords"
    case drums = "Drums"
    case vocals = "Vocals"
    var id: String { rawValue }
}

/// What a person plays (PLS-600): the seven tiles under My part. Each one opens one of the three screens `PLPart` names; `PLPart` stays the
/// value song screens and stage mode read, so nothing there changes.
enum PLPlays: String, CaseIterable, Identifiable {
    case guitar = "Guitar"
    case piano = "Piano or keys"
    case ukulele = "Ukulele"
    case bass = "Bass"
    case drums = "Drums"
    case vocals = "Vocals"
    case songLeader = "Song leader"
    var id: String { rawValue }

    /// The tiles a person sees: Song leader is for church groups, or for a person who already chose it.
    static func listed(inChurch: Bool, current: PLPlays) -> [PLPlays] {
        allCases.filter { $0 != .songLeader || inChurch || current == .songLeader }
    }

    /// The screen this part opens; a song leader's depends on what they hold.
    func screen(holds: PLLeaderHolds) -> PLPart {
        switch self {
        case .guitar, .piano, .ukulele, .bass: .chords
        case .drums: .drums
        case .vocals: .vocals
        case .songLeader: holds.screen
        }
    }

    /// The chord diagrams this part sets; nil leaves them as they are (there are no bass diagrams, and drums and vocals show no chords).
    func diagrams(holds: PLLeaderHolds) -> DiagramInstrument? {
        switch self {
        case .guitar: .guitar
        case .piano: .piano
        case .ukulele: .ukulele
        case .songLeader: holds.diagrams
        case .bass, .drums, .vocals: nil
        }
    }

    /// The tile a saved My part and chord diagrams carry over to: Chords is Guitar, or Piano or keys, or Ukulele by the saved diagrams.
    static func carriedOver(part: PLPart, diagrams: DiagramInstrument) -> PLPlays {
        switch part {
        case .drums: .drums
        case .vocals: .vocals
        case .chords:
            switch diagrams {
            case .guitar: .guitar
            case .piano: .piano
            case .ukulele: .ukulele
            }
        }
    }
}

/// What a song leader holds while leading (PLS-600, the captain: most hold an instrument, commonly guitar or keys).
enum PLLeaderHolds: String, CaseIterable, Identifiable {
    case guitar = "Guitar"
    case keys = "Keys"
    case drums = "Drums"
    case voice = "Voice"
    var id: String { rawValue }

    var screen: PLPart {
        switch self {
        case .guitar, .keys: .chords
        case .drums: .drums
        case .voice: .vocals
        }
    }
    var diagrams: DiagramInstrument? {
        switch self {
        case .guitar: .guitar
        case .keys: .piano
        case .drums, .voice: nil
        }
    }
}

/// Display preferences saved on the device.
@Observable
final class DisplaySettings {
    static let minTextSize = 12
    static let maxTextSize = 20
    static let defaultTextSize = Int(DesignTokens.chart["chart-size-min"]!)

    private let defaults: UserDefaults

    var appearance: PLAppearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    /// A new key: the old "stageAppearance" saved Dark on any tap, so a saved Dark cannot be told from the old default and is not carried over.
    static let stageKey = "stageLook"
    var stageAppearance: PLStageAppearance { didSet { defaults.set(stageAppearance.rawValue, forKey: Self.stageKey) } }
    /// The light mode theme (`PLLightTheme.all`); dark mode ignores it. Changing it recolors every screen at once.
    var lightTheme: String {
        didSet {
            defaults.set(lightTheme, forKey: "lightTheme")
            PLLightThemeState.shared.id = lightTheme
        }
    }
    var smallestTextSize: Int { didSet { defaults.set(smallestTextSize, forKey: "smallestTextSize") } }
    var myPart: PLPart { didSet { defaults.set(myPart.rawValue, forKey: "myPart") } }
    /// The tile last picked and what a song leader holds (PLS-600). Only read through `plays`, which ignores a tile whose screen is no longer `myPart`.
    private var pickedPlays: PLPlays? { didSet { defaults.set(pickedPlays?.rawValue, forKey: "myPartPlays") } }
    private(set) var leaderHolds: PLLeaderHolds { didSet { defaults.set(leaderHolds.rawValue, forKey: "myPartLeaderHolds") } }
    /// The side Edit chart opened on last on this device (PLS-171).
    var lastEditScope: ChartEditSession.Scope { didSet { defaults.set(lastEditScope.rawValue, forKey: "lastEditScope") } }
    /// The instrument a tapped chord and the diagram strip show (PLS-332), chosen in the chord sheet.
    var diagramInstrument: DiagramInstrument { didSet { defaults.set(diagramInstrument.rawValue, forKey: "diagramInstrument") } }
    /// The song order strip above every chart and in stage mode (PLS-750), on until this person turns it off in Display.
    var showSongOrder: Bool { didSet { defaults.set(showSongOrder, forKey: "songOrder") } }

    /// What this person plays. A saved My part from before the tiles, or one set by a launch argument, carries over by `PLPlays.carriedOver`.
    var plays: PLPlays {
        if let pickedPlays, pickedPlays.screen(holds: leaderHolds) == myPart { return pickedPlays }
        return .carriedOver(part: myPart, diagrams: diagramInstrument)
    }

    /// The one move for a tile: sets My part and, for Guitar, Piano or keys, Ukulele and a leader who holds one, the chord diagrams.
    func choose(_ plays: PLPlays, holds: PLLeaderHolds? = nil) {
        if let holds { leaderHolds = holds }
        pickedPlays = plays
        myPart = plays.screen(holds: leaderHolds)
        if let diagrams = plays.diagrams(holds: leaderHolds) { diagramInstrument = diagrams }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = defaults.string(forKey: "appearance").flatMap(PLAppearance.init) ?? .automatic
        stageAppearance = defaults.string(forKey: Self.stageKey).flatMap(PLStageAppearance.init) ?? .sameAsApp
        let theme = PLLightTheme.resolved(defaults.string(forKey: "lightTheme")).id
        lightTheme = theme
        PLLightThemeState.shared.id = theme
        let size = defaults.integer(forKey: "smallestTextSize")
        smallestTextSize = size == 0 ? Self.defaultTextSize : min(max(size, Self.minTextSize), Self.maxTextSize)
        myPart = defaults.string(forKey: "myPart").flatMap(PLPart.init) ?? .chords
        pickedPlays = defaults.string(forKey: "myPartPlays").flatMap(PLPlays.init)
        leaderHolds = defaults.string(forKey: "myPartLeaderHolds").flatMap(PLLeaderHolds.init) ?? .guitar
        lastEditScope = defaults.string(forKey: "lastEditScope").flatMap(ChartEditSession.Scope.init) ?? .me
        diagramInstrument = defaults.string(forKey: "diagramInstrument").flatMap(DiagramInstrument.init) ?? .guitar
        showSongOrder = defaults.object(forKey: "songOrder") == nil || defaults.bool(forKey: "songOrder")
    }

    /// The keys of what this person plays: My part, the tile, what a song leader holds and the chord diagrams, which `plays` reads.
    private static let playsKeys = ["myPart", "myPartPlays", "myPartLeaderHolds", "diagramInstrument"]

    /// Every key a choice is kept under, the old "stageAppearance" included: no longer read, but still the person's.
    private static let keys = ["appearance", stageKey, "stageAppearance", "lightTheme", "smallestTextSize", "lastEditScope", "songOrder"] + playsKeys

    /// A launch from an empty store (`-plResetStore`, the UI tests) forgets what this person plays, as it forgets the tuner's own choice, so the
    /// tuner and the chord sheet start on the guitar whatever an earlier test on the simulator picked. Settings read afterwards see a new
    /// install's part; launch arguments still choose one, since `removeObject` leaves UserDefaults' argument domain alone.
    static func forgetPlays(in defaults: UserDefaults = .standard) {
        for key in playsKeys { defaults.removeObject(forKey: key) }
    }

    /// This device is erased (`DeviceErase`): every choice goes back to what a new install starts with, on screen at once, and none is kept.
    func forget() {
        for key in Self.keys { defaults.removeObject(forKey: key) }
        // A settings read with nothing kept takes each fallback as a launch does.
        let fresh = DisplaySettings(defaults: defaults)
        appearance = fresh.appearance
        stageAppearance = fresh.stageAppearance
        lightTheme = fresh.lightTheme
        smallestTextSize = fresh.smallestTextSize
        myPart = fresh.myPart
        pickedPlays = fresh.pickedPlays
        leaderHolds = fresh.leaderHolds
        lastEditScope = fresh.lastEditScope
        diagramInstrument = fresh.diagramInstrument
        showSongOrder = fresh.showSongOrder
        // Each assignment wrote its value back; a new install keeps none.
        for key in Self.keys { defaults.removeObject(forKey: key) }
    }
}
