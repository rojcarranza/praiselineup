// the looks of Mine, the catalog and the Songbook: every order of picks, answers, relaunches and sign-ins, and the colours a look is kept as

import Foundation
import Testing

@testable import Domain

/// Intent (issue #1270, the approved plan): every library has its own icon and colour, kept with the account; a pick shows at once, is kept
/// while there is no connection and is sent later. Two rules, for every order of events: a pick made here is never replaced by an older account
/// answer, and the server ends with the last pick; a pick made signed out goes to the account only where it has no look of its own.
struct LibraryLooksTests {
    private static let me = UUID(uuidString: "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A")!
    private static let other = UUID(uuidString: "9A0D1C52-1111-4222-8333-444455556666")!
    private static let dove = GroupLook(icon: .dove, color: .sky)
    private static let folder = GroupLook(icon: .folder, color: .custom(CustomLookColor(hex: "#c0ffee")!))

    /// One phone, the server it talks to, and what is on the way between them. `wanted` is the look the person should see, worked out here from
    /// what they did.
    private struct World: Hashable {
        struct Reading: Hashable {
            var asked: Int
            /// nil until the server has read the request.
            var answer: [LibraryLookKeys]?
        }

        var looks = LibraryLooks()
        var signedIn = true
        var wanted: GroupLook?
        /// The look in view was picked signed out, so the account's own replaces it at the sign-in.
        var pickedSignedOut = false
        var server: LibraryLookKeys?
        var sending: LibraryLooks.Send?
        var serverTook = false
        var readings: [Reading] = []
        var picks = 0
        var asks = 0
        var ends = 0

        var answer: [LibraryLookKeys] { server.map { [$0] } ?? [] }

        mutating func serverTakes(_ send: LibraryLooks.Send) {
            server = send.icon.flatMap { icon in send.color.map { LibraryLookKeys(library: "mine", icon: icon, color: $0) } }
        }
    }

    /// Every step that can come next, each with its name.
    private static func steps(from world: World) -> [(String, World)] {
        var all: [(String, World)] = []
        func step(_ name: String, _ change: (inout World) -> Void) {
            var next = world
            change(&next)
            all.append((name, next))
        }
        if world.picks < 3 {
            for (name, look) in [("dove", dove), ("folder", folder), ("original", nil)] as [(String, GroupLook?)] {
                step("pick \(name)") {
                    $0.looks.pick(look, for: .mine, by: $0.signedIn ? me : nil)
                    $0.wanted = look
                    $0.pickedSignedOut = !$0.signedIn
                    $0.picks += 1
                }
            }
        }
        if world.signedIn {
            if world.sending == nil, let send = world.looks.next(for: me) {
                step("send") {
                    $0.sending = send
                    $0.serverTook = false
                }
            }
            if let send = world.sending {
                if !world.serverTook {
                    step("server takes the pick") {
                        $0.serverTakes(send)
                        $0.serverTook = true
                    }
                } else {
                    step("the phone hears the pick was taken") {
                        $0.looks.sent(send)
                        $0.sending = nil
                    }
                }
                step("the send is lost") { $0.sending = nil }
            }
            if world.asks < 2 {
                step("ask for the account") {
                    $0.readings.append(World.Reading(asked: $0.looks.clock))
                    $0.asks += 1
                }
            }
            for (i, reading) in world.readings.enumerated() {
                if let answer = reading.answer {
                    step("account answer \(i) arrives") {
                        $0.looks.adopt(answer, asked: reading.asked, for: me)
                        $0.readings.remove(at: i)
                    }
                } else {
                    step("server reads the account for \(i)") { $0.readings[i].answer = $0.answer }
                }
            }
        }
        step("relaunch") {
            $0.looks = try! JSONDecoder().decode(LibraryLooks.self, from: JSONEncoder().encode($0.looks))
            $0.sending = nil
            $0.readings = []
        }
        if world.signedIn, world.ends < 1 {
            // The server ends the session: an answer to a request of the old sign-in is dropped (`SignInChanged`).
            step("the session ends") {
                $0.signedIn = false
                $0.sending = nil
                $0.readings = []
                $0.ends += 1
            }
        } else if !world.signedIn {
            step("sign in") {
                $0.looks.signedIn(me, $0.answer)
                $0.signedIn = true
                if $0.pickedSignedOut {
                    if let own = $0.server { $0.wanted = GroupLook(iconKey: own.icon, colorKey: own.color) }
                    $0.pickedSignedOut = false
                }
            }
        }
        return all
    }

