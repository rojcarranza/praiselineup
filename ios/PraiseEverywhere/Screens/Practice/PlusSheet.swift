import SwiftUI

/// The Plus offer (PRD screen 34, design PlusSheet): what Plus adds and its one price. The purchase itself comes with the
/// Plus piece, so Buy Plus waits there and says so.
struct PlusSheet: View {
    var onClose: () -> Void

    var body: some View {
        PESheetContent(title: "Play Skillfully Plus", onClose: onClose) {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                VStack(alignment: .leading, spacing: PESpace.s3) {
                    ForEach(["Unlimited songs of your own", "Sync and backup on iPhone and iPad", "Group songs never count toward the 30"], id: \.self) { line in
                        HStack(alignment: .firstTextBaseline, spacing: PESpace.s4) {
                            PEIcon(name: "check", size: 14, color: PEColor.accent)
                            Text(line).peText(.body)
                        }
                    }
                }
                HStack(spacing: PESpace.s5) {
                    Text("$14.99 once").peText(.headline)
                    Text("Yours to keep, no renewals").peText(.subhead, color: PEColor.textSecondary)
                }
                .padding(PESpace.s5).frame(maxWidth: .infinity, alignment: .leading)
                .background(PEColor.surfaceTint, in: RoundedRectangle(cornerRadius: PERadius.md, style: .continuous))
                PEButton(title: "Buy Plus", size: .lg, full: true).disabled(true)
                Text("Buying Plus opens in a later update. Your songs are safe on this device until then.").peText(.subhead, color: PEColor.textSecondary)
                    .accessibilityIdentifier("plus-later")
                Text("Churches stay free. Anyone joins any group free.").peText(.subhead, color: PEColor.textSecondary)
            }
        }
        .accessibilityIdentifier("plus-sheet")
    }
}
