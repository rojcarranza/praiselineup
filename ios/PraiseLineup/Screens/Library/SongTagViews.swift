import ChordKit
import SwiftUI

/// One tag as a capsule, drawn like the song editor's "+ Verse" chips: grey with a tag mark, or green with a check while picked.
private struct SongTagChip: View {
    let tag: String
    var icon = "tag"
    var on = false

    var body: some View {
        HStack(spacing: 4) {
            PLIcon(name: on ? "check" : icon, size: 13, color: on ? PLColor.textOnAccent : PLColor.textSecondary)
            Text(verbatim: tag).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(on ? PLColor.textOnAccent : PLColor.textPrimary)
        }
        .padding(.horizontal, 12).frame(minHeight: 32).background(on ? PLColor.accentFill : PLColor.surfaceSunken, in: Capsule())
        .frame(minHeight: PLLayout.hitMin).contentShape(Capsule())
    }
}

/// The tag filter under the Library's search (PLS-330): one chip per tag on the songs listed, sideways when they do not all fit. Picking
/// chips leaves only the songs that have every picked tag; picking one again lets it go. Shown only when a listed song has a tag.
struct SongTagFilter: View {
    /// The tags to offer, from `SongsReadModel.tags(in:)`.
    let tags: [String]
    /// The picked tags, by `SongTags.key`.
    @Binding var picked: Set<String>

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { tag in
                    let key = SongTags.key(tag)
                    let on = picked.contains(key)
                    Button {
                        if on { picked.remove(key) } else { picked.insert(key) }
                    } label: {
                        SongTagChip(tag: tag, on: on)
                    }
                    .buttonStyle(PLPressStyle())
                    .accessibilityLabel(Text(verbatim: tag))
                    .accessibilityHint("Shows only songs with this tag")
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("tag-filter-\(tag)")
                }
            }
        }
        .scrollClipDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tags")
    }

    /// The picks that are still on offer: a tag the songs listed no longer have is not filtered by, so the list never empties for a chip out of sight.
    static func active(_ picked: Set<String>, among tags: [String]) -> Set<String> { picked.intersection(tags.map(SongTags.key)) }
}

/// The song editor's tags (PLS-330): the song's tags, each taken off with a tap; a field to type a new one; and the tags other songs
/// already have, one tap each, so a library keeps one spelling of each.
struct SongTagEditor: View {
    @Binding var tags: [String]
    /// The tags other songs in the library have.
    let others: [String]
    /// Whether the examples may name church words.
    let church: Bool
    @Binding var typed: String

    private var suggestions: [String] {
        let have = Set(tags.map(SongTags.key))
        return others.filter { !have.contains(SongTags.key($0)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tags").plText(.footnote, color: PLColor.textSecondary)
            if !tags.isEmpty {
                PLFlowLayout(alignment: .center, spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Button {
                            tags.removeAll { SongTags.key($0) == SongTags.key(tag) }
                        } label: {
                            SongTagChip(tag: tag, icon: "x")
                        }
                        .buttonStyle(PLPressStyle())
                        .accessibilityLabel(Text("Remove tag \(tag)"))
                        .accessibilityIdentifier("editor-tag-\(tag)")
                    }
                }
            }
            HStack(alignment: .top, spacing: PLSpace.s4) {
                PLTextField(placeholder: "Add a tag", text: $typed)
                    .submitLabel(.done)
                    .onSubmit(add)
                PLButton(title: "Add", variant: .secondary, size: .md, action: add)
                    .fixedSize()
                    .disabled(SongTags.clean(typed) == nil)
                    .accessibilityLabel("Add tag")
                    .accessibilityIdentifier("editor-tag-add")
            }
            if !suggestions.isEmpty {
                PLFlowLayout(alignment: .center, spacing: 6) {
                    ForEach(suggestions, id: \.self) { tag in
                        Button {
                            tags = SongTags.adding(tag, to: tags)
                        } label: {
                            SongTagChip(tag: tag, icon: "plus")
                        }
                        .buttonStyle(PLPressStyle())
                        .accessibilityLabel(Text("Add tag \(tag)"))
                        .accessibilityIdentifier("editor-tag-suggestion-\(tag)")
                    }
                }
            }
            Text(SongTags.examples(church: church)).plText(.footnote, color: PLColor.textSecondary)
        }
    }

    /// Adds what is typed, when it is a tag the song does not have yet, and empties the field.
    func add() {
        tags = SongTags.adding(typed, to: tags)
        typed = ""
    }
}
