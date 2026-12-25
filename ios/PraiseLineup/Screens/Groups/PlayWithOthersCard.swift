import Domain
import SwiftUI

/// The card that starts or joins a group (PRD screens 25 and 32), the same words on Practice, Groups and Groups for a Just me player (PLS-447).
/// "Start a group" names no kind: it opens a sheet that asks band or church team, then the existing form opens through `onGroups`.
struct PlayWithOthersCard: View {
    enum Look { case tinted, plain }

    var look: Look = .tinted
    var onGroups: (FirstRunStep) -> Void
    @State private var choosing = false

    var body: some View {
        PLCard(variant: look == .tinted ? .tint : .elevated) {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text("Play with others").plText(.headline)
                Text("Start a group, or join one with a code. Joining is always free.").plText(.subhead, color: PLColor.textSecondary)
                if look == .tinted {
                    PLButton(title: "Start a group", variant: .tinted, full: true) { choosing = true }.accessibilityIdentifier("start-group")
                    PLButton(title: "Join with a code", variant: .plain, full: true) { onGroups(.join) }.accessibilityIdentifier("groups-join")
                } else {
                    PLButton(title: "Start a group", size: .lg, full: true) { choosing = true }.accessibilityIdentifier("start-group")
                    PLButton(title: "Join with a code", variant: .secondary, size: .lg, full: true) { onGroups(.join) }.accessibilityIdentifier("groups-join")
                }
            }
        }
        .plSheet(isPresented: $choosing, detent: .auto) {
            PLSheetContent(title: "Start a group", onClose: { choosing = false }) {
                VStack(spacing: PLSpace.s3) {
                    row(icon: "users", title: "With my band", detail: "Shared songs, setlists and a feed for notes.", id: "start-group-band") {
                        onGroups(.band)
                    }
                    row(icon: "church", title: "With my church team", detail: "Sunday setlists, the rota and the team feed.", id: "start-group-church") {
                        onGroups(.create)
                    }
                }
            }
        }
    }

    private func row(icon: String, title: LocalizedStringKey, detail: LocalizedStringKey, id: String, step: @escaping () -> Void) -> some View {
        Button {
            choosing = false
            step()
        } label: {
            HStack(alignment: .top, spacing: 14) {
                PLIcon(name: icon, size: 22, color: PLColor.accentSoftText).frame(width: 44, height: 44)
                    .background(PLColor.accentSoft, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).plText(.headline)
                    Text(detail).plText(.subhead, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
        }
        .buttonStyle(PLPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}
