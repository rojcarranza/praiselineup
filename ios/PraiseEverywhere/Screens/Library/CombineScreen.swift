import SwiftUI
import UIKit

/// Combine songs (design MergeScreen): sections from two songs in one order, played in one key, credits from both kept.
struct CombineScreen: View {
    var onSaved: (Song) -> Void
    var onBack: (() -> Void)?

    @Environment(ChurchStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var name = ""
    @State private var firstID = ""
    @State private var secondID = ""
    @State private var picks: [ChurchStore.CombinePick] = []
    @State private var key = ""
    @State private var seeded = false
    @State private var width: CGFloat = 0

    private var first: Song? { store.song(firstID) }
    private var second: Song? { store.song(secondID) }
    /// Two columns only when the screen is really wide: the iPad's detail column beside the Library is not.
    private var wide: Bool { sizeClass == .regular && width >= 700 }

    var body: some View {
        ScrollView {
            if store.songs.count < 2 {
                PECard(variant: .tint) {
                    Text("Combine songs needs two songs. Add a song in the Library, or turn on Starter songs in Settings.").peText(.body)
                }
                .padding(.horizontal, PELayout.screenMargin)
            } else if wide {
                HStack(alignment: .top, spacing: PESpace.s6) {
                    VStack(spacing: PESpace.s6) { setup }.frame(maxWidth: .infinity)
                    VStack(spacing: PESpace.s6) { orderAndKey; preview }.frame(maxWidth: .infinity)
                }
                .padding(.horizontal, PELayout.screenMarginIPad).padding(.bottom, PESpace.s8)
            } else {
                VStack(spacing: PESpace.s6) { setup; orderAndKey; preview }
                    .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s8)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .peScreenBackground(takesTyping: true)
        .navigationTitle("Combine songs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PEButton(title: "Save", size: .sm) { save() }.disabled(picks.isEmpty || first == nil || second == nil || name.isEmpty)
                    .fixedSize() // the bar offers the pill less width than "Save" needs and it wrapped to two lines; a pill keeps its own width
            }
            // The design's plain green pill, not a pill inside the bar's glass capsule (which also fails the contrast audit).
            .sharedBackgroundVisibility(.hidden)
        }
        .onAppear(perform: seed)
    }

    /// The design's default: Amazing Grace with the chorus of It Is Well.
    private func seed() {
        guard !seeded else { return }
        seeded = true
        let songs = store.songs
        guard songs.count >= 2 else { return }
        let grace = songs.first { $0.id == "grace" } ?? songs[0]
        let well = songs.first { $0.id == "well" } ?? songs[1]
        firstID = grace.id; secondID = well.id; key = grace.key
        name = "\(grace.title) with \(well.title.split(separator: " ").prefix(3).joined(separator: " ")) chorus"
        let wellChorus = well.chart.sections.firstIndex { $0.label?.lowercased().hasPrefix("chorus") == true } ?? 0
        picks = [.init(songID: grace.id, sectionIndex: 0), .init(songID: well.id, sectionIndex: wellChorus),
                 .init(songID: grace.id, sectionIndex: min(1, grace.chart.sections.count - 1)), .init(songID: well.id, sectionIndex: wellChorus)]
    }

    private func save() {
        guard let first, let second else { return }
        let song = ChurchStore.combined(name: name, first: first, second: second, picks: picks, key: key)
        store.add(song)
        onSaved(song)
    }

    private func label(_ pick: ChurchStore.CombinePick) -> (section: String, song: String) {
        guard let song = store.song(pick.songID), song.chart.sections.indices.contains(pick.sectionIndex) else { return ("", "") }
        let s = song.chart.sections[pick.sectionIndex]
        return (s.label ?? s.repeatOf.map { "\($0) again" } ?? "Section \(pick.sectionIndex + 1)", song.title)
    }

    // MARK: Pieces

    @ViewBuilder private var setup: some View {
        PETextField(label: "Name", placeholder: "Song name", text: $name)
        HStack(spacing: PESpace.s4) {
            songPicker("First song", id: $firstID)
            songPicker("Second song", id: $secondID)
        }
        .onChange(of: firstID) { _, _ in if let first { key = first.key }; picks.removeAll { $0.songID != firstID && $0.songID != secondID } }
        .onChange(of: secondID) { _, _ in picks.removeAll { $0.songID != firstID && $0.songID != secondID } }
        PECard {
            VStack(alignment: .leading, spacing: PESpace.s4) {
                Text("Tap a section to add it to the end").peText(.footnote, color: PEColor.textSecondary)
                ForEach([first, second].compactMap { $0 }) { song in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(song.title).peText(.headline)
                        PEFlowLayout(alignment: .center, spacing: 6) {
                            ForEach(Array(song.chart.sections.enumerated()), id: \.offset) { i, s in
                                let title = s.label ?? s.repeatOf.map { "\($0) again" } ?? "Section \(i + 1)"
                                Button { picks.append(.init(songID: song.id, sectionIndex: i)) } label: {
                                    Text(title).font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textPrimary)
                                        .padding(.horizontal, 12).frame(minHeight: 32).background(PEColor.surfaceSunken, in: Capsule())
                                }
                                .buttonStyle(PEPressStyle()).accessibilityLabel("Add \(title) from \(song.title)")
                            }
                        }
                    }
                }
            }
        }
    }

    private func songPicker(_ title: String, id: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).peText(.footnote, color: PEColor.textSecondary)
            Menu {
                ForEach(store.songs) { s in Button(s.title) { id.wrappedValue = s.id } }
            } label: {
                HStack(spacing: 6) {
                    // A long title wraps to a second line rather than being cut ("It Is Well with My…" beside another picker on iPhone).
                    Text(store.song(id.wrappedValue)?.title ?? "Choose").peText(.subhead).lineLimit(2).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    PEIcon(name: "chevrons-up-down", size: 14, color: PEColor.textSecondary)
                }
                .padding(.horizontal, 12).frame(minHeight: PELayout.hitMin)
                .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.md, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PERadius.md, style: .continuous).strokeBorder(PEColor.borderSubtle))
            }
            .accessibilityLabel(title)
        }
        .frame(maxWidth: .infinity)
    }

    private struct PickRow: Identifiable { var id: Int; var pick: ChurchStore.CombinePick }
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
        PEListGroup(header: "Order · \(picks.count) section\(picks.count == 1 ? "" : "s")", inset: false) {
            ForEach(pickRows) { item in
                let i = item.id
                let pick = item.pick
                let l = label(pick)
                let timeDiffers = store.song(pick.songID)?.time != first?.time
                HStack(spacing: PESpace.s4) {
                    Text("\(i + 1)").font(PEText.mono.font).foregroundStyle(PEColor.textTertiary).frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(l.section).peText(.body)
                            if timeDiffers, let t = store.song(pick.songID)?.time { PEBadge(text: t, tone: .warning, compact: true) }
                        }
                        Text(l.song).peText(.footnote, color: PEColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PEIcon(name: "grip", size: 16, color: PEColor.textTertiary).frame(width: 24, height: 36).accessibilityHidden(true)
                    PEIconButton(icon: "x", size: 36, label: "Remove \(l.section)") { picks.remove(at: i) }
                }
                .padding(.horizontal, PESpace.s5).padding(.vertical, PESpace.s3).frame(minHeight: PELayout.rowHeight)
                .accessibilityElement(children: .contain)
                .accessibilityAction(named: "Move up") { movePick(i, to: i - 1) }
                .accessibilityAction(named: "Move down") { movePick(i, to: i + 1) }
                .accessibilityAction(named: "Move to top") { movePick(i, to: 0) }
                .accessibilityAction(named: "Move to bottom") { movePick(i, to: picks.count - 1) }
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in UIImpactFeedbackGenerator(style: .light).impactOccurred() })
            }
            .reorderable()
            if picks.isEmpty { Text("No sections yet.").peText(.body, color: PEColor.textSecondary).padding(PESpace.s6) }
        }
    }

    @ViewBuilder private var orderKey: some View {
        if let first, let second {
            VStack(alignment: .leading, spacing: 6) {
                Text("Play it all in").peText(.footnote, color: PEColor.textSecondary)
                PESegmentedControl(Array(Set([first.key, second.key])).sorted { KeyNames.index(of: $0) < KeyNames.index(of: $1) }, selection: $key)
                Text(first.key == second.key ? "Both songs are already in \(first.key)."
                     : key == first.key ? "\(second.title) moves from \(second.key) to \(key)." : "\(first.title) moves from \(first.key) to \(key).")
                    .peText(.footnote, color: PEColor.textSecondary)
                Text("Credits from both songs are kept.").peText(.footnote, color: PEColor.textSecondary)
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if let first, let second, !picks.isEmpty {
            let song = ChurchStore.combined(name: name, first: first, second: second, picks: picks, key: key, id: "preview")
            PECard {
                VStack(alignment: .leading, spacing: PESpace.s4) {
                    Text(song.title.isEmpty ? "Preview" : song.title).peText(.displayS)
                    Text("Key of \(song.key) · \(song.time) · \(song.bpm) BPM").peText(.footnote, color: PEColor.textSecondary)
                    ForEach(Array(zip(picks, song.chart.sections).enumerated()), id: \.offset) { _, pair in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("from \(label(pair.0).song)").peText(.caption2, color: PEColor.textTertiary)
                            PEChordChart(sections: [pair.1], size: 16)
                        }
                    }
                    ForEach(song.credits, id: \.self) { Text($0).peText(.caption, color: PEColor.textTertiary) }
                }
            }
        }
    }
}
