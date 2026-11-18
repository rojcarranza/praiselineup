import SwiftUI
import UIKit

/// The light mode themes in Settings › Appearance, each with the app icon it sets. The list is `PLLightTheme.all`, generated from the design system's `themes.css`, so a
/// theme added there shows up here with no code change. Each tile draws its own colors, not the theme in use.
struct LightThemePicker: View {
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text("Light theme").plText(.body)
            HStack(spacing: PLSpace.s5) {
                ForEach(PLLightTheme.all, id: \.id) { tile($0) }
            }
            Text("Dark mode keeps its own colors.").plText(.caption, color: PLColor.textSecondary)
        }
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s5)
    }

    private func tile(_ theme: PLLightThemeToken) -> some View {
        let selected = theme.id == selection
        let ground = theme.colors["bg-app"]!.color, fill = theme.colors["accent-fill"]!.color
        let label = theme.colors["text-on-accent"]!.color, ink = theme.colors["accent"]!.color
        return Button { choose(theme) } label: {
            VStack(spacing: PLSpace.s3) {
                ZStack(alignment: .leading) {
                    ground
                    Image(theme.iconTileImage).resizable().frame(width: 26, height: 26)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(8)
                    // A small picture of the theme in a tile of fixed height: its words grow with the text size up to the largest
                    // size before the accessibility sizes, where Play still fits its 16-point pill; past it they spilled out of the pill.
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "Aa").font(PLFont.sans(700, 15, relativeTo: .subheadline)).foregroundStyle(ink)
                        Capsule().fill(fill).frame(width: 40, height: 16)
                            .overlay { Text("Play").font(PLFont.sans(700, 9, relativeTo: .caption)).foregroundStyle(label) }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(.leading, 10)
                }
                .frame(maxWidth: .infinity).frame(height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? PLColor.accent : PLColor.borderStrong, lineWidth: selected ? 3 : 1))
                plLocalized(theme.name).plText(.caption).multilineTextAlignment(.center)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(plLocalized(theme.name))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("light-theme-\(theme.id)")
    }

    /// Picks the theme and sets the app icon it names. iOS shows its own alert for a changed icon and refuses a second change while that alert
    /// is up; the colors still change, and the icon is set again the next time a theme is picked.
    private func choose(_ theme: PLLightThemeToken) {
        selection = theme.id
        guard UIApplication.shared.supportsAlternateIcons, UIApplication.shared.alternateIconName != theme.alternateIconName else { return }
        UIApplication.shared.setAlternateIconName(theme.alternateIconName) { _ in }
    }
}
