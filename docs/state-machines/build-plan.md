# PLS-492: the build plan for PraiseLineup's implicit state machines

Written by the planner of PLS-492 on 17 Nov 2026.
It builds nothing by itself: the owner approves on the PLS-492 card first.

## What this is

The audit found 88 places where PraiseLineup keeps one state in several separate values (an implicit state machine).
The plan fixes them as 39 separate changes: 32 in the app (praiselineup) and 7 on the server (praiselineup-backend).
37 are new tasks; two are the filed tasks PLS-399 and PLS-418 with revised plans.
PLS-422 is narrowed and stays in the backlog.

This file is the index.
`build-plan-details.md` beside it holds, for each change, every place it takes with the audit's full record:
the values and states today, each fault with its place in the code, the second reader's corrections, the shape after, the first fix,
the break risks and the tests.

The audit read the app at commit ff71fd5 and the server at commit d053427, and ran nothing.
The code changes daily: read it again
before you build, and say in your report where a record no longer matches.

## The owner's answers

The card asks 20 questions.
The owner's submitted values win over this table; a question left unpicked takes the recommended value.
The first mate's task brief carries the actual values.

| Control | Recommended value | What it means | Other values |
| --- | --- | --- | --- |
| `conflict_deleted` | `bring-back` | A leader deletes a song while the person is asked whose version to keep: Use mine brings the person's version back as a new song and says a leader deleted the first one. | say-deleted: say the song was deleted and drop the person's version |
| `landing` | `just-me` | After Sign out, keep my songs, a person who began as Just me lands on Just me with their songs in view, as leaving their last group does. | welcome: land on Welcome, as today |
| `blocked` | `kept-may-leave` | Members of a blocked group keep the group on their phone with a notice that it is blocked; unsent changes are held; members may leave. | kept-no-leave: kept with the notice, nobody may leave / gone: the group is gone, as today |
| `member_song` | `own-song` | In a group, a member's Add song makes a song of their own, kept apart from the group's songs. | hide-add: hide Add song for members |
| `starter_tempo` | `hide` | On a starter song in a group, the team tempo is not offered, as Edit chart already does for starter songs. | save-as-group-song: offer it and save the song as a group song first |
| `playalong` | `pause` | Leaving Tools pauses a Play along recording, as the Tools click stops. | keep-playing: keeps playing with a control shown outside Tools |
| `edited_badge` | `edited` | After a leader edits a published setlist, the leader sees an Edited badge that says the team still sees the earlier setlist. | draft: Draft, as today |
| `discard_edit` | `not-now` | No Discard changes move in this build: name the states first; the move is one small addition later. | add-discard: add Discard changes in the same build |
| `badge_count` | `with-a-part` | A date's can't make it badge counts only people with a part on that date, as the rows count them. | everyone: everyone who answered, as the badge counts today |
| `moved_date` | `clear` | When a leader moves a date to another day, can't make it answers for the old day are cleared. | keep: they stay, as today |
| `guide` | `gone` | A finished Getting started stays gone for good. | returns: it comes back when a step becomes undone |
| `who_leads` | `first-leader` | With two leaders in stage mode, the first one in leads; a later leader follows and sees a Lead the team button. With one leader nothing changes: opening stage mode leads. | tap-to-lead: nobody leads until a leader taps Lead the team / every-leader: every leader's page turns move the team, as today |
| `follow_page` | `keep-following` | A follower who turns a page inside the song the leader is on keeps following; only moving to another song steps them out. | step-out: any page turn steps them out until Rejoin the leader, as today |
| `resume` | `carry-on` | After a phone call ends, the click and a Play along recording carry on by themselves where iOS allows it, as the pad does now. | stay-stopped: they stay stopped until tapped |
| `recording_leave` | `pause` | A song's recording pauses when the person moves to another song or leaves the song page, as stage mode already does. | keep-playing: keeps playing with a small control on every screen |
| `post_refused` | `marked` | A post the server refuses stays on its author's feed, marked as not sent, with Try again and Delete. | leaves-feed: the post leaves the feed with a short message |
| `apple_delete` | `remove-apple-only` | When Apple says a person deleted their Apple account but Google still opens their PraiseLineup account, the server removes only the Apple sign-in and keeps the account, its groups and songs. | delete-account: delete the account, as today |
| `invite` | `links-end` | When an admin removes a member, the group's open invite links stop working, and an admin shares a new one. | links-stay: links stay live for up to seven days, as today |
| `machine_list` | `map-files` | The list of machines lives in map files beside the code (.architecture.json), which Infinitary draws on a card and compares for each change. | one-document: one document under docs / none: the code is the list |
| `fable_pass` | `fable-misses` | One Fable reader for each of the 11 areas looks only for missed machines, beside the first builds. This is the planner's work, not a builder's. | none: keep these results / fable-all: run the whole audit again on Fable before any build |

## Rules for every change

