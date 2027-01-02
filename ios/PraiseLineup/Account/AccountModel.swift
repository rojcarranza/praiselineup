import Domain
import Foundation
import Observation

/// What stays on this iPhone when a person signs out or deletes their account.
enum LeaveChoice { case keepSongs, erase }

/// Who is signed in and which church they belong to, kept in step with the server. Every change goes to the server first;
/// what comes back is saved in the church store (`AccountSnapshot`), so the app opens signed in and shows the church offline.
@Observable
@MainActor
final class AccountModel {
    let store: Store
    /// The practice log, which names no person itself, so it is told who signs in.
    private let practice: PracticeModel?
    private let storage: SessionStorage
    private let client: APIClient
    /// The same client sync uses: this server, this session.
    var api: APIClient { client }
    private let base: URL
    /// The profile pictures kept on this phone (PLS-569).
    let photos: ProfilePhotos

    /// A request is under way: buttons wait.
    private(set) var busy = false
    /// The last failure, in words; the screen that started the request shows it.
    var failure: String?
    /// Why the server still has the account this person asked to delete. The root view shows it, since a refused sign-in closes the page that
    /// asked; nil once they have read it.
    var deleteFailure: String?
    /// Why a sign-in was not linked to this account (Settings, Sign-ins), shown and cleared as `deleteFailure` is.
    var linkFailure: String?
    /// The request the server's end of the sign-in refused, whose page went with that sign-in. The root view shows it, as `deleteFailure`.
    var endedRequest: EndedRequest?
    /// One of the three waits to be read.
    var hasFailure: Bool { deleteFailure != nil || linkFailure != nil || endedRequest != nil }
    /// A group the server made that this phone has not loaded yet (the load failed). Creating again loads it instead of making a second one.
    private(set) var madeGroup: GroupDTO?
    /// The request that made `madeGroup`, by kind and trimmed name: only the same request again reuses it.
    private var madeRequest: MadeRequest?
    private struct MadeRequest: Equatable {
        var kind: GroupKind
        var name: String
    }
    /// Names the create request for the server, so it can tell a repeat from a second group (an older server ignores it). It lives as long as the
    /// request does: the same kind and name again sends the same one, a different request gets its own.
    private var madeClientID = UUID()
    /// The adds of a person without the app that the server has not answered yet, by group and name. Each sent again carries the key it had.
    @ObservationIgnored private var unansweredAdds: [PersonAdd: UUID] = [:]
    private struct PersonAdd: Hashable {
        let group: UUID
        let name: String
    }
    /// Which read each thing on this phone came from, so an older answer that comes late never replaces a newer one. Sync tells it what a round
    /// read of a group.
    @ObservationIgnored var reads = ReadOrder()

    /// The made group is loaded, or the person it was made for is gone: the next create is a new request.
    private func forgetMade() {
        madeGroup = nil
        madeRequest = nil
        madeClientID = UUID()
    }

    init(
        store: Store, practice: PracticeModel? = nil, storage: SessionStorage = KeychainSessionStorage(), baseURL: URL = ServerConfig.baseURL,
        session: URLSession = .shared, photosDirectory: URL? = ProfilePhotos.defaultDirectory
    ) {
        self.store = store
        self.practice = practice
        self.storage = storage
        self.base = baseURL
        self.client = APIClient(baseURL: baseURL, session: session, token: { [storage] in storage.token })
        self.photos = ProfilePhotos(store: store, client: client, directory: photosDirectory)
        // An app updated while someone was signed in, or after the server ended their sign-in, holds practice that names nobody yet.
        switch store.session {
        case .loadingGroups(let user), .noGroups(let user), .inGroup(let user, _), .ended(let user): practice?.handOver(to: user)
        case .signedOut: break
        }
    }

    var snapshot: AccountSnapshot? { store.account }
    /// Who is signed in and which group is open (`Session`).
    var session: Session { store.session }
    /// Signed in means the session says so and this phone holds the sign-in token: the one answer for first run, push, analytics and diagnostics.
    var isSignedIn: Bool { storage.token != nil && session.isSignedIn }
    var hasChurch: Bool { snapshot?.church != nil }
    /// Signed in, with the server's list of this person's groups not read yet (or the read failed): first run retries instead of asking what the person plays.
    var isLoadingGroups: Bool { if case .loadingGroups = session { isSignedIn } else { false } }

    /// "https://<server>/join/<code>" for the live invite, if this person is a leader with one.
    var inviteLink: URL? { snapshot?.inviteCode.map { ServerConfig.inviteLink($0, base: base) } }

    /// A request asked from a page or a sheet that closes as the sign-in ends, named by what it did not do.
    enum EndedRequest: CaseIterable {
        case saveName, removePhoto, leave, calendarLink, join, create, openGroup
    }

    // MARK: Calendar link

    /// Where the open church's calendar link stands (PLS-309): the address, none yet, or the server could not be reached.
    enum CalendarLinkAnswer: Equatable {
        case link(URL)
        case absent, unreachable
    }

    /// Reads the open church's calendar link; leaders and church admins may.
    func readCalendarLink() async -> CalendarLinkAnswer {
        guard let church = snapshot?.church else { return .absent }
        do {
            let dto: CalendarLinkDTO = try await client.value(.get, "churches/\(church.id.uuidString)/calendar-link")
            return ServerConfig.calendarLink(path: dto.path, base: base).map { .link($0) } ?? .absent
        } catch let error as APIError where error.isNotFound {
            return .absent
        } catch { return .unreachable }
    }

