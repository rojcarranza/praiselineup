import SwiftUI
import UniformTypeIdentifiers

/// The own-audio player (design ToolsScreen Player): a file from Files, copied into the app and never uploaded;
/// a waveform with the A and B loop handles; play; key in semitones and tempo in percent, both live.
struct PlayerTool: View {
    @Bindable var player: AudioPlayer
    @State private var importing = false
    @State private var importError: String?
    @State private var loadedCurrent = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var deviceName: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

    var body: some View {
        VStack(spacing: PLSpace.s5) {
            PLCard(padding: 18) {
                VStack(alignment: .leading, spacing: PLSpace.s6) {
                    VStack(alignment: .leading, spacing: 2) {
                        // One line in the middle-truncated file-name way at the default text size; larger sizes wrap.
                        Text(player.fileURL?.lastPathComponent ?? String(localized: "No file yet")).plText(.headline)
                            .lineLimit(typeSize <= .large ? 1 : nil).truncationMode(.middle)
                            .accessibilityLabel(player.fileURL.map(AudioLibrary.spokenName) ?? String(localized: "No file yet"))
                            .accessibilityIdentifier("player-file")
                        Text(player.hasFile ? "Stays on this \(deviceName). Never uploaded." : "Pick a recording from Files. It is copied here and never uploaded.")
                            .plText(.footnote, color: PLColor.textSecondary)
                    }
                    if player.hasFile {
                        TimelineView(.animation(minimumInterval: 1 / 15, paused: !player.isPlaying)) { context in
                            Waveform(player: player, now: context.date)
                        }
                        .frame(height: 64)
                        HStack {
                            Text(plClock(player.loopA)).plText(.caption, color: PLColor.palette("dawn-600")).monospacedDigit()
                            Spacer()
                            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                                Text("\(plClock(player.position)) / \(plClock(player.duration))").plText(.caption, color: PLColor.textSecondary).monospacedDigit()
                                    .accessibilityIdentifier("player-time")
                            }
                            Spacer()
                            Text(plClock(player.loopB)).plText(.caption, color: PLColor.palette("dawn-600")).monospacedDigit()
                        }
                        .accessibilityElement(children: .contain)
                        HStack(spacing: PLSpace.s6) {
                            PLButton(title: player.loops ? "Looping A to B" : "Loop A to B", variant: player.loops ? .tinted : .secondary, size: .sm, icon: "repeat-2") { player.loops.toggle() }
                                .accessibilityAddTraits(player.loops ? .isSelected : [])
                            Spacer()
                            PLIconButton(icon: player.isPlaying ? "pause" : "play", variant: .filled, size: 60, label: player.isPlaying ? "Pause" : "Play") { player.toggle() }
                            Spacer()
                            PLButton(title: "Change file", variant: .secondary, size: .sm, icon: "file-down") { importing = true }
                        }
                    } else {
                        PLButton(title: "Choose a file", size: .md, icon: "file-down", full: true) { importing = true }
                    }
                }
            }
            if player.hasFile {
                PLCard(padding: 18) {
                    HStack {
                        Spacer()
                        PLStepper(value: $player.semitones, caption: "semitones", range: AudioPlayer.semitoneRange, signed: true)
                            .accessibilityIdentifier("player-key")
                        Spacer()
                        PLStepper(value: $player.tempoPercent, unit: "%", caption: "tempo", range: AudioPlayer.tempoRange)
                            .accessibilityIdentifier("player-tempo")
                        Spacer()
                    }
                }
            }
            if let importError {
                PLBanner(tone: .danger, title: "Could not open that file", message: importError, onClose: { self.importError = nil })
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: AudioLibrary.allowedTypes) { result in
            do {
                guard let directory = AudioLibrary.directory() else { return }
                let copy = try AudioLibrary.import(try result.get(), into: directory)
                try player.load(copy)
                AudioLibrary.setCurrentFile(copy)
            } catch {
                importError = error.localizedDescription
            }
        }
        .onAppear {
            guard !loadedCurrent else { return }
            loadedCurrent = true
            if !player.hasFile, let url = AudioLibrary.currentFile(in: AudioLibrary.directory()) { try? player.load(url) }
        }
    }
}

/// 48 bars, the looped span in the accent, the A and B handles you drag, and a thin playhead.
private struct Waveform: View {
    @Bindable var player: AudioPlayer
    /// The timeline's tick. `position` is not observed, so this changing input is what redraws the playhead while playing.
    let now: Date
    @State private var dragging: Handle?
    private enum Handle { case a, b }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let duration = max(0.001, player.duration)
            let ax = CGFloat(player.loopA / duration) * w, bx = CGFloat(player.loopB / duration) * w
            let px = CGFloat(player.position / duration) * w
            ZStack(alignment: .leading) {
                HStack(alignment: .center, spacing: 2) {
                    ForEach(Array(player.waveform.enumerated()), id: \.offset) { i, level in
                        let x = (CGFloat(i) + 0.5) / CGFloat(max(1, player.waveform.count)) * w
                        RoundedRectangle(cornerRadius: 2).fill(player.loops && x >= ax && x <= bx ? PLColor.accent : PLColor.borderStrong)
                            .frame(height: max(3, CGFloat(level) * h))
                    }
                }
                .frame(width: w, height: h)
                Rectangle().fill(PLColor.textPrimary.opacity(0.5)).frame(width: 1.5, height: h).offset(x: px)
                handle(.a, x: ax, w: w)
                handle(.b, x: bx, w: w)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                if dragging == nil { dragging = abs(value.startLocation.x - ax) <= abs(value.startLocation.x - bx) ? .a : .b }
                let seconds = Double(max(0, min(w, value.location.x)) / w) * duration
                if dragging == .a { player.setLoop(a: seconds) } else { player.setLoop(b: seconds) }
            }.onEnded { _ in dragging = nil })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loop from \(plClock(player.loopA)) to \(plClock(player.loopB))")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1.0 : -1.0
            player.setLoop(a: player.loopA + step)
        }
    }

    private func handle(_ which: Handle, x: CGFloat, w: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 2).fill(PLColor.palette("dawn-500")).frame(width: 3)
            .padding(.vertical, -4)
            .overlay(alignment: .top) {
                Text(which == .a ? "A" : "B").font(PLFont.sans(700, 10, relativeTo: .caption)).foregroundStyle(PLColor.textOnAccent)
                    .frame(width: 16, height: 16).background(PLColor.palette("dawn-500"), in: Circle()).offset(y: -12)
                    .accessibilityHidden(true) // the waveform is one element that names both points
            }
            .offset(x: max(0, min(w - 3, x - 1.5)))
    }
}
