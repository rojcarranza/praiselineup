import Foundation

/// What a new Just me player says they play on first run's "What do you play?" page (PLS-435). Each answer sets the two settings that
/// already exist, My part and the instrument of the chord diagrams; no new value is stored. Skip is not an answer and changes nothing.
enum InstrumentAnswer: String, CaseIterable, Identifiable {
    case guitar, piano, ukulele, bass, drums, vocals
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .guitar: "Guitar"
        case .piano: "Piano or keys"
        case .ukulele: "Ukulele"
        case .bass: "Bass"
        case .drums: "Drums"
        case .vocals: "Vocals"
        }
    }

    /// My part for this answer. Bass reads the chords, as a guitarist does.
    var part: PLPart {
        switch self {
        case .drums: .drums
        case .vocals: .vocals
        case .guitar, .piano, .ukulele, .bass: .chords
        }
    }

    /// The instrument of the chord diagrams; nil leaves it as it is (no bass diagrams exist, and drums and vocals show no chords).
    var diagrams: DiagramInstrument? {
        switch self {
        case .guitar: .guitar
        case .piano: .piano
        case .ukulele: .ukulele
        case .bass, .drums, .vocals: nil
        }
    }

    func apply(to settings: DisplaySettings) {
        settings.myPart = part
        if let diagrams { settings.diagramInstrument = diagrams }
    }
}
