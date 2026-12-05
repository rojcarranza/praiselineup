import Foundation

/// The four steps of the Getting started card on a Just me player's Practice (PLS-435, piece 3). With a new player's first songs on
/// (PLS-923), Choose your first songs takes Add a song's place.
enum GuideStep: String, CaseIterable, Identifiable {
    case openSong, addSong, chooseSongs, buildSetlist, playStage
    var id: String { rawValue }
}

/// What the Getting started card remembers on this device. The steps that can be read from the songs and the setlist are not stored.
struct GettingStartedState: Codable, Hashable {
    var hidden: Bool?
    var openedSong: Bool?
    var playedStage: Bool?
    /// A group's card only: the person started or joined the group after the card shipped, or turned it on in Settings (PLS-442).
    var enrolled: Bool?
    /// A member's step: the Schedule was opened.
    var openedSchedule: Bool?
    /// Every step read done once, so the card stays gone for good, whatever is undone later (a setlist edited back to draft, an emptied setlist,
    /// ready marks cleared for the next date). Optional so a store saved earlier still reads.
    var finished: Bool?
}

extension ChurchStore {
    /// Whether the step has been done. Own songs and the setlist are read from what is saved; the other two were noted when they happened.
    func isDone(_ step: GuideStep) -> Bool {
        switch step {
        case .openSong: state.guide?.openedSong == true
        case .addSong: ownSongCount > 0
        // One song of their own or one Songbook song in their lists; with the Songbook switch on every Songbook song is.
        case .chooseSongs: ownSongCount > 0 || !songbookPicks.isEmpty || showStarterSongs
        case .buildSetlist: !setlistSongs.isEmpty
        case .playStage: state.guide?.playedStage == true
        }
    }

    /// The steps in the order the card lists them: Choose your first songs first while a new player's first songs are on; otherwise, with
    /// no songs in the Library, Add a song comes first.
    var guideSteps: [GuideStep] {
        if firstSongsOn { return [.chooseSongs, .openSong, .buildSetlist, .playStage] }
        return songs.isEmpty ? [.addSong, .openSong, .buildSetlist, .playStage] : [.openSong, .addSong, .buildSetlist, .playStage]
    }

    var guideDoneCount: Int { guideSteps.filter(isDone).count }

    /// The card shows for a Just me player with steps left, until they hide it.
    var showsGuide: Bool { isJustMe && state.guide?.hidden != true && state.guide?.finished != true && guideDoneCount < guideSteps.count }

    /// Settings offers the card again only while it is hidden with steps left.
    var guideIsHidden: Bool { isJustMe && state.guide?.hidden == true && state.guide?.finished != true && guideDoneCount < guideSteps.count }

    func hideGuide() { mutate { var g = $0.guide ?? GettingStartedState(); g.hidden = true; $0.guide = g } }
    func showGuide() { mutate { var g = $0.guide ?? GettingStartedState(); g.hidden = nil; $0.guide = g } }

    /// A Just me player opened a song's chart.
    func noteSongOpened(inLineup: Bool = false) {
        if isJustMe {
            guard state.guide?.openedSong != true else { return }
            mutate { var g = $0.guide ?? GettingStartedState(); g.openedSong = true; $0.guide = g }
        } else if inLineup {
            noteGroupGuide { $0.openedSong = true }
        }
    }

    /// A Just me player started stage mode on their setlist.
    func noteStageStarted() {
        if isJustMe {
            guard state.guide?.playedStage != true else { return }
            mutate { var g = $0.guide ?? GettingStartedState(); g.playedStage = true; $0.guide = g }
        } else {
            noteGroupGuide { $0.playedStage = true }
        }
    }
}
