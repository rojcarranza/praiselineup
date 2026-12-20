import Foundation
import UniformTypeIdentifiers

/// Turns what the share sheet handed over into a `SharedPage`: Safari's reading of the open page (its preprocessing script ran in the page),
/// a link (Chrome's way, so the page is loaded in a hidden web view and read by the same script), or plain text.
enum SharePageLoader {
    @MainActor
    static func page(from items: [NSExtensionItem]) async -> Result<SharedPage, ShareImport.Problem> {
        let providers = items.flatMap { $0.attachments ?? [] }
        // Safari: the property list its preprocessing script returned.
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
            if let values = try? await provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier) as? [String: Any],
                let results = values[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
            {
                return .success(SharedPage(javaScript: results))
            }
        }
        // Chrome: only the page's link.
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, url.scheme?.hasPrefix("http") == true {
                return await load(url)
            }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                // Some apps share a link as text.
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = URL(string: trimmed), !trimmed.contains(where: \.isWhitespace), url.scheme?.hasPrefix("http") == true { return await load(url) }
                return .success(SharedPage(sharedText: text))
            }
        }
        return .failure(.noChords)
    }

    @MainActor
    private static func load(_ url: URL) async -> Result<SharedPage, ShareImport.Problem> {
        guard let script = Bundle.main.url(forResource: "SharePage", withExtension: "js").flatMap({ try? String(contentsOf: $0, encoding: .utf8) }) else {
            return .failure(.noChords)
        }
        do {
            return .success(try await SharedPageWebView.read(.link(url), script: script))
        } catch SharedPageWebView.Failure.needsConnection {
            return .failure(.needsConnection)
        } catch {
            return .failure(.noChords)
        }
    }
}
