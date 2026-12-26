import Domain
import SwiftUI

/// The share panel: the song PraiseLineup read from the page, where it will go, and Save. Built from the app's own parts (sheet header, list rows,
/// badges, the chart), so it looks like Add song.
struct SharePanelView: View {
    var model: SharePanelModel

    var body: some View {
        PLSheetContent(title: "PraiseLineup", onClose: { model.send(.cancel) }, content: { content }, footer: { footer })
            .accessibilityIdentifier("share-panel")
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .reading:
            HStack(spacing: PLSpace.s5) {
                ProgressView()
                Text("Reading the page").plText(.body, color: PLColor.textSecondary)
            }
            .padding(.top, PLSpace.s6).accessibilityIdentifier("share-reading")
        case .ready(let ready):
            song(ready)
            if model.alreadyHeld {
                PLBanner(
                    tone: .info, icon: "circle-alert", title: "Already in your library",
                    message: "PraiseLineup already holds this song, so it is not saved again."
                )
                .padding(.top, PLSpace.s6).accessibilityIdentifier("share-already-held")
            }
            addTo.padding(.top, PLSpace.s6)
        case .unreadable(let problem):
            problemView(problem)
        case .saved:
            EmptyView()
        }
    }

    private func song(_ ready: ShareImport.Ready) -> some View {
        let song = ready.song
        let chart = song.chart
        return VStack(alignment: .leading, spacing: PLSpace.s4) {
            if !model.site.isEmpty { Text(verbatim: model.site.uppercased()).plText(.overline, color: PLColor.textTertiary) }
            Text(verbatim: song.title).plText(.title2).accessibilityIdentifier("share-title")
            if !song.artist.isEmpty { Text(verbatim: song.artist).plText(.body, color: PLColor.textSecondary).accessibilityIdentifier("share-artist") }
            HStack(spacing: PLSpace.s3) {
                PLBadge(text: String(localized: "Key \(song.key)"), tone: .accent).accessibilityIdentifier("share-key")
                PLBadge(text: verbatimTime(song.time), verbatim: true)
                PLBadge(text: String(localized: "\(chart.sections.count) sections")).accessibilityIdentifier("share-sections")
            }
            if let first = chart.sections.first {
                PLCard(variant: .tint) { PLChordChart(sections: [first], size: 15) }.accessibilityIdentifier("share-first-section")
            }
        }
    }

    private func verbatimTime(_ time: String) -> String { time }

    @ViewBuilder private var addTo: some View {
        if let snapshot = model.snapshot, snapshot.asksWhere {
            PLListGroup(header: "Add to", inset: false) {
                let mine = PLLibraryMark.Drawing(
                    snapshot.libraryLook.flatMap { GroupLook(iconKey: $0.icon, colorKey: $0.color) }, original: LookLibrary.mine.original)
                PLListRow(
                    icon: mine.icon, tile: mine.tile, look: mine.look, title: snapshot.libraryName, accessory: model.target == .mine ? .check : .none,
                    verbatim: true
                ) { model.send(.pick(.mine)) }
                .accessibilityIdentifier("share-add-to-mine")
                ForEach(snapshot.groups) { group in
                    PLListRow(
                        look: GroupLook(icon: GroupIcon(rawValue: group.icon) ?? .church, color: LookColor(key: group.color) ?? .named(.green)),
                        title: group.name, subtitle: group.isBand ? "Band" : "Church", accessory: model.target == .group(group.id) ? .check : .none
                    ) {
                        model.send(.pick(.group(group.id)))
                    }
                    .accessibilityIdentifier("share-add-to-\(group.id)")
                }
            }
        }
    }

    @ViewBuilder private func problemView(_ problem: ShareImport.Problem) -> some View {
        switch problem {
        case .noChords:
            PLBanner(
                tone: .danger, icon: "circle-alert", title: "No chords found on this page",
                message: "Select the chords on the page and share again, or paste the sheet in PraiseLineup, under Add song."
            )
            .padding(.top, PLSpace.s6).accessibilityIdentifier("share-no-chords")
        case .needsConnection:
            PLBanner(
                tone: .offline, icon: "cloud-off", title: "This page needs a connection",
                message: "PraiseLineup could not load the page. Connect to the internet and share it again."
            )
            .padding(.top, PLSpace.s6).accessibilityIdentifier("share-needs-connection")
        }
    }

    @ViewBuilder private var footer: some View {
        switch model.state {
        case .ready where !model.alreadyHeld:
            PLButton(title: saveTitle, full: true) { model.send(.save) }.accessibilityIdentifier("share-save")
        case .ready, .unreadable:
            PLButton(title: "Done", variant: .secondary, full: true) { model.send(.cancel) }.accessibilityIdentifier("share-done")
        case .reading, .saved:
            EmptyView()
        }
    }

    private var saveTitle: String {
        guard let snapshot = model.snapshot, snapshot.asksWhere else { return "Save" }
        switch model.target {
        case .mine: return String(localized: "Save to \(snapshot.libraryName)")
        case .group(let id): return String(localized: "Save to \(snapshot.groups.first { $0.id == id }?.name ?? "")")
        }
    }
}
