import Domain
import Foundation
import UserNotifications

@testable import PraiseLineup

/// The person's calendar, as the app writes it.
@MainActor
final class PaperCalendar: CalendarWriting {
    private(set) var entries: [String: CalendarEntry]
    let hasAccess = true
    init(entries: [String: CalendarEntry] = [:]) { self.entries = entries }
    func requestAccess() async -> Bool { true }
    func save(_ entry: CalendarEntry, replacing id: String?) throws -> String {
        let id = id ?? UUID().uuidString
        entries[id] = entry
        return id
    }
    func remove(_ id: String) { entries[id] = nil }
}

/// The Lock Screen's Live Activity.
@MainActor
final class LockScreen {
    private(set) var words: String?
    private var started = 0
    /// With words, the one an earlier run of the app left there.
    init(words: String? = nil) { self.words = words }

    private func write(_ state: StageActivityAttributes.ContentState, for group: String) { words = "\(group) \(state.title) \(state.nextTitle ?? "")" }
    private var group = ""

    var activities: LiveActivities {
        LiveActivities(
            enabled: { true },
            start: { attributes, state in
                self.started += 1
                self.group = attributes.groupName
                self.write(state, for: self.group)
                return "\(self.started)"
            },
            update: { id, state in await MainActor.run { if id == "\(self.started)", self.words != nil { self.write(state, for: self.group) } } },
            end: { id in await MainActor.run { if id == "\(self.started)" { self.words = nil } } },
            endAll: { but in await MainActor.run { if but != "\(self.started)" { self.words = nil } } })
    }
}

/// What the phone shows of its groups outside the app's own pages, kept up to date as the app's views keep it: `redraw` stands for SwiftUI
/// drawing them again, and repeats the keys and calls of `RootView`, `StageView`, `StageRunHost` and `SchedulesPracticeReminder`.
@MainActor
final class Surfaces {
    private let store: Store
    let calendar: CalendarSync, paper: PaperCalendar
    private let practice: PracticeModel
    let run = StageRun(), lock: LockScreen
    private let activity: StageActivity
    private var drawn: [String: AnyHashable] = [:]
    private var reminderTask: Task<Void, Never>?
    private var reminderPlan: [PracticeReminder.Planned]?
    /// The plans of reminders the system is still being handed.
    private(set) var planning = 0

    init(_ store: Store, settings: UserDefaults, practice: PracticeModel? = nil, paper: PaperCalendar = PaperCalendar(), lock: LockScreen = LockScreen()) {
        self.store = store
        self.paper = paper
        self.lock = lock
        calendar = CalendarSync(writer: paper, defaults: settings)
        self.practice = practice ?? PracticeModel(defaults: settings)
        activity = StageActivity(liveActivities: lock.activities, marks: settings)
    }

    func remind(_ on: Bool) { practice.setReminder(on: on) }

    func startStage() {
        let date = store.isJustMe ? nil : store.nextDate.id
        let answer = run.start(dateID: date, songIDs: store.stageSongs(on: date).map(\.id))
        precondition(answer == .none, "stage mode did not open: \(answer)")
    }

    /// `.task(id:)` and `.onChange(of:)`: the work runs when what it depends on is not what it was.
    private func on<Key: Hashable>(_ name: String, _ key: Key, _ work: () -> Void) {
        guard drawn[name] != AnyHashable(key) else { return }
        drawn[name] = AnyHashable(key)
        work()
    }

    private var stale = true

    /// Draws again until nothing it read has changed since, as SwiftUI does.
    func redraw() {
        while stale {
            stale = false
            withObservationTracking(draw) { MainActor.assumeIsolated { self.stale = true } }
        }
    }

    private func draw() {
        let widget = WidgetSnapshot.make(from: store)
        if NextDateSnapshot.read() != widget { WidgetSnapshot.publish(widget) }
        ReminderSongsFile.publish(ReminderSongsFile.make(from: store))
        SharedSongsSnapshot.publish(SharedSongsSnapshot.make(from: store))
        calendar.refresh(from: store)
        redrawReminders()
        redrawStage()
    }

    private func redrawReminders() {
        let dates = store.lineupDates().map(\.date.date) + (store.isJustMe || !store.hasPlannedDate ? [] : store.services.map(\.date))
        let planned =
            practice.reminderOn
            ? PracticeReminder.plan(
                now: PLClock.now, minutes: practice.reminderMinutes, target: store.practiceTarget(), dates: dates, log: practice.log,
                stageRunning: run.isPlaying) : []
        guard planned != reminderPlan else { return }
        reminderPlan = planned
        reminderTask?.cancel()
        planning += 1
        reminderTask = Task {
            await PracticeReminder.replace(with: planned)
            planning -= 1
        }
    }

    var stageSongs: [Song] {
        guard let play = run.play else { return [] }
        return StageRun.songs(for: play.songIDs, lineup: store.stageSongs(on: play.dateID), library: store.song)
    }

    private func redrawStage() {
        guard let play = run.play else {
            if drawn.removeValue(forKey: "activity") != nil { activity.end() }
            return
        }
        on("lineup", store.stageSongs(on: play.dateID).map(\.id)) { run.lineupChanged(store.stageSongs(on: play.dateID).map(\.id)) }
        let songs = stageSongs.map { (title: $0.title, key: $0.chartKey(store.prefs($0.id))) }
        let name = store.isJustMe ? store.setlist.name : store.teamName
        on("activity", [AnyHashable(name), AnyHashable(StageActivityAttributes.state(songs: songs, index: run.session.index))]) {
            activity.show(groupName: name, songs: songs, index: run.session.index)
        }
    }

    func endLeftoversAtLaunch() { activity.endLeftoversAtLaunch() }
    func finishLockScreen() async { await activity.finishQueuedChanges() }

    /// Every place outside the app's own pages that shows words, with the words.
    var shown: [(place: String, words: String)] {
        var all = stageSongs.map { ("stage mode", "\($0.title) \($0.chordPro)") }
        if let words = lock.words { all.append(("the Lock Screen", words)) }
        let folder = FileManager.sharedWithExtensions!
        for (place, file) in [("the widget", NextDateSnapshot.fileName), ("the share panel", AddToSnapshot.fileName)] {
            if let words = try? String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8) { all.append((place, words)) }
        }
        let push: [AnyHashable: Any] = ["kind": "reminder", "songIDs": GroupsServer.groups.map(\.song)]
        if let words = ReminderSongs.read()?.body(userInfo: push) { all.append(("a day-before reminder", words)) }
        all += paper.entries.values.map { ("the calendar", "\($0.title) \($0.place ?? "")") }
        all += UNUserNotificationCenter.current().plannedWords.map { ("a practice reminder", $0) }
        return all
    }
}
