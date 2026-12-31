import Domain
import SwiftUI

/// A value a person types or picks on a page or a form, kept in the app's draft (`Drafts`) and not in the page: a page that closes loses
/// nothing, and the one that opens on the same thing next shows it. It is unsaved work while it differs from what the page opened with. On a
/// page nobody gave a draft, as in a preview, it is plain state.
@MainActor @propertyWrapper
struct Drafted<Value>: DynamicProperty {
    @Environment(\.draft) private var draft
    /// What the page opened with, or last kept that is no work.
    @State private var opened: Value
    private let name: String
    private let isWork: (Value, _ opened: Value) -> Bool
    private let isSame: (Value, Value) -> Bool

    init(wrappedValue: Value, _ name: String) where Value: Equatable {
        _opened = State(initialValue: wrappedValue)
        self.name = name
        isWork = { $0 != $1 }
        isSame = { $0 == $1 }
    }

    /// For a value that says itself whether it holds unsaved work.
    init(wrappedValue: Value, _ name: String, isWork: @escaping (Value) -> Bool) {
        _opened = State(initialValue: wrappedValue)
        self.name = name
        self.isWork = { value, _ in isWork(value) }
        isSame = { _, _ in false }
    }

    var wrappedValue: Value {
        get { draft?.value(name) ?? opened }
        nonmutating set {
            // A field that lets the keyboard go writes the words it shows again, also once its form was saved.
            guard !isSame(newValue, wrappedValue) else { return }
            guard let draft else {
                opened = newValue
                return
            }
            let works = isWork(newValue, opened)
            if !works { opened = newValue }
            draft.keep(works ? newValue : nil, as: name)
        }
    }

    var projectedValue: Binding<Value> { Binding(get: { wrappedValue }, set: { wrappedValue = $0 }) }

    /// Sets what the page opens with, once it knows. What was typed before stays over it.
    func open(_ value: Value) { opened = value }
}

extension EnvironmentValues {
    /// The draft the page or form shows, which `Drafted` keeps its values in.
    @Entry var draft: Draft?
}
