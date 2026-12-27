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
    @Environment(Store.self) private var store
    @Environment(PushModel.self) private var push
    @Environment(\.scenePhase) private var scenePhase
    @State private var shown = false

    /// The tuner listens exactly while its page shows and the app is in front; it closes the microphone when either ends, and listens again
    /// on return. Stage mode, which a widget or Siri can start from here, counts by itself: SwiftUI does not call `onDisappear` under its cover.
    private var wantsTuner: Bool { segment == .tuner && shown && !push.holdsStage }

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
                    tuner.page(shows: true)
                }
            } else {
                tuner.page(shows: false)
            }
        }
        // Inactive is still on screen: the microphone question itself, a banner or Control Center over the page.
        .onChange(of: scenePhase == .background, initial: true) { _, behind in tuner.app(inFront: !behind) }
        .onAppear {
            shown = true
            tuner.adoptPart(settings.plays)
            tuner.showDemoState()
        }
        .onDisappear {
            shown = false
            tuner.page(shows: false)
            MetronomeEngine.shared.stop(for: .tools)
        }
    }
}
