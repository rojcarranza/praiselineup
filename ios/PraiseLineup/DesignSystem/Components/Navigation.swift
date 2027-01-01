import SwiftUI

// MARK: Nav bar

/// A custom large-title header (eyebrow, Newsreader title, leading and trailing controls).
/// Screens inside the app's NavigationStack use the system bar styled by `PLAppearance`; this is for custom chrome.
struct PLNavBar<Leading: View, Trailing: View>: View {
    let title: String
    var eyebrow: String?
    var large = true
    var backLabel: String?
    var onBack: (() -> Void)?
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PLSpace.s4) {
                HStack(spacing: PLSpace.s4) {
                    if let onBack {
                        Button(action: onBack) {
                            HStack(spacing: 2) {
                                PLIcon(name: "chevron-left", size: 24, color: PLColor.accent)
                                if let backLabel { Text(backLabel).plText(.body, color: PLColor.accent) }
                            }
                            .frame(minHeight: PLLayout.navBarHeight)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(backLabel.map { String(localized: "Back to \($0)") } ?? String(localized: "Back"))
                    }
                    leading()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !large {
                    plLocalized(title).plText(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
                }
                HStack(spacing: PLSpace.s4) { trailing() }.frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, PLSpace.s5)
            .frame(minHeight: PLLayout.navBarHeight)
            if large {
                VStack(alignment: .leading, spacing: 2) {
                    if let eyebrow { Text(eyebrow).plText(.overline, color: PLColor.accent) }
                    plLocalized(title).plText(.displayL).accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, PLLayout.screenMargin).padding(.top, 2).padding(.bottom, 10)
            }
        }
    }
}

extension PLNavBar where Leading == EmptyView {
    init(
        title: String, eyebrow: String? = nil, large: Bool = true, backLabel: String? = nil, onBack: (() -> Void)? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.init(title: title, eyebrow: eyebrow, large: large, backLabel: backLabel, onBack: onBack, leading: { EmptyView() }, trailing: trailing)
    }
}

