import Domain
import SwiftUI

/// Icon and color (PLS-89): this person's own icon and colour for one group. Save keeps the pick, Cancel changes nothing.
/// Other members of the group keep their own look.
struct GroupLookSheet: View {
    let groupID: UUID
    var onClose: () -> Void

    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @State private var draft = GroupLook(icon: .church, color: .green)
    @State private var loaded = false

    private var name: String { store.groups.first { $0.id == groupID }?.church.name ?? store.churchName }
    private let columns = [GridItem(.adaptive(minimum: 48), spacing: PLSpace.s4)]

    var body: some View {
        PLSheetContent(title: "Icon and color", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                preview
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    Text("Color").plText(.headline)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: PLSpace.s4) {
                        ForEach(GroupColor.allCases, id: \.self) { color in
                            Button {
                                draft.color = color
                            } label: {
                                Circle().fill(color.solid).frame(width: 40, height: 40)
                                    .overlay { if draft.color == color { PLIcon(name: "check", size: 17, color: color.glyph) } }
                                    .overlay { if draft.color == color { Circle().strokeBorder(PLColor.textPrimary, lineWidth: 2).padding(-4) } }
                                    .frame(width: 48, height: 48)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(color.title)
                            .accessibilityAddTraits(draft.color == color ? .isSelected : [])
                            .accessibilityIdentifier("look-color-\(color.rawValue)")
                        }
                    }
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
                Text("Only you see this look, on your iPhone and iPad. Other people in \(name) keep their own.").plText(.footnote, color: PLColor.textSecondary)
                if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger) }
            }
        } footer: {
            VStack(spacing: PLSpace.s3) {
                PLButton(title: "Save", size: .lg, full: true) {
                    Task { if await account.setLook(draft, for: groupID) { onClose() } }
                }
                .disabled(account.busy)
                .accessibilityIdentifier("look-save")
                PLButton(title: "Cancel", variant: .plain, full: true, action: onClose)
                    .accessibilityIdentifier("look-cancel")
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            draft = store.look(of: groupID)
            account.failure = nil
        }
    }

    /// How the group reads with this pick: the tile with its name, and its tag.
    private var preview: some View {
        HStack(spacing: PLSpace.s5) {
            PLGroupMark(look: draft, size: 44)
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
