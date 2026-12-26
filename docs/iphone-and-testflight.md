# Put PraiseLineup on an iPhone or iPad

There are two ways to get the app onto a phone or an iPad:

- **Your own iPhone and iPad, from this Mac, over Wi-Fi or a cable.**
  One command builds the latest app, installs it and opens it, on the iPhone, on the iPad, or on both at the same time.
  Use this to try each update yourself.
- **TestFlight, for you and other people.**
  You upload a build to App Store Connect, and testers install it on their own phones with Apple's free TestFlight app, wherever they are.

## What has been tried on this project

| Step | Status |
|---|---|
| Build from `main`, sign with your team, install and open on your iPhone 16 Pro Max over the cable | Done on 2 November 2026. The Mac only reached the phone after a replug and a reset of the Mac's device service. |
| Build, install and open with `ios/Tools/install_on_iphone.sh` over Wi-Fi | Done on 2 November 2026 on your iPhone 16 Pro Max, which the Mac reached over the local network. One install stopped with an error from the phone and went through when tried again straight after; the script now tries once more by itself. |
| Pair a phone over Wi-Fi with no cable at all (**Pair Nearby Device…**) | Not tried: your iPhone was paired with the cable first. Apple's page says it works from iOS 27. |
| Install on an iPad with `ios/Tools/install_on_ipad.sh`, and on the iPhone and the iPad at the same time with `ios/Tools/install_on_iphone_and_ipad.sh` | Done on 2 November 2026 on your iPad (A16) with iPadOS 27.2, which the Mac reached over the cable, and your iPhone 16 Pro Max over Wi-Fi. The script for both installed and opened the app on both in under a minute. The iPad over Wi-Fi has not been tried yet. |
| A new phone or iPad added to your developer team by the script, instead of by Xcode's first Run | Done on 2 November 2026 for your iPad: the script for both added it, and the next build's signing profile listed it beside your iPhone. Your iPhone was added by Xcode's first Run. |
| Sign in with Apple and an invite link on a real phone | Not confirmed yet. |
| Anything in TestFlight: app record, archive, upload, testers, review | **Partly done.** Uploads have gone up: 0.1.0 (1) and 0.1.0 (352) before tags existed, and 0.2.0 (1.1), tagged `v0.2.0-b1.1` on GitHub (builds are whole numbers from the next upload on). Not confirmed yet: that TestFlight lists 0.2.0 (1.1), the testers, and Apple's review. Part 2 is still partly Apple's documentation, not this Mac's experience. |

## The facts this guide relies on

| What | Value |
|---|---|
| Bundle ID | `com.rojcarranza.praiselineup` |
| Signing team | `GS774V78F4`, your individual Apple Developer Program membership |
| Signing | Automatic: Xcode makes and renews the certificates and profiles |
| Lowest iOS | iOS and iPadOS 27.0. Every phone and iPad, yours and each tester's, needs iOS or iPadOS 27 or later. |
| Devices | iPhone and iPad. On an iPad the app has its own layout, with a sidebar in place of the iPhone's tabs. |
| Version | The version `ios/PraiseLineup.xcodeproj/project.pbxproj` holds. Each TestFlight build's number is the next whole build number, stamped by `ios/Tools/release.py upload` into a clean clone and named by the build's tag, such as `v0.3.0-b7` (see `docs/RELEASING.md`) |
| Server | The test server, `https://test.praiselineup.com`, which holds test data. Debug builds (run from Xcode) talk to it; Release builds, TestFlight included, talk to the live server, `https://praiselineup.com`. A phone reaches it over any network; the Mac does not need to be on. |

These come from `ios/PraiseLineup.xcodeproj/project.pbxproj`, `ios/PraiseLineup.entitlements` and `ios/PraiseLineup/Account/APIClient.swift` (project and target names are `PraiseLineup`).
If one of them changes, change this table too.

---

## Part 1: your own iPhone and iPad, over Wi-Fi or the cable

You need this Mac with Xcode 27.1 or newer, your iPhone on iOS 27 or later, and your iPad on iPadOS 27 or later.
For the first pairing you also need either the Mac and the device on the same Wi-Fi network, or a USB-C cable that carries data (some cables only charge).

### Once: get the Mac and each device ready

The steps are written for the iPhone.
An iPad takes the same steps, in the same places in Settings: choose iPad, not iPhone, at the top of the **Pair Nearby Device…** sheet, and update it to iPadOS 27 in step 2.

