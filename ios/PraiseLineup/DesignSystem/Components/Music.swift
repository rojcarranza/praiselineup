import SwiftUI

// MARK: Chord diagram

struct PLFret: Hashable { let value: Int  // -1 muted, 0 open, n fret
    static let muted = PLFret(value: -1)
}

struct PLChordDiagram: View {
    let name: String
    /// Low string to high string; -1 is muted, 0 is open.
    var frets: [Int]
    var fingers: [Int] = []
    var baseFret = 1
    var barre: (fret: Int, from: Int, to: Int)?
    var width: CGFloat = 120
    var showName = true

    var body: some View {
        // The strings are spaced as a six-string guitar's at this width, so a ukulele's four draw a narrower neck of the same height (PLS-332).
        let strings = max(frets.count, 2), rows = 5, pad: CGFloat = 14, top: CGFloat = 22
        let cell = (width - pad * 2) / 5, gw = cell * CGFloat(strings - 1), left = (width - gw) / 2, rowH = cell * 1.15, gh = rowH * CGFloat(rows)
        let height = top + gh + 14
        func x(_ i: Int) -> CGFloat { left + CGFloat(i) * cell }
        func y(_ f: Int) -> CGFloat { top + (CGFloat(f - baseFret) + 0.5) * rowH }
        return VStack(spacing: 6) {
            if showName { Text(name).font(PLFont.sans(700, 20, relativeTo: .title3)).foregroundStyle(PLColor.chord) }
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    let ink = PLColor.textPrimary, strong = PLColor.borderStrong, secondary = PLColor.textSecondary
                    if baseFret == 1 {
                        ctx.fill(Path(roundedRect: CGRect(x: left - 1, y: top - 4, width: gw + 2, height: 4), cornerRadius: 1), with: .color(ink))
                    }
                    for r in 0...rows {
                        var p = Path(); p.move(to: CGPoint(x: left, y: top + CGFloat(r) * rowH)); p.addLine(to: CGPoint(x: left + gw, y: top + CGFloat(r) * rowH))
                        ctx.stroke(p, with: .color(strong), lineWidth: 1)
                    }
                    for s in 0..<strings {
                        var p = Path(); p.move(to: CGPoint(x: x(s), y: top)); p.addLine(to: CGPoint(x: x(s), y: top + gh))
                        ctx.stroke(p, with: .color(secondary), lineWidth: 1.2)
                    }
                    if let b = barre {
                        let r = CGRect(x: x(b.from) - cell * 0.32, y: y(b.fret) - cell * 0.32, width: x(b.to) - x(b.from) + cell * 0.64, height: cell * 0.64)
                        ctx.fill(Path(roundedRect: r, cornerRadius: cell * 0.32), with: .color(PLColor.accentFill))
                    }
                    for (s, f) in frets.enumerated() where f == 0 {
                        ctx.stroke(Path(ellipseIn: CGRect(x: x(s) - 3.6, y: top - 12 - 3.6, width: 7.2, height: 7.2)), with: .color(secondary), lineWidth: 1.3)
                    }
                    for (s, f) in frets.enumerated() where f > 0 {
                        let c = CGRect(x: x(s) - cell * 0.36, y: y(f) - cell * 0.36, width: cell * 0.72, height: cell * 0.72)
                        ctx.fill(Path(ellipseIn: c), with: .color(PLColor.accentFill))
                    }
                }
                .frame(width: width, height: height)
                ForEach(Array(frets.enumerated()), id: \.offset) { s, f in
                    if f < 0 { Text("×").font(PLFont.sans(600, 11, relativeTo: .caption)).foregroundStyle(PLColor.textTertiary).position(x: x(s), y: top - 9) }
                    else if f > 0, s < fingers.count, fingers[s] > 0 {
                        Text("\(fingers[s])").font(PLFont.sans(700, cell * 0.42, relativeTo: .caption)).foregroundStyle(PLColor.textOnAccent).position(x: x(s), y: y(f))
                    }
                }
                if baseFret > 1 { Text("\(baseFret)fr").font(PLFont.sans(400, 11, relativeTo: .caption)).foregroundStyle(PLColor.textSecondary).position(x: max(12, left - 14), y: top + rowH * 0.62) }
            }
            .frame(width: width, height: height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) chord diagram. \(frets.map { $0 < 0 ? String(localized: "muted") : $0 == 0 ? String(localized: "open") : String(localized: "fret \($0)") }.joined(separator: ", "))")
    }
}

