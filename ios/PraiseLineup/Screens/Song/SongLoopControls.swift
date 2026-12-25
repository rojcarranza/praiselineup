import Domain
import SwiftUI

/// The offer, or the panel while a loop plays, over the chart on the dock's side (PLS-751). `PracticeLoop` decides; this draws what it says.
struct SongLoopControls: View {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    /// How the panel leaves: toward the dock's edge, or with a fade where the person asked for less motion.
    let transition: AnyTransition
    @Binding var sheet: SongSheet?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let model = click.model
        switch model.practiceLoop.state {
        case .off:
            EmptyView()
        case .offered(let section):
            LoopOffer(name: click.loopName(section, song)) { click.apply(model.handle(.loop), song) }
                .frame(maxWidth: .infinity)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
        case .looping(let section, let passes, let ladder):
            LoopPanel(
                name: click.loopName(section, song), passes: passes, bpm: click.metronome.bpm, target: song.bpm, ladder: ladder,
                onClose: { click.endPracticeLoop(song) },
                onLadder: { on in click.apply(model.handle(.ladder(on: on, target: song.bpm, saved: prefs.practiceBpm)), song) },
                onAgain: { model.handle(.again) },
                onSettings: { sheet = .ladder }
            )
            // A page-turner pedal holds the tempo for one more pass, as Again does; only while no sheet takes the keys.
            .background { if sheet == nil, ladder != nil { StageKeyCatcher { _ in model.handle(.again) }.frame(width: 1, height: 1) } }
            .transition(transition)
        }
    }
}

/// The tempo ladder's start and step sheet.
struct SongLadderSheet: View {
    let song: Song
    let click: SongClick
    let onClose: () -> Void

    var body: some View {
        if let ladder = click.model.practiceLoop.ladder {
            LadderSheet(
                ladder: ladder, onStart: { click.apply(click.model.handle(.setStart($0)), song) },
                onStep: { click.apply(click.model.handle(.setStep($0)), song) }, onClose: onClose)
        }
    }
}
