import Domain
import SwiftUI

/// Where a Getting started step goes: a tab, or a page pushed on the Sunday stack.
private struct OpenSectionKey: EnvironmentKey { static let defaultValue: @MainActor (AppSection, @escaping @MainActor () -> Void) -> Void = { _, _ in } }

extension EnvironmentValues {
    /// Shows a tab, from wherever the card sits, doing `arrive` as it goes there.
    var openSection: @MainActor (AppSection, @escaping @MainActor () -> Void) -> Void {
        get { self[OpenSectionKey.self] }
        set { self[OpenSectionKey.self] = newValue }
    }
}

/// The Getting started card on a group's home page (PLS-442): five steps for a leader, four for a member, each ticking itself. A tap on a step
/// goes to where it happens; Hide removes the card for this group and a Settings row brings it back.
struct GroupGettingStartedCard: View {
    var onRoute: (DateRoute) -> Void
    var onStage: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.openSection) private var openSection
    @State private var showWhere = false
    @State private var pickingSongbook = false

    /// Add your songs offers the Songbook too: a leader picks songs into the group's library (PLS-923).
    private var picksFromSongbook: Bool { store.account?.church != nil }

    private func title(_ step: GroupGuideStep) -> String {
        let band = store.words.isBand
        switch step {
        case .invite: return band ? String(localized: "Invite your band") : String(localized: "Invite your team")
        case .addSongs: return String(localized: "Add your songs")
        case .choosePlayers: return String(localized: "Choose who plays")
        case .planDate: return String(localized: "Plan a gig")
        case .buildSetlist: return band ? String(localized: "Build its setlist") : String(localized: "Build this Sunday's setlist")
        case .publish: return band ? String(localized: "Publish it to the band") : String(localized: "Publish it to the team")
        case .seeSchedule: return String(localized: "See when you play")
        case .openSong: return String(localized: "Open a song in the setlist")
        case .markReady: return String(localized: "Mark it ready")
        case .playStage: return String(localized: "Play it in stage mode")
        }
    }

    private func detail(_ step: GroupGuideStep) -> String {
        let band = store.words.isBand
        switch step {
        case .invite: return String(localized: "Share the invite link or the code.")
        case .addSongs:
            if picksFromSongbook { return String(localized: "Pick from the Songbook, or add your own.") }
            return String(localized: "Write a song, or import a chord sheet.")
        case .choosePlayers: return String(localized: "Fill the parts for a Sunday.")
        case .planDate: return String(localized: "Pick a date, a place and its sets.")
        case .buildSetlist: return String(localized: "Pick the songs, in order.")
        case .publish:
            return band ? String(localized: "The band sees the setlist once you publish.") : String(localized: "The team sees the setlist once you publish.")
        case .seeSchedule: return String(localized: "Your parts are on the Schedule.")
        case .openSong: return String(localized: "See the chart your leader chose.")
        case .markReady: return String(localized: "Tell your leader when you know it.")
        case .playStage: return String(localized: "Play the setlist full screen.")
        }
    }

    /// A member's step that waits for the leader's setlist says so and is not a button.
    private func waiting(_ step: GroupGuideStep) -> Bool { step.needsSetlist && !store.groupHasSetlist && !store.isGroupStepDone(step) }

    var body: some View {
        let steps = store.groupGuideSteps
        PLCard(variant: .tint, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.hasSeveralGroups ? String(localized: "Getting started in \(store.churchName)") : String(localized: "Getting started"))
                        .plText(.headline).accessibilityAddTraits(.isHeader)
                    Text("\(store.groupGuideDoneCount) of \(steps.count) done").plText(.subhead, color: PLColor.textSecondary)
                        .accessibilityIdentifier("guide-count")
                }
                .padding(.horizontal, PLSpace.s6).padding(.top, PLSpace.s6).padding(.bottom, PLSpace.s3)
                ForEach(steps) { step in
                    let done = store.isGroupStepDone(step)
                    if step == .addSongs && !done && picksFromSongbook {
                        addSongs
                    } else if waiting(step) {
                        PLListRow(title: title(step), subtitle: String(localized: "When the setlist is published"), wholeWords: true)
                            .accessibilityIdentifier("guide-\(step.rawValue)")
                    } else {
                        PLListRow(title: title(step), subtitle: detail(step), accessory: done ? .check : .chevron, wholeWords: true) { go(step) }
                            .accessibilityValue(done ? Text("Done") : Text(""))
                            .accessibilityIdentifier("guide-\(step.rawValue)")
                    }
                }
                HStack {
                    PLButton(title: "Where things are", variant: .plain, size: .sm) { showWhere = true }.accessibilityIdentifier("guide-where")
                    Spacer(minLength: 0)
                    PLButton(title: "Hide", variant: .plain, size: .sm) { store.hideGroupGuide() }.accessibilityIdentifier("guide-hide")
                }
                .padding(.horizontal, PLSpace.s4).padding(.vertical, PLSpace.s3)
            }
        }
        .plSheet(isPresented: $showWhere, detent: .large) { GroupWhereThingsSheet { showWhere = false } }
        .plForm(isPresented: $pickingSongbook, draft: store.draftKey(.form("songbook")), detent: .large, takesTyping: true) {
            SongbookPickerSheet(group: store.account?.church?.id, onClose: $0)
        }
    }

    /// Add your songs while it is still to do, with its two ways in as buttons.
    private var addSongs: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            VStack(alignment: .leading, spacing: 2) {
                PLWholeWords(title(.addSongs)).plText(.body)
                PLWholeWords(detail(.addSongs)).plText(.subhead, color: PLColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("guide-addSongs")
            FirstSongsButtons(onPick: { pickingSongbook = true }, onAddOwn: { go(.addSongs) }, idPrefix: "guide")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4)
    }

    /// A step goes to where it happens.
    private func go(_ step: GroupGuideStep) {
        switch step {
        case .invite: openSection(.team) { store.pendingMembers = true }
        case .addSongs:
            openSection(.library) {
                store.pendingAddSong = true
                store.pendingAddGroup = store.account?.church?.id
            }
        case .choosePlayers, .planDate, .seeSchedule: onRoute(.schedule)
        case .buildSetlist, .publish: onRoute(.lineupEditor(FormGroup(store)))
        case .openSong: if let first = store.lineup.first { onRoute(.song(first.id)) }
        case .markReady: if let song = store.lineup.first(where: { !store.isReady($0.id) }) ?? store.lineup.first { onRoute(.song(song.id)) }
        case .playStage: onStage()
        }
    }
}

