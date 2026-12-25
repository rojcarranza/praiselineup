import Foundation

extension KeyedDecodingContainer {
    /// Reads a saved field that a file from an earlier build may lack: a missing or null key is `value`, the field's default. Every key keeps
    /// its name, so `church.json` and the server's JSON read as before.
    public func decode<T: Decodable>(_ key: Key, default value: @autoclosure () -> T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? value()
    }
}
