import SwiftUI

/// The Getting started card at the top of a Just me player's Practice (PLS-435, piece 3): four steps that tick themselves.
/// A tap on a step goes to where it happens; Hide removes the card and a Settings row brings it back.
struct GettingStartedCard: View {
    var onStep: (GuideStep) -> Void
    var onWhere: () -> Void
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account

    private func title(_ step: GuideStep) -> String {
        switch step {
        case .openSong: String(localized: "Open a song")
        case .addSong: String(localized: "Add a song of your own")
        case .buildSetlist: String(localized: "Build a setlist")
        case .playStage: String(localized: "Play it in stage mode")
        }
    }

    private func detail(_ step: GuideStep) -> String {
        switch step {
        case .openSong: String(localized: "See a chart in the Library.")
        case .addSong: String(localized: "Paste chords and lyrics, or import a file.")
        case .buildSetlist: String(localized: "Pick the songs you play, in order.")
        case .playStage: String(localized: "Play your setlist full screen.")
        }
    }

    var body: some View {
        PLCard(variant: .tint, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Getting started").plText(.headline).accessibilityAddTraits(.isHeader)
                    Text("\(store.guideDoneCount) of \(GuideStep.allCases.count) done").plText(.subhead, color: PLColor.textSecondary)
                        .accessibilityIdentifier("guide-count")
                }
                .padding(.horizontal, PLSpace.s6).padding(.top, PLSpace.s6).padding(.bottom, PLSpace.s3)
                ForEach(store.guideSteps) { step in
                    let done = store.isDone(step)
                    PLListRow(title: title(step), subtitle: detail(step), accessory: done ? .check : .chevron, wholeWords: true) { onStep(step) }
                        .accessibilityValue(done ? Text("Done") : Text(""))
                        .accessibilityIdentifier("guide-\(step.rawValue)")
                }
                if store.songs.isEmpty && !store.showStarterSongs {
                    PLButton(title: "Turn on starter songs", variant: .tinted, full: true) { Task { await account.setStarterSongs(true) } }
                        .padding(.horizontal, PLSpace.s6).padding(.top, PLSpace.s3)
                        .accessibilityIdentifier("guide-starter-songs")
                }
                HStack {
                    PLButton(title: "Where things are", variant: .plain, size: .sm, action: onWhere).accessibilityIdentifier("guide-where")
                    Spacer(minLength: 0)
                    PLButton(title: "Hide", variant: .plain, size: .sm) { store.hideGuide() }.accessibilityIdentifier("guide-hide")
                }
                .padding(.horizontal, PLSpace.s4).padding(.vertical, PLSpace.s3)
            }
        }
    }
}

/// One sentence about each place in the app, for a Just me player.
struct WhereThingsSheet: View {
    var onClose: () -> Void

    var body: some View {
        PLSheetContent(title: "Where things are", onClose: onClose) {
            PLListGroup(inset: false) {
                PLListRow(icon: "sun", title: "Practice", subtitle: "Your songs to keep practising, your setlist and stage mode.", wholeWords: true)
                PLListRow(icon: "library-big", title: "Library", subtitle: "Every song. Search, add your own and open a chart.", wholeWords: true)
                PLListRow(icon: "audio-lines", title: "Tools", subtitle: "A metronome, a tuner and a player for your own audio.", wholeWords: true)
                PLListRow(icon: "users", title: "Groups", subtitle: "Start a band or a church team, or join one with a code.", wholeWords: true)
                PLListRow(icon: "settings", title: "Settings", subtitle: "Text size, My part and Starter songs. Tap your name at the top of Practice, or use the sidebar on iPad.", wholeWords: true)
            }
        } footer: {
            EmptyView()
        }
        .accessibilityIdentifier("where-things-are")
    }
}