/// One sentence about each place in the app, in the group's words.
struct GroupWhereThingsSheet: View {
    var onClose: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        let band = store.words.isBand
        PLSheetContent(title: "Where things are", onClose: onClose) {
            PLListGroup(inset: false) {
                PLListRow(
                    icon: "house", title: "Home",
                    subtitle: band
                        ? String(localized: "The next gig: who plays, the setlist and stage mode.")
                        : String(localized: "This Sunday: who plays, the setlist and stage mode."), wholeWords: true)
                PLListRow(icon: "library-big", title: "Library", subtitle: "Every song. Search, add your own and open a chart.", wholeWords: true)
                PLListRow(icon: "audio-lines", title: "Tools", subtitle: "A metronome and a tuner.", wholeWords: true)
                PLListRow(
                    icon: "users", title: "Groups",
                    subtitle: band
                        ? String(localized: "Notes, the schedule and the members of your band. Invite people here.")
                        : String(localized: "The feed, the schedule and the members of your team. Invite people here."), wholeWords: true)
                PLListRow(
                    icon: "settings", title: "Settings",
                    subtitle: "Text size, My part and Songbook. Tap your name at the top of the page, or use the sidebar on iPad.", wholeWords: true)
            }
        } footer: {
            EmptyView()
        }
        .accessibilityIdentifier("where-things-are")
    }
}
