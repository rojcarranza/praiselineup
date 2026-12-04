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
        case .chooseSongs: String(localized: "Choose your first songs")
        case .buildSetlist: String(localized: "Build a setlist")
        case .playStage: String(localized: "Play it in stage mode")
        }
    }

    private func detail(_ step: GuideStep) -> String {
        switch step {
        case .openSong: String(localized: "See a chart in the Library.")
        case .addSong: String(localized: "Paste chords and lyrics, or import a file.")
        case .chooseSongs: String(localized: "Pick from the Songbook, or add one of your own.")
        case .buildSetlist: String(localized: "Pick the songs you play, in order.")
        case .playStage: String(localized: "Play your setlist full screen.")
        }
    }

    /// Step one while it is still to do (PLS-923): its two ways in are buttons, so the step itself is not one.
    private var chooseSongs: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            VStack(alignment: .leading, spacing: 2) {
                // Two texts, as a list row's title and subtitle are: on the iPad, the audit's Dynamic Type check read the two combined into
                // one element as text it could not place.
                PLWholeWords(title(.chooseSongs)).plText(.body).accessibilityIdentifier("guide-chooseSongs")
                PLWholeWords(detail(.chooseSongs)).plText(.subhead, color: PLColor.textSecondary)
            }
            FirstSongsButtons(onPick: { onStep(.chooseSongs) }, onAddOwn: { onStep(.addSong) }, idPrefix: "guide")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4)
    }

    var body: some View {
        PLCard(variant: .tint, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Getting started").plText(.headline).accessibilityAddTraits(.isHeader)
                    Text("\(store.guideDoneCount) of \(store.guideSteps.count) done").plText(.subhead, color: PLColor.textSecondary)
                        .accessibilityIdentifier("guide-count")
                }
                .padding(.horizontal, PLSpace.s6).padding(.top, PLSpace.s6).padding(.bottom, PLSpace.s3)
                ForEach(store.guideSteps) { step in
                    let done = store.isDone(step)
                    if step == .chooseSongs && !done {
                        chooseSongs
                    } else {
                        PLListRow(title: title(step), subtitle: detail(step), accessory: done ? .check : .chevron, wholeWords: true) { onStep(step) }
                            .accessibilityValue(done ? Text("Done") : Text(""))
                            .accessibilityIdentifier("guide-\(step.rawValue)")
                    }
                }
                // With a new player's first songs on, the Songbook is picked from instead: this button would put every Songbook song in every list.
                if !store.firstSongsOn && store.songs.isEmpty && !store.showStarterSongs {
                    PLButton(title: "Turn on Songbook", variant: .tinted, full: true) { Task { await account.setStarterSongs(true) } }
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
                PLListRow(icon: "audio-lines", title: "Tools", subtitle: "A metronome and a tuner.", wholeWords: true)
                PLListRow(icon: "users", title: "Groups", subtitle: "Start a band or a church team, or join one with a code.", wholeWords: true)
                PLListRow(icon: "settings", title: "Settings", subtitle: "Text size, My part and Songbook. Tap your name at the top of Practice, or use the sidebar on iPad.", wholeWords: true)
            }
        } footer: {
            EmptyView()
        }
        .accessibilityIdentifier("where-things-are")
    }
}
