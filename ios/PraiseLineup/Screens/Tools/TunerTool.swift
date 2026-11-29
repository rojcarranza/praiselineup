import SwiftUI

private enum TunerColor {
    static let off = Color(red: 0.89, green: 0.68, blue: 0.25)
}

/// The tuner (plan PLS-104): the string being tuned as a big note, a meter from 50 cents flat to 50 cents sharp with a
/// green in-tune zone and a marker, the cents as a large whole number in a fixed place, the word that says which way to turn the peg, and the six
/// strings on a headstock beside their pegs. Tapping a string locks the tuner to it; Auto listens for any string.
struct TunerTool: View {
    let tuner: Tuner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    /// A held reading fades only the note letter, the needle and the trail; the number and the words stay at full strength so they stay readable.
    private static let heldOpacity = 0.55

    var body: some View {
        let demo = Tuner.demo
        let target = tuner.target ?? demo?.target
        let inTune = demo?.isInTune ?? tuner.isInTune
        let held = demo?.isHeld ?? tuner.isHeld
        let display = demo?.display ?? tuner.display
        let shown = display.cents ?? target.map { Int($0.cents.rounded()) }
        // The words under the number come from the number shown, so both change together, at most six times a second.
        let flat = shown.map { $0 == 0 ? target?.isFlat ?? false : $0 < 0 } ?? false
        let centsWords = shown.map { StringReading.centsText(abs($0), flat: flat) }
        let live = target != nil
        VStack(spacing: PLSpace.s5) {
            PLCard(padding: PLSpace.s5) {
                VStack(spacing: 10) {
                    HStack {
                        Text("Standard tuning").plText(.footnote, color: PLColor.textSecondary)
                        Spacer()
                        autoButton
                    }
                    lastReadingTag(held: held)
                    Group {
                        note(target, inTune: inTune).opacity(held ? Self.heldOpacity : 1)
                        TunerMeter(cents: target?.cents, inTune: inTune, held: held, reduceMotion: reduceMotion)
                            .padding(.horizontal, PLSpace.s2)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Flat to sharp meter")
                            .accessibilityValue(centsWords ?? String(localized: "No reading"))
                        centsNumber(target == nil ? nil : shown, inTune: inTune)
                        status(target, inTune: inTune, held: held, flat: flat, centsWords: centsWords, demo: demo != nil)
                        PitchTrail(samples: display.trail, inTune: inTune)
                            .opacity(held ? Self.heldOpacity : 1)
                            .accessibilityHidden(true)
                    }
                    Headstock(tuner: tuner, activeString: target?.string ?? tuner.lockedString, live: live, inTune: inTune)
                }
                .frame(maxWidth: .infinity)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: tuner.inTuneCount)
            if tuner.status == .denied {
                PLBanner(tone: .danger, title: "Microphone is off", message: "Allow the microphone for PraiseLineup in Settings to tune.") {
                    PLButton(title: "Open Settings", variant: .secondary, size: .sm) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } else if tuner.status == .unavailable {
                PLBanner(tone: .info, title: "No microphone", message: "This device has no input to listen with.")
            } else {
                Text("Play one string at a time. Turn its peg until the marker rests in the green.").plText(.footnote, color: PLColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PLSpace.s3)
            }
        }
    }

    private var autoButton: some View {
        let isAuto = tuner.lockedString == nil
        return Button { tuner.useAuto() } label: {
            Text("Auto").font(PLFont.sans(600, 13, relativeTo: .footnote))
                .foregroundStyle(isAuto ? PLColor.textOnAccent : PLColor.textSecondary)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background { Capsule().fill(isAuto ? PLColor.accentFill : Color.clear).frame(height: 30) }
                .overlay { Capsule().stroke(PLColor.borderStrong, lineWidth: isAuto ? 0 : 1).frame(height: 30) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Auto")
        .accessibilityValue(isAuto ? "On" : "Off")
        .accessibilityHint("Listens for any string")
        .accessibilityIdentifier("tuner-auto")
    }

    /// The tag keeps its place whether or not it shows, so the card does not move when a string goes quiet; VoiceOver hears it as the start of the status line instead.
    private func lastReadingTag(held: Bool) -> some View {
        Text("Last reading").font(PLFont.sans(600, 12, relativeTo: .caption)).textCase(.uppercase).tracking(0.6)
            .foregroundStyle(PLColor.textSecondary)
            .padding(.horizontal, 10).frame(minHeight: 24)
            .background(PLColor.surfaceSunken, in: Capsule())
            .opacity(held ? 1 : 0)
            .accessibilityHidden(true)
            .accessibilityIdentifier("tuner-last-reading")
    }

    /// The cents in whole numbers (the words under it say flat or sharp), large and in one fixed place. `TunerDisplay` changes it at most six times a second; it never fades or slides
    /// between values, whatever Reduce Motion says. VoiceOver reads the status line instead.
    private func centsNumber(_ cents: Int?, inTune: Bool) -> some View {
        VStack(spacing: 0) {
            Text(cents.map(TunerDisplay.text) ?? "–")
                .font(PLFont.sans(700, 64, relativeTo: .largeTitle)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(inTune ? PLColor.accent : (cents == nil ? PLColor.textTertiary : PLColor.textPrimary))
        }
        .frame(maxWidth: .infinity).frame(minHeight: 76)
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
        .accessibilityHidden(true)
        .accessibilityIdentifier("tuner-cents")
    }

    private func note(_ target: StringReading?, inTune: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(target?.name ?? "–").font(PLFont.sans(700, 72, relativeTo: .largeTitle))
            if let target { Text("\(target.octave)").font(PLFont.sans(600, 20, relativeTo: .title3)).foregroundStyle(PLColor.textSecondary) }
        }
        .foregroundStyle(inTune ? PLColor.accent : (target == nil ? PLColor.textTertiary : PLColor.textPrimary))
        .frame(height: 80).contentTransition(.identity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(target.map { "\($0.name)\($0.octave)" } ?? String(localized: "No note"))
        .accessibilityIdentifier("tuner-note")
    }

    private func status(_ target: StringReading?, inTune: Bool, held: Bool, flat: Bool, centsWords: String?, demo: Bool) -> some View {
        let word: String, sub: String
        if let target {
            word = inTune ? String(localized: "In tune") : StringReading.instruction(flat: flat)
            sub = inTune ? (tuner.tuned.count == 6 ? String(localized: "All six strings in tune") : String(localized: "Play the next string")) : centsWords ?? target.centsText
        } else {
            word = tuner.status == .listening ? String(localized: "Play a string") : String(localized: "Not listening")
            sub = tuner.status == .listening ? (tuner.lockedString.map { String(localized: "Tuning the \(StringReading.pegName($0)) string") } ?? String(localized: "Listening")) : " "
        }
        let spoken: String = {
            guard let target else { return word }
            let line = demo ? String(localized: "\(StringReading.pegName(target.string)) string, \(word.lowercased()), \(centsWords ?? target.centsText)") : (tuner.spoken.isEmpty ? word : tuner.spoken)
            return held ? String(localized: "Last reading: \(line)") : line
        }()
        let color: Color = inTune ? PLColor.accent : (target == nil ? PLColor.textSecondary : PLColor.palette("dawn-600"))
        return VStack(spacing: 2) {
            Text(word).font(PLFont.sans(700, 22, relativeTo: .title3)).foregroundStyle(color)
            Text(sub).plText(.subhead, color: PLColor.textSecondary)
        }
        .frame(minHeight: 50).frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("tuner-status")
    }
}

/// The meter: -50 to +50 cents left to right, the green zone at the center, the marker where the string is. Past 50 the
/// marker stops at the edge. Chevrons point to the center while off.
private struct TunerMeter: View {
    let cents: Double?
    let inTune: Bool
    let held: Bool
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: 2) {
            track.opacity(held ? 0.55 : 1)
            HStack {
                Text("Flat"); Spacer(); Text("Sharp")
            }
            .font(PLFont.sans(600, 12, relativeTo: .caption)).foregroundStyle(PLColor.textSecondary)
            .padding(.horizontal, 30)
        }
    }

    private var track: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let half = w / 2 - 30
            let x = { (c: Double) in w / 2 + CGFloat(max(-50, min(50, c)) / 50) * half }
            let window = InTuneHold().window
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 9).fill(PLColor.accentSoft)
                    .frame(width: x(window) - x(-window), height: 42).offset(x: x(-window), y: 20)
                Capsule().fill(PLColor.borderStrong).frame(width: half * 2, height: 2).offset(x: w / 2 - half, y: 40)
                ForEach(Array(stride(from: -50, through: 50, by: 10)), id: \.self) { t in
                    if t != 0 {
                        let big = abs(t) % 20 != 0
                        Rectangle().fill(PLColor.borderStrong).frame(width: 1.5, height: big ? 16 : 12).offset(x: x(Double(t)) - 0.75, y: big ? 33 : 35)
                    }
                }
                Rectangle().fill(PLColor.accent).frame(width: 2.5, height: 50).offset(x: w / 2 - 1.25, y: 16)
                if let cents {
                    if !inTune && abs(cents) > window + 3 {
                        let dir: CGFloat = cents < 0 ? 1 : -1
                        let edge = cents < 0 ? x(-window) : x(window)
                        ForEach(0..<3, id: \.self) { i in
                            let cx = x(cents) + dir * (33 + CGFloat(i) * 12)
                            if (dir > 0 && cx + 6 < edge) || (dir < 0 && cx - 6 > edge) {
                                Chevron(direction: dir).stroke(TunerColor.off, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                                    .frame(width: 6, height: 12).opacity([1, 0.6, 0.35][i]).offset(x: cx - 3, y: 35)
                            }
                        }
                    }
                    ZStack {
                        Capsule().fill(inTune ? PLColor.accentFill : TunerColor.off)
                        if inTune { Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(PLColor.textOnAccent) }
                    }
                    .frame(width: inTune ? 44 : 22, height: 30).offset(x: x(cents) - (inTune ? 22 : 11), y: 26)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: cents)
                }
            }
        }
        .frame(height: 66)
    }
}

