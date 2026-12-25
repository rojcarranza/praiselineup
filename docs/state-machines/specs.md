# The app's logic, written as TLA+ specs

A spec here describes one part of the app as a set of moves: a tap, a request that leaves, an answer that comes, comes late or is lost, a second phone, a sign-out.
The checker TLC then plays every order of those moves within small bounds, such as two leaders and three edits, and tries to break the rules the spec states.
Each `.tla` file in this folder opens with its rules in plain words, where each comes from, the code it covers and what it leaves out.

A spec checks the design, not the code.
A rule that holds here can still be broken by code that does something else than the spec says, so each order that breaks a rule is also played on the app's own code before it counts as a fault.

## Run them

```sh
python3 ios/Tools/check_specs.py            # every run
python3 ios/Tools/check_specs.py SongSync   # one spec
```

It needs Java 11 or later, and downloads the version of TLC it pins once.
Every run together takes about 12 minutes, nearly all of it two large runs of `AddSongIntake`; any other spec takes under a minute.
Each `<Spec>-<run>.cfg` is one run, and its first line says what the run must answer; the script fails on any other answer and on no answer.

| The run's name starts with | What it shows |
| --- | --- |
| `planned` | The rules hold once the faults below are fixed. |
| `today` | The app as it is built: one run for each rule it breaks, and `today-other-rules` for the rules it keeps. |
| `broken` | A guard the app has, taken out on purpose, so the rule is seen to break without it. |
| ends in `reach` | The good outcome can happen at all, so the rules do not hold only because nothing moves. |

A change to code a spec covers changes the spec in the same pull request and runs it again.
A fix for a fault below also removes that fault's `today` file, and the fixed constant becomes how the app is built.

## What the specs found

Each order below broke a rule in the spec and was then played on the app's own code in a unit test with a stand-in server, where it broke the same rule.
Each has an issue that holds the test.

| Spec and rule | What happens | Issue |
| --- | --- | --- |
| `SongSync`, LastWordsStay | A leader saves a song again while its first save is on its way: the answer puts the first words back, and the second are left only in that phone's list of versions. | [#1345](https://github.com/rojcarranza/praiselineup/issues/1345) |
| `SongSync`, AskHoldsLastWords | The same while the server refuses the first save: the question "your version or theirs" offers the first words, and the second are left only in that phone's list of versions. | [#1346](https://github.com/rojcarranza/praiselineup/issues/1346) |
| `SongSync`, NoUnseenOverwrite | A teammate's version arrives while the song editor is open: Save replaces it without asking. | [#1347](https://github.com/rojcarranza/praiselineup/issues/1347) |
| `SongSync`, AsksAboutOthers | A save reaches the server and its answer is lost: the app asks the leader to choose between their own words and their own words. | [#1348](https://github.com/rojcarranza/praiselineup/issues/1348) |
| `SetlistSync`, TempoChangesTempo | Fixed: a leader saved a tempo for the team before their phone had read another leader's setlist edit, and that edit was taken back. | [#1349](https://github.com/rojcarranza/praiselineup/issues/1349) |
| `SetlistSync`, PhonesAgree | Fixed: a person taps Ready while a leader's change to that date is on its way, and their phone did not show that change until somebody changed the date again. | [#1350](https://github.com/rojcarranza/praiselineup/issues/1350) |
| `PushRegistration`, PushesFollowPerson | A second person signs in while the first one's register is on its way: the phone goes on getting the first person's pushes. | [#1351](https://github.com/rojcarranza/praiselineup/issues/1351) |
| `PushRegistration`, SignOutStops | Two people sign in and out within one slow register: the first person's pushes keep coming to a signed-out phone. | [#1352](https://github.com/rojcarranza/praiselineup/issues/1352) |
| `FollowTheLeader`, LeadStaysTaken | A page turn that waited for the network takes the lead back from the leader who took it over. | [#1353](https://github.com/rojcarranza/praiselineup/issues/1353) |
| `FollowTheLeader`, EndsOnlyTheirOwn | A leader's exit that waited for the network ends the next leader's set for the whole team. | [#1354](https://github.com/rojcarranza/praiselineup/issues/1354) |
| `FollowTheLeader`, OneLeader | A leader takes the lead on the page the other leader is on: both phones say Leading. | [#1355](https://github.com/rojcarranza/praiselineup/issues/1355) |
| `SessionGroups`, OnlyTheirOwn | An answer the last person asked for arrives after the next person signed in: its groups, role and song settings become theirs. | [#1356](https://github.com/rojcarranza/praiselineup/issues/1356) |
| `SessionGroups`, SignInStays | The server refuses a late request of the last person: the next person is signed out. | [#1357](https://github.com/rojcarranza/praiselineup/issues/1357) |
| `SessionGroups`, JoinedStays | A person joins a group while an older list of their groups is on its way: the joined group leaves the phone until the next full sync. | [#1358](https://github.com/rojcarranza/praiselineup/issues/1358) |
| `FirstSave`, LastWordsReach | A church event is edited after its first save lost its answer: the edit never reaches the server, and the next sync takes it off the phone. | [#1359](https://github.com/rojcarranza/praiselineup/issues/1359) |

`AddSongIntake` came with the change that built what it plans, so its `today` runs show Add song as it was before.
`SoundSession` broke none of its rules.

These orders look like faults and are not:

- An edit made while a setlist says Publishing goes to the team with that publish.
- Two leaders who edit one setlist at the same time: the last save wins, and no document says otherwise.
- An unregister that waits for the network is lost when the app is closed, since the old sign-in is kept in memory only, on purpose.
- An edit to a song another leader deleted is dropped, and Settings says so.
- Two leaders who open stage mode in the same moment both hear that nobody leads, and the later one gets the lead.
- A tuner opened during a call reads No microphone until its page is left and shown again.

## Which state machines have a spec

A machine has a spec when people, phones, requests on their way or a restart can come between its moves.
The names are the ones in the map files (`ios/PraiseLineup/.architecture.json` and `ios/Packages/.architecture.json`).

| Spec | Machines |
| --- | --- |
| `SongSync` | outbox, song conflict, edit chart newer chart |
| `SetlistSync` | setlist, ready marks, team tempo, and the outbox for one date |
| `FirstSave` | first save |
| `SessionGroups` | session, group rows |
| `PushRegistration` | push device |
| `FollowTheLeader` | follow the leader |
| `SoundSession` | audio session, audio run, tuner microphone, click owner |
| `AddSongIntake` | import run, picture check walk |

The others have none, and unit tests pin their moves:

- One phone, with nobody and nothing between two moves: edit chart side, edit chart focus, chart follow, stage run, practice loop, tools metronome, note follower, strum check, first run, drawing undo, song editor sitting, review list request, calendar link, share panel, who can make it.
- Waits for an answer and drops a late one itself, by a number, a key or an address: recording, recording picker, congregation link, chord timing, read this page, versions load.
- Holds only what the last answer said, one request at a time: sync status, group block, apple music access, owner admin read.
- Follows a first save, which `FirstSave` covers, and adds a new id or a sent mark to it: date identity, event identity, post delivery, event delivery.
