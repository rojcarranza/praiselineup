import ChordKit
import Domain
import SwiftUI
import UIKit

/// Combine songs (design MergeScreen): sections from two songs in one order, played in one key, credits from both kept.
struct CombineScreen: View {
    /// Where the combined song goes: where Add to stood when the page was opened.
    let target: AddTarget
    var onSaved: (Song) -> Void
    var onBack: (() -> Void)?

    @Environment(Store.self) private var store
    @Environment(\.draft) private var kept
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Drafted("mix") private var mix = Mix()
    @State private var seeded = false
    /// The group the song goes to, from the moment the page opened. Nil for a song of the person's own.
    @State private var group: FormGroup?
    /// The song picker that is open, and for which of the two.
    @State private var picking: Slot?
    private enum Slot: String, Identifiable {
        case first, second
        var id: String { rawValue }
    }
    @State private var width: CGFloat = 0

    private struct Mix: Equatable {
        var name = ""
        var first = ""
        var second = ""
        var picks: [Store.CombinePick] = []
        var key = ""
        /// The two songs as they were chosen: the order still names its sections once a song, or its group, is gone.
        var songs: [Song] = []
    }
    private var name: String { mix.name }
    private var firstID: String { mix.first }
    private var secondID: String { mix.second }
    private var key: String { mix.key }
    private var picks: [Store.CombinePick] {
        get { mix.picks }
        nonmutating set { mix.picks = newValue }
    }
    private var lock: String? {
        if let lock = group?.lock(in: store) { return lock }
        guard let gone = mix.songs.first(where: { store.mixSong($0.id, for: target) == nil }) else { return nil }
        return String(localized: "\(gone.title) was removed, so this can't be saved. Choose another song.")
    }

    private var home: SongHome { store.newSongHome(for: target) }
    private var first: Song? { mixSong(firstID) }
    private var second: Song? { mixSong(secondID) }
    private func mixSong(_ id: String) -> Song? { store.mixSong(id, for: target) ?? mix.songs.first { $0.id == id } }
    /// Said where this person's groups are kept out, so nobody searches for a song that is not there.
    private var groupsKeptOut: String? {
        guard home == .mine, !store.groups.isEmpty else { return nil }
        return String(localized: "A group's songs stay in that group, so a song of your own cannot use them.")
    }
    /// Two columns only when the screen is really wide: the iPad's detail column beside the Library is not.
    private var wide: Bool { sizeClass == .regular && width >= 700 }

