# PLS-492: build plan details

One section for each of the 39 changes, in build order.
`build-plan.md` beside this file is the index, with the rules, the limits and the owner's answers.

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

### The audit's records

#### A change the server refused (`refused-change`)

- Area: sync-store.
  Stands: new.
  My decision: small fix (Sync fixes).
- Finder: size S, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: A refused change is dropped from the queue, but the phone keeps showing it: the pull asks only for newer changes, so the server's copy never comes back, and the next edit hides the refusal line.
- What a person meets today: After a refusal the phone keeps showing what the team does not have.
- Values today: refuseFirst @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-76; lastRefusal @ ios/PraiseLineup/Sync/SyncModels.swift:386; lastRefusal cleared by enqueue @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:57; since @ ios/PraiseLineup/Sync/SyncModels.swift:367; since pull @ ios/PraiseLineup/Sync/SyncEngine.swift:475; leader guard @ ios/PraiseLineup/Sync/SyncEngine.swift:386; refusal line @ ios/PraiseLineup/Screens/SettingsScreen.swift:72
- States today: sent and taken; refused, line in Settings; refused, phone differs from server (no name); refusal line hidden by a later edit; skipped for a non-leader, counted as sent (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] A refused change is dropped and the next pull asks only since the last pull, so the phone keeps the refused song, lineup or tempo, unlike the team, until it changes again.
    Where: ios/PraiseLineup/Sync/ChurchStore+Sync.swift:68-76; ios/PraiseLineup/Sync/SyncEngine.swift:475
  - [confirmed, a person meets it] Any change queued afterwards clears the refusal line in Settings.
    Where: ios/PraiseLineup/Sync/ChurchStore+Sync.swift:57; ios/PraiseLineup/Screens/SettingsScreen.swift:72
  - [confirmed, a person meets it, loses work] sendSong returns for a non-leader and flush finishes the change as sent, with no refusal line.
    A member's new song in a one-group Library reaches this path today.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:386, 123; ios/PraiseLineup/Domain/ChurchStore.swift:189, 194
  - [confirmed, a person meets it] A refused song delete leaves the song hidden here, archived while it waited, and live for the team; a refused date delete leaves the date gone here only.
    Where: ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:69; ios/PraiseLineup/Sync/ChurchState+Sync.swift:342-345; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:74
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] The comment says the next pull restores the truth, but the pull asks only since the last pull.
    A refused song, tempo or lineup edit stays on this phone, unlike what the team sees, until someone changes it.
    Where: ios/PraiseLineup/Sync/ChurchStore+Sync.swift:68-75; ios/PraiseLineup/Sync/SyncEngine.swift:475; ios/PraiseLineup/Sync/ChurchState+Sync.swift:363
  - [inconsistent, shown] Any change queued afterwards clears the refusal line in Settings, so the person may never see that a change did not reach the team.
    Where: ios/PraiseLineup/Sync/ChurchStore+Sync.swift:57; ios/PraiseLineup/Screens/SettingsScreen.swift:72
  - [missing-move, likely] A song edit queued by someone who is no longer a leader returns without sending and is then removed as if sent, with no refusal line.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:386; ios/PraiseLineup/Sync/SyncEngine.swift:123
- Shape after: type A refuse event on the Outbox answers restore(op); the next pull reads that thing fresh, and the refusal stays until a round ends clean. | states sent; refused; restoring; inStep | events refused; pulled; roundEndedClean | home ios/PraiseLineup/Sync/ChurchStore+Sync.swift | removes The false comment, the clearing of lastRefusal on every enqueue, and the silent skip for a non-leader.
- First fix: After a refusal, clear since so the next pull reads everything and restores the server's copy; clear lastRefusal only when a round ends with nothing refused; let sendSong refuse for a non-leader instead of returning.
- Second reader's summary: Faults 1 and 2 trace.
  Fault 3 is reachable today without a role change: a member's Add song is queued and skipped as sent (see missed).
  The first fix's full re-read restores changed server copies but never removes a refused create.
- Missed in it: A refused create (song, date or post with a local id) stays here and goes again with every later edit. awayRefused also writes lastRefusal (ChurchStore+Away.swift:29).
  The refusal line clears only when a new change is queued.
- Shape holds: Clearing since restores the server copy of things the server holds, for one full read.
  It cannot remove a refused create or unhide a song archived while its delete waited; those need the refuse event to undo the local change.
- Break risk (finder): ios/PraiseLineupTests/Sync/SyncSaveTests.swift:303 pins that a refused change is dropped and the rest goes; it should still pass.
  A full pull after a refusal costs more in a large group.
  A refused publish keeps its own setlist event (ios/PraiseLineup/Sync/ChurchStore+Sync.swift:70-73).
- Break risk (second reader): SyncSaveTests.swift:303 asserts the refusal line after a round; it still holds.
  SyncTests.swift:87 pins that the next pull sends since; a cleared since changes that once.
  A full re-read in a large group is one large answer.
- Tests: ios/PraiseLineupTests/Sync/SyncSaveTests.swift:303 covers drop and continue.
  Nothing checks that the server's copy returns or that the line stays.
  Both are unit tests against the stub server.
- For people: After the server refuses a change, the phone shows what the team sees, and Settings keeps saying a change was not taken.
- For developers: What a refusal does to the store and to the next pull sits in one place; a unit test refuses a song edit and checks the server copy returns.
- For agents: The comment and the code agree, and one function, refuseFirst, says everything a refusal does.
- Direction: {"name": "Clear since after a refusal", "tradeoff": "One line; the next pull reads the whole group once, which is heavier in a large library."}
- Direction: {"name": "Re-read only the refused thing", "tradeoff": "A lighter pull, but it needs a read for each kind of change: song, date, lineup, tempo."}
- Second reader's reason: The refusal line and the restore are small fixes; a full refused-change machine belongs with PLS-418's refused event.
- Overlaps: PLS-418 plans a refused event; PLS-487 and PLS-488 change Save for team, whose saves the server may refuse.

#### Unsent work the count misses (`waiting-outside-outbox`)

- Area: sync-store.
  Stands: leak in built PLS-414.
  My decision: small fix (Sync fixes).
- Finder: size S, payoff 5, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 5, decision first-fix-only.
- In one line: Away dates keep their own unsent flag, and an open conflict waits outside the outbox.
  The waiting count misses both, so Settings says Up to date and sign-out drops them without a warning.
- What a person meets today: Sign-out drops away dates changed offline, with no warning.
- Values today: MyAway.unsent @ ios/PraiseLineup/Domain/Away.swift:81; awayUnsent @ ios/PraiseLineup/Domain/ChurchStore+Away.swift:20; awayMissing @ ios/PraiseLineup/Sync/SyncEngine.swift:30; starterSongsUnsent @ ios/PraiseLineup/Domain/ChurchStore.swift:174; conflicts @ ios/PraiseLineup/Sync/SyncModels.swift:380; waitingChangeCount @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:220; myAway dropped @ ios/PraiseLineup/Domain/ChurchStore+Team.swift:61
- States today: nothing waiting; outbox waiting (counted); away dates unsent (not counted); starter switch unsent (not counted, kept); conflict open (not counted)
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] Away dates changed offline are not counted.
    The sign-out dialog shows no warning and no Sync now, and Sign out, keep my songs sets myAway to nil.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:220; ios/PraiseLineup/Screens/AccountExit.swift:19-20, 44-45; ios/PraiseLineup/Domain/ChurchStore+Team.swift:61
  - [confirmed, a person meets it] Settings reads Up to date while away dates wait, because its count is the outboxes alone.
    Where: ios/PraiseLineup/Screens/SettingsScreen.swift:57-63; ios/PraiseLineup/Domain/ChurchStore+Away.swift:20
  - [needs-a-run, a person meets it, loses work] An open conflict is not counted and sign-out drops it, but the root alert blocks Settings while it is open; only a conflict recorded while the dialog is up reaches this.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:60; ios/PraiseLineup/App/RootView.swift:143
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] Away dates changed offline are not counted as waiting.
    The sign-out dialog then shows no warning and no Sync now, and Sign out, keep my songs sets myAway to nil, so the leaders never see them.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:220; ios/PraiseLineup/Screens/AccountExit.swift:19-20, 44-45; ios/PraiseLineup/Domain/ChurchStore+Team.swift:61
  - [inconsistent, shown] Settings reads Up to date while away dates wait to be sent, because its count is the outboxes alone.
    Where: ios/PraiseLineup/Screens/SettingsScreen.swift:57-63
  - [inconsistent, shown] An open song conflict is not counted either.
    Sign-out sets sync to nil and drops it without a warning, with the version the person had not chosen yet.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:60; ios/PraiseLineup/Sync/SyncModels.swift:380
- Shape after: type AwaySync in ChurchStore+Away.swift with after(_:); waitingChangeCount reads its unsent state and the open conflicts. | states inStep; unsent; sending; notOnServer | events changed; sent; refused; notFound; signedOut | home ios/PraiseLineup/Domain/ChurchStore+Away.swift | removes The second idea of waiting work: Settings and sign-out read one count that includes away dates and open conflicts.
- First fix: Add unsent away dates and open song conflicts to waitingChangeCount, so Settings shows Waiting to send and the sign-out dialog warns and offers Sync now.
- Second reader's summary: The away-date faults trace and lose work.
  The conflict fault mostly cannot happen: the conflict alert covers the app from the root, so Sign out is reachable only if a round records a conflict while the Sign out dialog is open.
- Missed in it: A server without the away route keeps the list unsent with nothing counted (SyncEngine.swift:345-346).
  The Starter songs switch's unsent mark survives sign-out and is sent to the next account that signs in here (ChurchStore+Team.swift:50-67; AccountModel.swift:143).
- Shape holds: Counting unsent away dates fixes both away faults: the dialog then warns and offers Sync now, which sends them.
  A separate AwaySync machine adds little beyond that count; awayMissing could join it later.
- Break risk (finder): ios/PraiseLineupTests/Account/GroupsTests.swift:328 asserts the count for outbox changes; it still holds.
  The dialog counts changes, so an away list counts as one.
  PLS-399 fixes a sign-out fault that loses queued changes; check it is not this one.
- Break risk (second reader): GroupsTests.swift:328 asserts the count with outbox changes only; adding away dates keeps it.
  The dialog counts changes, so an away list counts as one.
  Settings words change only while away dates wait.
- Tests: ios/PraiseLineupTests/Account/GroupsTests.swift:328 covers the outbox count.
  Nothing covers away dates or conflicts at sign-out; unit tests can set each and check the count and dropGroups.
- For people: Sign-out warns before it drops unsent away dates or an open conflict, and Settings stops saying Up to date while they wait.
- For developers: One count of waiting work in place of an outbox count beside separate unsent flags; a unit test sets each and reads the count.
- For agents: Search waitingChangeCount and find every kind of unsent work there, in place of flags in three files.
- Second reader's reason: One added term in the count stops the silent loss of away dates; a separate away machine buys nothing more today.
- Overlaps: PLS-399 and PLS-418 change the same count and sign-out path.

#### Archived songs of a parked group (`parked-archived-songs`)

- Area: sync-store.
  Stands: new.
  My decision: small fix (Sync fixes).
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 3, decision first-fix-only.
- In one line: The rule that an archived song stays while a setlist uses it is written twice.
  The parked copy drops every archived song, so a parked group's setlist loses that song after a full sync.
- What a person meets today: A date in another group loses songs a leader removed from the library.
- Values today: parked filter @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:258; parked versions rebuilt @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:271; open-group rule @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:365; isUsed reads open lineups only @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:114-116; caller, no since @ ios/PraiseLineup/Account/AccountModel.swift:235
- States today: live; archived, used, kept while open; archived, used, dropped while parked (no name); deleted
- Faults as the second reader left them:
  - [confirmed, a person meets it] At each full sync a parked group's song list drops archived songs its setlists use.
    Reopened, those setlists miss the song until it changes on the server.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:258, 269-273; ios/PraiseLineup/Account/AccountModel.swift:235; ios/PraiseLineup/Sync/SyncEngine.swift:475
- Faults as the finder wrote them (kind, reach):
  - [duplicated-rule, likely] At each full sync a parked group's song list drops archived songs even when its setlists use them.
    Reopened, those setlists miss the song, and the since pull does not bring it back until it changes.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:258; ios/PraiseLineup/Account/AccountModel.swift:235; ios/PraiseLineup/Sync/SyncEngine.swift:475
- Shape after: type ChurchState.keeps(_:usedBy:) in ChurchState+Sync.swift answers keep, archive or drop, called by applyChanges and applyParkedSongs. | states live; archivedInUse; gone | events pulled; listedWhileParked | home ios/PraiseLineup/Sync/ChurchState+Sync.swift | removes The second, stricter filter in applyParkedSongs.
- First fix: In applyParkedSongs, keep an archived song and its version when the parked group's lineups use it, as applyChanges does for the open group.
- Second reader's summary: Traced: the parked list is read with no since and its filter drops archived songs, while the open-group merge keeps those a setlist uses.
  After unpark the light pull keeps the parked since, so the song stays missing until it changes.
- Missed in it: isUsed reads only the open group's lineups and the Just me setlist (ChurchState+Sync.swift:114-116), so the fix needs the parked group's lineups as input.
  Library lists parked songs with no archived filter (ChurchStore+Groups.swift:356).
- Shape holds: One keeps rule removes the disagreement if it takes the lineups to check as an argument.
  The fix must also hide kept archived songs from Library's parked rows, or they appear there.
- Break risk (finder): ios/PraiseLineupTests/Account/GroupsTests.swift:328 pins the parked merge and should still pass.
  No saved data change.
  Library lists parked songs; I did not check that it hides archived ones.
- Break risk (second reader): GroupsTests.swift:328 builds songs with archived false and still passes.
  No saved data change.
  Library's parked rows need the archived filter added with the fix.
- Tests: ios/PraiseLineupTests/Account/GroupsTests.swift:328 covers the parked merge.
  Nothing covers an archived song a parked setlist uses; a unit test can.
- For people: A date in another group keeps every song in its setlist after a sync, including songs a leader removed from the library.
- For developers: One rule for which server songs stay, used by both merges; a unit test parks a group whose setlist uses an archived song.
- For agents: One function to search for in place of two filters that disagree.
- Second reader's reason: A small change in one function with one unit test; the shared rule can come with PLS-418's parkedSongsListed event.
- Overlaps: PLS-418 plans a parkedSongsListed event on the same function; PLS-399 moves parked rows.

#### Refused song removal stays hidden (`group-song-removal`)

- Area: launch-session.
  Stands: new.
  My decision: small fix (Sync fixes).
- Finder: size S, payoff 2, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: A group song being removed is marked archived on this phone at once, the same mark as a used song.
  A refusal or a second conflict leaves this phone's copy wrong.
- What a person meets today: A song the group still has stays hidden on one phone.
- Values today: archived while waiting @ ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:69; removal queued @ ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:80; finishRemovingSong @ ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:89; refuseFirst @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69; refusal caught @ ios/PraiseLineup/Sync/SyncEngine.swift:124; sendRemoveSong @ ios/PraiseLineup/Sync/SyncEngine.swift:365; pull skips pending @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:363
- States today: listed; hidden, waiting for server; archived, used; removed
- Faults as the second reader left them:
  - [confirmed, a person meets it] A leader removes a group song offline, then loses the role.
    The server refuses, refuseFirst drops the change, and the incremental pull never resends the song, so it stays hidden here.
    Where: ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:69, :80; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:68-75; ios/PraiseLineup/Sync/SyncEngine.swift:124-125, :475
  - [confirmed, a person meets it] DELETE gets 409 and the archive PUT also gets 409, so the song leaves this phone.
    It returns only if no pull ran while the removal waited, since the pull skips pending songs.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:372-378; ios/PraiseLineup/Sync/ChurchState+Sync.swift:363
  - [confirmed, a person meets it] A used group song is archived here and queued as .song.
    If the server refuses it, refuseFirst drops it, and the song stays archived here while the group still lists it.
    Where: ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:67-69, :80; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-75
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, unknown] A leader removes a group song offline, then loses the leader role.
    The server refuses, refuseFirst drops the request, and the song stays hidden here while the group keeps it.
    Where: ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:69; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-75; ios/PraiseLineup/Sync/SyncEngine.swift:124
  - [stale-answer, unknown] When the delete gets 409 and the archive also conflicts, the song leaves this phone though a lineup uses it; the pull skipped the newer copy while the removal was pending.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:372-378; ios/PraiseLineup/Sync/ChurchState+Sync.swift:363
- Shape after: type Removal gets its own removing mark apart from archived; a refusal or conflict clears it and fetches the server's copy. | states listed; removing; archived (used); gone | events remove; removed; refused; conflict | home ios/PraiseLineup/Domain/ChurchStore+JustMe.swift | removes Using archived to mean waiting for the server.
- First fix: When refuseFirst drops a removeSong, it unarchives the song unless a setlist uses it, so the song shows again.
- Second reader's summary: Fault 1 holds, and the refuseFirst comment at ios/PraiseLineup/Sync/ChurchStore+Sync.swift:68 is wrong for songs: the pull is incremental (ios/PraiseLineup/Sync/SyncEngine.swift:475), so nothing brings the song back.
  Fault 2 holds only when a pull ran while the removal waited.
  The first fix misses a used song, which queues .song.
- Missed in it: The used path at ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:80 queues .song with archived set, which a refusal leaves the same way.
  Removal also drops a queued edit, ink or line note on that song from the outbox (ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:78), and a refusal does not bring them back.
- Shape holds: A removing mark apart from archived lets a refusal undo it.
  It must cover both queued kinds, and a refusal should fetch the server's copy, since queued edits were dropped.
  Saved stores hold archived songs with no mark.
- Break risk (finder): ios/PraiseLineupTests/Screens/RemoveSongTests.swift:15-63 pins delete, archive and the 409 path. refuseFirst serves every queued change, so the fix must match removeSong only.
- Break risk (second reader): ios/PraiseLineupTests/Screens/RemoveSongTests.swift pins delete, the 409 archive and local ids. refuseFirst serves every outbox kind, so the fix must match removal only.
  A new Song field changes church.json and what is sent unless kept local.
- Tests: Add RemoveSongTests cases for a 403 on DELETE and a 409 on both DELETE and PUT.
  Run RemoveSongTests and the sync tests.
- For people: A song the group still has never vanishes from one phone's Library.
- For developers: archived means one thing again.
- For agents: An agent sees a removal in progress in the state, and unit tests can cover a refusal and a double conflict.
- Second reader's reason: A refusal that unarchives the song covers the faults a person meets.
  It must match .removeSong and an archiving .song, in sync code the sync area also reads.
- Overlaps: Sync area: refuseFirst and the pull's pending skip are sync code, and its audit may hold the same rule.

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

### The audit's records

#### The change on its way (`outbox-in-flight`)

- Area: sync-store.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Outbox value).
- Finder: size M, payoff 5, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 5, decision build.
- In one line: Which queued change is being sent is a Bool plus first place in the list.
  Only date removal respects it; deleting a song while its save is sent brings the song back or drops another change.
- What a person meets today: Deleting a song during its save can drop the next waiting change unsent.
- Values today: sendingFirst @ ios/PraiseLineup/Domain/ChurchStore.swift:107; outbox @ ios/PraiseLineup/Sync/SyncModels.swift:369; enqueue's sending rule @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:56; finishFirst by position @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:62-66; refuseFirst by position @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-76; keepingFirst @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:342-356; creating @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:210; removeAll on song delete @ ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:78
- States today: empty; waiting, nothing sending; first change being sent; being sent and queued again; change on its way removed (no name); delete queued behind a send (dates only)
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] Deleting a group song while its edit is on its way drops that edit; its answer shows the song again and finishes the next queued change unsent: the delete, or another waiting change.
    Where: ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:78; ios/PraiseLineup/Sync/SyncEngine.swift:391, 123; ios/PraiseLineup/Sync/ChurchState+Sync.swift:110
  - [confirmed, a person meets it, loses work] Deleting a new group song during its first save removes it here; the answer adds it back, now on the server, and finishFirst drops the next waiting change unsent.
    Where: ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:78-82; ios/PraiseLineup/Sync/SyncEngine.swift:402-405
  - [confirmed] Date removal keeps the change on its way and queues the delete after it; song removal does not. finishFirst and refuseFirst both remove by position.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:342-356; ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:78; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:62-76
  - [cannot-happen-today] renameSong rewrites song, prefs, ready, tempo, ink and lineNote changes but not removeSong.
    A delete queued under a local id is then finished as local, and the server keeps the song.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:172-182; ios/PraiseLineup/Sync/SyncEngine.swift:366
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, shown] Deleting a group song while its edit is being sent removes that edit from the queue, so the new delete sits first.
    When the edit's answer comes, finishFirst removes the delete unsent and applySaved shows the song again.
    Where: ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:78; ios/PraiseLineup/Sync/SyncEngine.swift:123; ios/PraiseLineup/Sync/ChurchState+Sync.swift:132
  - [stale-answer, shown] Deleting a new group song while its first save is being sent drops the save and the song here.
    The answer puts the song back, now on the server, and finishFirst removes the next waiting change unsent.
    Where: ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:78-82; ios/PraiseLineup/Sync/SyncEngine.swift:402-405
  - [duplicated-rule, na] Removing a date keeps the change on its way and queues the delete after it; removing a song does not.
    One rule is written two ways, and finishFirst and refuseFirst both remove by position.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:342-356; ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:78; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:62-76
- Shape after: type Outbox in SyncModels.swift: sending, an OutboxOp or nil, apart from waiting; one after(_:) that every queue change goes through. | states idle; waiting; sending; sendingWithFollowUp | events enqueue; begin; finish; refuse; offline; drop | home ios/PraiseLineup/Sync/SyncModels.swift | removes ChurchStore.sendingFirst, finish and refuse by position, the keepingFirst and creating special cases, and the bare removeAll in removeSong.
- First fix: removeSong keeps the first change when it is being sent, as removeService does, and always queues the delete when it kept a change on its way; finishFirst and refuseFirst check the first change is the one sent.
- Second reader's summary: All three faults trace in the code.
  Correction: renameSong does not rename a queued removeSong, so a delete kept behind a first save, as the first fix plans, would go out under the old local id and delete nothing.
  The removeService creating branch has no test.
- Missed in it: A used local song deleted mid-save is archived here, but its archive is never queued. renameSong, renameService and renamePost rewrite the change on its way in place.
  A group switch mid-send leaves sendingFirst pointing at the other group's queue (see parked-group-sync).
- Shape holds: An Outbox with sending apart from waiting fixes which change is finished.
  It does not stop a stale answer writing the song back; the answer path must check for a queued removal.
  Renames during a send must rewrite sending too.
  Keep sending unsaved, so church.json keeps its array.
- Break risk (finder): The outbox is saved in church.json as an array of OutboxOp; the new shape must decode it, with nothing sending at launch.
  Date removal and refusal order are pinned by tests and must still pass.
  PLS-418 and PLS-399 rework the same rows.
- Break risk (second reader): SyncTests.swift:176-219 and DateIdentityTests pin date removal; SyncSaveTests.swift:155 pins an edit queued during a first save; RemoveSongTests pins removal queues.
  No test covers a removal during a send.
  PLS-399 and PLS-418 rework the same rows, so build this first.
- Tests: ios/PraiseLineupTests/Sync/SyncTests.swift:176, 202 and 212 cover a date removed while queued; ios/PraiseLineupTests/Sync/SyncSaveTests.swift:303 covers a refusal.
  Nothing covers a song deleted during a send.
  The shape allows unit tests of each event without SyncEngine.
- For people: A song deleted right after an edit, or right after it was added, stays deleted, and no other waiting change is lost.
- For developers: One value owns the change on its way, in place of a Bool, list position and two special cases in four files; unit tests drive each event without a server.
- For agents: Search Outbox and read one after(_:) in place of sendingFirst, finishFirst, refuseFirst, keepingFirst, creating and a removeAll spread over four files.
- Direction: {"name": "Outbox value now", "tradeoff": "Removes the lost delete before PLS-418 starts; PLS-418 then builds its sent and refused events on it."}
- Direction: {"name": "Inside PLS-418", "tradeoff": "One rework of the sync rows, but the lost delete waits for PLS-399 and PLS-418, both large."}
- Second reader's reason: Two traced faults drop a waiting change unsent.
  One value for the change on its way needs no saved-data change, and PLS-418 builds on it.
- Overlaps: PLS-418 plans sent and refused events over this queue; PLS-399 moves the outbox into its group rows.

## Change 4: Conflict choice (the app, row Sync)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Your version or theirs (`song-conflict-choice`).
- Owner's answers it follows: `conflict_deleted` (recommended `bring-back`).

What to build:

- One value for the changed-on-the-server question: Use mine sets the base version to the version the person was shown (theirsVersion), so a teammate's newer edit is never replaced unseen.
- The deleted case follows the answer conflict_deleted.

### The audit's records

#### Your version or theirs (`song-conflict-choice`)

- Area: sync-store.
  Stands: new.
  My decision: build as one value (Conflict choice).
- Finder: size S, payoff 4, confidence high, decision build.
  Second reader: verdict holds, size S, payoff 4, decision build.
- In one line: An open conflict is a list entry whose server version is stored and never read.
  A pull while the alert is up changes what Use mine overwrites, and a song deleted meanwhile makes Use mine do nothing.
- What a person meets today: Use mine can replace a teammate's newer edit unseen, or be lost if the song was deleted.
- Values today: conflicts @ ios/PraiseLineup/Sync/SyncModels.swift:380; theirsVersion, never read @ ios/PraiseLineup/Sync/SyncModels.swift:358; base version set @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:200; resolve @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:192-198; alert @ ios/PraiseLineup/Sync/SongConflictAlert.swift:13-20; pull skips only queued songs @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:363
- States today: no conflict; open, server copy shown; open, newer server copy pulled (no name); open, song deleted on server (no name); Use mine sending
- Faults as the second reader left them:
  - [confirmed, a person meets it] While the alert is up a pull can bring a teammate's newer version; Use mine then sends on that newer base and replaces an edit the person never saw.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:363, 369; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:192-197; ios/PraiseLineup/Sync/SyncEngine.swift:388-391
  - [confirmed, a person meets it, loses work] If the song was deleted on the server meanwhile, Use mine finds no song, the queued save sends nothing, and the person's version leaves without a word.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:365-367; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:195-197; ios/PraiseLineup/Sync/SyncEngine.swift:386
  - [needs-a-run, a person meets it] The alert is attached at the root; while stage mode's cover is up it likely cannot show, so a conflict waits through a set's pulls.
    Where: ios/PraiseLineup/App/RootView.swift:143; ios/PraiseLineup/Sync/SongConflictAlert.swift:14
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, shown] While the alert is up a pull can bring a teammate's newer version.
    Use mine then sends on that newer base, so it replaces an edit the person never saw, without a second question.
    Versions still holds it.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:363; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:192-197; ios/PraiseLineup/Sync/SyncEngine.swift:388-391
  - [missing-move, shown] If the song was deleted on the server while the alert was up, Use mine finds no song, queues a save that sends nothing, and the person's version leaves without a word.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:365-367; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:195-197; ios/PraiseLineup/Sync/SyncEngine.swift:386
- Shape after: type SongConflict keeps its base; resolve(_:choice:) in ChurchState+Sync.swift answers send(base: theirsVersion), keepTheirs or songGone. | states open; sendingMine; kept; songGone | events recorded; pulledNewer; pulledDeleted; choseMine; choseTheirs | home ios/PraiseLineup/Sync/ChurchState+Sync.swift | removes The unread theirsVersion, the silent no-op on a deleted song, and resolve's direct edit of the list.
- First fix: On Use mine, set the song's base version to the conflict's theirsVersion, so a newer server copy answers 409 and asks again.
- Second reader's summary: Both faults trace.
  The window is likely wider than it looks: the alert sits at the root, so a conflict recorded during stage mode probably waits behind the stage cover through many pulls before the person chooses.
- Missed in it: The alert shows neither version, so the person chooses blind.
  Use mine sends archived as nil, so a leader's archive meanwhile may be undone; the server's reading of a missing archived is unread.
  Only the first of several conflicts shows.
- Shape holds: Sending Use mine on theirsVersion makes a newer server copy answer 409, which asks again.
  The deleted case needs its own answer, which the owner's question decides.
  Cost: a second alert after a newer pull.
- Break risk (finder): ios/PraiseLineupTests/Sync/SyncSaveTests.swift:264 pins Use mine sending on the new version; it passes when no newer pull arrives.
  Saved conflicts keep their fields.
  The server's 409 answer is unchanged.
- Break risk (second reader): SyncSaveTests.swift:264 pins Use mine on the conflict's version; it still passes when no newer pull lands.
  Saved conflicts keep their fields.
  No UI test drives the alert.
  The 409 contract is unchanged.
- Tests: ios/PraiseLineupTests/Sync/SyncSaveTests.swift:264 covers record, ask and Use mine.
  Nothing covers a pull or a delete while the alert is up; the shape allows both as unit tests.
- For people: Use mine never silently replaces a teammate's newer edit, and a song deleted meanwhile does not make the person's choice vanish.
- For developers: Resolution moves into one function with a unit test for each pull that can arrive while the alert is up.
- For agents: Read one resolve function; theirsVersion gets its reader, and the deleted-song case has a name to search for.
- Owner question as the finder asked it: A song you edited is deleted by a leader while the changed on the server question is up.
  Should Use mine bring your version back as a new song, or say the song was deleted?
- Second reader's reason: Small, one file plus tests, and it ends a silent overwrite of a teammate's edit and a silent loss of the person's version.
- Overlaps: No open task edits SongConflictAlert.swift; PLS-418 changes the pull around it.

## Change 5: Sync status (the app, row Sync)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Sync status hides the last outcome (`sync-status-outcome`); Update required told three ways (`app-too-old-status`).

What to build:

- Keep the last outcome of a sync apart from the running flag, so the Update the app banner and the Offline line stop blinking every 30 seconds.
- Fold in app-too-old-status: update required is told once, from this value; delete the stored minimumAppVersion nothing reads.

### The audit's records

#### Sync status hides the last outcome (`sync-status-outcome`)

- Area: sync-store.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Sync status).
- Finder: size S, payoff 3, confidence high, decision build.
  Second reader: verdict holds, size S, payoff 3, decision build.
- In one line: SyncEngine.status is one value for a round that is running and for how the last round ended.
  Each round wipes Update the app, Offline or Could not sync while it runs, so they blink.
- What a person meets today: The Update the app banner and the Offline line blink every 30 seconds.
- Values today: status @ ios/PraiseLineup/Sync/SyncEngine.swift:18; status = .syncing @ ios/PraiseLineup/Sync/SyncEngine.swift:92; outcomes @ ios/PraiseLineup/Sync/SyncEngine.swift:102-108; round interval @ ios/PraiseLineup/Sync/SyncEngine.swift:20; Settings title @ ios/PraiseLineup/Screens/SettingsScreen.swift:58-64; update banner @ ios/PraiseLineup/Screens/Sunday/SundayScreen.swift:44-46
- States today: idle; running; offline; update required; failed; running after update required (no name); running after a failure (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] Each round sets status to syncing, so the Update the app banner on This Sunday leaves while the round runs and returns when it fails again, every 30 seconds.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:20, 92, 105; ios/PraiseLineup/Screens/Sunday/SundayScreen.swift:44-46
  - [confirmed, a person meets it] The Settings sync row flips between Offline or Could not sync and Syncing at each round, and the failure message and update line leave with it.
    Where: ios/PraiseLineup/Screens/SettingsScreen.swift:58-71
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] Each round sets status to syncing, so the Update the app banner on This Sunday leaves while the round runs and returns when it fails again, every 30 seconds while the app is open.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:92; ios/PraiseLineup/Sync/SyncEngine.swift:20; ios/PraiseLineup/Screens/Sunday/SundayScreen.swift:44-46
  - [illegal-state, shown] The Settings sync row flips between Offline or Could not sync and Syncing at each round, and the failure message goes with it, so the person cannot read why the phone does not sync.
    Where: ios/PraiseLineup/Screens/SettingsScreen.swift:58-68
- Shape after: type SyncStatus in SyncEngine.swift: the last outcome plus a running flag; after(_:) moves it on round started and round ended. | states idle; offline; updateRequired; failed; running | events roundStarted; roundEnded | home ios/PraiseLineup/Sync/SyncEngine.swift | removes The syncing case that overwrote the last outcome; the banner and Settings read the outcome and the running flag apart.
- First fix: Keep the last outcome in status and add a separate running flag; the banner and Settings read the outcome, and Settings shows Syncing only while a round runs after an idle outcome.
- Second reader's summary: Every round sets status to syncing first, so the Update the app banner and the Settings failure lines vanish for the length of each round, every 30 seconds while the app is open.
  Traced at SyncEngine.swift:92 and in both readers.
- Missed in it: The outcome outlives its group: sync(full:) returns before touching status when nothing is synced (SyncEngine.swift:83), so a sign-out or group change keeps the last outcome until a round runs.
  An unauthorized answer sets idle after signing out.
- Shape holds: Yes.
  Keeping the last outcome apart from a running flag removes both blinks.
  The finder left out one rule: what Settings shows while a round runs over a failed outcome, so Sync now still shows it is working.
- Break risk (finder): Tests that assert status after a round ends keep those values.
  The team-settings pictures in ios/ShotBaselines show Settings; the idle words do not change.
  PLS-418 rewrites round(full:), so do this first or inside it.
- Break risk (second reader): About twelve unit assertions compare engine.status with idle, offline and updateRequired; keeping those cases and dropping syncing keeps them.
  No UI test reads the sync row or the banner.
  Screenshot runs seed groups and skip sync, so approved pictures stay.
  PLS-418 rewrites round(full:).
- Tests: ios/PraiseLineupTests/Sync/SyncUpdateRequiredTests.swift and ios/PraiseLineupTests/Sync/SyncTests.swift:156 pin outcomes after a round.
  Nothing checks status during a round; the shape allows that unit test.
- For people: The Update the app banner and the Offline or Could not sync line in Settings stay steady instead of blinking every 30 seconds.
- For developers: One place says how a round's start and end change the status; a unit test can assert updateRequired holds while a later round runs.
- For agents: One type, SyncStatus, and one function to read in place of five writes in round(full:) and switches in two screens.
- Second reader's reason: The explicit value is the first fix: under a day, no saved data, two readers.
- Overlaps: PLS-418 rewrites SyncEngine.round(full:) in the same file.

#### Update required told three ways (`app-too-old-status`)

- Area: launch-session.
  Stands: new.
  My decision: fold (Sync status).
- Finder: size S, payoff 2, confidence high, decision fold-into.
  Second reader: verdict holds, size S, payoff 2, decision fold-into.
- In one line: The server's app-too-old answer is kept as a sync status, as a stored minimum version nobody reads, and as error words.
  Each sync round wipes the status, so the update banner blinks.
- What a person meets today: The same blinking banner, plus a stored value nothing reads.
- Values today: minimumAppVersion @ ios/PraiseLineup/Account/AppStatus.swift:76; set from launch check @ ios/PraiseLineup/Account/AppStatus.swift:126; Status.updateRequired @ ios/PraiseLineup/Sync/SyncEngine.swift:14; round sets syncing @ ios/PraiseLineup/Sync/SyncEngine.swift:92; 426 caught @ ios/PraiseLineup/Sync/SyncEngine.swift:105; 426 words @ ios/PraiseLineup/Account/APIClient.swift:139; Sunday banner @ ios/PraiseLineup/Screens/Sunday/SundayScreen.swift:44; Settings row @ ios/PraiseLineup/Screens/SettingsScreen.swift:61
- States today: idle; syncing; offline; updateRequired(minimum); failed(message)
- Faults as the second reader left them:
  - [confirmed, a person meets it] Each sync round sets status to syncing, so the Update the app banner and Settings row hide for the round, then return when the server refuses again.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:92, :105; ios/PraiseLineup/Screens/Sunday/SundayScreen.swift:44; ios/PraiseLineup/Screens/SettingsScreen.swift:61
  - [confirmed] AppStatusModel stores the minimum version from the launch check, and no screen or model reads it; only a unit test does.
    Where: ios/PraiseLineup/Account/AppStatus.swift:76, :126, :146; ios/PraiseLineupTests/Account/AppStatusTests.swift:72
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, likely] Each sync round sets the status to syncing, so the Update the app banner and Settings row vanish for the round, then return when the server refuses again.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:92, :105; ios/PraiseLineup/Screens/Sunday/SundayScreen.swift:44; ios/PraiseLineup/Screens/SettingsScreen.swift:61
  - [other, na] AppStatusModel stores the minimum version from the launch check, and no screen or model reads it.
    Where: ios/PraiseLineup/Account/AppStatus.swift:76, :126, :146
- Shape after: type SyncEngine keeps appTooOld(minimum) apart from whether a round is running, so a round never hides it. | states current; appTooOld(minimum) | events refusedAsTooOld(minimum); appUpdated | home ios/PraiseLineup/Sync/SyncEngine.swift | removes AppStatusModel.minimumAppVersion and the updateRequired case mixed into the running status.
- First fix: Delete AppStatusModel.minimumAppVersion, which nothing reads, and keep updateRequired while a round runs.
- Second reader's summary: Both faults hold.
  Each round sets syncing at ios/PraiseLineup/Sync/SyncEngine.swift:92 before the 426 comes back at :105, and only ios/PraiseLineupTests/Account/AppStatusTests.swift:72 reads minimumAppVersion.
  The banner fix is sync code.
- Missed in it: Account requests that get 426 show its words as a plain failure (ios/PraiseLineup/Account/APIClient.swift:139), and refresh drops it silently at ios/PraiseLineup/Account/AccountModel.swift:258, so only a sync round raises the banner.
- Shape holds: Keeping appTooOld apart from the running status removes the blink.
  The shape leaves the launch check out; AppStatusModel could set the same flag, so the banner shows before the first sync round fails.
- Break risk (finder): ios/PraiseLineupTests/Account/AppStatusTests.swift:72 asserts minimumAppVersion and must move to what a person sees.
  The banner fix changes sync status, which the sync area owns.
- Break risk (second reader): ios/PraiseLineupTests/Account/AppStatusTests.swift:72 asserts minimumAppVersion and changes if it goes. ios/PraiseLineupTests/Sync/SyncUpdateRequiredTests.swift pins the 426 path.
  Sunday and Settings read Status, which the sync area owns.
- Tests: Run AppStatusTests and SyncUpdateRequiredTests; add a test that a sync round keeps updateRequired while it runs.
- For people: The Update the app banner stays put until the person updates.
- For developers: One place answers whether this app is too old.
- For agents: An agent finds one too-old flag instead of three spellings.
- Second reader's reason: SyncEngine.Status is sync code; the sync area's finding on mixing running and result should carry this.
  Deleting the unread value is a one-line part of it.
- Overlaps: Sync area: SyncEngine.Status is sync code; only minimumAppVersion sits in this area.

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

### What the audit found about PLS-418

- Finder of sync-store on PLS-418: still stands: partly.
  Changed since it was filed: PLS-414 (343b8f7) keeps a parked group's unsent song edits and counts every group's outbox in Settings and the sign-out dialog.
  616c1b7 seeds a parked group's dates from its schedule (ios/PraiseLineup/Domain/ChurchStore+Groups.swift:92-100).
  Three of seven faults are fixed.
  Still standing: parked changes never sent, recordSync unguarded, a group switch mid-send, a parked song edit saved as Mine.
  Plan change: Remove the built parts: the applyParkedSongs guard, the waiting count and Lineup's parked dates.
  Keep sending parked changes at a full round.
  Add: a round keeps its group id so finishFirst, applySaved and recordSync write that group; a tempo, drawing or note on a parked song goes to its own group; build on the Outbox value from outbox-in-flight.
- Second reader of sync-store on PLS-418: agrees: True.
  Four faults remain as listed.
  Add to its plan: rename removeSong changes (ChurchState+Sync.swift:172-182), a parked-aware save in add() (ChurchStore.swift:180-189), Versions' address for a parked song (SyncEngine.swift:55), and the third-group move when Add to names another group.

### The audit's records

#### Sync rows of a parked group (`parked-group-sync`)

- Area: sync-store.
  Stands: part of filed PLS-418.
  My decision: fold (PLS-418).
- Finder: size L, payoff 5, confidence high, decision fold-into.
  Second reader: verdict holds-with-corrections, size L, payoff 5, decision fold-into.
- In one line: Sync reads and writes only the open group's rows.
  A parked group's waiting changes are never sent, and a round that outlives a group switch writes its answers into the group opened since.
- What a person meets today: Changes in a group that is not open are never sent.
- Values today: outbox loop @ ios/PraiseLineup/Sync/SyncEngine.swift:117; churchPath @ ios/PraiseLineup/Sync/SyncEngine.swift:130; recordSync @ ios/PraiseLineup/Sync/SyncEngine.swift:499; park and unpark @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:79-120; group switch @ ios/PraiseLineup/Domain/ChurchStore+Team.swift:38-39; song() reads parked songs @ ios/PraiseLineup/Domain/ChurchStore.swift:155; isNew for a parked song @ ios/PraiseLineup/Domain/ChurchStore.swift:180; prefs queued to the open group @ ios/PraiseLineup/Domain/ChurchStore.swift:221
- States today: open group in step; open group waiting; parked group waiting, never sent (no name); round running, group switched (no name); parked song edited (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] A parked group's waiting changes are never sent.
    Settings says they go when online, and Sync now in the sign-out dialog does not send them.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:117; ios/PraiseLineup/Screens/SettingsScreen.swift:66; ios/PraiseLineup/Screens/AccountExit.swift:44-45
  - [confirmed, a person meets it] A full round calls recordSync after the unavailable, reports and away reads with no open-group check, so a group opened meanwhile takes the old group's since and skips its own changes.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:494-499
  - [confirmed, a person meets it, loses work] Opening a group mid-send: finishFirst drops the new group's first waiting change, and applySaved writes the old group's song into the new group's songs.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:119-123; ios/PraiseLineup/Domain/ChurchStore+Team.swift:38-39
  - [confirmed, a person meets it, loses work] A leader of the open group can edit a parked song from Library; add() sees it as new and saves it as Mine with the group's id.
    Unpark then holds two songs with that id.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:89; ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:6; ios/PraiseLineup/Domain/ChurchStore.swift:180-189; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:109-110
  - [needs-a-run, a person meets it] A personal tempo, drawing or note on a parked song is queued to the open group and sent to its address.
    What the server answers there is unread.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:221; ios/PraiseLineup/Domain/Ink.swift:235-237; ios/PraiseLineup/Sync/SyncEngine.swift:130, 137
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] A parked group's waiting changes are never sent.
    Settings says they go when online, and Sync now in the sign-out dialog does not send them, so signing out after it still drops them.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:117; ios/PraiseLineup/Screens/SettingsScreen.swift:66; ios/PraiseLineup/Screens/AccountExit.swift:44-45
  - [stale-answer, shown] A full round awaits the away, reports and unavailable reads, then calls recordSync with no stillOpen check.
    A group opened meanwhile takes the old group's since and skips its own earlier server changes.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:494-499
  - [stale-answer, shown] Opening another group while a change is being sent: finishFirst removes the new group's first waiting change unsent, and applySaved writes the old group's song into the new group's rows.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:117-123; ios/PraiseLineup/Domain/ChurchStore+Team.swift:38-39
  - [illegal-state, likely] Saving an edit to a parked group's song treats it as new.
    With Mine as the add target it becomes the person's own song with the group song's id, and the group never gets the edit.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:180-189
  - [inconsistent, likely] A personal tempo, drawing or typed note on a parked group's song is queued to the open group and sent to the open group's address, which the server likely refuses.
    It never reaches its own group.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:221; ios/PraiseLineup/Domain/Ink.swift:235-237; ios/PraiseLineup/Sync/SyncEngine.swift:137
- Shape after: type PLS-418's GroupSync per group: SyncEngine.round(for:) with handle(_:) as the one writer of a group's sync rows, on PLS-399's GroupRows. | states inStep; waiting; sending; reading | events queued; roundStarted; sent; refused; offline; pulled; parkedSongsListed; groupOpened; signOutAsked | home ios/PraiseLineup/Sync/SyncEngine.swift | removes Sends and merges that assume the open group: churchPath, finishFirst, recordSync, and the open group's queue for a change on a parked song.
- First fix: Capture the group id when a round starts, and let finishFirst, applySaved and recordSync write that group's rows only.
  A change to a parked group's song goes into that group's rows and outbox.
- Second reader's summary: Faults 1 to 3 trace.
  Fault 4 is reachable, not only likely: Library opens a parked song and Edit chart reads the open group's leader role; unpark then holds two songs with one id.
  Fault 3 moves one group's song into another, against VISION.
- Missed in it: Versions of a parked song ask the open group's address and show none (SyncEngine.swift:54-55).
  With Add to set to a third group, add() opens that group and saves the parked song into it (ChurchStore.swift:185), moving a song between groups.
- Shape holds: A round keyed by group removes faults 1, 2, 3 and 5. Fault 4 lives in add(), which no round touches: it needs a parked-aware save that writes the parked group's songs and outbox. serverRevisions and every churchPath send must also take the group id.
- Break risk (finder): About 21 write sites gain a group id.
  Parked rows saved in church.json must still decode. ios/PraiseLineupTests/Account/GroupsTests.swift:328 pins PLS-414.
  A parked-aware save sits beside add(); the free-song limit check at ios/PraiseLineup/Domain/ChurchStore.swift:188 stays as it is.
- Break risk (second reader): GroupsTests.swift:328 and :358 pin parked rows and the count; SyncLiveTests drive real rounds.
  Parked SyncState in church.json must still decode.
  The free-song check at ChurchStore.swift:188 stays as it is.
  PLS-487 and PLS-488 edit ChurchStore.swift now.
- Tests: ios/PraiseLineupTests/Account/GroupsTests.swift:328 covers a parked unsent edit and the count.
  Nothing covers a switch mid-send, recordSync after a switch or a parked song's tempo.
  The shape allows unit tests for each.
- For people: Changes made in a group that is not open reach its team, and switching groups during a sync loses no change and misses no server change.
- For developers: One writer for a group's sync rows in place of about 21 write sites that assume the open group; a unit test can switch groups mid-round against a stub server.
- For agents: One function, handle(_:), and one GroupSync value to read; the open-group assumption stops hiding in churchPath and every send.
- Direction: {"name": "Queue to the song's own group", "tradeoff": "No group switch; the change waits in that group's outbox until PLS-418 sends parked changes.
  Editing needs a parked-aware save beside add()."}
- Direction: {"name": "Open the group first", "tradeoff": "Smallest change, as Add song does, but saving switches the open group under the person."}
- Second reader's reason: PLS-418 is this machine.
  Add fault 4's parked-aware save, Versions' path and the third-group move to its plan.
- Depends on: PLS-399; outbox-in-flight
- Overlaps: PLS-418 is this machine; PLS-399 rebuilds the group rows; PLS-487 and PLS-488 edit ChurchStore.swift.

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

### The audit's records

#### First run still reads the session (`first-run-reads-session`)

- Area: launch-session.
  Stands: leak in built PLS-398.
  My decision: small fix (Launch fixes).
- Finder: size S, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: FirstRunFlow owns the first-run page, but the made group, whether first run shows, and two sign-out moves still live in AccountModel, RootView and WelcomeScreen, so pages go stale or reset.
- What a person meets today: Try again shows for a group that is already open.
- Values today: page @ ios/PraiseLineup/Domain/FirstRunFlow.swift:19; handle @ ios/PraiseLineup/Domain/FirstRunFlow.swift:76; madeGroup @ ios/PraiseLineup/Account/AccountModel.swift:24; madeRequest @ ios/PraiseLineup/Account/AccountModel.swift:26; first run shown @ ios/PraiseLineup/App/RootView.swift:60; joined sent @ ios/PraiseLineup/App/RootView.swift:94; FirstRunMade.report @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:436; signOutHere @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:142
- States today: welcome; choose; instrument; join(code); create; made(group); invite(group); closed
- Faults as the second reader left them:
  - [confirmed, a person meets it] A made group whose load failed shows Try again.
    When the launch restore loads that same group, joined is ignored on a made page, so Try again stays for a group already open.
    Where: ios/PraiseLineup/Domain/FirstRunFlow.swift:128-131; ios/PraiseLineup/App/RootView.swift:93-94; ios/PraiseLineup/Account/AccountModel.swift:135
  - [confirmed] The made group is held in AccountModel.madeGroup and in the made page.
    FirstRunMade.report reads the account to choose flow events.
    This is structure; no person meets it.
    Where: ios/PraiseLineup/Account/AccountModel.swift:23-27; ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:435-445
  - [cannot-happen-today] RootView draws Welcome when identity is nil and the flow is closed.
    No path reaches it: the flow starts open when identity is nil, and losing identity sends signedOut, which opens a page.
    Where: ios/PraiseLineup/App/RootView.swift:60, :97-98; ios/PraiseLineup/Domain/FirstRunFlow.swift:86, :119-121; ios/PraiseLineup/App/PraiseLineupApp.swift:94-95
  - [confirmed, a person meets it] Sign out here signs out, lands on Welcome, then signs in another account with no event.
    With no groups the person sits on Welcome signed in; a second Sign in tap moves to Choose.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:142-147; ios/PraiseLineup/App/RootView.swift:98; ios/PraiseLineup/Screens/FirstRun/SignInSheet.swift:21
  - [confirmed, a person meets it] A Just me player on Create who uses Sign out here and signs in to an account with groups stays on Create while that group opens, because joined ignores the create page.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:142-147, :160; ios/PraiseLineup/Domain/ChurchStore+Team.swift:11, :66; ios/PraiseLineup/Domain/FirstRunFlow.swift:128-131
  - [confirmed, a person meets it, loses work] signedOut(signedIn: true) sends any page home.
    If the open group goes away on the server while a person types on Create from the app, the typed name is lost.
    Narrow.
    Where: ios/PraiseLineup/Domain/FirstRunFlow.swift:119-121; ios/PraiseLineup/App/RootView.swift:97; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:284
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, likely] A made group that failed to load shows Try again.
    When the launch restore then loads that group, .joined ignores the made page, so Try again stays for a group already open.
    Where: ios/PraiseLineup/Domain/FirstRunFlow.swift:128-131; ios/PraiseLineup/App/RootView.swift:93-94; ios/PraiseLineup/Account/AccountModel.swift:135
  - [duplicated-rule, na] The made group lives in both AccountModel.madeGroup and the made page.
    FirstRunMade.report reads the account after each create to choose flow events, so a screen holds flow rules.
    Where: ios/PraiseLineup/Account/AccountModel.swift:24-27; ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:435-445
  - [illegal-state, unknown] RootView shows first run when identity is nil or the flow is open.
    A closed flow with nil identity draws Welcome, whose choices the closed flow ignores.
    Where: ios/PraiseLineup/App/RootView.swift:60; ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:27; ios/PraiseLineup/Domain/FirstRunFlow.swift:98
  - [missing-move, likely] Sign out on a first-run page resets the flow to Welcome, then signs in another account without sending signedIn.
    An account with no groups stays on Welcome, signed in.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:142-147; ios/PraiseLineup/App/RootView.swift:98
  - [inconsistent, unknown] signedOut(signedIn: true) resets any open page to its home.
    If the only group goes away while a person types a band name on Create, the typed form is lost.
    Where: ios/PraiseLineup/Domain/FirstRunFlow.swift:119-121; ios/PraiseLineup/App/RootView.swift:97
- Shape after: type FirstRunFlow keeps the made group and its retry in the made page, and joined carries the opened group's id; RootView reads only the flow. | states welcome; choose; instrument; join(code); create; made(group, loaded); invite(group); closed | events chose; back; justMe; inviteLink; signedIn; signedOut; groupMade; groupLoaded; loadFailed; joined(group); done | home ios/PraiseLineup/Domain/FirstRunFlow.swift | removes AccountModel.madeGroup and madeRequest, FirstRunMade.report's reads of the account, and RootView's identity check for showing first run.
- First fix: joined carries the opened group's id, and a made page for that id moves to invite.
  Sign out here sends signedIn after its sign-in. signedOut(signedIn: true) keeps an open create or join page.
- Second reader's summary: The flow owns its page, but the made page ignores a matching join, Sign out here sends no event, and Back offers Sign in to a signed-in person.
  The closed flow with nil identity cannot happen today.
  The first fix is sound if it also clears madeGroup.
- Missed in it: Back from Choose or Join goes to Welcome while signed in, and its Sign in button answers at once (ios/PraiseLineup/Domain/FirstRunFlow.swift:92-94, pinned by ios/PraiseLineupTests/Domain/FirstRunFlowTests.swift:172-173).
  The plain Sign in on Join drops a typed code when no group is found (ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:329; ios/PraiseLineup/Domain/FirstRunFlow.swift:114-116). restore never clears madeGroup.
- Shape holds: Moving the made group into the page removes the duplicate, but AccountModel.madeGroup guards against a second group across Back, which a page cannot hold once left.
  The first fix needs joined(id), and should clear madeGroup when that id loads, or a later Create with the same name reloads it.
- Break risk (finder): ios/PraiseLineupTests/Domain/FirstRunFlowTests.swift:71-73 pins that joined leaves a made page alone, so a join elsewhere keeps the retry; the fix must keep that when the ids differ.
  The made-group tests in ios/PraiseLineupTests/Account/AccountTests.swift:159-241 read account.madeGroup.
- Break risk (second reader): ios/PraiseLineupTests/Domain/FirstRunFlowTests.swift:71-73 pins joined leaving a made page; keep that for a different id. ios/PraiseLineupTests/Domain/FirstRunFlowTests.swift:168-174 pins Back to Welcome while signed in. ios/PraiseLineupTests/Account/AccountTests.swift:151-240 read account.madeGroup.
  RootView must read the opened id from store.account to send joined(id).
- Tests: Add FirstRunFlowTests for joined with a matching and a different made group, Sign out here, and signedOut keeping Create.
  Run AccountTests, and FirstRunUITests with a local server.
- For people: A person who made a group never sees Try again for a group already open, and a typed band name survives a group going away.
- For developers: One type answers which first-run page shows and why; screens stop choosing flow events from account fields.
- For agents: An agent tests every first-run move in FirstRunFlowTests, with no store, account stub or screen.
- Second reader's reason: The page faults are small and local.
  Moving madeGroup into the flow loses the duplicate-group guard across Back, so only the joined(id) and Sign out here fixes pay.
- Overlaps: PLS-399 plans Session.handle to replace RootView's onChange handlers; joined(group) should be one of the events it returns.

#### Launch refresh undoes a group switch (`restore-undoes-switch`)

- Area: launch-session.
  Stands: part of filed PLS-399.
  My decision: small fix (Launch fixes).
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: restore copies the session before asking the server who this is, then writes that old copy back and loads its group, so a switch or sign-out made meanwhile is undone.
- What a person meets today: A group opened during launch switches back to the old one.
- Values today: saved copy @ ios/PraiseLineup/Account/AccountModel.swift:127; write back @ ios/PraiseLineup/Account/AccountModel.swift:130; load saved group @ ios/PraiseLineup/Account/AccountModel.swift:135; onlyIfOpen guard @ ios/PraiseLineup/Account/AccountModel.swift:214; refresh uses onlyIfOpen @ ios/PraiseLineup/Account/AccountModel.swift:255; group switch @ ios/PraiseLineup/Screens/Groups/LineupScreen.swift:15; restore each activation @ ios/PraiseLineup/App/RootView.swift:114-118
- States today: no saved session; restoring from saved copy; group loaded; signed out on 401
- Faults as the second reader left them:
  - [confirmed, a person meets it] A person who opens another group while restore waits is switched back: restore writes its saved copy at :130 and loads the saved group at :135 without onlyIfOpen.
    Where: ios/PraiseLineup/Account/AccountModel.swift:127-135; ios/PraiseLineup/Screens/Groups/LineupScreen.swift:15
  - [confirmed, a person meets it] Signing out while restore waits: :130 writes the old account back, the next request carries no token and gets 401, and signOut runs again.
    The old group shows for a moment.
    Where: ios/PraiseLineup/Account/AccountModel.swift:130, :132, :136-137
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, likely] A person who opens another group while restore waits on the server is switched back when restore writes its saved copy and loads the old group.
    Where: ios/PraiseLineup/Account/AccountModel.swift:127-135; ios/PraiseLineup/Screens/Groups/LineupScreen.swift:15
  - [stale-answer, unknown] Signing out while restore waits writes the old account back.
    The next call has no token and signs out again, so the old group shows for a moment.
    Where: ios/PraiseLineup/Account/AccountModel.swift:130, :136-137
- Shape after: type Part of PLS-399's Session: loadingGroups(user) drops an answer when the session ended or the open group changed while it waited. | states signedOut; loadingGroups(user); noGroups(user); inGroup(user, open); ended(user) | events restored(user); groupsRead(rows); opened(group); signOut; refused | home PLS-399's Session type, beside AccountModel in ios/PraiseLineup/Account/ | removes restore's saved copy, and the two different rules restore and refresh use for when a group may load.
- First fix: After GET me, stop if the token changed.
  Write the new user onto the current session, not the saved copy, and load the saved group only while it is still open (onlyIfOpen).
- Second reader's summary: Both faults hold, and the window is the whole restore, since ios/PraiseLineup/Account/AccountModel.swift:135 loads without onlyIfOpen.
  The finder cites the wrong test: ios/PraiseLineupTests/Account/AccountTests.swift:75 is a sign-in test.
  A plain onlyIfOpen fix breaks ios/PraiseLineupTests/Account/GroupsTests.swift:365-373, where restore must open the first group when the open one is gone.
- Missed in it: reconcileGroups at ios/PraiseLineup/Account/AccountModel.swift:133, and refreshGroups at ios/PraiseLineup/Account/AccountModel.swift:231, apply a late answer after sign-out and park the old account's groups as empty rows.
  Sign out and erase during restore keeps a SyncState that :130 started through syncChurch (ios/PraiseLineup/Domain/ChurchStore+Team.swift:42).
- Shape holds: Session.loadingGroups(user) dropping late answers removes both faults and the late parking.
  Its cost: every await in restore, start, refresh and refreshGroups must pass through it, and the open-the-first-group fallback that GroupsTests needs must become a named move.
- Break risk (finder): ios/PraiseLineupTests/Account/AccountTests.swift:75 and :434 pin restore loading the saved group and signing out an ended session.
  On a cold launch the saved group is the open one, so onlyIfOpen still loads it.
- Break risk (second reader): ios/PraiseLineupTests/Account/GroupsTests.swift:365-373 needs restore to open the first group when the open one is gone, so a plain onlyIfOpen fails it. ios/PraiseLineupTests/Account/AccountTests.swift:434-442 pins the 401 sign-out.
  No test holds an answer mid-flight, so the stub server may need a hold.
- Tests: Add AccountTests that hold GET me, open another group or sign out, then release it; assert the open group and the signed-out state.
  Run AccountTests and GroupsTests.
- For people: A group a person opens at launch stays open, and Sign out at launch stays signed out.
- For developers: restore and refresh share one rule for answers that arrive late.
- For agents: A held stub answer in a unit test shows the race; no test covers a switch during restore today.
- Second reader's reason: Checking the token and the open group after each await fixes both faults in one file now.
  PLS-399's Session can take the full shape later.
- Overlaps: PLS-399 fault 3 and its loadingGroups state cover the same requests; this fix can land before it or inside it.

#### Account request status shared by screens (`account-request-status`)

- Area: launch-session.
  Stands: new.
  My decision: small fix (Launch fixes).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 2, decision first-fix-only.
- In one line: AccountModel.busy and failure are one status shared by every account screen.
  Fourteen places clear failure by hand; Welcome shows it and never clears it.
- What a person meets today: A failed join's error shows under Sign in on Welcome.
- Values today: busy @ ios/PraiseLineup/Account/AccountModel.swift:20; failure @ ios/PraiseLineup/Account/AccountModel.swift:22; perform @ ios/PraiseLineup/Account/AccountModel.swift:460; Welcome failure line @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:103; Join clears @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:335; sheet clears @ ios/PraiseLineup/Screens/FirstRun/SignInSheet.swift:152; Settings clears @ ios/PraiseLineup/Screens/SettingsScreen.swift:337
- States today: idle; busy; failed(message)
- Faults as the second reader left them:
  - [confirmed, a person meets it] A failed join leaves its words in failure.
    Back from Join returns to Welcome, which shows failure and never clears it, so the join error appears under Sign in.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:103-105; ios/PraiseLineup/Domain/FirstRunFlow.swift:94
  - [confirmed, a person meets it] Two requests at once share busy; the first to finish sets it false while the other runs.
    The sign-out and delete dialog buttons never check busy, so they can overlap a running request.
    Where: ios/PraiseLineup/Account/AccountModel.swift:460-463; ios/PraiseLineup/Screens/AccountExit.swift:47-56
  - [confirmed] Fourteen screen handlers clear account.failure by hand; a screen that forgets shows another screen's words.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:335, :391, :428; ios/PraiseLineup/Screens/FirstRun/SignInSheet.swift:78, :91, :152; ios/PraiseLineup/Screens/SettingsScreen.swift:270, :337, :365, :403; ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:105
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, likely] A failed join leaves its message in failure.
    Back from Join returns to Welcome, which shows failure and never clears it, so the join error appears under Sign in.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:103-105; ios/PraiseLineup/Domain/FirstRunFlow.swift:94
  - [illegal-state, unknown] Two requests at once share busy.
    The first to finish sets busy false while the other still runs, so its buttons enable early.
    Where: ios/PraiseLineup/Account/AccountModel.swift:460-463
  - [duplicated-rule, na] Fourteen handlers clear failure by hand on appear or dismiss; a new screen that forgets shows another screen's error.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:335, :391, :428; ios/PraiseLineup/Screens/SettingsScreen.swift:270, :337, :365, :403; ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:105
- Shape after: type enum AccountRequest { idle, running(kind), failed(kind, message) }, so a screen shows only a failure of its own kind. | states idle; running(kind); failed(kind, message) | events start(kind); succeed; fail(message); dismiss | home ios/PraiseLineup/Account/AccountModel.swift | removes The fourteen hand clears of failure and the shared busy flag.
- First fix: Welcome clears account.failure when it appears, as Join, Create and the sign-in sheet do.
- Second reader's summary: All three faults hold.
  A failed join's words do show under Welcome's Sign in after Back. busy is one flag, and the sign-out and delete dialog buttons never check it.
  OwnerAdminModel repeats the same shared busy and failure.
- Missed in it: OwnerAdminModel repeats the pattern: one busy and one failure for every admin request (ios/PraiseLineup/Account/AppStatus.swift:167-168, :186-190), cleared by hand five times in ios/PraiseLineup/Screens/OwnerAdminScreen.swift.
  A failed delete copies account.failure into its own alert (ios/PraiseLineup/Screens/AccountExit.swift:72).
- Shape holds: Tagging each request with its kind removes the stale words and the shared flag.
  Costs: every perform caller and every screen that reads busy or failure changes, and OwnerAdminModel needs the same type to stay consistent.
- Break risk (finder): UI tests read first-run-failure and similar labels; a failure tagged with the wrong kind would hide a real error.
  The first fix changes only Welcome's appear.
- Break risk (second reader): Two views use the first-run-failure label (ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:104, :198), which UI tests may read.
  A failure tagged with the wrong kind hides a real error.
  The first fix touches only Welcome's appear, where Welcome's own sign-in failure still shows.
- Tests: Run WelcomeSignInUITests, and FirstRunUITests with a local server.
  Add an AccountTests case for two overlapping requests.
- For people: A person sees an error only on the page whose request failed.
- For developers: Screens stop clearing shared status by hand; perform tags each request with its kind.
- For agents: An agent adding an account screen cannot forget a clear, and a unit test can assert which request failed.
- Second reader's reason: Clearing failure when Welcome appears removes the one fault a person meets.
  The full type changes every screen that reads busy or failure, for a tidier model.

#### Invite code check answers late (`invite-code-check`)

- Area: launch-session.
  Stands: new.
  My decision: small fix (Launch fixes).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: Join keeps its code lookup in two view flags.
  A lookup cancelled by a new code still writes them, and any failed lookup reads as not live.
- What a person meets today: A live code reads as not live while typing, or offline.
- Values today: preview @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:298; checked @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:299; lookup task @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:339; not live text @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:319; canJoin @ ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:348; preview(code:) @ ios/PraiseLineup/Account/AccountModel.swift:317
- States today: not checked; checking; live(church); not live
- Faults as the second reader left them:
  - [needs-a-run, a person meets it] The code changes during a lookup mostly by a paste or a second invite link.
    The cancelled lookup then writes nil and checked, so not live may show for the new code until its answer.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:339-344; ios/PraiseLineup/Account/AccountModel.swift:318-320; ios/PraiseLineup/Account/APIClient.swift:123-124
  - [confirmed, a person meets it] preview(code:) turns every error into nil with try?, so offline or a server error shows That code is not live and asks for a new code.
    Where: ios/PraiseLineup/Account/AccountModel.swift:318-320; ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:319-321
  - [confirmed, a person meets it] The lookup is keyed on the code alone.
    When Sign in and join signs in and the join fails, preview stays nil and Join stays disabled until the person edits the code.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:339-341, :348, :352-353
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, likely] When the code changes during a lookup, the cancelled lookup returns nil and sets checked, so That code is not live shows for the new code until its own answer comes.
    Where: ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:339-344; ios/PraiseLineup/Account/AccountModel.swift:318
  - [inconsistent, likely] Offline or a server error also returns nil, so the page says the code is not live and asks for a new one when it may be live.
    Where: ios/PraiseLineup/Account/AccountModel.swift:318; ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:319-321
- Shape after: type enum CodeCheck { empty, checking(code), live(code, church), notLive(code), failed(code) }, written only for the code it checked. | states empty; checking(code); live(code, church); notLive(code); failed(code) | events codeChanged(code); answered(code, preview); lookupFailed(code) | home ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift | removes The preview and checked view flags, and reading every nil answer as not live.
- First fix: After the lookup, write preview and checked only when the task is not cancelled and the code is unchanged.
  Then let preview tell a missing code from an offline failure.
- Second reader's summary: Fault 2 holds: every lookup error, offline included, reads as not live.
  Fault 1 rests on when a cancelled task resumes, so it needs a run.
  The finder missed that the lookup reruns only when the code changes, so a failed Sign in and join leaves Join disabled.
- Missed in it: The finder left out the sign-in move: the check has no event for signing in or for a failed join, so it never reruns then (ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:339-341).
  The page reads account.isSignedIn in three more places (ios/PraiseLineup/Screens/FirstRun/WelcomeScreen.swift:317, :325, :348).
- Shape holds: CodeCheck keyed on the code it answered removes faults 1 and 2. It removes fault 3 only with a signedIn or retry event.
  Telling offline from not live needs preview(code:) to throw or return a result, which changes its one caller.
- Break risk (finder): FirstRunUITests and the team-join screenshot baselines read the not live text and the Join button.
  Steady states must look the same, so those pictures stay unchanged.
- Break risk (second reader): FirstRunUITests read code-not-live and the Join button. preview(code:) has one caller, so changing its return stays local.
  Steady pictures stay the same; an offline line is a new state that needs words and a design check.
- Tests: Add unit tests for the check with a cancelled and an offline answer.
  Run FirstRunUITests with a local server and the team-join screenshot baselines.
- For people: A person typing or pasting a code no longer sees a false not live message, and offline says offline.
- For developers: One value says what the code check knows, and for which code.
- For agents: The check becomes a small type an agent can test without a view or a server.
- Second reader's reason: Three small view fixes cover the faults: write only for the current code, tell offline apart, and rerun on sign-in.
  A separate type adds little for one view.

## Change 8: Unknown values (the app, row Session)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Server refusals and unknown values (`refusal-kinds`).
- Shared places, and the half that belongs here: refusal-kinds (step 1, app only).

What to build:

- Step 1 of refusal-kinds, in the app only: ServerRole and GroupKind gain an unknown case that any new value decodes to, and an answer the app cannot read is reported as its own kind, not as offline.
- It changes no server answer.
  Step 2 is the server change Refusal codes.

### The audit's records

#### Server refusals and unknown values (`refusal-kinds`)

- Area: server-account.
  Stands: new.
  My decision: build as one value (Unknown values, then Refusal codes).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size L, payoff 4, decision build.
- In one line: The contract has no refusal kind and no unknown case.
  The app guesses meaning from status codes and reason words, and a new role or group kind would make every older app look offline.
- What a person meets today: A new server value makes the app look offline, and people read Not Found.
- Values today: bare Abort reason Not Found @ backend:Tests/AppTests/Contract/error-not-found.json:3; APIError.isOffline @ ios/PraiseLineup/Account/APIClient.swift:49; decode failure as status nil @ ios/PraiseLineup/Account/APIClient.swift:104-105; words(status:reason:) @ ios/PraiseLineup/Account/APIClient.swift:134-142; ServerRole, no unknown case @ ios/PraiseLineup/Account/Models.swift:4; GroupKind, no unknown case @ ios/PraiseLineup/Account/Models.swift:20; server Role, unknown read as member @ backend:Sources/App/Models/Models.swift:92-95; groupIcons and groupColors @ backend:Sources/App/Handlers/Routes.swift:319-320
- States today: ok; offline, also an unreadable answer; 401 for every session end; 403 role, or group blocked; 404 missing, not a member, or older server; 409 rule refused; 426 update required
- Faults as the second reader left them:
  - [cannot-happen-today, a person meets it] ServerRole and GroupKind have no unknown case.
    A new server value fails ChurchDTO and MemberDTO; restore, refresh and refreshGroups swallow it, so groups and roles go stale, and sign-in or join says cannot read.
    Where: ios/PraiseLineup/Account/Models.swift:4-26, 57-67; ios/PraiseLineup/Account/AccountModel.swift:119, 135-138, 229-234, 256-258
  - [confirmed, a person meets it] A bare Abort sends Not Found or Unauthorized as reason, so words() never shows the app's own sentences.
    ContractAnswersTests accepts Not Found as the reason a person reads.
    Where: backend:Sources/App/Auth/Auth.swift:128; backend:Tests/AppTests/Contract/error-not-found.json:3; ios/PraiseLineup/Account/APIClient.swift:134-136; ios/PraiseLineupTests/Sync/ContractAnswersTests.swift:123-129
  - [confirmed, a person meets it] 403 means a role refusal or a blocked group; 404 means missing, not a member or an older server. setLook treats every 404 as an older server and keeps the pick on the phone.
    Where: backend:Sources/App/Auth/Auth.swift:143-163; ios/PraiseLineup/Account/AccountModel.swift:363-364
  - [confirmed, a person meets it] An answer the app cannot decode gets status nil, so isOffline is true and a sync round shows offline for a contract mismatch.
    Where: ios/PraiseLineup/Account/APIClient.swift:49, 104-105; ios/PraiseLineup/Sync/SyncEngine.swift:106
  - [confirmed] openapi.yaml lists no enums, says one to twelve parts where the code allows twenty, and never mentions 426 or X-App-Version.
    Where: backend:openapi.yaml:186; backend:Sources/App/Handlers/Routes.swift:351
- Faults as the finder wrote them (kind, reach):
  - [other, shown] ServerRole and GroupKind have no unknown case.
    If the server adds a role or group kind, GET /churches fails to decode on every older app, which then reads as offline and stops syncing.
    Where: ios/PraiseLineup/Account/Models.swift:4-26, 57-63; ios/PraiseLineup/Account/APIClient.swift:104-105
  - [inconsistent, shown] A bare Abort sends the status phrase, such as Not Found or Unauthorized, as its reason. words() prefers any reason sent, so the app's own plain sentences never show for these answers.
    Where: backend:Sources/App/Auth/Auth.swift:128; backend:Tests/AppTests/Contract/error-not-found.json:3; ios/PraiseLineup/Account/APIClient.swift:134-136
  - [inconsistent, shown] 403 means both your role cannot and this group is blocked; 404 means missing, not a member, or an older server. setLook treats every 404 as an older server.
    Where: backend:Sources/App/Auth/Auth.swift:147-163; ios/PraiseLineup/Account/AccountModel.swift:363-364
  - [inconsistent, shown] An answer the app cannot decode is reported as offline, so a contract mismatch looks like a network problem to people and to developers.
    Where: ios/PraiseLineup/Account/APIClient.swift:49, 104-105
  - [duplicated-rule, na] The icon and colour lists are written by hand on both ends. openapi.yaml lists no enums, says one to twelve parts where the code allows twenty, and never mentions 426.
    Where: backend:Sources/App/Handlers/Routes.swift:319-320; ios/PraiseLineup/Domain/GroupLook.swift:5, 27; backend:openapi.yaml:186
- Shape after: type RefusalKind enum sent as code in every error body, and APIError.kind in the app; unknown codes, roles and kinds decode to unknown. | states ok; offline; unreadable; signedOut; notAllowed; groupBlocked; notFound; conflict; updateRequired; unknown | events answer; networkFailure; decodeFailure | home backend:Sources/App/Handlers/Refusal.swift (new); ios/PraiseLineup/Account/APIClient.swift | removes Status-code guessing in AccountModel, SyncEngine and AppStatus, phrase-as-reason answers, and the offline label on an unreadable answer.
- First fix: Give ServerRole and GroupKind an unknown case that any new value decodes to, and report an unreadable answer as its own kind instead of offline.
  Both are app-only and change no server answer.
- Second reader's summary: No refusal carries a kind, and bare Aborts send the status phrase as reason.
  Correction: a new role or kind would not make the app look offline; restore, refresh and refreshGroups swallow the decode error, so groups and members silently stop updating.
  Sync pull decodes neither type.
- Missed in it: openapi.yaml also says 200 where leave, member removal and invite deletion answer 204 (openapi.yaml:206, 229, 274).
  The 426 body is its own UpdateRequiredBody.
  The server answers 400 to an unknown role in a body and reads an unknown stored role as member.
- Shape holds: Yes, at a cost.
  Vapor's default error middleware sends only error and reason, so a code needs a custom error middleware and a code at each Abort site.
  An unknown ServerRole must rank as member, because isLeader is self != .member (Models.swift:7).
- Break risk (finder): Older apps ignore an added code field; their decoder reads only reason.
  SavedAnswersTests lines 200-201 and the Contract folder pin today's error shape, which stays valid with an added field.
  Unknown cases change app switch statements.
  No migration.
- Break risk (second reader): SavedAnswersTests fails on any added key (SavedAnswersTests.swift:84-87), so error-forbidden.json and error-not-found.json must be re-recorded and synced.
  Older apps read only reason and ignore code.
  Every switch over ServerRole and GroupKind gains a case.
  No migration.
- Tests: ContractAnswersTests decodes saved server answers; SavedAnswersTests writes them.
  Nothing decodes an unknown role, kind or error.
  After: decode tests with unknown values and a status-to-kind table.
- For people: A future server value no longer makes the app look offline.
  People see the app's own sentences instead of Not Found or Unauthorized.
- For developers: One error kind replaces status checks spread over AccountModel, SyncEngine and AppStatus.
  ContractAnswersTests can pin each kind from a saved answer.
- For agents: An agent reads one RefusalKind list for every refusal and searches it by name, instead of status codes and reason strings in many files.
- Direction: {"name": "Typed code in the error body", "tradeoff": "Additive and exact: each refusal names its kind once on the server.
  Every Abort site needs a code over time."}
- Direction: {"name": "Map status and words in the app only", "tradeoff": "No server change, but the app keeps guessing from status and words, and PLS-286's Android app would copy the guesses."}
- Second reader's reason: blocked-group's app half and PLS-286 need typed refusals.
  Ship the app-only first fix first, then add codes to the error body.
- Overlaps: PLS-399 reads 401, 426 and offline for the session value.
  PLS-286's Android app needs the same refusal list.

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

### What the audit found about PLS-399

- Finder of launch-session on PLS-399: still stands: yes.
  Changed since it was filed: PLS-398 added FirstRunFlow; RootView now turns store changes into its joined and signedOut events (ios/PraiseLineup/App/RootView.swift:93-98), and AccountModel holds the made group (ios/PraiseLineup/Account/AccountModel.swift:23-27).
  PLS-414 kept parked groups' unsent songs (ios/PraiseLineup/Domain/ChurchStore+Groups.swift:255-275) and added waitingChangeCount for the sign-out warning (:220).
  Getting started added groupGuide to a group's rows.
  All seven faults stand; fault 5 is narrower.
  Plan change: Session.handle should return the FirstRunFlow events and replace RootView's three onChange handlers.
  A failed group read stays loadingGroups with retry, never noGroups, so Create and SignInRequest wait on it.
  GroupRows needs groupGuide and sharedLineNotes and keeps PLS-414's unsent-song rule.
  Ship first: clearAccount parks the open group under the ended user, and parked groups list only while signed in (faults 1, 4, 5).
- Second reader of launch-session on PLS-399: agrees: True.
  All seven faults stand.
  Corrections: groupGuide is already a per-group map; parking under the ended user needs a user id on ParkedGroup (ios/PraiseLineup/Domain/ChurchStore+Groups.swift:5-22); parkOpenGroup and unpark skip sharedLineNotes (ios/PraiseLineup/Domain/ChurchStore+Groups.swift:79-120), and dropGroups keeps it (ios/PraiseLineup/Domain/ChurchStore+Team.swift:50-67), so a leader's shared notes outlive a switch.

### The audit's records

#### Landing page after a session ends (`session-end-landing`)

- Area: launch-session.
  Stands: part of filed PLS-399.
  My decision: fold (PLS-399).
- Finder: size S, payoff 2, confidence high, decision fold-into.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision fold-into.
- In one line: Each way out of a session decides on its own where the person lands and what to clear, through justMe, hadGroup and the token, so the ways disagree.
- What a person meets today: Two ways out of a last group land on different pages.
- Values today: justMe @ ios/PraiseLineup/Domain/ChurchStore.swift:59; hadGroup @ ios/PraiseLineup/Domain/ChurchStore+Team.swift:52; clearAccount @ ios/PraiseLineup/Domain/ChurchStore+Team.swift:46; removeGroup @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:300; signOut() @ ios/PraiseLineup/Account/AccountModel.swift:160; signOut(_:) @ ios/PraiseLineup/Account/AccountModel.swift:181; deleteAccount @ ios/PraiseLineup/Account/AccountModel.swift:443; Start over @ ios/PraiseLineup/Screens/AccountExit.swift:62
- States today: Just me tabs; Welcome; Choose; next group open
- Faults as the second reader left them:
  - [confirmed, a person meets it] A Just me player who joined a band and picks Sign out, keep songs lands on Welcome; leaving that band instead keeps Just me.
    A test pins the Welcome landing.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:11, :52, :66; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:300-304; ios/PraiseLineupTests/Account/AccountTests.swift:305
  - [confirmed, a person meets it] Delete account sets the token to nil itself and skips forgetToken, so onSignOut never runs.
    The server cascades the device row away, but PushModel.registered stays set, so a new sign-in in the same run never registers push.
    Where: ios/PraiseLineup/Account/AccountModel.swift:446; ios/PraiseLineup/Notifications/PushModel.swift:141; praiselineup-backend Sources/App/Migrations/Migrations.swift:244
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, likely] A Just me player who joined a band and picks Sign out, keep songs lands on Welcome and is asked what they play again.
    Leaving that band instead keeps Just me.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:52, :66; ios/PraiseLineup/Domain/ChurchStore+Team.swift:11; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:300-308
  - [duplicated-rule, unknown] Delete account clears the token itself and skips forgetToken, so onSignOut never runs and push is not unregistered, unlike every sign-out.
    Where: ios/PraiseLineup/Account/AccountModel.swift:446; ios/PraiseLineup/Account/AccountModel.swift:166-177; ios/PraiseLineup/App/PraiseLineupApp.swift:78
- Shape after: type PLS-399's SessionEnd decides the landing once; ended(user) carries whether the person started as Just me. | states refused; signOut(LeaveChoice); deleted(LeaveChoice); startOver | events signOut(choice); deleteAccount(choice); startOver; refused; leftLastGroup | home PLS-399's Session type, beside AccountModel in ios/PraiseLineup/Account/ | removes hadGroup's landing rule in dropGroups and deleteAccount's own token clearing.
- First fix: deleteAccount goes through forgetToken, so onSignOut runs and push stops, as it does for Sign out.
- Second reader's summary: Fault 1 holds and is a product choice a test pins.
  Fault 2 holds, but the server already deletes the device row with the user.
  Its real effect: PushModel keeps its registered mark, so a later sign-in in the same run is never registered for push.
- Missed in it: The finder's table leaves out who stops push on each way out.
  A 401 sign-out unregisters with a session the server has ended, so the device row stays and the old account's pushes reach this phone.
  See the push entry under missed.
- Shape holds: SessionEnd would hold the landing rule and the push stop in one place, which removes both faults.
  It needs the owner's answer first, and the push stop must finish before the session ends, an order an enum alone does not give.
- Break risk (finder): ios/PraiseLineupTests/Account/AccountTests.swift:305 pins Welcome after Sign out, keep songs, and the dropGroups comment states it as intended.
  Changing it is a product choice, so the question comes first.
- Break risk (second reader): ios/PraiseLineupTests/Account/AccountTests.swift:296-309 pins Welcome after Sign out, keep songs, and the comment at ios/PraiseLineup/Domain/ChurchStore+Team.swift:48-49 states it. ios/PraiseLineupTests/Notifications/NotificationTests.swift:182-197 covers only signOut(), so a delete-account push test is new.
  Routing delete through forgetToken also clears madeGroup.
- Tests: Run FirstRunFlowTests, AccountTests and GroupsTests.
  Add an AccountTests case that delete account calls onSignOut, and one for the chosen landing.
- For people: A person lands on the same page however their last group or session ends.
- For developers: One table of ways out and landing pages replaces four functions that each decide.
- For agents: An agent changes the landing rule in one place and one test file.
- Owner question as the finder asked it: After Sign out, keep songs, should a person who started as Just me land on Just me, as leaving their last group does, or on Welcome as today?
- Second reader's reason: The landing is a product answer for PLS-399's SessionEnd.
  Sending deleteAccount through forgetToken is one line and belongs with the push entry under missed.

#### Teammates' typed notes across groups (`shared-notes-parking`)

- Area: sync-store.
  Stands: part of filed PLS-399.
  My decision: fold (PLS-399).
- Finder: size S, payoff 3, confidence high, decision fold-into.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision fold-into.
- In one line: Teammates' shared drawings park with their group, but their shared typed notes do not.
  Opening a group for the first time clears them, and the since pull never brings them back.
- What a person meets today: Shared typed notes leave the chart after a group switch and back.
- Values today: sharedLineNotes @ ios/PraiseLineup/Domain/ChurchStore.swift:89; ParkedGroup.sharedInk only @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:21; sharedInk parked @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:91; cleared on a new group @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:29; sign-out keeps typed notes @ ios/PraiseLineup/Domain/ChurchStore+Team.swift:56-57
- States today: open group's notes shown; parked group's notes left in place (no name); cleared by a first group open; kept after sign-out (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] Joining or making a group clears every shared typed note; back in the first group they stay hidden until each changes, since the pull asks only for changes.
    Where: ios/PraiseLineup/Sync/ChurchStore+Sync.swift:20, 29; ios/PraiseLineup/Domain/ChurchStore+Team.swift:38-42; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:269
  - [confirmed] Sign out, keep my songs drops group drawings and teammates' drawings but keeps typed notes on group songs and teammates' shared notes.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:50-67
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] Opening a group for the first time clears every shared typed note.
    Back in the first group, teammates' shared notes stay hidden until each changes on the server, since the pull asks only for changes.
    Where: ios/PraiseLineup/Sync/ChurchStore+Sync.swift:20-29; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:5-22
  - [duplicated-rule, na] Sign out, keep my songs drops drawings on group songs and teammates' drawings, but keeps typed notes on group songs and teammates' shared notes.
    One rule, two answers.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:50-62
- Shape after: type PLS-399's GroupRows carries sharedLineNotes beside sharedInk; park, unpark and leave move or clear both. | states open; parked; gone | events park; unpark; leave | home ios/PraiseLineup/Domain/ChurchStore+Groups.swift | removes The clear in syncChurch for typed notes and the different sign-out rules for drawings and typed notes.
- First fix: Add sharedLineNotes to ParkedGroup and move it in parkOpenGroup and unpark, as sharedInk is; in dropGroups, clear it and filter typed notes as drawings are.
- Second reader's summary: Correction: the clear runs only when the opened group has no sync row yet, such as a group just joined or made.
  Groups listed by refreshGroups already have one, so syncChurch returns early.
  Fault 2 is already PLS-399's seventh fault.
- Missed in it: The reverse holds too: notes are not parked, so a parked song opened from Library shows its shared typed notes but not its shared drawings.
- Shape holds: GroupRows with sharedLineNotes beside sharedInk removes both faults.
  The cost is PLS-399's migration, which it already plans.
- Break risk (finder): ParkedGroup is saved in church.json; a new optional field reads old saves.
  PLS-399 rebuilds these rows, so a first fix now must merge into it.
- Break risk (second reader): ParkedGroup gains an optional field, so old saves read.
  GroupsTests.swift:358 relaunches two groups and should pass.
  PLS-399's spec already lists sharedLineNotes in GroupRows.
- Tests: ios/PraiseLineupTests/Sync/SyncLineNoteTests.swift covers sending and pulling notes; ios/PraiseLineupTests/Account/GroupsTests.swift:358 covers two groups across a relaunch.
  Nothing parks shared notes.
- For people: Teammates' shared typed notes stay on the chart after switching groups and back.
- For developers: One list of a group's rows in place of park, unpark, syncChurch, leaveSync and dropGroups each naming fields; a unit test parks, unparks and compares every row.
- For agents: Read GroupRows to know what a group owns; a field added there is parked, restored and cleared everywhere.
- Second reader's reason: PLS-399's GroupRows already lists sharedLineNotes and this sign-out fault; a separate fix now would be rewritten by it.
- Overlaps: PLS-399 owns group rows; PLS-422 owns note copies.

#### Just me or several groups (`home-kind-rule`)

- Area: shell-team-settings.
  Stands: part of filed PLS-399.
  My decision: fold (PLS-399).
- Finder: size M, payoff 3, confidence medium, decision fold-into.
  Second reader: verdict holds-with-corrections, size M, payoff 3, decision fold-into.
- In one line: The home's kind is read from two predicates, isJustMe and hasSeveralGroups, in 55 lines across 19 files, and their order decides the screen.
  After the server drops the open group, both can be true.
- What a person meets today: A removed open group leaves a mix of Just me and group tabs.
- Values today: justMe @ ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:9; account.church @ ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:9; parked groups @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:144; hasSeveralGroups @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:152
- States today: Just me, no group; one open group; several groups, one open; justMe kept, parked groups, none open (no name); signed in, parked groups, none open (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] refreshGroups calls reconcileGroups, which forgets a dropped open group and opens none.
    With justMe kept and two parked groups, isJustMe and hasSeveralGroups are both true until the next restore.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:96-98; ios/PraiseLineup/Account/AccountModel.swift:228-231; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:284; ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:9
  - [confirmed] The two predicates are read in 55 lines across 19 files; 5 files read both, and Shell.swift holds 14 of the lines.
    Where: ios/PraiseLineup/App/Shell.swift:31, 33, 72, 74, 168, 175, 187, 251
  - [confirmed, a person meets it] The same drop for a person who never chose Just me makes identity nil, so first run shows its home page although parked groups remain, until the next restore opens one.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:10-14; ios/PraiseLineup/App/RootView.swift:97; ios/PraiseLineup/Domain/FirstRunFlow.swift:119-121
  - [confirmed, a person meets it] A 401 signs out through clearAccount, which keeps parked groups.
    A Just me player who joined groups then sees Lineup and Groups tabs while Settings says Not signed in.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:104; ios/PraiseLineup/Account/AccountModel.swift:160-163; ios/PraiseLineup/Domain/ChurchStore+Team.swift:46
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] When the server stops listing the open group, reconcileGroups forgets it and opens no other.
    With justMe kept and two parked groups, both predicates are true: the shell shows group tabs while checks that read isJustMe first act as Just me.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:284; ios/PraiseLineup/Domain/ChurchStore+Team.swift:66; ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:9; ios/PraiseLineup/App/Shell.swift:31-34
  - [duplicated-rule, na] The order of the two checks is repeated per screen: 55 lines in 19 files, 14 in Shell.swift alone.
    Where: ios/PraiseLineup/App/Shell.swift:31, 33, 72, 74, 168, 175, 251
- Shape after: type enum HomeKind { justMe, oneGroup, severalGroups, noGroupOpen }, derived once as ChurchStore.home from the PLS-399 session value. | states justMe; oneGroup; severalGroups; noGroupOpen | events joined; groupOpened; groupRemoved; leftAll; sessionEnded | home ios/PraiseLineup/Domain/ChurchStore+JustMe.swift | removes The paired checks of isJustMe and hasSeveralGroups in 19 files and the order each shell gives them.
- First fix: In reconcileGroups, when the open group is gone, open the first parked group, as removeGroup already does.
- Second reader's summary: The mix is real but comes only from a full sync's refreshGroups; restore opens the next group itself.
  55 lines in 19 files read one predicate; only 5 files read both, so order matters in 5. Two worse paths were missed.
- Missed in it: clearAccount keeps parked groups after a 401.
  The non-Just-me path shows first run mid-session. reconcileGroups also runs before load in start and restore, so a first fix there switches groups twice on those paths.
- Shape holds: A derived HomeKind with a noGroupOpen case names the mix and ends the order question.
  It must come from PLS-399's session value, or the 401 and Welcome paths stay.
  The first fix only covers refreshGroups.
- Break risk (finder): Saved church.json holds justMe and parked groups, so the kind must be derived, not saved.
  FirstRunUITests, SidebarSelectionUITests and pictures of the Just me and several-groups homes pin today's views.
  PLS-399 reshapes the same state.
- Break risk (second reader): Saved church.json holds justMe and parked; derive, never save.
  FirstRunUITests, SidebarSelectionUITests and the Just me and several-groups pictures pin the homes.
  GroupsTests and GettingStartedTests call reconcileGroups.
- Tests: GroupsTests, GroupLookTests and GettingStartedTests call reconcileGroups but never with justMe kept.
  A unit test can drive reconcileGroups that way and check the home kind.
- For people: A person whose open group was removed lands in their next group, not a mix of Just me and group tabs.
- For developers: One home value replaces 55 reads of two flags whose order matters.
  A unit test can check every mix of justMe, open and parked groups.
- For agents: Switch on one HomeKind in place of learning which flag each screen checks first.
- Second reader's reason: PLS-399 owns the session and open group; both new paths are session faults.
  Add them to its fault list.
- Depends on: PLS-399
- Overlaps: PLS-399 builds the session value this reads; its fault list names the Just me tabs after a session ends.

#### Answers written to the open group (`group-answer-target`)

- Area: shell-team-settings.
  Stands: part of filed PLS-399.
  My decision: fold (PLS-399).
- Finder: size S, payoff 2, confidence medium, decision fold-into.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision fold-into.
- In one line: Account requests share one busy flag and one failure message, and a server answer is written into whichever group is open when it lands.
  Add a person can put the person in another group's list.
- What a person meets today: A person added to one group shows in another group's list.
- Values today: busy @ ios/PraiseLineup/Account/AccountModel.swift:20; failure @ ios/PraiseLineup/Account/AccountModel.swift:22; church read at send @ ios/PraiseLineup/Account/AccountModel.swift:393; people of the open group @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:40-47
- States today: idle; a request running; failed with a message; answer for a group no longer open (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] addPerson, rename and link send for the group open at the start, then apply the answer to whichever group is open.
    A push tap meanwhile switches group, and the person lands in that group's list.
    Where: ios/PraiseLineup/Account/AccountModel.swift:392-397, 401-406; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:113-117; ios/PraiseLineup/App/RootView.swift:173-176
  - [confirmed, a person meets it] applyPeople merges by id and removes only rows with deletedAt, so later pulls of that group never remove the stray person.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:40-47, 362
  - [confirmed] Fourteen views clear the shared failure, most on appear, so a failure shows only in the sheet up when it lands.
    Where: ios/PraiseLineup/Screens/Team/PeopleWithoutApp.swift:73, 128; ios/PraiseLineup/Screens/SettingsScreen.swift:337, 365, 403
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, likely] Add a person sends the request for the open group, then writes the answer into the group open when it lands.
    If a tapped push switches group meanwhile, the person shows in the other group's list.
    Where: ios/PraiseLineup/Account/AccountModel.swift:392-397; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:113-117; ios/PraiseLineup/App/RootView.swift:173-176
  - [duplicated-rule, na] Screens clear the shared failure in 14 places, most when a sheet opens, so a failure shows only in the sheet that is up when it lands.
    Where: ios/PraiseLineup/Screens/Team/PeopleWithoutApp.swift:73, 128; ios/PraiseLineup/Screens/SettingsScreen.swift:337, 365, 403
- Shape after: type PLS-399's group data value, written by group id: applyPerson(_:to:) drops an answer for a group this device no longer holds. | states idle; running; failed | events sent; answered; refused; groupSwitched | home ios/PraiseLineup/Account/AccountModel.swift | removes Writes of a server answer into whatever group is open, and the onAppear clears of the shared failure.
- First fix: Pass the church id into applyPerson and drop the answer when that group is no longer open.
- Second reader's summary: The stale write is real and lasts: applyPeople only merges, so the stray person stays in the other group's list until that group reloads from scratch.
  A push tap during the request triggers it.
  The 14 failure clears are confirmed.
- Missed in it: Rename and link have the same fault. removeMember already writes by church id, so the house fix exists beside it. handOver reloads the group it started on and can switch the open group back (see missed).
- Shape holds: Writing by group id removes the stray rows.
  It needs a way to write into a parked group, which PLS-399's group data value gives.
  One shared busy flag stays acceptable.
- Break risk (finder): PLS-399 reshapes group data in the same files; doing this apart would conflict.
  SyncLiveTests and the people-without-the-app paths pin adding a person.
- Break risk (second reader): SyncLiveTests adds people against a local server.
  PLS-399 reshapes the same store files, so a separate change would conflict.
- Tests: SyncLiveTests adds a person against a local server.
  Afterwards a unit test can switch group before the answer and check both lists.
- For people: A person added to one group never shows in another group's list.
- For developers: Answers name their group, so a unit test can switch group mid-request and check where the write goes.
- For agents: One rule to read: writes go to the group named in the request, not to the open one.
- Second reader's reason: It is PLS-399's group data value in practice; fixing it apart would touch the same lines twice.
- Depends on: PLS-399
- Overlaps: PLS-399 owns session and group data in AccountModel and the store.

#### Open group switched back by a late load (added by the second reader of shell-team-settings)

- My decision: fold (PLS-399).
  Second reader: size S, payoff 3, decision fold-into.
- In one line: restore and handOver load the group open when they started, after network waits, with onlyIfOpen false.
  A push tap or sidebar pick meanwhile is undone and the page shows the old group.
  Belongs in PLS-399.
- What a person meets today: A notification tap or sidebar pick during a load is undone.
- Where: ios/PraiseLineup/Account/AccountModel.swift:127-135, 198-215, 337-340; ios/PraiseLineup/App/RootView.swift:114-119, 170-176; ios/PraiseLineup/App/Shell.swift:284-291
- Faults:
  - restore captures saved at AccountModel.swift:127 and loads saved.church at 135 after two awaits; a group opened by openPush (RootView.swift:173-174) in between is switched back.
    Ordering of a push tap and the foreground round needs a device run.
  - handOver reloads its starting group at AccountModel.swift:340 without onlyIfOpen, reopening it if the person switched groups meanwhile.
  - refresh passes onlyIfOpen true (AccountModel.swift:255), so the house rule exists but two callers skip it.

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

### The audit's records

#### Push device registration (`push-device`)

- Area: stage-notify.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Push device).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 4, decision build.
- In one line: Whether the server knows this phone and its muted kinds lives in a token, an in-memory signature and RootView's task id.
  A failed send is not retried, and sign-out and account deletion leave the server out of step.
- What a person meets today: A muted kind of notification still arrives, and a new account on the phone gets none.
- Values today: deviceToken @ ios/PraiseLineup/Notifications/PushModel.swift:94; registered @ ios/PraiseLineup/Notifications/PushModel.swift:103; muted @ ios/PraiseLineup/Notifications/NotificationSettings.swift:64; PushKey task id @ ios/PraiseLineup/App/RootView.swift:133-135; onSignOut @ ios/PraiseLineup/Account/AccountModel.swift:158; storage.token @ ios/PraiseLineup/Account/AccountModel.swift:174, 446
- States today: no token; token, not sent; sent (signature matches); send failed, waiting for a change (no name); removing: one DELETE in flight; removed or not, unknown (no name); signed out with signature kept (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] A failed PUT, such as a mute changed offline, is retried only when the token, the mutes or sign-in change, or after a cold launch.
    Until then the server keeps sending the muted kind.
    Where: ios/PraiseLineup/App/RootView.swift:133-135; ios/PraiseLineup/Notifications/PushModel.swift:141-145
  - [confirmed, a person meets it] Sign-out sends the device DELETE once with try? and nothing tries again, so an offline sign-out leaves the old person's group pushes coming to this phone.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:149-153; ios/PraiseLineup/Account/AccountModel.swift:167-177
  - [needs-a-run, a person meets it] The device DELETE runs in a loose task while signOut awaits DELETE me/session with the same session.
    The devices route needs a signed-in session, so if the session ends first the DELETE is refused.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:152; ios/PraiseLineup/Account/AccountModel.swift:182, 187-190; backend FeedRoutes.swift:68-69
  - [confirmed, a person meets it] Account deletion clears the token without onSignOut, so registered keeps its signature.
    Signing in to another account in the same run sends no PUT, and that account gets no pushes until a cold launch.
    Where: ios/PraiseLineup/Account/AccountModel.swift:443-446; ios/PraiseLineup/Notifications/PushModel.swift:141
  - [needs-a-run, a person meets it] Correction: the server deletes a device only for the old session's user, so a different account's new PUT survives.
    Only the same person signing back in before both old DELETEs land can lose pushes.
    Where: backend Sources/App/Handlers/FeedRoutes.swift:306-310; ios/PraiseLineup/Notifications/PushModel.swift:143-144, 152
  - [confirmed, a person meets it] Missed: restore signs out on a 401 with the dead session, so its device DELETE always fails.
    The server pushes to the signed-out phone until another sign-in's PUT or the 90-day sweep.
    Where: ios/PraiseLineup/Account/AccountModel.swift:136-137, 160-172; ios/PraiseLineup/Notifications/PushModel.swift:152; backend Push.swift:121-128
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] A mute changed offline, or any failed PUT, is retried only when the token, the mutes or sign-in change, or after a cold launch.
    Meanwhile the server keeps sending the muted kind while the app is closed.
    Where: ios/PraiseLineup/App/RootView.swift:133-135; ios/PraiseLineup/Notifications/PushModel.swift:141-145
  - [missing-move, shown] Sign-out sends the device DELETE once and drops any failure.
    Offline, the server keeps pushing the signed-out person's groups to this phone, and nothing tries again.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:149-153; ios/PraiseLineup/Account/AccountModel.swift:167-177
  - [stale-answer, likely] The device DELETE runs in a loose task while signOut awaits DELETE me/session with the same session.
    If the session ends first, the device DELETE is refused and the old person's pushes keep coming.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:152; ios/PraiseLineup/Account/AccountModel.swift:182, 190
  - [illegal-state, shown] Deleting the account clears the sign-in without onSignOut, so registered keeps its signature.
    Signing in to another account in the same run sends no PUT, and that account gets no pushes until a cold launch.
    Where: ios/PraiseLineup/Account/AccountModel.swift:443-446; ios/PraiseLineup/Notifications/PushModel.swift:141
  - [stale-answer, likely] A quick sign-out and sign-in sends the old DELETE and the new PUT unordered.
    If the DELETE lands last, the server drops this phone while registered says it is sent.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:143-144, 152
- Shape after: type PushDevice, an enum with after(_ event) -> (PushDevice, [DeviceCall]); RootView sends it events and runs the calls in order. | states noToken; unsent; sending; sent; failed; removing | events token; mutesChanged; signedIn; signedOut; accountDeleted; appActive; putDone; putFailed; deleteDone; deleteFailed | home ios/PraiseLineup/Notifications/PushDevice.swift | removes The signature string, PushKey's task id as the only retry trigger, the loose DELETE task, and account deletion's silent skip of unregister.
- First fix: Retry a failed PUT each time the app comes back (scenePhase in PushKey), clear registered whenever the sign-in ends, account deletion included, and await the device DELETE before DELETE me/session.
- Second reader's summary: Four of five faults hold.
  The quick sign-out race is narrower than stated: the server removes a device only for the old session's user.
  The finder missed that a sign-out after a 401 sends a DELETE that always fails.
  A retried DELETE needs a session that is already gone.
- Missed in it: The 401 sign-out path in restore, whose DELETE cannot succeed.
  The server's own bound: devices unseen for 90 days are swept.
  The PUT moves an existing token to the new user (FeedRoutes.swift:294-299), so any later sign-in's PUT repairs most faults.
- Shape holds: PushDevice fixes the PUT retry and account deletion.
  A failed DELETE cannot be retried after DELETE me/session or a 401: the session is dead.
  The real fix is to order the device DELETE before me/session, plus a server rule for dead sessions, which the shape leaves out.
- Break risk (finder): NotificationTests pins one PUT for the same token and mutes, and the DELETE on sign-out; both stay.
  A retried DELETE must keep the old session in memory only.
  The devices route is unchanged.
  PushDeliveryUITests needs its environment to run.
- Break risk (second reader): NotificationTests.swift:153-180 pins one PUT per token and mutes; 182-198 pins the DELETE carrying the old session through onSignOut.
  PLS-399 rewrites the same three sign-out paths in AccountModel.
  A server rule to drop devices by session changes the devices contract.
- Tests: Two NotificationTests cases cover the happy path; PushDeliveryUITests proves delivery when set up.
  The shape allows unit tests for an offline mute, account deletion, a failed DELETE and a quick re-sign-in.
- For people: A kind muted offline stops arriving once the app is back, a new account on the phone gets its pushes, and a signed-out person's groups stop pushing here.
- For developers: The rule sits in PushModel, RootView's task id and three sign-out paths in AccountModel today.
  Afterwards one after(_:) that a unit test drives through every failure without a server.
- For agents: Search PushDevice to find every state the server's copy of this phone can be in, with one function and its unit tests instead of four files.
- Second reader's reason: Muted kinds still arriving, a new account without pushes and a signed-out phone still pushed all reach people.
  Build after PLS-399, which owns the session end this machine reads.
- Overlaps: PLS-399 (one session value) changes the same sign-out and account deletion paths in AccountModel; build one after the other.

#### Push registration across sign-out (added by the second reader of launch-session)

- My decision: fold (Push device).
  Second reader: size M, payoff 4, decision first-fix-only.
- In one line: Whether the server may push to this phone is held in PushModel.registered, an unawaited delete Task and the server's device row.
  Each way out stops it differently, so pushes reach a signed-out phone, or a new account gets none.
- What a person meets today: A signed-out phone still gets the old account's notifications.
- Where: ios/PraiseLineup/Notifications/PushModel.swift:103, :137-153; ios/PraiseLineup/Account/AccountModel.swift:167-191, :446; ios/PraiseLineup/App/PraiseLineupApp.swift:78; ios/PraiseLineup/App/RootView.swift:133-135; praiselineup-backend Sources/App/Handlers/FeedRoutes.swift:69, :306-309; praiselineup-backend Sources/App/Push.swift:104, :128-129
- Faults:
  - A 401 sign-out from restore, refresh, perform or a sync round unregisters with a session the server ended, so DELETE devices fails and the old account's pushes reach this phone until a sign-in or 90 days: ios/PraiseLineup/Account/AccountModel.swift:136-137, :466; praiselineup-backend Sources/App/Push.swift:104.
  - Sign out sends DELETE me/session while the unregister Task sends DELETE devices; if the session delete lands first, the device delete gets 401 and the row stays.
    Needs a run: ios/PraiseLineup/Account/AccountModel.swift:182, :190; ios/PraiseLineup/Notifications/PushModel.swift:152.
  - Delete account skips forgetToken, so registered stays set and a new sign-in in the same run never registers push: ios/PraiseLineup/Account/AccountModel.swift:446; ios/PraiseLineup/Notifications/PushModel.swift:141.
  - Only signOut() has a push test; signOut(_:), deleteAccount and a 401 sign-out have none: ios/PraiseLineupTests/Notifications/NotificationTests.swift:182-197.

#### Push token life (`device-token`)

- Area: server-data.
  Stands: new.
  My decision: fold (Push device).
- Finder: size S, payoff 2, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size M, payoff 2, decision first-fix-only.
- In one line: A device row lives until the app deletes it or 90 days pass.
  Tokens Apple refuses stay, and a failed sign-out delete keeps the old account's pushes.
- What a person meets today: The server never removes a token Apple reports as gone.
- Values today: Device row @ backend:Sources/App/Models/FeedModels.swift:44; registerDevice @ backend:Sources/App/Handlers/FeedRoutes.swift:287; unregisterDevice @ backend:Sources/App/Handlers/FeedRoutes.swift:306; Apple refusal only logged @ backend:Sources/App/LivePush.swift:31; 90-day cleanup @ backend:Sources/App/Push.swift:128; registered (memory only) @ ios/PraiseLineup/Notifications/PushModel.swift:103
- States today: registered; refused by Apple, still kept; unregistered (row deleted); removed after 90 days unseen; unnamed: phone signed out, row still on the account
- Faults as the second reader left them:
  - [confirmed] Tokens Apple refuses are logged and kept, so the server keeps sending to them until 90 days pass without a register.
    Where: backend:Sources/App/LivePush.swift:31-33; backend:Sources/App/Push.swift:128-129
  - [confirmed, a person meets it] Sign-out sends one unregister and ignores its failure.
    A phone signed out offline keeps getting the old account's pushes until someone signs in on it and the token moves.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:149-153; backend:Sources/App/Handlers/FeedRoutes.swift:294-298, :306-309
- Faults as the finder wrote them (kind, reach):
  - [other, na] Tokens Apple refuses are logged and kept, so the server keeps sending to them for up to 90 days.
    Where: backend:Sources/App/LivePush.swift:31-33; backend:Sources/App/Push.swift:128-129
  - [missing-move, likely] Sign-out sends one unregister and ignores its failure, so a phone signed out while offline keeps getting the old account's group pushes.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:149-153; backend:Sources/App/Handlers/FeedRoutes.swift:306-309
- Shape after: type DeviceToken lifecycle: the server deletes a refused token, and the app queues its unregister until it is sent. | states registered; unregistered | events register; appleRefused; signOut; unseen90Days | home backend:Sources/App/LivePush.swift and ios/PraiseLineup/Notifications/PushModel.swift | removes Sends to dead tokens for up to 90 days, and the unregister that is sent once and forgotten.
- First fix: Delete the device row when Apple answers Unregistered or BadDeviceToken, and have the app queue its unregister so it is sent once the phone is online.
- Second reader's summary: Both faults hold.
  The queued unregister costs more than stated: the app must keep the old account's session after sign-out until the delete goes through.
  Deleting refused tokens is a server half that stands alone; delete on Unregistered only.
- Missed in it: The token moves to whoever signs in next, which closes the gap then.
  Two registers of one token at once hit the unique index and answer 500.
- Shape holds: Deleting on Unregistered is safe.
  BadDeviceToken can mean a sandbox and production mix-up, so do not delete on it.
  The app queue needs the old session kept, or a sign-out that waits for the delete.
- Break risk (finder): No API change and no migration.
  A BadDeviceToken from a sandbox and production mix-up deletes a good row, which the app's next launch registers again.
  Older apps keep their one-shot unregister.
- Break risk (second reader): No API change and no migration.
  PushTests has three cases and no refusal stub, so a test needs a fake sender with a database.
  The sender then writes to the database inside a request, and that write must not fail the request.
- Tests: No test covers a refused token today.
  Add a push test with a stub sender that a refused token's row is deleted, and an app test for the queued unregister.
- For people: A phone signed out offline stops getting the old account's notifications once it is back online.
- For developers: Dead tokens leave the table, so push logs show real failures only.
- For agents: An agent finds each token outcome named in one place.
- Second reader's reason: Delete Unregistered tokens on the server now.
  The app's queued unregister is a separate app change with a session cost.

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

### The audit's records

#### A group the owner blocked (`blocked-group`)

- Area: server-account.
  Stands: new.
  My decision: build as one value (Blocked group, then Blocked notice).
- Finder: size M, payoff 5, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 5, decision build.
- In one line: Blocked is a free string read in five places that each decide differently.
  Members silently lose the group and its unsent changes, cannot leave it, and its sole admin cannot delete their account.
- What a person meets today: A blocked group disappears with its unsent changes and no message.
- Values today: Church.status string @ backend:Sources/App/Models/Models.swift:53; ChurchMiddleware refusal @ backend:Sources/App/Auth/Auth.swift:163; myChurches filter @ backend:Sources/App/Handlers/Routes.swift:304; liveInvite filter @ backend:Sources/App/Handlers/Routes.swift:611; reminder skip @ backend:Sources/App/Reminders.swift:99; blockChurch @ backend:Sources/App/Handlers/AdminRoutes.swift:280-286; reconcileGroups @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:281-297
- States today: active; blocked: missing from the group list; blocked: 403 on every group route; blocked: invite reads as not found; blocked sole admin with members: cannot delete account
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] GET /churches leaves a blocked group out; reconcileGroups then drops its rows and outbox with no message.
    A person with one group meets it at the next launch, through restore.
    Where: backend:Sources/App/Handlers/Routes.swift:304; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:281-288, 314-320; ios/PraiseLineup/Account/AccountModel.swift:126-135, 229
  - [confirmed, a person meets it, loses work] Each queued change gets 403 church blocked; flush treats any 4xx as a refusal and drops it, one by one, until the outbox is empty.
    Where: backend:Sources/App/Auth/Auth.swift:163; ios/PraiseLineup/Sync/SyncEngine.swift:115-127; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-75
  - [confirmed, a person meets it] Leave and transfer sit behind ChurchMiddleware, so nobody can leave; deleteMe counts the blocked group, so its sole admin gets 409 hand over first with no way to hand over.
    Where: backend:Sources/App/Handlers/Routes.swift:36-42, 262-269; backend:Sources/App/Auth/Auth.swift:163
  - [confirmed, a person meets it] A blocked group's invite answers 404 not found or expired, and InviteGuessLimit counts it as a guess.
    Where: backend:Sources/App/Handlers/Routes.swift:608-614; backend:Sources/App/Auth/RateLimit.swift:84-86
  - [cannot-happen-today] The list and invites test status == active; the middleware and reminders test blocked.
    A third value would be hidden yet open. blockChurch writes only these two today.
    Where: backend:Sources/App/Handlers/Routes.swift:304, 611; backend:Sources/App/Auth/Auth.swift:163; backend:Sources/App/Reminders.swift:99; backend:Sources/App/Handlers/AdminRoutes.swift:283
  - [confirmed, a person meets it] Blocking one of the owner's own groups drops it from the owner's group list, so the block sheet no longer offers Unblock for it; the owner must paste an id the app no longer shows.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:309-325; backend:Sources/App/Handlers/Routes.swift:304
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] GET /churches leaves a blocked group out, so the app treats it as left elsewhere and drops its saved rows and its outbox of unsent changes, with no message saying why.
    Where: backend:Sources/App/Handlers/Routes.swift:304; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:284-288, 314-319
  - [inconsistent, shown] While the open group is blocked, a queued change gets 403 church blocked.
    Sync treats any 4xx as a refusal and drops that change.
    Where: backend:Sources/App/Auth/Auth.swift:163; ios/PraiseLineup/Sync/SyncEngine.swift:124-125; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-75
  - [missing-move, shown] Leave and transfer sit behind the block, so nobody can leave a blocked group.
    Its sole admin cannot hand over, and DELETE /me answers 409 hand over first with no way to do it.
    Where: backend:Sources/App/Handlers/Routes.swift:35-41, 263-269; backend:Sources/App/Auth/Auth.swift:163
  - [inconsistent, shown] A blocked group's invite answers 404 not found or expired, and InviteGuessLimit counts each try as a guess.
    People are told the wrong reason.
    Where: backend:Sources/App/Handlers/Routes.swift:608-614; backend:Sources/App/Auth/RateLimit.swift:84-86
- Shape after: type GroupStatus enum (active, blocked) on Church with allows(_ move: GroupRoute) -> Bool, read by the middleware, the group list and invites. | states active; blocked | events block; unblock; list; use; leave; transfer; invite | home backend:Sources/App/Models/GroupStatus.swift (new) | removes Five string comparisons, the silent drop of a blocked group's rows and outbox, and the account that cannot be deleted.
- First fix: Let leave and transfer through the block, and skip blocked groups in deleteMe's admin check.
  List blocked groups with a blocked field instead of leaving them out, so the app keeps their rows.
- Second reader's summary: Blocked is a free string read five ways.
  Members lose queued changes to 403 refusals, then the group's rows when the list drops it.
  Nobody can leave, and a blocked sole admin cannot delete their account.
  Corrections: routes start at line 36; a one-group member loses rows at next launch.
- Missed in it: The owner has no list of blocked groups, only a count (AdminRoutes.swift:301), and the owner's own blocked group leaves the owner's list.
  The refusal words church blocked are lower case and reach the person as the last refusal.
- Shape holds: Mostly.
  The first fix's skip of blocked groups in deleteMe would remove a sole admin and leave the group without an admin when unblocked; hand over to the next member instead, as the Apple notice does.
  Holding queued changes needs the app to tell blocked from other 403s.
- Break risk (finder): AdminTests line 115 and AccessTests line 212 pin 403 on every group route; leave and transfer become exceptions.
  An older app ignores a new blocked field, keeps the group, and meets 403 on sync as today.
  No migration: values stay active and blocked.
- Break risk (second reader): AccessTests line 212 loops every church route expecting 403, so leave and transfer need exceptions there.
  A blocked field changes churches.json: re-record it and run sync_contract.sh.
  Older apps ignore the field, keep the group and still lose queued changes to 403.
  No migration.
- Tests: AdminTests 'blocking a group' (115) and AccessTests 'a blocked church' (212).
  Nothing tests leaving, account deletion or the app's list while blocked.
  After: allows() table tests and a blocked-admin delete test.
- For people: Members of a blocked group keep their unsent changes and can learn why it stopped syncing.
  They can still leave, and its admin can still delete their account.
- For developers: Five string reads become one enum with one allows function.
  A unit test covers every route kind for active and blocked.
- For agents: Search GroupStatus for every blocked rule.
  Today an agent must find five string comparisons across four files.
- Owner question as the finder asked it: What should members of a blocked group see: the group kept with a blocked notice and their unsent changes held, or the group gone as today?
  May they leave it?
- Second reader's reason: Two losses of work and two dead ends rest on one free string.
  One status type with allows() fixes them together, after the owner answers the question.
- Depends on: refusal-kinds
- Overlaps: None filed.
  The app half needs a typed refusal to hold, not drop, queued changes.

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

### The audit's records

#### Editing a parked group's song (`parked-song-edit`)

- Area: library-import.
  Stands: part of filed PLS-418.
  My decision: small fix (Library fixes).
- Finder: size M, payoff 3, confidence high, decision fold-into.
  Second reader: verdict holds-with-corrections, size S, payoff 4, decision first-fix-only.
- In one line: A song of a group that is not open can be opened and edited for everyone, but Save goes through add() for the open group, so it becomes a new Mine song with that group's id.
- What a person meets today: A leader's edit to another group's song is saved as a copy of their own.
- Values today: song(_:) finds parked songs @ ios/PraiseLineup/Domain/ChurchStore.swift:155; isNew @ ios/PraiseLineup/Domain/ChurchStore.swift:180; own decided @ ios/PraiseLineup/Domain/ChurchStore.swift:189; parked rows listed @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:355-357; row tap opens no group @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:89; canEditTeam @ ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:6
- States today: Open group's song: saved to it; Own song: saved as Mine; Parked group's song: saved as a Mine copy
- Faults as the second reader left them:
  - [confirmed, a person meets it] A leader of the open group edits another group's song from Library.
    Save adds it as new, so it becomes a Mine song, and the other group never hears the edit.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:6, 42; ios/PraiseLineup/Domain/ChurchStore.swift:180-189
  - [confirmed, a person meets it] Edit rights come from the open group, so a leader there may edit a song of a group where they are only a member.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:6
  - [confirmed, a person meets it] The Mine copy keeps the group song's id, so the Library lists two rows with one id, and lookups find the Mine copy first.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:351-357; ios/PraiseLineup/Domain/ChurchStore.swift:155
  - [confirmed, a person meets it] New: with a group target left from an earlier Add song, Save opens that group and sends the parked group's song to it.
    This breaks the VISION.md rule that a group's songs stay in that group.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:182-185, :194; ios/PraiseLineup/Sync/SyncEngine.swift:385-401
  - [needs-a-run, a person meets it] New: personal settings changed on a parked group's song most likely queue in the open group's outbox.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:216-221
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] A leader of the open group opens another group's song from Library and edits it for everyone.
    Save adds it as new, so it becomes a Mine song; the other group never gets the edit.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:6, ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:42, ios/PraiseLineup/Domain/ChurchStore.swift:180-189
  - [inconsistent, shown] Edit rights come from the open group, so a leader there may edit, for everyone, a song of a group where they are only a member.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:6
  - [illegal-state, shown] The Mine copy keeps the group song's id, so the Library lists two rows with one id, and later lookups find the Mine copy first.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:351-357, ios/PraiseLineup/Domain/ChurchStore.swift:155
- Shape after: type SongOwner read where a song lives; a parked group's edit is kept in that group's rows and sent at full sync. | states mine; starter; openGroup; parkedGroup(id) | events open(song); save(edit); groupOpened(id) | home ios/PraiseLineup/Domain/ChurchStore+Groups.swift | removes add()'s guess that a song missing from the open group is new, and edit rights read from the open group for another group's song.
- First fix: Until PLS-418 lands, canEditTeam returns false for a song that is not in the open group's rows and is not the person's own, so team edits of a parked group's song are not offered.
- Second reader's summary: All three faults trace.
  A stale group target makes it worse: Save can put a parked group's song into a third group and send it there.
  PLS-400 listed it under PLS-418, but PLS-418 waits on PLS-399 in the backlog.
  The canEditTeam guard alone is small.
- Missed in it: The stale group target from Add song also steers this Save (ChurchStore.swift:182-185).
  Personal settings of a parked song go through ChurchStore.swift:216-221 to the open group's outbox.
  Edit as text takes the same path through saveEdited (ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:117).
- Shape holds: Folding into PLS-418 holds for the full fix.
  Until then the finder's first fix, canEditTeam refusing a song outside the open group and Mine, removes every fault a person meets.
  It needs one lookup of where the song lives.
- Break risk (finder): add() holds the free-song limit check, which is payment code on hold and must not change.
  PLS-399 and PLS-418 rewrite group rows, so the full shape belongs there.
  Mine copies already saved on phones may need a clean-up.
- Break risk (second reader): The Edit button disappears for another group's songs; I found no UI test or approved picture that shows it.
  No saved data or server contract changes.
- Tests: No test edits a parked group's song; RemoveSongTests check that parked songs cannot be removed.
  A unit test with two groups could edit a parked song and check where it lands.
- For people: A leader's edit to a group's song reaches that group or is not offered, and no Mine copy with a borrowed id appears.
- For developers: A song's owner is read once from where it lives instead of guessed in add() from the open group's rows.
- For agents: One owner value per song to read; a unit test with two groups can check where an edit lands.
- Second reader's reason: PLS-418 waits on PLS-399, kept in the backlog.
  A small canEditTeam guard stops songs leaving their group now.
- Depends on: PLS-399; PLS-418
- Overlaps: PLS-399 and PLS-418 change the group rows and parked groups this reads.

#### Combine key goes stale (`combine-key`)

- Area: library-import.
  Stands: new.
  My decision: small fix (Library fixes).
- Finder: size S, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: The Combine screen keeps the chosen key apart from the two picked songs.
  Changing the second song can leave a key neither song has, which no option shows, and Save moves the mix to it.
- What a person meets today: The key shown and the saved mix can disagree.
- Values today: firstID @ ios/PraiseLineup/Screens/Library/CombineScreen.swift:12; secondID @ ios/PraiseLineup/Screens/Library/CombineScreen.swift:13; picks @ ios/PraiseLineup/Screens/Library/CombineScreen.swift:14; key @ ios/PraiseLineup/Screens/Library/CombineScreen.swift:15; seeded @ ios/PraiseLineup/Screens/Library/CombineScreen.swift:16
- States today: Seeded with two songs; Key is the first song's; Key is the second song's; Key is neither song's: no name
- Faults as the second reader left them:
  - [confirmed, a person meets it] Pick the second song's key, then change the second song.
    The key stays on the old song's key, no option is lit, the hint is wrong, and Save uses that key.
    Where: ios/PraiseLineup/Screens/Library/CombineScreen.swift:74, :94, :199-201
  - [confirmed, a person meets it] The two pickers follow different rules: changing the first song resets the key, changing the second does not.
    Where: ios/PraiseLineup/Screens/Library/CombineScreen.swift:93-94
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] Pick the second song's key, then change the second song: the key stays on the old song's key, no option is lit, the hint says the first song moves there, and Save uses it.
    Where: ios/PraiseLineup/Screens/Library/CombineScreen.swift:94, ios/PraiseLineup/Screens/Library/CombineScreen.swift:199-201, ios/PraiseLineup/Screens/Library/CombineScreen.swift:74
  - [inconsistent, shown] The two pickers follow different rules: changing the first song resets the key, changing the second does not.
    Where: ios/PraiseLineup/Screens/Library/CombineScreen.swift:93-94
- Shape after: type CombineDraft struct with after(_ event:) that keeps key one of the two songs' keys and prunes picks. | states choosing; ready(first, second, key, picks) | events pickFirst(id); pickSecond(id); pickKey(key); addSection; removeSection | home ios/PraiseLineup/Domain/CombineDraft.swift | removes The two differing onChange rules at CombineScreen.swift:93-94 and a key neither song has.
- First fix: In the second song's onChange, set key to the first song's key when it is no longer one of the two songs' keys.
- Second reader's summary: The fault traces: changing the second song keeps the old key, and Save uses it.
  It is a form-draft rule more than a machine.
  Storing which song's key is chosen, first or second, instead of a key string fixes it in one file.
- Missed in it: Nothing else in the screen.
  The stale key lands in saved data, because Save writes it into the combined song (CombineScreen.swift:74).
- Shape holds: No machine is needed.
  Keeping a choice of first or second and reading the key from the chosen song at Save removes both faults.
  The finder's first fix also works, but keeps two onChange rules side by side.
- Break risk (finder): AccessibilityAuditTests audits the combine route and the chart-combine baselines picture the result; seeded defaults must stay.
  Save calls add(), which holds the free-song check; the fix does not touch it.
- Break risk (second reader): The chart-combine pictures in ios/ShotBaselines show the key options and must stay the same.
  AccessibilityAuditTests audits the combine route.
  No saved data or server contract changes.
- Tests: ChurchStoreTests :63 pins combined() moving sections into one key.
  Nothing pins the key after a song change.
  A unit test of a CombineDraft could change the second song and check the key.
- For people: The key shown, the hint and the saved mix always agree, and the mix is in one of the two songs' keys.
- For developers: One rule for the key instead of two handlers that differ; a unit test can change songs and check the key.
- For agents: The key rule sits in one place instead of two lines that disagree.
- Second reader's reason: One fault a person meets, fixed in one file.
  A full machine would be heavier than the form it holds.

#### Starter switch stale send (`starter-switch-stale-send`)

- Area: library-import.
  Stands: new.
  My decision: small fix (Library fixes).
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: The Starter songs switch keeps an unsent mark beside its value.
  Any successful answer clears the mark, even one for an earlier value, so a quick second flip can be lost and later replaced by the server's.
- What a person meets today: An older change of the Starter songs switch can replace the last one.
- Values today: showStarterSongs @ ios/PraiseLineup/Domain/ChurchStore.swift:157; setShowStarterSongs @ ios/PraiseLineup/Domain/ChurchStore.swift:160-162; adoptStarterSongs @ ios/PraiseLineup/Domain/ChurchStore.swift:165-168; keepDeviceStarterSongs @ ios/PraiseLineup/Domain/ChurchStore.swift:171; starterSongsUnsent @ ios/PraiseLineup/Domain/ChurchStore.swift:174; sendStarterSongs @ ios/PraiseLineup/Account/AccountModel.swift:146-149
- States today: Unset; On or off, sent; On or off, unsent; An older value in flight: no name
- Faults as the second reader left them:
  - [confirmed, a person meets it] Flip off, then on.
    The answer for off clears the unsent mark though on is not sent yet.
    If on then fails, the server keeps off and the next sign-in adopts it.
    Where: ios/PraiseLineup/Account/AccountModel.swift:146-149; ios/PraiseLineup/Domain/ChurchStore.swift:165-168, :173-174
  - [needs-a-run, a person meets it] Two sends can be in flight at once and nothing orders them, so the server can end on the earlier value.
    Where: ios/PraiseLineup/Account/AccountModel.swift:152-154
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, likely] Flip off, then on: the answer for off clears the unsent mark though on is not sent yet.
    If on then fails, the server keeps off, and the next restore sets the device back to off.
    Where: ios/PraiseLineup/Account/AccountModel.swift:148, ios/PraiseLineup/Domain/ChurchStore.swift:166
  - [stale-answer, likely] Two sends can be in flight at once and nothing orders them, so the server can end on the earlier value.
    Where: ios/PraiseLineup/Account/AccountModel.swift:152-154
- Shape after: type StarterSwitch value: unset, synced(on) or unsent(on), with after(_ event:) for flip, sent(on), serverSaid(on). | states unset; synced(on); unsent(on) | events flip(on); sent(on); sendFailed; serverSaid(on) | home ios/PraiseLineup/Domain/ChurchStore.swift | removes A cleared unsent mark for a value that was never sent.
- First fix: In sendStarterSongs, clear the unsent mark only when the switch still holds the value that was sent; otherwise send again.
- Second reader's summary: Both faults are in the code, but each needs a failed or slow send.
  The finder's first fix, clearing the mark only for the value sent, fixes the first fault, not the ordering one.
  This code lives in the account area, beside PLS-399's work.
- Missed in it: followStarterSongs (AccountModel.swift:142-144) is a third path that sends on sign-in. setShowStarterSongs (ChurchStore.swift:160-162) sets the mark that all three read.
- Shape holds: Clearing the mark only when the answered value equals the current one fixes the first fault.
  The second needs one send at a time, such as one task that sends the latest value until it holds.
  Neither needs a full machine.
- Break risk (finder): StarterSongsTests :143 and :173 pin the send and the kept change; StarterSongsUITests :11 the screen.
  Older app versions send the same request, and the server contract does not change.
- Break risk (second reader): StarterSongsTests at ios/PraiseLineupTests/Domain/StarterSongsTests.swift:143 and :173 pin the sent and adopt moves and would change.
  Older app versions send the same request, so the server contract stays.
- Tests: StarterSongsTests :143 and :173 pin a switch sent to the server and an unsent change kept.
  A unit test could answer an older send after a newer flip.
- For people: A person's last flip of Starter songs is the one that sticks on every device.
- For developers: The sent mark follows the value it was for; a unit test can deliver an older answer after a newer flip.
- For agents: One guard in one function, pinned by StarterSongsTests without a simulator.
- Second reader's reason: Rare, and it needs a failed send.
  A guarded clear and one send at a time are small and belong to the account area.

#### Song archive mark lost on edit (added by the second reader of library-import)

- My decision: small fix (Library fixes).
  Second reader: size S, payoff 3, decision first-fix-only.
- In one line: archived marks a removed song kept for a setlist or waiting for the server.
  Edit as text builds a new Song without it, so the song returns to the Library and is sent unarchived.
- What a person meets today: Edit as text brings a removed song back into the Library.
- Where: ios/PraiseLineup/Domain/SongEditorDraft.swift:254-256; ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:67-70; ios/PraiseLineup/Sync/ChurchState+Sync.swift:84, :100; ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:143
- Faults:
  - A removed song still in a setlist, opened from This Sunday or Practice and saved through Edit as text, returns to the Library (SongEditorDraft.swift:254-256, ChurchState+Sync.swift:84).
  - The send carries archived unset (ChurchState+Sync.swift:100); what the server does then needs a run.
  - Edit chart keeps the whole Song (ios/PraiseLineup/Screens/Song/ChartEditSession.swift:14), so the two editors disagree.

## Change 13: Song editor (the app, row Library)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Song editor session (`song-editor-session`); iPad detail column drops unsaved work.

What to build:

- One session value for the song editor: the mode is fixed at open, the draft is compared with its opening draft, and leaving asks first (my pick over keeping an unsaved draft: Edit chart's leaving question is the house pattern, and a kept draft is a second saved thing to show and expire).
- The shell reads the session before it changes the path, so Back, an iPad Library tap and an arriving import review all ask the same question.
- Take the iPad detail column place with it: a Library tap on iPad must not end an Edit chart session, a Combine draft or an open review unasked.
- Three paths lose typed work today.

### The audit's records

#### Song editor session (`song-editor-session`)

- Area: library-import.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Song editor).
- Finder: size M, payoff 5, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 5, decision build.
- In one line: The editor's mode comes from three inputs and a live store lookup, and it has no edited state.
  Back, an iPad Library tap or an arriving review drop typed work silently, and Save after a removal makes a new song.
- What a person meets today: Back, an iPad Library tap or an arriving review drops typed work unasked.
- Values today: songID @ ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:8; starting @ ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:10; pasting @ ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:12; onSaved @ ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:14; draft @ ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:19; seeded @ ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:20; typedTag @ ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:25; existing (live lookup) @ ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:31
- States today: New, empty; New, from a picture or paste; Editing a song that exists; Edited, unsaved: no name; Song removed while open: shows New song; Saved as new, editor still open
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] No edited state.
    Back, a tap on another Library song on iPad, or an arriving import review closes the editor and drops typed work with no question.
    Where: ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:19, :87-95; ios/PraiseLineup/App/Shell.swift:145, :154
  - [needs-a-run, a person meets it] Save decides new or edit from a live lookup, so a song removed while open saves as a new song.
    Whether the editor stays open then rests on SongScreen swapping its content for Song not found.
    Where: ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:31, :91, :94; ios/PraiseLineup/Screens/Song/SongScreen.swift:98-103, :350
  - [needs-a-run, a person meets it] With the song gone, the eyebrow changes from Editing to New song and the history disappears mid-edit.
    The same run settles it.
    Where: ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:100, :404-406
  - [confirmed, a person meets it, loses work] Restore replaces the whole draft, typed changes included, with no question and no undo.
    Where: ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:417
  - [confirmed, a person meets it, loses work] New: the picture check's editor has a Cancel that drops typed changes with no question.
    Where: ios/PraiseLineup/Screens/Library/ImportReviewScreen.swift:80-86
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] There is no edited state.
    Back, a tap on another Library song on iPad, or an arriving import review closes the editor and drops typed work without a question.
    Where: ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:19, ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:87-95, ios/PraiseLineup/App/Shell.swift:145
  - [stale-answer, shown] Save decides new or edit from a live lookup.
    If the song is removed while open, by sync or the iPad context menu, Save makes a new song; from the song page onSaved does nothing, so a second Save adds a -2 copy.
    Where: ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:31, :91, :94; ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:122-128; ios/PraiseLineup/Screens/Song/SongScreen.swift:350
  - [inconsistent, shown] With the song gone, the eyebrow changes from Editing to New song and the revision history disappears mid-edit, with no word of why.
    Where: ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:100, ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:404-406
  - [missing-move, shown] Restore replaces the whole draft, typed changes included, with no question and no undo.
    Where: ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:417
- Shape after: type SongEditorSession struct with handle(_ event:) -> [Effect], fixed at open: mode new or edit(id), target, draft and the draft it opened with. | states pristine; edited; askingToDiscard; songGone; saved | events edit(draft); restore(revision); save; leave; discard; keepEditing; songRemoved | home ios/PraiseLineup/Domain/SongEditorSession.swift | removes The live lookup that decides new or edit, the silent drop of typed work, the eyebrow change, and the -2 copy after a removal.
- First fix: Fix the mode at open and compare the draft with the draft it opened with (SongEditorDraft is Equatable).
  Ask before Back drops changes, and ask before saving a song that is gone as a new one.
- Second reader's summary: The editor still has no edited state, so Back, an iPad Library tap and an arriving review drop typed work, and Restore asks nothing.
  The removed-song faults need a run: the editor is pushed from the song page, whose content becomes Song not found when the song goes.
- Missed in it: The finder left out the picture check's editor and its Cancel (ImportReviewScreen.swift:80-86).
  It also left out the house precedent: Edit chart already asks before leaving and hides Back (ios/PraiseLineup/Screens/Song/SongScreen.swift:230, SongScreen+Edit.swift:27-36).
  Save also reads the hidden add target through saveEdited.
- Shape holds: A session fixed when the editor opens removes the faults.
  It must keep currentSongID (SongEditorScreen.swift:31), because a first save can rename the song's id while the editor is open.
  Drop a song-gone state unless a run shows the editor stays open.
  The leaving question's copy starts in Claude Design.
- Break risk (finder): EditorUITests and the EditorScreenshots baselines pin the editor and its Save.
  Edit as text from ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:143 and the picture check's Cancel at ios/PraiseLineup/Screens/Library/ImportReviewScreen.swift:86 enter and leave it; both must keep working.
  No saved data changes.
- Break risk (second reader): Hiding Back loses swipe-back and changes the editor-song-editor pictures in ios/ShotBaselines.
  EditorUITests taps Back after Save.
  AccessibilityAuditTests audits the song-editor route.
  No saved data or server contract changes.
- Tests: SongEditorTests pin the draft: paste, keys and completeness.
  EditorUITests pin Save and paste.
  Nothing pins leaving or a removed song.
  Unit tests could drive open, edit, leave, removal and save.
- For people: Typed changes are never dropped without a question, and saving a song someone removed asks first instead of adding a copy.
- For developers: New or edit is decided once at open instead of on every read; leave and save rules sit in one function a unit test can drive.
- For agents: One SongEditorSession type and one handle function replace a live lookup and three inputs; agents test leave and save without a simulator.
- Direction: {"name": "Ask before leaving", "tradeoff": "One question for Back and for a shell that wants to replace the editor; the shell must read the session before it changes the path."}
- Direction: {"name": "Keep the unsaved draft", "tradeoff": "No question, and the draft returns next time; but it is a second saved thing to keep, show and expire."}
- Second reader's reason: Three paths drop typed work with no question.
  Edit chart's leaving question is the house pattern to copy.
- Overlaps: import-run: both change when ios/PraiseLineup/App/Shell.swift may replace a Library route. add-target-hidden: the editor's Save goes through add().

#### iPad detail column drops unsaved work (added by the second reader of library-import)

- My decision: fold (Song editor).
  Second reader: size M, payoff 4, decision fold-into.
- In one line: The iPad detail column is one route value that any Library tap replaces.
  Nothing asks whether the screen there holds unsaved work, so an Edit chart session, a Combine draft or an open review is gone.
- What a person meets today: A Library tap on iPad ends an Edit chart session or a Combine draft unsaved.
- Where: ios/PraiseLineup/App/Shell.swift:145, :150-155; ios/PraiseLineup/Screens/Song/SongScreen.swift:50, :357; ios/PraiseLineup/Screens/Library/CombineScreen.swift:12-16
- Faults:
  - Edit chart: a Library tap replaces SongScreen, and onDisappear does not save the session (SongScreen.swift:50, :357; Shell.swift:145, :151).
  - Combine: the picked songs, key and section picks are gone on a tap (CombineScreen.swift:12-16; Shell.swift:152).
  - An open import review is replaced (Shell.swift:153).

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

### The audit's records

#### Import reading run (`import-run`)

- Area: library-import.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Import run).
- Finder: size M, payoff 5, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 5, decision build.
- In one line: Reading picked files, photos or a scan is a detached task nothing holds plus one optional progress value.
  It cannot be cancelled, two runs can overlap, and the review opens wherever the person is, even over an unsaved song.
- What a person meets today: An import cannot be stopped, and its review can drop a song being typed.
- Values today: reading @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:21; existing snapshot @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:156; Task.detached @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:157; FolderReading @ ios/PraiseLineup/Import/SongImport.swift:391; onOpen appends (iPhone) @ ios/PraiseLineup/App/Shell.swift:20; review Save empties path @ ios/PraiseLineup/App/Shell.swift:25; section == .library @ ios/PraiseLineup/App/Shell.swift:141; onOpen replaces (iPad) @ ios/PraiseLineup/App/Shell.swift:145
- States today: Idle: reading is nil; Reading, overlay shown; Reading, overlay gone: iPad left Library; Two runs, one shared overlay; Run ended, scan overlay back; Review open in Library path; Review over an unsaved editor
- Faults as the second reader left them:
  - [confirmed, a person meets it] No way to stop a read: the overlay has no Cancel, and neither the detached task nor the parallel file readers check for one.
    A slow batch runs to its end.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:136-150, ios/PraiseLineup/Import/SongImport.swift:127-131
  - [confirmed, a person meets it, loses work] On iPhone the plus stays reachable during a read.
    The review is pushed over a new song's editor, and the review's Save empties the Library path, dropping the typed song.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121, :129; ios/PraiseLineup/App/Shell.swift:20, :25
  - [confirmed, a person meets it, loses work] On iPad the arriving review replaces the detail column, so a song being typed there is gone with no question.
    Where: ios/PraiseLineup/App/Shell.swift:145, :150-155
  - [confirmed, a person meets it] A second import can start while one reads.
    Both write one overlay; the first to end clears it while the other still reads.
    On iPad the second review replaces the first.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121, :166-169; ios/PraiseLineup/App/Shell.swift:145
  - [confirmed] The run is written three times, and only the file import guards its progress update.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:161, :202, :205-206
  - [needs-a-run, a person meets it] The scan's unguarded progress update could land after the end and leave the overlay up.
    Main-actor jobs most likely run in the order queued, so a run must settle it.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:202, :205-206
  - [confirmed, a person meets it] On iPad, leaving the Library section removes the screen and its overlay while the read goes on.
    Its end still opens the review in Library, with no sign of the run between.
    Where: ios/PraiseLineup/App/Shell.swift:141; ios/PraiseLineup/Screens/Library/LibraryScreen.swift:166-169
  - [confirmed, a person meets it] In-library marks use the songs held when the read began.
    A song that arrives by sync during a long read is offered as new and saved a second time.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:156; ios/PraiseLineup/Import/SongImport.swift:383
  - [confirmed, a person meets it] New: on iPad a tap on any Library song while a review is open replaces the review with no question.
    Its picks and the picture check's place are gone.
    Where: ios/PraiseLineup/App/Shell.swift:145, :153
  - [confirmed, a person meets it, loses work] New: on iPhone a review that lands over an open Edit chart session is pushed on top; its Save empties the path and ends that session unsaved.
    Where: ios/PraiseLineup/App/Shell.swift:20, :25; ios/PraiseLineup/Screens/Song/SongScreen.swift:50, :357
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] No way to stop a long read: the overlay has no Cancel, and neither the detached task nor the parallel file readers check for one, so a slow batch of pictures runs to the end.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:136-150, ios/PraiseLineup/Import/SongImport.swift:127-131
  - [illegal-state, likely] On iPhone a person can start a new song while a read runs.
    The review is pushed over that editor, and the review's Save empties the Library path, dropping the unsaved song without a question.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121, ios/PraiseLineup/App/Shell.swift:20, ios/PraiseLineup/App/Shell.swift:25
  - [illegal-state, shown] On iPad the arriving review replaces the detail column, so a song being typed there is gone without a question.
    Where: ios/PraiseLineup/App/Shell.swift:145, ios/PraiseLineup/App/Shell.swift:150-155
  - [illegal-state, likely] A second import can start while one reads.
    Both write one overlay; the first to end hides it while the other still reads.
    On iPad the second review replaces the first, unsaved.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:167-168, ios/PraiseLineup/App/Shell.swift:145
  - [duplicated-rule, likely] The run is written three times.
    Only the file import drops a late progress update; the scan's unguarded update can land after the run ends and leave the overlay up with no run behind it.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:161, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:202, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:206
  - [stale-answer, likely] On iPad, leaving the Library section ends the screen and its overlay while the read goes on; its end still opens the review in Library, with no sign of the run in between.
    Where: ios/PraiseLineup/App/Shell.swift:141, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:166-169
  - [stale-answer, shown] Already-in-library marks come from the songs held when the read started.
    A song that arrives by sync during a long read is offered as new and saved a second time.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:156, ios/PraiseLineup/Import/SongImport.swift:383
- Shape after: type ImportRun enum with after(_ event:) -> (ImportRun, [Effect]), held above the Library by the shell so it outlives the screen. | states idle; reading(source, done, total); reviewReady(review); reviewing(review) | events start(source, target); progress(done, total); finished(review); cancel; openReview; reviewClosed | home ios/PraiseLineup/Import/ImportRun.swift | removes Three run copies in LibraryScreen, the unguarded progress writes, a second run while one reads, and a review that lands over an open editor.
- First fix: Give the overlay a Cancel that stops the readers, disable Add song while a read runs, and when it ends with an editor open, keep the review behind a Review button instead of opening it.
- Second reader's summary: The run is still a detached task and one optional progress value, written three times.
  Six faults trace in the code; the scan's late update needs a run.
  I add two: an iPad Library tap replaces an open review, and an iPhone review Save ends an Edit chart session.
- Missed in it: The review's Save goes through store.add, which reads the hidden add target and may open another group (ios/PraiseLineup/Domain/ChurchStore.swift:182-186).
  The launch routes at ios/PraiseLineup/App/RootView.swift:242 and ios/PraiseLineup/App/PraiseLineupApp.swift:33 are further writers. ios/PraiseLineupUITests/ScanChordSheetUITests.swift:35 waits for a label the overlay never shows.
- Shape holds: One ImportRun held above the Library screen removes the faults.
  Costs left out: cancel can stop only between files and between pages, because PictureSheet.readLines blocks (ios/PraiseLineup/Import/PictureSheet.swift:137); the run must live in RootView or the store to outlive the iPad section switch; Cancel and the review prompt start in Claude Design.
- Break risk (finder): ScanChordSheetUITests and the import UI paths read the overlay and the review's arrival; the iPhone and iPad shells route differently and both must keep today's routes.
  Nothing is saved on phones, so no migration.
  The Add song sheet's payment checks must stay as they are.
- Break risk (second reader): Keep the import launch routes that EditorUITests and screenshot runs use (RootView.swift:242, PraiseLineupApp.swift:33).
  ScanChordSheetUITests and EditorUITests drive the read.
  A Cancel button changes any approved picture that shows the overlay.
  No saved data or server contract changes.
- Tests: SongImportTests pin reading and review building; ScanChordSheetUITests :19 walks one scan.
  Nothing pins cancel, overlap or where the review opens.
  Unit tests could drive ImportRun through start, late progress, cancel and finish.
- For people: A long import can be stopped, a second import cannot start on top, and an arriving review never drops a song being typed.
- For developers: Three copies of the run and two route rules in the shells become one value; unit tests drive start, late progress, cancel and finish without a simulator.
- For agents: One type, ImportRun, and one function, after, in place of three functions and two shells; a search for ImportRun finds every move.
- Direction: {"name": "Run held by the shell", "tradeoff": "Survives iPad section changes and can wait for an open editor; needs one small observable value in the environment."}
- Direction: {"name": "Run held by LibraryScreen", "tradeoff": "Fewer moving parts, but on iPad leaving Library still ends the overlay while the read goes on."}
- Second reader's reason: Three paths lose typed work and no cancel exists.
  Build it after the song editor session, which owns the leaving question the review must ask.
- Overlaps: song-editor-session and add-target-hidden: all three change when ios/PraiseLineup/App/Shell.swift may replace a Library route and where a new song goes.

#### Hidden add-song target (`add-target-hidden`)

- Area: library-import.
  Stands: new.
  My decision: fold (Import run).
- Finder: size S, payoff 3, confidence high, decision fold-into.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision fold-into.
- In one line: Where a new song goes is a shared store value read inside add(), not passed to it.
  Any Save reads what the last screen left there, so a long import or open editor can save to the wrong place.
- What a person meets today: A song lands where the last plus tap pointed, not where it was started.
- Values today: addTarget @ ios/PraiseLineup/Domain/ChurchStore.swift:109; pendingAddSong @ ios/PraiseLineup/Domain/ChurchStore.swift:111; pendingAddGroup @ ios/PraiseLineup/Domain/ChurchStore.swift:113; add reads it @ ios/PraiseLineup/Domain/ChurchStore.swift:182-187; Getting started sets it @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:115; plus resets it to Mine @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121; sheet picks it @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:249-253; copyToGroup borrows it @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:368-370
- States today: Mine; A group, picked in Add song; A group, set by Getting started; Borrowed by copyToGroup; Stale: left by an earlier Add song
- Faults as the second reader left them:
  - [confirmed, a person meets it] Pick a group in Add song and start a long import, then tap the plus again.
    The plus resets the target to Mine, so the review's Save puts every song in Mine.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121; ios/PraiseLineup/Screens/Library/ImportReviewScreen.swift:63; ios/PraiseLineup/Domain/ChurchStore.swift:182-186
  - [confirmed, a person meets it] On iPad the plus stays reachable beside a new song in the editor.
    Opening Add song resets the target, so the song saves to Mine.
    Where: ios/PraiseLineup/App/Shell.swift:145; ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121; ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:93
  - [confirmed] Several writers and one hidden reader: no call site says where its song goes, so no unit test of a caller can see which target a Save used.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:109, :182-186
  - [confirmed, a person meets it] New: with several groups, add() calls open(group:) for a group target, so a Save from the editor or review switches the whole app to that group with no word.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:185; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:155-158
  - [confirmed, a person meets it] New: in-library marks compare against the open group's songs, but Save adds to the target group, so the target's own songs are offered as new.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:156; ios/PraiseLineup/Import/SongImport.swift:383; ios/PraiseLineup/Domain/ChurchStore.swift:185
  - [confirmed, a person meets it] New: a Getting started step sets a group target through pendingAddSong while a read runs, and the review's Save follows that target.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:112-117
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, shown] A leader picks a group in Add song and starts a long import, then taps the plus again.
    The plus resets the target to Mine, and the import's Save puts every song in Mine.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121, ios/PraiseLineup/Screens/Library/ImportReviewScreen.swift:63, ios/PraiseLineup/Domain/ChurchStore.swift:183-184
  - [stale-answer, shown] On iPad the Library's plus stays reachable beside a new song open in the editor; opening and closing Add song there resets the target, so the song saves to Mine, not the picked group.
    Where: ios/PraiseLineup/App/Shell.swift:145, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121, ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:93
  - [untestable, na] Four writers and one hidden reader: no call site says where its song goes, so no unit test of a caller can see which target a Save used.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:109, ios/PraiseLineup/Domain/ChurchStore.swift:183
- Shape after: type The import run and the editor session take the AddTarget when they start and hand it to the store at Save. | states mine; group(id) | events pick(target); start(target); save(song, target) | home ios/PraiseLineup/Domain/ChurchStore.swift | removes A target read at Save time from whatever the last plus tap or Getting started step left.
- First fix: In import-run and the editor session, take addTarget when the run or editor starts and set it back just before their Save; add() and its free-song check stay unchanged.
- Second reader's summary: The target is a hidden store value with five writers and one reader in add().
  The finder's faults trace.
  It missed that add() also opens the target group, which switches the whole app to it, and that in-library marks compare against the open group, not the target.
- Missed in it: add() opens the target group as a side effect (ChurchStore.swift:185), and isNew is taken at :180, before that switch. pendingAddGroup (LibraryScreen.swift:115) is a fifth writer. copyToGroup borrows the target and restores it (ios/PraiseLineup/Domain/ChurchStore+Groups.swift:368-370).
- Shape holds: Passing the target to add() and fixing it when the run or editor session starts removes the faults.
  Cost left out: the free-song check at ChurchStore.swift:188 reads the same branch, so the change must leave that payment check exactly as it is.
- Break risk (finder): add() holds the free-song limit check at ios/PraiseLineup/Domain/ChurchStore.swift:188, and the Add song sheet's canAdd reads addTarget; both are payment code on hold and must not change.
  Passing the target as add's argument waits for that hold.
- Break risk (second reader): copyToGroup and every add() caller change. ios/PraiseLineupTests/Account/GroupsTests.swift sets addTarget and needs updates.
  The free-song check sits on the same lines and is on hold.
  No saved data or server contract changes.
- Tests: No test sets a target and saves later.
  A unit test could start a run with a group target, change addTarget, finish and check where the songs went.
- For people: Songs land in the group picked when the import or song was started, not where the last plus tap pointed.
- For developers: The target travels with the run or editor that needs it; a unit test can check where a run's songs go.
- For agents: Where a song goes is read from the run or session, not from whoever last wrote a shared field.
- Second reader's reason: The target belongs inside the import run and the editor session, fixed when each starts.
  Alone it is a signature change with no home.
- Overlaps: Payment work on hold (PLS-301, PLS-291, PLS-319) owns add()'s limit check and the sheet's canAdd.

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

### The audit's records

#### Where a member's new song goes (added by the second reader of sync-store)

- My decision: small fix (Member's song).
  Second reader: size S, payoff 5, decision first-fix-only.
- In one line: In one group, a member's Add song saves a group song that sendSong skips and flush finishes as sent.
  It lives only on this phone and leaves at Sign out, keep my songs, or after a group switch.
- What a person meets today: A member's new song is never sent and leaves at sign-out.
- Where: ios/PraiseLineup/Domain/ChurchStore.swift:180-194; ios/PraiseLineup/Screens/Library/LibraryScreen.swift:121, 127; ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:93; ios/PraiseLineup/Sync/SyncEngine.swift:386, 123; ios/PraiseLineup/Domain/ChurchStore+Team.swift:55; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:260-268
- Faults:
  - A member's typed or imported song is queued, skipped for not being a leader, and dropped as sent; the team never sees it (SyncEngine.swift:386, 123).
  - Sign out, keep my songs removes it, since it is not marked as theirs, while the dialog says own songs stay (ChurchStore+Team.swift:55; AccountExit.swift:21).
  - After a group switch and a full sync, the parked list rebuild drops it, since no queued change holds it (ChurchStore+Groups.swift:260-268).
  - Who may add to a group is written four ways that disagree: add(), Library's canAdd, groupsToAddTo and sendSong's leader guard (ChurchStore.swift:181-189; LibraryScreen.swift:127; ChurchStore+Groups.swift:362; SyncEngine.swift:386).

## Change 16: Drawing undo (the app, row Song)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: How long drawing Undo lasts (`drawing-undo-lifetime`).

What to build:

- Keep the Undo steps for each key, capo and view until the song page closes (my pick over changing the Clear message), so Clear's promise of Undo becomes true.
- The rule that voids Undo after a change from outside stays.
- Today Clear, then a key, capo or Lyrics change, loses the drawing for good.

### The audit's records

#### How long drawing Undo lasts (`drawing-undo-lifetime`)

- Area: song-chart.
  Stands: new.
  My decision: build as one value (Drawing undo).
- Finder: size S, payoff 5, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size S, payoff 5, decision build.
- In one line: The drawing's steps are one store value that ends on any key, capo or view change.
  Clear promises Undo until you leave the song, but tapping Lyrics twice while drawing ends it and the cleared drawing is gone.
- What a person meets today: Clear, then a key, capo or Lyrics change: the drawing is gone for good.
- Values today: inkSteps @ ios/PraiseLineup/Domain/ChurchStore.swift:117; InkSteps.place @ ios/PraiseLineup/Domain/InkSteps.swift:31; place change ends steps @ ios/PraiseLineup/Screens/Song/SongScreen.swift:356; page close ends steps @ ios/PraiseLineup/Screens/Song/SongScreen.swift:357; view's Place @ ios/PraiseLineup/Screens/Song/SongScreen+InkSteps.swift:26; store's Place @ ios/PraiseLineup/Domain/InkSteps.swift:79-81
- States today: no steps; steps for this place; steps void: changed elsewhere; steps ended by a view change (unnamed)
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] Clear, then a view, key or capo round trip while drawing: onChange of inkPlace ends the steps, Undo is off, and the cleared drawing is gone.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:356, SongScreen+Dock.swift:24-28; ios/PraiseLineup/Screens/Song/SongScreen+InkSteps.swift:19, 26; ios/PraiseLineup/Domain/InkSteps.swift:131
  - [confirmed] The step place is built twice from the same four values.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+InkSteps.swift:26; ios/PraiseLineup/Domain/InkSteps.swift:79-81
  - [confirmed, a person meets it] The dock's Key, Capo and Lyrics stay live while drawing, though the toolbar holds its other buttons until Done.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:192-218, :278
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] A person clears a drawing, then taps Lyrics and taps it again while still drawing.
    The view change ends the steps, Undo is off, and the cleared drawing cannot come back, though the Clear message said Undo works until they leave the song.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+InkSteps.swift:19; ios/PraiseLineup/Screens/Song/SongScreen.swift:356, SongScreen+Dock.swift:24-28
  - [duplicated-rule, na] The place the steps belong to is built twice, once in the view and once in the store, from the same four values.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+InkSteps.swift:26; ios/PraiseLineup/Domain/InkSteps.swift:79-81
- Shape after: type InkSteps per Place in a store dictionary; ChurchStore.endInkSteps() runs only when the song page closes. | states none; stepping; void | events draw; clear; undo; redo; changedElsewhere; leftSong | home ios/PraiseLineup/Domain/InkSteps.swift | removes The view's onChange that ends steps on a key, capo or view change, and the second Place builder in SongScreen+InkSteps.swift.
- First fix: Keep InkSteps per Place in a dictionary on the store, ended only when the song page closes, so a key, capo or Lyrics round trip keeps Undo, as the Clear message promises.
- Second reader's summary: Confirmed: any change of song id, key, capo or view ends the steps, and a cleared drawing cannot come back though the Clear message promises Undo until leaving the song.
  More triggers exist than Lyrics alone.
- Missed in it: Other place changes: the key and Drawn in badges (SongScreen+Chart.swift:21, :33), Play in original (SongScreen.swift:198), the part setting changing lyricsOnly (SongScreen.swift:126), drum panel Next (SongScreen+Dock.swift:66), and the first save's id rename (SongScreen.swift:95).
- Shape holds: Yes.
  A dictionary per place, ended on page close, keeps Undo across round trips; the void check per place stays.
  Cost left out: the dictionary must move with a song id rename, and InkUndoManager reads the current place (InkCanvas.swift:62).
- Break risk (finder): InkStepsTests.testStepsEndWhenTheViewChangesOrTheSongPageCloses pins today's ending and must change.
  InkUITests.testUndoRedoAndClearTakeBackADrawing covers Clear and Undo.
  Steps live in memory only, so no migration.
  A drawing changed elsewhere still voids its steps.
- Break risk (second reader): InkStepsTests.testStepsEndWhenTheViewChangesOrTheSongPageCloses must change.
  PLS-422's plan treats undo as an event that can share a layer again (InkSteps.swift:147-151); per-place steps make that reachable from more places.
  Memory only, no migration.
- Tests: InkStepsTests (seven cases) and InkUITests.testUndoRedoAndClearTakeBackADrawing.
  New: a unit test that clears, changes view, comes back and undoes.
- For people: A person who clears a drawing and then looks at Lyrics or another key can still bring the drawing back until they leave the song.
- For developers: The step lifetime is decided in three places today (SongScreen.swift:356, :357; InkSteps.swift:90-94).
  After, InkStepsTests check a round trip without a simulator.
- For agents: InkSteps and its Place hold the whole lifetime; no view onChange to find.
  Search inkSteps.
- Direction: {"name": "Keep steps per place", "tradeoff": "Undo survives a key, capo or view round trip until the page closes; a little more memory; the void rule for outside changes stays."}
- Direction: {"name": "Change the Clear message", "tradeoff": "One line of text saying a key, capo or view change also ends Undo; a person can still lose a cleared drawing."}
- Second reader's reason: The only finding that loses a person's own work with no way back, against a promise the app shows.
  Small and unit-testable.

## Change 17: Newer chart (the app, row Song)

- Kind: one value built as a machine.
- Waits for: Conflict choice.
- Places it takes: Edit chart over a newer chart (`edit-over-newer-chart`).

What to build:

- ChartEditSession keeps the server version it opened with.
  On Save for everyone, when the server holds a newer chart, hand both copies to the conflict choice, so a teammate's newer chart is never replaced without asking.
- Check the rename case with a SyncSaveTests case first, as the second reader asked.
- It waits for Conflict choice, which owns that question.

### The audit's records

#### Edit chart over a newer chart (`edit-over-newer-chart`)

- Area: song-chart.
  Stands: new.
  My decision: build as one value (Newer chart).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 4, decision build.
- In one line: Edit chart keeps the song as it was at open, but not the server version it was built on.
  A save after a pull goes out on the newer version, so a teammate's newer chart is replaced without asking.
- What a person meets today: Save for everyone replaces a teammate's newer chart without asking.
- Values today: ChartEditSession.saved @ ios/PraiseLineup/Screens/Song/ChartEditSession.swift:55; edit @ ios/PraiseLineup/Screens/Song/SongScreen.swift:50; songVersions[id] @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:122; pending check on pull @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:363; baseVersion @ ios/PraiseLineup/Sync/SyncEngine.swift:388
- States today: editing, server unchanged; editing, newer chart pulled (unnamed); saved, queued on the newest version; conflict, only if queued before the pull
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] A pull upserts the teammate's chart and its version while nothing is pending; Save for everyone then sends the old copy on the new base and the server accepts it.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:118-123, 363; ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:42; ios/PraiseLineup/Sync/SyncEngine.swift:388-390
  - [confirmed, a person meets it] While editing, the chart draws the session's copy, so a pulled chart does not show and nothing says it changed.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:118, SongScreen+Chart.swift:106
  - [confirmed, a person meets it] A Just for me save writes the session's marks over the reconciled ones.
    ChordMarks.apply skips a mark whose chord no longer matches, so those marks vanish without the usual notice.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:354, SongScreen+Edit.swift:42; ios/PraiseLineup/Domain/ChordMarks.swift:97
  - [confirmed, a person meets it] The session keeps the local id.
    If the first save is answered during the edit, renameSong moves the song; Save then calls add() with the old id, which is new, and queues a second song.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:14, :42; ios/PraiseLineup/Sync/ChurchState+Sync.swift:126-133, 153-180; ios/PraiseLineup/Domain/ChurchStore.swift:180, 194
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] A leader opens Edit chart; a teammate saves the same song; a pull brings it in.
    Save for everyone sends the old copy on the newest version.
    The server takes it and the teammate's chart is replaced; only Versions keeps it.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:42; ios/PraiseLineup/Sync/SyncEngine.swift:388-390
  - [stale-answer, shown] While editing, the page draws the session's copy, so a newer chart from a pull does not show and nothing says the team's chart changed.
    Where: ios/PraiseLineup/Screens/Song/SongScreen+Chart.swift:106
  - [stale-answer, likely] A Just for me save writes the session's marks, placed on the old chart, over the marks the page had just matched to the newer chart.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:354, SongScreen+Edit.swift:42
- Shape after: type ChartEditSession keeps base, the server version at open; save(current:) returns one effect: saveSong, saveMarks, conflict or nothing. | states clean; changed; behind; saved | events edit; pulled; save; keepMine; takeTheirs | home ios/PraiseLineup/Screens/Song/ChartEditSession.swift | removes The save rules inside SongScreen.save and the silent overwrite: a save built on an old version goes through the existing conflict choice.
- First fix: Keep the server version in ChartEditSession at open.
  On Save for everyone, if the stored version has moved, hand both copies to the existing conflict choice instead of queueing a plain save.
- Second reader's summary: Confirmed: a pull during an open edit bumps songVersions and the save goes out on the newer base.
  I found a second base fault: the first save's answer renames the song under an open session, and Save then makes a duplicate song.
- Missed in it: The song id is part of the session's base: a rename by the first save's answer (ChurchState+Sync.swift:128-129) is not followed. setMarks and remapInk at SongScreen+Edit.swift:40-42 also write under the old id.
  A leader demoted during the edit still saves (SongScreen+Edit.swift:42).
- Shape holds: A base version plus a conflict effect removes fault 1. Fault 2 needs a behind notice, fault 3 needs the draft marks settled against the pulled chart, and the rename needs the session to carry the id the store uses now.
  The conflict choice lives in the sync part.
- Break risk (finder): The conflict alert and recordConflict sit in the sync part, which another part audits.
  The text editor appears to save the same way and should match.
  No saved data or server change: the server already answers 409 on an old base.
- Break risk (second reader): SyncSaveTests pin the conflict flow; ChartEditUITests save a version.
  The text editor (Screens/Library/SongEditorScreen.swift) shares saveEdited and should match.
  No server or saved data change; the server already answers 409.
- Tests: SyncSaveTests.testStaleSongEditKeepsBothVersionsAsksAndSendsMineOnTheNewVersionWhenChosen covers a save queued before a pull; nothing covers a pull during an open edit.
  New: ChordEditTests and SyncSaveTests cases for that order.
- For people: A leader who edits while a teammate saves is asked which chart to keep, as a queued save already is, instead of replacing the teammate's chart unseen.
- For developers: The base is read only at send time today, and the edit has none.
  After, a unit test opens a session, moves the version and checks the conflict effect.
- For agents: One field and one function in ChartEditSession hold the save rule; ChordEditTests and SyncSaveTests patterns test it without a simulator.
- Second reader's reason: Two traced faults change a teammate's chart or the library without asking.
  The teammate's chart stays in Versions, so 4, not 5.
- Overlaps: The text editor (ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:73, 93) seeds once and saves the same way; the sync part owns the conflict choice.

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

### The audit's records

#### Where Save for team writes (`team-tempo-target`)

- Area: song-chart.
  Stands: new.
  My decision: build as one value (Team tempo).
- Finder: size M, payoff 3, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 3, decision build.
- In one line: Where a Save for team lands, and whether it is sent, is decided in five places with different rules.
  PLS-487 and PLS-488 fix two faults of this one machine; a starter song fault remains.
- What a person meets today: A leader's Save for team on a starter song stays on their own phone.
- Values today: saveTeam @ ios/PraiseLineup/Screens/Song/SongScreen+Dock.swift:74; onSaveTeam @ ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:35; maySaveTeamTempo @ ios/PraiseLineup/Domain/ChurchStore.swift:210; setTeamBpm send rule @ ios/PraiseLineup/Domain/ChurchStore.swift:204; add send rule @ ios/PraiseLineup/Domain/ChurchStore.swift:194; teamBpm @ ios/PraiseLineup/Domain/ChurchStore.swift:40; LineupEntry.bpm @ ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:76; practiceBpm @ ios/PraiseLineup/Domain/ChurchStore.swift:22
- States today: date tempo, sent as a tempo change; group song tempo, sent by a leader; own song tempo, sent as a new group song; starter tempo, on this phone only; practice tempo, cleared by every save; Tools: song tempo saved, date tempo shown; member in the Library: not offered
- Faults as the second reader left them:
  - [confirmed, a person meets it] A leader's Save for team on an own song queues a song save; sendSong posts a local id as a new group song, while add() never queues own songs.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:194, 204; ios/PraiseLineup/Sync/SyncEngine.swift:386-398
  - [confirmed, a person meets it] Tools shows the date's tempo but Save for team calls setTeamBpm, which writes the song's own tempo and clears the practice tempo.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:30-35; ios/PraiseLineup/Domain/ChurchStore.swift:199-205
  - [confirmed, a person meets it] A group leader's Save for team on a starter song writes teamBpm, which only this phone's library reads; nothing queues it.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:201, 204; ios/PraiseLineup/Sync/ChurchState+Sync.swift:77
  - [confirmed] The nil-means-the-current-song rule for practice tempo and personal key is written in several places.
    The key half is not tempo and TempoTarget would not remove it.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:168, :198, SongScreen+Chart.swift:21, :33, SongScreen+Dock.swift:118, SongScreen+Sheets.swift:28; ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:113
  - [confirmed, a person meets it] Opened from This Sunday, the page falls back to the library song when the song leaves This Sunday's lineup; the drum panel still offers Save for team, and setLineupBpm then does nothing.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:95, SongScreen+Dock.swift:73-75; ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:31-32, 75
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] A leader's Save for team on a song of their own queues a song save, which the send posts to the group as a new song. add() never queues own songs, so the two send rules disagree.
    PLS-487 is fixing this.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:194, 204
  - [duplicated-rule, shown] In Tools, Metronome, This Sunday a leader sees the date tempo, but Save for team writes the song's own tempo and clears the practice tempo, so where the date has its own tempo the panel falls back to it.
    PLS-488 is fixing this.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:35; ios/PraiseLineup/Screens/Song/SongScreen+Dock.swift:74
  - [inconsistent, shown] A group leader's Save for team on a starter song writes teamBpm, which nothing queues or sends.
    The button says Save for team, but teammates keep the old tempo.
    Where: ios/PraiseLineup/Domain/ChurchStore.swift:201-204; ios/PraiseLineup/Sync/ChurchState+Sync.swift:77
  - [duplicated-rule, na] The practice tempo rule is written twice, and the personal key's nil-means-the-team rule four times, each working out nil on its own.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:198, SongScreen+Chart.swift:21, :33, SongScreen+Dock.swift:116-119, SongScreen+Sheets.swift:28; ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:111-115
- Shape after: type TempoTarget, answered by ChurchStore.tempoTarget(for:from:), with saveTeamTempo(_:for:from:) as the one writer that sets and queues by it. | states date; groupSong; ownSong; thisPhone; notOffered | events saveForTeam; setPractice; backToTeam | home ios/PraiseLineup/Domain/TempoTarget.swift (new) | removes The three Save for team rules in SongScreen and MetronomeTool, the split send rule in add() and setTeamBpm, and the second setPractice.
- First fix: After PLS-487 and PLS-488 merge, make maySaveTeamTempo refuse a starter song in a group, as Edit chart's canEditTeam does (ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:6), so the button never promises what stays on one phone.
- Second reader's summary: The three tempo faults are in today's code as described.
  Two corrections: the fourth fault is about the personal key, which TempoTarget does not cover, and one more state is missing: opened from This Sunday after the song left the lineup.
- Missed in it: The state opened from This Sunday with no lineup entry (SongScreen.swift:95, ChurchStore+Lineup.swift:75).
  Who may change a song is also decided by canEditTeam (SongScreen+Edit.swift:6), which refuses starters while maySaveTeamTempo (ChurchStore.swift:210) does not.
  A non-leader's own-song save is dropped silently by sendSong (SyncEngine.swift:386).
- Shape holds: Yes for the three tempo faults if TempoTarget also names the missing-entry state.
  Cost left out: TempoTarget should share one may-change-this-song rule with Edit chart's canEditTeam, or it becomes a sixth place.
  The personal key rule needs its own setter.
- Break risk (finder): PLS-487 and PLS-488 change these lines now: build after both merge.
  Saved data keeps its meaning (teamBpm, LineupEntry.bpm, practiceBpm), so no migration.
  No server change.
  SongChartUITests pins which roles see the button.
- Break risk (second reader): Beyond the finder's list: StageView's tempo panel (StageView.swift:529) uses session tempos and must not be pulled in; LineupTests pin setLineupBpm clearing practice tempo; the Tools metronome has its own setPractice copy (MetronomeTool.swift:111-115).
- Tests: ChurchStoreTests.testOnlyWhoeverMayChangeASongsOwnTempoSavesItForTheTeam, LineupTests.testALineupTempoAndKeyLeaveTheSongsOwnAlone, SongChartUITests.testAMembersDrumPanelOffersSaveForTeamOnlyFromThisSunday.
  New: a table test of tempoTarget for each role, song kind and opening place.
- For people: Save for team does the same thing from a chart, the drummer's panel and Tools, and never offers a team save that stays on one phone.
- For developers: Five places hold the rule today (SongScreen+Dock.swift:73-75, MetronomeTool.swift:35, ChurchStore.swift:194, 201-204, 210).
  After, one function answers and unit tests cover every role and place.
- For agents: One type, TempoTarget, and one function replace five places in three folders; an agent searches tempoTarget and checks a rule with a unit test, no simulator.
- Owner question as the finder asked it: Should a group leader be able to set a starter song's team tempo?
  Today it stays on their phone.
  Hiding it matches Edit chart; keeping it needs the song saved as a group song first.
- Second reader's reason: One person-facing fault remains after PLS-487 and PLS-488, plus the missing-entry state; one rule shared with Edit chart removes them.
  Build after both merge.
- Depends on: PLS-487; PLS-488
- Overlaps: PLS-487 and PLS-488 edit ChurchStore.swift, SongScreen.swift and MetronomeTool.swift now.

#### Opened from This Sunday, song gone (added by the second reader of song-chart)

- My decision: fold (Team tempo).
  Second reader: size S, payoff 2, decision fold-into.
- In one line: The page keeps inLineup but looks the song up in This Sunday's lineup each time.
  When the song leaves the lineup or the date rolls over, it shows the library song while offering date-only actions that do nothing.
- What a person meets today: Date-only actions stay on screen and do nothing once the song left the date.
- Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:30, 95, SongScreen+Dock.swift:73-75, SongScreen+Sheets.swift:12; ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:31-32, 72-77
- Faults:
  - The key and tempo jump to the library's with no notice (SongScreen.swift:95).
  - Save for team calls setLineupBpm, which returns without saving (ChurchStore+Lineup.swift:75).
  - Mark ready still shows under the chart (SongScreen+Chart.swift:117).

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

### The audit's records

#### Versions sheet loading state (`versions-load`)

- Area: sync-store.
  Stands: new.
  My decision: small fix (Song fixes).
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: The Versions sheet holds its load as an optional list plus a loading flag.
  Not reached and not on the server read the same, so offline it can say no saved versions exist.
- What a person meets today: Offline, Versions says no versions exist.
- Values today: serverVersions @ ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:225; loading @ ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:226; merged list @ ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:228; nil for both cases @ ios/PraiseLineup/Sync/SyncEngine.swift:53-55
- States today: loading, device list shown; server list merged; server not reached (no name); song not on the server (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] Offline, with no versions kept here, the sheet says No saved versions yet although the server holds some: a failed load and a song with none read the same.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:232-233; ios/PraiseLineup/Sync/SyncEngine.swift:55
  - [needs-a-run, a person meets it] While loading, this phone's rows show, then the server's replace them, so a Restore tap can land on another row.
    Restore only fills the editor.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:228, 242, 251-254
  - [confirmed, a person meets it] For a parked group's song the request goes to the open group's address, fails, and the sheet shows only this phone's versions or none.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:54-55; ios/PraiseLineup/Domain/ChurchStore.swift:155
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] Offline, with no versions kept on this phone, the sheet says No saved versions yet although the server holds some, because a failed load and a song with no versions read the same.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:232-233; ios/PraiseLineup/Sync/SyncEngine.swift:55
  - [stale-answer, likely] While loading, this phone's rows show, then move when the server's rows merge in, so a Restore tap can land on another row.
    Restore only fills the editor.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:228; ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:251-253
- Shape after: type VersionsLoad in ChartEditSheets.swift: loading, server(list), unreachable, notOnServer; set once when the load answers. | states loading; server; unreachable; notOnServer | events loaded; failed; notOnServer | home ios/PraiseLineup/Screens/Song/ChartEditSheets.swift | removes The loading flag and the nil that means two things.
- First fix: Let serverRevisions say when the server was not reached, and show that instead of No saved versions yet; hold Restore until the load answers.
- Second reader's summary: Fault 1 traces and is wider: a parked group's song asks the open group's address, so its sheet lacks server versions even online.
  Fault 2 rests on how the list updates under a tap, so it needs a run.
- Missed in it: This phone numbers versions by its own count and the server by its own, and the merge drops numbered device versions, so one save can change number when the list loads (Lineup.swift:75-79; SongScreen+Edit.swift:43-44).
- Shape holds: A four-case load value removes the double meaning of nil.
  The parked case needs the group id in the path, which PLS-418's group-keyed sends bring.
- Break risk (finder): ios/PraiseLineupTests/Sync/ServerVersionsTests.swift:26 and :34 pin nil for an unreachable server and a song not on it; they change with the answer. ios/PraiseLineupUITests/ChartEditUITests.swift:231-235 checks a saved version is listed.
  No server change.
- Break risk (second reader): ServerVersionsTests.swift:26 and :34 assert nil for an unreachable server and a song not on it; they change with the answer type.
  ChartEditUITests.swift:231-235 checks a listed version and should pass.
- Tests: ios/PraiseLineupTests/Sync/ServerVersionsTests.swift covers the server list and both nil answers.
  A unit test can check each load state; the sheet's words need ChartEditUITests.
- For people: Offline, the sheet says the server could not be reached instead of saying no versions exist.
- For developers: One enum in place of an optional and a flag; a unit test of serverRevisions tells unreachable from not on the server.
- For agents: One named load state, VersionsLoad, to read and search for, in place of two view state values.
- Second reader's reason: A small enum on one sheet removes the false message; the parked-song path waits for PLS-418.
- Overlaps: No open task in this audit's list edits ChartEditSheets.swift.

#### Versions list while loading or offline (`versions-list-load`)

- Area: song-chart.
  Stands: new.
  My decision: small fix (Song fixes).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 2, decision first-fix-only.
- In one line: The Versions sheet keeps its load in two loose values, and the server read returns nil both for not on the server and for unreachable.
  Offline, a group song lists this phone's numbers, with no sign or retry.
- What a person meets today: The same sheet: rows change under the finger while it loads.
- Values today: serverVersions @ ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:225; loading @ ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:226; nil for two reasons @ ios/PraiseLineup/Sync/SyncEngine.swift:54-55; this phone's numbers @ ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:112
- States today: loading, this phone's rows shown; loaded, server rows; not on the server, this phone's rows; unreachable, same as not on server; empty, no saved versions yet
- Faults as the second reader left them:
  - [confirmed, a person meets it] Unreachable, a group song lists this phone's versions under device numbers, with no sign the list is partial and no retry.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:228; ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:112
  - [needs-a-run, a person meets it] Rows swap when the answer lands.
    Device and server rows share ids v1, v2 (Lineup.swift:71), so a row keeps its place but holds another chart.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:239-242, 251-254; ios/PraiseLineup/Domain/Lineup.swift:71
  - [confirmed] Not on the server, no group and unreachable all return nil.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:54-55
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] With the server unreachable, a group song lists this phone's versions under numbers that differ from the server's, with no sign the list is partial and no retry.
    The save note already avoids those numbers for server songs.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:228; ios/PraiseLineup/Screens/Song/SongScreen+Edit.swift:44
  - [stale-answer, likely] While loading, the rows are this phone's; when the answer arrives they are swapped for the server's, so a Restore pressed at that moment can pick a different version than the one read.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSheets.swift:228, 251-254
  - [untestable, na] Not on the server and unreachable both come back as nil, so neither the sheet nor a test can tell them apart.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:54-55
- Shape after: type VersionsLoad enum; SyncEngine.serverRevisions returns a result that names unreachable; VersionsSheet draws each state and offers Try again. | states loading; loaded; notOnServer; unreachable | events open; answered; failed; retry | home ios/PraiseLineup/Screens/Song/ChartEditSheets.swift | removes The two @State values and the nil that means two things; this phone's numbered rows no longer stand in for the server's.
- First fix: Make serverRevisions tell unreachable apart from not on the server.
  When unreachable, say the server's versions could not be loaded and offer Try again; show no rows until the first answer.
- Second reader's summary: Confirmed: nil means both not on the server and unreachable, and the sheet shows device-numbered rows until or instead of the server's.
- Missed in it: A third nil: no group on this phone (SyncEngine.swift:54).
  The restored song takes the song as it stands now with only the chart swapped (SyncEngine.swift:57-59), so key and tempo are not restored.
- Shape holds: Yes.
  A result that names unreachable and a Try again remove both person faults.
  Cost left out: showing no rows until the answer leaves a slow network with an empty sheet; a short loading state is needed.
- Break risk (finder): ServerVersionsTests.testAnUnreachableServerLeavesTheVersionsOnThisDevice and testASongNotOnTheServerAsksNothing pin today's nil and must change.
  ChartEditUITests.testALeaderChangesTheTeamsChartByTappingAndSavesAVersion opens Versions.
  No saved data or server change.
- Break risk (second reader): ServerVersionsTests pin today's nil in two cases.
  ChartEditUITests opens Versions on a local song, which keeps the device list.
- Tests: ServerVersionsTests (five cases) and ChartEditUITests.testALeaderChangesTheTeamsChartByTappingAndSavesAVersion.
  New: unit tests for unreachable, retry and not on the server.
- For people: Offline, a leader sees that the list is incomplete and can try again, and rows no longer change under the finger.
- For developers: Two @State values and one nil with two meanings become one enum; ServerVersionsTests assert unreachable directly.
- For agents: One enum names every state of the sheet, and its rule is checked in ServerVersionsTests without a simulator.
- Second reader's reason: Mislabeled numbers and a silent partial list; nothing is lost because Restore puts a real chart in the editor until Save.

#### Click after Next in drum panel (`click-after-next-song`)

- Area: song-chart.
  Stands: new.
  My decision: small fix (Song fixes).
- Finder: size S, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 3, decision first-fix-only.
- In one line: On the song page the click belongs to the page, not to a song.
  Next or Previous in the drummer's panel moves the chart while the click keeps the old song's tempo and meter; Tools and stage restart it.
- What a person meets today: After Next the click keeps the last song's tempo.
- Values today: currentID @ ios/PraiseLineup/Screens/Song/SongScreen.swift:41; onPrev, onNext @ ios/PraiseLineup/Screens/Song/SongScreen+Dock.swift:65-66; song change hook @ ios/PraiseLineup/Screens/Song/SongScreen.swift:352; click start @ ios/PraiseLineup/Screens/Song/SongScreen+Dock.swift:90; clickOwner .song @ ios/PraiseLineup/Screens/Song/SongScreen+Following.swift:8
- States today: stopped; playing the song shown; playing the last song under the next chart (unnamed)
- Faults as the second reader left them:
  - [confirmed, a person meets it] Next while the click plays: the panel shows the next song's tempo, the click and the folded strip keep the old tempo and meter.
    Tools and stage mode restart instead.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:352, SongScreen+Dock.swift:65-66, :77-79; ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:86-95; ios/PraiseLineup/Screens/Stage/StageView.swift:120-125, 555-560
  - [confirmed, a person meets it] Chord lights read the new timeline at a song beat counted from the old start, so the lit chord starts partway in.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:369; ios/PraiseLineup/PracticeAudio/MetronomeEngine.swift:211-213
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] A drummer presses Next while the click plays.
    The panel shows the next song's tempo, but the click keeps the old tempo and time signature, and the folded strip shows the old tempo.
    Tools and stage mode restart the click instead.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:352, SongScreen+Dock.swift:65-66, :77-79; ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:86-95; ios/PraiseLineup/Screens/Stage/StageView.swift:125
  - [stale-answer, shown] Chord lights then read the next song's beats at the old song's beat count, so the lit chord starts partway into the new song.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:369; ios/PraiseLineup/Screens/Song/SongScreen+Following.swift:26
- Shape after: type ClickState.after with a song id in the song page's owner, so a song change ends this page's click or restarts it for the new song. | states stopped; playing(song) | events start; stop; songChanged | home ios/PraiseLineup/PracticeAudio/ClickState.swift | removes The unnamed state where the click plays one song under another's chart, and the third, different rule for moving between songs.
- First fix: When currentID changes while this page's click plays, restart the click at the new song's tempo and time with no count-in, as StageView.restartClickIfPlaying does (ios/PraiseLineup/Screens/Stage/StageView.swift:555-560).
- Second reader's summary: Confirmed: Next or Previous changes currentID, and the only reaction resets page, scroll and follow.
  The click keeps the old tempo and meter, and song beats keep counting from the old start.
- Missed in it: A tempo change from the panel after Next does reach the click (SongScreen+Dock.swift:120), so the click can end at the new tempo but the old meter: a further unnamed mix.
- Shape holds: The first fix removes both faults: a restart resets song beats.
  The full shape reverses ClickState's stated design that the song owner carries no song (ClickState.swift:7-8); the first fix is the right size.
- Break risk (finder): SongChartUITests.testDrummerPanelFoldsIntoAStripWhileTheClickPlays and ChordLightsUITests cover the panel and lights.
  A restart drops the count-in, as stage mode does.
  ClickState belongs to the click part's built piece PLS-397, so the full shape needs that part.
- Break risk (second reader): A restart drops the count-in, as stage mode does.
  No test presses Next while playing; SongChartUITests drum strip test needs a new step.
  PLS-489's backing band will read the same restart.
- Tests: No test presses Next while the click plays.
  New: a SongChartUITests step for Next while playing; with the full shape, a ClickStateTests case for a song change.
- For people: A drummer who presses Next hears the next song's tempo and meter, matching the panel, as in Tools and stage mode.
- For developers: Three screens move between songs; two restart the click and one does not.
  After, one rule, and a ClickStateTests case checks it.
- For agents: One restart rule beside the song change, named like stage mode's; search restartClickIfPlaying.
- Second reader's reason: One person-facing fault with a proven pattern in stage mode; the full machine contradicts ClickState's design.
- Overlaps: PLS-489 plans a backing band that follows the click; PLS-488 changes the Tools metronome.

#### A line's beats after chord edits (`beats-after-chord-edit`)

- Area: song-chart.
  Stands: new.
  My decision: small fix (Song fixes).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: Edit chart rewrites only the chord line, so its {x_beats} line stays.
  It is ignored while the chord count differs and attaches again when the count matches, now to other chords.
- What a person meets today: Chord lights play beats written for chords that were changed.
- Values today: beats attach rule @ ios/PraiseLineup/ChordKit/ChordPro.swift:386; replacingLine @ ios/PraiseLineup/ChordKit/ChordPro.swift:412-422; editLine @ ios/PraiseLineup/Screens/Song/ChartEditSession.swift:235-247
- States today: no beats; beats, one per chord; beats kept but ignored (unnamed); beats attached to other chords (unnamed)
- Faults as the second reader left them:
  - [confirmed, a person meets it] Remove one chord, add one elsewhere on the line: the count matches again and the old beats attach to a different set of chords.
    Where: ios/PraiseLineup/ChordKit/ChordPro.swift:386, 412-422; ios/PraiseLineup/Screens/Song/ChartEditSession.swift:242
  - [confirmed, a person meets it] A move inside a line swaps beats only when the chord passes another chord; a move that keeps the order is correct.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSession.swift:274-275
  - [confirmed, a person meets it] A move to another line removes a chord from one line and adds one to the other in one step, so both lines' beats can mismatch or wrongly match.
    Where: ios/PraiseLineup/Screens/Song/ChartEditSession.swift:277-281
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] Remove one chord, then add one on another word: the old beats match the count again and attach to a different set of chords.
    A move inside a line keeps the count, so beats follow positions, not chords.
    Chord lights show wrong lengths.
    Where: ios/PraiseLineup/ChordKit/ChordPro.swift:386, 420; ios/PraiseLineup/Screens/Song/ChartEditSession.swift:242
- Shape after: type ChartEditSession.editLine settles the line's beats with one rule: kept when the chords are unchanged, removed by ChordPro.settingBeats otherwise. | states none; matched | events chordsChanged; beatsSet; beatsCleared | home ios/PraiseLineup/Screens/Song/ChartEditSession.swift | removes The kept but ignored beats line that can attach to other chords later.
- First fix: In editLine, when the line's chords change in number or order, remove its beats line in the same edit with ChordPro.settingBeats(in:section:line:to: nil) (ios/PraiseLineup/ChordKit/ChordPro.swift:443).
- Second reader's summary: Confirmed: replacingLine rewrites only the chord line, the x_beats line stays, and the parser attaches it again whenever the count matches.
  Correction: beats follow chord order, so a move that keeps the order keeps the right beats.
- Missed in it: The cross-line move.
  Changing a chord's name keeps count and order, so its beats should stay; the first fix must keep them there.
- Shape holds: Yes, if the rule is: keep beats when the chord count and order are unchanged, otherwise remove them with settingBeats.
  Cost left out: a leader loses beats they typed and has to enter them again.
- Break risk (finder): ChordTimelineTests.testBeatsThatNoLongerMatchTheChordsAreIgnored pins the parser rule, which stays.
  Saved charts with a stale beats line keep it until next edited.
  PLS-489 is planning a backing band that reads these beats.
- Break risk (second reader): ChordTimelineTests keep the parser rule.
  The text editor writes beats by hand and is not touched.
  Saved charts keep a stale beats line until edited.
  PLS-489 reads these beats.
- Tests: ChordTimelineTests (beats cases) and ChordEditTests.
  New: a ChordEditTests case that removes, adds and moves a chord on a line with beats.
- For people: Chord lights, and PLS-489's backing band, never play beats written for other chords after a chart edit.
- For developers: The beats rule lives in the parser alone today; after, editLine settles it and a ChordEditTests case checks remove, add and move.
- For agents: One rule in editLine; a unit test shows it, no simulator.
  Search settingBeats.
- Second reader's reason: Wrong lights are visible but rare; a small rule in editLine fixes it before PLS-489 reads beats.
- Overlaps: PLS-489 plans a backing band that reads each line's beats.

#### Play along after leaving Tools (`play-along-outlives-tools`)

- Since the audit: PLS-890 removed the Play along tool and `AudioPlayer`, so this place is gone and the record below is history.
- Area: practice-audio.
  Stands: new.
  My decision: small fix (Song fixes).
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: Leaving Tools stops the click but not the Play along recording.
  On iPhone it plays on, in the background too, with no control outside Tools; on iPad the player is thrown away mid-play and its session claim stays.
- What a person meets today: Play along keeps sounding after Tools is left, with no control.
- Values today: ToolsScreen.player @State @ ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:16; ToolsScreen.onDisappear @ ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:47; AudioPlayer.isPlaying @ ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:16; AudioPlayer.positionTimer @ ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:52; PlaybackSession.holders @ ios/PraiseLineup/PracticeAudio/PlaybackSession.swift:34; iPhone tab keeps Tools alive @ ios/PraiseLineup/App/Shell.swift:71; iPad rebuilds Tools per visit @ ios/PraiseLineup/App/Shell.swift:260
- States today: playing in Tools; paused; playing with Tools gone, no control (iPhone); freed while playing, claim kept (iPad)
- Faults as the second reader left them:
  - [confirmed, a person meets it] On iPhone, leaving Tools while Play along plays keeps it sounding, under stage mode too, with no Pause outside Tools and no lock-screen control; a Tools click stops in the same case.
    Where: ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:47; ios/PraiseLineup/App/Shell.swift:71; ios/PraiseLineup/Screens/Stage/StageView.swift:120-121
  - [confirmed, a person meets it] On iPad the freed player's claim stays in PlaybackSession, since deinit only removes its observer.
    Holders never empty, so the session never goes and every later claim activates without mixWithOthers.
    Where: ios/PraiseLineup/App/Shell.swift:250, 260; ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:68; ios/PraiseLineup/PracticeAudio/PlaybackSession.swift:53-63
  - [needs-a-run, a person meets it] Whether the freed iPad player's engine falls silent or plays on with no control depends on how AVAudioEngine behaves when released while running.
    Where: ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:39-40, 68
  - [confirmed] A player freed while playing leaves its 0.25-second repeating timer on the run loop; only pause, stop and the file's end invalidate it.
    Where: ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:72-79, 176-180
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] On iPhone, leaving Tools while Play along plays keeps it sounding, under stage mode and in the background too, with no Pause outside Tools and no lock-screen control.
    A Tools click stops in the same case.
    Where: ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:47; ios/PraiseLineup/App/Shell.swift:71; ios/Info.plist:107-110
  - [illegal-state, likely] On iPad the detail column is rebuilt per section, so the playing AudioPlayer is freed without pause or stop.
    Its claim stays in PlaybackSession, which then never lets the session go and stops other apps' audio mixing under the click.
    Where: ios/PraiseLineup/App/Shell.swift:248-260; ios/PraiseLineup/PracticeAudio/PlaybackSession.swift:53-63
  - [other, likely] A player freed while playing leaves its 0.25-second position timer on the run loop, never invalidated, because only pause, stop and the file's end invalidate it.
    Where: ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:68, 72-79, 176-180
- Shape after: type One long-lived AudioPlayer.shared whose run names its owner, moved by one after(_:) as ClickState does; Tools sends ownerLeft when it disappears. | states empty; paused(at); playing(owner); ended | events load; play(owner); pause; ownerLeft(owner); ended; systemStopped | home ios/PraiseLineup/PracticeAudio/AudioPlayer.swift | removes The player's life tied to a view's @State, the iPhone and iPad split, the dead session claim and the orphaned position timer.
- First fix: ToolsScreen.onDisappear also pauses the player, keeping its place, so leaving Tools pauses the recording on iPhone and iPad alike and releases its session claim.
- Second reader's summary: ToolsScreen's onDisappear stops the tuner and the Tools click but never the player.
  On iPhone the kept tab plays on with no control elsewhere.
  On iPad .id(section) frees the player while its session claim stays, so the session never goes and the click stops mixing with other apps.
- Missed in it: On iPad each visit makes a new player, so key, tempo and A to B points reset to defaults while iPhone keeps them.
  On iPhone the key finder can listen under a still-playing Tools recording.
  The @State initialiser builds a throwaway AudioPlayer and engine on every ToolsScreen init.
- Shape holds: Pausing in onDisappear removes all four faults: pause releases the claim and invalidates the timer before the iPad frees the player.
  It does not keep iPad settings across visits; only a long-lived player does.
  A release in an isolated deinit would stop any future freed holder leaking.
- Break risk (finder): PlayerUITests plays and changes key without leaving Tools; approved player pictures should not move.
  If the owner wants play-on, the first fix is wrong and a control outside Tools is needed.
  PLS-489 and PLS-490 may reuse this player.
- Break risk (second reader): PlayerUITests plays without leaving Tools, so it holds.
  The approved player pictures show a paused player and should not move.
  If the stage cover fires onDisappear, a recording now pauses when stage mode opens over Tools.
  PLS-489 and PLS-490 may reuse this player.
- Tests: Today: AudioPlayerTests (session claim, resume) and one PlayerUITests case; nothing leaves Tools while playing.
  Afterwards: a unit test that ownerLeft pauses and releases, and a PlayerUITests case that leaves Tools and returns to Play.
- For people: Leaving Tools pauses Play along on both devices, as the Tools click stops; after an iPad visit the click mixes with other apps' audio again.
- For developers: Today the player's life follows two shells' view rules; afterwards one owner rule like ClickState, and a unit test checks that ownerLeft pauses it and releases the session.
- For agents: An agent finds the recording's leave rule beside ClickState instead of in Shell's tab and split view code; one search for ownerLeft shows every audio user's leave rule.
- Direction: {"name": "Pause on leaving Tools", "tradeoff": "One line and matches the click rule chosen in PLS-397; playing along while reading a chart needs a return to Tools first."}
- Direction: {"name": "Keep playing with a shared player", "tradeoff": "Lets a person play along while reading the chart; needs a shared player, a visible control outside Tools and lock-screen controls."}
- Owner question as the finder asked it: When you leave Tools while a Play along recording plays, should it pause, as the Tools click stops (my recommendation), or keep playing with a control shown outside Tools?
- Second reader's reason: One line removes the confirmed iPad session leak and matches the Tools click rule; the shared player waits for the owner's answer on playing on outside Tools.
- Overlaps: PLS-489 and PLS-490 plan new audio users and may build on this player; engine-run-state changes the same AudioPlayer.

#### Tap tempo's first tap (added by the second reader of practice-audio)

- My decision: small fix (Song fixes).
  Second reader: size S, payoff 3, decision first-fix-only.
- In one line: The tap window says nothing on its first tap, but every caller reads the shared engine tempo right after tapping.
  A single tap saves the last run's tempo, or 120 at launch, as the shown song's practice tempo.
- What a person meets today: One tap saves an unrelated tempo as the song's practice tempo.
- Where: ios/PraiseLineup/PracticeAudio/MetronomeEngine.swift:12-17, 33, 192-194; ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:33, 39, 111-115; ios/PraiseLineup/Screens/Song/SongScreen+Dock.swift:39, 62, 116-119; ios/PraiseLineup/Screens/Stage/StageView.swift:532, 540-543
- Faults:
  - Load another song in the Tools metronome while stopped, tap Tap once: the previous song's tempo is saved as this song's practice tempo (MetronomeTool.swift:33, 111-115).
  - A person's own saved practice tempo is replaced by an unrelated number on one stray tap (MetronomeTool.swift:113).
  - In Free mode the first tap sets the free tempo to the last song's tempo (MetronomeTool.swift:39).
  - The song page and stage mode repeat the same read in three more places (SongScreen+Dock.swift:39, :62; StageView.swift:532).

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

### The audit's records

#### Calendar events keyed by raw id (`calendar-event-date-identity`)

- Area: dates-lineup.
  Stands: leak in built PLS-415.
  My decision: small fix (Dates fixes).
- Finder: size S, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 3, decision first-fix-only.
- In one line: Calendar events are keyed by the date's id as the phone holds it.
  When the server replaces a new date's local id, the next refresh removes the event and writes a new one.
- What a person meets today: A Calendar event is remade, losing alerts and notes the person added.
- Values today: written @ ios/PraiseLineup/Notifications/CalendarSync.swift:92; entries keyed by service.id @ ios/PraiseLineup/Notifications/CalendarSync.swift:22; calendarWritten @ ios/PraiseLineup/Notifications/CalendarSync.swift:106; renamedServices @ ios/PraiseLineup/Sync/SyncModels.swift:390
- States today: written under a local id; written under the server id; renamed, still under the local id (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] An event saved under a local id is removed and saved as a new event after the rename, so alerts or notes the person added in Calendar meanwhile are lost.
    Where: ios/PraiseLineup/Notifications/CalendarSync.swift:180-187; ios/PraiseLineup/App/RootView.swift:140-141; ios/PraiseLineup/Sync/ChurchState+Sync.swift:302-307
  - [confirmed, a person meets it, loses work] A group parked before its new date is sent keeps that date in its parked list until refreshGroups replaces the list with the server's, which lacks it, so Calendar removes the event.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:94-99, 222; ios/PraiseLineup/Account/AccountModel.swift:236-241
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] A leader plans a date with a part for themselves while Calendar is on.
    The event is written under the local id; once the server's id arrives it is removed and saved new, losing alerts or notes the person added.
    Where: ios/PraiseLineup/Notifications/CalendarSync.swift:22, 180-187; ios/PraiseLineup/Sync/ChurchState+Sync.swift:302-322
- Shape after: type CalendarSync.refresh(groups:me:now:) re-keys written entries by each date's current id, from currentServiceID, before comparing. | states here; arriving; gone; ended | events renamed; pulled; removed | home ios/PraiseLineup/Notifications/CalendarSync.swift | removes The remove and re-add of a Calendar event when a date's id changes.
- First fix: Pass the rename map into refresh(groups:) from calendarGroups and move each written entry from its old id to its current id before comparing.
- Second reader's summary: Traced: planDate makes a local id, the CalendarKey task in RootView writes the event under it, and after renameService the next refresh removes that event and saves a new one.
  Only a leader who plays the date meets it, within seconds online or until reconnect offline.
- Missed in it: The parked case: an unsent local date drops out of a parked group's date list once the server's list arrives, so its event goes until the group is reopened and sent.
- Shape holds: Re-keying written entries through the rename map before comparing removes the first fault.
  The parked case needs the parked list to keep unsent local dates, or the re-key to run when the group is reopened.
- Break risk (finder): Saved calendarWritten entries keep their keys and are re-keyed as read, so no migration.
  NotificationTests:234 and :427 pin writes and updates.
  Low risk.
- Break risk (second reader): Low.
  Saved calendarWritten keys are re-keyed as read.
  NotificationTests:236-250 pin writes and updates and need a rename case added.
- Tests: NotificationTests:234, 261, 273, 317 and 427 cover the link and writes.
  None covers a rename.
  Afterwards a unit test renames a date and asserts the event id is kept.
- For people: An event the person edited in Calendar keeps its alerts and notes when the server gives a new date its id.
  The window is seconds online, longer offline.
- For developers: Calendar joins the readers that resolve ids through currentServiceID; a unit test with the recording writer asserts one save and no remove across a rename.
- For agents: One rule for date identity, currentServiceID, also covers Calendar; an agent need not learn that CalendarSync keys by raw ids.
- Second reader's reason: A small re-key closes the loss; CalendarLink itself is already explicit.
- Overlaps: None open.

#### Loading date page never ends (`date-arriving-no-exit`)

- Area: dates-lineup.
  Stands: leak in built PLS-415.
  My decision: small fix (Dates fixes).
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: DateLookup reads a server id the phone has not pulled as arriving.
  Nothing records that a pull finished or failed, so offline, or for a date no pull brings, the page shows Loading with no end.
- What a person meets today: A tapped notification can leave a Loading card with no way on.
- Values today: sync.removedServices @ ios/PraiseLineup/Sync/SyncModels.swift:393; services @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:241; lookup @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:257
- States today: here; arriving: may still come; arriving for good: offline or never sent (no name); gone; ended
- Faults as the second reader left them:
  - [confirmed, a person meets it] Offline, a push or a Lineup row opens a date the phone has not pulled.
    Both pages show Loading this date with no offline message or retry until a pull brings it.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:261; ios/PraiseLineup/Screens/Sunday/DateScreens.swift:169-172; ios/PraiseLineup/Screens/Sunday/LineupEditorScreen.swift:33-34
  - [does-not-hold] A date deleted before this phone first pulled stays arriving: does not hold.
    Changes without since include deleted dates, so the first pull fills removedServices.
    Where: praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:970-972; ios/PraiseLineup/Sync/ChurchState+Sync.swift:377-378
  - [confirmed, a person meets it] Lineup lists a parked group's dates from its fresher date list; opening one brings back older saved rows that may lack it, so offline it reads Loading.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:111, 155, 207; ios/PraiseLineup/Screens/Groups/LineupScreen.swift:14-17
  - [needs-a-run, a person meets it] A push for a date in a group this phone no longer holds finds no group, stays in the open group and may read Loading for good.
    Where: ios/PraiseLineup/App/RootView.swift:170-178; ios/PraiseLineup/Sync/ChurchState+Sync.swift:261
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] A push opens a date page while the phone is offline.
    The editor and the date page show Loading this date with no retry, no offline message and no end until a pull brings the date.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:261; ios/PraiseLineup/Screens/Sunday/DateScreens.swift:169-172; ios/PraiseLineup/Screens/Sunday/LineupEditorScreen.swift:33-34
  - [missing-move, likely] A date a full pull never returns, such as one deleted before this phone first pulled, stays arriving, since only a seen deletion fills removedServices.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:246-251, 261
- Shape after: type DateLookup gains notFound from ChurchState.lookup(_:pulledSince:): a server id still missing after a later full pull reads as not found. | states here; arriving; notFound; gone; ended | events opened; pullFinished; pullFailed; removed; dateEnded | home ios/PraiseLineup/Domain/ChurchStore+Dates.swift | removes The endless Loading card; both pages show a plain message and a retry.
- First fix: Show the sync line's offline or failed message under Loading this date, with Try again, and read a date still missing after a finished full pull as gone.
- Second reader's summary: Offline, a page for a date the phone has not pulled reads Loading with no reason, though Back works and the page fills itself once a pull lands.
  The finder's second example does not hold: a first pull sends deleted dates.
  Lineup's parked-group dates are a commoner route.
- Missed in it: The parked-group route from Lineup, and a push for a group the phone no longer holds.
  Back is always there, so the missing move is a reason and a retry, not a way out.
- Shape holds: notFound after a finished full pull fixes the stale cases; the offline case needs the page to read the sync line's offline state, not a new lookup case.
  Cost left out: a full pull runs only on some rounds, so notFound waits for one.
- Break risk (finder): DateIdentityTests:47 pins arriving for a date not pulled yet.
  A notFound read too early could hide a date that arrives a moment later.
  No saved data or server change.
- Break risk (second reader): DateIdentityTests:47-55 pin arriving for a date not pulled yet.
  PushOpensUITests reads the date-loading and date-removed identifiers, so new words or states touch it.
- Tests: DateIdentityTests:47 and :57.
  Afterwards unit tests assert arriving before a pull, notFound after a finished pull without it, and here once it arrives.
- For people: A person who taps a push for a date the phone cannot fetch is told why and can retry, instead of a Loading card that never ends.
- For developers: The page's end comes from DateLookup alone; a unit test drives a finished pull without the date and asserts notFound.
- For agents: DateLookup stays the one place that says where a date stands; an agent reads one enum case instead of tracing sync timing.
- Second reader's reason: The page recovers on its own once online; a reason and Try again under Loading is the whole person-facing gain.

#### Getting started returns after finishing (`getting-started-finished`)

- Area: dates-lineup.
  Stands: new.
  My decision: small fix (Dates fixes).
- Finder: size S, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: Both Getting started cards decide finished from live data each time.
  Undoing a fact, such as an edited published setlist, an emptied setlist, cleared ready marks or a deleted song, brings back a card the person finished.
- What a person meets today: The finished Getting started card comes back.
- Values today: hidden @ ios/PraiseLineup/Domain/GettingStarted.swift:11; openedSong, playedStage @ ios/PraiseLineup/Domain/GettingStarted.swift:12-13; enrolled @ ios/PraiseLineup/Domain/GettingStarted.swift:15; openedSchedule @ ios/PraiseLineup/Domain/GettingStarted.swift:17; groupGuide[guideKey] @ ios/PraiseLineup/Domain/GroupGettingStarted.swift:22
- States today: not enrolled; showing with steps left; hidden with steps left; finished: every step done; finished, then a fact undone: shows again (no name); offered in Settings
- Faults as the second reader left them:
  - [confirmed, a person meets it] A leader in a new group finishes the card, then edits the only published setlist.
    Publish reads undone and the card returns with four of five ticked.
    Where: ios/PraiseLineup/Domain/GroupGettingStarted.swift:44, 51, 64
  - [confirmed, a person meets it] A member's Mark ready step reads the one ready set; when the next date reuses songs, refreshMyReady clears them and the finished card returns.
    Where: ios/PraiseLineup/Domain/GroupGettingStarted.swift:54; ios/PraiseLineup/Sync/ChurchState+Sync.swift:481-487
  - [confirmed, a person meets it] A Just me player who empties the setlist or removes their own songs gets the finished card back.
    Where: ios/PraiseLineup/Domain/GettingStarted.swift:25-26, 39
  - [confirmed] The comment says the card shows until the person hides it or finishes; no value records finishing and no test checks that it stays gone.
    Where: ios/PraiseLineup/Domain/GroupGettingStarted.swift:63; ios/PraiseLineupTests/Domain/GettingStartedTests.swift:55
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] A leader who finished the group card edits the published setlist.
    The phase returns to draft, the Publish step reads undone, and the finished card comes back with four of five ticked.
    Where: ios/PraiseLineup/Domain/GroupGettingStarted.swift:51, 64
  - [illegal-state, shown] A member's Mark ready step reads any ready mark, so when a pull clears old marks the card returns.
    A Just me player who empties the setlist or deletes their songs gets the card back too.
    Where: ios/PraiseLineup/Domain/GroupGettingStarted.swift:54; ios/PraiseLineup/Domain/GettingStarted.swift:25-26, 39
  - [inconsistent, na] The comment says the card shows until the person hides it or finishes, but no value records finishing, and no test checks that a finished card stays gone.
    Where: ios/PraiseLineup/Domain/GroupGettingStarted.swift:63; ios/PraiseLineupTests/Domain/GettingStartedTests.swift:55
- Shape after: type GuideProgress with a stored finished state; GuideProgress.after(_:) takes each event and moves to finished once every step is done. | states notEnrolled; showing; hidden; finished | events enrolled; stepDone; hide; show; allDone | home ios/PraiseLineup/Domain/GettingStarted.swift | removes The live recount that brings a finished card back; showsGuide, showsGroupGuide and groupGuideOffered read one stored state.
- First fix: Store finished the first time every step reads done, and have showsGuide, showsGroupGuide, guideIsHidden and groupGuideOffered return false once it is set.
- Second reader's summary: The card has no stored finished state and returns when a live fact turns false.
  The leader case is narrower than stated: stored services keep past dates, so it returns only while the edited date is the group's only published one, as with a new group's first setlist.
- Missed in it: A hidden card that was finished becomes offered in Settings again when a fact turns false (GroupGettingStarted.swift:67-69, GettingStarted.swift:42; SettingsScreen.swift:136, 142).
- Shape holds: A stored finished flag removes all three person faults with no new type; GettingStartedState is already Codable with optional fields.
  The full GuideProgress machine adds little over the flag.
- Break risk (finder): GettingStartedTests:55 and :91 pin today's ticks.
  An install that already finished has no flag, so the first launch sets it when every step reads done.
  Saved state gains one optional field; no migration.
- Break risk (second reader): GettingStartedTests:55 and :91 expect today's live ticks; an install that already finished gets the flag on first read.
  Optional field, no migration.
  The setlist and ready fixes change what two steps read.
- Tests: GettingStartedTests:55, :133 and :172 cover ticks and leaving.
  None checks that a finished card stays gone.
  Afterwards unit tests finish, edit the setlist and assert the card does not return.
- For people: A person who finished Getting started never sees the card come back after editing a setlist, deleting a song or a new week's ready marks.
- For developers: The show rules sit in four computed properties in two files.
  Afterwards one stored state decides, and a unit test finishes, undoes a fact and asserts the card stays gone.
- For agents: One type and one function name the card's lifecycle; an agent no longer infers finished from up to six live facts.
- Owner question as the finder asked it: Once a person finishes Getting started, should it stay gone for good, or come back when a step becomes undone, such as a setlist returned to draft?
- Second reader's reason: One optional field and four property changes stop a finished card coming back; the owner should confirm finished means gone for good.
- Overlaps: ready-marks-per-date changes what Mark ready reads; setlist-published-edit-waiting changes what Publish reads.

#### Stage set keeps a renamed date's id (added by the second reader of dates-lineup)

- My decision: small fix (Dates fixes).
  Second reader: size S, payoff 3, decision fold-into.
- In one line: A stage run stores the date id it began with.
  A leader who starts a set on a date planned offline and then reconnects gets a rename that empties that id's lineup, so stage draws library copies.
- What a person meets today: A set started on a date planned offline can draw library copies of its songs.
- Where: ios/PraiseLineup/App/RootView.swift:258-270; ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:130-132; ios/PraiseLineup/Screens/Stage/StageSession.swift:148-150; ios/PraiseLineup/Sync/ChurchState+Sync.swift:302-308
- Faults:
  - Mid-set, each chart falls back to the song's own key, tempo and note instead of the setlist's (StageSession.swift:148-150).
  - Set labels vanish, since stageSets reads the old id (RootView.swift:262-264).
  - Likely, not run: SyncEngine has no pause for stage mode, so the rename can land mid-set; a device run would settle it.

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

### The audit's records

#### Published setlist with an edit waiting (`setlist-published-edit-waiting`)

- Area: dates-lineup.
  Stands: leak in built PLS-396.
  My decision: build as one value (Edit waiting).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 4, decision build.
- In one line: After a leader edits a published setlist, the server keeps showing the team the published copy, but the phone calls it draft.
  Leader follow and the can't make it list switch off, and the editor suggests the team sees nothing.
- What a person meets today: After a leader's edit, page turns stop reaching the team.
- Values today: Service.lineup @ ios/PraiseLineup/Domain/Schedule.swift:27; keepingPhase @ ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:37; keepPublished @ ios/PraiseLineup/Sync/SyncEngine.swift:443; publishedAt @ praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:470; publishedSetlist @ praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:468; firstPublishedAt @ praiselineup-backend/Sources/App/Models/ChurchDataModels.swift:164
- States today: none: no songs; draft, never published: team sees nothing; draft after an edit: team sees the old copy (no name on the phone); publishing: waiting for the server; published: team sees these songs; published, tweaked: tempo or key kept published
- Faults as the second reader left them:
  - [confirmed, a person meets it] After an editor edit the leader's phone reads draft, so leaderFollow returns nil and the leader sends no page turns.
    Members read published, join as followers, get 404 and follow nothing.
    Where: ios/PraiseLineup/App/RootView.swift:159-166; praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:441-447, 897-905
  - [confirmed, a person meets it] pullUnavailable reads only dates the phone holds as published.
    Members can still send can't make it while an edit waits, so the leader's badge and rows stay stale until a publish; the push still arrives.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:314-323; praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:848-851
  - [confirmed, a person meets it] The editor shows Draft and says the setlist is saved as a draft until you publish.
    Nothing says the team still sees the earlier published setlist.
    Where: ios/PraiseLineup/Screens/Sunday/LineupEditorScreen.swift:63, 352; ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:232
  - [confirmed, a person meets it] The button reads Publish and notify the team, but a publish after an edit tells nobody: the server notifies only on the first publish.
    Where: ios/PraiseLineup/Screens/Sunday/LineupEditorScreen.swift:351; praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:638-648
  - [confirmed] keepingPhase sets the phase outside after(), and keepPublished is read from the phone's phase at send time, so two rules beside after() decide whether an edit makes a draft.
    Where: ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:44-48; ios/PraiseLineup/Sync/SyncEngine.swift:443
  - [confirmed, a person meets it] Any editor change, even one undone before it sends, flips the phone to draft at once.
    The server keeps it published when nothing differs, and the next pull flips it back.
    Where: ios/PraiseLineup/Screens/Sunday/LineupEditorScreen.swift:101-105; ios/PraiseLineup/Domain/Schedule.swift:55; praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:696-697
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] The leader's phone reads draft after an edit, so stage mode sends no page turns.
    Members still read published from the server's copy, join the live link and follow nothing until the leader publishes again.
    Where: ios/PraiseLineup/App/RootView.swift:164; praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:441-447, 905
  - [stale-answer, shown] The leader reads can't make it only for dates the phone holds as published.
    Members can still send it while an edit waits, so the leader's badge and role rows go stale until the next publish.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:318; praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:851
  - [other, shown] The editor shows Draft and says the setlist is saved as a draft until you publish.
    It does not say the team still sees the earlier published setlist, so the leader cannot tell what the team reads.
    Where: ios/PraiseLineup/Screens/Sunday/LineupEditorScreen.swift:63, 352; ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:232
  - [duplicated-rule, na] keepingPhase sets the phase directly and skips after(), and the keepPublished flag is chosen from the phone's phase at send time.
    Two rules outside the one function decide whether an edit makes a draft.
    Where: ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:44-48; ios/PraiseLineup/Sync/SyncEngine.swift:443
- Shape after: type SetlistPhase.after(_:) with a new case editWaiting and a new event tweaked; a teamSees property reads published or editWaiting. | states none; draft; publishing; published; editWaiting | events edited; tweaked; publishTapped; serverPublished; publishRefused; pulled | home ios/PraiseLineup/Domain/Schedule.swift | removes The keepingPhase branch, the checks for .published that mean the team sees it, and the draft text that hides the team's copy.
- First fix: Send firstPublishedAt with each date the server returns, keep it on Service, and let leaderFollow, pullUnavailable and the editor's draft text read it, as the server's membersSee does.
- Second reader's summary: Confirmed in the app and the server.
  The server keeps members on the last published copy and accepts can't make it and live positions while an edit waits; the leader's phone reads draft.
  The finder undercounts the readers of .published and missed a wrong promise on the Publish button.
- Missed in it: Readers of .published the finder left out: StageShortcut.swift:56 (widget), GroupGettingStarted.swift:51 (Publish step), ScheduleScreen.swift:270 and ChurchStore+Dates.swift:116.
  The Publish button's notify promise and the short draft after a no-op edit belong to this machine too.
- Shape holds: Yes, if the phone learns firstPublishedAt from the server; a phone-only flag fails on a second leader's phone.
  Costs left out: SundayDTO gains a backend field, and leading through editWaiting shows members another setlist; LeaderFollow.target drops songs members lack, so it degrades safely.
- Break risk (finder): Saved raw values must stay readable: add the new case, rename none.
  Older apps ignore an added server field.
  SetlistPhaseTests:49 and :69 and the editor baselines pin today's draft badge and text.
  Leader follow (dd505a9) is new and reads the phase.
- Break risk (second reader): A new SetlistPhase case saved to disk makes an older build fail to decode the whole schedule, since an unknown raw value throws in Service's decoder.
  Matters only for TestFlight downgrades.
  SetlistPhaseTests:35 and :49 and the editor-lineup-editor baselines pin today's badge and words.
- Tests: SetlistPhaseTests has 10 tests on after() and keepPublished.
  None covers leader follow or can't make it after an edit.
  Afterwards unit tests drive edited then pulled and assert teamSees and the follow role.
- For people: A leader's edit no longer stops follow the leader or hides new can't make it notices, and the editor says the team still sees the last published setlist.
- For developers: Today four places test for .published to mean the team sees it, and keepingPhase bypasses after().
  Afterwards one property answers it and SetlistPhaseTests reach every move.
- For agents: One type, SetlistPhase, and one function, after(_:), hold every setlist move; an agent searches teamSees instead of reading RootView, SyncEngine and two screens.
- Direction: {"name": "Server sends firstPublishedAt", "tradeoff": "An added field and a small backend change, but every leader's phone reads the same state, also after a reinstall."}
- Direction: {"name": "Phone remembers the move", "tradeoff": "No server change, but a second leader's phone or a reinstall reads plain draft again."}
- Owner question as the finder asked it: While an edit waits, what should the leader see: Draft as today, or a separate Edited badge saying the team still sees the earlier setlist?
- Second reader's reason: Several faults a leader meets after a Sunday morning edit, and the server already holds the state; one more case keeps every reader on after().
- Overlaps: Leader follow from dd505a9 reads the same phase.
  PLS-399 reads the same store.

## Change 22: Ready marks (the app, row Dates)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Ready marks keyed by song (`ready-marks-per-date`).

What to build:

- Ready marks are kept for each date's song, read from the server's per-date marks (the server already keys marks by lineup song).
  Today one set keyed by song makes old marks show on new setlists.
- The second reader cut the size: Mark ready shows only on charts opened from This Sunday, so most of the migration falls away.

### The audit's records

#### Ready marks keyed by song (`ready-marks-per-date`)

- Area: dates-lineup.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Ready marks).
- Finder: size L, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 4, decision build.
- In one line: The phone keeps one set of ready song ids for every date, corrected only for This Sunday's songs on a pull.
  Marks on other songs never clear, and later dates and parked groups count them.
- What a person meets today: Old ready marks show on new setlists, so counts are wrong each week.
- Values today: ready @ ios/PraiseLineup/Domain/ChurchStore.swift:224; sync.readyMarks @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:389; ParkedGroup.ready @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:14; GroupDate.ready @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:37; outbox .ready(date, song) @ ios/PraiseLineup/Domain/ChurchStore.swift:229
- States today: not ready; ready on This Sunday, sent; ready, queued offline; ready on a song not on This Sunday: kept here only (no name); an old mark left on a song (no name); a parked group's mark counted on every date
- Faults as the second reader left them:
  - [confirmed, a person meets it] refreshMyReady corrects only This Sunday's songs, so marks on last week's songs that are not on This Sunday stay, and the Library shows them ready.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:481-487; ios/PraiseLineup/Screens/Library/LibraryScreen.swift:89
  - [confirmed, a person meets it] Lineup counts each open-group date's progress from the one set, so a later date sharing a song shows it ready before the person marked it there.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:201-204; ios/PraiseLineup/Screens/Groups/LineupScreen.swift:113-116
  - [confirmed, a person meets it] A parked group's dates count the ready set saved at parking against every date the server sends.
    Where: ios/PraiseLineup/Account/AccountModel.swift:237-240
  - [confirmed, a person meets it] The member's Mark ready step reads any mark, so an old one ticks it early, and refreshMyReady clearing marks unticks it later.
    Where: ios/PraiseLineup/Domain/GroupGettingStarted.swift:54
  - [confirmed, a person meets it] Offline, when This Sunday rolls to the next date, its ring counts last week's marks for songs that recur, since refreshMyReady runs only on a pull.
    Where: ios/PraiseLineup/Screens/Sunday/SundayScreen.swift:121; ios/PraiseLineup/Sync/ChurchState+Sync.swift:391, 481-487
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, shown] refreshMyReady corrects only This Sunday's songs, so a song marked last week and not on This Sunday keeps its mark, and the Library shows it ready.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:481-487; ios/PraiseLineup/Screens/Library/LibraryScreen.swift:89
  - [inconsistent, shown] Each date's progress counts the one set of song ids, so a later date that shares a song with This Sunday shows it ready before the person marked it for that date.
    Where: ios/PraiseLineup/Domain/ChurchStore+Groups.swift:204; ios/PraiseLineup/Screens/Groups/LineupScreen.swift:113-116
  - [stale-answer, shown] A parked group's dates count the ready set saved when the group was parked, for every date the server sends, so its ring can show old marks.
    Where: ios/PraiseLineup/Account/AccountModel.swift:237-240
  - [inconsistent, shown] The member's Mark ready step on the group card ticks when any mark exists, an old one too, so the step can read done before the person marked this date.
    Where: ios/PraiseLineup/Domain/GroupGettingStarted.swift:54
- Shape after: type ReadyMarks keyed by date id and song id, each mark a small phase; ReadyMarks.after(_:) takes every event. | states notReady; readyQueued; ready; refused | events marked; unmarked; sent; refused; pulled; dateEnded | home ios/PraiseLineup/Domain/ReadyMarks.swift | removes The one ready song set, refreshMyReady's This Sunday fix, ParkedGroup.ready and the counts worked out in ChurchStore+Groups and AccountModel.
- First fix: Key ready by date id and song id, read This Sunday's marks by its id, and count each date's progress from its own marks; clear marks when their date ends.
- Second reader's summary: The four faults trace in the code, plus one offline.
  Mark ready shows only on charts opened from This Sunday, so every mark is made for one date, and the server already keys marks by lineup song.
  Reading those cuts the size and most of the migration.
- Missed in it: setReady sends only for This Sunday's songs (ChurchStore.swift:229) and Mark ready shows only from This Sunday (SongScreen+Chart.swift:117).
  The server's marks per lineup song already sit in sync.readyMarks (ChurchState+Sync.swift:389), and serverSaysReady reads teammates that way.
- Shape holds: Keying marks by date fixes all five.
  A cheaper shape reads the person's own marks from sync.readyMarks by lineup song id, with queued .ready ops on top, and keeps the set only for the sample church, so synced phones need no migration.
- Break risk (finder): ready is saved on phones as a set of song ids, so it needs a migration, keeping marks for This Sunday only.
  The outbox .ready op already carries the date.
  GroupsTests:191, SyncTests:137 and :147 and ChurchStoreTests:50 pin today's set.
- Break risk (second reader): The saved ready set and ParkedGroup.ready (ChurchStore+Groups.swift:14) need a rule.
  LaunchState readySongs (LaunchState.swift:95) seeds marks by song id for UI tests and pictures.
  SyncTests, GroupsTests and ChurchStoreTests pin today's set.
- Tests: SyncTests:137 and :147, GroupsTests:191, ChurchStoreTests:50 and :85, NotificationTests:131.
  Afterwards unit tests mark a song on two dates and assert each count and the clear when a date ends.
- For people: Old marks stop showing on new setlists.
  The Library badge and every date's ring show only marks for that date, and the group card's step ticks honestly.
- For developers: Today the ready rule lives in six places across five files.
  Afterwards one type owns marks, and unit tests check a mark per date without a pull.
- For agents: One type, ReadyMarks, and one function, after(_:), replace reading ChurchStore, ChurchState+Sync, ChurchStore+Groups, AccountModel and two screens.
- Second reader's reason: Wrong ready counts people see every week; the server already holds marks per date, so reading them is smaller than the finder's L.
- Overlaps: The getting-started-finished finding reads ready for its Mark ready step.
  PLS-399 reads the same store.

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

### The audit's records

#### Who can make a date (`availability-on-a-date`)

- Area: dates-lineup.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Who can make it).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 4, decision build.
- In one line: A person's standing on a date (free, playing, away, can't make it) is derived on each screen from three lists.
  The badge counts differ from the role rows, and the assign sheet and band date page ignore can't make it.
- What a person meets today: The badge and the rows count different people.
- Values today: Service.assignments @ ios/PraiseLineup/Domain/Schedule.swift:93; sync.unavailable @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:503; sync.cantMake @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:499; sync.away @ ios/PraiseLineup/Domain/ChurchStore+Away.swift:64; myAway @ ios/PraiseLineup/Domain/Away.swift:77; away, the can't make it list @ ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:209; marked, the away list @ ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:210
- States today: free; playing; playing and away; playing and can't make it; on the team, no part, can't make it (no name); away, no part; band date page: none of these shown
- Faults as the second reader left them:
  - [confirmed, a person meets it] A leader gives a part to someone else after its player said can't make it. putRoles keeps the SundayUnavailable row, so the badge still counts them while no row shows them.
    Where: ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:169, 236, 254; praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:732-767
  - [confirmed, a person meets it] The assign sheet marks away only: PartsPicker passes no can't make it to RoleRow and AwayLine lists away people, so a leader can hand a part to someone who said no.
    Where: ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:381-382, 454, 470-473; ios/PraiseLineup/Screens/Sunday/AwayDatesSheet.swift:82
  - [confirmed, a person meets it] The band's date page draws RoleRow with neither can't make it nor away, so the same date reads differently on the Schedule and on its own page.
    Where: ios/PraiseLineup/Screens/Sunday/DateScreens.swift:246
  - [confirmed] Precedence and counts are worked out per screen, and the can't make it list sits in a variable named away.
    Where: ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:159-160, 209-210, 311-319; ios/PraiseLineup/Domain/ChurchStore+Away.swift:50-55
  - [confirmed, a person meets it] After the part moves, the person's phone still holds their can't make it, but the Undo button shows only to people with a part, so they cannot take it back.
    Where: ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:270-273; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:233-242
  - [confirmed] A date deleted by a pull leaves its cantMake and unavailable entries behind; removeService clears them, the pull does not.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:346-347, 377-380
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] The badge counts everyone on the server's can't make it list, which takes team members without a part too.
    The role rows mark only people with a part, so the badge can say 2 while one row is marked.
    Where: ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:169, 236, 254; praiselineup-backend/Sources/App/Handlers/ChurchDataRoutes.swift:853-855
  - [inconsistent, shown] The assign sheet warns about away people only.
    A person who said they can't make the date shows as free, so a leader can give them a part with no warning.
    Where: ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:381-382, 470-473; ios/PraiseLineup/Screens/Sunday/AwayDatesSheet.swift:82
  - [inconsistent, shown] The band's date page draws role rows with neither can't make it nor away, so the same date reads differently on the Schedule and on its own page.
    Where: ios/PraiseLineup/Screens/Sunday/DateScreens.swift:246
  - [duplicated-rule, na] The precedence, can't make it before away, and the counts are written at each screen, and the can't make it list is held in a variable named away.
    Where: ios/PraiseLineup/Screens/Sunday/ScheduleScreen.swift:159-160, 209-210, 311-319; ios/PraiseLineup/Domain/ChurchStore+Away.swift:50-55
- Shape after: type Rota value per date: Rota.standing(of:) gives each person one Standing, and Rota.counts gives the badges. | states free; playing; away; cantMake; playingAway; playingCantMake | events assigned; unassigned; markedAway; toldCantMake; tookBack; pulledUnavailable; pulledAway | home ios/PraiseLineup/Domain/Rota.swift | removes The per-screen away and marked lists, awayAssigned and awayPeople, and the cantMake and away flags passed into RoleRow and PartsPicker.
- First fix: Count the can't make it badge from people with a part, and show can't make it in PartsPicker, AwayLine and the band date page's role rows, all through one store function.
- Second reader's summary: All four faults trace in the code.
  The badge and row mismatch has a common route the finder did not name: the leader moves the part after a can't make it, and the server never deletes the notice.
  Team members without a part cannot send one from the phone.
- Missed in it: Moves left out: the leader moving the part (the usual answer to a notice), the server keeping the notice, and the person taking it back with no part. pullUnavailable reads only phone-published dates, which ties this to the setlist finding.
- Shape holds: A Rota value with standing(of:) removes the per-screen precedence and the badge mismatch.
  It does not decide what happens to a notice when the part moves; that needs the owner's answer and maybe a server change to clear or keep the row.
- Break risk (finder): Approved pictures sunday-schedule-away-assign and sunday-schedule-away-leader pin today's badges and chips.
  FirstRunUITests:570 checks the member's button words.
  The server list may hold people without a part.
  No server or saved data change.
- Break risk (second reader): Approved pictures sunday-schedule-away-assign and sunday-schedule-away-leader in four looks, and FirstRunUITests:567-570 on the member's button words.
  Clearing notices on reassign would change the server contract and who gets the leaders' push.
- Tests: AwayDatesTests:127, SyncTests:370 and :403, FirstRunUITests:570 and the schedule baselines.
  Afterwards unit tests assert each person's standing and the badge counts for one date.
- For people: A leader sees the same count on the badge and the rows, and a warning when giving a part to someone who said they can't make it.
- For developers: Today the rule sits in five places across three files.
  Afterwards one Rota function holds precedence and counts, and a unit test checks them without a screen.
- For agents: One type, Rota, and one function, standing(of:), replace reading ScheduleScreen, AwayDatesSheet, DateScreens and two store files to learn who can play.
- Owner question as the finder asked it: Should a team member without a part who says they can't make it count in the date's badge?
  Today the badge counts them and the role rows do not.
- Second reader's reason: Leaders meet three of the faults in normal rota work and one type removes them; settle what a notice means after a reassign first.
- Overlaps: PLS-491 plans a church-wide space; PLS-399 reads the same store.

#### Can't make it answers (`cant-make-it-two-copies`)

- Area: server-data.
  Stands: new.
  My decision: small fix (App needs).
- Finder: size M, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size M, payoff 3, decision first-fix-only.
- In one line: A member's can't make it answer is a server row and a set on one phone.
  The server returns it only to leaders, so a second phone shows it as not given.
- What a person meets today: A member's own answer is missing on a second phone or after a reinstall.
- Values today: SundayUnavailable row @ backend:Sources/App/Models/ChurchDataModels.swift:234; markUnavailable @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:848; unmarkUnavailable @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:878; listUnavailable (leaders only) @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:840; sync.cantMake @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:499; pullUnavailable (leaders only) @ ios/PraiseLineup/Sync/SyncEngine.swift:314
- States today: no answer; can't make it (row on the server); answer queued on this phone only; unnamed: row on the server, this phone shows no answer; unnamed: answer kept after the date moved
- Faults as the second reader left them:
  - [confirmed, a person meets it] A member's own answer is not in GET sundays or /changes, and only leaders can list answers.
    A second phone or a reinstall shows the date as not answered.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:840-844; backend:Sources/App/Handlers/ChurchDataDTOs.swift:196-212; ios/PraiseLineup/Sync/ChurchState+Sync.swift:499
  - [confirmed, a person meets it] Moving a date to another day clears the reminder mark but keeps answers given for the old day, and the reminder still skips those people.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:566-576; backend:Sources/App/Reminders.swift:110
  - [confirmed, a person meets it] pullUnavailable reads only dates the leader's phone holds as published.
    A date with a waiting edit reads draft for a leader, so answers given on it never reach the leader's Schedule.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:318; ios/PraiseLineup/Domain/Schedule.swift:61-62; backend:Sources/App/Handlers/ChurchDataRoutes.swift:851
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] A member's own answer is not in GET sundays or /changes, and only leaders can list answers.
    A second phone or a reinstall shows the date as not answered.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:840-844; ios/PraiseLineup/Sync/SyncEngine.swift:314-315; backend:docs/TECH-SPEC.md:168
  - [stale-answer, shown] Moving a date to another day keeps answers given for the old day, and the reminder still skips those people.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:566-576; backend:Sources/App/Reminders.swift:110
- Shape after: type CantMakeAnswer, none or cantMake per person and date, returned to its owner on every date read and set by mark and unmark. | states none; cantMake | events mark; unmark; dateMoved; dateRemoved | home backend:Sources/App/Handlers/ChurchDataRoutes.swift, beside markUnavailable, with a field on SundayDTO | removes The phone's cantMake set as the source of truth.
  It stays only as the queue of answers not yet sent.
- First fix: Send the caller's own answer as an optional field on each date in GET sundays and /changes, touch the date on mark and unmark, and have the app read that field.
- Second reader's summary: Both faults hold.
  The finder missed a third: a leader's own app skips can't-make lists on dates whose edit waits, because the leader's phase reads draft there, though the server takes answers on them.
  The first fix is sound but does not cover that.
- Missed in it: The leader-side draft skip above.
  An answer stays after its owner leaves the date's team or the group; only the reminder filters by membership.
  The answer has no updated time, so no phone learns of an unmark except by rereading the whole list.
- Shape holds: Returning the caller's own answer on each date fixes the second-phone fault.
  Touching the date bumps it for every reader, so each phone pulls that date again; cheap.
  It does not fix the leader-side skip: the app's filter must also take dates whose first publish is set.
- Break risk (finder): Older apps ignore an optional new field and keep their own set.
  Touching the date makes older phones pull it again, which they already handle.
  No migration.
  The saved contract answers need recording and syncing to the app.
- Break risk (second reader): A new optional SundayDTO field needs the saved contract answers recorded and synced to the app; older apps ignore it.
  No migration.
  Clearing answers on a move changes behaviour people may rely on, so it waits for the owner's answer.
- Tests: Route tests that a member's own answer appears in GET sundays and /changes after mark and goes after unmark.
  An app test that a fresh install shows the answer.
- For people: A member sees their own answer on every phone and after a reinstall, so they stop answering twice.
- For developers: One source holds the answer today split across a row and a phone set.
  Route tests read it in one DTO field.
- For agents: An agent reads one SundayDTO field instead of reconciling a local set with a leaders-only list.
- Owner question as the finder asked it: When a leader moves a date to another day, should can't make it answers given for the old day be cleared?
- Second reader's reason: A field and a touch fix the visible fault without a new type.
  Fix the leader-side filter in the same change.
- Overlaps: PLS-286: an Android app has no local set and needs the answer from the server.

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
- stage-request-stale: turn the Stage Focus on with the app in the background, turn it off, open the app.
  Fix only if it opens in stage mode.
  This needs a device or a simulator that can set a Focus; report the gap if neither can.

### The audit's records

#### Where a forward press lands (`stage-forward-press`)

- Area: stage-notify.
  Stands: earlier candidate, never checked.
  My decision: small fix (Stage fix).
- Finder: size M, payoff 3, confidence medium, decision build.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: Whether a forward tap, swipe or pedal scrolls, turns the page or opens the next song is decided in StageView from scroll offset and layout flags, written twice, and the drummer's scrolling page skips it.
- What a person meets today: On the drummer's scrolling page a tap turns the page before the rest was seen.
- Values today: index and page @ ios/PraiseLineup/Screens/Stage/StageSession.swift:10-11; pageCount @ ios/PraiseLineup/Screens/Stage/StageSession.swift:13; moves @ ios/PraiseLineup/Screens/Stage/StageSession.swift:19; screen @ ios/PraiseLineup/Screens/Stage/StageView.swift:28; chartFrame @ ios/PraiseLineup/Screens/Stage/StageView.swift:29; scrollY @ ios/PraiseLineup/Screens/Stage/StageView.swift:32; drumsPageScrolls @ ios/PraiseLineup/Screens/Stage/StageView.swift:187; singerPageScrolls @ ios/PraiseLineup/Screens/Stage/StageView.swift:191
- States today: chart below the screen: scroll first; chart on screen, more pages: turn; last page: next song; last page of last song: stay; drummer's chart below the screen: turns anyway (no name)
- Faults as the second reader left them:
  - [confirmed] The scroll-before-turn rule sits in two callers, the pedal handler and forward().
    Both call one helper, so the copy is one line each.
    Only StageModeUITests at the largest size reach it.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:109, 233-238, 240-242
  - [confirmed, a person meets it] On the drummer's scrolling page the chart is a screen high under the tempo panel, so its end starts below the screen. scrollThroughChart answers false there, so a tap or pedal turns the page unseen.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:187, 195-196, 234, 413-415; ios/PraiseLineupUITests/StageModeUITests.swift:255-256
  - [needs-a-run, a person meets it] A new song on the drummer's scrolling page may keep the last song's scroll offset, while the singer's page scrolls each new song to its top.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:196, 204-210
- Faults as the finder wrote them (kind, reach):
  - [duplicated-rule, na] The scroll-before-turn rule is written twice, in forward() for taps and swipes and in the pedal handler, and not in StageSession, so only StageModeUITests at the largest text size reaches it.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:109, 233-238, 240-242
  - [missing-move, likely] On the drummer's scrolling page (on its side, or at the largest sizes) a forward tap or pedal turns the page while the chart, a screen high under the tempo panel, still runs below the screen.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:187, 195-196, 240-242, 413-415
  - [inconsistent, likely] A new song on the drummer's scrolling page keeps the last song's scroll offset, while the singer's page opens each new song at its title and details.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:196, 204-210
- Shape after: type StageSession.step(_ move: Move, viewport: Viewport?) -> Step, where Step is scroll(to:), turn, nextSong or stay. | states onDetails; inChart; pageEnd; lastPage; setEnd | events next; previous; nextSong | home ios/PraiseLineup/Screens/Stage/StageSession.swift | removes forward() and the pedal handler's copy of the rule, scrollThroughChart's private reading of three @State values, and the drummer page's missing rule.
- First fix: Give the drummer's scrolling page the singer's scroll position, offset reading and scroll-before-turn, with the scroll to the top on a new song.
- Second reader's summary: The drummer fault holds: its own UI test drags the page to see the chart's end.
  The duplication is small, since both callers share one helper.
  The offset kept between songs on the drummer's page rests on ScrollView behaviour.
  A full step function buys little over the drummer fix.
- Missed in it: The vertical-drag guard is a third singer-only copy of the scrolling-page rule (StageView.swift:436).
  A back press never scrolls up first; the singer's page jumps to the chart's top after turning (207-208).
  A follower's jump resets the singer's scroll too, which is right.
- Shape holds: A pure step moves a three-line decision into StageSession, but scrollY, chartFrame and the screen still come from SwiftUI geometry, which the drummer's page does not measure yet.
  The UI tests remain the only proof of the geometry, so the unit test gains little.
- Break risk (finder): StageModeUITests pins today's moves (pedal and singer at the largest size, drummer on its side); the 24 sunday-stage approved pictures should not change.
  Follow the leader counts session moves, so a scroll must stay no move.
- Break risk (second reader): StageModeUITests.swift:237-268 drags the drummer's page and swipes; a scroll-first rule there changes how many forward presses reach the next page.
  The sunday-stage approved pictures should not change.
  A scroll must never count in StageSession.moves, or followers step out.
- Tests: StageModeUITests (pedal, singer and drummer scrolling cases) and StageSessionTests cover it today.
  The shape allows unit tests of scroll, turn and next song over a viewport, drummer included.
- For people: A drummer on their side or at large text sees the whole chart before a tap turns the page, and each new song opens at its title.
- For developers: Two places in StageView hold the rule, and only a UI test at the largest size reaches it.
  Afterwards one pure function a unit test checks for every layout.
- For agents: One function, StageSession.step, decides every forward and back press; read it and its unit tests instead of three @State values and two closures.
- Second reader's reason: Give the drummer's scrolling page the singer's scroll reading and scroll-first rule.
  A step function over a viewport adds a type for a rule two lines call.
- Overlaps: leader-follow changes what counts as a person's own move in the same StageSession and StageView.

#### Stage run open but not shown (`stage-cover-hidden`)

- Area: stage-notify.
  Stands: leak in built PLS-413.
  My decision: check with a run first (Stage fix).
- Finder: size S, payoff 4, confidence medium, decision build.
  Second reader: verdict cannot-settle, size S, payoff 3, decision first-fix-only.
- In one line: StageRun says playing as soon as a request starts it, whether or not the full-screen cover appeared.
  If a sheet is up, the cover may not show, and the run then silences banners and refuses every Start.
- What a person meets today: Not proven: stage mode may stay hidden behind an open sheet.
- Values today: phase @ ios/PraiseLineup/Screens/Stage/StageSession.swift:105; cover binding @ ios/PraiseLineup/App/RootView.swift:268; holdsStage @ ios/PraiseLineup/Notifications/PushModel.swift:98; holdsStage copy set @ ios/PraiseLineup/App/RootView.swift:277; pending @ ios/PraiseLineup/App/StageShortcut.swift:11; nothingToPlay @ ios/PraiseLineup/App/RootView.swift:44
- States today: closed; playing and on screen; playing but never shown (no name); refused: no songs, with an alert; refused: first run or already playing, silent
- Faults as the second reader left them:
  - [needs-a-run, a person meets it] A widget, Shortcut or Focus request while a sheet is up sets the run playing.
    If the cover cannot show over the sheet, nothing ends the run, and every later Start is refused silently as already playing.
    Where: ios/PraiseLineup/App/RootView.swift:105-109, 150-152, 268; ios/PraiseLineup/Screens/Stage/StageSession.swift:116
  - [needs-a-run, a person meets it] While that run is hidden, holdsStage stays true: no in-app banner shows, and a tapped push never opens because openPush waits for the run to end.
    Where: ios/PraiseLineup/App/RootView.swift:171, 276-279; ios/PraiseLineup/Notifications/PushModel.swift:166
  - [confirmed] Whether stage mode plays is held twice, as the run's phase and as holdsStage, kept in step by one onChange.
    Where: ios/PraiseLineup/App/RootView.swift:276-277; ios/PraiseLineup/Notifications/PushModel.swift:98
  - [needs-a-run, a person meets it] Missed: the No songs to play yet alert is also presented from RootView, so a refused request while a sheet is up may meet the same limit.
    Where: ios/PraiseLineup/App/RootView.swift:80, 151
- Faults as the finder wrote them (kind, reach):
  - [missing-move, likely] A request from the widget, Siri, the Stage Focus or a Start while a sheet is up sets the run playing.
    If SwiftUI cannot show the cover over the sheet, nothing ends the run, and every later Start is refused as already playing, silently.
    Where: ios/PraiseLineup/App/RootView.swift:105-109, 150-152, 268; ios/PraiseLineup/Screens/Stage/StageSession.swift:116
  - [illegal-state, likely] While that run is hidden, holdsStage stays true, so no push shows a banner in the app, and a tapped push never opens because openPush waits for the run to end.
    Where: ios/PraiseLineup/App/RootView.swift:171, 276-279; ios/PraiseLineup/Notifications/PushModel.swift:166
  - [duplicated-rule, na] Whether stage mode plays is held twice: the run's phase and its copy holdsStage, kept in step by one onChange, so PushModel cannot be tested against the run itself.
    Where: ios/PraiseLineup/App/RootView.swift:276-277; ios/PraiseLineup/Notifications/PushModel.swift:98
- Shape after: type StageRun.Phase gains opening(Play) until StageView appears; StageRun.after(_ event) moves it; pushes and Start read isShown. | states closed; opening; playing | events request; coverAppeared; coverGone; lineupChanged; exit | home ios/PraiseLineup/Screens/Stage/StageSession.swift | removes push.holdsStage as a copy, and the silent already-playing refusal for a run whose cover never appeared.
- First fix: Settle it with one StageModeUITests case: a sheet open, then praiselineup://stage.
  If the cover stays hidden, treat a Start while the run plays but StageView never appeared as a retry that shows the cover.
- Second reader's summary: The code path is real: a run counts as playing before its cover shows, and a repeated Start is refused silently.
  Whether SwiftUI fails to show the cover over a sheet is platform behaviour.
  One StageModeUITests case settles it: open a sheet, then open praiselineup://stage.
- Missed in it: The No songs alert from RootView may meet the same presentation limit.
  Only outside requests reach this path: sheets block the Start buttons underneath (Navigation.swift:180-205 sets no background interaction).
  A Live Activity tap during a hidden run is also refused.
- Shape holds: An opening phase removes the silent refusal, but the shape names no move that makes the cover appear.
  A retried request still meets the sheet, so the fix must dismiss the sheet or wait for it.
  PushModel cannot read StageRun, which RootView keeps in @State.
- Break risk (finder): StageSessionTests and the 11 StageModeUITests open stage mode through the launch route and must still pass.
  NotificationTests and StageSessionTests set holdsStage directly.
  No saved data or server contract changes.
- Break risk (second reader): StageSessionTests.swift:104-110 sets holdsStage directly. launchStage and the stage timing (StageSession.requestedAt, StageView.swift:171-176) assume a run is open once start returns.
  StageModeUITests open through the launch route and must still pass.
- Tests: No test covers a request while a sheet is up.
  StageSessionTests could check opening, appeared and a repeated request; one StageModeUITests case settles the platform step.
- For people: A widget, Siri or Focus request made while a sheet is open opens stage mode, and banners and tapped pushes never stay blocked for the rest of the session.
- For developers: Two values say stage mode is open today, the phase and holdsStage.
  Afterwards one phase with an opening step, and a unit test checks a Start that arrives while opening.
- For agents: Read StageRun.Phase and one function for every open, show and close; search opening to find the one path a request takes to the screen.
- Second reader's reason: The person fault rests on one SwiftUI step nobody has run.
  Settle it with one UI case before adding an opening phase; the holdsStage copy alone is tidy-only.
- Overlaps: No open task edits RootView's stage parts or StageSession; PLS-489 leaves stage mode alone.

#### Stage request outlives its Focus (`stage-request-stale`)

- Area: stage-notify.
  Stands: new.
  My decision: check with a run first (Stage fix).
- Finder: size S, payoff 3, confidence low, decision first-fix-only.
  Second reader: verdict cannot-settle, size S, payoff 2, decision first-fix-only.
- In one line: A stage request from a Shortcut, widget or the Stage Focus is one flag kept until a screen is up.
  A Focus request made while the app is not on screen survives the Focus ending and opens stage mode later.
- What a person meets today: Not proven: the app may open in stage mode after the Stage Focus ended.
- Values today: pending @ ios/PraiseLineup/App/StageShortcut.swift:11; isOn @ ios/PraiseLineup/App/StageFocus.swift:19; stageFocusOnTime @ ios/PraiseLineup/App/StageFocus.swift:15; request taken @ ios/PraiseLineup/App/RootView.swift:105-109
- States today: no request; request pending; taken: run started or refused; pending after its Focus ended (no name)
- Faults as the second reader left them:
  - [needs-a-run, a person meets it] A Stage Focus turning on while the app is not on screen sets pending; turning it off clears only isOn.
    Opening the app later may start stage mode, or find a run opened in the background still open.
    Where: ios/PraiseLineup/App/StageFocus.swift:60-65, 92; ios/PraiseLineup/App/RootView.swift:105-109
  - [needs-a-run, a person meets it] Missed: a Focus request on an empty lineup sets the No songs to play yet alert, which may wait in the same way and greet the person after the service.
    Where: ios/PraiseLineup/App/RootView.swift:80-88, 151
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, likely] The Stage Focus turning on while the app is not on screen sets pending.
    Turning off clears only isOn, so a person who opens the app after the service lands in stage mode.
    Where: ios/PraiseLineup/App/StageFocus.swift:60-65, 92; ios/PraiseLineup/App/RootView.swift:105-109
- Shape after: type StageRequest.Pending, none or asked(source, at), with take(focusOn:) -> Bool; a Focus request is withdrawn when the Focus ends. | states none; asked | events asked; focusEnded; taken | home ios/PraiseLineup/App/StageShortcut.swift | removes The bare pending flag and the gap between a Focus ending and the request it made.
- First fix: Mark a request as coming from the Focus and drop it in StageFocusState.turnOff, so a Focus that has ended never opens stage mode.
- Second reader's summary: turnOff leaves pending set, as stated.
  If RootView's onChange runs in the background, the run opens at once and outlives the Focus, which the first fix misses.
  One device run settles it: Focus on with the app in the background, Focus off, open the app.
- Missed in it: A run opened by a Focus has no end when the Focus ends; only the hold exits. pending lives in memory, so a killed app already forgets it.
  The 12-hour staleness applies to isOn at launch only (StageFocus.swift:30-39), never to the request.
- Shape holds: Dropping a Focus request on turnOff covers only a request that waits.
  If SwiftUI takes it in the background, the run is already open and the shape has no Focus-ended move for a running set.
  Whether the Focus should close stage mode is an owner's question.
- Break risk (finder): StageShortcutTests and StageFocusTests read pending and turnOn; StageFocusTests' filter case gains one check.
  No saved data, server contract or approved pictures change.
- Break risk (second reader): StageShortcutTests and StageFocusTests read pending and turnOn.
  StageFocusTests.swift:39 runs the real filter, which already sets StageRequest.shared.pending in the test host app.
  No saved data, server contract or approved pictures change.
- Tests: StageShortcutTests and StageFocusTests cover the two parts apart; none covers Focus on, Focus off, then open.
  A unit test can, with no simulator.
- For people: Opening the app after a service no longer drops the person into stage mode because a Stage Focus came and went while the app was closed.
- For developers: The request and the Focus that made it are two unlinked values today.
  Afterwards one Pending value, and a unit test of Focus on, Focus off, then open.
- For agents: One type, StageRequest.Pending, names where a request came from and when it ends; one unit test reads the whole path.
- Second reader's reason: Rare and unsettled.
  Run the device check first; if the request waits, mark it as the Focus's and drop it in turnOff.
- Overlaps: None; no open task edits StageShortcut.swift or StageFocus.swift.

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

### The audit's records

#### Who leads and who follows (`leader-follow`)

- Area: stage-notify.
  Stands: new.
  My decision: build as one value (Leader follow).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 4, decision build.
- In one line: Follow the leader holds both ends in eight loose values and a role read once.
  A leader reopening stage mode sends the band to song 1, an offline end is never retried, and page turns step followers out.
- What a person meets today: A leader reopening stage mode sends every follower to song 1.
- Values today: role @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:48; following @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:56; live @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:58; latest and sent @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:60-61; sending @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:62; lastApplied @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:63; seenMoves @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:64; moves @ ios/PraiseLineup/Screens/Stage/StageSession.swift:19
- States today: alone: no follow for this run; follower waiting for a first answer; follower following; follower stepped out; leader sending or sent; leader offline, still Leading the team; run ended, server still holds the place (no name); two leaders sending (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] A leader's run sends its place when StageView appears (initial: true), and every run opens on song 1. A leader reopening stage mode, or a second leader opening it, moves every following teammate to song 1. Where: ios/PraiseLineup/Screens/Stage/StageView.swift:129-131; ios/PraiseLineup/App/RootView.swift:147, 150, 166
  - [confirmed, a person meets it] The set's end is one DELETE with try?.
    Offline, or with the app stopped, the place stays: the server keeps no expiry, so teammates keep Following and a run opened within 4 hours jumps there.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:36, 53, 155-164; backend commit d053427 deleteLive
  - [confirmed, a person meets it] Any page turn of a follower's own steps them out, though each phone fits its own pages.
    The code does this, but TECH-SPEC and the type's own comment state it as the rule, so it is an owner's choice.
    Where: ios/PraiseLineup/Screens/Stage/StageSession.swift:42, 47; ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:42, 125, 131; docs/TECH-SPEC.md:252
  - [confirmed, a person meets it] Leading the team is set on the first accepted send and never cleared, so an offline leader sees it in place of Offline ready, against the pill's own comment that it shows turns that reach the team.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:96, 98-99; ios/PraiseLineup/Screens/Stage/StageView.swift:288-289, 305-311
  - [does-not-hold, a person meets it] A follower whose reads fail keeps Following the leader.
    This is not a defect: a test pins it as the design, so a short network drop does not flicker the pill.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:127; ios/PraiseLineupTests/Screens/LeaderFollowTests.swift:154-156
  - [confirmed, a person meets it] Leading is the group role read at run start.
    Two leaders both send and the last turn wins, as documented.
    Either leader's exit clears the place for both until the other turns again, which is not documented.
    Where: ios/PraiseLineup/App/RootView.swift:166; ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:155-164; docs/TECH-SPEC.md:252
  - [needs-a-run, a person meets it] A leader who leaves and reopens quickly runs two LeaderFollow objects.
    The old DELETE is not ordered after the new first PUT; if it lands last, followers lose the leader until the next turn.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:155-164; ios/PraiseLineup/App/RootView.swift:153
  - [confirmed, a person meets it] Missed: the step-out check runs before the read, even with no leader live.
    A teammate who looks ahead before the leader starts is stepped out and sees Rejoin, never followed.
    A test pins it.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:125; ios/PraiseLineupTests/Screens/LeaderFollowTests.swift:161-165
  - [confirmed, a person meets it] Missed: a leader's edit returns a published setlist to draft on their phone, and a run then gets no LeaderFollow, so that leader leads nobody.
    The server takes a position for an edited setlist.
    Where: ios/PraiseLineup/App/RootView.swift:164; ios/PraiseLineup/Domain/Schedule.swift:55; backend commit d053427 message
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] Every leader's run sends its place as it opens, and a run always opens on song 1. A leader who leaves and reopens stage mode, or a second leader who opens it, moves every following teammate to song 1. Where: ios/PraiseLineup/Screens/Stage/StageView.swift:129-131; ios/PraiseLineup/App/RootView.swift:147, 150, 166
  - [missing-move, shown] The set's end is one DELETE whose failure is dropped.
    A leader who leaves offline, or whose app stops, leaves the place on the server: teammates keep Following the leader, and a run opened within 4 hours jumps there.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:36, 53, 155-164
  - [inconsistent, shown] Any page turn of a follower's own steps them out, though each phone fits its own pages.
    A follower whose song runs to more pages than the leader's must turn them and stops following until Rejoin.
    A scroll at large text does not count.
    Where: ios/PraiseLineup/Screens/Stage/StageSession.swift:42, 47; ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:125, 131; ios/PraiseLineup/Screens/Stage/StageView.swift:240-242
  - [inconsistent, shown] Leading the team is set on the first accepted send and never cleared, so it stays after the network drops or the server refuses.
    A follower whose reads fail keeps Following the leader while nothing arrives.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:96, 98-101, 127
  - [illegal-state, shown] Who leads is the group role read when the run starts, not a choice.
    Two leaders in stage mode both send and the last turn wins, and either leader's exit ends the set for the other.
    Where: ios/PraiseLineup/App/RootView.swift:166; ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:155-164; docs/TECH-SPEC.md:252
  - [stale-answer, likely] A leader who leaves and reopens quickly runs two LeaderFollow objects.
    The old one's DELETE is not ordered after the new one's first PUT, so the server can end with no place and teammates lose the leader.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:92, 161-164; ios/PraiseLineup/App/RootView.swift:153
- Shape after: type FollowState, a value with after(_ event, now:) -> [FollowEffect]; LeaderFollow only runs the effects: send, read, end, jump. | states alone; listening; following; steppedOut; leaderGone; leading; leadingOffline; ending | events turned; sendAccepted; sendFailed; sendRefused; read; readFailed; ownMove; rejoin; runEnded; endAccepted | home ios/PraiseLineup/Screens/Stage/LeaderFollow.swift | removes The following, live, sent, lastApplied and seenMoves flags, the two moves checks in pollOnce, the send on opening in StageView and the once-only end.
- First fix: Send a leader's place only on a real turn (moves changed), never on opening; keep a failed end and retry it when the network returns or the next run starts; clear live when a send or read fails.
- Second reader's summary: The machine is real and the reopening and stale-end faults are shown in code.
  Two faults are documented choices, not defects: stepping out on any turn and a follower keeping its pill offline, which a test pins.
  I found two more faults the finder missed.
- Missed in it: The finder left out the published-only guard in RootView (a leader who edited the setlist, or whose publish waits, never leads) and the stepped-out-before-any-leader state.
  A killed app sends no end at all.
  The role is fixed for the run.
- Shape holds: One value fixes reopening, the pills and early step-out.
  It cannot fix the end or the DELETE-after-PUT race while LeaderFollow lives per run: those need one owner per date that outlives runs, and a killed app needs a server expiry or heartbeat.
  The published guard sits outside it.
- Break risk (finder): LeaderFollowTests pins today's rules (a failed read keeps live, a page turn steps out) and changes with the owner's answers.
  The live route stays unless a leader claim is chosen.
  No saved data; stage pictures show no pill.
- Break risk (second reader): LeaderFollowTests.swift:156 and 161-165 pin today's rules; TECH-SPEC.md:252 and PRD 6.3 state them.
  A heartbeat or leader claim changes the backend sunday-live contract, and older apps that only PUT on turns and DELETE on exit must still work.
  No UI test covers the pills.
- Tests: LeaderFollowTests (12 cases) and the sunday-live contract cover it; no UI test does.
  The shape allows unit tests for reopening, an offline end, a page turn inside the leader's song and two leaders.
- For people: A leader reopening stage mode no longer sends the band to song 1. Teammates stop seeing Following after the leader left, and a follower with more pages keeps following.
- For developers: Eight loose values across LeaderFollow, StageView and RootView hold the rules today.
  Afterwards one after(_:) holds them, and a unit test reaches each without network or timing.
- For agents: Read FollowState and its after(_:) instead of three files.
  Every rule, reopening and two leaders included, is a unit test with no simulator or server.
- Direction: {"name": "App-side machine, role rule kept", "tradeoff": "Fixes reopening, the end and the pills in the app alone, with no server change.
  Two leaders still overwrite each other, as the tech spec says today."}
- Direction: {"name": "Server-held leader claim", "tradeoff": "The live route records who leads, so a second leader follows.
  Needs a backend change and a plan for older app versions."}
- Owner question as the finder asked it: When a follower turns a page inside the leader's song, should they keep following, with only another song stepping out?
  And should every leader lead on opening stage mode, or only after a tap such as Lead the team?
- Second reader's reason: Reopening sends the band to song 1 and an edited setlist silences the leader, both shown in code.
  The owner must first answer the step-out and who-leads questions.
- Overlaps: PLS-489 plans the backing band and leaves stage mode without one. stage-forward-press changes the same press path in StageView and StageSession.

#### Follow the leader live link (`leader-live-end`)

- Area: sync-store.
  Stands: new.
  My decision: fold (Leader follow).
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: A leader's live position ends with one delete that is never retried.
  Ending offline, or a quick restart, leaves the server with a position that teammates follow for up to four hours.
- What a person meets today: A set's end sent offline is lost, so a later run jumps to the old place.
- Values today: latest, sent, sending @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:60-62; following, live @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:56-58; freshFor @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:53; end() swallows errors @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:36; stop() detached end @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:155-165
- States today: not live; leader sending; leader live; leader offline, retrying; ended, delete lost (no name); follower following; follower stepped out
- Faults as the second reader left them:
  - [confirmed, a person meets it] Ending stage mode offline loses the delete for good; for up to four hours a teammate opening that date's stage mode is moved to the leader's old song and page.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:36, 53, 155-165
  - [needs-a-run, a person meets it] A leader who closes and reopens stage mode quickly can have the old run's delete land after the new run's first send, so teammates see no leader until the next turn.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:88-106, 155-165
- Faults as the finder wrote them (kind, reach):
  - [missing-move, likely] When the leader closes stage mode offline, the delete fails silently and is never retried.
    For four hours a teammate who opens stage mode on that date is moved to the leader's old song and page.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:36; ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:161-164; ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:75
  - [stale-answer, likely] A leader who closes and reopens stage mode quickly can have the old run's delete arrive after the new run's first send, so teammates see no leader until the leader turns a page.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:155-164; ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:88-91
- Shape after: type LiveLink state in LeaderFollow.swift: idle, sending, live, ending; after(_:) answers send, retry or delete, and an end retries like a send. | states idle; sending; live; ending | events moved; sent; offline; refused; stopped; ended | home ios/PraiseLineup/Screens/Stage/LeaderFollow.swift | removes The detached end task, the swallowed delete error, and the order between an old end and a new send left to chance.
- First fix: Retry the delete while offline, as a send is retried, and cancel a pending end when a new run on the same date starts sending.
- Second reader's summary: Fault 1 traces on the phone: end() swallows every error and nothing retries; that the server keeps the position rests on its unread route.
  Fault 2 depends on request order.
  The proposed shape cannot fix either inside one run.
- Missed in it: A leader's live flag stays true after sends start failing.
  The test double's end() cannot fail (LeaderFollowTests.swift:33), so no test covers a lost end.
- Shape holds: A LeaderFollow lives for one run (RootView.swift:161-167), so a retry, or cancelling an old end, needs an owner that outlives the run: a queued change that a new run on the date removes, or a server that ends stale runs.
- Break risk (finder): ios/PraiseLineupTests/Screens/LeaderFollowTests.swift pins sends, offline retry, polling and, at :147-169, that a follower stays live offline, which was chosen.
  The server's live route was not read.
  The stage part of this audit reads the same file.
- Break risk (second reader): LeaderFollowTests.swift:135 pins an end after a pending send; :147 pins a follower staying live offline.
  A queued end is a new saved outbox case.
  The stage part of this audit reads the same file.
- Tests: ios/PraiseLineupTests/Screens/LeaderFollowTests.swift covers send, retry, poll, step out, rejoin and an end after a pending send (:135).
  Nothing covers a failed end or an end racing a new run; the shape allows both.
- For people: A teammate opening stage mode is not moved to a song the leader left earlier, and a quick restart keeps teammates following.
- For developers: The leader's link becomes one value with named moves in place of three optionals and a detached task; a unit test can order an end and a send.
- For agents: One type and one function to read for the leader's side; the end-versus-send order is testable without a simulator.
- Direction: {"name": "Retry the end on the phone", "tradeoff": "App only; a phone that never comes back online still leaves the position for four hours."}
- Direction: {"name": "Server ends a stale run", "tradeoff": "Covers a lost phone too, but needs a server change and an id for each run."}
- Second reader's reason: Queue the end like any change so it survives offline and a relaunch, removed by a new run on that date; small, no server change.
- Overlaps: The stage part of this audit reads StageView.swift and the follower side of this file.

#### Follow the leader position age (`live-position-freshness`)

- Area: server-data.
  Stands: new.
  My decision: fold (Leader follow).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 2, decision first-fix-only.
- In one line: The server keeps a leader's position until the leader stops.
  Only the app decides a position older than 4 hours is stale.
- What a person meets today: The server keeps an old position with no end.
- Values today: SundayLive.updatedAt @ backend:Sources/App/Models/ChurchDataModels.swift:229; putLive upsert @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:907; deleteLive @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:917; freshFor @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:53
- States today: nobody leading (no row); leading (fresh row); stale row (older than 4 hours, app side only); unnamed: row left by a leader app closed offline
- Faults as the second reader left them:
  - [confirmed] The 4-hour freshness rule lives only in the app, so another client would have to copy it to give the same answer.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:53, :75; backend:Sources/App/Handlers/ChurchDataRoutes.swift:888-895; backend:docs/TECH-SPEC.md:240
- Faults as the finder wrote them (kind, reach):
  - [duplicated-rule, na] The 4-hour freshness rule lives only in the app, so an Android app would have to copy it to give the same answer.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:53,75; backend:docs/TECH-SPEC.md:240; backend:Sources/App/Handlers/ChurchDataRoutes.swift:888-895
- Shape after: type getLive answers none for a row older than 4 hours, so the server holds the freshness rule. | states none; leading | events put; stop; expire | home backend:Sources/App/Handlers/ChurchDataRoutes.swift, in getLive | removes The app's check as the only guard.
  It can stay as a second check.
- First fix: GET live answers 404 for a row whose updatedAt is older than 4 hours, the answer it gives when nobody leads.
- Second reader's summary: The 4-hour rule is only in the app; the server answers any row.
  No person meets a fault today.
  Moving the rule helps a second client only if the app's copy then goes, since there is one server.
- Missed in it: A leader demoted mid-service cannot clear their own row; another leader can.
  Two leaders on one date overwrite each other and either one's stop clears both, as the spec says.
- Shape holds: A 404 for a row older than 4 hours puts the rule on the server.
  If the app keeps its check, the rule is in two places again; drop the app's copy once the server ships.
- Break risk (finder): Older apps already read 404 as nobody leading and already drop old rows, so they see the same thing.
  No migration.
  LiveFollowTests need a case for an old row.
- Break risk (second reader): Older apps already read 404 as nobody leading and drop old rows, so they see no change.
  LiveFollowTests and LeaderFollowTests need an old-row case.
  No migration.
- Tests: LiveFollowTests and the app's LeaderFollowTests cover today's rule.
  Add a route test that an old row answers 404.
- For people: none
- For developers: The rule lives in one place on the server and a route test reaches it.
- For agents: An agent and the Android app read freshness from the server's answer.
- Second reader's reason: Cheap and safe, and the planned Android app gets one answer.
  Nobody using the app gains today.
- Overlaps: PLS-286: an Android app would otherwise copy the 4-hour rule.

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

### The audit's records

#### Engines that miss a system stop (`engine-run-state`)

- Area: practice-audio.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Audio run).
- Finder: size M, payoff 4, confidence medium, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 4, decision build.
- In one line: No code observes iOS interruptions.
  After a call, the click, Play along recording, tuner and key finder keep showing as running while silent or deaf; only the pad resumes.
  Five engines handle a system stop five ways.
- What a person meets today: After a call the click can show as running while silent.
  It needs a run on a phone.
- Values today: MetronomeEngine.isPlaying @ ios/PraiseLineup/PracticeAudio/MetronomeEngine.swift:101; MetronomeEngine.state @ ios/PraiseLineup/PracticeAudio/MetronomeEngine.swift:103; AudioPlayer.isPlaying @ ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:16; PadEngine.key @ ios/PraiseLineup/PracticeAudio/PadEngine.swift:23; Tuner.status @ ios/PraiseLineup/PracticeAudio/Tuner.swift:89; KeyDetection.state @ ios/PraiseLineup/KeyFinder/KeyDetection.swift:24; PlaybackSession.holders and listeners @ ios/PraiseLineup/PracticeAudio/PlaybackSession.swift:34; the engine's own isRunning @ ios/PraiseLineup/PracticeAudio/ClickPlayer.swift:130
- States today: stopped; running; flag running, engine stopped by iOS (no name); pad on, engine stopped, awaiting resume hint; tuner listening by status, no input (no name); session holders kept, session ended by iOS (no name)
- Faults as the second reader left them:
  - [needs-a-run, a person meets it] After a call the click keeps Stop and its beat lights go dark: isPlaying stays true, the 10 Hz scheduler finds no render time.
    Only a configuration change restarts it; whether a call posts one is unverified.
    Where: ios/PraiseLineup/PracticeAudio/MetronomeEngine.swift:163-164, 230-240; ios/PraiseLineup/PracticeAudio/ClickPlayer.swift:130
  - [needs-a-run, a person meets it] After a call the recording shows Pause with its time frozen at pausedAt.
    A seek or loop change runs restart, whose playAudio failure is ignored.
    Pause then Play recovers.
    Where: ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:62-66, 82-95, 184-188, 236-246
  - [needs-a-run, a person meets it] After a call the tuner keeps its last reading: no buffers reach ingest, so no quiet windows clear it.
    Status stays listening until the person switches tools.
    Where: ios/PraiseLineup/PracticeAudio/Tuner.swift:121-145, 200-205; ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:38-46
  - [needs-a-run, a person meets it] After a call the key finder's seconds stop; below ten Show the key stays disabled and the 45-second end never comes.
    Cancel still works.
    Where: ios/PraiseLineup/KeyFinder/KeyDetection.swift:73-80
  - [confirmed] PlaybackSession has no interrupted state and keeps every holder after iOS ends the session; the tech spec says interruptions are outside it.
    Where: ios/PraiseLineup/PracticeAudio/PlaybackSession.swift:4-11, 46-49; docs/TECH-SPEC.md:214
  - [confirmed] One system stop is handled four different ways across five engines: click and recording restart on configuration change, the pad also on the resume hint and the next song, tuner and key finder not at all.
    Where: ios/PraiseLineup/PracticeAudio/MetronomeEngine.swift:126-128, 237-258; ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:63-65, 82-95; ios/PraiseLineup/PracticeAudio/PadEngine.swift:53-61, 85, 247-256
  - [needs-a-run, a person meets it] When a listen opens the record category under a recording still playing, the recording's configuration-change handler restarts its engine under that category.
    If it starts, the place moves on unheard; if not, Play shows.
    Where: ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:82-95; ios/PraiseLineup/PracticeAudio/PlaybackSession.swift:66-69
- Faults as the finder wrote them (kind, reach):
  - [missing-move, likely] After a call the click keeps its Stop button and stays silent; only a route change restarts it, and a call does not post one.
    The beat lights go dark because a stopped engine has no render time.
    Where: ios/PraiseLineup/PracticeAudio/MetronomeEngine.swift:237-240; ios/PraiseLineup/PracticeAudio/ClickPlayer.swift:130
  - [illegal-state, likely] After a call the Play along recording keeps showing Pause while silent and its time stops moving.
    A seek or loop change then restarts a node on a stopped engine and ignores the failure.
    The person must tap Pause, then Play.
    Where: ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:62-66, 82-95, 184-188
  - [missing-move, likely] After a call the tuner keeps showing its last reading, or Play a string, with no input, and never listens again until the person switches to another tool and back.
    Where: ios/PraiseLineup/PracticeAudio/Tuner.swift:121-145; ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:38-46
  - [missing-move, likely] After a call the key finder's seconds stop counting.
    Under ten seconds Show the key stays disabled and the 45-second end never comes; only Cancel leaves.
    Where: ios/PraiseLineup/KeyFinder/KeyDetection.swift:73-80
  - [illegal-state, na] PlaybackSession keeps its holders and reads playing after iOS ended the session.
    It has no interrupted state, and the tech spec says interruptions are outside it.
    Where: ios/PraiseLineup/PracticeAudio/PlaybackSession.swift:4-11, 46-49; docs/TECH-SPEC.md:214
  - [duplicated-rule, na] One system stop is handled five ways: the click resumes on a route change, the recording restarts or pauses, the pad also resumes on iOS's hint and the next song, and the tuner and key finder do nothing.
    Where: ios/PraiseLineup/PracticeAudio/MetronomeEngine.swift:237-258; ios/PraiseLineup/PracticeAudio/AudioPlayer.swift:82-95; ios/PraiseLineup/PracticeAudio/PadEngine.swift:53-61, 85, 247-256
- Shape after: type AudioRun, a value each engine holds, with AudioRun.after(_:) for every move; PlaybackSession observes interruptions once and sends each holder and listener its event. | states stopped; starting; running; suspended; failed | events start; started; startFailed; stop; systemStopped; systemResumed(shouldResume); routeChanged | home ios/PraiseLineup/PracticeAudio/AudioRun.swift | removes MetronomeEngine.isPlaying beside ClickState, AudioPlayer.isPlaying, three configuration-change handlers and the pad's own resume-hint observer; AudioSessionState gains interrupted.
- First fix: PlaybackSession observes the interruption notification once and, when one begins, stops the click, pauses the recording and ends any listen, so each screen shows stopped after a call.
  The pad keeps its resume.
- Second reader's summary: No code observes iOS interruptions; only configuration changes and the pad's resume hint restart an engine.
  The four person-facing faults all rest on iOS stopping an engine on a call without a configuration change, which no one has run.
  One phone call on a device with each tool running settles them.
- Missed in it: A media services reset is handled nowhere.
  The click's scheduler and the recording's position timer keep firing on a stopped engine.
  A listen under a playing recording restarts the recording's engine under the record category (needs a run).
  SilentAudioEngine never stops, so no UI test reaches any of this.
- Shape holds: AudioRun plus one interruption observer removes the duplicated rule and lets unit tests post interruption began and ended.
  The first fix must also restart the tuner when the interruption ends, or it trades a frozen reading for Not listening with no way back but a tool switch.
- Break risk (finder): AudioPlayerTests pins the configuration-change resume, PadTests the pad's resume, PlaybackSessionTests exact session call logs.
  Silent launches never see interruptions, so UI tests cannot reach it.
  Stage mode's pad follow and click restart read these flags.
  No saved data or server contract.
- Break risk (second reader): PadTests and AudioPlayerTests pin today's restart paths; PlaybackSessionTests pin exact session call logs.
  StageView reads pad.isOn and isPlaying(for:).
  AccessibilityAuditTests and AppStoreScreenshots also open Tools.
  No saved data or server contract.
  PLS-489 and PLS-490 must join the same events.
- Tests: Today: PlaybackSessionTests, AudioPlayerTests (engine stopped then resumed), PadTests, ClickStateTests; nothing covers an interruption.
  Afterwards: AudioRunTests for each move, and PlaybackSession tests that inject interruption began and ended and read every holder.
- For people: After a call, Siri or an alarm, the click, recording, tuner and key finder no longer pretend to run; each shows stopped, or resumes where iOS allows it.
- For developers: Five engines and three observers hold the rule today.
  One AudioRun.after and one interruption observer replace them; a unit test sends systemStopped and reads each engine's state.
- For agents: An agent reads AudioRun.after and PlaybackSession's one observer instead of five engines; searching AudioRun finds every audio user, and new audio users join the same way.
- Direction: {"name": "One AudioRun per engine, fed by PlaybackSession", "tradeoff": "Every audio user, today's five and the planned backing band and vocal removal, follows one rule; five engine files and their tests change."}
- Direction: {"name": "PlaybackSession alone gains interrupted", "tradeoff": "Smallest: screens become truthful after a call, but each engine keeps its own running flag and its own resume code."}
- Owner question as the finder asked it: When a call ends and iOS says the app may resume, should the click and the Play along recording carry on by themselves, as the pad does now (recommended), or stay stopped until tapped?
- Second reader's reason: Five engines and two planned ones need one rule.
  Build it with a device run of a call before and after, since every person-facing fault rests on unrun iOS behaviour.
- Overlaps: PLS-489 (backing band) and PLS-490 (vocal removal) add audio users that must take the same events; PLS-488 edits MetronomeTool, which reads isPlaying(for:).

#### When the tuner listens (`tuner-lifecycle`)

- Area: practice-audio.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Audio run).
- Finder: size M, payoff 4, confidence medium, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 3, decision build.
- In one line: The tuner listens between a segment change and a disappear in Tools, with no wanted value.
  A return to Tools leaves it deaf, the background leaves the microphone open, and a stop during the permission wait is lost.
- What a person meets today: Back on the Tuner it may not listen, and the microphone can stay open.
- Values today: ToolsScreen.segment @ ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:14; ToolsScreen.tuner @ ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:15; unstructured start Task @ ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:42; Tuner.status @ ios/PraiseLineup/PracticeAudio/Tuner.swift:89; PlaybackSession.listeners @ ios/PraiseLineup/PracticeAudio/PlaybackSession.swift:35; KeyDetection.state set to listening before permission @ ios/PraiseLineup/KeyFinder/KeyDetection.swift:49; UIBackgroundModes audio @ ios/Info.plist:107
- States today: idle; asking (still reads idle); listening; denied; unavailable; Tuner page shown, idle after a return (no name); listening in the background (no name); key finder asking, shown as Listening
- Faults as the second reader left them:
  - [needs-a-run, a person meets it] On iPhone, leaving the Tuner tab or covering it with stage mode stops the tuner; on return it shows Not listening unless onChange's initial action runs again on reappear, which is unverified SwiftUI behaviour.
    Where: ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:38-47; ios/PraiseLineup/App/Shell.swift:71; ios/PraiseLineup/App/RootView.swift:268
  - [needs-a-run, a person meets it] Nothing stops a listen when the app goes to the background; with the audio background mode the microphone may stay open until the person returns and leaves Tools.
    Where: ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:38-47; ios/Info.plist:107-110
  - [cannot-happen-today] Tuner.start sets no state before the permission wait, so a stop then is lost and start listens anyway.
    The system alert blocks every touch that sends a stop, so no path reaches it today.
    Where: ios/PraiseLineup/PracticeAudio/Tuner.swift:121-125, 169-171; ios/PraiseLineup/KeyFinder/KeyDetection.swift:49-51
  - [confirmed, a person meets it] The key finder sets listening before the permission question, so the sheet shows Listening, 0 seconds, Show the key and Cancel under the alert.
    Where: ios/PraiseLineup/KeyFinder/KeyDetection.swift:49-50; ios/PraiseLineup/KeyFinder/KeyDetectionSheet.swift:22, 57-67
- Faults as the finder wrote them (kind, reach):
  - [missing-move, likely] Leave Tools on the Tuner page and come back, or close stage mode over it: onDisappear stopped the tuner, and the only start runs on a segment change, so the page says Not listening until the person switches tools.
    Where: ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:38-47; ios/PraiseLineup/App/RootView.swift:268
  - [missing-move, likely] Nothing ends a listen when the app goes to the background.
    With the audio background mode the tuner's microphone can stay open, with iOS's recording dot, until the person returns and leaves Tools; the key finder stops at 45 seconds.
    Where: ios/PraiseLineup/Screens/Tools/ToolsScreen.swift:11, 47; ios/Info.plist:107-110
  - [duplicated-rule, unknown] Tuner.start sets no state before awaiting permission, so a stop in that wait finds idle and returns, and start then listens with no page; the session stays recording.
    KeyDetection checks after the same wait; the rules disagree.
    Where: ios/PraiseLineup/PracticeAudio/Tuner.swift:121-125, 169-171; ios/PraiseLineup/KeyFinder/KeyDetection.swift:49-51
  - [illegal-state, shown] The key finder sets Listening before the permission question, so the sheet shows Listening, 0 seconds and Cancel under the question.
    The earlier lead holds.
    Where: ios/PraiseLineup/KeyFinder/KeyDetection.swift:49-50; ios/PraiseLineup/KeyFinder/KeyDetectionSheet.swift:22, 57-67
- Shape after: type ListenPhase, one value in Tuner and KeyDetection, with ListenPhase.after(_:) for every move; ToolsScreen sends wanted true or false from segment, appearance and scene phase. | states off; asking; listening; suspended; denied; unavailable | events want; unwant; granted; refused; started; failed; systemStopped; systemResumed | home ios/PraiseLineup/PracticeAudio/ListenPhase.swift | removes The unstructured start Task, the segment-only start, Tuner's status guard that loses a stop, and KeyDetection's use of listening for asking.
- First fix: Tuner.start returns after the permission wait unless still wanted, and ToolsScreen starts the tuner on appear and stops it when the scene leaves active, whenever the Tuner page shows.
- Second reader's summary: The tuner starts only from onChange(of: segment, initial: true) and stops on disappear; nothing reads scene phase.
  The return-to-Tools fault is iPhone only, since the iPad rebuilds Tools on the metronome, and rests on whether initial fires again on reappear.
  The stop-during-ask race cannot be reached by touch.
- Missed in it: Tuner and KeyDetection call startListening even in a silent launch, though AudioOutput says a silent launch never sets the session (Tuner.swift:125, KeyDetection.swift:52, AudioOutput.swift:15-16).
  Opening the tuner stops every owner's click with stop(), not only the Tools click (ToolsScreen.swift:40).
- Shape holds: ListenPhase removes the faults if want and unwant come from segment, appearance and scene phase.
  The first fix as written breaks the first Allow: the permission alert makes the scene inactive, so stopping on leaving active plus returning when unwanted leaves the tuner deaf.
  Stop on background and start again on active.
- Break risk (finder): TunerUITests and MicrophoneListenUITests pin the start on the segment tap and the denied banner; approved tuner pictures use the demo reading and should not move.
  TunerTests use markListeningForTests.
  KeyDetectionSheet switches on KeyDetection.State, so an asking case touches it.
  No saved data.
- Break risk (second reader): TunerUITests answers the permission alert and expects the denied banner, which a scene-phase stop could race.
  TunerTests use markListeningForTests.
  KeyDetectionSheet switches on KeyDetection.State, so an asking case touches it.
  The approved tuner pictures use the demo reading.
- Tests: Today: TunerTests (readings, tap thread), KeyFinderTests, TunerUITests (asks on open, denied), MicrophoneListenUITests (opt-in).
  Afterwards: ListenPhaseTests for a stop while asking, a return to Tools, background and foreground.
- For people: Coming back to the Tuner, it listens again; leaving the app closes the microphone; the key finder no longer says Listening under the permission question.
- For developers: Listen rules sit in ToolsScreen, Tuner and KeyDetection; one ListenPhase.after holds them, and a unit test drives want, unwant and granted in any order without a microphone.
- For agents: One type, ListenPhase, and one function answer when the microphone is open, for both microphone users; unit tests check it instead of MicrophoneListenUITests, which skip by default.
- Second reader's reason: One confirmed cosmetic fault and two needing a run; worth building with engine-run-state by one builder, since both add the same system events.
- Overlaps: engine-run-state adds the systemStopped and systemResumed events this shape takes; one builder should take both.
  No open task edits ToolsScreen's tuner lines.

## Change 27: Tools click (the app, row Stage)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: Which song the Tools click plays (`tools-metronome-song`).

What to build:

- The Tools metronome holds the loaded song by id, never by its position, and restarts a playing click when the shown song's id, tempo or time changes, as stage mode does.
  The mode is a named value, not the segment's English label.
- Read PLS-488's merged code first (it changed what Save for team writes there).

### The audit's records

#### Which song the Tools click plays (`tools-metronome-song`)

- Area: practice-audio.
  Stands: new.
  My decision: build as one value (Tools click).
- Finder: size S, payoff 3, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision build.
- In one line: Tools' This Sunday metronome holds the song by its position in the lineup.
  When a sync changes the lineup, the panel can show another song or none highlighted while the click keeps the old tempo.
- What a person meets today: The Tools click can play a song other than the one shown.
- Values today: mode as the segment's label string @ ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:8; index @ ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:9; freeBpm and freeTime @ ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:10; clicking from ClickState @ ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:14; song falls back to the first @ ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:18; store.lineup @ ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:11
- States today: This Sunday, song at index, stopped or clicking; Free, stopped or clicking; index past the end: first song shown, none highlighted (no name); This Sunday with no songs: Free panel shown (no name); clicking at a tempo the panel no longer shows (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] A sync that removes, reorders or retimes This Sunday's songs while the Tools click plays: the panel shows the new song or tempo at that index, the click keeps the old.
    Stage mode restarts on both.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:18, 30, 86-95; ios/PraiseLineup/Screens/Stage/StageView.swift:120-125
  - [confirmed, a person meets it] When the lineup shrinks past the index, the panel shows the first song, no row is highlighted, Next is gone and Prev steps through indexes that still show the first song.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:18, 34, 55
  - [confirmed, a person meets it] With no songs on This Sunday, the This Sunday segment shows the Free tempo panel and time picker above an empty song card, and Start plays the free tempo.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:27, 36-44, 49-57, 103-108
  - [confirmed] The mode is the English segment label, written at three places and compared at one, so the two modes have no name to search or test.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:8, 19, 23
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, shown] A sync or a leader's edit that removes or reorders This Sunday's songs while the Tools click plays: the panel shows the song now at that index, but the click keeps the old song's tempo and time.
    Stage mode follows such a change.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:18, 86-95; ios/PraiseLineup/Screens/Stage/StageView.swift:120-125
  - [illegal-state, shown] When the lineup shrinks past the index, the panel shows the first song while no row is highlighted, Next is gone, and Prev steps through indexes that still show the first song.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:18, 34, 55
  - [inconsistent, shown] With no songs on This Sunday, the This Sunday segment shows the Free tempo panel and Start plays the free tempo, a state with no name.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:27, 36-44, 103-108
  - [other, na] The mode is held as the segment's English label and compared as a string in three places, so the two modes have no name to search for or test.
    Where: ios/PraiseLineup/Screens/Tools/MetronomeTool.swift:8, 19, 23
- Shape after: type MetronomeWalk, a value holding lineup(songID) or free(bpm, time), with after(_:) returning the new walk and the click command to send. | states lineup(songID); lineupEmpty; free(bpm, time) | events chose(mode); load(songID); previous; next; lineupChanged; tempoSet; timeSet | home ios/PraiseLineup/Screens/Tools/MetronomeWalk.swift | removes The index by position, the silent fallback to the first song, the string mode and the three restart call sites in MetronomeTool.
- First fix: Hold the loaded song by id, not index, and restart a playing Tools click when the shown song's id, tempo or time changes, as StageView does.
- Second reader's summary: MetronomeTool holds the song by lineup index and has no onChange on the lineup or the shown song's tempo.
  Every claim traces in code.
  A retimed song is a fourth case: the panel shows the new tempo while the click keeps the old.
  The mode string is compared once and written three times.
- Missed in it: Tap reads the engine's leftover tempo on its first tap and saves it as the shown song's practice tempo (reported under missed, since the same rule is in the song page and stage mode).
  The date line also changes under the panel when This Sunday rolls over.
- Shape holds: MetronomeWalk keyed by song id with lineupChanged removes all four faults and matches StageSession's rule.
  Cost left out: the restart must not add a count-in on a mere reorder, so the walk's command needs restart-only-if-tempo-or-time-changed.
- Break risk (finder): PLS-488 is changing this file's Save for team now, so build after it merges.
  The approved metronome pictures (four looks) and MetronomeSoundUITests open This Sunday and must not move.
  No saved data: mode and index are view state.
- Break risk (second reader): PLS-488 edits Save for team in this file now.
  MetronomeSoundUITests, TeamToolsScreenshots (four approved metronome looks), AccessibilityAuditTests and AppStoreScreenshots open This Sunday and must not move.
  No saved data: mode and index are view state.
- Tests: Today: MetronomeSoundUITests and TeamToolsScreenshots open the Tools metronome; nothing tests a lineup change.
  Afterwards: MetronomeWalkTests for a removed, reordered or retimed song and an emptied lineup.
- For people: The Tools click always plays the song the panel shows, and a lineup change never leaves the list with nothing highlighted.
- For developers: Today the song choice and its restarts sit in one view's @State and four handlers; a MetronomeWalk unit test can feed a lineup change without a simulator.
- For agents: One value, MetronomeWalk, and its after(_:) say which song and tempo the Tools click plays, next to StageSession's rule for stage mode.
- Second reader's reason: Small, one file, every fault confirmed; build after PLS-488 merges.
- Depends on: PLS-488
- Overlaps: PLS-488 (running) edits MetronomeTool's Save for team and the tempo it saves.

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

### The audit's records

#### Recording picks lost on rename (`recording-picks-renamed`)

- Area: listen.
  Stands: new.
  My decision: small fix (Listen fixes).
- Finder: size S, payoff 5, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 4, decision first-fix-only.
- In one line: Listen picks, pasted links and playlist ids are kept on the phone under a song's or date's id.
  Sync renames those ids on the first save, and nothing moves these keys, so the phone forgets them.
- What a person meets today: A saved recording or pasted link is lost when the song first joins a lineup.
- Values today: spotifyLink.<song id> @ ios/PraiseLineup/Listen/SpotifyListen.swift:45; spotifyTrack.<song id> @ ios/PraiseLineup/Listen/SpotifyListen.swift:51; appleMusicTrack.<song id> @ ios/PraiseLineup/Listen/SpotifyListen.swift:69; appleMusicPlaylist.<date id> @ ios/PraiseLineup/Listen/SetlistPlaylist.swift:95-103; renamedSongs @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:154-156; renamedServices @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:304-306; songID @ ios/PraiseLineup/Listen/RecordingSession.swift:51
- States today: pick under the song's current id; pick under an old id, unreachable (no name); playlist id under an old date id (no name); recording playing under an old id, no strip (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] A leader picks a recording or pastes a link for a bundled hymn, then adds it to a lineup.
    Its first save renames it, and Listen shows no pick or link for it.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:387, 404-405, 438; ios/PraiseLineup/Sync/ChurchState+Sync.swift:126-131, 153-162; ios/PraiseLineup/Listen/SpotifyListen.swift:45, 51, 69; docs/TECH-SPEC.md:145
  - [confirmed, a person meets it] A recording playing when its song's first save answers loses its strip and stage control: the session keeps the old id while the page reads the new one.
    Where: ios/PraiseLineup/Listen/RecordingSession.swift:51, 60; ios/PraiseLineup/Screens/Song/SongScreen.swift:94; ios/PraiseLineup/Listen/ListenStrip.swift:28, 100
  - [confirmed, a person meets it] A playlist made for a date before its first save answers stays under the old id, so the next tap makes a second playlist.
    Apple Music must answer while that save waits.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:426; ios/PraiseLineup/Sync/ChurchState+Sync.swift:302-306; ios/PraiseLineup/Listen/SetlistPlaylist.swift:99-103, 138-140
  - [confirmed, a person meets it] A member's pick on a bundled hymn stays on that copy.
    The lineup's church copy has a server id and no pick, and no rename runs on the member's phone.
    Where: ios/PraiseLineup/Sync/ChurchState+Sync.swift:73; ios/PraiseLineup/Sync/SyncEngine.swift:404
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] A leader picks a recording or pastes a link for a starter hymn, then adds it to a lineup.
    The first save gives the song a server id, and Listen no longer shows the pick or the link.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:387, 404-405, 438; ios/PraiseLineup/Sync/ChurchState+Sync.swift:126-131, 153-186; ios/PraiseLineup/Listen/SpotifyListen.swift:45, 51, 69; docs/TECH-SPEC.md:145
  - [stale-answer, shown] A recording playing during that first save loses its strip and stage control, because the session still names the old id while the page shows the new one.
    Where: ios/PraiseLineup/Listen/RecordingSession.swift:51, 60; ios/PraiseLineup/Screens/Song/SongScreen.swift:94; ios/PraiseLineup/Listen/ListenStrip.swift:28
  - [inconsistent, unknown] A date made on the phone gets a server id on its first save.
    A playlist made before that answer is forgotten, so the next tap makes a second playlist instead of updating the first.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:426; ios/PraiseLineup/Sync/ChurchState+Sync.swift:302-308; ios/PraiseLineup/Listen/SetlistPlaylist.swift:99-103, 138-140
- Shape after: type DeviceKeys.rename(from:to:), one step that moves every device-only key named by a song or date id; ChurchStore calls it on each rename. | states kept under current id; moved on rename | events songRenamed; dateRenamed | home ios/PraiseLineup/Sync/ChurchStore+Sync.swift | removes Picks, links and playlist ids stranded under old ids, and the session's stale song id. renamedSongs lets one pass bring back picks already stranded.
- First fix: In ChurchStore's renameSong, applySaved and renameService, move the spotifyLink, spotifyTrack, appleMusicTrack and appleMusicPlaylist keys to the new id; run it once over renamedSongs and renamedServices.
  Let the session follow the new id.
- Second reader's summary: No rename moves the Listen keys.
  The leader's path is real: the server's starter library is empty, so a bundled hymn is renamed when a lineup first uses it.
  The other two faults need a narrow wait for a first save.
  The loss is small: a few taps re-make it.
- Missed in it: Members' picks on the bundled copy, which a rename step cannot reach.
  A removed song leaves its keys behind. renamedSongs is reset when the church changes (ChurchStore+Sync.swift:30), so a later pass reaches only this church's renames.
- Shape holds: Mostly.
  The move must run in ChurchStore, since ChurchState.renameSong is a pure value change and applySaved renames inside it.
  A one-time pass over renamedSongs must skip an old id another song now uses (ChurchState+Sync.swift:146-147).
  Members' bundled picks stay unfixed.
- Break risk (finder): Only device-only UserDefaults keys move; no server contract changes.
  A move must not overwrite a pick already kept under the new id.
  Members never rename songs, so only leaders' phones change.
- Break risk (second reader): RememberedRecordings and RememberedPlaylists default to UserDefaults.standard, so a rename step in ChurchStore writes real defaults in every sync unit test unless the store is given its own.
  A move must not overwrite a pick under the new id.
  No server change.
- Tests: No test covers Listen keys across a rename.
  A unit test can save a pick under a local id, apply a saved song with a server id and read the pick back, and the same for a date's playlist.
- For people: A leader's saved recording and pasted link stay with the song after it joins a lineup, and remaking a date's playlist updates it instead of adding another.
- For developers: One rename step covers every key named by an id, beside the one that already moves prefs, ink and notes; a unit test renames and reads the pick back.
- For agents: An agent who adds a device-only key per song finds the one rename step to extend, and a unit test fails if the key is left behind.
- Second reader's reason: A small rename step removes the loss.
  Payoff 4, not 5: what is lost is a pick or a pasted link, re-made in a few taps.
- Overlaps: PLS-399 plans one value for a group's data in ChurchStore; the rename step may sit beside its changes.

#### Spotify app link and wake (`listen-spotify-link`)

- Area: listen.
  Stands: earlier candidate, never checked.
  My decision: small fix (Listen fixes).
- Finder: size M, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size M, payoff 3, decision first-fix-only.
- In one line: The link to the Spotify app still lives in a pending track, a 20-second task and three SDK callbacks that report only true or false.
  PLS-421 fixed stale failures; a return from the background is still unhandled.
- What a person meets today: After a lock or a visit to Spotify the strip loses pause and seek.
- Values today: pendingURI @ ios/PraiseLineup/Listen/SpotifyPlayback.swift:149; token @ ios/PraiseLineup/Listen/SpotifyPlayback.swift:150; timeoutTask @ ios/PraiseLineup/Listen/SpotifyPlayback.swift:44; requestedURI, replacedURI @ ios/PraiseLineup/Listen/SpotifyPlayback.swift:46-47; state @ ios/PraiseLineup/Listen/SpotifyPlayback.swift:39; onConnection(Bool) @ ios/PraiseLineup/Listen/SpotifyPlayback.swift:25; SDK isConnected @ ios/PraiseLineup/Listen/SpotifyPlayback.swift:165
- States today: not connected; getting a token; connecting; waking Spotify, person away (no name); returning with a token (no name); connected and playing; dropped after the background (no name); failed
- Faults as the second reader left them:
  - [needs-a-run, a person meets it] The 20-second limit counts while the person is in Spotify.
    If a first approval there takes longer, the start fails and Spotify's late push is paused.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:56, 93-98, 108, 178-185
  - [needs-a-run, a person meets it] Nothing reconnects when the app returns.
    If the SDK link drops in the background, the strip loses pause and seek and reads Lost the connection while Spotify plays on.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:63-70, 210-212; ios/PraiseLineup/App/RootView.swift:114-132
  - [confirmed, a person meets it] After a drop, the only way back is a new play of the same track, which starts it from the beginning.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:121; ios/PraiseLineup/Listen/ListenSheet.swift:117-120; ios/PraiseLineup/Listen/SpotifyPlayback.swift:166, 196
  - [needs-a-run, a person meets it] A second play while a connect is pending replaces the pending track and calls connect again; what two connects in flight do is the SDK's.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:161-170, 205-206
  - [confirmed] The link reports only true or false, and AppRemoteSpotify has no stand-in, so no unit test reaches the wake or a drop.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:25, 145-212
  - [needs-a-run, a person meets it] onState never checks the pushed track against the one asked for.
    A push of the track Spotify was on, or autoplay after the recording ends, marks this song playing and stops the timer.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:53-62, 194-195
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, likely] The 20-second limit counts while the person is in the Spotify app during the wake round trip.
    A first approval screen there can take longer, so the start fails and Spotify's late answer is paused.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:93-98, 56, 206
  - [missing-move, likely] The SDK link drops when the app goes to the background, as when the phone locks.
    Nothing reconnects on return, so the strip loses pause and seek and reads Lost the connection while Spotify plays on.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:63-70, 210-212; ios/PraiseLineup/Listen/RecordingSession.swift:83; ios/PraiseLineup/App/RootView.swift:114-132
  - [missing-move, likely] After a drop, Play starts the track again from the beginning instead of picking up where Spotify is.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:121; ios/PraiseLineup/Listen/SpotifyPlayback.swift:91, 166
  - [stale-answer, unknown] A second play while a connect is still pending replaces the pending track; which connect answer then plays what is written nowhere.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:161-170, 196, 205-206
  - [untestable, na] The link reports only true or false, and AppRemoteSpotify's wake and drop handling has no stand-in, so no unit test reaches them.
    Where: ios/PraiseLineup/Listen/SpotifyPlayback.swift:25, 145-212
- Shape after: type SpotifyLink, a value with after(_ event) returning the next link and its effects; AppRemoteSpotify only forwards SDK callbacks. | states idle; connecting; waking; returning; connected; dropped; failed | events play; connected; connectFailed; wokeWithToken; wakeFailed; disconnected; appActive; appInactive; timedOut | home ios/PraiseLineup/Listen/SpotifyLink.swift | removes pendingURI and the unread token in AppRemoteSpotify, the true-or-false callback, and the timeout rule inside play, which then counts only while the app is in front.
- First fix: When the app becomes active and this song's phase is playing or linkLost, reconnect the remote without calling play and read its state.
  Run the 20-second limit only while the app is in front.
- Second reader's summary: The code shows no reconnect on return, a timer that counts while away, and a new play as the only way back.
  Three faults rest on Spotify SDK behaviour only a device run settles.
  I add one: any pushed track counts as this start playing.
- Missed in it: requestedURI only filters the replaced track.
  A connected play passes no callback, so a refused play waits the full 20 seconds (SpotifyPlayback.swift:166).
  A refused-refresh sign-out does not stop playback.
  AppRemoteSpotify.token is written, never read (SpotifyPlayback.swift:150, 163).
- Shape holds: Yes, the value would make the round trip and a drop testable.
  Left out: a reconnect needs a fresh token, and an expired one fails; reconnecting when Spotify is not running must not wake it; scene phase becomes an input SpotifyPlayback lacks today.
- Break risk (finder): RecordingSessionTests pin the failed-start and late-push rules through the stand-in remote and must keep passing.
  A reconnect that calls play would restart the track.
  Only five Spotify accounts can use this, so a fault is found late.
- Break risk (second reader): RecordingSessionTests drive SpotifyPlayback through a stand-in remote and pin failed starts, late pushes and drops; they must pass unchanged.
  The demo remote for -plState spotify=demo must keep working.
  A reconnect that calls play restarts the track.
- Tests: RecordingSessionTests cover a failed start, a late push and a link drop through a stand-in remote.
  Nothing covers the wake round trip or a return from the background.
  SpotifyLink allows a unit test for each move.
- For people: After the phone locks or the person visits Spotify, the strip keeps pause and seek, and a slow first Spotify approval no longer fails the start.
- For developers: The link rule moves from a flag, a timer, two track ids and three SDK callbacks into one value; a unit test plays the wake round trip and a drop.
- For agents: An agent reads SpotifyLink.after in place of two classes and tests a dropped link without a phone or the Spotify app.
- Direction: {"name": "First fix only", "tradeoff": "Reconnect on return and hold the limit while away: small and safe, but the link stays in four loose values with no unit test."}
- Direction: {"name": "Build SpotifyLink", "tradeoff": "One tested value for the whole round trip, at more cost, for a feature only five Spotify accounts can use today."}
- Second reader's reason: Five Spotify accounts can use it and four faults need a device run.
  Reconnect on return and a front-only timer, then one run on a phone.
- Overlaps: recording-song-left and recording-control-source change RecordingSession beside it; PLS-490 touches no Listen file.

#### Spotify sign-in started twice (`spotify-sign-in-run`)

- Area: listen.
  Stands: new.
  My decision: small fix (Listen fixes).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 2, decision first-fix-only.
- In one line: Connecting is one flag beside the tokens and the problem.
  The Connect row stays tappable while it reads Connecting, and connect has no guard, so a second sign-in can start over the first.
- What a person meets today: A second tap opens a second Spotify sign-in.
- Values today: isConnecting @ ios/PraiseLineup/Listen/SpotifyAccount.swift:140; problem @ ios/PraiseLineup/Listen/SpotifyAccount.swift:139; tokens @ ios/PraiseLineup/Listen/SpotifyAccount.swift:138
- States today: signed out; connecting; connected; signed out with a problem; two sign-ins at once (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] A tap on Connecting during the code exchange opens a second sign-in; the first run's end turns Connecting off while the second sheet is open.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:183-184, 191-196; ios/PraiseLineup/Listen/SpotifyAccount.swift:165-168
  - [confirmed, a person meets it] Two ways to sign out disagree: Disconnect in Settings stops the Spotify recording first; a refused refresh signs out without stopping it.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:180; ios/PraiseLineup/Listen/SpotifyAccount.swift:207
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] A tap on Connecting while the first sign-in exchanges its code opens a second sign-in.
    The first run's end turns Connecting off while the second sheet is still open.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:183-184, 191-196; ios/PraiseLineup/Listen/SpotifyAccount.swift:165-168
- Shape after: type SpotifyAccount.Status, one enum the account sets, with connect refusing to start while connecting. | states signedOut; connecting; connected; failed | events connectTapped; signedIn; failed; disconnected | home ios/PraiseLineup/Listen/SpotifyAccount.swift | removes The separate isConnecting flag, and a problem that can sit beside good tokens.
- First fix: Return early from connect while isConnecting is true, and disable the Connect row while it reads Connecting.
- Second reader's summary: Holds.
  The Connect row stays tappable while it reads Connecting, during the code exchange after Spotify's sheet closes, and connect has no guard.
  A second sign-in opens; a cancelled second one leaves a problem beside good tokens that Settings never shows.
- Missed in it: The refused-refresh sign-out is a second way into signed out, and it does not stop playback as Settings does.
  The double sign-in window is short: two network calls after the sheet closes.
- Shape holds: Yes.
  A status enum with a guarded connect removes the double sign-in.
  It should also own the sign-out effect, so both ways out stop the recording.
- Break risk (finder): SpotifyAccountTests read problem and isConnected, so both must stay as derived values.
  The Keychain storage is untouched.
  No server contract changes.
- Break risk (second reader): SpotifyAccountTests read problem, tokens and isConnected; keep them derived.
  The Keychain storage does not change.
  The Settings rows keep spotify-connect and spotify-disconnect.
  No server contract.
- Tests: SpotifyAccountTests cover sign-in, refusal, a wrong state value and refresh.
  A test that starts connect twice with a held sign-in closure would pin the guard.
- For people: A second tap on Connecting does nothing instead of opening a second Spotify sign-in.
- For developers: Three loose values become one status; a unit test checks that a second connect is refused.
- For agents: An agent reads one status on SpotifyAccount instead of three properties, and tests the guard without a simulator.
- Second reader's reason: A guard and a disabled row close the double sign-in; stopping playback on the refresh sign-out closes the other.
  A short window does not justify the enum alone.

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

### The audit's records

#### Recording when its song leaves (`recording-song-left`)

- Area: listen.
  Stands: leak in built PLS-421.
  My decision: build as one value (Recording shown).
- Finder: size S, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size S, payoff 4, decision build.
- In one line: No one rule says what a recording does when its song leaves the screen.
  Stage mode pauses only one that already plays; the song page does nothing, so a recording can sound with no control in the app.
- What a person meets today: In stage mode a recording can start playing when the next song already shows, with no control.
- Values today: onChange(of: onScreen) @ ios/PraiseLineup/Screens/Stage/StageView.swift:120-121; onDisappear @ ios/PraiseLineup/Screens/Stage/StageView.swift:115; currentID @ ios/PraiseLineup/Screens/Song/SongScreen.swift:41, :352; onDisappear @ ios/PraiseLineup/Screens/Song/SongScreen.swift:357; isPlaying guard @ ios/PraiseLineup/Listen/SpotifyPlayback.swift:114; isPlaying guard @ ios/PraiseLineup/Listen/AppleMusicPlayback.swift:152; songID @ ios/PraiseLineup/Listen/RecordingSession.swift:51
- States today: playing, its song on screen; paused by a stage song change; starting, stage moved on (no name); playing, song page moved on (no name); playing after stage mode closed
- Faults as the second reader left them:
  - [confirmed, a person meets it] A stage song change pauses only a player that already has state.
    A start in flight has none, so it goes on and sounds under the new song.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:120-121; ios/PraiseLineup/Listen/SpotifyPlayback.swift:83, 114; ios/PraiseLineup/Listen/AppleMusicPlayback.swift:117, 134-140, 152
  - [confirmed, a person meets it] On the song page, the drum panel's Prev and Next, or leaving the page, leave the recording sounding with no strip on the next page.
    Starting another recording or Control Center still stops it.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:352, :357, SongScreen+Dock.swift:65-66; ios/PraiseLineup/Listen/ListenStrip.swift:28
  - [confirmed, a person meets it] Leaving stage mode stops its click and pad but not the recording.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:115
  - [confirmed, a person meets it] Opening stage mode while another song's recording plays carries it in.
    The song-change rule has no first run, unlike the click rule beside it, so it sounds with no stage control.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:113-114, 120
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, shown] In stage mode a move to the next song pauses only a recording that already plays.
    A start still waiting goes on, so the old song's recording sounds under the new song, with no control when the new song has no pick.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:121; ios/PraiseLineup/Listen/SpotifyPlayback.swift:114; ios/PraiseLineup/Listen/AppleMusicPlayback.swift:134-140, 152; ios/PraiseLineup/Listen/ListenStrip.swift:100, 109
  - [missing-move, shown] On the song page, the drum panel's Prev and Next, or leaving the page, keep the recording sounding.
    The next page shows no strip for it, so only Control Center or the first song's page can stop it.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:352, :357, SongScreen+Dock.swift:65-66; ios/PraiseLineup/Listen/ListenStrip.swift:26-28
  - [inconsistent, shown] Leaving stage mode stops its click and pad but not the recording, which plays on after the stage control is gone.
    Where: ios/PraiseLineup/Screens/Stage/StageView.swift:115
- Shape after: type RecordingSession.handle(.shown(songID)) returns effects: pause the player, or cancel a start for another song. | states idle; starting; playing; linkLost; problem | events start; playing; linkLost; failed; stopped; shown | home ios/PraiseLineup/Listen/RecordingSession.swift | removes StageView's direct pause calls on two players, the isPlaying guards that miss a start in flight, and the song page's missing rule.
- First fix: On a stage song change, stop a start still in flight for the old song as well as pausing one that plays.
  Leave the song page as it is until the owner chooses.
- Second reader's summary: All three faults hold.
  I add one: opening stage mode while another song's recording plays carries it in with no control, though stage mode stops another screen's click.
  Starting another song's recording also stops the old one, so Control Center is not the only way out.
- Missed in it: Stage entry on another song (StageView.swift:113-114, 120).
  Leader jumps and lineup changes also stamp movedAt, so they pause too (StageSession.swift:33, 60).
  On the iPad the song page stays live under the stage cover (StageView.swift:105), so two screens would report a shown song.
- Shape holds: Yes.
  A shown event with a stop for a start in flight removes all four faults.
  Costs left out: the iPad song page under the stage cover would send its own shown song when the cover closes, so the rule needs an owner, as ClickOwner has for the click.
- Break risk (finder): StageModeUITests and SundayStageScreenshots move between stage songs but never start a recording.
  Pausing on every song page change could surprise someone who listens while browsing.
  No saved data or server contract changes.
- Break risk (second reader): No UI test starts a recording in stage mode, so nothing pins it.
  Follow the leader (dd505a9) moves a teammate's song, which would now cancel their start too.
  RecordingSessionTests call handle and phase(for:) directly; keep both.
  No saved data or server contract.
- Tests: RecordingSessionTests cover late starts across songs, but no screen sends a song change.
  A shown event allows unit tests for a change while starting, while playing and after a link drop.
- For people: In stage mode the last song's recording never starts under the next song.
  The song page gets whichever rule the owner picks.
- For developers: One event replaces direct pause calls in StageView and the missing rule on the song page; a unit test checks a song change during a start.
- For agents: An agent finds what a song change does in RecordingSession.handle(.shown) and tests it without a simulator or a real player.
- Direction: {"name": "One shown event in RecordingSession", "tradeoff": "Every screen sends the song it shows and the session decides: one rule and one test.
  The song page waits for the owner's answer."}
- Direction: {"name": "Patch StageView only", "tradeoff": "Stop a start in flight on a stage song change.
  Smallest change, but the rule stays in a view and the song page has none."}
- Owner question as the finder asked it: When a person moves to another song or leaves the song page while its recording plays, should the recording pause, as stage mode does now, or keep playing with a small control on every screen?
- Second reader's reason: Stage mode is the focus mode; a recording sounding with no control there goes against it.
  Build with recording-control-source as one RecordingSession piece, after the owner's song page answer.
- Overlaps: recording-control-source extends the same type; build both as one piece.

#### Stage play control follows settings (`recording-control-source`)

- Area: listen.
  Stands: leak in built PLS-421.
  My decision: fold (Recording shown).
- Finder: size S, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision fold-into.
- In one line: The stage play control picks its action from the current settings, not from the player the session says is playing.
  Its label and the song strip also say things the session's phase does not mean.
- What a person meets today: The stage play button can do nothing while something plays.
- Values today: source @ ios/PraiseLineup/Listen/ListenStrip.swift:100; player @ ios/PraiseLineup/Listen/ListenStrip.swift:110; isPlaying @ ios/PraiseLineup/Listen/ListenStrip.swift:111; failed @ ios/PraiseLineup/Listen/ListenStrip.swift:114; service @ ios/PraiseLineup/Listen/RecordingSession.swift:52; phase @ ios/PraiseLineup/Listen/RecordingSession.swift:53
- States today: no source, control hidden; idle, Play recording; starting, Starting; playing, Pause recording; link lost, reads did not start; problem, Recording did not start; other service playing, dead button (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] Connect Spotify while an Apple Music recording plays, on a song with a Spotify pick or pasted track link: stage reads Pause recording and toggles Spotify, which has no state.
    With no Spotify pick it is hidden.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:100, 110-111, 119; ios/PraiseLineup/Listen/SpotifyPlayback.swift:113; ios/PraiseLineup/Listen/RecordingSession.swift:118-121; ios/PraiseLineup/Listen/SpotifyListen.swift:63-67
  - [confirmed, a person meets it] A Spotify recording whose link dropped reads Recording did not start in red, and its tap starts the track again.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:114, 121, 126-127; ios/PraiseLineup/Listen/RecordingSession.swift:29
  - [confirmed, a person meets it] The strip's dropped-link and failed-start messages say to press Play, but the strip has no Play button; Play here is in Listen, behind the headphones button.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:82-83; ios/PraiseLineup/Listen/RecordingSession.swift:29, 85; ios/PraiseLineup/Screens/Song/SongScreen.swift:303
  - [confirmed, a person meets it] A refused Spotify refresh signs out but leaves its recording playing.
    The stage control then takes the Apple Music pick and its Pause toggles Apple Music, which has no state.
    Where: ios/PraiseLineup/Listen/SpotifyAccount.swift:207; ios/PraiseLineup/Listen/ListenStrip.swift:100, 120; ios/PraiseLineup/Listen/AppleMusicPlayback.swift:151
  - [needs-a-run, a person meets it] Starting has no way out on stage: a tap while starting does nothing, and an Apple Music start has no time limit, unlike Spotify's 20 seconds.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:117-118; ios/PraiseLineup/Listen/AppleMusicPlayback.swift:119-128; ios/PraiseLineup/Listen/SpotifyPlayback.swift:93-98
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] Connect Spotify while an Apple Music recording plays, then open stage mode on that song.
    The control reads Pause recording and its tap does nothing, or it is hidden when the song has no Spotify pick.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:100, 110-111, 116-122; ios/PraiseLineup/Listen/RecordingSession.swift:118-121
  - [inconsistent, shown] A Spotify recording whose link dropped reads Recording did not start, in red, though it did start and may still be sounding.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:114, 126-127; ios/PraiseLineup/Listen/RecordingSession.swift:23, 29
  - [missing-move, shown] On the song page a dropped link reads Press Play to start it again, but the strip shows no Play button; Play here sits inside Listen.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:28, 82-83; ios/PraiseLineup/Listen/RecordingSession.swift:29
- Shape after: type RecordingSession.control(for: songID, source:) returns the button: start a source, toggle a named service, or wait, with its label. | states idle; starting; playing; linkLost; problem | events start; playing; linkLost; failed; stopped | home ios/PraiseLineup/Listen/RecordingSession.swift | removes The stage control's switch on settings, its three derived flags, and the strip's message-only branch for a dropped link.
- First fix: When the phase is playing or linkLost, toggle or restart the player named by session.service, not the settings source.
  Label linkLost Play recording again, and give the strip a Play button for it.
- Second reader's summary: The dead button and the red label hold.
  Fault three is a wording gap: Play is one tap away in Listen, the strip only lacks it.
  The dead button also happens the other way, when a refused Spotify refresh signs out while Spotify plays.
- Missed in it: The playing phase hides pause, so any control rule still reads the player's isPaused.
  Nothing marks a recording that ended; Spotify may play on into other tracks under this song. hasRecording on both players is never read (SpotifyPlayback.swift:78, AppleMusicPlayback.swift:94).
- Shape holds: Yes, if control(for:source:) acts on the service the session names and takes pause as an input, since the session does not hold pause.
  It removes the dead button both ways.
  Left out: a linkLost Play still restarts the Spotify track from the beginning.
- Break risk (finder): No UI test drives stage-play and no approved picture shows it, so a change is unguarded rather than blocked.
  New labels need Dutch strings.
  No saved data or server contract changes.
- Break risk (second reader): No test taps stage-play and no approved picture shows it, so nothing pins the labels.
  Today's labels have Dutch strings (ios/PraiseLineup/Localizable.xcstrings:9682) and new ones need them.
  RecordingSessionTests use handle and phase(for:).
  No saved data or server contract.
- Tests: RecordingSessionTests cover the session alone; nothing drives the stage control. control(for:source:) allows a unit test per phase and service pair, and a stage UI test could add one picture.
- For people: The stage button always pauses what plays, a dropped link reads as a dropped link, and the strip offers Play where it says Press Play.
- For developers: The button's rule moves from a view switch over settings and three flags into one function; a unit test covers every phase and service pair.
- For agents: An agent reads RecordingSession.control instead of ListenStrip's view code, and tests the stage button's action and label without a simulator.
- Second reader's reason: Fold into recording-song-left: same type, same stage control.
  Payoff 3, not 4: the dead button needs picks on both services or a refused refresh.
- Overlaps: recording-song-left extends the same type; build both as one piece.

## Change 30: Recording picker (the app, row Listen)

- Kind: one value built as a machine.
- Waits for: PLS-522.
- Places it takes: Recording picker in Listen (`listen-recording-picker`).

What to build:

- Build one RecordingPicker with one tested rule for both services (my pick over four small edits: the two copies have drifted and would drift again).
- It touches two views that three UI test files drive, so those tests and their pictures run again.
- It waits for PLS-522, which adds a second pick to the same views.

### The audit's records

#### Recording picker in Listen (`listen-recording-picker`)

- Area: listen.
  Stands: earlier candidate, never checked.
  My decision: build as one value (Recording picker).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 4, decision build.
- In one line: Search, pick, change, keep and forget run on six view flags and a search task, written once for Spotify and again for Apple Music.
  The copies drifted, and stale or hidden states reach the person.
- What a person meets today: An old search error stays, Nothing found shows for a moment, and the service can switch unannounced.
- Values today: choosing @ ios/PraiseLineup/Listen/ListenSheet.swift:18; searching @ ios/PraiseLineup/Listen/ListenSheet.swift:19; problem @ ios/PraiseLineup/Listen/ListenSheet.swift:20; results, searchTask @ ios/PraiseLineup/Listen/ListenSheet.swift:17, 22; remembered, track @ ios/PraiseLineup/Listen/ListenSheet.swift:13-14; choosing, searching, problem @ ios/PraiseLineup/Listen/AppleMusicListen.swift:14-16; track, results, searchTask @ ios/PraiseLineup/Listen/AppleMusicListen.swift:12-13, 18; isConnected @ ios/PraiseLineup/Listen/ListenSheet.swift:36
- States today: saved recording shown; looking; results; nothing found; search failed; changing with a saved pick; saved view with an old search error (no name); nothing found before looking (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] After a failed Spotify search, Keep the saved recording shows that search error under Play here.
    The Apple Music copy does not.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:65, 86, 102-107; ios/PraiseLineup/Listen/AppleMusicListen.swift:60, 65
  - [needs-a-run, a person meets it] Spotify: Nothing found can draw for a frame before Looking, since searching turns on inside the task.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:85, 90-97
  - [confirmed, a person meets it] Apple Music: with access already ready, a song with a saved pick opens on the picker and Nothing found until access is read again and the pick loads.
    Where: ios/PraiseLineup/Listen/AppleMusicListen.swift:12, 43, 48, 59, 74-76; ios/PraiseLineup/Listen/AppleMusicPlayback.swift:97-103
  - [confirmed, a person meets it] A refused refresh during a search signs Spotify out and Listen switches to the Apple Music view.
    It says Connect Spotify in Settings, not that the sign-in ended.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:36, 104-105, 133-135; ios/PraiseLineup/Listen/SpotifyAccount.swift:207
  - [confirmed, a person meets it] The strip's Change recording opens Listen on the saved view, so the person taps Change recording again.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:61; ios/PraiseLineup/Screens/Song/SongScreen.swift:197; ios/PraiseLineup/Listen/ListenSheet.swift:55; ios/PraiseLineup/Listen/AppleMusicListen.swift:48
  - [confirmed, a person meets it] Not connected, a picked Spotify track is hidden: no saved name, no Forget, a paste field, yet Open in Spotify goes to the pick.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:25, 127-148; ios/PraiseLineup/Listen/SpotifyListen.swift:54-56
  - [confirmed, a person meets it] A failed Spotify start shows no error when Listen reopens; a failed Apple Music start does.
    A person can see this, so it is more than structure.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:65; ios/PraiseLineup/Listen/AppleMusicListen.swift:65; ios/PraiseLineup/Listen/ListenStrip.swift:82-83
  - [confirmed, a person meets it] Connected, a pasted album or playlist link is not playable, so Listen shows the picker with no Forget for it, yet Open in Spotify goes to that link.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:25, 55, 87; ios/PraiseLineup/Listen/SpotifyListen.swift:63-67
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, shown] After a failed search, Keep the saved recording returns to the saved view, which shows the old search error under Play here, as if playing had failed.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:65, 86, 97, 102-107
  - [illegal-state, likely] Nothing found for that title can show before Looking, because searching turns on only once the search task runs, after the view has drawn.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:85, 90-97; ios/PraiseLineup/Listen/AppleMusicListen.swift:59, 79-83
  - [other, shown] When Spotify signs the person out during a search, Listen switches to the Apple Music view with no word why.
    Spotify needs you to sign in again shows only in Settings.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:36, 100, 104-105; ios/PraiseLineup/Listen/SpotifyAccount.swift:207; ios/PraiseLineup/Listen/ListenStrip.swift:183-184
  - [missing-move, shown] The strip's Change recording opens Listen on the saved view, so the person taps Change recording a second time to see results.
    Where: ios/PraiseLineup/Listen/ListenStrip.swift:61; ios/PraiseLineup/Screens/Song/SongScreen.swift:197; ios/PraiseLineup/Listen/ListenSheet.swift:55, 67; ios/PraiseLineup/Listen/AppleMusicListen.swift:48, 67
  - [inconsistent, shown] With Spotify not connected, a Spotify pick saved earlier is hidden: Listen names no saved recording and offers no Forget, yet Open in Spotify goes to that pick.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:25, 127-141; ios/PraiseLineup/Listen/SpotifyListen.swift:54-56
  - [duplicated-rule, na] The two copies disagree on what shows under Play here: the Spotify copy shows its own search error, the Apple Music copy shows the session's start error.
    Where: ios/PraiseLineup/Listen/ListenSheet.swift:65; ios/PraiseLineup/Listen/AppleMusicListen.swift:65
- Shape after: type RecordingPicker<Track>, a value with handle(_ event) returning effects, used by the Spotify and Apple Music views alike. | states saved; looking; results; nothingFound; searchFailed | events opened; changeTapped; keepTapped; found; searchFailed; picked; forgot; signedOut | home ios/PraiseLineup/Listen/RecordingPicker.swift | removes Six @State flags and a search task in each of two views, their drifted copies, and the old error under Play here.
- First fix: Turn searching on before the search task starts, clear the search error on Keep, open Listen at the results from the strip's Change recording, and show the Spotify sign-out message in Listen.
- Second reader's summary: The faults hold with two corrections.
  The sign-out view does say Connect Spotify in Settings, only not that the sign-in ended.
  The Nothing found flash is worse in Apple Music: a song with a saved pick opens on the picker until access is read again.
- Missed in it: The pasted-link saved item (Spotify only) and Apple's access gate belong to this machine.
  Not connected, both views can show a Forget with the same test id, listen-forget (ListenSheet.swift:140, AppleMusicListen.swift:68).
- Shape holds: Yes for search, pick, keep and forget.
  Left out: the saved item differs (Spotify keeps a pick or a pasted link, Apple a pick only), Spotify's Forget clears both, sign-out is Spotify only, and Apple's access gate sits outside.
  The type must carry these.
- Break risk (finder): SongChartUITests, ListenStripUITests and AppleMusicStripUITests find listen-open, listen-save, listen-forget, listen-apple-allow and strip-change; those names must stay.
  Dutch strings keep their keys.
  No saved data or server contract changes.
- Break risk (second reader): SongChartUITests, ListenStripUITests and AppleMusicStripUITests use listen-open, listen-save, listen-forget, listen-apple-allow and strip-change, and read the text That is not a Spotify link.
  Opening at the results from the strip changes what they see.
  No saved data changes.
- Tests: SongChartUITests, ListenStripUITests and AppleMusicStripUITests drive the sheet in a simulator; no unit test covers ListenSheet or AppleMusicListen.
  RecordingPicker allows unit tests for keep after an error, sign-out and search order.
- For people: A person no longer sees an old search error under Play here, a flash of Nothing found, a silent switch to Apple Music, or a second Change recording tap.
- For developers: One picker rule replaces two drifted copies of six flags; a unit test reaches every move, where today no unit test covers ListenSheet or AppleMusicListen.
- For agents: An agent reads RecordingPicker.handle once for both services and checks a change with a unit test, without driving the sheet in a simulator.
- Direction: {"name": "Build RecordingPicker", "tradeoff": "One tested rule for both services ends the drift.
  It touches two views that three UI test files drive, so those tests and pictures need a rerun."}
- Direction: {"name": "First fix only", "tradeoff": "Four small edits remove what a person meets.
  The two copies stay and can drift again."}
- Second reader's reason: Two drifted copies of one flow with seven faults a person meets.
  One pure picker lets unit tests reach every move; four edits alone leave the copies to drift.
- Overlaps: None open on these files; PLS-490 plans the own-audio player elsewhere.

## Change 31: Shell fixes (the app, row Team)

- Kind: small fixes.
- Waits for: only the change before it in its row, if any.
- Places it takes: Current tab, column and page (`shell-place`); Requests to open a page (`page-requests`); Owner admin page requests (`owner-admin-requests`).
- Shared places, and the half that belongs here: invite-life (app half); version-gate (app half).

What to build:

- Navigation gets five small fixes, not one value for the whole app's place (my pick, following the second reader: the large value would not save typed work, which was its main promise).
- shell-place: share the Sunday stack in RootView for both shells; carry Settings routes across a shell swap; reset the section and paths on sign-out; light the iPad group row; pop a page whose group changed.
- page-requests: clear pendingMembers when the Groups list shows; retry the review-list scroll.
- owner-admin-requests: a refusal keeps the pasted group id.
  Only the owner meets it.
- App halves of two server places ride here. invite-life: share the live invite that expires last, and make a new one when it has under a day left. version-gate: the owner's page shows the minimum that is applied.
- Also remove the three navigation targets no code pushes any more (App/Shell.swift:65-67, 162-164, 229-231).

### The audit's records

#### Current tab, column and page (`shell-place`)

- Area: shell-team-settings.
  Stands: new.
  My decision: small fix (Shell fixes).
- Finder: size L, payoff 5, confidence medium, decision build.
  Second reader: verdict holds-with-corrections, size L, payoff 3, decision first-fix-only.
- In one line: Which section, page stack and group page shows is kept in RootView, PhoneShell, PadShell, PadSidebar and GroupsTab, and the iPhone and iPad copies hold different values.
  A shell swap, a sign-out or a removed group leaves pages dropped or stale.
- What a person meets today: Turning a large iPhone or resizing an iPad window can lose the page.
- Values today: section @ ios/PraiseLineup/App/RootView.swift:36; settingsPath @ ios/PraiseLineup/App/RootView.swift:37; libraryPath @ ios/PraiseLineup/App/RootView.swift:38; sundayPath, iPad only @ ios/PraiseLineup/App/RootView.swift:39; sundayNav, iPhone only @ ios/PraiseLineup/App/Shell.swift:12; openGroup, iPad only @ ios/PraiseLineup/App/Shell.swift:115; path of the iPhone Groups stack @ ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:10; sizeClass picks the shell @ ios/PraiseLineup/App/RootView.swift:63
- States today: iPhone tabs, Sunday stack in sundayNav; Settings pushed inside the iPhone Sunday stack; iPad split view, Sunday in sundayPath; group page opened from the iPad sidebar; group page pushed inside the Groups list; signed out with old section and paths (no name); page of a song or group that is gone (no name)
- Faults as the second reader left them:
  - [needs-a-run, a person meets it, loses work] A size class change swaps PhoneShell for PadShell and drops sundayNav, open sheets, a typed post and the song editor draft.
    Info.plist allows iPhone landscape and iPad resizing; only a device run shows which iPhones turn regular.
    Where: ios/PraiseLineup/App/RootView.swift:63-66; ios/PraiseLineup/App/Shell.swift:12; ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:19; ios/Info.plist:27-39
  - [confirmed] The iPhone keeps Sunday pages and Settings in sundayNav, the iPad in sundayPath and settingsPath.
    PhoneShell converts Settings on appear; a swap to the iPad keeps none of the iPhone's pages.
    Where: ios/PraiseLineup/App/Shell.swift:12, 84-91; ios/PraiseLineup/App/RootView.swift:37-39
  - [confirmed, a person meets it] Sign-out keeps section and libraryPath in RootView.
    On iPad the next sign-in opens on Settings.
    On both, a Library song of a dropped group shows Song not found.
    The iPhone section stays Sunday.
    Where: ios/PraiseLineup/App/RootView.swift:36-39, 97; ios/PraiseLineup/Domain/ChurchStore+Team.swift:50-67; ios/PraiseLineup/Screens/Song/SongScreen.swift:102
  - [confirmed, a person meets it] On iPad a group opened from the Groups list is pushed in GroupsTab's own stack, so openGroup stays nil and the sidebar lights Groups, not the group on screen.
    Where: ios/PraiseLineup/App/Shell.swift:175-184, 281-282; ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:14-19
  - [confirmed, a person meets it] With three or more groups, leaving a group from its Members page opens the next group, and the same pushed page now shows that group's Members.
    GroupsTab's path keeps the old id.
    Where: ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:19, 99; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:300-305; ios/PraiseLineup/Screens/Team/MembersSegment.swift:48
  - [confirmed, a person meets it] On iPad, sundayPath keeps a song of the group open before.
    After leaving a group so one remains, This Sunday's detail shows Song not found; the onAppear only fills an empty path.
    Where: ios/PraiseLineup/App/Shell.swift:236-240; ios/PraiseLineup/App/RootView.swift:39
- Faults as the finder wrote them (kind, reach):
  - [missing-move, likely] When the size class changes, as on an iPad window resize or a large iPhone turned sideways, RootView swaps PhoneShell for PadShell.
    The iPhone Sunday stack, open sheets, a typed post and an unsaved song editor draft are thrown away.
    Where: ios/PraiseLineup/App/RootView.swift:63-66; ios/PraiseLineup/App/Shell.swift:12; ios/PraiseLineup/Screens/Library/SongEditorScreen.swift:19
  - [duplicated-rule, na] The iPhone keeps Sunday pages and Settings in sundayNav; the iPad keeps sundayPath and settingsPath.
    Only the iPhone converts Settings on appear, so the same place has two shapes and the iPad never gets the iPhone's pages back.
    Where: ios/PraiseLineup/App/Shell.swift:12, 84-91; ios/PraiseLineup/App/RootView.swift:37-39
  - [missing-move, shown] Signing out keeps section and every path.
    The next sign-in opens on the old page, such as Settings, or on a song of a dropped group, which shows Song not found.
    Where: ios/PraiseLineup/App/RootView.swift:36-39, 97; ios/PraiseLineup/Domain/ChurchStore+Team.swift:50-67; ios/PraiseLineup/Screens/Song/SongScreen.swift:102
  - [inconsistent, shown] On iPad a group page has two owners: the sidebar's openGroup and the Groups list's own stack.
    A group opened from the list lights Groups in the sidebar, not the group on screen.
    Where: ios/PraiseLineup/App/Shell.swift:175-184, 281-282; ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:14-19
  - [stale-answer, shown] The iPhone Groups stack keeps a group id but draws whichever group is open.
    When the open group is removed and the next one opens, the same page shows the other group's feed with no notice.
    Where: ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:19; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:300-305
- Shape after: type struct AppPlace: section, one path per section and the open group page; mutating handle(_ event) -> [Effect], as FirstRunFlow does. | states justMe; oneGroup; severalGroups; groupPage; pageGone; signedOut | events tabChosen; groupChosen; pushOpened; guideStep; shellChanged; signedOut; groupRemoved; itemGone | home ios/PraiseLineup/App/AppPlace.swift | removes sundayNav in PhoneShell, openGroup in PadShell, the GroupsTab path, the iPhone Settings conversion and the push guards; both shells read one AppPlace held by RootView.
- First fix: Hold the Sunday stack in RootView for both shells, carry Settings routes across a shell swap, and reset section and every path when the person signs out.
- Second reader's summary: The place is held in five views and the two shells disagree.
  Corrections: the shell swap rests on platform behaviour, and AppPlace would not save the typed post or the editor draft, which live in view state.
  Only the iPad reopens on Settings after sign-out.
- Missed in it: sundayPath on iPad keeps a song from another group.
  A late restore or hand-over load can switch the open group back under the page (reported under missed).
  PadPractice keeps its own path, a sixth owner.
  The typed post and editor draft are view state that AppPlace does not hold.
- Shape holds: AppPlace removes the duplicated paths, the sign-out leftovers and the two group page owners.
  It does not stop work loss on a shell swap: sheets and drafts are view state rebuilt with the shell.
  NavigationPath is type-erased, so mapping both shells onto one value needs typed routes.
- Break risk (finder): LaunchRoute sets section and paths for UI tests and screenshot harnesses, so it must map onto AppPlace.
  SidebarSelectionUITests and PushOpensUITests pin today's pages.
  Approved pictures should not change.
  No saved data or server contract.
  PLS-399 changes the sign-out path at the same time.
- Break risk (second reader): LaunchRoute feeds every UI test and screenshot harness; ShotBaselines pictures of Settings, Sunday and Groups on both devices could shift.
  SidebarSelectionUITests pins sidebar lighting.
  PLS-399 and PLS-491 edit RootView and both shells.
  No saved data or server change.
- Tests: PushOpensUITests, SidebarSelectionUITests and SettingsRowsUITests pin it, on a simulator only.
  Afterwards unit tests can check: a shell swap keeps the place, sign-out resets it, a removed group clears its page.
- For people: Resizing an iPad window or turning a large iPhone keeps the page, sheet and typed text.
  Signing in again starts on Sunday, not an old page.
- For developers: Place rules sit in five views today: RootView, both shells, PadSidebar and GroupsTab.
  One handle function can be unit tested for every event without a simulator.
- For agents: One type, AppPlace, and one function to read in place of five views.
  Search AppPlace.handle to learn where a tab, push or step lands.
- Direction: {"name": "One AppPlace value in RootView", "tradeoff": "Both shells read one value and every duplicate goes.
  Largest change; touches every launch route and both shells."}
- Direction: {"name": "First fix only", "tradeoff": "Shares the Sunday stack and resets on sign-out in a day.
  Group page owners and push guards stay split across views."}
- Second reader's reason: The work-loss fault survives the full shape.
  Resetting the place on sign-out, lighting the iPad group row and popping a page whose group changed fix what people meet.
- Overlaps: PLS-399 changes sign-out and the open group in RootView and the store.
  PLS-491 may add a church page to both shells.

#### Requests to open a page (`page-requests`)

- Area: shell-team-settings.
  Stands: new.
  My decision: small fix (Shell fixes).
- Finder: size M, payoff 3, confidence medium, decision fold-into.
  Second reader: verdict holds-with-corrections, size M, payoff 2, decision first-fix-only.
- In one line: A tapped push, a Getting started step and the review list each ask a screen to open something through a loose flag that screen clears.
  A flag can wait for the wrong screen or fire too early.
- What a person meets today: A group page can open on Members unasked.
- Values today: push.opened @ ios/PraiseLineup/Notifications/PushModel.swift:96; push.holdsStage @ ios/PraiseLineup/Notifications/PushModel.swift:98; push.page @ ios/PraiseLineup/Notifications/PushModel.swift:100; pendingAddSong @ ios/PraiseLineup/Domain/ChurchStore.swift:111; pendingAddGroup @ ios/PraiseLineup/Domain/ChurchStore.swift:113; pendingMembers @ ios/PraiseLineup/Domain/ChurchStore.swift:115; showingReports @ ios/PraiseLineup/Screens/Team/TeamScreen.swift:19
- States today: no request; push held while a set plays; page waiting for its screen; page taken and cleared by a screen; flag left for a later screen (no name)
- Faults as the second reader left them:
  - [confirmed, a person meets it] With several groups, Invite sets pendingMembers and opens the Groups list, which has no TeamScreen.
    The flag waits; the next group page opened in that launch, any group, opens on Members.
    Where: ios/PraiseLineup/Screens/Sunday/GroupGettingStartedCard.swift:94; ios/PraiseLineup/App/Shell.swift:72-73; ios/PraiseLineup/Screens/Team/TeamScreen.swift:35-39
  - [needs-a-run, a person meets it] The report push scrolls once on the next run loop.
    The review list exists only when reports are already held; reports arriving later get no second scroll.
    Where: ios/PraiseLineup/Screens/Team/TeamScreen.swift:41-46, 67-71; ios/PraiseLineup/Screens/Team/MembersSegment.swift:51-63
  - [confirmed] The date page is taken in three views with their own guards and the reports page in two.
    Only a UI test reaches the routing.
    Where: ios/PraiseLineup/App/Shell.swift:93-97, 133-137; ios/PraiseLineup/Screens/Groups/LineupScreen.swift:51-55; ios/PraiseLineup/Screens/Team/TeamScreen.swift:41; ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:22-25
- Faults as the finder wrote them (kind, reach):
  - [stale-answer, shown] With several groups, the Invite step sets pendingMembers and opens the Groups list, where no team page reads it.
    The next group page the person opens in that launch opens on Members, not Feed.
    Where: ios/PraiseLineup/Screens/Sunday/GroupGettingStartedCard.swift:94; ios/PraiseLineup/App/Shell.swift:72-73; ios/PraiseLineup/Screens/Team/TeamScreen.swift:35-39
  - [missing-move, likely] The review-list push opens Members and scrolls once.
    When the reports arrive after that first draw, as after the push switched group, the scroll finds no list and is not tried again.
    Where: ios/PraiseLineup/Screens/Team/TeamScreen.swift:41-46, 67-71; ios/PraiseLineup/Sync/SyncEngine.swift:496
  - [untestable, na] Who takes a date page is decided in three views with their own guards, and the reports page in two.
    Only a UI test reaches the rule.
    Where: ios/PraiseLineup/App/Shell.swift:94, 134; ios/PraiseLineup/Screens/Groups/LineupScreen.swift:51-53; ios/PraiseLineup/Screens/Team/TeamScreen.swift:41; ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:22
- Shape after: type PageRequest enum (date, reports, members, addSong) kept in AppPlace; AppPlace.handle routes it to one page and clears it. | states none; heldForStage; pending; shown | events pushOpened; stageEnded; guideStep; pageShown; contentArrived | home ios/PraiseLineup/App/AppPlace.swift | removes pendingMembers, pendingAddSong and pendingAddGroup on the store, push.page, showingReports and five onChange handlers that each clear a flag.
- First fix: Clear pendingMembers when the Groups list shows instead of a team page, and retry the review-list scroll when the reports arrive.
- Second reader's summary: The flags are loose and cleared by whichever screen reads them.
  The Members flag waits for the next group page, which partly matches what Invite asked.
  The missing scroll retry is real in code; whether a person sees it depends on page length.
- Missed in it: GroupsTab already turns a reports page into the open group's page; the Members request could use the same route. pendingAddGroup is cleared only by LibraryScreen.
  The push request also races a running restore (see missed).
- Shape holds: One PageRequest removes the flags and makes routing testable.
  It needs AppPlace to exist first, so it carries that size.
  The stage hold must stay in it.
- Break risk (finder): PushOpensUITests and TeamFeedUITests pin the push pages and the review list.
  GettingStartedTests pin the guide steps.
  The stage hold must stay: a push never moves a set that is playing.
- Break risk (second reader): PushOpensUITests, TeamFeedUITests and GettingStartedTests pin landing pages.
  GroupGettingStartedCard is shared by Sunday and Lineup.
- Tests: PushOpensUITests cover the push pages on a simulator.
  Afterwards unit tests can check a step with several groups and a push that arrives during a set.
- For people: A group page opens on Feed unless the person asked for Members, and a reported-post push always lands on the review list.
- For developers: Requests are read and cleared in five views today.
  One request value lets a unit test check where each push and step lands.
- For agents: One enum to search, PageRequest, in place of three store flags, two push values and five onChange handlers.
- Second reader's reason: In GroupsTab, take pendingMembers like the reports page, opening the open group's page, and retry the scroll when reportedPosts changes.
  No AppPlace needed.
- Depends on: shell-place
- Overlaps: Same files as shell-place; GroupGettingStartedCard is also read by the group guide.

#### Owner admin page requests (`owner-admin-requests`)

- Area: shell-team-settings.
  Stands: new.
  My decision: small fix (Shell fixes).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: The owner admin page keeps one failure and one busy flag for four reads and every change.
  A failed read still says Reading counts, a refused change clears the typed group id, and per-group Block buttons stay live.
- What a person meets today: Only you meet it: a refusal clears the pasted group id.
- Values today: stats @ ios/PraiseLineup/Account/AppStatus.swift:166; busy @ ios/PraiseLineup/Account/AppStatus.swift:167; failure @ ios/PraiseLineup/Account/AppStatus.swift:168; typed group id @ ios/PraiseLineup/Screens/OwnerAdminScreen.swift:288-289
- States today: loading; loaded; some parts failed (no name); change running; change refused
- Faults as the second reader left them:
  - [confirmed, a person meets it] When the first stats read fails, the banner shows the failure while Usage still says Reading counts.
    Only pull to refresh retries.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:57-60, 80-88; ios/PraiseLineup/Account/AppStatus.swift:173-179
  - [confirmed, a person meets it, loses work] The switch sheet's Turn on and Turn off clear the typed group id even after a refusal.
    The block sheet clears it only on success, so the two sheets disagree.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:288-289, 323-325
  - [confirmed, a person meets it] Per-group Block and Unblock, and per-group Turn on and Turn off, are not disabled while a change runs.
    A second tap starts a second change; the first to end clears busy.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:281, 314-315; ios/PraiseLineup/Account/AppStatus.swift:186-191
  - [confirmed, a person meets it] The page holds AppStatusModel but never refreshes it, so the owner's own announcement or maintenance banner shows only after the app next comes back.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:30; ios/PraiseLineup/Account/AppStatus.swift:119
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] When the counts read fails, the banner shows the failure but Usage still says Reading counts, as if still reading.
    Pull to refresh is the only retry.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:57-60, 80-88; ios/PraiseLineup/Account/AppStatus.swift:173-179
  - [missing-move, shown] Turn on and Turn off clear the typed group id even when the server refused, so the owner pastes it again.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:288-289
  - [illegal-state, shown] The per-group Block and Unblock buttons are not disabled while a change runs, so two changes can race.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:314-315
- Shape after: type OwnerAdminModel keeps a LoadState per part (loading, loaded, failed) and one ChangeState (idle, running, refused) moved by after(_:). | states loading; loaded; failed; running; refused | events loadStarted; partLoaded; partFailed; changeStarted; changeDone; changeRefused | home ios/PraiseLineup/Account/AppStatus.swift | removes The shared failure string, its onAppear clears in five sheets, and busy checks repeated on each button.
- First fix: Show Could not read counts when stats is nil and a failure is set, clear the typed id only on success, and disable the per-group buttons while busy.
- Second reader's summary: All three faults hold.
  The finder missed the per-group Turn on and Turn off buttons, also live while busy, and that the two sheets clear a typed id by different rules.
  The page also never refreshes the owner's own banners.
- Missed in it: The per-group switch buttons, the two clearing rules and the stale own banner.
  AppStatusModel.minimumAppVersion is stored but read nowhere; update-required comes only from the sync status.
- Shape holds: Per-part load state and one change state would remove all four.
  The first fix removes the same faults with less code; the model is owner-only.
- Break risk (finder): OwnerAdminUITests checks the failure banner and stats rows by identifier and needs a local server.
  Only the app's owner sees this page.
  No saved data or server change.
- Break risk (second reader): OwnerAdminUITests reads admin-failure and admin-stat identifiers with a local server and an owner id.
  Only the owner sees this page.
- Tests: OwnerAdminUITests with a local server, and AppStatusTests.
  Afterwards unit tests: a failed stats read gives failed, a refused change keeps the typed id.
- For people: The owner sees a failed read as failed, keeps a pasted group id after a refusal, and cannot send two blocks at once.
- For developers: Status is one optional and one string read in two files today.
  A per-part load state can be unit tested with a stub client.
- For agents: One state type in AppStatus.swift names what the page shows, in place of five onAppear clears.
- Second reader's reason: One person meets it.
  Disable every change button while busy, clear typed ids only on success, show a failed read, refresh AppStatusModel after a change.
- Overlaps: none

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

### The audit's records

#### A post's way to the team (`post-delivery`)

- Area: shell-team-settings.
  Stands: new.
  My decision: build as one value (Post delivery).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds, size M, payoff 4, decision build.
- In one line: A post's delivery is read from its id's shape, a queued outbox entry, the removed set and a refusal message.
  Nothing names sending, refused or withdrawn, so a deleted post still goes and a refused post stays.
- What a person meets today: A post deleted before it is sent still reaches the team.
- Values today: Post.id, local or server @ ios/PraiseLineup/Domain/ChurchStore+Team.swift:118; .post outbox entry @ ios/PraiseLineup/Domain/ChurchStore+Team.swift:122; reported @ ios/PraiseLineup/Domain/Team.swift:72; removed @ ios/PraiseLineup/Domain/Team.swift:74; blocked @ ios/PraiseLineup/Domain/Team.swift:76; lastRefusal @ ios/PraiseLineup/Sync/ChurchStore+Sync.swift:75; local posts kept on pull @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:555
- States today: held by the word filter in the sheet; queued with a local id; sent, with a server id; removed before it was sent (no name); refused, shown only to its author (no name); reported or removed; author blocked
- Faults as the second reader left them:
  - [confirmed, a person meets it] Deleting an unsent post marks it removed but keeps .post in the outbox. sendPost sends it, the server pushes teammates, then the renamed .removePost deletes it.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:140-145; ios/PraiseLineup/Sync/SyncEngine.swift:166, 459-465; ios/PraiseLineup/Sync/ChurchState+Sync.swift:516-524; praiselineup-backend Sources/App/Handlers/FeedRoutes.swift:157
  - [confirmed, a person meets it] A 4xx drops the send.
    The local-id post stays on the author's feed for good, kept by applyFeed.
    Only Settings' sync line says so.
    The author can still delete it.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:124-125; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-76; ios/PraiseLineup/Sync/ChurchState+Sync.swift:555; ios/PraiseLineup/Screens/SettingsScreen.swift:72
  - [confirmed] Both sheets check the word list but not 2000 characters, which the server refuses.
    The word list is a hand copy of the server's; no test holds them together.
    Where: ios/PraiseLineup/Screens/Team/NewPostSheet.swift:51-52; ios/PraiseLineup/Screens/Team/RequestSongSheet.swift:28; ios/PraiseLineup/Domain/WordFilter.swift:11-15; praiselineup-backend Sources/App/Handlers/FeedRoutes.swift:136, 145
  - [confirmed, a person meets it] Blocking an author no longer in the open group's members finds no user id; the op returns as sent.
    The next full pull drops the unsent block and their posts return.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:181-183; ios/PraiseLineup/Sync/ChurchState+Sync.swift:557-559
  - [confirmed, a person meets it] removed and reported are never reconciled with the server.
    A refused delete, such as by a leader who lost the role, hides the post on this phone for good while everyone else still sees it.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:87-90, 142; ios/PraiseLineup/Sync/ChurchState+Sync.swift:553-561; praiselineup-backend Sources/App/Handlers/FeedRoutes.swift:178-179
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] Deleting a post before it is sent marks it removed but keeps its queued send.
    The post reaches the server, teammates get a push, and only then the queued delete removes it.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:140-145; ios/PraiseLineup/Sync/SyncEngine.swift:166, 459-465; ios/PraiseLineup/Sync/ChurchState+Sync.swift:516-524
  - [illegal-state, shown] When the server refuses a post, as over 2000 characters or from a leader who lost the role, the send is dropped.
    The post stays on the author's feed for good, unmarked, and teammates never see it.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:125; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-76; ios/PraiseLineup/Sync/ChurchState+Sync.swift:555
  - [duplicated-rule, na] The sheets check the word list but not the server's 2000-character limit, and the word list is a copy of the server's.
    No test holds the two copies together.
    Where: ios/PraiseLineup/Screens/Team/NewPostSheet.swift:51-52; ios/PraiseLineup/Screens/Team/RequestSongSheet.swift:28; ios/PraiseLineup/Domain/WordFilter.swift:11-15
  - [inconsistent, shown] Blocking the author of an old post who has left the group finds no user id, so the block is dropped as if sent.
    The next full sync removes the block and their posts show again.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:181-183; ios/PraiseLineup/Sync/ChurchState+Sync.swift:557-559
- Shape after: type enum PostDelivery { queued, sending, sent, refused(String), withdrawn } on each Post, moved only by PostDelivery.after(_ event). | states queued; sending; sent; refused; withdrawn | events posted; sendStarted; accepted; refused; deleted; retried | home ios/PraiseLineup/Domain/Team.swift | removes Reading delivery from the id's shape, the silent drop of a refused post, and keeping every local post on pull.
  Both sheets share one length and word check.
- First fix: In remove(), drop a local post and its queued send instead of queueing a delete.
  Mark a refused post on its author's feed with Try again and Delete.
  Check 2000 characters in both sheets.
- Second reader's summary: All four faults trace through the code, and the server confirms the 2000-character limit, leader-only announcements and the push on each new post.
  The finder also missed that the removed and reported sets are never reconciled with the server.
- Missed in it: The removed and reported sets drift from the server.
  Ownership and blocks go by display name, so a teammate with the same name gets Delete my post.
  A refused .report on a refused post is dropped silently.
  Request a song shares every path.
- Shape holds: PostDelivery removes the first two faults and gives refused posts a place.
  It does not cover the removed and reported sets: they need reconciling on pull too.
  The length check and a shared test of the word list are separate small fixes.
- Break risk (finder): Saved feeds on phones hold posts with no delivery value; derive sent for server ids and queued for local ids.
  TeamFeedTests, SyncReportsTests and TeamFeedUITests pin today's flow.
  Request a song uses the same path.
  No server change.
- Break risk (second reader): Post is Codable in saved church.json and parked groups, so the new field needs a decode default.
  SyncReportsTests asserts exact outbox contents.
  The client id makes a resend safe.
  Older apps are unaffected.
- Tests: TeamFeedTests and SyncReportsTests cover posting, reports and removal.
  Afterwards: delete while queued sends nothing, a 422 marks the post refused, the sheet stops 2001 characters.
- For people: A post deleted before it goes never reaches teammates.
  A refused post says so on the author's feed instead of looking sent.
- For developers: Delivery is read from the id's shape in four files today.
  One value per post with one function makes each move a unit test.
- For agents: Read PostDelivery.after in place of tracing post, enqueue, sendPost, renamePost, refuseFirst and applyFeed across four files.
- Owner question as the finder asked it: When the server refuses a post, should the author see it marked with Try again and Delete, or should it leave their feed with a short message?
- Second reader's reason: Five confirmed faults a person meets, in one small domain with unit tests already beside it.
  No server change.
- Overlaps: PLS-399 reshapes how group data, the feed included, is held and dropped.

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

### The audit's records

#### Setlist publish state on the server (`server-setlist-publication`)

- Area: server-data.
  Stands: new.
  My decision: build as one value (Setlist state).
- Finder: size L, payoff 5, confidence medium, decision build.
  Second reader: verdict holds-with-corrections, size L, payoff 4, decision build.
- In one line: A date's publish state lives in three columns plus a flag the app sends.
  Each route decides alone what members see while an edit waits, and no route locks the date row.
- What a person meets today: A waiting edit that removes a song deletes members' ready marks at once.
- Values today: publishedAt @ backend:Sources/App/Models/ChurchDataModels.swift:162; firstPublishedAt @ backend:Sources/App/Models/ChurchDataModels.swift:164; publishedSetlist (the members' copy) @ backend:Sources/App/Models/ChurchDataModels.swift:166; keepPublished @ backend:Sources/App/Handlers/ChurchDataDTOs.swift:150; edited @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:696; setlistEdited @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:561; returnToDraft @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:466; SetlistPhase (app copy of the rule) @ ios/PraiseLineup/Domain/Schedule.swift:27
- States today: never published (firstPublishedAt empty); published (publishedAt set, no copy); edit waiting (publishedAt empty, copy kept); unnamed: published with a stale copy left behind; unnamed: published while showing an edit nobody published; deleted (deletedAt set)
- Faults as the second reader left them:
  - [confirmed, a person meets it] A team tempo save that read the date while an edit waited writes the old copy back after a publish.
    The date is then published with a copy, and deleting a song only in that copy answers 409.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:786-799 against :646; check at :221-225
  - [confirmed, a person meets it] A lineup or script-note save that read the date while an edit waited, and lands after a publish, skips the return to draft.
    Members then see an edit nobody published.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:679, :697, :562, :716
  - [confirmed, a person meets it] The server trusts keepPublished.
    A phone that queued a chart tweak offline sends its whole stale list with it, and members see that list at once with no draft.
    The app decides what a tweak is.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:442-443; ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:44-48; backend:Sources/App/Handlers/ChurchDataRoutes.swift:697; backend:docs/TECH-SPEC.md:224
  - [confirmed, a person meets it] While an edit waits, reads use the copy, a tempo save writes both, ready marks use live rows, the reminder uses both.
    TECH-SPEC 3i documents most.
    Live follow sends draft places; the app falls back to song id.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:441-447, :786-798, :812, :907-912; backend:Sources/App/Reminders.swift:104-108; ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:75-78
  - [confirmed, a person meets it, loses work] A waiting edit that removes a song deletes members' ready marks by cascade and unshares the leader's notes at once, though members still see the song.
    Putting it back makes a new row; neither returns.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:699-701, :596-604; backend:Sources/App/Migrations/Migrations.swift:174
  - [confirmed, a person meets it, loses work] A lineup save replaces the whole list with no version check.
    A stale list that names a row another leader removed answers 404, and the app drops the whole edit as refused.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:678-717, :689; ios/PraiseLineup/Sync/SyncEngine.swift:123-124
  - [confirmed, a person meets it] A set change reaches members at once while published, but waits behind the copy while an edit waits.
    This keeps the copy's songs and sets consistent and the spec says sets are not an edit.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:583, :445; backend:docs/TECH-SPEC.md:224
  - [confirmed, a person meets it] Publish reads first-publish before writing.
    A publish the app sends again after a lost answer, while the first still runs, also reads it empty, so the team gets two Setlist published pushes.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:638-648
  - [confirmed, a person meets it] A leader who empties a published setlist gets phase none and no publish move, while the server keeps the members' copy.
    Members keep the old songs until songs are added and published.
    Where: ios/PraiseLineup/Domain/Schedule.swift:55-56, :61-62; ios/PraiseLineup/Domain/ChurchStore+Lineup.swift:49; backend:Sources/App/Handlers/ChurchDataRoutes.swift:697, :441
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, likely] A team tempo save that lands while a leader publishes writes the old copy back.
    The date is then published with a stale copy, so deleting a song in it answers 409.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:786-799 against backend:Sources/App/Handlers/ChurchDataRoutes.swift:646
  - [stale-answer, likely] A lineup or script note save that read the date while an edit waited, and lands after a publish, skips the return to draft.
    Members then see an edit nobody published.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:679, backend:Sources/App/Handlers/ChurchDataRoutes.swift:697, backend:Sources/App/Handlers/ChurchDataRoutes.swift:562
  - [duplicated-rule, likely] The app sends keepPublished whenever its own copy reads published.
    The server checks nothing, so a phone holding a stale list replaces a published setlist with no draft.
    The spec says it is only for a key or tempo.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:432-444; backend:Sources/App/Handlers/ChurchDataRoutes.swift:697; backend:docs/TECH-SPEC.md:224
  - [inconsistent, shown] While an edit waits, routes disagree on the members' setlist: reads use the copy, a tempo save writes both, ready marks use live rows, the reminder uses songs in both, and live follow sends the leader's draft place.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:441-447, backend:Sources/App/Handlers/ChurchDataRoutes.swift:786-798, backend:Sources/App/Handlers/ChurchDataRoutes.swift:812, backend:Sources/App/Handlers/ChurchDataRoutes.swift:819, backend:Sources/App/Handlers/ChurchDataRoutes.swift:905; backend:Sources/App/Reminders.swift:104-108
  - [inconsistent, shown] A waiting edit that removes a song deletes members' ready marks on it and unshares the leader's notes at once, though members still see the song.
    Putting it back restores neither.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:699-701, backend:Sources/App/Handlers/ChurchDataRoutes.swift:596-604; backend:Sources/App/Migrations/Migrations.swift:174
  - [other, likely] A lineup save replaces the whole list with no version check, unlike a song save, so two leaders saving one date overwrite each other with no conflict answer.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:678-717 against backend:Sources/App/Handlers/ChurchDataRoutes.swift:197-200
  - [inconsistent, shown] A set change reaches members at once while the date is published, but waits behind the copy while an edit waits.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:583, backend:Sources/App/Handlers/ChurchDataRoutes.swift:445; backend:docs/TECH-SPEC.md:224
- Shape after: type SetlistPublication with after(event) -> (SetlistPublication, [Effect]) and membersSetlist(), the one read every route uses. | states neverPublished; published; editWaiting(copy); deleted | events editSetlist; tweakKeyOrTempo; changeSets; saveTeamTempo; publish; delete | home backend:Sources/App/Models/SetlistPublication.swift | removes The separate copy checks in sundayDTOs, putLineupTempo, listReady, setReady, deleteSong, the reminder and putLive, and the two ad hoc edited tests in putLineup and updateSunday.
- First fix: Lock the date row with SELECT FOR UPDATE inside one transaction in publish, lineup, date and tempo saves, read the publish columns inside it, and accept keepPublished only when kept rows change just key or tempo.
- Second reader's summary: The races and the waiting-edit gaps are in the code.
  Corrections: the live-follow line is the publish guard, and the app finds the song by id; the proposed lock and type fix neither the overwrite nor the stale 404; a retried publish pushes twice; an emptied setlist cannot be published.
- Missed in it: The retried publish that pushes twice.
  The emptied setlist with no publish move.
  Ready marks deleted by cascade send no tombstone, so a member's phone keeps showing them. deleteSong and putLineup do not lock each other (listed under missed).
- Shape holds: A date-row lock taken first in every date write removes the three races and the double push.
  It leaves the overwrite and the stale 404: those need a lineup baseVersion and an app 409 path.
  Keeping ready marks during a wait needs soft-deleted lineup rows in about nine queries.
- Break risk (finder): Keeping ready marks while an edit waits needs one new nullable column on lineup_songs, an additive migration that rewrites no rows.
  API shapes stay.
  PublishedSetlistTests, ReminderTests, LiveFollowTests and ChurchDataTests.notes pin today's answers.
  Checking keepPublished turns an older app's tweak on a stale list into a draft.
- Break risk (second reader): PublishedSetlistTests pins a 404 on a removed song's ready mark and the tempo split.
  Checking keepPublished turns an older app's offline tweak into a draft its leader does not expect.
  A baseVersion needs a contract file and app work.
  Soft-deleted rows touch every LineupSong reader, the reminder included.
- Tests: PublishedSetlistTests, ReminderTests and LiveFollowTests pin today's routes.
  The shape allows unit tests of after(event) for every state and event, and route tests that run publish beside a tempo save.
- For people: Members never see an edit nobody published, and a waiting edit keeps their ready marks and shared notes until a leader publishes it.
- For developers: Seven routes each reread three columns today.
  One type names the states and moves, and a plain unit test reaches every move without a database.
- For agents: An agent reads SetlistPublication.after to learn what members see while an edit waits, instead of tracing seven routes.
  Android copies one table.
- Direction: {"name": "Row lock plus one type", "tradeoff": "Removes the races and names every state in one file.
  Locks must stay short, and each route's answer must stay the same for older apps."}
- Direction: {"name": "Optional lineup baseVersion like songs", "tradeoff": "Stops two leaders overwriting each other with a 409, but older apps that omit it keep last write wins, and the states stay unnamed."}
- Owner question as the finder asked it: While an edit waits, should a leader be able to discard it and return to the published setlist?
  No such move exists today.
- Second reader's reason: Seven routes reread three columns and three races are real.
  Build the lock and one type first; decide the version check and kept ready marks as separate steps.
- Overlaps: PLS-491 changes who reads a date; PLS-286 must read the same rule; the app's SetlistPhase holds the other half.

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

### The audit's records

#### Can't make it answers (`cant-make-it-two-copies`)

- Area: server-data.
  Stands: new.
  My decision: small fix (App needs).
- Finder: size M, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size M, payoff 3, decision first-fix-only.
- In one line: A member's can't make it answer is a server row and a set on one phone.
  The server returns it only to leaders, so a second phone shows it as not given.
- What a person meets today: A member's own answer is missing on a second phone or after a reinstall.
- Values today: SundayUnavailable row @ backend:Sources/App/Models/ChurchDataModels.swift:234; markUnavailable @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:848; unmarkUnavailable @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:878; listUnavailable (leaders only) @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:840; sync.cantMake @ ios/PraiseLineup/Sync/ChurchState+Sync.swift:499; pullUnavailable (leaders only) @ ios/PraiseLineup/Sync/SyncEngine.swift:314
- States today: no answer; can't make it (row on the server); answer queued on this phone only; unnamed: row on the server, this phone shows no answer; unnamed: answer kept after the date moved
- Faults as the second reader left them:
  - [confirmed, a person meets it] A member's own answer is not in GET sundays or /changes, and only leaders can list answers.
    A second phone or a reinstall shows the date as not answered.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:840-844; backend:Sources/App/Handlers/ChurchDataDTOs.swift:196-212; ios/PraiseLineup/Sync/ChurchState+Sync.swift:499
  - [confirmed, a person meets it] Moving a date to another day clears the reminder mark but keeps answers given for the old day, and the reminder still skips those people.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:566-576; backend:Sources/App/Reminders.swift:110
  - [confirmed, a person meets it] pullUnavailable reads only dates the leader's phone holds as published.
    A date with a waiting edit reads draft for a leader, so answers given on it never reach the leader's Schedule.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:318; ios/PraiseLineup/Domain/Schedule.swift:61-62; backend:Sources/App/Handlers/ChurchDataRoutes.swift:851
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] A member's own answer is not in GET sundays or /changes, and only leaders can list answers.
    A second phone or a reinstall shows the date as not answered.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:840-844; ios/PraiseLineup/Sync/SyncEngine.swift:314-315; backend:docs/TECH-SPEC.md:168
  - [stale-answer, shown] Moving a date to another day keeps answers given for the old day, and the reminder still skips those people.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:566-576; backend:Sources/App/Reminders.swift:110
- Shape after: type CantMakeAnswer, none or cantMake per person and date, returned to its owner on every date read and set by mark and unmark. | states none; cantMake | events mark; unmark; dateMoved; dateRemoved | home backend:Sources/App/Handlers/ChurchDataRoutes.swift, beside markUnavailable, with a field on SundayDTO | removes The phone's cantMake set as the source of truth.
  It stays only as the queue of answers not yet sent.
- First fix: Send the caller's own answer as an optional field on each date in GET sundays and /changes, touch the date on mark and unmark, and have the app read that field.
- Second reader's summary: Both faults hold.
  The finder missed a third: a leader's own app skips can't-make lists on dates whose edit waits, because the leader's phase reads draft there, though the server takes answers on them.
  The first fix is sound but does not cover that.
- Missed in it: The leader-side draft skip above.
  An answer stays after its owner leaves the date's team or the group; only the reminder filters by membership.
  The answer has no updated time, so no phone learns of an unmark except by rereading the whole list.
- Shape holds: Returning the caller's own answer on each date fixes the second-phone fault.
  Touching the date bumps it for every reader, so each phone pulls that date again; cheap.
  It does not fix the leader-side skip: the app's filter must also take dates whose first publish is set.
- Break risk (finder): Older apps ignore an optional new field and keep their own set.
  Touching the date makes older phones pull it again, which they already handle.
  No migration.
  The saved contract answers need recording and syncing to the app.
- Break risk (second reader): A new optional SundayDTO field needs the saved contract answers recorded and synced to the app; older apps ignore it.
  No migration.
  Clearing answers on a move changes behaviour people may rely on, so it waits for the owner's answer.
- Tests: Route tests that a member's own answer appears in GET sundays and /changes after mark and goes after unmark.
  An app test that a fresh install shows the answer.
- For people: A member sees their own answer on every phone and after a reinstall, so they stop answering twice.
- For developers: One source holds the answer today split across a row and a phone set.
  Route tests read it in one DTO field.
- For agents: An agent reads one SundayDTO field instead of reconciling a local set with a leaders-only list.
- Owner question as the finder asked it: When a leader moves a date to another day, should can't make it answers given for the old day be cleared?
- Second reader's reason: A field and a touch fix the visible fault without a new type.
  Fix the leader-side filter in the same change.
- Overlaps: PLS-286: an Android app has no local set and needs the answer from the server.

#### Follow the leader position age (`live-position-freshness`)

- Area: server-data.
  Stands: new.
  My decision: fold (Leader follow).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 2, decision first-fix-only.
- In one line: The server keeps a leader's position until the leader stops.
  Only the app decides a position older than 4 hours is stale.
- What a person meets today: The server keeps an old position with no end.
- Values today: SundayLive.updatedAt @ backend:Sources/App/Models/ChurchDataModels.swift:229; putLive upsert @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:907; deleteLive @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:917; freshFor @ ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:53
- States today: nobody leading (no row); leading (fresh row); stale row (older than 4 hours, app side only); unnamed: row left by a leader app closed offline
- Faults as the second reader left them:
  - [confirmed] The 4-hour freshness rule lives only in the app, so another client would have to copy it to give the same answer.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:53, :75; backend:Sources/App/Handlers/ChurchDataRoutes.swift:888-895; backend:docs/TECH-SPEC.md:240
- Faults as the finder wrote them (kind, reach):
  - [duplicated-rule, na] The 4-hour freshness rule lives only in the app, so an Android app would have to copy it to give the same answer.
    Where: ios/PraiseLineup/Screens/Stage/LeaderFollow.swift:53,75; backend:docs/TECH-SPEC.md:240; backend:Sources/App/Handlers/ChurchDataRoutes.swift:888-895
- Shape after: type getLive answers none for a row older than 4 hours, so the server holds the freshness rule. | states none; leading | events put; stop; expire | home backend:Sources/App/Handlers/ChurchDataRoutes.swift, in getLive | removes The app's check as the only guard.
  It can stay as a second check.
- First fix: GET live answers 404 for a row whose updatedAt is older than 4 hours, the answer it gives when nobody leads.
- Second reader's summary: The 4-hour rule is only in the app; the server answers any row.
  No person meets a fault today.
  Moving the rule helps a second client only if the app's copy then goes, since there is one server.
- Missed in it: A leader demoted mid-service cannot clear their own row; another leader can.
  Two leaders on one date overwrite each other and either one's stop clears both, as the spec says.
- Shape holds: A 404 for a row older than 4 hours puts the rule on the server.
  If the app keeps its check, the rule is in two places again; drop the app's copy once the server ships.
- Break risk (finder): Older apps already read 404 as nobody leading and already drop old rows, so they see the same thing.
  No migration.
  LiveFollowTests need a case for an old row.
- Break risk (second reader): Older apps already read 404 as nobody leading and drop old rows, so they see no change.
  LiveFollowTests and LeaderFollowTests need an old-row case.
  No migration.
- Tests: LiveFollowTests and the app's LeaderFollowTests cover today's rule.
  Add a route test that an old row answers 404.
- For people: none
- For developers: The rule lives in one place on the server and a route test reaches it.
- For agents: An agent and the Android app read freshness from the server's answer.
- Second reader's reason: Cheap and safe, and the planned Android app gets one answer.
  Nobody using the app gains today.
- Overlaps: PLS-286: an Android app would otherwise copy the 4-hour rule.

#### Push token life (`device-token`)

- Area: server-data.
  Stands: new.
  My decision: fold (Push device).
- Finder: size S, payoff 2, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size M, payoff 2, decision first-fix-only.
- In one line: A device row lives until the app deletes it or 90 days pass.
  Tokens Apple refuses stay, and a failed sign-out delete keeps the old account's pushes.
- What a person meets today: The server never removes a token Apple reports as gone.
- Values today: Device row @ backend:Sources/App/Models/FeedModels.swift:44; registerDevice @ backend:Sources/App/Handlers/FeedRoutes.swift:287; unregisterDevice @ backend:Sources/App/Handlers/FeedRoutes.swift:306; Apple refusal only logged @ backend:Sources/App/LivePush.swift:31; 90-day cleanup @ backend:Sources/App/Push.swift:128; registered (memory only) @ ios/PraiseLineup/Notifications/PushModel.swift:103
- States today: registered; refused by Apple, still kept; unregistered (row deleted); removed after 90 days unseen; unnamed: phone signed out, row still on the account
- Faults as the second reader left them:
  - [confirmed] Tokens Apple refuses are logged and kept, so the server keeps sending to them until 90 days pass without a register.
    Where: backend:Sources/App/LivePush.swift:31-33; backend:Sources/App/Push.swift:128-129
  - [confirmed, a person meets it] Sign-out sends one unregister and ignores its failure.
    A phone signed out offline keeps getting the old account's pushes until someone signs in on it and the token moves.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:149-153; backend:Sources/App/Handlers/FeedRoutes.swift:294-298, :306-309
- Faults as the finder wrote them (kind, reach):
  - [other, na] Tokens Apple refuses are logged and kept, so the server keeps sending to them for up to 90 days.
    Where: backend:Sources/App/LivePush.swift:31-33; backend:Sources/App/Push.swift:128-129
  - [missing-move, likely] Sign-out sends one unregister and ignores its failure, so a phone signed out while offline keeps getting the old account's group pushes.
    Where: ios/PraiseLineup/Notifications/PushModel.swift:149-153; backend:Sources/App/Handlers/FeedRoutes.swift:306-309
- Shape after: type DeviceToken lifecycle: the server deletes a refused token, and the app queues its unregister until it is sent. | states registered; unregistered | events register; appleRefused; signOut; unseen90Days | home backend:Sources/App/LivePush.swift and ios/PraiseLineup/Notifications/PushModel.swift | removes Sends to dead tokens for up to 90 days, and the unregister that is sent once and forgotten.
- First fix: Delete the device row when Apple answers Unregistered or BadDeviceToken, and have the app queue its unregister so it is sent once the phone is online.
- Second reader's summary: Both faults hold.
  The queued unregister costs more than stated: the app must keep the old account's session after sign-out until the delete goes through.
  Deleting refused tokens is a server half that stands alone; delete on Unregistered only.
- Missed in it: The token moves to whoever signs in next, which closes the gap then.
  Two registers of one token at once hit the unique index and answer 500.
- Shape holds: Deleting on Unregistered is safe.
  BadDeviceToken can mean a sandbox and production mix-up, so do not delete on it.
  The app queue needs the old session kept, or a sign-out that waits for the delete.
- Break risk (finder): No API change and no migration.
  A BadDeviceToken from a sandbox and production mix-up deletes a good row, which the app's next launch registers again.
  Older apps keep their one-shot unregister.
- Break risk (second reader): No API change and no migration.
  PushTests has three cases and no refusal stub, so a test needs a fake sender with a database.
  The sender then writes to the database inside a request, and that write must not fail the request.
- Tests: No test covers a refused token today.
  Add a push test with a stub sender that a refused token's row is deleted, and an app test for the queued unregister.
- For people: A phone signed out offline stops getting the old account's notifications once it is back online.
- For developers: Dead tokens leave the table, so push logs show real failures only.
- For agents: An agent finds each token outcome named in one place.
- Second reader's reason: Delete Unregistered tokens on the server now.
  The app's queued unregister is a separate app change with a session cost.

#### Feed post sent once (`post-send-once`)

- Area: server-data.
  Stands: new.
  My decision: small fix (App needs).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: Songs and dates hold send-once with a unique index.
  Posts only check first, so two sends at once make two posts and two pushes.
- What a person meets today: One tap can post twice when the server's answer is lost.
- Values today: Post.clientID @ backend:Sources/App/Models/FeedModels.swift:13; repeat check @ backend:Sources/App/Handlers/FeedRoutes.swift:139; post save @ backend:Sources/App/Handlers/FeedRoutes.swift:155; posts client_id with no index @ backend:Sources/App/Migrations/Migrations.swift:272; songs unique client id index @ backend:Sources/App/Migrations/Migrations.swift:284
- States today: not sent; posted; removed; unnamed: one send posted twice; unnamed: removed post posted again by a resend
- Faults as the second reader left them:
  - [confirmed, a person meets it] Two sends of one post at once both pass the repeat check and save, because posts have no unique index on client_id.
    The team gets two posts and two pushes.
    Where: backend:Sources/App/Migrations/Migrations.swift:270-277; backend:Sources/App/Handlers/FeedRoutes.swift:139-143, :155
  - [confirmed, a person meets it] A resend of a post removed meanwhile is posted again, because the repeat check skips removed posts.
    Songs and dates do the same on purpose.
    Where: backend:Sources/App/Handlers/FeedRoutes.swift:141; backend:Sources/App/Handlers/ChurchDataRoutes.swift:156, :523; backend:Sources/App/Migrations/Migrations.swift:280-284
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, likely] Two sends of one post at once both pass the repeat check and save, because posts have no unique index on client_id.
    The team gets two posts and two pushes.
    Where: backend:Sources/App/Migrations/Migrations.swift:270-277; backend:Sources/App/Handlers/FeedRoutes.swift:139-143, backend:Sources/App/Handlers/FeedRoutes.swift:155
  - [stale-answer, shown] A resend of a post that was removed meanwhile is posted again, because the repeat check skips removed posts.
    Where: backend:Sources/App/Handlers/FeedRoutes.swift:141
- Shape after: type createPost as send-once: a partial unique index on author and client id, and a resend returns the stored row in any state. | states posted; removed | events send; resend; remove | home backend:Sources/App/Handlers/FeedRoutes.swift, in createPost | removes The gap between check and insert, and the removed-post exception.
- First fix: Add a partial unique index on posts (author_id, client_id) where client_id is set, catch the constraint as createSong does, and match removed posts in the repeat check.
- Second reader's summary: The missing index holds.
  Correction: songs and dates also skip deleted rows when matching a resend, and their indexes leave deleted rows out, so matching removed posts breaks the house pattern the finder cites.
  Returning a removed post would also show the author an empty post.
- Missed in it: Songs and dates free their client id on delete by design.
  The word filter runs after the repeat check on purpose.
  Two reports or two first ready marks sent at once answer 500, a smaller send-once gap.
- Shape holds: A partial unique index on posts (author_id, client_id) where client_id is set and removed_at is empty, caught like createSong, removes the double post and matches songs and dates.
  Drop the removed-post match: PostDTO carries no removed flag.
- Break risk (finder): No API shape change.
  The new migration fails if the live database already holds two posts with one author and client id; check first.
  An older app's resend of a removed post gets the removed row back.
- Break risk (second reader): The index fails to build if the live database holds duplicate live posts; check first.
  FeedTests.repeatedSendIsOnePost stays green.
  No contract change if removed posts keep today's rule.
- Tests: FeedTests.repeatedSendIsOnePost covers sends one after another only.
  Add a test of two sends at once and one of a resend after removal.
- For people: One tap posts once and sends one notification.
- For developers: Posts use the same send-once pattern as songs and dates.
- For agents: An agent learns one send-once pattern for every row the app sends.
- Second reader's reason: One index and one catch end a double post and push.
  Keep removed posts out of the match.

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

### The audit's records

#### Who reads a shared note (`shared-note-visibility`)

- Area: server-data.
  Stands: new.
  My decision: small fix (Data fixes).
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: Who can read a shared note is worked out at read time from dates and teams, with its own date query.
  A change to either never reaches old or new readers.
- What a person meets today: Members can read a leader's shared note before the date is published.
- Values today: shared @ backend:Sources/App/Models/ChurchDataModels.swift:113; wasShared @ backend:Sources/App/Models/ChurchDataModels.swift:114; lineupSongID @ backend:Sources/App/Models/ChurchDataModels.swift:108; myLineupSongIDs @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:329; canSee @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:339; tombstone rule in /changes @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:960
- States today: private; shared on a lineup song; unshared (tombstone to others); detached (song taken out of the lineup); deleted; unnamed: shared on a draft never published
- Faults as the second reader left them:
  - [confirmed, a person meets it] Shared notes on a draft that was never published go to its team in listNotes and /changes, because myLineupSongIDs leaves out the first-publish rule.
    Whether the app draws them was not traced.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:332-333 against :457; :343-347, :958
  - [confirmed, a person meets it] Changing a date's team, or joining or leaving a team, changes no note row. /changes then sends no tombstone to old readers and no note to new ones.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:566-569, :951-952, :960; backend:Sources/App/Handlers/Routes.swift:548-563
  - [confirmed, a person meets it] The tombstone test needs unshared or deleted.
    A still-shared note a reader can no longer see sends nothing even when touched, though the comment says moved out of reach.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:960-961
  - [confirmed, a person meets it] While an edit waits, notes shared on a song only the draft holds reach members, because myLineupSongIDs reads live rows, while notes on songs it took out are unshared.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:335, :699-700
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, unknown] Shared notes on a draft that was never published are sent to its team, because myLineupSongIDs leaves out the rule that hides such drafts from members.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:332-333 against backend:Sources/App/Handlers/ChurchDataRoutes.swift:457
  - [stale-answer, shown] Changing a date's team, or joining or leaving a team, changes no note row. /changes then sends no tombstone to old readers and no note to new ones.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:566-569, backend:Sources/App/Handlers/ChurchDataRoutes.swift:951-952, backend:Sources/App/Handlers/ChurchDataRoutes.swift:960
- Shape after: type noteReaders(note) using the member date rule from sundayQuery, with notes touched on every move that changes it. | states private; shared; unshared; detached; deleted | events share; unshare; detach; delete; dateTeamChanged; dateFirstPublished | home backend:Sources/App/Handlers/ChurchDataRoutes.swift, beside canSee | removes The separate date query in myLineupSongIDs, and readers holding notes they lost access to.
- First fix: Filter myLineupSongIDs by firstPublishedAt and deletedAt like sundayQuery, and touch a date's shared notes when its team changes or it is first published, so /changes carries them.
- Second reader's summary: Both faults hold on the server.
  Correction: the first fix sends no tombstones, because /changes sends one only for a note unshared or deleted, not one moved out of a reader's reach.
  Notes shared on songs a waiting edit added also reach members before publish.
- Missed in it: The tombstone condition and the waiting-edit case above.
  Team membership changes live in Routes.swift, outside the finder's paths, and need the same touch.
  A detached note can never be shared again: updateNote cannot set a lineup song.
- Shape holds: Filtering myLineupSongIDs by first publish and deletion fixes the draft leak.
  Touching notes is not enough: the test at 960 must become was shared and the caller cannot see it.
  The team add and remove routes need the touch too.
- Break risk (finder): No API shape change and no migration.
  Touching notes sends a few more rows through /changes, which older apps already handle.
  ChurchDataTests.notes pins today's answers and needs a draft case.
- Break risk (second reader): No API shape change and no migration.
  Tombstones then go to every member for each touched out-of-reach note; older apps already apply them as deletions.
  ChurchDataTests.notes pins share and detach.
  A team change makes one larger /changes.
- Tests: ChurchDataTests.notes pins share and detach.
  Add route tests: no shared note on a never published draft, and a tombstone to the old team after a team change.
- For people: Members see a leader's shared note only once the date is published to them, and lose it when the date moves to another team.
- For developers: Two date queries hold the reader rule today.
  One rule then says who reads a date and its notes.
- For agents: An agent checks one function for note readers instead of comparing two date queries.
- Second reader's reason: One reader rule and a corrected tombstone test fix what people meet.
  A named type adds little over one function.
- Overlaps: PLS-491: a church-wide space changes who counts as a date's readers.

#### Reports on removed posts (`report-close`)

- Area: server-data.
  Stands: new.
  My decision: small fix (Data fixes).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: Removing a post leaves its reports open on the server.
  Only the app hides them and resolves them, so another client would list them.
- What a person meets today: A report stays open after its post is removed.
- Values today: Report.status @ backend:Sources/App/Models/FeedModels.swift:27; Post.removedAt @ backend:Sources/App/Models/FeedModels.swift:16; removePost @ backend:Sources/App/Handlers/FeedRoutes.swift:176; open filter in listReports @ backend:Sources/App/Handlers/FeedRoutes.swift:226; resolveReport @ backend:Sources/App/Handlers/FeedRoutes.swift:236; hiding reports on removed posts @ ios/PraiseLineup/Domain/ChurchStore+Team.swift:102
- States today: open; resolved; unnamed: open on a removed post
- Faults as the second reader left them:
  - [confirmed] removePost leaves the post's reports open and listReports keeps returning them.
    The app hides them and queues a resolve itself, so the rule lives on the client.
    Where: backend:Sources/App/Handlers/FeedRoutes.swift:176-186, :223-228; ios/PraiseLineup/Domain/ChurchStore+Team.swift:102, :140-150
  - [confirmed] An author who is not a leader removes their own post: their phone holds no reports, so no resolve is sent and the reports stay open on the server.
    Where: ios/PraiseLineup/Domain/ChurchStore+Team.swift:147-150; backend:Sources/App/Handlers/FeedRoutes.swift:224
- Faults as the finder wrote them (kind, reach):
  - [duplicated-rule, na] removePost leaves the post's reports open and listReports keeps returning them.
    The app hides them and queues a resolve itself, so the rule lives on the client.
    Where: backend:Sources/App/Handlers/FeedRoutes.swift:176-186, backend:Sources/App/Handlers/FeedRoutes.swift:223-228; ios/PraiseLineup/Domain/ChurchStore+Team.swift:102,140-144
- Shape after: type removePost resolves the post's open reports in the same transaction, so the server alone closes a report. | states open; resolved | events report; resolve; removePost | home backend:Sources/App/Handlers/FeedRoutes.swift | removes The app's own hiding of reports on removed posts.
- First fix: removePost resolves the post's open reports in the same transaction.
- Second reader's summary: Holds.
  Correction: only a leader's phone holds reports, so when an author removes their own post nobody resolves its reports.
  They stay open on the server for good, hidden only by the app's postRemoved filter.
- Missed in it: Reports on posts removed by their author.
  A leader whose phone has not yet pulled the report also resolves nothing when removing the post.
- Shape holds: Resolving the post's open reports inside removePost removes both.
  Filtering removed posts out of listReports would do the same without the one-time update.
- Break risk (finder): Older apps still send a resolve after removing a post; resolving a resolved report answers 200, so they see no error.
  Open reports already on removed posts need a one-time update.
- Break risk (second reader): Older apps still send a resolve after removing; resolveReport answers 200 again since it checks no status.
  Open reports on removed posts need a one-time update, or the list filter.
  No contract shape change.
- Tests: Add a feed test that removing a reported post empties the report list.
  SyncReportsTests covers the app side.
- For people: none
- For developers: The server alone closes a report, and a route test checks it.
- For agents: An agent reads one route to learn when a report closes.
- Second reader's reason: One transaction ends a client-only rule and an unbounded open list.
- Overlaps: PLS-286: an Android app would otherwise copy the hiding rule.

#### Person card linked to member (`person-link-race`)

- Area: server-data.
  Stands: new.
  My decision: small fix (Data fixes).
- Finder: size S, payoff 1, confidence medium, decision leave.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision first-fix-only.
- In one line: Linking a person card checks for an existing link outside the transaction, and no index holds one live card per member.
  Left as is: links are rare and leader-made.
- What a person meets today: Two requests at once can link one member to two cards.
- Values today: ChurchPerson.userID @ backend:Sources/App/Models/ChurchDataModels.swift:210; ChurchPerson.deletedAt @ backend:Sources/App/Models/ChurchDataModels.swift:214; linkPerson @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:1059; autoLinkPerson @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:1091; people table @ backend:Sources/App/Migrations/Migrations.swift:391
- States today: unlinked card; linked card; deleted card; unnamed: two live cards linked to one member
- Faults as the second reader left them:
  - [confirmed, a person meets it] Two links at once, or a link beside the auto-link on join, can tie two live cards to one member, since the checks run outside the transaction and no index holds one card.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:1064-1067, :1091-1097; backend:Sources/App/Migrations/Migrations.swift:391-400
  - [confirmed, a person meets it] Leaving or removal keeps the member's linked card.
    If a leader then adds a card with their name, rejoining links it too, because autoLinkPerson never checks for a card already linked.
    Where: backend:Sources/App/Handlers/Routes.swift:438-442, :637; backend:Sources/App/Handlers/ChurchDataRoutes.swift:1094-1096
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, likely] Two links at once, or a link beside the auto-link on join, can tie two live cards to one member, a state no screen expects.
    Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:1065-1067, backend:Sources/App/Handlers/ChurchDataRoutes.swift:1091-1097; backend:Sources/App/Migrations/Migrations.swift:391-400
- Shape after: type A partial unique index on people (church_id, user_id) for live cards, with the checks inside the transaction. | states unlinked; linked; deleted | events link; autoLink; unlink; delete | home backend:Sources/App/Migrations/Migrations.swift | removes The check-then-link gap.
- First fix: Add a partial unique index on people (church_id, user_id) where user_id is set and deleted_at is empty, and run the checks inside the transaction.
- Second reader's summary: Holds, and it is reachable without a race.
  Leaving a group keeps the member's linked card, and on rejoin autoLinkPerson links a second card with the same name.
  Still small, but not only a race.
- Missed in it: The leave and rejoin path.
  Account deletion removes linked cards (Routes.swift:294), but leaving a group does not, so a card stays linked to someone who is not a member, with their parts on coming dates.
- Shape holds: A partial unique index on people (church_id, user_id) for live cards stops two links. autoLinkPerson must then skip a member who already has a card, or the join fails on the index.
- Break risk (finder): The migration fails if the live database already holds two live cards for one member.
  No API change.
- Break risk (second reader): The migration fails if the live database already holds two live cards for one member; check first.
  Joining must not fail on the new index.
  No API change.
- Tests: Add a route test that two links at once give one success and one conflict.
- For people: none
- For developers: The database holds the one-card rule.
- For agents: An agent reads the rule in the schema.
- Second reader's reason: The leave path makes it reachable without timing.
  An index plus a skip in autoLinkPerson is small.

#### Song deleted while a lineup adds it (added by the second reader of server-data)

- My decision: small fix (Data fixes).
  Second reader: size S, payoff 2, decision first-fix-only.
- In one line: deleteSong checks lineup use and then marks the song deleted with no lock or transaction, while putLineup checks the song before inserting.
  A lineup can then hold a deleted song.
  The finder named this in notes only.
- What a person meets today: A lineup can hold a deleted song.
- Where: backend:Sources/App/Handlers/ChurchDataRoutes.swift:217-229, :684, :698-717, :943-945, :106
- Faults:
  - Two leaders at once: one deletes a song while the other adds it to a lineup; the row points at a deleted song (ChurchDataRoutes.swift:223-228 against :684, :714).
  - Phones then get the song with deletedAt from /changes and getSong answers 404 for a song a date still plays (ChurchDataRoutes.swift:943-945, :106).

#### Member leaves a group (added by the second reader of server-data)

- My decision: small fix (Data fixes).
  Second reader: size M, payoff 2, decision first-fix-only.
- In one line: Leaving or removal deletes the membership and team rows only.
  The member's parts on coming dates, linked card, ready marks and can't-make answers stay, and each reader decides alone what a non-member's row means.
- What a person meets today: A person who left keeps their parts on coming dates.
- Where: backend:Sources/App/Handlers/Routes.swift:438-442; backend:Sources/App/Reminders.swift:115-117; backend:Sources/App/Handlers/ChurchDataRoutes.swift:437-439, :742, :1094
- Faults:
  - Parts on coming dates keep the departed member's id; GET sundays still lists them (ChurchDataRoutes.swift:437-439) while the reminder skips them silently (Reminders.swift:115-117).
  - putRoles answers 404 for a rota naming a non-member (ChurchDataRoutes.swift:742); whether the app drops such parts first (SyncEngine.swift:143-146) was not traced.
  - The linked card stays linked, which opens the second-card path in person-link-race (Routes.swift:438-442).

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

### The audit's records

#### Making or joining a group twice (`group-create-join-repeat`)

- Area: server-account.
  Stands: new.
  My decision: small fix (Account fixes).
- Finder: size M, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size M, payoff 3, decision first-fix-only.
- In one line: The server has no repeat key for making a group and refuses a repeated join.
  A lost answer to a create makes a second group; a member who opens their own group's link sees an error.
- What a person meets today: A lost answer leaves a second, empty group.
- Values today: createChurch body, no client id @ backend:Sources/App/Handlers/Routes.swift:363-389; member check outside the transaction @ backend:Sources/App/Handlers/Routes.swift:626-629; memberships unique(user_id, church_id) @ backend:Sources/App/Migrations/Migrations.swift:59; madeGroup and madeRequest retry guard @ ios/PraiseLineup/Account/AccountModel.swift:292-304; CreateChurchBody @ ios/PraiseLineup/Account/Models.swift:41
- States today: no group; group made, answer delivered; group made, answer lost: retry makes a second; already a member, accepts again: 409; two accepts at once: one server error
- Faults as the second reader left them:
  - [confirmed, a person meets it] A create whose answer is lost throws before madeGroup is set, so the next tap posts again and the server makes a second group with the same name.
    Where: backend:Sources/App/Handlers/Routes.swift:363-389; ios/PraiseLineup/Account/AccountModel.swift:292-298
  - [confirmed, a person meets it] A signed-in member who opens their own group's invite link reaches the join page, sees the preview, taps Join and gets the failure line Already a member.
    Where: backend:Sources/App/Handlers/Routes.swift:626-629; ios/PraiseLineup/Domain/FirstRunFlow.swift:105-110; ios/PraiseLineup/Account/AccountModel.swift:324-332
  - [confirmed, a person meets it] Two accepts at once both pass the member check outside the transaction; the second insert breaks the unique key and answers 500.
    The app's busy flag stops a double tap, so it needs two devices.
    Where: backend:Sources/App/Handlers/Routes.swift:626-637; backend:Sources/App/Migrations/Migrations.swift:59; ios/PraiseLineup/Account/AccountModel.swift:460-463
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, likely] A create whose answer is lost throws before madeGroup is set, so the next tap sends a second create and the server makes a second group.
    PLS-398 guards only a made group whose load failed.
    Where: backend:Sources/App/Handlers/Routes.swift:363-389; ios/PraiseLineup/Account/AccountModel.swift:292-304
  - [inconsistent, shown] Accept answers 409 Already a member, while the app's join expects a repeat to succeed and keep the group's card.
    A member who taps their own group's link sees an error.
    Where: backend:Sources/App/Handlers/Routes.swift:626-629; ios/PraiseLineup/Account/AccountModel.swift:324-332
  - [inconsistent, likely] Two accepts at once both pass the member check, which runs outside the transaction.
    The second insert hits the unique key and answers a server error instead of the group.
    Where: backend:Sources/App/Handlers/Routes.swift:626-637; backend:Sources/App/Migrations/Migrations.swift:59
- Shape after: type Repeat-safe createChurch and acceptInvite: create keys on (created_by, client_id); accept returns the existing membership.
  No new type is needed. | states no group; member; creator | events create(clientID); accept(code); repeat | home backend:Sources/App/Handlers/Routes.swift | removes The second group from a lost answer, the 409 on a repeated join, the server error on a double tap, and the app comment explaining the server's missing repeat check.
- First fix: createChurch takes an optional clientID with a partial unique index on (created_by, client_id), as songs and sundays have, and returns the existing group on a repeat.
  Accept answers 200 with the existing membership instead of 409.
- Second reader's summary: POST /churches still has no repeat check; PLS-398 only reuses a made group whose load failed.
  A repeated accept answers 409 Already a member, which the join page shows.
  Correction: the double accept needs two devices, since the busy flag blocks a second tap.
- Missed in it: A member accepting an invite for another team of the same group: today 409; the fix must say whether they join that team. usedCount must not grow on a repeat.
  Nothing tells the person a second group was made; GET /churches lists both under one name.
- Shape holds: Yes for a retry within one launch. madeRequest lives in memory (AccountModel.swift:26), so a clientID must be saved with the draft to survive a quit.
  The partial unique index needs a new migration on churches.
  Accept must return the membership unchanged, with no team or role change.
- Break risk (finder): FlowTests line 99 pins the 409 and must change.
  Older apps send no clientID and keep today's create behaviour.
  On join, older apps get 200 where they got 409, which their join code already treats as success.
  Additive migration: one nullable column and a partial index, no row rewrite.
- Break risk (second reader): FlowTests line 99 expects 409 and must change.
  Older apps send no clientID and keep today's create; Vapor ignores an unknown body field, so a new app also works with an older server.
  Older apps treat 200 on accept as joined. church-create.json and invite-accept.json keep their shape.
- Tests: FlowTests 'invites' (line 86) pins the 409; nothing tests a repeated create.
  After: server tests for a repeated create and accept returning the same group, and an app test that retries keep one clientID.
- For people: A lost answer no longer leaves a second empty group to find and delete.
  Opening your own group's invite link opens the group instead of showing an error.
- For developers: Groups follow the same repeat rule as songs and sundays (M007, M008).
  A server test can send one create twice and expect one group.
- For agents: One repeat pattern, clientID plus a partial unique index, covers every create.
  An agent no longer meets an app-side workaround for a server gap.
- Second reader's reason: Two route changes and one additive migration remove both faults a person meets; a new type adds nothing here.
- Overlaps: PLS-286's Android app would send the same clientID.
  PLS-399 reads these answers for the app's session value.

#### The minimum app version gate (`version-gate`)

- Area: server-account.
  Stands: new.
  My decision: small fix (Account fixes).
- Finder: size S, payoff 4, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: The minimum lives in a setting and a database row, and the app keeps copies it never reads.
  The owner can save a minimum that refuses every app, the owner's own too.
- What a person meets today: One mistyped version locks every app out of syncing.
- Values today: MIN_APP_VERSION @ backend:Sources/App/configure.swift:26; app_config.min_app_version via putConfig @ backend:Sources/App/Handlers/AdminRoutes.swift:265-278; effectiveMinimumVersion @ backend:Sources/App/Handlers/AdminRoutes.swift:139-143; gate exemptions @ backend:Sources/App/AppVersion.swift:38; SyncEngine.Status.updateRequired @ ios/PraiseLineup/Sync/SyncEngine.swift:105; AppStatus.minimumAppVersion @ ios/PraiseLineup/Account/AppStatus.swift:76; switch minAppVersion @ ios/PraiseLineup/Account/AppStatus.swift:19
- States today: no minimum: every app served; minimum at or below this app: served; minimum above this app: 426; minimum above every app: owner locked out
- Faults as the second reader left them:
  - [confirmed, a person meets it] A saved minimum above the newest app answers 426 to every app on every route, /admin/config included, so the owner's page cannot undo it; a request with no version header still can.
    Where: backend:Sources/App/Handlers/AdminRoutes.swift:265-278; backend:Sources/App/AppVersion.swift:38-43
  - [confirmed] AppStatusModel keeps minimumAppVersion and never reads it; isEnabled has no callers, so a switch's minAppVersion is applied nowhere.
    Where: ios/PraiseLineup/Account/AppStatus.swift:76, 113-116, 126; backend:Sources/App/Handlers/AdminRoutes.swift:319
  - [confirmed, a person meets it] GET /admin/config answers the stored minimum, not the effective one, so when MIN_APP_VERSION is higher the owner's page shows a minimum that is not the one applied.
    Where: backend:Sources/App/Handlers/AdminRoutes.swift:139-143, 190-193; ios/PraiseLineup/Screens/OwnerAdminScreen.swift:116
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] putConfig saves any minimum without comparing it to the caller's own version.
    A minimum above the newest app answers 426 on every route, /admin/config included, so the owner's app cannot undo it.
    Where: backend:Sources/App/Handlers/AdminRoutes.swift:265-278; backend:Sources/App/AppVersion.swift:38
  - [duplicated-rule, na] The app stores app-status minimumAppVersion and never reads it. isEnabled has no callers and ignores a switch's minAppVersion, which the server also does not apply.
    Where: ios/PraiseLineup/Account/AppStatus.swift:76, 113-116, 126; backend:Sources/App/Handlers/AdminRoutes.swift:319
- Shape after: type VersionGate.verdict(sent:minimum:path:) -> served | updateRequired | exempt, used by the middleware and by putConfig to refuse a lockout. | states served; updateRequired; exempt | events request; setMinimum | home backend:Sources/App/AppVersion.swift | removes The owner lockout, the app's unread minimum copy and the unapplied switch minimum.
- First fix: putConfig refuses a minimum above the X-App-Version the owner's own app sent, with words saying why.
  A request without the header stays allowed for tests and tools.
- Second reader's summary: putConfig saves any minimum, and the gate then refuses the owner's own app on /admin/config.
  Correction: a request without X-App-Version is still served, so the owner can undo it with a tool or the database, not from the app.
  Meanwhile every member gets 426 with no update to install.
- Missed in it: The MIN_APP_VERSION setting, which the owner's page can neither see nor lower; a stored minimum below it has no effect.
  The exempt paths are a hand-written list in the middleware (AppVersion.swift:38).
- Shape holds: Yes.
  The lockout guard should compare with the caller's X-App-Version and skip when the header is missing.
  ConfigDTO should also carry the effective minimum so the page shows what applies.
  Removing the app's unread copy is a separate cleanup.
- Break risk (finder): AdminTests line 41 and MinimumVersionTests lines 20 and 39 pin the gate and still pass.
  Older apps see no change.
  A putConfig without a version header must keep working for tests.
  No migration.
- Break risk (second reader): AdminTests line 41 and MinimumVersionTests 20 and 39 keep passing; those tests send no version header, so the guard skips them.
  An effective field on ConfigDTO is additive for older owner apps.
  No migration.
- Tests: MinimumVersionTests (20, 39) and AdminTests 'minimum version' (41).
  Nothing tests a minimum above the caller.
  After: a putConfig lockout test and verdict table tests.
- For people: The owner can no longer lock every member, and themselves, out of syncing with one mistyped version.
- For developers: One verdict function decides served or 426 and is testable without HTTP.
  The app's unread copies are removed or wired, leaving one minimum per end.
- For agents: AppVersion.swift alone answers which app versions are served.
  An agent no longer has to learn that two app copies are unused.
- Second reader's reason: A small guard removes the lockout.
  A way out already exists outside the app, so the payoff is 3, not 4.
- Overlaps: PLS-399 reads the 426 for the app's session value.

#### Sign-ins that open one account (`sign-ins-identity`)

- Area: server-account.
  Stands: new.
  My decision: small fix (Account fixes).
- Finder: size M, payoff 4, confidence high, decision first-fix-only.
  Second reader: verdict holds, size M, payoff 4, decision first-fix-only.
- In one line: An account holds an Apple id, a Google id or both, with no named states.
  Apple's notices act on the whole account, so an Apple deletion removes an account Google still opens.
- What a person meets today: Apple's notice deletes an account that Google still opens.
- Values today: User.appleUserID and googleUserID @ backend:Sources/App/Models/Models.swift:13-15; User.appleRefreshToken @ backend:Sources/App/Models/Models.swift:19; users_has_sign_in check @ backend:Sources/App/Migrations/Migrations.swift:499; findOrCreateUser and findOrCreateGoogleUser @ backend:Sources/App/Handlers/Routes.swift:94-114; appleAccountEvent @ backend:Sources/App/Auth/AppleAccount.swift:212-230; AccountSnapshot.signedInWith @ ios/PraiseLineup/Account/Models.swift:97; UserDTO.signIns @ ios/PraiseLineup/Account/Models.swift:37
- States today: Apple only; Google only; both linked; Apple access turned off: token cleared, all sessions gone; neither: refused by the table check
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] Apple's account-delete notice runs removeAccount for an account Google also opens; groups where the person is alone are deleted with their songs and dates.
    Where: backend:Sources/App/Auth/AppleAccount.swift:215, 223-224; backend:Sources/App/Handlers/Routes.swift:279-296
  - [confirmed, a person meets it] Apple's consent-revoked notice deletes every session of the account, Google ones included, because a session does not record its sign-in.
    Where: backend:Sources/App/Auth/AppleAccount.swift:218-221; backend:Sources/App/Models/Models.swift:32-45
  - [confirmed, a person meets it] A first Apple sign-in sent twice at once hits the unique Apple id and answers 500; the Google path catches the same error and reads the row again.
    Where: backend:Sources/App/Handlers/Routes.swift:94-102, 104-114
  - [confirmed, a person meets it] The delete words follow signedInWith, not signIns, so a linked account is told about one of its two sign-ins.
    Where: ios/PraiseLineup/Screens/AccountExit.swift:25-28; ios/PraiseLineup/Account/Models.swift:97-103
  - [confirmed, a person meets it] There is no unlink move: a person who linked the wrong Apple or Google sign-in cannot remove it; only deleting the account clears it.
    Where: backend:Sources/App/Handlers/Routes.swift:20-27, 163-207
- Faults as the finder wrote them (kind, reach):
  - [other, shown] Apple's account-delete notice removes the whole account, though Google still opens it.
    Groups where the person is alone are deleted with their songs and lineups.
    Where: backend:Sources/App/Auth/AppleAccount.swift:223-224; backend:Sources/App/Handlers/Routes.swift:279-296
  - [inconsistent, shown] Apple's access-turned-off notice deletes every session of the account, Google sign-ins too, because a session does not record which sign-in made it.
    Where: backend:Sources/App/Auth/AppleAccount.swift:218-221; backend:Sources/App/Models/Models.swift:32-45
  - [inconsistent, likely] A first Apple sign-in sent twice at once can hit the unique Apple id and answer a server error.
    The Google path catches that and reads the row again; the Apple path does not.
    Where: backend:Sources/App/Handlers/Routes.swift:94-102, 104-114
  - [inconsistent, shown] The delete-account words name only the sign-in used on this phone, signedInWith, not every sign-in in signIns.
    A linked account is told about one of its two sign-ins.
    Where: ios/PraiseLineup/Screens/AccountExit.swift:25-28; ios/PraiseLineup/Account/Models.swift:97
- Shape after: type SignIns value (apple, google, both) on User with apply(_ notice: AppleNotice) -> [Effect], the one place deciding what each notice ends. | states apple; google; both | events signIn; link; appleAccessOff; appleAccountDeleted; deleteAccount | home backend:Sources/App/Auth/SignIns.swift (new) | removes The whole-account delete for a linked account, the two different first-sign-in paths, and the app's one-sign-in delete words.
- First fix: When Apple's account-delete notice names an account that Google also opens, remove the Apple id and token and keep the account.
  Catch the unique violation in findOrCreateUser as the Google path does.
- Second reader's summary: Apple's notices act on the whole account. account-delete removes an account Google still opens, with its solo groups and songs; consent-revoked ends Google sessions too.
  The first Apple sign-in lacks the Google path's unique catch.
  The delete words name only this phone's sign-in.
- Missed in it: Unlinking is missing. consent-revoked clears the Apple token but keeps appleUserID, so the next Apple sign-in opens the account and stores a new grant. testSignIn reuses the Apple path, so tests share its missing catch.
- Shape holds: Yes for notices.
  Ending only Apple sessions needs a nullable sign-in column on sessions; old rows stay null and must count as any sign-in.
  PLS-286's email codes add a third case, so the type must not assume two.
- Break risk (finder): AppleAccountTests lines 263 and 277 pin today's notice effects for Apple-only accounts, which stay the same.
  Older apps keep working; signIns already crosses as a list.
  No migration unless sessions gain a sign-in column, which would be nullable and additive.
- Break risk (second reader): AppleAccountTests 263 and 277 pin Apple-only effects, which stay.
  Keeping a linked account on account-delete changes what happens to its groups, and a new test must pin it.
  The sessions column is additive.
  Older apps already read signIns as an optional list.
- Tests: AppleAccountTests (263, 277), LinkSignInTests, GoogleSignInTests, ExistingAccountSignInTests.
  Nothing tests a notice for a linked account or two first sign-ins at once.
  After: apply(notice) table tests per sign-in mix.
- For people: A person who linked Google keeps their account and groups when their Apple account goes.
  A double tap on a first Apple sign-in no longer fails.
- For developers: Notice handling sits in one function that lists its effects.
  Each notice and sign-in mix becomes a unit test instead of a server round trip.
- For agents: One type names the sign-in mixes.
  An agent adding email codes for PLS-286 extends one enum instead of another nullable column and path.
- Owner question as the finder asked it: When Apple says a person deleted their Apple account but Google still opens their PraiseLineup account, should the server delete the account, or remove only the Apple sign-in and keep it?
- Second reader's reason: Two short route changes remove the lost groups and the 500.
  The full SignIns type can wait for PLS-286, which brings the third sign-in.
- Overlaps: PLS-286 adds email one-time codes, a third sign-in on the same users table, sessions and sign-in routes.

#### An invite code's life (`invite-life`)

- Area: server-account.
  Stands: new.
  My decision: small fix (Account fixes).
- Finder: size S, payoff 3, confidence high, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 3, decision first-fix-only.
- In one line: An invite is live while unexpired and its group active; nothing else ends it.
  It outlives a removed member's place and its maker's role, joins archived teams, and the app may share one about to expire.
- What a person meets today: A copied invite link can expire minutes later.
- Values today: Invite.expiresAt @ backend:Sources/App/Models/Models.swift:135; Invite.createdBy @ backend:Sources/App/Models/Models.swift:136; liveInvite @ backend:Sources/App/Handlers/Routes.swift:608-614; createInvite team check @ backend:Sources/App/Handlers/Routes.swift:587-588; DailyCleanup invite delete @ backend:Sources/App/Push.swift:126-127; InviteGuessLimit @ backend:Sources/App/Auth/RateLimit.swift:74-89; invite pick in load @ ios/PraiseLineup/Account/AccountModel.swift:205-213
- States today: live; expired, kept 30 days; group blocked: reads as not found; deleted by a leader or admin; team archived: still joins it; maker removed or demoted: still live
- Faults as the second reader left them:
  - [confirmed, a person meets it] removeMember detaches the person and leaves every invite live, so a removed person who kept the team's link can rejoin within seven days.
    Where: backend:Sources/App/Handlers/Routes.swift:496-505, 608-614
  - [cannot-happen-today] Neither createInvite nor liveInvite checks archived, but the app never archives teams or calls team routes, so only a direct API call reaches it.
    Where: backend:Sources/App/Handlers/Routes.swift:587-588, 608-614; ios/PraiseLineup/Account/AccountModel.swift:202-203
  - [confirmed, a person meets it] load takes the first live member invite in no set order and reuses it until it expires, so a leader can copy a link with minutes left.
    Where: ios/PraiseLineup/Account/AccountModel.swift:205-208; backend:Sources/App/Handlers/Routes.swift:574-578
  - [confirmed, a person meets it] A leader's invites outlive their demotion or removal, and the app has no way to cancel an invite although the server has DELETE.
    Where: backend:Sources/App/Handlers/Routes.swift:580-586, 600-606; ios/PraiseLineup/Account/AccountModel.swift:206-211
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] Removing a member detaches them and leaves every invite live.
    A removed person who kept the group's link can join again at once, with that invite's role.
    Where: backend:Sources/App/Handlers/Routes.swift:496-505, 608-614
  - [illegal-state, shown] Neither createInvite nor liveInvite checks whether the team is archived, so a newcomer can join an archived team.
    Where: backend:Sources/App/Handlers/Routes.swift:587-588, 608-614
  - [stale-answer, shown] The app shares the first live member invite it finds, which may expire within minutes.
    The link a leader copies then reads as not found or expired.
    Where: ios/PraiseLineup/Account/AccountModel.swift:205-208; backend:Sources/App/Handlers/Routes.swift:574-578
  - [missing-move, shown] Who may invite whom is checked only when an invite is made.
    A leader's invites stay live after that leader is demoted or removed, and the app has no way to cancel one.
    Where: backend:Sources/App/Handlers/Routes.swift:580-586, 600-606
- Shape after: type InviteState.of(invite, church, team, now) -> live | expired | groupBlocked | teamArchived, the one function preview, accept and the app's pick read. | states live; expired; groupBlocked; teamArchived; deleted | events create; accept; expire; delete; archiveTeam; removeMember | home backend:Sources/App/Handlers/Routes.swift | removes The archived-team join, one 404 answer for four different states, the guess count on a blocked group's link, and the near-expired shared link.
- First fix: liveInvite and createInvite refuse an archived team.
  The app shares the live invite that expires last, and makes a new one when that has under a day left.
- Second reader's summary: Invites end only by expiry, deletion or a blocked group.
  Faults 1, 3 and 4 hold.
  Correction: the app never creates, archives or edits teams, so the archived-team join needs a direct API call today.
  The near-expired shared link is the fault people meet most.
- Missed in it: The app's saved inviteCode is still shown offline after it expires (AccountModel.swift:41, 215). usedCount has no limit.
  Expired, blocked and unknown codes all answer one 404, so the join page says not live for each.
- Shape holds: Yes.
  One InviteState.of with a fixed date covers preview, accept and the app's pick.
  Ending invites when a member is removed is a policy choice that breaks links already shared, so it waits for the owner's answer.
- Break risk (finder): FlowTests 'invites' (line 86) pins accept, repeat, expiry and roles; those answers stay.
  Older apps keep the same 404 words.
  Ending invites on removal would break links people already shared.
  No migration.
- Break risk (second reader): FlowTests 'invites' (line 86) keeps its answers.
  Older apps read the same 404 words.
  Making a new invite when one has under a day left adds rows, which the cleanup deletes 30 days after expiry.
  No migration.
- Tests: FlowTests 'invites' (86) and AccessTests 'a team from another church' (223).
  Nothing tests an archived team, a removed member rejoining or the app's pick.
  After: InviteState.of table tests with fixed dates.
- For people: A copied invite link no longer expires minutes later, and nobody lands in an archived team.
  If the owner agrees, a removed member's kept link stops working.
- For developers: One function names why an invite is not live, instead of one 404 for four reasons.
  Each state becomes a unit test with a fixed date.
- For agents: liveInvite becomes the one place for invite rules.
  An agent no longer checks createInvite, the cleanup job and the app's pick separately.
- Owner question as the finder asked it: When an admin removes a member, should the group's open invite links stop working, so that person cannot rejoin with a link they kept?
  Today links stay live up to seven days.
- Second reader's reason: The near-expired link is the fault people meet; sorting by expiry and refreshing a short-lived invite in the app fix it without a new type.
- Overlaps: None filed.

#### A sign-in session's life (`session-life`)

- Area: server-account.
  Stands: new.
  My decision: small fix (Account fixes).
- Finder: size S, payoff 2, confidence high, decision first-fix-only.
  Second reader: verdict holds, size S, payoff 2, decision first-fix-only.
- In one line: Session moves are mostly in one middleware, but expired rows are never deleted, the spec lists a column the table lacks, and every way a session ends answers the same bare 401.
- What a person meets today: Nothing a person meets: ended sign-ins are never removed from the server.
- Values today: Session.expiresAt @ backend:Sources/App/Models/Models.swift:37; Tokens.lifetime and renewEvery @ backend:Sources/App/Auth/Auth.swift:91-93; SessionMiddleware @ backend:Sources/App/Auth/Auth.swift:122-136; signOut @ backend:Sources/App/Handlers/Routes.swift:250-254; DailyCleanup.run @ backend:Sources/App/Push.swift:124-135; sessions table spec @ backend:docs/TECH-SPEC.md:256; restore sign-out on 401 @ ios/PraiseLineup/Account/AccountModel.swift:136-137
- States today: live; live, renewed today; expired, row kept; signed out: row deleted; ended by Apple notice or account deletion
- Faults as the second reader left them:
  - [confirmed] DailyCleanup deletes old invites, devices, reports and away dates, but never sessions, so expired rows stay.
    Where: backend:Sources/App/Push.swift:121-135
  - [confirmed, a person meets it] Expiry, sign-out elsewhere, an Apple notice and account deletion all answer 401 with reason Unauthorized; perform() shows that word, because words() prefers any reason sent.
    Where: backend:Sources/App/Auth/Auth.swift:124-128; ios/PraiseLineup/Account/AccountModel.swift:465-468; ios/PraiseLineup/Account/APIClient.swift:134-137
  - [confirmed] TECH-SPEC lists sessions.last_used_at; neither the model nor M001 has it.
    Where: backend:docs/TECH-SPEC.md:256; backend:Sources/App/Models/Models.swift:32-45; backend:Sources/App/Migrations/Migrations.swift:17-24
  - [confirmed] DailyCleanup marks the day done before it runs and drops a failure, so a failed cleanup waits a full day; each server instance keeps its own day.
    Where: backend:Sources/App/Push.swift:114-119
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] Expired sessions are never deleted.
    DailyCleanup removes old invites, devices, diagnostics and away dates, but not sessions, so dead rows pile up.
    Where: backend:Sources/App/Push.swift:124-135
  - [inconsistent, shown] Expiry, sign-out elsewhere, an Apple notice and account deletion all answer a bare 401 Unauthorized.
    The app cannot tell a person why their sign-in ended.
    Where: backend:Sources/App/Auth/Auth.swift:124-128; ios/PraiseLineup/Account/AccountModel.swift:136-137
  - [inconsistent, na] TECH-SPEC lists a last_used_at column on sessions that the model and migrations do not have.
    Where: backend:docs/TECH-SPEC.md:256; backend:Sources/App/Models/Models.swift:32-45
- Shape after: type SessionMiddleware stays the one place for live and renew; its 401 carries a code, expired or unknown, from RefusalKind. | states live; renewDue; expired; ended | events signIn; use; signOut; expire; appleNotice; deleteAccount | home backend:Sources/App/Auth/Auth.swift | removes Dead session rows, the spec's missing column, and the app's guess about why a sign-in ended.
- First fix: Delete sessions 30 days past expiry in DailyCleanup, as invites are.
  Remove last_used_at from TECH-SPEC's sessions row.
- Second reader's summary: Live and renew sit in one middleware.
  Expired rows are never deleted, every session end answers a bare 401 whose reason Unauthorized is the word perform() shows, and TECH-SPEC lists a last_used_at column no migration made.
- Missed in it: The cleanup's day mark set before the run.
  Signing out offline leaves the server session live until it expires 90 days later, as the app's comment says (AccountModel.swift:179-191).
- Shape holds: Yes.
  The first fix is one delete in DailyCleanup and one line in TECH-SPEC.
  A typed 401 code belongs to refusal-kinds, not here.
- Break risk (finder): FlowTests lines 23 and 32 pin expiry and daily renewal and still pass.
  Deleting rows long past expiry changes no answer; the app already gets 401.
  No schema migration; one delete in the daily job.
- Break risk (second reader): FlowTests 23 and 32 keep passing.
  Deleting rows long expired changes no answer.
  Adding a sessions count to run()'s answer touches its callers in AwayTests and FeedTests.
  No migration.
- Tests: FlowTests 'an expired session' (23) and 'renewed at most once a day' (32).
  Nothing tests session cleanup.
  After: a DailyCleanup test removing old expired sessions and keeping live ones.
- For people: none
- For developers: Session moves already sit in one middleware.
  The fix removes dead rows and a documented column that does not exist.
- For agents: The spec matches the table, so an agent trusting TECH-SPEC is not misled about last_used_at.
- Second reader's reason: Housekeeping and a document fix.
  The only change a person meets is the 401 wording, which belongs to refusal-kinds.
- Overlaps: PLS-399 builds the app's session value and reads this 401.
  A typed 401 code would come from refusal-kinds.

#### What deleting an account does to groups (added by the second reader of server-account)

- My decision: small fix (Account fixes).
  Second reader: size S, payoff 3, decision first-fix-only.
- In one line: deleteMe and removeAccount decide which groups go with an account, but the app's delete words, openapi.yaml and the privacy page all say group songs stay.
  A person alone in a group loses its songs unwarned.
- What a person meets today: The delete words say group songs stay, yet a group of one is deleted.
- Where: backend:Sources/App/Handlers/Routes.swift:259-297, 432-435; ios/PraiseLineup/Screens/AccountExit.swift:25-31; backend:openapi.yaml:107; backend:Sources/App/Handlers/PublicPages.swift:46; ios/PraiseLineup/Account/AccountModel.swift:336-341
- Faults:
  - The app says church or band songs stay with the group (AccountExit.swift:29-31); the server deletes a group where the person is alone, with its songs and dates (Routes.swift:286-287, 432-435).
  - openapi.yaml:107 and the privacy page (PublicPages.swift:46) also say church songs stay, which is false for a group with one member.
  - The 409 Hand over your church names no group (Routes.swift:267); the app hands over only the open group (AccountModel.swift:336-341), so a person in several groups must search for it.

## Change 37: Last admin (the server, row Server accounts)

- Kind: one value built as a machine.
- Waits for: only the change before it in its row, if any.
- Places it takes: The last admin of a group (`last-admin-rule`).

What to build:

- One verdict function in one locked transaction replaces the five copies of the last-admin rule (leave, changeRole, removeMember, deleteMe, transfer).
  It closes the race that can leave a group with members and no admin, which nothing can repair.
- Keep every answer and its words.
  Do not hold the lock during Apple's revoke call; lock several groups in one order.

### The audit's records

#### The last admin of a group (`last-admin-rule`)

- Area: server-account.
  Stands: new.
  My decision: build as one value (Last admin).
- Finder: size M, payoff 3, confidence medium, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 3, decision build.
- In one line: Five routes and the app each check that another admin remains, before writing and without a lock.
  Two admins acting at once can leave a group with members and no admin, and nothing repairs it.
- What a person meets today: Two requests at once can leave a group with no admin, for good.
- Values today: Membership.roleName @ backend:Sources/App/Models/Models.swift:91; deleteMe admin check @ backend:Sources/App/Handlers/Routes.swift:263-269; removeAccount heir pick @ backend:Sources/App/Handlers/Routes.swift:288; leaveChurch check @ backend:Sources/App/Handlers/Routes.swift:420; changeRole check @ backend:Sources/App/Handlers/Routes.swift:486-490; transferChurch swap @ backend:Sources/App/Handlers/Routes.swift:444-458; LeaveRule.of @ ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:111-120
- States today: group has another admin; sole admin with others: hand over first; only person: leaving deletes the group; members but no admin: unnamed, no way out; no members, group kept: unnamed
- Faults as the second reader left them:
  - [confirmed, a person meets it] Two admins demote, remove or leave at the same moment; each check still sees the other as admin, both writes commit, and the group keeps members but no admin.
    Where: backend:Sources/App/Handlers/Routes.swift:415-429, 482-505
  - [confirmed, a person meets it] Once no admin remains, nothing can make one: changeRole and transfer need an admin, and the owner's /admin routes have no role action.
    Where: backend:Sources/App/Handlers/Routes.swift:42, 45, 445, 483; backend:Sources/App/Handlers/AdminRoutes.swift:171-200
  - [confirmed] The rule is written six times: deleteMe refuses, removeAccount hands over, leave and changeRole refuse, transfer swaps, and LeaveRule mirrors it from a cached member list.
    Where: backend:Sources/App/Handlers/Routes.swift:263-269, 288, 420, 444-458, 486-490; ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:111-120
  - [confirmed] The last two members leaving together each see the other, so neither deletes the group; an empty group and its songs stay with no way to reach them.
    Where: backend:Sources/App/Handlers/Routes.swift:415-427, 432-435
  - [confirmed] deleteMe checks, then calls Apple's revoke, then removes the account in a later transaction, so its check is older than its write.
    Where: backend:Sources/App/Handlers/Routes.swift:262-273, 279-281
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, likely] Two admins leave, demote or remove each other, or delete their accounts, at the same moment.
    Each check sees the other still admin, both writes go through, and the group keeps members but no admin.
    Where: backend:Sources/App/Handlers/Routes.swift:263-269, 415-429, 482-505
  - [missing-move, shown] No route and no owner admin action can make a member admin of a group with no admin.
    Its members can no longer rename it, make invites or change roles.
    Where: backend:Sources/App/Handlers/Routes.swift:482-483; backend:Sources/App/Handlers/AdminRoutes.swift:174-197
  - [duplicated-rule, na] The rule is written six times with differences: deleteMe refuses, removeAccount picks an heir, leave and changeRole refuse, transfer swaps, and the app's LeaveRule guesses from a member list.
    Where: backend:Sources/App/Handlers/Routes.swift:263-269, 288, 420, 444-458, 486-490; ios/PraiseLineup/Screens/Groups/GroupsScreen.swift:111-120
- Shape after: type GroupRoles.verdict(for move: RoleMove, members: [Membership]) -> Verdict, run in one transaction after locking the group's membership rows. | states has admin; sole admin with others; sole member; empty | events leave; demote; remove; deleteAccount; appleAccountDeleted; transfer | home backend:Sources/App/Handlers/GroupRoles.swift (new) | removes Five copies of the admin count, the check-then-write race, and groups left with members and no admin.
- First fix: Run leave, changeRole, removeMember, deleteMe and transfer in one transaction that first locks the group's membership rows (SELECT ... FOR UPDATE), then checks for another admin. <!-- baseline:allow-one-sentence -->
- Second reader's summary: Every admin check runs before its write with no lock, so two admins acting at the same moment can leave members and no admin, and nothing repairs it.
  Correction: only that race reaches the no-admin state; no single request does.
  The rule is copied in five routes and LeaveRule.
- Missed in it: An admin removing another admin through removeMember, which has no admin count.
  The empty group left by two leaves at once.
  The Apple notice's heir pick inside removeAccount is a sixth path with its own rule.
  LeaveRule reads a member list that can be stale.
- Shape holds: A pure verdict removes the copies.
  Locking the church row (SELECT ... FOR UPDATE on churches) serializes every move on a group, joins included, more simply than membership rows. deleteMe must not hold a lock across Apple's revoke; check again inside the transaction, and lock several groups in id order. <!-- baseline:allow-one-sentence -->
- Break risk (finder): FlowTests lines 107, 125, 176 and 203 and AppleAccountTests line 277 pin today's answers; the verdicts stay the same.
  Older apps see the same 409 words.
  No stored rows change and no migration.
  Row locks only serialize moves on one group.
- Break risk (second reader): FlowTests 107, 125, 176 and 203 and AppleAccountTests 277 keep their answers; older apps see the same 409 words.
  No migration.
  A lock held during Apple's revoke call would stall every move on that group, and locks over several groups need one order to avoid deadlocks.
- Tests: FlowTests 'members' (107), 'hand-over' (125), 'last person' (176) and 'Delete my account' (203).
  None runs two moves at once.
  After: verdict table tests and one concurrent leave test on Postgres.
- For people: A group always keeps an admin, so its members can still invite people, rename the group and change roles.
- For developers: One rule in one function instead of five route copies.
  Each move's verdict becomes a plain unit test with no HTTP and no database.
- For agents: Search GroupRoles to find every rule about admins.
  A table test lists each move and member set with its verdict.
- Second reader's reason: One verdict function in one locked transaction replaces five copies and closes the race.
  The race is rare, so the payoff stays at 3.
- Overlaps: None filed.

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

### The audit's records

#### Server refusals and unknown values (`refusal-kinds`)

- Area: server-account.
  Stands: new.
  My decision: build as one value (Unknown values, then Refusal codes).
- Finder: size M, payoff 4, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size L, payoff 4, decision build.
- In one line: The contract has no refusal kind and no unknown case.
  The app guesses meaning from status codes and reason words, and a new role or group kind would make every older app look offline.
- What a person meets today: A new server value makes the app look offline, and people read Not Found.
- Values today: bare Abort reason Not Found @ backend:Tests/AppTests/Contract/error-not-found.json:3; APIError.isOffline @ ios/PraiseLineup/Account/APIClient.swift:49; decode failure as status nil @ ios/PraiseLineup/Account/APIClient.swift:104-105; words(status:reason:) @ ios/PraiseLineup/Account/APIClient.swift:134-142; ServerRole, no unknown case @ ios/PraiseLineup/Account/Models.swift:4; GroupKind, no unknown case @ ios/PraiseLineup/Account/Models.swift:20; server Role, unknown read as member @ backend:Sources/App/Models/Models.swift:92-95; groupIcons and groupColors @ backend:Sources/App/Handlers/Routes.swift:319-320
- States today: ok; offline, also an unreadable answer; 401 for every session end; 403 role, or group blocked; 404 missing, not a member, or older server; 409 rule refused; 426 update required
- Faults as the second reader left them:
  - [cannot-happen-today, a person meets it] ServerRole and GroupKind have no unknown case.
    A new server value fails ChurchDTO and MemberDTO; restore, refresh and refreshGroups swallow it, so groups and roles go stale, and sign-in or join says cannot read.
    Where: ios/PraiseLineup/Account/Models.swift:4-26, 57-67; ios/PraiseLineup/Account/AccountModel.swift:119, 135-138, 229-234, 256-258
  - [confirmed, a person meets it] A bare Abort sends Not Found or Unauthorized as reason, so words() never shows the app's own sentences.
    ContractAnswersTests accepts Not Found as the reason a person reads.
    Where: backend:Sources/App/Auth/Auth.swift:128; backend:Tests/AppTests/Contract/error-not-found.json:3; ios/PraiseLineup/Account/APIClient.swift:134-136; ios/PraiseLineupTests/Sync/ContractAnswersTests.swift:123-129
  - [confirmed, a person meets it] 403 means a role refusal or a blocked group; 404 means missing, not a member or an older server. setLook treats every 404 as an older server and keeps the pick on the phone.
    Where: backend:Sources/App/Auth/Auth.swift:143-163; ios/PraiseLineup/Account/AccountModel.swift:363-364
  - [confirmed, a person meets it] An answer the app cannot decode gets status nil, so isOffline is true and a sync round shows offline for a contract mismatch.
    Where: ios/PraiseLineup/Account/APIClient.swift:49, 104-105; ios/PraiseLineup/Sync/SyncEngine.swift:106
  - [confirmed] openapi.yaml lists no enums, says one to twelve parts where the code allows twenty, and never mentions 426 or X-App-Version.
    Where: backend:openapi.yaml:186; backend:Sources/App/Handlers/Routes.swift:351
- Faults as the finder wrote them (kind, reach):
  - [other, shown] ServerRole and GroupKind have no unknown case.
    If the server adds a role or group kind, GET /churches fails to decode on every older app, which then reads as offline and stops syncing.
    Where: ios/PraiseLineup/Account/Models.swift:4-26, 57-63; ios/PraiseLineup/Account/APIClient.swift:104-105
  - [inconsistent, shown] A bare Abort sends the status phrase, such as Not Found or Unauthorized, as its reason. words() prefers any reason sent, so the app's own plain sentences never show for these answers.
    Where: backend:Sources/App/Auth/Auth.swift:128; backend:Tests/AppTests/Contract/error-not-found.json:3; ios/PraiseLineup/Account/APIClient.swift:134-136
  - [inconsistent, shown] 403 means both your role cannot and this group is blocked; 404 means missing, not a member, or an older server. setLook treats every 404 as an older server.
    Where: backend:Sources/App/Auth/Auth.swift:147-163; ios/PraiseLineup/Account/AccountModel.swift:363-364
  - [inconsistent, shown] An answer the app cannot decode is reported as offline, so a contract mismatch looks like a network problem to people and to developers.
    Where: ios/PraiseLineup/Account/APIClient.swift:49, 104-105
  - [duplicated-rule, na] The icon and colour lists are written by hand on both ends. openapi.yaml lists no enums, says one to twelve parts where the code allows twenty, and never mentions 426.
    Where: backend:Sources/App/Handlers/Routes.swift:319-320; ios/PraiseLineup/Domain/GroupLook.swift:5, 27; backend:openapi.yaml:186
- Shape after: type RefusalKind enum sent as code in every error body, and APIError.kind in the app; unknown codes, roles and kinds decode to unknown. | states ok; offline; unreadable; signedOut; notAllowed; groupBlocked; notFound; conflict; updateRequired; unknown | events answer; networkFailure; decodeFailure | home backend:Sources/App/Handlers/Refusal.swift (new); ios/PraiseLineup/Account/APIClient.swift | removes Status-code guessing in AccountModel, SyncEngine and AppStatus, phrase-as-reason answers, and the offline label on an unreadable answer.
- First fix: Give ServerRole and GroupKind an unknown case that any new value decodes to, and report an unreadable answer as its own kind instead of offline.
  Both are app-only and change no server answer.
- Second reader's summary: No refusal carries a kind, and bare Aborts send the status phrase as reason.
  Correction: a new role or kind would not make the app look offline; restore, refresh and refreshGroups swallow the decode error, so groups and members silently stop updating.
  Sync pull decodes neither type.
- Missed in it: openapi.yaml also says 200 where leave, member removal and invite deletion answer 204 (openapi.yaml:206, 229, 274).
  The 426 body is its own UpdateRequiredBody.
  The server answers 400 to an unknown role in a body and reads an unknown stored role as member.
- Shape holds: Yes, at a cost.
  Vapor's default error middleware sends only error and reason, so a code needs a custom error middleware and a code at each Abort site.
  An unknown ServerRole must rank as member, because isLeader is self != .member (Models.swift:7).
- Break risk (finder): Older apps ignore an added code field; their decoder reads only reason.
  SavedAnswersTests lines 200-201 and the Contract folder pin today's error shape, which stays valid with an added field.
  Unknown cases change app switch statements.
  No migration.
- Break risk (second reader): SavedAnswersTests fails on any added key (SavedAnswersTests.swift:84-87), so error-forbidden.json and error-not-found.json must be re-recorded and synced.
  Older apps read only reason and ignore code.
  Every switch over ServerRole and GroupKind gains a case.
  No migration.
- Tests: ContractAnswersTests decodes saved server answers; SavedAnswersTests writes them.
  Nothing decodes an unknown role, kind or error.
  After: decode tests with unknown values and a status-to-kind table.
- For people: A future server value no longer makes the app look offline.
  People see the app's own sentences instead of Not Found or Unauthorized.
- For developers: One error kind replaces status checks spread over AccountModel, SyncEngine and AppStatus.
  ContractAnswersTests can pin each kind from a saved answer.
- For agents: An agent reads one RefusalKind list for every refusal and searches it by name, instead of status codes and reason strings in many files.
- Direction: {"name": "Typed code in the error body", "tradeoff": "Additive and exact: each refusal names its kind once on the server.
  Every Abort site needs a code over time."}
- Direction: {"name": "Map status and words in the app only", "tradeoff": "No server change, but the app keeps guessing from status and words, and PLS-286's Android app would copy the guesses."}
- Second reader's reason: blocked-group's app half and PLS-286 need typed refusals.
  Ship the app-only first fix first, then add codes to the error body.
- Overlaps: PLS-399 reads 401, 426 and offline for the session value.
  PLS-286's Android app needs the same refusal list.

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

### The audit's records

#### A group the owner blocked (`blocked-group`)

- Area: server-account.
  Stands: new.
  My decision: build as one value (Blocked group, then Blocked notice).
- Finder: size M, payoff 5, confidence high, decision build.
  Second reader: verdict holds-with-corrections, size M, payoff 5, decision build.
- In one line: Blocked is a free string read in five places that each decide differently.
  Members silently lose the group and its unsent changes, cannot leave it, and its sole admin cannot delete their account.
- What a person meets today: A blocked group disappears with its unsent changes and no message.
- Values today: Church.status string @ backend:Sources/App/Models/Models.swift:53; ChurchMiddleware refusal @ backend:Sources/App/Auth/Auth.swift:163; myChurches filter @ backend:Sources/App/Handlers/Routes.swift:304; liveInvite filter @ backend:Sources/App/Handlers/Routes.swift:611; reminder skip @ backend:Sources/App/Reminders.swift:99; blockChurch @ backend:Sources/App/Handlers/AdminRoutes.swift:280-286; reconcileGroups @ ios/PraiseLineup/Domain/ChurchStore+Groups.swift:281-297
- States today: active; blocked: missing from the group list; blocked: 403 on every group route; blocked: invite reads as not found; blocked sole admin with members: cannot delete account
- Faults as the second reader left them:
  - [confirmed, a person meets it, loses work] GET /churches leaves a blocked group out; reconcileGroups then drops its rows and outbox with no message.
    A person with one group meets it at the next launch, through restore.
    Where: backend:Sources/App/Handlers/Routes.swift:304; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:281-288, 314-320; ios/PraiseLineup/Account/AccountModel.swift:126-135, 229
  - [confirmed, a person meets it, loses work] Each queued change gets 403 church blocked; flush treats any 4xx as a refusal and drops it, one by one, until the outbox is empty.
    Where: backend:Sources/App/Auth/Auth.swift:163; ios/PraiseLineup/Sync/SyncEngine.swift:115-127; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-75
  - [confirmed, a person meets it] Leave and transfer sit behind ChurchMiddleware, so nobody can leave; deleteMe counts the blocked group, so its sole admin gets 409 hand over first with no way to hand over.
    Where: backend:Sources/App/Handlers/Routes.swift:36-42, 262-269; backend:Sources/App/Auth/Auth.swift:163
  - [confirmed, a person meets it] A blocked group's invite answers 404 not found or expired, and InviteGuessLimit counts it as a guess.
    Where: backend:Sources/App/Handlers/Routes.swift:608-614; backend:Sources/App/Auth/RateLimit.swift:84-86
  - [cannot-happen-today] The list and invites test status == active; the middleware and reminders test blocked.
    A third value would be hidden yet open. blockChurch writes only these two today.
    Where: backend:Sources/App/Handlers/Routes.swift:304, 611; backend:Sources/App/Auth/Auth.swift:163; backend:Sources/App/Reminders.swift:99; backend:Sources/App/Handlers/AdminRoutes.swift:283
  - [confirmed, a person meets it] Blocking one of the owner's own groups drops it from the owner's group list, so the block sheet no longer offers Unblock for it; the owner must paste an id the app no longer shows.
    Where: ios/PraiseLineup/Screens/OwnerAdminScreen.swift:309-325; backend:Sources/App/Handlers/Routes.swift:304
- Faults as the finder wrote them (kind, reach):
  - [inconsistent, shown] GET /churches leaves a blocked group out, so the app treats it as left elsewhere and drops its saved rows and its outbox of unsent changes, with no message saying why.
    Where: backend:Sources/App/Handlers/Routes.swift:304; ios/PraiseLineup/Domain/ChurchStore+Groups.swift:284-288, 314-319
  - [inconsistent, shown] While the open group is blocked, a queued change gets 403 church blocked.
    Sync treats any 4xx as a refusal and drops that change.
    Where: backend:Sources/App/Auth/Auth.swift:163; ios/PraiseLineup/Sync/SyncEngine.swift:124-125; ios/PraiseLineup/Sync/ChurchStore+Sync.swift:69-75
  - [missing-move, shown] Leave and transfer sit behind the block, so nobody can leave a blocked group.
    Its sole admin cannot hand over, and DELETE /me answers 409 hand over first with no way to do it.
    Where: backend:Sources/App/Handlers/Routes.swift:35-41, 263-269; backend:Sources/App/Auth/Auth.swift:163
  - [inconsistent, shown] A blocked group's invite answers 404 not found or expired, and InviteGuessLimit counts each try as a guess.
    People are told the wrong reason.
    Where: backend:Sources/App/Handlers/Routes.swift:608-614; backend:Sources/App/Auth/RateLimit.swift:84-86
- Shape after: type GroupStatus enum (active, blocked) on Church with allows(_ move: GroupRoute) -> Bool, read by the middleware, the group list and invites. | states active; blocked | events block; unblock; list; use; leave; transfer; invite | home backend:Sources/App/Models/GroupStatus.swift (new) | removes Five string comparisons, the silent drop of a blocked group's rows and outbox, and the account that cannot be deleted.
- First fix: Let leave and transfer through the block, and skip blocked groups in deleteMe's admin check.
  List blocked groups with a blocked field instead of leaving them out, so the app keeps their rows.
- Second reader's summary: Blocked is a free string read five ways.
  Members lose queued changes to 403 refusals, then the group's rows when the list drops it.
  Nobody can leave, and a blocked sole admin cannot delete their account.
  Corrections: routes start at line 36; a one-group member loses rows at next launch.
- Missed in it: The owner has no list of blocked groups, only a count (AdminRoutes.swift:301), and the owner's own blocked group leaves the owner's list.
  The refusal words church blocked are lower case and reach the person as the last refusal.
- Shape holds: Mostly.
  The first fix's skip of blocked groups in deleteMe would remove a sole admin and leave the group without an admin when unblocked; hand over to the next member instead, as the Apple notice does.
  Holding queued changes needs the app to tell blocked from other 403s.
- Break risk (finder): AdminTests line 115 and AccessTests line 212 pin 403 on every group route; leave and transfer become exceptions.
  An older app ignores a new blocked field, keeps the group, and meets 403 on sync as today.
  No migration: values stay active and blocked.
- Break risk (second reader): AccessTests line 212 loops every church route expecting 403, so leave and transfer need exceptions there.
  A blocked field changes churches.json: re-record it and run sync_contract.sh.
  Older apps ignore the field, keep the group and still lose queued changes to 403.
  No migration.
- Tests: AdminTests 'blocking a group' (115) and AccessTests 'a blocked church' (212).
  Nothing tests leaving, account deletion or the app's list while blocked.
  After: allows() table tests and a blocked-admin delete test.
- For people: Members of a blocked group keep their unsent changes and can learn why it stopped syncing.
  They can still leave, and its admin can still delete their account.
- For developers: Five string reads become one enum with one allows function.
  A unit test covers every route kind for active and blocked.
- For agents: Search GroupStatus for every blocked rule.
  Today an agent must find five string comparisons across four files.
- Owner question as the finder asked it: What should members of a blocked group see: the group kept with a blocked notice and their unsent changes held, or the group gone as today?
  May they leave it?
- Second reader's reason: Two losses of work and two dead ends rest on one free string.
  One status type with allows() fixes them together, after the owner answers the question.
- Depends on: refusal-kinds
- Overlaps: None filed.
  The app half needs a typed refusal to hold, not drop, queued changes.


# Places with no change

#### Server copy of drawings and notes (`note-copy-structure`)

- Area: sync-store.
  Stands: part of filed PLS-422.
  My decision: leave.
- Finder: size M, payoff 2, confidence high, decision fold-into.
  Second reader: verdict holds-with-corrections, size M, payoff 2, decision fold-into.
- In one line: 8396855 fixed the erased drawing that came back.
  Drawings and typed notes still keep their server copy in two shapes, encode an erase two ways and use two send loops, so a fix is made twice.
- What a person meets today: Nothing a person meets: the erased-drawing fault is already built.
- Values today: erased-layer waiting rule @ ios/PraiseLineup/Domain/Ink.swift:226-227; queueInk @ ios/PraiseLineup/Domain/Ink.swift:235-237; LineNote.deleted @ ios/PraiseLineup/Domain/LineNotes.swift:30; sendsLineNotes @ ios/PraiseLineup/Domain/LineNotes.swift:215; drop rule @ ios/PraiseLineup/Domain/LineNotes.swift:217-221; sendInk @ ios/PraiseLineup/Sync/SyncEngine.swift:195-246; sendLineNotes @ ios/PraiseLineup/Sync/SyncEngine.swift:252-295
- States today: local only; unsent; sent, with note id; remaking, with replaced id; erasing (empty groups or deleted); erased, waiting for a look-up
- Faults as the second reader left them:
  - [confirmed] Erased drawings wait on a server song id alone; deleted notes wait when the store syncs or the note has a server id.
    With no group, erased layers stay saved forever, hidden.
    Where: ios/PraiseLineup/Domain/Ink.swift:226-227; ios/PraiseLineup/Domain/LineNotes.swift:215-221
  - [confirmed] Two send loops repeat the look-up, remake and delete steps, so a fix to one, as 8396855 was, is copied to the other by hand.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:195-246, 252-295
- Faults as the finder wrote them (kind, reach):
  - [duplicated-rule, na] An erased drawing waits on any server song id; a typed note is kept as deleted only when it was sent, and is sent only when the store is synced.
    One keep-until-confirmed rule, two conditions.
    Where: ios/PraiseLineup/Domain/Ink.swift:226-227; ios/PraiseLineup/Domain/LineNotes.swift:215-221
  - [duplicated-rule, na] Two send loops repeat the look-up, remake and delete steps with small differences, so a fix to one, as 8396855 was, must be copied to the other by hand.
    Where: ios/PraiseLineup/Sync/SyncEngine.swift:195-246; ios/PraiseLineup/Sync/SyncEngine.swift:252-295
- Shape after: type PLS-422's NoteCopy: one table of moves and one send loop for drawings and typed notes. | states local; unsent; sent; remaking; erasing | events edited; shared; sent; found; gone; erased | home ios/PraiseLineup/Domain/NoteCopy.swift (new) | removes The second send loop, the two erase encodings and the two waiting rules.
- First fix: none
- Second reader's summary: Both faults are structure only and hold.
  Correction to fault 1: a deleted typed note waits when the store syncs and the song is on the server, or the note has a server id; an erased layer waits on a server song id alone.
- Missed in it: Nothing a person meets is left here: 8396855 built PLS-422's erase fault and first fix, with three SyncDrawingTests.
- Shape holds: One NoteCopy table removes the double rule and loop.
  Drawings key by view and notes by line, and erase is encoded differently, so the shared part is the look-up, remake and delete steps.
- Break risk (finder): Saved drawings and notes carry noteID, replacesNoteID and deleted; the new shape must read them.
  Drawing and typed-note sync tests pin the send order.
  PLS-301, payment work on hold, touches drawings on own songs; I propose nothing there.
- Break risk (second reader): Saved drawings and notes carry noteID, replacesNoteID and deleted; a new shape must read them.
  SyncDrawingTests and SyncLineNoteTests pin send order.
  PLS-301 is payment work on hold.
- Tests: ios/PraiseLineupTests/Sync/SyncDrawingTests.swift (with :286, :306, :327) and ios/PraiseLineupTests/Sync/SyncLineNoteTests.swift cover both loops against a stub server.
  The shape allows one table test for both kinds.
- For people: none
- For developers: One table of moves in place of two loops and two waiting rules in three files; a unit test drives each move without SyncEngine.
- For agents: One type, NoteCopy, and one function to read in place of sendInk, sendLineNotes, the updateInk waiting rule and drop(_:from:sent:).
- Second reader's reason: Only PLS-422's structure is left, payoff 2; run it after PLS-399 or drop it.
- Depends on: PLS-399
- Overlaps: PLS-422 is this machine; PLS-301 (payment, on hold) touches drawings on own songs.

#### Reading, drawing and Edit chart (`song-page-modes`)

- Area: song-chart.
  Stands: new.
  My decision: leave.
- Finder: size M, payoff 2, confidence high, decision leave.
  Second reader: verdict holds, size M, payoff 2, decision leave.
- In one line: Leave for now: the page's mode is two loose values, drawing and edit, read by nine view conditions.
  They agree today and no person meets a fault; a mode enum is tidier only and touches much-tested toolbar code.
- What a person meets today: Nothing today: its nine checks agree.
- Values today: drawing @ ios/PraiseLineup/Screens/Song/SongScreen.swift:46; edit @ ios/PraiseLineup/Screens/Song/SongScreen.swift:50; sheet @ ios/PraiseLineup/Screens/Song/SongScreen.swift:44; textEditorShown @ ios/PraiseLineup/Screens/Song/SongScreen.swift:53; toolbar gates @ ios/PraiseLineup/Screens/Song/SongScreen.swift:240, :255, :265, :277, :290, :300; chart tap gates @ ios/PraiseLineup/Screens/Song/SongScreen+Chart.swift:118-119; diagram strip gate @ ios/PraiseLineup/Screens/Song/SongScreen+Chart.swift:64
- States today: reading; reading with a sheet up; drawing; editing, with its own sheets; drawing and editing: blocked by startEditing; pushed to Edit as text
- Faults as the second reader left them:
  - [confirmed] What each mode allows is repeated in nine view conditions that only UI tests reach.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:240, :255, :265, :277, :290, :300, SongScreen+Chart.swift:64, :118-119
  - [confirmed, a person meets it] The dock has no drawing gate, so Key, Capo and Lyrics change the drawing's place mid-drawing.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:192-218
- Faults as the finder wrote them (kind, reach):
  - [duplicated-rule, na] What each mode allows is repeated in nine view conditions, and only UI tests can reach the rule.
    Where: ios/PraiseLineup/Screens/Song/SongScreen.swift:240, :255, :265, :277, :290, :300, SongScreen+Chart.swift:64, :118-119
- Shape after: type SongPageMode enum (reading, drawing, editing) with allows(_ control) -> Bool, read by every toolbar, dock and chart gate. | states reading; drawing; editing | events draw; doneDrawing; editChart; leaveEdit; editAsText | home ios/PraiseLineup/Screens/Song/SongPageMode.swift (new) | removes The drawing flag, edit used as a mode flag, and nine repeated view conditions.
- First fix: none
- Second reader's summary: The nine gates are where the finder says and agree today.
  One person-facing consequence: no gate covers the dock while drawing, which is how the drawing Undo fault is reached.
  That is fixed in drawing-undo-lifetime, not by this enum.
- Missed in it: The paged chart's ink layer has no editable argument (SongScreen+Chart.swift:164); it is safe only because editing never pages (149).
- Shape holds: An enum with allows would centralise the gates, but its gain is tidiness; per-place undo steps remove the one consequence a person meets.
- Break risk (finder): SongChartUITests, InkUITests, ChartEditUITests and the ChartStateScreenshots baselines pin the toolbar in each mode.
  PLS-487 and PLS-488 edit SongScreen.swift now.
  No saved data.
- Break risk (second reader): SongChartUITests, InkUITests, ChartEditUITests and ChartStateScreenshots baselines pin the toolbar per mode.
  PLS-487 and PLS-488 edit SongScreen.swift now.
- Tests: Only UI tests reach the gates today.
  The enum would let unit tests check allows for each mode and control.
- For people: none
- For developers: Nine conditions in a 999-line view would become one allows function that a unit test calls for each mode.
- For agents: One enum and one function would say what each mode offers, instead of scanning SongScreen.swift.
- Second reader's reason: Tidier only once drawing-undo-lifetime is built; it touches much-tested toolbar code.

#### Picture heading decided twice (`picture-heading-twice`)

- Area: library-import.
  Stands: leak in built PLS-423.
  My decision: leave.
- Finder: size S, payoff 3, confidence medium, decision first-fix-only.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision leave.
- In one line: headingRowCount decides a picture's heading, but the walk's started flag decides it again on page one.
  A two-column sheet whose left column opens with an unlabelled lyric line loses those lyrics.
- What a person meets today: Rare: a two-column photo can lose an unlabelled first verse.
  The known fix risks more.
- Values today: heading @ ios/PraiseLineup/Import/PictureSheet.swift:335; columns @ ios/PraiseLineup/Import/PictureSheet.swift:336-341; started @ ios/PraiseLineup/Import/PictureSheet.swift:342; inFooter @ ios/PraiseLineup/Import/PictureSheet.swift:344; isFooterLine @ ios/PraiseLineup/Import/PictureSheet.swift:402
- States today: Heading rows, by count; Body before started: dropped; Body; Footer
- Faults as the second reader left them:
  - [confirmed, a person meets it] On page one of a two-column sheet, a row whose right part is a section name or chords sets started.
    Left lyrics above that column's first label are dropped as heading.
    Where: ios/PraiseLineup/Import/PictureSheet.swift:342, :359-361, :379-399
  - [confirmed] The picture footer rule and the SongSelect PDF footer walk differ, so a line can end a picture's song but not a PDF's.
    Where: ios/PraiseLineup/Import/PictureSheet.swift:402-406; ios/PraiseLineup/Import/SongSelectPDF.swift:270-313
- Faults as the finder wrote them (kind, reach):
  - [duplicated-rule, shown] On page one of a two-column sheet a row is body when only its right part is a section name or chords.
    Its left lyrics, and every left lyric before that column's first label or chords, are dropped.
    Where: ios/PraiseLineup/Import/PictureSheet.swift:342, ios/PraiseLineup/Import/PictureSheet.swift:359-361, ios/PraiseLineup/Import/PictureSheet.swift:380-390
  - [duplicated-rule, na] The picture footer rule and the SongSelect PDF footer walk differ, so a line can end a picture's song but not a PDF's.
    Where: ios/PraiseLineup/Import/PictureSheet.swift:402-406, ios/PraiseLineup/Import/SongSelectPDF.swift:277-313
- Shape after: type PictureSheet.chart's row walk: a row is heading by its place above headingRowCount, never by a flag. | states heading; body; footer | events row(kind) | home ios/PraiseLineup/Import/PictureSheet.swift | removes The started flag and its second heading rule on page one.
- First fix: Drop started: on page one, rows below headingRowCount are body in every column, and the title is the heading's first lyric row.
  Add a test whose left column opens with an unlabelled lyric line.
- Second reader's summary: The drop is real on page one of a two-column sheet whose right column starts a section first.
  It is rare and no fixture shows it.
  Dropping started is not safe: it also keeps a left heading line level with the right column's first label out of the lyrics.
- Missed in it: started is set once per page and carries across both columns (PictureSheet.swift:342).
  On a one-column page one it alone ends the heading.
  The title is taken from the first row before started (:361), so a dropped row can become the title.
- Shape holds: Using headingRowCount alone fixes the two-column drop but turns heading lines into lyrics where started catches them today.
  A sound fix keeps started per column, tested on a real two-column picture.
- Break risk (finder): PictureSheetTests and PictureSheetRowWalkTests pin titles, headings and footers on fixtures; a title taken from another row would change readings.
  No saved data: imports are read fresh.
- Break risk (second reader): PictureSheetRowWalkTests (5 tests) and PictureSheetTests pin today's walk.
  A changed heading rule changes which row becomes the title on every imported picture.
- Tests: PictureSheetRowWalkTests :29 pins a heading's right part and :63 a later page's title and footer.
  A new test: a two-column page whose left column opens with lyrics.
- For people: A two-column photo or scan keeps the first verse's words when that verse has no label.
- For developers: One heading rule instead of two; PictureSheetRowWalkTests pins the case with hand-laid lines.
- For agents: headingRowCount is the only place to read for a picture's heading.
- Second reader's reason: Rare, and the proposed fix lets heading lines become lyrics.
  Wait for a real two-column fixture to test against.

#### Day-before reminder claim (`reminder-claim`)

- Area: server-data.
  Stands: new.
  My decision: leave.
- Finder: size S, payoff 2, confidence medium, decision leave.
  Second reader: verdict holds, size S, payoff 2, decision leave.
- In one line: reminded_at means claimed, sent and failed alike, so a send that fails after the claim is never tried again.
  Left as is: the spec accepts the loss.
- What a person meets today: A reminder can be missed after a server failure.
  The tech spec accepts it.
- Values today: remindedAt @ backend:Sources/App/Models/ChurchDataModels.swift:169; claim UPDATE @ backend:Sources/App/Reminders.swift:88; failed counter @ backend:Sources/App/Reminders.swift:71; remindedAt cleared on a move @ backend:Sources/App/Handlers/ChurchDataRoutes.swift:576
- States today: not due; due and unclaimed; claimed (sent or failed, one value); cleared after the date moved
- Faults as the second reader left them:
  - [confirmed, a person meets it] A reminder that fails after its claim keeps reminded_at, so the next run and Cloud Scheduler's retries skip the date and the people on it get no reminder.
    Where: backend:Sources/App/Reminders.swift:73-82; backend:docs/TECH-SPEC.md:212
  - [confirmed, a person meets it] A process stop between the claim and the sends loses the date the same way, with no error logged.
    Where: backend:Sources/App/Reminders.swift:75-77
- Faults as the finder wrote them (kind, reach):
  - [missing-move, shown] A reminder that fails after its claim keeps reminded_at, so the next run skips the date and the people on it get no reminder.
    Where: backend:Sources/App/Reminders.swift:73-82; backend:docs/TECH-SPEC.md:212
- Shape after: type ReminderState with after(event): due, claimed, sent, failed, releasing a claim that failed before any push was handed over. | states due; claimed; sent; failed | events claim; sent; failedBeforeSend; dateMoved | home backend:Sources/App/Reminders.swift | removes The double meaning of reminded_at.
- First fix: Set reminded_at back to null when a date's run fails before any push was handed to the sender, so the next run tries it once more.
- Second reader's summary: Holds and matches TECH-SPEC 3h, which accepts the loss.
  The live sender catches every Apple error, so only a database failure, or a process stop between claim and send, loses a reminder.
  Leave is right.
- Missed in it: The process stop above.
  A date published or moved into tomorrow after the evening run gets none, as the spec says at TECH-SPEC.md:217.
- Shape holds: Releasing the claim when a date fails before any push is sound.
  It cannot cover a process stop; that needs a claimed and a sent time plus a sweep, which the gain does not justify.
- Break risk (finder): No API or app change and no migration.
  ReminderTests.aFailedReminderAlertsAndTheRetrySendsNothingTwice pins the loss and must change.
  Releasing after a partial send would remind people twice.
- Break risk (second reader): ReminderTests.aFailedReminderAlertsAndTheRetrySendsNothingTwice pins the loss.
  A release after a partial send reminds people twice; Cloud Scheduler retries within minutes, so a released claim runs again at once.
- Tests: ReminderTests pins the claim.
  Add a test that a failure before any send releases the claim and the next run sends once.
- For people: People on a date get their reminder after a passing server failure.
- For developers: The failure path gets a named outcome instead of a counter only.
- For agents: An agent reads the retry rule in one function.
- Second reader's reason: The spec chose the loss, failures are rare and each one alerts the owner.

#### Library chip outlives its choices (`library-filter-chip`)

- Area: library-import.
  Stands: new.
  My decision: fold (PLS-493).
- Since then: LibraryScreen.swift falls back to All in `.onChange(of: chips)` when the picked chip is no longer offered (PLS-524), and PLS-493 added the one-group Mine chip without a second rule, so the decision is now leave; what is left is the one chip type.
- Finder: size S, payoff 3, confidence high, decision fold-into.
  Second reader: verdict holds-with-corrections, size S, payoff 2, decision fold-into.
- In one line: The Library's chip is a string kept apart from the chips on offer.
  When groups, Just me or the starter switch change, it can stay on a chip that is gone: none lit, the list empty or unfiltered.
- What a person meets today: The Library shows 0 songs because of a chip no longer on screen.
- Values today: filter @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:14; several @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:31; chips @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:34-38; chipRows @ ios/PraiseLineup/Screens/Library/LibraryScreen.swift:43-62; showStarterSongs @ ios/PraiseLineup/Domain/ChurchStore.swift:157; isJustMe @ ios/PraiseLineup/Domain/ChurchStore+JustMe.swift:9
- States today: All; Mine; The one group's chip; A group's id, several groups; Starter; A chip that is gone: none lit
- Faults as the second reader left them:
  - [cannot-happen-today, a person meets it] Joining a second group while on the one group's chip: joining goes through first run, which replaces the shell and resets the filter.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:36, :50; ios/PraiseLineup/App/RootView.swift:57-67
  - [needs-a-run, a person meets it] A second group that arrives by sync alone, while on the one group's chip, would leave a word that matches no group and 0 songs.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:36, :50
  - [confirmed, a person meets it] Turning Starter songs off while on Starter: with several groups the list shows 0 songs and no chip is lit. iPhone only.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:35, :49, :58; ios/PraiseLineup/App/Shell.swift:141
  - [confirmed, a person meets it] A group's chip stays after leaving that group, with the same unlit chip. iPhone only.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:36-37, :48, :56
  - [cannot-happen-today, a person meets it] A Just me person's Mine chip after joining a church: joining goes through first run, which rebuilds the Library.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:56; ios/PraiseLineup/App/RootView.swift:57-67
  - [confirmed] The tag chips drop stale picks, but the main chip has no such guard: one screen holds two rules for the same problem.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:76; ios/PraiseLineup/Screens/Library/SongTagViews.swift:50
- Faults as the finder wrote them (kind, reach):
  - [illegal-state, likely] A person on the one group's chip joins a second group.
    The filter keeps the chip's word, matches no group id, and the Library shows 0 songs with no chip lit.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:36, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:50
  - [illegal-state, likely] A person on Starter turns Starter songs off.
    With one group the list falls back to every song; with several it shows 0 songs.
    No chip is lit either way.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:35, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:49, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:58
  - [illegal-state, likely] A group's chip stays after leaving that group, and a Just me person's Mine chip stays after joining a church, with the same unlit chip.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:36-37, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:48, ios/PraiseLineup/Screens/Library/LibraryScreen.swift:56
  - [duplicated-rule, na] The tag chips below drop stale picks, but the main chip has no such guard: one screen holds two rules for the same problem.
    Where: ios/PraiseLineup/Screens/Library/LibraryScreen.swift:76, ios/PraiseLineup/Screens/Library/SongTagViews.swift:50
- Shape after: type LibraryChip enum (all, mine, church, group(UUID), starter) with resolved(among:) that falls back to all when the chip is gone. | states all; mine; church; group(id); starter | events pick(chip); chipsChanged | home ios/PraiseLineup/Screens/Library/LibraryScreen.swift | removes Matching a group id against chip words, and a picked chip that no longer exists.
- First fix: Resolve the filter as SongTagFilter.active does for tags: use All whenever the picked chip is not among chips, both in chipRows and in the segmented control's selection.
- Second reader's summary: The chip can go stale, but fewer paths reach it than the finder says.
  Joining a group goes through first run, which rebuilds the shell and resets the filter.
  Turning Starter off and leaving a group reach it on iPhone only, since iPad rebuilds the Library on each section change.
- Missed in it: The filter is @State in LibraryScreen.swift:14, so the iPad section switch at Shell.swift:141 resets it while iPhone keeps it.
  The chip labels are also test handles: EditorUITests taps Church.
- Shape holds: A filter value checked against the current chips, as the tag chips do at LibraryScreen.swift:76, removes the faults.
  It belongs with PLS-493, which changes the same chips.
- Break risk (finder): PLS-493 is open on the same chips and chipRows.
  Chip labels and spoken names come from these strings; UI tests and screenshots that tap chips by label must keep working.
- Break risk (second reader): ios/PraiseLineupUITests/EditorUITests.swift:93 taps the Church chip by its label, so labels must stay.
  Approved pictures that show the chips must not change.
  No saved data.
- Tests: SongTagsTests :69 pins the tag filter's guard; nothing pins the main chip.
  A unit test could move from one group to two and check the resolved chip.
- For people: The Library never shows 0 songs because of a chip that is no longer on screen.
- For developers: One chip type replaces strings that mix words and group ids; a unit test can change the groups and check the chip.
- For agents: One LibraryChip enum to read, beside SongTagFilter.active's rule for tags.
- Second reader's reason: PLS-493 rewrites these chips.
  Only two iPhone paths reach the fault, and the fix is a small guard.
- Overlaps: PLS-493 changes the one-group chips in ios/PraiseLineup/Screens/Library/LibraryScreen.swift.

