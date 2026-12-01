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

    private static let valueFont = PLFont.sans(700, 17, relativeTo: .body)

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                if let icon {
                    // A value grows with the text size while an icon keeps its size, and the dock centres each button in its height, so an
                    // icon sits on a value's line: values and icons stay level and the labels share one line at every text size.
                    Text(verbatim: "G").font(Self.valueFont).hidden()
                        .overlay { PLIcon(name: icon, size: 21, color: active ? PLColor.textOnAccent : PLColor.textPrimary) }
                } else {
                    Text(value ?? "").font(Self.valueFont).foregroundStyle(active ? PLColor.textOnAccent : PLColor.chord)
                }
                plLocalized(label).font(PLFont.sans(600, 10, relativeTo: .caption)).foregroundStyle(active ? PLColor.textOnAccent : PLColor.textPrimary).opacity(0.85)
                    .opacity(beats == nil ? 1 : 0)
                    .overlay { if let beats { beatDots(beats) } }
            }
            // One line: where the dock has too little room, the words get smaller rather than break.
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 50)
            // A large label nearly fills its button, and a capsule's curve would leave its first and last letters off the colour.
            .background(active ? PLColor.accentFill : .clear, in: typeSize.isAccessibilitySize ? AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) : AnyShape(Capsule()))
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
