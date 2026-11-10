import XCTest
@testable import Jubal

/// Intent (PLS-232 piece 6, the PraiseLineup rename): people see PraiseLineup, and the app uses the PraiseLineup ids:
/// bundle id, app group, Plus product, URL schemes, Keychain services, data folder and test server. Ids are fixed
/// once the first build is uploaded, so a slip back to an old name must fail here. The code's own names (module,
/// targets, prefixes) are renamed in a later piece, so the module and executable are still Jubal.
final class JubalIdentityTests: XCTestCase {
    func testTheAppIsPraiseLineupWithThePraiseLineupBundleId() throws {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.rojcarranza.praiselineup")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "PraiseLineup")
        XCTAssertFalse(Bundle.main.bundleIdentifier?.contains("jubal") ?? true)
    }

    /// Intent (PLS-194 step 5): the Xcode module and target are still Jubal until the code rename; never the earlier names.
    func testTheModuleAndExecutableAreJubal() throws {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String, "Jubal")
        XCTAssertEqual(String(reflecting: JubalIdentityTests.self).split(separator: ".").first.map(String.init), "JubalTests")
        XCTAssertEqual(Bundle.main.bundleURL.lastPathComponent, "Jubal.app")
    }

    /// Intent (PLS-213): the app talks to the PraiseLineup test server, and the entitlements' applinks entry names that same
    /// host, so invite links open the app. The test reads the entitlements file from the source tree.
    func testTheTestServerIsPraiseLineupStagingAndTheApplinksEntryMatchesIt() throws {
        XCTAssertEqual(ServerConfig.testServer.absoluteString, "https://praiselineup-staging-787719535233.europe-west4.run.app")
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Jubal.entitlements")
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        let domains = try XCTUnwrap(plist["com.apple.developer.associated-domains"] as? [String])
        XCTAssertTrue(domains.contains("applinks:" + (ServerConfig.testServer.host ?? "")), "domains: \(domains)")
        XCTAssertFalse(domains.contains { $0.contains("pe-staging") || $0.contains("jubal-staging") })
    }

    func testTheSharedIdsAndDataFolderArePraiseLineupIds() {
        XCTAssertEqual(ThisSundaySnapshot.groupID, "group.com.rojcarranza.praiselineup")
        XCTAssertEqual(PlusProduct.id, "com.rojcarranza.praiselineup.plus")
        XCTAssertEqual(KeychainSessionStorage.keychainService, "com.rojcarranza.praiselineup.session")
        XCTAssertEqual(KeychainSpotifyStorage.keychainService, "com.rojcarranza.praiselineup.spotify")
        XCTAssertEqual(ChurchStore.defaultDirectory?.lastPathComponent, "PraiseLineup")
    }

    func testTheAppRegistersThePraiseLineupUrlSchemesAndNoOldOnes() throws {
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let schemes = Set(types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] })
        XCTAssertTrue(schemes.isSuperset(of: ["praiselineup", "praiselineup-spotify"]), "registered: \(schemes)")
        XCTAssertFalse(schemes.contains("jubal") || schemes.contains("jubal-spotify") || schemes.contains("playskillfully") || schemes.contains("praiseeverywhere-spotify"))
        XCTAssertEqual(ThisSundaySnapshot.stageURL.scheme, "praiselineup")
        XCTAssertEqual(URL(string: SpotifyRequests.redirectURI)?.scheme, SpotifyRequests.callbackScheme)
        XCTAssertEqual(SpotifyRequests.callbackScheme, "praiselineup-spotify")
    }

    func testPeopleSeePraiseLineupInDutchAndInTheEnglishSource() throws {
        let nl = try XCTUnwrap(Bundle.main.path(forResource: "nl", ofType: "lproj").flatMap(Bundle.init(path:)))
        XCTAssertEqual(nl.localizedString(forKey: "Join %@ on PraiseLineup.", value: nil, table: nil), "Sluit je aan bij %@ op PraiseLineup.")
        XCTAssertEqual(nl.localizedString(forKey: "PraiseLineup Plus", value: nil, table: nil), "PraiseLineup Plus")
        let permission = nl.localizedString(forKey: "NSCalendarsFullAccessUsageDescription", value: nil, table: "InfoPlist")
        XCTAssertTrue(permission.hasPrefix("PraiseLineup zet"), permission)
        XCTAssertEqual(Bundle.main.localizedString(forKey: "Join %@ on PraiseLineup.", value: nil, table: nil), "Join %@ on PraiseLineup.")
    }
}
