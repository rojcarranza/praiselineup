// app versions (`AppVersionTests`: compared number by number with a missing part as 0, and a text that is no version reads as none)

import Testing

@testable import Domain

/// Intent (issue #1272): an app older than a switch's minimum reads the switch as off, so the app must order versions as the server does.
struct AppVersionTests {
    @Test(arguments: [("0.6.0", "0.7"), ("0.9.9", "0.10"), ("1.4", "1.4.1"), ("1.4.9", "1.5.0"), ("9.9.9", "10"), ("0", "0.0.1")])
    func anOlderVersionComesFirst(older: String, newer: String) throws {
        let (a, b) = (try #require(AppVersion(older)), try #require(AppVersion(newer)))
        #expect(a < b)
        #expect(!(b < a))
    }

    @Test(arguments: [("1.4", "1.4.0"), ("1", "1.0.0"), ("0.6.0", "0.6"), ("1.04", "1.4")])
    func aMissingPartCountsAsZero(one: String, other: String) throws {
        #expect(try #require(AppVersion(one)) == #require(AppVersion(other)))
    }

    @Test(arguments: ["", "soon", "1.", ".4", "1..4", "1.4b2", "-1.4", "1.4 (11)"])
    func aTextThatIsNoVersionReadsAsNone(text: String) {
        #expect(AppVersion(text) == nil)
    }
}
