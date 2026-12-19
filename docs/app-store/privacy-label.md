# App Store privacy label and listing checks

Answers for App Store Connect's App Privacy section, read from the app's code and from docs/PRIVACY-POLICY.md on this branch.
Check each against the live app before submitting.

## Data collected

| Data type | Collected | Linked to the person | Used for tracking | Purpose |
| --- | --- | --- | --- | --- |
| Contact info: name | Yes, when a person signs in to a team | Yes | No | App functionality |
| Identifiers: user ID (the account made by sign-in with Apple or Google) | Yes, when signed in | Yes | No | App functionality |
| Photos or videos: the optional profile photo (PLS-569) | Yes, when a person adds one while signed in | Yes | No | App functionality |
| User content: songs, setlists, dates, posts, notes | Yes, when signed in or synced to a team | Yes | No | App functionality |
| Diagnostics: crash data, performance data | Yes | No | No | App functionality |
| Usage data: product interaction (which screen, which practice tool was started with the kind of group and a bucket of days to the next date, that stage mode or a published setlist was used) | Yes, when signed in (`release.py upload` writes TELEMETRYDECK_APP_ID into every build it uploads) | No | No | Analytics |

Notes:
- "Just me" without signing in sends nothing, so it adds no entries.
- Tracking: No. The app has no tracking domains and no ads (docs/PRIVACY-POLICY.md, "Who sees it").
- Analytics: the privacy policy says anonymous usage is counted with TelemetryDeck while signed in.
  The app sends four TelemetryDeck signals (screen opened, practice started, stage mode used, setlist published) through `Analytics/Analytics.swift`; they carry no title, text, name or id, and the person is a hashed random number made on the install.
  Practice started names the tool (song page click, backing band, Tools metronome, tuner, a looped section or the tempo ladder), the kind of group open (just me, band or church) and the days to the person's next date as none, 0, 1, 2-3 or 4+, all fixed words; the row stays product interaction, not linked, not tracking, so the answers in App Store Connect do not change.
  The label row above is for them.

## Manifest and label

ios/PraiseLineup/PrivacyInfo.xcprivacy declares the name, user ID, user content and photos (the profile photo) as collected and linked, along with crash and performance data (PLS-337) and product interaction usage data (PLS-292).
It matches the table above.
Keep the two in step: if the label changes, change the manifest too.

## Other App Store Connect answers

- Privacy policy URL: https://praiselineup.com/privacy, served by the live server (PLSB-48).
  Goes live with the PLSB-41 deploy.
- Support URL: https://praiselineup.com/support (PLSB-48).
  Goes live with the PLSB-41 deploy.
- Age rating: the questionnaire must answer user-generated content (posts, team feed) as Yes.
  Expect 12+ or higher; the policy says 16+ to join a team.
- Account deletion: Settings has Delete my account (docs/PRIVACY-POLICY.md, "Removing your data"), which guideline 5.1.1(v) asks for.
- Export compliance: uses only standard HTTPS and the platform's own encryption.
