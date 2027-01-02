import ChordDiagrams
import ChordKit
import Domain
import SwiftUI

/// Key: the 12 keys, half steps and Original. A key is "Just for me" and leaves the team key untouched; a leader opening a setlist
/// song can instead pick "For the team", which updates the setlist like the setlist editor does (PRD 6.1 C).
struct KeySheet: View {
    enum Scope: String { case me, team }

    let song: Song
    let isBand: Bool
    @Binding var key: String
    /// Set for a leader on a setlist song: sets the team's key for this date.
    var onTeamKey: ((String) -> Void)?
    /// The key the song is written in the library, which "For the team" marks as the chart's and goes back to.
    var libraryKey: String?
    var onClose: () -> Void
    @State private var scope = Scope.me
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PLSheetContent(title: "Key", onClose: onClose) {
            if onTeamKey != nil {
                PLSegmentedControl(
                    options: [PLOption(value: Scope.team, label: isBand ? "For the band" : "For the team"), PLOption(value: Scope.me, label: "Just for me")],
                    selection: $scope
                )
                .padding(.bottom, 14).accessibilityIdentifier("key-scope")
            }
            PLKeyPicker(
                value: Binding(
                    get: { scope == .team ? song.key : key },
                    set: { k in if scope == .team, let onTeamKey { onTeamKey(k) } else { key = k } }),
                original: scope == .team ? libraryKey ?? song.key : song.key, recording: song.originalKey)
            PLFont.sansText(scopeNote, .footnote, typeSize: typeSize)
                .plText(.footnote, color: PLColor.textSecondary)
                .padding(.top, 14).padding(.horizontal, 4)
            if let original = song.originalKey {
                PLFont.sansText(String(localized: "The original recording is in \(original)."), .footnote, typeSize: typeSize)
                    .plText(.footnote, color: PLColor.textSecondary).padding(.top, 4).padding(.horizontal, 4)
            }
        }
    }

    private var scopeNote: String {
        if scope == .team { return String(localized: "Everyone playing this date gets this key.") }
        return isBand
            ? String(localized: "Just for you. The band still plays in \(song.key).") : String(localized: "Just for you. The team still plays in \(song.key).")
    }
}

/// Capo: fret 0 to 11, with what the shapes are and what they sound like.
struct CapoSheet: View {
    let key: String
    @Binding var capo: Int
    var onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PLSheetContent(title: "Capo", onClose: onClose) {
            VStack(spacing: 16) {
                PLStepper(value: $capo, caption: "fret", range: 0...11, size: 44)
                PLCard(variant: .tint) {
                    PLFont.sansText(capoDescription(key: key, capo: capo), .callout, typeSize: typeSize).plText(.callout, color: PLColor.accentSoftText)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 4)
        }
    }
}

/// Display: A−/A+ (which turns Fit to screen off for this song), columns, Fit to screen, Lyrics only and Show notes.
struct DisplaySheet: View {
    let songID: String
    /// The key the chart shows, which with the capo and Lyrics only names the view a drawing belongs to.
    let key: String
    /// The size the chart draws at, which stops short of the one set here when a word would not fit its column.
    let size: Int
    /// The largest size that keeps every word narrower than its column here.
    let largest: Int
    let lyricsOnly: Bool
    /// The lineup song a leader may share this view's drawing on (PLS-110); nil for everyone else, and before the lineup is on the server.
    var shareLineupSongID: String?
    var onClose: () -> Void
    @Environment(Store.self) private var store
    @Environment(DisplaySettings.self) private var settings

    private var prefs: SongPrefs { store.prefs(songID) }
    private var smallest: Int { settings.smallestTextSize }

