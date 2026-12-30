-------------------------- MODULE CatalogKeyName --------------------------
(***************************************************************************)
(* The owner corrects the name of a licensed catalog song's key, which     *)
(* moves no chord, while a phone holds a change of a date that plays it.   *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md section 6.1 D and section 6.6    *)
(* rule 23):                                                               *)
(*                                                                         *)
(*   CorrectionMovesNoChord  A planned date always plays the chords the    *)
(*                           last leader who saved it planned: on the      *)
(*                           server and on every phone that holds it, a    *)
(*                           corrected key name moves none of them,        *)
(*                           whatever was on its way at that moment.       *)
(*   PhonesAgree             A phone with nothing left to send that has    *)
(*                           read the server since its last change shows   *)
(*                           the key and the name the server holds.        *)
(*                                                                         *)
(* It covers SavedState+CatalogKeys (ios/PraiseLineup/Sync), what          *)
(* SyncEngine.flush and readChanges do with a catalog song's key, and what *)
(* the server does with the version a save names. A person's own key goes  *)
(* the same way, with their devices for the phones.                        *)
(*                                                                         *)
(* The server moves the date's key in the save that corrects the name. The *)
(* phone reads the two in two requests, the dates first. A save says which *)
(* version of the song its key counts from, and the server moves the key   *)
(* by every correction since.                                              *)
(*                                                                         *)
(* A key and a name are numbers of half steps, and a date plays the chart  *)
(* moved by the distance between them. A leader picks any distance, and    *)
(* the second correction goes part of the way back, so one key can stand   *)
(* for two distances, as A does in a song named G and in one named D.      *)
(* `meant` holds the distance that was picked: no step decides by it, the  *)
(* rules compare with it.                                                  *)
(*                                                                         *)
(* A save whose answer was lost goes again as it was, with the version it  *)
(* named then, and the server takes it once (SetlistSync).                 *)
(*                                                                         *)
(* Left out: a key changed together with the chords, which moves no date;  *)
(* a person in two churches; the group's whole date list, which waits      *)
(* until the name was read after it; a group that is not open; and a phone *)
(* whose app is older and names no version, whose key the server takes as  *)
(* it is sent. The orders in proofs/cases/R6.txt play the date list and    *)
(* the group that is not open on the app.                                  *)
(***************************************************************************)
EXTENDS Integers

CONSTANTS
    Phones,
    MaxNames,        \* how many times the owner corrects the name, at most twice
    MaxPicks,        \* how many times a leader picks another key for the date
    MaxEdits,        \* how many times a leader changes the setlist otherwise, which is sent whole
    MaxDrops,        \* how many saves lose their answer
    SaysVersion,     \* TRUE: a save says which version its key counts from, and the server moves the key by what came after (as built)
    ReadsFirst,      \* TRUE: a phone reads the name right before it sends a key (as built)
    ReadsAgain,      \* TRUE: it asks for both again when the name is another than it knew (as built)
    WaitingFollows   \* TRUE: a key that waits takes the corrected name (as built)

VARIABLES
    server,          \* [version, key, meant, dateAt, now]: the song's version, the date's key, and two counts of the server's changes
    picks, edits, drops,
    versionOn,       \* per phone: the version of the song it holds
    keyOn, meantOn,  \* per phone: its copy of the date's key
    waits,           \* per phone: its date's key is to be sent
    ready,           \* per phone: it read the name for the key that goes next
    since,           \* per phone: the server change its last read took in
    at,              \* per phone: idle, dates (it has those and asks for the name), again, sent or taken
    got, known,      \* per phone: the dates' answer, and the last version it read or held
    wire,            \* per phone: the key on its way
    kept             \* per phone: how the key on its way, or whose answer was lost, goes again: "no", "new" to the server, or "known" there

vars == <<server, picks, edits, drops, versionOn, keyOn, meantOn, waits, ready, since, at, got, known, wire, kept>>

\* The name of the song's key in each of its versions.
Name(version) == <<0, 2, 1>>[version + 1]
Distances == 0..2

Init ==
    /\ server = [version |-> 0, key |-> 0, meant |-> 0, dateAt |-> 1, now |-> 1]
    /\ picks = 0 /\ edits = 0 /\ drops = 0
    /\ versionOn = [p \in Phones |-> 0] /\ keyOn = [p \in Phones |-> 0] /\ meantOn = [p \in Phones |-> 0]
    /\ waits = [p \in Phones |-> FALSE] /\ ready = [p \in Phones |-> FALSE]
    /\ since = [p \in Phones |-> 1] /\ at = [p \in Phones |-> "idle"]
    /\ got = [p \in Phones |-> [key |-> 0, meant |-> 0, date |-> FALSE, now |-> 1]] /\ known = [p \in Phones |-> 0]
    /\ wire = [p \in Phones |-> [key |-> 0, meant |-> 0, version |-> 0]] /\ kept = [p \in Phones |-> "no"]

Correct ==
    /\ server.version < MaxNames
    /\ server' = [server EXCEPT !.version = @ + 1, !.key = @ + Name(server.version + 1) - Name(server.version), !.dateAt = server.now + 1, !.now = @ + 1]
    /\ UNCHANGED <<picks, edits, drops, versionOn, keyOn, meantOn, waits, ready, since, at, got, known, wire, kept>>

\* A key queued again is a new save, once the one on its way is over.
Asked(p) == IF at[p] \in {"sent", "taken"} THEN kept ELSE [kept EXCEPT ![p] = "no"]

Pick(p) ==
    /\ picks < MaxPicks
    /\ picks' = picks + 1
    /\ \E distance \in Distances :
        /\ keyOn' = [keyOn EXCEPT ![p] = Name(versionOn[p]) + distance]
        /\ meantOn' = [meantOn EXCEPT ![p] = distance]
    /\ waits' = [waits EXCEPT ![p] = TRUE] /\ kept' = Asked(p)
    /\ UNCHANGED <<server, edits, drops, versionOn, ready, since, at, got, known, wire>>

Edit(p) ==
    /\ edits < MaxEdits
    /\ edits' = edits + 1
    /\ waits' = [waits EXCEPT ![p] = TRUE] /\ kept' = Asked(p)
    /\ UNCHANGED <<server, picks, drops, versionOn, keyOn, meantOn, ready, since, at, got, known, wire>>

ReadDates(p) ==
    /\ \/ at[p] = "idle" /\ (IF waits[p] THEN ReadsFirst /\ ~ready[p] ELSE since[p] < server.now)
       \/ at[p] = "again"
    /\ got' = [got EXCEPT ![p] = [key |-> server.key, meant |-> server.meant, date |-> server.dateAt > since[p], now |-> server.now]]
    /\ known' = IF at[p] = "again" THEN known ELSE [known EXCEPT ![p] = versionOn[p]]
    /\ at' = [at EXCEPT ![p] = "dates"]
    /\ UNCHANGED <<server, picks, edits, drops, versionOn, keyOn, meantOn, waits, ready, since, wire, kept>>

ReadName(p) ==
    /\ at[p] = "dates"
    /\ IF ReadsAgain /\ server.version # known[p]
       THEN /\ known' = [known EXCEPT ![p] = server.version]
            /\ at' = [at EXCEPT ![p] = "again"]
            /\ UNCHANGED <<versionOn, keyOn, meantOn, ready, since>>
       ELSE /\ at' = [at EXCEPT ![p] = "idle"]
            /\ versionOn' = [versionOn EXCEPT ![p] = server.version]
            /\ keyOn' = [keyOn EXCEPT ![p] =
                IF waits[p] THEN (IF WaitingFollows THEN @ + Name(server.version) - Name(versionOn[p]) ELSE @)
                ELSE IF got[p].date THEN got[p].key ELSE @]
            /\ meantOn' = [meantOn EXCEPT ![p] = IF got[p].date /\ ~waits[p] THEN got[p].meant ELSE @]
            /\ ready' = [ready EXCEPT ![p] = waits[p]]
            /\ since' = [since EXCEPT ![p] = IF got[p].date /\ waits[p] THEN @ ELSE got[p].now]
            /\ UNCHANGED known
    /\ UNCHANGED <<server, picks, edits, drops, waits, got, wire, kept>>

Send(p) ==
    /\ at[p] = "idle" /\ waits[p] /\ (ReadsFirst => ready[p])
    /\ wire' = IF kept[p] = "no" THEN [wire EXCEPT ![p] = [key |-> keyOn[p], meant |-> meantOn[p], version |-> versionOn[p]]] ELSE wire
    /\ waits' = [waits EXCEPT ![p] = FALSE] /\ ready' = [ready EXCEPT ![p] = FALSE]
    /\ at' = [at EXCEPT ![p] = "sent"]
    /\ UNCHANGED <<server, picks, edits, drops, versionOn, keyOn, meantOn, since, got, known, kept>>

ServerTakes(p) ==
    /\ at[p] = "sent"
    /\ server' = IF kept[p] = "known" THEN server ELSE [server EXCEPT
        !.key = wire[p].key + (IF SaysVersion THEN Name(server.version) - Name(wire[p].version) ELSE 0),
        !.meant = wire[p].meant, !.dateAt = server.now + 1, !.now = @ + 1]
    /\ at' = [at EXCEPT ![p] = "taken"]
    /\ UNCHANGED <<picks, edits, drops, versionOn, keyOn, meantOn, waits, ready, since, got, known, wire, kept>>

Hear(p) ==
    /\ at[p] = "taken"
    /\ at' = [at EXCEPT ![p] = "idle"] /\ kept' = [kept EXCEPT ![p] = "no"]
    /\ UNCHANGED <<server, picks, edits, drops, versionOn, keyOn, meantOn, waits, ready, since, got, known, wire>>

LoseAnswer(p) ==
    /\ at[p] \in {"sent", "taken"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ at' = [at EXCEPT ![p] = "idle"]
    /\ waits' = [waits EXCEPT ![p] = TRUE] /\ ready' = [ready EXCEPT ![p] = FALSE]
    /\ kept' = [kept EXCEPT ![p] = IF waits[p] THEN "no" ELSE IF at[p] = "taken" THEN "known" ELSE IF @ = "no" THEN "new" ELSE @]
    /\ UNCHANGED <<server, picks, edits, versionOn, keyOn, meantOn, since, got, known, wire>>

Next == Correct \/ \E p \in Phones :
    Pick(p) \/ Edit(p) \/ ReadDates(p) \/ ReadName(p) \/ Send(p) \/ ServerTakes(p) \/ Hear(p) \/ LoseAnswer(p)

Spec == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
Quiet(p) == at[p] = "idle" /\ ~waits[p] /\ since[p] = server.now

CorrectionMovesNoChord ==
    /\ server.key - Name(server.version) = server.meant
    /\ \A p \in Phones : keyOn[p] - Name(versionOn[p]) = meantOn[p]

PhonesAgree == \A p \in Phones : Quiet(p) => versionOn[p] = server.version /\ keyOn[p] = server.key /\ meantOn[p] = server.meant

\* The good outcome can happen: the name is corrected as often as it may be and a key picked, and every phone plays the key picked.
NotAllCorrected ==
    ~(/\ \A p \in Phones : Quiet(p)
      /\ server.version = MaxNames /\ picks = MaxPicks /\ server.meant = 2)
=============================================================================
