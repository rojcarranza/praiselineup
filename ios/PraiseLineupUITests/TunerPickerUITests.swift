// Moved from ios/README.md, where this suite was described (README line 355):
//
// Also described together with `TunerFixtureTests`: see the comment at the top of `TunerFixtureTests.swift`.

import XCTest

/// Intent (PLS-844 piece 3, the captain's "selecting what to tune is, is it electric, acoustic, ukulele"): the card's top row opens a sheet of instruments and
/// their tunings; the choice changes the strings and the headstock on the card, is kept on the device, and the tuner starts on what My part plays.
/// Without the microphone: `tuner=demo` shows a reading and asks for nothing.
final class TunerPickerUITests: UITestCase {
    private func launch(reset: Bool = true, plays: String? = nil, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "tools-tuner", "-plState", "tuner=demo", "-myPart", "Chords", "-smallestTextSize", "14", "-plSilentAudio"]
            + (reset ? ["-plResetStore"] : []) + (plays.map { ["-myPartPlays", $0] } ?? []) + extra
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    private func choose(_ app: XCUIApplication, kind: String, tuning: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        element(app, "tuner-instrument").tap()
        XCTAssertTrue(element(app, "tuner-kind-\(kind)").waitForExistence(timeout: 5), "the sheet lists \(kind)", file: file, line: line)
        element(app, "tuner-kind-\(kind)").tap()
        if let tuning {
            XCTAssertTrue(element(app, "tuner-tuning-\(tuning)").waitForExistence(timeout: 3), "\(kind) shows its tunings", file: file, line: line)
            element(app, "tuner-tuning-\(tuning)").tap()
        }
        XCTAssertTrue(waitForGone(element(app, "tuner-picker"), timeout: 5), "the sheet closes on a choice", file: file, line: line)
    }

    private func waitForGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    func testChoosingAnInstrumentAndATuningChangesTheStringsAndTheRow() {
        let app = launch()
        XCTAssertTrue(element(app, "tuner-instrument").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "tuner-instrument").label.hasPrefix("Guitar, acoustic, Standard"), "starts on an acoustic guitar: \(element(app, "tuner-instrument").label)")
        XCTAssertTrue(app.buttons["tuner-string-5"].exists && !app.buttons["tuner-string-6"].exists, "six strings")

        choose(app, kind: "bass4", tuning: "bass4.dropD")
        XCTAssertTrue(element(app, "tuner-instrument").label.hasPrefix("Bass, 4 strings, Drop D"), element(app, "tuner-instrument").label)
        XCTAssertTrue(app.buttons["tuner-string-3"].exists && !app.buttons["tuner-string-4"].exists, "a bass has four strings")
        XCTAssertEqual(app.buttons["tuner-string-0"].label, "low D string", "Drop D has two Ds")

        choose(app, kind: "ukulele", tuning: "ukulele.lowG")
        XCTAssertTrue(element(app, "tuner-instrument").label.hasPrefix("Ukulele, Low G"), element(app, "tuner-instrument").label)
        XCTAssertTrue(app.buttons["tuner-string-3"].exists && !app.buttons["tuner-string-4"].exists)

        choose(app, kind: "bass5", tuning: "bass5.standard")
        XCTAssertTrue(app.buttons["tuner-string-4"].exists, "a five-string bass has five")

        choose(app, kind: "electricGuitar", tuning: "guitar.dadgad")
        XCTAssertTrue(element(app, "tuner-instrument").label.hasPrefix("Guitar, electric, DADGAD"), element(app, "tuner-instrument").label)
        XCTAssertTrue(app.buttons["tuner-string-5"].exists)

