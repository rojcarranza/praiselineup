import ChordKit
import SwiftUI

/// The check page for a song read off a picture: the picture beside the chart the app read, chords it was unsure of marked, so
/// a wrong chord or a missed line is seen before anything is saved. The pictures are held in memory for this page only.
struct PictureCheckScreen: View {
    /// The picture songs of this import, in order, as the walk began.
    let songs: [ImportSong]
    /// Where the walk is; the review owns it.
    let walk: PictureCheckWalk
    /// The song looks right.
    var onLooksRight: () -> Void
    /// The song the person chose to edit: the editor opens filled in with it and saves it itself.
    var onEdit: (ImportSong) -> Void
    /// Skip to review: the songs not yet checked stay in the review.
    var onSkip: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    private var item: ImportSong { songs[min(walk.index, songs.count - 1)] }
    private var unsure: Set<Int> { item.picture?.unsureChords ?? [] }

    var body: some View {
        if songs.isEmpty { Color.clear.onAppear(perform: onSkip) } else { content }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                Text("Check this against the picture. Chords the app was not sure of are marked; nothing is saved until you save the import.")
                    .plText(.body, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: PLSpace.s5) {
                        pictures.frame(maxWidth: .infinity)
                        chart.frame(maxWidth: .infinity)
                    }
                } else {
                    pictures
                    chart
                }
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s6)
        }
        .navigationTitle(songs.count > 1 ? "Check song \(walk.position) of \(walk.total)" : "Check song")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if walk.hasMore {
                ToolbarItem(placement: .topBarTrailing) { Button("Skip to review", action: onSkip).accessibilityIdentifier("check-skip") }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: PLSpace.s3) {
                PLButton(title: "Edit", variant: .secondary, size: .lg, icon: "pencil", full: true) { onEdit(item) }
                    .accessibilityIdentifier("check-edit")
                PLButton(title: walk.index + 1 < songs.count ? "Looks right" : "Continue", size: .lg, icon: "check", full: true, action: onLooksRight)
                    .accessibilityIdentifier("check-looks-right")
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.vertical, PLSpace.s4)
            .background(PLColor.bgApp.opacity(0.94))
        }
        .plScreenBackground()
    }

    private var pictures: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Text("The picture").plText(.footnote, color: PLColor.textSecondary)
            ForEach(Array((item.picture?.pages ?? []).enumerated()), id: \.offset) { _, page in
                // Not decorative: VoiceOver says each page is there (a decorative picture is left out, whatever its label).
                Image(page, scale: 1, label: Text("The picture the song was read from"))
                    .resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PLColor.borderSubtle) }
            }
        }
    }

    private var chart: some View {
        let rows = PictureCheckChart.sections(of: item.song.chart, unsure: unsure)
        return VStack(alignment: .leading, spacing: PLSpace.s3) {
            HStack {
                PLFont.sansText(String(localized: "\(item.song.title) · Key \(item.song.key)"), .headline, typeSize: typeSize).plText(.headline).lineLimit(2)
                Spacer(minLength: 0)
            }
            Text(
                unsure.isEmpty ? String(localized: "The app was sure of every chord.") : String(localized: "\(unsure.count) chords marked in orange to check.")
            )
            .plText(.footnote, color: unsure.isEmpty ? PLColor.textSecondary : PLColor.warningSoftText)
            .accessibilityIdentifier("check-unsure-count")
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, section in
                        VStack(alignment: .leading, spacing: 0) {
                            if let label = section.label { Text(label).plText(.overline, color: PLColor.accent).padding(.bottom, 4) }
                            ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                                if let chords = line.chords { Text(chords).font(PLText.mono.font).fixedSize() }
                                // A row of chords alone has only blanks for words; its note takes their place.
                                if !line.words.isEmpty, line.note == nil || line.words.contains(where: { !$0.isWhitespace }) {
                                    Text(line.words).font(PLText.mono.font).foregroundStyle(PLColor.textPrimary).fixedSize()
                                }
                                if let note = line.note { noteChip(note) }
                            }
                        }
                        .padding(.bottom, PLSpace.s3)
                    }
                }
            }
        }
        .padding(PLSpace.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// How a line is played, "2x". Gray, because the song page's note color is the orange that marks a chord to check here; under its line,
    /// because at the end of it a long line would push it off the screen.
    private func noteChip(_ text: String) -> some View {
        Text(text).plText(.footnote, color: PLColor.textSecondary)
            .padding(.horizontal, 8).padding(.vertical, 1).background(PLColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .padding(.vertical, 2)
            .accessibilityIdentifier("check-note")
    }
}

/// A chart as chords-above-words rows in a fixed-width font, the chords the reader was unsure of in orange.
enum PictureCheckChart {
    struct Row {
        var chords: AttributedString?
        var words: String
        var note: String?
    }
    struct Section {
        var label: String?
        var lines: [Row]
    }

    /// `unsure` holds positions of chords in reading order, counted across the whole chart.
    static func sections(of chart: ChordProSong, unsure: Set<Int>) -> [Section] {
        var order = 0
        return chart.sections.map { section in
            Section(
                label: section.label,
                lines: section.lines.map { line in
                    var words = ""
                    var chordText = AttributedString()
                    var chordLength = 0
                    for segment in line.segments {
                        if let chord = segment.chord {
                            // The chord sits over the letter its segment starts on, with a blank after the chord before it.
                            let at = max(words.count, chordLength > 0 ? chordLength + 1 : 0)
                            if words.count < at { words += String(repeating: " ", count: at - words.count) }
                            chordText += AttributedString(String(repeating: " ", count: at - chordLength))
                            var name = AttributedString(chord)
                            name.foregroundColor = unsure.contains(order) ? PLColor.warningSoftText : PLColor.accent
                            if unsure.contains(order) { name.backgroundColor = PLColor.warningSoft }
                            chordText += name
                            chordLength = at + chord.count
                            order += 1
                        }
                        words += segment.text
                    }
                    return Row(chords: line.hasChords ? chordText : nil, words: words, note: line.note)
                })
        }
    }
}
