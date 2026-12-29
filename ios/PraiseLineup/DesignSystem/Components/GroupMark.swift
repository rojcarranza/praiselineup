import Domain
import SwiftUI

// A group's mark (PLS-89): the icon and colour a person gave it. Colour never stands alone: the icon and the name always sit with it,
// and VoiceOver reads the name and skips the mark.

/// One of the look icons: Apple's symbol, or the drawn cross.
struct PLGroupGlyph: View {
    var icon: GroupIcon
    var size: CGFloat
    var color: Color

    var body: some View {
        if let symbol = icon.symbol {
            PLIcon(name: symbol, size: size, color: color)
        } else {
            CrossShape().stroke(color, style: StrokeStyle(lineWidth: max(1.5, size * 0.12), lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.62, height: size * 0.82)
                .frame(width: size, height: size)
        }
    }
}

/// A Latin cross, since Apple's symbols have none: a tall bar with the arm a third of the way down.
struct CrossShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        let arm = rect.minY + rect.height * 0.3
        path.move(to: CGPoint(x: rect.minX, y: arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: arm))
        return path
    }
}

/// The tile beside a group's name: its icon on its colour.
struct PLGroupMark: View {
    var look: GroupLook
    var size: CGFloat = 30

    var body: some View {
        PLGroupGlyph(icon: look.icon, size: (size * 0.57).rounded(), color: look.color.glyph)
            .frame(width: size, height: size)
            .background(look.color.solid, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A group's tag: its icon and name in its colour, on the colour's tint.
struct PLGroupTag: View {
    var look: GroupLook
    var name: String
    /// What VoiceOver reads when `name` is a short form.
    var spoken: String?
    var compact = true
    @ScaledMetric(relativeTo: .caption) private var textScale: CGFloat = 1

    private var minHeight: CGFloat { compact ? 18 : 22 }

    var body: some View {
        HStack(spacing: PLSpace.s2) {
            PLGroupGlyph(icon: look.icon, size: compact ? 12 : 14, color: look.color.text)
            Text(name).font(PLFont.sans(600, compact ? 11 : 12, relativeTo: .caption)).lineLimit(1)
        }
        .foregroundStyle(look.color.text)
        .padding(.horizontal, PLSpace.s4)
        .frame(minHeight: minHeight)
        .background(look.color.soft, in: RoundedRectangle(cornerRadius: minHeight / 2 * max(textScale, 1), style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? name)
    }
}

/// What a library's tile shows: its group's own mark, or an icon on a tile for Mine, the catalog and the Songbook.
struct PLLibraryMark: Hashable {
    enum Drawing: Hashable {
        case group(GroupLook)
        case icon(String, PLRowTile)
    }
    /// The library's name, which reads the tile aloud.
    let name: String
    let drawing: Drawing
}

extension PLLibraryMark.Drawing {
    /// The picked look, or the original mark.
    init(_ picked: GroupLook?, original: Self) { self = picked.map { .group($0) } ?? original }

    /// The three parts `PLListRow` draws a mark from.
    var look: GroupLook? { if case .group(let look) = self { look } else { nil } }
    var icon: String? { if case .icon(let name, _) = self { name } else { nil } }
    var tile: PLRowTile { if case .icon(_, let tile) = self { tile } else { .accent } }
}

extension LookLibrary {
    /// What the library wears until this person picks a look.
    var original: PLLibraryMark.Drawing {
        switch self {
        case .mine: .icon("user", .secondary)
        case .catalog: .icon("book-open", .night)
        case .songbook: .icon("file-music", .sky)
        }
    }

    /// The icon and colour of the sheet that stand for the original. The catalog's night is none of the nine, so it is a colour of its own.
    var originalLook: GroupLook {
        switch self {
        case .mine: GroupLook(icon: .person, color: .gray)
        case .catalog:
            GroupLook(icon: .openbook, color: DesignTokens.palette["night-500"].map { .custom(CustomLookColor($0.uiColor)) } ?? .named(.gray))
        case .songbook: GroupLook(icon: .sheet, color: .sky)
        }
    }
}

struct PLLibraryTile: View {
    let mark: PLLibraryMark
    var size: CGFloat = 30

    var body: some View {
        Group {
            switch mark.drawing {
            case .group(let look): PLGroupMark(look: look, size: size)
            case .icon(let name, let tile):
                PLIcon(name: name, size: (size * 0.57).rounded(), color: tile.glyphColor).frame(width: size, height: size)
                    .background(tile.color, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: mark.name))
    }
}

/// A library's tile beside text, which grows with the text: `size` at the default text size.
struct PLScaledLibraryTile: View {
    let mark: PLLibraryMark
    @ScaledMetric private var size: CGFloat

    init(mark: PLLibraryMark, size: CGFloat) {
        self.mark = mark
        _size = ScaledMetric(wrappedValue: size, relativeTo: .subheadline)
    }

    var body: some View { PLLibraryTile(mark: mark, size: size.rounded()) }
}