    var body: some View {
        PLSheetContent(title: "Display", onClose: onClose) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    PLIconButton(icon: "a-arrow-down", variant: .secondary, label: "Smaller text") { step(-2) }.disabled(size <= smallest)
                    Text("\(size) pt").plText(.headline).frame(maxWidth: .infinity).accessibilityLabel("\(size) points")
                    PLIconButton(icon: "a-arrow-up", variant: .secondary, label: "Bigger text") { step(2) }.disabled(size >= largest)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Columns").plText(.footnote, color: PLColor.textSecondary)
                    PLSegmentedControl(
                        ["Auto", "1", "2"],
                        selection: Binding(
                            get: { prefs.columns == 0 ? "Auto" : "\(prefs.columns)" },
                            set: { v in store.update(songID) { $0.columns = Int(v) ?? 0 } }))
                }
                PLListGroup(inset: false) {
                    PLListRow(title: "Fit to screen") {
                        PLSwitch(isOn: Binding(get: { prefs.fit }, set: { v in store.update(songID) { $0.fit = v } }), label: "Fit to screen")
                    }
                    PLListRow(title: "Lyrics only") {
                        PLSwitch(isOn: Binding(get: { lyricsOnlyNow }, set: { v in store.update(songID) { $0.lyricsOnly = v } }), label: "Lyrics only")
                    }
                    PLListRow(title: "Chord diagrams") {
                        PLSwitch(
                            isOn: Binding(get: { prefs.showDiagrams }, set: { v in store.update(songID) { $0.showDiagrams = v } }),
                            label: "Chord diagrams")
                    }
                    // Song order (PLS-750) is one switch for every song on this device, unlike the rows around it, which are this song's.
                    PLListRow(title: "Song order", subtitle: String(localized: "On every song")) {
                        PLSwitch(isOn: Binding(get: { settings.showSongOrder }, set: { settings.showSongOrder = $0 }), label: "Song order")
                    }
                    PLListRow(title: "Nashville numbers") {
                        PLSwitch(
                            isOn: Binding(get: { prefs.nashville }, set: { v in store.update(songID) { $0.nashville = v } }),
                            label: "Nashville numbers")
                    }
                    PLListRow(title: "Show notes") {
                        PLSwitch(isOn: Binding(get: { prefs.showNotes }, set: { v in store.update(songID) { $0.showNotes = v } }), label: "Show notes")
                    }
                    // The leader's drawing in this view goes to everyone on this Sunday's team, who see it under their own ink (PLS-110).
                    if let shareLineupSongID, let drawn = store.ink(songID, key: key, capo: prefs.capo, lyricsOnly: lyricsOnlyNow), !drawn.groups.isEmpty {
                        let title = store.words.isBand ? String(localized: "Share drawing with the band") : String(localized: "Share drawing with the team")
                        PLListRow(
                            title: title,
                            subtitle: store.words.isBand
                                ? String(localized: "Everyone playing this gig sees it") : String(localized: "Everyone playing this Sunday sees it")
                        ) {
                            PLSwitch(
                                isOn: Binding(
                                    get: { drawn.shared == true },
                                    set: { v in
                                        store.setInkShared(
                                            v, for: songID, key: key, capo: prefs.capo, lyricsOnly: lyricsOnlyNow, lineupSongID: shareLineupSongID)
                                    }),
                                label: title)
                        }
                    }
                }
            }
        }
    }

    private var lyricsOnlyNow: Bool { prefs.lyricsOnly ?? lyricsOnly }

    /// A−/A+ sets a fixed size for this song and turns Fit off (tech spec 9), never below the smallest text size, nor above the largest that keeps every word whole.
    private func step(_ by: Int) {
        let new = min(max(size + by, smallest), largest)
        store.update(songID) {
            $0.fit = false
            $0.size = new
        }
    }
}

/// The strip above the chart: one diagram for every chord in the song, spelled for the key and capo this person plays in, first fingering of each,
/// for the instrument chosen in the chord sheet (PLS-332). Tapping one opens the chord sheet for its other fingerings.
struct ChordDiagramStrip: View {
    let names: [String]
    /// The piano has no capo, so it shows each chord as it sounds.
    var sound: CapoSound
    var onTap: (String) -> Void
    @Environment(DisplaySettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Every distinct chord of the chart as this person sees it, in order of first appearance. A chord this person struck out is left out, as the
    /// chart says not to play it; one they play as another, or added, is listed as played. Bars and directions have no chord and are skipped.
    static func names(in sections: [ChartSectionModel], display: ChordDisplay) -> [String] {
        var seen: [String] = []
        for w in written(in: sections) {
            guard let chord = display.chord(for: w) else { continue }
            let name = chord.name()
            if !seen.contains(name) { seen.append(name) }
        }
        return seen
    }

    /// The chart's chords as written, before key or capo, in order.
    static func written(in sections: [ChartSectionModel]) -> [String] {
        sections.flatMap(\.lines).flatMap { line in
            line.segments.filter { $0.mark != .strike }.compactMap(\.chord) + line.added.sorted { $0.key < $1.key }.map(\.value)
        }
    }

    private static func label(_ name: String, sounding: String, on instrument: DiagramInstrument) -> String {
        switch instrument {
        case .guitar: String(localized: "\(name) chord diagram")
        case .ukulele: String(localized: "\(name) ukulele diagram")
        case .piano: String(localized: "\(sounding) piano diagram")
        }
    }

    var body: some View {
        let instrument = settings.diagramInstrument
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(names, id: \.self) { name in
                    let sounding = sound.name(for: name)
                    Button {
                        onTap(name)
                    } label: {
                        if let shape = instrument.shapes?.shapes(forName: name).first {
                            PLChordDiagram(name: name, frets: shape.absoluteFrets, fingers: shape.fingers, baseFret: shape.baseFret, width: 84, compact: true)
                        } else if instrument == .piano, let chord = PianoChord(name: sounding) {
                            PLKeyboardDiagram(name: sounding, chord: chord, width: 126)
                        } else {
                            PLFont.sansText(instrument == .piano ? sounding : name, 700, 20, relativeTo: .title3, typeSize: typeSize)
                                .foregroundStyle(PLColor.chord)
                                .frame(width: instrument == .piano ? 126 : 84, alignment: .top)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Self.label(name, sounding: sounding, on: instrument))
                }
            }
            .padding(.vertical, 4)
        }
        // The strip runs on to the screen's edge, as the tag chips do, so a diagram it has no room for shows there rather than cut at the margin.
        .scrollClipDisabled()
        .frame(height: instrument == .piano ? 104 : 148)
        .accessibilityIdentifier("chord-diagram-strip")
    }
}

