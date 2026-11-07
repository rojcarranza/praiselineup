import SwiftUI

private enum TunerColor {
    static let off = Color(red: 0.89, green: 0.68, blue: 0.25)
    static let onOff = Color(red: 0.106, green: 0.102, blue: 0.071)
}

/// The tuner (plan PLS-104): the string being tuned as a big note, a meter from 50 cents flat to 50 cents sharp with a
/// green in-tune zone and a marker that carries the cents, the word that says which way to turn the peg, and the six
/// strings on a headstock beside their pegs. Tapping a string locks the tuner to it; Auto listens for any string.
struct TunerTool: View {
    let tuner: Tuner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    var body: some View {
        let demo = Tuner.demoTarget
        let target = tuner.target ?? demo
        let inTune = tuner.isInTune
        let live = target != nil
        VStack(spacing: PESpace.s5) {
            PECard(padding: PESpace.s5) {
                VStack(spacing: 10) {
                    HStack {
                        Text("Standard tuning").peText(.footnote, color: PEColor.textSecondary)
                        Spacer()
                        autoButton
                    }
                    note(target, inTune: inTune)
                    TunerMeter(cents: target?.cents, inTune: inTune, reduceMotion: reduceMotion)
                        .padding(.horizontal, PESpace.s2)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Flat to sharp meter")
                        .accessibilityValue(target?.centsText ?? "No reading")
                    status(target, inTune: inTune, demo: demo != nil)
                    Headstock(tuner: tuner, activeString: target?.string ?? tuner.lockedString, live: live, inTune: inTune)
                }
                .frame(maxWidth: .infinity)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: tuner.inTuneCount)
            if tuner.status == .denied {
                PEBanner(tone: .danger, title: "Microphone is off", message: "Allow the microphone for Play Skillfully in Settings to tune.") {
                    PEButton(title: "Open Settings", variant: .secondary, size: .sm) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } else if tuner.status == .unavailable {
                PEBanner(tone: .info, title: "No microphone", message: "This device has no input to listen with.")
            } else {
                Text("Play one string at a time. Turn its peg until the marker rests in the green.").peText(.footnote, color: PEColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PESpace.s3)
            }
        }
    }

    private var autoButton: some View {
        let isAuto = tuner.lockedString == nil
        return Button { tuner.useAuto() } label: {
            Text("Auto").font(PEFont.sans(600, 13, relativeTo: .footnote))
                .foregroundStyle(isAuto ? PEColor.textOnAccent : PEColor.textSecondary)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background { Capsule().fill(isAuto ? PEColor.accent : Color.clear).frame(height: 30) }
                .overlay { Capsule().stroke(PEColor.borderStrong, lineWidth: isAuto ? 0 : 1).frame(height: 30) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Auto")
        .accessibilityValue(isAuto ? "On" : "Off")
        .accessibilityHint("Listens for any string")
        .accessibilityIdentifier("tuner-auto")
    }

    private func note(_ target: StringReading?, inTune: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(target?.name ?? "–").font(PEFont.display(72, relativeTo: .largeTitle))
            if let target { Text("\(target.octave)").font(PEFont.sans(600, 20, relativeTo: .title3)).foregroundStyle(PEColor.textSecondary) }
        }
        .foregroundStyle(inTune ? PEColor.accent : (target == nil ? PEColor.textTertiary : PEColor.textPrimary))
        .frame(height: 80).contentTransition(.identity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(target.map { "\($0.name)\($0.octave)" } ?? "No note")
        .accessibilityIdentifier("tuner-note")
    }

    private func status(_ target: StringReading?, inTune: Bool, demo: Bool) -> some View {
        let word: String, sub: String
        if let target {
            word = inTune ? "In tune" : target.instruction
            sub = inTune ? (tuner.tuned.count == 6 ? "All six strings in tune" : "Play the next string") : target.centsText
        } else {
            word = tuner.status == .listening ? "Play a string" : "Not listening"
            sub = tuner.status == .listening ? (tuner.lockedString.map { "Tuning the \(StringReading.pegNames[$0]) string" } ?? "Listening") : " "
        }
        let spoken: String = {
            guard let target else { return word }
            if demo { return "\(StringReading.pegNames[target.string]) string, \(word.lowercased()), \(target.centsText)" }
            return tuner.spoken.isEmpty ? word : tuner.spoken
        }()
        let color: Color = inTune ? PEColor.accent : (target == nil ? PEColor.textSecondary : PEColor.palette("dawn-600"))
        return VStack(spacing: 2) {
            Text(word).font(PEFont.sans(700, 22, relativeTo: .title3)).foregroundStyle(color)
            Text(sub).peText(.subhead, color: PEColor.textSecondary)
        }
        .frame(minHeight: 50).frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("tuner-status")
    }
}

/// The meter: -50 to +50 cents left to right, the green zone at the center, the marker carrying the cents. Past 50 the
/// marker stops at the edge. Chevrons point to the center while off.
private struct TunerMeter: View {
    let cents: Double?
    let inTune: Bool
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: 2) {
            track
            HStack {
                Text("Flat"); Spacer(); Text("Sharp")
            }
            .font(PEFont.sans(600, 12, relativeTo: .caption)).foregroundStyle(PEColor.textSecondary)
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
                RoundedRectangle(cornerRadius: 9).fill(PEColor.accentSoft)
                    .frame(width: x(window) - x(-window), height: 42).offset(x: x(-window), y: 20)
                Capsule().fill(PEColor.borderStrong).frame(width: half * 2, height: 2).offset(x: w / 2 - half, y: 40)
                ForEach(Array(stride(from: -50, through: 50, by: 10)), id: \.self) { t in
                    if t != 0 {
                        let big = abs(t) % 20 != 0
                        Rectangle().fill(PEColor.borderStrong).frame(width: 1.5, height: big ? 16 : 12).offset(x: x(Double(t)) - 0.75, y: big ? 33 : 35)
                    }
                }
                Rectangle().fill(PEColor.accent).frame(width: 2.5, height: 50).offset(x: w / 2 - 1.25, y: 16)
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
                        Capsule().fill(inTune ? PEColor.accent : TunerColor.off)
                        if inTune {
                            Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(PEColor.textOnAccent)
                        } else {
                            Text((cents < 0 ? "−" : "+") + "\(Int(abs(cents).rounded()))").font(PEFont.sans(700, 15, relativeTo: .subheadline)).foregroundStyle(TunerColor.onOff)
                        }
                    }
                    .frame(width: 52, height: 30).offset(x: x(cents) - 26, y: 26)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: cents)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: inTune)
                }
            }
        }
        .frame(height: 66)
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
                let line = PEColor.borderStrong, dim = PEColor.textTertiary
                var body = Path()
                body.move(to: CGPoint(x: 92, y: 16)); body.addQuadCurve(to: CGPoint(x: 208, y: 16), control: CGPoint(x: 150, y: -4))
                body.addLine(to: CGPoint(x: 222, y: 36)); body.addQuadCurve(to: CGPoint(x: 196, y: 218), control: CGPoint(x: 228, y: 120))
                body.addLine(to: CGPoint(x: 104, y: 218)); body.addQuadCurve(to: CGPoint(x: 78, y: 36), control: CGPoint(x: 72, y: 120)); body.closeSubpath()
                ctx.fill(body, with: .color(PEColor.surfaceSunken)); ctx.stroke(body, with: .color(line), lineWidth: 1.5)
                ctx.fill(Path(roundedRect: CGRect(x: 102, y: 216, width: 96, height: 6), cornerRadius: 2), with: .color(line))
                for y in Self.ys {
                    ctx.fill(Path(roundedRect: CGRect(x: 58, y: y - 3, width: 44, height: 6), cornerRadius: 3), with: .color(line))
                    ctx.fill(Path(roundedRect: CGRect(x: 198, y: y - 3, width: 44, height: 6), cornerRadius: 3), with: .color(line))
                    ctx.fill(Path(ellipseIn: CGRect(x: 47, y: y - 9, width: 26, height: 18)), with: .color(dim))
                    ctx.fill(Path(ellipseIn: CGRect(x: 227, y: y - 9, width: 26, height: 18)), with: .color(dim))
                    for px in [CGFloat(114), 186] {
                        let post = Path(ellipseIn: CGRect(x: px - 7, y: y - 7, width: 14, height: 14))
                        ctx.fill(post, with: .color(PEColor.surfaceCard)); ctx.stroke(post, with: .color(line), lineWidth: 1.5)
                    }
                }
                for i in 0..<6 {
                    let isLit = live && activeString == i
                    let color = isLit ? (inTune ? PEColor.accent : TunerColor.off) : dim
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
            Text(StringReading.names[index]).font(PEFont.sans(700, 16, relativeTo: .subheadline))
                .foregroundStyle(lit ? PEColor.textOnAccent : PEColor.textPrimary)
                .frame(width: 44, height: 44).background(lit ? PEColor.accent : PEColor.surfaceSunken, in: Circle())
                .overlay(Circle().stroke(PEColor.borderStrong, lineWidth: lit ? 0 : 1))
                .overlay(alignment: .topTrailing) {
                    if tuned {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(lit ? PEColor.accent : PEColor.textOnAccent)
                            .frame(width: 17, height: 17).background(lit ? PEColor.textOnAccent : PEColor.accent, in: Circle())
                            .overlay(Circle().stroke(PEColor.surfaceCard, lineWidth: 2)).offset(x: 4, y: -4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(StringReading.pegNames[index]) string" + (tuned ? ", in tune" : ""))
        .accessibilityValue(locked ? "Locked" : "")
        .accessibilityHint("Tunes this string only")
        .accessibilityIdentifier("tuner-string-\(index)")
    }
}
