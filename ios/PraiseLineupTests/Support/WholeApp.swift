import SwiftUI
import XCTest

@testable import Domain
@testable import PraiseLineup

/// The app's own root view, drawn in a window over a store and a sign-in of the test's own, so a test meets the screens the way a person
/// does: opened from their own page, inside the iPhone's tabs. It opens a panel through the hook the Mac smoke check uses, reads the screen
/// and presses its buttons through accessibility, and types with the keyboard's own call.
@MainActor
final class WholeApp {
    static let church = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
    static let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
    static let bandTeam = UUID(uuidString: "7E0481C8-C4FA-45E4-A5F3-32083E14130E")!
    static let song = "11111111-1111-1111-1111-111111111111"
    static let date = "sun-1"
    static let event = "AAAAAAAA-0000-4000-8000-000000000001"

    let store = Store(directory: nil)
    let account: AccountModel
    let nav: AppNav
    let gate = LeaveGate()
    let drafts = Drafts()
    let push = PushModel()
    let run = StageRun()
    private let window: UIWindow
    private let page: UIHostingController<AnyView>
    private let wasRead = ScreenReading.isOn
    /// Outside a scene of SwiftUI's own the root view reads that the app is in the background. So no server round of its own joins the change a
    /// test makes, but it also lets the screen lock, which `ScreenAwakeTests` reads from the app that hosts the tests.
    private let wasAwake = UIApplication.shared.isIdleTimerDisabled
    private let defaultsName = "whole-app-\(UUID().uuidString)"

