import Foundation
import WebKit

/// Reads a chord page in a hidden web view, with the same `SharePage.js` Safari runs in the open page (PLS-649). Chrome hands the share panel
/// only the page's link, so the panel loads the link here; the app's tests load a saved copy of a page here too.
@MainActor
final class SharedPageWebView: NSObject, WKNavigationDelegate {
    enum Source {
        case link(URL)
        case html(String, baseURL: URL?)
    }

    enum Failure: Error { case needsConnection, unreadable }

    /// Its cookies and caches are kept nowhere: Start over could not reach what a page left in the share panel's own store.
    private let webView: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        return WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: configuration)
    }()
    private var finished: CheckedContinuation<Void, Error>?

    private static let clearedKey = "earlierPagesForgotten"

    /// Earlier builds read pages with WebKit's own store, which kept their cookies and caches. Clears it, once per phone for the app and once for
    /// the share panel, whose store is its own. One the app is stopped in runs again at the next launch.
    static func forgetEarlierPages(in defaults: UserDefaults, clear: @escaping @MainActor () async -> Void = { await clearKeptPages() }) {
        guard !defaults.bool(forKey: clearedKey) else { return }
        Task {
            await clear()
            defaults.set(true, forKey: clearedKey)
        }
    }

    static func clearKeptPages(of store: WKWebsiteDataStore = WKWebsiteDataStore.default()) async {
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }

    /// Loads the source, waits for the page to finish, and returns what the script collected. A page that builds its chords after it loads is read
    /// again a few times, a second apart, until it shows some.
    static func read(_ source: Source, script: String, timeout: TimeInterval = 20) async throws -> SharedPage {
        let reader = SharedPageWebView()
        return try await reader.run(source, script: script, timeout: timeout)
    }

    private func run(_ source: Source, script: String, timeout: TimeInterval) async throws -> SharedPage {
        webView.navigationDelegate = self
        webView.isHidden = true
        // A page that has not finished loading in time is a page that needs a connection.
        let timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeout))
            if !Task.isCancelled { self?.finish(.failure(Failure.needsConnection)) }
        }
        defer { timer.cancel() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            finished = continuation
            switch source {
            case .link(let url): webView.load(URLRequest(url: url, timeoutInterval: timeout))
            case .html(let html, let base): webView.loadHTMLString(html, baseURL: base)
            }
        }
        var page = SharedPage()
        for attempt in 0..<4 {
            if attempt > 0 { try await Task.sleep(for: .seconds(1)) }
            let json = try await webView.evaluateJavaScript("\(script)\n;JSON.stringify(ExtensionPreprocessingJS.collect())") as? String
            guard let json, let read = SharedPage(json: json) else { throw Failure.unreadable }
            page = read
            if page.source != nil { break }
        }
        return page
    }

    private func finish(_ result: Result<Void, Error>) {
        guard let continuation = finished else { return }
        finished = nil
        continuation.resume(with: result)
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated { finish(.success(())) }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated { finish(.failure(Failure.needsConnection)) }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated { finish(.failure(Failure.needsConnection)) }
    }
}
