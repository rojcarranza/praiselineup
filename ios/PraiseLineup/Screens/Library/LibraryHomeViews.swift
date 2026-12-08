import SwiftUI

/// Whether Library shows the libraries-first screens (PLS-765). A signed-in person follows the server's switch, their open group's own
/// setting first; a signed-out person follows the build-time switch, since no server answers them.
extension LibraryHome {
    @MainActor static func isOn(status: AppStatusModel, account: AccountModel, store: ChurchStore) -> Bool {
        if forced { return true }
        guard account.isSignedIn else { return releaseEnabled }
        return status.isEnabled(switchKey, in: store.account?.church?.id)
    }
}

/// A library's tile: a group's own mark, or the icon of Mine, the catalog and the Songbook, read aloud by the library's name.
struct LibraryTile: View {
    let entry: LibraryEntry
    var size: CGFloat = 30
    @Environment(ChurchStore.self) private var store

    private var plain: (icon: String, tile: PLRowTile) {
        switch entry.kind {
        case .mine: ("user", .secondary)
        case .catalog: ("book-open", .night)
        case .songbook: ("file-music", .sky)
        case .group: ("church", .accent)
        }
    }

    var body: some View {
        Group {
            if let id = entry.groupID {
                let look = store.look(of: id)
                PLGroupGlyph(icon: look.icon, size: (size * 0.57).rounded(), color: look.color.glyph)
                    .frame(width: size, height: size)
                    .background(look.color.solid, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            } else {
                PLIcon(name: plain.icon, size: (size * 0.57).rounded(), color: plain.tile.glyphColor).frame(width: size, height: size)
                    .background(plain.tile.color, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: entry.name))
    }
}

/// Library's first screen: one search across every library, the person's libraries and a shelf of the charts opened last.
struct LibraryHomeView<Row: View>: View {
    let entries: [LibraryEntry]
    /// iPad with the libraries in the sidebar: the home then holds only the search and the shelf.
    var librariesInSidebar = false
    var onOpenLibrary: (LibraryEntry, String) -> Void
    var onRename: () -> Void
    var searchFocused: FocusState<Bool>.Binding
    /// One song's row, with the tile of its library at its end when it sits in a list that mixes libraries.
    @ViewBuilder var row: (LibrarySong) -> Row

    @Environment(ChurchStore.self) private var store
    @Environment(RecentlyOpened.self) private var recent
    @State private var query = ""

    var body: some View {
        VStack(spacing: PLSpace.s5) {
            PLSearchField(text: $query.timedSearch(), placeholder: "Search all libraries", focus: searchFocused)
            if query.trimmingCharacters(in: .whitespaces).isEmpty { browse } else { results }
        }
        .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s8)
    }

    @ViewBuilder private var browse: some View {
        let yours = entries.filter { $0.kind != .catalog && $0.kind != .songbook }
        let more = entries.filter { $0.kind == .catalog || $0.kind == .songbook }
        if !librariesInSidebar {
            PLListGroup(header: store.isJustMe ? "Your songs" : "Your groups", footer: "Hold Mine to give it your own name.", inset: false, separatorInset: 58) {
                ForEach(yours) { libraryRow($0) }
            }
            if !more.isEmpty {
                PLListGroup(header: "More songs", inset: false, separatorInset: 58) { ForEach(more) { libraryRow($0) } }
            }
        }
        shelf
    }

    @ViewBuilder private func libraryRow(_ entry: LibraryEntry) -> some View {
        let subtitle: String = switch entry.kind {
        case .catalog: String(localized: "\(entry.count) songs licensed for churches")
        case .songbook: String(localized: "\(entry.count) songs anyone may play")
        default: String(localized: "\(entry.count) songs")
        }
        HStack(spacing: PLSpace.s5) {
            LibraryTile(entry: entry)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: entry.name).plText(.body, color: PLColor.textPrimary)
                Text(verbatim: subtitle).plText(.subhead, color: PLColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PLIcon(name: "chevron-right", size: 18, color: PLColor.textTertiary)
        }
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4).frame(minHeight: PLLayout.hitMin)
        .contentShape(Rectangle())
        .onTapGesture { onOpenLibrary(entry, "") }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("library-\(entry.id)")
        .contextMenu { if entry.kind == .mine { Button("Rename", systemImage: "pencil", action: onRename) } }
    }

