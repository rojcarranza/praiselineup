import SwiftUI
import UIKit

/// The light mode themes in Settings › Appearance, each with the app icon it sets. The list is `PLLightTheme.all`, generated from the design system's `themes.css`, so a
/// theme added there shows up here with no code change. Each tile draws its own colors, not the theme in use.
struct LightThemePicker: View {
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text("Light theme").plText(.body)
            ThemeTiles(spacing: PLSpace.s5) {
                ForEach(PLLightTheme.all, id: \.id) { tile($0) }
                // Every word of the names, as the tiles draw them, for ThemeTiles to measure; never shown.
                VStack(spacing: 0) {
                    ForEach(
                        Set(PLLightTheme.all.flatMap { plLocalizedString($0.name).split(whereSeparator: \.isWhitespace).map(String.init) }).sorted(), id: \.self
                    ) { Self.name($0) }
                }
                .hidden().accessibilityHidden(true)
            }
            Text("Dark mode keeps its own colors.").plText(.caption, color: PLColor.textSecondary)
        }
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s5)
    }

    /// A theme's name, or one of its words, as its tile draws it.
    private static func name(_ text: String) -> some View { Text(verbatim: text).plText(.caption) }

    private func tile(_ theme: PLLightThemeToken) -> some View {
        let selected = theme.id == selection
        let ground = theme.colors["bg-app"]!.color
        let fill = theme.colors["accent-fill"]!.color
        let label = theme.colors["text-on-accent"]!.color
        let ink = theme.colors["accent"]!.color
        return Button {
            choose(theme)
        } label: {
            VStack(spacing: PLSpace.s3) {
                ZStack(alignment: .leading) {
                    ground
                    Image(theme.iconTileImage).resizable().frame(width: 26, height: 26)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(8)
                    // A small picture of the theme, drawn as a picture: its Aa and Play keep their size at every text size, as a chord
                    // diagram's numbers do, so they stay inside the tile and the 16-point pill; as text they spilled out of the pill at the
                    // accessibility sizes. The theme's name under the tile is the text a person reads, and it grows with the text size.
                    Canvas { context, _ in
                        let face = { (size: CGFloat) in Font.custom(PLFont.faceName(family: .sans, weight: 700), fixedSize: size) }
                        context.draw(Text(verbatim: "Aa").font(face(15)).foregroundStyle(ink), at: .zero, anchor: .topLeading)
                        let pill = CGRect(x: 0, y: 24, width: 40, height: 16)
                        context.fill(Path(roundedRect: pill, cornerRadius: pill.height / 2), with: .color(fill))
                        context.draw(Text("Play").font(face(9)).foregroundStyle(label), at: CGPoint(x: pill.midX, y: pill.midY), anchor: .center)
                    }
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                    .padding(.leading, 10)
                }
                .frame(maxWidth: .infinity).frame(height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(
                        selected ? PLColor.accent : PLColor.borderStrong, lineWidth: selected ? 3 : 1))
                Self.name(plLocalizedString(theme.name)).multilineTextAlignment(.center)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(plLocalized(theme.name))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("light-theme-\(theme.id)")
    }

    /// Picks the theme and sets the app icon it names.
    private func choose(_ theme: PLLightThemeToken) {
        selection = theme.id
        theme.useAppIcon()
    }
}

/// The theme tiles side by side in equal shares of the row, their tops lined up, while a share holds the longest word of every name;
/// otherwise one under another at the row's full width. A name then wraps only between words at every text size, where three shares
/// broke "Fresh evergreen" into "Fresh evergree / n" at the largest sizes and the tiles stood at the heights of their names (PLS-617).
/// The last subview holds every word of the names, one under another, so its width is the longest word as the tiles draw it. The
/// tiles stay the same views in both arrangements: as `ViewThatFits` candidates, moved text failed the audit's Dynamic Type check (PREB-54).
private struct ThemeTiles: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (tile, frame) in zip(subviews.dropLast(), arrange(width: bounds.width, subviews: subviews).frames) {
            tile.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
        subviews.last?.place(at: bounds.origin, proposal: .zero)
    }

    private func arrange(width: CGFloat?, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        guard let words = subviews.last, subviews.count > 1 else { return (.zero, []) }
        let tiles = subviews.dropLast()
        let count = CGFloat(subviews.count - 1)
        let longestWord = words.sizeThatFits(.unspecified).width
        let width = width.flatMap { $0.isFinite ? $0 : nil } ?? longestWord * count + spacing * (count - 1)
        let share = (width - spacing * (count - 1)) / count
        if share >= longestWord {
            let frames = tiles.enumerated().map { i, tile in
                CGRect(x: CGFloat(i) * (share + spacing), y: 0, width: share, height: tile.sizeThatFits(ProposedViewSize(width: share, height: nil)).height)
            }
            return (CGSize(width: width, height: frames.map(\.maxY).max() ?? 0), frames)
        }
        var y: CGFloat = 0
        let frames = tiles.map { tile in
            let height = tile.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            defer { y += height + spacing }
            return CGRect(x: 0, y: y, width: width, height: height)
        }
        return (CGSize(width: width, height: frames.last?.maxY ?? 0), frames)
    }
}

// The app alone sets its icon; the extensions that share the theme tokens may not.
extension PLLightThemeToken {
    /// Sets the app icon this theme names. iOS shows its own alert for a changed icon and refuses a second change while that alert is up;
    /// the colors still change, and the icon is set again the next time a theme is picked.
    @MainActor func useAppIcon() {
        guard UIApplication.shared.supportsAlternateIcons, UIApplication.shared.alternateIconName != alternateIconName else { return }
        UIApplication.shared.setAlternateIconName(alternateIconName) { _ in }
    }
}
