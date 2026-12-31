import Domain
import Foundation
import UniformTypeIdentifiers

/// What a person pasted, read from the system Paste button's item providers: text opens the song editor with the text read; a picture or a PDF
/// starts an import. The system button hands over exactly what was copied and shows no Allow Paste prompt.
enum PastedClipboard: Equatable {
    case text(String)
    case picture(Data)
    /// A copy of the PDF in the temporary folder, which the import reads in place.
    case pdf(URL)

    /// The types the Paste button offers to take, most specific first.
    static let types: [UTType] = [.pdf, .image, .plainText]

    enum Kind: Equatable { case text, picture, pdf }

    /// A PDF first, then a picture, then text: a picture copied from a page can come with the page's address as text, and the picture is what was copied.
    static func kind(of types: [UTType]) -> Kind? {
        if types.contains(where: { $0.conforms(to: .pdf) }) { return .pdf }
        if types.contains(where: { $0.conforms(to: .image) }) { return .picture }
        if types.contains(where: { $0.conforms(to: .plainText) }) { return .text }
        return nil
    }

    /// The item providers a Paste button hands over, to carry into the task that reads them. NSItemProvider is documented as safe to
    /// use from any thread, but is not declared `Sendable`.
    struct Providers: @unchecked Sendable {
        let list: [NSItemProvider]
        init(_ list: [NSItemProvider]) { self.list = list }
    }

    /// The first thing the providers hold that a song can come from; nil for an empty clipboard or one with nothing readable.
    static func read(_ providers: Providers, copyingInto folder: URL = FileManager.default.temporaryDirectory) async -> PastedClipboard? {
        for provider in providers.list {
            let held = provider.registeredTypeIdentifiers.compactMap { UTType($0) }
            switch kind(of: held) {
            case .pdf:
                if let url = await copyOfPDF(provider, into: folder) { return .pdf(url) }
            case .picture:
                if let data = await data(of: provider, as: .image) { return .picture(data) }
            case .text:
                if let text = await text(of: provider), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .text(text) }
            case nil:
                continue
            }
        }
        return nil
    }

    private static func text(of provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: NSString.self) { object, _ in continuation.resume(returning: object as? String) }
        }
    }

    private static func data(of provider: NSItemProvider, as type: UTType) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in continuation.resume(returning: data) }
        }
    }

    private static let copyPrefix = "pl-pasted-"

    /// Deletes the copies of imports that never ended, since the app was stopped or erased under them. An import deletes its own.
    static func removeLeftCopies(in folder: URL) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where name.hasPrefix(copyPrefix) {
            PLLog.attempt("Deleting a pasted PDF's copy", in: PLLog.share) { try FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
        }
    }

    /// The provider's file is removed when its handler returns, so the import reads a copy.
    private static func copyOfPDF(_ provider: NSItemProvider, into parent: URL) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.pdf.identifier) { url, _ in
                guard let url else { return continuation.resume(returning: nil) }
                let folder = parent.appendingPathComponent("\(copyPrefix)\(UUID().uuidString)", isDirectory: true)
                let copy = folder.appendingPathComponent(String(localized: "Pasted PDF") + ".pdf")
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: url, to: copy)
                    continuation.resume(returning: copy)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
