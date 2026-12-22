import ChordKit
import SwiftUI
import UIKit

/// Combine songs (design MergeScreen): sections from two songs in one order, played in one key, credits from both kept.
struct CombineScreen: View {
    var onSaved: (Song) -> Void
    var onBack: (() -> Void)?

    @Environment(ChurchStore.self) private var store
    @Environment(LeaveGate.self) private var gate
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var name = ""
    @State private var firstID = ""
    @State private var secondID = ""
    @State private var picks: [ChurchStore.CombinePick] = []
    @State private var key = ""
    @State private var seeded = false
    /// Where the combined song goes, taken when the page opened: on iPad the Library's plus button beside this page sets the store's pick
    /// before it opens its sheet, and Save must not follow it (PLS-1204, the editor's `startedFor`).
    @State private var startedFor: AddTarget = .mine
    /// The song picker that is open, and for which of the two.
    @State private var picking: Slot?
    private enum Slot: String, Identifiable {
        case first, second
        var id: String { rawValue }
    }
    /// What the page held when it opened on its default, so a change from it is work leaving would lose.
    @State private var seedState = ""
    private var draftState: String { "\(name)|\(firstID)|\(secondID)|\(key)|\(picks)" }
    @State private var width: CGFloat = 0

    private var first: Song? { store.song(firstID) }
    private var second: Song? { store.song(secondID) }
    /// Two columns only when the screen is really wide: the iPad's detail column beside the Library is not.
    private var wide: Bool { sizeClass == .regular && width >= 700 }

    var body: some View {
        ScrollView {
            if store.songs.count < 2 {
                PLCard(variant: .tint) {
                    Text("Combine songs needs two songs. Add a song in the Library, or pick some from the Songbook.").plText(.body)
                }
                .padding(.horizontal, PLLayout.screenMargin)
            } else if wide {
                HStack(alignment: .top, spacing: PLSpace.s6) {
                    VStack(spacing: PLSpace.s6) { setup }.frame(maxWidth: .infinity)
                    VStack(spacing: PLSpace.s6) {
                        orderAndKey
                        preview
                    }.frame(maxWidth: .infinity)
                }
                .padding(.horizontal, PLLayout.screenMarginIPad).padding(.bottom, PLSpace.s8)
            } else {
                VStack(spacing: PLSpace.s6) {
                    setup
                    orderAndKey
                    preview
                }
                .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s8)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .plScreenBackground(takesTyping: true)
        .navigationTitle("Combine songs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PLButton(title: "Save", size: .sm) { save() }.disabled(picks.isEmpty || first == nil || second == nil || name.isEmpty)
                    .fixedSize()  // the bar offers the pill less width than "Save" needs and it wrapped to two lines; a pill keeps its own width
            }
            // The design's plain green pill, not a pill inside the bar's glass capsule (which also fails the contrast audit).
            .sharedBackgroundVisibility(.hidden)
        }
        .plSheet(item: $picking, detent: .large, takesTyping: true) { slot in
            CombineSongSheet(title: slot == .first ? "First song" : "Second song") { id in
                if slot == .first { firstID = id } else { secondID = id }
                picking = nil
            } onClose: {
                picking = nil
            }
        }
        .onAppear(perform: seed)
        .holdsUnsavedWork(.combine, seeded && draftState != seedState, in: gate)
    }

    /// The design's default: Amazing Grace with the chorus of It Is Well.
    private func seed() {
        guard !seeded else { return }
        seeded = true
        startedFor = store.addTarget
        defer { seedState = draftState }
        let songs = store.songs
        guard songs.count >= 2 else { return }
        let grace = songs.first { $0.id == "grace" } ?? songs[0]
        let well = songs.first { $0.id == "well" } ?? songs[1]
        firstID = grace.id
        secondID = well.id
        key = grace.key
        name = String(localized: "\(grace.title) with \(well.title.split(separator: " ").prefix(3).joined(separator: " ")) chorus")
        let wellChorus = well.chart.sections.firstIndex { $0.label?.lowercased().hasPrefix("chorus") == true } ?? 0
        picks = [
            .init(songID: grace.id, sectionIndex: 0), .init(songID: well.id, sectionIndex: wellChorus),
            .init(songID: grace.id, sectionIndex: min(1, grace.chart.sections.count - 1)), .init(songID: well.id, sectionIndex: wellChorus),
        ]
    }

