import PracticeAudio
import SwiftUI

private enum TunerColor {
    static let off = Color(red: 0.89, green: 0.68, blue: 0.25)
}

/// The tuner (plan PLS-104): the string being tuned as a big note, a meter from 50 cents flat to 50 cents sharp with a
/// green in-tune zone and a marker, the cents as a large whole number in a fixed place, the word that says which way to turn the peg, and the
/// strings of the chosen instrument on a headstock beside their pegs. Tapping a string locks the tuner to it; Auto listens for any string.
struct TunerTool: View {
    let tuner: Tuner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var picking = false

    /// A held reading fades only the note letter, the needle and the trail; the number and the words stay at full strength so they stay readable.
    private static let heldOpacity = 0.55

    var body: some View {
        let demo = Tuner.demo(tuning: tuner.tuning)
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
                    if !typeSize.isAccessibilitySize {
                        HStack {
                            TunerPickerRow(tuner: tuner) { picking = true }
                            Spacer()
                            TunerModeControl(tuner: tuner)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            TunerPickerRow(tuner: tuner) { picking = true }
                            TunerModeControl(tuner: tuner)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if tuner.strum.isOpen {
                        StrumResultsView(tuner: tuner)
                    } else {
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
                        if let layout = tuner.kind.headstock {
                            TunerHeadstock(tuner: tuner, layout: layout, activeString: target?.string ?? tuner.lockedString, live: live, inTune: inTune)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: tuner.inTuneCount)
            .plSheet(isPresented: $picking, detent: .large) { TunerPickerSheet(tuner: tuner) { picking = false } }
            if tuner.status == .denied {
                PLBanner(tone: .danger, title: "Microphone is off", message: "Allow the microphone for PraiseLineup in Settings to tune.") {
                    PLButton(title: "Open Settings", variant: .secondary, size: .sm) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } else if tuner.status == .unavailable {
                PLBanner(tone: .info, title: "No microphone", message: "This device has no input to listen with.")
            } else {
                Text(hint).plText(.footnote, color: PLColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PLSpace.s3)
            }
        }
    }

    private var hint: LocalizedStringKey {
        if tuner.strum.isOpen { return "Strum all strings, then tap a string to tune it on its own." }
        if tuner.tuning.isChromatic { return "Play any note. The marker rests in the green when it is in tune." }
        return "Play one string at a time. Turn its peg until the marker rests in the green."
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
            PLFont.sansText(target?.name ?? "–", 700, 72, relativeTo: .largeTitle, typeSize: typeSize)
            if let target { Text("\(target.octave)").font(PLFont.sans(600, 20, relativeTo: .title3)).foregroundStyle(PLColor.textSecondary) }
        }
        .foregroundStyle(inTune ? PLColor.accent : (target == nil ? PLColor.textTertiary : PLColor.textPrimary))
        .frame(height: 80).contentTransition(.identity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(target.map { "\($0.name)\($0.octave)" } ?? String(localized: "No note"))
        .accessibilityIdentifier("tuner-note")
    }

    private func status(_ target: StringReading?, inTune: Bool, held: Bool, flat: Bool, centsWords: String?, demo: Bool) -> some View {
        let word: String
        let sub: String
        if let target {
            word = inTune ? String(localized: "In tune") : StringReading.instruction(flat: flat)
            sub =
                inTune
                ? (tuner.tuned.count == tuner.tuning.stringCount && !tuner.tuning.isChromatic
                    ? String(localized: "All \(tuner.tuning.stringCount) strings in tune")
                    : (tuner.tuning.isChromatic ? String(localized: "Play the next note") : String(localized: "Play the next string")))
                : centsWords ?? target.centsText
        } else {
            word =
                tuner.status == .listening
                ? (tuner.tuning.isChromatic ? String(localized: "Play a note") : String(localized: "Play a string")) : String(localized: "Not listening")
            sub =
                tuner.status == .listening
                ? (tuner.lockedString.map { String(localized: "Tuning the \(tuner.tuning.pegName(ofString: $0)) string") } ?? String(localized: "Listening"))
                : " "
        }
        let spoken: String = {
            guard let target else { return word }
            let line =
                demo
                ? (tuner.tuning.isChromatic
                    ? String(localized: "\(target.pegName), \(word.lowercased()), \(centsWords ?? target.centsText)")
                    : String(localized: "\(target.pegName) string, \(word.lowercased()), \(centsWords ?? target.centsText)"))
                : (tuner.spoken.isEmpty ? word : tuner.spoken)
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
                Text("Flat")
                Spacer()
                Text("Sharp")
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
            let mid = size.height / 2
            let scale = (size.height / 2 - 4) / 50
            let window = InTuneHold().window
            ctx.fill(
                Path(roundedRect: CGRect(x: 0, y: mid - window * scale, width: size.width, height: window * 2 * scale), cornerRadius: 3),
                with: .color(PLColor.accentSoft))
            var center = Path()
            center.move(to: CGPoint(x: 0, y: mid))
            center.addLine(to: CGPoint(x: size.width, y: mid))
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
        let a = direction > 0 ? rect.minX : rect.maxX
        let b = direction > 0 ? rect.maxX : rect.minX
        p.move(to: CGPoint(x: a, y: rect.minY))
        p.addLine(to: CGPoint(x: b, y: rect.midY))
        p.addLine(to: CGPoint(x: a, y: rect.maxY))
        return p
    }
}
