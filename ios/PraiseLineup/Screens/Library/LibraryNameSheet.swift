import Domain
import SwiftUI

/// Rename the tab of the person's own songs (PLS-524). Reached by holding the tab in Library and from Settings.
struct LibraryNameSheet: View {
    var onClose: () -> Void
    @Environment(Store.self) private var store
    @Drafted("text") private var text = ""

    private var result: LibraryName.Result { LibraryName.check(text, taken: store.libraryNamesTaken) }
    private var problem: LibraryName.Problem? { if case .problem(let p) = result { p } else { nil } }

    var body: some View {
        PLSheetContent(title: "Name your library", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLTextField(
                    placeholder: plLocalizedString("Mine"), text: $text,
                    helper: String(localized: "Shown on the tab of your own songs. Up to \(LibraryName.maxLength) characters. Leave it empty for “Mine”."),
                    error: problem.map(LibraryName.message)
                )
                .autocorrectionDisabled().submitLabel(.done).accessibilityIdentifier("library-name-field")
            }
        } footer: {
            PLButton(title: "Save", size: .lg, full: true) {
                store.setLibraryName(text)
                onClose()
            }
            .disabled(problem != nil)
            .accessibilityIdentifier("library-name-save")
        }
        .onAppear { _text.open(store.libraryName == plLocalizedString("Mine") ? "" : store.libraryName) }
    }
}
