# Play Skillfully: notes for Claude

The iOS app is in `ios/` (SwiftUI, iPhone and iPad, iOS 27). Project and target names stay `PraiseEverywhere`. Details of every test suite are in `ios/README.md`; the test layers are in `docs/TECH-SPEC.md` section 16.

## Build and test

Set the toolchain first: `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Unit tests, the same command the gate runs (`.no-mistakes.yaml`):

```sh
xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:PraiseEverywhereTests test
```

UI tests use the same command with `-only-testing:PraiseEverywhereUITests`, or one suite such as `-only-testing:PraiseEverywhereUITests/SettingsRowsUITests`. The gate device is the iPhone 18 Pro on the iOS 27.0 simulator.

- Run through the scheme, never a bare `-xctestrun`. The scheme's pre-actions stop the simulator's pasteboard link and keep the keyboard up. Without them the UI results are wrong. A simulator that has never run the tests needs `ios/Tools/close_pasteboard_link.sh <udid>` and `ios/Tools/keep_keys_on_screen.sh <udid>` run by hand first.
- Several simulators share the name `iPhone 18 Pro`. Pick one by id (`xcrun simctl list devices available`) with `platform=iOS Simulator,id=<udid>`, so parallel runs do not share a device.
- `TunerUITests` expects the microphone permission undecided: run `xcrun simctl privacy <udid> reset microphone com.rojcarranza.praiseeverywhere` first.
- Some suites skip unless set up: `LineupServerChurchUITests`, `SyncLiveTests` and `PushDeliveryUITests` need the test server or its environment variables, and `TwoDeviceJourney` needs its phases. Without them they skip, which is not a pass.
- Screenshot harnesses (`ChartStateScreenshots`, `SundayStageScreenshots`, `TeamToolsScreenshots`, `EditorScreenshots`) skip unless `TEST_RUNNER_PE_SHOTS_DIR` names a folder. Point it at the task's evidence folder, never the repository.

## When UI tests are the evidence

Unit tests prove the model and the rules. They do not show a screen. Run the UI suite that covers the screen you changed, and take the pictures from it, when a change:

- alters a page's layout, text size behaviour, navigation or the stage view: run its suite, and `StageModeUITests` for stage mode, on the iPhone 18 Pro. Add the iPad Pro 11 for the suites `ios/README.md` lists for it, and the iPhone Duo too when stage mode's layout changes;
- changes a sign-in, invite or onboarding flow: run `FirstRunUITests` or `WelcomeSignInUITests`;
- changes the accessibility of a page: run `AccessibilityAuditTests`.

Before each TestFlight build, run the stage mode test with networking off and the onboarding test with an invite code (`docs/TECH-SPEC.md` section 16). A change that only touches the domain, sync or import logic needs unit tests alone.
