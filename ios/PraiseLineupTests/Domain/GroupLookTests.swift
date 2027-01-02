// group looks (automatic colours assigned in order, what each answer of the server means for a pick, persistence across refreshes, accessibility)

import UIKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (captain, PLS-89): "I want to be able to change icons of the churches and change colors so I don't confuse the churches." Each person
/// picks an icon and a colour for every group they are in; it is saved on their own membership; until they pick, every group has its own colour;
/// the icon and tag words stay readable (4.5:1) in light and dark. Server answers are canned in the shape of the real one.
@MainActor
final class GroupLookTests: XCTestCase {
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-look-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func church(_ id: String, _ name: String, kind: GroupKind = .church, icon: String? = nil, color: String? = nil) -> GroupDTO {
        GroupDTO(id: UUID(uuidString: id)!, name: name, country: "NL", ccliLicenceNumber: nil, role: .member, kind: kind, icon: icon, color: color)
    }

    private let a = "11111111-1111-1111-1111-111111111111", b = "22222222-2222-2222-2222-222222222222", c = "33333333-3333-3333-3333-333333333333"

    // MARK: Automatic colours (question 3)

    func testWithoutAPickAFirstChurchIsGreenAFirstBandGoldAndEachNextGroupTakesTheNextFreeColour() {
        let looks = GroupLook.resolve([church(a, "New Life"), church(b, "Praise"), church(c, "The Wanderers", kind: .band)])
        XCTAssertEqual(looks[UUID(uuidString: a)!], GroupLook(icon: .church, color: .green))
        XCTAssertEqual(looks[UUID(uuidString: c)!], GroupLook(icon: .wave, color: .gold))
        XCTAssertEqual(looks[UUID(uuidString: b)!]?.color, .named(.teal), "the second church takes the next free colour after green and gold")
        XCTAssertEqual(Set(looks.values.map(\.color)).count, 3, "no two groups share a colour")
    }

    func testAnAutomaticColourDoesNotMoveWhenAnotherGroupIsRenamed() {
        let before = GroupLook.resolve([church(a, "New Life"), church(b, "Praise")])
        let after = GroupLook.resolve([church(a, "Zion"), church(b, "Praise")])
        XCTAssertEqual(before, after)
    }

    /// Issue #1270: gray is Mine's until someone picks another, and a picked colour of their own takes none of the eight.
    func testAutomaticColoursNeverIncludeGrayAndAColourOfTheirOwnTakesNoneOfThem() {
        let many = (1...9).map { church("00000000-0000-0000-0000-00000000000\($0)", "Church \($0)", color: $0 == 9 ? "#26713b" : nil) }
        let looks = GroupLook.resolve(many)
        XCTAssertEqual(Set(looks.values.map(\.color)).count, 9)
        XCTAssertFalse(looks.values.contains { $0.color == .named(.gray) })
        XCTAssertEqual(looks[many[0].id]?.color, .named(.green), "a colour of their own near green leaves green for the first church")
    }

    // MARK: What the server sends

    func testAGroupTakesTheIconAndColourItsRecordCarriesAndFallsBackForOnesThisVersionDoesNotKnow() {
        let looks = GroupLook.resolve([church(a, "New Life", icon: "dove", color: "sky"), church(b, "Praise", icon: "hologram", color: "ultraviolet")])
        XCTAssertEqual(looks[UUID(uuidString: a)!], GroupLook(icon: .dove, color: .sky))
        XCTAssertEqual(looks[UUID(uuidString: b)!]?.icon, .church, "an icon from a newer server shows today's icon for the kind")
        XCTAssertNotEqual(looks[UUID(uuidString: b)!]?.color, .named(.sky), "an unknown colour is given a free one, not another group's")
    }

    func testAGroupFromAnOlderServerDecodesWithoutALookAndOneWithALookKeepsIt() throws {
        let old = #"{"id":"\#(a)","name":"New Life","country":"NL","role":"member","kind":"church"}"#
        XCTAssertNil(try JSONDecoder().decode(GroupDTO.self, from: Data(old.utf8)).color)
        let new = #"{"id":"\#(a)","name":"New Life","country":"NL","role":"member","kind":"church","icon":"flame","color":"berry"}"#
        let decoded = try JSONDecoder().decode(GroupDTO.self, from: Data(new.utf8))
        XCTAssertEqual([decoded.icon, decoded.color], ["flame", "berry"])
    }

    // MARK: Saving a pick