/// The last 4 seconds of measured cents as a line, flat below and sharp above the middle, the green band the in-tune window. Drawn whole at every
/// change, with nothing sliding, so Reduce Motion has nothing to stop.
private struct PitchTrail: View {
    let samples: [TunerDisplay.Sample]
    let inTune: Bool

    var body: some View {
        Canvas { ctx, size in
            let mid = size.height / 2, scale = (size.height / 2 - 4) / 50
            let window = InTuneHold().window
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: mid - window * scale, width: size.width, height: window * 2 * scale), cornerRadius: 3), with: .color(PLColor.accentSoft))
            var center = Path(); center.move(to: CGPoint(x: 0, y: mid)); center.addLine(to: CGPoint(x: size.width, y: mid))
            ctx.stroke(center, with: .color(PLColor.borderStrong), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            guard let last = samples.last else { return }
            let point = { (s: TunerDisplay.Sample) in
                CGPoint(x: size.width * (1 - CGFloat((last.at - s.at) / TunerDisplay.trailSeconds)), y: mid - CGFloat(max(-50, min(50, s.cents))) * scale)
            }
            var line = Path()
            for (i, s) in samples.enumerated() { i == 0 ? line.move(to: point(s)) : line.addLine(to: point(s)) }
            let color = inTune ? PLColor.accent : PLColor.textSecondary
            ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            let end = point(last)
            ctx.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)), with: .color(color))
        }
        .frame(height: 52)
        .padding(.horizontal, PLSpace.s2)
    }
}

