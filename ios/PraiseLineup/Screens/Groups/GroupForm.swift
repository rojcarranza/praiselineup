import Domain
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
    @State private var people: FormPeople
    @Environment(\.plSheetLock) private var outerLock

    /// `removed` says that what the form is about is gone, so it cannot be saved, though its group is still open.
    init(_ store: Store, removed: String? = nil, onLost: (() -> Void)? = nil, @ViewBuilder form: @escaping (FormGroup) -> Form) {
        self.store = store
        self.removed = removed
        self.onLost = onLost
        self.form = form
        _group = State(initialValue: FormGroup(store))
        _people = State(initialValue: FormPeople(store))
    }

    var body: some View {
        // As they are while the group is open, and as they last were once it is not.
        let people = group.isOpen(in: store) ? FormPeople(store) : people
        form(group)
            .environment(\.formPeople, people)
            .onChange(of: people) { self.people = people }
            .environment(\.plSheetLock, group.lock(in: store) ?? removed ?? outerLock)
            .transformEnvironment(\.plSheetClosing) { if group.waits(in: store) { $0.waits = true } }
            .onChange(of: group.isOpen(in: store)) { _, open in
                if !open { onLost?() }
            }
    }
}

/// The roles of a form's group and the people who can fill them, for the rows of a form that fills a date. `GroupForm` keeps them, so the
/// form goes on naming whom it was filled with after the store has opened another group.
struct FormPeople: Equatable {
    let parts: [String]
    let people: [Member]
    let me: PersonKey

    @MainActor init(_ store: Store) {
        parts = store.parts
        people = store.assignablePeople
        me = store.me.key
    }

    /// Their name; nil for somebody who is not in the group.
    func name(of person: PersonKey) -> String? {
        if case .name(let name) = person { return name }
        return people.first { $0.key == person }?.name
    }
}

extension EnvironmentValues {
    /// nil outside a form: such a page is about the open group.
    @Entry var formPeople: FormPeople?
}
