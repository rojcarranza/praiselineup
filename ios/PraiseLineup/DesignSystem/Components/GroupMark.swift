import SwiftUI

// A group's mark (PLS-89): the icon and colour a person gave it. Colour never stands alone: the icon and the name always sit with it,
// and VoiceOver reads the name and skips the mark.

/// One of the eighteen group icons: Apple's symbol, or the drawn cross.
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
        path.move(to: CGPoint(x: rect.midX, y: rect.minY)); path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        let arm = rect.minY + rect.height * 0.3
        path.move(to: CGPoint(x: rect.minX, y: arm)); path.addLine(to: CGPoint(x: rect.maxX, y: arm))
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

/// The mark and name under a group page's title, for a person in two or more groups.
struct PLGroupTitleLine: View {
    @Environment(ChurchStore.self) private var store

    var body: some View {
        if store.showsGroupMark, let church = store.account?.church {
            HStack(spacing: PLSpace.s3) {
                PLGroupMark(look: store.look(of: church.id), size: 22)
                Text(church.name).plText(.subhead, color: PLColor.textSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(church.name)
        }
    }
}
