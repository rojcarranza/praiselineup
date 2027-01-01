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
    case song, removeSong, prefs, ink, lineNote, sunday, lineup, roles, publish, tempo, key, removeService, ready, post, removePost, event, removeEvent
    case parts, report, block, resolveReport, cantMake, liveEnd
    // One queue entry carries every setting a person changed on a song, and what is not of a group waits outside the queues. So these count
    // once the server took one.
    case ownKey, capo, textSize, progress, starterPrefs, starterSongs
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
    case .prefs: .played(.prefs)
    case .ink: .played(.ink)
    case .lineNote: .played(.lineNote)
    case .parts: .played(.parts)
    case .report: .played(.report)
    case .block: .played(.block)
    case .resolveReport: .played(.resolveReport)
    case .cantMake: .played(.cantMake)
    case .liveEnd: .played(.liveEnd)
    case .praying, .keep: .never
    }
}
