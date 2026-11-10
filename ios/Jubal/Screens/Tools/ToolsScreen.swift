import SwiftUI

enum ToolSegment: String, CaseIterable, Hashable {
    case metronome = "Metronome", tuner = "Tuner", player = "Play along"

    /// The name `-peRoute tools-<route>` uses.
    var route: String { self == .player ? "player" : rawValue.lowercased() }
}

/// The Tools tab (PRD 7.3 screens 15 to 17, design ToolsScreen): the metronome, the tuner and the own-audio player (shown as Play along)
/// behind one segmented control. The tuner listens only while its page shows; the metronome and player may keep
/// going when you leave Tools, but opening the tuner silences both so it hears the instrument alone.
struct ToolsScreen: View {
    @State var segment: ToolSegment = .metronome
    @State private var tuner = Tuner()
    @State private var player = AudioPlayer(engine: AudioOutput.engine(), managesSession: AudioOutput.managesSession)

    var body: some View {
        ScrollView {
            VStack(spacing: JBSpace.s5) {
                JBSegmentedControl(options: ToolSegment.allCases.map { JBOption(value: $0, label: $0.rawValue) }, selection: $segment)
                    .padding(.bottom, JBSpace.s3)
                switch segment {
                case .metronome: MetronomeTool()
                case .tuner: TunerTool(tuner: tuner)
                case .player:
                    Text("Play along with a recording you already have: change its key and speed, and loop a part to practise.")
                        .peText(.footnote, color: JBColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                    PlayerTool(player: player)
                }
            }
            .padding(.horizontal, JBLayout.screenMargin).padding(.bottom, JBSpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .peScreenBackground()
        .navigationTitle("Tools")
        .navigationBarTitleDisplayMode(.large)
        .onChange(of: segment, initial: true) { _, now in
            if now == .tuner {
                MetronomeEngine.shared.stop()
                player.pause()
                if Tuner.demoTarget == nil { Task { await tuner.start() } }
            } else {
                tuner.stop()
            }
        }
        .onDisappear { tuner.stop() }
    }
}
