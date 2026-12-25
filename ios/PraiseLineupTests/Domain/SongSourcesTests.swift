import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1260, the design's SourceFilter page): what the source buttons of a song sheet stand on. A song sheet offers no song of a group
/// other than the one whose date is planned, under All or under any button; and each song it offers stands under exactly one button, All
/// holding what the buttons hold together, the group's first, then Mine, the Catalog and the Songbook, each A to Z.
@MainActor
final class SongSourcesTests: XCTestCase {
    private let church = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
    private let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!

    private func song(_ id: String, _ title: String, tags: [String], starter: Bool = false, own: Bool? = nil, licence: SongLicence? = nil) -> Song {
        let chart = tags.map { "{tag: \($0)}\n" }.joined() + "[G]La la"
        return Song(
            id: id, title: title, artist: "Trad", key: "G", time: "4/4", bpm: 80, starter: starter, chordPro: chart, own: own, licence: licence)
    }

    /// Where the person plans: in New Life while also in The Wanderers, in New Life alone, or alone in no group.
    private enum Place: CaseIterable { case twoGroups, oneGroup, justMe }
    /// The person's own "Lift": not there, only theirs, or with the open group's copy of it, which a setlist takes in its place (PLS-517).
    private enum Lift: CaseIterable { case none, own, copied }
    /// Whether lists show the Songbook, none of it, or only the one song picked into them.
    private enum Songbook: CaseIterable { case shown, hidden, onePicked }

    /// What one arrangement of the libraries holds, and what a song sheet must offer from it, written out here in the order the sheet must list it.
    private struct Case {
        var place: Place
        var lift: Lift
        var songbook: Songbook
        /// Bits: the group's Zion, the group's edited copy of the Songbook's Be Thou (made offline, it keeps that song's id), my Kindle, the
        /// Catalog's Cornerstone, the Songbook's Abide, its Be Thou, and what the other group has: Aaron, its own edited Abide, its catalog's Dawn.
        var held: Int
        func has(_ bit: Int) -> Bool { held & (1 << bit) != 0 }

        /// Library chip and song, as "id title": two songs can share an id, so the title tells them apart.
        func offered(toASetlist: Bool, groupChip: String) -> [(source: String, song: String, tags: [String])] {
            let grouped = place != .justMe
            let shows = { (picked: Bool) in songbook == .shown || (songbook == .onePicked && picked) }
            let rows: [(Bool, String, String, [String])] = [
                (grouped && has(1), groupChip, "be-thou Be Thou, our way", ["Fast"]),
                (grouped && lift == .copied, groupChip, "lift-copy Lift", ["Communion"]),
                (grouped && has(0), groupChip, "zion Zion", ["Communion"]),
                (has(2), "Mine", "kindle Kindle", ["Fast"]),
                (lift != .none && !(toASetlist && grouped && lift == .copied), "Mine", "lift Lift", ["Mine only"]),
                (grouped && has(3), "Catalog", "cornerstone Cornerstone", ["Communion"]),
                (has(4) && shows(true), "Starter", "abide Abide", ["Lent"]),
                (has(5) && shows(false) && !(grouped && has(1)), "Starter", "be-thou Be Thou", ["Lent"]),
            ]
            return rows.filter(\.0).map { ($0.1, $0.2, $0.3) }
        }
    }

    private func fill(_ store: Store, _ given: Case) {
        var state = SavedState()
        let me = UserDTO(id: UUID(uuidString: "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A")!, displayName: "Ruth", ageConfirmed16: true)
        let licence = SongLicence(licensor: "PraiseCharts")
        if given.place == .justMe {
            state.justMe = true
        } else {
            state.account = AccountSnapshot(user: me, church: GroupDTO(id: church, name: "New Life", country: "NL", ccliLicenceNumber: nil, role: .leader))
        }
        // An archived Songbook song is always held, so the server's Songbook is never empty, which would put the bundled one in its place.
        var retired = song("retired", "Retired", tags: ["Old"], starter: true)
        retired.archived = true
        var sync = SyncState(churchID: church)
        sync.starters = [retired]
        if given.has(4) { sync.starters.append(song("abide", "Abide", tags: ["Lent"], starter: true)) }
        if given.has(5) { sync.starters.append(song("be-thou", "Be Thou", tags: ["Lent"], starter: true)) }
        if given.place != .justMe, given.has(3) { sync.catalog = [song("cornerstone", "Cornerstone", tags: ["Communion"], licence: licence)] }
        state.sync = sync
        var songs: [Song] = []
        if given.has(2) { songs.append(song("kindle", "Kindle", tags: ["Fast"], own: true)) }
        if given.lift != .none {
            var lift = song("lift", "Lift", tags: ["Mine only"], own: true)
            if given.lift == .copied, given.place != .justMe {
                lift.groupCopies = [church.uuidString: "lift-copy"]
                songs.append(song("lift-copy", "Lift", tags: ["Communion"]))
            }
            songs.append(lift)
        }
        if given.place != .justMe {
            if given.has(0) { songs.append(song("zion", "Zion", tags: ["Communion"])) }
            if given.has(1) { songs.append(song("be-thou", "Be Thou, our way", tags: ["Fast"])) }
        }
        state.customSongs = songs
        state.showStarterSongs = given.songbook == .shown
        state.songbookPicks = given.songbook == .onePicked ? ["abide"] : []
        if given.place == .twoGroups {
            var theirs: [Song] = []
            if given.has(6) { theirs.append(song("aaron", "Aaron", tags: ["Theirs"])) }
            if given.has(7) { theirs.append(song("abide", "Abide, their way", tags: ["Theirs"])) }
            var other = SyncState(churchID: band)
            if given.has(8) { other.catalog = [song("dawn", "Dawn", tags: ["Theirs"], licence: licence)] }
            let wanderers = GroupDTO(id: band, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .member, kind: .band)
            state.parked = [band.uuidString: ParkedGroup(church: wanderers, songs: theirs, sync: other, owner: me.id)]
        }
        store.mutate { $0 = state }
    }

