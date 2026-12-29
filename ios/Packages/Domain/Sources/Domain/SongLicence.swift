import Foundation

/// A song of the licensed catalog (library layer 3, PRD section 8): the owner licensed it from a song provider or publisher, such as
/// PraiseCharts, for every church that uses the app. The server offers it only to a church group (never a band), only while the
/// `licensed-catalog` switch is on for that group, and only while its licence runs. A date that holds it keeps playing it after either
/// ends, on every phone of the group, new ones too, and no list shows it then (PLS-731). Nobody in a group can change it, delete it or
/// copy it.
/// No licence deal exists yet, so the switch stays off and the catalog is empty until the owner adds songs (PLS-310).
public struct SongLicence: Codable, Hashable, Sendable {
    /// Who the owner licensed the song from, such as PraiseCharts.
    public var licensor: String
    /// When the licence ends; nil while it runs until the owner ends it.
    public var until: Date?
    /// Which saved version of the song this copy is. A key sent for the song names it, so the server can tell a key that counts from a name
    /// corrected since. nil on a copy an older app saved.
    public var version: Int?

    /// The feature switch the catalog follows (TECH-SPEC section 13): off until the owner turns it on, for their own church first.
    public static let switchKey = "licensed-catalog"

    /// Whether the licence still runs at `now`. A song whose licence ended leaves every list; a setlist that already holds it keeps it.
    public func isRunning(at now: Date) -> Bool { until.map { $0 > now } ?? true }

    /// The line under the chart, after the song's own credits, saying who licensed it and until when.
    public var creditLine: String {
        guard let until else { return String(localized: "Licensed from \(licensor) for churches using PraiseLineup") }
        let day = until.formatted(.dateTime.day().month(.wide).year())
        return String(localized: "Licensed from \(licensor) for churches using PraiseLineup until \(day)")
    }

    public init(licensor: String, until: Date? = nil, version: Int? = nil) {
        self.licensor = licensor
        self.until = until
        self.version = version
    }
}

extension Song {
    /// A song of the licensed catalog: the group plays it, and nobody in the group can change, delete or copy it.
    public var isCatalog: Bool { licence != nil }
}
