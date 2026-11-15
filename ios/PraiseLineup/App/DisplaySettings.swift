import SwiftUI
import Observation

enum PLAppearance: String, CaseIterable, Identifiable {
    case automatic = "Automatic", light = "Light", dark = "Dark"
    var id: String { rawValue }
    var colorScheme: ColorScheme? { switch self { case .automatic: nil; case .light: .light; case .dark: .dark } }
}

enum PLStageAppearance: String, CaseIterable, Identifiable {
    case dark = "Dark", light = "Light"
    var id: String { rawValue }
    var colorScheme: ColorScheme { self == .dark ? .dark : .light }
}

/// My part (PRD 7.3, design decision 2): what song screens and stage mode show this person.
enum PLPart: String, CaseIterable, Identifiable {
    case chords = "Chords", drums = "Drums", vocals = "Vocals"
    var id: String { rawValue }
}

/// Display preferences saved on the device.
@Observable
final class DisplaySettings {
    static let minTextSize = 12
    static let maxTextSize = 20
    static let defaultTextSize = Int(DesignTokens.chart["chart-size-min"]!)

    private let defaults: UserDefaults

    var appearance: PLAppearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    var stageAppearance: PLStageAppearance { didSet { defaults.set(stageAppearance.rawValue, forKey: "stageAppearance") } }
    /// The light mode theme (`PLLightTheme.all`); dark mode ignores it. Changing it recolors every screen at once.
    var lightTheme: String {
        didSet { defaults.set(lightTheme, forKey: "lightTheme"); PLLightThemeState.shared.id = lightTheme }
    }
    var smallestTextSize: Int { didSet { defaults.set(smallestTextSize, forKey: "smallestTextSize") } }
    var myPart: PLPart { didSet { defaults.set(myPart.rawValue, forKey: "myPart") } }
    /// The side Edit chart opened on last on this device (PLS-171).
    var lastEditScope: ChartEditSession.Scope { didSet { defaults.set(lastEditScope.rawValue, forKey: "lastEditScope") } }
    /// The instrument a tapped chord and the diagram strip show (PLS-332), chosen in the chord sheet.
    var diagramInstrument: DiagramInstrument { didSet { defaults.set(diagramInstrument.rawValue, forKey: "diagramInstrument") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = defaults.string(forKey: "appearance").flatMap(PLAppearance.init) ?? .automatic
        stageAppearance = defaults.string(forKey: "stageAppearance").flatMap(PLStageAppearance.init) ?? .dark
        let theme = PLLightTheme.resolved(defaults.string(forKey: "lightTheme")).id
        lightTheme = theme
        PLLightThemeState.shared.id = theme
        let size = defaults.integer(forKey: "smallestTextSize")
        smallestTextSize = size == 0 ? Self.defaultTextSize : min(max(size, Self.minTextSize), Self.maxTextSize)
        myPart = defaults.string(forKey: "myPart").flatMap(PLPart.init) ?? .chords
        lastEditScope = defaults.string(forKey: "lastEditScope").flatMap(ChartEditSession.Scope.init) ?? .me
        diagramInstrument = defaults.string(forKey: "diagramInstrument").flatMap(DiagramInstrument.init) ?? .guitar
    }
}
