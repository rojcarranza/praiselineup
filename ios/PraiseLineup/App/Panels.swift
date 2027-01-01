import UIKit

/// The alerts, sheets and full-screen pages that are up, from any page of the app. SwiftUI hands them to UIKit one at a time: a second one
/// asked for while the first is still on its way up never comes, takes the first down with it, and can leave the app unable to show another
/// until it starts again, all while SwiftUI counts it as up.
@MainActor
enum Panels {
    /// Returns once none is on its way up or down. UIKit hears of a panel only after SwiftUI has drawn the change that asks for it, so one look
    /// that finds nothing moving is not enough.
    static func atRest() async {
        var looksAtRest = 0
        while looksAtRest < 3 {
            try? await Task.sleep(for: .milliseconds(16))
            looksAtRest = isMoving ? 0 : looksAtRest + 1
        }
    }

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
    private static var isMoving: Bool {
        windows.contains { window in
            sequence(first: window.rootViewController) { $0?.presentedViewController }.contains { $0?.isBeingPresented == true || $0?.isBeingDismissed == true }
        }
    }
}