    /// A church admin makes the church's calendar link, or a new one: the old address stops answering at once.
    func makeCalendarLink() async -> CalendarLinkAnswer {
        guard let church = snapshot?.church else { return .absent }
        var answer = CalendarLinkAnswer.unreachable
        await performOnPage(.calendarLink) {
            let dto: CalendarLinkDTO = try await self.client.value(.post, "churches/\(church.id.uuidString)/calendar-link")
            answer = ServerConfig.calendarLink(path: dto.path, base: self.base).map { .link($0) } ?? .absent
        }
        return answer
    }

    /// A church admin turns the calendar link off for good. True when the server has no link now.
    func turnOffCalendarLink() async -> Bool {
        guard let church = snapshot?.church else { return false }
        return await performOnPage(.calendarLink) { try await self.client.run(.delete, "churches/\(church.id.uuidString)/calendar-link") }
    }

    // MARK: Sign in

    /// Sends Apple's identity token, with the nonce and authorization code the server checks and keeps for deleting the account, and keeps the session it returns.
    func signIn(identityToken: String, displayName: String?, nonce: String? = nil, authorizationCode: String? = nil, existingOnly: Bool = false) async {
        await perform {
            let body = AppleSignInBody(
                identityToken: identityToken, displayName: displayName, nonce: nonce, authorizationCode: authorizationCode,
                createAccount: existingOnly ? false : nil)
            let session: SessionDTO = try await self.signInRequest("auth/apple", body, existingOnly: existingOnly)
            try await self.start(session, with: .apple)
        }
    }

    /// Sends Google's ID token and the nonce it was made with (PLS-172). A Google sign-in is its own account, apart from an Apple one.
    func signIn(google credential: GoogleSignIn.Credential, existingOnly: Bool = false) async {
        await perform {
            let body = GoogleSignInBody(identityToken: credential.idToken, nonce: credential.nonce, createAccount: existingOnly ? false : nil)
            let session: SessionDTO = try await self.signInRequest("auth/google", body, existingOnly: existingOnly)
            try await self.start(session, with: .google)
        }
    }

    /// The test server's sign-in, for tests and local runs; the server refuses it in production. `provider` is the button the
    /// test tapped: the test server knows one kind of account, and this device records the button so Settings can be checked.
    func signInForTest(id: String, name: String?, provider: SignInProvider = .apple, existingOnly: Bool = false) async {
        await perform {
            let session: SessionDTO = try await self.signInRequest(
                "auth/test", TestSignInBody(appleUserID: id, displayName: name, createAccount: existingOnly ? false : nil), existingOnly: existingOnly)
            try await self.start(session, with: provider)
        }
    }

    /// "I already have an account" asks the server to make nothing: a sign-in it does not know answers 404, and the person is told so
    /// instead of being given an empty account. A server that does not know the request yet signs the person in as before.
    private func signInRequest(_ path: String, _ body: some Encodable & Sendable, existingOnly: Bool) async throws -> SessionDTO {
        do { return try await client.value(.post, path, body: body) } catch let error as APIError where existingOnly && error.isNotFound {
            throw APIError(
                status: 404, message: String(localized: "There is no PraiseLineup account for this sign-in. Try the other sign-in, or choose Get started."))
        }
    }

    // MARK: Link sign-ins (PLS-265)

    /// Adds Apple's sign-in to this account, so both sign-ins open it. The server never merges two accounts: one that already
    /// opens another account answers 409, and the person is told so in words.
    @discardableResult
    func link(apple credential: AppleSignIn.Credential) async -> Bool {
        await link(
            "apple",
            AppleSignInBody(
                identityToken: credential.identityToken, displayName: credential.displayName, nonce: credential.nonce,
                authorizationCode: credential.authorizationCode), as: .apple)
    }

    @discardableResult
    func link(google credential: GoogleSignIn.Credential) async -> Bool {
        await link("google", GoogleSignInBody(identityToken: credential.idToken, nonce: credential.nonce), as: .google)
    }

    /// The test server's stand-in sign-in of this kind, for tests and local runs.
    @discardableResult
    func linkForTest(id: String, provider: SignInProvider) async -> Bool {
        await link("test", TestLinkBody(provider: provider.rawValue, id: id), as: provider)
    }

    private func link(_ path: String, _ body: some Encodable & Sendable, as provider: SignInProvider) async -> Bool {
        linkFailure = nil
        let asking = storage.token
        let (done, refusal) = await performAndTell(as: asking) { client in
            do {
                let user: UserDTO = try await client.value(.post, "me/links/\(path)", body: body)
                if self.storage.token == asking, var s = self.snapshot {
                    s.user = user
                    self.store.setAccount(s)
                }
            } catch let error as APIError where error.status == 409 {
                throw APIError(
                    status: 409,
                    message: String(
                        localized:
                            "That \(provider.name) sign-in already opens another PraiseLineup account, so it cannot be added to this one. Sign out and sign in with it to use that account instead."
                    ))
            }
        }
        linkFailure = refusal
        return done
    }

    private func start(_ session: SessionDTO, with provider: SignInProvider) async throws {
        storage.token = session.token
        forgetMade()
        unansweredAdds = [:]
        practice?.handOver(to: session.user.id)
        store.startSession(AccountSnapshot(user: session.user, signedInWith: provider))
        // Before the first wait: an app closed during a wait must already know whose a pick made signed out is.
        store.libraryLooksSignedIn(session.user)
        await followStarterSongs(session.user)
        await sendLibraryLooks()
        try await readGroups()
    }