/// A chord on a keyboard of two octaves from C (PLS-332): the chord's keys carry an accent dot, and a slash chord's bass an accent ring.
/// `showNotes` adds the notes low to high under the keys.
struct PLKeyboardDiagram: View {
    let name: String
    let chord: PianoChord
    var width: CGFloat = 300
    var showName = true
    var showNotes = false
    @Environment(\.colorScheme) private var scheme

    /// The horizontal middle of a key, for keys `keyWidth` wide; a black key sits on the line between its two white keys.
    static func center(of key: Int, keyWidth: CGFloat) -> CGFloat {
        let octave = CGFloat(key / 12 * 7), pc = key % 12
        if PianoChord.isBlack(key) { return (octave + CGFloat([1: 1, 3: 2, 6: 4, 8: 5, 10: 6][pc] ?? 0)) * keyWidth }
        return (octave + CGFloat([0: 0, 2: 1, 4: 2, 5: 3, 7: 4, 9: 5, 11: 6][pc] ?? 0) + 0.5) * keyWidth
    }

    private var noteNames: [String] { chord.notes.map { $0.name() } }

    var body: some View {
        let whites = PianoChord.keyCount / 12 * 7, keyW = width / CGFloat(whites), height = (keyW * 4.2).rounded()
        let blackW = keyW * 0.62, blackH = height * 0.6
        // A real keyboard's white keys stay lighter than its black keys in dark mode too, dimmed so they do not glare. A dot carries a ring of the
        // keyboard's dark or light colour, which keeps it apart from the key under it in either mode.
        let dark = scheme == .dark
        let whiteFill = dark ? PLColor.textSecondary : PLColor.surfaceCard, blackFill = dark ? PLColor.surfaceSunken : PLColor.textPrimary
        let line = dark ? PLColor.surfaceSunken : PLColor.textTertiary, ring = dark ? PLColor.surfaceSunken : PLColor.surfaceCard
        VStack(spacing: 6) {
            if showName { Text(name).font(PLFont.sans(700, 20, relativeTo: .title3)).foregroundStyle(PLColor.chord) }
            Canvas { ctx, _ in
                for i in 0..<whites {
                    let r = Path(CGRect(x: CGFloat(i) * keyW, y: 0, width: keyW, height: height))
                    ctx.fill(r, with: .color(whiteFill)); ctx.stroke(r, with: .color(line), lineWidth: 1)
                }
                for k in 0..<PianoChord.keyCount where PianoChord.isBlack(k) {
                    let r = Path(roundedRect: CGRect(x: Self.center(of: k, keyWidth: keyW) - blackW / 2, y: 0, width: blackW, height: blackH), cornerRadius: 1.5)
                    ctx.fill(r, with: .color(blackFill)); ctx.stroke(r, with: .color(line), lineWidth: 1)
                }
                for (i, k) in chord.keys.enumerated() {
                    let black = PianoChord.isBlack(k), d = black ? blackW * 0.82 : keyW * 0.66
                    let c = CGPoint(x: Self.center(of: k, keyWidth: keyW), y: black ? blackH - blackW * 0.6 : height - keyW * 0.6)
                    let dot = Path(ellipseIn: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d))
                    ctx.stroke(dot, with: .color(ring), lineWidth: 3)
                    if i == 0, chord.hasBass {
                        ctx.fill(dot, with: .color(whiteFill)); ctx.stroke(dot, with: .color(PLColor.accent), lineWidth: max(1.5, d * 0.16))
                    } else {
                        ctx.fill(dot, with: .color(PLColor.accent))
                    }
                }
            }
            .frame(width: width, height: height)
            if showNotes {
                let names = noteNames
                Text(chord.hasBass ? ([String(localized: "\(names[0]) (bass)")] + names.dropFirst()).joined(separator: " · ") : names.joined(separator: " · "))
                    .plText(.headline, color: PLColor.textSecondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let names = noteNames
        return chord.hasBass ? String(localized: "\(name) on piano: bass \(names[0]), then \(names.dropFirst().joined(separator: ", "))")
            : String(localized: "\(name) on piano: \(names.joined(separator: ", "))")
    }
}

// MARK: Key picker

struct PLKeyPicker: View {
    @Binding var value: String
    /// The key the song leader's chart is written in (the "Chart" tag).
    var original: String
    /// The key of the recording, when a leader has set it: one tap plays the chart in it.
    var recording: String?
    static let keys = ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Six keys to a row at every text size, each name on one line, scaled down if its share is too narrow (PREB-42). "Chart" sits inside the
    /// key's bottom edge; at the accessibility text sizes it would cover the name, so there it takes its own line and its row grows to match,
    /// inset from the key's rounded sides and bottom so it scales down inside the key rather than running past its corners.
    private func keyLabel(_ k: String, on: Bool, orig: Bool) -> some View {
        let name = Text(k).font(PLFont.sans(700, 19, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.4)
            .foregroundStyle(on ? PLColor.textOnAccent : PLColor.textPrimary)
        let origTag = Text("Chart").font(PLFont.sans(600, 9, relativeTo: .caption)).textCase(.uppercase).tracking(0.4).lineLimit(1).minimumScaleFactor(0.4)
            .foregroundStyle(on ? PLColor.textOnAccent : PLColor.accent)
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    name
                    if orig { origTag.padding(.horizontal, 6).padding(.bottom, 4) }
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
        VStack(spacing: PLSpace.s5) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: PLSpace.s4), count: 6), spacing: PLSpace.s4) {
                ForEach(Self.keys, id: \.self) { k in
                    let on = k == value, orig = k == original
                    Button { value = k } label: {
                        keyLabel(k, on: on, orig: orig)
                            .background(on ? PLColor.accentFill : PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay { if !on { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(orig ? PLColor.accent : PLColor.borderSubtle, lineWidth: orig ? 1.5 : 1) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PLPressStyle(scale: PLLayout.pressScale, dims: false))
                    .accessibilityLabel(orig ? String(localized: "\(k), chart key") : k)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            PLFitRow(spacing: PLSpace.s4) {
                step("minus", "½ step down") { value = Self.keys[(i + 11) % 12] }
                step("rotate-ccw", "Chart", tint: true) { value = original }.disabled(value == original)
                step("plus", "½ step up") { value = Self.keys[(i + 1) % 12] }
            }
            if let recording {
                Button { value = recording } label: {
                    Text("Play in \(recording)").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.textOnAccent)
                        .frame(maxWidth: .infinity, minHeight: PLLayout.hitMin)
                        .background(PLColor.accentFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PLPressStyle(scale: PLLayout.pressScale))
                .disabled(value == recording)
                .opacity(value == recording ? 0.5 : 1)
                .accessibilityLabel("Play in \(recording), the original key")
                .accessibilityIdentifier("key-play-in-original")
            }
        }
    }

    private func step(_ icon: String, _ label: String, tint: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                PLIcon(name: icon, size: 16, color: tint ? PLColor.accent : PLColor.textPrimary)
                Text(icon == "rotate-ccw" ? "Chart" : "½ step").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(tint ? PLColor.accent : PLColor.textPrimary)
            }
            .frame(maxWidth: .infinity, minHeight: PLLayout.hitMin)
            .background(PLColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(scale: PLLayout.pressScale))
        .accessibilityLabel(plLocalizedString(label))
    }
}

// MARK: Beat lights

struct PLBeatLights: View {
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
                    .fill(on ? (first ? PLColor.palette("dawn-400") : PLColor.accent) : PLColor.borderStrong)
                    .frame(width: first ? size * 2 : size, height: size)
                    .overlay { if on { Capsule().stroke(first ? PLColor.palette("dawn-400").opacity(0.25) : PLColor.focusRing, lineWidth: 3) } }
                    .animation(on ? nil : .easeOut(duration: PLMotion.beatFade), value: on)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Metronome bar

struct PLMetronomeBar: View {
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
        VStack(spacing: PLSpace.s4) {
            HStack(spacing: 10) {
                Button(action: onToggle) {
                    PLIcon(name: playing ? "pause" : "play", size: 22, color: PLColor.textOnAccent).frame(width: 48, height: 48)
                        .background(PLColor.accentFill, in: Circle()).plShadow(.accent)
                        .frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                }
                .buttonStyle(PLPressStyle(scale: 0.94, dims: false))
                .accessibilityLabel(playing ? "Stop click" : "Start click")
                VStack(alignment: .leading, spacing: 6) {
                    PLBeatLights(beats: Meter(time: time).lights, current: playing ? beat : -1, size: 9, group: Meter(time: time).lightGroup)
                    Text(countIn ? "Count-in…" : personal ? "Practising at \(bpm), team tempo \(teamBpm ?? bpm)" : "\(time) · team tempo")
                        .plText(.caption, color: personal ? PLColor.warningSoftText : PLColor.textSecondary).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                small("minus", "Slower") { bpm -= 1 }
                VStack(spacing: 0) {
                    Text("\(bpm)").font(PLFont.sans(700, 20, relativeTo: .title3)).monospacedDigit().foregroundStyle(PLColor.textPrimary)
                    Text("BPM").font(PLFont.sans(600, 9, relativeTo: .caption)).tracking(0.5).foregroundStyle(PLColor.textSecondary)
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
        .padding(PLSpace.s5 - 2)
        .plGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func small(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PLIcon(name: icon, size: 15, color: PLColor.textPrimary).frame(width: 32, height: 32).background(PLColor.surfaceSunken, in: Circle())
                .frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(scale: 0.94)).accessibilityLabel(plLocalizedString(label))
    }

    private func pill(_ text: String, icon: String? = nil, on: Bool = false, warn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { PLIcon(name: icon, size: 14, color: on ? PLColor.accentSoftText : PLColor.textPrimary) }
                plLocalized(text).font(PLFont.sans(600, 13, relativeTo: .footnote))
            }
            .foregroundStyle(warn ? PLColor.warningSoftText : on ? PLColor.accentSoftText : PLColor.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(warn ? PLColor.warningSoft : on ? PLColor.accentSoft : PLColor.surfaceSunken, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(scale: PLLayout.pressScale))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Tempo panel

func plTempoName(_ bpm: Int) -> String {
    let names: [(Int, String)] = [(40, "Grave"), (60, "Largo"), (66, "Larghetto"), (76, "Adagio"), (108, "Andante"), (120, "Moderato"), (156, "Allegro"), (176, "Vivace"), (200, "Presto"), (999, "Prestissimo")]
    return names.first { bpm < $0.0 }?.1 ?? "Prestissimo"
}

struct PLTempoPanel: View {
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
        VStack(spacing: large ? PLSpace.s6 : PLSpace.s5 - 2) {
            if let title {
                VStack(alignment: .leading, spacing: 2) {
                    PLWholeWords(title).font(PLFont.sans(700, large ? 24 : 18, relativeTo: .title2)).foregroundStyle(PLColor.textPrimary).lineLimit(2)
                    if let feel { PLWholeWords(feel).plText(.footnote, color: PLColor.textSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            PLTempoBeats(beats: meter.lights, current: playing ? beat : -1, large: large, group: meter.lightGroup)
            HStack(spacing: PLSpace.s5) {
                if !locked { round("minus", "Slower", large ? 52 : 40) { bpm -= 1 } }
                VStack(spacing: 4) {
                    Text("\(bpm)").font(PLFont.sans(700, large ? 72 : 48, relativeTo: .largeTitle)).monospacedDigit().tracking(-1.5)
                        .foregroundStyle(personal ? PLColor.warningSoftText : PLColor.textPrimary).minimumScaleFactor(0.5).lineLimit(1)
                    if !wordsUnder { tempoWords }
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .combine).accessibilityLabel(wordsUnder ? "\(bpm) beats per minute" : "\(bpm) beats per minute, \(plTempoName(bpm))")
                if !locked { round("plus", "Faster", large ? 52 : 40) { bpm += 1 } }
            }
            if wordsUnder { tempoWords.accessibilityLabel(plTempoName(bpm)) }
            chipRow {
                chip(time)
                if let subdivision { chip(subdivision) }
                if let countIn, countIn > 0 { chip(String(localized: "\(countIn)-bar count-in")) }
                if personal, let teamBpm { chip(String(localized: "Team tempo \(teamBpm)"), warn: true) }
            }
            if personal && !locked, let teamBpm {
                teamRow {
                    wide(String(localized: "Back to \(teamBpm)"), tint: false) { bpm = teamBpm }
                    if let onSaveTeam { wide(String(localized: "Save \(bpm) for team"), tint: true, action: onSaveTeam) }
                }
            }
            transport
            if let nextLabel { PLWholeWords(String(localized: "Next: \(nextLabel)")).plText(.footnote, color: PLColor.textSecondary).multilineTextAlignment(.center) }
        }
        .padding(large ? 20 : 14)
        .background(PLColor.surfaceRaised, in: RoundedRectangle(cornerRadius: large ? 28 : 24, style: .continuous))
        .plShadow(.raised)
    }

    // At the accessibility text sizes the panel keeps every word whole on an iPhone (PREB-53): the tempo's words take the panel's width under
    // the number and its buttons, the chips and the team buttons go onto more lines, and Tap goes under the other buttons where it does not fit beside them.
    private var wordsUnder: Bool { typeSize.isAccessibilitySize }
    private var chipRow: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(PLFlowLayout(spacing: 6, lineSpacing: 6, centersLines: true)) : AnyLayout(HStackLayout(spacing: 6)) }
    private var teamRow: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(PLFitRow(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6)) }

    private var tempoWords: some View {
        PLWholeWords(String(localized: "BPM · \(plTempoName(bpm))")).font(PLFont.sans(600, 11, relativeTo: .caption)).tracking(1.1).textCase(.uppercase).foregroundStyle(PLColor.textSecondary)
    }

    @ViewBuilder private var transport: some View {
        let spacing = large ? 18 : PLSpace.s5
        if typeSize.isAccessibilitySize {
            PLBesideOrUnder(spacing: spacing, underSpacing: PLSpace.s3, underAlignment: .center) {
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
                PLWholeWords("Tap").font(PLFont.sans(600, 15, relativeTo: .body)).foregroundStyle(PLColor.textPrimary).padding(.horizontal, 18)
                    .frame(minHeight: large ? 52 : 44).background(PLColor.surfaceSunken, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(PLPressStyle()).accessibilityLabel("Tap tempo")
        }
    }

    private var playButton: some View {
        Button(action: onToggle) {
            PLIcon(name: playing ? "square" : "play", size: (large ? 76 : 56) * 0.42, color: PLColor.textOnAccent)
                .frame(width: large ? 76 : 56, height: large ? 76 : 56).background(PLColor.accentFill, in: Circle()).plShadow(.accent)
        }
        .buttonStyle(PLPressStyle(scale: 0.94, dims: false)).accessibilityLabel(playing ? "Stop click" : "Start click")
    }

    private func round(_ icon: String, _ label: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PLIcon(name: icon, size: (size * 0.42).rounded(), color: PLColor.textPrimary).frame(width: size, height: size)
                .background(PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(scale: 0.94)).accessibilityLabel(plLocalizedString(label))
    }

    private func chip(_ text: String, warn: Bool = false) -> some View {
        PLWholeWords(text).font(PLFont.sans(600, 12, relativeTo: .caption)).foregroundStyle(warn ? PLColor.warningSoftText : PLColor.textSecondary)
            .padding(.horizontal, 10).frame(minHeight: 26).background(warn ? PLColor.warningSoft : PLColor.surfaceSunken, in: Capsule())
    }

    private func wide(_ text: String, tint: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PLWholeWords(text).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(tint ? PLColor.accentSoftText : PLColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 36).background(tint ? PLColor.accentSoft : PLColor.surfaceSunken, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle())
    }
}

/// The tempo panel's beat blocks: beat 1 has a gold top edge, and the beat sounding lights, gold on beat 1.
struct PLTempoBeats: View {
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
                    .fill(on ? (first ? PLColor.palette("dawn-400") : PLColor.accent) : PLColor.surfaceSunken)
                    .overlay(alignment: .top) { if first && !on { UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius).fill(PLColor.palette("dawn-400")).frame(height: 3) } }
                    .frame(height: large ? 34 : 22)
                    .animation(on ? nil : .easeOut(duration: PLMotion.beatFade), value: on)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Ready check

struct PLReadyCheck: View {
    @Binding var ready: Bool
    var showsLabel = true
    var large = false

    var body: some View {
        let h: CGFloat = large ? 56 : 44
        Button { ready.toggle() } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(ready ? PLColor.ready : PLColor.surfaceCard)
                    if !ready { Circle().strokeBorder(PLColor.palette("linen-400"), lineWidth: 1.5) }
                    if ready { PLIcon(name: "check", size: (h - 16) * 0.55, color: .white) }
                }
                .frame(width: h - 16, height: h - 16)
                .scaleEffect(ready ? 1 : 0.92)
                if showsLabel { Text(ready ? "Ready" : "Mark ready").font(PLFont.sans(600, 16, relativeTo: .body)).foregroundStyle(ready ? PLColor.accentSoftText : PLColor.textPrimary) }
            }
            .padding(.leading, 8).padding(.trailing, showsLabel ? 18 : 8)
            .frame(minHeight: h)
            .background(ready ? PLColor.accentSoft : PLColor.surfaceSunken, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .plAnimation(PLMotion.spring, value: ready)
        .accessibilityLabel(showsLabel ? (ready ? "Ready" : "Mark ready") : "Ready for Sunday")
        .accessibilityAddTraits(ready ? .isSelected : [])
    }
}
