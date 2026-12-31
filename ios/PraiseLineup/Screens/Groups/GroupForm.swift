import SwiftUI

/// A sheet that saves to the group it was opened for. It keeps that group for as long as the sheet is up, gives it to the form, and once
/// another group is open it locks the form's Save and says why (`plSheetLock`). A sheet with nothing typed worth keeping also closes.
struct GroupForm<Form: View>: View {
    private let store: Store
    private let onLost: (() -> Void)?
    private let removed: String?
    private let form: (FormGroup) -> Form
    /// State keeps the first value it is given, though the screen that presents the sheet makes this view again after the group changed.
    @State private var group: FormGroup
    @Environment(\.plSheetLock) private var outerLock

    /// `removed` says that what the form is about is gone, so it cannot be saved, though its group is still open.
    init(_ store: Store, removed: String? = nil, onLost: (() -> Void)? = nil, @ViewBuilder form: @escaping (FormGroup) -> Form) {
        self.store = store
        self.removed = removed
        self.onLost = onLost
        self.form = form
        _group = State(initialValue: FormGroup(store))
    }

    var body: some View {
        form(group)
            .environment(\.plSheetLock, group.lock(in: store) ?? removed ?? outerLock)
            .transformEnvironment(\.plSheetClosing) { if group.waits(in: store) { $0.waits = true } }
            .onChange(of: group.isOpen(in: store)) { _, open in
                if !open { onLost?() }
            }
    }
}
