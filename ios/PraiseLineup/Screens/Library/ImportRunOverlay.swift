import SwiftUI

/// What the shell shows of the import run (`ImportRun`) over every section: the reading card with Cancel, and, once a read is done but its review
/// cannot open yet, a Review button. The review itself opens on the Library stack.
struct ImportRunOverlay: View {
    @Environment(ImportRunHost.self) private var imports
    @Environment(LeaveGate.self) private var gate

    var body: some View {
        ZStack {
            if let reading = imports.run.progress {
                VStack(spacing: PLSpace.s4) {
                    PLProgressRing(value: reading.done, total: reading.total, size: 56)
                    Text(reading.label).plText(.body)
                    if reading.pictures {
                        Text("Pictures are read on this phone. The first time takes longer.").plText(.footnote, color: PLColor.textSecondary).multilineTextAlignment(.center)
                    }
                    PLButton(title: "Cancel", variant: .secondary, size: .sm) { imports.send(.cancel) }
                        .accessibilityIdentifier("import-cancel")
                }
                .padding(PLSpace.s8)
                .background(PLColor.surfaceRaised, in: RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 24, y: 8)
                .accessibilityElement(children: .contain)
            } else if imports.run.heldReview {
                VStack {
                    Spacer()
                    HStack(spacing: PLSpace.s4) {
                        Text("Your import is ready to review.").plText(.body).frame(maxWidth: .infinity, alignment: .leading)
                        PLButton(title: "Discard", variant: .secondary, size: .sm) { imports.send(.dismissReview) }
                            .accessibilityIdentifier("import-dismiss")
                        // Opening the review replaces what is on screen, so it asks first when typed work is held.
                        PLButton(title: "Review", size: .sm) { gate.request { imports.send(.openReview) } }
                            .accessibilityIdentifier("import-review")
                    }
                    .padding(PLSpace.s5)
                    .background(PLColor.surfaceRaised, in: RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 24, y: 8)
                    .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, 96)
                }
            }
        }
        .animation(nil, value: imports.run)
    }
}
