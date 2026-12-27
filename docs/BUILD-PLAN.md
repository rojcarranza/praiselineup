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
| [ ] | 3 | Prove R2: move `SongSync` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R2 | `sh scripts/proofs.sh R2` | independent | the check passes |
| [ ] | 4 | Prove R3: add the rule's two configs and replay it on the shipped code | 3 | R3 | `sh scripts/proofs.sh R3` | independent | the check passes |
| [ ] | 5 | Prove R4: move `SetlistSync` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R4 | `sh scripts/proofs.sh R4` | independent | the check passes |
| [ ] | 6 | Prove R5: add the rule's two configs and replay it on the shipped code | 3 | R5 | `sh scripts/proofs.sh R5` | independent | the check passes |
| [ ] | 7 | Prove R6: add the rule's two configs and replay it on the shipped code | 5 | R6 | `sh scripts/proofs.sh R6` | independent | the check passes |
| [ ] | 8 | Prove R7: move `FollowTheLeader` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R7 | `sh scripts/proofs.sh R7` | independent | the check passes |
| [ ] | 9 | Prove R8: add the rule's two configs and replay it on the shipped code | 8 | R8 | `sh scripts/proofs.sh R8` | independent | the check passes |
| [ ] | 10 | Prove R9: move `SessionGroups` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R9 | `sh scripts/proofs.sh R9` | independent | the check passes |
| [ ] | 11 | Prove R10: move `PushRegistration` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R10 | `sh scripts/proofs.sh R10` | independent | the check passes |
| [ ] | 12 | Prove R11: add the rule's two configs and replay it on the shipped code | 10 | R11 | `sh scripts/proofs.sh R11` | independent | the check passes |
| [ ] | 13 | Prove R12: move `SoundSession` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R12 | `sh scripts/proofs.sh R12` | independent | the check passes |
| [ ] | 14 | Prove R13: move `AddSongIntake` into `proofs/tla/`, write the rule into the spec, add the step that saves before Save for the broken config to turn on, add the rule's two configs and replay it on the shipped code | 1 | R13 | `sh scripts/proofs.sh R13` | independent | the check passes |
| [ ] | 15 | Prove R14: add the rule's two configs and replay it on the shipped code | 14 | R14 | `sh scripts/proofs.sh R14` | independent | the check passes |
| [ ] | 16 | Prove R15: move `TaskSimulators` into `proofs/tla/`, add the rule's two configs and replay it on the shipped code | 1 | R15 | `sh scripts/proofs.sh R15` | independent | the check passes |

A piece that moves a spec also points `ios/Tools/check_specs.py` and the links to the spec at its new place, in the same change.
A piece is done only if the check on each push, timed with its proof in, still takes under five minutes.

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
```

## Milestones

The pieces follow no date: each is done when a change first needs its rule's code, or earlier.

## Steps only the owner can do

None.

## Cut first

Nothing is marked.
