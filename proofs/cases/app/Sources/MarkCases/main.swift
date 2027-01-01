import Domain
import Foundation

@testable import PraiseLineup

// R20 and SettingsKept (proofs/tla/ProgressMark.tla) on the app's own store: the orders that break a rule in the spec's broken runs, by name,
// then every order of the spec's steps with 2 picks, 1 change of the capo, 1 lost or refused save, and on a starter song with 1 phone that begins as
// Just me or signs out in place of the capo. The engine that sends does not run here:
// `begin`, `answer` and `refuse` call the store as SyncEngine.send and sendStarterPrefs do.

let groupID = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
let person = UserDTO(id: UUID(uuidString: "5A000000-0000-4000-8000-000000000001")!, displayName: "Ruth Jansen", ageConfirmed16: true)
let groupSong = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03"
let starterSong = "holy"

func rank(_ mark: SongProgress?) -> Int { mark.flatMap { SongProgress.allCases.firstIndex(of: $0) }.map { $0 + 1 } ?? 0 }

/// The person's row for the song, as praiselineup-backend's SongPrefRoutes.swift keeps it: a save changes only the settings it names.
struct Row {
    var json: [String: Any]?

    var mark: SongProgress? { (json?["progress"] as? String).flatMap(SongProgress.init(server:)) }
    var capo: Int { json?["capo"] as? Int ?? 0 }

    mutating func put(_ body: PrefBody) throws {
        let sent = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as! [String: Any]
        let untouched: [String: Any] = ["capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "showDiagrams": false]
        var kept = json ?? untouched
        for name in body.changed { kept[name] = sent[name] ?? untouched[name] }
        json = kept
    }
}

/// One of the person's phones, and what the rules need to know that the app does not keep: the last pick and the last capo made on it that no
/// answer settled.
struct Phone {
    struct Pick: Hashable {
        var number: Int
        var mark: SongProgress?
    }
    struct Save: Hashable {
        var prefs: SongPrefs
        var body: PrefBody
        var pick: Pick?
        var capo: Int?
        var arrived = false

        static func == (a: Save, b: Save) -> Bool {
            a.prefs == b.prefs && a.body == b.body && a.pick == b.pick && a.capo == b.capo && a.arrived == b.arrived
        }
        func hash(into hasher: inout Hasher) { hasher.combine(prefs) }
    }
    var state: SavedState
    var save: Save?
    var pick: Pick?
    /// Each change of the capo in an order has a value of its own, so the value also says which change it was.
    var capo: Int?
}

enum Step: Hashable {
    case pick(Int, SongProgress?)
    case capo(Int)
    case begin(Int)
    case arrive(Int)
    case answer(Int)
    case refuse(Int)
    case lose(Int)
    case pull(Int)
    case signOut(Int)
    case signIn(Int)
}

struct World {
    var phones: [Phone]
    var row = Row()
    var picks = 0
    var capos = 0
    var stops = 0
    var outs = 0
}

struct Broken: Error { var why: String }

@MainActor final class Replay {
    let song: String
    /// One store for both phones: each step puts that phone's saved state in, runs the app's code and takes the state out.
    let store = Store(directory: nil)

    init(song: String) { self.song = song }

    private let account = AccountSnapshot(
        user: person, church: GroupDTO(id: groupID, name: "New Life", country: "NL", ccliLicenceNumber: nil, role: .member))

    /// Both phones signed in, or the second still with nobody known on it.
    func start(justMe: Bool = false) -> World {
        var state = SavedState()
        state.account = account
        state.sync = SyncState(churchID: groupID)
        var other = state
        if justMe {
            store.mutate { $0 = SavedState() }
            store.startJustMe()
            other = store.state
        }
        return World(phones: [Phone(state: state), Phone(state: other)], outs: justMe ? 1 : 0)
    }

    private var isGroupSong: Bool { SavedState.isServerID(song) }

    private var waits: Bool { isGroupSong ? store.outbox.waiting.contains(.prefs(song)) : store.state.hasUnsentStarterPrefs(song) }

