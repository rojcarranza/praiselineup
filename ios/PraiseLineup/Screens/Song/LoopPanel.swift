import SwiftUI

/// Loop <section>, offered over the dock after a tap on a section's tag while the click plays (PLS-751, design `components/PracticeLoop`).
struct LoopOffer: View {
    let name: String
    let action: () -> Void

    var body: some View {
        PLButton(title: String(localized: "Loop \(name)"), variant: .filled, size: .md, icon: "repeat-2", action: action)
            .accessibilityIdentifier("loop-offer")
    }
}

/// The section looping and the tempo ladder, floating over the chart on the dock's side as the click's bar does (PLS-751).
struct LoopPanel: View {
    let name: String
    let passes: Int
    /// The tempo the click plays now.
    let bpm: Int
    /// The song's tempo here: the ladder's target.
    let target: Int
    let ladder: PracticeLoop.Ladder?
    var onClose: () -> Void
    var onLadder: (Bool) -> Void
    var onAgain: () -> Void
    var onSettings: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            head
            if let ladder {
                HStack(alignment: .firstTextBaseline, spacing: PLSpace.s3) {
                    Text(verbatim: "\(ladder.bpm)").font(PLFont.sans(700, 34, relativeTo: .largeTitle)).monospacedDigit()
                    Text(ladder.reached ? String(localized: "BPM") : String(localized: "BPM → \(ladder.target)")).plText(.subhead, color: PLColor.textSecondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    ladder.reached ? String(localized: "\(ladder.bpm) BPM") : String(localized: "\(ladder.bpm) BPM, climbing to \(ladder.target)")
                )
                .accessibilityIdentifier("loop-tempo")
                progress(ladder)
                if ladder.reached {
                    Text("You reached \(ladder.target) BPM.").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.success)
                        .accessibilityIdentifier("loop-reached")
                } else {
                    PLButton(
                        title: ladder.holding ? String(localized: "\(ladder.bpm) once more") : String(localized: "Again"),
                        variant: ladder.holding ? .tinted : .secondary, size: .lg, icon: "rotate-ccw", full: true, action: onAgain
                    )
                    .accessibilityLabel(
                        ladder.holding
                            ? String(localized: "Again, on: \(ladder.bpm) plays once more") : String(localized: "Again: play \(ladder.bpm) once more")
                    )
                    .accessibilityIdentifier("loop-again")
                }
            }
            ladderRow
            if ladder != nil {
                PLButton(title: "Ladder settings", variant: .plain, size: .md, action: onSettings)
                    .accessibilityIdentifier("loop-ladder-settings")
            }
        }
        .padding(PLSpace.s5)
        .plGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("loop-panel")
    }

    private var title: String { ladder == nil ? String(localized: "Looping") : String(localized: "Pass \(passes + 1)") }
    private var detail: String {
        if let ladder { return ladder.reached ? String(localized: "At the song's tempo") : String(localized: "Climbing to \(ladder.target) BPM") }
        return String(localized: "Pass \(passes + 1) · \(bpm) BPM")
    }

    @ViewBuilder private var head: some View {
        let words = VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.textPrimary)
            Text(verbatim: detail).plText(.footnote, color: PLColor.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Looping \(name), pass \(passes + 1), \(bpm) BPM"))
        .accessibilityIdentifier("loop-head")
        let close = PLIconButton(icon: "x", variant: .secondary, size: 44, label: "Stop the loop", action: onClose).accessibilityIdentifier("loop-close")
        if typeSize.isAccessibilitySize {
            HStack {
                SongOrderTag(name: name).accessibilityHidden(true)
                Spacer()
                close
            }
            words
        } else {
            HStack(spacing: PLSpace.s3) {
                SongOrderTag(name: name).accessibilityHidden(true)
                words.frame(maxWidth: .infinity, alignment: .leading)
                close
            }
        }
    }

    private func progress(_ ladder: PracticeLoop.Ladder) -> some View {
        let span = max(ladder.target - ladder.start, 1)
        let share = ladder.reached ? 1 : min(max(Double(ladder.bpm - ladder.start) / Double(span), 0), 1)
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(PLColor.surfaceSunken)
                Capsule().fill(PLColor.accent).frame(width: max(geo.size.width * share, 6))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    private var ladderRow: some View {
        HStack(spacing: PLSpace.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tempo ladder").plText(.body, color: PLColor.textPrimary)
                if !typeSize.isAccessibilitySize {
                    Text(
                        verbatim: ladder.map { String(localized: "From \($0.start) · +\($0.step) each pass") }
                            ?? String(localized: "Start slower, climb to \(target)")
                    )
                    .plText(.footnote, color: PLColor.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PLSwitch(isOn: Binding(get: { ladder != nil }, set: onLadder), label: "Tempo ladder").accessibilityIdentifier("loop-ladder")
        }
    }
}

/// Where the tempo ladder starts and how much each pass adds (PLS-751).
struct LadderSheet: View {
    let ladder: PracticeLoop.Ladder
    var onStart: (Int) -> Void
    var onStep: (Int) -> Void
    var onClose: () -> Void

    var body: some View {
        PLSheetContent(title: "Tempo ladder", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                VStack(spacing: 0) {
                    row(String(localized: "Start"), String(localized: "Climbs to \(ladder.target)")) {
                        PLStepper(
                            value: Binding(get: { ladder.start }, set: onStart), unit: "BPM", range: min(PracticeLoop.slowest, ladder.target)...ladder.target
                        )
                        .accessibilityIdentifier("ladder-start")
                    }
                    Divider()
                    row(String(localized: "Each pass"), nil) {
                        PLStepper(value: Binding(get: { ladder.step }, set: onStep), range: PracticeLoop.steps, signed: true)
                            .accessibilityIdentifier("ladder-step")
                    }
                }
                .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
                Text(
                    "A new start plays from the next beat. Each pass you play through adds the step, up to the song's tempo, and is saved as your practice tempo."
                )
                .plText(.footnote, color: PLColor.textSecondary)
            }
        }
    }

    private func row<V: View>(_ title: String, _ detail: String?, @ViewBuilder control: () -> V) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PLSpace.s4) {
                words(title, detail).frame(maxWidth: .infinity, alignment: .leading)
                control()
            }
            VStack(alignment: .leading, spacing: PLSpace.s3) {
                words(title, detail)
                control()
            }
        }
        .padding(.horizontal, PLSpace.s5).padding(.vertical, PLSpace.s3)
    }

    private func words(_ title: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).plText(.body, color: PLColor.textPrimary)
            if let detail { Text(verbatim: detail).plText(.footnote, color: PLColor.textSecondary) }
        }
    }
}
