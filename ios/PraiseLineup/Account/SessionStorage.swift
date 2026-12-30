import Foundation
import Security

/// Where the session token is kept. The Keychain on a device; a stand-in in tests.
protocol SessionStorage: AnyObject, Sendable {
    var token: String? { get set }
    /// Whether there is certainly no token, which `token` alone does not say: the Keychain also refuses to answer, as before the first unlock.
    var isEmpty: Bool { get }
}

extension SessionStorage {
    var isEmpty: Bool { token == nil }
}

final class KeychainSessionStorage: SessionStorage, @unchecked Sendable {
    static let keychainService = "com.rojcarranza.praiselineup.session"
    private let service = KeychainSessionStorage.keychainService
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "token"]
    }

    var isEmpty: Bool { SecItemCopyMatching(query as CFDictionary, nil) == errSecItemNotFound }

    var token: String? {
        get {
            var q = query
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            var out: CFTypeRef?
            guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            SecItemDelete(query as CFDictionary)
            guard let newValue else { return }
            var q = query
            q[kSecValueData as String] = Data(newValue.utf8)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }
}

/// The token in a file of a launch's data root, so a relaunch in one UI test keeps the session and no test leaves one in the Keychain.
final class FileSessionStorage: SessionStorage, @unchecked Sendable {
    private let file: URL
    init(folder: URL) { file = folder.appendingPathComponent("session-token") }
    var token: String? {
        get { (try? String(contentsOf: file, encoding: .utf8)).flatMap { $0.isEmpty ? nil : $0 } }
        set {
            if let newValue { try? newValue.write(to: file, atomically: true, encoding: .utf8) } else { try? FileManager.default.removeItem(at: file) }
        }
    }
}

final class MemorySessionStorage: SessionStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var value: String?
    init(token: String? = nil) { value = token }
    var token: String? {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}
