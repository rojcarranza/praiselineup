import Domain
import Foundation
import UserNotifications

@testable import PraiseLineup

/// Ruth's phone, in a church (open) and a band: the app's own store, practice settings, push code, stage run and reminder plan, and the system,
/// which keeps the planned reminders and brings each at its time. The person's changes are made with the calls the screens make.
///
/// The app's clock cannot be moved, so the time of a case is handed to every call that takes one. Two groups make `practiceTarget` read only those.
@MainActor
final class PlayersPhone {
    private let store: Store, practice: PracticeModel, push: PushModel, run = StageRun()
    private let center = UNUserNotificationCenter.current()
    private(set) var now: Date
    private var inFront = true
    /// The dates the phone has heard of, by their names in the case.
    private var dates: [String: (id: String, start: Date)] = [:]
    /// The band's dates that have a setlist, by their names in the case.
    private var bandSetlists: Set<String> = []
    /// What the person saw or heard of the app's own, in the order it came.
    private(set) var arrived: [(kind: Character, time: Date)] = []

    private var drawn: (planned: [PracticeReminder.Planned], inFront: Bool)?
    private var task: Task<Void, Never>?
    /// The plans still being handed to the system.
    private var handing = 0
    private var addsToHold = 0
    private var heldAdd: CheckedContinuation<Void, Never>?

    init(in folder: URL, name: String, at start: Date) async {
        now = start
        Self.travel(to: "Europe/Amsterdam")
        store = Store(directory: folder)
        store.seedTwoGroups()
        let settings = UserDefaults(suiteName: name)!
        practice = PracticeModel(defaults: settings)
        push = PushModel(settings: NotificationSettings(defaults: settings))
        store.mutate {
            $0.services = []
            for id in $0.parked.keys {
                $0.parked[id]?.dates = []
                $0.parked[id]?.rows.services = []
            }
        }
        store.setProgress(.learning, for: own)
        center.removePendingNotificationRequests(withIdentifiers: await center.pendingNotificationRequests().map(\.identifier))
        center.beforeAdding = { [weak self] in await self?.hearAdd() }
        await push.refreshAccess()
        precondition(store.hasSeveralGroups && push.access == .allowed)
        await redraw()
    }

    private var own: String { store.songs.first { $0.own == true }!.id }
    private var band: UUID { store.groups.first { !$0.isOpen }!.id }

    // MARK: What the person and the group do

    func hear(_ name: String, at start: Date, songs: Bool) async {
        guard inFront else { return }
        let known = dates[name]?.id
        if name.hasPrefix("G") {
            let id = known ?? store.planDate(kind: .service, date: start, place: "", sets: [], assignments: [:]).id
            if known != nil { store.updateDate(id, kind: .service, date: start, place: "", sets: []) }
            let entries = songs ? [LineupEntry(songID: store.songs.first { $0.own != true }!.id)] : []
            store.saveLineup(Lineup(entries: entries), for: id)
            dates[name] = (id, start)
        } else {
            dates[name] = (known ?? UUID().uuidString, start)
            if songs { bandSetlists.insert(name) } else { bandSetlists.remove(name) }
            applyBandDates()
        }
        await redraw()
    }

    func drop(_ name: String) async {
        guard inFront, let gone = dates.removeValue(forKey: name) else { return }
        if name.hasPrefix("G") { store.removeService(gone.id) } else { applyBandDates() }
        await redraw()
    }

    /// `SyncEngine`, once the server listed the dates of a group that is not open.
    private func applyBandDates() {
        let song = store.state.parked[band.uuidString]!.songs[0].id
        let listed = dates.filter { $0.key.hasPrefix("H") }.map { name, date in
            bandDate(date.id, at: date.start, songs: bandSetlists.contains(name) ? [song] : [])
        }
        store.applyParkedDates(listed, to: band)
    }

    /// A date of the band as the server lists it.
    private func bandDate(_ id: String, at start: Date, songs: [String]) -> DateDTO {
        let rows = songs.enumerated().map { place, song in
            ["id": UUID().uuidString, "songID": song, "position": place, "key": "Am", "timeSignature": "4/4", "notes": ""]
        }
        let date: [String: Any] = [
            "id": id, "teamID": UUID().uuidString, "serviceAt": APIClient.iso(start), "title": "", "notes": "", "scriptNote": "", "kind": "gig", "place": "",
            "sets": [], "songs": rows, "roles": [], "publishedAt": APIClient.iso(start),
        ]
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try! decoder.decode(DateDTO.self, from: JSONSerialization.data(withJSONObject: date))
    }

