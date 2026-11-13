import SwiftUI

/// Key: the 12 keys, half steps and Original. A key is "Just for me" and leaves the team key untouched; a leader opening a setlist
/// song can instead pick "For the team", which updates the setlist like the setlist editor does (PRD 6.1 C).
struct KeySheet: View {
    enum Scope: String { case me, team }

    let song: Song
    @Binding var key: String
    /// Set for a leader on a setlist song: sets the team's key for this date.
    var onTeamKey: ((String) -> Void)?
    /// The key the song is written in the library, which "For the team" marks as the chart's and goes back to.
    var libraryKey: String?
    var onClose: () -> Void
    @State private var scope = Scope.me

    var body: some View {
        PLSheetContent(title: "Key", onClose: onClose) {
            if onTeamKey != nil {
                PLSegmentedControl(options: [PLOption(value: Scope.team, label: "For the team"), PLOption(value: Scope.me, label: "Just for me")],
                                   selection: $scope)
                    .padding(.bottom, 14).accessibilityIdentifier("key-scope")
            }
            PLKeyPicker(value: Binding(get: { scope == .team ? song.key : key },
                                       set: { k in if scope == .team, let onTeamKey { onTeamKey(k) } else { key = k } }),
                        original: scope == .team ? libraryKey ?? song.key : song.key, recording: song.originalKey)
            Text(scope == .team ? "Everyone playing this date gets this key." : "Just for you. The team still plays in \(song.key).")
                .plText(.footnote, color: PLColor.textSecondary)
                .padding(.top, 14).padding(.horizontal, 4)
            if let original = song.originalKey {
                Text("The original recording is in \(original).").plText(.footnote, color: PLColor.textSecondary).padding(.top, 4).padding(.horizontal, 4)
            }
        }
    }
}

/// Capo: fret 0 to 11, with what the shapes are and what they sound like.
struct CapoSheet: View {
    let key: String
    @Binding var capo: Int
    var onClose: () -> Void

    var body: some View {
        PLSheetContent(title: "Capo", onClose: onClose) {
            VStack(spacing: 16) {
                PLStepper(value: $capo, caption: "fret", range: 0...11, size: 44)
                PLCard(variant: .tint) {
                    Text(capoDescription(key: key, capo: capo)).plText(.callout, color: PLColor.accentSoftText)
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
    @Environment(ChurchStore.self) private var store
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
                    PLSegmentedControl(["Auto", "1", "2"], selection: Binding(get: { prefs.columns == 0 ? "Auto" : "\(prefs.columns)" },
                                                                            set: { v in store.update(songID) { $0.columns = Int(v) ?? 0 } }))
                }
                PLListGroup(inset: false) {
                    PLListRow(title: "Fit to screen") { PLSwitch(isOn: Binding(get: { prefs.fit }, set: { v in store.update(songID) { $0.fit = v } }), label: "Fit to screen") }
                    PLListRow(title: "Lyrics only") { PLSwitch(isOn: Binding(get: { lyricsOnlyNow }, set: { v in store.update(songID) { $0.lyricsOnly = v } }), label: "Lyrics only") }
                    PLListRow(title: "Chord diagrams") { PLSwitch(isOn: Binding(get: { prefs.showDiagrams == true }, set: { v in store.update(songID) { $0.showDiagrams = v ? true : nil } }), label: "Chord diagrams") }
                    PLListRow(title: "Show notes") { PLSwitch(isOn: Binding(get: { prefs.showNotes }, set: { v in store.update(songID) { $0.showNotes = v } }), label: "Show notes") }
                    // The leader's drawing in this view goes to everyone on this Sunday's team, who see it under their own ink (PLS-110).
                    if let shareLineupSongID, let drawn = store.ink(songID, key: key, capo: prefs.capo, lyricsOnly: lyricsOnlyNow), !drawn.groups.isEmpty {
                        let title = "Share drawing with the \(store.words.group)"
                        PLListRow(title: title, subtitle: "Everyone playing \(store.words.thisDate) sees it") {
                            PLSwitch(isOn: Binding(get: { drawn.shared == true },
                                                   set: { v in store.setInkShared(v, for: songID, key: key, capo: prefs.capo, lyricsOnly: lyricsOnlyNow, lineupSongID: shareLineupSongID) }),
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
        store.update(songID) { $0.fit = false; $0.size = new }
    }
}

/// The strip above the chart: one diagram for every chord in the song, spelled for the key and capo this person plays in, first fingering of each.
/// Tapping one opens the chord sheet for its other fingerings.
struct ChordDiagramStrip: View {
    let names: [String]
    var onTap: (String) -> Void

    /// Every distinct chord of the chart as this person sees it, in order of first appearance. A chord this person struck out is left out, as the
    /// chart says not to play it; one they play as another, or added, is listed as played. Bars and directions have no chord and are skipped.
    static func names(in sections: [ChartSectionModel], display: ChordDisplay) -> [String] {
        var seen: [String] = []
        for line in sections.flatMap(\.lines) {
            let written = line.segments.filter { $0.mark != .strike }.compactMap(\.chord) + line.added.sorted { $0.key < $1.key }.map(\.value)
            for w in written {
                guard let chord = display.chord(for: w) else { continue }
                let name = chord.name()
                if !seen.contains(name) { seen.append(name) }
            }
        }
        return seen
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(names, id: \.self) { name in
                    Button { onTap(name) } label: {
                        if let shape = ChordShapes.shared.shapes(forName: name).first {
                            PLChordDiagram(name: name, frets: shape.absoluteFrets, fingers: shape.fingers, baseFret: shape.baseFret, barre: shape.barre, width: 84)
                        } else {
                            Text(name).font(PLFont.sans(700, 20, relativeTo: .title3)).foregroundStyle(PLColor.chord).frame(width: 84, alignment: .top)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(name) chord diagram")
                }
            }
            .padding(.vertical, 4)
        }
        .frame(height: 148)
        .accessibilityIdentifier("chord-diagram-strip")
    }
}

/// Chord: the diagram for the tapped chord, swipe for other fingerings. Shapes are bundled, so this works offline.
struct ChordSheet: View {
    let name: String
    let capo: Int
    var onClose: () -> Void
    @State private var index = 0

    var body: some View {
        let shapes = ChordShapes.shared.shapes(forName: name)
        PLSheetContent(title: name + (capo > 0 ? " shape" : ""), onClose: onClose) {
            VStack(spacing: 10) {
                if shapes.isEmpty {
                    Text("No diagram for \(name) yet.").plText(.body, color: PLColor.textSecondary).padding(30)
                } else {
                    TabView(selection: $index) {
                        ForEach(Array(shapes.enumerated()), id: \.offset) { i, shape in
                            PLChordDiagram(name: name, frets: shape.absoluteFrets, fingers: shape.fingers, baseFret: shape.baseFret,
                                           barre: shape.barre, width: 170, showName: false)
                                .tag(i)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: 240)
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
            .frame(maxWidth: .infinity).padding(.bottom, 8)
        }
    }
}
