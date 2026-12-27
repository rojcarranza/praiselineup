// Also described together with `ListenFixesTests`: see the comment at the top of `ListenFixesTests.swift`.

import CryptoKit
import XCTest

@testable import PraiseLineup

/// PLS-64 piece two: Connect Spotify with a device-only PKCE sign-in, search the song's recording, remember the pick, change nothing on the server.
@MainActor
final class SpotifyAccountTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func json(_ object: Any) -> Data { try! JSONSerialization.data(withJSONObject: object) }
    private func body(_ r: URLRequest) -> [String: String] {
        Dictionary(
            uniqueKeysWithValues: String(decoding: r.httpBody ?? Data(), as: UTF8.self).split(separator: "&").map { p in
                let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
                return (kv[0], kv[1].removingPercentEncoding ?? kv[1])
            })
    }

    // Intent: PKCE needs no client secret: the challenge is base64url(SHA-256(verifier)) with no padding. The RFC 7636 appendix B pair proves it.
    func testChallengeMatchesTheRFCExample() {
        XCTAssertEqual(SpotifyPKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        let v = SpotifyPKCE.makeVerifier()
        XCTAssertTrue((43...128).contains(v.count))
        XCTAssertNotEqual(v, SpotifyPKCE.makeVerifier())
    }

    // Intent: the sign-in asks for play control and the Premium check only, with PKCE and this app's own redirect.
    func testAuthorizeURL() {
        let items = URLComponents(url: SpotifyRequests.authorizeURL(clientID: "cid", challenge: "ch", state: "st"), resolvingAgainstBaseURL: false)!.queryItems!
        let q = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(q["code_challenge_method"], "S256")
        XCTAssertEqual(q["scope"], "app-remote-control user-read-private")
        XCTAssertEqual(q["redirect_uri"], "praiselineup-spotify://callback")
        XCTAssertNil(q["client_secret"])
    }

    // Intent (#1477, the privacy policy says the app keeps no cookies): Spotify's token address answers with cookies, so none of these
    // requests lets the shared session save or send one.
    func testSpotifyRequestsHandleNoCookies() {
        XCTAssertFalse(SpotifyRequests.exchange(code: "c", verifier: "v", clientID: "cid").httpShouldHandleCookies)
        XCTAssertFalse(SpotifyRequests.refresh(token: "r", clientID: "cid").httpShouldHandleCookies)
        XCTAssertFalse(SpotifyRequests.me(token: "a").httpShouldHandleCookies)
    }

    // Intent: a Premium account signs in; the tokens are kept on the device and the six-month sign-in date is counted from now.
    func testConnectStoresTokensAndNamesTheAccount() async {
        let storage = MemorySpotifyStorage()
        var sent: [URLRequest] = []
        let account = SpotifyAccount(
            clientID: "cid", storage: storage,
            transport: { r in
                sent.append(r)
                if r.url!.host == "accounts.spotify.com" { return (self.json(["access_token": "A1", "refresh_token": "R1", "expires_in": 3600]), 200) }
                return (self.json(["id": "u1", "display_name": "Roj", "product": "premium"]), 200)
            }, now: { self.t0 })
        await account.connect { url in
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
            return URL(string: "praiselineup-spotify://callback?code=THECODE&state=\(state)")!
        }
        XCTAssertTrue(account.isConnected)
        XCTAssertEqual(storage.tokens?.displayName, "Roj")
        XCTAssertEqual(storage.tokens?.expiresAt, t0.addingTimeInterval(3600))
        XCTAssertEqual(account.tokens?.signInAgainBy, Calendar.current.date(byAdding: .month, value: 6, to: t0))
        let exchange = body(sent[0])
        XCTAssertEqual(exchange["grant_type"], "authorization_code")
        XCTAssertEqual(exchange["code"], "THECODE")
        XCTAssertNil(exchange["client_secret"])
    }

    // Intent: an account Spotify refuses (not on the app's list of five) gets a plain refusal and nothing is kept.
    func testAccountNotOnTheListIsRefused() async {
        let storage = MemorySpotifyStorage()
        let account = SpotifyAccount(
            clientID: "cid", storage: storage,
            transport: { r in
                r.url!.host == "accounts.spotify.com" ? (self.json(["access_token": "A", "refresh_token": "R", "expires_in": 3600]), 200) : (Data(), 403)
            }, now: { self.t0 })
        await account.connect { url in
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
            return URL(string: "praiselineup-spotify://callback?code=c&state=\(state)")!
        }
        XCTAssertFalse(account.isConnected)
        XCTAssertNil(storage.tokens)
        XCTAssertEqual(account.problem, .notOnList)
    }

    // Intent: a sign-in returned with the wrong state is not trusted.
    func testWrongStateIsRejected() async {
        let account = SpotifyAccount(
            clientID: "cid", storage: MemorySpotifyStorage(),
            transport: { _ in
                XCTFail("no request")
                return (Data(), 500)
            })
        await account.connect { _ in URL(string: "praiselineup-spotify://callback?code=c&state=forged")! }
        XCTAssertFalse(account.isConnected)
    }

    // Intent: the one-hour access token is refreshed with the refresh token, keeping it when Spotify sends no new one; an expired six months signs out.
    func testRefreshAndExpiry() async throws {
        var clock = t0
        var answers: [(Data, Int)] = [(json(["access_token": "A2", "expires_in": 3600]), 200), (Data(), 400), (json(["error": "invalid_grant"]), 400)]
        var sent: [URLRequest] = []
        let storage = MemorySpotifyStorage(
            tokens: SpotifyTokens(accessToken: "A1", refreshToken: "R1", expiresAt: t0.addingTimeInterval(3600), signedInAt: t0, displayName: "Roj"))
        let account = SpotifyAccount(
            clientID: "cid", storage: storage,
            transport: { r in
                sent.append(r)
                return answers.removeFirst()
            }, now: { clock })
        var token = try await account.validAccessToken()
        XCTAssertEqual(token, "A1")
        XCTAssertTrue(sent.isEmpty)
        clock = t0.addingTimeInterval(3601)
        token = try await account.validAccessToken()
        XCTAssertEqual(token, "A2")
        XCTAssertEqual(body(sent[0])["grant_type"], "refresh_token")
        XCTAssertEqual(body(sent[0])["refresh_token"], "R1")
        XCTAssertEqual(storage.tokens?.refreshToken, "R1")
        // A 400 that does not say the refresh token is bad (a hiccup) keeps the person signed in.
        clock = t0.addingTimeInterval(7300)
        do {
            _ = try await account.validAccessToken()
            XCTFail("expected a failure")
        } catch { XCTAssertNotEqual(error as? SpotifyFailure, .signedOut) }
        XCTAssertTrue(account.isConnected)
        do {
            _ = try await account.validAccessToken()
            XCTFail("expected sign-out")
        } catch { XCTAssertEqual(error as? SpotifyFailure, .signedOut) }
        XCTAssertFalse(account.isConnected)
        XCTAssertNil(storage.tokens)
    }

    // Intent: a sign-in that comes back without a refresh token would end after an hour, so it is not kept.
    func testSignInWithoutARefreshTokenIsNotKept() async {
        let storage = MemorySpotifyStorage()
        let account = SpotifyAccount(
            clientID: "cid", storage: storage,
            transport: { r in
                r.url!.host == "accounts.spotify.com"
                    ? (self.json(["access_token": "A", "expires_in": 3600]), 200) : (self.json(["id": "u", "product": "premium"]), 200)
            })
        await account.connect { url in
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
            return URL(string: "praiselineup-spotify://callback?code=c&state=\(state)")!
        }
        XCTAssertFalse(account.isConnected)
        XCTAssertNil(storage.tokens)
    }

    // Intent: nothing about Spotify reaches the server: connecting and disconnecting leave the sync outbox empty.
    func testConnectingLeavesTheOutboxEmpty() async {
        let store = Store(reset: true)
        let account = SpotifyAccount(
            clientID: "cid", storage: MemorySpotifyStorage(),
            transport: { r in
                r.url!.host == "accounts.spotify.com"
                    ? (self.json(["access_token": "A", "refresh_token": "R", "expires_in": 3600]), 200) : (self.json(["id": "u", "product": "premium"]), 200)
            })
        await account.connect { url in
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
            return URL(string: "praiselineup-spotify://callback?code=c&state=\(state)")!
        }
        XCTAssertTrue(account.isConnected)
        account.disconnect()
        XCTAssertTrue(store.outbox.isEmpty)
    }

    // Intent: the title search asks Spotify for tracks, capped at ten, and the answer reads as the performer beside each title.
    func testSearchRequestAndMapping() {
        let r = SpotifySearch.request(title: " Who You Say I Am ", token: "T")
        let q = Dictionary(uniqueKeysWithValues: URLComponents(url: r.url!, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(q["q"], "Who You Say I Am")
        XCTAssertEqual(q["type"], "track")
        XCTAssertEqual(q["limit"], "10")
        XCTAssertEqual(r.value(forHTTPHeaderField: "Authorization"), "Bearer T")
        let items = (0..<12).map { i in
            ["uri": "spotify:track:id\(i)", "name": "Who You Say I Am", "artists": [["name": "Hillsong Worship"], ["name": "Ben Fielding"]]] as [String: Any]
        }
        let tracks = SpotifySearch.tracks(from: json(["tracks": ["items": items + [["uri": "spotify:episode:x", "name": "no"]]]]))
        XCTAssertEqual(tracks.count, 10)
        XCTAssertEqual(tracks[0], SpotifyTrack(uri: "spotify:track:id0", title: "Who You Say I Am", artist: "Hillsong Worship, Ben Fielding"))
        XCTAssertEqual(tracks[0].link?.absoluteString, "https://open.spotify.com/track/id0")
        XCTAssertTrue(SpotifySearch.tracks(from: Data("nonsense".utf8)).isEmpty)
        // Its length rides along, so chord timing can tell one performer's versions of a song apart.
        let long = SpotifySearch.tracks(
            from: json(["tracks": ["items": [["uri": "spotify:track:a", "name": "T", "artists": [["name": "A"]], "duration_ms": 271_500]]]]))
        XCTAssertEqual(long.first?.duration, 271.5)
    }

    // Intent: the pick is remembered per song on this device and plays in the app; a pasted track link plays too; other links only open Spotify.
    func testRememberedPick() {
        let defaults = UserDefaults(suiteName: "spotify-pick-\(UUID().uuidString)")!
        let store = RememberedRecordings(defaults: defaults)
        XCTAssertNil(store.playableURI(for: "song1"))
        let pick = SpotifyTrack(uri: "spotify:track:abc123", title: "Who You Say I Am", artist: "Hillsong Worship")
        store.setTrack(pick, for: "song1")
        XCTAssertEqual(store.track(for: "song1"), pick)
        XCTAssertEqual(store.playableURI(for: "song1"), "spotify:track:abc123")
        XCTAssertNil(store.track(for: "song2"))
        store.setTrack(nil, for: "song1")
        store.set(URL(string: "https://open.spotify.com/track/zzz9"), for: "song1")
        XCTAssertEqual(store.playableURI(for: "song1"), "spotify:track:zzz9")
        store.set(URL(string: "https://open.spotify.com/playlist/p1"), for: "song1")
        XCTAssertNil(store.playableURI(for: "song1"))
    }

    // Intent: the strip's position bar moves between Spotify's pushes while playing, and holds while paused.
    func testPositionAdvancesOnlyWhilePlaying() {
        var state = SpotifyPlayerState(uri: "u", title: "t", artist: "a", position: 10, duration: 100, isPaused: false, readAt: t0)
        XCTAssertEqual(state.position(at: t0.addingTimeInterval(5)), 15)
        XCTAssertEqual(state.position(at: t0.addingTimeInterval(500)), 100)
        state.isPaused = true
        XCTAssertEqual(state.position(at: t0.addingTimeInterval(5)), 10)
    }
}