1. **Sign in to Xcode.**
   Open Xcode, choose **Xcode > Settings > Apple Accounts**, and add the Apple Account that holds your developer membership.
2. **Update the phone.**
   On the iPhone, open **Settings > General > Software Update** and install iOS 27 or later.
   The app does not install on an older iOS.
3. **Open Device Hub.**
   In Finder, open your copy of the project (on this Mac, `~/Dev/github.com/rojcarranza/praiselineup`) and double-click `ios/PraiseLineup.xcodeproj`.
   In Xcode's toolbar, click the run destination menu (the device name beside the scheme name **PraiseLineup**) and choose **Manage Devices…**.
   Device Hub opens.
4. **Pair the phone**, in one of two ways:
   - **Over Wi-Fi, with no cable.**
     Put the phone on the same Wi-Fi network as the Mac and unlock it.
     In Device Hub, click **+** in the toolbar, choose **Pair Nearby Device…**, choose iPhone at the top of the sheet, and follow the steps on the Mac and on the phone.
     Tap **Trust** on the phone when it asks.
     Apple's page says this needs iOS 27 or later.
     It has not been tried on this project.
   - **With a cable.**
     Plug the phone straight into the Mac, not through a hub, and unlock it.
     When it asks **Trust This Computer?**, tap **Trust** and enter your passcode.
     Select your iPhone in Device Hub's sidebar and click **Pair** if it shows.
     Your iPhone 16 Pro Max was paired this way on 2 November 2026.
5. **Turn on Developer Mode.**
   On the iPhone, open **Settings > Privacy & Security > Developer Mode** and turn it on.
   Tap **Restart**.
   After the restart, confirm with **Enable** and your passcode.
   The switch only appears once pairing has started in step 4.
6. **Check signing.**
   In Xcode's left sidebar, click the blue **PraiseLineup** project, then the **PraiseLineup** target, then **Signing & Capabilities**.
   **Automatically manage signing** should be on, with your developer team (`GS774V78F4`).
   If a **Register** button appears, click it: it adds your phone to your team.
7. **Add the device to your team.**
   Apple only lets a development build onto a device your developer team lists.
   The first time the script below installs on a new phone or iPad, it adds it to your team and makes a signing profile that includes it, as Xcode's first Run does; it says so as it does.
   Your iPad was added this way on 2 November 2026.
   If it does not work, the script asks you to do it in Xcode: choose the device in the run destination menu and press **Run** (▶) once.

That was done for your iPhone 16 Pro Max on 2 November 2026, with Xcode's Run in step 7, and for your iPad (A16) the same day, with the script in step 7. Repeat steps 3 to 7 for a new phone or iPad, or one that was reset, and steps 3 to 5 after an iOS or iPadOS update: Apple asks you to pair again after one.

### Without the cable

Once a phone or an iPad is paired, the cable can stay unplugged.
Apple's Device Hub page says that after pairing, "you can disconnect the physical cable and run apps on the device through Xcode using Wi-Fi with IPv6 enabled on the same network as your Mac."
On 2 November 2026 this Mac reached your iPhone over the local network, and the script below installed the app over Wi-Fi.

For Wi-Fi to work:

- **The Mac and the device are on the same Wi-Fi network.**
  A guest network, a VPN on either of them, or a network that keeps its devices apart (many hotel and office networks do) can stop the Mac finding the device.
- **The network has IPv6 turned on.**
  Apple asks for it.
  Most home routers have it on; it was not checked here.
- **The device is unlocked when the app opens.**
  The app installs on a locked phone or iPad, but only opens once it is unlocked.

If the cable is plugged in as well, the Mac may use it instead; you do not choose.
The script says which way it used.

### Each update: one command

Open **Terminal** (in **Applications > Utilities**) and run the one for the devices you want:

```sh
# Your iPhone
~/Dev/github.com/rojcarranza/praiselineup/ios/Tools/install_on_iphone.sh
# Your iPad
~/Dev/github.com/rojcarranza/praiselineup/ios/Tools/install_on_ipad.sh
# Both, at the same time
~/Dev/github.com/rojcarranza/praiselineup/ios/Tools/install_on_iphone_and_ipad.sh
```

The script:

1. Finds your iPhone among the phones paired with this Mac, or your iPad among the iPads, and checks that it can reach it over Wi-Fi or the cable.
   The script for both checks both before it builds anything.
