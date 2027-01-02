import SwiftUI

/// The look of a message (an alert) that the app's root shows over whatever page is up. Welcome is dark whatever the person's Appearance, and
/// iOS lets the page behind a message through: a light one over Welcome is grey, with its buttons' words hard to read. iOS takes a message's
/// look from the whole window as the message opens, so the window turns dark first and the message waits for that.
@MainActor @Observable
final class MessageLook {
    /// The message may come up: its look is settled.
    private(set) var isReady = false
    private(set) var isDark = false

    /// `isAsked` whether a message wants to be up, `onWelcome` whether Welcome is the page under it. The last call wins.
    func follow(isAsked: Bool, onWelcome: Bool) async {
        guard isAsked else {
            isReady = false
            // A message that is fading out still follows the window.
            await Panels.stopMoving()
            if !Task.isCancelled { isDark = false }
            return
        }
        guard !isReady else { return }
        // A sign-in that ends asks a moment before Welcome takes the page's place, which calls this again.
        await Panels.stopMoving()
        guard !Task.isCancelled else { return }
        if isDark != onWelcome {
            isDark = onWelcome
            await Panels.stopMoving()
            guard !Task.isCancelled else { return }
        }
        isReady = true
    }
}

/// Gives the app its look: the person's Appearance, or dark for a message over Welcome.
struct AppLook: ViewModifier {
    let look: MessageLook
    let isAsked: () -> Bool
    let onWelcome: () -> Bool
    @Environment(DisplaySettings.self) private var settings

    private struct Ask: Equatable { let isAsked, onWelcome: Bool }

    func body(content: Content) -> some View {
        let ask = Ask(isAsked: isAsked(), onWelcome: onWelcome())
        content
            .preferredColorScheme(look.isDark ? .dark : settings.appearance.colorScheme)
            .task(id: ask) { await look.follow(isAsked: ask.isAsked, onWelcome: ask.onWelcome) }
    }
}
