import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent, the rule for a song's settings (`NewerSettingsStayTests`) on a church's events, whose every edit sent the whole event: changing one
/// thing about an event on a phone that has not read what another leader changed leaves that as it is.
@MainActor
final class NewerEventWordsStayTests: SyncTestCase {
    private let carols = "AAAAAAAA-1111-4000-8000-000000000001"
    private var post: String { "POST churches/\(church)/events" }
    private var patch: String { "PATCH churches/\(church)/events/\(carols)" }

    /// An event as its form shows it.
    private struct Form: Equatable {
        var title = "Carols", startsAt = Form.at("19:00"), endsAt: Date? = Form.at("20:30"), place = "Main hall", note = "Bring a friend"

        static func at(_ time: String) -> Date { ISO8601DateFormatter().date(from: "2036-12-24T\(time):00Z")! }
        init() {}
        init?(_ e: GroupEvent?) {
            guard let e else { return nil }
            (title, startsAt, endsAt, place, note) = (e.title, e.startsAt, e.endsAt, e.place, e.note)
        }
    }

    private enum Word: CaseIterable { case title, start, end, place, note }

    /// One field of the form: another value, or emptied where the form allows it.
    private func change(_ word: Word, emptied: Bool, _ form: inout Form) {
        switch word {
        case .title: form.title = "Carols by candlelight"
        case .start: form.startsAt = Form.at("18:30")
        case .end: form.endsAt = emptied ? nil : Form.at("21:00")
        case .place: form.place = emptied ? "" : "City park"
        case .note: form.note = emptied ? "" : "Bring a candle"
        }
    }

    /// Opens the event on a phone, changes these fields of its form and saves.
    private func edit(_ words: [Word], emptied: Bool, on store: Store) throws {
        let event = try XCTUnwrap(store.churchEvents.first)
        var form = try XCTUnwrap(Form(event))
        for word in words { change(word, emptied: emptied, &form) }
        XCTAssertTrue(
            store.updateGroupEvent(event.id, title: form.title, startsAt: form.startsAt, endsAt: form.endsAt, place: form.place, note: form.note))
    }

    /// The server of a church with this one event, or with none yet.
    private func serveEvents(with form: Form?) -> StoredEvent {
        stubChurch(role: "leader")
        let server = StoredEvent()
        if let form {
            let body = GroupEventBody(title: form.title, startsAt: form.startsAt, endsAt: form.endsAt, place: form.place, note: form.note, clientID: "held")
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            server.create(try! encoder.encode(body), id: carols)
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (
                200,
                #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[],"events":[\#(server.json)]}"#
            )
        }
        SyncStub.routes[post] = { [carols] body in
            if server.fields == nil { server.create(body, id: carols) }
            return (200, server.json)
        }
        SyncStub.routes[patch] = { body in
            server.change(body)
            return (200, server.json)
        }
        return server
    }

    /// Another leader changes everything about the event but one thing, which is changed on a phone that has not read any of it.
    func testOneThingChangedOnAStalePhoneLeavesWhatAnotherLeaderChanged() async throws {
        for emptied in [false, true] {
            for own in Word.allCases {
                let order = "\(own)\(emptied ? ", emptied" : "")"
                _ = serveEvents(with: Form())
                let (phone, a, phoneEngine) = await device(at: dir.appendingPathComponent("\(order)-phone", isDirectory: true))
                let (ipad, b, ipadEngine) = await device(at: dir.appendingPathComponent("\(order)-ipad", isDirectory: true))
                await phoneEngine.syncNow()
                await ipadEngine.syncNow()

                // The form holds the start and the end as one time, so whoever changes one of them has said the other too.
                let times: Set<Word> = [.start, .end]
                let theirs = Word.allCases.filter { $0 != own && !(times.contains(own) && times.contains($0)) }
                try edit(theirs, emptied: emptied, on: phone)
                await phoneEngine.syncNow()
                try edit([own], emptied: emptied, on: ipad)
                await ipadEngine.syncNow()
                await phoneEngine.syncNow()

                var wanted = Form()
                for word in theirs + [own] { change(word, emptied: emptied, &wanted) }
                XCTAssertEqual(Form(ipad.churchEvents.first), wanted, "\(order): the phone that had not read it")
                XCTAssertEqual(Form(phone.churchEvents.first), wanted, "\(order): the other leader's phone")
                withExtendedLifetime((a, b)) {}
            }
        }
    }

    /// The same for an event added here: the church got it, its answer was lost, and another leader changed it before this phone's next edit went.
    func testAnEditAfterALostFirstSaveLeavesWhatAnotherLeaderChanged() async throws {
        let server = serveEvents(with: nil)
        let (phone, account, engine) = await device(at: dir)
        await engine.syncNow()
        SyncStub.lostAnswers = [post]
        let form = Form()
        XCTAssertNotNil(phone.addGroupEvent(title: form.title, startsAt: form.startsAt, endsAt: form.endsAt, place: form.place, note: form.note))
        await engine.syncNow()
        server.fields?["place"] = "City park"
        try edit([.title], emptied: false, on: phone)
        await engine.syncNow()

        XCTAssertEqual(server.title, "Carols by candlelight")
        XCTAssertEqual(server.fields?["place"] as? String, "City park")
        XCTAssertEqual(phone.churchEvents.map(\.place), ["City park"])
        withExtendedLifetime(account) {}
    }

