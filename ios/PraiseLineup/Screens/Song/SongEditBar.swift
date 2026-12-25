import ChordKit
import Domain
import SwiftUI

/// The bar under the chart while editing: Undo, Redo and Revert, what stands unsaved, and Save on an `EditRowFit`, which keeps each of
/// their words whole; editing for everyone, Versions and Edit as text above them. At the accessibility text sizes those
/// sit under the help text (`SongTeamTools`) and what stands unsaved has a line of its own above the row.
struct SongEditBar: View {
    let song: Song
    let edit: ChartEditSession
    let click: SongClick
    @Environment(\.dynamicTypeSize) private var typeSize

    private var model: SongPageModel { click.model }

    var body: some View {
        let large = typeSize.isAccessibilitySize
        VStack(spacing: 8) {
            if edit.scope == .all, !large {
                HStack(spacing: 8) {
                    SongVersionsAndTextButtons(model: model)
                    Spacer()
                }
                SongTempoNote(song: song, edit: edit, context: click.context)
            }
            VStack(alignment: .trailing, spacing: 2) {
                // At these sizes the tools and Save fill an iPhone's row, and beside them the status got smaller than at the default text
                // size, or Save was cut ("Sa…").
                if large { statusView.padding(.horizontal, 12) }
                EditRowFit(spacing: large ? 6 : 2, status: !large) {
                    EditTool(icon: "undo-2", label: "Undo", enabled: edit.canUndo) { model.withEdit { $0.undo() } }
                    EditTool(icon: "redo-2", label: "Redo", enabled: edit.canRedo) { model.withEdit { $0.redo() } }
                    EditTool(icon: "rotate-ccw", label: "Revert", enabled: edit.hasChanges) { model.withEdit { $0.revert() } }
                    if !large { statusView }
                    PLButton(title: "Save") { model.save(in: click.store) }.disabled(!edit.hasChanges).wholeInEditRow(large).padding(.leading, 6)
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 5)
            .plGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    /// What stands unsaved, or Cancel move in its place while a chord moves: on one line, smaller by as much as the row always let it get,
    /// and on two only when that does not hold it. A text that may take two lines takes the second before it gets any smaller, and at the
    /// default size the status was already a little smaller to stay on one.
    private var statusView: some View {
        let smallest: CGFloat = 0.7
        return ViewThatFits(in: .horizontal) {
            NarrowestWidth(scale: smallest) { statusText(lines: 1, smallest: smallest) }
            statusText(lines: 2, smallest: smallest)
        }
    }

    @ViewBuilder private func statusText(lines: Int, smallest: CGFloat) -> some View {
        if edit.moving != nil {
            PLButton(title: "Cancel move", variant: .plain) { model.withEdit { $0.send(.cancelMove) } }
                .lineLimit(lines).minimumScaleFactor(smallest).multilineTextAlignment(.center)
        } else {
            Text(status).plText(.footnote, color: PLColor.textSecondary)
                .lineLimit(lines).minimumScaleFactor(smallest).multilineTextAlignment(.trailing).accessibilityIdentifier("edit-status")
        }
    }

    private var status: String {
        if edit.hasChanges {
            return edit.songChanged ? String(localized: "\(edit.changeCount) changes for everyone") : String(localized: "\(edit.changeCount) changes")
        }
        return model.savedNote ?? String(localized: "No changes")
    }

    /// The line under the chart's header that says what a tap does in Edit chart.
    static func hint(_ edit: ChartEditSession) -> String {
        if edit.moving != nil { return String(localized: "Tap the word to move the chord to.") }
        switch edit.scope {
        case .me: return String(localized: "Tap a word to add a chord, or a chord to hide it, strike it or play another one. Only your chart changes.")
        case .all: return String(localized: "Tap a chord to change, move or remove it. Tap a word to add a chord or fix it. Everyone sees it.")
        }
    }
}

/// For everyone's buttons at the accessibility text sizes, under the help text, where they scroll with the chart. The bar floats over the
/// chart, and at these sizes any row of it covers the help text and squeezes a title mid-word ("Versi / ons"), so they sit here instead.
/// Each keeps its title on one line, smaller only where a button is wider than the page.
struct SongTeamTools: View {
    let song: Song
    let edit: ChartEditSession
    let model: SongPageModel
    let context: SongContext

    var body: some View {
        PLFlowLayout(spacing: 8, lineSpacing: 8) { SongVersionsAndTextButtons(model: model, size: .sm) }
            .lineLimit(1).minimumScaleFactor(0.5)
        SongTempoNote(song: song, edit: edit, context: context)
    }
}

struct SongVersionsAndTextButtons: View {
    let model: SongPageModel
    var size: PLButtonSize = .md

    var body: some View {
        PLButton(title: "Versions", variant: .secondary, size: size, icon: "history") { model.withEdit { $0.send(.openVersions) } }
        PLButton(title: "Edit as text", variant: .secondary, size: size, icon: "type") { model.leave(.text) }
    }
}

/// Under the buttons, for a person who may change the chart: why the chord light is off when the chart's tempo is too far from the recording's,
/// with both tempos. It stands for as long as the chart's tempo is wrong.
struct SongTempoNote: View {
    let song: Song
    let edit: ChartEditSession
    let context: SongContext

    /// Whether Edit chart says the chart's tempo is far from the recording's: the person may change the team's
    /// chart, who is the one to fix the tempo. The song is not timed then, and its light stays off.
    private var far: (chart: Int, recording: Int)? {
        guard edit.allows(.seeTempo), case .notTimed(.farTempo(let chart, let recording))? = context.timingOutcome(song) else { return nil }
        return (chart, recording)
    }

    var body: some View {
        if let far {
            Text(verbatim: ChordTimingMachine.farTempoMessage(chart: far.chart, recording: far.recording)).plText(.footnote, color: PLColor.textSecondary)
                .accessibilityIdentifier("far-tempo-message")
                .padding(.horizontal, 12).padding(.vertical, 6).plGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// One of the edit bar's tools: an icon over a small label, dimmed while there is nothing for it to do.
private struct EditTool: View {
    let icon: String
    let label: String
    var enabled = true
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                PLIcon(name: icon, size: 18, color: PLColor.textPrimary)
                plLocalized(label).font(PLFont.sans(600, 10, relativeTo: .caption)).foregroundStyle(PLColor.textPrimary).lineLimit(1)
                    .minimumScaleFactor(typeSize.isAccessibilitySize ? EditRowFit.smallest : 0.6)
            }
            .frame(minWidth: 50, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(plLocalizedString(label))
    }
}

extension View {
    /// Save in the bar's row: below the accessibility sizes at its own size, as the row always had it; at them `EditRowFit` may give it less
    /// room, and its title then gets smaller on its one line instead of being cut.
    @ViewBuilder fileprivate func wholeInEditRow(_ large: Bool) -> some View {
        if large { lineLimit(1).minimumScaleFactor(EditRowFit.smallest) } else { fixedSize() }
    }
}

/// Edit chart's bottom row (issue #845): Undo, Redo and Revert at its start, Save at its end and, below the accessibility text sizes, what
/// stands unsaved (or Cancel move in its place) beside Save. An HStack cut these words: at the accessibility sizes the tools and Save are
/// wider than an iPhone ("Rev…"); below them its Spacer took half the status's room ("1 change for every…" at XXXL), and Cancel move held
/// at its own width pushed the row past the screen and widened the page. Here the tools and Save keep their own widths while those fit;
/// otherwise their titles get smaller by one factor, each whole on its one line, while each part keeps what it has with no title. The
/// status takes the rest and decides itself whether it needs a second line.
struct EditRowFit: Layout {
    /// How small a title of the row may get.
    static let smallest: CGFloat = 0.3
    /// The HStack's 2 points below the accessibility sizes. At them a tool's label can fill its width, and 6 keep "Undo" and "Redo" apart.
    var spacing: CGFloat
    /// Whether the part before Save is the status.
    var status: Bool
    /// The least room between Revert and what follows it: the HStack had its spacing on each side of a Spacer of 4 there.
    var gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(width: proposal.width, subviews: subviews)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat?, subviews: Subviews) -> [CGRect] {
        guard let save = subviews.indices.last else { return [] }
        let statusPart = status && save > 0 ? save - 1 : nil
        let fixed = subviews.indices.filter { $0 != statusPart }
        let tools = fixed.dropLast()
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        // Offered no width, a tool measures its touch target's width and Save its padding: what each keeps however small its title gets.
        let kept = subviews.indices.map { min(subviews[$0].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width, ideal[$0]) }
        let gaps = spacing * CGFloat(max(tools.count - 1, 0)) + gap + (statusPart == nil ? 0 : spacing)
        let total = width ?? ideal.reduce(0, +) + gaps
        let room = max(total - gaps, 0)
        // A part's title takes no more than the rest of its width, so a part given what it keeps and `factor` of that rest holds its title
        // at `factor` of its size or more.
        let keeps = fixed.map { kept[$0] }.reduce(0, +)
        let titles = fixed.map { ideal[$0] - kept[$0] }.reduce(0, +)
        let factor = titles > 0 ? min(1, max(0, (room - keeps) / titles)) : 1
        var widths = ideal
        for i in fixed { widths[i] = kept[i] + (ideal[i] - kept[i]) * factor }
        var sizes = subviews.indices.map { i in i == statusPart ? .zero : subviews[i].sizeThatFits(ProposedViewSize(width: widths[i], height: nil)) }
        if let part = statusPart {
            let rest = max(room - fixed.map { widths[$0] }.reduce(0, +), 0)
            sizes[part] = subviews[part].sizeThatFits(ProposedViewSize(width: rest, height: nil))
            widths[part] = min(sizes[part].width, rest)
        }
        let height = sizes.map(\.height).max() ?? 0
        var frames = subviews.indices.map { CGRect(x: 0, y: (height - sizes[$0].height) / 2, width: widths[$0], height: sizes[$0].height) }
        var x: CGFloat = 0
        for i in tools {
            frames[i].origin.x = x
            x += widths[i] + spacing
        }
        let afterTools = x - spacing + gap
        frames[save].origin.x = max(total - widths[save], afterTools)
        if let part = statusPart { frames[part].origin.x = max(frames[save].minX - spacing - widths[part], afterTools) }
        return frames
    }
}

/// Its one part, with `scale` of that part's own width as its ideal width: what a one-line title takes at its smallest, so a `ViewThatFits`
/// keeps it while that fits.
private struct NarrowestWidth: Layout {
    var scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let part = subviews.first else { return .zero }
        let size = part.sizeThatFits(proposal)
        return proposal.width == nil ? CGSize(width: size.width * scale, height: size.height) : size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
