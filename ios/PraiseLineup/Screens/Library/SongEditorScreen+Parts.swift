import ChordKit
import Domain
import SwiftUI

// The song editor's pieces whose size grows with the song. Each is equatable on what it shows, so a key typed elsewhere in the editor,
// which draws the editor again, leaves it alone: on a long song, building every beats row, the whole preview and the revision rows again
// for each key made typing fall behind the keys (issue #1209). Their actions are left out of the comparison; they write to the editor's draft,
// which they reach however old the closure.

/// The chart's text, the editor's first card: a box of set height that scrolls inside itself (`SongEditorChartTextView`), so a key lays out
/// only the lines near what shows, however long the song. It is updated only when its text, its focus or a reveal changes, not for a key
/// typed elsewhere in the editor.
struct SongEditorChartField: View, Equatable {
    let text: Binding<String>
    /// What `text` reads, compared in its place: the binding is made anew each time the editor is drawn, and writes through an older one
    /// still reach the same text.
    let shown: String
    let typing: Bool
    let focus: FocusState<Bool>.Binding
    let reveal: SongEditorChartReveal
    @ScaledMetric(relativeTo: .body) private var scaledHeight: CGFloat = 300
    /// 300 points, taller with the text size, but never so tall that the page cannot be dragged beside the box.
    private var height: CGFloat { min(max(scaledHeight, 300), 420) }

    nonisolated static func == (a: Self, b: Self) -> Bool { a.shown == b.shown && a.typing == b.typing && a.reveal == b.reveal }

    var body: some View {
        SongEditorChartTextView(text: text, shown: shown, reveal: reveal)
            .focused(focus)
            .frame(height: height)
            .padding(.horizontal, 10).padding(.vertical, SongEditorChartTextView.boxPadding)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(typing ? PLColor.accent : PLColor.borderSubtle, lineWidth: typing ? 1.5 : 1)
            }
            .overlay(alignment: .topLeading) {
                if shown.isEmpty {
                    Text("Type or paste a chart: chords above the words, or in square brackets like [G]grace.")
                        .font(PLText.mono.font).foregroundStyle(PLColor.textTertiary)
                        .padding(.horizontal, 15).padding(.vertical, 16).allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            // `.contain` keeps the text view's own identifier; this one is the whole bordered box, which `EditorUITests` measures.
            .accessibilityElement(children: .contain).accessibilityIdentifier("chart-box")
    }
}

/// Beats per chord, entered once: while the click plays, the chart lights the chord being played and follows it. A line with no beats entered
/// shows a guess from its words, a beat a syllable in whole bars, for the person to correct.
struct SongEditorBeatsCard: View, Equatable {
    let lines: [SongEditorDraft.BeatsLine]
    let set: (_ section: Int, _ line: Int, _ chord: Int, _ beats: Int) -> Void
    let clear: (_ section: Int, _ line: Int) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.lines == b.lines }

    var body: some View {
        PLCard {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text("Beats per chord").plText(.footnote, color: PLColor.textSecondary).accessibilityAddTraits(.isHeader)
                Text(
                    """
                    How many beats each chord plays. While the click plays, the chart lights the chord being played and follows it. \
                    A line with none entered shows a guess from its words, a beat for each syllable. Tap a chord to correct it.
                    """
                )
                .plText(.caption, color: PLColor.textSecondary)
                ForEach(lines) { line in SongEditorBeatsRow(line: line, set: set, clear: clear).equatable() }
            }
        }
        // `.contain` keeps each chord's and Clear's own identifier; without it the card's identifier replaces theirs.
        .accessibilityElement(children: .contain).accessibilityIdentifier("beats-editor")
    }
}

