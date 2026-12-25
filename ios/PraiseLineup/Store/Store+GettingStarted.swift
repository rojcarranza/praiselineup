import Domain
import Foundation

extension Store {
    /// Whether the step has been done. Own songs and the setlist are read from what is saved; the other two were noted when they happened.
    func isDone(_ step: GuideStep) -> Bool {
        switch step {
        case .openSong: contentState.guide.openedSong == true
        case .addSong: ownSongCount > 0
        // One song of their own or one Songbook song in their lists; with the Songbook switch on every Songbook song is.
        case .chooseSongs: ownSongCount > 0 || !songbookPicks.isEmpty || showStarterSongs
        case .buildSetlist: !setlistSongs.isEmpty
        case .playStage: contentState.guide.playedStage == true
        }
    }

    /// The steps in the order the card lists them: Choose your first songs comes first (PLS-923).
    var guideSteps: [GuideStep] { [.chooseSongs, .openSong, .buildSetlist, .playStage] }

    var guideDoneCount: Int { guideSteps.filter(isDone).count }

    /// The card shows for a Just me player with steps left, until they hide it.
    var showsGuide: Bool { isJustMe && contentState.guide.hidden != true && contentState.guide.finished != true && guideDoneCount < guideSteps.count }

    /// Settings offers the card again only while it is hidden with steps left.
    var guideIsHidden: Bool { isJustMe && contentState.guide.hidden == true && contentState.guide.finished != true && guideDoneCount < guideSteps.count }

    func hideGuide() {
        mutate {
            var g = $0.guide
            g.hidden = true
            $0.guide = g
        }
    }
    func showGuide() {
        mutate {
            var g = $0.guide
            g.hidden = nil
            $0.guide = g
        }
    }

    /// A Just me player opened a song's chart.
    func noteSongOpened(inLineup: Bool = false) {
        if isJustMe {
            guard state.guide.openedSong != true else { return }
            mutate {
                var g = $0.guide
                g.openedSong = true
                $0.guide = g
            }
        } else if inLineup {
            noteGroupGuide { $0.openedSong = true }
        }
    }

    /// A Just me player started stage mode on their setlist.
    func noteStageStarted() {
        if isJustMe {
            guard state.guide.playedStage != true else { return }
            mutate {
                var g = $0.guide
                g.playedStage = true
                $0.guide = g
            }
        } else {
            noteGroupGuide { $0.playedStage = true }
        }
    }
}
