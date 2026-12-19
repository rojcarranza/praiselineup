import XCTest

/// The profile-photo journey of FirstRunUITests, in its own file to keep that file under the size limit; it shares the suite's server, sign-in and launch helpers.
extension FirstRunUITests {

    /// A solid-colour square JPEG with no metadata, the kind the server accepts.
    private func solidJPEG(_ color: UIColor, side: Int = 64) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            color.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: side, height: side))
        }
        let bytes = [UInt8](image.jpegData(compressionQuality: 0.9)!)
        var out: [UInt8] = [0xFF, 0xD8]
        var i = 2
        while i + 3 < bytes.count, bytes[i] == 0xFF, bytes[i + 1] != 0xDA {
            let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            let marker = bytes[i + 1]
            if !(marker == 0xE1 || (0xE3...0xED).contains(marker) || marker == 0xEF || marker == 0xFE) { out += bytes[i..<(i + 2 + length)] }
            i += 2 + length
        }
        return Data(out + bytes[i...])
    }

    private func putPhoto(_ jpeg: Data, token: String) -> Int {
        var request = URLRequest(url: server.appendingPathComponent("me/photo"), timeoutInterval: 20)
        request.httpMethod = "PUT"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        request.httpBody = jpeg
        let done = DispatchSemaphore(value: 0)
        var status = 0
        URLSession.shared.dataTask(with: request) { _, response, _ in
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.signal()
        }.resume()
        done.wait()
        return status
    }

    /// How many pixels of a picture of the screen are strongly this colour: a photo drawn in an avatar fills a disc with it, initials never do.
    private func pixels(_ app: XCUIApplication, red: Bool) -> Int {
        guard let cg = app.screenshot().image.cgImage else { return 0 }
        var rgba = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let context = CGContext(
            data: &rgba, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        var count = 0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let (r, g, b) = (Int(rgba[i]), Int(rgba[i + 1]), Int(rgba[i + 2]))
            if red ? (r > 190 && g < 90 && b < 90) : (b > 190 && r < 90 && g < 110) { count += 1 }
        }
        return count
    }

    /// Intent (PLS-569 piece 3, the captain's ask "introduce profile to edit their name and photos"): a photo set on the server (as from another
    /// device) shows on Profile and in Settings in place of initials, a teammate's photo shows where their initials were, and Remove photo
    /// takes it back to initials on the server too. The picture is drawn into the avatar: its middle is the photo's colour, not initials.
    func testAPhotoShowsInPlaceOfInitialsAndRemovingItGoesBackToInitials() {
        let leadID = "ui-lead-\(UUID().uuidString.prefix(8))"
        let lea = signInThroughAPI(leadID, name: "Lea Leader")
        let church = makeChurch(for: lea)
        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        let member = signInThroughAPI(memberID, name: "Daniel Bakker")
        defer {
            _ = api("DELETE", "me", token: member.token)
            _ = api("DELETE", "me", token: lea.token)
        }
        _ = api("PATCH", "me", token: member.token, body: ["ageConfirmed16": true])
        XCTAssertEqual(api("POST", "invites/\(church.code)/accept", token: member.token).0, 200, "the member joins the church")
        XCTAssertEqual(putPhoto(solidJPEG(.red), token: lea.token), 200, "Lea's photo is red")
        XCTAssertEqual(putPhoto(solidJPEG(.blue), token: member.token), 200, "Daniel's own photo is blue")
        let tonight = Calendar.current.date(bySettingHour: 23, minute: 30, second: 0, of: .now)!
        let (_, made) = api(
            "POST", "churches/\(church.id)/sundays", token: lea.token,
            body: ["teamID": church.teamID, "serviceAt": ISO8601DateFormatter().string(from: tonight)])
        let sundayID = made?["id"] as? String ?? ""
        _ = api(
            "PUT", "churches/\(church.id)/sundays/\(sundayID)/roles", token: lea.token,
            body: ["roles": [["userID": lea.userID, "roleName": "Leader"], ["userID": member.userID, "roleName": "Keys"]]])
        XCTAssertEqual(api("POST", "churches/\(church.id)/sundays/\(sundayID)/publish", token: lea.token).0, 200)

        let app = launch(memberID, name: "Daniel Bakker")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20))
        pull(app)
        XCTAssertTrue(app.staticTexts["You're scheduled this Sunday"].waitForExistence(timeout: 40))

        // Lea's photo replaces her initials where the date's team shows.
        let leasAvatar = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Lea Leader'")).firstMatch
        XCTAssertTrue(leasAvatar.waitForExistence(timeout: 20), "Lea is on the date's team")
        let red = NSPredicate { _, _ in self.pixels(app, red: true) > 1500 }
        wait(for: [XCTNSPredicateExpectation(predicate: red, object: nil)], timeout: 30)
        shoot(app, "photo-teammate-on-the-date")

        // Daniel's own photo, from the account, shows on Profile with Remove photo beside it.
        app.buttons["Settings, Daniel Bakker"].tap()
        app.buttons["settings-profile"].tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 10))
        let mine = app.descendants(matching: .any)["profile-avatar"].firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["remove-profile-photo"].waitForExistence(timeout: 10), "a photo is set, so Remove photo shows")
        XCTAssertTrue(app.buttons["choose-profile-photo"].label.contains("Change"), "Choose photo reads Change photo while one is set")
        let blue = NSPredicate { _, _ in self.pixels(app, red: false) > 5000 }
        wait(for: [XCTNSPredicateExpectation(predicate: blue, object: nil)], timeout: 30)
        shoot(app, "photo-profile-with-photo")

        // Remove photo: initials again here, and the server holds none.
        app.buttons["remove-profile-photo"].tap()
        XCTAssertTrue(app.buttons["remove-profile-photo"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["choose-profile-photo"].label.contains("Choose"))
        var request = URLRequest(url: server.appendingPathComponent("me/photo"), timeoutInterval: 20)
        request.setValue("Bearer \(member.token)", forHTTPHeaderField: "Authorization")
        let done = DispatchSemaphore(value: 0)
        var status = 0
        URLSession.shared.dataTask(with: request) { _, response, _ in
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.signal()
        }.resume()
        done.wait()
        XCTAssertEqual(status, 404, "the server has no photo for Daniel now")
        shoot(app, "photo-profile-removed")
    }
}
