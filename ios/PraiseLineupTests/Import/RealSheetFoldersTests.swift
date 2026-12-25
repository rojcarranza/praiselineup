// that the owner's chord-sheet folders are where the tests look for them: on the owner's Mac a moved folder fails here, because the
// suites that read it only skip

import Foundation
import Testing

@Suite struct RealSheetFoldersTests {
    /// The folder of the owner's iCloud Drive that holds the sheet folders, at whatever depth: only the owner's Mac has it.
    private static let ownersFiles = "/Users/roj/Library/Mobile Documents/com~apple~CloudDocs/Files"

    @Test(.enabled(if: FileManager.default.fileExists(atPath: ownersFiles), "only the owner's Mac holds the sheets"))
    func theSheetFoldersAreWhereTheTestsLook() {
        for folder in [RealSheets.worshipChords, RealSheets.notSongSelect] {
            #expect(FileManager.default.fileExists(atPath: folder.path), "the sheets moved, or PL_WORSHIP_CHORDS points nowhere: \(folder.path)")
        }
    }
}