2. Gets the latest `main` from GitHub into a clean copy of its own, in `~/Library/Caches/PraiseLineup-iPhone/source`, `PraiseLineup-iPad` or `PraiseLineup-iPhone-and-iPad`.
   Anything Xcode or you changed in your copy is left alone and not built.
   Each script has its own folder, so two of them can run at once.
3. Builds the app there, signed with your team as Xcode does.
   The first build takes a few minutes; later ones only redo what changed.
   One build works on both an iPhone and an iPad.
   A device new to your team is added to it first (step 7 above).
4. Installs it on the device and opens it.
   The script for both installs on the iPhone and the iPad side by side.
   If a device is locked, it waits a minute for you to unlock it.

When something stops it, it says in plain words what to do: no paired phone or iPad, one it cannot reach, Developer Mode off, a build or an install that failed.
If it can see the device but cannot connect, it offers to restart the Mac's device service, which is what opened the connection on 2 November: press Return to let it.
When the script for both finishes on one device but not the other, it says which, and the iPhone or iPad script tries that one again alone.

Each run replaces the copy on the device and keeps your sign-in and data.
A device holds one copy of the app, so a copy from these scripts, from Xcode and from TestFlight replace each other.

- **More than one paired phone or iPad:** add `--phone` or `--ipad` and the device's name or identifier, for example `--phone "Roj's iPhone"` or `--ipad "Roj's iPad"`; the script for both takes either or both.
  The scripts remember your choice in `~/.config/praiselineup/iphone` and `~/.config/praiselineup/ipad`, and all three use it.
- **Your own changes:** `--this-copy` builds your copy as it is, changes included, instead of `main` from GitHub.
- `--help` lists the options of each script.

The shared steps of the three scripts are in `ios/Tools/install_common.sh`.
Your copy gets the scripts themselves with the latest code.
Get them once with:

```sh
git -C ~/Dev/github.com/rojcarranza/praiselineup pull
```

If git says your local changes would be overwritten, your copy has edits of its own, often ones Xcode made when it opened the project.
`git -C ~/Dev/github.com/rojcarranza/praiselineup stash` sets them aside and keeps them, then the pull works; `git stash pop` brings them back.

### From Xcode instead

1. **Get the latest code.**
   Open `ios/PraiseLineup.xcodeproj` as above, choose **Integrate > Pull…**, pick `origin/main`, and click **Pull**.
   Your copy should be on the `main` branch, as it is unless you changed it.
2. **Unlock the phone or iPad**, on the same Wi-Fi network as the Mac or plugged in.
3. **Choose your iPhone or iPad** in the run destination menu.
4. **Press Run**: the ▶ button, **Product > Run**, or ⌘R.
   Xcode builds the app, installs it and opens it on the device.
   Keep it unlocked until the app opens.
5. **Click Stop** (■) when you are done.
   The app stays on the device.

Unlike the script, Xcode builds your copy as it is, with any edits Xcode made to it.

### When the Mac does not see the phone or iPad

The script tries the first steps itself and says which to do.
Otherwise, try these in order; they are the same on an iPad.

1. Unlock the phone and keep it unlocked.
2. On Wi-Fi, check that the phone and the Mac are on the same network, and turn off a VPN on either of them.
3. Or plug the phone in, straight into the Mac with a data cable, or unplug it and plug it in again.
   On 2 November the Mac saw no iPhone at all over the cable until it was replugged.
4. If you missed **Trust This Computer?**, unplug, restart the phone, and plug it in again.
5. Check that **Settings > Privacy & Security > Developer Mode** is on.
6. Open **Manage Devices…** from the run destination menu and click **Pair** if the phone shows it.
   After an iOS update the phone has to be paired again.
7. If Device Hub lists the phone but the Mac will not build to it, or the phone stays "connecting": run the script and press Return when it offers to restart the Mac's device service.
   That reset is what finally opened the connection on 2 November.
   If that does not help, quit Xcode, restart the phone and the Mac, and try again.
8. If the phone says **Untrusted Developer**, open **Settings > General > VPN & Device Management**, tap your developer account and trust it.
9. If the app installs but does not open the first time, connect the phone to the internet and open it again.
   Apple checks a newly signed app online the first time it opens.

### How long your copy keeps working

- A **free** Apple Account (a "Personal Team" in Xcode) makes copies that stop opening after **7 days**.
- PraiseLineup is signed with your **paid** membership team, `GS774V78F4`, so that 7-day limit does not apply.
  Apple's pages do not say how long a paid team's copy lasts.
  If the app ever stops opening, run the script again: the build renews the signing and installs again.

