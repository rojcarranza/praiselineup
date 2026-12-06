import SwiftUI

/// Logs practice on the song page while its click or band plays (Today's practice, PRD 6.2): the time played goes to this device's practice
/// log for the song on screen, every 15 seconds and once more when it stops, so a song played for two minutes in a day counts. Nothing is
/// sent anywhere. Off while Today's practice's switch is off.
private struct LogsPractice: ViewModifier {
    /// The song on screen, as the store keeps its id.
    var songID: String
    /// The song page's own click or band is sounding. A section loop plays through the click, so its time counts too.
    var playing: Bool

    @Environment(ChurchStore.self) private var store
    @Environment(PracticeModel.self) private var practice

    /// How often time played is written while it goes on, so a page that is killed loses at most this much.
    private static let step: Duration = .seconds(15)

    func body(content: Content) -> some View {
        let on = playing && store.practiceTodayOn
        content.task(id: on ? songID : nil) {
            guard on else { return }
            // Elapsed time is read from the device's uptime, which a clock change cannot move; the day is the app's (PLClock).
            var last = ContinuousClock.now
            while true {
                let cancelled = (try? await Task.sleep(for: Self.step)) == nil
                let now = ContinuousClock.now
                let seconds = Int((now - last).components.seconds)
                last = now
                practice.send(.played(song: songID, seconds: seconds, day: PracticeDay(PLClock.now)))
                if cancelled || Task.isCancelled { return }
            }
        }
    }
}

extension View {
    func logsPractice(songID: String, playing: Bool) -> some View { modifier(LogsPractice(songID: songID, playing: playing)) }
}