    func remind(_ minute: Int?) async {
        guard inFront else { return }
        practice.setReminder(on: minute != nil)
        if let minute { practice.setReminderMinutes(minute) }
        await redraw()
    }

    func stage(_ on: Bool) async {
        guard inFront else { return }
        if on { run.start(dateID: nil, songIDs: [own]) } else { run.exit() }
        await redraw()
    }

    func go(toFront: Bool) async {
        guard inFront != toFront else { return }
        inFront = toFront
        await redraw()
    }

    /// The app is gone, and stage mode with it; what the system holds stays.
    func close() async {
        await rest()
        run.exit()
        push.holdsStage = false
        inFront = false
    }

    static func travel(to zone: String) {
        setenv("TZ", zone, 1)
        NSTimeZone.resetSystemTimeZone()
        precondition(TimeZone.current.identifier == zone)
    }

    // MARK: The app's views

    /// `StageRunHost`, then `SchedulesPracticeReminder`: its lines, its key and its task, which SwiftUI cancels when the key changes.
    private func redraw() async {
        push.holdsStage = run.isPlaying
        let dates = store.lineupDates(now: now).map(\.date.date) + (store.isJustMe || !store.hasPlannedDate ? [] : store.services.map(\.date))
        let on = practice.reminderOn && push.access == .allowed
        let planned =
            on
            ? PracticeReminder.plan(
                now: now, minutes: practice.reminderMinutes, target: store.practiceTarget(now: now), dates: dates, log: practice.log,
                stageRunning: push.holdsStage) : []
        if drawn.map({ $0.planned != planned || $0.inFront != inFront }) ?? true {
            drawn = (planned, inFront)
            task?.cancel()
            handing += 1
            task = Task {
                await PracticeReminder.replace(with: planned)
                handing -= 1
            }
        }
        await rest()
    }

    // MARK: The system

    /// The `n`-th reminder handed over from now on waits until `letGo`.
    func hold(_ n: Int) { addsToHold = n }

    private func hearAdd() async {
        guard addsToHold > 0 else { return }
        addsToHold -= 1
        if addsToHold == 0 { await withCheckedContinuation { heldAdd = $0 } }
    }

    func letGo() async {
        precondition(heldAdd != nil, "no reminder waits")
        heldAdd?.resume()
        heldAdd = nil
        await rest()
    }

    /// Returns once only what a case holds is still on its way. A plan behind a held reminder may be waiting for it or may overtake it, and
    /// nothing says which, so it gets a second to overtake.
    private func rest() async {
        let start = ContinuousClock.now
        while handing > (heldAdd == nil ? 0 : 1), heldAdd == nil || ContinuousClock.now - start < .seconds(1) {
            try? await Task.sleep(for: .microseconds(200))
        }
    }

    /// When the system brings a reminder: as its own trigger does, at the planned hour of the zone it names, or else of the zone the phone is in.
    private func time(of request: UNNotificationRequest) -> Date {
        let parts = request.trigger!.dateComponents
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = parts.timeZone ?? .current
        return calendar.date(from: parts)!
    }

    func wait(until end: Date) async {
        precondition(heldAdd == nil && handing == 0, "a plan is still on its way")
        let due = await center.pendingNotificationRequests().map { (request: $0, time: time(of: $0)) }.filter { $0.time <= end }
        center.removePendingNotificationRequests(withIdentifiers: due.map(\.request.identifier))
        for (request, time) in due.sorted(by: { $0.time < $1.time }) where time > now { bring(request.content.userInfo, "p", time) }
        now = max(now, end)
    }

    /// The server sends its day-before reminder, unless a date starts within 3 hours, which it looks up itself.
    func dayBefore() {
        guard !dates.values.contains(where: { now >= $0.start - 3 * 60 * 60 && now < $0.start }) else { return }
        bring(["kind": "reminder"], "d", now)
    }

    /// With the app in front, the system asks it first.
    private func bring(_ userInfo: [AnyHashable: Any], _ kind: Character, _ time: Date) {
        if !inFront || !push.present(userInfo: userInfo).isEmpty { arrived.append((kind, time)) }
    }
}