    /// Plays one step, or answers nil when it cannot happen here.
    func play(_ step: Step, in before: World) throws -> World? {
        var w = before
        let n =
            switch step {
            case .pick(let n, _), .capo(let n), .begin(let n), .arrive(let n), .answer(let n), .refuse(let n), .lose(let n), .pull(let n),
                .signOut(let n), .signIn(let n):
                n
            }
        var phone = w.phones[n]
        guard canHappen(step, phone, w.row) else { return nil }
        store.mutate { $0 = phone.state }
        let (shown, shownCapo) = (store.prefs(song).progress, store.prefs(song).capo)
        switch step {
        case .pick(_, let mark):
            guard mark != shown else { return nil }
            store.setProgress(mark, for: song)
            w.picks += 1
            phone.pick = .init(number: w.picks, mark: mark)
        case .capo:
            w.capos += 1
            let capo = w.capos
            store.update(song) { $0.capo = capo }
            phone.capo = capo
        case .begin:
            guard waits else { return nil }
            if isGroupSong {
                guard store.beginSending() == .prefs(song) else { throw Broken(why: "the change did not start") }
            }
            let prefs = isGroupSong ? store.prefs(song) : store.starterPrefsToSend()[0].prefs
            phone.save = .init(prefs: prefs, body: store.state.prefBody(prefs), pick: phone.pick, capo: phone.capo)
        case .arrive:
            let save = phone.save!
            let (was, wasCapo) = (w.row.mark, w.row.capo)
            try w.row.put(save.body)
            phone.save?.arrived = true
            if rank(w.row.mark) < rank(was), save.pick == nil || save.pick?.mark != w.row.mark {
                throw Broken(why: "a save lowered the server's mark from \(name(was)) to \(name(w.row.mark)), which was not picked there")
            }
            if w.row.capo != wasCapo, save.capo != w.row.capo {
                throw Broken(why: "a save changed the server's capo from \(wasCapo) to \(w.row.capo), which was not set there")
            }
        case .answer:
            let save = phone.save!
            if isGroupSong {
                store.prefsSettled(song, save.prefs)
                store.finishSending()
            } else {
                store.starterPrefSettled(song, save.prefs)
            }
            settle(&phone, save)
        case .refuse:
            let save = phone.save!
            w.stops += 1
            if isGroupSong {
                store.prefsRefused(song, save.prefs)
                store.refuseSending(because: "Capo must be 0 to 11")
            } else {
                store.starterPrefRefused(song, save.prefs, because: "Capo must be 0 to 11")
            }
            settle(&phone, save)
        case .lose:
            w.stops += 1
            if isGroupSong { store.sendStopped() }
            phone.save = nil
        case .signOut:
            w.outs += 1
            store.dropGroups()
        case .signIn:
            store.startSession(AccountSnapshot(user: person))
            store.setAccount(account)
        case .pull:
            try pull(w.row)
            let now = store.prefs(song).progress
            if rank(now) < rank(shown), phone.pick != nil {
                throw Broken(why: "a pull lowered the phone's mark from \(name(shown)) to \(name(now)) over a pick the server never had")
            }
            if store.prefs(song).capo != shownCapo, phone.capo != nil {
                throw Broken(why: "a pull changed the phone's capo from \(shownCapo) to \(store.prefs(song).capo) over one the server never had")
            }
        }
        phone.state = store.state
        w.phones[n] = phone
        return w
    }

    /// What the pretend side of a step needs; the store decides the rest.
    private func canHappen(_ step: Step, _ phone: Phone, _ row: Row) -> Bool {
        let isSignedIn = phone.state.account != nil
        return switch step {
        case .pick, .capo: true
        case .begin: phone.save == nil && isSignedIn
        case .arrive, .refuse: phone.save?.arrived == false
        case .answer: phone.save?.arrived == true
        case .lose: phone.save != nil
        // The engine sends before it pulls and never pulls during a send.
        case .pull: phone.save == nil && row.json != nil && isSignedIn
        // A group's song leaves the phone with its person.
        case .signOut: phone.save == nil && isSignedIn && !isGroupSong
        case .signIn: !isSignedIn
        }
    }

    private func settle(_ phone: inout Phone, _ save: Phone.Save) {
        if save.pick?.number == phone.pick?.number, save.body.changed.contains("progress") { phone.pick = nil }
        if save.capo == phone.capo, save.body.changed.contains("capo") { phone.capo = nil }
        phone.save = nil
    }

    private func pull(_ row: Row) throws {
        var mine = row.json!
        mine["songID"] = song
        for name in ["chordMarks", "addedChords"] where mine[name] == nil { mine[name] = [Any]() }
        var json: [String: Any] = [
            "notes": [Any](), "serverTime": "2026-12-27T10:00:00Z", "sundays": [Any](), "readyMarks": [Any](), "songs": [Any](), "prefs": [Any](),
        ]
        json[isGroupSong ? "prefs" : "starterPrefs"] = [mine]
        guard let changes = APIClient.decode(ChangesDTO.self, from: try JSONSerialization.data(withJSONObject: json)) else {
            throw Broken(why: "the app cannot read the pretend server's answer")
        }
        store.mutate { _ = $0.applyChanges(changes) }
    }

