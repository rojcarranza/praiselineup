import Domain
import SwiftUI

/// The two ways to a first song (PLS-923): Pick from the Songbook and Add your own. Getting started's first step and the No songs yet card
/// show them; ids are `<prefix>-pick-songbook` and `<prefix>-add-own`.
struct FirstSongsButtons: View {
    var onPick: () -> Void
    var onAddOwn: () -> Void
    var idPrefix: String

    var body: some View {
        // Where the two do not fit side by side, as at the accessibility text sizes, the second goes under the first, so neither title is cut.
        PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s4) {
            PLButton(title: "Pick from the Songbook", variant: .tinted, size: .sm, action: onPick).accessibilityIdentifier("\(idPrefix)-pick-songbook")
            PLButton(title: "Add your own", variant: .secondary, size: .sm, action: onAddOwn).accessibilityIdentifier("\(idPrefix)-add-own")
        }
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
    /// Kept from when the sheet opened: Add song's own choice of group moves to another one once a group is lost.
    @State private var group: UUID?
    var onClose: () -> Void
    /// Called instead of `onClose` once the ticks are saved, for a picker opened over another sheet that closes with it.
    var onSaved: (() -> Void)?
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.plSheetLock) private var outerLock
    @State private var query = ""
    @Drafted("ticked") private var ticked: Set<String> = []
    @State private var opened = false
    /// What the group was called when the sheet opened, for when this person is not in it any more.
    @State private var nameAtOpen: String?
    /// The Songbook A to Z, read once when the sheet opens: it does not change while the sheet is open, and sorting it on each redraw
    /// would cost every letter typed.
    @State private var songbook: [Song] = []

    init(group: UUID? = nil, onClose: @escaping () -> Void, onSaved: (() -> Void)? = nil) {
        _group = State(initialValue: group)
        self.onClose = onClose
        self.onSaved = onSaved
    }

    private var groupInfo: GroupInfo? { group.flatMap { id in store.groups.first { $0.church.id == id } } }
    private var groupName: String { groupInfo?.church.name ?? nameAtOpen ?? store.churchName }

    /// The songs go to this group, open or not, so they cannot once the person is not in it.
    private var lock: String? { outerLock ?? (group != nil && groupInfo == nil ? FormGroup.lost(groupName) : nil) }

    private var earlier: Set<String> { group == nil ? Set(store.songbookPicks) : [] }
    private var added: Int { ticked.subtracting(earlier).count }
    private var removed: Int { earlier.subtracting(ticked).count }

    var body: some View {
        let shown = songbook.filter { SongSearch.matches($0, query: query) }
        let held = group.map { store.groupHeld(group: $0) } ?? []
        PLSheetContent(title: "Songbook", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                if group != nil {
                    Text("Songs you add go into the library of \(groupName), for everyone in it.").plText(.subhead, color: PLColor.textSecondary)
                        .accessibilityIdentifier("songbook-picker-group")
                }
                PLSearchField(text: $query, placeholder: "Title, writer or key")
                Text(query.isEmpty ? String(localized: "\(songbook.count) songs") : String(localized: "\(shown.count) of \(songbook.count) songs"))
                    .plText(.subhead, color: PLColor.textSecondary)
                    .accessibilityIdentifier("songbook-picker-count")
                LazyVStack(spacing: 0) {
                    ForEach(shown) { song in
                        row(song, held: held.contains(Store.heldKey(song)))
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
        .environment(\.plSheetLock, lock)
        .onAppear {
            guard !opened else { return }
            opened = true
            nameAtOpen = groupName
            songbook = store.songbookSongs
            _ticked.open(earlier)
        }
    }

    private var buttonTitle: String {
        if group != nil { return added == 0 ? String(localized: "Add songs") : String(localized: "Add \(added) songs to \(groupName)") }
        if added > 0 { return String(localized: "Add \(added) songs") }
        return removed > 0 ? String(localized: "Save") : String(localized: "Add songs")
    }

    @ViewBuilder private func row(_ song: Song, held: Bool) -> some View {
        let on = ticked.contains(song.id)
        let toggle = { if on { ticked.remove(song.id) } else { ticked.insert(song.id) } }
        Button(action: toggle) {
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
                        PLFont.sansText(song.key, 700, 14, relativeTo: .callout, typeSize: typeSize).foregroundStyle(PLColor.textPrimary)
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
        .accessibilityElement(children: .ignore)
        // One element made anew takes no press of its button's.
        .accessibilityAction(.default, toggle)
        .disabled(held)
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
            let order = songbook.map(\.id).filter(ticked.contains)
            store.copySongbookSongs(order, toGroup: group)
        } else {
            store.setSongbookPicks(ticked: ticked)
        }
        (onSaved ?? onClose)()
    }
}
