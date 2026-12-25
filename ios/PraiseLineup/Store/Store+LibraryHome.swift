import Domain
import Foundation

extension Store {
    /// The libraries this person has, in the order Library lists them and a search ranks them: each group, then Mine, then the licensed
    /// catalog, then the Songbook. Mine and the Songbook are always there, so a person can add a first song or pick from the Songbook;
    /// the catalog only while the model lists songs of it, which keeps it away while its switch is off.
    var libraryEntries: [LibraryEntry] {
        let model = library
        let groupIDs = groups.map(\.church.id)
        var entries: [LibraryEntry] = []
        for chip in model.chips where chip != "All" && chip != "Mine" && chip != "Catalog" && chip != "Starter" {
            // With one group the chip is the group's word ("Church"); with several it is the group's id.
            let id = UUID(uuidString: chip) ?? contentState.account?.church?.id
            guard let id, groupIDs.contains(id) || contentState.account?.church?.id == id else { continue }
            let name = groups.first { $0.church.id == id }?.church.name ?? churchName
            entries.append(LibraryEntry(id: chip, kind: .group(id), name: name, count: model.count(in: chip)))
        }
        entries.append(LibraryEntry(id: "Mine", kind: .mine, name: libraryName, count: model.count(in: "Mine")))
        if model.chips.contains("Catalog") {
            entries.append(LibraryEntry(id: "Catalog", kind: .catalog, name: String(localized: "Catalog"), count: model.count(in: "Catalog")))
        }
        let songbook = String(localized: "Songbook")
        entries.append(LibraryEntry(id: "Starter", kind: .songbook, name: songbook, count: model.count(in: "Starter")))
        return entries
    }

    /// Where Library opens: straight on the group for a person in one group, on Mine for Just me, on the home otherwise.
    var libraryStart: LibraryPlace { libraryPlace(nil, in: libraryEntries) }

    /// Where Library is: where it was left while that library is still listed, else where it opens. Library's column reads it, so it
    /// agrees on a library that went away.
    func libraryPlace(_ remembered: LibraryPlace?, in entries: [LibraryEntry]) -> LibraryPlace {
        switch remembered {
        case .home?: return .home
        case .library(let id)? where entries.contains(where: { $0.id == id }): return .library(id)
        default:
            if hasSeveralGroups { return .home }
            return .library(entries.first { $0.groupID != nil }?.id ?? "Mine")
        }
    }

    /// Whether the person may add songs to this library: Mine always, a group only for its leaders.
    func canAdd(to entry: LibraryEntry) -> Bool {
        switch entry.kind {
        case .mine: true
        case .group(let id): groupsToAddTo.contains { $0.church.id == id }
        case .catalog, .songbook: false
        }
    }
}
