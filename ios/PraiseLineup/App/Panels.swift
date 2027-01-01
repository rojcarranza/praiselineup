import SwiftUI
import UIKit

/// The alerts, sheets and full-screen pages that are up, from any page of the app. SwiftUI hands them to UIKit one at a time: a second one
/// asked for while the first is still on its way up never comes, takes the first down with it, and can leave the app unable to show another
/// until it starts again, all while SwiftUI counts it as up.
@MainActor
enum Panels {
    /// Returns once none is on its way up or down. A share sheet is on its way for up to a second before UIKit names it anywhere, and all that time
    /// UIKit refuses every other panel, so the last look asks it to take one. It gives up on that after some five seconds.
    static func atRest() async {
        for _ in 0..<100 {
            await stopMoving()
            if await takesAPanel() { return }
        }
    }

    /// Returns once UIKit names none on its way up or down, or the task is cancelled. UIKit hears of a panel only after SwiftUI has drawn the change
    /// that asks for it, so one look that finds nothing moving is not enough.
    static func stopMoving() async {
        var looksAtRest = 0
        while looksAtRest < 3 {
            // A cancelled task's sleep ends at once, so the loop would keep the main actor from the panel it waits for.
            guard (try? await Task.sleep(for: .milliseconds(16))) != nil else { return }
            looksAtRest = isMoving ? 0 : looksAtRest + 1
        }
    }

    /// Whether UIKit would show a panel now: it is asked to show an empty one nobody can see, which goes at once.
    private static func takesAPanel() async -> Bool {
        guard UIApplication.shared.applicationState != .background, let front, !(front is UIAlertController) else { return true }
        let empty = UIViewController()
        empty.modalPresentationStyle = .overFullScreen
        front.present(empty, animated: false)
        guard front.presentedViewController === empty else { return false }
        empty.dismiss(animated: false)
        while front.presentedViewController === empty { try? await Task.sleep(for: .milliseconds(1)) }
        return true
    }

    /// Has SwiftUI draw what the app just asked for and hand its panel to UIKit before anything else can ask for one. SwiftUI does not ask again
    /// for a panel that UIKit refused.
    static func drawNow() {
        guard let page = root?.view else { return }
        page.setNeedsLayout()
        page.layoutIfNeeded()
    }

    /// Shows a page of the app's own over what is up.
    static func show(_ page: UIViewController) { front?.present(page, animated: true) }

    /// Closes the sheet or full-screen page a page has opened over itself, if one is up, and returns once it is gone. For a full-screen page of
    /// the root's own, SwiftUI itself takes down an alert and the root's own sheet, but on an iPad it leaves a page's own up and the root's never comes.
    static func closeAPagesOwn() async {
        guard let root = windows.lazy.compactMap(\.rootViewController).first(where: { $0.presentedViewController != nil }),
            !(root.presentedViewController is UIAlertController)
        else { return }
        root.dismiss(animated: true)
        await atRest()
    }

    private static var windows: [UIWindow] { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows) }
    private static var root: UIViewController? {
        UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
    }
    private static var front: UIViewController? { root.flatMap { Array(sequence(first: $0) { $0.presentedViewController }).last } }
    static var isMoving: Bool {
        windows.contains { window in
            sequence(first: window.rootViewController) { $0?.presentedViewController }.contains { $0?.isBeingPresented == true || $0?.isBeingDismissed == true }
        }
    }
}

/// Stage mode's full-screen page as the screen has it. SwiftUI counts it as up from the moment the app asks for it, also when another panel
/// took it down or its place, and after UIKit refused it once SwiftUI never brings it up again. The app then puts the page up itself.
@MainActor @Observable
final class StageCover {
    enum Step {
        /// The set began and has not been seen on the screen at rest yet. When SwiftUI closes the page now, another panel did it, not the person.
        case comingUp
        /// The page is SwiftUI's own.
        case settled
        /// SwiftUI's page did not come, so this set plays on a page the app shows itself.
        case ownPage
    }
    private(set) var step = Step.settled

    /// Makes the page the app shows itself.
    @ObservationIgnored var makePage: () -> UIViewController = { UIViewController() }
    @ObservationIgnored private weak var page: UIViewController?
    /// A view of the page's own. SwiftUI tells even a page that UIKit refused that it appeared, so only the window counts.
    @ObservationIgnored private weak var mark: UIView?
    private var isUp: Bool { mark?.window != nil }

    /// Brings the run that just began onto the screen. A sheet a page opens over itself in the same moment takes its page down, or its place, so
    /// `makeRoom` closes that sheet first. A run that cannot be shown ends, so it never plays unseen and the next Start works.
    func show(_ run: StageRun, makeRoom: () async -> Void) async {
        step = .comingUp
        Panels.drawNow()
        if await isUpAtRest(while: { run.isPlaying }) || !run.isPlaying {
            step = .settled
            return
        }
        step = .ownPage
        for _ in 0..<3 {
            await Panels.atRest()
            await makeRoom()
            guard run.isPlaying else { return }
            let page = makePage()
            self.page = page
            Panels.show(page)
            if await isUpAtRest(while: { run.isPlaying }) || !run.isPlaying { return }
        }
        run.exit()
    }

    /// Takes down the page the app showed itself once the run has ended. SwiftUI takes down its own.
    func close() { page?.presentingViewController?.dismiss(animated: true) }

    /// Waits until no panel is on its way and says whether the page is up. SwiftUI takes a form down before it asks for the page, so a page that is
    /// not there gets a third of a second in which nothing moves. Looks are counted and not time, so a phone that is busy drawing the page gets
    /// longer, and none counts while the app is in the background.
    private func isUpAtRest(while plays: () -> Bool) async -> Bool {
        var looksAtRest = 0
        while plays(), looksAtRest < (isUp ? 3 : 20) {
            try? await Task.sleep(for: .milliseconds(16))
            if UIApplication.shared.applicationState != .background { looksAtRest = Panels.isMoving ? 0 : looksAtRest + 1 }
        }
        return isUp
    }

    struct Mark: UIViewRepresentable {
        let cover: StageCover

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            cover.mark = view
            return view
        }
        func updateUIView(_ view: UIView, context: Context) {}
    }
}
