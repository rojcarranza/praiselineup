// Moved from ios/README.md, where this suite was described (README line 99):
//
// `SyncTimingTests` (Swift Testing, on a `ManualClock` the test moves itself, so no test waits on real time: the
// foreground loop's 30 seconds between rounds, the 1.5 seconds that gather a burst of edits into one round, the full
// refresh at 5 minutes, and a cancelled loop ending; new tests are written in Swift Testing, and timing code takes an
// `AppClock`)

import Foundation
import Testing
@testable import PraiseLineup

/// Intent (the captain's research, PLS-125 item 11): timing code takes a clock a test controls, and new tests are written in Swift Testing.
/// The sync engine's three waits are the first: the pause between foreground rounds (30 seconds), the pause that gathers a burst of edits
/// into one round (1.5 seconds) and the five minutes after which a round is a full refresh. `SyncTests` checks what a round asks for,
/// its engines also on a `ManualClock`; these check when, with the clock moved by the test and no real wait. The server is `SyncStub`,
/// answering in the shapes the live test server gave.
private final class Armed: @unchecked Sendable { nonisolated(unsafe) var value = false }

@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
final class SyncTimingTests {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-timing-\(UUID().uuidString)", isDirectory: true)
    private let clock = ManualClock()
    private let church = "E880D9ED-9385-4F35-9923-A58B20F4C554"
    private let me = "EC277D58-82DD-4585-A5C4-BBCAE641B7B6"
    private let team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"

    init() { SyncStub.reset() }
    deinit { try? FileManager.default.removeItem(at: dir) }

    /// A signed-in phone whose engine runs on `clock`. `roundEnded` yields each time the server has answered a round's `/changes` call,
    /// which is the last call of a light round; a full round goes on past it to the other groups' dates, the feed and the rest.
    private func signedIn() async throws -> (store: ChurchStore, engine: SyncEngine, roundEnded: AsyncStream<Void>) {
        let (ends, roundEnded) = AsyncStream<Void>.makeStream()
        let armed = Armed()
        let user = #"{"ageConfirmed16":true,"displayName":"Anna Probe","id":"\#(me)"}"#
        SyncStub.routes = [
            "POST auth/test": { _ in (200, #"{"user":\#(user),"token":"tok"}"#) },
            "GET churches": { [church] _ in (200, #"[{"name":"Probe Church","id":"\#(church)","role":"church_admin","country":"NL"}]"#) },
            "GET churches/\(church)/members": { [team, me] _ in (200, #"[{"teamIDs":["\#(team)"],"role":"church_admin","displayName":"Anna Probe","userID":"\#(me)"}]"#) },
            "GET churches/\(church)/teams": { [team, me] _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(me)"],"id":"\#(team)"}]"#) },
            "GET churches/\(church)/invites": { _ in (200, "[]") },
            "POST churches/\(church)/invites": { [team] _ in (200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(team)"}"#) },
            "GET me": { _ in (200, user) },
            "GET starter-songs": { _ in (200, "[]") },
            "GET churches/\(church)/changes": { _ in
                if armed.value { roundEnded.yield() }
                return (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
            },
            "GET churches/\(church)/teams/\(team)/posts": { _ in (200, "[]") },
            "GET blocks": { _ in (200, "[]") },
            "PUT churches/\(church)/parts": { _ in (200, "{}") },
        ]
        let store = ChurchStore(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        await account.signInForTest(id: "anna", name: "Anna Probe")
        try #require(store.isSynced, "the phone is signed in to a church")
        SyncStub.log.removeAll()
        armed.value = true // signing in also asked for changes; only the engine's rounds count
        return (store, SyncEngine(store: store, account: account, clock: clock), ends)
    }

    private func count(_ key: String) -> Int { SyncStub.log.filter { $0.key == key }.count }
    private var changes: String { "GET churches/\(church)/changes" }

    /// Waits for the next round to finish, then for the loop to be asleep again, so the next step sees a settled engine.
    private func nextRound(_ ends: inout AsyncStream<Void>.Iterator) async {
        _ = await ends.next(isolation: #isolation)
        await clock.untilSleeping()
    }

    @Test func theLoopStartsInFullThenWaitsThirtySecondsOfClockTimeBeforeEachLightRound() async throws {
        let (_, engine, ends) = try await signedIn()
        var rounds = ends.makeAsyncIterator()
        let loop = Task { await engine.run() }
        await nextRound(&rounds)
        #expect(count(changes) == 1)
        #expect(count("GET blocks") == 1, "the first round on opening is a full refresh")

        clock.advance(by: .seconds(29))
        #expect(count(changes) == 1, "29 seconds is not yet the next round")
        clock.advance(by: .seconds(1))
        await nextRound(&rounds)
        #expect(count(changes) == 2)
        #expect(count("GET blocks") == 1, "the second round is light")

        loop.cancel()
        await loop.value
    }

    @Test func theRoundAtFiveMinutesOfClockTimeIsAFullRefreshAndTheOnesBeforeItAreNot() async throws {
        let (_, engine, ends) = try await signedIn()
        var rounds = ends.makeAsyncIterator()
        let loop = Task { await engine.run() }
        await nextRound(&rounds)
        for _ in 1...9 {
            clock.advance(by: .seconds(30))
            await nextRound(&rounds)
        }
        #expect(clock.now == .seconds(270))
        #expect(count("GET blocks") == 1, "nine light rounds in 4 minutes 30 seconds")

        clock.advance(by: .seconds(30))
        await nextRound(&rounds)
        #expect(count(changes) == 11)
        #expect(count("GET blocks") == 2, "at 5 minutes the round is full again")

        loop.cancel()
        await loop.value
    }

    @Test func aBurstOfEditsWaitsOneAndAHalfSecondsAndGoesInOneRound() async throws {
        let (store, engine, ends) = try await signedIn()
        var rounds = ends.makeAsyncIterator()
        store.enqueue(.parts)
        await clock.untilSleeping()
        clock.advance(by: .seconds(1))
        store.enqueue(.parts)
        await clock.untilSleeping()
        #expect(SyncStub.log.isEmpty, "nothing is sent while the person is still editing")

        clock.advance(by: SyncEngine.editPause)
        _ = await rounds.next()
        #expect(SyncStub.log.isEmpty == false)
        #expect(count("PUT churches/\(church)/parts") == 1, "both edits went as one change")
        #expect(count(changes) == 1)
        // A new engine's first round is full, so it is still sending after `/changes`: it ends before this test does, or its last calls
        // reach the next test's server after that test has reset it.
        for await running in Observations({ engine.status.isRunning }) where !running { break }
    }

    @Test func cancellingTheLoopEndsItWithoutAnyClockTimePassing() async throws {
        let (_, engine, ends) = try await signedIn()
        var rounds = ends.makeAsyncIterator()
        let loop = Task { await engine.run() }
        await nextRound(&rounds)
        loop.cancel()
        await loop.value
        #expect(clock.sleeping == 0)
        #expect(clock.now == .zero)
    }
}
