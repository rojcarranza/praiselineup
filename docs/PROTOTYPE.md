# PraiseLineup (formerly Jubal, then Praise Everywhere): wireframe prototype (scope)

> **Frozen and superseded (2 November 2026).** The app is now PraiseLineup, and its design comes from [DESIGN-BRIEF.md](DESIGN-BRIEF.md), PRD section 7 and the wireframe [redesign/wireframe.html](redesign/wireframe.html). This prototype shows the round 7 app: the name Praise Everywhere, five tabs including Practice, and church teams only. It is kept for its song chart, stage mode and Tools states, which have not changed. Where it differs from the PRD, the PRD wins, and it is no longer updated when the PRD changes.

This file defines the clickable wireframe prototype of the app, then named Praise Everywhere. It belongs to the [PRD](PRD.md), section 7.6, and used PRD sections 7.3 (screens), 7.4 (flows) and 7.5 (sample content) of round 7 as its only source.

It is a scope document and a way to try the product on paper. It is **not** a design and **not** iOS code. It exists so that screens, concepts and user flows can be reviewed, clicked through and argued about before any Swift is written or any visual design is drawn.

## 1. How to open it

The prototype is plain HTML, CSS and JavaScript in [`prototype/`](prototype/). It needs no install, no build and no network.

| Way | How |
|---|---|
| Any browser | Double-click `docs/prototype/index.html`. |
| Lavish Editor | Run `lavish-axi docs/prototype/index.html`. Select any element, write a note such as "make Key bigger", and the note reaches the builder. |

Files, all flat in one folder (Lavish reads sibling files by relative path only):

| File | Holds |
|---|---|
| `index.html` | The page: switches, navigator, device frame, notes panel, Map view and the engine that runs flows. |
| `wireframe.css` | Grayscale wireframe styling, clean and sketch styles. |
| `screens.js` | The 23 screens, 8 concept pages, sample data and the screen notes. |
| `flows.js` | The 9 key flows as steps. |

## 2. What you see

- **Switches (top).** Role (Leader · Anna, Member · Esther, Owner · Roj), Network (Online, Offline), Device (iPhone, iPad sideways), Style (Clean boxes, Sketch), Tap hints (On, Off), View (Prototype, Map) and Reset data.
- **Navigator (left).** The 9 flows, the 23 screens grouped by tab, and the 8 concepts.
- **Device frame (middle).** Every screen is drawn on an iPhone (393 by 852 points, drawn at about 0.8). The song chart (11) and stage mode (9) can also be drawn on an iPad held sideways (1194 by 834 points, drawn smaller).
- **Flow bar (above the frame).** While a flow plays it shows the flow name, "step n of N", the instruction, Back, Skip step and End flow. The control to tap has a dashed outline and a "tap" tag. The last step shows "Flow complete."
- **Notes panel (right).** The screen number and name, its PRD reference, purpose, states (each playable state is a button), notes, the flows and concepts that touch the screen, and "Seen as" (role, offline, iPad).
- **Map view.** All 23 screens as thumbnails grouped by tab, drawn live in the selected role and network, with the flows and concepts below. Click a thumbnail to open that screen.

Only grays are used. Stage mode is dark (or light when set so in Settings); everything else is light grayscale.

## 3. What is real and what is fake

| Real | Fake |
|---|---|
| Key spelling with sharps and flats, per song | All data: people, church, songs, dates (PRD 7.5) |
| Capo shapes, and the "Capo 2: play G shapes, sounds in A" badge | Sign in, invites, notifications (buttons stand in) |
| 1 4 5 (Nashville) numbers | Anything saved: a reload returns everything to its start |
| Tap tempo (tap the button in time) | Audio files, the tuner's microphone, the waveform |
| Beat lights, count-in, auto-scroll; a click tick made by the browser | Search, typing in fields (fields are pictures of filled fields) |
| Ready counts across This Sunday, Practice and Lineup | Team ready counts (derived from the real count, for show) |
| Role and offline differences; owner admin only for the owner | Version 1.1 features (not drawn) |

## 4. Screens (PRD 7.3)

"Playable states" are the buttons in the notes panel; Role and Network switches apply everywhere.

