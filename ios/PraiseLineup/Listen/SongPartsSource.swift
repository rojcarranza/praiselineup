import ChordKit
import Foundation

/// Where the lyrics of the recording that plays come from: LRCLIB. A test launch with `-plState parts=demo` reads the three verses of "Amazing Grace"
/// from here instead, so the buttons can be seen and tapped with no network.
enum SongPartsSource {
    /// Set once at start-up from the launch state (`AppDependencies`).
    nonisolated(unsafe) static var showsDemoLyrics = false

    static func lyrics(for recording: LRCLib.Recording) async throws -> TimedLyrics {
        if showsDemoLyrics, let demo = TimedLyrics(lrc: demoLRC) { return demo }
        return try await LRCLib.lyrics(for: recording)
    }

    static let demoLRC = """
        [00:10.00]Amazing grace, how sweet the sound
        [00:16.00]That saved a wretch like me
        [00:22.00]I once was lost, but now am found
        [00:28.00]Was blind, but now I see
        [00:40.00]'Twas grace that taught my heart to fear
        [00:46.00]And grace my fears relieved
        [00:52.00]How precious did that grace appear
        [00:58.00]The hour I first believed
        [01:10.00]Through many dangers, toils and snares
        [01:16.00]I have already come
        [01:22.00]'Tis grace hath brought me safe thus far
        [01:28.00]And grace will lead me home
        """
}
