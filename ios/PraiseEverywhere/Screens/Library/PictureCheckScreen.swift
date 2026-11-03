import SwiftUI

/// The check page for a song read off a picture: the picture beside the chart the app read, chords it was unsure of marked, so
/// a wrong chord or a missed line is seen before anything is saved. The pictures are held in memory for this page only.
struct PictureCheckScreen: View {
    /// The picture songs of this import, in order.
    let songs: [ImportSong]
    /// The song the person chose to edit: the editor opens filled in with it and saves it itself.
    var onEdit: (ImportSong) -> Void
    /// Called after the last song is checked.
    var onDone: () -> Void
    @State private var index = 0
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var item: ImportSong { songs[min(index, songs.count - 1)] }
    private var unsure: Set<Int> { item.picture?.unsureChords ?? [] }

    var body: some View {
        if songs.isEmpty { Color.clear.onAppear(perform: onDone) } else { content }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PESpace.s5) {
                Text("Check this against the picture. Chords the app was not sure of are marked; nothing is saved until you save the import.")
                    .peText(.body, color: PEColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: PESpace.s5) { pictures.frame(maxWidth: .infinity); chart.frame(maxWidth: .infinity) }
                } else {
                    pictures
                    chart
                }
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s6)
        }
        .navigationTitle(songs.count > 1 ? "Check song \(index + 1) of \(songs.count)" : "Check song")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: PESpace.s3) {
                PEButton(title: "Edit", variant: .secondary, size: .lg, icon: "pencil", full: true) { onEdit(item) }
                    .accessibilityIdentifier("check-edit")
                PEButton(title: index + 1 < songs.count ? "Looks right" : "Continue", size: .lg, icon: "check", full: true) {
                    if index + 1 < songs.count { index += 1 } else { onDone() }
                }
                .accessibilityIdentifier("check-looks-right")
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.vertical, PESpace.s4)
            .background(PEColor.bgApp.opacity(0.94))
        }
        .peScreenBackground()
    }

    private var pictures: some View {
        VStack(alignment: .leading, spacing: PESpace.s3) {
            Text("The picture").peText(.footnote, color: PEColor.textSecondary)
            ForEach(Array((item.picture?.pages ?? []).enumerated()), id: \.offset) { _, page in
                // Not decorative: VoiceOver says each page is there (a decorative picture is left out, whatever its label).
                Image(page, scale: 1, label: Text("The picture the song was read from"))
                    .resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PEColor.borderSubtle) }
            }
        }
    }

    private var chart: some View {
        let rows = PictureCheckChart.sections(of: item.song.chart, unsure: unsure)
        return VStack(alignment: .leading, spacing: PESpace.s3) {
            HStack {
                Text("\(item.song.title) · Key \(item.song.key)").peText(.headline).lineLimit(2)
                Spacer(minLength: 0)
            }
            Text(unsure.isEmpty ? "The app was sure of every chord." : "\(unsure.count) \(unsure.count == 1 ? "chord" : "chords") marked in orange to check.")
                .peText(.footnote, color: unsure.isEmpty ? PEColor.textSecondary : PEColor.warningSoftText)
                .accessibilityIdentifier("check-unsure-count")
            ScrollView(.horizontal, showsIndicators: false) { VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, section in
                VStack(alignment: .leading, spacing: 0) {
                    if let label = section.label { Text(label).peText(.overline, color: PEColor.accent).padding(.bottom, 4) }
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                        if let chords = line.chords { Text(chords).font(PEText.mono.font).fixedSize() }
                        if !line.words.isEmpty { Text(line.words).font(PEText.mono.font).foregroundStyle(PEColor.textPrimary).fixedSize() }
                    }
                }
                .padding(.bottom, PESpace.s3)
            } } }
        }
        .padding(PESpace.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// A chart as chords-above-words rows in a fixed-width font, the chords the reader was unsure of in orange.
enum PictureCheckChart {
    struct Row { var chords: AttributedString?; var words: String }
    struct Section { var label: String?; var lines: [Row] }

    /// `unsure` holds positions of chords in reading order, counted across the whole chart.
    static func sections(of chart: ChordProSong, unsure: Set<Int>) -> [Section] {
        var order = 0
        return chart.sections.map { section in
            Section(label: section.label, lines: section.lines.map { line in
                var words = "", chordText = AttributedString(), chordLength = 0
                for segment in line.segments {
                    if let chord = segment.chord {
                        // The chord sits over the letter its segment starts on, with a blank after the chord before it.
                        let at = max(words.count, chordLength > 0 ? chordLength + 1 : 0)
                        if words.count < at { words += String(repeating: " ", count: at - words.count) }
                        chordText += AttributedString(String(repeating: " ", count: at - chordLength))
                        var name = AttributedString(chord)
                        name.foregroundColor = unsure.contains(order) ? PEColor.warningSoftText : PEColor.accent
                        if unsure.contains(order) { name.backgroundColor = PEColor.warningSoft }
                        chordText += name
                        chordLength = at + chord.count
                        order += 1
                    }
                    words += segment.text
                }
                return Row(chords: line.hasChords ? chordText : nil, words: words)
            })
        }
    }
}
