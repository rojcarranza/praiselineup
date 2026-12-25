import Domain
import SwiftUI

/// The person's progress mark at the end of the song page's chart (PLS-975), above Mark ready, so the fitted chart keeps its room: the three
/// marks, the practice tempo against the song's while it is slower, and the one-tap Can play offer. Only the person sees any of it.
/// The offer takes the marks' place, one 44-point row either way, so marking a song ready does not move the end of the chart to another page.
struct SongProgressRow: View {
    let progress: SongProgress?
    /// The person's practice tempo, nil when they play at the song's tempo.
    let practiceBpm: Int?
    /// The tempo the song plays at for this person: the date's tempo for a setlist song.
    let songBpm: Int
    let offer: CanPlayOffer?
    var onMark: (SongProgress?) -> Void
    var onDismissOffer: () -> Void

    var body: some View {
        VStack(spacing: PLSpace.s4) {
            Text("Your progress").plText(.overline, color: PLColor.textSecondary).multilineTextAlignment(.center)
                .accessibilityHint(String(localized: "Only you see it"))
            if let offer {
                offerRow(offer)
            } else {
                // Three marks side by side where they fit; in a narrow column one button opens them as a menu, so no word breaks.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { ForEach(SongProgress.allCases) { chip($0) } }
                    menu
                }
            }
            if let practiceBpm, practiceBpm < songBpm {
                Text("\(practiceBpm) of \(songBpm) BPM").bold()
                    .plText(.subhead, color: PLColor.textSecondary).multilineTextAlignment(.center)
                    .accessibilityLabel(String(localized: "Practising at \(practiceBpm) of \(songBpm) BPM"))
                    .accessibilityIdentifier("song-progress-tempo")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }

    private func chip(_ mark: SongProgress) -> some View {
        let on = progress == mark
        return Button {
            onMark(on ? nil : mark)
        } label: {
            Text(mark.title).font(PLFont.sans(600, 15, relativeTo: .body)).lineLimit(1).fixedSize()
                .foregroundStyle(on ? PLColor.accentSoftText : PLColor.textPrimary)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(on ? PLColor.accentSoft : PLColor.surfaceSunken, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? String(localized: "Double-tap to clear your mark") : "")
        .accessibilityIdentifier("song-progress-\(mark.rawValue)")
    }

    private var menu: some View {
        Menu {
            Picker("Your progress", selection: Binding(get: { progress }, set: { onMark($0) })) {
                Text("No mark").tag(SongProgress?.none)
                ForEach(SongProgress.allCases) { Text($0.title).tag(Optional($0)) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(progress?.title ?? String(localized: "Set a mark")).font(PLFont.sans(600, 15, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
                PLIcon(name: "chevron-down", size: 14, color: progress == nil ? PLColor.textPrimary : PLColor.accentSoftText)
            }
            .foregroundStyle(progress == nil ? PLColor.textPrimary : PLColor.accentSoftText)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(progress == nil ? PLColor.surfaceSunken : PLColor.accentSoft, in: Capsule())
        }
        .accessibilityLabel(String(localized: "Your progress, \(progress?.title ?? String(localized: "no mark"))"))
        .accessibilityIdentifier("song-progress-menu")
    }

    private func offerRow(_ offer: CanPlayOffer) -> some View {
        HStack(spacing: PLSpace.s2) {
            // The full words where they fit, else the mark's name alone, so a narrow column never breaks the button onto several lines.
            ViewThatFits(in: .horizontal) {
                PLButton(title: "Mark Can play", variant: .tinted, size: .md, icon: "check") { onMark(.canPlay) }
                PLButton(title: "Can play", variant: .tinted, size: .md) { onMark(.canPlay) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(message(offer))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("song-progress-offer-accept")
            Button(action: onDismissOffer) {
                PLIcon(name: "x", size: 16, color: PLColor.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("Not now").accessibilityIdentifier("song-progress-offer-dismiss")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("song-progress-offer")
    }

    private func message(_ offer: CanPlayOffer) -> String {
        switch offer {
        case .ready: String(localized: "Marked ready. Mark it Can play?")
        case .tempo(let bpm): String(localized: "You reached \(bpm) BPM. Mark it Can play?")
        }
    }
}
