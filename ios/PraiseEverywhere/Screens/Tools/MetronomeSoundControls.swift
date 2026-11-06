import SwiftUI

/// The metronome's sound and volume: one choice for this phone, shown in the Tools metronome and in the song screen's
/// metronome sheet. Changing the sound while the metronome plays carries on in the new one.
struct MetronomeSoundControls: View {
    private let metronome = MetronomeEngine.shared
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let sound = Binding(get: { metronome.sound }, set: { metronome.sound = $0 })
        let volume = Binding(get: { metronome.volume }, set: { metronome.volume = $0 })
        VStack(alignment: .leading, spacing: PESpace.s4) {
            Text("Sound").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
            PESegmentedControl(options: MetronomeSound.allCases.map { PEOption(value: $0, label: $0.title) }, selection: sound, compact: true)
                .accessibilityIdentifier("metronome-sound")
            HStack(spacing: PESpace.s4) {
                Image(systemName: "speaker.fill").font(.footnote).foregroundStyle(PEColor.textSecondary).accessibilityHidden(true)
                Slider(value: volume, in: MetronomeEngine.volumeRange)
                    .tint(PEColor.accent)
                    .accessibilityLabel("Metronome volume")
                    .accessibilityValue("\(Int((metronome.volume * 100).rounded())) percent")
                    .accessibilityIdentifier("metronome-volume")
                Image(systemName: "speaker.wave.3.fill").font(.footnote).foregroundStyle(PEColor.textSecondary).accessibilityHidden(true)
            }
            .frame(minHeight: PELayout.hitMin)
        }
    }
}

/// The song screen's Sound sheet: the same two controls, opened from the metronome bar.
struct MetronomeSoundSheet: View {
    var onClose: () -> Void

    var body: some View {
        PESheetContent(title: "Metronome sound", onClose: onClose) {
            MetronomeSoundControls().padding(.top, 8).padding(.bottom, 4)
        }
    }
}