<details>
<summary>What the scripts run</summary>

Find the device's identifier (the long code in the Identifier column):

```sh
xcrun devicectl list devices
```

Then, with `<phone>` replaced by that identifier and `~/Library/Caches/PraiseLineup-iPhone/source` holding a clone of the project on `main`:

```sh
cd ~/Library/Caches/PraiseLineup-iPhone/source && git fetch origin main && git checkout --detach FETCH_HEAD
xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -configuration Debug \
  -destination generic/platform=iOS -derivedDataPath ~/Library/Caches/PraiseLineup-iPhone \
  -allowProvisioningUpdates build
xcrun devicectl device install app --device <phone> \
  ~/Library/Caches/PraiseLineup-iPhone/Build/Products/Debug-iphoneos/PraiseLineup.app
xcrun devicectl device process launch --device <phone> --terminate-existing com.rojcarranza.praiselineup
```

The build is for any iPhone or iPad rather than for your phone, so it does not need the phone until the install, and the script for both installs the same build on both devices.
The scripts tell the two apart by the device type in `xcrun devicectl list devices --json-output`.

The build signs the app with a profile that lists the devices on your team, in the app's `embedded.mobileprovision`.
When the device's identifier is missing from it, the script adds the device to your team with a build for that one device, then builds for any device again:

```sh
xcodebuild -project ios/PraiseLineup.xcodeproj -scheme PraiseLineup -configuration Debug \
  -destination id=<phone> -derivedDataPath ~/Library/Caches/PraiseLineup-iPhone \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
```

If the phone is listed but the Mac cannot connect to it, this resets the Mac's device service without a restart (macOS starts it again on its own).
It interrupts Xcode's connections to phones for a moment:

```sh
pkill -f CoreDeviceService
```

</details>

---

## Part 2: TestFlight, for you and other testers

> **Not tried on this project yet.**
> Nothing in this part has been done for PraiseLineup: no App Store Connect record is confirmed, nothing has been uploaded, and there are no testers.
> The steps and rules come from Apple's documentation, listed at the end and read on 2 November 2026.
> Expect small differences the first time, and correct this guide once you have done it.

TestFlight is Apple's way to hand out test copies.
You upload a build to App Store Connect; testers install Apple's free TestFlight app and get your build through it.
Each build works for 90 days.

### Two kinds of testers

| | Internal testers | External testers |
|---|---|---|
| Who | People on your App Store Connect account with the Account Holder, Admin, App Manager, Developer or Marketing role | Anyone else, invited by email or a public link |
| How many | Up to 100 | Up to 10,000 for the app |
| Apple's review | Apple's pages tie review to external testers only | The first build gets a full TestFlight App Review; later builds of the same version might not need one |
| Good for | You, and anyone who helps build the app | Your church's musicians and the churches you interview |

To make someone an internal tester you first add them as a user of your App Store Connect account (**Users and Access**), which also lets them into App Store Connect.
For most church members, external testing fits better.

### Once: set up TestFlight

