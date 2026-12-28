import Domain
import Foundation

extension ImportRunHost {
    /// Starts the import of a pasted picture or PDF into `target`; false for pasted text, which opens the editor instead, or while a run is going.
    @discardableResult
    func start(pasted: PastedClipboard, target: AddTarget, existing: @escaping @MainActor (AddTarget) -> [Song]) -> Bool {
        switch pasted {
        case .text:
            return false
        case .picture(let data):
            let name = String(localized: "Pasted picture")
            return start(ImportProgress(total: 1, pictures: true), target: target, existing: existing) { _, progress in
                let candidate = SongImport.candidate(photo: data, name: name)
                progress(1, 1)
                return [candidate]
            }
        case .pdf(let url):
            // The read keeps its pages in memory, so the copy's folder goes once the read ends, or at once when no run starts.
            let folder = url.deletingLastPathComponent()
            let started = start(ImportProgress(pictures: SongImport.mayHoldPictures([url])), target: target, existing: existing) { stop, progress in
                defer { try? FileManager.default.removeItem(at: folder) }
                return SongImport.read([url], progress: progress, isStopped: { stop.isStopped })
            }
            if !started { try? FileManager.default.removeItem(at: folder) }
            return started
        }
    }
}
