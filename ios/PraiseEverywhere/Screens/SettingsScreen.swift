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

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(spacing: 22) {
                PEListGroup {
                    PEListRow(title: store.me.name, subtitle: "\(SampleChurch.churchName) · \(store.me.role)")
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
    }
}
