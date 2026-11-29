import SwiftUI

enum ToolSegment: String, CaseIterable, Hashable {
    case metronome = "Metronome", tuner = "Tuner", player = "Play along"

    /// The name `-plRoute tools-<route>` uses.
    var route: String { self == .player ? "player" : rawValue.lowercased() }
}

/// The Tools tab (PRD 7.3 screens 15 to 17, design ToolsScreen): the metronome, the tuner and the own-audio player (shown as Play along)
/// behind one segmented control. The tuner listens only while its page shows; the metronome and the Play along recording stop when you leave Tools, as the song page's click does, and opening the tuner silences
/// the metronome and the player so it hears the instrument alone.
struct ToolsScreen: View {
    @State var segment: ToolSegment = .metronome
    @State private var tuner = Tuner.restored()
    @Environment(DisplaySettings.self) private var settings
    @State private var player = AudioPlayer(engine: AudioOutput.engine(), managesSession: AudioOutput.managesSession)
    @State private var shown = false
    @State private var walk = MetronomeWalk()

    /// The tuner listens exactly while its page shows; it closes the microphone when the page is left, and listens again on return.
    /// The app going to the background is not part of this: stage mode covers Tools without leaving it and must never be interrupted.
    private var wantsTuner: Bool { segment == .tuner && shown }

    var body: some View {
        ScrollView {
            VStack(spacing: PLSpace.s5) {
                PLSegmentedControl(options: ToolSegment.allCases.map { PLOption(value: $0, label: $0.rawValue) }, selection: $segment)
                    .padding(.bottom, PLSpace.s3)
                switch segment {
                case .metronome: MetronomeTool(walk: $walk)
                case .tuner: TunerTool(tuner: tuner)
                case .player:
                    Text("Play along with a recording you already have: change its key and speed, and loop a part to practise.")
                        .plText(.footnote, color: PLColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                    PlayerTool(player: player)
                }
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .plScreenBackground()
        .navigationTitle("Tools")
        .navigationBarTitleDisplayMode(.large)
        .onChange(of: wantsTuner, initial: true) { _, wants in
            if wants {
                MetronomeEngine.shared.stop()
                player.pause()
                if Tuner.demoState == nil { Task { await tuner.start() } }
            } else {
                tuner.stop()
            }
        }
        .onAppear { shown = true; tuner.adoptPart(settings.plays); tuner.showDemoState() }
        .onDisappear { shown = false; tuner.stop(); MetronomeEngine.shared.stop(for: .tools); player.pause() }
    }
}
