import AppIntents
import Domain
import SwiftUI
import WidgetKit

/// A request to open stage mode from outside the app: the Shortcuts app, Siri, Spotlight, the Action button or a tapped widget.
/// The app reads it when it is on screen, so a request made while the app was closed is kept until the first screen is up.
@MainActor @Observable
final class StageRequest {
    static let shared = StageRequest()
    /// True from the request until the app takes it, to open stage mode as soon as no panel is still on its way (`Panels`).
    var pending = false

    func request() { pending = true }

    /// True for the address a widget opens: `praiselineup://stage`.
    static func matches(_ url: URL) -> Bool {
        url.scheme == NextDateSnapshot.stageURL.scheme && url.host == NextDateSnapshot.stageURL.host
    }
}

/// "Open stage mode": the shortcut that takes a musician from the lock screen to the chart. It plays the same songs the
/// Stage button on This Sunday plays, and works offline.
struct OpenStageIntent: AppIntent {
    static let title: LocalizedStringResource = "Open stage mode"
    static let description = IntentDescription("Opens PraiseLineup in stage mode with This Sunday's songs, or your setlist.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        StageRequest.shared.request()
        return .result()
    }
}

struct PraiseLineupShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenStageIntent(),
            phrases: ["Open stage mode in \(.applicationName)", "Start stage in \(.applicationName)", "Play \(.applicationName)"],
            shortTitle: "Stage mode",
            systemImageName: "music.note.list"
        )
    }
}

/// Keeps the This Sunday widget current: the snapshot is written to the app group each time This Sunday changes, and the
/// widget is asked to read it again.
@MainActor
enum WidgetSnapshot {
    static func make(from store: Store) -> NextDateSnapshot {
        if store.isJustMe {
            return NextDateSnapshot(
                groupName: store.setlist.name, isPractice: true, date: nil, place: "",
                songs: store.setlistSongs.map { .init(title: $0.title, key: $0.key) })
        }
        let sunday = store.nextDate
        // A member sees the songs once the leader has published them, as This Sunday does.
        let visible = store.isLeader || sunday.lineup.teamSees
        return NextDateSnapshot(
            groupName: store.teamName, isPractice: false, date: sunday.date, place: sunday.place,
            songs: visible ? store.lineup.map { .init(title: $0.title, key: $0.key) } : [], isBand: store.words.isBand)
    }

    static func publish(_ snapshot: NextDateSnapshot) {
        guard NextDateSnapshot.read() != snapshot else { return }
        PLLog.attempt("Writing the widget's lineup", in: PLLog.share) { try snapshot.write() }
        WidgetCenter.shared.reloadAllTimelines()
    }
}

private struct KeepsWidgetCurrent: ViewModifier {
    @Environment(Store.self) private var store
    func body(content: Content) -> some View {
        let snapshot = WidgetSnapshot.make(from: store)
        content.task(id: snapshot) { WidgetSnapshot.publish(snapshot) }
    }
}

extension View {
    func keepsWidgetCurrent() -> some View { modifier(KeepsWidgetCurrent()) }
}
