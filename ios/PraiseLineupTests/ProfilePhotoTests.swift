import ImageIO
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (PLS-569 piece 3, the captain's ask "introduce profile to edit their name and photos"): a person picks a photo, frames it, and
/// it goes to the server as the one picture the server accepts (a square JPEG of 512 x 512 pixels or less, at most 150 KB, no place or
/// camera details); teammates' pictures show in place of initials, are downloaded once per version, are kept for offline and are erased
/// at sign-out and account deletion. The server is replaced by canned answers in the shapes of the real one.
@MainActor
final class ProfilePhotoTests: XCTestCase {
    private var dir: URL!
    private let me = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"
    private let ruth = "5A5A5A5A-4019-42AF-B2B2-5CA463ED2D9A"
    private let sam = "6B6B6B6B-4019-42AF-B2B2-5CA463ED2D9A"
    private let newLife = "A70D0099-4019-42AF-B2B2-5CA463ED2D9A"
    private let team = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let band = "B4B4B4B4-4019-42AF-B2B2-5CA463ED2D9A"
    private let bandTeam = "C5C5C5C5-C4FA-45E4-A5F3-32083E14130E"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-photo-\(UUID().uuidString)", isDirectory: true)
        SyncStub.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    // MARK: The picture that is sent

    /// A detailed 3000 x 2000 picture, the size of a phone's photo, so the size limit is really tested.
    private func photo(width: Int = 3000, height: Int = 2000) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var seed: UInt64 = 42
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            for _ in 0..<6000 {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let r = CGFloat((seed >> 16) & 0xFF) / 255
                let g = CGFloat((seed >> 24) & 0xFF) / 255
                let b = CGFloat((seed >> 32) & 0xFF) / 255
                UIColor(red: r, green: g, blue: b, alpha: 1).setFill()
                let x = Int((seed >> 40) % UInt64(width))
                let y = Int((seed >> 8) % UInt64(height))
                context.fill(CGRect(x: x, y: y, width: 40 + Int(seed % 60), height: 40 + Int((seed >> 4) % 60)))
            }
        }
    }

    /// The marker segments of a JPEG, the way the server reads them: (marker, body).
    private func segments(_ jpeg: Data) -> [(marker: UInt8, body: [UInt8])] {
        let bytes = [UInt8](jpeg)
        var out: [(UInt8, [UInt8])] = []
        var i = 2
        while i + 3 < bytes.count, bytes[i] == 0xFF {
            let marker = bytes[i + 1]
            if marker == 0xDA || marker == 0xD9 { break }
            let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            out.append((marker, Array(bytes[(i + 4)..<min(bytes.count, i + 2 + length)])))
            i += 2 + length
        }
        return out
    }

    func testTheFramedPhotoIsASquareJPEGOf512PixelsUnder150KBWithNoMetadata() throws {
        let image = photo()
        let frame = ProfilePhotoCrop.Frame(zoom: 1.6, offset: CGSize(width: 30, height: -20))
        let jpeg = try XCTUnwrap(ProfilePhotoCrop.upload(image, frame: frame, square: 280))

        XCTAssertLessThanOrEqual(jpeg.count, 150 * 1024)
        XCTAssertEqual([UInt8](jpeg.prefix(2)), [0xFF, 0xD8], "a JPEG")
        let source = try XCTUnwrap(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let size = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        XCTAssertEqual(size[kCGImagePropertyPixelWidth] as? Int, 512)
        XCTAssertEqual(size[kCGImagePropertyPixelHeight] as? Int, 512)
        // The server refuses every segment that can carry the place or the camera: only the JFIF header, a colour profile and Adobe's tag may stay.
        for (marker, body) in segments(jpeg) {
            switch marker {
            case 0xE0, 0xEE: break
            case 0xE2: XCTAssertEqual(Array(body.prefix(11)), Array("ICC_PROFILE".utf8), "only a colour profile")
            case 0xE1, 0xE3...0xED, 0xEF, 0xFE: XCTFail("segment \(String(marker, radix: 16)) can carry the place or the camera")
            default: break
            }
        }
        XCTAssertNil((size[kCGImagePropertyGPSDictionary]), "no location")
        XCTAssertNil((size[kCGImagePropertyExifDictionary]), "no camera details")
    }

    func testTheFrameCannotLeaveAnEdgeOfThePictureInsideTheCircle() {
        let wide = CGSize(width: 3000, height: 2000)
        // Dragged far to the right and zoomed out below 1: held to the picture covering the square.
        let frame = ProfilePhotoCrop.Frame(zoom: 0.3, offset: CGSize(width: 900, height: 900)).clamped(imageSize: wide, square: 280)
        XCTAssertEqual(frame.zoom, 1)
        // At zoom 1 a 3:2 picture fills the height, so it can move sideways by half of what sticks out, and not up or down.
        XCTAssertEqual(frame.offset.width, (280 * 1.5 - 280) / 2, accuracy: 0.001)
        XCTAssertEqual(frame.offset.height, 0)
        XCTAssertEqual(ProfilePhotoCrop.Frame(zoom: 99).clamped(imageSize: wide, square: 280).zoom, ProfilePhotoCrop.Frame.maxZoom)
    }

    func testTheCircleShowsTheMiddleOfAPictureWhenNothingWasMoved() throws {
        // Left half red, right half blue; the circle's middle sits on the seam, so the left of the result is red and the right blue.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 200), format: format).image { _ in
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 200, height: 200))
            UIColor.blue.setFill()
            UIRectFill(CGRect(x: 200, y: 0, width: 200, height: 200))
        }
        let out = ProfilePhotoCrop.render(image, frame: .init(), square: 280)
        XCTAssertEqual(out.size, CGSize(width: 512, height: 512))
        func pixel(_ x: Int, _ y: Int) -> (r: UInt8, b: UInt8) {
            var rgba = [UInt8](repeating: 0, count: 4)
            let context = CGContext(
                data: &rgba, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(out.cgImage!, in: CGRect(x: -x, y: -(511 - y), width: 512, height: 512))
            return (rgba[0], rgba[2])
        }
        XCTAssertGreaterThan(pixel(60, 256).r, 200)
        XCTAssertGreaterThan(pixel(450, 256).b, 200)
    }

    // MARK: Sending, showing and keeping

    private func member(_ id: String, _ name: String, photo: Int? = nil) -> String {
        let version = photo.map { #","photoVersion":\#($0)"# } ?? ""
        return #"{"teamIDs":["\#(team)"],"role":"member","displayName":"\#(name)","userID":"\#(id)","part":null\#(version)}"#
    }

    private func stubServer(members: [String]) {
        let user = #"{"ageConfirmed16":true,"displayName":"Roj Carranza","id":"\#(me)"}"#
        SyncStub.routes = [
            "POST auth/test": { _ in (200, #"{"user":\#(user),"token":"tok"}"#) },
            "GET churches": { _ in (200, #"[{"name":"New Life","id":"\#(self.newLife)","role":"leader","country":"NL","kind":"church"}]"#) },
            "GET churches/\(newLife)": { _ in (200, #"{"name":"New Life","id":"\#(self.newLife)","role":"leader","country":"NL","kind":"church"}"#) },
            "GET churches/\(newLife)/members": { _ in (200, "[\(members.joined(separator: ","))]") },
            "GET churches/\(newLife)/teams": { _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)"],"id":"\#(self.team)"}]"#) },
            "GET churches/\(newLife)/invites": { _ in (200, "[]") },
            "POST churches/\(newLife)/invites": { _ in
                (200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(self.team)"}"#)
            },
        ]
    }

    private func model() -> (AccountModel, ChurchStore) {
        let store = ChurchStore(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config),
            photosDirectory: dir.appendingPathComponent("photos", isDirectory: true))
        return (account, store)
    }

    private func jpeg(_ color: UIColor, side: Int = 64) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            color.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: side, height: side))
        }.jpegData(compressionQuality: 0.8)!
    }

    func testChoosingAPhotoSendsTheJPEGAndKeepsItAtTheVersionTheServerGave() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen")])
        let sent = jpeg(.green)
        SyncStub.routes["PUT me/photo"] = { _ in (200, #"{"ageConfirmed16":true,"displayName":"Roj Carranza","id":"\#(self.me)","photoVersion":7}"#) }
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        XCTAssertNil(account.photos.image(of: UUID(uuidString: me)!))

        let done = await account.setPhoto(sent)

        XCTAssertTrue(done, account.failure ?? "")
        let call = try XCTUnwrap(SyncStub.log.last { $0.key == "PUT me/photo" })
        XCTAssertEqual(call.body, sent, "the picture itself is the body")
        XCTAssertEqual(store.account?.user.photoVersion, 7)
        XCTAssertEqual(store.account?.members.first { $0.userID.uuidString == me }?.photoVersion, 7, "the person's own entry on the list follows")
        XCTAssertNotNil(account.photos.image(of: UUID(uuidString: me)!), "shows with no download")
        XCTAssertFalse(SyncStub.log.contains { $0.key == "GET me/photo" })
    }

    func testAPhotoTheServerRefusesIsNotKeptAndSaysWhy() async {
        stubServer(members: [member(me, "Roj Carranza")])
        SyncStub.routes["PUT me/photo"] = { _ in (413, #"{"error":true,"reason":"The picture is larger than 150 KB"}"#) }
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()

        let done = await account.setPhoto(jpeg(.green))

        XCTAssertFalse(done)
        XCTAssertEqual(account.failure, "The picture is larger than 150 KB")
        XCTAssertNil(store.account?.user.photoVersion)
    }

    func testAPhotoWithNoConnectionChangesNothing() async {
        stubServer(members: [member(me, "Roj Carranza")])
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        SyncStub.offline = true

        let done = await account.setPhoto(jpeg(.green))

        XCTAssertFalse(done)
        XCTAssertNotNil(account.failure)
        XCTAssertNil(store.account?.user.photoVersion)
    }

    func testRemovingMyPhotoGoesBackToInitials() async throws {
        stubServer(members: [member(me, "Roj Carranza", photo: 3)])
        SyncStub.routes["PUT me/photo"] = { _ in (200, #"{"ageConfirmed16":true,"displayName":"Roj Carranza","id":"\#(self.me)","photoVersion":3}"#) }
        SyncStub.routes["DELETE me/photo"] = { _ in (204, "") }
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        await account.setPhoto(jpeg(.green))
        let myID = UUID(uuidString: me)!
        XCTAssertNotNil(account.photos.image(of: myID))

        let done = await account.removePhoto()

        XCTAssertTrue(done, account.failure ?? "")
        XCTAssertNil(store.account?.user.photoVersion)
        XCTAssertNil(store.account?.members.first { $0.userID == myID }?.photoVersion)
        XCTAssertNil(account.photos.image(of: myID))
    }

    func testATeammatesPhotoIsDownloadedOncePerVersionAndKeptForOffline() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2), member(sam, "Sam Mulder")])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()

        XCTAssertNotNil(account.photos.image(named: "Ruth Jansen"))
        XCTAssertNil(account.photos.image(named: "Sam Mulder"), "a member with no photo keeps initials")
        XCTAssertNil(account.photos.image(named: "Nobody Known"), "a name that matches no member keeps initials")
        let downloads = { SyncStub.log.filter { $0.key.hasSuffix("/photo") }.count }
        XCTAssertEqual(downloads(), 1)
        await account.refreshMembers()
        await account.photos.downloaded()
        XCTAssertEqual(downloads(), 1, "the same version is not downloaded again")

        SyncStub.offline = true
        let again = ProfilePhotos(store: store, client: account.api, directory: dir.appendingPathComponent("photos", isDirectory: true))
        XCTAssertNotNil(again.image(named: "Ruth Jansen"), "a new launch shows the kept photo with no connection")
    }

    func testANewVersionIsDownloadedAndTheOldFileLeaves() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        let (account, _) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        SyncStub.routes["GET churches/\(newLife)/members"] = { _ in
            (200, "[\(self.member(self.me, "Roj Carranza")),\(self.member(self.ruth, "Ruth Jansen", photo: 3))]")
        }

        await account.refreshMembers()

        await account.photos.downloaded()

        XCTAssertEqual(SyncStub.log.filter { $0.key.hasSuffix("/photo") }.count, 2)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("photos").path)
        XCTAssertEqual(files, ["\(ruth)-3.jpg"])
    }

    /// Intent (PLS-610): the held picture shows while a newer version downloads.
    func testTheHeldPictureShowsWhileANewerVersionDownloads() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        let (account, _) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        SyncStub.routes["GET churches/\(newLife)/members"] = { _ in
            (200, "[\(self.member(self.me, "Roj Carranza")),\(self.member(self.ruth, "Ruth Jansen", photo: 3))]")
        }
        SyncStub.offline = true

        await account.refreshMembers()
        await account.photos.downloaded()

        XCTAssertNil(account.photos.image(of: UUID(uuidString: ruth)!, version: 3), "version 3 is not here yet")
        XCTAssertNotNil(account.photos.image(of: UUID(uuidString: ruth)!), "the version 2 picture stays, not initials")
    }

    /// Intent (PLS-610): the download pass forgets the file of a member who left.
    func testAMemberWhoLeftLosesTheirKeptPicture() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        let (account, _) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        SyncStub.routes["GET churches/\(newLife)/members"] = { _ in (200, "[\(self.member(self.me, "Roj Carranza")),\(self.member(self.sam, "Sam Mulder"))]") }

        await account.refreshMembers()
        await account.photos.downloaded()

        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("photos").path)) ?? []
        XCTAssertEqual(files, [], "the left member's picture is not kept on the phone")
        XCTAssertNil(account.photos.image(of: UUID(uuidString: ruth)!))
    }

    /// Intent (PLS-610): the folder serves every group, so opening another group keeps the pictures of the first group's teammates.
    func testOpeningAnotherGroupKeepsTheFirstGroupsPicturesForOffline() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
        let bandJSON = #"{"name":"The Wanderers","id":"\#(band)","role":"member","country":"NL","kind":"band"}"#
        SyncStub.routes["GET churches"] = { _ in
            (200, #"[{"name":"New Life","id":"\#(self.newLife)","role":"leader","country":"NL","kind":"church"},\#(bandJSON)]"#)
        }
        SyncStub.routes["GET churches/\(band)"] = { _ in (200, bandJSON) }
        SyncStub.routes["GET churches/\(band)/members"] = { _ in
            (200, "[\(self.member(self.me, "Roj Carranza")),\(self.member(self.sam, "Sam Mulder", photo: 1))]")
        }
        SyncStub.routes["GET churches/\(band)/teams"] = { _ in
            (200, #"[{"name":"The Wanderers","archived":false,"memberIDs":["\#(self.me)"],"id":"\#(self.bandTeam)"}]"#)
        }
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        SyncStub.pictures["GET churches/\(band)/members/\(sam)/photo"] = jpeg(.blue)
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        XCTAssertNotNil(account.photos.image(named: "Ruth Jansen"))

        await account.open(group: UUID(uuidString: band)!)
        await account.photos.downloaded()
        XCTAssertEqual(store.churchName, "The Wanderers")
        XCTAssertNotNil(account.photos.image(named: "Sam Mulder"), "the band's pass ran")

        let files = try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("photos").path).sorted()
        XCTAssertEqual(files, ["\(ruth)-2.jpg", "\(sam)-1.jpg"].sorted(), "a teammate of the other group keeps their picture")
        SyncStub.offline = true
        await account.open(group: UUID(uuidString: newLife)!)
        XCTAssertNotNil(account.photos.image(named: "Ruth Jansen"), "back in the first group with no connection, the picture shows")
    }

    func testATeammateWhoRemovesTheirPhotoOrIsBlockedLosesTheKeptPicture() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        let (account, _) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        XCTAssertNotNil(account.photos.image(named: "Ruth Jansen"))
        // The server leaves the version out of a member this person blocked, as it does for one with no photo.
        SyncStub.routes["GET churches/\(newLife)/members"] = { _ in (200, "[\(self.member(self.me, "Roj Carranza")),\(self.member(self.ruth, "Ruth Jansen"))]")
        }

        await account.refreshMembers()

        await account.photos.downloaded()

        XCTAssertNil(account.photos.image(named: "Ruth Jansen"))
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("photos").path)) ?? []
        XCTAssertEqual(files, [], "the picture is not kept on the phone")
    }

    func testBlockingATeammateShowsInitialsBeforeTheNextMemberList() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        XCTAssertNotNil(account.photos.image(named: "Ruth Jansen"))
        // The app blocks a member by their account (PLS-587), and the screens ask for a member's picture by account.
        let ruthID = try XCTUnwrap(UUID(uuidString: ruth))

        store.setBlocked(true, .account(ruthID))

        XCTAssertNil(account.photos.image(of: ruthID), "a blocked teammate shows initials at once, offline too")
        XCTAssertNil(account.photos.image(named: "Ruth Jansen"))
        store.setBlocked(false, .account(ruthID))
        XCTAssertNotNil(account.photos.image(of: ruthID))
    }

    func testTwoMembersWithOneNameAndABlockedTeammateKeepInitials() async throws {
        // Two members called Member cannot be told apart by name (PLS-587); a teammate this person blocked comes with no version.
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Member", photo: 1), member(sam, "Member", photo: 1)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        SyncStub.pictures["GET churches/\(newLife)/members/\(sam)/photo"] = jpeg(.blue)
        let (account, _) = model()
        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()

        XCTAssertNil(account.photos.image(named: "Member"))
        XCTAssertNotNil(account.photos.image(of: UUID(uuidString: ruth)!), "by account the photo is there; only the name is ambiguous")
    }

    func testSigningOutAndDeletingTheAccountEraseEveryKeptPhoto() async throws {
        for leaving in [LeaveChoice.keepSongs, .erase] {
            for deleting in [false, true] {
                SyncStub.reset()
                stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
                SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
                SyncStub.routes["DELETE me"] = { _ in (204, "") }
                SyncStub.routes["DELETE me/session"] = { _ in (204, "") }
                let (account, _) = model()
                await account.signInForTest(id: "roj", name: nil)
                await account.photos.downloaded()
                XCTAssertNotNil(account.photos.image(named: "Ruth Jansen"))

                if deleting { await account.deleteAccount(leaving) } else { await account.signOut(leaving) }

                XCTAssertNil(account.photos.image(of: UUID(uuidString: ruth)!, version: 2), "leaving \(leaving), deleting \(deleting)")
                XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("photos").path), "the folder is gone")
            }
        }
    }

    func testSigningInDoesNotWaitForTeammatesPhotos() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        let (account, _) = model()
        var signedIn = false
        SyncStub.duringPicture = { signedIn = account.isSignedIn && !account.busy }

        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()

        XCTAssertTrue(signedIn, "sign-in finished before the photo arrived")
        XCTAssertNotNil(account.photos.image(named: "Ruth Jansen"))
    }

    func testAPhotoThatLandsAfterSigningOutIsNotKept() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        let (account, _) = model()
        SyncStub.duringPicture = { account.signOut() }

        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertFalse(account.isSignedIn)
        XCTAssertNil(account.photos.image(of: UUID(uuidString: ruth)!, version: 2))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("photos").path), "nothing is written back")
    }

    func testSigningOutStopsTheDownloadsAndSigningBackInGetsEveryPhoto() async throws {
        stubServer(members: [member(me, "Roj Carranza"), member(ruth, "Ruth Jansen", photo: 2), member(sam, "Sam Mulder", photo: 1)])
        SyncStub.pictures["GET churches/\(newLife)/members/\(ruth)/photo"] = jpeg(.red)
        SyncStub.pictures["GET churches/\(newLife)/members/\(sam)/photo"] = jpeg(.blue)
        let (account, _) = model()
        SyncStub.duringPicture = {
            SyncStub.duringPicture = nil
            account.signOut()
        }
        await account.signInForTest(id: "roj", name: nil)
        try await Task.sleep(for: .milliseconds(200))
        let asked = { (id: String) in SyncStub.log.filter { $0.key == "GET churches/\(self.newLife)/members/\(id)/photo" }.count }
        XCTAssertEqual(asked(sam), 0, "no photo is asked for after signing out")

        await account.signInForTest(id: "roj", name: nil)
        await account.photos.downloaded()

        XCTAssertNotNil(account.photos.image(named: "Ruth Jansen"))
        XCTAssertNotNil(account.photos.image(named: "Sam Mulder"))
    }

    func testAnOlderServerThatSendsNoVersionDecodes() throws {
        let user = try JSONDecoder().decode(UserDTO.self, from: Data(#"{"ageConfirmed16":true,"displayName":"Roj","id":"\#(me)"}"#.utf8))
        XCTAssertNil(user.photoVersion)
    }
}
