# Jubal: brief for the design team

| | |
|---|---|
| **For** | The design team that delivered the design system on 28 October 2026 (then named Praise Everywhere) |
| **From** | Roj Carranza, owner |
| **Date** | 2026-11-02 |
| **Read with** | [PRD.md](PRD.md) sections 6.2, 7 and 9; the wireframe [redesign/wireframe.html](redesign/wireframe.html); your own system in [`design-system/`](../design-system/) |

## What we are asking for

The worship team app becomes **Jubal** (formerly Play Skillfully): one app for a solo player, a band or a church team. The name comes from Psalm 33:3, "play skillfully", and is now simply Jubal. It points to the Bible without shutting out players who are not in a church.

Please draw the new design on top of your existing system. The structure is settled and drawn as a wireframe; the look, the mark and the detail are yours.

## What to deliver

1. **Name and mark.** A logo, an app icon and a wordmark for Jubal. Today's mark, "Praise" in Caveat Brush with "EVERYWHERE" under it, no longer fits. Treat the mark as provisional until a full trademark clearance search is done (PRD risk 13; only a knockout search has run).
2. **A short home-screen name.** iOS cuts long names under the icon, so "Jubal" may show as abbreviated. Confirm the name that sits under the icon (PRD risk 8).
3. **Voice for three audiences.** A solo player, a band and a church team read the same app. Faith words appear only inside a church group (PRD 7.1). Your brand line, "green, new life feel for worshipping the Lord", keeps its green; widen what it means.
4. **The UI kit, redrawn for direction B.** Every screen marked New or Changed in the screen table below, on iPhone and iPad, in light and dark.
5. **New components.**
   - The four choice cards on How will you play?
   - Group tags (Church, Band, Mine) and group chips for Library.
   - Date rows with weekday, day, title, group and a kind tag, for Lineup and Schedule.
   - Set headers ("Set 1 · 5 songs") and the stage mode set marker ("Set 1 · Song 1 of 5").
   - The free-songs counter ("8 of 30 free songs").
   - The Add to chooser in Add song.
   - The Plus sheet and the Leave sheet.
