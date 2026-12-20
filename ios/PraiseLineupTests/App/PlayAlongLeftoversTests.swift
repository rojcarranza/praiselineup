import XCTest

@testable import PraiseLineup

/// Source: PLS-890, the captain's approved plan - removing Play along deletes the Audio folder and the `playerFile` setting once at launch.
final class PlayAlongLeftoversTests: XCTestCase {
    func testDeletesRecordingCopiesAndSettingOnceAndLeavesTheRest() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let audio = base.appendingPathComponent("Audio", isDirectory: true)
        let photos = base.appendingPathComponent("ProfilePhotos", isDirectory: true)
        for folder in [audio, photos] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let recording = audio.appendingPathComponent("be-thou-my-vision.m4a")
        try Data([1, 2, 3]).write(to: recording)
        let photo = photos.appendingPathComponent("me.jpg")
        try Data([4]).write(to: photo)
        let suite = "PlayAlongLeftoversTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("be-thou-my-vision.m4a", forKey: "playerFile")

        PlayAlongLeftovers.removeOnce(base: base, defaults: defaults)

        XCTAssertFalse(FileManager.default.fileExists(atPath: audio.path), "the copies of recordings are deleted")
        XCTAssertNil(defaults.string(forKey: "playerFile"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: photo.path), "other app files stay")

        // A folder made after the clean-up is not the tool's leftovers: the next launch must not touch it.
        try FileManager.default.createDirectory(at: audio, withIntermediateDirectories: true)
        PlayAlongLeftovers.removeOnce(base: base, defaults: defaults)
        XCTAssertTrue(FileManager.default.fileExists(atPath: audio.path), "it runs once per phone")
    }
}

/// Source: PLS-890 - Tools offers a metronome and a tuner, nothing else.
final class ToolsSegmentsTests: XCTestCase {
    func testToolsOffersOnlyMetronomeAndTuner() {
        XCTAssertEqual(ToolSegment.allCases.map(\.rawValue), ["Metronome", "Tuner"])
    }
}