    /// Reads the server's list of this person's groups and opens the first. A failed read leaves the session at `loadingGroups`, which first run retries.
    private func readGroups() async throws {
        // A sign-in cannot go on without the list, so one that was overtaken is asked for again.
        guard let churches = try await listGroups() else { return try await readGroups() }
        store.reconcileGroups(churches)
        if let church = churches.first { try await load(church, opens: .overNone) }
        if store.holdsParkedGroups { await refreshGroups() }
    }

    /// Reads the groups again after a failed read at sign-in ("Try again" on first run). False when there is nothing to read or it failed again.
    @discardableResult
    func loadGroups() async -> Bool {
        guard isLoadingGroups else { return false }
        return await performOnPage(.openGroup) { try await self.readGroups() }
    }

    /// Opens the app signed in: asks the server who this is and refreshes the church. Offline, the saved copy stays.
    func restore() async {
        // A token the Keychain kept across a reinstall, with no person on this phone to belong to: it opens nothing and sends nothing.
        if storage.token != nil, case .signedOut = session { storage.token = nil }
        guard let token = storage.token, snapshot != nil else { return }
        // The person may sign out or open another group while a request waits; an answer then belongs to nobody and is dropped.
        func current() -> Bool { storage.token == token }
        do {
            let looksAsked = store.libraryLooks.clock
            let user: UserDTO = try await newest(.me, "me")
            guard current(), var now = snapshot else { return }
            now.user = user
            store.setAccount(now)
            // Before the next wait: the account may be deleted during it, and its looks must not come back.
            store.adoptLibraryLooks(from: user, asked: looksAsked)
            await followStarterSongs(user)
            await sendLibraryLooks()
            guard let churches = try await listGroups(), current() else { return }
            store.reconcileGroups(churches)
            // The group that is open now stays open: the one the person switched to since launch, or the next one when theirs was left elsewhere. A new
            // phone opens the first.
            let open = snapshot?.church?.id
            if let church = churches.first(where: { $0.id == open }) {
                try await load(church, opens: .never)
            } else if let church = churches.first {
                try await load(church, opens: .overNone)
            } else {
                store.setAccount(AccountSnapshot(user: snapshot?.user ?? user))
            }
        } catch let error as APIError where error.isUnauthorized {
            if current() { signOut() }
        } catch {}
    }

    /// The Starter songs switch follows the sign-in: take the server's value, or send a change made here that it has not heard.
    private func followStarterSongs(_ user: UserDTO) async {
        if store.starterSongsUnsent { await sendStarterSongs() } else { store.adoptStarterSongs(from: user) }
    }

    private var sendingStarterSongs = false
    /// Written only by `sendLibraryLooks`.
    var sendingLibraryLooks = false

    /// One send at a time: it keeps sending the switch's latest value until the server has the one the switch holds, so the last flip wins.
    private func sendStarterSongs() async {
        guard !sendingStarterSongs else { return }
        sendingStarterSongs = true
        defer { sendingStarterSongs = false }
        while isSignedIn, store.starterSongsUnsent {
            let on = store.showStarterSongs
            do {
                let _: UserDTO = try await client.value(.patch, "me", body: UpdateMeBody(showStarterSongs: on))
                reads.changed(.me)
                store.starterSongsSent(on)
            } catch is SignInChanged {
                // Whoever signed in meanwhile found this send running and started none: the loop asks again whose switch waits.
            } catch { return }
        }
    }

    /// Settings' Starter songs switch: applies at once on this device and, signed in, goes to the server so other devices follow.
    func setStarterSongs(_ on: Bool) async {
        store.setShowStarterSongs(on)
        if isSignedIn { await sendStarterSongs() }
    }

    /// How a sign-in ends, told to the push registration so this phone stops getting that person's notifications.
    enum SessionEnd: Equatable {
        /// The person signed out and the session is still alive: whoever hears this tells the server what it needs with that session, and then
        /// has the server end it.
        case signedOut(session: String)
        /// The server ended the session, or the account is deleted: nothing can be told.
        case gone
    }

    /// Runs as a sign-in ends; a sign-out waits for the task it returns. The push registration ends the session itself, because an unregister
    /// that did not get through needs it alive to go again.
    var onSessionEnd: ((SessionEnd) -> Task<Void, Never>)?

    /// Runs once the server's end of a sign-in hid the groups, in the same step: the screen has not changed yet, so a page that is about to go
    /// can still say what it holds unsaved.
    var onSignInEnds: (() -> Void)?

    /// The server ended the session (a 401): there is no live session to tell anything with.
    func signOut() {
        forgetToken(live: false)
        store.endSession()
        onSignInEnds?()
    }

    /// Called once at launch: the store still says somebody is signed in, but their sign-in is gone, so the app was stopped, or had no room to
    /// save, as the server ended it. It ends here, before a page shows their groups.
    func endLostSignIn() {
        guard session.isSignedIn, storage.isEmpty else { return }
        photos.eraseAll()
        store.endSession()
    }

    /// Tells push, runs `leave`, and drops the saved sign-in; returns the old session so the server can be told, and the push unregister to wait
    /// for. A person who leaves for good leaves the store first: with their sign-in gone and the store still theirs, the next launch would
    /// take it for one the server ended, and keep their groups for them.
    @discardableResult
    private func forgetToken(live: Bool, after leave: () -> Void = {}) -> (session: String?, pushEnded: Task<Void, Never>?) {
        let old = storage.token
        var pushEnded: Task<Void, Never>?
        if let old { pushEnded = onSessionEnd?(live ? .signedOut(session: old) : .gone) }
        leave()
        storage.token = nil
        forgetMade()
        unansweredAdds = [:]
        photos.eraseAll()
        return (old, pushEnded)
    }

