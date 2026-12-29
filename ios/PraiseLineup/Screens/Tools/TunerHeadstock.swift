import Domain
import PracticeAudio
import SwiftUI

/// The headstock of the tuning being tuned, drawn for how its pegs sit (`HeadstockLayout`): a guitar's three and three, six in a line, a bass's four or five in a
/// line, a ukulele's two and two. Each string's button sits beside its peg; tapping one picks that string. Drawn here, not taken from another app.
struct TunerHeadstock: View {
    let tuning: Tuning
    let layout: HeadstockLayout
    let round: TuningRound
    let reduceMotion: Bool
    let pick: (Int) -> Void

    private var twoSided: Bool { layout == .threePlusThree || layout == .ukulele }
    /// The peg rows' heights from the top. A row is 45 points apart or more, so its 44-point button never touches the next.
    private var ys: [CGFloat] {
        switch layout {
        case .threePlusThree: [52, 104, 156]
        case .ukulele: [62, 114]
        default: (0..<layout.rows).map { 22 + 45 * CGFloat($0) }
        }
    }
    private var nutY: CGFloat { (ys.last ?? 0) + (twoSided ? 52 : 24) }
    private var height: CGFloat { nutY + (twoSided ? 16 : 4) }
    private func postX(_ string: Int) -> CGFloat { twoSided ? (layout.peg(ofString: string).left ? 114 : 186) : 140 }
    private func postY(_ string: Int) -> CGFloat { ys[layout.peg(ofString: string).row] }
    /// Where each string meets the nut: in the order of the strings, so no two cross on their way down.
    private func nutX(_ string: Int) -> CGFloat {
        let count = tuning.stringCount
        let step: CGFloat = twoSided ? (count == 6 ? 7 : 11) : 8
        return 150 + (CGFloat(string) - CGFloat(count - 1) / 2) * step
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in draw(ctx) }
                .accessibilityHidden(true)
            ForEach(0..<tuning.stringCount, id: \.self) { i in
                let peg = layout.peg(ofString: i)
                TunerStringButton(
                    tuning: tuning, index: i, lit: round.current == i, picked: round.modeString == i, tuned: round.done.contains(i),
                    called: round.called == i, reduceMotion: reduceMotion
                ) {
                    pick(i)
                }
                .offset(x: peg.left ? 0 : 256, y: postY(i) - 22)
            }
        }
        .frame(width: 300, height: height)
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tuner-headstock")
    }

    private func isLit(_ string: Int) -> Bool { round.current == string || round.done.contains(string) }

    private func draw(_ ctx: GraphicsContext) {
        let line = PLColor.borderStrong
        let dim = PLColor.textTertiary
        var body = Path()
        if twoSided {
            body.move(to: CGPoint(x: 92, y: 16))
            body.addQuadCurve(to: CGPoint(x: 208, y: 16), control: CGPoint(x: 150, y: -4))
            body.addLine(to: CGPoint(x: 222, y: 36))
            body.addQuadCurve(to: CGPoint(x: 196, y: nutY + 2), control: CGPoint(x: 228, y: 120))
            body.addLine(to: CGPoint(x: 104, y: nutY + 2))
            body.addQuadCurve(to: CGPoint(x: 78, y: 36), control: CGPoint(x: 72, y: 120))
            body.closeSubpath()
        } else {
            body.move(to: CGPoint(x: 112, y: 10))
            body.addQuadCurve(to: CGPoint(x: 188, y: 14), control: CGPoint(x: 150, y: -8))
            body.addQuadCurve(to: CGPoint(x: 178, y: 50), control: CGPoint(x: 196, y: 28))
            body.addLine(to: CGPoint(x: 176, y: nutY + 2))
            body.addLine(to: CGPoint(x: 124, y: nutY + 2))
            body.addLine(to: CGPoint(x: 116, y: 44))
            body.addQuadCurve(to: CGPoint(x: 112, y: 10), control: CGPoint(x: 108, y: 24))
            body.closeSubpath()
        }
        ctx.fill(body, with: .color(PLColor.surfaceSunken))
        ctx.stroke(body, with: .color(line), lineWidth: 1.5)
        ctx.fill(Path(roundedRect: CGRect(x: twoSided ? 102 : 122, y: nutY - 2, width: twoSided ? 96 : 56, height: 6), cornerRadius: 2), with: .color(line))
        for i in 0..<tuning.stringCount {
            let peg = layout.peg(ofString: i)
            let y = postY(i)
            let px = postX(i)
            let left = peg.left
            // The shaft runs from the post out to the tuning key; the key's knob sits under its string's button.
            let shaft = twoSided ? CGRect(x: left ? 58 : 198, y: y - 3, width: 44, height: 6) : CGRect(x: 66, y: y - 3, width: px - 66, height: 6)
            ctx.fill(Path(roundedRect: shaft, cornerRadius: 3), with: .color(line))
            ctx.fill(Path(ellipseIn: CGRect(x: left ? 47 : 227, y: y - 9, width: 26, height: 18)), with: .color(isLit(i) ? PLColor.accent : dim))
            let post = Path(ellipseIn: CGRect(x: px - 7, y: y - 7, width: 14, height: 14))
            ctx.fill(post, with: .color(PLColor.surfaceCard))
            ctx.stroke(post, with: .color(line), lineWidth: 1.5)
        }
        let count = CGFloat(max(1, tuning.stringCount - 1))
        for i in 0..<tuning.stringCount {
            let color = isLit(i) ? PLColor.accent : dim
            let width = 2.8 - 1.8 * CGFloat(i) / count + (round.current == i ? 1 : 0)
            var s = Path()
            s.move(to: CGPoint(x: postX(i), y: postY(i)))
            s.addLine(to: CGPoint(x: nutX(i), y: nutY))
            s.addLine(to: CGPoint(x: nutX(i), y: height))
            ctx.stroke(s, with: .color(color), lineWidth: width)
        }
    }
}

