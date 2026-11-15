import SwiftUI

/// A drummer's tempo panel folded down while the click plays (PLS-31): the beat blocks, the tempo and stop on one row.
/// A tap on the blocks or the tempo opens the full panel.
struct DrumStrip: View {
    let bpm: Int
    var teamBpm: Int?
    let beats: Int
    var group = 0
    var beat = -1
    var onOpen: () -> Void
    var onStop: () -> Void

    var body: some View {
        HStack(spacing: PLSpace.s4) {
            Button(action: onOpen) {
                HStack(spacing: PLSpace.s4) {
                    PLTempoBeats(beats: beats, current: beat, group: group)
                    Text("\(bpm)").font(PLFont.sans(700, 22, relativeTo: .title3)).monospacedDigit()
                        .foregroundStyle(teamBpm != nil && teamBpm != bpm ? PLColor.warningSoftText : PLColor.textPrimary)
                }
                .padding(.leading, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(PLPressStyle())
            .accessibilityLabel("Tempo panel, \(bpm) beats per minute")
            .accessibilityHint("Shows the whole tempo panel")
            Button(action: onStop) {
                PLIcon(name: "square", size: 18, color: PLColor.textOnAccent).frame(width: 44, height: 44).background(PLColor.accentFill, in: Circle())
            }
            .buttonStyle(PLPressStyle(scale: 0.94, dims: false)).accessibilityLabel("Stop click")
        }
        .padding(10)
        .background(PLColor.surfaceRaised, in: Capsule())
        .plShadow(.raised)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("drum-strip")
    }
}
