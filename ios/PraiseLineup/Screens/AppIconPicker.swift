import SwiftUI
import UIKit

/// The app icons a person can pick in Settings (PLS-260): both are free. `alternateName` is nil for the standard icon.
enum PLAppIcon: String, CaseIterable, Identifiable {
    case standard = "Standard", volt = "Volt"
    var id: String { rawValue }
    var title: String { self == .volt ? rawValue : String(localized: "Standard") }
    var alternateName: String? { self == .volt ? "AppIconVolt" : nil }
    var tileImage: String { self == .volt ? "AppIconTileVolt" : "AppIconTileStandard" }
    init(alternateName: String?) { self = PLAppIcon.allCases.first { $0.alternateName == alternateName } ?? .standard }
}

/// Two tiles at the end of Appearance. iOS changes the home-screen icon and shows its own alert; a second switch while that alert is up
/// fails, so the selection always follows the icon iOS reports, never the tile tapped.
struct AppIconPicker: View {
    @State private var current = PLAppIcon(alternateName: UIApplication.shared.alternateIconName)

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text("App icon").plText(.body)
            HStack(spacing: PLSpace.s6) {
                ForEach(PLAppIcon.allCases) { icon in tile(icon) }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s5)
    }

    private func tile(_ icon: PLAppIcon) -> some View {
        let selected = icon == current
        return Button {
            guard icon != current else { return }
            UIApplication.shared.setAlternateIconName(icon.alternateName) { _ in
                Task { @MainActor in current = PLAppIcon(alternateName: UIApplication.shared.alternateIconName) }
            }
        } label: {
            VStack(spacing: PLSpace.s4) {
                Image(icon.tileImage).resizable().scaledToFit().frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? PLColor.accent : Color.clear, lineWidth: 3).padding(-4))
                Text(icon.title).plText(.caption)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(icon.title) icon"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("app-icon-\(icon.rawValue.lowercased())")
    }
}
