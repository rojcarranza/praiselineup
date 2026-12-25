import Domain
import SwiftUI
import UIKit

// MARK: Switch

struct PLSwitch: View {
    @Binding var isOn: Bool
    let label: String

    var body: some View {
        Toggle(label, isOn: $isOn).labelsHidden().toggleStyle(PLToggleStyle()).accessibilityLabel(plLocalizedString(label))
    }
}

struct PLToggleStyle: ToggleStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            Capsule().fill(configuration.isOn ? PLColor.accent : PLColor.borderStrong)
                .frame(width: 51, height: 31)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).frame(width: 27, height: 27).padding(2)
                        .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
                }
                .animation(PLMotion.spring, value: configuration.isOn)
                .frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

// MARK: Segmented control

struct PLOption<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    /// A group's icon, drawn in its colour before the label (Library's group chips, PLS-89).
    var look: GroupLook?
    /// An icon drawn in the app's accent before the label (the Songbook tab); a group's look takes its place.
    var icon: String?
    /// What VoiceOver reads when the label is a short form: a church's full name.
    var spoken: String?
    /// The label is the person's own words, shown as typed and never translated.
    var verbatim = false
    /// Holding the option offers Rename.
    var rename: (() -> Void)?
    var id: Value { value }
}

/// Reads a full name aloud when the button shows its short form; otherwise the button keeps its own words.
private struct SpokenLabel: ViewModifier {
    let spoken: String?
    func body(content: Content) -> some View {
        if let spoken { content.accessibilityLabel(Text(verbatim: spoken)) } else { content }
    }
}

struct PLSegmentedControl<Value: Hashable>: View {
    let options: [PLOption<Value>]
    @Binding var selection: Value
    var compact = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private func words(_ o: PLOption<Value>, weight: Int) -> Text {
        PLFont.sansText(o.verbatim ? o.label : plLocalizedString(o.label), weight, compact ? 13 : 14, relativeTo: .subheadline, typeSize: typeSize)
    }

    @ViewBuilder private func optionLabel(_ o: PLOption<Value>, weight: Int) -> some View {
        if let look = o.look {
            HStack(spacing: PLSpace.s2) {
                PLGroupGlyph(icon: look.icon, size: 12, color: look.color.text)
                words(o, weight: weight)
            }
        } else if let icon = o.icon {
            HStack(spacing: PLSpace.s2) {
                PLIcon(name: icon, size: 12, color: PLColor.accent)
                words(o, weight: weight)
            }
        } else {
            words(o, weight: weight)
        }
    }

    /// Options at the width their words need, the row scrolling sideways when they do not all fit. At the accessibility text sizes one
    /// option can take a third of a narrow column, and the scroll hid whole options past its edge (Songbook beside a song on an iPad,
    /// issue #1119), so there the options go onto as few lines as keep each one whole.
    var scrolls = false

