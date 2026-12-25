import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-267, captain: "use New Life Church, but we display only New Life in the library"): a church's short name drops a final
/// "Church" or a first "Iglesia", "Igreja", "Église", "Chiesa" or "Gereja", and keeps the full name where the rest would not stand alone,
/// for bands, other languages and scripts, and when two of a person's groups would show the same words. This test owns the name table.
final class ShortNameTests: XCTestCase {
    func testTheRuleOverRealNames() {
        let table: [(String, String)] = [
            ("New Life Church", "New Life"),
            ("Grace Church", "Grace"),
            ("Iglesia Nueva Vida", "Nueva Vida"),
            ("Igreja Vida Nova", "Vida Nova"),
            ("Église Nouvelle Vie", "Nouvelle Vie"),
            ("Chiesa Nuova", "Nuova"),
            ("Gereja Kasih", "Kasih"),
            // Kept whole.
            ("Iglesia de Dios", "Iglesia de Dios"),
            ("Church of the Nazarene", "Church of the Nazarene"),
            ("Christ Church", "Christ Church"),
            ("Baptist Church", "Baptist Church"),
            ("Iglesia Bautista Central", "Iglesia Bautista Central"),
            ("New Life Church Utrecht", "New Life Church Utrecht"),
            ("Nieuwe Kerk", "Nieuwe Kerk"),
            ("Evangelische Kirche", "Evangelische Kirche"),
            ("Pauluskerk", "Pauluskerk"),
            ("새생명교회", "새생명교회"),
            ("Church", "Church"),
        ]
        for (full, short) in table {
            XCTAssertEqual(ShortName.of(full, kind: .church), short, full)
        }
    }

    func testABandKeepsItsName() {
        XCTAssertEqual(ShortName.of("Grace Church", kind: .band), "Grace Church")
        XCTAssertEqual(ShortName.of("The Wanderers", kind: .band), "The Wanderers")
    }

    func testGroupsThatWouldShowTheSameWordsShowFullNames() {
        func church(_ name: String, _ kind: GroupKind = .church) -> GroupDTO {
            GroupDTO(id: UUID(), name: name, country: "NL", ccliLicenceNumber: nil, role: .member, kind: kind)
        }
        let a = church("New Life Church")
        let b = church("New Life")
        let c = church("The Wanderers", .band)
        let d = church("Grace Church")
        let all = [a, b, c, d]
        XCTAssertEqual(ShortName.tag(of: a, among: all), "New Life Church")
        XCTAssertEqual(ShortName.tag(of: b, among: all), "New Life")
        XCTAssertEqual(ShortName.tag(of: c, among: all), "The Wanderers")
        XCTAssertEqual(ShortName.tag(of: d, among: all), "Grace")
    }
}