        choose(app, kind: "chromatic")
        XCTAssertTrue(element(app, "tuner-instrument").label.hasPrefix("Chromatic"), element(app, "tuner-instrument").label)
        XCTAssertFalse(app.buttons["tuner-string-0"].exists, "Chromatic has no strings to tap")
        XCTAssertFalse(element(app, "tuner-headstock").exists, "and no headstock")
    }

    func testTheChoiceIsStillThereAfterTheAppIsOpenedAgain() {
        var app = launch()
        choose(app, kind: "bass4", tuning: "bass4.halfDown")
        app.terminate()
        app = launch(reset: false)
        XCTAssertTrue(element(app, "tuner-instrument").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "tuner-instrument").label.hasPrefix("Bass, 4 strings, Half step down"), element(app, "tuner-instrument").label)
    }

    func testAnInstrumentWithOneTuningStillShowsItsTuningsPageForHearingItsStrings() {
        let app = launch()
        element(app, "tuner-instrument").tap()
        element(app, "tuner-kind-bass5").tap()
        XCTAssertTrue(element(app, "tuner-tuning-bass5.standard").waitForExistence(timeout: 5), "Bass 5 shows its one tuning")
        element(app, "tuner-tuning-bass5.standard").tap()
        XCTAssertTrue(waitForGone(element(app, "tuner-picker"), timeout: 5))
        XCTAssertTrue(element(app, "tuner-instrument").label.hasPrefix("Bass, 5 strings, Standard"), element(app, "tuner-instrument").label)
        element(app, "tuner-instrument").tap()
        element(app, "tuner-kind-bass5").tap()
        XCTAssertTrue(element(app, "tuner-hear-4").waitForExistence(timeout: 5), "once in use, its page has a speaker on each of its five strings")
    }

    func testAMovedA4IsStillThereAfterTheAppIsOpenedAgain() {
        var app = launch()
        element(app, "tuner-instrument").tap()
        XCTAssertTrue(element(app, "tuner-reference-plus").waitForExistence(timeout: 5))
        for _ in 0..<2 { element(app, "tuner-reference-minus").tap() }
        XCTAssertEqual(element(app, "tuner-reference-value").label, "A4 is 438 hertz")
        app.terminate()
        app = launch(reset: false)
        XCTAssertTrue(element(app, "tuner-instrument").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "tuner-instrument").label.hasSuffix("A4 = 438 Hz"), element(app, "tuner-instrument").label)
    }

    func testTheTunerStartsOnWhatMyPartPlays() {
        let uke = launch(plays: "Ukulele")
        XCTAssertTrue(element(uke, "tuner-instrument").waitForExistence(timeout: 5))
        XCTAssertTrue(element(uke, "tuner-instrument").label.hasPrefix("Ukulele, Standard"), element(uke, "tuner-instrument").label)
        uke.terminate()
        let bass = launch(plays: "Bass")
        XCTAssertTrue(element(bass, "tuner-instrument").waitForExistence(timeout: 5))
        XCTAssertTrue(element(bass, "tuner-instrument").label.hasPrefix("Bass, 4 strings"), element(bass, "tuner-instrument").label)
    }

    /// Intent (issue #1151, a full UI run's order failure): a launch from an empty store starts the tuner on the guitar whatever an earlier test chose on
    /// this simulator. A chord test that left the ukulele picked had every later tuner test start on a ukulele.
    func testAResetLaunchStartsOnTheGuitarWhateverAnEarlierTestChose() {
        let settings = XCUIApplication()
        settings.launchArguments = ["-plRoute", "settings", "-plResetStore", "-smallestTextSize", "14"]
        settings.launch()
        let ukulele = settings.buttons["my-part-ukulele"]
        XCTAssertTrue(ukulele.waitForExistence(timeout: 10), "Settings shows My part")
        ukulele.tap()
        XCTAssertTrue(ukulele.isSelected, "My part is on Ukulele")
        settings.terminate()

        let app = launch()
        XCTAssertTrue(element(app, "tuner-instrument").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "tuner-instrument").label.hasPrefix("Guitar, acoustic, Standard"), element(app, "tuner-instrument").label)
    }

    func testReferencePitchMovesByAHertzStaysBetween430And450AndResets() {
        let app = launch()
        element(app, "tuner-instrument").tap()
        XCTAssertTrue(element(app, "tuner-reference-plus").waitForExistence(timeout: 5))
        for _ in 0..<3 { element(app, "tuner-reference-plus").tap() }
        XCTAssertEqual(element(app, "tuner-reference-value").label, "A4 is 443 hertz")
        element(app, "tuner-reference-value").tap()
        XCTAssertEqual(element(app, "tuner-reference-value").label, "A4 is 440 hertz", "tapping the value resets it")
        for _ in 0..<12 { element(app, "tuner-reference-minus").tap() }
        XCTAssertEqual(element(app, "tuner-reference-value").label, "A4 is 430 hertz")
        XCTAssertFalse(element(app, "tuner-reference-minus").isEnabled, "430 is the lowest")
    }

    func testHearTheNoteShowsWhichStringPlaysAndStopsOnASecondTap() {
        let app = launch()
        element(app, "tuner-instrument").tap()
        element(app, "tuner-kind-acousticGuitar").tap()
        XCTAssertTrue(element(app, "tuner-hear-1").waitForExistence(timeout: 5))
        element(app, "tuner-hear-1").tap()
        XCTAssertTrue(element(app, "tuner-hear-1").isSelected, "the A is playing")
        XCTAssertTrue(app.staticTexts["Playing A 2. Listening is paused until it stops."].exists)
        element(app, "tuner-hear-1").tap()
        XCTAssertFalse(element(app, "tuner-hear-1").isSelected, "a second tap stops it")
    }

    func testStrumAllStringsShowsEachStringAndATappedStringTunesOnItsOwn() {
        let app = launch()
        app.buttons["tuner-auto"].tap()
        app.buttons["tuner-strum-open"].tap()
        XCTAssertTrue(element(app, "tuner-strum-results").waitForExistence(timeout: 5))
        XCTAssertEqual(element(app, "tuner-strum-1").label, "A string, waiting for a strum")
        XCTAssertTrue(app.buttons["tuner-strum"].exists, "an Auto and Strum switch takes the pill's place")
        element(app, "tuner-strum-1").tap()
        XCTAssertFalse(element(app, "tuner-strum-results").exists, "tapping a string tunes it on its own")
        XCTAssertEqual(app.buttons["tuner-string-1"].value as? String, "Locked")
    }

    /// Intent (PLS-844 piece 3, the captain's strum check, "see which are off"): the strum check with a result shows each string's distance in whole
    /// cents, In tune, and Not heard, without the microphone (`tuner=demo-strum`: the A 27 cents flat, the G not heard, the rest in tune).
    func testAStrumResultShowsWhichStringsAreOffInTuneOrNotHeard() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "tools-tuner", "-plResetStore", "-plState", "tuner=demo-strum", "-myPart", "Chords", "-smallestTextSize", "14", "-plSilentAudio"]
        app.launch()
        XCTAssertTrue(element(app, "tuner-strum-results").waitForExistence(timeout: 10), "the strum result shows")
        XCTAssertEqual(element(app, "tuner-strum-1").label, "A string, 27 cents flat")
        XCTAssertEqual(element(app, "tuner-strum-3").label, "G string, not heard")
        XCTAssertEqual(element(app, "tuner-strum-0").label, "low E string, in tune")
        XCTAssertEqual(element(app, "tuner-strum-4").label, "B string, in tune")
        XCTAssertFalse(app.staticTexts["Strum all strings once. Let them ring."].exists, "a result replaces the waiting words")
    }
}