    private func signedInModel(in folder: String = "") async -> (AccountModel, Store) {
        let store = Store(directory: dir.appendingPathComponent(folder, isDirectory: true))
        store.seedTwoGroups()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: "tok"), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store)
    }

    func testAPickIsSentForThatGroupAloneAndShowsAtOnceInTheOpenGroupAndAParkedOne() async throws {
        let (account, store) = await signedInModel()
        let open = store.state.account!.church!.id
        let parked = store.groups.first { !$0.isOpen }!.id
        StubServer.routes["PUT churches/\(open.uuidString)/look"] = (204, "")
        StubServer.routes["PUT churches/\(parked.uuidString)/look"] = (204, "")
        let savedOpen = await account.setLook(GroupLook(icon: .dove, color: .sky), for: open)
        let savedParked = await account.setLook(GroupLook(icon: .keys, color: .berry), for: parked)
        XCTAssertTrue(savedOpen && savedParked)
        XCTAssertEqual(store.look(of: open), GroupLook(icon: .dove, color: .sky))
        XCTAssertEqual(store.look(of: parked), GroupLook(icon: .keys, color: .berry))
        let body = try XCTUnwrap(StubServer.bodies["PUT churches/\(open.uuidString)/look"])
        XCTAssertEqual(try JSONSerialization.jsonObject(with: body) as? [String: String], ["icon": "dove", "color": "sky"])
    }

    func testAPickSurvivesARefreshFromAnOlderServerThatNamesNoLook() async throws {
        let (account, store) = await signedInModel()
        let parked = store.groups.first { !$0.isOpen }!
        StubServer.routes["PUT churches/\(parked.id.uuidString)/look"] = (404, #"{"reason":"Not found"}"#)
        StubServer.routes["GET churches"] = (200, try list(store.groups.map(\.church)))
        let saved = await account.setLook(GroupLook(icon: .mountain, color: .indigo), for: parked.id)
        XCTAssertTrue(saved, "a server without the route leaves the pick on this phone")
        store.reconcileGroups(
            store.groups.map(\.church).map {
                var c = $0
                if c.id == parked.id {
                    c.icon = nil
                    c.color = nil
                }
                return c
            })
        XCTAssertEqual(store.look(of: parked.id), GroupLook(icon: .mountain, color: .indigo))
    }

    func testAServerRefusalOrNoConnectionKeepsTheOldLookAndSaysWhy() async throws {
        let (account, store) = await signedInModel()
        let open = store.state.account!.church!.id
        let before = store.look(of: open)
        StubServer.routes["PUT churches/\(open.uuidString)/look"] = (400, #"{"reason":"That icon is not one of ours."}"#)
        let saved = await account.setLook(GroupLook(icon: .flame, color: .violet), for: open)
        XCTAssertFalse(saved)
        XCTAssertEqual(account.failure, "That icon is not one of ours.")
        XCTAssertEqual(store.look(of: open), before)
    }

    private func list(_ churches: [GroupDTO]) throws -> String { String(decoding: try JSONEncoder().encode(churches), as: UTF8.self) }

    /// The rule: a pick for a group is called saved only when the server took it, or when the server has no place for looks yet and the
    /// person is still in the group. Otherwise the group keeps its look and the sheet can say why: the server's words, or the group is gone
    /// from the phone. Every kind of answer to the pick, and to the list of groups where the pick's answer leaves open which of the two it is,
    /// for the open group and another one; also with a list that something newer overtakes, which says nothing and is asked for again.
    func testAPickIsCalledSavedOnlyWhenTheServerTookItOrHasNoPlaceForLooksYet() async throws {
        enum List: CaseIterable { case names, namesNot, fails, unreadable, endsTheSignIn }
        let pick = GroupLook(icon: .leaf, color: .teal)
        var cases: [(put: Int, list: List?, overtaken: Bool)] = [204, 400, 401, 403, 409, 426, 500].map { ($0, nil, false) }
        for answer in List.allCases { for overtaken in [false, true] { cases.append((404, answer, overtaken)) } }
        for (number, (put, answer, overtaken)) in cases.enumerated() {
            for isOpen in [true, false] {
                StubServer.reset()
                let (account, store) = await signedInModel(in: "\(number)-\(isOpen)")
                let group = try XCTUnwrap(store.groups.first { $0.isOpen == isOpen }).church
                let others = store.groups.map(\.church).filter { $0.id != group.id }
                let name =
                    "\(put), list \(answer.map { "\($0)" } ?? "not asked")\(overtaken ? " after an overtaken one" : ""), \(isOpen ? "open" : "parked") group"
                StubServer.routes["PUT churches/\(group.id.uuidString)/look"] = (put, #"{"reason":"The server said \#(put)."}"#)
                StubServer.routes["GET churches"] =
                    switch answer {
                    case .names: (200, try list([group] + others))
                    case .namesNot: (200, try list(others))
                    case .fails: (500, #"{"reason":"The list failed."}"#)
                    case .unreadable: (200, "{")
                    case .endsTheSignIn: (401, #"{"reason":"Sign in."}"#)
                    case nil: nil
                    }

                if overtaken { StubServer.hold("GET churches") }
                let saving = Task { await account.setLook(pick, for: group.id) }
                if overtaken {
                    await StubServer.waitUntilHeld("GET churches")
                    account.reads.changed(.groups)
                    StubServer.release("GET churches")
                }
                let saved = await saving.value

                XCTAssertEqual(saved, put == 204 || answer == .names, name)
                let now = store.groups.first { $0.id == group.id }?.church
                if saved {
                    XCTAssertEqual(store.look(of: group.id), pick, name)
                } else if answer == .namesNot {
                    XCTAssertNil(now, "\(name): the sheet says they are no longer in it")
                    XCTAssertEqual(store.groups.map(\.id), others.map(\.id), name)
                } else {
                    XCTAssertFalse(account.failure?.isEmpty ?? true, "\(name): the sheet says why")
                    XCTAssertNil(now?.icon, "\(name): the group keeps its look")
                    XCTAssertEqual(now == nil, put == 401 || answer == .endsTheSignIn, "\(name): only an ended sign-in hides the group")
                }
            }
        }
    }

    func testAnotherDevicesPickArrivesWithTheNextListAndReplacesThisPhonesOwn() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        let parked = store.groups.first { !$0.isOpen }!
        store.applyLook(GroupLook(icon: .leaf, color: .earth), to: parked.id)
        var fresh = parked.church
        fresh.icon = "star"
        fresh.color = "violet"
        store.reconcileGroups([store.state.account!.church!, fresh])
        XCTAssertEqual(store.look(of: parked.id), GroupLook(icon: .star, color: .violet))
    }

    func testTwoGroupsWithOneNameKeepTheirOwnLooksOnTheirLibrarySongs() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        let parked = store.groups.first { !$0.isOpen }!
        store.renameGroup(parked.id, to: store.churchName)
        store.applyLook(GroupLook(icon: .dove, color: .berry), to: parked.id)
        let owners = Set(store.librarySongs.compactMap(\.groupID))
        XCTAssertEqual(owners.count, 2, "each group's songs carry that group's id, not its name")
        XCTAssertNotEqual(store.look(of: parked.id), store.look(of: store.state.account!.church!.id))
    }

    // MARK: Readable in light and dark (spec: 4.5:1, checked from the colour values)

    private func luminance(_ c: PLColorValue, over base: PLColorValue? = nil) -> Double {
        func channel(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        var (r, g, b) = (Double(c.r), Double(c.g), Double(c.b))
        if let base, c.a < 1 {
            r = r * c.a + Double(base.r) * (1 - c.a)
            g = g * c.a + Double(base.g) * (1 - c.a)
            b = b * c.a + Double(base.b) * (1 - c.a)
        }
        return 0.2126 * channel(r / 255) + 0.7152 * channel(g / 255) + 0.0722 * channel(b / 255)
    }

    private func ratio(_ x: PLColorValue, _ y: PLColorValue, over base: PLColorValue) -> Double {
        let l1 = luminance(x, over: base)
        let l2 = luminance(y, over: base)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    func testEachColoursIconOnItsTileAndTagWordsOnTheirTintReachFourAndAHalfToOneInLightAndDark() throws {
        for (theme, tokens) in [("light", DesignTokens.light), ("dark", DesignTokens.dark)] {
            let card = try XCTUnwrap(tokens["surface-card"])
            for color in GroupColor.allCases {
                func token(_ part: String) throws -> PLColorValue { try XCTUnwrap(tokens["look-\(color.rawValue)-\(part)"], "\(color) \(part)") }
                let tile = ratio(try token("glyph"), try token("solid"), over: card)
                let tag = ratio(try token("text"), try token("soft"), over: card)
                XCTAssertGreaterThanOrEqual(tile, 4.5, "\(theme) \(color) icon on tile")
                XCTAssertGreaterThanOrEqual(tag, 4.5, "\(theme) \(color) tag words on tint")
            }
        }
    }

    func testEveryColourIsDistinctFromTheOthersInLightAndDark() {
        for tokens in [DesignTokens.light, DesignTokens.dark] {
            let tiles = GroupColor.allCases.map { tokens["look-\($0.rawValue)-solid"]! }
            for (i, x) in tiles.enumerated() { for y in tiles[(i + 1)...] { XCTAssertNotEqual(x, y) } }
        }
    }

    func testEveryIconIsAnAppleSymbolThisSystemHasOrTheDrawnCross() {
        XCTAssertEqual(GroupIcon.allCases.count, 24, "the eighteen of PLS-89 and the six for libraries (issue #1270)")
        XCTAssertEqual(GroupIcon.allCases.filter { $0.symbol == nil }, [.cross], "only the cross is drawn")
        for icon in GroupIcon.allCases { if let symbol = icon.symbol { XCTAssertNotNil(UIImage(systemName: symbol), "\(icon) \(symbol)") } }
    }
}
