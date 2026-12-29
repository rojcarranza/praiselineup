import Domain
import PracticeAudio
import SwiftUI

/// The card's top row: what is being tuned and in which tuning, opening the picker.
struct TunerPickerRow: View {
    let tuner: Tuner
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(tuner.kind.title).font(PLFont.sans(600, 17, relativeTo: .headline)).foregroundStyle(PLColor.textPrimary)
                    Text(TunerPickerRow.subtitle(tuner)).plText(.footnote, color: PLColor.textSecondary)
                }
                .multilineTextAlignment(.leading)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(PLColor.textTertiary)
            }
            .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(tuner.kind.title), \(TunerPickerRow.subtitle(tuner))"))
        .accessibilityHint("Choose the instrument and tuning")
        .accessibilityIdentifier("tuner-instrument")
    }

    static func subtitle(_ tuner: Tuner) -> String {
        let hertz = String(localized: "A4 = \(Int(tuner.referenceA)) Hz")
        return "\(tuner.tuning.displayName) · \(hertz)"
    }
}

/// The finish sound's switch: a speaker with waves is on, one with a cross is off. It changes the sound alone, never the tap or the pictures.
struct TunerSoundButton: View {
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            // Both are laid out and one is seen, so the button keeps its width.
            ZStack(alignment: .leading) {
                Image(systemName: "speaker.wave.2").opacity(isOn ? 1 : 0)
                // SF Symbols has a speaker with a stroke through it and none with the design's cross.
                HStack(spacing: 1) {
                    Image(systemName: "speaker")
                    Image(systemName: "xmark").imageScale(.small).fontWeight(.bold)
                }
                .opacity(isOn ? 0 : 1)
            }
            .font(PLFont.sans(500, 18, relativeTo: .body))
            .foregroundStyle(isOn ? PLColor.textPrimary : PLColor.textSecondary)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tuner sound")
        .accessibilityValue(isOn ? Text("On") : Text("Off"))
        .accessibilityIdentifier("tuner-sound")
    }
}

/// Auto, or the picked string by name, in a button of one width so nothing beside it moves. A menu with Auto and Strum all strings; while the
/// strum check shows, an Auto and Strum switch takes its place.
struct TunerModeControl: View {
    let tuner: Tuner
    let round: TuningRound
    let auto: () -> Void
    let strum: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var name: String? { round.modeString.map { TunerWords.sentenceName($0, tuning: tuner.tuning) } }

    var body: some View {
        if tuner.strum.isOpen {
            HStack(spacing: 0) {
                segment("Auto", on: false, id: "tuner-auto") { tuner.closeStrum() }
                segment("Strum", on: true, id: "tuner-strum") {}
            }
            .padding(.horizontal, 3).background(PLColor.surfaceSunken, in: Capsule())
        } else if tuner.tuning.isChromatic {
            pill.accessibilityElement(children: .ignore).accessibilityLabel("Tuner mode").accessibilityValue("Auto").accessibilityIdentifier("tuner-auto")
        } else {
            Menu {
                Button(action: auto) {
                    if name == nil { Label("Auto", systemImage: "checkmark") } else { Text("Auto") }
                }
                .accessibilityIdentifier("tuner-auto-item")
                Button(action: strum) { Label("Strum all strings", systemImage: "guitars") }
                    .accessibilityIdentifier("tuner-strum-open")
            } label: {
                pill
            }
            .accessibilityLabel("Tuner mode")
            .accessibilityValue(name ?? String(localized: "Auto"))
            .accessibilityHint("Listens for any string, or checks all strings in one strum")
            .accessibilityIdentifier("tuner-auto")
        }
    }

