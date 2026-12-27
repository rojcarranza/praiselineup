import Foundation

extension URLSession {
    /// Asks the app's server and the music services. `shared` keeps answers in a file, a group's songs and the titles looked up among them, and
    /// one that arrives after Start over would be kept again; this session keeps none.
    public static let keepingNoAnswers: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()
}
