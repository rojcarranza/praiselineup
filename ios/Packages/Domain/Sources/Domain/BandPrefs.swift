import Foundation
import PracticeAudio

/// What a person chose for the backing band on one song (PLS-489), kept on this device with the rest of their song settings and never changing the team's song.
public struct BandPrefs: Codable, Hashable, Sendable {
    /// The band plays with the click.
    public var on = false
    /// nil starts with the style that fits the time signature and tempo.
    public var style: BandStyle?
    /// nil follows My part: a drummer's band starts without drums, anyone else's with them.
    public var drums: Bool?
    public var bass: Bool?
    public var pad: Bool?

    /// The players that sound; `drummer` is whether My part is Drums.
    public func parts(drummer: Bool) -> BandParts {
        var parts: BandParts = []
        if drums ?? !drummer { parts.insert(.drums) }
        if bass ?? true { parts.insert(.bass) }
        if pad ?? true { parts.insert(.pad) }
        return parts
    }

    public init(on: Bool = false, style: BandStyle? = nil, drums: Bool? = nil, bass: Bool? = nil, pad: Bool? = nil) {
        self.on = on
        self.style = style
        self.drums = drums
        self.bass = bass
        self.pad = pad
    }
}
