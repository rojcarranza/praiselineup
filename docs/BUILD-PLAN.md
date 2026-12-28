# PraiseLineup: build plan

Status: approved 2026-12-27

This project had code before this plan, so a fix or a feature needs no piece here.
The one exception: a change to a file that [ARCHITECTURE.md](ARCHITECTURE.md#rules-to-prove) lists under `Covers` for a rule with no finished piece waits for that rule's piece.
Finish the piece in the same change, or merge it first.
Product work is planned as issues and tasks, not as rows here.
How to move a spec and write its proof is in the new-project skill's page on a project that already has code (`references/existing-code.md`).

## Pieces

| Done | # | Piece | Needs | Rules | Check | Review | Done when |
|---|---|---|---|---|---|---|---|
| [x] | 1 | The code as it was | - | none | the project's tests | normal | it joined |
| [ ] | 2 | Prove R1: move `FirstSave` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R1 | `sh scripts/proofs.sh R1` | independent | the check passes |
| [x] | 3 | Prove R2: move `SongSync` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R2 | `sh scripts/proofs.sh R2` | independent | the check passes |
| [ ] | 4 | Prove R3: add the rule's two configs and replay it on the shipped code | 3 | R3 | `sh scripts/proofs.sh R3` | independent | the check passes |
| [ ] | 5 | Prove R4: move `SetlistSync` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R4 | `sh scripts/proofs.sh R4` | independent | the check passes |
| [x] | 6 | Prove R5: add the rule's two configs and replay it on the shipped code | 3 | R5 | `sh scripts/proofs.sh R5` | independent | the check passes |
| [ ] | 7 | Prove R6: add the rule's two configs and replay it on the shipped code | 5 | R6 | `sh scripts/proofs.sh R6` | independent | the check passes |
| [ ] | 8 | Prove R7: move `FollowTheLeader` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R7 | `sh scripts/proofs.sh R7` | independent | the check passes |
| [ ] | 9 | Prove R8: add the rule's two configs and replay it on the shipped code | 8 | R8 | `sh scripts/proofs.sh R8` | independent | the check passes |
| [ ] | 10 | Prove R9: move `SessionGroups` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R9 | `sh scripts/proofs.sh R9` | independent | the check passes |
| [ ] | 11 | Prove R10: move `PushRegistration` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R10 | `sh scripts/proofs.sh R10` | independent | the check passes |
| [ ] | 12 | Prove R11: add the rule's two configs and replay it on the shipped code | 10 | R11 | `sh scripts/proofs.sh R11` | independent | the check passes |
| [x] | 13 | Prove R12: move `SoundSession` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R12 | `sh scripts/proofs.sh R12` | independent | the check passes |
| [ ] | 14 | Prove R13: move `AddSongIntake` into `proofs/tla/`, write the rule into the spec, add the step that saves before Save for the broken config to turn on, add the rule's two configs and replay it on the shipped code | 1 | R13 | `sh scripts/proofs.sh R13` | independent | the check passes |
| [ ] | 15 | Prove R14: add the rule's two configs and replay it on the shipped code | 14 | R14 | `sh scripts/proofs.sh R14` | independent | the check passes |
| [x] | 16 | Prove R15: move `TaskSimulators` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R15 | `sh scripts/proofs.sh R15` | independent | the check passes |
| [ ] | 17 | Prove R16: write its spec in `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R16 | `sh scripts/proofs.sh R16` | independent | the check passes |
| [ ] | 18 | Prove R17: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R17 | `sh scripts/proofs.sh R17` | independent | the check passes |
| [ ] | 19 | Prove R18: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R18 | `sh scripts/proofs.sh R18` | independent | the check passes |
| [ ] | 20 | Prove R19: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R19 | `sh scripts/proofs.sh R19` | independent | the check passes |
| [ ] | 21 | Prove R20: write its spec in `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R20 | `sh scripts/proofs.sh R20` | independent | the check passes |
| [x] | 22 | Prove R21: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R21 | `sh scripts/proofs.sh R21` | independent | the check passes |
| [x] | 23 | Prove R22: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R22 | `sh scripts/proofs.sh R22` | independent | the check passes |
| [x] | 24 | Prove R23: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R23 | `sh scripts/proofs.sh R23` | independent | the check passes |
| [x] | 25 | Prove R24: write its spec in `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R24 | `sh scripts/proofs.sh R24` | independent | the check passes |
| [ ] | 26 | Prove R25: write its spec in `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R25 | `sh scripts/proofs.sh R25` | independent | the check passes |
| [ ] | 27 | Prove R26: write its spec in `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R26 | `sh scripts/proofs.sh R26` | independent | the check passes |
| [ ] | 28 | Prove R27: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R27 | `sh scripts/proofs.sh R27` | independent | the check passes |
| [ ] | 29 | Prove R28: write its spec in `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R28 | `sh scripts/proofs.sh R28` | independent | the check passes |
| [ ] | 30 | Prove R29: write its spec in `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R29 | `sh scripts/proofs.sh R29` | independent | the check passes |
| [ ] | 31 | Prove R30: write its spec in `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R30 | `sh scripts/proofs.sh R30` | independent | the check passes |
| [ ] | 32 | Prove R31: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R31 | `sh scripts/proofs.sh R31` | independent | the check passes |
| [ ] | 33 | Prove R32: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R32 | `sh scripts/proofs.sh R32` | independent | the check passes |
| [ ] | 34 | Prove R33: write its Lean proof in `proofs/Rules/` and run its cases through the shipped code | 1 | R33 | `sh scripts/proofs.sh R33` | independent | the check passes |

A piece that moves a spec also points `ios/Tools/check_specs.py` and the links to the spec at its new place, in the same change.
A piece is done only if the check on each push, timed with its proof in, still takes under five minutes.
The first Lean piece adds the Lean project under `proofs/`.
Piece 4 waits for a fix: Edit chart's Save undoes a teammate's new tempo unasked ([#1485](https://github.com/rojcarranza/praiselineup/issues/1485)), which breaks R3, and the file to fix is also covered by R18, R31 and R33.
Pieces 10 and 12 wait for a fix: a group song's saved versions and a person's song settings stay on the phone after Sign out ([#1496](https://github.com/rojcarranza/praiselineup/issues/1496)), which breaks R9 and R11, and the file to fix is also covered by R16, R23 and R29.
Piece 11 waits for a fix: pushes can keep coming to a phone after its person signed out ([#1498](https://github.com/rojcarranza/praiselineup/issues/1498)), which breaks R10, and the files to fix are also covered by R9, R11, R16 and R25 to R30.
Piece 17 waits for a fix: a practice reminder can name a group's songs after the person left the group ([#1523](https://github.com/rojcarranza/praiselineup/issues/1523)), and the Lock Screen goes on showing a group's song when the person is removed during stage mode ([#1524](https://github.com/rojcarranza/praiselineup/issues/1524)), which break R16; the first one's file is also covered by R26 and R27.
Piece 20 waits for two fixes: on a phone that goes from one person to another, the next person sees the last person's progress marks and practice tempos ([#1496](https://github.com/rojcarranza/praiselineup/issues/1496)) and practice days ([#1521](https://github.com/rojcarranza/praiselineup/issues/1521)), which breaks R19, and the files to fix are also covered by other rules with no finished piece; its proof, cases and program are in place.
Piece 26 waits for a fix: stage mode has no songs for a date published since its group was last opened on the phone ([#1542](https://github.com/rojcarranza/praiselineup/issues/1542)), which breaks R25, and the files to fix are also covered by R9 to R11 and R27 to R30.
Piece 27 waits for a fix: a question about a song a teammate changed closes stage mode during a set ([#1591](https://github.com/rojcarranza/praiselineup/issues/1591)), which breaks R26, and the files to fix are also covered by R1, R3, R4, R6 to R8, R25, R28 and R29.
Piece 28 waits for three fixes: a practice reminder can come from an older plan ([#1523](https://github.com/rojcarranza/praiselineup/issues/1523)), within 3 hours of a date after a trip to another time zone ([#1557](https://github.com/rojcarranza/praiselineup/issues/1557)), and during a set that runs past midnight ([#1558](https://github.com/rojcarranza/praiselineup/issues/1558)), which breaks R27, and the file to fix is also covered by R16 and R26; its proof, cases and program are in place.
Pieces 29 and 30 wait for a fix: dates can stay old after a read ([#1510](https://github.com/rojcarranza/praiselineup/issues/1510)), which breaks R28, and a post whose removal was refused stays hidden ([#1511](https://github.com/rojcarranza/praiselineup/issues/1511)), which breaks R29; the files to fix are also covered by R1, R3, R4, R6 to R11, R16 to R20, R25, R27 and R30 to R33.
The specs, configs and replay programs of pieces 10 to 12, 17, 26, 27, 29 and 30 are in place.
Piece 33 waits for a fix: a catalog song whose licence was ended stays in Library through a church that is not open ([#1506](https://github.com/rojcarranza/praiselineup/issues/1506)), which breaks R32, and the files to fix are also covered by other rules with no finished piece; its proof, cases and program are in place.
A Lean rule's cases run on the Mac, so where the app target makes the decision, the piece first moves it into a package in `ios/Packages/`.
Where the stage check refuses that move, because another rule with no finished piece covers the same file, the piece builds the app's files as they stand for the Mac, as `proofs/cases/app/` does.

## Order

```mermaid
graph TD
    p1 --> p2
    p1 --> p3
    p3 --> p4
    p1 --> p5
    p3 --> p6
    p5 --> p7
    p1 --> p8
    p8 --> p9
    p1 --> p10
    p1 --> p11
    p10 --> p12
    p1 --> p13
    p1 --> p14
    p14 --> p15
    p1 --> p16
    p1 --> p17
    p1 --> p18
    p1 --> p19
    p1 --> p20
    p1 --> p21
    p1 --> p22
    p1 --> p23
    p1 --> p24
    p1 --> p25
    p1 --> p26
    p1 --> p27
    p1 --> p28
    p1 --> p29
    p1 --> p30
    p1 --> p31
    p1 --> p32
    p1 --> p33
    p1 --> p34
```

## Milestones

The pieces follow no date: each is done when a change first needs its rule's code, or earlier.

## Steps only the owner can do

None.

## Cut first

Nothing is marked.