    var body: some View {
        if scrolls && !typeSize.isAccessibilitySize {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) { buttons(fixed: true) }.padding(2)
            }
            .background(PLColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            equalRow
        }
    }

    private var equalRow: some View {
        // The design sets one line of equal widths: at the default text size a long option ("Announcement" in a third of an
        // iPhone) shrinks a little instead of breaking. Larger text sizes give each option the room its label needs.
        PLFitRow(whenTooWide: scrolls ? .wrap : .stack, alwaysEqual: typeSize <= .large) { buttons(fixed: false) }
            .padding(2)
            .background(PLColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder private func buttons(fixed: Bool) -> some View {
        ForEach(options) { o in
            let on = o.value == selection
            Button {
                selection = o.value
            } label: {
                // Every option holds the room of its selected weight, so picking one never changes how the row is laid out.
                ZStack {
                    optionLabel(o, weight: 600).hidden()
                    optionLabel(o, weight: on ? 600 : 500)
                }
                .lineLimit(typeSize <= .large ? 1 : nil).minimumScaleFactor(0.8)
                .foregroundStyle(PLColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: compact ? 28 : 34)
                .padding(.horizontal, PLSpace.s5)
                .background {
                    if on {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(PLColor.surfaceRaised).shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            .modifier(SpokenLabel(spoken: o.spoken))
            .contextMenu { if let rename = o.rename { Button("Rename", systemImage: "pencil", action: rename) } }
            .fixedSize(horizontal: fixed, vertical: false)
        }
    }
}

extension PLSegmentedControl where Value == String {
    init(_ labels: [String], selection: Binding<String>, compact: Bool = false) {
        self.init(options: labels.map { PLOption(value: $0, label: $0) }, selection: selection, compact: compact)
    }
}

/// A row of labelled controls that keeps every word whole (PREB-41). The labels share the width equally, as the design draws them,
/// while each fits its share on one line; a label too long for its share keeps the width it needs and the others share the rest.
/// When the labels cannot all fit on one line, the row stacks them, wraps them onto as few lines as hold them, or shrinks them if they
/// are the kind that scale down.
struct PLFitRow: Layout {
    enum WhenTooWide { case stack, wrap, shrink }

    var spacing: CGFloat = 2
    var whenTooWide = WhenTooWide.stack
    /// Equal widths whatever the labels need.
    var alwaysEqual = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(width: proposal.width, subviews: subviews)
        return CGSize(width: proposal.width ?? frames.last?.maxX ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat?, subviews: Subviews) -> [CGRect] {
        let needed = subviews.map { $0.sizeThatFits(.unspecified).width }
        guard let width, width.isFinite else { return row(needed, subviews) }
        let room = max(width - spacing * CGFloat(subviews.count - 1), 0)
        if alwaysEqual { return row(needed.map { _ in room / CGFloat(subviews.count) }, subviews) }
        let total = needed.reduce(0, +)
        if total <= room { return row(shares(of: room, needed: needed), subviews) }
        switch whenTooWide {
        case .shrink: return row(needed.map { $0 * room / total }, subviews)
        case .stack: return stack(width, subviews)
        case .wrap: return wrap(width, needed: needed, subviews: subviews)
        }
    }

    /// Each label gets what it needs, or an even share of what the longer labels leave if that is more.
    private func shares(of room: CGFloat, needed: [CGFloat]) -> [CGFloat] {
        var left = room
        var count = CGFloat(needed.count)
        for width in needed.sorted(by: >) where width > left / max(count, 1) {
            left -= width
            count -= 1
        }
        return needed.map { max($0, left / max(count, 1)) }
    }

    private func row(_ widths: [CGFloat], _ subviews: Subviews) -> [CGRect] {
        let heights = zip(subviews, widths).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }
        let tallest = heights.max() ?? 0
        var x: CGFloat = 0
        return zip(widths, heights).map { width, height in
            defer { x += width + spacing }
            return CGRect(x: x, y: (tallest - height) / 2, width: width, height: height)
        }
    }

    /// The fewest lines that each hold their labels as one row would, in order and as evenly as the lines allow, earlier lines taking
    /// any one more, so four labels go two and two rather than three and one. Where no such lines hold them, the labels stack.
    private func wrap(_ width: CGFloat, needed: [CGFloat], subviews: Subviews) -> [CGRect] {
        for count in 2..<max(subviews.count, 2) {
            let lines = (0..<count).map { line in
                let start = line * (subviews.count / count) + min(line, subviews.count % count)
                return start..<(start + subviews.count / count + (line < subviews.count % count ? 1 : 0))
            }
            let rooms = lines.map { max(width - spacing * CGFloat($0.count - 1), 0) }
            guard zip(lines, rooms).allSatisfy({ line, room in line.map { needed[$0] }.reduce(0, +) <= room }) else { continue }
            var y: CGFloat = 0
            return zip(lines, rooms).flatMap { line, room in
                let frames = row(shares(of: room, needed: line.map { needed[$0] }), subviews[line])
                defer { y += (frames.map(\.maxY).max() ?? 0) + spacing }
                return frames.map { $0.offsetBy(dx: 0, dy: y) }
            }
        }
        return stack(width, subviews)
    }

    private func stack(_ width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var y: CGFloat = 0
        return subviews.map { subview in
            let height = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            defer { y += height + spacing }
            return CGRect(x: 0, y: y, width: width, height: height)
        }
    }
}

/// Two views on one line where they fit at their full widths, otherwise the second under the first, so neither breaks a word to
/// share the width. They stay the same views at every width: as `ViewThatFits` candidates, every text that moved from one
/// arrangement to the other failed the Dynamic Type check of the accessibility audit (PREB-54).
struct PLBesideOrUnder: Layout {
    var spacing: CGFloat
    var underSpacing: CGFloat
    var alignment: VerticalAlignment = .center
    var underAlignment: HorizontalAlignment = .leading

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(width: proposal.width, subviews: subviews).frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat?, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        guard subviews.count == 2 else {
            let only = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero
            return (only, [CGRect(origin: .zero, size: only)])
        }
        let firstIdeal = subviews[0].sizeThatFits(.unspecified)
        let secondIdeal = subviews[1].sizeThatFits(.unspecified)
        if firstIdeal.width + spacing + secondIdeal.width <= width ?? .infinity {
            let first = subviews[0].sizeThatFits(ProposedViewSize(width: width.map { $0 - spacing - secondIdeal.width }, height: nil))
            let height = max(first.height, secondIdeal.height)
            func y(_ size: CGSize) -> CGFloat { alignment == .top ? 0 : (height - size.height) / 2 }
            return (
                CGSize(width: first.width + spacing + secondIdeal.width, height: height),
                [
                    CGRect(origin: CGPoint(x: 0, y: y(first)), size: first),
                    CGRect(origin: CGPoint(x: first.width + spacing, y: y(secondIdeal)), size: secondIdeal),
                ]
            )
        }
        let first = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let second = subviews[1].sizeThatFits(ProposedViewSize(width: min(width ?? .infinity, secondIdeal.width), height: nil))
        let total = max(first.width, second.width)
        func x(_ size: CGSize) -> CGFloat {
            switch underAlignment {
            case .trailing: total - size.width
            case .center: (total - size.width) / 2
            default: 0
            }
        }
        return (
            CGSize(width: total, height: first.height + underSpacing + second.height),
            [
                CGRect(origin: CGPoint(x: x(first), y: 0), size: first),
                CGRect(origin: CGPoint(x: x(second), y: first.height + underSpacing), size: second),
            ]
        )
    }
}

// MARK: Text field

struct PLTextField: View {
    var label: String?
    let placeholder: String
    @Binding var text: String
    var helper: String?
    var error: String?
    var mono = false
    var multiline = false
    var rows = 4
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var multilineField = 0

    var body: some View {
        field.modifier(PLRisesAboveKeyboard(focused: focused))
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            if let label { plLocalized(label).plText(.footnote, color: PLColor.textSecondary) }
            Group {
                if multiline {
                    // The system's field keeps the height it measured at a larger text size until it is made anew or the keyboard
                    // leaves it, so a new text size gets a new field at the height its text needs. A field in use is left alone: made
                    // anew under the keyboard it loses the keyboard in a sheet, and asking for it back moves the caret to the end.
                    TextField(plLocalizedString(placeholder), text: $text, axis: .vertical).lineLimit(rows...(rows + 8)).id(multilineField)
                        .onChange(of: typeSize) { if !focused { multilineField += 1 } }
                } else {
                    // The field itself fills the box's height, so the whole 44 pt box is the field's own target (the
                    // accessibility audit measures the field, not the box around it).
                    TextField(plLocalizedString(placeholder), text: $text).frame(minHeight: PLLayout.hitMin)
                }
            }
            .font(mono ? PLText.mono.font : PLText.body.font)
            .foregroundStyle(PLColor.textPrimary)
            .focused($focused)
            .modifier(PLFieldBox(focused: focused, error: error != nil, multiline: multiline) { focused = true })
            if let message = error ?? helper {
                plLocalized(message).plText(.caption, color: error != nil ? PLColor.danger : PLColor.textSecondary)
            }
        }
    }
}

/// Once the keyboard is up, and again each time a field in use grows, scrolls it the least it takes to clear the keyboard. The system raises a field only as far
/// as it chooses: on an iPad on its side it left a multi-line field under the keyboard however much was typed (PREB-47), and on an upright iPad it left the song
/// editor's tag field half under the keys with the Add button beside it, so a tap on Add landed on the keys. It moves to a mark just past the field's end, not to the
/// whole field, so one too tall for the room above the keyboard shows its last lines, where typing goes.
private struct PLRisesAboveKeyboard: ViewModifier {
    let focused: Bool
    @State private var end = UUID()

    func body(content: Content) -> some View {
        ScrollViewReader { page in
            content
                .background(alignment: .bottom) { Color.clear.frame(height: 1).id(end).offset(y: PLSpace.s4) }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in rise(page) }
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { _ in rise(page) }
        }
    }

    private func rise(_ page: ScrollViewProxy) {
        if focused { withAnimation(PLMotion.easeOutFast) { page.scrollTo(end) } }
    }
}

