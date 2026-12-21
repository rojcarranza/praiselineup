import PracticeAudio
import SwiftUI

/// The metronome's sound and volume: one choice for this phone, shown in the Tools metronome and in the song screen's
/// metronome sheet. Changing the sound while the metronome plays carries on in the new one.
struct MetronomeSoundControls: View {
    private let metronome = MetronomeEngine.shared
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let sound = Binding(get: { metronome.sound }, set: { metronome.sound = $0 })
        let volume = Binding(get: { metronome.volume }, set: { metronome.volume = $0 })
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text("Sound").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
            PLSegmentedControl(options: MetronomeSound.allCases.map { PLOption(value: $0, label: $0.title) }, selection: sound, compact: true)
                .accessibilityIdentifier("metronome-sound")
            HStack(spacing: PLSpace.s4) {
                Image(systemName: "speaker.fill").font(.footnote).foregroundStyle(PLColor.textSecondary).accessibilityHidden(true)
                Slider(value: volume, in: MetronomeEngine.volumeRange)
                    .tint(PLColor.accent)
                    .accessibilityLabel("Metronome volume")
                    .accessibilityValue("\(Int((metronome.volume * 100).rounded())) percent")
                    .accessibilityIdentifier("metronome-volume")
                Image(systemName: "speaker.wave.3.fill").font(.footnote).foregroundStyle(PLColor.textSecondary).accessibilityHidden(true)
            }
            .frame(minHeight: PLLayout.hitMin)
        }
    }
}

/// The song screen's Sound sheet: the same two controls, opened from the metronome bar.
struct MetronomeSoundSheet<Extra: View>: View {
    var onClose: () -> Void
    /// What the screen adds under the sound and the volume: the song page's Band choice.
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        PLSheetContent(title: "Metronome sound", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                MetronomeSoundControls()
                extra()
            }
            .padding(.top, 8).padding(.bottom, 4)
        }
    }
}

extension MetronomeSoundSheet where Extra == EmptyView {
    init(onClose: @escaping () -> Void) { self.init(onClose: onClose) { EmptyView() } }
}
