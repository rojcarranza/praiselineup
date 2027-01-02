import Domain

@testable import PraiseLineup

extension Store {
    /// A person's marks and added chords one list at a time, as on the song's chart now. Edit chart saves both at once (`setChords`).
    func setMarks(_ marks: [ChordMark], for songID: String) {
        setChords(MyChords(marks: marks, added: addedChords(songID), chart: song(songID)?.keptChart), for: songID)
    }

    func setAddedChords(_ added: [AddedChord], for songID: String) {
        setChords(MyChords(marks: marks(songID), added: added, chart: song(songID)?.keptChart), for: songID)
    }
}
