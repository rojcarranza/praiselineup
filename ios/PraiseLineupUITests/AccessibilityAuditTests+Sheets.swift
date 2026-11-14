import XCTest

/// The assign sheet and the lineup editor's song sheet: their buttons, captions and typed notes whole, with the keys up too,
/// and every control in reach.
extension AccessibilityAuditTests {
    /// PREB-56: "At the largest system text size on iPhones, the leader's assign sheet shows Save and notify team and its caption whole,
    /// and leaves enough room to reach every role and person." Upright and on its side, every longer word of the button shows on the
    /// sheet's first picture and every longer word of the caption shows by the list's end, at the largest size and the two below it.
    /// At the largest, each role's row and the chip of the last person in it stand wholly inside the list in turn and take a tap, as does
    /// every chip of the last role, and Save and notify team then shows the picks on the Schedule.
    func testAssignSheetShowsItsFooterWholeAndReachesEveryPersonAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's largest text size")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            for size in ["XL", "XXL", "XXXL"] {
                let app = launch(route: "schedule", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibility\(size)"])
                defer { app.terminate() }
                let edit = app.buttons["Edit Sunday 1 November"]
                XCTAssertTrue(edit.waitForExistence(timeout: 10), "the Schedule did not open")
                edit.tap()
                let save = app.buttons["Save and notify team"]
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the assign sheet did not open")
                let list = app.scrollViews.containing(.any, identifier: "assign-Leader").firstMatch

                func missing(from words: Set<String>) throws -> Set<String> {
                    let shownNow = Self.words(in: try wordsOnScreen())
                    return words.filter { word in !shownNow.contains { Self.reads($0, as: word) } }
                }
                let cutFromButton = try missing(from: Self.words(in: save.label))
                XCTAssertTrue(cutFromButton.isEmpty, "at \(size) the button did not show these words whole: \(cutFromButton)")
                let caption = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Changes show'")).firstMatch
                var cutFromCaption = Self.words(in: caption.label)
                XCTAssertFalse(cutFromCaption.isEmpty, "the sheet did not have its caption")
                for _ in 0..<10 where !cutFromCaption.isEmpty {
                    cutFromCaption = try missing(from: cutFromCaption)
                    drag(list, by: list.frame.height * 0.6)
                }
                XCTAssertTrue(cutFromCaption.isEmpty, "at \(size) the caption never showed these words whole: \(cutFromCaption)")

                guard size == "XXXL" else { continue }
                let roles = list.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assign-'")).allElementsBoundByIndex
                XCTAssertEqual(roles.count, 6, "the sheet did not show every role")
                var picks: [String] = []
                for (index, role) in roles.enumerated() {
                    bring(role, into: list)
                    let name = role.identifier.replacingOccurrences(of: "assign-", with: "")
                    role.tap()
                    let chips = list.buttons.matching(NSPredicate(format: "NOT identifier BEGINSWITH 'assign-'")).allElementsBoundByIndex
                    XCTAssertGreaterThan(chips.count, 1, "\(name) did not offer its people")
                    if index == roles.count - 1 { chips.forEach { bring($0, into: list) } }
                    // The chips end with Unassigned, so the last person is the one before it.
                    let person = chips[chips.count - 2]
                    let label = person.label
                    bring(person, into: list)
                    person.tap()
                    picks.append("\(name), \(label)")
                }
                bring(roles[0], into: list)
                save.tap()
                XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet did not close")
                for pick in picks { XCTAssertTrue(app.descendants(matching: .any)[pick].firstMatch.waitForExistence(timeout: 5), "the Schedule did not show \(pick)") }
            }
        }
    }

    /// PREB-58: "At the largest system text size on an iPhone SE, the lineup editor's song sheet shows Save for this Sunday and its caption
    /// whole, and leaves room to reach its key controls." Upright and on its side, at the largest size and the two below it, a picture of the button shows
    /// every longer word as the sheet opens, and a picture of the caption shows it to its last words. The sheet's labels say "this Sunday" and its stepper "90 BPM"
    /// too, so a picture of the whole sheet would pass a cut button or caption. With the keys up, the button still shows whole and the last word typed shows in the note.
    /// At the largest, every control stands wholly inside the list in turn and takes a tap, the tempo and Song's own keep their words whole beside each other or not,
    /// and the sheet saves what was set. Come Thou Fount's caption is long enough to be cut on an iPhone 18 Pro too.
    func testSongSheetShowsItsFooterWholeAndReachesItsControlsAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's largest text size")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            for size in ["XL", "XXL", "XXXL"] {
                let app = launch(route: "lineup-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibility\(size)"])
                defer { app.terminate() }
                XCTAssertTrue(app.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
                let row = app.buttons["lineup-fount"]
                for _ in 0..<12 where !row.isHittable { app.swipeUp() }
                row.tap()
                let save = app.buttons["Save for this Sunday"]
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open")
                let list = app.scrollViews.containing(.button, identifier: "½ step down").firstMatch

                let cutFromButton = try wordsCut(from: save, of: app)
                XCTAssertTrue(cutFromButton.isEmpty, "at \(size) the button did not show these words whole: \(cutFromButton)")
                let endOfCaption = NSPredicate(format: "label ENDSWITH '90 BPM.'")
                let caption = app.staticTexts.matching(endOfCaption).firstMatch
                XCTAssertTrue(caption.exists, "the sheet did not have its caption")
                if list.staticTexts.matching(endOfCaption).firstMatch.exists { bring(caption, into: list) }
                let cutFromCaption = try wordsCut(from: caption, of: app)
                XCTAssertTrue(cutFromCaption.isEmpty, "at \(size) the caption did not show these words whole: \(cutFromCaption)")
                let captionLines = try linesShown(in: caption, of: app)
                XCTAssertTrue(captionLines.joined(separator: " ").contains("90 BPM"), "at \(size) the caption did not show its last words: \(captionLines)")

                if size == "XXXL" {
                    func use(_ label: String) {
                        let control = list.buttons[label].firstMatch
                        // The key picker's grid is lazy: a key scrolled far enough away has no button until the list nears it again.
                        for _ in 0..<12 where !control.exists { drag(list, by: -list.frame.height * 0.6) }
                        bring(control, into: list)
                        control.tap()
                    }
                    ["½ step up", "Chart", "½ step down", "A", "Increase"].forEach(use)
                    let tempo = list.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'lineup-tempo' AND label BEGINSWITH '91'")).firstMatch
                    bring(tempo, into: list)
                    // The two sit so close that a picture can read them as one word, its B as an 8; broken across lines they read as "9 BP" and "1 M".
                    let tempoLines = try linesShown(in: tempo, of: app)
                    XCTAssertTrue(tempoLines.contains { $0.hasPrefix("91") && $0.hasSuffix("PM") }, "the tempo did not show whole; the picture reads \(tempoLines)")
                    let songsOwn = list.buttons["Song's own"]
                    bring(songsOwn, into: list)
                    try assertShowsWhole(["Song's", "own"], in: songsOwn, of: app)
                    ["Song's own", "Decrease", "Increase", "Increase", "Increase", "4/4"].forEach(use)
                }

                let typed = "Start soft, build on verse three"
                let note = list.textFields.matching(NSPredicate(format: "placeholderValue == 'Start soft, build on verse 3.'")).firstMatch
                bring(note, into: list)
                note.tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the keys did not come up")
                let typedNote = list.textFields.matching(NSPredicate(format: "value == %@", typed)).firstMatch
                type(typed, into: typedNote, of: app)
                let cutWithKeysUp = try wordsCut(from: save, of: app)
                XCTAssertTrue(cutWithKeysUp.isEmpty, "at \(size) with the keys up the button did not show these words whole: \(cutWithKeysUp)")
                let inNote = try linesShown(in: typedNote, of: app)
                XCTAssertTrue(inNote.joined(separator: " ").contains("three"), "at \(size) with the keys up the note did not show its last word: \(inNote)")

                guard size == "XXXL" else { continue }
                save.tap()
                XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet did not close")
                XCTAssertTrue(row.label.hasSuffix("Come Thou Fount, key A, 4/4, 92 BPM"), "the row did not show what was set: \(row.label)")
                row.tap()
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open again")
                XCTAssertEqual(list.textFields.matching(NSPredicate(format: "value == %@", typed)).count, 1, "the note did not save")
            }
        }
    }

    /// PREB-64: "From the default text size to the second accessibility size, on an iPhone on its side with the keys up, the lineup editor's song sheet shows the words
    /// being typed in its note." At each size a picture of the note shows the last word typed, on its first line and again once it has grown, and a picture of the button shows
    /// every longer word. The button then takes a tap and the note comes back when the sheet opens again. It Is Well with My Soul has the lineup's longest title, so
    /// on an iPhone SE the button goes beside it at the smaller of these sizes and in its place at the larger.
    func testSongSheetShowsTheWordsTypedInItsNoteOnItsSideWithTheKeysUp() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is an iPhone on its side")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        for size in ["L", "XL", "XXL", "XXXL", "AccessibilityM", "AccessibilityL"] {
            let app = launch(route: "lineup-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            defer { app.terminate() }
            XCTAssertTrue(app.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
            let row = app.buttons["lineup-well"]
            // A swipe can carry a row this tall past the short page between the bar and the tab bar, so slow drags of under half of it.
            let page = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            for _ in 0..<16 where !row.isHittable { drag(from: page, by: -app.frame.height * 0.3) }
            row.tap()
            let save = app.buttons["Save for this Sunday"]
            XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open")
            let list = app.scrollViews.containing(.button, identifier: "½ step down").firstMatch
            let empty = list.textFields.matching(NSPredicate(format: "placeholderValue == 'Start soft, build on verse 3.'")).firstMatch
            bring(empty, into: list)
            empty.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the keys did not come up")

            let note = app.textFields.matching(NSPredicate(format: "value BEGINSWITH 'Start soft'")).firstMatch
            for (typed, last) in [("Start soft, build on verse three", "three"), (", then all in on the last chorus, and hold the final chord until the pastor stands", "stands")] {
                type(typed, into: note, of: app)
                let lines = try linesShown(in: note, of: app)
                XCTAssertTrue(lines.joined(separator: " ").contains(last), "at \(size) with the keys up the note did not show \(last): \(lines)")
                let cut = try wordsCut(from: save, of: app)
                XCTAssertTrue(cut.isEmpty, "at \(size) with the keys up the button did not show these words whole: \(cut)")
            }
            save.tap()
            XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet did not close")
            row.tap()
            XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open again")
            XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value ENDSWITH 'until the pastor stands'")).count, 1, "at \(size) the note did not save")
        }
    }

    /// PREB-65: "At the two largest system text sizes, on an iPad on its side with the keys up, the lineup editor's song sheet shows its caption whole or moves it where it can be
    /// read." Launched on its side and turned after launch, at those sizes and the third accessibility size, where a turned iPad's caption was cut too. With the keys up, pictures of
    /// the caption show every longer word and its last words, in the footer or from the list; where the list is shorter than the caption (an iPad mini turned after launch, at the
    /// largest size) they show in turn. Pictures of the button and the note show the button's words and the last word typed. With the keys down the caption reads whole too: launched
    /// on its side it is back under the button, while a turned iPad mini's bar above the keys can keep it in the list. The note comes back when the sheet opens again. It Is Well with
    /// My Soul has the lineup's longest caption, so it takes the most height.
    func testSongSheetKeepsItsCaptionReadableOnAnIPadOnItsSideWithTheKeysUp() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the goal is an iPad on its side")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for turned in [false, true] {
            for size in ["XL", "XXL", "XXXL"] {
                XCUIDevice.shared.orientation = turned ? .portrait : .landscapeLeft
                let app = launch(route: "lineup-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibility\(size)"])
                defer { app.terminate() }
                if turned { XCUIDevice.shared.orientation = .landscapeLeft }
                XCTAssertTrue(app.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
                let row = app.buttons["lineup-well"]
                for _ in 0..<12 where !row.isHittable { app.swipeUp() }
                row.tap()
                let save = app.buttons["Save for this Sunday"]
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open")
                let list = app.scrollViews.containing(.button, identifier: "½ step down").firstMatch
                let endOfCaption = NSPredicate(format: "label ENDSWITH 'BPM.'")
                let caption = app.staticTexts.matching(endOfCaption).firstMatch
                XCTAssertTrue(caption.exists, "the sheet did not have its caption")
                // The number and "BPM." can fall on different lines, read from different pictures. The stepper in the list says BPM without the full stop.
                let lastWords = caption.label.split(separator: " ").suffix(2).map(String.init)
                let longerWords = Self.words(in: caption.label)
                func missing(from shown: String) -> [String] {
                    let longerRead = Self.words(in: shown)
                    let read = shown.split(whereSeparator: \.isWhitespace).map(String.init)
                    return longerWords.filter { word in !longerRead.contains { Self.reads($0, as: word) } } + lastWords.filter { word in !read.contains { Self.reads($0, as: word) } }
                }
                let captionInList = list.staticTexts.matching(endOfCaption).firstMatch
                /// What pictures show of the caption: a picture of it under the button, or of the list as it is dragged along, where its lines can show in turn.
                func captionShown() throws -> String {
                    guard captionInList.exists else { return try linesShown(in: caption, of: app).joined(separator: " ") }
                    var shown = ""
                    for _ in 0..<10 {
                        shown += " " + (try linesShown(in: list, of: app)).joined(separator: " ")
                        if missing(from: shown).isEmpty { break }
                        drag(list, by: list.frame.height * 0.5)
                    }
                    return shown
                }

                let typed = "Start soft, build on verse three"
                let empty = list.textFields.matching(NSPredicate(format: "placeholderValue == 'Start soft, build on verse 3.'")).firstMatch
                bring(empty, into: list)
                empty.tap()
                // A simulator that takes itself to have a hardware keyboard holds the keys below the screen, where the sheet keeps all its height and this proves nothing.
                let keys = app.otherElements.matching(identifier: "inputView").firstMatch
                let keysUp = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in keys.exists && keys.frame.minY < app.frame.maxY }, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [keysUp], timeout: 10), .completed, "no on-screen keyboard came up for the note")
                app.typeText(typed)
                let cutFromButton = try wordsCut(from: save, of: app)
                XCTAssertTrue(cutFromButton.isEmpty, "at \(size) with the keys up the button did not show these words whole: \(cutFromButton)")
                let inNote = try linesShown(in: app.textFields.matching(NSPredicate(format: "value == %@", typed)).firstMatch, of: app)
                XCTAssertTrue(inNote.joined(separator: " ").contains("three"), "at \(size) with the keys up the note did not show its last word: \(inNote)")

                let way = turned ? "turned after launch" : "launched on its side"
                let shownWithKeysUp = try captionShown()
                XCTAssertEqual(missing(from: shownWithKeysUp), [], "at \(size), \(way), with the keys up the caption did not show these words whole; the pictures read \(shownWithKeysUp)")

                app.keyboards.buttons["Hide keyboard"].tap()
                // A simulator that boots with a hardware keyboard attached only minimizes the keys: they stay among the page's elements, below the screen. On a busy
                // Mac, at the largest size, the keys once took up to four seconds to go down and one look at the page as long again, so this waits as long as the keys-up wait.
                let keysDown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !keys.exists || keys.frame.minY >= app.frame.maxY }, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [keysDown], timeout: 10), .completed, "the keys did not go down")
                // The bar the keys leave while the note holds its caret keeps the sheet short. Launched on its side, every iPad then has room under the button. Turned,
                // an iPad mini's sheet starts lower and the caption can stay in the list at the largest size.
                if !turned { XCTAssertTrue(captionInList.waitForNonExistence(timeout: 5), "at \(size) with the keys down the caption did not go back under the button") }
                let shownWithKeysDown = try captionShown()
                XCTAssertEqual(missing(from: shownWithKeysDown), [], "at \(size), \(way), with the keys down the caption did not show these words whole; the pictures read \(shownWithKeysDown)")
                // Minimizing the keys also turns on the system's AutomaticMinimizationEnabled, which keep_keys_on_screen.sh turns off, so every later launch, in this
                // test and the tests after it, gave the note no on-screen keys (#179). A key the harness presses brings the minimized keys back (the simulator logs
                // "setMinimized:0"), and the launches after it raise their keys. Shift types nothing, and where the keys went down whole it reaches no field.
                app.typeKey(XCUIKeyboardKey.shift.rawValue, modifierFlags: [])
                save.tap()
                XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet did not close")
                row.tap()
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open again")
                XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value == %@", typed)).count, 1, "at \(size) the note did not save")
            }
        }
    }

    /// Those of an element's longer words that a picture of the element itself does not show whole.
    private func wordsCut(from element: XCUIElement, of app: XCUIApplication) throws -> Set<String> {
        let shown = Self.words(in: try linesShown(in: element, of: app).joined(separator: " "))
        return Self.words(in: element.label).filter { word in !shown.contains { Self.reads($0, as: word) } }
    }

    /// Types into the field in use, then waits for the on-screen keys to stand on the screen again with the field's end above them, as a person typing on the keys
    /// has them all along. The harness types through a hardware keyboard it attaches for the typing, and on the iOS 27.0 simulator the system takes the keys below
    /// the screen until it detaches, so a picture taken as the typing ends showed the sheet laid out with the keys down, its Save or caption where the note was;
    /// one taken as the keys rose again showed the keys over the note, before the page brought it above them. The simulator logs "Hardware keyboard attached",
    /// then "setMinimized:1", and "setMinimized:0" as it detaches, though keep_keys_on_screen.sh has turned automatic minimizing off. A field that never comes
    /// above the keys fails here, as it fails the picture.
    private func type(_ text: String, into field: XCUIElement, of app: XCUIApplication, line: UInt = #line) {
        app.typeText(text)
        let keys = app.otherElements.matching(identifier: "inputView").firstMatch
        let shown = NSPredicate { _, _ in keys.exists && keys.frame.minY < app.frame.maxY && field.exists && field.frame.maxY <= keys.frame.minY + 0.5 }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 10), .completed,
                       "after typing, the keys did not stand on the screen with the field's end above them", line: line)
    }

    /// Drags a list by that distance in the margin beside its rows, as a person would, so no row takes the touch: up for a positive
    /// distance, down for a negative one. On a phone on its side the margin starts inside the safe area, past the list's own edge.
    /// `reach` is how far along the list the touch starts, from the edge it moves away from.
    private func drag(_ list: XCUIElement, by distance: CGFloat, reach: CGFloat = 0.85) {
        let area = list.frame
        let margin = list.buttons.firstMatch.frame.minX - 8 - area.minX
        drag(from: list.coordinate(withNormalizedOffset: CGVector(dx: margin / area.width, dy: distance > 0 ? reach : 1 - reach)), by: -distance)
    }

    /// Drags a list until the element stands wholly inside it, and fails where the list is too short to show it whole.
    /// A text field scrolled wholly above the screen's top edge has no frame: XCUITest gives it a null rectangle, whose infinite edges read as below the list,
    /// so every drag went the wrong way. One scrolled below the screen keeps its frame, so a field without one is above and the list is dragged down to it.
    /// Bringing the song sheet's caption, at the list's end, into view left its note there on an iPhone 18 Pro on its side at the second largest size,
    /// once the reference links came between the two.
    private func bring(_ element: XCUIElement, into list: XCUIElement) {
        let label = element.label
        XCTAssertLessThanOrEqual(element.frame.height, list.frame.height, "the list is too short to show \(label) whole")
        for attempt in 0..<12 {
            let area = list.frame, frame = element.frame
            let below = frame.isNull ? -.infinity : frame.maxY - area.maxY, above = frame.isNull ? .infinity : area.minY - frame.minY
            if below <= 0.5, above <= 0.5 { break }
            // A touch travels some way before a list moves, so even a short way takes a longer drag; the list settles back from its end.
            let shift = min(max(max(below, above) + 8, 30), area.height * 0.6)
            // A list can ignore every drag from one height: the song sheet's, on an iPhone 18 Pro on its side at the first accessibility size, did at 85% once it had moved (PREB-64).
            drag(list, by: below > 0 ? shift : -shift, reach: attempt.isMultiple(of: 2) ? 0.85 : 0.75)
        }
        let area = list.frame, frame = element.frame
        XCTAssertTrue(frame.minY >= area.minY - 0.5 && frame.maxY <= area.maxY + 0.5, "\(label) never stood inside the list: \(frame) in \(area)")
    }
}
