import SwiftUI
import UIKit

/// Settings > Stage Focus setup (PRD 7.3 screen 22): a step-by-step walk through making a Stage Focus, adding PraiseLineup's
/// filter to it, and the Shortcuts automation that turns the Focus on when PraiseLineup opens. iOS gives an app no way to
/// do these steps itself.
struct StageFocusSetupScreen: View {
    @Environment(\.openURL) private var openURL
    private let state = StageFocusState.shared

    private func open(_ address: String) { if let url = URL(string: address) { openURL(url) } }

    private func step(_ number: Int, _ title: LocalizedStringKey, _ detail: LocalizedStringKey, button: String? = nil, action: (() -> Void)? = nil) -> some View
    {
        HStack(alignment: .top, spacing: PLSpace.s5) {
            Text("\(number)").plText(.headline, color: PLColor.textOnAccent).frame(width: 28, height: 28)
                .background(PLColor.accentFill, in: Circle()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: PLSpace.s3) {
                Text(title).plText(.headline)
                Text(detail).plText(.callout, color: PLColor.textSecondary)
                if let button, let action { PLButton(title: button, size: .md, action: action).padding(.top, PLSpace.s2) }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s5)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                PLListGroup(
                    footer:
                        "iOS does not let an app turn a Focus on by itself, so this takes one time of three steps. Stage mode works with no signal, and so does this."
                ) {
                    PLListRow(
                        icon: "moon-star", tile: .sky, title: state.isOn ? "Stage Focus is on" : "Stage Focus is off",
                        subtitle: state.isOn
                            ? "PraiseLineup hides new-post badges, and stage mode opens when you start it"
                            : "Turns on when you start it, or from step 3 when PraiseLineup opens"
                    )
                    .accessibilityIdentifier("stage-focus-status")
                }
                PLListGroup(header: "Set up", footer: "To undo it, delete the automation in Shortcuts. Turning Stage off in Control Center ends it for now.") {
                    step(
                        1, "Make a Stage Focus",
                        "In the Settings app, open Focus, tap +, choose Custom and name it Stage. Silence calls and notifications the way you want on stage.",
                        button: "Open Settings"
                    ) { open(UIApplication.openSettingsURLString) }
                    step(
                        2, "Add PraiseLineup's filter",
                        "In the Stage Focus, under Focus Filters, tap Add Filter, choose PraiseLineup, and switch Open stage mode and Hide feed badges on.")
                    step(
                        3, "Turn it on when PraiseLineup opens",
                        "In the Shortcuts app, open Automation, tap +, choose App, pick PraiseLineup and Is Opened, then add Set Focus, choose Stage and Turn On. Choose Run Immediately.",
                        button: "Open Shortcuts"
                    ) { open("shortcuts://") }
                }
            }
            .padding(.vertical, PLSpace.s4).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Stage Focus")
        .navigationBarTitleDisplayMode(.inline)
    }
}
