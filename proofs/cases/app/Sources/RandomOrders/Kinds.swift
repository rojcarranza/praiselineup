import Foundation

@testable import PraiseLineup

/// Each kind of change the app queues, and whether the random orders play it. A new kind does not build until it is named here, and one named
/// as played fails the run when no order queued it.
enum Played {
    case played(PlayedKind)
    /// The task that adds it to the orders.
    case left(String, to: String)
    /// Only an outbox an older app saved holds it, and it is dropped unsent.
    case never

    var name: String {
        switch self {
        case .played(let kind): kind.rawValue
        case .left(let name, _): name
        case .never: "never"
        }
    }
}

/// The kinds the orders must queue, each at least once.
enum PlayedKind: String, CaseIterable {
    case song, removeSong, sunday, lineup, roles, publish, tempo, key, removeService, ready, post, removePost, event, removeEvent
}

func kindOf(_ op: OutboxOp) -> Played {
    switch op {
    case .song: .played(.song)
    case .removeSong: .played(.removeSong)
    case .sunday: .played(.sunday)
    case .lineup: .played(.lineup)
    case .roles: .played(.roles)
    case .publish: .played(.publish)
    case .tempo: .played(.tempo)
    case .key: .played(.key)
    case .removeService: .played(.removeService)
    case .ready: .played(.ready)
    case .post: .played(.post)
    case .removePost: .played(.removePost)
    case .event: .played(.event)
    case .removeEvent: .played(.removeEvent)
    case .prefs: .left("prefs", to: "PL-485")
    case .ink: .left("ink", to: "PL-485")
    case .lineNote: .left("lineNote", to: "PL-485")
    case .parts: .left("parts", to: "PL-486")
    case .report: .left("report", to: "PL-486")
    case .block: .left("block", to: "PL-486")
    case .resolveReport: .left("resolveReport", to: "PL-486")
    case .cantMake: .left("cantMake", to: "PL-486")
    case .liveEnd: .left("liveEnd", to: "PL-486")
    case .praying, .keep: .never
    }
}