    /// Recently opened: the charts opened last, newest first, each by the id it has now (a new group song takes the server's id once
    /// saved); the ones Library no longer lists are left out.
    @ViewBuilder private var shelf: some View {
        let model = store.library
        var seen = Set<String>()
        let songs = recent.ids.map(store.currentSongID).filter { seen.insert($0).inserted }.compactMap { model.song(id: $0) }
        if !songs.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                plLocalized("Recently opened").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                    .padding(.horizontal, PLSpace.s6).accessibilityAddTraits(.isHeader)
                PLLazyListGroup(inset: false, items: songs) { row($0) } empty: { EmptyView() }
                plLocalized("The charts you opened last, kept on this \(plDeviceWord) only.").plText(.footnote, color: PLColor.textSecondary)
                    .padding(.horizontal, PLSpace.s6)
            }
        } else if librariesInSidebar {
            Text("Pick a library on the left, or search them all.").plText(.subhead, color: PLColor.textSecondary)
                .multilineTextAlignment(.center).padding(.vertical, PLSpace.s7).frame(maxWidth: .infinity)
        }
    }

    /// A search reads every library's titles, writers and keys, each library under its own name with four songs, then "See all".
    @ViewBuilder private var results: some View {
        let model = store.library
        let hits = entries.map { ($0, model.rows(in: $0.id, query: query, picked: [], alphabetical: true)) }.filter { !$0.1.isEmpty }
        if hits.isEmpty {
            Text("No songs match “\(query)”.").plText(.body, color: PLColor.textSecondary)
                .padding(PLSpace.s6).frame(maxWidth: .infinity, alignment: .leading)
        }
        ForEach(hits, id: \.0.id) { entry, songs in
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: PLSpace.s3) {
                    LibraryTile(entry: entry, size: 20)
                    Text(verbatim: "\(entry.name) · \(songs.count)").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                }
                .padding(.horizontal, PLSpace.s6).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                PLListGroup(inset: false) {
                    ForEach(songs.prefix(LibraryHome.resultsPerLibrary)) { row($0) }
                    if songs.count > LibraryHome.resultsPerLibrary {
                        PLListRow(title: String(localized: "See all \(songs.count) in \(entry.name)"), accessory: .chevron, verbatim: true) { onOpenLibrary(entry, query) }
                            .accessibilityIdentifier("see-all-\(entry.id)")
                    }
                }
            }
        }
    }
}

/// One library: its own search, A to Z or Recently added, the tag buttons and the songs, with a letter index on the right edge in A to Z.
struct LibraryListView<Row: View>: View {
    let entry: LibraryEntry
    var searchFocused: FocusState<Bool>.Binding
    @ViewBuilder var row: (LibrarySong) -> Row

    enum Order: Hashable { case alphabetical, recent }

    @Environment(ChurchStore.self) private var store
    @Environment(LibraryNav.self) private var nav
    @State private var query = ""
    @State private var order = Order.alphabetical
    @State private var pickedTags: Set<String> = []

    private enum Item: Identifiable {
        case letter(String), song(LibrarySong, first: Bool, last: Bool)
        var id: String {
            switch self {
            case .letter(let l): "letter-\(l)"
            case .song(let s, _, _): s.id
            }
        }
    }