    /// Everything a later step reads, so two orders that lead to the same place go on as one.
    private struct Place: Hashable {
        struct Side: Hashable {
            var prefs: SongPrefs?
            var waiting: Bool
            var sending: Bool
            var save: Phone.Save?
            var pick: Phone.Pick?
            var capo: Int?
            var isSignedIn: Bool
            /// Whose settings the phone holds, once somebody is known.
            var owner: UUID?
        }
        /// Without their order, since the two phones are alike.
        var sides: Set<Side>
        var row: [String]
        var spent: [Int]
    }

    private func place(_ w: World) -> Place {
        Place(
            sides: Set(
                w.phones.map {
                    let box = $0.state.sync?.outbox
                    return .init(
                        prefs: $0.state.prefs[song], waiting: box?.waiting.contains(.prefs(song)) == true || $0.state.hasUnsentStarterPrefs(song),
                        sending: box?.sending != nil, save: $0.save, pick: $0.pick, capo: $0.capo,
                        isSignedIn: $0.state.account != nil, owner: $0.state.starterPrefsUnsent?.userID)
                }), row: (w.row.json ?? [:]).map { "\($0.key)=\($0.value)" }.sorted(), spent: [w.picks, w.capos, w.stops, w.outs])
    }

    /// Plays every order of the steps within the bounds and answers how many places they lead to.
    func every(picks: Int, capos: Int, stops: Int, outs: Int = 0, from start: World) throws -> Int {
        var places: [(world: World, from: Int, step: Step?)] = [(start, 0, nil)]
        var seen: Set<Place> = [place(places[0].world)]
        var at = 0
        while at < places.count {
            for step in all where within(picks, capos, stops, outs, places[at].world, step) {
                do {
                    guard let next = try play(step, in: places[at].world), seen.insert(place(next)).inserted else { continue }
                    places.append((next, at, step))
                } catch let broken as Broken {
                    var path = [step]
                    var back = at
                    while let step = places[back].step {
                        path.insert(step, at: 0)
                        back = places[back].from
                    }
                    throw Broken(why: "after \(path.map(words).joined(separator: ", ")): \(broken.why)")
                }
            }
            at += 1
        }
        return places.count
    }

    private func within(_ picks: Int, _ capos: Int, _ stops: Int, _ outs: Int, _ w: World, _ step: Step) -> Bool {
        switch step {
        case .pick: w.picks < picks
        case .capo: w.capos < capos
        case .refuse, .lose: w.stops < stops
        case .signOut: w.outs < outs
        case .begin, .arrive, .answer, .pull, .signIn: true
        }
    }

