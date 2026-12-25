import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// PLS-767 part 3: each phone times a song by itself when it shows and ahead of time for the next lineup, keeps what it found on the phone only,
/// and a failed lookup changes nothing. Real chart and timed lyrics of Great Is Thy Faithfulness stand in for a song and its recording.
final class ChordTimingMachineTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var tomorrow: Date { now + ChordTimingStore.retryAfter }

    private func key(_ id: String, chart: String = "c", recording: String = "r", method: Int = ChordTimingMachine.method) -> ChordTimingMachine.Key {
        .init(songID: id, chart: chart, recording: recording, method: method)
    }

    func testOneRunAtATimeAndAShownSongBeforeOneThatIsOnlyComing() {
        var machine = ChordTimingMachine()
        let a = key("a")
        let b = key("b")
        let c = key("c")
        XCTAssertEqual(machine.handle(.want(a, .ahead, at: now)), .run(a))
        XCTAssertNil(machine.handle(.want(b, .ahead, at: now)), "a is running")
        XCTAssertNil(machine.handle(.want(c, .shown, at: now)))
        XCTAssertEqual(machine.handle(.finished(a, .notTimed(.noMatch), askAgain: tomorrow)), .run(c), "the shown song goes first")
        XCTAssertEqual(machine.handle(.finished(c, .notTimed(.noMatch), askAgain: tomorrow)), .run(b))
        XCTAssertNil(machine.handle(.finished(b, .notTimed(.noMatch), askAgain: tomorrow)))
    }

    func testASongAlreadyWaitingMovesUpWhenItIsShown() {
        var machine = ChordTimingMachine()
        let a = key("a")
        let b = key("b")
        let c = key("c")
        machine.handle(.want(a, .ahead, at: now))
        machine.handle(.want(b, .ahead, at: now))
        machine.handle(.want(c, .ahead, at: now))
        machine.handle(.want(c, .shown, at: now))
        XCTAssertEqual(machine.handle(.finished(a, .notTimed(.noMatch), askAgain: tomorrow)), .run(c))
    }

    func testAnAnswerForAKeyThatIsNotRunningChangesNothing() {
        var machine = ChordTimingMachine()
        let a = key("a")
        let before = machine
        XCTAssertNil(machine.handle(.finished(a, .notTimed(.noMatch), askAgain: tomorrow)))
        XCTAssertNil(machine.handle(.failed(a)))
        XCTAssertEqual(machine, before)
    }

    /// A failed lookup keeps nothing: a song shown or on the next lineup asks again, so a lineup song that failed ahead is not left untimed.
    func testAFailedRunIsAskedAgainWhetherShownOrComing() {
        var machine = ChordTimingMachine()
        let a = key("a")
        machine.handle(.want(a, .ahead, at: now))
        machine.handle(.failed(a))
        XCTAssertEqual(machine.phase(of: a), .unreachable)
        XCTAssertNil(machine.outcome(forSong: "a", chart: "c"))
        XCTAssertEqual(machine.handle(.want(a, .ahead, at: now)), .run(a))
        machine.handle(.failed(a))
        XCTAssertEqual(machine.handle(.want(a, .shown, at: now)), .run(a))
    }

    func testAnEditedChartAnotherRecordingOrANewMethodIsTimedAgain() {
        var machine = ChordTimingMachine()
        let a = key("a")
        machine.handle(.want(a, .shown, at: now))
        machine.handle(.finished(a, .notTimed(.noMatch), askAgain: tomorrow))
        XCTAssertNil(machine.handle(.want(a, .shown, at: now)), "an answered key is not asked again within its day")
        let edited = key("a", chart: "edited")
        XCTAssertEqual(machine.handle(.want(edited, .shown, at: now)), .run(edited))
        machine.handle(.finished(edited, .notTimed(.noMatch), askAgain: tomorrow))
        XCTAssertNil(machine.outcome(forSong: "a", chart: "c"), "the song reads its newest key only")
        XCTAssertNotNil(machine.outcome(forSong: "a", chart: "edited"))
        for other in [key("a", recording: "other"), key("a", method: ChordTimingMachine.method + 1)] {
            XCTAssertEqual(machine.handle(.want(other, .shown, at: now)), .run(other))
            machine.handle(.finished(other, .notTimed(.noMatch), askAgain: tomorrow))
        }
    }

    // Intent (the privacy page's "Start over erases everything on this device"): erasing this phone forgets every answer and every song waiting,
    // as on a new install, so a song shown afterwards is asked again.
    func testErasingThisPhoneForgetsEveryAnswerAndEverySongWaiting() {
        var machine = ChordTimingMachine()
        let a = key("a")
        let b = key("b")
        let c = key("c")
        machine.handle(.want(a, .shown, at: now))
        machine.handle(.finished(a, .timed(ChordTimingMachine.Timing(lines: [], setsOrder: false, tempo: 120, chords: 4, timedChords: 4)), askAgain: nil))
        machine.handle(.want(b, .ahead, at: now))
        machine.handle(.want(c, .ahead, at: now))
        XCTAssertNil(machine.handle(.forgotten), "b's run is under way and cannot be called back")
        XCTAssertNil(machine.outcome(forSong: "a", chart: "c"), "a's timing outlived the erase")
        XCTAssertNil(machine.phase(of: c), "c was waiting and is forgotten")
        XCTAssertNil(machine.handle(.finished(b, .notTimed(.noMatch), askAgain: tomorrow)), "nothing waits after the erase")
        XCTAssertNil(machine.phase(of: b), "b's run was under way when the phone was erased and its song was not wanted since: it keeps nothing")
        XCTAssertEqual(machine.handle(.want(a, .shown, at: now)), .run(a), "a shown again is asked again")
    }

    // Intent: a run under way when the phone is erased keeps the one place to run, so the services are still asked one song at a time; its answer
    // counts only when its song was wanted again since.
    func testARunUnderWayWhenThePhoneIsErasedCountsOnlyIfItsSongIsWantedAgain() {
        var machine = ChordTimingMachine()
        let a = key("a")
        let b = key("b")
        machine.handle(.want(a, .shown, at: now))
        machine.handle(.forgotten)
        XCTAssertNil(machine.handle(.want(b, .shown, at: now)), "a's run still holds the one place to run")
        XCTAssertNil(machine.handle(.want(a, .shown, at: now)), "a is running")
        XCTAssertEqual(machine.handle(.finished(a, .notTimed(.noMatch), askAgain: tomorrow)), .run(b))
        XCTAssertEqual(machine.outcome(forSong: "a", chart: "c"), .notTimed(.noMatch), "a was wanted again, so its answer counts")
    }
}

