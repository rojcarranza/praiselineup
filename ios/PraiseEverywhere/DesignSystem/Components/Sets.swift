import SwiftUI

/// The design system's SetHeader (components/groups/SetHeader.jsx): "Set 1" with its song count and length above a set's songs.
/// `set` nil is a church's plain "Setlist". The length reads "45 min planned" when the leader gave one, else "about 25 min" from the songs.
struct PESetHeader: View {
    var set: Int?
    var name: String?
    var count: Int
    var planned: Int?
    var estimate: Int?

    private var detail: String {
        var parts = [String(localized: "\(count) songs")]
        if let planned { parts.append(String(localized: "\(planned) min planned")) }
        if let estimate, estimate > 0 { parts.append(String(localized: "about \(estimate) min")) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        PEBesideOrUnder(spacing: PESpace.s3, underSpacing: 2) {
            Text(name ?? (set.map { "Set \($0)" } ?? "Setlist")).font(PEFont.display(17, relativeTo: .headline)).foregroundStyle(PEColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            peLocalized(detail).font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}
