import Domain
import SwiftUI

/// What the shell shows of the import run (`ImportRun`) over every section: the reading card with Cancel. A held review waits in
/// `ImportReviewBar`; the review itself opens on the Library stack.
struct ImportRunOverlay: View {
    @Environment(ImportRunHost.self) private var imports
    @Environment(Store.self) private var store

    var body: some View {
        ZStack {
            if let reading = imports.run.progress {
                VStack(spacing: PLSpace.s4) {
                    PLProgressRing(value: reading.done, total: reading.total, size: 56)
                    Text(reading.label).plText(.body)
                    if reading.pictures {
                        Text("Pictures are read on this \(plDeviceWord). The first time takes longer.").plText(.footnote, color: PLColor.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    PLButton(title: "Cancel", variant: .secondary, size: .sm) { imports.send(.cancel) }
                        .accessibilityIdentifier("import-cancel")
                }
                .padding(PLSpace.s8)
                .background(PLColor.surfaceRaised, in: RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 24, y: 8)
                .accessibilityElement(children: .contain)
            }
        }
        .animation(nil, value: imports.run)
        .onAppear { imports.add = { store.add($0, to: $1) } }
    }
}

/// Once a read is done but its review cannot open yet, the Review button. On iPhone it is the tab bar's bottom accessory, which the system
/// draws and keeps every screen's own bottom bar clear of (`card: false`); on iPad, with no tab bar, it is a card under the shell.
struct ImportReviewBar: View {
    @Environment(ImportRunHost.self) private var imports
    @Environment(LeaveGate.self) private var gate
    @Environment(Drafts.self) private var drafts
    var card = true

    var body: some View {
        if imports.run.heldReview {
            if card {
                row.padding(PLSpace.s5)
                    .background(PLColor.surfaceRaised, in: RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 24, y: 8)
                    .padding(.horizontal, PLLayout.screenMargin).padding(.vertical, PLSpace.s3)
            } else {
                row.padding(.horizontal, PLSpace.s5)
            }
        }
    }

    private var row: some View {
        HStack(spacing: PLSpace.s4) {
            // The accessory is one bar high, so there the words are smaller to fit on two lines.
            Text("Your import is ready to review.").plText(card ? .body : .footnote).frame(maxWidth: .infinity, alignment: .leading)
            PLButton(title: "Discard", variant: .secondary, size: .sm) {
                drafts.endImport()
                imports.send(.dismissReview)
            }
            .accessibilityIdentifier("import-dismiss")
            // Opening the review replaces what is on screen, so it asks first when typed work is held.
            PLButton(title: "Review", size: .sm) { gate.request { imports.send(.openReview) } }
                .accessibilityIdentifier("import-review")
        }
        .accessibilityElement(children: .contain)
    }
}
