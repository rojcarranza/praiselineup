import XCTest

@testable import PraiseLineup

/// Intent: PLS-529 change A (Calendar link for the congregation). A good link stays shareable through a failed re-read, an unreachable section
/// can try again, a change in the open church resets the answer, a second change while one runs is refused, and a stale answer is dropped.
final class CongregationLinkTests: XCTestCase {
    private let church = UUID()
    private let other = UUID()
    private let url = URL(string: "https://pe.test/calendar/abc.ics")!
    private let renewed = URL(string: "https://pe.test/calendar/def.ics")!

    private func generation(_ effects: [CongregationLink.Effect]) -> Int {
        switch effects.first {
        case .read(_, let g)?, .change(_, _, let g)?: return g
        case nil:
            XCTFail("no effect")
            return -1
        }
    }

    /// A section that has read `url` for `church`.
    private func withLink() -> CongregationLink {
        var link = CongregationLink()
        let g = generation(link.handle(.opened(church)))
        _ = link.handle(.readAnswered(generation: g, url))
        return link
    }

    func testOpeningReadsAndTheAnswerShows() {
        var link = CongregationLink()
        XCTAssertEqual(link.state, .loading)
        let effects = link.handle(.opened(church))
        XCTAssertEqual(effects.count, 1)
        _ = link.handle(.readAnswered(generation: generation(effects), url))
        XCTAssertEqual(link.state, .link(url))
    }

    func testAFailedReReadKeepsAGoodLinkShareable() {
        var link = withLink()
        let g = generation(link.handle(.opened(church)))
        _ = link.handle(.readFailed(generation: g))
        XCTAssertEqual(link.state, .linkUnchecked(url))
        XCTAssertEqual(link.url, url)
    }

    func testAFirstReadThatFailsCanBeTriedAgain() {
        var link = CongregationLink()
        _ = link.handle(.readFailed(generation: generation(link.handle(.opened(church)))))
        XCTAssertEqual(link.state, .unreachable)
        let effects = link.handle(.retryTapped)
        XCTAssertEqual(link.state, .loading)
        _ = link.handle(.readAnswered(generation: generation(effects), nil))
        XCTAssertEqual(link.state, .absent)
    }

    func testAnotherChurchResetsTheAnswerAndDropsTheOldChurchsRead() {
        var link = withLink()
        let late = generation(link.handle(.opened(church)))
        _ = link.handle(.opened(other))
        XCTAssertEqual(link.state, .loading)
        XCTAssertNil(link.url)
        _ = link.handle(.readAnswered(generation: late, url))
        XCTAssertEqual(link.state, .loading, "the first church's answer is not this church's")
    }

    func testASecondChangeWhileOneRunsIsRefused() {
        var link = withLink()
        XCTAssertEqual(link.handle(.changeTapped(.renew)).count, 1)
        XCTAssertTrue(link.isChanging)
        XCTAssertEqual(link.url, url, "the rows keep what stood")
        XCTAssertTrue(link.handle(.changeTapped(.renew)).isEmpty)
        XCTAssertTrue(link.handle(.changeTapped(.turnOff)).isEmpty)
    }

    func testARenewedLinkReplacesTheOldOneAndTurnOffEndsIt() {
        var link = withLink()
        _ = link.handle(.changeAnswered(generation: generation(link.handle(.changeTapped(.renew))), renewed))
        XCTAssertEqual(link.state, .link(renewed))
        _ = link.handle(.changeAnswered(generation: generation(link.handle(.changeTapped(.turnOff))), nil))
        XCTAssertEqual(link.state, .absent)
        let on = link.handle(.changeTapped(.turnOn))
        XCTAssertEqual(on, [.change(.turnOn, church: church, generation: generation(on))])
    }

    func testAFailedChangeShowsItsOwnWordsAndReadsToCheckWhatTheServerHolds() {
        var link = withLink()
        let g = generation(link.handle(.changeTapped(.renew)))
        let effects = link.handle(.changeFailed(generation: g, words: "No connection"))
        XCTAssertEqual(link.failure, "No connection")
        XCTAssertEqual(link.state, .linkUnchecked(url), "a lost answer may have replaced the link")
        XCTAssertEqual(effects.count, 1)
        _ = link.handle(.readAnswered(generation: generation(effects), renewed))
        XCTAssertEqual(link.state, .link(renewed))
        XCTAssertEqual(link.failure, "No connection", "the words stay until the next request")
    }

    func testAReadThatAChangeOvertookIsDropped() {
        var link = withLink()
        let staleRead = generation(link.handle(.opened(church)))
        let g = generation(link.handle(.changeTapped(.renew)))
        _ = link.handle(.changeAnswered(generation: g, renewed))
        _ = link.handle(.readAnswered(generation: staleRead, url))
        XCTAssertEqual(link.state, .link(renewed))
    }

    func testAChangeNeedsTheRightStartingState() {
        var link = withLink()
        XCTAssertTrue(link.handle(.changeTapped(.turnOn)).isEmpty, "a link is already on")
        var fresh = CongregationLink()
        _ = fresh.handle(.opened(church))
        XCTAssertTrue(fresh.handle(.changeTapped(.renew)).isEmpty, "nothing is known yet")
    }
}
