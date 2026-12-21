import PracticeAudio
import SwiftUI

/// Stage mode's Pad button (PLS-329), in the top bar beside Play recording and in the same capsule. Off until the person taps it; then
/// it plays a soft pad in the key the stage shows for the song, follows each song's key through the setlist (`StageView`) and names the
/// key it plays. A second tap fades it out. It never starts by itself.
struct StagePadControl: View {
    /// The key the stage shows for the current song: the person's own key for it, else the song's.
    let key: String
    private let pad = PadEngine.shared
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let playing = pad.key
        Button {
            pad.toggle(key: key)
        } label: {
            HStack(spacing: 6) {
                PLIcon(name: "audio-waveform", size: 13, color: playing == nil ? PLColor.textSecondary : PLColor.accentSoftText)
                PLFont.sansText(Self.title(playing: playing), 600, 13, relativeTo: .footnote, typeSize: typeSize)
                    .foregroundStyle(playing == nil ? PLColor.textSecondary : PLColor.accentSoftText)
            }
            .padding(.horizontal, 14).frame(minHeight: 30)
            .background(playing == nil ? PLColor.surfaceRaised : PLColor.accentSoft, in: Capsule())
            .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pad")
        .accessibilityValue(playing.map { Text("Playing in \($0)") } ?? Text("Off"))
        .accessibilityHint(playing == nil ? Text("Plays a soft pad in the song's key") : Text("Fades the pad out"))
        .accessibilityAddTraits(playing == nil ? .isButton : [.isButton, .isSelected])
        .accessibilityIdentifier("stage-pad")
    }

    private static func title(playing: String?) -> String { playing.map { String(localized: "Pad in \($0)") } ?? String(localized: "Pad") }
}