    /// Sign out from a person's own tap: the device forgets the sign-in at once, and the server is told to end that session once this phone's
    /// push unregister is through; a session the server is never told of runs out on its own.
    /// Keeping songs, their own songs, setlist and settings stay and every group's rows leave; erasing, the iPhone goes back to a new install.
    func signOut(_ leaving: LeaveChoice) async {
        let (old, pushEnded) = forgetToken(live: true) {
            switch leaving {
            case .keepSongs: store.dropGroups()
            case .erase: store.wipe()
            }
        }
        if let pushEnded { await pushEnded.value } else if let old { await client.endSession(old) }
    }

    // MARK: Church

    /// Whether what the server answers about a group may open it. While the answer is on its way the person may open another group, or leave or
    /// lose this one, and a late answer then neither takes the other's place nor brings this one back.
    private enum Opening {
        /// The person asked to be in this group (a join, a group they made): it opens over any other.
        case overAny
        /// The first group of a sign-in or a new phone: it opens while no other has, and only if it is still one of theirs.
        case overNone
        /// A refresh of the open group.
        case never
    }

    /// Whether an answer about this group is still wanted: it is open, or may open now.
    private func wants(_ church: GroupDTO, _ opens: Opening) -> Bool {
        let open = snapshot?.church?.id
        if open == church.id { return true }
        switch opens {
        case .overAny: return true
        case .overNone: return open == nil && store.parkedGroup(church.id) != nil
        case .never: return false
        }
    }

    /// A church's members, team and, for a leader, the invite code of this person's team.
    private func load(_ church: GroupDTO, opens: Opening = .overAny) async throws {
        // A blocked group answers nothing but leave: its rows stay as the phone has them and the notice says why.
        if church.blocked {
            holdBlocked(church, opens: opens)
            return
        }
        do { try await read(church, opens: opens) } catch let error as APIError where error.isGroupBlocked {
            var blocked = church
            blocked.handle(.refused)
            holdBlocked(blocked, opens: opens)
        }
    }

    /// Opens a blocked group on what this phone already holds of it (its members and team, when it has them).
    private func holdBlocked(_ church: GroupDTO, opens: Opening) {
        guard let user = snapshot?.user else { return }
        if snapshot?.church?.id == church.id {
            store.openGroupRefused()
            return
        }
        guard wants(church, opens) else { return }
        let held = store.parkedGroup(church.id)
        store.setAccount(
            AccountSnapshot(
                user: user, church: church, teamID: held?.teamID, teamName: held?.teamName, members: held?.members ?? [], inviteCode: held?.inviteCode))
    }

    private func read(_ church: GroupDTO, opens: Opening) async throws {
        guard let me = snapshot?.user.id, let token = storage.token else { return }
        let id = church.id.uuidString
        let listSource = reads.source(of: .groups)
        let recordSource = reads.source(of: .record(church.id))
        let askedMembers = reads.ask()
        let members: [MemberDTO] = try await client.value(.get, "churches/\(id)/members")
        let askedTeams = reads.ask()
        let teams: [TeamDTO] = try await client.value(.get, "churches/\(id)/teams")
        let team = Self.team(of: me, in: teams)
        var code: String?
        let askedInvite = reads.ask()
        if church.role.isLeader, let team {
            let invites: [InviteDTO] = try await client.value(.get, "churches/\(id)/invites")
            switch InvitePick.of(invites, team: team.id, now: Date()) {
            case .use(let live):
                code = live.code
            case .make(let keeping):
                do {
                    let made: InviteDTO = try await client.value(.post, "churches/\(id)/invites", body: CreateInviteBody(teamID: team.id))
                    code = made.code
                } catch {
                    guard let keeping else { throw error }
                    code = keeping.code
                }
            }
        }
        // A sign-out while the requests waited: the answer is not written back over a signed-out phone.
        guard storage.token == token, wants(church, opens) else { return }
        guard let user = snapshot?.user else { return }
        let held = held(church.id)
        if madeGroup?.id == church.id { forgetMade() }
        // A newer list came without this group, or the person left it: it stays off the phone.
        if held == nil, reads.source(of: .groups) != listSource { return }
        var read = AccountSnapshot(user: user, church: church, teamID: team?.id, teamName: team?.name, members: members, inviteCode: code)
        // Another read can have brought any part of this meanwhile, and that part is the newer one.
        if !reads.keep(.members(church.id), asked: askedMembers), let held { read.members = held.members }
        if !reads.keep(.team(church.id), asked: askedTeams), let held { (read.teamID, read.teamName) = (held.teamID, held.teamName) }
        if !reads.keep(.invite(church.id), asked: askedInvite), let held { read.inviteCode = held.inviteCode }
        store.setAccount(read)
        if reads.source(of: .record(church.id)) != recordSource, let newer = held?.church { store.take(newer) }
        store.groupRead(church.id)
        photos.refresh()
    }

    /// What this phone holds of a group, open or not; nil when the group is not on it.
    private func held(_ id: UUID) -> AccountSnapshot? { store.inGroup(id) { $0.account } ?? nil }

    /// Reads one thing, and reads it again when something newer reached the phone while the answer was on its way.
    private func newest<T: Decodable>(_ topic: ReadOrder.Topic, _ path: String) async throws -> T { try await newest([topic], path) }
    private func newest<T: Decodable>(_ topics: [ReadOrder.Topic], _ path: String) async throws -> T {
        let asked = reads.ask()
        let answer: T = try await client.value(.get, path)
        return reads.keep(topics, asked: asked) ? answer : try await newest(topics, path)
    }

