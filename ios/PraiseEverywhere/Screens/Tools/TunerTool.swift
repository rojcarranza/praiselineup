import SwiftUI

/// The tuner (design ToolsScreen Tuner): the note it hears at 96 points, a needle over a −40 to +40 cent scale,
/// the reading in words, and the six strings with the nearest one lit.
struct TunerTool: View {
    let tuner: Tuner
    private static let strings = ["E", "A", "D", "G", "B", "E"]

    var body: some View {
        let reading = tuner.reading ?? Tuner.demoReading
        let cents = reading.map { max(-40, min(40, $0.cents)) } ?? 0
        let inTune = reading?.isInTune == true
        VStack(spacing: PESpace.s5) {
            PECard(padding: PESpace.s7) {
                VStack(spacing: 18) {
                    Text(reading?.noteName ?? "–").font(PEFont.display(96, relativeTo: .largeTitle)).foregroundStyle(inTune ? PEColor.accent : PEColor.textPrimary)
                        .frame(height: 100).contentTransition(.identity)
                        .accessibilityLabel(reading.map { "\($0.noteName)\($0.octave)" } ?? "No note")
                        .accessibilityIdentifier("tuner-note")
                    GeometryReader { geo in
                        let w = geo.size.width
                        let x = { (c: Double) in w / 2 + CGFloat(c) * w * 0.012 }
                        ZStack(alignment: .topLeading) {
                            Rectangle().fill(PEColor.borderStrong).frame(height: 2).offset(y: 26)
                            ForEach([-40, -20, 0, 20, 40], id: \.self) { t in
                                Rectangle().fill(t == 0 ? PEColor.accent : PEColor.borderStrong).frame(width: 2, height: t == 0 ? 30 : 18).offset(x: x(Double(t)) - 1, y: t == 0 ? 12 : 18)
                            }
                            if reading != nil {
                                RoundedRectangle(cornerRadius: 2).fill(inTune ? PEColor.accent : PEColor.palette("dawn-500")).frame(width: 4, height: 46)
                                    .offset(x: x(cents) - 2, y: 4)
                                    .animation(.easeOut(duration: 0.28), value: cents)
                            }
                        }
                    }
                    .frame(height: 54)
                    .accessibilityHidden(true)
                    Text(statusLabel(reading)).peText(.headline, color: inTune ? PEColor.accent : (reading == nil ? PEColor.textSecondary : PEColor.palette("dawn-600")))
                        .accessibilityIdentifier("tuner-status")
                    HStack(spacing: PESpace.s4) {
                        ForEach(Array(Self.strings.enumerated()), id: \.offset) { i, name in
                            let lit = reading?.nearestString == i
                            Text(name).font(PEFont.sans(700, 15, relativeTo: .subheadline)).foregroundStyle(lit ? PEColor.textOnAccent : PEColor.textPrimary)
                                .frame(width: 40, height: 40).background(lit ? PEColor.accent : PEColor.surfaceSunken, in: Circle())
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(reading.map { "Nearest string \(Self.strings[$0.nearestString])" } ?? "Strings E A D G B E")
                }
                .frame(maxWidth: .infinity)
            }
            if tuner.status == .denied {
                PEBanner(tone: .danger, title: "Microphone is off", message: "Allow the microphone for Praise Everywhere in Settings to tune.") {
                    PEButton(title: "Open Settings", variant: .secondary, size: .sm) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } else if tuner.status == .unavailable {
                PEBanner(tone: .info, title: "No microphone", message: "This device has no input to listen with.")
            } else {
                Text("Play one string at a time. The reading settles within a second.").peText(.footnote, color: PEColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PESpace.s3)
            }
        }
    }

    private func statusLabel(_ reading: PitchReading?) -> String {
        guard let reading else { return tuner.status == .listening ? "Listening" : "Not listening" }
        if reading.isInTune { return "In tune" }
        let cents = Int(abs(reading.cents).rounded())
        return "\(cents) cents \(reading.cents < 0 ? "flat" : "sharp")"
    }
}
