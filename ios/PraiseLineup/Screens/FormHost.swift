import Domain
import Observation
import SwiftUI

/// The form that is up, shown from the app's root and not from the page that opened it. That page can go at any time - its group is lost, its
/// date is removed, a tapped push opens another one, the server ends the sign-in - and a sheet of the page's own would go with it, with the
/// words on it.
@MainActor @Observable
final class FormHost {
    struct Form: Identifiable {
        let id = UUID()
        let draft: Draft
        let style: PLSheetStyle
        /// Whether the person was signed in when it opened: it says so once the server ends that. One opened after it can save what the phone
        /// keeps by itself.
        let wasSignedIn: Bool
        let content: AnyView
        /// Tells the page that opened it, if it is still there.
        let closed: () -> Void
    }

    private(set) var form: Form?

    func show(_ next: Form) {
        if let form { putAway(form.id) }
        form = next
    }

    /// The form was saved or discarded: also one whose Save was answered after it was put away.
    func end(_ ended: Form) {
        ended.draft.done()
        putAway(ended.id)
    }

    /// The form closes and its words stay in the app for the next time it opens.
    func putAway(_ id: UUID) {
        guard let closing = form, closing.id == id else { return }
        form = nil
        closing.closed()
    }

    /// The page that opened the form went. A form with nothing on it goes too.
    func pageWent(from id: UUID) {
        if let form, form.id == id, !form.draft.isHeld { putAway(id) }
    }
}

extension EnvironmentValues {
    /// Nil inside a sheet or a cover, which covers the root's own: a form opened there is that panel's.
    @Entry var formHost: FormHost?
}

extension View {
    /// Opens a form a person types or picks on, which outlives this page. `draft` names what it is about; `content` is given `close`, for a form
    /// that was saved or that its person closed for good. It is made once, as it opens, with what the page holds then: what may change under it,
    /// it reads from the store.
    func plForm<Form: View>(
        isPresented: Binding<Bool>, draft: @autoclosure @escaping () -> DraftKey, detent: PLSheetDetent = .medium, takesTyping: Bool = false,
        followsKeyboard: Bool = false, file: String = #fileID, line: Int = #line,
        @ViewBuilder content: @escaping (_ close: @escaping () -> Void) -> Form
    ) -> some View {
        plForm(
            item: Binding(get: { isPresented.wrappedValue ? OneForm() : nil }, set: { isPresented.wrappedValue = $0 != nil }), draft: { _ in draft() },
            detent: detent, takesTyping: takesTyping, followsKeyboard: followsKeyboard, smokeItems: [OneForm()], file: file, line: line,
            content: { _, close in content(close) })
    }

    func plForm<Item: Identifiable, Form: View>(
        item: Binding<Item?>, draft: @escaping (Item) -> DraftKey, detent: PLSheetDetent = .medium, takesTyping: Bool = false,
        followsKeyboard: Bool = false, smokeItems: @autoclosure @escaping () -> [Item] = [], file: String = #fileID, line: Int = #line,
        @ViewBuilder content: @escaping (Item, _ close: @escaping () -> Void) -> Form
    ) -> some View {
        modifier(
            FormPresenter(
                item: item, key: draft, style: PLSheetStyle(detent: detent, takesTyping: takesTyping, followsKeyboard: followsKeyboard),
                site: PLPanelSite(file: file, line: line), smokeItems: smokeItems, form: content))
    }

    /// Shows the forms the pages below open.
    func plForms(from host: FormHost) -> some View { modifier(FormsOfThePages(host: host)) }
}

private struct OneForm: Identifiable { let id = 0 }

private struct FormPresenter<Item: Identifiable, Form: View>: ViewModifier {
    @Binding var item: Item?
    let key: (Item) -> DraftKey
    let style: PLSheetStyle
    let site: PLPanelSite
    let smokeItems: () -> [Item]
    let form: (Item, @escaping () -> Void) -> Form

    @Environment(\.formHost) private var host
    @Environment(\.plPresentationCarry) private var carry
    @Environment(Store.self) private var store
    @Environment(Drafts.self) private var drafts: Drafts?
    @State private var shown: UUID?

    func body(content: Content) -> some View {
        if let host {
            content
                .onChange(of: item?.id, initial: true) { _, id in
                    if let shown { host.putAway(shown) }
                    if id != nil, let item { shown = open(item, on: host) }
                }
                .onDisappear { if let shown { host.pageWent(from: shown) } }
                .plSmokePanel(site, showing: Form.self, $item, smokeItems)
        } else {
            content.plFormSheet(item: $item) { opened in
                LocalForm(drafts: drafts, key: key(opened), close: { item = nil }, form: { form(opened, $0) }).plSmokeOpened(site)
                    .plSheetPresentation(style)
            }
            .plSmokePanel(site, showing: Form.self, $item, smokeItems)
        }
    }

    private func open(_ item: Item, on host: FormHost) -> UUID? {
        guard let drafts else { return nil }
        let close = CloseForm()
        let next = FormHost.Form(
            draft: drafts.draft(key(item)), style: style, wasSignedIn: store.session.isSignedIn,
            content: AnyView(carry.apply(to: form(item) { close.now() }.plSmokeOpened(site))),
            closed: {
                shown = nil
                self.item = nil
            })
        close.now = { [weak host] in host?.end(next) }
        host.show(next)
        return next.id
    }
}

/// The form is made before it has the id its close names.
@MainActor private final class CloseForm { var now: () -> Void = {} }

private struct FormsOfThePages: ViewModifier {
    let host: FormHost
    @Environment(Drafts.self) private var drafts
    @Environment(Store.self) private var store

    func body(content: Content) -> some View {
        content
            .environment(\.formHost, host)
            // The system closes it on a swipe down; one that closed otherwise is no longer the host's.
            .plFormSheet(item: Binding(get: { host.form }, set: { if $0 == nil, let form = host.form { host.putAway(form.id) } })) { form in
                form.content
                    .modifier(FormOnDraft(draft: form.draft, signedOut: form.wasSignedIn && !store.session.isSignedIn, putAway: { host.putAway(form.id) }))
                    .plSheetPresentation(form.style)
            }
            .onChange(of: drafts.clears) { if let form = host.form { host.putAway(form.id) } }
    }
}

/// A form opened inside another panel: it goes with that panel, and its words stay in the app all the same.
struct LocalForm<Form: View>: View {
    let drafts: Drafts?
    let key: DraftKey
    /// Why nothing on it can be saved now, though the page under it is still there.
    var lock: String?
    let close: () -> Void
    @ViewBuilder let form: (@escaping () -> Void) -> Form
    @State private var draft: Draft? = nil

    var body: some View {
        let shown = draft ?? drafts?.draft(key)
        form {
            shown?.done()
            close()
        }
        .modifier(FormOnDraft(draft: shown, signedOut: false, lock: lock, putAway: close))
        .onAppear { if draft == nil { draft = shown } }
    }
}

private struct FormOnDraft: ViewModifier {
    let draft: Draft?
    let signedOut: Bool
    var lock: String?
    let putAway: () -> Void

    func body(content: Content) -> some View {
        content
            .environment(\.draft, draft)
            .environment(\.plSheetLock, signedOut ? FormGroup.signedOut : lock)
            .environment(\.plSheetClosing, PLSheetClosing(isUnsaved: draft?.isHeld == true, waits: signedOut, putAway: putAway))
    }
}