    private func readRecord(_ id: UUID) async throws -> GroupDTO {
        let record: GroupDTO = try await newest(.record(id), "churches/\(id.uuidString)")
        store.take(record)
        return record
    }

    private static func team(of person: UUID, in teams: [TeamDTO]) -> TeamDTO? {
        teams.first { !$0.archived && $0.memberIDs.contains(person) } ?? teams.first { !$0.archived }
    }

    /// This person's team in a group, asked for while the phone has none, as after a group is opened for the first time with no connection;
    /// nil when the group has no team.
    func team(of id: UUID) async throws -> UUID? {
        if let known = held(id)?.teamID { return known }
        let token = storage.token
        let teams: [TeamDTO] = try await newest(.team(id), "churches/\(id.uuidString)/teams")
        guard storage.token == token, let me = snapshot?.user.id, let team = Self.team(of: me, in: teams) else { return nil }
        store.inGroup(id) { store in
            store.mutate {
                $0.account?.teamID = team.id
                $0.account?.teamName = team.name
            }
        }
        return team.id
    }

    /// Just the member list, the cheap part of a refresh that sync does every time.
    func refreshMembers() async {
        guard let church = snapshot?.church else { return }
        // The answer goes to the group it was asked for, never to whichever group is open when it lands.
        if let members: [MemberDTO] = try? await newest(.members(church.id), "churches/\(church.id.uuidString)/members") {
            store.applyMembers(members, to: church.id)
            photos.refresh()
        }
    }

    /// The server's list of this person's groups; nil when they joined, made or left a group while it was on its way, or a later list came first.
    /// A joined group may not be in it and would leave the phone, and one they left or were taken out of may still be in it and would come back,
    /// so the list is dropped and the next round asks again (#1358, #1391, #1575).
    private func listGroups() async throws -> [GroupDTO]? {
        let asked = reads.ask()
        let churches: [GroupDTO] = try await client.value(.get, "churches")
        guard reads.keep(.groups, asked: asked) else { return nil }
        for church in churches where held(church.id) == nil { reads.keep(.joined(church.id), asked: asked) }
        // A group they changed, or that was read by itself, since this list left has the newer record on the phone (#1536).
        return churches.map { reads.keep(.record($0.id), asked: asked) ? $0 : held($0.id)?.church ?? $0 }
    }

    /// Just the server's list of groups, read again: a blocked group is listed as blocked, and one the owner unblocked as open.
    func refreshGroupList() async throws {
        guard snapshot != nil, let churches = try await listGroups() else { return }
        store.reconcileGroups(churches)
    }

    /// Whether the server still has this person in the group, by its list read now; a group it does not list leaves the phone.
    private func isStillIn(_ id: UUID) async throws -> Bool {
        guard let churches = try await listGroups() else { return try await isStillIn(id) }
        store.reconcileGroups(churches)
        return churches.contains { $0.id == id }
    }

    /// The server's list of this person's groups, which says their role in each and what each is called, and for the groups that are not open
    /// the cheap part of a refresh: each one's members, songs, events and dates, which Home, Groups, Library and Calendar show before it is
    /// opened.
    func refreshGroups() async {
        let signIn = storage.token
        guard snapshot != nil, (try? await refreshGroupList()) != nil else { return }
        // What only opening a group reads: the invite link, for someone made a leader since, and the team, for a group that opened just now in
        // place of one the person was taken out of.
        if let open = snapshot, let church = open.church, !church.blocked, open.teamID == nil || (church.role.isLeader && open.inviteCode == nil) {
            await refresh()
        }
        for group in store.groups where !group.isOpen && !group.church.blocked {
            // A group this phone has not opened yet has no members or songs here: read them so Groups and Library are right before it is opened.
            let path = "churches/\(group.id.uuidString)"
            if let members: [MemberDTO] = try? await newest(.members(group.id), "\(path)/members") { store.applyMembers(members, to: group.id) }
            if let changes: ChangesDTO = try? await newest(.songs(group.id), "\(path)/changes") {
                store.applyParkedChanges(changes, to: group.id)
            }
            if group.church.kind == .church, let events: [GroupEventDTO] = try? await newest(.events(group.id), "\(path)/events") {
                store.applyParkedEvents(events, to: group.id)
            }
            store.inGroup(group.id) { $0.askForDateList() }
            guard let sundays: [DateDTO] = try? await newest(ReadOrder.Topic.dateList(group.id), "\(path)/sundays") else { continue }
            // Once the sign-in that asked has left, the dates are not this person's to hold.
            guard storage.token == signIn else { return }
            store.applyParkedDates(sundays, to: group.id)
        }
    }

    /// Opens another of this person's groups: its saved rows show at once, then the server's.
    func open(group id: UUID) async {
        store.open(group: id)
        await refresh()
    }

    func refresh() async {
        guard let token = storage.token, let church = snapshot?.church else { return }
        do {
            try await load(try await readRecord(church.id), opens: .never)
        } catch let error as APIError where error.isUnauthorized { if storage.token == token { signOut() } } catch let error as APIError where error.isNotFound
        { await restore() } catch {}
    }

    private func confirmAge() async throws {
        guard let user = snapshot?.user, !user.ageConfirmed16 else { return }
        let updated: UserDTO = try await client.value(.patch, "me", body: UpdateMeBody(ageConfirmed16: true))
        reads.changed(.me)
        if var s = snapshot {
            s.user = updated
            store.setAccount(s)
        }
    }

