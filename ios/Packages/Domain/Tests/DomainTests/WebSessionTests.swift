// the session the app asks its server and the music services with (`WebSessionTests`: it keeps no answer on the device)

import Foundation
import Testing

@testable import Domain

struct WebSessionTests {
    /// Intent (PRD 6.6 rule 9: Start over leaves none of the person's songs on the device): the session has nowhere to keep an answer, so one
    /// that arrives after Start over is not kept either.
    @Test func keepsNoAnswers() {
        #expect(URLSession.keepingNoAnswers.configuration.urlCache == nil)
    }
}