    private var pill: some View {
        HStack(spacing: 5) {
            if name != nil { Image(systemName: "pin").font(PLFont.sans(700, 12, relativeTo: .footnote)) }
            if let name {
                PLFont.sansText(name, 600, 14, relativeTo: .footnote, typeSize: typeSize)
            } else {
                Text("Auto").font(PLFont.sans(600, 14, relativeTo: .footnote))
            }
            if !tuner.tuning.isChromatic { Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)) }
        }
        .lineLimit(1)
        .foregroundStyle(name == nil ? PLColor.textOnAccent : PLColor.accentSoftText)
        .padding(.horizontal, 10).padding(.vertical, 6).frame(minWidth: 118, minHeight: 32)
        .background(name == nil ? PLColor.accentFill : PLColor.accentSoft, in: Capsule())
        .overlay { if name != nil { Capsule().strokeBorder(PLColor.accent, lineWidth: 1.5) } }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func segment(_ title: LocalizedStringKey, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(PLFont.sans(600, 13, relativeTo: .footnote)).lineLimit(1).fixedSize()
                .foregroundStyle(on ? PLColor.textOnAccent : PLColor.textSecondary)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background { Capsule().fill(on ? PLColor.accentFill : Color.clear).frame(height: 38) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

/// Each string of the tuning with how far it sat in the last strum, after "Strum all strings".
struct StrumResultsView: View {
    let tuner: Tuner
    let pick: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let results: [StringStrum]? = { if case .result(let r) = tuner.strum { return r } else { return nil } }()
        VStack(spacing: 6) {
            ForEach(0..<tuner.tuning.stringCount, id: \.self) { i in
                row(i, results?[safe: i])
            }
            if results == nil {
                Text("Strum all strings once. Let them ring.").plText(.subhead, color: PLColor.textSecondary).frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tuner-strum-results")
    }

    private func row(_ index: Int, _ strum: StringStrum?) -> some View {
        let tuning = tuner.tuning
        let cents = strum?.cents
        let inTune = strum?.isInTune == true
        let word: String = {
            guard let strum else { return "–" }
            guard let cents else { return String(localized: "Not heard") }
            if inTune { return String(localized: "In tune") }
            let count = Int(abs(cents).rounded())
            return cents < 0 ? String(localized: "−\(count) flat") : String(localized: "+\(count) sharp")
        }()
        let spoken: String = {
            let peg = tuning.pegName(ofString: index)
            guard let strum else { return String(localized: "\(peg) string, waiting for a strum") }
            guard let cents else { return String(localized: "\(peg) string, not heard") }
            if inTune { return String(localized: "\(peg) string, in tune") }
            let count = Int(abs(cents).rounded())
            return cents < 0 ? String(localized: "\(peg) string, \(count) cents flat") : String(localized: "\(peg) string, \(count) cents sharp")
        }()
        return Button {
            pick(index)
        } label: {
            let large = typeSize.isAccessibilitySize
            let letter = PLFont.sansText(tuning.noteName(ofString: index), 700, 15, relativeTo: .subheadline, typeSize: typeSize)
                .foregroundStyle(inTune ? PLColor.textOnAccent : PLColor.textPrimary)
                .frame(width: 44, height: 44).background(inTune ? PLColor.accentFill : PLColor.surfaceSunken, in: Circle())
            let bar = GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(PLColor.surfaceSunken).frame(height: 8)
                    Capsule().fill(PLColor.accentSoft).frame(width: w * 0.08, height: 8).offset(x: w * 0.46)
                    if let cents {
                        Capsule().fill(inTune ? PLColor.accent : TunerStrumColor.off).frame(width: 4, height: 16)
                            .offset(x: w * (0.5 + max(-50, min(50, cents)) / 100) - 2)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 44)
            let wordText = Text(word).font(PLFont.sans(600, 14, relativeTo: .footnote)).monospacedDigit()
                .foregroundStyle(strum?.cents == nil ? PLColor.textTertiary : (inTune ? PLColor.accent : PLColor.warningSoftText))
            if large {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 12) {
                        letter
                        wordText.fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    bar
                }
                .contentShape(Rectangle())
            } else {
                HStack(spacing: 12) {
                    letter
                    bar
                    wordText.frame(width: 92, alignment: .trailing)
                }
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint("Tunes this string, then goes on to the next")
        .accessibilityIdentifier("tuner-strum-\(index)")
    }
}

extension Array {
    fileprivate subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

// MARK: The sheet

/// The picker: a headstock choice for a guitar, one row per instrument with its strings, then the instrument's tunings; the reference pitch; and Hear the note.
struct TunerPickerSheet: View {
    let tuner: Tuner
    let close: () -> Void
    @State private var browsing: TunerKind?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PLSheetContent(title: browsing?.title ?? String(localized: "Select tuning"), onClose: close) {
            if let browsing { tunings(of: browsing) } else { instruments }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tuner-picker")
    }

    // Instruments

    private var instruments: some View {
        VStack(alignment: .leading, spacing: PLSpace.s5) {
            HStack(spacing: 10) {
                ForEach([TunerKind.acousticGuitar, .electricGuitar]) { kind in headstockTile(kind) }
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 0) {
                ForEach(TunerKind.allCases) { kind in
                    instrumentRow(kind)
                    if kind != TunerKind.allCases.last { Divider() }
                }
            }
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
            referencePitch
        }
    }

    private func headstockTile(_ kind: TunerKind) -> some View {
        let on = tuner.kind == kind
        let layout = kind.headstock ?? .threePlusThree
        return Button {
            tuner.choose(kind, tuning: tuner.kind.instrument == .guitar ? tuner.tuning : nil)
        } label: {
            VStack(spacing: 4) {
                HeadstockThumbnail(layout: layout).frame(height: 70)
                Text(layout == .threePlusThree ? "Acoustic 3+3" : "Electric 6-in-line").font(PLFont.sans(500, 13, relativeTo: .footnote)).foregroundStyle(
                    on ? PLColor.textPrimary : PLColor.textSecondary
                )
                .multilineTextAlignment(.center)
            }
            .padding(.vertical, 8).padding(.horizontal, 4).frame(maxWidth: 150, minHeight: 44)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).stroke(on ? PLColor.accent : PLColor.borderSubtle, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: kind.title))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("tuner-headstock-\(kind.rawValue)")
    }

    private func instrumentRow(_ kind: TunerKind) -> some View {
        let tuning = kind == tuner.kind ? tuner.tuning : kind.standardTuning
        let current = kind == tuner.kind
        return Button {
            if kind == .chromatic {
                tuner.choose(kind)
                close()
            } else {
                browsing = kind
            }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(kind.title).font(PLFont.sans(600, 17, relativeTo: .headline)).foregroundStyle(PLColor.textPrimary)
                    if kind == .chromatic {
                        Text("Names any note you play").plText(.footnote, color: PLColor.textSecondary)
                    } else {
                        Text(tuning.displayName).plText(.footnote, color: PLColor.textSecondary)
                        StringChips(tuning: tuning)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if current {
                    Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(PLColor.accent)
                } else if kind.tunings.count > 1 {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(PLColor.textTertiary)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 56)
            .background(current ? PLColor.accentSoft : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(kind.title), \(kind == .chromatic ? String(localized: "names any note") : tuning.displayName)"))
        .accessibilityValue(current ? "Selected" : "")
        .accessibilityIdentifier("tuner-kind-\(kind.rawValue)")
    }

    private var referencePitch: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Reference pitch").font(PLFont.sans(600, 17, relativeTo: .headline)).foregroundStyle(PLColor.textPrimary)
                Text("For a piano or organ off the usual pitch").plText(.footnote, color: PLColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                stepButton("minus", label: "Lower A4 by 1 hertz", id: "tuner-reference-minus", enabled: tuner.referenceA > TunerReference.range.lowerBound) {
                    tuner.setReferenceA(tuner.referenceA - 1)
                }
                Button {
                    tuner.setReferenceA(TunerReference.standard)
                } label: {
                    Text("\(Int(tuner.referenceA)) Hz").font(PLFont.sans(700, 20, relativeTo: .title3)).monospacedDigit().foregroundStyle(PLColor.textPrimary)
                        .frame(minWidth: 76, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: String(localized: "A4 is \(Int(tuner.referenceA)) hertz")))
                .accessibilityHint("Resets to 440 hertz")
                .accessibilityIdentifier("tuner-reference-value")
                stepButton("plus", label: "Raise A4 by 1 hertz", id: "tuner-reference-plus", enabled: tuner.referenceA < TunerReference.range.upperBound) {
                    tuner.setReferenceA(tuner.referenceA + 1)
                }
            }
        }
        .padding(14).background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
    }

    private func stepButton(_ symbol: String, label: LocalizedStringKey, id: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(PLColor.textPrimary)
                .frame(width: 44, height: 44).background(PLColor.surfaceSunken, in: Circle())
                .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain).disabled(!enabled)
        .accessibilityLabel(label).accessibilityIdentifier(id)
    }

    // Tunings of one instrument

    private func tunings(of kind: TunerKind) -> some View {
        VStack(alignment: .leading, spacing: PLSpace.s5) {
            Button {
                browsing = nil
            } label: {
                Label("Instruments", systemImage: "chevron.left").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.accent).frame(
                    minHeight: 44, alignment: .leading
                ).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("Instruments").accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("tuner-picker-back")
            VStack(spacing: 0) {
                ForEach(kind.tunings) { tuning in
                    let current = kind == tuner.kind && tuning == tuner.tuning
                    Button {
                        tuner.choose(kind, tuning: tuning)
                        close()
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(tuning.displayName).font(PLFont.sans(600, 17, relativeTo: .headline)).foregroundStyle(PLColor.textPrimary)
                                StringChips(tuning: tuning)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if current { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(PLColor.accent) }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 56)
                        .background(current ? PLColor.accentSoft : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        Text(verbatim: "\(tuning.displayName), \(tuning.notes.indices.map { StringChips.spoken(tuning, $0) }.joined(separator: ", "))")
                    )
                    .accessibilityValue(current ? "Selected" : "")
                    .accessibilityIdentifier("tuner-tuning-\(tuning.id)")
                    if tuning != kind.tunings.last { Divider() }
                }
            }
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
            hearNote(kind)
        }
    }

    /// A speaker per string of the tuning in use, for tuning by ear. Shown on the instrument being tuned: the tuner plays what it is set to.
    @ViewBuilder
    private func hearNote(_ kind: TunerKind) -> some View {
        if kind.instrument == tuner.kind.instrument {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Hear the note").font(PLFont.sans(600, 17, relativeTo: .headline)).foregroundStyle(PLColor.textPrimary)
                    Spacer()
                    Text("Tap a string").plText(.footnote, color: PLColor.textSecondary)
                }
                FlowLayout(spacing: 8) {
                    ForEach(0..<tuner.tuning.stringCount, id: \.self) { i in
                        let playing = tuner.playingString == i
                        Button {
                            tuner.playNote(ofString: i)
                        } label: {
                            HStack(spacing: 4) {
                                PLFont.sansText(tuner.tuning.noteName(ofString: i), 700, 16, relativeTo: .subheadline, typeSize: typeSize)
                                if playing { Image(systemName: "speaker.wave.2.fill").font(.system(size: 12)) }
                            }
                            .foregroundStyle(playing ? PLColor.textOnAccent : PLColor.textPrimary)
                            .frame(minWidth: 44, minHeight: 44).padding(.horizontal, playing ? 8 : 0)
                            .background(playing ? PLColor.accentFill : PLColor.surfaceSunken, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: String(localized: "Play \(StringChips.spoken(tuner.tuning, i))")))
                        .accessibilityAddTraits(playing ? .isSelected : [])
                        .accessibilityIdentifier("tuner-hear-\(i)")
                    }
                }
                Text(
                    tuner.playingString.map { String(localized: "Playing \(StringChips.spoken(tuner.tuning, $0)). Listening is paused until it stops.") }
                        ?? String(localized: "Tap a string to hear it. Listening pauses while it plays.")
                )
                .plText(.footnote, color: PLColor.textSecondary)
            }
            .padding(14).background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
        } else {
            Text("Choose a tuning to hear its strings.").plText(.footnote, color: PLColor.textSecondary)
        }
    }
}

/// A tuning's strings as small chips, each a note with its octave (E2 A2 D3 G3 B3 E4).
struct StringChips: View {
    let tuning: Tuning
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(tuning.notes.indices, id: \.self) { i in
                (PLFont.sansText(tuning.noteName(ofString: i), 600, 13, relativeTo: .footnote, typeSize: typeSize)
                    + Text("\(tuning.octave(ofString: i))").font(PLFont.sans(500, 10, relativeTo: .caption2)))
                    .font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textPrimary)
                    .frame(minWidth: 34, minHeight: 26).padding(.horizontal, 4)
                    .background(PLColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }

    /// "low E2" is not said; a string is its name and octave, so two E strings are told apart.
    static func spoken(_ tuning: Tuning, _ index: Int) -> String { "\(tuning.noteName(ofString: index)) \(tuning.octave(ofString: index))" }
}

/// Rows of items that wrap, so chips take a second line at the largest text sizes.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let laid = arrange(width: bounds.width, subviews: subviews)
        for (subview, origin) in zip(subviews, laid.origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + rowHeight), origins)
    }
}

