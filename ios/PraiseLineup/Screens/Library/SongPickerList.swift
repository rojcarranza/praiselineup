import ChordKit
import Domain
import SwiftUI

/// The songs of a sheet that picks one from more than one library (issue #1260; the design's SourceFilter page): the search, the source buttons,
/// the tags and the songs, which the three narrow together. Add from library, the two song sheets of Combine songs and the Setlist sheet of
/// someone who plays alone all draw it. With one library left to pick from, neither the buttons nor the rows' tiles show.
struct SongPickerList<Row: View>: View {
    /// The songs the sheet may offer.
    let scope: SongScope
    /// The picked library, by `LibraryEntry.id`; nil is All. The sheet's opener holds it where the pick must outlive the sheet.
    @Binding var source: String?
    /// The signpost a typed letter is measured under.
    var signpost: StaticString = "Search"
    var header: String?
    var footer: String?
    /// What the list says when there is no song to offer, whatever is picked or typed.
    var nothingToOffer: LocalizedStringKey = "No songs here yet."
    /// One song's row, with the library to end it with while the list mixes libraries.
    @ViewBuilder var row: (Song, PLLibraryMark?) -> Row

    @Environment(Store.self) private var store
    @State private var query = ""
    @State private var pickedTags: Set<String> = []

    var body: some View {
        // Every letter asks the read model, which holds the songs' search text, tags and libraries, and not each song.
        let model = store.library
        let offered = model.sources(in: scope)
        let entries = offered.count > 1 ? store.libraryEntries.filter { offered.contains($0.id) } : []
        // The sample church, which no account holds, has no library of its own to name: its songs would stand under no button.
        let libraries = entries.count == offered.count ? entries : []
        let picked = libraries.first { $0.id == source }
        let shown = shown(picked?.id)
        let tags = model.tags(in: shown)
        let found = model.songs(in: shown, query: query, tags: SongTagFilter.active(pickedTags, among: tags), order: .source)
        let marks = picked == nil ? Dictionary(uniqueKeysWithValues: libraries.map { ($0.id, $0.mark(in: store)) }) : [:]
        VStack(spacing: PLSpace.s4) {
            PLSearchField(text: $query.timedSearch(signpost), placeholder: "Title, artist or key")
            if !libraries.isEmpty || !tags.isEmpty {
                // The buttons' and the tags' touch areas are taller than they are drawn, which spaces the two rows by itself.
                VStack(alignment: .leading, spacing: 0) {
                    if !libraries.isEmpty { SourceFilter(libraries: libraries, picked: picked?.id, onPick: pick) }
                    if !tags.isEmpty { SongTagFilter(tags: tags, picked: $pickedTags) }
                }
            }
            PLList(header: header, footer: footer, inset: false, items: found.rows) { entry in
                row(entry.song, libraries.entry(of: entry).flatMap { marks[$0.id] })
            } empty: {
                nothingFound(in: picked)
            }
        }
    }

    private func shown(_ library: String?) -> SongScope { library.map { .source($0, of: scope) } ?? scope }

    /// Shows one library's songs, or every one's. The search stays; a picked tag the songs now shown do not have is let go.
    private func pick(_ library: String?) {
        source = library
        pickedTags = SongTagFilter.active(pickedTags, among: store.library.tags(in: shown(library)))
    }

    @ViewBuilder private func nothingFound(in picked: LibraryEntry?) -> some View {
        let query = SongSearch.trimmed(query)
        VStack(alignment: .leading, spacing: PLSpace.s2) {
            Group {
                if store.library.rows(in: scope, query: "", limit: 0).count == 0 {
                    Text(nothingToOffer)
                } else if let picked {
                    Text(query.isEmpty ? "No \(picked.name) songs have every tag you picked." : "No \(picked.name) songs match “\(query)”.")
                } else {
                    Text(query.isEmpty ? "No songs have every tag you picked." : "No songs match “\(query)”.")
                }
            }
            .plText(.body, color: PLColor.textSecondary)
            if picked != nil {
                Button {
                    pick(nil)
                } label: {
                    Text("Search every source").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.accent)
                        .frame(minHeight: PLLayout.hitMin, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(PLPressStyle())
                .accessibilityIdentifier("search-every-source")
            }
        }
        .padding(PLSpace.s6).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The source buttons under a song sheet's search: All, then each library with a song to offer, by its name and its tile. One is always picked.
/// They stand on one line that scrolls sideways when they do not all fit, and at the accessibility text sizes on as few lines as keep each
/// name whole, where nothing scrolls sideways.
struct SourceFilter: View {
    let libraries: [LibraryEntry]
    /// The picked library's id; nil is All.
    let picked: String?
    var onPick: (String?) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    /// How tall a tile stands, which All keeps too: it has no tile, and would otherwise be the shorter button at the accessibility sizes.
    @ScaledMetric(relativeTo: .subheadline) private var tile: CGFloat = 18

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                PLFlowLayout(alignment: .center, spacing: 6, lineSpacing: 8) { buttons }.padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollViewReader { line in
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) { buttons } }
                        // The line runs to the sheet's edges, so a button that does not fit is cut there and shows there is more.
                        .contentMargins(.horizontal, PLLayout.sheetMargin, for: .scrollContent)
                        .padding(.horizontal, -PLLayout.sheetMargin)
                        .onAppear { line.scrollTo(picked ?? Self.all) }
                        .onChange(of: picked) { withAnimation { line.scrollTo(picked ?? Self.all) } }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Source")
    }

    private static let all = "all"

    /// The library's kind in the button's identifier, which a UI test can name where a group's id differs from run to run.
    private func word(_ library: LibraryEntry) -> String {
        switch library.kind {
        case .group: "group"
        case .mine: "mine"
        case .catalog: "catalog"
        case .songbook: "songbook"
        }
    }

    @ViewBuilder private var buttons: some View {
        button(nil)
        ForEach(libraries) { button($0) }
    }

    private func button(_ library: LibraryEntry?) -> some View {
        let on = library?.id == picked
        let name = library?.name ?? String(localized: "All")
        return Button {
            onPick(library?.id)
        } label: {
            HStack(spacing: 6) {
                if let library { PLScaledLibraryTile(mark: library.mark(in: store), size: 18) }
                PLWholeWords(name).font(PLFont.sans(on ? 600 : 500, 14, relativeTo: .subheadline))
                    .foregroundStyle(on ? PLColor.textOnAccent : PLColor.textPrimary)
            }
            .frame(minHeight: tile.rounded())
            .padding(.leading, library == nil ? 12 : 7).padding(.trailing, library == nil ? 12 : 11)
            .padding(.vertical, typeSize.isAccessibilitySize ? 9 : PLSpace.s2).frame(minHeight: 32)
            .background(on ? PLColor.accentFill : PLColor.surfaceCard, in: Capsule())
            .overlay { if !on { Capsule().strokeBorder(PLColor.borderStrong) } }
            .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle())
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("source-\(library.map(word) ?? Self.all)")
        .id(library?.id ?? Self.all)
    }
}
