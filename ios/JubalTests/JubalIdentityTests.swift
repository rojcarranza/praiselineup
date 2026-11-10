import XCTest
@testable import Jubal

/// Intent (PLS-194 step 4, the Jubal rename): the app is named Jubal and uses the Jubal ids: bundle id, app group,
/// Plus product, URL schemes and Keychain services. Ids are fixed once the first build is uploaded, so a slip back
/// to an old name must fail here.
final class JubalIdentityTests: XCTestCase {
    func testTheAppIsJubalWithTheJubalBundleId() throws {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.rojcarranza.jubal")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "Jubal")
    }

    /// Intent (PLS-194 step 5): the Xcode module and target are Jubal, not the earlier names.
    func testTheModuleAndExecutableAreJubal() throws {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String, "Jubal")
        XCTAssertEqual(String(reflecting: JubalIdentityTests.self).split(separator: ".").first.map(String.init), "JubalTests")
        XCTAssertEqual(Bundle.main.bundleURL.lastPathComponent, "Jubal.app")
    }

    func testTheSharedIdsAreJubalIds() {
        XCTAssertEqual(ThisSundaySnapshot.groupID, "group.com.rojcarranza.jubal")
        XCTAssertEqual(PlusProduct.id, "com.rojcarranza.jubal.plus")
        XCTAssertEqual(KeychainSessionStorage.keychainService, "com.rojcarranza.jubal.session")
        XCTAssertEqual(KeychainSpotifyStorage.keychainService, "com.rojcarranza.jubal.spotify")
    }

    func testTheAppRegistersTheJubalUrlSchemesAndNoOldOnes() throws {
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let schemes = Set(types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] })
        XCTAssertTrue(schemes.isSuperset(of: ["jubal", "jubal-spotify"]), "registered: \(schemes)")
        XCTAssertFalse(schemes.contains("playskillfully") || schemes.contains("praiseeverywhere-spotify"))
        XCTAssertEqual(ThisSundaySnapshot.stageURL.scheme, "jubal")
        XCTAssertEqual(URL(string: SpotifyRequests.redirectURI)?.scheme, SpotifyRequests.callbackScheme)
        XCTAssertEqual(SpotifyRequests.callbackScheme, "jubal-spotify")
    }

    func testPeopleSeeJubalInDutchAndInTheEnglishSource() throws {
        let nl = try XCTUnwrap(Bundle.main.path(forResource: "nl", ofType: "lproj").flatMap(Bundle.init(path:)))
        XCTAssertEqual(nl.localizedString(forKey: "Join %@ on Jubal.", value: nil, table: nil), "Sluit je aan bij %@ op Jubal.")
        XCTAssertEqual(nl.localizedString(forKey: "Jubal Plus", value: nil, table: nil), "Jubal Plus")
        let permission = nl.localizedString(forKey: "NSCalendarsFullAccessUsageDescription", value: nil, table: "InfoPlist")
        XCTAssertTrue(permission.hasPrefix("Jubal zet"), permission)
        XCTAssertEqual(Bundle.main.localizedString(forKey: "Join %@ on Jubal.", value: nil, table: nil), "Join %@ on Jubal.")
    }
}