    private func save() {
        guard let first, let second else { return }
        let song = ChurchStore.combined(name: name, first: first, second: second, picks: picks, key: key)
        store.add(song, to: startedFor)
        onSaved(song)
    }

    private func label(_ pick: ChurchStore.CombinePick) -> (section: String, song: String) {
        guard let song = store.song(pick.songID), song.chart.sections.indices.contains(pick.sectionIndex) else { return ("", "") }
        let s = song.chart.sections[pick.sectionIndex]
        return (s.label ?? s.repeatOf.map { String(localized: "\($0) again") } ?? String(localized: "Section \(pick.sectionIndex + 1)"), song.title)
    }

    // MARK: Pieces

    @ViewBuilder private var setup: some View {
        PLTextField(label: "Name", placeholder: "Song name", text: $name)
        HStack(spacing: PLSpace.s4) {
            songPicker("First song", id: firstID, slot: .first)
            songPicker("Second song", id: secondID, slot: .second)
        }
        .onChange(of: firstID) { _, _ in
            if let first { key = first.key }
            picks.removeAll { $0.songID != firstID && $0.songID != secondID }
        }
        .onChange(of: secondID) { _, _ in
            if let first, let second { key = ChurchStore.combineKey(key, first: first, second: second) }
            picks.removeAll { $0.songID != firstID && $0.songID != secondID }
        }
        PLCard {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text("Tap a section to add it to the end").plText(.footnote, color: PLColor.textSecondary)
                ForEach([first, second].compactMap { $0 }) { song in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(song.title).plText(.headline)
                        PLFlowLayout(alignment: .center, spacing: 6) {
                            ForEach(Array(song.chart.sections.enumerated()), id: \.offset) { i, s in
                                let title = s.label ?? s.repeatOf.map { String(localized: "\($0) again") } ?? String(localized: "Section \(i + 1)")
                                Button {
                                    picks.append(.init(songID: song.id, sectionIndex: i))
                                } label: {
                                    Text(title).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textPrimary)
                                        .padding(.horizontal, 12).frame(minHeight: 32).background(PLColor.surfaceSunken, in: Capsule())
                                }
                                .buttonStyle(PLPressStyle()).accessibilityLabel("Add \(title) from \(song.title)")
                            }
                        }
                    }
                }
            }
        }
    }

    private func songPicker(_ title: String, id: String, slot: Slot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            plLocalized(title).plText(.footnote, color: PLColor.textSecondary)
            Button {
                picking = slot
            } label: {
                HStack(spacing: 6) {
                    // A long title wraps to a second line rather than being cut ("It Is Well with My…" beside another picker on iPhone).
                    Text(verbatim: store.song(id)?.title ?? String(localized: "Choose")).plText(.subhead).lineLimit(2).multilineTextAlignment(
                        .leading
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    PLIcon(name: "chevrons-up-down", size: 14, color: PLColor.textSecondary)
                }
                .padding(.horizontal, 12).frame(minHeight: PLLayout.hitMin)
                .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).strokeBorder(PLColor.borderSubtle))
            }
            .buttonStyle(PLPressStyle())
            .accessibilityLabel(title)
        }
        .frame(maxWidth: .infinity)
    }

    private struct PickRow: Identifiable {
        var id: Int
        var pick: ChurchStore.CombinePick
    }
    private var pickRows: [PickRow] { picks.enumerated().map { PickRow(id: $0.offset, pick: $0.element) } }

    /// Moves a section to a place in the order and tells VoiceOver where it landed.
    private func movePick(_ from: Int, to place: Int) {
        guard picks.indices.contains(from), picks.indices.contains(place), from != place else { return }
        picks.insert(picks.remove(at: from), at: place)
        AccessibilityNotification.Announcement("\(place + 1) of \(picks.count)").post()
    }

    @ViewBuilder private var orderAndKey: some View {
        orderList
            .reorderContainer(for: PickRow.self) { drop in
                guard let from = drop.sources.first else { return }
                var place = picks.count - 1
                if case .before(let target) = drop.destination.position { place = from < target ? target - 1 : target }
                guard from != place else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                picks.insert(picks.remove(at: from), at: place)
            }
        orderKey
    }

    @ViewBuilder private var orderList: some View {
        PLListGroup(header: String(localized: "Order · \(picks.count) sections"), inset: false) {
            ForEach(pickRows) { item in
                let i = item.id
                let pick = item.pick
                let l = label(pick)
                let timeDiffers = store.song(pick.songID)?.time != first?.time
                HStack(spacing: PLSpace.s4) {
                    Text("\(i + 1)").font(PLText.mono.font).foregroundStyle(PLColor.textTertiary).frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(l.section).plText(.body)
                            if timeDiffers, let t = store.song(pick.songID)?.time { PLBadge(text: t, tone: .warning, compact: true) }
                        }
                        Text(l.song).plText(.footnote, color: PLColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PLIcon(name: "grip", size: 16, color: PLColor.textTertiary).frame(width: 24, height: 36).accessibilityHidden(true)
                    PLIconButton(icon: "x", size: 36, label: "Remove \(l.section)") { picks.remove(at: i) }
                }
                .padding(.horizontal, PLSpace.s5).padding(.vertical, PLSpace.s3).frame(minHeight: PLLayout.rowHeight)
                .accessibilityElement(children: .contain)
                .accessibilityAction(named: "Move up") { movePick(i, to: i - 1) }
                .accessibilityAction(named: "Move down") { movePick(i, to: i + 1) }
                .accessibilityAction(named: "Move to top") { movePick(i, to: 0) }
                .accessibilityAction(named: "Move to bottom") { movePick(i, to: picks.count - 1) }
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in UIImpactFeedbackGenerator(style: .light).impactOccurred() })
            }
            .reorderable()
            if picks.isEmpty { Text("No sections yet.").plText(.body, color: PLColor.textSecondary).padding(PLSpace.s6) }
        }
    }

    @ViewBuilder private var orderKey: some View {
        if let first, let second {
            VStack(alignment: .leading, spacing: 6) {
                Text("Play it all in").plText(.footnote, color: PLColor.textSecondary)
                PLSegmentedControl(Array(Set([first.key, second.key])).sorted { KeyNames.index(of: $0) < KeyNames.index(of: $1) }, selection: $key)
                PLFont.sansText(keyMove(first, second), .footnote, typeSize: typeSize).plText(.footnote, color: PLColor.textSecondary)
                Text("Credits from both songs are kept.").plText(.footnote, color: PLColor.textSecondary)
            }
        }
    }

    private func keyMove(_ first: Song, _ second: Song) -> String {
        if first.key == second.key { return String(localized: "Both songs are already in \(first.key).") }
        if key == first.key { return String(localized: "\(second.title) moves from \(second.key) to \(key).") }
        return String(localized: "\(first.title) moves from \(first.key) to \(key).")
    }

    @ViewBuilder private var preview: some View {
        if let first, let second, !picks.isEmpty {
            let song = ChurchStore.combined(name: name, first: first, second: second, picks: picks, key: key, id: "preview")
            PLCard {
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    Text(verbatim: song.title.isEmpty ? String(localized: "Preview") : song.title).plText(.displayS)
                    PLFont.sansText(String(localized: "Key of \(song.key) · \(song.time) · \(song.bpm) BPM"), .footnote, typeSize: typeSize)
                        .plText(.footnote, color: PLColor.textSecondary)
                    ForEach(Array(zip(picks, song.chart.sections).enumerated()), id: \.offset) { _, pair in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("from \(label(pair.0).song)").plText(.caption2, color: PLColor.textTertiary)
                            PLChordChart(sections: [pair.1], size: 16)
                        }
                    }
                    ForEach(song.credits, id: \.self) { Text($0).plText(.caption, color: PLColor.textTertiary) }
                }
            }
        }
    }
}

/// Which song a Combine slot takes: every listed song A to Z, found by one search and drawn lazily, since a church can list thousands and a menu
/// would build a button for each.
private struct CombineSongSheet: View {
    let title: String
    var onPick: (String) -> Void
    var onClose: () -> Void
    @Environment(ChurchStore.self) private var store
    @State private var query = ""

    var body: some View {
        let found = store.library.songs(in: .listed(), query: query, order: .alphabetical)
        PLSheetContent(title: title, onClose: onClose) {
            VStack(spacing: PLSpace.s4) {
                PLSearchField(text: $query, placeholder: "Title, artist or key")
                PLList(inset: false, items: found.rows) { entry in
                    PLSongRow(title: entry.song.title, artist: entry.song.artist, keyName: entry.song.key, tempo: entry.song.bpm, time: entry.song.time) {
                        onPick(entry.song.id)
                    }
                    .accessibilityIdentifier("combine-pick-\(entry.song.id)")
                } empty: {
                    Text("No songs match “\(query)”.").plText(.body, color: PLColor.textSecondary)
                        .padding(PLSpace.s6).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
