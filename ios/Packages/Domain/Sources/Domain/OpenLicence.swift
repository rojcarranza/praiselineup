import Foundation

extension Song {
    /// A song shared under an open Creative Commons licence (CC BY 3.0 or 4.0): its credits carry the licence link. The licence forbids locking the song
    /// away, so the chart can be shared as plain text (`sharedText`).
    public var isOpenLicence: Bool { credits.contains { $0.contains("creativecommons.org/licenses/") } }

    /// The chart as ChordPro text (chords in brackets) under its title and writers, with the credits last, for the Share button of an openly licensed song.
    public var sharedText: String { ([title, artist, "", chordPro, ""] + credits).joined(separator: "\n") }
}
