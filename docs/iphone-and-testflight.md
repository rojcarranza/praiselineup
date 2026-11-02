# Put Praise Everywhere on an iPhone

There are two ways to get the app onto a phone:

- **Your own iPhone, from this Mac, over a cable.** Xcode builds the app and installs it. Use this to try each update yourself.
- **TestFlight, for you and other people.** You upload a build to App Store Connect, and testers install it on their own phones with Apple's free TestFlight app, wherever they are.

## What has been tried on this project

| Step | Status |
|---|---|
| Build from `main`, sign with your team, install and open on your iPhone 16 Pro Max over the cable | Done on 2 November 2026. The Mac only reached the phone after a replug and a reset of the Mac's device service. |
| Sign in with Apple and an invite link on a real phone | Not confirmed yet. |
| Anything in TestFlight: app record, archive, upload, testers, review | **Not tried yet.** Part 2 comes from Apple's documentation, not from doing it here. |

## The facts this guide relies on

| What | Value |
|---|---|
| Bundle ID | `com.rojcarranza.praiseeverywhere` |
| Signing team | `GS774V78F4`, your individual Apple Developer Program membership |
| Signing | Automatic: Xcode makes and renews the certificates and profiles |
| Lowest iOS | iOS and iPadOS 27.0. Every phone, yours and each tester's, needs iOS 27 or later. |
| Version | 0.1.0, build 1 |
| Server | The test server, `https://pe-staging-787719535233.europe-west4.run.app`, which holds test data. Every build, TestFlight included, talks to it until the live server exists. A phone reaches it over any network; the Mac does not need to be on. |

These come from `ios/PraiseEverywhere.xcodeproj/project.pbxproj`, `ios/PraiseEverywhere.entitlements` and `ios/PraiseEverywhere/Account/APIClient.swift`. If one of them changes, change this table too.

---

## Part 1: your own iPhone, over the cable

You need this Mac with Xcode 27.1 or newer, a USB-C cable that carries data (some cables only charge), and your iPhone.

### Once: get the Mac and the phone ready

1. **Sign in to Xcode.** Open Xcode, choose **Xcode > Settings > Apple Accounts**, and add the Apple Account that holds your developer membership.
2. **Update the phone.** On the iPhone, open **Settings > General > Software Update** and install iOS 27 or later. The app does not install on an older iOS.
3. **Plug the phone straight into the Mac**, not through a hub, and unlock it. When it asks **Trust This Computer?**, tap **Trust** and enter your passcode.
4. **Open the project.** In Finder, open your copy of the project (on this Mac, `~/Dev/github.com/rojcarranza/praise-everywhere`) and double-click `ios/PraiseEverywhere.xcodeproj`.
5. **Pair the phone.** In Xcode's toolbar, click the run destination menu (the device name beside the scheme name **PraiseEverywhere**) and choose **Manage Devices…**. Device Hub opens. Select your iPhone in the sidebar and click **Pair** if it shows.
6. **Turn on Developer Mode.** On the iPhone, open **Settings > Privacy & Security > Developer Mode** and turn it on. Tap **Restart**. After the restart, confirm with **Enable** and your passcode. The switch only appears once pairing has started in step 5.
7. **Check signing.** In Xcode's left sidebar, click the blue **PraiseEverywhere** project, then the **PraiseEverywhere** target, then **Signing & Capabilities**. **Automatically manage signing** should be on, with your developer team (`GS774V78F4`). If a **Register** button appears, click it: it adds your phone to your team.

The first run registers the phone with your team and makes a signing profile that includes it. That was done for your iPhone 16 Pro Max on 2 November 2026, so you only repeat steps 3 to 7 for a new phone, a phone that was reset, or after an iOS update (Apple asks you to pair again after one).

### Each update

When a change is merged, it is on `main` on GitHub. To put it on your phone:

1. **Get the latest code.** Open `ios/PraiseEverywhere.xcodeproj` as above, choose **Integrate > Pull…**, pick `origin/main`, and click **Pull**. Your copy should be on the `main` branch, as it is unless you changed it. If Pull asks you to sign in to GitHub and you would rather not, use the one line in the box below.
2. **Plug in and unlock the phone.**
3. **Choose your iPhone** in the run destination menu.
4. **Press Run**: the ▶ button, **Product > Run**, or ⌘R. Xcode builds the app, installs it and opens it on the phone. Keep the phone unlocked until the app opens.
5. **Click Stop** (■) when you are done, or just unplug. The app stays on the phone.

Each run replaces the copy on the phone and keeps your sign-in and data. A phone holds one copy of the app, so a copy from Xcode and a copy from TestFlight replace each other.

After the first pairing over the cable, Xcode can also install over Wi-Fi when the phone and the Mac are on the same network. The cable is the dependable way.

<details>
<summary>Getting the latest code from Terminal instead</summary>

```sh
git -C ~/Dev/github.com/rojcarranza/praise-everywhere pull
```

</details>

### When Xcode does not see the phone

Try these in order.

