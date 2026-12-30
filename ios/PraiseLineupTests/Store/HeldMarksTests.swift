// a store saved before there were marks beside it losing nobody, and a store file set aside unread leaving when somebody it does not name signs
// in (`HeldMarksTests`); what a missing mark means is played by `proofs/cases/app/Sources/NothingLeftReplay`

import Foundation
import Testing

@testable import Domain
@testable import PraiseLineup

@MainActor
@Suite(.serialized)
final class HeldMarksTests {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-marks-\(UUID().uuidString)", isDirectory: true)
    private let suite = "pl-marks-\(UUID().uuidString)"
    private static let band = GroupDTO(
        id: UUID(uuidString: "5B0F5B0E-2C55-4A0B-9A39-0B6D8E9C1F11")!, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .churchAdmin,
        kind: .band)
    private let ruth = UserDTO(id: UUID(), displayName: "Ruth", ageConfirmed16: true)

    deinit {
        try? FileManager.default.removeItem(at: dir)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func store() -> Store { Store(directory: dir, listenDefaults: UserDefaults(suiteName: suite)!) }

    /// Intent (docs/TECH-SPEC.md section 6, "Who the phone holds": "A store saved before there were marks lists none, and nobody in it is taken as
    /// gone"): the first launch after the update keeps the person's group.
    @Test func aStoreSavedBeforeThereWereMarksKeepsItsGroup() throws {
        store().startSession(AccountSnapshot(user: ruth, church: Self.band))
        let file = dir.appendingPathComponent("church.json")
        var saved = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        try #require(saved.removeValue(forKey: "marks") != nil, "this build saves marks")
        try JSONSerialization.data(withJSONObject: saved).write(to: file)
        try FileManager.default.removeItem(at: dir.appendingPathComponent(HeldMarks.folderName))

        let updated = store()
        #expect(!updated.finishLeaving())

        #expect(updated.groups.map(\.church.name) == ["The Wanderers"])
        #expect(updated.account?.user.id == ruth.id)
    }

    enum Copy: CaseIterable {
        /// Ruth's file, with a field this build cannot read, and the first half of it.
        case ruths, cutShort
        /// A file from before anybody signed in.
        case nobodys

        func bytes(_ ruth: UUID) -> Data {
            switch self {
            case .ruths: Data(#"{"account":{"user":{"id":"\#(ruth.uuidString)"}},"parked":{},"prefs":7}"#.utf8)
            case .cutShort: Data(#"{"account":{"user":{"id":"\#(ruth.uuidString)"}},"customSongs":[{"title":"Rising"#.utf8)
            case .nobodys: Data(#"{"justMe":true,"parked":{},"prefs":7}"#.utf8)
            }
        }
    }

    /// Intent (docs/TECH-SPEC.md section 6, the kept copies: they go "when somebody other than the account a copy names signs in"): the launch that
    /// set the file aside starts with nobody signed in, so nobody leaves; Ben then finds no copy of Ruth's, and Ruth's own return leaves it to be
    /// repaired.
    @Test(arguments: Copy.allCases, [true, false])
    func aCopySetAsideLeavesWhenSomebodyElseSignsIn(_ copy: Copy, ruthReturns: Bool) throws {
        let store = store()
        let file = dir.appendingPathComponent("church-unreadable-20261030T105554Z.json")
        try copy.bytes(ruth.id).write(to: file)
        let next = ruthReturns ? ruth : UserDTO(id: UUID(), displayName: "Ben", ageConfirmed16: true)

        store.startSession(AccountSnapshot(user: next, church: nil))

        #expect(FileManager.default.fileExists(atPath: file.path) == (ruthReturns || copy == .nobodys))
    }
}