    /// Whether Create may make a group. A group list that was not read yet may hold groups this person already has: it is read first, and
    /// any it holds open. Groups found that way, or by signing in just now, are theirs to use, so nothing new is made and Create answers
    /// false with no failure, which first run reads as "found your groups".
    private func mayCreate(freshSignIn: Bool) async -> Bool {
        let unread = isLoadingGroups
        if unread, !(await performOnPage(.create, { try await self.readGroups() })) { return false }
        return !((freshSignIn || unread) && hasChurch)
    }

    @discardableResult
    func createGroup(name: String, country: String, ccli: String, team: String, freshSignIn: Bool = false) async -> Bool {
        guard await mayCreate(freshSignIn: freshSignIn) else { return false }
        return await performOnPage(.create) {
            try await self.confirmAge()
            try await self.make(.church, name: name) { clientID in
                let body = CreateGroupBody(name: name, country: country, ccliLicenceNumber: ccli.isEmpty ? nil : ccli, firstTeamName: team, clientID: clientID)
                return try await self.client.value(.post, "churches", body: body)
            }
        }
    }

    /// Starts a band (PRD K, screen 24): a name and the part its starter plays. No country, no CCLI licence; the invite follows.
    @discardableResult
    func createBand(name: String, part: String, freshSignIn: Bool = false) async -> Bool {
        guard await mayCreate(freshSignIn: freshSignIn) else { return false }
        return await performOnPage(.create) {
            try await self.confirmAge()
            try await self.make(.band, name: name) { clientID in
                let body = CreateGroupBody(name: name, kind: .band, part: part.isEmpty ? nil : part, clientID: clientID)
                return try await self.client.value(.post, "churches", body: body)
            }
        }
    }

