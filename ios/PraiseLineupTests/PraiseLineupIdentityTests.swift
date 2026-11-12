import XCTest
@testable import PraiseLineup

/// Intent (PLS-232 piece 6, the PraiseLineup rename): people see PraiseLineup, and the app uses the PraiseLineup ids:
/// bundle id, app group, Plus product, URL schemes, Keychain services, data folder and test server. Ids are fixed
/// once the first build is uploaded, so a slip back to an old name must fail here. The code's own names (module,
/// targets, prefixes) are PraiseLineup too (PLS-232 piece 7).
final class PraiseLineupIdentityTests: XCTestCase {
    func testTheAppIsPraiseLineupWithThePraiseLineupBundleId() throws {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.rojcarranza.praiselineup")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "PraiseLineup")
        XCTAssertFalse(Bundle.main.bundleIdentifier?.contains("jubal") ?? true)
    }

    /// Intent (PLS-232 piece 7): the Xcode module, target and executable are PraiseLineup.
    func testTheModuleAndExecutableArePraiseLineup() throws {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String, "PraiseLineup")
        XCTAssertEqual(String(reflecting: PraiseLineupIdentityTests.self).split(separator: ".").first.map(String.init), "PraiseLineupTests")
        XCTAssertEqual(Bundle.main.bundleURL.lastPathComponent, "PraiseLineup.app")
    }

    /// Intent (PLS-213, PLS-311 plan A): Debug builds talk to the PraiseLineup test server and Release builds to the live
    /// one, and each build's entitlements file names its own server in the applinks entry, so invite links open the app.
    /// The test reads both entitlements files from the source tree.
    func testEachBuildKindUsesItsServerAndItsApplinksEntryMatches() throws {
        XCTAssertEqual(ServerConfig.testServer.absoluteString, "https://praiselineup-staging-640068272088.europe-west4.run.app")
        XCTAssertEqual(ServerConfig.liveServer.absoluteString, "https://praiselineup-prod-640068272088.europe-west4.run.app")
        #if DEBUG
        XCTAssertEqual(ServerConfig.defaultServer, ServerConfig.testServer)
        #else
        XCTAssertEqual(ServerConfig.defaultServer, ServerConfig.liveServer)
        #endif
        func domains(_ file: String) throws -> [String] {
            let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent(file)
            let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
            return try XCTUnwrap(plist["com.apple.developer.associated-domains"] as? [String])
        }
        let debug = try domains("PraiseLineup.entitlements")
        let release = try domains("PraiseLineup.Release.entitlements")
        XCTAssertEqual(debug, ["applinks:" + (ServerConfig.testServer.host ?? "")])
        XCTAssertEqual(release, ["applinks:" + (ServerConfig.liveServer.host ?? "")])
        XCTAssertFalse((debug + release).contains { $0.contains("pl-staging") || $0.contains("jubal-staging") })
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