/// A small drawing of how the pegs sit, for the headstock choice. Decorative: the choice's words carry its meaning.
struct HeadstockThumbnail: View {
    let layout: HeadstockLayout

    var body: some View {
        Canvas { ctx, size in
            let line = PLColor.borderStrong
            let scale = min(size.width / 120, size.height / 100)
            let ox = (size.width - 120 * scale) / 2
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * scale, y: y * scale) }
            var body = Path()
            if layout == .threePlusThree {
                body.move(to: p(36, 6))
                body.addQuadCurve(to: p(84, 6), control: p(60, 0))
                body.addLine(to: p(92, 66))
                body.addLine(to: p(80, 94))
                body.addLine(to: p(40, 94))
                body.addLine(to: p(28, 66))
            } else {
                body.move(to: p(48, 6))
                body.addQuadCurve(to: p(74, 8), control: p(62, 0))
                body.addLine(to: p(70, 94))
                body.addLine(to: p(52, 94))
                body.addLine(to: p(46, 40))
            }
            body.closeSubpath()
            ctx.fill(body, with: .color(PLColor.surfaceSunken))
            ctx.stroke(body, with: .color(line), lineWidth: 1.5)
            let rows = layout == .threePlusThree ? 3 : 6
            for r in 0..<rows {
                let y: CGFloat = layout == .threePlusThree ? 22 + CGFloat(r) * 26 : 14 + CGFloat(r) * 14
                if layout == .threePlusThree {
                    for left in [true, false] {
                        let x: CGFloat = left ? 30 : 90
                        ctx.fill(
                            Path(
                                roundedRect: CGRect(x: ox + (left ? 6 : 90) * scale, y: (y - 3) * scale, width: 24 * scale, height: 6 * scale), cornerRadius: 3),
                            with: .color(line))
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: ox + (x - 4) * scale, y: (y - 4) * scale, width: 8 * scale, height: 8 * scale)),
                            with: .color(PLColor.surfaceCard))
                    }
                } else {
                    ctx.fill(
                        Path(roundedRect: CGRect(x: ox + 24 * scale, y: (y - 2.5) * scale, width: 26 * scale, height: 5 * scale), cornerRadius: 2.5),
                        with: .color(line))
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: ox + 50 * scale, y: (y - 3.5) * scale, width: 7 * scale, height: 7 * scale)),
                        with: .color(PLColor.surfaceCard))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
