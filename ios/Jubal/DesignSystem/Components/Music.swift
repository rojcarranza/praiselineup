import SwiftUI

// MARK: Chord diagram

struct JBFret: Hashable { let value: Int  // -1 muted, 0 open, n fret
    static let muted = JBFret(value: -1)
}

struct JBChordDiagram: View {
    let name: String
    /// Low string to high string; -1 is muted, 0 is open.
    var frets: [Int]
    var fingers: [Int] = []
    var baseFret = 1
    var barre: (fret: Int, from: Int, to: Int)?
    var width: CGFloat = 120
    var showName = true

    var body: some View {
        let strings = 6, rows = 5, pad: CGFloat = 14, top: CGFloat = 22
        let gw = width - pad * 2, cell = gw / CGFloat(strings - 1), rowH = cell * 1.15, gh = rowH * CGFloat(rows)
        let height = top + gh + 14
        func x(_ i: Int) -> CGFloat { pad + CGFloat(i) * cell }
        func y(_ f: Int) -> CGFloat { top + (CGFloat(f - baseFret) + 0.5) * rowH }
        return VStack(spacing: 6) {
            if showName { Text(name).font(JBFont.sans(700, 20, relativeTo: .title3)).foregroundStyle(JBColor.chord) }
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    let ink = JBColor.textPrimary, strong = JBColor.borderStrong, secondary = JBColor.textSecondary
                    if baseFret == 1 {
                        ctx.fill(Path(roundedRect: CGRect(x: pad - 1, y: top - 4, width: gw + 2, height: 4), cornerRadius: 1), with: .color(ink))
                    }
                    for r in 0...rows {
                        var p = Path(); p.move(to: CGPoint(x: pad, y: top + CGFloat(r) * rowH)); p.addLine(to: CGPoint(x: pad + gw, y: top + CGFloat(r) * rowH))
                        ctx.stroke(p, with: .color(strong), lineWidth: 1)
                    }
                    for s in 0..<strings {
                        var p = Path(); p.move(to: CGPoint(x: x(s), y: top)); p.addLine(to: CGPoint(x: x(s), y: top + gh))
                        ctx.stroke(p, with: .color(secondary), lineWidth: 1.2)
                    }
                    if let b = barre {
                        let r = CGRect(x: x(b.from) - cell * 0.32, y: y(b.fret) - cell * 0.32, width: x(b.to) - x(b.from) + cell * 0.64, height: cell * 0.64)
                        ctx.fill(Path(roundedRect: r, cornerRadius: cell * 0.32), with: .color(JBColor.accent))
                    }
                    for (s, f) in frets.enumerated() where f == 0 {
                        ctx.stroke(Path(ellipseIn: CGRect(x: x(s) - 3.6, y: top - 12 - 3.6, width: 7.2, height: 7.2)), with: .color(secondary), lineWidth: 1.3)
                    }
                    for (s, f) in frets.enumerated() where f > 0 {
                        let c = CGRect(x: x(s) - cell * 0.36, y: y(f) - cell * 0.36, width: cell * 0.72, height: cell * 0.72)
                        ctx.fill(Path(ellipseIn: c), with: .color(JBColor.accent))
                    }
                }
                .frame(width: width, height: height)
                ForEach(Array(frets.enumerated()), id: \.offset) { s, f in
                    if f < 0 { Text("×").font(JBFont.sans(600, 11, relativeTo: .caption)).foregroundStyle(JBColor.textTertiary).position(x: x(s), y: top - 9) }
                    else if f > 0, s < fingers.count, fingers[s] > 0 {
                        Text("\(fingers[s])").font(JBFont.sans(700, cell * 0.42, relativeTo: .caption)).foregroundStyle(JBColor.textOnAccent).position(x: x(s), y: y(f))
                    }
                }
                if baseFret > 1 { Text("\(baseFret)fr").font(JBFont.sans(400, 11, relativeTo: .caption)).foregroundStyle(JBColor.textSecondary).position(x: 12, y: top + rowH * 0.62) }
            }
            .frame(width: width, height: height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) chord diagram. \(frets.map { $0 < 0 ? "muted" : $0 == 0 ? "open" : "fret \($0)" }.joined(separator: ", "))")
    }
}

// MARK: Key picker