1. Unlock the phone and keep it unlocked.
2. Unplug and plug in again, straight into the Mac with a data cable. On 2 November the Mac saw no iPhone at all until it was replugged.
3. If you missed **Trust This Computer?**, unplug, restart the phone, and plug it in again.
4. Check that **Settings > Privacy & Security > Developer Mode** is on.
5. Open **Manage Devices…** from the run destination menu and click **Pair** if the phone shows it. After an iOS update the phone has to be paired again.
6. If Device Hub lists the phone but Xcode will not build to it, or the phone stays "connecting": quit Xcode, unplug the phone, restart the Mac, and try again. Restarting resets the Mac's device service, which is what finally opened the connection on 2 November.
7. If the phone says **Untrusted Developer**, open **Settings > General > VPN & Device Management**, tap your developer account and trust it.
8. If the app installs but does not open the first time, connect the phone to the internet and open it again. Apple checks a newly signed app online the first time it opens.

### How long your copy keeps working

- A **free** Apple Account (a "Personal Team" in Xcode) makes copies that stop opening after **7 days**.
- Praise Everywhere is signed with your **paid** membership team, `GS774V78F4`, so that 7-day limit does not apply. Apple's pages do not say how long a paid team's copy lasts. If the app ever stops opening, plug in and press Run: Xcode renews the signing and installs again.

<details>
<summary>The whole cable install from Terminal instead</summary>

Find the phone's identifier once (the long code in the Identifier column):

```sh
xcrun devicectl list devices
```

Then, for each update, with `<phone>` replaced by that identifier:

```sh
cd ~/Dev/github.com/rojcarranza/praise-everywhere && git pull
xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere \
  -destination 'platform=iOS,id=<phone>' -derivedDataPath /tmp/pe-phone \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
xcrun devicectl device install app --device <phone> \
  /tmp/pe-phone/Build/Products/Debug-iphoneos/PraiseEverywhere.app
xcrun devicectl device process launch --device <phone> com.rojcarranza.praiseeverywhere
```

If the phone is listed but the build cannot reach it, this resets the Mac's device service without a restart (macOS starts it again on its own):

```sh
pkill -f CoreDeviceService
```

</details>

---

## Part 2: TestFlight, for you and other testers

> **Not tried on this project yet.** Nothing in this part has been done for Praise Everywhere: no App Store Connect record is confirmed, nothing has been uploaded, and there are no testers. The steps and rules come from Apple's documentation, listed at the end and read on 2 November 2026. Expect small differences the first time, and correct this guide once you have done it.

TestFlight is Apple's way to hand out test copies. You upload a build to App Store Connect; testers install Apple's free TestFlight app and get your build through it. Each build works for 90 days.

### Two kinds of testers

| | Internal testers | External testers |
|---|---|---|
| Who | People on your App Store Connect account with the Account Holder, Admin, App Manager, Developer or Marketing role | Anyone else, invited by email or a public link |
| How many | Up to 100 | Up to 10,000 for the app |
| Apple's review | Apple's pages tie review to external testers only | The first build gets a full TestFlight App Review; later builds of the same version might not need one |
| Good for | You, and anyone who helps build the app | Your church's musicians and the churches you interview |

To make someone an internal tester you first add them as a user of your App Store Connect account (**Users and Access**), which also lets them into App Store Connect. For most church members, external testing fits better.

### Once: set up TestFlight