extension PLNavBar where Leading == EmptyView, Trailing == EmptyView {
    init(title: String, eyebrow: String? = nil, large: Bool = true, backLabel: String? = nil, onBack: (() -> Void)? = nil) {
        self.init(title: title, eyebrow: eyebrow, large: large, backLabel: backLabel, onBack: onBack, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

// MARK: Tab bar

struct PLTabItem: Identifiable, Hashable {
    let id: String
    let label: String
    let icon: String
    var badge: Int = 0
}

/// The design's floating glass tab bar. The app shell uses the system tab bar (also glass on this OS) tinted from the same tokens.
struct PLTabBar: View {
    let tabs: [PLTabItem]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { t in
                let on = t.id == selection
                Button {
                    selection = t.id
                } label: {
                    VStack(spacing: 3) {
                        PLIcon(name: t.icon, size: 23, color: on ? PLColor.accent : PLColor.textPrimary)
                        Text(t.label).font(PLFont.sans(600, 11, relativeTo: .caption)).foregroundStyle(on ? PLColor.accent : PLColor.textPrimary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background { if on { Capsule().fill(PLColor.accentSoft) } }
                    .overlay(alignment: .topTrailing) {
                        if t.badge > 0 {
                            Text("\(t.badge)").font(PLFont.sans(700, 10, relativeTo: .caption)).foregroundStyle(.white)
                                .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                                .background(PLColor.palette("red-500"), in: Capsule()).padding(.top, 5).padding(.trailing, 18)
                                .accessibilityLabel("\(t.badge) new")
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(4)
        .frame(minHeight: 62)
        .plGlass(in: Capsule())
        .plAnimation(PLMotion.easeOut, value: selection)
    }
}

// MARK: Sheet

/// Sheet content: title row with a close button, scrolling body and an optional footer.
/// Present it with `.plSheet` so the detent, corner radius and surface follow the design.
struct PLSheetContent<Content: View, Footer: View>: View {
    let title: String
    var onClose: (() -> Void)?
    /// For a sheet too short to keep a footer under its body: the footer sits between the title and the close button, and the sheet gives up its spare padding.
    /// An empty title leaves the footer the whole row.
    var footerInTitleRow = false
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.plSheetLock) private var lock
    @Environment(\.plSheetClosing) private var closing
    @State private var asking = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: PLSpace.s4) {
                if !title.isEmpty {
                    PLFont.sansText(plLocalizedString(title), .title3, typeSize: typeSize).plText(.title3)
                        .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                }
                if footerInTitleRow { footer().disabled(lock != nil) }
                if let onClose { PLIconButton(icon: "x", variant: .secondary, size: 32, label: "Close") { close(onClose) } }
            }
            .padding(.leading, PLLayout.sheetMargin).padding(.trailing, PLSpace.s5).padding(.top, footerInTitleRow ? PLSpace.s5 : PLSpace.s8).padding(
                .bottom, footerInTitleRow ? PLSpace.s2 : PLSpace.s4)
            if let lock {
                Text(lock).plText(.subhead, color: PLColor.danger).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, PLLayout.sheetMargin).padding(.bottom, PLSpace.s4).accessibilityIdentifier("sheet-lock")
            }
            ScrollView {
                content().padding(.horizontal, PLLayout.sheetMargin).padding(.top, PLSpace.s2).padding(.bottom, PLSpace.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            let f = footer().disabled(lock != nil)
            if Footer.self != EmptyView.self, !footerInTitleRow { f.padding(.horizontal, PLLayout.sheetMargin).padding(.top, PLSpace.s4) }
        }
        .padding(.bottom, footerInTitleRow ? 0 : PLSpace.s4)
        .background(PLColor.surfaceRaised)
        // What it is about is gone, so no page would open it again: the words go only by the X, which asks.
        .interactiveDismissDisabled(lock != nil && closing.isUnsaved && !closing.waits)
        .alert("Discard your changes?", isPresented: $asking) {
            Button("Discard changes", role: .destructive) { onClose?() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("What you changed on this screen is not saved.")
        }
    }

    private func close(_ onClose: () -> Void) {
        if closing.isUnsaved, closing.waits { closing.putAway() } else if closing.isUnsaved { asking = true } else { onClose() }
    }
}

extension PLSheetContent where Footer == EmptyView {
    init(title: String, onClose: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, onClose: onClose, content: content, footer: { EmptyView() })
    }
}

extension EnvironmentValues {
    /// Why a sheet's footer cannot be used now, shown under its title; nil leaves the sheet as it is.
    @Entry var plSheetLock: String?
    @Entry var plSheetClosing = PLSheetClosing()
}

/// What a sheet's X does with what a person put on it.
struct PLSheetClosing {
    /// Something on it is not saved, so the X asks first.
    var isUnsaved = false
    /// It cannot be saved now and can later: then the X keeps it and asks nothing.
    var waits = false
    /// Closes the sheet and keeps its work.
    var putAway: () -> Void = {}
}

/// How a sheet stands on the screen.
struct PLSheetStyle {
    var detent = PLSheetDetent.medium
    var takesTyping = false
    var followsKeyboard = false
}

enum PLSheetDetent { case auto, tall, medium, large }

extension PLSheetDetent {
    /// The sheet's height for a keyboard whose top is at `keyboardTop` (nil while none is up) that stops short of the system's lower top floor.
    /// With the keyboard up, a large sheet rises to one of two floors, 42 or 76 points from the screen's top, by whether the app has turned since launch;
    /// a sheet below both sits on the keyboard in one place (task PREB-48). 76 is the lower floor measured on iOS 27.0 and 27.2.
    static func height(clearOfKeyboardTop keyboardTop: CGFloat?) -> CGFloat {
        min(keyboardTop == nil ? 640 : 600, (keyboardTop ?? .infinity) - 76)
    }
}

extension View {
    /// Reports the top edge of the on-screen keyboard, or nil when none reaches the screen's bottom (hidden, or floating).
    func onKeyboardTop(_ perform: @escaping (CGFloat?) -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            #if PL_SHARE_EXTENSION
                // A share extension has no UIApplication: its one screen is the main one.
                let screenHeight: CGFloat? = UIScreen.main.bounds.height
            #else
                let screenHeight = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds.height
            #endif
            guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, let screen = screenHeight else { return }
            perform(end.minY < screen && end.maxY >= screen ? end.minY : nil)
        }
    }
}

// MARK: Pushed page

/// How to make the page a screen opens over itself: one object for as long as that screen lives, given the screen's newest closure on each redraw.
@MainActor private final class PushedPageMaker<Page: View> {
    var make: () -> Page
    init(_ make: @escaping () -> Page) { self.make = make }
}

/// The page a stack opens by itself over the page `plPush` pushed. SwiftUI closes a pushed page, with what was typed on it, as soon as the
/// stack's path grows. So while one is up, a stack that opens pages by itself keeps the new page out of its path and hands it over here, and
/// the pushed page pushes it. It is one object for as long as the stack lives: an iPhone hands no new environment value to a page that
/// another covers, so a page handed over as a value opened and then never closed, while a change in an object the covered page reads reaches it.
@MainActor @Observable final class PLPageOver {
    struct Page: Hashable {
        let id: AnyHashable
        let view: () -> AnyView

        nonisolated static func == (a: Self, b: Self) -> Bool { a.id == b.id }
        nonisolated func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    var page: Page?
    /// Told whether a page `plPush` pushed is up in the stack.
    @ObservationIgnored var pushed: (Bool) -> Void = { _ in }
    /// The person went back from the page.
    @ObservationIgnored var closed: () -> Void = {}

    fileprivate func wentBack() {
        page = nil
        closed()
    }
}

extension EnvironmentValues {
    @Entry var plPageOver: PLPageOver?
}

/// The page SwiftUI is handed to push. It holds the maker, not the page or a closure, because the stack hands it over again each time it
/// updates, and each new value redraws both pages and updates the stack once more. SwiftUI knows two pages for the same value only once it
/// has worked out, on a background queue, how to compare their type; until then it compares their bytes, and neither the setlist editor nor
/// a closure that holds the song matched. Edit setlist and Edit as text redrew thousands of times on a busy device (issue #1434).
private struct PushedPage<Page: View>: View {
    let maker: PushedPageMaker<Page>
    @Environment(\.plPageOver) private var over

    var body: some View {
        if let over {
            maker.make().navigationDestination(item: Binding(get: { over.page }, set: { if $0 == nil { over.wentBack() } })) { $0.view() }
        } else {
            maker.make()
        }
    }
}

private struct PagePush<Page: View>: ViewModifier {
    @Binding var isPresented: Bool
    let page: () -> Page
    @State private var maker: PushedPageMaker<Page>
    @Environment(\.plPageOver) private var over

    init(isPresented: Binding<Bool>, page: @escaping () -> Page) {
        _isPresented = isPresented
        self.page = page
        _maker = State(initialValue: PushedPageMaker(page))
    }

    func body(content: Content) -> some View {
        maker.make = page
        return content.navigationDestination(isPresented: $isPresented) { PushedPage(maker: maker) }
            .onChange(of: isPresented, initial: true) { _, up in over?.pushed(up) }
    }
}

/// Gives a sheet the height of `PLSheetDetent.height(clearOfKeyboardTop:)`, following the keyboard.
private struct KeyboardFittedDetent: ViewModifier {
    @State private var keyboardTop: CGFloat?
    func body(content: Content) -> some View {
        content
            .presentationDetents([.height(PLSheetDetent.height(clearOfKeyboardTop: keyboardTop))])
            .onKeyboardTop { keyboardTop = $0 }
    }
}

// MARK: Presenting

/// What a sheet or full-screen cover is handed again from the screen that opens it.
///
/// An iPad app running on a Mac draws a sheet's or full-screen cover's content without the objects its presenter has in the environment,
/// where an iPhone and an iPad pass them on: the first `@Environment(Store.self)` in the panel stops the app with "No Observable
/// object of type Store found" (PLS-922, measured on macOS 27 running the iOS 27 app; Add a song of your own, Build a setlist and
/// stage mode all closed the app). Each place that puts objects in the environment for the screens below adds a layer that puts them in
/// again, and `plSheet` and `plFullScreenCover` apply every layer to what they present, so every panel goes through those two.
/// This file also builds into the Share extension, which names none of the app's objects and adds no layer.
struct PLPresentationCarry: Equatable {
    /// One place's objects. A layer is made once and kept: carries compare by their layers' identity, so a redraw of the view that sets
    /// one does not redraw every presenter below it.
    final class Layer {
        fileprivate let apply: @MainActor (AnyView) -> AnyView
        init(_ apply: @escaping @MainActor (AnyView) -> AnyView) { self.apply = apply }
    }

    private var layers: [Layer] = []

    /// This carry with `layer` inside it: where both put an object of the same type, the inner one's wins, as it does on the iPad.
    func adding(_ layer: Layer) -> PLPresentationCarry {
        var carry = self
        carry.layers.append(layer)
        return carry
    }

    /// `content` with every layer's objects and this carry, so a panel the presented content opens gets them in turn.
    @MainActor func apply<Content: View>(to content: Content) -> some View {
        layers.reversed().reduce(AnyView(content)) { view, layer in layer.apply(view) }
            .environment(\.plPresentationCarry, self)
    }

    static func == (a: PLPresentationCarry, b: PLPresentationCarry) -> Bool { a.layers.elementsEqual(b.layers, by: ===) }
}

extension EnvironmentValues {
    @Entry var plPresentationCarry = PLPresentationCarry()
}

private struct CarriedSheet<Sheet: View>: ViewModifier {
    let isPresented: Binding<Bool>
    let site: PLPanelSite
    let sheet: () -> Sheet
    @Environment(\.plPresentationCarry) private var carry

    func body(content: Content) -> some View {
        content.sheet(isPresented: isPresented) { carry.apply(to: sheet().plSmokeOpened(site)) }
            .plSmokePanel(site, showing: Sheet.self, isPresented)
    }
}

private struct CarriedItemSheet<Item: Identifiable, Sheet: View>: ViewModifier {
    let item: Binding<Item?>
    let site: PLPanelSite
    let smokeItems: () -> [Item]
    let sheet: (Item) -> Sheet
    @Environment(\.plPresentationCarry) private var carry

    func body(content: Content) -> some View {
        content.sheet(item: item) { carry.apply(to: sheet($0).plSmokeOpened(site)) }
            .plSmokePanel(site, showing: Sheet.self, item, smokeItems)
    }
}

private struct CarriedForm<Item: Identifiable, Form: View>: ViewModifier {
    @Binding var item: Item?
    let form: (Item) -> Form
    @Environment(\.plPresentationCarry) private var carry

    func body(content: Content) -> some View { content.sheet(item: $item) { carry.apply(to: form($0)) } }
}

extension View {
    /// Presents a form of `plForm`, which gives it its own style and tells the smoke check of it. Anything else opens with `plSheet`.
    func plFormSheet<Item: Identifiable, Form: View>(item: Binding<Item?>, @ViewBuilder form: @escaping (Item) -> Form) -> some View {
        modifier(CarriedForm(item: item, form: form))
    }
}

private struct CarriedCover<Cover: View>: ViewModifier {
    let isPresented: Binding<Bool>
    let site: PLPanelSite
    let cover: () -> Cover
    @Environment(\.plPresentationCarry) private var carry

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: isPresented) { carry.apply(to: cover().plSmokeOpened(site)) }
            .plSmokePanel(site, showing: Cover.self, isPresented)
    }
}

private struct CarriedItemCover<Item: Identifiable, Cover: View>: ViewModifier {
    let item: Binding<Item?>
    let site: PLPanelSite
    let smokeItems: () -> [Item]
    let cover: (Item) -> Cover
    @Environment(\.plPresentationCarry) private var carry

    func body(content: Content) -> some View {
        content.fullScreenCover(item: item) { carry.apply(to: cover($0).plSmokeOpened(site)) }
            .plSmokePanel(site, showing: Cover.self, item, smokeItems)
    }
}

/// Where a panel is presented from, which the Mac smoke check reports (`MacSmoke`).
struct PLPanelSite {
    let file: String
    let line: Int
    /// No button opens it on this device, so the check must not either: the system would stop the app.
    var skipped = false
}

extension View {
    /// The panel's content says it was drawn: a panel counts as opened only here, however it came up.
    func plSmokeOpened(_ site: PLPanelSite) -> some View {
        #if DEBUG && !PL_SHARE_EXTENSION
            onAppear { if MacSmoke.isOn { MacSmoke.log("opened \(MacSmoke.name(site))") } }
        #else
            self
        #endif
    }

    func plSmokePanel<Panel: View>(_ site: PLPanelSite, showing: Panel.Type, _ isPresented: Binding<Bool>) -> some View {
        #if DEBUG && !PL_SHARE_EXTENSION
            modifier(
                SmokeOffer(site: site) {
                    [.init(shows: "\(showing)", open: { isPresented.wrappedValue = true }, close: { isPresented.wrappedValue = false })]
                })
        #else
            self
        #endif
    }

    func plSmokePanel<Item: Identifiable, Panel: View>(
        _ site: PLPanelSite, showing: Panel.Type, _ item: Binding<Item?>, _ items: @escaping () -> [Item]
    ) -> some View {
        #if DEBUG && !PL_SHARE_EXTENSION
            modifier(
                SmokeOffer(site: site) {
                    items().map { one in .init(shows: "\(showing)", open: { item.wrappedValue = one }, close: { item.wrappedValue = nil }) }
                })
        #else
            self
        #endif
    }
}

#if DEBUG && !PL_SHARE_EXTENSION
    /// Offers a page's panels to the Mac smoke check while the page is up.
    private struct SmokeOffer: ViewModifier {
        let site: PLPanelSite
        let panels: () -> [MacSmoke.Panel]
        @State private var page = UUID()

        func body(content: Content) -> some View {
            content
                .onAppear { if MacSmoke.isOn { MacSmoke.offer(site, from: page, panels()) } }
                .onDisappear { if MacSmoke.isOn { MacSmoke.withdraw(site, from: page) } }
        }
    }
#endif

extension Binding where Value == Bool {
    /// This binding, with `open` doing what setting it to true does in the Mac smoke check.
    @MainActor func plSmokeOpens(_ open: (() -> Void)?) -> Binding<Bool> {
        #if DEBUG && !PL_SHARE_EXTENSION
            if MacSmoke.isOn, let open {
                return Binding(get: { wrappedValue }, set: { if $0 { open() } else { wrappedValue = false } })
            }
        #endif
        return self
    }
}

extension View {
    /// `smokeOpen` is for a panel whose binding cannot be set to true, `smokeItems` for the items the Mac smoke check opens a panel with,
    /// `smokeSkips` for one this device cannot show.
    func plSheet<Sheet: View>(
        isPresented: Binding<Bool>,
        detent: PLSheetDetent = .medium,
        takesTyping: Bool = false,
        followsKeyboard: Bool = false,
        smokeOpen: (() -> Void)? = nil,
        file: String = #fileID,
        line: Int = #line,
        @ViewBuilder content: @escaping () -> Sheet
    ) -> some View {
        let site = PLPanelSite(file: file, line: line)
        return modifier(
            CarriedSheet(isPresented: isPresented.plSmokeOpens(smokeOpen), site: site) {
                content().plSheetPresentation(PLSheetStyle(detent: detent, takesTyping: takesTyping, followsKeyboard: followsKeyboard))
            })
    }

    func plSheet<Item: Identifiable, Sheet: View>(
        item: Binding<Item?>,
        detent: PLSheetDetent = .medium,
        takesTyping: Bool = false,
        followsKeyboard: Bool = false,
        smokeItems: @autoclosure @escaping () -> [Item] = [],
        file: String = #fileID,
        line: Int = #line,
        @ViewBuilder content: @escaping (Item) -> Sheet
    ) -> some View {
        let site = PLPanelSite(file: file, line: line)
        return modifier(
            CarriedItemSheet(item: item, site: site, smokeItems: smokeItems) {
                content($0).plSheetPresentation(PLSheetStyle(detent: detent, takesTyping: takesTyping, followsKeyboard: followsKeyboard))
            })
    }

    func plFullScreenCover<Cover: View>(
        isPresented: Binding<Bool>,
        smokeSkips: Bool = false,
        file: String = #fileID,
        line: Int = #line,
        @ViewBuilder content: @escaping () -> Cover
    ) -> some View {
        let site = PLPanelSite(file: file, line: line, skipped: smokeSkips)
        return modifier(CarriedCover(isPresented: isPresented, site: site, cover: content))
    }

    func plFullScreenCover<Item: Identifiable, Cover: View>(
        item: Binding<Item?>,
        smokeItems: @autoclosure @escaping () -> [Item] = [],
        file: String = #fileID,
        line: Int = #line,
        @ViewBuilder content: @escaping (Item) -> Cover
    ) -> some View {
        let site = PLPanelSite(file: file, line: line)
        return modifier(CarriedItemCover(item: item, site: site, smokeItems: smokeItems, cover: content))
    }

    /// Opens a page over this one, in the stack this one stands in; `navigationDestination(isPresented:)` can redraw both without a pause
    /// (`PushedPage`). The page is made once, with what this one holds as it opens: what may change under it, it reads from the store.
    func plPush<Page: View>(isPresented: Binding<Bool>, @ViewBuilder page: @escaping () -> Page) -> some View {
        modifier(PagePush(isPresented: isPresented, page: page))
    }

    /// A column's background, down to the bottom of the screen. As with a sheet, only a screen that takes typing leaves room for the keyboard;
    /// its background reaches past that room, so a keyboard that is not there (see below) leaves no band of another colour.
    func plScreenBackground(_ colour: Color = PLColor.bgApp, takesTyping: Bool = false) -> some View {
        background { colour.ignoresSafeArea() }
            .ignoresSafeArea(takesTyping ? [] : .keyboard)
    }

    /// Pull to refresh that puts the list back at its top once the refresh ends. See `RefreshThatSettles` for why plain `refreshable` does not.
    func plRefreshable(action: @escaping @Sendable () async -> Void) -> some View {
        modifier(RefreshThatSettles(action: action))
    }

    /// Only a sheet that takes typing leaves room for the keyboard. On an iPad rotated after launch, once any keyboard has been up, UIKit
    /// goes on reporting one that is not there, and a sheet that made room for it would leave its body no height at all.
    func plSheetPresentation(_ style: PLSheetStyle) -> some View {
        ignoresSafeArea(style.takesTyping ? [] : .keyboard)
            .background { ScrollEndsPresses().allowsHitTesting(false).accessibilityHidden(true) }
            .modifier(SheetDetents(detent: style.detent, followsKeyboard: style.followsKeyboard))
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(PLRadius.sheet)
            .presentationBackground(PLColor.surfaceRaised)
    }
}

/// Under a large title, in a list taller than the screen, a refresh that outlasts the pull's bounce leaves the list resting where the
/// spinner held it: when the refresh ends, the system takes the spinner's 60 points out of the scroll view's top inset but leaves its
/// offset, so the list sits 60 points below its top, an empty band over the title, until the next touch (PLS-862, measured on iOS 27.0
/// on an iPhone 18 Pro and an iPad Pro 11-inch; a short list, or an inline title, comes back by itself). This scrolls the list back to
/// its top when the refresh has ended and the list stands still past its top, where only that fault leaves it.
private struct RefreshThatSettles: ViewModifier {
    let action: @Sendable () async -> Void
    @State private var refreshing = false
    @State private var pastTop = false
    @State private var still = true
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        content
            .refreshable {
                refreshing = true
                // In a task of its own: under this modifier the refresh's task is cancelled before the action ends, and a reload that
                // reads the server in that task, as Owner admin's does, then fails with a cancelled request and shows the server as
                // unreachable. A sync round already runs in a task of its own.
                await Task { await action() }.value
                refreshing = false
            }
            // The point of tolerance keeps a fractional offset at rest from counting as past the top.
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentOffset.y < -$0.contentInsets.top - 1
            } action: { _, now in
                pastTop = now
                settle()
            }
            .onScrollPhaseChange { _, phase in
                still = phase == .idle
                settle()
            }
            .onChange(of: refreshing) { settle() }
            .scrollPosition($position)
    }

    private func settle() {
        guard !refreshing, still, pastTop else { return }
        withAnimation { position.scrollTo(edge: .top) }
    }
}

private struct SheetDetents: ViewModifier {
    let detent: PLSheetDetent
    let followsKeyboard: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if followsKeyboard {
            content.modifier(KeyboardFittedDetent())
        } else {
            content.presentationDetents(
                detent == .large ? [.large] : detent == .medium ? [.medium, .large] : detent == .tall ? [.height(470), .large] : [.height(360), .large])
        }
    }
}

