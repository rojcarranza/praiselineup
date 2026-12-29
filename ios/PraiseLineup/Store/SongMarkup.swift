import Domain

/// What this person put on one song: their settings, with the chord marks and added chords in them, their typed notes and their drawings.
struct SongMarkup {
    var prefs: SongPrefs?
    var lineNotes: [LineNote] = []
    var ink: [InkLayer] = []
    /// The chart it was put on: the song it goes to next can call the same chords by another key name (`KeyedChart.key(_:on:)`).
    var chart: KeyedChart?
}

extension SavedState {
    /// `removed` is the song as this phone last knew it, for one the library no longer holds.
    func markup(on id: String, removed: Song? = nil) -> SongMarkup {
        SongMarkup(prefs: prefs[id], lineNotes: lineNotes[id] ?? [], ink: ink[id] ?? [], chart: (customSong(id) ?? removed).map(KeyedChart.init))
    }
}