1. **Check the membership is active.**
   Sign in at [developer.apple.com/account](https://developer.apple.com/account) and look at the membership's renewal date.
   TestFlight is part of the paid Apple Developer Program.
2. **Accept the latest agreement.**
   In [App Store Connect](https://appstoreconnect.apple.com), open **Business** and accept any agreement waiting there.
   Apple does not let you add an app until the Account Holder, you, has signed the latest one.
3. **Create the app record.**
   In App Store Connect, open **Apps**, click **+**, choose **New App**, and fill in:
   - Platform: **iOS**.
   - Name: **PraiseLineup**.
     If another app already uses it, App Store Connect says so and you choose another.
   - Primary language: the language of the app's text.
   - Bundle ID: **com.rojcarranza.praiselineup**.
     It should be in the list, because Xcode registered it for the cable install; that is not confirmed.
   - SKU: a label of your own that you will not reuse, for example `praiselineup`.
   - User Access: **Full Access**.

   If you skip this step, Xcode asks for the same details and creates the record during your first upload.
4. **Fill in the test information.**
   In the app's **TestFlight** tab, click **Test Information** in the sidebar (under **Additional**).
   Enter a **Beta App Description**, which is required, and a **Feedback Email**, where testers reach you.
   External testing needs them, and TestFlight App Review also asks for your contact details.
5. **Make an internal group.**
   In the TestFlight tab, click **+** next to **Internal Testing**, name the group (for example "Me"), and tick **Enable automatic distribution**, so every new build reaches it without a step from you.
   Add yourself.
6. **Make an external group** when you want other people.
   Click **+** next to **External Testing** and name it, for example "Church musicians".
   An internal group has to exist first.

Push notifications need no change in the project.
The project's push setting says `development`, but Apple's documentation says Xcode sets it from the signing profile, and TestFlight builds use `production`.
The app already tells the server it is a production build whenever it is not a debug build (`ios/PraiseLineup/Notifications/PushModel.swift`).
Whether the live server can send pushes to TestFlight phones has not been tried.

### Each update: archive and upload

1. **Check what ships.**
   The What's New text for the version the project file holds is merged to `main`, and `latest/summary.md` in the nightly folder, or a passing rerun's own `summary.md`, says a commit passed (`docs/RELEASING.md`).
2. **Run `python3 ios/Tools/release.py upload`** from the repository root (the newest passed commit on `origin/main` by default; `--commit <sha>` for another).
   It makes a clean clone of that commit, stamps the next build number, writes the ids from Infisical, and asks `Type yes` before it builds anything.
3. **Type yes** to archive and upload to TestFlight.
   `upload` archives with **Any iOS Device**, Xcode signs the build for distribution and uploads it; `upload` then tags the passed commit and pushes the tag.
   If the upload step fails after the archive, distribute from the Organizer the archive `upload` already made (kept in `~/Library/Developer/Xcode/Archives/<date>/`, with **Manage Version and Build Number** off), then tag the passed commit with `git tag -a <tag> <commit>` and push `refs/tags/<tag>` to `origin`.
   Never archive a working copy or stamp numbers by hand.
4. **Choose TestFlight Internal Only** in the Organizer only when you distribute by the fallback above for a build that must never go beyond your internal testers.
5. **Wait for Apple's email** saying the build has finished processing.
   Only then does it appear in App Store Connect.
6. **Check the compliance status.**
   In App Store Connect, open the app's **TestFlight** tab.
   The build should show a green checkmark next to Compliance; the project answers the encryption question in advance (`ITSAppUsesNonExemptEncryption` in `ios/Info.plist`), so App Store Connect should not ask for compliance details.
   The privacy manifest is `ios/PraiseLineup/PrivacyInfo.xcprivacy`.
   If the build says **Missing Compliance**, click it and check the answers.

Every upload needs a build number that has not been used before.
Xcode does not raise it: `python3 ios/Tools/release.py upload` (the newest passed commit on `origin/main`, or `--commit <sha>`) stamps the next number into a clean clone of the commit it builds, which builds the version the project file holds, so no release commit is merged (see `docs/RELEASING.md`).
Builds are whole numbers, such as 0.3.0 (7), then 0.3.1 (8): a build testers have received closes its version, so a fix gets the next patch version.
The number comes from the highest `vX.Y.Z-bN` tag on any branch; never change the version in the target's **General** tab.
`upload` does the archive and upload for you (after a yes, asked before the archive) and, once Apple says `Upload succeeded`, tags the passed commit and pushes the tag; the fallback above covers an upload step that fails after the archive.

### Send the build to testers

- **Internal group with automatic distribution:** nothing to do.
  Testers get an email and a notification in TestFlight.
- **External group:**
  1. Select the group, click **Add Builds** (or **+** next to **Builds**), choose the build, and write what you want tested.
  2. Tick **Automatically notify testers**.
  3. Click **Submit Review** or **Start Testing**, whichever App Store Connect shows for the build.
  4. Wait for TestFlight App Review.
     The first build gets a full review; later builds of the same version might not.
     Only one build of a version can be in review at a time, and you can submit up to six builds in 24 hours.
     Apple emails you when it is approved; Apple does not say how long review takes.
  5. Invite people: click **+** next to **Testers** and enter email addresses, or click **Create Public Link** and share the link.
     Anyone who has the link can join, so set a tester limit if you want one.

Apple's reviewer has to be able to use the app.
They will use the live server; anyone can sign in with Apple and create a church there, so a demo account should not be needed; say so in the notes for the reviewer.

### What a tester does

Send your testers these steps:

1. Make sure your iPhone or iPad runs **iOS 27 or later** (**Settings > General > Software Update**).
   PraiseLineup needs it.
2. Install **TestFlight** from the App Store.
3. On the phone, open the invitation email and tap **View in TestFlight**, or tap the public link.
4. Tap **Accept**, then **Install**.
   PraiseLineup appears on the home screen.
5. Open it and sign in with Apple.
   The app talks to the live server, so your data is real.
6. When a new build arrives, TestFlight sends a notification: open TestFlight and tap **Update**.
   You can also turn on automatic updates in TestFlight.
7. To send feedback, take a screenshot while in the app and share it as beta feedback, or send it from the TestFlight app.

A tester can install the build on up to 30 of their devices.

### How long a build lasts

Each TestFlight build works for **90 days** from its upload, and TestFlight shows the days left under the app's name.
After that the tester cannot open it until a newer build arrives, so upload a new build at least every 90 days while people are testing.
You can also end a build early in App Store Connect.

### Things that are specific to this app

- **The live server.**
  Release builds, including TestFlight, talk to the live server `https://praiselineup.com`.
  Debug builds (run from Xcode on your phone) talk to the test server `https://test.praiselineup.com`.
- **Sign-in.**
  A TestFlight build always uses the real sign-in sheet; the test sign-in the automated tests use only exists in debug builds.
  Sign in opens a sheet with Sign in with Apple and Sign in with Google only when the Google client id has been written into the build.
  The install scripts and `release.py upload` fetch the Google and Spotify ids from Infisical before they build, `upload` also fetches the TelemetryDeck app id, and `upload` refuses an archive without any of them; for TestFlight archives made through Xcode by hand, run `ios/Tools/write_google_config.sh`, `ios/Tools/write_spotify_config.sh` and `ios/Tools/write_telemetrydeck_config.sh` on this Mac before archiving (they read the ids from Infisical).
  Without the id, Sign in goes straight to Apple's.
  While Google's sign-in page is in Testing, only the Google accounts listed as its test users can sign in with Google.
- **Invite links.**
  A link such as `https://praiselineup.com/join/<code>` is meant to open the app on a tester's phone, because the server in use tells Apple that `/join/` links belong to `GS774V78F4.com.rojcarranza.praiselineup`.
  On a TestFlight tester's phone, that server is the live one.
  Not tried on a phone yet.
- **Push.**
  See the note at the end of "Once: set up TestFlight".

---

## Apple's documentation

Read on 2 November 2026.
Apple changes these pages; when a rule here and Apple's page disagree, Apple's page wins.

Phone over Wi-Fi or the cable:

- [Running your app on simulated or physical devices](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices): signing in, choosing the phone, Run, registering the phone.
- [Managing your simulated and physical devices in Device Hub](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub): Trust, pairing by cable, pairing over Wi-Fi with **Pair Nearby Device…** from iOS 27, running over Wi-Fi with IPv6 after pairing, pairing again after an iOS update.
- [Enabling Developer Mode on a device](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
- [Developer account overview](https://developer.apple.com/support/compare-memberships/): a Personal Team's 7-day limit.
- [Provisioning profile updates](https://developer.apple.com/help/account/provisioning-profiles/provisioning-profile-updates/): the online check the first time a newly signed app opens.

TestFlight:

- [Apple Developer Program](https://developer.apple.com/programs/): TestFlight comes with the membership.
- [TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/): 100 internal and 10,000 external testers, review of the first build, 90 days.
- [Add a new app](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/): the app record and the agreement.
- [Provide test information](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/)
- [Add internal testers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/): roles and automatic distribution.
- [Invite external testers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/): groups, public links, TestFlight App Review.
- [Distributing your app for beta testing and releases](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases): Archive, Organizer, Distribute App and the build number.
- [Upload builds](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)
- [Provide export compliance information for beta builds](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-export-compliance-information-for-beta-builds/): reference for compliance questions if App Store Connect asks.
- [ITSAppUsesNonExemptEncryption](https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption): the encryption declaration added to `ios/Info.plist` to answer this in advance.
- [App privacy and data use](https://developer.apple.com/app-store/app-privacy-and-data-use/): context for the privacy manifest in `ios/PraiseLineup/PrivacyInfo.xcprivacy`.
- [aps-environment](https://developer.apple.com/documentation/bundleresources/entitlements/aps-environment): how Xcode sets the push setting.
- [Testing apps with TestFlight](https://testflight.apple.com/): the tester's side, iOS 16 or later for TestFlight itself, 30 devices, automatic updates.