@MainActor
final class ChordTimerTests: XCTestCase {
    private var file: URL!
    private let pick = TimingPick(recording: .init(title: "Great Is Thy Faithfulness", artist: "Traditional", duration: 200), id: "spotify:track:faithful")

    override func setUp() async throws {
        file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        addTeardownBlock { [file] in try? file.map(FileManager.default.removeItem) }
    }

    private func song(_ id: String = "faithful", bpm: Int = 118, chordPro: String = ChordTimingTests.chart) -> Song {
        Song(id: id, title: "Great Is Thy Faithfulness", artist: "Traditional", key: "D", time: "4/4", bpm: bpm, chordPro: chordPro)
    }

    private final class Services {
        var lyricsCalls = 0, tempoCalls = 0, running = 0, mostRunning = 0
        var lyrics: Result<TimedLyrics, Error> = .success(TimedLyrics(lrc: ChordTimingTests.lrc)!)
        var tempo: Double? = 117.8
        var tempoFails = false
        /// Set to keep the next lyrics call waiting until the test resumes `held`, so the test can act while a run is under way.
        var holds = false
        var held: CheckedContinuation<Void, Never>?
    }

    private func timer(_ services: Services, now: @escaping () -> Date = Date.init) -> ChordTimer {
        ChordTimer(
            store: ChordTimingStore(file: file),
            lyrics: { _ in
                services.lyricsCalls += 1
                services.running += 1
                services.mostRunning = max(services.mostRunning, services.running)
                defer { services.running -= 1 }
                if services.holds {
                    services.holds = false
                    await withCheckedContinuation { services.held = $0 }
                }
                try await Task.sleep(for: .milliseconds(10))
                return try services.lyrics.get()
            },
            tempo: { _ in
                services.tempoCalls += 1
                if services.tempoFails { throw RecordingTempo.Unreadable() }
                return services.tempo
            },
            now: now)
    }

