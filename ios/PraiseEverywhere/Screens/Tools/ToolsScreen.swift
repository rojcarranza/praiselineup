import SwiftUI

enum ToolSegment: String, CaseIterable, Hashable {
    case metronome = "Metronome", tuner = "Tuner", player = "Player"
}

/// The Tools tab (PRD 7.3 screens 15 to 17, design ToolsScreen): the metronome, the tuner and the own-audio player
/// behind one segmented control. The tuner listens only while its page shows; the metronome and player may keep
/// going when you leave Tools, but opening the tuner silences both so it hears the instrument alone.
struct ToolsScreen: View {
    @State var segment: ToolSegment = .metronome
    @State private var tuner = Tuner()
    @State private var player = AudioPlayer()

    var body: some View {
        ScrollView {
            VStack(spacing: PESpace.s5) {
                PESegmentedControl(options: ToolSegment.allCases.map { PEOption(value: $0, label: $0.rawValue) }, selection: $segment)
                    .padding(.bottom, PESpace.s3)
                switch segment {
                case .metronome: MetronomeTool()
                case .tuner: TunerTool(tuner: tuner)
                case .player: PlayerTool(player: player)
                }
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .background(PEColor.bgApp)
        .navigationTitle("Tools")
        .navigationBarTitleDisplayMode(.large)
        .onChange(of: segment, initial: true) { _, now in
            if now == .tuner {
                MetronomeEngine.shared.stop()
                player.pause()
                if Tuner.demoReading == nil { Task { await tuner.start() } }
            } else {
                tuner.stop()
            }
        }
        .onDisappear { tuner.stop() }
    }
}