| # | Screen | Tab | Playable states | Flows |
|---|---|---|---|---|
| 1 | Welcome | First run | No network | 1, 2 |
| 2 | Create or join | First run | One state | 1 |
| 3 | Create a church | First run | One state | 1 |
| 4 | Join a church | First run | Normal, invite expired, already a member | 2 |
| 5 | Invite | First run | One state | 1 |
| 6 | This Sunday | Sunday | Normal, no church yet, no lineup yet, offline | 1, 2, 3, 4, 7 |
| 7 | Lineup | Sunday | Leader and member views | 1 |
| 8 | Lineup editor | Sunday | Draft, published | 1 |
| 9 | Stage mode | Sunday | Offline, last page of the last song, light appearance, long press on a chord | 4 |
| 10 | Song list | Library | Normal, empty library | 1, 6, 8 |
| 11 | Song chart | Library | Capo on, not the team key, lyrics only, chord sheet, metronome with auto-scroll, practice tempo, notes shown and hidden, two columns, iPad fitted, pages when too long, dark | 7, 8, 9 |
| 12 | Song editor | Library | Normal, conflict | 1, 6 |
| 13 | Practice list | Practice | Ready marks | 3 |
| 14 | Practice song | Practice | Click with count-in, section chips, mark ready | 3 |
| 15 | Own-audio player | Practice | Import, A and B loop, key and tempo steppers | 3 |
| 16 | Tuner | Practice | Six strings (pretend readings) | none |
| 17 | Metronome | Practice | Tap tempo, time signature, accent, count-in, saved tempos | none |
| 18 | Feed | Team | Normal, empty feed | 5 |
| 19 | New post | Team | Three post types, keep after 30 days | 5 |
| 20 | Rota | Team | Months, my services, leader assigns | none |
| 21 | Members and teams | Team | Change role, review queue | none |
| 22 | Settings | Settings | Notifications, appearance, stage appearance, text size, Worship Focus steps | none |
| 23 | Owner admin | Settings | Owner only | none |

Not drawn, on purpose: the chord diagram strip on the song chart, importing files, typing into fields, the second pass of every dialog.

## 5. Flows (PRD 7.4)

Each flow starts with its role and device set, plays step by step, and ends at "Flow complete." Skip step does the step for you.

| # | Flow | Role | Screens | Steps |
|---|---|---|---|---|
| 1 | A leader's first Sunday | Leader | 1, 2, 3, 5, 6, 10, 12, 8, 7 | 14 |
| 2 | A member joins | Member | 1, 4, 6 | 3 |
| 3 | Practice | Member | 6, 13, 14, 15 | 8 |
| 4 | Sunday | Member | 6, 9 | 3 |
| 5 | Prayer | Member | 18, 19 | 6 |
| 6 | Add a song | Leader | 10, 12 | 6 |
| 7 | Play it your way | Leader | 6, 11 | 9 |
| 8 | Practise with the beat | Leader | 10, 11 | 5 |
| 9 | The whole song on the music stand | Leader, iPad | 11 | 6 |

Stand-ins: "Open its link" on Welcome stands for tapping an invite link (flow 2); a notification banner on This Sunday stands for the push notification (flow 3).

## 6. Concepts

Concept pages explain a rule behind the screens. Each is listed in the navigator and linked from the screens it explains.

| # | Concept | Rule it explains | PRD |
|---|---|---|---|
| 1 | Same screens, two roles | Leaders see edit controls, members see the same screens read-only | 7.1 |
| 2 | Team key and my key | A leader's key choice is for the team or just for them; a member's is personal | 6.1 C, assumption 13 |
| 3 | Capo shapes | A capo changes the shapes you play, not the sounding key (try capo 0 to 5) | 6.1 C |
| 4 | The whole song on one screen | Fit, columns and pages | 7.1, 6.1 C |
| 5 | Offline is normal | What works offline; a small badge, never a blocking error | 7.1 |
| 6 | Ready marks, never scores | A check mark per song; no scores or streaks | 7.1 |
| 7 | Three library layers | Starter, church and licensed catalog (later) | 8 |
| 8 | My practice tempo and the team tempo | Slowing your click changes only your click | 6.1 C |

## 7. Scope

In scope: the 23 screens, 9 flows and 8 concepts above, iPhone for every screen, iPad sideways for the song chart and stage mode, the PRD 7.3 states, the role and offline switches.

Out of scope: colour and polish, real sign-in, a server, notifications, audio files, real pitch detection, saving data, version 1.1 features, Android, and any iOS code. The prototype does not change the PRD or TECH-SPEC.

## 8. Changing it

- The prototype is frozen at round 7 (see the note at the top). Changes to the PRD go to the PraiseLineup wireframe, `redesign/wireframe.html`, not to `screens.js` or `flows.js`.
- A flow step names the action the guide waits for (`t`). Add a step by adding an entry in `flows.js`.
- When a note from Lavish asks for a change, edit the file, then reload; the page keeps no state.
