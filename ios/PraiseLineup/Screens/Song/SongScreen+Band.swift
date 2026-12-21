import ChordKit
import PracticeAudio
import SwiftUI

/// The backing band on the song page's click (PLS-489): the arranger for this song and the Band choice in the click's Sound sheet.
extension SongScreen {
    /// The band for this song as this person plays it, or nil when it is off or the song has no chords in time. It plays in the person's key, whatever the capo.
    func bandArranger(_ song: Song, _ prefs: SongPrefs, drummer: Bool) -> BandArranger? {
        let band = prefs.band
        guard band.on, let timeline else { return nil }
        return BandArranger(
            played: timeline.played, display: ChordDisplay(writtenKey: song.key, key: song.chartKey(prefs)), meter: Meter(time: song.time),
            style: bandStyle(song, prefs), bpm: prefs.practiceBpm ?? song.bpm, parts: band.parts(drummer: drummer))
    }

    /// The style the band plays: the person's choice when it fits the meter and tempo, else the first that does.
    func bandStyle(_ song: Song, _ prefs: SongPrefs) -> BandStyle {
        let meter = Meter(time: song.time)
        let bpm = prefs.practiceBpm ?? song.bpm
        return prefs.band.style?.fitted(to: meter, bpm: bpm) ?? BandStyle.choices(for: meter, bpm: bpm)[0]
    }

    /// What the band plays from besides its own choices: the key the person hears, the chart's chords and the style the tempo gives.
    struct BandSource: Equatable {
        var writtenKey: String
        var key: String
        var timeline: ChordTimeline?
        var style: BandStyle
    }

    func bandSource(_ song: Song, _ prefs: SongPrefs) -> BandSource {
        BandSource(writtenKey: song.key, key: song.chartKey(prefs), timeline: timeline, style: bandStyle(song, prefs))
    }

    /// A band that plays on through a change of key, chords or style plays the new ones from the top of the next bar.
    func bandFollowsChart(_ song: Song, _ prefs: SongPrefs, drummer: Bool) {
        guard clicking || metronome.isSuspended(for: clickOwner), metronome.band != nil else { return }
        metronome.setBand(bandArranger(song, prefs, drummer: drummer))
    }

    /// The click's Sound sheet with the Band choice under it. A change carries the click that plays on from the top of a bar.
    func soundSheet(_ song: Song, _ prefs: SongPrefs, drummer: Bool, onClose: @escaping () -> Void) -> some View {
        let change = { (edit: (inout BandPrefs) -> Void) in
            store.update(song.id) {
                var band = $0.band
                edit(&band)
                $0.band = band
            }
            let now = store.prefs(song.id)
            metronome.setBand(bandArranger(song, now, drummer: drummer))
        }
        return MetronomeSoundSheet(onClose: onClose) {
            BandControls(
                prefs: prefs.band, hasChords: timeline != nil, meter: Meter(time: song.time), bpm: prefs.practiceBpm ?? song.bpm,
                drummer: drummer, onChange: change)
        }
    }
}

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