    func testAShownSongIsTimedByItselfAndNothingIsWrittenIntoTheChart() async throws {
        let services = Services()
        let timer = timer(services)
        let song = song()
        timer.want(song, pick: pick, priority: .shown)
        await timer.settled()
        guard case .timed(let timing)? = timer.outcome(for: song) else { return XCTFail("not timed: \(String(describing: timer.outcome(for: song)))") }
        XCTAssertEqual(timing.chords, 22)
        XCTAssertTrue(timer.timed(song.chordPro, for: song).contains("{x_beats:"))
        XCTAssertFalse(song.chordPro.contains("{x_beats:"))
    }

    func testTheNextLineupIsTimedAheadOneSongAtATime() async {
        let services = Services()
        let timer = timer(services)
        let lineup = ["one", "two", "three"].map { song($0) }
        for s in lineup { timer.want(s, pick: pick, priority: .ahead) }
        await timer.settled()
        XCTAssertEqual(services.lyricsCalls, 3)
        XCTAssertEqual(services.mostRunning, 1, "the services are asked for one song at a time")
        for s in lineup { XCTAssertNotNil(timer.outcome(for: s), s.id) }
    }

    /// With no connection a phone uses what it kept: a new timer on the same file asks the services nothing.
    func testWhatThePhoneKeptIsUsedWithNoConnection() async {
        let first = Services()
        let one = timer(first)
        let song = song()
        one.want(song, pick: pick, priority: .shown)
        await one.settled()
        let offline = Services()
        offline.lyrics = .failure(URLError(.notConnectedToInternet))
        let two = timer(offline)
        two.want(song, pick: pick, priority: .shown)
        XCTAssertEqual(two.outcome(for: song), one.outcome(for: song))
        XCTAssertEqual(offline.lyricsCalls + offline.tempoCalls, 0)
    }

    // Intent (the privacy page's "Start over erases everything on this device"): erasing this phone deletes the timings it kept, and a run under
    // way when it is erased keeps nothing, so the phone holds no timing until a song is shown again, as on a new install.
    func testErasingThisPhoneDeletesItsTimingsAndARunUnderWayKeepsNothing() async throws {
        let services = Services()
        let timer = timer(services)
        let shown = song()
        timer.want(shown, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertNotNil(timer.outcome(for: shown))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "the timing is kept on the phone")
        services.holds = true
        let coming = song("coming")
        timer.want(coming, pick: pick, priority: .ahead)
        while services.held == nil { try await Task.sleep(for: .milliseconds(5)) }

        timer.forgetAll()
        services.held?.resume()
        await timer.settled()

        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "the kept timings outlived the erase")
        XCTAssertNil(timer.outcome(for: shown))
        XCTAssertNil(timer.outcome(for: coming), "the run under way when the phone was erased kept its answer")
        timer.want(shown, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertEqual(services.lyricsCalls, 3, "the song shown after the erase is asked again")
        XCTAssertNotNil(timer.outcome(for: shown))
        XCTAssertNotNil(ChordTimingStore(file: file).entry(for: ChordTimer.key(for: shown, pick: pick)), "its new answer is kept")
        XCTAssertNil(ChordTimingStore(file: file).entry(for: ChordTimer.key(for: coming, pick: pick)))
        XCTAssertEqual(services.mostRunning, 1, "the services are still asked for one song at a time")
    }

