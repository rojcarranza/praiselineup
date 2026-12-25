import Domain
import Foundation

extension Store {
    /// What Library, Add from library, Build a setlist, Combine and the song editor read (`SongsReadModel`): built again only after a write to
    /// the songs, the groups or the practice area (team tempos) or once a listed catalog song's licence ends, so typing a search or picking a
    /// tag reads it instead of building it. A write starts that build in the background (`buildLibraryAhead`); a read that comes first builds
    /// it here from the same function. A screen that reads it is redrawn by those writes only.
    var library: SongsReadModel {
        reading(.songs, .groups, .practice) { _ in
            untracked {
                if let cache = libraryCache, cache.revision == libraryRevision, cache.model.until.map({ $0 > PLClock.now }) ?? true {
                    return cache.model
                }
                let model = makeLibraryModel()
                libraryCache = (libraryRevision, model)
                return model
            }
        }
    }

    /// The answers a build needs from the store, and a copy of its state.
    func libraryInputs() -> SongsModelInputs {
        let several = hasSeveralGroups
        return SongsModelInputs(
            state: state, several: several, isJustMe: isJustMe, groupChip: words.libraryChip, groupIDs: several ? groups.map { $0.id.uuidString } : [],
            leader: isLeader)
    }

    /// The model for the songs as they are now, built here and now.
    func makeLibraryModel() -> SongsReadModel { SongsReadModel(SongsModelBuild.parts(libraryInputs()), after: libraryCache?.model) }
}