extension CapoSound {
    /// What each shape of the chart a person sees sounds as, in their key with their capo.
    @MainActor init(_ song: Song, _ prefs: SongPrefs, _ sections: [ChartSectionModel]) {
        self.init(writtenKey: song.key, key: song.chartKey(prefs), capo: prefs.capo, written: ChordDiagramStrip.written(in: sections))
    }
}

/// Chord: the diagram for the tapped chord on the guitar, ukulele or piano, chosen here and remembered on the device (PLS-332); swipe for other
/// fingerings. Shapes are bundled and the keyboard is worked out from the chord, so this works offline.
struct ChordSheet: View {
    let name: String
    /// With a capo, the piano shows the chord the shape sounds as.
    let sound: CapoSound
    var onClose: () -> Void
    @Environment(DisplaySettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var index = 0

    var body: some View {
        let instrument = settings.diagramInstrument
        let sounding = sound.name(for: name)
        let capo = sound.capo
        // At the accessibility text sizes the switch stacks its three choices, so it goes under the diagram, which opens in view as it did before.
        let switchBelow = typeSize.isAccessibilitySize
        PLSheetContent(title: instrument == .piano ? sounding : (capo > 0 ? String(localized: "\(name) shape") : name), onClose: onClose) {
            VStack(spacing: 10) {
                if !switchBelow { instrumentSwitch }
                if let lookup = instrument.shapes?.lookup(forName: name) {
                    fingerings(lookup)
                } else if let chord = PianoChord(name: sounding) {
                    VStack(spacing: 10) {
                        PLKeyboardDiagram(name: sounding, chord: chord, width: 322, showName: false, showNotes: true)
                        if capo > 0 {
                            PLFont.sansText(String(localized: "Capo \(capo): the \(name) shape sounds as \(sounding)."), .footnote, typeSize: typeSize)
                                .plText(.footnote, color: PLColor.textSecondary)
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(minHeight: Self.pianoHeight)
                    .accessibilityIdentifier("piano-diagram")
                } else {
                    PLFont.sansText(String(localized: "No diagram for \(sounding) yet."), .body, typeSize: typeSize).plText(.body, color: PLColor.textSecondary)
                        .padding(30)
                }
                if switchBelow { instrumentSwitch }
            }
            .frame(maxWidth: .infinity).padding(.bottom, 8)
        }
    }

    private var instrumentSwitch: some View {
        PLSegmentedControl(
            options: DiagramInstrument.allCases.map { PLOption(value: $0, label: $0.rawValue) },
            selection: Binding(
                get: { settings.diagramInstrument },
                set: {
                    settings.diagramInstrument = $0
                    index = 0
                }), compact: true)
    }

    /// The guitar and ukulele drawing is wider, to give each fret row a number beside it, and taller, for the string names and key of fingers under it.
    private static let diagramWidth: CGFloat = 220
    /// One line of the key under the drawing; the key wraps to more lines as the text grows and in Dutch, which is longer, and the page makes room for two (four at the accessibility sizes).
    @ScaledMetric(relativeTo: .footnote) private var keyLine: CGFloat = 17
    /// The guitar and ukulele page is taller than the piano's on purpose, to hold the string names and the key of fingers under the drawing.
    private var fingeringHeight: CGFloat { 198 + keyLine * (typeSize.isAccessibilitySize ? 4 : 2) }
    /// The piano page keeps the height it had before the string names and key of fingers came in.
    private static let pianoHeight: CGFloat = 190

    @ViewBuilder private func fingerings(_ lookup: ChordLookup) -> some View {
        let shapes = lookup.shapes
        if shapes.isEmpty {
            PLFont.sansText(String(localized: "No diagram for \(name) yet."), .body, typeSize: typeSize).plText(.body, color: PLColor.textSecondary).padding(30)
        } else {
            // A chord with no fingering of its own shows a simpler one and says so; a slash chord says, for the fingering in view, whether its
            // bass is in the shape.
            if let note = lookup.notes[min(index, shapes.count - 1)] {
                PLFont.sansText(note, .footnote, typeSize: typeSize).plText(.footnote, color: PLColor.textSecondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("chord-diagram-note")
            }
            TabView(selection: $index) {
                ForEach(Array(shapes.enumerated()), id: \.offset) { i, shape in
                    PLChordDiagram(
                        name: name, frets: shape.absoluteFrets, fingers: shape.fingers, baseFret: shape.baseFret,
                        width: Self.diagramWidth, showName: false
                    )
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: fingeringHeight)
            .accessibilityIdentifier("chord-diagram")
            if shapes.count > 1 {
                HStack(spacing: 6) {
                    ForEach(0..<min(shapes.count, 6), id: \.self) { i in
                        Capsule().fill(i == index ? PLColor.accent : PLColor.borderStrong).frame(width: i == index ? 18 : 6, height: 6)
                    }
                }
                .accessibilityHidden(true)
                Text("Swipe for other fingerings").plText(.footnote, color: PLColor.textSecondary)
            }
        }
    }
}
