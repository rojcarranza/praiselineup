import PracticeAudio
import SwiftUI

enum ToolSegment: String, CaseIterable, Hashable {
    case metronome = "Metronome"
    case tuner = "Tuner"

    /// The name `-plRoute tools-<route>` uses.
    var route: String { rawValue.lowercased() }
}

/// The Tools tab (PRD 7.3 screens 15 to 17, design ToolsScreen): the metronome and the tuner behind one segmented control.
/// The tuner listens only while its page shows; the metronome stops when you leave Tools, as the song page's click does, and opening the tuner silences
/// the metronome so it hears the instrument alone.
struct ToolsScreen: View {
    /// Both held by the shell, not this page: an iPad's detail column builds this page again on each sidebar pick, and the metronome's
    /// side a person picked stays while the app runs (PRD 7.3 screen 17), as does their Metronome or Tuner, as an iPhone's Tools tab
    /// keeps both.
    @Binding var segment: ToolSegment
    @Binding var walk: MetronomeWalk
    @State private var tuner = Tuner.restored()
    @Environment(DisplaySettings.self) private var settings
    @Environment(ChurchStore.self) private var store
    @State private var shown = false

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
                if Tuner.demoState == nil {
                    store.countPracticeStart(.tuner)
                    Task { await tuner.start() }
                }
            } else {
                tuner.stop()
            }
        }
        .onAppear {
            shown = true
            tuner.adoptPart(settings.plays)
            tuner.showDemoState()
        }
        .onDisappear {
            shown = false
            tuner.stop()
            MetronomeEngine.shared.stop(for: .tools)
        }
    }
}
