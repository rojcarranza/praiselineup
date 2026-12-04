import SwiftUI

/// The two ways to a first song (PLS-923): Pick from the Songbook and Add your own. Getting started's first step and the No songs yet card
/// show them; ids are `<prefix>-pick-songbook` and `<prefix>-add-own`.
struct FirstSongsButtons: View {
    var onPick: () -> Void
    var onAddOwn: () -> Void
    var idPrefix: String

    var body: some View {
        // At the accessibility text sizes the two buttons stack, so neither title is cut.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PLSpace.s4) { buttons }
            VStack(alignment: .leading, spacing: PLSpace.s4) { buttons }
        }
    }

    @ViewBuilder private var buttons: some View {
        PLButton(title: "Pick from the Songbook", variant: .tinted, size: .sm, action: onPick).accessibilityIdentifier("\(idPrefix)-pick-songbook")
        PLButton(title: "Add your own", variant: .secondary, size: .sm, action: onAddOwn).accessibilityIdentifier("\(idPrefix)-add-own")
    }
}

/// Practice with no songs and Getting started hidden (PLS-923): one card with the two ways to a first song.
struct NoSongsCard: View {
    var onPick: () -> Void
    var onAddOwn: () -> Void

    var body: some View {
        PLCard(variant: .tint) {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("No songs yet").plText(.headline).accessibilityAddTraits(.isHeader)
                    Text("Pick songs from the Songbook, or add one of your own.").plText(.subhead, color: PLColor.textSecondary)
                }
                FirstSongsButtons(onPick: onPick, onAddOwn: onAddOwn, idPrefix: "no-songs")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The Songbook picker (PLS-923): search the Songbook by title, writer or key and tick the songs to have. For this person (`group` nil) the
/// ticks are their picks: songs picked earlier open ticked, and unticking one takes it out of their lists. For a group a leader adds to,
/// each ticked song becomes the group's own song, and a song the library already holds reads In the library.
struct SongbookPickerSheet: View {
    var group: UUID?
    var onClose: () -> Void
    /// Called instead of `onClose` once the ticks are saved, for a picker opened over another sheet that closes with it.
    var onSaved: (() -> Void)?
    @Environment(ChurchStore.self) private var store
    @State private var query = ""
    @State private var ticked: Set<String> = []
    @State private var opened = false

    private var groupInfo: GroupInfo? { group.flatMap { id in store.groups.first { $0.church.id == id } } }
    private var groupName: String { groupInfo?.church.name ?? store.churchName }

    private var earlier: Set<String> { group == nil ? Set(store.songbookPicks) : [] }
    private var added: Int { ticked.subtracting(earlier).count }
    private var removed: Int { earlier.subtracting(ticked).count }

    private func rows(_ songs: [Song]) -> [Song] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return songs }
        let needle = q.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let byKey = q.count <= 2 ? KeyNames.normalized(q) : nil
        return songs.filter { song in
            let words = (song.title + "\n" + song.artist).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            return words.contains(needle) || song.key == byKey
        }
    }

    var body: some View {
        let songbook = store.songbookSongs
        let shown = rows(songbook)
        PLSheetContent(title: "Songbook", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                if group != nil {
                    Text("Songs you add go into \(groupName)'s library, for everyone in it.").plText(.subhead, color: PLColor.textSecondary)
                        .accessibilityIdentifier("songbook-picker-group")
                }
                PLSearchField(text: $query, placeholder: "Title, writer or key")
                Text(query.isEmpty ? String(localized: "\(songbook.count) songs") : String(localized: "\(shown.count) of \(songbook.count) songs"))
                    .plText(.subhead, color: PLColor.textSecondary)
                    .accessibilityIdentifier("songbook-picker-count")
                LazyVStack(spacing: 0) {
                    ForEach(shown) { song in
                        row(song)
                        Divider().overlay(PLColor.separator).padding(.leading, PLSpace.s6)
                    }
                }
                .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
                if shown.isEmpty {
                    Text("No songs match “\(query)”.").plText(.body, color: PLColor.textSecondary).padding(PLSpace.s6)
                }
            }
        } footer: {
            PLButton(title: buttonTitle, size: .lg, full: true) { save() }
                .disabled(added == 0 && removed == 0)
                .accessibilityIdentifier("songbook-picker-add")
        }
        .onAppear {
            guard !opened else { return }
            opened = true
            ticked = earlier
        }
    }

    private var buttonTitle: String {
        if group != nil { return added == 0 ? String(localized: "Add songs") : String(localized: "Add \(added) songs to \(groupName)") }
        if added > 0 { return String(localized: "Add \(added) songs") }
        return removed > 0 ? String(localized: "Save") : String(localized: "Add songs")
    }

    @ViewBuilder private func row(_ song: Song) -> some View {
        let held = group.map { store.groupHolds(song, group: $0) } ?? false
        let on = ticked.contains(song.id)
        Button {
            if on { ticked.remove(song.id) } else { ticked.insert(song.id) }
        } label: {
            HStack(spacing: PLSpace.s5) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: song.title).plText(.body)
                    if !song.artist.isEmpty { Text(verbatim: song.artist).plText(.subhead, color: PLColor.textSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if held {
                    Text("In the library").plText(.footnote, color: PLColor.textSecondary)
                } else {
                    if !song.key.isEmpty {
                        Text(verbatim: song.key).font(PLFont.sans(700, 14, relativeTo: .callout)).foregroundStyle(PLColor.textPrimary)
                            .frame(minWidth: 32, minHeight: 28).padding(.horizontal, PLSpace.s2)
                            .background(PLColor.surfaceSunken, in: RoundedRectangle(cornerRadius: PLRadius.sm, style: .continuous))
                    }
                    tick(on)
                }
            }
            .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4)
            .frame(minHeight: PLLayout.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PLRowPressStyle())
        .disabled(held)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(song.key.isEmpty ? Text(verbatim: "\(song.title), \(song.artist)") : Text("\(song.title), \(song.artist), key \(song.key)"))
        .accessibilityValue(held ? Text("In the library") : on ? Text("Picked") : Text(""))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("songbook-pick-\(song.id)")
    }

    private func tick(_ on: Bool) -> some View {
        ZStack {
            Circle().strokeBorder(on ? PLColor.accent : PLColor.borderStrong, lineWidth: 2)
                .background(Circle().fill(on ? PLColor.accent : .clear))
            if on { PLIcon(name: "check", size: 15, color: PLColor.textOnAccent) }
        }
        .frame(width: 26, height: 26)
    }

    private func save() {
        if let group {
            let order = store.songbookSongs.map(\.id).filter(ticked.contains)
            store.copySongbookSongs(order, toGroup: group)
        } else {
            store.setSongbookPicks(ticked: ticked)
        }
        (onSaved ?? onClose)()
    }
}