6. **iPad.** A sidebar listing Lineup (or the first tab's name), Library, Tools and each group by name, with Settings behind the avatar. iPad works in landscape on a music stand.

## What stays

- Your palette, type (Newsreader, Figtree, JetBrains Mono), spacing, radii, shadows and components.
- The song chart, its five-button dock, stage mode and Tools. They change only in words ("setlist", "Stage Focus") and in stage mode running across sets.
- Every church feature: This Sunday, CCLI details, SongSelect import, devotions and prayer requests. A person in one church only still sees today's four tabs: Sunday, Library, Tools and Team.

## The product on one page

A person starts in one of three ways, and can add more groups later:

- **Just me:** your own songs, charts, a click, a tuner and stage mode. No account needed.
- **A band:** shared songs and setlists, gigs and rehearsals with a place and one or more sets, and a feed for announcements and notes.
- **A church team:** everything the app does for worship teams today.

The first and fourth tabs follow who is using the app (PRD 7.2):

| Who is using it | Tab 1 | Tab 2 | Tab 3 | Tab 4 |
|---|---|---|---|---|
| Just me | Practice | Library | Tools | Groups |
| One band | Gigs | Library | Tools | Band |
| One church | Sunday | Library | Tools | Team |
| Two or more groups | Lineup | Library | Tools | Groups |

- **Lineup** lists every group's coming dates, soonest first.
- A date's songs are its **setlist**, in churches too ("Setlist · 5 songs").
- **Library** holds every song the person can see, with a chip for each group.
- Adding your song to a group gives the group its own copy.
- Anyone can join any group with a code or link, and leave from the group's Members page.
- The words for each kind of group are in PRD 7.7.

Prices (PRD section 9): the download is free; churches and joining stay free; **Plus** is one $14.99 purchase with no subscriptions, for unlimited songs of your own and sync between iPhone and iPad.

## The wireframe

Open [redesign/wireframe.html](redesign/wireframe.html) in any browser from a clone of the repository. It needs no network: it uses the app's own font files.

- **Who is using it** switches between Just me, a band, a church, and a person in a band and a church.
- **Start from Welcome** walks the first run.
- The buttons beside the phone jump to each screen; the note above them says what changed on that screen.

The wireframe uses your tokens so it reads like the app, but it is a guide to structure and content, not a visual design. Improve the layout, hierarchy and detail freely; keep the screens, their contents and the words.

![First run: Welcome, How will you play?, Start your band, Create a church, Join a group and Invite](redesign/first-run.png)

![The first tab for each person: Practice, Next gig, This Sunday and Lineup, then stage mode](redesign/first-tab.png)

![Library, Add song, Tools and the Plus sheet](redesign/library-tools-plus.png)

![Groups, a band's and a church's feed, a band's schedule and members, and the Leave sheet](redesign/groups.png)

## Screens

Numbers match PRD section 7.3, which has every screen's contents and states. Numbers are stable because the app's code refers to them; 13 and 14 were removed earlier and stay unused.

| # | Screen | Status | In the wireframe | States to draw |
|---|---|---|---|---|
| 1 | Welcome | Changed | Yes | No network |
| 2 | How will you play? | Changed | Yes | |
| 3 | Create a church | Changed | Yes | |
| 4 | Join a group | Changed | Yes | Invite expired; already a member; joining a second group |
| 5 | Invite | Changed | Yes (band) | Band and church words |
| 6 | This Sunday | Changed | Yes | No setlist yet; offline |
| 7 | Setlist | Changed | No | Church, and band with sets |
| 8 | Setlist editor | Changed | No | Draft and published; adding a set |
| 9 | Stage mode | Changed | Yes | Between sets; last song of the last set |
| 10 | Library and Add song | Changed | Yes | Empty; 30 of 30 used |
| 11 | Song chart | As today | No | "Not the band's key"; a group's copy |
| 12 | Song editor | As today | No | Editing a group's copy |
| 15 to 17 | Tools | As today | Placeholder | |
| 18 | Feed | Changed | Yes | Church and band feeds; empty |
| 19 | New post | Changed | No | Church kinds and band kinds |
| 20 | Schedule | Changed | Yes (band) | Church and band |
| 21 | Members | Changed | Yes (band) | Leader editing roles |
| 22 | Settings | Changed | No | Just me not signed in; Plus bought |
| 23 | Owner admin | Changed | No | |
| 24 | Start your band | New | Yes | |
| 25 | Practice | New | Yes | No songs; 30 of 30; with Plus |
| 26 | Next gig | New | Yes | Nothing planned; a rehearsal |
| 27 | Lineup | New | Yes | Nothing planned; offline |
| 28 | Date page | New | No | Gig, rehearsal and service |
| 29 | New date | New | No | Gig and rehearsal |
| 30 | Paste chords and lyrics | New | No | Nothing pasted; lines not understood |
| 31 | Combine songs | As today | No | |
| 32 | Groups | New | Yes | Just me; two groups |
| 33 | Leave a group | New | Yes | Only leader |
| 34 | Plus | New | Yes | Buying; bought; restore found nothing |

## Flows to show

PRD section 7.4 lists all 17. The new ones matter most:

- 10, Just me starts, with no sign-in.
- 11, a band starts and invites.
- 12, joining a second group turns Sunday into Lineup.
- 13, leaving a group.
- 14, planning a gig.
- 15, gig night across sets.
- 16, buying Plus, then restoring it on a new iPad.
- 17, adding your song to the band as a copy.

## Sample content

Use only public-domain songs and invented people (PRD 7.5). In short:

- Riverside Church's Sunday band, led by Anna Visser.
- The Wanderers, a band led by Sam Mulder.
- Ruth Jansen plays drums in both groups.
- Traditional songs such as Wayfaring Stranger and Scarborough Fair, and hymns such as Amazing Grace.

## Rules that still hold

- Controls at least 28 by 28 points; text that grows to 200%; VoiceOver labels on every control (PRD 7.1).
- Stage mode dark by default; an "offline" badge, never a blocking error.
- SF Symbols in the app. Lucide stand-ins in the kit are fine, as before.
- Say what the app is: the name can sound like a lessons app (PRD risk 12).

## What to send back

1. A new zip of the whole design system. We replace [`design-system/delivered/`](../design-system/delivered/) with it as one piece, as with the first delivery.
2. In it, an updated `github.md` and `ui_kits/ios/README.md` that map your screens to the numbers above (1 to 34).
3. The logo and wordmark as SVG, and the app icon as a 1024 by 1024 master.
4. Any new font with a licence that lets the app bundle it, such as the SIL Open Font License, with the licence text.
5. Your questions for the owner, as a list.

## Not part of this brief

- App Store listings and screenshots.
- The Band purchase, which comes after the Android app (PRD 6.4, Q18).
- Android.
