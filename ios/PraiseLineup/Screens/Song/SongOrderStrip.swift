import ChordKit
import Domain
import SwiftUI

/// The order a song is played in, as section tags joined by arrows (PLS-750, design `components/SongOrder`): each tag in its section's colour
/// on the soft fill, so the chart's own solid tags stay the strongest, and a section played more than once in a row as one tag with its count.
/// The tags wrap onto as many lines as they need.
struct SongOrderStrip: View {
    let order: [String]
    /// The tags' text size before Dynamic Type: the song page's 11, larger in stage mode.
    var size: CGFloat = 11
    /// On the song page a tap opens Song order; stage mode's strip is a reminder only.
    var onTap: (() -> Void)?

    var body: some View {
        if let onTap {
            Button(action: onTap) { strip }.buttonStyle(PLPressStyle(dims: false))
                .accessibilityLabel(SongOrder.spoken(order)).accessibilityHint("Opens the song order").accessibilityIdentifier("song-order")
        } else {
            strip.accessibilityElement(children: .ignore).accessibilityLabel(SongOrder.spoken(order)).accessibilityIdentifier("song-order")
        }
    }

    private var strip: some View {
        PLFlowLayout(alignment: .center, spacing: size * 0.4, lineSpacing: size * 0.55) {
            // Each arrow goes with the tag after it, so a line never starts or ends on a lone arrow.
            ForEach(Array(SongOrder.runs(order).enumerated()), id: \.offset) { index, run in
                HStack(spacing: size * 0.4) {
                    if index > 0 { PLIcon(name: "arrow-right", size: size, color: PLColor.textTertiary) }
                    SongOrderTag(name: run.name, times: run.times, size: size)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// One section of a song order: its name in its section's colour on the soft fill, and its count when it is played more than once in a row.
struct SongOrderTag: View {
    let name: String
    var times = 1
    /// The text size before Dynamic Type.
    var size: CGFloat = 11

    var body: some View {
        let look = SectionKind(name: name).look
        let text = times > 1 ? String(localized: "\(name) ×\(times)") : name
        Text(verbatim: text).font(PLFont.sans(700, size, relativeTo: .caption)).tracking(size * SectionTag.tracking)
            .textCase(.uppercase).foregroundStyle(look.text).lineLimit(1).fixedSize()
            .padding(.horizontal, size * 0.64).padding(.vertical, size * 0.36)
            .background(look.soft, in: RoundedRectangle(cornerRadius: size * 0.45, style: .continuous))
    }
}
