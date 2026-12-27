import XCTest
import os

@testable import PraiseLineup

/// One phone changing hands while a register is slow: its pushes follow the person signed in on it, and stop when nobody is.
/// The rules are PushesFollowPerson (issue #1351) and R10 (issue #1352) of `proofs/tla/PushRegistration.tla`.
@MainActor
final class PushHandOverTests: XCTestCase {
    /// The server's one row for this phone, as the backend keeps it: a register gives the row to the person who asks, and an unregister takes
    /// it away only when it is theirs. The first register waits until `release`.
    private final class DeviceServer: URLProtocol, @unchecked Sendable {
        private struct State {
            var owner: String?
            var holding = true
            var waiting: DeviceServer?
            var log: [String] = []
        }
        private static let state = OSAllocatedUnfairLock(uncheckedState: State())
        static var owner: String? { state.withLockUnchecked { $0.owner } }
        static var log: [String] { state.withLockUnchecked { $0.log } }
        static var isWaiting: Bool { state.withLockUnchecked { $0.waiting != nil } }
        static func reset() { state.withLockUnchecked { $0 = State() } }
        static func release() {
            state.withLockUnchecked { s -> DeviceServer? in
                defer { s.waiting = nil }
                return s.waiting
            }?.answer()
        }
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let waits = Self.state.withLockUnchecked { s -> Bool in
                guard s.holding, request.httpMethod == "PUT" else { return false }
                s.holding = false
                s.waiting = self
                return true
            }
            if !waits { answer() }
        }
        private func answer() {
            let person = request.value(forHTTPHeaderField: "Authorization")?.replacingOccurrences(of: "Bearer ", with: "")
            Self.state.withLockUnchecked { s in
                s.log.append("\(request.httpMethod ?? "") as \(person ?? "nobody")")
                guard request.url!.path.hasPrefix("/devices/") else { return }
                if request.httpMethod == "PUT" { s.owner = person } else if s.owner == person { s.owner = nil }
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 204, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    /// Who is signed in on the phone: the push client reads it as each request goes out.
    private final class Who { var token: String? }

    /// Anna's register is on its way: the phone, who is signed in, and the register's own task.
    private func registering() async throws -> (PushModel, Who, Task<Void, Never>) {
        DeviceServer.reset()
        let suite = try XCTUnwrap(UserDefaults(suiteName: "pl-push-hand-over-\(UUID().uuidString)"))
        let push = PushModel(settings: NotificationSettings(defaults: suite))
        let who = Who()
        push.client = {
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [DeviceServer.self]
            let token = who.token
            return APIClient(baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config), token: { token })
        }
        await push.handle(.token(String(repeating: "ab", count: 32)))
        who.token = "anna"
        let first = Task { await push.handle(.signedIn) }
        while !DeviceServer.isWaiting { try await Task.sleep(for: .milliseconds(5)) }
        return (push, who, first)
    }

    /// A sign-out waits for a register on its way, so it runs beside the test; this returns once the phone has taken it in.
    private func signOut(_ push: PushModel, _ who: Who) async throws -> Task<Void, Never> {
        let old = who.token
        who.token = nil
        let task = Task { await push.handle(.signedOut(session: old)) }
        while push.device.signedIn { try await Task.sleep(for: .milliseconds(5)) }
        return task
    }

    func testASecondPersonWhoSignsInDuringTheFirstRegisterGetsTheirOwnPushes() async throws {
        let (push, who, first) = try await registering()
        let out = try await signOut(push, who)
        who.token = "ben"
        await push.handle(.signedIn)
        DeviceServer.release()
        await first.value
        await out.value
        XCTAssertEqual(push.device.phase, .sent, "the phone holds that it is registered")
        XCTAssertEqual(DeviceServer.owner, "ben", "requests: \(DeviceServer.log)")
    }

    func testTwoQuickSignOutsStopBothPersonsPushes() async throws {
        let (push, who, first) = try await registering()
        let annaOut = try await signOut(push, who)
        who.token = "ben"
        await push.handle(.signedIn)
        let benOut = try await signOut(push, who)
        DeviceServer.release()
        await first.value
        await annaOut.value
        await benOut.value
        XCTAssertNil(DeviceServer.owner, "nobody is signed in, so nobody's pushes come here; requests: \(DeviceServer.log)")
    }
}
