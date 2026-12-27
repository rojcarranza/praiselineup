import SwiftUI

/// Where people write to the app's owner. App Store rules 1.2 and 5.1.1 ask for a published contact and privacy policy; PRD section 8 rule 6 asks for a takedown address.
enum PLContact {
    static let contactAddress = "rojjamescarranza@gmail.com"
    static let takedownAddress = "rojjamescarranza@gmail.com"
    /// The terms of use on the live server's public pages, beside `/privacy`. Spotify's Developer Terms (V.11) ask that people who connect
    /// Spotify agree to terms that carry Spotify's minimum points, so Connect Spotify links here in Settings and in Listen.
    static let termsOfUse = ServerConfig.liveServer.appendingPathComponent("terms")
}

/// Settings > Contact and privacy (PRD 7.3 screen 22): the contact address, the song takedown address and the privacy policy.
struct ContactPrivacyScreen: View {
    @Environment(\.openURL) private var openURL

    private func mail(_ address: String, subject: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = address
        parts.queryItems = [URLQueryItem(name: "subject", value: subject)]
        return parts.url
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                PLListGroup(header: "Contact", footer: "Questions, problems, and reports about a post or a person.") {
                    PLListRow(
                        icon: "envelope", tile: .sky, title: "Write to us", subtitle: PLContact.contactAddress, accessory: .chevron,
                        action: {
                            if let url = mail(PLContact.contactAddress, subject: "PraiseLineup") { openURL(url) }
                        }
                    )
                    .accessibilityIdentifier("contact-address")
                }
                PLListGroup(
                    header: "Songs",
                    footer: "If a song in PraiseLineup is yours and you did not agree to it being shared, write to this address and we remove it."
                ) {
                    PLListRow(
                        icon: "envelope", tile: .red, title: "Song takedown", subtitle: PLContact.takedownAddress, accessory: .chevron,
                        action: { if let url = mail(PLContact.takedownAddress, subject: "PraiseLineup song takedown") { openURL(url) } }
                    )
                    .accessibilityIdentifier("takedown-address")
                }
                PLListGroup(header: "Privacy") {
                    NavigationLink(value: PageRoute.settings(.privacyPolicy)) {
                        PLListRow(icon: "lock", tile: .dawn, title: "Privacy policy", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle())
                    .accessibilityIdentifier("privacy-policy")
                }
            }
            .padding(.vertical, PLSpace.s4).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Contact and privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The privacy policy, kept in the app so it reads offline. The text (including the contact address in the Contact entry of `sections`) must match `docs/PRIVACY-POLICY.md` for the App Store listing (`PrivacyPolicyTests` checks it); when `PLContact.contactAddress` changes, update the markdown's contact section too.
struct PrivacyPolicyScreen: View {
    static let sections: [(title: String, body: String)] = [
        (
            String(localized: "Just me stays on your device"),
            String(localized: "If you use PraiseLineup without signing in, your songs, setlists and settings stay on this device. Nothing is sent to us.")
        ),
        (
            String(localized: "What we keep when you sign in"),
            String(
                localized:
                    "When you sign in, we keep your display name, a profile photo if you choose to add one, your sign-in with Apple or Google, your team memberships and roles, and the songs, setlists, dates, posts and notes you or your team add. We do not receive your password, and if you hide your email with Apple, we never see it.\n\nYour own songs are kept with your account too, including the ones you added before you signed in, so they are the same on all your devices. Your team does not see them unless you add them to the team. Deleting your account deletes them from our server.\n\nThe songs and setlists a group shares stay with that group when you delete your account, without your name, as long as the group has other members. A group where you are the only member is deleted with you.\n\nWe keep the icon and color you see for each group you are in, and the ones you pick for Mine, Catalog and Songbook. They are the same on all your devices, and nobody else in your groups sees them. A group's icon and color are deleted when you leave that group, and all of them when you delete your account.\n\nWe keep your song settings, which are how you like to read and practice each song: key, capo, text size, layout, what you show or hide, practice tempo, scroll speed, the chords you change or add for yourself, and how well you say you know it. Nobody else in your groups sees them, and they do not change the song for anyone else. They can stay after you leave a group; deleting your account deletes them.\n\nWe keep whether the Songbook, the songs that come with the app, is on or off for you, so it is the same on all your devices. Nobody else in your groups sees it, and deleting your account deletes it.\n\nIf you mark days you can't serve, we keep your away dates: the first and last day of each range, nothing else. The leaders and church admins of each group you are in can see them; other members cannot. A range is deleted 30 days after its last day, and all of them when you delete your account.\n\nIf you say you can't make a date, we keep that date and when you said so. The leaders and church admins of the group can see it; other members cannot. An answer is deleted when you take it back, and all of them when you delete your account.\n\nIf you mark a song Ready for a date, or take that back, we keep whether you are ready for it and when that last changed. Everyone in the group who can see the date can see it. These marks can stay after you leave the group; deleting your account deletes them.\n\nWe keep your church's events, which leaders and church admins add with a title, time, place and note; everyone in that church can see them. A church admin may also make a calendar link, which the church's leaders and church admins can share, so the wider congregation can add the events to their own calendar without an account. Anyone who has the link can read the church's name and those events, and nothing else: no songs, setlists, roles or names. Making a new link or turning it off ends the old one, and deleting an event removes its words.\n\nIf you report a post, we keep which post, when, and the reason if you give one. The leaders and church admins of the group can read your report, including that it came from you. We keep it after they have decided about the post; deleting your account deletes it.\n\nIf you block someone, we keep who you blocked, so that their posts leave your team feed, you no longer see their photo and you get no notification when they post. Nobody else in your groups sees whom you blocked. A block is deleted when you unblock the person, or when one of you deletes their account.\n\nIf you allow notifications, we keep your device's notification address, so we can send you push messages. With it we keep the kinds of notification you mute in the app's settings, such as announcements or rota changes, and use them only to skip those kinds on that device; nobody else in your groups sees them. Both are deleted when you delete your account, or if we do not hear from that device for 90 days.\n\nWe keep Apple's anonymous crash and slow-down reports about the app for 30 days. They name the model of device and the iOS version the app ran on, and carry no name, account or network address.\n\nWe back up the database every night, and each backup is deleted after 30 days."
            )
        ),
        (
            String(localized: "Your profile photo"),
            String(
                localized:
                    "A profile photo is optional; without one, your initials show. You pick it from your photo library with the system picker, which gives the app only the picture you choose and asks for no access to your library. The app crops it to a square of 512 by 512 pixels and removes any location and camera details before it is sent. One photo is kept for your account and is shown to the people who share a team with you, and to no one else. It never appears in a notification, on a calendar link or in our logs. You no longer see the photo of a person you block. You can remove yours at any time in Profile; deleting your account deletes it. Photos other people send are kept on your device so they show without a connection, and they are erased when you sign out or delete your account."
            )
        ),
        (
            String(localized: "Cookies"),
            String(
                localized:
                    "We set no cookies. When you ask the app to read a web page's chords, by sharing its link or pasting its address, the app opens that page, and the site may set its own cookies, which stay in the app on your device. Deleting the app from your device removes them.\n\nWhen you sign in with Google or connect Spotify, that sign-in page belongs to Google or Spotify, and their own cookie rules apply there."
            )
        ),
        (
            String(localized: "Where it is kept"),
            String(
                localized:
                    "Our server runs in the Netherlands, on Google Cloud, and our database in Frankfurt, on Neon, both in the European Union. Only the app's owner can reach the data, it is not browsed, and access is logged. We have a data processing agreement with our hosting provider."
            )
        ),
        (
            String(localized: "Who sees it"),
            String(
                localized:
                    "Your team sees what you add to the team. A note or drawing is private to you until a leader shares it. We do not sell your data and do not show ads."
            )
        ),
        (
            String(localized: "Analytics"),
            String(
                localized:
                    "While you are signed in, we count anonymous usage with TelemetryDeck, a service that keeps no personal data: which screen was opened; which practice tool was started, with the kind of group you play in and how many days are left until your next date; and that stage mode or a published setlist was used. Each count carries a random number made on your device, not linked to your name or account. We never put song titles, post text, names or notes in logs or analytics."
            )
        ),
        (
            String(localized: "Timed lyrics"),
            String(
                localized:
                    "When a song is on your screen or on the next lineup, the app finds its recording: the one you picked from Apple Music in Listen, else the one a Spotify or Apple Music link on the lineup names, else the one by the song's artist that ReccoBeats (reccobeats.com), a free service that lists each recording's tempo, finds by the song's title. It sends the title and artist of that recording to LRCLIB (lrclib.net), a free public library of timed lyrics, and the title to ReccoBeats; for a Spotify link it sends the link's Spotify track number to ReccoBeats. It sends nothing else: not your name, account, team or chart, and chord timing never records or analyses the sound of a recording, only reads the tempo ReccoBeats lists for it. Like any web service, LRCLIB and ReccoBeats see your device's network address when asked. The answers are used and kept on your device only, to time the chords of the song's chart. The chord light follows only the app's own click, never a Spotify or Apple Music recording. A recording you picked from Spotify is never sent anywhere: for it the app uses the lineup's link or the song's own title. When the part buttons are on and an Apple Music recording plays, the app sends that recording's title and artist to LRCLIB once more, to learn where each part of the song is sung so the player bar can jump there; it sends nothing else, and keeps nothing of the answer after you leave the song. A Spotify recording gets no part buttons."
            )
        ),
        (
            String(localized: "Apple Music"),
            String(
                localized:
                    "If you allow Apple Music, the app asks it for a song's recordings by the song's title or its Apple Music link, and for new releases by the artists' names. These requests go straight from your device to Apple, with your own Apple account.\n\nIf you make a playlist from a setlist, the app saves it in your Apple Music library, named after the group and the date. The recording you pick for a song is remembered on this device only."
            )
        ),
        (
            String(localized: "Spotify"),
            String(
                localized:
                    "If you connect Spotify, in Settings or in Listen, you sign in on Spotify's own page; your Spotify sign-in and display name are kept in this device's keychain only, never sent to us, and Disconnect Spotify in Settings removes them.\n\nWith it the app searches Spotify for the song's recording, keeps the recording you pick (its title, artist, length and Spotify address) on this device only, and asks the Spotify app on this device to play, pause or move it, showing the track, artist and cover it plays; nothing from your Spotify account or from Spotify's catalog goes to our server, to LRCLIB, to ReccoBeats or to any other service.\n\nSpotify handles what you do in Spotify under its own privacy policy, at spotify.com/privacy, and using Spotify in PraiseLineup also means agreeing to our terms of use, at praiselineup.com/terms."
            )
        ),
        (String(localized: "Age"), String(localized: "You must be 16 or older to start or join a team.")),
        (
            String(localized: "Removing your data"),
            String(
                localized:
                    "Delete my account in Settings removes you from the server, ends your sign-in and removes your posts. Start over erases everything on this device."
            )
        ),
        (
            String(localized: "Safety"),
            String(localized: "You can report a post, block a member, and a leader can remove posts. Write to the contact address if something is wrong.")
        ),
        (
            String(localized: "Contact"),
            String(localized: "Write to \(PLContact.contactAddress) with any question about your data, or to ask for a copy of it or a correction.")
        ),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                ForEach(Self.sections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: PLSpace.s3) {
                        Text(section.title).plText(.headline)
                        VStack(alignment: .leading, spacing: PLSpace.s5) {
                            ForEach(section.body.components(separatedBy: "\n\n"), id: \.self) { Text($0).plText(.body) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PLSpace.s6).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Privacy policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