struct JBKeyPicker: View {
    @Binding var value: String
    var original: String
    static let keys = ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Six keys to a row at every text size, each name on one line, scaled down if its share is too narrow (PREB-42). "Orig" sits inside the
    /// key's bottom edge; at the accessibility text sizes it would cover the name, so there it takes its own line and its row grows to match.
    private func keyLabel(_ k: String, on: Bool, orig: Bool) -> some View {
        let name = Text(k).font(JBFont.sans(700, 19, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.4)
            .foregroundStyle(on ? JBColor.textOnAccent : JBColor.textPrimary)
        let origTag = Text("Orig").font(JBFont.sans(600, 9, relativeTo: .caption)).textCase(.uppercase).tracking(0.4).lineLimit(1).minimumScaleFactor(0.4)
            .foregroundStyle(on ? JBColor.textOnAccent : JBColor.accent)
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    name
                    if orig { origTag }
                }
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
            } else {
                name.frame(maxWidth: .infinity, minHeight: 52)
                    .overlay(alignment: .bottom) { if orig { origTag.padding(.bottom, 3) } }
            }
        }
    }

    var body: some View {
        let i = Self.keys.firstIndex(of: value) ?? 0
        VStack(spacing: JBSpace.s5) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: JBSpace.s4), count: 6), spacing: JBSpace.s4) {
                ForEach(Self.keys, id: \.self) { k in
                    let on = k == value, orig = k == original
                    Button { value = k } label: {
                        keyLabel(k, on: on, orig: orig)
                            .background(on ? JBColor.accent : JBColor.surfaceCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay { if !on { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(orig ? JBColor.accent : JBColor.borderSubtle, lineWidth: orig ? 1.5 : 1) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(JBPressStyle(scale: JBLayout.pressScale, dims: false))
                    .accessibilityLabel(orig ? "\(k), original key" : k)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            JBFitRow(spacing: JBSpace.s4) {
                step("minus", "½ step down") { value = Self.keys[(i + 11) % 12] }
                step("rotate-ccw", "Original", tint: true) { value = original }.disabled(value == original)
                step("plus", "½ step up") { value = Self.keys[(i + 1) % 12] }
            }
        }
    }

    private func step(_ icon: String, _ label: String, tint: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                JBIcon(name: icon, size: 16, color: tint ? JBColor.accent : JBColor.textPrimary)
                Text(icon == "rotate-ccw" ? "Original" : "½ step").font(JBFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(tint ? JBColor.accent : JBColor.textPrimary)
            }
            .frame(maxWidth: .infinity, minHeight: JBLayout.hitMin)
            .background(JBColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(JBPressStyle(scale: JBLayout.pressScale))
        .accessibilityLabel(label)
    }
}

// MARK: Beat lights

struct JBBeatLights: View {
    var beats = 4
    /// -1 when stopped.
    var current = -1
    var size: CGFloat = 10
    /// Every how many beats a long light is drawn after the first; 0 for the first alone.
    var group = 0

    var body: some View {
        HStack(spacing: size * 0.6) {
            ForEach(0..<beats, id: \.self) { i in
                let on = i == current, first = i == 0 || (group > 0 && i % group == 0)
                Capsule()
                    .fill(on ? (first ? JBColor.palette("dawn-400") : JBColor.accent) : JBColor.borderStrong)
                    .frame(width: first ? size * 2 : size, height: size)
                    .overlay { if on { Capsule().stroke(first ? JBColor.palette("dawn-400").opacity(0.25) : JBColor.focusRing, lineWidth: 3) } }
                    .animation(on ? nil : .easeOut(duration: JBMotion.beatFade), value: on)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Metronome bar

struct JBMetronomeBar: View {
    @Binding var bpm: Int
    var teamBpm: Int?
    var time = "4/4"
    var playing = false
    var beat = -1
    var countIn = false
    var autoScroll: Bool?
    var onToggle: () -> Void = {}
    var onTap: (() -> Void)?
    var onAutoScroll: (() -> Void)?
    var onSound: (() -> Void)?

    private var personal: Bool { teamBpm != nil && teamBpm != bpm }

    var body: some View {
        VStack(spacing: JBSpace.s4) {
            HStack(spacing: 10) {
                Button(action: onToggle) {
                    JBIcon(name: playing ? "pause" : "play", size: 22, color: JBColor.textOnAccent).frame(width: 48, height: 48)
                        .background(JBColor.accent, in: Circle()).peShadow(.accent)
                        .frame(minWidth: JBLayout.hitMin, minHeight: JBLayout.hitMin)
                }
                .buttonStyle(JBPressStyle(scale: 0.94, dims: false))
                .accessibilityLabel(playing ? "Stop click" : "Start click")
                VStack(alignment: .leading, spacing: 6) {
                    JBBeatLights(beats: Meter(time: time).lights, current: playing ? beat : -1, size: 9, group: Meter(time: time).lightGroup)
                    Text(countIn ? "Count-in…" : personal ? "Practising at \(bpm), team tempo \(teamBpm ?? bpm)" : "\(time) · team tempo")
                        .peText(.caption, color: personal ? JBColor.warningSoftText : JBColor.textSecondary).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                small("minus", "Slower") { bpm -= 1 }
                VStack(spacing: 0) {
                    Text("\(bpm)").font(JBFont.sans(700, 20, relativeTo: .title3)).monospacedDigit().foregroundStyle(JBColor.textPrimary)
                    Text("BPM").font(JBFont.sans(600, 9, relativeTo: .caption)).tracking(0.5).foregroundStyle(JBColor.textSecondary)
                }
                .frame(minWidth: 38).accessibilityElement(children: .combine).accessibilityLabel("\(bpm) beats per minute")
                small("plus", "Faster") { bpm += 1 }
            }
            if onTap != nil || onAutoScroll != nil || onSound != nil || personal {
                HStack(spacing: 6) {
                    if let onTap { pill("Tap tempo", action: onTap) }
                    if let onAutoScroll {
                        pill("Auto-scroll", icon: "arrow-down-to-line", on: autoScroll == true, action: onAutoScroll)
                    }
                    if let onSound { pill("Sound", icon: "audio-lines", action: onSound) }
                    if personal, let teamBpm { pill("Team tempo", warn: true) { bpm = teamBpm } }
                }
            }
        }
        .padding(JBSpace.s5 - 2)
        .peGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func small(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            JBIcon(name: icon, size: 15, color: JBColor.textPrimary).frame(width: 32, height: 32).background(JBColor.surfaceSunken, in: Circle())
                .frame(minWidth: JBLayout.hitMin, minHeight: JBLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(JBPressStyle(scale: 0.94)).accessibilityLabel(label)
    }

    private func pill(_ text: String, icon: String? = nil, on: Bool = false, warn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { JBIcon(name: icon, size: 14, color: on ? JBColor.accentSoftText : JBColor.textPrimary) }
                Text(text).font(JBFont.sans(600, 13, relativeTo: .footnote))
            }
            .foregroundStyle(warn ? JBColor.warningSoftText : on ? JBColor.accentSoftText : JBColor.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(warn ? JBColor.warningSoft : on ? JBColor.accentSoft : JBColor.surfaceSunken, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(JBPressStyle(scale: JBLayout.pressScale))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Tempo panel

func peTempoName(_ bpm: Int) -> String {
    let names: [(Int, String)] = [(40, "Grave"), (60, "Largo"), (66, "Larghetto"), (76, "Adagio"), (108, "Andante"), (120, "Moderato"), (156, "Allegro"), (176, "Vivace"), (200, "Presto"), (999, "Prestissimo")]
    return names.first { bpm < $0.0 }?.1 ?? "Prestissimo"
}

struct JBTempoPanel: View {
    var title: String?
    var feel: String?
    @Binding var bpm: Int
    var teamBpm: Int?
    var time = "4/4"
    var subdivision: String?
    var countIn: Int?
    var playing = false
    var beat = -1
    var large = false
    var locked = false
    var nextLabel: String?
    var onToggle: () -> Void = {}
    var onTap: (() -> Void)?
    var onPrev: (() -> Void)?
    var onNext: (() -> Void)?
    var showsPrev = true
    var showsNext = true
    var onSaveTeam: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var personal: Bool { teamBpm != nil && teamBpm != bpm }
    private var meter: Meter { Meter(time: time) }

    var body: some View {
        VStack(spacing: large ? JBSpace.s6 : JBSpace.s5 - 2) {
            if let title {
                VStack(alignment: .leading, spacing: 2) {
                    JBWholeWords(title).font(JBFont.sans(700, large ? 24 : 18, relativeTo: .title2)).foregroundStyle(JBColor.textPrimary).lineLimit(2)
                    if let feel { JBWholeWords(feel).peText(.footnote, color: JBColor.textSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            JBTempoBeats(beats: meter.lights, current: playing ? beat : -1, large: large, group: meter.lightGroup)
            HStack(spacing: JBSpace.s5) {
                if !locked { round("minus", "Slower", large ? 52 : 40) { bpm -= 1 } }
                VStack(spacing: 4) {
                    Text("\(bpm)").font(JBFont.sans(700, large ? 72 : 48, relativeTo: .largeTitle)).monospacedDigit().tracking(-1.5)
                        .foregroundStyle(personal ? JBColor.warningSoftText : JBColor.textPrimary).minimumScaleFactor(0.5).lineLimit(1)
                    if !wordsUnder { tempoWords }
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .combine).accessibilityLabel(wordsUnder ? "\(bpm) beats per minute" : "\(bpm) beats per minute, \(peTempoName(bpm))")
                if !locked { round("plus", "Faster", large ? 52 : 40) { bpm += 1 } }
            }
            if wordsUnder { tempoWords.accessibilityLabel(peTempoName(bpm)) }
            chipRow {
                chip(time)
                if let subdivision { chip(subdivision) }
                if let countIn, countIn > 0 { chip("\(countIn)-bar count-in") }
                if personal, let teamBpm { chip("Team tempo \(teamBpm)", warn: true) }
            }
            if personal && !locked, let teamBpm {
                teamRow {
                    wide("Back to \(teamBpm)", tint: false) { bpm = teamBpm }
                    if let onSaveTeam { wide("Save \(bpm) for team", tint: true, action: onSaveTeam) }
                }
            }
            transport
            if let nextLabel { JBWholeWords("Next: \(nextLabel)").peText(.footnote, color: JBColor.textSecondary).multilineTextAlignment(.center) }
        }
        .padding(large ? 20 : 14)
        .background(JBColor.surfaceRaised, in: RoundedRectangle(cornerRadius: large ? 28 : 24, style: .continuous))
        .peShadow(.raised)
    }

    // At the accessibility text sizes the panel keeps every word whole on an iPhone (PREB-53): the tempo's words take the panel's width under
    // the number and its buttons, the chips and the team buttons go onto more lines, and Tap goes under the other buttons where it does not fit beside them.
    private var wordsUnder: Bool { typeSize.isAccessibilitySize }
    private var chipRow: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(JBFlowLayout(spacing: 6, lineSpacing: 6, centersLines: true)) : AnyLayout(HStackLayout(spacing: 6)) }
    private var teamRow: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(JBFitRow(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6)) }

    private var tempoWords: some View {
        JBWholeWords("BPM · \(peTempoName(bpm))").font(JBFont.sans(600, 11, relativeTo: .caption)).tracking(1.1).textCase(.uppercase).foregroundStyle(JBColor.textSecondary)
    }

    @ViewBuilder private var transport: some View {
        let spacing = large ? 18 : JBSpace.s5
        if typeSize.isAccessibilitySize {
            JBBesideOrUnder(spacing: spacing, underSpacing: JBSpace.s3, underAlignment: .center) {
                HStack(spacing: spacing) {
                    previousButton
                    playButton
                    nextButton
                }
                tapButton
            }
        } else {
            HStack(spacing: spacing) {
                previousButton
                tapButton
                playButton
                nextButton
            }
        }
    }

    @ViewBuilder private var previousButton: some View {
        if showsPrev { round("skip-back", "Previous song", large ? 52 : 40, action: onPrev ?? {}).disabled(onPrev == nil).opacity(onPrev == nil ? 0.3 : 1) }
    }

    @ViewBuilder private var nextButton: some View {
        if showsNext { round("skip-forward", "Next song", large ? 52 : 40, action: onNext ?? {}).disabled(onNext == nil).opacity(onNext == nil ? 0.3 : 1) }
    }

    @ViewBuilder private var tapButton: some View {
        if let onTap, !locked {
            Button(action: onTap) {
                JBWholeWords("Tap").font(JBFont.sans(600, 15, relativeTo: .body)).foregroundStyle(JBColor.textPrimary).padding(.horizontal, 18)
                    .frame(minHeight: large ? 52 : 44).background(JBColor.surfaceSunken, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(JBPressStyle()).accessibilityLabel("Tap tempo")
        }
    }

    private var playButton: some View {
        Button(action: onToggle) {
            JBIcon(name: playing ? "square" : "play", size: (large ? 76 : 56) * 0.42, color: JBColor.textOnAccent)
                .frame(width: large ? 76 : 56, height: large ? 76 : 56).background(JBColor.accent, in: Circle()).peShadow(.accent)
        }
        .buttonStyle(JBPressStyle(scale: 0.94, dims: false)).accessibilityLabel(playing ? "Stop click" : "Start click")
    }

    private func round(_ icon: String, _ label: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            JBIcon(name: icon, size: (size * 0.42).rounded(), color: JBColor.textPrimary).frame(width: size, height: size)
                .background(JBColor.surfaceSunken, in: Circle()).frame(minWidth: JBLayout.hitMin, minHeight: JBLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(JBPressStyle(scale: 0.94)).accessibilityLabel(label)
    }

    private func chip(_ text: String, warn: Bool = false) -> some View {
        JBWholeWords(text).font(JBFont.sans(600, 12, relativeTo: .caption)).foregroundStyle(warn ? JBColor.warningSoftText : JBColor.textSecondary)
            .padding(.horizontal, 10).frame(minHeight: 26).background(warn ? JBColor.warningSoft : JBColor.surfaceSunken, in: Capsule())
    }

    private func wide(_ text: String, tint: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            JBWholeWords(text).font(JBFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(tint ? JBColor.accentSoftText : JBColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 36).background(tint ? JBColor.accentSoft : JBColor.surfaceSunken, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(JBPressStyle())
    }
}

/// The tempo panel's beat blocks: beat 1 has a gold top edge, and the beat sounding lights, gold on beat 1.
struct JBTempoBeats: View {
    var beats: Int
    var current = -1
    var large = false
    /// Every how many beats a gold-topped block is drawn after the first; 0 for the first alone.
    var group = 0

    var body: some View {
        let radius: CGFloat = large ? 12 : 9
        HStack(spacing: 6) {
            ForEach(0..<beats, id: \.self) { i in
                let on = i == current, first = i == 0 || (group > 0 && i % group == 0)
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(on ? (first ? JBColor.palette("dawn-400") : JBColor.accent) : JBColor.surfaceSunken)
                    .overlay(alignment: .top) { if first && !on { UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius).fill(JBColor.palette("dawn-400")).frame(height: 3) } }
                    .frame(height: large ? 34 : 22)
                    .animation(on ? nil : .easeOut(duration: JBMotion.beatFade), value: on)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Ready check

struct JBReadyCheck: View {
    @Binding var ready: Bool
    var showsLabel = true
    var large = false

    var body: some View {
        let h: CGFloat = large ? 56 : 44
        Button { ready.toggle() } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(ready ? JBColor.ready : JBColor.surfaceCard)
                    if !ready { Circle().strokeBorder(JBColor.palette("linen-400"), lineWidth: 1.5) }
                    if ready { JBIcon(name: "check", size: (h - 16) * 0.55, color: .white) }
                }
                .frame(width: h - 16, height: h - 16)
                .scaleEffect(ready ? 1 : 0.92)
                if showsLabel { Text(ready ? "Ready" : "Mark ready").font(JBFont.sans(600, 16, relativeTo: .body)).foregroundStyle(ready ? JBColor.accentSoftText : JBColor.textPrimary) }
            }
            .padding(.leading, 8).padding(.trailing, showsLabel ? 18 : 8)
            .frame(minHeight: h)
            .background(ready ? JBColor.accentSoft : JBColor.surfaceSunken, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(JBPressStyle(dims: false))
        .peAnimation(JBMotion.spring, value: ready)
        .accessibilityLabel(showsLabel ? (ready ? "Ready" : "Mark ready") : "Ready for Sunday")
        .accessibilityAddTraits(ready ? .isSelected : [])
    }
}