1. **Check the membership is active.** Sign in at [developer.apple.com/account](https://developer.apple.com/account) and look at the membership's renewal date. TestFlight is part of the paid Apple Developer Program.
2. **Accept the latest agreement.** In [App Store Connect](https://appstoreconnect.apple.com), open **Business** and accept any agreement waiting there. Apple does not let you add an app until the Account Holder, you, has signed the latest one.
3. **Create the app record.** In App Store Connect, open **Apps**, click **+**, choose **New App**, and fill in:
   - Platform: **iOS**.
   - Name: **Praise Everywhere**. If another app already uses it, App Store Connect says so and you choose another.
   - Primary language: the language of the app's text.
   - Bundle ID: **com.rojcarranza.praiseeverywhere**. It should be in the list, because Xcode registered it for the cable install; that is not confirmed.
   - SKU: a label of your own that you will not reuse, for example `praiseeverywhere`.
   - User Access: **Full Access**.

   If you skip this step, Xcode asks for the same details and creates the record during your first upload.
4. **Fill in the test information.** In the app's **TestFlight** tab, click **Test Information** in the sidebar (under **Additional**). Enter a **Beta App Description**, which is required, and a **Feedback Email**, where testers reach you. External testing needs them, and TestFlight App Review also asks for your contact details.
5. **Make an internal group.** In the TestFlight tab, click **+** next to **Internal Testing**, name the group (for example "Me"), and tick **Enable automatic distribution**, so every new build reaches it without a step from you. Add yourself.
6. **Make an external group** when you want other people. Click **+** next to **External Testing** and name it, for example "Church musicians". An internal group has to exist first.

Push notifications need no change in the project. The project's push setting says `development`, but Apple's documentation says Xcode sets it from the signing profile, and TestFlight builds use `production`. The app already tells the server it is a production build whenever it is not a debug build (`ios/PraiseEverywhere/Notifications/PushModel.swift`). Whether the test server can send pushes to TestFlight phones has not been tried.

### Each update: archive and upload

1. **Get the latest code**, as in part 1 (**Integrate > Pull…**).
2. **Choose Any iOS Device** in the run destination menu, not a simulator and not your phone.
3. **Choose Product > Archive.** Xcode builds the release version of the app. When it finishes, the **Organizer** window opens with the new archive selected. You can open it any time with **Window > Organizer**.
4. **Click Distribute App**, choose **TestFlight & App Store**, and click **Distribute**. Xcode signs the build for distribution, gives it a new build number and uploads it. Choose **TestFlight Internal Only** instead for a build that must never go beyond your internal testers.
5. **Wait for Apple's email** saying the build has finished processing. Only then does it appear in App Store Connect.
6. **Answer the encryption questions.** In App Store Connect, open the app's **TestFlight** tab. If the build says **Missing Compliance**, click it and answer the export compliance questions. App Store Connect asks for every upload, because the project does not answer them in advance; Apple's page explains which answer fits.

Every upload needs a build number that has not been used before, and **TestFlight & App Store** raises it for you. To give testers a new version number (now 0.1.0), change **Version** in the target's **General** tab; that is a change to the project, made like any other.

### Send the build to testers

- **Internal group with automatic distribution:** nothing to do. Testers get an email and a notification in TestFlight.
- **External group:**
  1. Select the group, click **Add Builds** (or **+** next to **Builds**), choose the build, and write what you want tested.
  2. Tick **Automatically notify testers**.
  3. Click **Submit Review** or **Start Testing**, whichever App Store Connect shows for the build.
  4. Wait for TestFlight App Review. The first build gets a full review; later builds of the same version might not. Only one build of a version can be in review at a time, and you can submit up to six builds in 24 hours. Apple emails you when it is approved; Apple does not say how long review takes.
  5. Invite people: click **+** next to **Testers** and enter email addresses, or click **Create Public Link** and share the link. Anyone who has the link can join, so set a tester limit if you want one.

Apple's reviewer has to be able to use the app. Anyone can sign in with Apple and create a church on the test server, so a demo account should not be needed; say so in the notes for the reviewer.

### What a tester does

Send your testers these steps:

1. Make sure your iPhone or iPad runs **iOS 27 or later** (**Settings > General > Software Update**). Praise Everywhere needs it.
2. Install **TestFlight** from the App Store.
3. On the phone, open the invitation email and tap **View in TestFlight**, or tap the public link.
4. Tap **Accept**, then **Install**. Praise Everywhere appears on the home screen.
5. Open it and sign in with Apple. The app uses a test server, so everything you enter is test data.
6. When a new build arrives, TestFlight sends a notification: open TestFlight and tap **Update**. You can also turn on automatic updates in TestFlight.
7. To send feedback, take a screenshot while in the app and share it as beta feedback, or send it from the TestFlight app.

A tester can install the build on up to 30 of their devices.

### How long a build lasts

Each TestFlight build works for **90 days** from its upload, and TestFlight shows the days left under the app's name. After that the tester cannot open it until a newer build arrives, so upload a new build at least every 90 days while people are testing. You can also end a build early in App Store Connect.

### Things that are specific to this app

- **The test server.** Every TestFlight build talks to the test server and its test data, as the phone build does. Tell testers not to rely on what they enter.
- **Sign-in.** A TestFlight build always uses Apple's own sign-in sheet; the test sign-in the automated tests use only exists in debug builds.
- **Invite links.** A link such as `https://pe-staging-787719535233.europe-west4.run.app/join/<code>` is meant to open the app on a tester's phone too, because the test server tells Apple that `/join/` links belong to `GS774V78F4.com.rojcarranza.praiseeverywhere`. Not tried on a phone yet.
- **Push.** See the note at the end of "Once: set up TestFlight".

---

## Apple's documentation

Read on 2 November 2026. Apple changes these pages; when a rule here and Apple's page disagree, Apple's page wins.

Phone over the cable:

- [Running your app on simulated or physical devices](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices): signing in, choosing the phone, Run, registering the phone.
- [Managing your simulated and physical devices in Device Hub](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub): Trust, pairing by cable and by Wi-Fi, pairing again after an iOS update.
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
- [Provide export compliance information for beta builds](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-export-compliance-information-for-beta-builds/) and [ITSAppUsesNonExemptEncryption](https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption): why App Store Connect asks about encryption for every upload.
- [aps-environment](https://developer.apple.com/documentation/bundleresources/entitlements/aps-environment): how Xcode sets the push setting.
- [Testing apps with TestFlight](https://testflight.apple.com/): the tester's side, iOS 16 or later for TestFlight itself, 30 devices, automatic updates.