    var body: some View {
        let model = store.library
        let tags = model.tags(in: entry.id)
        let picked = SongTagFilter.active(pickedTags, among: tags)
        let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        let sorted = order == .alphabetical ? model.rows(in: entry.id, query: query, picked: picked, alphabetical: true)
            : LibraryHome.recentlyAdded(model.rows(in: entry.id, query: query, picked: picked))
        let sections = order == .alphabetical && !searching ? LibraryHome.sections(sorted) : []
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: PLSpace.s5) {
                    PLSearchField(text: $query.timedSearch(), placeholder: String(localized: "Search \(entry.name)"), focus: searchFocused)
                    PLSegmentedControl(options: [PLOption(value: Order.alphabetical, label: "A to Z"), PLOption(value: Order.recent, label: "Recently added")], selection: $order, compact: true)
                    if !tags.isEmpty { SongTagFilter(tags: tags, picked: $pickedTags) }
                    list(rows: sorted, sections: sections, picked: picked, searching: searching)
                }
                .padding(.leading, PLLayout.screenMargin).padding(.trailing, sections.count > 1 ? 26 : PLLayout.screenMargin).padding(.bottom, PLSpace.s8)
            }
            .overlay(alignment: .trailing) { if sections.count > 1 { letterIndex(sections.map(\.letter), proxy) } }
        }
        .onAppear {
            if !nav.carriedQuery.isEmpty { query = nav.carriedQuery; nav.carriedQuery = "" }
        }
    }

    @ViewBuilder private func list(rows: [LibrarySong], sections: [(letter: String, songs: [LibrarySong])], picked: Set<String>, searching: Bool) -> some View {
        if rows.isEmpty {
            Text(searching ? "No songs match “\(query)”." : picked.isEmpty ? "No songs here yet." : "No songs have every tag you picked.")
                .plText(.body, color: PLColor.textSecondary)
                .padding(PLSpace.s6).frame(maxWidth: .infinity, alignment: .leading)
        } else if !sections.isEmpty {
            // One flat lazy stack, so a library of thousands draws only the rows on screen; each row carries its own corners.
            LazyVStack(spacing: 0) {
                ForEach(items(sections)) { item in
                    switch item {
                    case .letter(let l):
                        Text(verbatim: l).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                            .padding(.horizontal, PLSpace.s6).padding(.top, PLSpace.s5).padding(.bottom, 6)
                            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                    case .song(let s, let first, let last):
                        let card = UnevenRoundedRectangle(topLeadingRadius: first ? PLRadius.lg : 0, bottomLeadingRadius: last ? PLRadius.lg : 0,
                                                          bottomTrailingRadius: last ? PLRadius.lg : 0, topTrailingRadius: first ? PLRadius.lg : 0, style: .continuous)
                        // The clip keeps the open song's tint inside the section's rounded corners.
                        row(s).background(PLColor.surfaceCard, in: card).clipShape(card)
                            .overlay(alignment: .top) { if !first { Rectangle().fill(PLColor.separator).frame(height: 0.5).padding(.leading, 16) } }
                    }
                }
            }
        } else {
            PLLazyListGroup(header: String(localized: "\(rows.count) songs"), inset: false, items: rows) { row($0) } empty: { EmptyView() }
        }
    }

    private func items(_ sections: [(letter: String, songs: [LibrarySong])]) -> [Item] {
        sections.flatMap { section in
            [Item.letter(section.letter)] + section.songs.enumerated().map { Item.song($1, first: $0 == 0, last: $0 == section.songs.count - 1) }
        }
    }

    private func letterIndex(_ letters: [String], _ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Button { withAnimation(.none) { proxy.scrollTo("letter-\(letter)", anchor: .top) } } label: {
                    Text(verbatim: letter).font(PLFont.sans(600, 11, relativeTo: .caption2)).foregroundStyle(PLColor.accent).frame(width: 22, height: 14)
                }
                .buttonStyle(.plain).accessibilityLabel(Text(verbatim: letter)).accessibilityHint("Jumps to this letter")
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Letters").padding(.trailing, 2)
    }
}