    /// The event on two phones that have read it.
    private func twoPhones() async -> (server: StoredEvent, phone: (Store, SyncEngine), ipad: (Store, SyncEngine), accounts: [AccountModel]) {
        let server = serveEvents(with: Form())
        let (phone, a, phoneEngine) = await device(at: dir.appendingPathComponent("phone", isDirectory: true))
        let (ipad, b, ipadEngine) = await device(at: dir.appendingPathComponent("ipad", isDirectory: true))
        await phoneEngine.syncNow()
        await ipadEngine.syncNow()
        return (server, (phone, phoneEngine), (ipad, ipadEngine), [a, b])
    }

    private func place(_ place: String, on store: Store) {
        let event = store.churchEvents[0]
        XCTAssertTrue(
            store.updateGroupEvent(event.id, title: event.title, startsAt: event.startsAt, endsAt: event.endsAt, place: place, note: event.note))
    }

    func testAPlaceChangedAgainWhileItsSaveIsOnItsWayGoesNext() async throws {
        let (server, phone, _, accounts) = await twoPhones()
        let save = try XCTUnwrap(SyncStub.routes[patch])
        nonisolated(unsafe) var first = true
        SyncStub.routes[patch] = { body in
            if first { self.place("City park", on: phone.0) }
            first = false
            return save(body)
        }
        place("Chapel", on: phone.0)
        await phone.1.syncNow()
        await phone.1.syncNow()
        XCTAssertEqual(server.fields?["place"] as? String, "City park")
        XCTAssertEqual(phone.0.churchEvents.map(\.place), ["City park"])
        withExtendedLifetime(accounts) {}
    }

    /// A place the server refused goes no more with a later change of the title, over the place another leader gave the event since.
    func testARefusedPlaceDoesNotGoAgainOverANewerOne() async throws {
        let (server, phone, ipad, accounts) = await twoPhones()
        let (save, changes) = (try XCTUnwrap(SyncStub.routes[patch]), try XCTUnwrap(SyncStub.routes["GET churches/\(church)/changes"]))
        // The round that is refused does not get to read the server either, as when the connection drops after the refusal.
        SyncStub.routes[patch] = { _ in (400, #"{"reason":"A place must be at most 120 characters"}"#) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (500, #"{"reason":"Try later"}"#) }
        place("Chapel", on: phone.0)
        await phone.1.syncNow()
        SyncStub.routes[patch] = save
        SyncStub.routes["GET churches/\(church)/changes"] = changes

        place("City park", on: ipad.0)
        await ipad.1.syncNow()
        try edit([.title], emptied: false, on: phone.0)
        await phone.1.syncNow()
        XCTAssertEqual(server.title, "Carols by candlelight")
        XCTAssertEqual(server.fields?["place"] as? String, "City park")
        withExtendedLifetime(accounts) {}
    }

    /// A place whose answer was lost goes again, and the server, which has it, answers with the one another leader gave the event since. It has then
    /// been heard: a later change of the title takes no place along, over one more change of theirs.
    func testAPlaceSentAgainAfterALostAnswerGoesNoMoreWithTheNextEdit() async throws {
        let (server, phone, _, accounts) = await twoPhones()
        let save = try XCTUnwrap(SyncStub.routes[patch])
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (500, #"{"reason":"Try later"}"#) }
        SyncStub.lostAnswers = [patch]
        place("Chapel", on: phone.0)
        await phone.1.syncNow()
        XCTAssertEqual(server.fields?["place"] as? String, "Chapel", "the server has it, and the answer was lost")
        server.fields?["place"] = "City park"
        SyncStub.routes[patch] = { _ in (200, server.json) }
        await phone.1.syncNow()
        XCTAssertEqual(phone.0.churchEvents.map(\.place), ["City park"])

        SyncStub.routes[patch] = save
        server.fields?["place"] = "Town square"
        try edit([.title], emptied: false, on: phone.0)
        await phone.1.syncNow()
        XCTAssertEqual(server.title, "Carols by candlelight")
        XCTAssertEqual(server.fields?["place"] as? String, "Town square")
        withExtendedLifetime(accounts) {}
    }

    /// A version from before `unsentEventWords` left a changed event waiting without saying which of its words changed: it still goes whole.
    func testAnEditStillWaitingWhenTheAppIsUpdatedGoes() async throws {
        let (server, phone, _, accounts) = await twoPhones()
        SyncStub.offline = true
        try edit([.title, .place], emptied: false, on: phone.0)
        SyncStub.offline = false
        let file = dir.appendingPathComponent("phone/church.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var sync = try XCTUnwrap(json["sync"] as? [String: Any])
        XCTAssertNotNil(sync.removeValue(forKey: "unsentEventWords"))
        json["sync"] = sync
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        let (updated, account, engine) = await device(at: dir.appendingPathComponent("phone", isDirectory: true))
        await engine.syncNow()
        XCTAssertEqual(server.title, "Carols by candlelight")
        XCTAssertEqual(server.fields?["place"] as? String, "City park")
        XCTAssertEqual(updated.churchEvents.map(\.title), ["Carols by candlelight"])
        withExtendedLifetime((accounts, account)) {}
    }
}
