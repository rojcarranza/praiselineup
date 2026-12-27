import Domain

/// What this person put on one song: their settings, with the chord marks and added chords in them, their typed notes and their drawings.
struct SongMarkup {
    var prefs: SongPrefs?
    var lineNotes: [LineNote] = []
    var ink: [InkLayer] = []
}

extension SavedState {
    func markup(on id: String) -> SongMarkup {
        SongMarkup(prefs: prefs[id], lineNotes: lineNotes[id] ?? [], ink: ink[id] ?? [])
    }
}
