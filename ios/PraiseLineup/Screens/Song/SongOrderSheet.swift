import ChordKit
import Domain
import SwiftUI

/// The order a song is played in, one row for each time a section is played (PLS-750, design `components/SongOrder`). Someone who may change
/// the team's chart drags the rows, adds a section again, takes out an extra time of one or goes back to the written order, and saves it as
/// the chart's play order for everyone; anyone else reads it, with a line saying why they cannot change it.
struct SongOrderSheet: View {
    /// Whose order it is when the team set one: "The team's order" or "The band's order". Kept from when the sheet opened: once the song's
    /// group is gone, the page reads the words of the group that is open.
    @State private var teamOrder: String
    /// Why this person cannot change the order here; nil when they can.
    let readOnly: String?
    /// Saves the order, given the chart the sheet opened on; false when the chart changed under the sheet, so the order no longer fits it or
    /// would replace one a teammate set meanwhile.
    var onSave: ([String], ChordProSong) -> Bool
    var onClose: () -> Void
    /// The sheet opened on the order a recording sings, not the chart's own: it is headed so until the person changes it.
    let fromRecording: Bool
    @Drafted private var sitting: Sitting
    @Environment(\.plSheetLock) private var lock
    @State private var failed = false

    private struct Sitting {
        var draft: SongOrderDraft
        /// The chart the sheet opened on, since the page draws the sheet again with the newer one when a sync brings it.
        let opened: ChordProSong
    }
    private var draft: SongOrderDraft {
        get { sitting.draft }
        nonmutating set { sitting.draft = newValue }
    }

    /// `chart` is the song's saved chart, which Back to written order and Add a section read; `timed` is the chart as the click plays it while
    /// a recording times the song, whose order the sheet opens on when it differs from the saved chart's own.
    init(
        chart: ChordProSong, timed: ChordProSong, teamOrder: String, readOnly: String?, onSave: @escaping ([String], ChordProSong) -> Bool,
        onClose: @escaping () -> Void
    ) {
        _teamOrder = State(initialValue: teamOrder)
        let opening = SongOrder.opening(saved: chart, timed: timed)
        fromRecording = opening.fromRecording
        self.readOnly = readOnly
        self.onSave = onSave
        self.onClose = onClose
        _sitting = Drafted(
            wrappedValue: Sitting(draft: SongOrderDraft(saved: opening.order, written: SongOrder.written(chart.sections)), opened: chart), "order",
            isWork: \.draft.changed)
    }

    private var editable: Bool { readOnly == nil }

    private var sourceLine: String {
        if fromRecording, draft.order == draft.saved { return String(localized: "As the recording sings it") }
        return draft.isWritten ? String(localized: "As the song is written") : teamOrder
    }

    var body: some View {
        PLSheetContent(title: "Song order", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                Text(sourceLine).plText(.footnote, color: PLColor.textSecondary).accessibilityIdentifier("song-order-source")
                rows
                if editable {
                    PLFlowLayout(alignment: .center, spacing: PLSpace.s3, lineSpacing: PLSpace.s3) {
                        Menu {
                            ForEach(draft.sections, id: \.self) { name in
                                Button {
                                    draft.add(name)
                                } label: {
                                    Text(verbatim: name)
                                }
                            }
                        } label: {
                            // PLButton's tinted look; a Menu needs a label, not a button of its own.
                            HStack(spacing: PLButtonSize.md.gap) {
                                PLIcon(name: "plus", size: PLButtonSize.md.icon, color: PLColor.accentSoftText)
                                Text("Add a section").font(PLFont.sans(600, PLButtonSize.md.font, relativeTo: .body)).tracking(-0.17)
                            }
                            .foregroundStyle(PLColor.accentSoftText)
                            .padding(.horizontal, PLButtonSize.md.padding).frame(minHeight: PLButtonSize.md.height)
                            .background(PLColor.accentSoft, in: Capsule())
                        }
                        .accessibilityIdentifier("song-order-add")
                        PLButton(title: "Back to written order", variant: .secondary, icon: "rotate-ccw") { draft.backToWritten() }
                            .disabled(draft.isWritten)
                            .accessibilityIdentifier("song-order-written")
                    }
                    Text("The click, the band and the chord light play this order too.").plText(.footnote, color: PLColor.textSecondary)
                    if failed {
                        PLBanner(
                            tone: .danger, title: "Could not save",
                            message: String(localized: "The chart changed while this was open. Close and open Song order again."))
                    }
                    PLButton(title: "Save", size: .md, full: true) {
                        if onSave(draft.order, sitting.opened) { onClose() } else { failed = true }
                    }
                    .disabled(!draft.changed || lock != nil)
                    .accessibilityIdentifier("song-order-save")
                } else if let readOnly {
                    Text(readOnly).plText(.footnote, color: PLColor.textSecondary).accessibilityIdentifier("song-order-why")
                }
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder private var rows: some View {
        if editable {
            PLListGroup(inset: false) {
                // The move actions go on each row here, not through a modifier that adds them only when the order can change: a row whose
                // view was an if-else stopped the app as it lifted (`DragContainerStorage.payload(for:)` in SwiftUI, iOS 27 simulator).
                ForEach(draft.items) { item in
                    row(item)
                        .accessibilityAction(named: "Move up") { step(item, by: -1) }
                        .accessibilityAction(named: "Move down") { step(item, by: 1) }
                        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in UIImpactFeedbackGenerator(style: .light).impactOccurred() })
                }
                .reorderable()
            }
            .reorderContainer(for: SongOrderDraft.Item.self) { drop in
                guard let id = drop.sources.first else { return }
                var before: Int?
                if case .before(let target) = drop.destination.position { before = target }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                draft.move(id, before: before)
            }
        } else {
            PLListGroup(inset: false) {
                ForEach(draft.items) { item in row(item) }
            }
        }
    }

    /// VoiceOver's Move up and Move down, which say the row's new place.
    private func step(_ item: SongOrderDraft.Item, by offset: Int) {
        if let to = draft.step(item.id, by: offset) { AccessibilityNotification.Announcement(String(localized: "\(to + 1) of \(draft.items.count)")).post() }
    }

    private func row(_ item: SongOrderDraft.Item) -> some View {
        let place = (draft.items.firstIndex(of: item) ?? 0) + 1
        return HStack(spacing: PLSpace.s4) {
            if editable { PLIcon(name: "grip", size: 16, color: PLColor.textTertiary).frame(width: 24, height: 36).accessibilityHidden(true) }
            Text("\(place)").font(PLText.mono.font).foregroundStyle(PLColor.textSecondary).frame(width: 22, alignment: .trailing)
            SongOrderTag(name: item.name, size: 12).frame(maxWidth: .infinity, alignment: .leading)
            if editable, draft.canRemove(item.id) {
                PLIconButton(icon: "minus", size: 32, label: String(localized: "Remove this \(item.name)")) { draft.remove(item.id) }
            }
        }
        .padding(.horizontal, PLSpace.s5).padding(.vertical, PLSpace.s3).frame(minHeight: PLLayout.rowHeight)
        // The whole row lifts, the empty part beside the tag too.
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("song-order-row-\(place)")
    }
}
