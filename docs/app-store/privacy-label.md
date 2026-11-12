# App Store privacy label and listing checks

Answers for App Store Connect's App Privacy section, read from the app's code and from docs/PRIVACY-POLICY.md on this branch. Check each against the live app before submitting.

## Data collected

| Data type | Collected | Linked to the person | Used for tracking | Purpose |
| --- | --- | --- | --- | --- |
| Contact info: name | Yes, when a person signs in to a team | Yes | No | App functionality |
| Identifiers: user ID (the account made by sign-in with Apple or Google) | Yes, when signed in | Yes | No | App functionality |
| User content: songs, setlists, dates, posts, notes | Yes, when signed in or synced to a team | Yes | No | App functionality |
| Diagnostics: crash data, performance data | Yes | No | No | App functionality |

Notes:
- "Just me" without signing in sends nothing, so it adds no entries.
- Tracking: No. The app has no tracking domains and no ads (docs/PRIVACY-POLICY.md, "Who sees it").
- Analytics: the privacy policy says the server counts anonymous usage. Only mark usage data if that is kept. No in-app analytics SDK exists yet (PLS-292 would add one, and this label must then change with it).

## Mismatch to fix in code

ios/PraiseLineup/PrivacyInfo.xcprivacy declares only Crash data and Performance data, both not linked. It does not declare the name, user ID or user content above. Apple expects the privacy manifest and the App Store label to agree, so the manifest should be brought in line before submission. This change does not touch the manifest; it is a follow-up.

## Other App Store Connect answers

- Privacy policy URL: needs a public address for docs/PRIVACY-POLICY.md. None exists yet. Hosting it is an owner step.
- Support URL: required by App Store Connect. Use the same public page as the privacy policy, or a page that gives the contact address.
- Age rating: the questionnaire must answer user-generated content (posts, team feed) as Yes. Expect 12+ or higher; the policy says 16+ to join a team.
- Account deletion: Settings has Delete my account (docs/PRIVACY-POLICY.md, "Removing your data"), which guideline 5.1.1(v) asks for.
- Export compliance: uses only standard HTTPS and the platform's own encryption.