enum TunerStrumColor {
    static let off = Color(red: 0.89, green: 0.68, blue: 0.25)
}

/// One string: filled while it is tuned, picked or called, soft with a small check once it is in tune, and with a ring round it while it is the next.
struct TunerStringButton: View {
    let tuning: Tuning
    let index: Int
    let lit: Bool
    let picked: Bool
    let tuned: Bool
    let called: Bool
    let reduceMotion: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            PLFont.sansText(tuning.noteName(ofString: index), 700, 16, relativeTo: .subheadline, typeSize: typeSize)
                .foregroundStyle(lit ? PLColor.textOnAccent : tuned ? PLColor.accentSoftText : PLColor.textPrimary)
                .frame(width: 44, height: 44)
                .background(lit ? PLColor.accentFill : tuned ? PLColor.accentSoft : PLColor.surfaceSunken, in: Circle())
                .overlay { Circle().strokeBorder(lit ? PLColor.accent : tuned ? .clear : PLColor.borderStrong, lineWidth: lit ? 1.5 : 1) }
                .overlay(alignment: .topTrailing) {
                    if tuned {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(PLColor.textOnAccent)
                            .frame(width: 20, height: 20).background(PLColor.accentFill, in: Circle())
                            .overlay(Circle().strokeBorder(PLColor.accent, lineWidth: 1.5))
                            .background(Circle().fill(PLColor.surfaceCard).padding(-2)).offset(x: 5, y: -5)
                    }
                }
                .overlay { if called { CallRing(isStill: reduceMotion).padding(-5) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityValue(picked ? "Locked" : "")
        .accessibilityHint("Tunes this string, then goes on to the next")
        .accessibilityIdentifier("tuner-string-\(index)")
    }

    private var spoken: String {
        let peg = tuning.pegName(ofString: index)
        if called { return String(localized: "\(peg) string, next") }
        return tuned ? String(localized: "\(peg) string, in tune") : String(localized: "\(peg) string")
    }
}

/// The ring round the next string: it swells every 1.1 seconds, and is steady with Reduce Motion. Drawn from the clock, because a repeating
/// animation never lets a UI test find the app idle.
private struct CallRing: View {
    let isStill: Bool
    private static let seconds = 1.1

    var body: some View {
        if isStill {
            Circle().strokeBorder(PLColor.accent, lineWidth: 3)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                let share = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.seconds) / Self.seconds
                let swell = (1 - cos(2 * .pi * share)) / 2
                Circle().strokeBorder(PLColor.accent, lineWidth: 3).scaleEffect(1 + 0.09 * swell).opacity(0.35 + 0.65 * swell)
            }
        }
    }
}
