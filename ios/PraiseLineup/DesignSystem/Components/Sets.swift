import SwiftUI

/// The design system's SetHeader (components/groups/SetHeader.jsx): "Set 1" with its song count and length above a set's songs.
/// `set` nil is a church's plain "Setlist". The length reads "45 min planned" when the leader gave one, else "about 25 min" from the songs.
struct PLSetHeader: View {
    var set: Int?
    var name: String?
    var count: Int
    var planned: Int?
    var estimate: Int?

    /// "5 songs · 45 min planned · about 20 min". A date page's plain setlist puts it in its section label instead of under a set header.
    static func detail(count: Int, planned: Int?, estimate: Int?) -> String {
        var parts = [String(localized: "\(count) songs")]
        if let planned { parts.append(String(localized: "\(planned) min planned")) }
        if let estimate, estimate > 0 { parts.append(String(localized: "about \(estimate) min")) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        PLBesideOrUnder(spacing: PLSpace.s3, underSpacing: 2) {
            Text(verbatim: name ?? (set.map { String(localized: "Set \($0)") } ?? String(localized: "Setlist"))).font(
                PLFont.sans(700, 17, relativeTo: .headline)
            ).foregroundStyle(PLColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            plLocalized(Self.detail(count: count, planned: planned, estimate: estimate)).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(
                PLColor.textSecondary)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}
