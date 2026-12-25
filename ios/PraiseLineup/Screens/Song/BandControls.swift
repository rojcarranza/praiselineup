import Domain
import PracticeAudio
import SwiftUI

/// The Band choice: whether a band plays with the click, its style and which players sound.
struct BandControls: View {
    let prefs: BandPrefs
    let hasChords: Bool
    let meter: Meter
    let bpm: Int
    let drummer: Bool
    let onChange: ((inout BandPrefs) -> Void) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text("Band").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
            if hasChords {
                Toggle("Play a band with the click", isOn: Binding(get: { prefs.on }, set: { on in onChange { $0.on = on } }))
                    .tint(PLColor.accent).accessibilityIdentifier("band-switch")
                if prefs.on { options }
            } else {
                Text("Add chords to the song and a band can play along.")
                    .plText(.caption, color: PLColor.textSecondary).accessibilityIdentifier("band-needs-chords")
            }
        }
    }

    @ViewBuilder private var options: some View {
        let styles = BandStyle.choices(for: meter, bpm: bpm)
        let style = prefs.style.map { $0.fitted(to: meter, bpm: bpm) } ?? styles[0]
        if styles.count > 1 {
            PLSegmentedControl(
                options: styles.map { PLOption(value: $0, label: $0.title) }, selection: Binding(get: { style }, set: { new in onChange { $0.style = new } }),
                compact: true
            )
            .accessibilityIdentifier("band-style")
        } else {
            Text(style.title).plText(.caption, color: PLColor.textSecondary)
        }
        let parts = prefs.parts(drummer: drummer)
        Toggle("Drums", isOn: Binding(get: { parts.contains(.drums) }, set: { on in onChange { $0.drums = on } })).tint(PLColor.accent).accessibilityIdentifier(
            "band-drums")
        Toggle("Bass", isOn: Binding(get: { parts.contains(.bass) }, set: { on in onChange { $0.bass = on } })).tint(PLColor.accent).accessibilityIdentifier(
            "band-bass")
        Toggle("Pad", isOn: Binding(get: { parts.contains(.pad) }, set: { on in onChange { $0.pad = on } })).tint(PLColor.accent).accessibilityIdentifier(
            "band-pad")
    }
}
