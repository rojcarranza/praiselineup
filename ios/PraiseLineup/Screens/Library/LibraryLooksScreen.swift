import Domain
import SwiftUI

/// Settings, Library, Icons and colors (issue #1270): every library this person has, each opening the Icon and color sheet.
struct LibraryLooksScreen: View {
    @Environment(Store.self) private var store
    @State private var changingLook: LookTarget?

    var body: some View {
        let entries = store.libraryEntries
        let groups = entries.filter { $0.groupID != nil }
        ScrollView {
            VStack(spacing: PLSpace.s6) {
                if !groups.isEmpty { section("Your groups", groups) }
                section("Your songs", entries.filter { $0.kind == .mine })
                section(
                    "More songs", entries.filter { $0.kind == .catalog || $0.kind == .songbook },
                    footer: groups.isEmpty ? "Only you see these looks." : "Only you see these looks. Other people in your groups keep their own.")
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Icons and colors")
        .plSheet(item: $changingLook, detent: .large, smokeItems: [.library(.mine)]) { target in
            LookSheet(target: target, store: store) { changingLook = nil }
        }
    }

    private func section(_ header: String, _ entries: [LibraryEntry], footer: String? = nil) -> some View {
        PLListGroup(header: header, footer: footer, inset: false, separatorInset: 58) {
            ForEach(entries) { entry in
                Button {
                    changingLook = entry.lookTarget
                } label: {
                    LibraryRow(entry: entry)
                }
                .buttonStyle(PLRowPressStyle())
                .accessibilityIdentifier("look-of-\(entry.id)")
            }
        }
    }
}
