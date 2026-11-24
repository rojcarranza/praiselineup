import XCTest
@testable import PraiseLineup

/// Intent (PLS-347, the captain's words "Approve all songs that we can use for free"): the approved starter songs of PLS-341's list
/// are bundled with chords, in the free version only, with the credit line the Creative Commons songs require; the four songs on
/// hold and the 32 that are not free stay out. PLS-724 (the scout's task 5, PLS-708) adds the four openly licensed modern songs: one under CC BY 4.0 and
/// three that their writers put in the public domain.
final class StarterLibraryTests: XCTestCase {
    /// The 85 free everywhere, the 7 free in one version without a hold, the 13 CC BY 3.0 songs of PLS-341's approved list, and PLS-724's four
    /// (Here I Am under CC BY 4.0; Christ Is Our Cornerstone, Where You Lead and I Place My Trust in God, public domain by their writers).
    private let approved: [String] = [
        "mighty-fortress", "all-hail", "praise-to-the-lord", "now-thank", "immortal",
        "o-worship", "our-help", "crown-him", "almighty-king", "fairest",
        "thousand-tongues", "rejoice", "love-divine", "doxology", "holy-god",
        "beauty-earth", "joyful", "fathers-world", "church-foundation", "dear-lord",
        "blessed-assurance", "to-god-glory", "what-a-friend", "nothing-but-blood", "need-thee",
        "tis-so-sweet", "trust-obey", "count-blessings", "surrender-all", "leaning",
        "power-blood", "promises", "get-to-heaven", "just-as-i-am", "softly-tenderly",
        "in-the-garden", "solid-rock", "stand-amazed", "since-jesus-came", "washed-blood",
        "grace-greater", "roll-called", "love-lifted", "when-i-survey", "rock-of-ages",
        "man-of-sorrows", "sacred-head", "christ-risen", "christ-arose", "abide",
        "nearer", "my-jesus", "take-my-life", "jesus-loves-me", "guide-me",
        "deep-love", "lover-soul", "lords-shepherd", "wondrous-love", "long-expected",
        "simple-gifts", "love-wilt-not", "faith-looks-up", "fountain", "marching-zion",
        "joy-world", "silent-night", "come-faithful", "hark-herald", "angels-heard",
        "first-noel", "what-child", "holy-night", "away-manger", "o-come-emmanuel",
        "bleak-midwinter", "three-kings", "midnight-clear", "god-rest", "good-christian",
        "angels-realms", "swing-low", "were-you-there", "old-time-religion", "go-down-moses",
        "jesus-paid", "little-town", "keep-singing", "michael-row", "go-tell",
        "circle", "whole-world", "pilato-home", "pilato-more", "pilato-yours",
        "pilato-risen", "pilato-let-sing", "pilato-praise", "pilato-gracious", "pilato-sing-to-you",
        "pilato-restore", "pilato-shepherd", "pilato-precious", "pilato-tongues", "pilato-feet",
        "hopkins-here-i-am", "cornerstone-pilato", "where-you-lead", "place-my-trust"
    ]
    /// Held (three until 1 January 2027, Thine Be the Glory until its 1930 printing is confirmed) and not free: never bundled.
    private let leftOut: [String] = [
        "thine-glory", "hopefulness", "one-day", "lift-high",
        "faithfulness", "how-great", "rugged-cross", "be-still", "turn-eyes", "wonderful-grace",
        "living-for-jesus", "precious-memories", "love-of-god", "hold-me-fast", "before-throne", "chains-gone",
        "cornerstone", "townend-shepherd", "wonderful-cross", "glorious-day", "lord-of-dance", "happy-day",
        "fly-away", "he-lives", "spirit-living", "precious-lord", "closer-walk", "morning-broken",
        "wonder-wander", "drummer-boy", "seek-first", "give-thanks", "father-adore", "little-light",
        "kumbaya", "decided"
    ]
    private var library: [Song] { StarterLibrary.songs }

    func testEveryApprovedSongIsBundledOnceAndNoOtherIsAdded() {
        XCTAssertEqual(approved.count, 109)
        XCTAssertEqual(library.map(\.id).sorted(), approved.sorted())
        XCTAssertEqual(Set(SampleChurch.bundled.map(\.id)).count, SampleChurch.bundled.count, "no id repeats across the eight retired songs and the library")
    }

    func testTheHeldAndTheNotFreeSongsAreLeftOut() {
        let ids = Set(SampleChurch.bundled.map(\.id))
        for id in leftOut { XCTAssertFalse(ids.contains(id), "\(id) must not be bundled") }
    }

    func testEverySongIsAStarterWithChordsOnEveryLineAndADiagramForEveryChord() {
        let shapes = ChordShapes.shared
        for song in library {
            XCTAssertTrue(song.starter, song.id)
            XCTAssertFalse(song.title.isEmpty || song.artist.isEmpty, song.id)
            XCTAssertNotNil(Note.parse(song.key.hasSuffix("m") ? String(song.key.dropLast()) : song.key), "\(song.id): key \(song.key)")
            let lines = song.chart.sections.flatMap(\.lines)
            XCTAssertGreaterThanOrEqual(lines.count, 4, "\(song.id) has its words")
            XCTAssertTrue(lines.allSatisfy(\.hasChords), "\(song.id): a line has no chord")
            XCTAssertTrue(song.chart.sections.allSatisfy { !$0.lines.isEmpty || $0.repeatOf != nil }, song.id)
            XCTAssertTrue(song.chart.chords.contains { $0 == song.key }, "\(song.id) uses its own key chord \(song.key)")
            for chord in song.chart.chords {
                let name = ChordDisplay(writtenKey: song.key, key: song.key).name(for: chord)
                XCTAssertFalse(shapes.shapes(forName: name).isEmpty, "\(song.id): \(chord) has no diagram")
            }
        }
    }

