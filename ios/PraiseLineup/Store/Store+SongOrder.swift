import ChordKit
import Domain
import Foundation

extension Store {
    /// Saves the team's order of a song as its chart's play order, kept as a version of the song as any chart edit is (`saveEdited`). The
    /// order is checked against the song as it is now, which a sync may have changed since the sheet opened on `opened`: false when it no
    /// longer fits, and when a teammate changed the order meanwhile, which this one would replace unseen.
    /// `overRecording` is set when the sheet opened on the order a recording sings, which the person may leave for the written one.
    @discardableResult func saveSongOrder(_ order: [String], for id: String, openedOn opened: ChordProSong, overRecording: Bool = false) -> Bool {
        let saved = inEndedGroup(ofSong: id) { $0.saveSongOrder(order, for: id, openedOn: opened, overRecording: overRecording) }
        if let saved { return saved }
        guard var song = song(id) else { return false }
        let sections = song.chart.sections
        guard song.chart.order == opened.order, SongOrder.written(sections) == SongOrder.written(opened.sections) else { return false }
        guard ChordTiming.isOrderable(sections), sections.fitting(order) != nil else { return false }
        let text = SongOrder.setting(order, in: song.chordPro, overRecording: overRecording)
        guard text != song.chordPro else { return true }
        song.chordPro = text
        saveEdited(song)
        return true
    }
}