/// In a sheet, a press that turns into a scroll ends without acting, as it does on a page (#969).
///
/// SwiftUI runs a button's press as a gesture recognizer on the hosting view, above the scroll view, so the scroll view's own cancelling
/// of its content's touches does not reach it. On a page SwiftUI cancels that press when the list starts scrolling. In a sheet it does
/// not (iOS 27.0, iPhone 18 Pro simulator; the sheet's own drag recognizer begins and fails in the same instant as the scroll): a finger
/// that rested on a row for a tenth of a second or more and then scrolled the list opened the row, or picked the key, when it lifted.
/// This watches the sheet's touches and, when a scroll view one of them reaches starts scrolling, cancels the gestures that touch has
/// started on the views between that scroll view and the sheet's hosting view. The sheet's own recognizers sit above the hosting view
/// and are left alone. Only a gesture that has begun is cancelled: a SwiftUI press has begun from the moment the finger lands.
private struct ScrollEndsPresses: UIViewRepresentable {
    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIView(_ uiView: Anchor, context: Context) {}

    final class Anchor: UIView {
        private let watcher = ScrollingTouchWatcher()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            // The hosting view is its controller's view. A SwiftUI key-press responder sits between the two in the responder chain, so the
            // hosting view's next responder is not the controller.
            var responder: UIResponder? = self
            while let next = responder, !(next is UIViewController) { responder = next.next }
            guard let host = (responder as? UIViewController)?.viewIfLoaded, isDescendant(of: host), watcher.view !== host else { return }
            watcher.view?.removeGestureRecognizer(watcher)
            host.addGestureRecognizer(watcher)
        }
    }
}

