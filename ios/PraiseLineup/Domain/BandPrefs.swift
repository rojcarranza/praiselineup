import Foundation
import PracticeAudio

/// What a person chose for the backing band on one song (PLS-489), kept on this device with the rest of their song settings and never changing the team's song.
struct BandPrefs: Codable, Hashable {
    /// The band plays with the click.
    var on = false
    /// nil starts with the style that fits the time signature and tempo.
    var style: BandStyle?
    /// nil follows My part: a drummer's band starts without drums, anyone else's with them.
    var drums: Bool?
    var bass: Bool?
    var pad: Bool?

    /// The players that sound; `drummer` is whether My part is Drums.
    func parts(drummer: Bool) -> BandParts {
        var parts: BandParts = []
        if drums ?? !drummer { parts.insert(.drums) }
        if bass ?? true { parts.insert(.bass) }
        if pad ?? true { parts.insert(.pad) }
        return parts
    }
}
