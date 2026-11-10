import SwiftUI
import Observation

enum JBAppearance: String, CaseIterable, Identifiable {
    case automatic = "Automatic", light = "Light", dark = "Dark"
    var id: String { rawValue }
    var colorScheme: ColorScheme? { switch self { case .automatic: nil; case .light: .light; case .dark: .dark } }
}

enum JBStageAppearance: String, CaseIterable, Identifiable {
    case dark = "Dark", light = "Light"
    var id: String { rawValue }
    var colorScheme: ColorScheme { self == .dark ? .dark : .light }
}

/// My part (PRD 7.3, design decision 2): what song screens and stage mode show this person.
enum JBPart: String, CaseIterable, Identifiable {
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

    var appearance: JBAppearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    var stageAppearance: JBStageAppearance { didSet { defaults.set(stageAppearance.rawValue, forKey: "stageAppearance") } }
    var smallestTextSize: Int { didSet { defaults.set(smallestTextSize, forKey: "smallestTextSize") } }
    var myPart: JBPart { didSet { defaults.set(myPart.rawValue, forKey: "myPart") } }
    /// The side Edit chart opened on last on this device (PLS-171).
    var lastEditScope: ChartEditSession.Scope { didSet { defaults.set(lastEditScope.rawValue, forKey: "lastEditScope") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = defaults.string(forKey: "appearance").flatMap(JBAppearance.init) ?? .automatic
        stageAppearance = defaults.string(forKey: "stageAppearance").flatMap(JBStageAppearance.init) ?? .dark
        let size = defaults.integer(forKey: "smallestTextSize")
        smallestTextSize = size == 0 ? Self.defaultTextSize : min(max(size, Self.minTextSize), Self.maxTextSize)
        myPart = defaults.string(forKey: "myPart").flatMap(JBPart.init) ?? .chords
        lastEditScope = defaults.string(forKey: "lastEditScope").flatMap(ChartEditSession.Scope.init) ?? .me
    }
}
