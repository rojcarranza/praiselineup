// `ReviewListRequestTests` (a tapped report push waits for Members and the review list before it scrolls, and ends on another segment)

import Testing

@testable import PraiseLineup

/// Intent (PLS-492 page-requests): a tapped report push scrolls Members to the review list even when the reports arrive after the push.
struct ReviewListRequestTests {
    @Test func theScrollWaitsForTheListInsteadOfBeingSpentOnTheFirstTry() {
        let request = ReviewListRequest.idle.after(.asked)
        #expect(request.after(.shown(segment: .members, listShown: false)) == .waiting, "no reports yet: nothing to scroll to")
        #expect(request.after(.shown(segment: .members, listShown: true)) == .idle, "the reports arrived: scroll now")
        #expect(ReviewListRequest.idle.after(.shown(segment: .members, listShown: true)) == .idle, "once: nothing asked, no scroll")
    }

    @Test func theRequestEndsWhenThePersonMovesToAnotherSegment() {
        let request = ReviewListRequest.idle.after(.asked)
        #expect(request.after(.shown(segment: .feed, listShown: true)) == .waiting)
        #expect(request.after(.segmentChanged(.members)) == .waiting)
        #expect(request.after(.segmentChanged(.feed)) == .idle, "a later visit to Members is not the push's")
    }
}
