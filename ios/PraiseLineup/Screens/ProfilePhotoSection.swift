import Domain
import PhotosUI
import SwiftUI

/// Profile > the photo (PLS-569): Choose photo opens the system picker, which hands over only the picture picked and asks for no
/// permission; the person frames it inside a circle; Use photo sends it. Remove photo shows while there is one.
struct ProfilePhotoSection: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @State private var choosing = false
    @State private var item: PhotosPickerItem?
    @State private var framing: PickedPhoto?
    @State private var unreadable = false

    private var hasPhoto: Bool { store.account?.user.photoVersion != nil }

    var body: some View {
        VStack(spacing: PLSpace.s5) {
            PLAvatar(name: store.me.name, userID: store.account?.user.id, size: 96)
                .accessibilityIdentifier("profile-avatar")
            HStack(spacing: PLSpace.s4) {
                PLButton(title: hasPhoto ? "Change photo" : "Choose photo", variant: .tinted, size: .md) { choosing = true }
                    .accessibilityIdentifier("choose-profile-photo")
                if hasPhoto {
                    PLButton(title: "Remove photo", variant: .secondary, size: .md) { Task { await account.removePhoto() } }
                        .disabled(account.busy)
                        .accessibilityIdentifier("remove-profile-photo")
                }
            }
            if unreadable { Text("That picture could not be opened. Choose another.").plText(.subhead, color: PLColor.danger) }
        }
        .frame(maxWidth: .infinity)
        .photosPicker(isPresented: $choosing, selection: $item, matching: .images)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            item = nil
            unreadable = false
            Task {
                if let data = try? await picked.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    account.failure = nil
                    framing = PickedPhoto(image: image)
                } else {
                    unreadable = true
                }
            }
        }
        .plForm(
            item: $framing, draft: { DraftKey(.form("photo \($0.id)")) }, detent: .large, smokeItems: [PickedPhoto(image: UIImage(systemName: "person")!)],
            content: { FramePhotoSheet(image: $0.image, close: $1) })
    }

    /// A picture picked from the library, waiting to be framed.
    struct PickedPhoto: Identifiable {
        let id = UUID()
        let image: UIImage
    }
}

/// Move and scale the picture inside a circle; Use photo sends the square the circle sits in.
private struct FramePhotoSheet: View {
    let image: UIImage
    let close: () -> Void
    @Environment(AccountModel.self) private var account
    /// The picture is work from the start: once this closes it has to be picked again.
    @Drafted("frame", isWork: { _ in true }) private var base = ProfilePhotoCrop.Frame()
    @GestureState private var drag: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1

    /// The square the picture is framed in, in points: the circle is inscribed in it.
    private static let square: CGFloat = 280

    private var frame: ProfilePhotoCrop.Frame {
        ProfilePhotoCrop.Frame(zoom: base.zoom * pinch, offset: CGSize(width: base.offset.width + drag.width, height: base.offset.height + drag.height))
            .clamped(imageSize: image.size, square: Self.square)
    }

    var body: some View {
        PLSheetContent(title: "Move and scale", onClose: close) {
            VStack(spacing: PLSpace.s5) {
                Text("Drag the picture and pinch to zoom. The circle is what others see.").plText(.callout, color: PLColor.textSecondary)
                cropper.frame(maxWidth: .infinity)
                if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger).accessibilityIdentifier("profile-photo-failure") }
            }
        } footer: {
            PLButton(title: "Use photo", size: .lg, full: true, action: use)
                .disabled(account.busy)
                .accessibilityIdentifier("use-profile-photo")
        }
        .onAppear { base = base }
    }

    private var cropper: some View {
        let shown = ProfilePhotoCrop.Frame.shownSize(image.size, square: Self.square, zoom: frame.zoom)
        return Image(uiImage: image)
            .resizable()
            .frame(width: shown.width, height: shown.height)
            .offset(frame.offset)
            .frame(width: Self.square, height: Self.square)
            .clipped()
            .overlay {
                // The picture dims outside the circle.
                Rectangle().fill(.black.opacity(0.45))
                    .mask(Rectangle().overlay(Circle().padding(2).blendMode(.destinationOut)).compositingGroup())
                    .allowsHitTesting(false)
                Circle().strokeBorder(.white.opacity(0.9), lineWidth: 2).padding(2).allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .updating($drag) { value, state, _ in state = value.translation }
                    .onEnded { value in
                        base = ProfilePhotoCrop.Frame(
                            zoom: base.zoom,
                            offset: CGSize(width: base.offset.width + value.translation.width, height: base.offset.height + value.translation.height)
                        ).clamped(imageSize: image.size, square: Self.square)
                    }
                    .simultaneously(
                        with: MagnifyGesture()
                            .updating($pinch) { value, state, _ in state = value.magnification }
                            .onEnded { value in
                                base = ProfilePhotoCrop.Frame(zoom: base.zoom * value.magnification, offset: base.offset).clamped(
                                    imageSize: image.size, square: Self.square)
                            })
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your photo, framed in a circle")
            .accessibilityHint("Use photo sends it as it is shown")
            .accessibilityIdentifier("frame-profile-photo")
    }

    private func use() {
        guard let jpeg = ProfilePhotoCrop.upload(image, frame: frame, square: Self.square) else {
            account.failure = String(localized: "That picture could not be made small enough. Choose another.")
            return
        }
        Task { if await account.setPhoto(jpeg) { close() } }
    }
}