    private var all: [Step] {
        (0..<2).flatMap { n in
            [
                .pick(n, nil), .pick(n, .learning), .pick(n, .byHeart), .capo(n), .begin(n), .arrive(n), .answer(n), .refuse(n), .lose(n), .pull(n),
                .signOut(n), .signIn(n),
            ] as [Step]
        }
    }
}

func name(_ mark: SongProgress?) -> String { mark?.rawValue ?? "no mark" }

func words(_ step: Step) -> String {
    switch step {
    case .pick(let n, let mark): "phone \(n + 1) picks \(name(mark))"
    case .capo(let n): "phone \(n + 1) changes the capo"
    case .begin(let n): "phone \(n + 1) sends"
    case .arrive(let n): "its save reaches the server (\(n + 1))"
    case .answer(let n): "phone \(n + 1) hears the answer"
    case .refuse(let n): "the server refuses phone \(n + 1)"
    case .lose(let n): "phone \(n + 1) loses the connection"
    case .pull(let n): "phone \(n + 1) reads the server"
    case .signOut(let n): "the person signs out on phone \(n + 1)"
    case .signIn(let n): "the person signs in on phone \(n + 1)"
    }
}

func save(_ n: Int) -> [Step] { [.begin(n), .arrive(n), .answer(n)] }

/// Each order with the mark and the capo both phones end on, worked out by hand: the person's last pick and capo to reach the server.
let orders: [(name: String, steps: [Step], ends: SongProgress?, capo: Int)] = [
    ("a phone that never read the mark saves its capo", [.pick(0, .byHeart)] + save(0) + [.capo(1)] + save(1), .byHeart, 1),
    ("a phone that never read the capo saves a mark", [.capo(0)] + save(0) + [.pick(1, .byHeart)] + save(1), .byHeart, 1),
    (
        "a phone that holds an older mark saves its capo",
        [.pick(1, .learning)] + save(1) + [.pull(0), .pick(0, .byHeart)] + save(0) + [.capo(1)] + save(1), .byHeart, 1
    ),
    ("the person lowers the mark", [.pick(0, .byHeart)] + save(0) + [.pull(1), .pick(1, .learning)] + save(1), .learning, 0),
    ("the person clears the mark", [.pick(0, .byHeart)] + save(0) + [.pull(1), .pick(1, nil)] + save(1), nil, 0),
    ("a pick during a save goes next", [.pick(0, .learning), .begin(0), .pick(0, .byHeart), .arrive(0), .answer(0), .pull(0)] + save(0), .byHeart, 0),
    (
        "a pick there and back during a save goes next",
        [.pick(0, .learning), .begin(0), .pick(0, .byHeart), .pick(0, .learning), .arrive(0), .pick(1, .byHeart)] + save(1) + [.answer(0)] + save(0), .learning,
        0
    ),
    ("a pick whose answer is lost goes again", [.pick(0, .byHeart), .begin(0), .arrive(0), .lose(0)] + save(0), .byHeart, 0),
    (
        "a refused pick does not go again with the capo",
        [.pick(0, .learning), .begin(0), .refuse(0), .pick(1, .byHeart)] + save(1) + [.capo(0)] + save(0), .byHeart, 1
    ),
    (
        "a pick made during a save that is refused still goes",
        [.pick(1, .learning)] + save(1) + [.capo(0), .begin(0), .pick(0, .byHeart), .refuse(0), .pull(0)] + save(0), .byHeart, 0
    ),
]

/// On a starter song, which stays on a phone with nobody signed in: the second phone begins as Just me, or its person signs out.
let signedOutOrders: [(name: String, justMe: Bool, steps: [Step], ends: SongProgress?, capo: Int)] = [
    ("a pick made as Just me", true, [.pick(0, .learning)] + save(0) + [.pick(1, .byHeart), .signIn(1)] + save(1), .byHeart, 0),
    ("a capo set as Just me leaves the mark", true, [.pick(0, .byHeart)] + save(0) + [.capo(1), .signIn(1)] + save(1), .byHeart, 1),
    (
        "a pick made after signing out", false,
        [.pick(0, .learning)] + save(0) + [.pull(1), .signOut(1), .pick(1, .byHeart), .signIn(1)] + save(1), .byHeart, 0
    ),
]

var failed: String?
var places = 0
for song in [groupSong, starterSong] {
    let replay = Replay(song: song)
    do {
        let named = orders.map { ($0.name, false, $0.steps, $0.ends, $0.capo) } + (song == starterSong ? signedOutOrders : [])
        for order: (name: String, justMe: Bool, steps: [Step], ends: SongProgress?, capo: Int) in named {
            var world = replay.start(justMe: order.justMe)
            for step in order.steps + [.pull(0), .pull(1)] {
                do {
                    guard let next = try replay.play(step, in: world) else { throw Broken(why: "\(words(step)) cannot happen") }
                    world = next
                } catch let broken as Broken { throw Broken(why: "\(order.name): \(broken.why)") }
            }
            for phone in world.phones where phone.state.prefs[song]?.progress != order.ends {
                throw Broken(why: "\(order.name): a phone ends on \(name(phone.state.prefs[song]?.progress)), not on \(name(order.ends))")
            }
            for phone in world.phones where phone.state.prefs[song]?.capo ?? 0 != order.capo {
                throw Broken(why: "\(order.name): a phone ends on capo \(phone.state.prefs[song]?.capo ?? 0), not on \(order.capo)")
            }
        }
        places += try replay.every(picks: 2, capos: 1, stops: 1, from: replay.start())
        if song == starterSong {
            for justMe in [false, true] { places += try replay.every(picks: 2, capos: 0, stops: 1, outs: 1, from: replay.start(justMe: justMe)) }
        }
    } catch let broken as Broken { failed = "\(song == starterSong ? "a starter song" : "a group's song"): \(broken.why)" }
    if failed != nil { break }
}
if let failed {
    print("A person's setting was undone on \(failed)")
    exit(1)
}
print(
    "\(orders.count + signedOutOrders.count) named orders and every order of 2 picks, 1 other change and 1 stopped save on two phones, for a group's song and a starter song, and there of 2 picks and 1 stopped save with 1 phone signed out: \(places) places, no mark lowered and no capo undone"
)
