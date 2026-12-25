import Domain
import SwiftUI
import UIKit

/// The Join page's Invite code box. It takes the code's shape (capitals and the hyphen) inside the keystroke, in UIKit's
/// delegate call: a SwiftUI `TextField` can only be rewritten in a later pass, and a key that arrives during that pass is
/// lost ("rvs4k2" came out as "RS4-K2", PREB-21).
struct InviteCodeField: View {
    @Binding var code: String
    @Binding var focused: Bool
    let onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Text("Invite code").plText(.footnote, color: PLColor.textSecondary)
            CodeInput(code: $code, focused: $focused, onSubmit: onSubmit)
                .modifier(PLFieldBox(focused: focused) { focused = true })
        }
    }
}

private struct CodeInput: UIViewRepresentable {
    @Binding var code: String
    @Binding var focused: Bool
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.placeholder = "RVS-4K2"
        field.accessibilityIdentifier = "invite-code"
        let mono = PLText.mono.token
        let face =
            UIFont(name: PLFont.faceName(family: mono.family, weight: mono.weight), size: mono.size)
            ?? .monospacedSystemFont(ofSize: mono.size, weight: .medium)
        field.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: face)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = PLColor.uiColor("text-primary")
        field.autocapitalizationType = .allCharacters
        field.autocorrectionType = .no
        field.keyboardType = .asciiCapable
        field.returnKeyType = .join
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if field.text != code { field.text = code }
        if focused, !field.isFirstResponder { DispatchQueue.main.async { field.becomeFirstResponder() } }
        if !focused, field.isFirstResponder { DispatchQueue.main.async { field.resignFirstResponder() } }
    }

    /// The whole 44 pt box is the field's own target (the accessibility audit measures the field, not the box around it).
    func sizeThatFits(_ proposal: ProposedViewSize, uiView field: UITextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? field.intrinsicContentSize.width, height: max(field.intrinsicContentSize.height, PLLayout.hitMin))
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: CodeInput
        init(_ parent: CodeInput) { self.parent = parent }

        func textField(_ field: UITextField, shouldChangeCharactersInRanges ranges: [NSValue], replacementString typed: String) -> Bool {
            let edit = InviteCode.edit(field.text ?? "", replacing: ranges.map(\.rangeValue), with: typed)
            field.text = edit.text
            if let caret = field.position(from: field.beginningOfDocument, offset: edit.caret) {
                field.selectedTextRange = field.textRange(from: caret, to: caret)
            }
            parent.code = edit.text
            return false
        }

        func textFieldDidBeginEditing(_ field: UITextField) { parent.focused = true }
        func textFieldDidEndEditing(_ field: UITextField) { parent.focused = false }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            parent.onSubmit()
            return false
        }
    }
}
