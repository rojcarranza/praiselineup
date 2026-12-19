import Vision
import XCTest

/// What the tests in more than one of the AccessibilityAuditTests files share: a song file to import, the words a picture of
/// the screen or of an element shows, and a slow drag that moves the page.
extension AccessibilityAuditTests {
    /// The row Add from library offers for a song imported from a file, found by searching for part of its title. With the Songbook on the sheet lists
    /// 1,182 songs before a song added on the device and draws only the rows near its top, so the row is not there until the search narrows the list (PLS-1116).
    func importedSongRow(in app: XCUIApplication, searching words: String) -> XCUIElement {
        let search = app.textFields["Title, artist or key"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "Add from library did not open")
        search.tap()
        search.typeText(words)
        return app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-cho-'")).firstMatch
    }

    /// A leader's arrangement of a public-domain hymn, as a song file has it: a long title, and eleven sections, more than a lineup row names.
    static let praiseToTheLord = """
        {title: Praise to the Lord, the Almighty, the King of Creation}
        {lyricist: Joachim Neander}
        {key: F}
        {tempo: 96}
        {time: 3/4}
        {start_of_intro}
        [F] [C] [F]
        {start_of_verse: Verse 1}
        [F]Praise to the Lord, the Al[C]mighty, the King of cre[F]ation
        {start_of_chorus}
        [Dm]All ye who hear, now to [C]his temple draw [F]near
        {start_of_verse: Verse 2}
        [F]Praise to the Lord, who o'er [C]all things so wondrously [F]reigneth
        {start_of_chorus}
        [Dm]Hast thou not seen how thy [C]desires e'er have [F]been
        {start_of_interlude}
        [F] [C] [F]
        {start_of_verse: Verse 3}
        [F]Praise to the Lord, who doth [C]prosper thy work and de[F]fend thee
        {start_of_bridge}
        [Dm]Ponder anew what the [C]Almighty can [F]do
        {start_of_chorus}
        [Dm]All that hath life and [C]breath, come now with [F]praises
        {start_of_tag}
        [F]Let the amen sound from his [C]people a[F]gain
        {start_of_outro}
        [F] [C] [F]
        """

    /// The words a picture of the screen shows. A song row gives its title to VoiceOver whether or not the title is cut, and the audit's text-clipped check found nothing on a page with one cut.
    func wordsOnScreen() throws -> String {
        let reading = VNRecognizeTextRequest()
        reading.recognitionLevel = .accurate
        try VNImageRequestHandler(data: XCUIScreen.main.screenshot().pngRepresentation).perform([reading])
        return (reading.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    /// Words of four letters or more; shorter ones read unreliably in a picture.
    static func words(in text: String) -> Set<String> {
        Set(
            text.uppercased().split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter {
                $0.count >= 4 && $0.allSatisfy(\.isLetter)
            })
    }

    /// Whether a picture's reading is this word. The reading can miss one letter (Heber as Hener, on This Sunday's first row), which
    /// keeps the word's length, while a word broken across lines reads shorter.
    /// A badge's icon, drawn just before its word, reads as one more letter in front of it ("aSongbook"): that is the whole word too.
    static func reads(_ shown: String, as word: String) -> Bool {
        (shown.count == word.count && zip(shown, word).filter { $0 != $1 }.count <= 1) || (shown.count == word.count + 1 && shown.dropFirst() == word[...])
    }

    /// The lines of text a picture of the element shows.
    func linesShown(in element: XCUIElement, of app: XCUIApplication) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        // A picture of a turned iPhone reads sideways. The iPhone Duo's app does not turn with it, so its picture stays upright.
        let screen = XCUIScreen.main.screenshot().image.size
        let sideways = (screen.width > screen.height) != (app.frame.width > app.frame.height)
        try VNImageRequestHandler(cgImage: XCTUnwrap(element.screenshot().image.cgImage), orientation: sideways ? .left : .up).perform([request])
        return request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
    }

    /// The lines of text one picture of an upright screen shows inside each frame, given in the screen's points. One picture serves every
    /// frame, so it holds what shows only for a moment: the click's bar hides 3 s after its count-in, and a picture of each of its five
    /// labels in turn took longer than that.
    func linesShown(in frames: [CGRect], of picture: XCUIScreenshot, app: XCUIApplication) throws -> [[String]] {
        let image = try XCTUnwrap(picture.image.cgImage)
        let scale = CGFloat(image.width) / app.frame.width
        return try frames.map { frame in
            let pixels = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: XCTUnwrap(image.cropping(to: pixels))).perform([request])
            return request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        }
    }

    /// Fails for each word a picture of the element does not show whole. The element is first dragged just clear of the floating tab bar,
    /// which recognition cannot read through, from the element itself: the tempo panel above a metronome row would take the drag.
    /// Stage mode covers the tab bar, which stays in the app's tree under it, so there the screen's bottom is the edge: the stage footer's Next
    /// label is a button, and a drag from it on a page that does not scroll opens the next song.
    /// Case is not compared: recognition reads "Come" as "come" now and then, and a broken word still comes back in pieces. A word of four
    /// letters or more may read with one letter wrong, as `reads(_:as:)` allows (Zonsopgang as Lonsopgang, on a Dutch light theme tile at the
    /// largest text size on an iPhone, every run); a shorter one must read exactly, since "It" and "Is" differ by one letter.
    func assertShowsWhole(_ words: [String], in element: XCUIElement, of app: XCUIApplication, line: UInt = #line) throws {
        let tabBar = app.tabBars.firstMatch
        let bottom = tabBar.exists && tabBar.isHittable ? tabBar.frame.minY : app.frame.maxY
        for _ in 0..<6 where element.frame.maxY > bottom {
            let y = min(element.frame.minY + 10, bottom - 20)
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: element.frame.midX, dy: y))
            drag(from: start, by: -max(0, min(element.frame.maxY - bottom + 4, y - 130)))
        }
        assertWhole(words, in: try linesShown(in: element, of: app), line: line)
    }

    /// Fails for each word the lines read from a picture do not hold whole, compared as `assertShowsWhole` says. After an icon a word of
    /// four letters or more may also read with any letters in front of it: the click bar's Sound icon, sound waves, reads as "•lI" before
    /// "Sound", one word with it. A broken word still comes back in pieces, none ending in the whole word.
    func assertWhole(_ words: [String], in lines: [String], afterIcon: Bool = false, line: UInt = #line) {
        let shown = lines.flatMap { $0.split(whereSeparator: \.isWhitespace) }.map {
            $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)).lowercased()
        }
        for word in words {
            let whole = word.trimmingCharacters(in: .punctuationCharacters.union(.symbols)).lowercased()
            let read = whole.count >= 4 ? shown.contains { Self.reads($0, as: whole) || (afterIcon && $0.hasSuffix(whole)) } : shown.contains(whole)
            XCTAssertTrue(read, "\(word) did not show whole; the picture reads \(lines)", line: line)
        }
    }

    /// Moves the page under the point by the distance. A slow drag held at its end stops there; a swipe coasts on and a fast drag can read as a tap.
    func drag(from point: XCUICoordinate, by distance: CGFloat) {
        point.press(forDuration: 0.05, thenDragTo: point.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }
}