    func testPublicDomainSongsCarryTheirCreditAndTheStarterLine() {
        for song in library where !song.isOpenLicence {
            XCTAssertEqual(song.credits.first(where: { $0.hasPrefix("Public domain") }), "Public domain · Songbook", song.id)
            XCTAssertFalse(song.credits.first?.contains("(d. ") ?? true, "\(song.id): credits carry no death dates")
        }
    }

    /// The writer\'s own title: the library adds a note to "Precious Lord (not Dorsey\'s song)" so it is not mistaken for Dorsey\'s hymn.
    private func writersTitle(_ song: Song) -> String { song.id == "pilato-precious" ? "Precious Lord" : song.title }

    /// CC BY asks for the writer, the title, the licence name with its link, and a note that the chart is an adaptation. The version
    /// each song is licensed under is typed here, from its source: Pilato's repository says 3.0, Keith T Hopkins's page says 4.0.
    func testEveryCreativeCommonsSongShowsItsRequiredCreditLine() {
        let open = library.filter(\.isOpenLicence)
        XCTAssertEqual(open.count, 14)
        let licence = { (version: String) in (name: "CC BY \(version)", link: "https://creativecommons.org/licenses/by/\(version)/") }
        for song in open {
            let isHopkins = song.id == "hopkins-here-i-am"
            XCTAssertTrue(isHopkins || song.id.hasPrefix("pilato-"), song.id)
            let version = licence(isHopkins ? "4.0" : "3.0")
            XCTAssertEqual(song.credits.count, 3, song.id)
            XCTAssertTrue(song.credits[0].contains(isHopkins ? "Keith T Hopkins" : "Pilato"), "\(song.id): writer named")
            XCTAssertTrue(song.credits[1].contains("\u{201C}\(writersTitle(song))\u{201D}") && song.credits[1].contains(version.name) && song.credits[1].contains(version.link), "\(song.id): title, licence and link")
            XCTAssertTrue(song.credits[2].hasPrefix("Chart adapted for PraiseLineup"), "\(song.id): adaptation note")
        }
    }

    /// The three songs their writers put in the public domain carry the starter line and no Creative Commons line, so they are not offered as shared text.
    func testTheWriterDedicatedPublicDomainSongsAreNotMarkedAsOpenLicence() throws {
        for id in ["cornerstone-pilato", "where-you-lead", "place-my-trust"] {
            let song = try XCTUnwrap(library.first { $0.id == id }, id)
            XCTAssertFalse(song.isOpenLicence, id)
            XCTAssertEqual(song.credits.count, 2, id)
            XCTAssertEqual(song.credits[1], "Public domain · Songbook", id)
        }
    }

    /// CC BY 4.0 is a new licence for the Songbook: its link is recognised, and the song shares as text with the 4.0 credit line.
    func testACcBy40SongSharesAsTextWithItsLicenceLine() throws {
        let song = try XCTUnwrap(library.first { $0.id == "hopkins-here-i-am" })
        XCTAssertTrue(song.isOpenLicence)
        XCTAssertTrue(song.sharedText.hasPrefix("Here I Am\nKeith T Hopkins\n"))
        XCTAssertTrue(song.sharedText.contains("CC BY 4.0 · https://creativecommons.org/licenses/by/4.0/"))
        XCTAssertFalse(song.sharedText.contains("CC BY 3.0"))
    }

    /// The licence forbids locking a song away, so an openly licensed song can be shared as text with its chords and credits.
    func testAnOpenlyLicensedSongSharesAsTextWithChordsAndCredits() throws {
        let song = try XCTUnwrap(library.first { $0.id == "pilato-home" })
        XCTAssertTrue(song.isOpenLicence)
        XCTAssertTrue(song.sharedText.hasPrefix("Home\n"))
        XCTAssertTrue(song.sharedText.contains(song.chordPro))
        XCTAssertTrue(song.sharedText.contains("CC BY 3.0"))
        XCTAssertFalse(try XCTUnwrap(library.first { $0.id == "mighty-fortress" }).isOpenLicence)
    }

    /// The free version only (PLS-341's conditions): each of these protected additions must be absent from the chart.
    func testTheFreeVersionLeavesOutTheProtectedAdditions() throws {
        func text(_ id: String) throws -> String { try XCTUnwrap(library.first { $0.id == id }).chordPro.replacingOccurrences(of: "\\[[^\\]]*\\]", with: "", options: .regularExpression) }
        XCTAssertFalse(try text("jesus-paid").contains("paid my debt"), "the 2006 bridge")
        XCTAssertFalse(try text("keep-singing").contains("tyrants"), "Doris Plenn's verse")
        XCTAssertFalse(try text("keep-singing").lowercased().contains("since love is lord"), "Doris Plenn's wording of verse 2")
        XCTAssertFalse(try text("fathers-world").contains("Crawford"), "the 1972 verse")
        XCTAssertFalse(try text("joyful").lowercased().contains("alleluia, alleluia"), "no added chorus")
        XCTAssertFalse(try text("when-i-survey").contains("Oh the wonderful cross"), "Tomlin's chorus")
        XCTAssertFalse(try text("solid-rock").contains("Christ alone"), "Hillsong's chorus")
    }
}