    /// Ruth leads New Life Church, which is open, and The Wanderers. The church has a song on its next date, an event and a person without
    /// the app. `wide` draws the iPad's pages beside each other in place of the iPhone's tabs.
    init(launch: SongLaunch = SongLaunch(), firstRun: FirstRunStep? = nil, wide: Bool = false) throws {
        MacSmoke.isOn = true
        ScreenReading.set(true)
        SyncStub.reset()
        store.seedTwoGroups(repro: "leads")
        store.seedGroupEvents("events-admin")
        store.mutate {
            $0.sync?.people = [PersonDTO(id: UUID(), displayName: "Joost Bakker", userID: nil)]
            $0.lineups = [Self.date: Lineup(entries: [LineupEntry(songID: Self.song)])]
            // A second section, so the song has an order to change.
            for index in $0.customSongs.indices where $0.customSongs[index].id == Self.song {
                $0.customSongs[index].chordPro += "\n{start_of_chorus: Chorus}\n[G]Morning by [D]morning new mercies I see\n{end_of_chorus}"
            }
        }
        let web = URLSessionConfiguration.ephemeral
        web.protocolClasses = [SyncStub.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(token: "tok"), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: web),
            photosDirectory: nil)
        drafts.follow(account, store, gate: gate)
        nav = AppNav(facts: NavFacts(store: store, drafts: drafts))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: defaultsName))
        let recordings = RecordingSession()
        let deps = AppDependencies(
            settings: DisplaySettings(defaults: defaults), store: store, account: account,
            sync: SyncEngine(store: store, account: account, clock: ManualClock()),
            plus: PlusModel(store: store, account: account, storefront: FakeStorefront(mode: "empty"), reportsToServer: false),
            appStatus: AppStatusModel(account: account, defaults: defaults), recentlyOpened: RecentlyOpened(defaults: defaults), libraryNav: LibraryNav(),
            leaveGate: gate, drafts: drafts, nav: nav, push: push, calendar: CalendarSync(defaults: defaults),
            spotify: SpotifyAccount(storage: MemorySpotifyStorage()),
            playback: SpotifyPlayback(session: recordings), appleMusic: AppleMusicPlayback(session: recordings), recordings: recordings,
            chordTimer: ChordTimer(), diagnostics: nil, songLaunch: launch, songEditorDemo: nil, firstRunRoute: nil, inviteCode: nil)
        let carry = PLPresentationCarry.Layer { AnyView($0.modifier(SharedObjects(deps: deps))) }
        let root = RootView(firstRun: FirstRunFlow(route: firstRun, identity: firstRun == nil, signedIn: true, inviteCode: nil), run: run)
            .modifier(SharedObjects(deps: deps)).environment(\.plPresentationCarry, PLPresentationCarry().adding(carry))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        // A window of its own, as a person's app has: in one used before, the line note sheet closed on a change it otherwise stays open for.
        window = UIWindow(windowScene: scene)
        window.traitOverrides.horizontalSizeClass = wide ? .regular : .compact
        page = UIHostingController(rootView: AnyView(root))
        window.rootViewController = page
        // Every page and panel still comes and goes in its own order, only without the wait for a person's eye.
        window.layer.speed = 100
        window.makeKeyAndVisible()
    }

    /// Lets the panels come and go as slowly as they do for a person, for a test of a moment in between.
    func movesAtItsOwnPace() { window.layer.speed = 1 }
    /// Whether the panel in front is still on its way up.
    var isOpeningAPanel: Bool { panelsUp.last?.isBeingPresented == true }

    /// Does to UIKit what a tap on Share does: it asks for the system's share sheet, which UIKit shows, and lets the app see, only some time later.
    func share() {
        let sheet = UIActivityViewController(activityItems: ["Morning by morning"], applicationActivities: nil)
        // An iPad shows it beside what was tapped, and stops an app that does not say what that is.
        sheet.popoverPresentationController?.sourceView = window.rootViewController?.view
        window.rootViewController?.present(sheet, animated: true)
    }

    /// Takes the app off the screen and waits until its pages are gone: a page that goes takes back the panels it offered, by a name the
    /// next app's page gives its own too.
    func close() async throws {
        // A start that still looks for its page would look for it, and show it, in the next app.
        _ = run.exit()
        window.rootViewController?.dismiss(animated: false)
        // UIKit keeps the page for a while, and its root view would answer the next app's start too. SwiftUI only takes it down in a window.
        page.rootView = AnyView(EmptyView())
        try await wait("the end of the app's pages") { !MacSmoke.isOffering }
        window.rootViewController = nil
        window.isHidden = true
        UserDefaults.standard.removePersistentDomain(forName: defaultsName)
        MacSmoke.isOn = false
        ScreenReading.set(wasRead)
        UIApplication.shared.isIdleTimerDisabled = wasAwake
    }

    // MARK: Reading

    /// What VoiceOver reads on screen, in order.
    var elements: [NSObject] { nodes.filter(\.isAccessibilityElement) }
    /// The same with the containers between them, which can carry actions of their own.
    private var nodes: [NSObject] { nodes(in: window) }
    private func nodes(in place: UIView) -> [NSObject] {
        func walk(_ item: NSObject, into found: inout [NSObject], depth: Int) {
            guard depth < 60 else { return }
            found.append(item)
            for child in (item.accessibilityElements as? [NSObject]) ?? (item as? UIView)?.subviews ?? [] { walk(child, into: &found, depth: depth + 1) }
        }
        var found: [NSObject] = []
        walk(place, into: &found, depth: 0)
        return found
    }

    var labels: [String] { elements.map(reading) }
    /// What the panel in front reads; nil when none is up.
    var panelLabels: [String]? { (panelsUp.last?.view).map { nodes(in: $0).filter(\.isAccessibilityElement).map(reading) } }
    private func reading(_ element: NSObject) -> String { [element.accessibilityLabel, element.accessibilityValue].compactMap(\.self).joined(separator: ", ") }

    func shows(_ words: String) -> Bool { labels.contains { $0.contains(words) } || inputs.contains { text(of: $0).contains(words) } }

    /// The fields and text boxes a person can type in, those of the panel in front last.
    private var inputs: [UIView] { inputs(in: window) }
    private func inputs(in place: UIView) -> [UIView] {
        func walk(_ view: UIView) -> [UIView] {
            if let field = view as? UITextField { return field.isEnabled ? [field] : [] }
            if let box = view as? UITextView { return box.isEditable ? [box] : [] }
            return view.subviews.flatMap(walk)
        }
        return walk(place)
    }
    private func text(of input: UIView) -> String { (input as? UITextField)?.text ?? (input as? UITextView)?.text ?? "" }

    /// The red, green and blue of every pixel the element with this label covers in light mode, once its page is scrolled to the end.
    func pixels(of label: String) async throws -> [[UInt8]] {
        window.overrideUserInterfaceStyle = .light
        try await wait("something that reads \(label)") { elements.contains { $0.accessibilityLabel == label } }
        try await rest()
        for page in pages {
            let end = page.contentSize.height + page.adjustedContentInset.bottom - page.bounds.height
            page.contentOffset.y = max(-page.adjustedContentInset.top, end)
        }
        try await rest()
        let element = try XCTUnwrap(elements.last { $0.accessibilityLabel == label })
        let frame = window.convert(element.accessibilityFrame, from: nil)
        guard window.bounds.contains(frame) else { throw Stuck(what: "\(label) in sight, which is at \(frame)", screen: labels) }
        let format = UIGraphicsImageRendererFormat()
        format.preferredRange = .standard
        let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let inPixels = frame.applying(CGAffineTransform(scaleX: picture.scale, y: picture.scale)).integral
        let drawn = try XCTUnwrap(picture.cgImage?.cropping(to: inPixels))
        var bytes = [UInt8](repeating: 0, count: drawn.width * drawn.height * 4)
        try bytes.withUnsafeMutableBytes { place in
            let context = try XCTUnwrap(
                CGContext(
                    data: place.baseAddress, width: drawn.width, height: drawn.height, bitsPerComponent: 8, bytesPerRow: drawn.width * 4,
                    space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(drawn, in: CGRect(x: 0, y: 0, width: drawn.width, height: drawn.height))
        }
        return stride(from: 0, to: bytes.count, by: 4).map { Array(bytes[$0..<$0 + 3]) }
    }
    private var pages: [UIScrollView] {
        func walk(_ view: UIView) -> [UIScrollView] { ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(walk) }
        return walk(window)
    }

    // MARK: Doing

    func wait(_ what: String, seconds: Double = 15, until done: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(seconds)
        while !done() {
            guard ContinuousClock.now < end else { throw Stuck(what: what, screen: labels) }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Waits until no page or panel is on its way and the screen reads the same for five looks in a row.
    func rest() async throws {
        var seen: [String] = []
        var same = 0
        try await wait("a screen at rest") {
            let now = labels
            same = now == seen && !isMoving ? same + 1 : 0
            seen = now
            return same >= 5
        }
    }
    var isAtRest: Bool { !isMoving }
    private var isMoving: Bool {
        func walk(_ page: UIViewController) -> Bool {
            page.transitionCoordinator != nil || page.isBeingPresented || page.isBeingDismissed || page.children.contains(where: walk)
                || page.presentedViewController.map(walk) == true
        }
        return window.rootViewController.map(walk) == true
    }

    struct Stuck: Error, CustomStringConvertible {
        let what: String
        let screen: [String]
        var description: String { "never came: \(what). On screen: \(screen)" }
    }

    /// Opens the panel that shows this type of view, from the page that is up.
    func open(panel view: String, _ number: Int = 0) async throws {
        try await wait("a page that opens \(view)") { MacSmoke.panels(showing: view).count > number }
        // A person can only tap a page that has come to rest, and SwiftUI drops a panel asked for while the page is still on its way.
        try await rest()
        try await arrive { MacSmoke.panels(showing: view)[number].open() }
    }

    /// Does what opens a panel, and waits until the panel is in front: until then the field to type in is one of the page behind it.
    func arrive(_ opens: () async throws -> Void) async throws {
        let before = panelsUp.count
        try await opens()
        try await wait("a panel in front") { panelsUp.count > before }
        try await rest()
    }
    private var panelsUp: [UIViewController] {
        window.rootViewController?.presentedViewController.map { Array(sequence(first: $0) { $0.presentedViewController }) } ?? []
    }

    /// Presses what reads so, the one in front first: a bar button reads twice, and only one of the two takes a press.
    func press(_ label: String) async throws {
        try await wait("a button \(label)") { elements.contains { $0.accessibilityLabel?.hasPrefix(label) == true } }
        // A sheet that a press swaps for another while it is still sliding in takes the other with it.
        try await rest()
        let pressed = elements.reversed().contains { $0.accessibilityLabel?.hasPrefix(label) == true && $0.accessibilityActivate() }
        XCTAssertTrue(pressed || tapInAlert(label), "\(label) cannot be pressed")
    }
    /// An alert's buttons take no press through accessibility on iOS 27.0, where VoiceOver taps them instead, which a test inside the app
    /// cannot do. So the alert in front is told that its button was tapped, by UIKit's own name for that.
    private func tapInAlert(_ label: String) -> Bool {
        let tapped = Selector(("_dismissWithAction:"))
        guard let alert = panelsUp.last as? UIAlertController, alert.responds(to: tapped),
            let action = alert.actions.first(where: { $0.title?.hasPrefix(label) == true })
        else { return false }
        alert.perform(tapped, with: action)
        return true
    }

    /// Does what VoiceOver offers for the element beside its press, such as Move down on a row.
    func act(_ action: String) async throws {
        var found: UIAccessibilityCustomAction?
        try await wait("something with the action \(action)") {
            found = nodes.lazy.compactMap { $0.accessibilityCustomActions?.first { $0.name == action } }.first
            return found != nil
        }
        guard let found else { return }
        if let handler = found.actionHandler { _ = handler(found) } else { _ = found.target?.perform(found.selector, with: found) }
    }

    /// Picks a day in the first date picker of the panel in front.
    func pick(day: Date) async throws {
        try await wait("a date picker") { !datePickers.isEmpty }
        guard let picker = datePickers.first else { return }
        picker.date = day
        picker.sendActions(for: .valueChanged)
    }
    var datePickers: [UIDatePicker] {
        func walk(_ view: UIView) -> [UIDatePicker] { (view as? UIDatePicker).map { [$0] } ?? view.subviews.flatMap(walk) }
        return walk(window)
    }

    func isPicked(_ label: String) -> Bool { elements.contains { $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.selected) } }

    /// Types in the field with this placeholder, or in the last one, of the panel in front or of the page when none is.
    func type(_ words: String, in placeholder: String? = nil) async throws {
        var field: UIView?
        try await wait("a field to type in") {
            field = inputs(in: panelsUp.last?.view ?? window).last { placeholder == nil || ($0 as? UITextField)?.placeholder == placeholder }
            return field != nil
        }
        guard let input = field else { return }
        // SwiftUI follows a field only while it is the one being typed in.
        try await wait("the keyboard in the field") { input.isFirstResponder || input.becomeFirstResponder() }
        // The keyboard asks a field's delegate first, and one that writes the text itself, as the invite code's does, answers no.
        if let text = input as? UITextField, let range = text.selectedTextRange {
            let start = text.offset(from: text.beginningOfDocument, to: range.start)
            let typed = NSRange(location: start, length: text.offset(from: range.start, to: range.end))
            let allowed = text.delegate?.textField?(text, shouldChangeCharactersInRanges: [NSValue(range: typed)], replacementString: words)
            if allowed != false { text.insertText(words) }
        } else {
            (input as? UIKeyInput)?.insertText(words)
        }
        try await wait("\(words) in the field") { shows(words) }
    }

    /// Takes everything out of the field with this placeholder.
    func clear(_ placeholder: String) async throws {
        let fields = { [self] in inputs(in: panelsUp.last?.view ?? window).compactMap { $0 as? UITextField }.filter { $0.placeholder == placeholder } }
        try await wait("a field to clear") { !fields().isEmpty }
        guard let field = fields().last else { return }
        try await wait("the keyboard in the field") { field.isFirstResponder || field.becomeFirstResponder() }
        while field.text?.isEmpty == false { field.deleteBackward() }
        try await rest()
    }
}

/// SwiftUI makes the elements VoiceOver reads only while something reads the screen, which on a simulator nothing does in a unit test. This
/// is the switch a UI test's runner turns on, from the system's own library. A run without a simulator needs none, and must not turn it on:
/// it would be the Mac's.
@MainActor
private enum ScreenReading {
    private static let library = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] == nil ? nil : dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW)

    static var isOn: Bool {
        guard let library, let read = dlsym(library, "_AXSAutomationEnabled") else { return false }
        return unsafeBitCast(read, to: (@convention(c) () -> Int32).self)() != 0
    }

    static func set(_ on: Bool) {
        guard let library, let write = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(write, to: (@convention(c) (Int32) -> Void).self)(on ? 1 : 0)
    }
}
