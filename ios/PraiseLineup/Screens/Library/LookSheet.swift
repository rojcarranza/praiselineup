import Domain
import SwiftUI

/// What the Icon and color sheet changes: a group's look, or one of the three libraries that are no group's.
enum LookTarget: Hashable, Identifiable {
    case group(UUID)
    case library(LookLibrary)
    var id: Self { self }

    var draftKey: DraftKey {
        switch self {
        case .group(let id): DraftKey(.form("look"), in: id)
        case .library(let library): DraftKey(.form("look of \(library)"))
        }
    }
}

extension LibraryEntry {
    var lookTarget: LookTarget {
        switch kind {
        case .group(let id): .group(id)
        case .mine: .library(.mine)
        case .catalog: .library(.catalog)
        case .songbook: .library(.songbook)
        }
    }
}

extension Store {
    /// The look the sheet opens with. A library nobody changed opens with the icon and colour that stand for its original look.
    func sheetLook(of target: LookTarget) -> GroupLook {
        switch target {
        case .group(let id): look(of: id)
        case .library(let library): pickedLook(of: library) ?? library.originalLook
        }
    }

    /// What the group or library is called; nil once this person is not in the group.
    func name(of target: LookTarget) -> String? {
        switch target {
        case .group(let id): groups.first { $0.id == id }?.church.name
        case .library: libraryEntries.first { $0.lookTarget == target }?.name
        }
    }

    /// The names of the other libraries that wear this colour, in the order Library lists them.
    func names(wearing color: LookColor, besides target: LookTarget) -> [String] {
        libraryEntries.filter { $0.lookTarget != target && sheetLook(of: $0.lookTarget).color == color }.map(\.name)
    }

    /// The line under the colours. An original colour, such as the Catalog's night, can be outside the nine too, but nobody picked it, so
    /// nothing is said about a shift.
    func colorNote(for color: LookColor, of target: LookTarget) -> String {
        var isOwnPick = false
        if case .custom = color { isOwnPick = true }
        if case .library(let library) = target, library.originalLook.color == color { isOwnPick = false }
        let shift = isOwnPick ? String(localized: "The app darkens or lightens your color so the icon stays readable.") : nil
        let names = names(wearing: color, besides: target)
        let wearers =
            switch names.count {
            case 0: isOwnPick ? nil : String(localized: "No other library wears this color.")
            case 1: String(localized: "\(names[0]) wears this color too.")
            default: String(localized: "\(names.formatted(.list(type: .and))) wear this color too.")
            }
        return [wearers, shift].compactMap(\.self).joined(separator: " ")
    }
}

/// Icon and color (PLS-89, issue #1270): this person's own icon and colour for one group or library. Save keeps the pick, Cancel changes nothing.
/// Other members of a group keep their own look.
struct LookSheet: View {
    let target: LookTarget
    var onClose: () -> Void

    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(\.plSheetLock) private var outerLock
    @Drafted private var draft: GroupLook
    @State private var pickingColor = false
    /// What the group or library was called when the sheet opened, for when it is gone from the store.
    @State private var nameAtOpen: String

    init(target: LookTarget, store: Store, onClose: @escaping () -> Void) {
        self.target = target
        self.onClose = onClose
        _draft = Drafted(wrappedValue: store.sheetLook(of: target), "look")
        _nameAtOpen = State(initialValue: store.name(of: target) ?? "")
    }

    private let columns = [GridItem(.adaptive(minimum: 48), spacing: PLSpace.s4)]

    private var library: LookLibrary? { if case .library(let library) = target { library } else { nil } }
    /// The draft is the library's original look, which is kept as no look at all.
    private var isOriginal: Bool { library.map { draft == $0.originalLook } ?? false }

    private var name: String { store.name(of: target) ?? nameAtOpen }

    /// A group's look is kept on this person's place in it, so it cannot be saved once they are not in the group. The group need not be the
    /// open one.
    private var lock: String? { outerLock ?? (library == nil && store.name(of: target) == nil ? FormGroup.lost(name) : nil) }