private struct Chevron: Shape {
    let direction: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let a = direction > 0 ? rect.minX : rect.maxX, b = direction > 0 ? rect.maxX : rect.minX
        p.move(to: CGPoint(x: a, y: rect.minY)); p.addLine(to: CGPoint(x: b, y: rect.midY)); p.addLine(to: CGPoint(x: a, y: rect.maxY))
        return p
    }
}

/// A flat headstock: three pegs a side with the strings running down to the nut, each string's button beside its peg.
private struct Headstock: View {
    let tuner: Tuner
    let activeString: Int?
    let live: Bool
    let inTune: Bool
    private static let ys: [CGFloat] = [52, 104, 156]
    private static let nutX: [CGFloat] = [133, 140, 147, 154, 161, 168]
    private static let widths: [CGFloat] = [2.6, 2.2, 1.9, 1.5, 1.2, 1]
    /// Row beside each string's peg: left pegs D, A, low E top to bottom; right pegs G, B, high E.
    private static let row = [2: 0, 1: 1, 0: 2, 3: 0, 4: 1, 5: 2]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                let line = PLColor.borderStrong, dim = PLColor.textTertiary
                var body = Path()
                body.move(to: CGPoint(x: 92, y: 16)); body.addQuadCurve(to: CGPoint(x: 208, y: 16), control: CGPoint(x: 150, y: -4))
                body.addLine(to: CGPoint(x: 222, y: 36)); body.addQuadCurve(to: CGPoint(x: 196, y: 218), control: CGPoint(x: 228, y: 120))
                body.addLine(to: CGPoint(x: 104, y: 218)); body.addQuadCurve(to: CGPoint(x: 78, y: 36), control: CGPoint(x: 72, y: 120)); body.closeSubpath()
                ctx.fill(body, with: .color(PLColor.surfaceSunken)); ctx.stroke(body, with: .color(line), lineWidth: 1.5)
                ctx.fill(Path(roundedRect: CGRect(x: 102, y: 216, width: 96, height: 6), cornerRadius: 2), with: .color(line))
                for y in Self.ys {
                    ctx.fill(Path(roundedRect: CGRect(x: 58, y: y - 3, width: 44, height: 6), cornerRadius: 3), with: .color(line))
                    ctx.fill(Path(roundedRect: CGRect(x: 198, y: y - 3, width: 44, height: 6), cornerRadius: 3), with: .color(line))
                    ctx.fill(Path(ellipseIn: CGRect(x: 47, y: y - 9, width: 26, height: 18)), with: .color(dim))
                    ctx.fill(Path(ellipseIn: CGRect(x: 227, y: y - 9, width: 26, height: 18)), with: .color(dim))
                    for px in [CGFloat(114), 186] {
                        let post = Path(ellipseIn: CGRect(x: px - 7, y: y - 7, width: 14, height: 14))
                        ctx.fill(post, with: .color(PLColor.surfaceCard)); ctx.stroke(post, with: .color(line), lineWidth: 1.5)
                    }
                }
                for i in 0..<6 {
                    let isLit = live && activeString == i
                    let color = isLit ? (inTune ? PLColor.accent : TunerColor.off) : dim
                    let width = Self.widths[i] + (isLit ? 1 : 0)
                    let px: CGFloat = i < 3 ? 114 : 186, py = Self.ys[Self.row[i] ?? 0]
                    var s = Path()
                    s.move(to: CGPoint(x: px, y: py)); s.addLine(to: CGPoint(x: Self.nutX[i], y: 216)); s.addLine(to: CGPoint(x: Self.nutX[i], y: 236))
                    ctx.stroke(s, with: .color(color), lineWidth: width)
                }
            }
            .accessibilityHidden(true)
            ForEach(0..<6, id: \.self) { i in
                let left = i < 3
                StringButton(index: i, lit: activeString == i, locked: tuner.lockedString == i, tuned: tuner.tuned.contains(i)) { tuner.lock(to: i) }
                    .offset(x: left ? 0 : 256, y: Self.ys[Self.row[i] ?? 0] - 22)
            }
        }
        .frame(width: 300, height: 236)
        .padding(.top, 6)
    }
}

private struct StringButton: View {
    let index: Int
    let lit: Bool
    let locked: Bool
    let tuned: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(StringReading.names[index]).font(PLFont.sans(700, 16, relativeTo: .subheadline))
                .foregroundStyle(lit ? PLColor.textOnAccent : PLColor.textPrimary)
                .frame(width: 44, height: 44).background(lit ? PLColor.accentFill : PLColor.surfaceSunken, in: Circle())
                .overlay(Circle().stroke(PLColor.borderStrong, lineWidth: lit ? 0 : 1))
                .overlay(alignment: .topTrailing) {
                    if tuned {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(lit ? PLColor.accentFill : PLColor.textOnAccent)
                            .frame(width: 17, height: 17).background(lit ? PLColor.textOnAccent : PLColor.accentFill, in: Circle())
                            .overlay(Circle().stroke(PLColor.surfaceCard, lineWidth: 2)).offset(x: 4, y: -4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: tuned ? String(localized: "\(StringReading.pegName(index)) string, in tune") : String(localized: "\(StringReading.pegName(index)) string")))
        .accessibilityValue(locked ? "Locked" : "")
        .accessibilityHint("Tunes this string only")
        .accessibilityIdentifier("tuner-string-\(index)")
    }
}