/// The box around a text field: its padding, card, border and focus ring.
struct PLFieldBox: ViewModifier {
    let focused: Bool
    var error = false
    var multiline = false
    let focus: () -> Void

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14).padding(.vertical, multiline ? 12 : 0)
            .frame(minHeight: PLLayout.hitMin, alignment: .topLeading)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(error ? PLColor.danger : focused ? PLColor.accent : PLColor.borderSubtle, lineWidth: error || focused ? 1.5 : 1)
            }
            // A tap anywhere in the box, padding included, focuses the field, as it does in a native text field.
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .onTapGesture(perform: focus)
            .shadow(color: focused && !error ? PLColor.focusRing : .clear, radius: 0, x: 0, y: 0)
            .animation(PLMotion.easeOutFast, value: focused)
    }
}

// MARK: Search field

struct PLSearchField: View {
    @Binding var text: String
    var placeholder = "Search"
    var focus: FocusState<Bool>.Binding?

    var body: some View {
        HStack(spacing: PLSpace.s3) {
            PLIcon(name: "search", size: 17, color: PLColor.textSecondary)
            field
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    PLIcon(name: "circle-x", size: 17, color: PLColor.textSecondary).frame(width: PLLayout.hitMin, height: PLLayout.hitMin).contentShape(
                        Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Clear")
            }
        }
        .padding(.leading, 10)
        .frame(minHeight: 36)
        .background(PLColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder private var field: some View {
        let field = TextField(plLocalizedString(placeholder), text: $text).font(PLText.body.font).foregroundStyle(PLColor.textPrimary)
        if let focus { field.focused(focus) } else { field }
    }
}

// MARK: Stepper

struct PLStepper: View {
    @Binding var value: Int
    var unit: String?
    var caption: String?
    var range: ClosedRange<Int> = 0...999
    var size: CGFloat = 40
    /// Shows "+2" for a value above zero (the player's semitones).
    var signed = false

    var body: some View {
        HStack(spacing: 10) {
            round("minus", "Decrease", disabled: value <= range.lowerBound) { value -= 1 }
            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(signed && value > 0 ? "+\(value)" : "\(value)").font(PLFont.sans(600, 22, relativeTo: .title2)).monospacedDigit().foregroundStyle(
                        PLColor.textPrimary)
                    if let unit { plLocalized(unit).font(PLFont.sans(500, 12, relativeTo: .caption)).foregroundStyle(PLColor.textSecondary) }
                }
                if let caption { plLocalized(caption).plText(.caption2, color: PLColor.textSecondary) }
            }
            .frame(minWidth: 56)
            .accessibilityElement(children: .combine)
            round("plus", "Increase", disabled: value >= range.upperBound) { value += 1 }
        }
    }

    private func round(_ icon: String, _ label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PLIcon(name: icon, size: size * 0.45, color: PLColor.textPrimary)
                .frame(width: size, height: size)
                .background(PLColor.surfaceSunken, in: Circle())
                .frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                .contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(scale: 0.94))
        .disabled(disabled).opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(plLocalizedString(label))
    }
}