    /// Runs every order of up to three picks, two readings of the account and one ended session, with sends lost and relaunches anywhere, on the
    /// app's own `LibraryLooks`.
    @Test func inEveryOrderOfEventsTheLastPickShowsAndTheServerEndsWithIt() {
        var seen: Set<World> = [World()]
        var queue = [World()]
        var before: [World: (World, String)] = [:]
        func story(_ world: World) -> String {
            var steps: [String] = []
            var at = world
            while let (from, step) = before[at] {
                steps.append(step)
                at = from
            }
            return steps.reversed().joined(separator: ", ")
        }
        var i = 0
        while i < queue.count {
            let world = queue[i]
            i += 1
            guard world.looks.look(of: .mine) == world.wanted else {
                Issue.record(
                    "the phone shows \(String(describing: world.looks.look(of: .mine))) and not \(String(describing: world.wanted)) after: \(story(world))")
                return
            }
            if world.signedIn, world.sending == nil {
                var drained = world
                while let send = drained.looks.next(for: Self.me) {
                    drained.serverTakes(send)
                    drained.looks.sent(send)
                }
                let kept = drained.server.flatMap { GroupLook(iconKey: $0.icon, colorKey: $0.color) }
                guard kept == world.wanted else {
                    Issue.record("the server keeps \(String(describing: kept)) and not \(String(describing: world.wanted)) after: \(story(world))")
                    return
                }
            }
            for (name, next) in Self.steps(from: world) where seen.insert(next).inserted {
                before[next] = (world, name)
                queue.append(next)
            }
        }
        #expect(queue.count > 10_000, "the search covers the orders it names, and does not stop at the first few")
    }

    @Test func anotherPersonsLooksLeaveAtTheNextSignInAndTheirUnsentPickIsNotSent() {
        var looks = LibraryLooks()
        looks.pick(Self.dove, for: .mine, by: Self.other)
        looks.signedIn(Self.me, [LibraryLookKeys(library: "songbook", icon: "folder", color: "#c0ffee")])
        #expect(looks.look(of: .mine) == nil)
        #expect(looks.look(of: .songbook) == Self.folder)
        #expect(looks.next(for: Self.me) == nil)
    }

    @Test func aServerThatKeepsNoLooksYetChangesNothingAndThePickWaits() {
        var looks = LibraryLooks()
        looks.pick(Self.dove, for: .mine, by: nil)
        looks.signedIn(Self.me, nil)
        looks.adopt(nil, asked: looks.clock, for: Self.me)
        #expect(looks.look(of: .mine) == Self.dove)
        #expect(looks.next(for: Self.me)?.library == .mine)
    }

    @Test func aLookFromANewerVersionShowsTheOriginal() {
        var looks = LibraryLooks()
        looks.adopt(
            [LibraryLookKeys(library: "mine", icon: "hologram", color: "sky"), LibraryLookKeys(library: "attic", icon: "dove", color: "sky")], asked: 0,
            for: Self.me)
        #expect(looks.look(of: .mine) == nil)
    }

    @Test(arguments: ["green", "gray", "#000000", "#0a0b0c", "#c0ffee", "#ffffff"]) func aColourKeyTheServerKeepsReadsBackAsItself(key: String) {
        #expect(LookColor(key: key)?.key == key)
    }

    @Test(arguments: ["", "Green", "ultraviolet", "#fff", "#C0FFEE", "#12345g", "c0ffee", "#c0ffee0"]) func anotherKeyIsNoColour(key: String) {
        #expect(LookColor(key: key) == nil)
    }
}
