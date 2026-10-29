import SwiftUI

enum SettingsRoute: Hashable {
    case root, gallery, group(GalleryGroup)

    @ViewBuilder static func destination(_ route: SettingsRoute) -> some View {
        switch route {
        case .root: SettingsScreen()
        case .gallery: GalleryScreen()
        case .group(let g): GalleryGroupScreen(group: g)
        }
    }
}

struct SettingsScreen: View {
    @Environment(DisplaySettings.self) private var settings
    @Environment(ChurchStore.self) private var store
    /// A row that stands in until sign-in arrives (plan PRE-9): tapping it says so.
    @State private var comingWithSignIn: String?

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(spacing: 22) {
                PEListGroup {
                    PEListRow(title: store.me.name, subtitle: "\(SampleChurch.churchName) · \(store.me.roleLabel)")
                }
                PEListGroup(header: "My part", footer: "Sets what song screens and stage mode show you. Drums: tempo first, lyrics only. Vocals: lyrics only, bigger text.") {
                    PESegmentedControl(options: PEPart.allCases.map { PEOption(value: $0, label: $0.rawValue) }, selection: $settings.myPart, compact: true)
                        .padding(.horizontal, PESpace.s6).padding(.vertical, PESpace.s5)
                }
                PEListGroup(header: "Appearance", footer: "Stage mode stays dark unless you choose light.") {
                    PESegmentedControl(options: PEAppearance.allCases.map { PEOption(value: $0, label: $0.rawValue) }, selection: $settings.appearance, compact: true)
                        .padding(.horizontal, PESpace.s6).padding(.vertical, PESpace.s5)
                    VStack(alignment: .leading, spacing: PESpace.s4) {
                        HStack(spacing: PESpace.s5) {
                            PEIcon(name: "presentation", size: 17, color: .white).frame(width: 30, height: 30)
                                .background(PEColor.palette("night-600"), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Text("Stage mode").peText(.body)
                        }
                        PESegmentedControl(options: PEStageAppearance.allCases.map { PEOption(value: $0, label: $0.rawValue) }, selection: $settings.stageAppearance, compact: true)
                    }
                    .padding(.horizontal, PESpace.s6).padding(.vertical, PESpace.s5)
                    PEListRow(icon: "type", title: "Smallest text size", subtitle: "Charts never shrink below this") {
                        PEStepper(value: $settings.smallestTextSize, unit: "pt", range: DisplaySettings.minTextSize...DisplaySettings.maxTextSize, size: 32)
                    }
                }
                PEListGroup(header: "Sunday", footer: "Worship Focus, Calendar and notifications come with sign-in.") {
                    PEListRow(icon: "moon-star", iconBg: PEColor.palette("sky-500"), title: "Worship Focus setup", accessory: .chevron, action: { comingWithSignIn = "Worship Focus" })
                    PEListRow(icon: "calendar", iconBg: PEColor.palette("dawn-500"), title: "Add my services to Calendar") {
                        PESwitch(isOn: Binding(get: { false }, set: { _ in comingWithSignIn = "Calendar" }), label: "Add my services to Calendar")
                    }
                    PEListRow(icon: "bell", iconBg: PEColor.palette("red-500"), title: "Notifications", accessory: .chevron, action: { comingWithSignIn = "Notifications" })
                }
                PEListGroup(header: "Church", footer: "Handing over the church, contact and privacy, and deleting your account come with sign-in.") {
                    if store.isLeader {
                        PEListRow(title: "Hand the church to another member", accessory: .chevron, action: { comingWithSignIn = "Handing over the church" })
                    }
                    PEListRow(title: "Contact and privacy", accessory: .chevron, action: { comingWithSignIn = "Contact and privacy" })
                    PEListRow(title: "Delete my account", destructive: true, action: { comingWithSignIn = "Deleting your account" })
                }
                PEListGroup(header: "About") {
                    NavigationLink(value: SettingsRoute.gallery) {
                        PEListRow(icon: "music-2", iconBg: PEColor.palette("dawn-500"), title: "Design system", subtitle: "Every component, light and dark", accessory: .chevron)
                    }
                    .buttonStyle(PERowPressStyle())
                }
            }
            .padding(.vertical, PESpace.s4).padding(.bottom, PESpace.s9)
        }
        .background(PEColor.bgApp)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .alert("Comes with sign-in", isPresented: Binding(get: { comingWithSignIn != nil }, set: { if !$0 { comingWithSignIn = nil } }), presenting: comingWithSignIn) { _ in
            Button("OK") {}
        } message: { item in
            Text("\(item) arrives with sign-in. Until then the app runs with the sample church on this device.")
        }
    }
}