    var body: some View {
        ScrollView {
            if let lock {
                PLBanner(tone: .info, message: lock).padding(.horizontal, PLLayout.screenMargin).accessibilityIdentifier("combine-lock")
            }
            if kept?.isHeld != true, store.library.rows(in: store.mixScope(for: target), query: "", limit: 0).count < 2 {
                PLCard(variant: .tint) {
                    VStack(alignment: .leading, spacing: PLSpace.s4) {
                        Text("Combine songs needs two songs. Add a song in the Library, or pick some from the Songbook.").plText(.body)
                        if let groupsKeptOut { Text(verbatim: groupsKeptOut).plText(.body) }
                    }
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
                PLButton(title: "Save", size: .sm) { save() }.disabled(picks.isEmpty || first == nil || second == nil || name.isEmpty || lock != nil)
                    .fixedSize()  // the bar offers the pill less width than "Save" needs and it wrapped to two lines; a pill keeps its own width
            }
            // The design's plain green pill, not a pill inside the bar's glass capsule (which also fails the contrast audit).
            .sharedBackgroundVisibility(.hidden)
        }
        .plSheet(item: $picking, detent: .large, takesTyping: true, smokeItems: [.first]) { slot in
            CombineSongSheet(title: slot == .first ? "First song" : "Second song", scope: store.mixScope(for: target), footer: groupsKeptOut) { id in
                choose(id, for: slot)
                picking = nil
            } onClose: {
                picking = nil
            }
        }
        .onAppear {
            // The lists hold the open group's songs, and Save opens the group it adds to anyway.
            if case .group(let id) = home {
                store.open(group: id)
                if group == nil { group = FormGroup(store) }
            }
            seed()
        }
    }

    /// The sections of the song that made way go out of the order with it, and a new first song sets the key.
    private func choose(_ id: String, for slot: Slot) {
        var next = mix
        if slot == .first { next.first = id } else { next.second = id }
        if slot == .first, let first = mixSong(id) { next.key = first.key }
        if slot == .second, let first, let second = mixSong(id) { next.key = Store.combineKey(next.key, first: first, second: second) }
        next.picks.removeAll { $0.songID != next.first && $0.songID != next.second }
        next.songs = [next.first, next.second].compactMap(mixSong)
        mix = next
    }

    /// The design's default: Amazing Grace with the chorus of It Is Well.
    private func seed() {
        guard !seeded else { return }
        seeded = true
        let songs = store.library.songs(in: store.mixScope(for: target), query: "").rows.map(\.song)
        guard let (grace, well) = Store.mixStart(of: songs) else { return }
        let name = String(localized: "\(grace.title) with \(well.title.split(separator: " ").prefix(3).joined(separator: " ")) chorus")
        let wellChorus = well.chart.sections.firstIndex { $0.label?.lowercased().hasPrefix("chorus") == true } ?? 0
        let picks: [Store.CombinePick] = [
            .init(songID: grace.id, sectionIndex: 0), .init(songID: well.id, sectionIndex: wellChorus),
            .init(songID: grace.id, sectionIndex: min(1, grace.chart.sections.count - 1)), .init(songID: well.id, sectionIndex: wellChorus),
        ]
        _mix.open(Mix(name: name, first: grace.id, second: well.id, picks: picks, key: grace.key, songs: [grace, well]))
    }

    private func save() {
        guard let song = store.saveMix(name: name, first: firstID, second: secondID, picks: picks, key: key, to: target) else { return }
        kept?.done()
        onSaved(song)
    }

    private func label(_ pick: Store.CombinePick) -> (section: String, song: String) {
        guard let song = mixSong(pick.songID), song.chart.sections.indices.contains(pick.sectionIndex) else { return ("", "") }
        let s = song.chart.sections[pick.sectionIndex]
        return (s.label ?? s.repeatOf.map { String(localized: "\($0) again") } ?? String(localized: "Section \(pick.sectionIndex + 1)"), song.title)
    }

    // MARK: Pieces

    @ViewBuilder private var setup: some View {
        PLTextField(label: "Name", placeholder: "Song name", text: $mix.name)
        HStack(spacing: PLSpace.s4) {
            songPicker("First song", id: firstID, slot: .first)
            songPicker("Second song", id: secondID, slot: .second)
        }
        PLCard {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text("Tap a section to add it to the end").plText(.footnote, color: PLColor.textSecondary)
                // By slot, not by song, since one song may stand in both.
                ForEach(Array([first, second].compactMap { $0 }.enumerated()), id: \.offset) { _, song in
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
                    Text(verbatim: mixSong(id)?.title ?? String(localized: "Choose")).plText(.subhead).lineLimit(2).multilineTextAlignment(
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
        var pick: Store.CombinePick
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
                let time = mixSong(pick.songID)?.time
                HStack(spacing: PLSpace.s4) {
                    Text("\(i + 1)").font(PLText.mono.font).foregroundStyle(PLColor.textTertiary).frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(l.section).plText(.body)
                            if let time, time != first?.time { PLBadge(text: time, tone: .warning, compact: true) }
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
                PLSegmentedControl(Array(Set([first.key, second.key])).sorted { KeyNames.index(of: $0) < KeyNames.index(of: $1) }, selection: $mix.key)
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
            let song = Store.combined(name: name, first: first, second: second, picks: picks, key: key, id: "preview")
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

/// Which song a Combine slot takes: every listed song that may go where the new song goes, each library's together, drawn lazily, since a church
/// can list thousands and a menu would build a button for each.
private struct CombineSongSheet: View {
    let title: String
    let scope: SongScope
    let footer: String?
    var onPick: (String) -> Void
    var onClose: () -> Void
    @State private var source: String?

    var body: some View {
        PLSheetContent(title: title, onClose: onClose) {
            SongPickerList(scope: scope, source: $source, footer: footer) { song, library in
                PLSongRow(title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time, library: library) {
                    onPick(song.id)
                }
                .accessibilityIdentifier("combine-pick-\(song.id)")
            }
        }
    }
}