    /// A failed call changes nothing: no timing is kept, the song is read as built, and it is asked again the next time it shows.
    func testAFailedLookupChangesNothingAndTheSongIsAskedAgainWhenItShowsAgain() async {
        let services = Services()
        services.lyrics = .failure(URLError(.notConnectedToInternet))
        let timer = timer(services)
        let song = song()
        timer.want(song, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertNil(timer.outcome(for: song))
        XCTAssertEqual(timer.timed(song.chordPro, for: song), song.chordPro)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "nothing was kept")
        services.lyrics = .success(TimedLyrics(lrc: ChordTimingTests.lrc)!)
        timer.want(song, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertEqual(services.lyricsCalls, 2)
        XCTAssertNotNil(timer.outcome(for: song))
    }

    /// PLS-767 part 1, "a failure must change nothing": with ReccoBeats unreadable the chart is timed at its own tempo, as without the service, and
    /// that is kept for a day, so a phone with no connection has it; a day on, the tempo is asked again and a chart far from it is left unlit.
    func testATempoFailureTimesTheChartAtItsOwnTempoKeepsItADayAndIsAskedAgain() async {
        let services = Services()
        services.tempoFails = true
        let song = song()
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        let first = timer(services, now: { clock })
        first.want(song, pick: pick, priority: .shown)
        await first.settled()
        guard case .timed? = first.outcome(for: song) else { return XCTFail("not timed: \(String(describing: first.outcome(for: song)))") }

        let offline = Services()
        offline.lyrics = .failure(URLError(.notConnectedToInternet))
        offline.tempoFails = true
        clock += 3600
        let sameDay = timer(offline, now: { clock })
        sameDay.want(song, pick: pick, priority: .shown)
        XCTAssertEqual(sameDay.outcome(for: song), first.outcome(for: song), "with no connection the phone has the timing it kept")
        XCTAssertEqual(offline.lyricsCalls + offline.tempoCalls, 0)

        services.tempoFails = false
        services.tempo = 90
        clock += ChordTimingStore.retryAfter
        let nextDay = timer(services, now: { clock })
        nextDay.want(song, pick: pick, priority: .shown)
        await nextDay.settled()
        XCTAssertEqual(nextDay.outcome(for: song), .notTimed(.farTempo(chart: 118, recording: 90)))
    }

    /// A chart far from the recording shows both tempos even where the lyrics site has no timed lyrics for it.
    func testAFarTempoShowsWithNoTimedLyrics() async {
        let services = Services()
        services.lyrics = .failure(LRCLib.Failure.noTimedLyrics)
        let far = song(bpm: 150)
        let timer = timer(services)
        timer.want(far, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertEqual(timer.outcome(for: far), .notTimed(.farTempo(chart: 150, recording: 118)))
    }

    func testAnEditedChartIsTimedAgainAndTheOldTimingIsNotReadForIt() async {
        let services = Services()
        let timer = timer(services)
        let song = song()
        timer.want(song, pick: pick, priority: .shown)
        await timer.settled()
        var edited = song
        edited.chordPro = song.chordPro.replacingOccurrences(of: "Great is Thy faith", with: "Great is Thy faith ")
        XCTAssertNil(timer.outcome(for: edited), "the old timing is for the old chart")
        timer.want(edited, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertEqual(services.lyricsCalls, 2)
    }

    /// The captain's far_tempo answer, end to end: the song is not timed, the chart is read as built, and the outcome names both tempos.
    func testAChartFarFromTheRecordingsTempoIsLeftUnlit() async {
        let services = Services()
        let timer = timer(services)
        let far = song(bpm: 150)
        timer.want(far, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertEqual(timer.outcome(for: far), .notTimed(.farTempo(chart: 150, recording: 118)))
        XCTAssertEqual(timer.timed(far.chordPro, for: far), far.chordPro)
    }

    /// A song with timed lyrics missing is looked at again after a day, not on every look.
    func testASongWithNoTimedLyricsIsAskedAgainOnlyAfterADay() async {
        let services = Services()
        services.lyrics = .failure(LRCLib.Failure.noTimedLyrics)
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        let first = timer(services, now: { clock })
        let song = song()
        first.want(song, pick: pick, priority: .shown)
        await first.settled()
        XCTAssertEqual(first.outcome(for: song), .notTimed(.noTimedLyrics))
        clock += 3600
        let sameDay = timer(services, now: { clock })
        sameDay.want(song, pick: pick, priority: .shown)
        await sameDay.settled()
        XCTAssertEqual(services.lyricsCalls, 1)
        clock += ChordTimingStore.retryAfter
        let nextDay = timer(services, now: { clock })
        nextDay.want(song, pick: pick, priority: .shown)
        await nextDay.settled()
        XCTAssertEqual(services.lyricsCalls, 2)
    }

    /// PLS-833: an app kept open asks again after the day, as a relaunch does: a chart with no timed lyrics is looked at again on the next want.
    func testInALongSessionANotTimedAnswerIsAskedAgainAfterADay() async {
        let services = Services()
        services.lyrics = .failure(LRCLib.Failure.noTimedLyrics)
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        let timer = timer(services, now: { clock })
        let song = song()
        timer.want(song, pick: pick, priority: .shown)
        await timer.settled()
        clock += 3600
        timer.want(song, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertEqual(services.lyricsCalls, 1, "within the day the answer stands")
        services.lyrics = .success(TimedLyrics(lrc: ChordTimingTests.lrc)!)
        clock += ChordTimingStore.retryAfter
        timer.want(song, pick: pick, priority: .ahead)
        await timer.settled()
        XCTAssertEqual(services.lyricsCalls, 2)
        guard case .timed? = timer.outcome(for: song) else { return XCTFail("not timed: \(String(describing: timer.outcome(for: song)))") }
    }

    /// PLS-833: a timing reached without the tempo, read from the phone after a relaunch, has its tempo asked again a day after it was reached
    /// while the app stays open; the timing with the tempo that replaces it is kept for good.
    func testATimingWithoutTheTempoIsAskedAgainADayAfterItWasReachedWithTheAppOpenThenKeptForGood() async {
        let services = Services()
        services.tempoFails = true
        let song = song()
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        let first = timer(services, now: { clock })
        first.want(song, pick: pick, priority: .shown)
        await first.settled()
        services.tempoFails = false
        clock += 3600
        let relaunched = timer(services, now: { clock })
        relaunched.want(song, pick: pick, priority: .shown)
        await relaunched.settled()
        XCTAssertEqual(services.tempoCalls, 1, "within the day the phone reads what it kept")
        clock += ChordTimingStore.retryAfter - 3600
        relaunched.want(song, pick: pick, priority: .ahead)
        await relaunched.settled()
        XCTAssertEqual(services.tempoCalls, 2, "a day after it was reached, the tempo is asked again with the app still open")
        guard case .timed? = relaunched.outcome(for: song) else { return XCTFail("not timed: \(String(describing: relaunched.outcome(for: song)))") }
        clock += 30 * ChordTimingStore.retryAfter
        relaunched.want(song, pick: pick, priority: .shown)
        await relaunched.settled()
        XCTAssertEqual(services.tempoCalls, 2, "a timing with the tempo is kept for good")
    }

    func testASongWithNoRecordingPickIsNotAsked() async {
        let services = Services()
        let timer = timer(services)
        timer.want(song(), pick: nil, priority: .ahead)
        await timer.settled()
        XCTAssertEqual(services.lyricsCalls, 0)
    }

    /// The timing applied to a lineup's transposed version of the chart lands on the same lines.
    func testATimingAppliesToTheLineupsTransposedChart() async throws {
        let services = Services()
        let timer = timer(services)
        let master = song()
        timer.want(master, pick: pick, priority: .shown)
        await timer.settled()
        var lineup = master
        lineup.chordPro = ChordPro.write(ChordPro.transposed(master.chart, by: Transposition(from: KeyNames.note("D"), to: KeyNames.note("E"))))
        let timed = ChordPro.parse(timer.timed(lineup.chordPro, for: master))
        let reference = ChordPro.parse(timer.timed(master.chordPro, for: master))
        XCTAssertNotEqual(lineup.chordPro, master.chordPro, "the lineup's chart is another key")
        XCTAssertTrue(reference.sections.contains { $0.lines.contains { $0.beats != nil } }, "the master chart is timed")
        XCTAssertEqual(timed.sections.map { $0.lines.map(\.beats) }, reference.sections.map { $0.lines.map(\.beats) })
    }

    /// PLS-1082: the chart the song page's order line reads (`ChordTimer.timedChart`) takes its order from the recording when the team set
    /// none. The chart writes both verses before the chorus; the recording sings Verse 1, Chorus, Verse 2, Chorus, which the saved chart's
    /// order does not say. The line used to read the saved chart.
    func testTheTimedChartTakesTheRecordingsOrderWhereTheSavedChartDoesNot() async throws {
        let services = Services()
        services.lyrics = .success(try XCTUnwrap(TimedLyrics(lrc: ChordTimingTests.lrcWithVerseTwoAndTheChorusAgain)))
        let timer = timer(services)
        let master = song(chordPro: ChordTimingTests.versesThenChorus)
        timer.want(master, pick: pick, priority: .shown)
        await timer.settled()
        XCTAssertEqual(SongOrder.shown(master.chart), ["Verse 1", "Verse 2", "Chorus"], "the saved chart writes the order of its text")
        XCTAssertEqual(SongOrder.shown(timer.timedChart(master.chordPro, for: master)), ["Verse 1", "Chorus", "Verse 2", "Chorus"])
    }

    /// The captain's answer on PLS-1084's review: Song order opens on the order the recording sings, headed as the recording's. The sheet's
    /// opening order is `SongOrder.opening` of the saved chart and the chart the recording times; with no recording it is the chart's own.
    func testTheSongOrderSheetOpensOnTheRecordingsOrderOnlyWhileARecordingTimesTheSong() async throws {
        let services = Services()
        services.lyrics = .success(try XCTUnwrap(TimedLyrics(lrc: ChordTimingTests.lrcWithVerseTwoAndTheChorusAgain)))
        let timer = timer(services)
        let master = song(chordPro: ChordTimingTests.versesThenChorus)
        timer.want(master, pick: pick, priority: .shown)
        await timer.settled()
        let timed = timer.timedChart(master.chordPro, for: master)
        let opening = SongOrder.opening(saved: master.chart, timed: timed)
        XCTAssertEqual(opening.order, ["Verse 1", "Chorus", "Verse 2", "Chorus"])
        XCTAssertTrue(opening.fromRecording)
        let plain = SongOrder.opening(saved: master.chart, timed: master.chart)
        XCTAssertEqual(plain.order, ["Verse 1", "Verse 2", "Chorus"])
        XCTAssertFalse(plain.fromRecording, "no recording times the song, so the sheet keeps its own heading")
    }

    /// The captain's answer on PLS-1084's review: Back to written order, saved over a recording's order, makes the click play the written order.
    /// The saved line is kept when a recording would set another, so the recording's order is not taken in its place.
    func testSavingTheWrittenOrderOverARecordingsOrderMakesTheClickPlayIt() async throws {
        let services = Services()
        services.lyrics = .success(try XCTUnwrap(TimedLyrics(lrc: ChordTimingTests.lrcWithVerseTwoAndTheChorusAgain)))
        let timer = timer(services)
        let master = song(chordPro: ChordTimingTests.versesThenChorus)
        timer.want(master, pick: pick, priority: .shown)
        await timer.settled()
        let written = SongOrder.written(master.chart.sections)
        // After the save the song's text has changed, so the timer plans the recording again on it, as it does for any edit.
        func orderPlayed(_ text: String) async -> [String] {
            let saved = song(chordPro: text)
            timer.want(saved, pick: pick, priority: .shown)
            await timer.settled()
            return SongOrder.shown(timer.timedChart(text, for: saved))
        }
        let kept = await orderPlayed(SongOrder.setting(written, in: master.chordPro, overRecording: true))
        XCTAssertEqual(kept, written, "the click plays the written order")
        let dropped = await orderPlayed(SongOrder.setting(written, in: master.chordPro))
        XCTAssertEqual(dropped, ["Verse 1", "Chorus", "Verse 2", "Chorus"], "without the line the recording's order plays")
    }
}