    var body: some View {
        PLSheetContent(title: "Icon and color", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                preview
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    Text("Color").plText(.headline)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: PLSpace.s4) {
                        ForEach(GroupColor.allCases, id: \.self) { color in
                            swatch(color.solid, check: draft.color == .named(color) ? color.glyph : nil, label: color.title) { draft.color = .named(color) }
                                .accessibilityIdentifier("look-color-\(color.rawValue)")
                        }
                        anyColor
                    }
                    Text(store.colorNote(for: draft.color, of: target))
                        .plText(.footnote, color: PLColor.textSecondary)
                        .accessibilityIdentifier("look-color-note")
                }
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    Text("Icon").plText(.headline)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: PLSpace.s4) {
                        ForEach(GroupIcon.allCases, id: \.self) { icon in
                            Button {
                                draft.icon = icon
                            } label: {
                                PLGroupGlyph(icon: icon, size: 22, color: draft.icon == icon ? draft.color.glyph : PLColor.textPrimary)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        draft.icon == icon ? draft.color.solid : PLColor.surfaceSunken,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                    .frame(width: 48, height: 48)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(icon.title)
                            .accessibilityAddTraits(draft.icon == icon ? .isSelected : [])
                            .accessibilityIdentifier("look-icon-\(icon.rawValue)")
                        }
                    }
                }
                who.plText(.footnote, color: PLColor.textSecondary)
            }
        } footer: {
            VStack(spacing: PLSpace.s3) {
                // Only a group's save can fail. The reason stands outside the scrolling part, which the icons fill on an iPad.
                if let failure = account.failure {
                    Text(failure).plText(.subhead, color: PLColor.danger).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("look-failure")
                }
                PLButton(title: "Save", size: .lg, full: true, action: save)
                    .disabled(library == nil && account.busy)
                    .accessibilityIdentifier("look-save")
                PLButton(title: "Cancel", variant: .plain, full: true, action: onClose)
                    .accessibilityIdentifier("look-cancel")
                if let library, !isOriginal {
                    PLButton(title: "Use the original look", variant: .plain, full: true) { draft = library.originalLook }
                        .accessibilityIdentifier("look-original")
                }
            }
        }
        .environment(\.plSheetLock, lock)
        .onAppear { account.failure = nil }
        .background { SystemColorPicker(isPresented: $pickingColor, color: draft.color.solid) { draft.color = .custom($0) } }
    }

    private func save() {
        switch target {
        case .group(let id): Task { if await account.setLook(draft, for: id) { onClose() } }
        case .library(let library):
            // Kept on this device at once; the server hears it when it can, so the sheet has nothing to wait for.
            Task { await account.setLibraryLook(isOriginal ? nil : draft, for: library) }
            onClose()
        }
    }

    /// One round button of the colour grid; `check` is its tick's colour while it is the pick.
    private func swatch(_ fill: some ShapeStyle, check: Color?, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(fill).frame(width: 40, height: 40)
                .overlay { if let check { PLIcon(name: "check", size: 17, color: check) } }
                .overlay { if check != nil { Circle().strokeBorder(PLColor.textPrimary, lineWidth: 2).padding(-4) } }
                .frame(width: 48, height: 48)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(check == nil ? [] : .isSelected)
    }

    /// The last swatch opens the system's colour picker. Until a colour of their own is picked it shows the colours in a ring.
    @ViewBuilder private var anyColor: some View {
        let label = String(localized: "Any color")
        let open = { pickingColor = true }
        Group {
            if case .custom = draft.color {
                swatch(draft.color.solid, check: draft.color.glyph, label: label, action: open)
            } else {
                let ring: [GroupColor] = [.berry, .gold, .green, .teal, .sky, .indigo, .violet, .berry]
                swatch(AngularGradient(colors: ring.map(\.solid), center: .center), check: nil, label: label, action: open)
            }
        }
        .accessibilityIdentifier("look-color-any")
    }

    private var who: Text {
        switch target {
        case .group: Text("Only you see this look, on your iPhone and iPad. Other people in \(name) keep their own.")
        case .library: Text("Only you see this look, on your iPhone and iPad.")
        }
    }

    /// How the library reads with this pick: the tile with its name, and its tag.
    private var preview: some View {
        HStack(spacing: PLSpace.s5) {
            PLLibraryTile(mark: PLLibraryMark(name: name, drawing: isOriginal ? library?.original ?? .group(draft) : .group(draft)), size: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: PLSpace.s2) {
                Text(name).plText(.headline)
                PLGroupTag(look: draft, name: name)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("look-preview")
    }
}

/// The system's colour picker, without see-through colours, which no tile can wear. UIKit presents it: inside a SwiftUI sheet it has no Close button.
private struct SystemColorPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let color: Color
    var onPick: (CustomLookColor) -> Void

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil else { return }
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.selectedColor = UIColor(color)
        picker.delegate = context.coordinator
        host.present(picker, animated: true)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        var parent: SystemColorPicker

        init(parent: SystemColorPicker) { self.parent = parent }

        func colorPickerViewController(_ picker: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            parent.onPick(CustomLookColor(color))
        }

        func colorPickerViewControllerDidFinish(_ picker: UIColorPickerViewController) { parent.isPresented = false }
    }
}
