import Domain
import SwiftUI

/// Find the original key from a recording (PLS-272, option B): listen through the microphone while the recording plays, or pick an
/// audio file. The best match and the runners-up are shown; the song's Original key changes only when the leader taps Use.
struct KeyDetectionSheet: View {
    @State private var detection: KeyDetection
    @State private var picking = false
    @Environment(\.dynamicTypeSize) private var typeSize
    let use: (String) -> Void
    let close: () -> Void

    init(song: Song, use: @escaping (String) -> Void, close: @escaping () -> Void) {
        _detection = State(initialValue: KeyDetection(song: song))
        self.use = use
        self.close = close
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            Text("Find the original key").plText(.title2).accessibilityAddTraits(.isHeader)
            switch detection.state {
            case .idle, .asking: start
            case .listening: listening
            case .reading: reading
            case .result(let estimate): result(estimate)
            case .denied:
                Text("PraiseLineup needs the microphone to listen. You can turn it on in Settings, or pick an audio file instead.")
                    .plText(.callout, color: PLColor.textSecondary)
                fileButton
            case .failed(let reason):
                Text(reason).plText(.callout, color: PLColor.danger)
                PLButton(title: "Try again", variant: .secondary, full: true) { detection.reset() }.accessibilityIdentifier("key-detect-retry")
            }
            Spacer(minLength: 0)
        }
        .padding(PLSpace.s7)
        .onDisappear { detection.cancel() }
        .fileImporter(isPresented: $picking, allowedContentTypes: KeyDetection.allowedTypes) { result in
            if case .success(let url) = result { detection.read(url) }
        }
    }

    private var start: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text(
                "Play the recording near this device, or pick a copy of it. PraiseLineup matches your chart against it in all 12 keys. It guesses, so check the answer before you use it."
            )
            .plText(.callout, color: PLColor.textSecondary)
            PLButton(title: "Listen", size: .lg, icon: "mic", full: true) { Task { await detection.listen() } }
                .accessibilityIdentifier("key-detect-listen")
            fileButton
        }
    }

    private var fileButton: some View {
        PLButton(title: "Pick an audio file", variant: .secondary, size: .lg, icon: "folder-open", full: true) { picking = true }
            .accessibilityIdentifier("key-detect-file")
    }

    private var listening: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text("Listening… \(Int(detection.heard)) seconds").plText(.headline)
            ProgressView(value: min(detection.heard, KeyDetection.maximumSeconds), total: KeyDetection.maximumSeconds)
            Text(
                detection.canFinish
                    ? "That is enough. Stop to see the key, or keep listening for a surer answer."
                    : "Keep the recording playing. Ten seconds is the least."
            )
            .plText(.callout, color: PLColor.textSecondary)
            PLButton(title: "Show the key", size: .lg, full: true) { detection.finish() }
                .disabled(!detection.canFinish).accessibilityIdentifier("key-detect-finish")
            PLButton(title: "Cancel", variant: .secondary, full: true) { detection.reset() }
        }
    }

    private var reading: some View {
        HStack(spacing: PLSpace.s4) {
            ProgressView()
            Text("Reading the file…").plText(.callout, color: PLColor.textSecondary)
        }
    }

    private func bestMatch(_ estimate: KeyFinder.Estimate) -> String {
        estimate.isClear ? String(localized: "Best match: \(estimate.best.key)") : String(localized: "Not sure. Closest: \(estimate.best.key)")
    }

    private func howItMatched(_ estimate: KeyFinder.Estimate) -> String {
        if estimate.isClear {
            return String(localized: "Your chart is written in \(detection.writtenKey). It matched best when played in \(estimate.best.key).")
        }
        return String(localized: "No key stood out. A live version or a cover can sit in another key, so check these by ear.")
    }

    private func result(_ estimate: KeyFinder.Estimate) -> some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            PLFont.sansText(bestMatch(estimate), .headline, typeSize: typeSize)
                .plText(.headline).accessibilityIdentifier("key-detect-best")
            PLFont.sansText(howItMatched(estimate), .callout, typeSize: typeSize)
                .plText(.callout, color: PLColor.textSecondary)
            ForEach(estimate.candidates.prefix(3), id: \.key) { candidate in
                PLButton(title: "Use \(candidate.key)", variant: candidate == estimate.best ? .filled : .secondary, full: true) {
                    use(candidate.key)
                    close()
                }
                .accessibilityIdentifier("key-detect-use-\(candidate.key)")
            }
            PLButton(title: "Listen again", variant: .plain, full: true) { detection.reset() }
        }
    }
}
