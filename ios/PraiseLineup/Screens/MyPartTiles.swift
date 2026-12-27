import SwiftUI

/// My part in Settings (PLS-600): seven icon tiles, one tap each. A tile opens one of the three screens song screens and stage mode already
/// have; Song leader also asks what the leader holds, because most hold an instrument. Picking goes through `DisplaySettings.choose`.
struct MyPartTiles: View {
    @Environment(DisplaySettings.self) private var settings
    let inChurch: Bool
    @ScaledMetric(relativeTo: .body) private var tileWidth: CGFloat = 76

    private static let icons: [PLPlays: String] = [
        .guitar: "guitar", .piano: "piano", .ukulele: "ukulele", .bass: "bass", .drums: "drum", .vocals: "mic-vocal", .songLeader: "flag",
    ]

    var body: some View {
        let current = settings.plays
        VStack(alignment: .leading, spacing: PLSpace.s5) {
            PartTilesGrid(narrowest: tileWidth, spacing: PLSpace.s3) {
                ForEach(PLPlays.listed(inChurch: inChurch, current: current)) { plays in tile(plays, selected: plays == current) }
            }
            if current == .songLeader {
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    Text("What do you hold when you lead?").plText(.subhead, color: PLColor.textSecondary)
                    PLSegmentedControl(
                        options: PLLeaderHolds.allCases.map { PLOption(value: $0, label: $0.rawValue) },
                        selection: Binding(get: { settings.leaderHolds }, set: { settings.choose(.songLeader, holds: $0) }), compact: true
                    )
                    .accessibilityIdentifier("my-part-holds")
                }
            }
            Text(verbatim: Self.line(for: current, holds: settings.leaderHolds)).plText(.footnote, color: PLColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("my-part-line")
        }
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s5)
    }

    private func tile(_ plays: PLPlays, selected: Bool) -> some View {
        Button {
            settings.choose(plays)
        } label: {
            VStack(spacing: PLSpace.s3) {
                PLIcon(name: Self.icons[plays] ?? "music-2", size: 26, color: selected ? PLColor.accent : PLColor.textPrimary)
                PLWholeWords(plLocalizedString(plays.rawValue)).plText(.caption, color: PLColor.textPrimary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 76).padding(.horizontal, 4).padding(.vertical, PLSpace.s4)
            .background(selected ? PLColor.accentSoft : Color.clear, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous).strokeBorder(
                    selected ? PLColor.accent : PLColor.borderSubtle, lineWidth: selected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
        }
        .buttonStyle(PLPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plLocalizedString(plays.rawValue))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("my-part-" + plays.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))
    }

    /// The line under the tiles: the part and what its screen shows.
    static func line(for plays: PLPlays, holds: PLLeaderHolds) -> String {
        let screen: String =
            switch plays.screen(holds: holds) {
            case .chords: plLocalizedString("Chords over lyrics, with Key, Capo and Click.")
            case .drums: plLocalizedString("Tempo first, lyrics only.")
            case .vocals: plLocalizedString("Lyrics only, bigger text.")
            }
        let name = plays == .songLeader ? "\(plLocalizedString(plays.rawValue)) (\(plLocalizedString(holds.rawValue)))" : plLocalizedString(plays.rawValue)
        return "\(name): \(screen)"
    }
}

/// The tiles in as many equal columns as fit at `narrowest` or wider. Never a `LazyVGrid`: once Settings was scrolled far past a lazy grid
/// here, the first switch between light and dark moved the page 86 pt (issue #1422).
private struct PartTilesGrid: Layout {
    var narrowest: CGFloat
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let oneRow = narrowest * CGFloat(subviews.count) + spacing * CGFloat(max(subviews.count - 1, 0))
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? oneRow
        return CGSize(width: width, height: frames(width: width, subviews: subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (tile, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            tile.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        let columns = max(Int((width + spacing) / (narrowest + spacing)), 1)
        let share = max((width - spacing * CGFloat(columns - 1)) / CGFloat(columns), 0)
        var y: CGFloat = 0
        return stride(from: 0, to: subviews.count, by: columns).flatMap { first in
            let heights = subviews[first..<min(first + columns, subviews.count)].map { $0.sizeThatFits(ProposedViewSize(width: share, height: nil)).height }
            let tallest = heights.max() ?? 0
            defer { y += tallest + spacing }
            return heights.enumerated().map { column, height in
                CGRect(x: CGFloat(column) * (share + spacing), y: y + (tallest - height) / 2, width: share, height: height)
            }
        }
    }
}