1. One value holds the state, and one function makes every move.
2. The compiler refuses a write to that value from anywhere else.
3. A test first shows the fault, and tests pin only the moves the owner decided on the card.
   Use the cheapest layer that sees the intent
   (the project's own test rule): a pure machine gets unit tests, and a fault only a screen shows gets one UI test or one run on a phone.
4. The same change adds or updates the machine in the project's list of machines (see the change List of machines).

New machines use `after(_:)` for a pure step and `handle(_:)` when the step returns effects.
Existing names stay.
No shared state machine library.

## Limits every builder keeps

- Payment code stays untouched: `ios/PraiseLineup/Purchase/`, `Screens/Practice/PlusSheet.swift`, the server's `Sources/App/Plus/`, and every
  free-song limit check (for example the check inside `Store.add()`, and RemoveSong).
  Propose nothing there.
  PLS-301, PLS-291 and PLS-319 are on hold.
- Older app versions must get the same answers from the server.
  Server changes are additive.
- A server change that alters a saved answer re-records it; the app change that reads it syncs the contract files in its own pull request.
- Tests that pin today's behaviour stay, except where the owner picked a new answer on the card or the fix itself corrects the pinned fault.
  Known pins: `AccountTests` 294-311 (Welcome after Sign out, keep songs, for a group member), `LeaderFollowTests` 156 and 161-165
  (who leads and stepping out), `FirstRunFlowTests` 71-73 (signedOut resets the page), `GroupsTests` 365-373 (must keep passing).
- Deleting a test still needs the owner's approval.
- Each change opens from a GitHub issue, starts its pull request description with `Closes #N`, and has the checks it reaches run by hand before its push, as its own pull request.
- Changes to audio include a run of a phone call on a real phone, before and after.
- Secrets come from Infisical; never commit one or put one on a command line.
- Read `VISION.md` before judging or building, and keep the technical documents current, as the project's AGENTS.md says.

## Order

Changes in a row touch the same code and run in order.
Rows run side by side.
A change also waits for the changes named after "waits for".

- Rules: 1 List of machines
- Sync: 2 Sync fixes -> 3 Outbox value -> 4 Conflict choice -> 5 Sync status -> 6 PLS-418
- Session: 7 Launch fixes -> 8 Unknown values -> 9 PLS-399 -> 10 Push device -> 11 Blocked notice
- Library: 12 Library fixes -> 13 Song editor -> 14 Import run -> 15 Member's song
- Song: 16 Drawing undo -> 17 Newer chart -> 18 Team tempo -> 19 Song fixes
- Dates: 20 Dates fixes -> 21 Edit waiting -> 22 Ready marks -> 23 Who can make it
- Stage: 24 Stage fix -> 25 Leader follow -> 26 Audio run -> 27 Tools click
- Listen: 28 Listen fixes -> 29 Recording shown -> 30 Recording picker
- Team: 31 Shell fixes -> 32 Post delivery
- Server data: 33 Setlist state -> 34 App needs -> 35 Data fixes
- Server accounts: 36 Account fixes -> 37 Last admin -> 38 Refusal codes -> 39 Blocked group

Change 1 (List of machines) merges before any other change starts, so each later change can add its machine to the list.

Waits across rows:

- 6 PLS-418 waits for PLS-399, Outbox value.
- 9 PLS-399 waits for Outbox value.
- 10 Push device waits for PLS-399, App needs.
- 11 Blocked notice waits for Refusal codes, Blocked group.
- 15 Member's song waits for PLS-493.
- 17 Newer chart waits for Conflict choice.
- 18 Team tempo waits for PLS-487.
- 21 Edit waiting waits for Setlist state.
- 23 Who can make it waits for App needs.
- 25 Leader follow waits for App needs.
- 26 Audio run waits for PLS-511.
- 29 Recording shown waits for PLS-522.
- 30 Recording picker waits for PLS-522.
- 32 Post delivery waits for App needs.

Tasks named in the waits that are not part of this plan: PLS-487 (a leader's Save for team on their own song), PLS-493 (own songs in one group, built: they sit under Mine and the group's chip leaves them out, docs/PRD.md screen 10), PLS-511 (the backing band on the click), PLS-522 (sing-along versions in Listen).
PLS-488 merged on 17 Nov 2026.
PLS-509 and PLS-510 (church events) change the server's sync and the Schedule and Lineup pages; bring a branch up to date with them.

Changes that stop a loss of a person's work, to start first: Sync fixes, Outbox value, Conflict choice, PLS-418, Blocked notice, Library fixes, Song editor, Import run, Member's song, Drawing undo, Newer chart, Dates fixes, Listen fixes, Setlist state, Account fixes, Blocked group.

## The 39 changes

## Change 1: List of machines (the app, row Rules)

- Kind: documents and rules.
- Waits for: only the change before it in its row, if any.
- Owner's answers it follows: `machine_list` (recommended `map-files`).

What to build:

- This change adds no machine.
  It writes down the rules every later change follows, so it merges first.
- With the answer machine_list = map-files: write .architecture.json map files as the advanced-architecture runbook of Infinitary describes (its parts/map.schema.json is the format; check every file against it).
  One file at the project's top and one in each folder that holds machines.
  Name the 14 machines built under PLS-394 with their states and moves, read from the code, never from this plan: Edit chart sides (PLS-395), Setlist phase (PLS-396), Click owner (PLS-397), First-run flow (PLS-398), Stage run (PLS-413), Parked unsent changes (PLS-414), Date identity (PLS-415), Picture check walk (PLS-416), Calendar link (PLS-417), Edit chart focus (PLS-419), Chart follow (PLS-420), Recording status (PLS-421), Picture sheet row walk (PLS-423), Audio session owner (PLS-424).
  Map only machines a person would talk about; skip a flag with two states.
- With machine_list = one-document: the same content as one document under docs.
  With machine_list = none: only the AGENTS.md line.
- Add one line to AGENTS.md that points to the list and states the four rules: (1) one value holds the state and one function makes every move; (2) the compiler refuses a write to that value from anywhere else (private(set), or a private stored value behind the function); (3) a test first shows the fault, and tests pin only moves the owner decided; (4) the same change adds or updates the machine in the list.
- Naming for new machines: after(_:) for a pure step that returns the next value, handle(_:) when the step also returns effects.
  Existing names stay (ClickState.after, FirstRunFlow.handle, SetlistPhase.after, ChartEditSession.send, RecordingSession.handle).
  No shared state machine library.
- Update docs/ARCHITECTURE.md with a pointer to the list, as AGENTS.md's rule on technical documents asks.
- In the same change, correct docs/TECH-SPEC.md's sessions row: it lists sessions.last_used_at, which no model or migration has (server finding session-life).
- The server project gets its own top map file from the first server change that builds a machine there (Setlist state); every server change follows the same four rules.

## Change 2: Sync fixes (the app, row Sync)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: A change the server refused (`refused-change`); Unsent work the count misses (`waiting-outside-outbox`); Archived songs of a parked group (`parked-archived-songs`); Refused song removal stays hidden (`group-song-removal`).

What to build:

- Four small fixes, each the first fix of its place as the second reader corrected it.
- refused-change: after a refusal, clear the open group's since so the next pull reads the whole group once (my pick over re-reading only the refused thing: one line, and a refusal is rare).
  Clear the refusal line only when a round ends with nothing refused. sendSong refuses for a non-leader, and does not return silently.
  A refused create still stays on the phone; the full refused-change machine is not built here, since PLS-418 owns the refused event.
- waiting-outside-outbox: the count of unsent work also counts away dates changed offline and open conflict questions, so the sign-out warning and Settings stop under-counting.
  This stops a loss: sign-out drops away dates changed offline with no warning.
- parked-archived-songs: applyParkedSongs keeps an archived song and its version when the parked group's lineups use it, as applyChanges does for the open group, so a date in another group does not lose songs a leader removed from the library.
  The rule needs the parked group's lineups as input.
- group-song-removal: when a song removal is refused, unarchive the song unless a setlist uses it, so it shows again on that phone.
  Match both a removeSong and a song save that archives.
- Leave every free-song limit check as it is (payment code).

## Change 3: Outbox value (the app, row Sync)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: The change being sent (`outbox-in-flight`).

What to build:

- Build the Outbox value now, as its own change (my pick over building it inside PLS-418): one value holds the waiting changes and names the change on its way, so finishing or refusing acts on that change and never on whichever row is first.
- It needs no change to saved data.
  PLS-418 then builds its sent and refused events on it, and PLS-399 moves it into each group's rows.
- Also rename a queued removeSong when its song id changes, as the second reader found.
- Two traced faults drop a waiting change unsent today; the first test shows a delete queued during a save being dropped.

## Change 4: Conflict choice (the app, row Sync)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Your version or theirs (`song-conflict-choice`).
- Owner's answers it follows: `conflict_deleted` (recommended `bring-back`).

What to build:

- One value for the changed-on-the-server question: Use mine sets the base version to the version the person was shown (theirsVersion), so a teammate's newer edit is never replaced unseen.
- The deleted case follows the answer conflict_deleted.

## Change 5: Sync status (the app, row Sync)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Sync status hides the last outcome (`sync-status-outcome`); Update required told three ways (`app-too-old-status`).

What to build:

- Keep the last outcome of a sync apart from the running flag, so the Update the app banner and the Offline line stop blinking every 30 seconds.
- Fold in app-too-old-status: update required is told once, from this value; delete the stored minimumAppVersion nothing reads.

## Change 6: PLS-418 (the app, row Sync)

- Kind: a filed task with a revised plan.
- Waits for: PLS-399, Outbox value.
- Places it takes: Sync rows of a parked group (`parked-group-sync`).

What to build:

- PLS-418 exists (One sync round owns every group's sync rows).
  Revise its plan; do not file a second task.
- Still to build, four faults: parked changes are never sent; a group switch during a send drops a change; one write (recordSync) is unguarded; a parked song's edit is saved as Mine.
- Already fixed and dropped from its plan: three of its seven faults (PLS-414 and one later fix, commit 616c1b7).
- Plan changes: the round keeps the group id it started with; it builds on the Outbox value; a tempo, drawing or note on a parked song is queued to that song's own group (my pick over opening that group first: no group switch under the person, and it matches the accepted answer below); a parked-aware save beside add(), which leaves add()'s free-song limit check untouched; the Versions address for a parked song; the third-group move for Add to.
- The captain's accepted answer in PLS-418's goal stays: send parked changes in the background at each full sync.

## Change 7: Launch fixes (the app, row Session)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: First run still reads the session (`first-run-reads-session`); Launch refresh undoes a group switch (`restore-undoes-switch`); Account request status shared by screens (`account-request-status`); Invite code check answers late (`invite-code-check`).
- Shared places, and the half that belongs here: group-create-join-repeat (app half: send a clientID on create); What deleting an account does to groups (app half: the delete words).

What to build:

- Four small fixes on launch and first run, each the first fix of its place as corrected.
- first-run-reads-session: joined carries the group id, so a made page for that group closes; Sign out here sends signedIn; signedOut keeps an open create or join page (a typed band name is no longer lost).
  Also clear madeGroup.
  FirstRunFlowTests:71-73 pins the reset today and is re-typed by this fix.
- restore-undoes-switch: AccountModel.restore checks the token and the open group after each await.
  GroupsTests:365-373 must keep passing.
  The full shape stays in PLS-399.
- account-request-status: Welcome clears a failure on appear.
  No new type.
- invite-code-check: write the answer only for the code now typed; say offline when offline; run again on sign-in.
- App halves of two server places ride here. group-create-join-repeat: send a clientID when creating a group (an older server ignores the field).
  What deleting an account does to groups: correct the delete words in Screens/AccountExit.swift, which say group songs stay, to say a group where the person is the only member is deleted with its songs.

## Change 8: Unknown values (the app, row Session)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Server refusals and unknown values (`refusal-kinds`).
- Shared places, and the half that belongs here: refusal-kinds (step 1, app only).

What to build:

- Step 1 of refusal-kinds, in the app only: ServerRole and GroupKind gain an unknown case that any new value decodes to, and an answer the app cannot read is reported as its own kind, not as offline.
- It changes no server answer.
  Step 2 is the server change Refusal codes.

## Change 9: PLS-399 (the app, row Session)

- Kind: a filed task with a revised plan.
- Waits for: Outbox value.
- Places it takes: Landing page after a session ends (`session-end-landing`); Teammates' typed notes across groups (`shared-notes-parking`); Just me or several groups (`home-kind-rule`); Answers written to the open group (`group-answer-target`); Open group switched back by a late load.
- Owner's answers it follows: `landing` (recommended `just-me`).

What to build:

- PLS-399 exists (One session value says who is signed in and which group).
  Revise its plan; do not file a second task.
  All seven of its faults still stand (fault 5 is narrower).
- Plan changes: (1) Session.handle also returns the FirstRunFlow events and replaces RootView's three onChange handlers.
  (2) A failed read of the groups stays loadingGroups with a retry and never becomes noGroups.
  (3) A group's rows also hold teammates' shared typed notes (sharedLineNotes); groupGuide is already per group.
  (4) A parked group records whose it is (a user id on ParkedGroup).
  (5) Ship first: clearAccount parks the open group under the ended user, and parked groups list only while signed in (faults 1, 4 and 5).
- Five places fold in: the landing page after a session ends (answer landing; AccountTests:294-311 pins Welcome for a group member, which stays, and the Just me case follows the answer), shared typed notes across a group switch, the Just me or several groups rule (reconcileGroups forgets a dropped open group and opens none), answers written to whichever group is open, and the open group switched back by a late load.
- It waits for Outbox value, because it moves that queue into each group's rows.
  PLS-418 and Push device wait for it.

Shape since PLS-1101 (item 6, first half): the group rows machine holds every group the same way, in `SavedState.groups` under its church id, with the open group an id (`openGroupID`); fault 4's owner stays on each group.
There is no park, unpark or swap: opening a group moves the id (`Store.setAccount`), `Store.inGroup` points the store at another group for one call (`SavedState.focus`), and `SavedState.clearRows` is the one place a group's rows are emptied.
The saved file keeps its shape (TECH-SPEC section 6), so the machine's states are the same ones the person sees: open, held beside the open one, hidden and gone.

## Change 10: Push device (the app, row Session)

- Kind: one value built as a machine.
- Waits for: PLS-399, App needs.
- Places it takes: Push device registration (`push-device`); Push registration across sign-out; Push token life (`device-token`).
- Shared places, and the half that belongs here: device-token (app half: queued unregister).

What to build:

- One value for this phone's push registration, with the phases No token, Unsent, Sending, Sent, Failed and Removing.
- It ends three faults: a muted kind still arrives, a signed-out phone still gets the old account's notifications, and a new account on the phone gets none.
- App half of device-token: the unregister is queued so it is sent once the phone is online.
  The server half (delete a token Apple reports as gone) is in App needs.

## Change 11: Blocked notice (the app, row Session)

- Kind: one value built as a machine.
- Waits for: Refusal codes, Blocked group.
- Places it takes: A group the owner blocked (`blocked-group`).
- Shared places, and the half that belongs here: blocked-group (app half).
- Owner's answers it follows: `blocked` (recommended `kept-may-leave`).

What to build:

- The app half of blocked-group, built on the server's typed refusal codes: a blocked group keeps its rows and its unsent changes on the phone and shows a notice, per the answer blocked.
- The app reads the refusal code, never the status number or the words.
  It syncs the re-recorded saved answers (error-forbidden.json, churches.json) in this pull request.
- Older app versions keep today's behaviour; nothing here can change them.

## Change 12: Library fixes (the app, row Library)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Editing a parked group's song (`parked-song-edit`); Combine key goes stale (`combine-key`); Starter switch stale send (`starter-switch-stale-send`); Song archive mark lost on edit.

What to build:

- Four small fixes.
- parked-song-edit: canEditTeam is false for a song that is not in the open group's rows and is not the person's own, so a leader's edit to another group's song is no longer saved as a copy of their own (VISION: songs do not leave their group).
  The full parked-aware save belongs to PLS-418.
- combine-key: the key shown and the saved mix agree (one file).
- starter-switch-stale-send: the last flip of Starter songs wins.
- Song archive mark lost on edit: Edit as text keeps the archived mark.

## Change 13: Song editor (the app, row Library)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Song editor session (`song-editor-session`); iPad detail column drops unsaved work.

What to build:

- One session value for the song editor: the mode is fixed at open, the draft is compared with its opening draft, and leaving asks first (my pick over keeping an unsaved draft: Edit chart's leaving question is the house pattern, and a kept draft is a second saved thing to show and expire).
  The owner changed this in December 2026: the app keeps every draft until it is saved or discarded, and the question stays for a person's own way out (ARCHITECTURE.md, "Unsaved work").
- The shell reads the session before it changes the path, so Back, an iPad Library tap and an arriving import review all ask the same question.
- Take the iPad detail column place with it: a Library tap on iPad must not end an Edit chart session, a Combine draft or an open review unasked.
- Three paths lose typed work today.

## Change 14: Import run (the app, row Library)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Import reading run (`import-run`); Hidden add-song target (`add-target-hidden`).

What to build:

- One value for an import reading run, held by the shell (my pick over the Library screen: it survives leaving Library on iPad).
  It adds Cancel, refuses a second run, and holds a finished review behind a Review button while an editor is open.
- Build after Song editor, which owns the leaving question the review must ask.
- Fold in add-target-hidden: the run and the editor take their add target when they start. add() and its free-song limit check stay unchanged (payment code).
- Also remove the wait for a label that is never shown at ScanChordSheetUITests:35.

## Change 15: Member's song (the app, row Library)

- Kind: small fixes.
- Waits for: PLS-493.
- Places it takes: Where a member's new song goes.
- Owner's answers it follows: `member_song` (recommended `own-song`).

What to build:

- Today a member's Add song in a one-group Library is saved as a group song, skipped by the send and finished as sent, so it never reaches the group and leaves at Sign out, keep my songs.
- With the answer member_song = own-song, a member's Add song makes a song of their own. docs/PRD.md Q15 already says only leaders and admins add to a group's library.
- It waits for PLS-493, which decides how the Library shows a person's own songs; read the outcome of the plan PLS-524 (the Mine tab) first.
  If PLS-493 stays in the backlog, this fix does not need it: own songs then show as a leader's own songs do today.
- Leave every free-song limit check as it is (payment code).

## Change 16: Drawing undo (the app, row Song)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: How long drawing Undo lasts (`drawing-undo-lifetime`).

What to build:

- Keep the Undo steps for each key, capo and view until the song page closes (my pick over changing the Clear message), so Clear's promise of Undo becomes true.
- The rule that voids Undo after a change from outside stays.
- Today Clear, then a key, capo or Lyrics change, loses the drawing for good.

## Change 17: Newer chart (the app, row Song)

- Kind: one value built as a machine.
- Waits for: Conflict choice.
- Places it takes: Edit chart over a newer chart (`edit-over-newer-chart`).

What to build:

- ChartEditSession keeps the server version it opened with.
  On Save for everyone, when the server holds a newer chart, hand both copies to the conflict choice, so a teammate's newer chart is never replaced without asking.
- Check the rename case with a SyncSaveTests case first, as the second reader asked.
- It waits for Conflict choice, which owns that question.

## Change 18: Team tempo (the app, row Song)

- Kind: one value built as a machine.
- Waits for: PLS-487.
- Places it takes: Where Save for team writes (`team-tempo-target`); Opened from This Sunday, song gone.
- Owner's answers it follows: `starter_tempo` (recommended `hide`).

What to build:

- One rule for where Save for team writes: a TempoTarget with the cases date, groupSong, ownSong, thisPhone and notOffered, answered by the store, with one writer that sets and queues by it.
  Edit chart's canEditTeam shares the rule.
- PLS-488 merged on 17 Nov 2026 (the Tools metronome now saves the date's tempo, and offers it to members).
  PLS-487 fixes the own-song fault.
  Build after PLS-487 merges, on both.
- Remaining person-facing fault: a group leader's Save for team on a starter song stays on their own phone.
  It follows the answer starter_tempo.
- Take the added place: opened from This Sunday after the song left the date, date-only actions stay on screen and do nothing.
- The personal key's nil rule is not tempo and is not part of this value.

## Change 19: Song fixes (the app, row Song)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Versions sheet loading state (`versions-load`); Versions list while loading or offline (`versions-list-load`); Click after Next in drum panel (`click-after-next-song`); A line's beats after chord edits (`beats-after-chord-edit`); Play along after leaving Tools (`play-along-outlives-tools`); Tap tempo's first tap.
- Owner's answers it follows: `playalong` (recommended `pause`).

What to build:

- Small fixes on the song page and in Tools.
- versions-load and versions-list-load are one fix: the Versions sheet says when the server was not reached, and rows do not change under the finger while it loads.
- click-after-next-song: after Next in the drum panel, restart the click at the new song's tempo, as stage mode does.
- beats-after-chord-edit: remove a line's beats when its chords change in number or order.
  Read the backing band's code first (PLS-511), which reads beats.
  Since the audit, commit 3d95848 merged: a line with no matching beats now plays a guess from its words (BeatGuess), not a bar a chord.
  The fault stands, and a line whose beats this fix removes now plays that guess.
- play-along-outlives-tools: nothing to build.
  PLS-890 removed the Play along tool, so the answer playalong no longer applies.
- Tap tempo's first tap: one tap must not save an unrelated tempo as the song's practice tempo.

## Change 20: Dates fixes (the app, row Dates)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Calendar events keyed by raw id (`calendar-event-date-identity`); Loading date page never ends (`date-arriving-no-exit`); Getting started returns after finishing (`getting-started-finished`); Stage set keeps a renamed date's id.
- Owner's answers it follows: `guide` (recommended `gone`).

What to build:

- Four small fixes.
- calendar-event-date-identity: when a date's id changes, move its Calendar event to the new id; do not remove and remake it.
  Today the remake loses alerts and notes the person added in Calendar.
- date-arriving-no-exit: the Loading card of a date opened from a notification shows the reason and Try again.
- getting-started-finished: store that the card was finished (answer guide).
- Stage set keeps a renamed date's id: a set started on a date planned offline follows the date's new id.

## Change 21: Edit waiting (the app, row Dates)

- Kind: one value built as a machine.
- Waits for: Setlist state.
- Places it takes: Published setlist with an edit waiting (`setlist-published-edit-waiting`).
- Owner's answers it follows: `edited_badge` (recommended `edited`); `discard_edit` (recommended `not-now`).

What to build:

- SetlistPhase gains the state published with an edit waiting, so every reader goes through after(_:).
  Today that state has no name: the leader's page turns stop reaching the team and members get 404.
- The server sends firstPublishedAt (my pick over the phone remembering the move: every leader's phone reads the same state, also after a reinstall).
  It waits for the server change Setlist state.
- What the leader sees follows the answer edited_badge.
  No Discard changes move unless discard_edit = add-discard.
- Also settle the Publish button's promise of a notice that the server does not send: make the words true.

## Change 22: Ready marks (the app, row Dates)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Ready marks keyed by song (`ready-marks-per-date`).

What to build:

- Ready marks are kept for each date's song, read from the server's per-date marks (the server already keys marks by lineup song).
  Today one set keyed by song makes old marks show on new setlists.
- The second reader cut the size: Mark ready shows only on charts opened from This Sunday, so most of the migration falls away.

## Change 23: Who can make it (the app, row Dates)

- Kind: one value built as a machine.
- Waits for: App needs.
- Places it takes: Who can make a date (`availability-on-a-date`); Can't make it answers (`cant-make-it-two-copies`).
- Shared places, and the half that belongs here: cant-make-it-two-copies (app half).
- Owner's answers it follows: `badge_count` (recommended `with-a-part`); `moved_date` (recommended `clear`).

What to build:

- One Rota value for a date answers who can make it, so the badge and the rows count the same people (answer badge_count).
- App half of cant-make-it-two-copies: read the person's own answer from the new optional field on each date, so a second phone or a reinstall shows it; and read can't make it lists on dates whose edit waits (the leader-side filter the second reader found).
- Clearing answers when a date moves follows the answer moved_date (server side, in App needs).
- Sync the re-recorded saved answers in this pull request.

## Change 24: Stage fix (the app, row Stage)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Where a forward press lands (`stage-forward-press`); Stage run open but not shown (`stage-cover-hidden`); Stage request outlives its Focus (`stage-request-stale`).

What to build:

- stage-forward-press: give the drummer's scrolling page the singer's scroll-before-turn, so a tap or pedal does not turn the page before the rest was seen.
- Two places cannot be settled by reading.
  Check each with one run first, and change code only if the run shows the fault.
- stage-cover-hidden: one StageModeUITests case opens a sheet, then praiselineup://stage.
  Fix only if stage mode stays hidden.
  Settled (issue #1689): it stayed hidden while an alert or a page's own sheet was still opening, and on an iPad also over a page's own sheet that was open.
  A start now waits until nothing is on its way, and closes a page's own sheet first.
  Since issue #1722 it also waits for a share sheet that iOS has not shown yet, and the app looks after the start whether the set is on the screen.
- stage-request-stale: turn the Stage Focus on with the app in the background, turn it off, open the app.
  Fix only if it opens in stage mode.
  This needs a device or a simulator that can set a Focus; report the gap if neither can.

## Change 25: Leader follow (the app, row Stage)

- Kind: one value built as a machine.
- Waits for: App needs.
- Places it takes: Who leads and who follows (`leader-follow`); Follow the leader live link (`leader-live-end`); Follow the leader position age (`live-position-freshness`).
- Shared places, and the half that belongs here: live-position-freshness (server half is in App needs).
- Owner's answers it follows: `who_leads` (recommended `first-leader`); `follow_page` (recommended `keep-following`).

What to build:

- One value for who leads and who follows, in the app, with the role rule kept (my pick over a server-held leader claim: no server change, and older app versions keep working).
- It ends: a leader reopening stage mode sends every follower to song 1; an edited setlist silences the leader; the pills disagree.
- Fold in leader-live-end: the set's end is queued like any change, so it survives offline and a relaunch, and a new run on that date removes it.
- The server half of live-position-freshness (no position older than 4 hours) is in App needs; this change needs no other server change.
- Who leads follows the answer who_leads; stepping out follows follow_page.
  LeaderFollowTests:156 and 161-165 pin today's answers and change only with those answers. docs/TECH-SPEC.md:252 states today's rule and is updated with them.

## Change 26: Audio run (the app, row Stage)

- Kind: one value built as a machine.
- Waits for: PLS-511.
- Places it takes: Engines that miss a system stop (`engine-run-state`); When the tuner listens (`tuner-lifecycle`).
- Owner's answers it follows: `resume` (recommended `carry-on`).

What to build:

- One AudioRun value for each engine, fed by PlaybackSession (my pick over PlaybackSession alone gaining an interrupted state), so every sound follows one rule when iOS stops and resumes audio: the click, the pad, Play along, the tuner, key detection, and the backing band of PLS-511.
- One builder takes the tuner with it, since it reads the same system events: the tuner listens again when shown and closes the microphone when left.
- What happens after a call follows the answer resume.
- Every person-facing fault here rests on iOS behaviour nobody ran.
  Run a phone call on a real phone before and after the change; a simulator does not interrupt audio the same way.
  Ask the first mate for the device run if it is out of reach.

## Change 27: Tools click (the app, row Stage)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Which song the Tools click plays (`tools-metronome-song`).

What to build:

- The Tools metronome holds the loaded song by id, never by its position, and restarts a playing click when the shown song's id, tempo or time changes, as stage mode does.
  The mode is a named value, not the segment's English label.
- Read PLS-488's merged code first (it changed what Save for team writes there).

## Change 28: Listen fixes (the app, row Listen)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Recording picks lost on rename (`recording-picks-renamed`); Spotify app link and wake (`listen-spotify-link`); Spotify sign-in started twice (`spotify-sign-in-run`).

What to build:

- recording-picks-renamed: when a song's id changes, move its Listen keys (the saved recording and the pasted link) with it.
  Today a pick is lost when the song first joins a lineup.
- listen-spotify-link: reconnect on return and count the limit only while in front (my pick over building a link value: only five Spotify accounts can use in-app playback today).
  Then one run on a phone with the Spotify app.
- spotify-sign-in-run: a second tap does not open a second sign-in.

## Change 29: Recording shown (the app, row Listen)

- Kind: one value built as a machine.
- Waits for: PLS-522.
- Places it takes: Recording when its song leaves (`recording-song-left`); Stage play control follows settings (`recording-control-source`).
- Owner's answers it follows: `recording_leave` (recommended `pause`).

What to build:

- RecordingSession gains one shown event: every screen sends the song it shows and the session decides (my pick over patching stage mode alone).
  One rule and one test cover every screen.
- It ends a recording starting under the next stage song with no control, and the stage play button that does nothing.
- What the song page does follows the answer recording_leave.
- It waits for PLS-522, which adds sing-along versions to the same Listen code.

## Change 30: Recording picker (the app, row Listen)

- Kind: one value built as a machine.
- Waits for: PLS-522.
- Places it takes: Recording picker in Listen (`listen-recording-picker`).

What to build:

- Build one RecordingPicker with one tested rule for both services (my pick over four small edits: the two copies have drifted and would drift again).
- It touches two views that three UI test files drive, so those tests and their pictures run again.
- It waits for PLS-522, which adds a second pick to the same views.

## Change 31: Shell fixes (the app, row Team)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Current tab, column and page (`shell-place`); Requests to open a page (`page-requests`); Owner admin page requests (`owner-admin-requests`).
- Shared places, and the half that belongs here: invite-life (app half); version-gate (app half).

What to build:

- Navigation gets five small fixes, not one value for the whole app's place (my pick, following the second reader: the large value would not save typed work, which was its main promise).
  Issue #1261 later built the one value, `AppNav`, after five more faults of iPhone and iPad places that had drifted apart.
- shell-place: share the Sunday stack in RootView for both shells; carry Settings routes across a shell swap; reset the section and paths on sign-out; light the iPad group row; pop a page whose group changed.
- page-requests: clear pendingMembers when the Groups list shows; retry the review-list scroll.
- owner-admin-requests: a refusal keeps the pasted group id.
  Only the owner meets it.
- App halves of two server places ride here. invite-life: share the live invite that expires last, and make a new one when it has under a day left. version-gate: the owner's page shows the minimum that is applied.
- Also remove the three navigation targets no code pushes any more (App/Shell.swift:65-67, 162-164, 229-231).

## Change 32: Post delivery (the app, row Team)

- Kind: one value built as a machine.
- Waits for: App needs.
- Places it takes: A post's way to the team (`post-delivery`).
- Owner's answers it follows: `post_refused` (recommended `marked`).

What to build:

- One value for a post's way to the team: draft, sending, sent, refused, removed.
  Unit tests already sit beside this domain.
- It ends: a post deleted before it is sent still reaches the team and notifies teammates; a refused post stays on its author's feed for good.
- What the author sees after a refusal follows the answer post_refused.
- It waits for App needs, where the server makes a repeated send one post.

## Change 33: Setlist state (the server, row Server data)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Setlist publish state on the server (`server-setlist-publication`).
- Owner's answers it follows: `discard_edit` (recommended `not-now`).

What to build:

- Step 1 only: lock the date row (SELECT FOR UPDATE) inside one transaction in the publish, lineup, date and tempo saves, read the publish columns inside it, and name the states in one type in one file (my pick; the version check is a separate later step).
- It sends firstPublishedAt for the app's Edit waiting change.
  Additive only: every route's answer stays the same for older app versions.
- Two faults lose work today: a waiting edit that removes a song deletes members' ready marks and unshares notes at once; a lineup save replaces the whole list with no version check, and a stale list answers 404, so the app drops the whole edit.
  Step 1 closes the races; keeping ready marks and the version check are named as later steps in the report.
- No Discard changes move unless discard_edit = add-discard.
- Create the server project's top map file with this machine (rule 4).

## Change 34: App needs (the server, row Server data)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Can't make it answers (`cant-make-it-two-copies`); Follow the leader position age (`live-position-freshness`); Push token life (`device-token`); Feed post sent once (`post-send-once`).
- Shared places, and the half that belongs here: cant-make-it-two-copies (server half); device-token (server half).
- Owner's answers it follows: `moved_date` (recommended `clear`).

What to build:

- Four small server changes that app changes read.
  Each is additive; older app versions see no change.
- cant-make-it-two-copies: send the caller's own answer as an optional field on each date in GET sundays and /changes, and touch the date on mark and unmark.
  With moved_date = clear, moving a date to another day clears its answers.
- live-position-freshness: GET live answers 404 for a row older than 4 hours, the answer it gives when nobody leads.
- device-token: delete the device row when Apple answers Unregistered or BadDeviceToken.
  That write must not fail the request.
- post-send-once: a partial unique index on posts (author_id, client_id) where client_id is set; catch the constraint as createSong does; keep removed posts out of the match.
  Check the live database for duplicates before the index is built.
- Re-record the saved answers that change.

## Change 35: Data fixes (the server, row Server data)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Who reads a shared note (`shared-note-visibility`); Reports on removed posts (`report-close`); Person card linked to member (`person-link-race`); Song deleted while a lineup adds it; Member leaves a group.

What to build:

- Five small server fixes.
- shared-note-visibility: one reader rule (filter by firstPublishedAt and deletedAt like sundayQuery), and touch a date's shared notes when its team changes or it is first published.
- report-close: removePost resolves the post's open reports in the same transaction, with a one-time update for reports already open on removed posts.
- person-link-race: a partial unique index on people (church_id, user_id) and a skip in autoLinkPerson; check the live database first.
- Song deleted while a lineup adds it: a lock, so a lineup cannot hold a deleted song.
- Member leaves a group: decide in one place what a departed member's parts on coming dates, linked card, ready marks and can't make it answers mean.

## Change 36: Account fixes (the server, row Server accounts)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Making or joining a group twice (`group-create-join-repeat`); The minimum app version gate (`version-gate`); Sign-ins that open one account (`sign-ins-identity`); An invite code's life (`invite-life`); A sign-in session's life (`session-life`); What deleting an account does to groups.
- Owner's answers it follows: `apple_delete` (recommended `remove-apple-only`); `invite` (recommended `links-end`).

What to build:

- Six small server fixes.
- group-create-join-repeat: createChurch takes an optional clientID with a partial unique index and returns the existing group on a repeat; accept answers 200 with the existing membership, not 409.
  FlowTests line 99 changes with it.
- version-gate: putConfig refuses a minimum above the version the owner's own app sent; a request without the header stays allowed.
  Add the effective minimum to the config answer.
- sign-ins-identity: follows the answer apple_delete; also catch the unique violation in findOrCreateUser as the Google path does.
  The full SignIns type waits for PLS-286.
- invite-life: liveInvite and createInvite refuse an archived team; with invite = links-end, removing a member ends the group's open invites.
- session-life: delete sessions 30 days past expiry in DailyCleanup.
- What deleting an account does to groups: openapi.yaml and the privacy page say group songs stay, which is false for a group of one; make the words true, and name the group in the 409 Hand over your church.
- Also correct openapi.yaml where it disagrees with the code: 1-12 parts (the code allows 20), 200 where leave and member removal answer 204, and the missing 426 and X-App-Version.

## Change 37: Last admin (the server, row Server accounts)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: The last admin of a group (`last-admin-rule`).

What to build:

- One verdict function in one locked transaction replaces the five copies of the last-admin rule (leave, changeRole, removeMember, deleteMe, transfer).
  It closes the race that can leave a group with members and no admin, which nothing can repair.
- Keep every answer and its words.
  Do not hold the lock during Apple's revoke call; lock several groups in one order.

## Change 38: Refusal codes (the server, row Server accounts)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Server refusals and unknown values (`refusal-kinds`).
- Shared places, and the half that belongs here: refusal-kinds (step 2, server).

What to build:

- Step 2 of refusal-kinds: each refusal names its kind once, as a typed code in the error body beside reason (my pick over mapping status numbers and words in the app).
  Additive: older apps read only reason.
- Re-record error-forbidden.json and error-not-found.json.
  The planned Android app (PLS-286) reads the same list.

## Change 39: Blocked group (the server, row Server accounts)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: A group the owner blocked (`blocked-group`).
- Shared places, and the half that belongs here: blocked-group (server half).
- Owner's answers it follows: `blocked` (recommended `kept-may-leave`).

What to build:

- One status type for a group with allows(), in place of the free string read five ways.
- Per the answer blocked: list a blocked group with a blocked field (the app keeps its rows); let leave and transfer through the block; deleteMe hands over, and does not skip, a sole admin's blocked group.
- AccessTests line 212 gains the exceptions.
  Re-record churches.json.
  Older apps ignore the field.
- It comes after Refusal codes, so the refusal a blocked group gives carries its kind.

## Places with no change

- Server copy of drawings and notes (`note-copy-structure`): Leave: what is left of PLS-422 is structure only, payoff 2. Narrow PLS-422 to that and keep it in the backlog.
- Reading, drawing and Edit chart (`song-page-modes`): Leave: its nine checks agree today; nothing a person meets.
- Picture heading decided twice (`picture-heading-twice`): Leave until a real two-column photo exists as a fixture: the known fix lets heading lines become lyrics.
- Day-before reminder claim (`reminder-claim`): Leave: the tech spec accepts a missed reminder after a server failure, and each failure alerts the owner.
- Library chip outlives its choices (`library-filter-chip`): Leave: the Library goes back to All when the picked chip is no longer offered (guarded since PLS-524, and PLS-493's one-group Mine chip goes through the same guard); what is left is structure only, one chip type in place of chip words and group ids, payoff 2.

## PLS-422

The fault a person meets (an erased drawing comes back) is already built and tested.
What is left is structure only (one NoteCopy table and one send loop), payoff 2. Narrow PLS-422 to that and leave it in the backlog.
If it is built later, it must take drawing undo, redo and clear as events, since a layer whose server note was deleted can be shared again.

- Finder of sync-store on PLS-422: still stands: partly.
  Changed since it was filed: 8396855 keeps an erased layer on a server song until a send has looked for its note (ios/PraiseLineup/Domain/Ink.swift:224-227), and sendInk reads the song's notes before deleting an erased layer with no note id (ios/PraiseLineup/Sync/SyncEngine.swift:209-213).
  Three SyncDrawingTests pin it.
  The erased drawing that came back is fixed.
  Shared typed notes still clear on a first group open (ios/PraiseLineup/Sync/Store+Sync.swift:29).
  Plan change: Drop the erase fault and its first fix: both are built.
  What is left is structure, payoff 2: one NoteCopy table and one send loop for drawings and typed notes, with one erase encoding and one waiting rule.
  Move the shared typed notes fault to PLS-399, whose group rows park them.
  It is now developer and agent work only.
- Finder of song-chart on PLS-422: still stands: partly.
  Changed since it was filed: Commit 8396855 keeps a drawing erased during its first post erased after the next sync: an erased layer on a server song waits for a send (ios/PraiseLineup/Domain/Ink.swift:224-227).
  Commit 3b6248f added drawing undo, redo and clear; an undo after a cleared shared drawing lost its note shares the layer again (ios/PraiseLineup/Domain/InkSteps.swift:147-151).
  The typed note rules did not change.
  Plan change: The note copy machine must take the drawing steps as events: an undo or redo can bring back a layer whose server note was deleted and share it again (ios/PraiseLineup/Domain/InkSteps.swift:147-151), and Clear erases every page as one step (InkSteps.swift:115-118).
  The song page reads share state in the Share drawing switch (ios/PraiseLineup/Screens/Song/SongSheets.swift:96-103), the note sheet (SongScreen+Sheets.swift:7-22) and Clear's message (SongScreen+InkSteps.swift:20-22).
- Second reader of sync-store on PLS-422: agrees: True.
  The erase fault is built (Ink.swift:224-227; SyncEngine.swift:209-213; three SyncDrawingTests).
  Only structure is left, payoff 2. The shared typed notes fault belongs to PLS-399, whose GroupRows already lists sharedLineNotes.
- Second reader of song-chart on PLS-422: agrees: True.
  Ink.swift:224-227 and InkSteps.swift:147-151 read as the finder says.
  Song page readers confirmed: SongSheets.swift:96-103, SongScreen+Sheets.swift:7-22, SongScreen+InkSteps.swift:20-22.
  If drawing-undo-lifetime keeps steps per place, an undo can re-share a layer from more places.
