import Foundation
import PracticeAudio

extension Tuner {
    /// Starts on the instrument the person plays (My part), until they pick one themselves.
    func adoptPart(_ plays: PLPlays) {
        guard TunerChoice.stored() == nil else { return }
        use(.starting(for: plays))
    }
}

extension TunerKind {
    /// The tuner a person starts on: what they play under My part. Anything but a bass or a ukulele starts on a guitar, the common case.
    static func starting(for plays: PLPlays) -> TunerKind {
        switch plays {
        case .bass: .bass4
        case .ukulele: .ukulele
        default: .acousticGuitar
        }
    }
}
