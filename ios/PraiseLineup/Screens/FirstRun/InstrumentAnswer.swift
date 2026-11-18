import Foundation

/// What a new Just me player says they play on first run's "What do you play?" page (PLS-435). Each answer sets the two settings that
/// already exist, My part and the instrument of the chord diagrams, and the tile itself. Skip is not an answer and changes nothing.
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

    /// The tile this answer picks: Bass stays Bass (PLS-600) and opens the chords screen.
    var plays: PLPlays {
        switch self {
        case .guitar: .guitar
        case .piano: .piano
        case .ukulele: .ukulele
        case .bass: .bass
        case .drums: .drums
        case .vocals: .vocals
        }
    }

    func apply(to settings: DisplaySettings) { settings.choose(plays) }
}