/// Never recognizes, and never delays, cancels or blocks a touch: it keeps the touches in its view and listens for their scroll views to
/// start scrolling.
private final class ScrollingTouchWatcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var tracked = Set<UITouch>()
    private let watchedPans = NSHashTable<UIGestureRecognizer>.weakObjects()

    init() {
        super.init(target: nil, action: nil)
        delegate = self
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let host = view else { return }
        for touch in touches {
            tracked.insert(touch)
            for pan in touch.gestureRecognizers ?? [] where !watchedPans.contains(pan) {
                guard let scrollView = pan.view as? UIScrollView, scrollView.panGestureRecognizer === pan, scrollView.isDescendant(of: host) else { continue }
                watchedPans.add(pan)
                pan.addTarget(self, action: #selector(scrolled(_:)))
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { forget(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { forget(touches) }
    override func reset() { tracked.removeAll() }

    private func forget(_ touches: Set<UITouch>) {
        tracked.subtract(touches)
        if tracked.isEmpty { state = .failed }
    }

    @objc private func scrolled(_ pan: UIGestureRecognizer) {
        guard pan.state == .began, let scrollView = pan.view, let host = view else { return }
        for touch in tracked where touch.gestureRecognizers?.contains(pan) == true {
            for press in touch.gestureRecognizers ?? [] where press !== self && press !== pan && (press.state == .began || press.state == .changed) {
                guard let pressView = press.view, pressView !== scrollView, scrollView.isDescendant(of: pressView), pressView.isDescendant(of: host) else {
                    continue
                }
                // Turning a recognizer off cancels the gesture it is tracking; turning it back on readies it for the next touch.
                press.isEnabled = false
                press.isEnabled = true
            }
        }
    }
}
