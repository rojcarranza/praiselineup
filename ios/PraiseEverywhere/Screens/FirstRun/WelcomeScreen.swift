import SwiftUI

enum FirstRunStep: Hashable { case welcome, join }

/// First run (PRD 7.3 screens 1 to 3, design WelcomeScreen). Stand-ins until sign-in arrives (plan PRE-9): Sign in
/// with Apple goes on to Join; any 6-character code joins the sample church as Daniel Bakker, a member; Create a
/// church makes you Anna Visser, its leader. Either way you land on This Sunday.
struct WelcomeScreen: View {
    @State var step: FirstRunStep = .welcome
    let onDone: (Identity) -> Void
    @State private var code = ""
    @State private var ofAge = true
    @FocusState private var codeFocused: Bool

    var body: some View {
        switch step {
        case .welcome: welcome
        case .join: join
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("LogoReversed").resizable().scaledToFit().frame(width: 200).padding(.leading, -10)
                .accessibilityLabel("Praise Everywhere")
            Text("Practise this Sunday's lineup, together.").font(PEFont.display(PEText.displayXL.token.size, relativeTo: .largeTitle)).tracking(-0.6)
                .foregroundStyle(PEColor.palette("linen-50")).padding(.top, 28).accessibilityAddTraits(.isHeader)
            Text("Charts in your key, a click at the team's tempo, and a stage view that works without Wi-Fi.")
                .peText(.callout, color: PEColor.palette("green-200")).padding(.top, 14)
            Spacer(minLength: PESpace.s8)
            VStack(spacing: 10) {
                Button { step = .join } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "apple.logo").font(.system(size: 20, weight: .semibold))
                        Text("Sign in with Apple").font(PEFont.sans(600, 17, relativeTo: .body))
                    }
                    .foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 56).background(.white, in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(PEPressStyle(dims: false))
                Button { onDone(.leader) } label: {
                    Text("Create a church instead").font(PEFont.sans(600, 16, relativeTo: .callout)).foregroundStyle(PEColor.palette("sprout-300"))
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PEPressStyle())
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 28).padding(.top, 72).padding(.bottom, PESpace.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PEColor.palette("green-800"))
        .environment(\.colorScheme, .dark)
    }

    private var join: some View {
        // The Join button sits at the bottom as designed and stays above the keyboard (the design's column fits a mock
        // without one); the rest of the page scrolls under it, so nothing hides behind the keyboard on a short screen.
        ScrollView {
            joinColumn
                .frame(maxWidth: 560).padding(.horizontal, 24).padding(.top, 60)
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            PEButton(title: "Join", size: .lg, full: true) { onDone(.member) }
                .disabled(!InviteCode.isComplete(code) || !ofAge)
                .frame(maxWidth: 560).padding(.horizontal, 24).padding(.top, PESpace.s6).padding(.bottom, PESpace.s8)
                .frame(maxWidth: .infinity)
                .background(PEColor.bgApp)
        }
        .background(PEColor.bgApp)
        .onAppear { codeFocused = true }
    }

    private var joinColumn: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button { step = .welcome } label: {
                HStack(spacing: 2) { PEIcon(name: "chevron-left", size: 22, color: PEColor.accent); Text("Back").peText(.body, color: PEColor.accent) }
                    .frame(minHeight: PELayout.hitMin).contentShape(Rectangle())
            }
            .buttonStyle(PEPressStyle())
            Text("Join your team").peText(.displayL).accessibilityAddTraits(.isHeader)
            Text("Enter the 6-character code your leader sent, or tap their invite link.").peText(.callout, color: PEColor.textSecondary)
                // Keeps both lines when the keyboard takes the page's height.
                .fixedSize(horizontal: false, vertical: true)
            PETextField(label: "Invite code", placeholder: SampleTeam.inviteCode, text: $code, mono: true)
                .focused($codeFocused)
                .textInputAutocapitalization(.characters).autocorrectionDisabled().keyboardType(.asciiCapable)
                .accessibilityIdentifier("invite-code")
                // Formatting in a separate pass, not in the binding's setter, is what the text field redraws.
                .onChange(of: code) { _, typed in let shaped = InviteCode.format(typed); if shaped != typed { code = shaped } }
                // The keyboard's return key joins too, so nobody has to find the button under the keyboard.
                .submitLabel(.join).onSubmit { if InviteCode.isComplete(code) && ofAge { onDone(.member) } }
            if InviteCode.isComplete(code) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(SampleChurch.churchName) · \(SampleChurch.teamName)").peText(.headline)
                    Button { ofAge.toggle() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: ofAge ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(ofAge ? PEColor.accent : PEColor.textTertiary)
                            Text("I am 16 or older").peText(.subhead)
                        }
                        .frame(minHeight: PELayout.hitMin).contentShape(Rectangle())
                    }
                    .buttonStyle(PEPressStyle(dims: false))
                    .accessibilityAddTraits(ofAge ? .isSelected : [])
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.card, style: .continuous)).peShadow(.xs)
            }
        }
    }
}
