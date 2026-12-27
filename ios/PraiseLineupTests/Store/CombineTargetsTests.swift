import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (VISION.md, "Songs belong to whoever brought them"; docs/PRD.md section 8, rules 1 and 6): a group's song never goes to another library and
/// nobody copies a catalog song, so Combine songs offers, and its Save takes, only songs that may go where the new song goes.
@MainActor
final class CombineTargetsTests: XCTestCase {
    private let church = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
    private let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
    private let me = UserDTO(id: UUID(uuidString: "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A")!, displayName: "Ruth Jansen", ageConfirmed16: true)

    private enum Library: String, CaseIterable {
        case mine = "Mine"
        case church = "New Life"
        case band = "The Wanderers"
    }

    /// Who the person is, and the library a new song goes to from each place Add to can stand, in the order of `Library`.
    private struct Person {
        var name: String
        var leadsChurch: Bool?
        var leadsBand: Bool?
        var goesTo: [Library]
    }
    private let people = [
        Person(name: "alone", goesTo: [.mine, .mine, .mine]),
        Person(name: "leads one group", leadsChurch: true, goesTo: [.church, .church, .church]),
        Person(name: "member of one group", leadsChurch: false, goesTo: [.mine, .mine, .mine]),
        Person(name: "leads both", leadsChurch: true, leadsBand: true, goesTo: [.mine, .church, .band]),
        Person(name: "leads the church", leadsChurch: true, leadsBand: false, goesTo: [.mine, .church, .mine]),
        Person(name: "leads the band", leadsChurch: false, leadsBand: true, goesTo: [.mine, .mine, .band]),
        Person(name: "leads neither", leadsChurch: false, leadsBand: false, goesTo: [.mine, .mine, .mine]),
    ]

    private func song(_ id: String, _ title: String, starter: Bool = false, own: Bool? = nil, licence: SongLicence? = nil) -> Song {
        Song(
            id: id, title: title, artist: "Trad", key: "G", time: "4/4", bpm: 80, starter: starter,
            chordPro: "{start_of_verse: Verse 1}\n[G]\(title)\n{end_of_verse}", own: own, licence: licence)
    }

    /// The person's Kindle, the Songbook's Abide and Be Thou, the church's Zion and its Catalog's Cornerstone, and the band's Aaron. Each group also
    /// has its own edit of Be Thou, which keeps the Songbook song's id as an edit made offline does.
    private func store(_ person: Person, open: Library) -> Store {
        var songbook = SyncState(churchID: church)
        songbook.starters = [song("abide", "Abide", starter: true), song("be-thou", "Be Thou", starter: true)]
        var state = SavedState()
        state.showStarterSongs = true
        state.sync = songbook
        state.customSongs = [song("kindle", "Kindle", own: true)]
        if let leads = person.leadsChurch {
            let newLife = GroupDTO(id: church, name: "New Life", country: "NL", ccliLicenceNumber: nil, role: leads ? .leader : .member)
            state.account = AccountSnapshot(user: me, church: newLife)
            state.sync?.catalog = [song("cornerstone", "Cornerstone", licence: SongLicence(licensor: "PraiseCharts"))]
            state.customSongs += [song("zion", "Zion"), song("be-thou", "Be Thou, New Life's way")]
        } else {
            state.justMe = true
        }
        if let leads = person.leadsBand {
            let wanderers = GroupDTO(id: band, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: leads ? .leader : .member, kind: .band)
            songbook.churchID = band
            let theirs = [song("aaron", "Aaron"), song("be-thou", "Be Thou, the Wanderers' way")]
            state.parked = [band.uuidString: ParkedGroup(church: wanderers, songs: theirs, sync: songbook, owner: me.id)]
        }
        let store = Store(directory: nil)
        store.mutate { $0 = state }
        if open == .band { store.open(group: band) }
        return store
    }

    /// What the lists offer for a new song in `home` while `open` is the open group, each group's songs only while it is open.
    private func offered(_ home: Library, open: Library, to person: Person) -> [String] {
        switch (home, open) {
        case (.mine, _): person.leadsChurch == nil ? ["Kindle", "Abide", "Be Thou"] : ["Kindle", "Abide"]
        case (.church, .church): ["Be Thou, New Life's way", "Zion", "Kindle", "Abide"]
        case (.band, .band): ["Aaron", "Be Thou, the Wanderers' way", "Kindle", "Abide"]
        default: ["Kindle", "Abide"]
        }
    }

    /// Where each copy of a song is, by raw rows and not by the read model: "library title", for every library on the phone.
    private func rows(_ store: Store) -> Set<String> {
        let open = store.state.account?.church?.id == band ? "The Wanderers" : "New Life"
        var found = Set(store.state.customSongs.map { "\($0.own == true ? "Mine" : open) \($0.title)" })
        for group in store.state.parked.values where group.church.id != store.state.account?.church?.id {
            found.formUnion(group.songs.map { "\(group.church.name) \($0.title)" })
        }
        return found
    }

    /// Every person, every place Add to can stand, either group open, and every ordered pair of two different songs, a deleted one's id among them.
    func testAMixIsOfferedAndSavedOnlyWhereBothItsSongsMayGo() {
        let targets: [Library: AddTarget] = [.mine: .mine, .church: .group(church), .band: .group(band)]
        let ids = ["kindle", "abide", "be-thou", "cornerstone", "zion", "aaron", "deleted"]
        var saves = 0
        for person in people {
            for (place, home) in zip(Library.allCases, person.goesTo) {
                for open in person.leadsBand == nil ? [Library.church] : [.church, .band] {
                    let at = "\(person.name), Add to \(place.rawValue), \(open.rawValue) open"
                    let target = targets[place]!
                    let before = store(person, open: open)
                    let offered = offered(home, open: open, to: person)
                    let sheet = before.library.songs(in: .mix(before.newSongHome(for: target)), query: "", order: .source).rows.map(\.song.title)
                    XCTAssertEqual(sheet, offered, "the song sheet: \(at)")
                    // A group's page left open while another group opens still takes the songs only its own group has.
                    let only: [Library: [String]] = [.church: ["zion"], .band: ["aaron"]]
                    let taken = Set(offered.map { $0.hasPrefix("Be Thou") ? "be-thou" : $0.lowercased() } + (only[home] ?? []))
                    for first in ids {
                        for second in ids where second != first {
                            let store = store(person, open: open)
                            let picks: [Store.CombinePick] = [.init(songID: first, sectionIndex: 0), .init(songID: second, sectionIndex: 0)]
                            let mix = store.saveMix(name: "Mix", first: first, second: second, picks: picks, key: "G", to: target)
                            let expected = taken.contains(first) && taken.contains(second)
                            XCTAssertEqual(mix != nil, expected, "\(first) and \(second): \(at)")
                            XCTAssertEqual(rows(store).subtracting(rows(before)), expected ? ["\(home.rawValue) Mix"] : [], "\(first) and \(second): \(at)")
                            saves += 1
                            if testRun?.failureCount ?? 0 > 5 { return }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(saves, (3 * 1 + 4 * 2) * 3 * 42)
    }
}