/// One line's chords and their beats. A key typed into the chart changes one line, so only that line's row is built again.
struct SongEditorBeatsRow: View, Equatable {
    let line: SongEditorDraft.BeatsLine
    let set: (_ section: Int, _ line: Int, _ chord: Int, _ beats: Int) -> Void
    let clear: (_ section: Int, _ line: Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    nonisolated static func == (a: Self, b: Self) -> Bool { a.line == b.line }

    /// The beats a chord can be set to: up to two bars of four, and the lengths in between that charts use.
    private static let beatChoices = [1, 2, 3, 4, 6, 8, 12, 16]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PLSpace.s3) {
                Text(verbatim: [line.sectionLabel, line.lyrics.isEmpty ? nil : line.lyrics].compactMap { $0 }.joined(separator: " · "))
                    .plText(.footnote, color: PLColor.textSecondary).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if line.entered {
                    Button("Clear") { clear(line.section, line.line) }
                        .font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.accentSoftText)
                        .frame(minHeight: PLLayout.hitMin).accessibilityIdentifier("beats-clear-\(line.id)")
                }
            }
            PLFlowLayout(alignment: .center, spacing: 6) {
                ForEach(Array(line.chords.enumerated()), id: \.offset) { index, chord in
                    Menu {
                        ForEach(Self.beatChoices, id: \.self) { n in
                            Button(String(localized: "\(n) beats")) { set(line.section, line.line, index, n) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            PLFont.sansText(chord, 700, 15, relativeTo: .body, typeSize: typeSize).foregroundStyle(PLColor.chord)
                            Text(verbatim: "\(line.beats[index])").font(PLFont.sans(600, 13, relativeTo: .footnote)).monospacedDigit()
                                .foregroundStyle(line.entered ? PLColor.accentSoftText : PLColor.textSecondary)
                        }
                        .padding(.horizontal, 12).frame(minHeight: 32)
                        .background(line.entered ? PLColor.accentSoft : PLColor.surfaceSunken, in: Capsule())
                        .frame(minHeight: PLLayout.hitMin).contentShape(Capsule())
                    }
                    .accessibilityLabel("\(chord), \(String(localized: "\(line.beats[index]) beats"))")
                    .accessibilityIdentifier("beats-\(line.id)-\(index)")
                }
            }
        }
    }
}

/// The live preview's chart and the credits under it, a section at a time: a key typed into the chart changes one section, so only that
/// section is built and measured again. The sections stand as one chart's column would stand them, the credits under the last.
struct SongEditorPreviewChart: View, Equatable {
    let sections: [ChartSectionModel]
    let credits: [String]
    private static let size: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: Self.size * ChartSpacing.section) {
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                SongEditorPreviewSection(section: section, credits: index == sections.count - 1 ? credits : [], size: Self.size).equatable()
            }
        }
    }
}

struct SongEditorPreviewSection: View, Equatable {
    let section: ChartSectionModel
    let credits: [String]
    let size: CGFloat

    var body: some View { PLChordChart(sections: [section], size: size, credits: credits) }
}

/// The versions of the song saved on this device, newest first, each restorable into the editor.
struct SongEditorHistory: View, Equatable {
    let revisions: [SongRevision]
    let restore: (Song) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    nonisolated static func == (a: Self, b: Self) -> Bool { a.revisions == b.revisions }

    private static func line(_ song: Song) -> String {
        String(localized: "\(song.chart.sections.count) sections") + " · " + String(localized: "key of \(song.key) · \(song.bpm) BPM")
    }

    var body: some View {
        PLListGroup(header: "Revision history", inset: false) {
            ForEach(revisions) { revision in
                HStack(spacing: PLSpace.s4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(revision.date?.formatted(date: .abbreviated, time: .shortened) ?? "").plText(.body)
                        PLFont.sansText(Self.line(revision.song), .footnote, typeSize: typeSize).plText(.footnote, color: PLColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PLButton(title: "Restore", variant: .secondary, size: .sm, icon: "rotate-ccw") { restore(revision.song) }
                        .accessibilityLabel("Restore the version saved \(revision.date?.formatted(date: .abbreviated, time: .shortened) ?? "")")
                }
                .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4).frame(minHeight: PLLayout.rowHeight)
            }
        }
    }
}
