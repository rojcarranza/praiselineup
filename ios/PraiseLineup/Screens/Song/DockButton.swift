import SwiftUI

/// One of the five dock buttons: a value (key, capo fret) or an icon over a small label.
struct DockButton: View {
    let label: String
    var value: String?
    var icon: String?
    var active = false
    /// The bar's beats, drawn in the label's place while the click plays: `beat` is lit, beat 1 in gold.
    var beats: Int?
    /// Every how many beats a long dot is drawn after the first; 0 for the first alone (6/8 draws beats 1 and 4 long).
    var group = 0
    var beat = -1
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let labelFont = PLFont.sans(600, 10, relativeTo: .caption)

    private func valueText(_ text: String) -> Text { PLFont.sansText(text, 700, 17, relativeTo: .body, typeSize: typeSize) }

    var body: some View {
        Button(action: action) {
            DockLines(icon: icon != nil) {
                valueText("G").hidden()
                if let icon {
                    PLIcon(name: icon, size: 21, color: active ? PLColor.textOnAccent : PLColor.textPrimary)
                } else {
                    valueText(value ?? "").foregroundStyle(active ? PLColor.textOnAccent : PLColor.chord)
                }
                Text(verbatim: "G").font(Self.labelFont).hidden()
                plLocalized(label).font(Self.labelFont).foregroundStyle(active ? PLColor.textOnAccent : PLColor.textPrimary).opacity(0.85)
                    .opacity(beats == nil ? 1 : 0)
                    .overlay { if let beats { beatDots(beats) } }
            }
            // One line: where the dock has too little room, the words get smaller rather than break.
            .lineLimit(1).minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, minHeight: 50)
            // A large label nearly fills its button, and a capsule's curve would leave its first and last letters off the colour.
            .background(
                active ? PLColor.accentFill : .clear,
                in: typeSize.isAccessibilitySize ? AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) : AnyShape(Capsule())
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .accessibilityLabel(value.map { "\(plLocalizedString(label)), \($0)" } ?? plLocalizedString(label))
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func beatDots(_ beats: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<beats, id: \.self) { i in
                let long = i == 0 || (group > 0 && i % group == 0)
                // The lit beat and the downbeat read on every theme's fill in its label color; the downbeat is the longer dot.
                Capsule().fill(i == beat ? PLColor.textOnAccent : PLColor.textOnAccent.opacity(0.35))
                    .frame(width: long ? 10 : 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A dock button's value or icon over its label. Each line is as tall as a letter of its font whatever it shows: an icon keeps its size
/// while a value grows with the text size, and the dock centres each button in its height, so a shorter icon's button would lift its label
/// off a value's. Where the dock is short of room it gives each button the same share of the width the button needs (`PLFitRow`'s
/// shrink), and the button gets smaller as a whole by that share: values, labels, the lines and the space between them alike. A line that
/// got smaller by itself, a wide key such as F♯m or a label wider than its value, made its button shorter and its label smaller than the rest.
///
/// Its parts, in order: a letter in the value's font, the value or icon, a letter in the label's font, the label.
private struct DockLines: Layout {
    /// Whether the second part is an icon, which stands in the middle of a value's line rather than on its baseline.
    var icon: Bool
    var spacing: CGFloat = 2
    var padding: CGFloat = 3

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = idealWidth(subviews)
        let scale = factor(width, proposal.width)
        return CGSize(width: width * scale, height: height(subviews) * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let scale = factor(idealWidth(subviews), bounds.width)
        var top = bounds.midY - height(subviews) * scale / 2
        for (index, (letter, part)) in [(subviews[0], subviews[1]), (subviews[2], subviews[3])].enumerated() {
            let line = letter.sizeThatFits(.unspecified)
            let size = ProposedViewSize(width: part.sizeThatFits(.unspecified).width * scale, height: nil)
            letter.place(at: CGPoint(x: bounds.midX, y: top), anchor: .top, proposal: ProposedViewSize(width: line.width * scale, height: nil))
            if icon && index == 0 {
                part.place(at: CGPoint(x: bounds.midX, y: top + line.height * scale / 2), anchor: .center, proposal: size)
            } else {
                let baseline = letter.dimensions(in: .unspecified)[VerticalAlignment.lastTextBaseline] * scale
                part.place(
                    at: CGPoint(x: bounds.midX, y: top + baseline - part.dimensions(in: size)[VerticalAlignment.lastTextBaseline]), anchor: .top, proposal: size
                )
            }
            top += (line.height + spacing) * scale
        }
    }

    private func idealWidth(_ subviews: Subviews) -> CGFloat {
        max(subviews[1].sizeThatFits(.unspecified).width, subviews[3].sizeThatFits(.unspecified).width) + 2 * padding
    }

    /// The two letters' lines: as tall as their fonts at the full size, whatever the value or label in them.
    private func height(_ subviews: Subviews) -> CGFloat {
        subviews[0].sizeThatFits(.unspecified).height + spacing + subviews[2].sizeThatFits(.unspecified).height
    }

    private func factor(_ ideal: CGFloat, _ width: CGFloat?) -> CGFloat {
        guard let width, width.isFinite, ideal > 0 else { return 1 }
        return min(1, width / ideal)
    }
}