    /// Makes the group on the server once, then loads it. When an earlier try made it and the load failed, the group is loaded
    /// again and nothing is sent. The request carries a `clientID` kept for the same kind and name, so a server that knows it can
    /// answer a repeat with the group it made; an older server ignores it, and a second request there would make a second group. Only the
    /// same request (kind and name as sent) reuses it; a different one makes its own.
    private func make(_ kind: GroupKind, name: String, _ request: (UUID) async throws -> GroupDTO) async throws {
        let asked = MadeRequest(kind: kind, name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        if madeRequest != asked {
            madeGroup = nil
            madeClientID = UUID()
        }
        madeRequest = asked
        if madeGroup == nil {
            let made = try await request(madeClientID)
            madeGroup = made
            reads.changed(.groups)
        }
        if let made = madeGroup {
            store.enrollGuide(group: made.id)
            try await loadMade(made)
        }
    }

    /// Loads the made group and forgets it. When the load fails but another load (a restore) has already opened this group, the create is done.
    private func loadMade(_ made: GroupDTO) async throws {
        do { try await load(made) } catch  where snapshot?.church?.id == made.id {}
        forgetMade()
    }

    /// Loads the group the server made when the first load failed ("Try again" on first run).
    @discardableResult
    func loadMadeGroup() async -> Bool {
        guard madeGroup != nil else { return false }
        return await performOnPage(.openGroup) {
            guard let made = self.madeGroup else { return }
            try await self.loadMade(made)
        }
    }

    /// What looking up an invite code found.
    enum InviteCheck: Equatable {
        /// The church and team the code opens.
        case live(InvitePreviewDTO)
        /// The server answered, and the code opens nothing.
        case notLive
        /// The server could not be asked (offline, or it failed): the code may still be live.
        case unreachable
    }

    /// What an invite code opens, telling a code that is not live from a lookup that could not be made.
    func checkInvite(code: String) async -> InviteCheck {
        do {
            return .live(try await client.value(.get, "invites/\(Self.plain(code))"))
        } catch let error as APIError where error.status == 404 || error.status == 410 {
            return .notLive
        } catch {
            return .unreachable
        }
    }

    @discardableResult
    func join(code: String) async -> Bool {
        await performOnPage(.join) {
            try await self.confirmAge()
            let church: GroupDTO = try await self.client.value(.post, "invites/\(Self.plain(code))/accept")
            self.reads.changed(.groups, .record(church.id), .joined(church.id))
            // A group this person is already in keeps its card as it was; one they join now gets the Getting started card.
            if !self.store.groups.contains(where: { $0.id == church.id }) { self.store.enrollGuide(group: church.id) }
            self.store.rejoined(church.id)
            try await self.load(church)
        }
    }

    /// Saves this person's own name (PLS-569). The server keeps it for every group; the phone moves every saved place that held the old
    /// name to the new one, so the person keeps their parts, their posts and the teammates they blocked. Needs a connection.
    @discardableResult
    func rename(to name: String) async -> Bool {
        guard snapshot != nil else { return false }
        return await performOnPage(.saveName) {
            let updated: UserDTO = try await self.client.value(.patch, "me", body: UpdateMeBody(displayName: name))
            self.reads.changed(.me)
            self.store.renameMe(updated)
        }
    }

    /// Sends the picture this person framed (a JPEG from `ProfilePhotoCrop`). The server keeps one per account for every group; this
    /// phone keeps its copy at the version the server answers. Needs a connection.
    @discardableResult
    func setPhoto(_ jpeg: Data) async -> Bool {
        guard snapshot != nil else { return false }
        return await perform {
            let updated: UserDTO = try await self.client.value(.put, "me/photo", sending: jpeg, as: "image/jpeg")
            self.reads.changed(.me)
            self.store.renameMe(updated)
            if let version = updated.photoVersion { self.photos.keep(own: jpeg, version: version, of: updated.id) }
        }
    }

    /// Removes this person's picture; their avatar goes back to initials in every group. Needs a connection.
    @discardableResult
    func removePhoto() async -> Bool {
        guard let me = snapshot?.user.id else { return false }
        return await performOnPage(.removePhoto) {
            try await self.client.run(.delete, "me/photo")
            self.reads.changed(.me)
            if var user = self.snapshot?.user {
                user.photoVersion = nil
                self.store.renameMe(user)
            }
            self.photos.forget(me)
        }
    }

    // MARK: Asking for a name

    /// A page is asking for the person's name before joining or starting a group opens (PLS-569).
    private(set) var askingName = false
    @ObservationIgnored private var nameAnswer: CheckedContinuation<Bool, Never>?

    /// Before a join or a start: a signed-in person still named "Member" is asked once. False when they leave the question, which stops the join.
    /// A person whose sign-in found groups they already have is not asked: nothing is joined or made for them.
    func ensureName() async -> Bool {
        guard snapshot != nil, !hasChurch, store.needsName else { return true }
        return await withCheckedContinuation { answer in
            nameAnswer?.resume(returning: false)
            nameAnswer = answer
            askingName = true
        }
    }

    /// Shows the question with no join or start waiting for its answer, for the Mac smoke check.
    func showNameQuestion() { askingName = true }

    /// The sheet that asks closed: saved the name (true) or left it (false).
    func answerName(_ saved: Bool) {
        askingName = false
        nameAnswer?.resume(returning: saved)
        nameAnswer = nil
    }

    /// Hands the church to another member: they become church admin, this person a leader.
    @discardableResult
    func handOver(to member: MemberDTO) async -> Bool {
        guard let church = snapshot?.church else { return false }
        return await perform {
            try await self.client.run(.post, "churches/\(church.id.uuidString)/transfer", body: TransferBody(toUserID: member.userID))
            // Their new role goes to this church's own rows: by now another group may be open, or this one gone.
            try await self.load(try await self.readRecord(church.id), opens: .never)
        }
    }

    /// Renames the open group (PLS-47). Only its church admin may; the server trims the name and answers the renamed group,
    /// and every other phone in the group reads the new name at its next refresh.
    @discardableResult
    func renameGroup(to name: String) async -> Bool {
        guard let church = snapshot?.church else { return false }
        return await perform {
            let renamed: GroupDTO = try await self.client.value(.patch, "churches/\(church.id.uuidString)", body: GroupNameBody(name: name))
            self.reads.changed(.record(church.id))
            self.store.renameGroup(church.id, to: renamed.name)
        }
    }

    /// Saves this person's icon and colour for a group (PLS-89). The server keeps the pick on this person's own membership, so their other devices follow
    /// and other members keep their own. A server without the route yet leaves the pick on this phone; any other failure leaves the old look and says why.
    /// False with no failure when the person is out of the group: it has left the phone, and the sheet says so.
    @discardableResult
    func setLook(_ look: GroupLook, for id: UUID) async -> Bool {
        failure = nil
        do {
            // Not signed in (a test or screenshot run): there is no membership on a server to keep it, so it stays on this phone.
            if isSignedIn {
                do {
                    try await client.run(.put, "churches/\(id.uuidString)/look", body: GroupLookBody(icon: look.icon.rawValue, color: look.color.key))
                } catch let error as APIError where error.isNotFound {
                    // An older server answers this to everybody, and every server to a person who is out of the group.
                    guard try await isStillIn(id) else { return false }
                }
            }
        } catch let error as APIError {
            if error.isUnauthorized, snapshot != nil { signOut() }
            failure = error.message
            return false
        } catch is SignInChanged {
            return false
        } catch {
            failure = error.localizedDescription
            return false
        }
        reads.changed(.record(id))
        store.applyLook(look, to: id)
        return true
    }

    /// Takes a person out of the open group (PLS-47): the church admin may remove anyone else. They leave the member list here at once;
    /// their own phone drops the group at its next refresh, as when they leave it themselves.
    @discardableResult
    func remove(_ member: MemberDTO) async -> Bool {
        guard let church = snapshot?.church else { return false }
        return await perform {
            try await self.client.run(.delete, "churches/\(church.id.uuidString)/members/\(member.userID.uuidString)")
            self.reads.changed(.members(church.id))
            self.store.removeMember(member.userID, from: church.id)
        }
    }

    // MARK: People without the app (PLS-85)
    // The server's answer goes to the group it was asked for, never to whichever group is open when it lands.

    /// Adds someone who serves without the app. They show in the assign chips at once; nobody is told, since they have no app.
    /// An add whose answer was lost goes again from the sheet with the same key, so the server answers the person it made, whatever another
    /// leader called them or whoever they were linked to since. The list is read first all the same: another phone may have added the same
    /// name, and an older server knows no key.
    @discardableResult
    func addPerson(named name: String) async -> Bool {
        guard let church = snapshot?.church else { return false }
        let add = PersonAdd(group: church.id, name: name.lowercased())
        let key = unansweredAdds[add] ?? UUID()
        unansweredAdds[add] = key
        return await perform {
            let path = "churches/\(church.id.uuidString)/people"
            let listed: [PersonDTO] = try await self.client.value(.get, path)
            let there = listed.first { $0.userID == nil && $0.deletedAt == nil && $0.displayName.localizedCaseInsensitiveCompare(name) == .orderedSame }
            let body = PersonBody(displayName: name, clientID: key)
            let dto: PersonDTO = if let there { there } else { try await self.client.value(.post, path, body: body) }
            self.unansweredAdds[add] = nil
            self.reads.changed(.people(church.id))
            self.store.inGroup(church.id) { $0.applyPerson(dto) }
        }
    }

    @discardableResult
    func rename(_ person: PersonDTO, to name: String) async -> Bool {
        guard let church = snapshot?.church else { return false }
        return await perform {
            let dto: PersonDTO = try await self.client.value(
                .patch, "churches/\(church.id.uuidString)/people/\(person.id.uuidString)", body: PersonBody(displayName: name))
            self.reads.changed(.people(church.id))
            self.store.inGroup(church.id) { $0.applyPerson(dto, renamedFrom: person.displayName) }
        }
    }

    /// Removes the person from the dates still to start; past dates, and one that has started, keep the name.
    @discardableResult
    func remove(_ person: PersonDTO) async -> Bool {
        guard let church = snapshot?.church else { return false }
        return await perform {
            try await self.client.run(.delete, "churches/\(church.id.uuidString)/people/\(person.id.uuidString)")
            self.reads.changed(.people(church.id))
            self.store.inGroup(church.id) { $0.removePerson(person) }
        }
    }

    /// Links the person to a member who has joined: every date the person had moves to the member.
    @discardableResult
    func link(_ person: PersonDTO, to member: MemberDTO) async -> Bool {
        guard let church = snapshot?.church else { return false }
        return await perform {
            let dto: PersonDTO = try await self.client.value(
                .put, "churches/\(church.id.uuidString)/people/\(person.id.uuidString)/link", body: LinkPersonBody(userID: member.userID))
            self.reads.changed(.people(church.id))
            self.store.inGroup(church.id) { $0.linked(dto, toMember: member.userID, was: person.displayName) }
        }
    }

    /// Leaves a group (the open one unless `id` names another). The only admin of a group with other people must hand it over first (the server says so); the last person may leave and the server then deletes the group.
    /// The group's songs, dates and feed leave this phone; this person's own songs stay. Taken out of it and back in before the answer came, they
    /// are in it now, so that late answer takes nothing off.
    @discardableResult
    func leaveChurch(_ id: UUID? = nil) async -> Bool {
        guard let id = id ?? snapshot?.church?.id else { return false }
        return await performOnPage(.leave) {
            let asked = self.reads.ask()
            try await self.client.run(.post, "churches/\(id.uuidString)/leave")
            self.reads.changed(.groups)
            if self.reads.keep(.joined(id), asked: asked) { self.store.removeGroup(id) }
        }
    }

    /// Delete my account: the server removes the person and revokes their Apple sign-in, then this device forgets everything,
    /// or, keeping songs, only the account and every group's rows (the person's own songs stay).
    @discardableResult
    func deleteAccount(_ leaving: LeaveChoice = .erase) async -> Bool {
        // Asked with one fixed sign-in: another request's 401 may end it while this waits, and the phone still has to be cleared.
        let asking = storage.token
        deleteFailure = nil
        let (done, refusal) = await performAndTell(as: asking) { try await $0.run(.delete, "me") }
        deleteFailure = refusal
        // Someone who signed in meanwhile keeps their phone as it is.
        guard done, storage.token == nil || storage.token == asking else { return done }
        forgetToken(live: false) {
            switch leaving {
            case .keepSongs:
                store.dropGroups()
                store.forgetLibraryLooks()
            case .erase: store.wipe()
            }
        }
        return true
    }

    // MARK: Plumbing

    private static func plain(_ code: String) -> String { code.uppercased().filter { $0.isLetter || $0.isNumber } }

    /// `perform` for a request the person is told about even when their sign-in ends while it waits, as by a sync round: `work` gets a client
    /// that asks with the one sign-in `asking`. Answers why it failed, unless somebody else has signed in since, whose failure it is not.
    private func performAndTell(as asking: String?, _ work: @escaping (APIClient) async throws -> Void) async -> (done: Bool, refusal: String?) {
        var fixed = client
        fixed.token = { asking }
        let asker = fixed
        var refusal: String?
        let done = await perform {
            do { try await work(asker) } catch let error as APIError {
                refusal = error.isUnauthorized ? String(localized: "Your sign-in has ended. Sign in again.") : error.message
                // Not the phone's sign-in any more, so its refusal signs nobody out.
                if self.storage.token != asking { throw SignInChanged() }
                throw error
            }
        }
        guard !done, storage.token == nil || storage.token == asking else { return (done, nil) }
        return (false, refusal ?? failure)
    }

    /// `perform` for a request whose page cannot say why it failed once the server ended the sign-in, by this refusal or by a sync round
    /// while it waited: the root view says so instead. Somebody who signed out or in meanwhile is told nothing.
    @discardableResult
    private func performOnPage(_ request: EndedRequest, _ work: @escaping () async throws -> Void) async -> Bool {
        endedRequest = nil
        let done = await perform(work)
        if !done, case .ended = session { endedRequest = request }
        return done
    }

    @discardableResult
    private func perform(_ work: @escaping () async throws -> Void) async -> Bool {
        busy = true
        failure = nil
        defer { busy = false }
        do {
            try await work()
            return true
        } catch let error as APIError {
            if error.isUnauthorized, snapshot != nil { signOut() }
            failure = error.message
            return false
        } catch is SignInChanged {
            // Whoever asked has left: there is nobody to tell.
            return false
        } catch {
            failure = error.localizedDescription
            return false
        }
    }
}
