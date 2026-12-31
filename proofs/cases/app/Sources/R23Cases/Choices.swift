import ChordDiagrams
import Domain
import Foundation
import PracticeAudio

@testable import PraiseLineup

/// One launch of the app, with whatever keeps a choice of the person's.
@MainActor
protocol KeepsChoices {
    var store: Store { get }
    var display: DisplaySettings { get }
    var metronome: MetronomeEngine { get }
    var focus: StageFocusState { get }
    var push: PushModel { get }
    var practice: PracticeModel { get }
    var status: AppStatusModel { get }
    var analytics: Analytics { get }
    var calendar: CalendarSync { get }
}

/// Every choice a person makes that the app keeps in its settings, the share panel's or the store's file, by the name R23's cases give it (`R23_cases.py`). The
/// check that nothing is left behind makes them all at once.
@MainActor
enum Choices {
    static let names = [
        "part", "appearance", "stage-look", "old-stage-look", "theme", "text-size", "edit-scope", "song-order", "diagrams", "click-sound", "click-volume",
        "tuner", "pitch", "tuner-sound", "focus", "mute", "goal", "reminder", "reminder-time", "share-target", "owner", "switches", "announcement",
        "counted", "calendar", "plus", "starter-songs", "songbook-pick", "library-name", "library-look", "hidden-guide", "parts",
    ]

    static func make(_ choice: String, in app: some KeepsChoices, settings: UserDefaults, panel: UserDefaults) async {
        switch choice {
        case "part": app.display.choose(.songLeader, holds: .keys)
        case "appearance": app.display.appearance = .dark
        case "stage-look": app.display.stageAppearance = .light
        // Written by builds before the key was renamed.
        case "old-stage-look": settings.set("Dark", forKey: "stageAppearance")
        case "theme": app.display.lightTheme = "sunrise"
        case "text-size": app.display.smallestTextSize = 17
        case "edit-scope": app.display.lastEditScope = .all
        case "song-order": app.display.showSongOrder = false
        case "diagrams": app.display.diagramInstrument = .ukulele
        case "click-sound": app.metronome.sound = .drums
        case "click-volume": app.metronome.volume = 0.3
        case "tuner": TunerChoice(kind: .ukulele, tuning: TunerKind.ukulele.standardTuning).store(in: settings)
        case "pitch": TunerReference.store(432, in: settings)
        case "tuner-sound": TunerSound.store(false, in: settings)
        case "focus": app.focus.turnOn(opensStage: false, hidesBadges: true)
        case "mute": app.push.settings.setMuted(.rota, true)
        case "goal": app.practice.setWeeklyGoal(5)
        case "reminder": app.practice.setReminder(on: true)
        case "reminder-time": app.practice.setReminderMinutes(600)
        case "share-target": ShareHandOff.remember(.group(UUID()), in: panel)
        // The server says these two, about the person who is signed in.
        case "owner": settings.set(UUID().uuidString, forKey: "plAppOwnerAccount")
        case "switches": settings.set(Data(#"{"flags":[],"groupFlags":[]}"#.utf8), forKey: "plLastKnownSwitches")
        case "announcement": app.status.dismiss(AnnouncementDTO(id: UUID(), title: "New", body: "", startsAt: Date()))
        case "counted": _ = app.analytics.body(for: .stageModeUsed)
        case "calendar": await app.calendar.turnOn()
        case "plus": app.store.grantPlus()
        case "starter-songs": app.store.setShowStarterSongs(true)
        case "songbook-pick": app.store.setSongbookPicks(ticked: [app.store.songbookSongs[0].id])
        case "library-name": app.store.setLibraryName("Anna's own")
        case "library-look": app.store.pickLibraryLook(GroupLook(icon: .dove, color: .sky), for: .mine)
        case "hidden-guide": app.store.hideGuide()
        case "parts": app.store.mutate { $0.localParts = ["Harp"] }
        default: fatalError("no choice is named \(choice)")
        }
    }
}