    private func names(_ found: (count: Int, rows: [LibrarySong])) -> [String] { found.rows.map { "\($0.song.id) \($0.song.title)" } }

    /// Every arrangement of eleven songs in the three places, asked as each sheet asks: Combine's and the Setlist sheet's scope, Add from
    /// library's with an empty setlist, and Add from library's again with each offered song already in the setlist.
    func testEverySongASheetOffersStandsUnderOneButtonAndNoOtherGroupsSongIsOffered() {
        let store = Store(directory: nil)
        var arrangements = 0
        for place in Place.allCases {
            // The other group's songs only exist beside one, and alone there is no group and no catalog.
            let bits = place == .twoGroups ? 0..<512 : 0..<64
            for lift in Lift.allCases {
                for songbook in Songbook.allCases {
                    for held in bits {
                        let given = Case(place: place, lift: lift, songbook: songbook, held: held)
                        fill(store, given)
                        check(store, given)
                        arrangements += 1
                        if testRun?.failureCount ?? 0 > 3 { return }
                    }
                }
            }
        }
        XCTAssertEqual(arrangements, (512 + 64 + 64) * 3 * 3)
    }

    private func check(_ store: Store, _ given: Case) {
        let model = store.library
        let groupChip = given.place == .twoGroups ? church.uuidString : "Church"
        let entries = store.libraryEntries
        let inSetlist = given.offered(toASetlist: true, groupChip: groupChip).map { String($0.song.prefix { $0 != " " }) }
        let scopes: [SongScope] = [.listed(), .setlist(besides: [])] + inSetlist.map { .setlist(besides: [$0]) }
        for scope in scopes {
            var toASetlist = true
            var besides: Set<String> = []
            switch scope {
            case .setlist(let ids): besides = ids
            default: toASetlist = false
            }
            let expected = given.offered(toASetlist: toASetlist, groupChip: groupChip).filter { !besides.contains(String($0.song.prefix { $0 != " " })) }
            let all = model.songs(in: scope, query: "", tags: [], order: .source)
            XCTAssertEqual(names(all), expected.map(\.song), "All: \(given) \(scope)")
            XCTAssertEqual(all.rows.map { entries.entry(of: $0)?.id }, expected.map(\.source), "the tile at each row's end: \(given) \(scope)")
            let sources = model.sources(in: scope)
            var buttons: [String] = []
            for row in expected where buttons.last != row.source { buttons.append(row.source) }
            XCTAssertEqual(sources, buttons, "the buttons: \(given) \(scope)")
            for source in sources {
                let theirs = expected.filter { $0.source == source }
                let picked = SongScope.source(source, of: scope)
                XCTAssertEqual(names(model.songs(in: picked, query: "", tags: [], order: .source)), theirs.map(\.song), "\(source): \(given) \(scope)")
                XCTAssertEqual(model.tags(in: picked), Set(theirs.flatMap(\.tags)).sorted(), "\(source)'s tags: \(given) \(scope)")
                for tag in Set(theirs.flatMap(\.tags)) {
                    XCTAssertEqual(
                        names(model.songs(in: picked, query: "i", tags: [SongTags.key(tag)], order: .source)),
                        theirs.filter { $0.tags.contains(tag) && $0.song.drop { $0 != " " }.lowercased().contains("i") }.map(\.song),
                        "\(source), \(tag) and a search: \(given) \(scope)")
                }
            }
        }
    }
}
