-------------------------- MODULE CatalogKeyName --------------------------
(***************************************************************************)
(* The owner corrects the name of a licensed catalog song's key, which     *)
(* moves no chord, while a phone holds a change of a date that plays it.   *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md section 6.1 D and section 6.6    *)
(* rule 23):                                                               *)
(*                                                                         *)
(*   CorrectionMovesNoChord  Once every phone has sent and read all there  *)
(*                           is, a planned date plays chords a leader      *)
(*                           planned for it: a corrected key name moved    *)
(*                           none of them.                                 *)
(*   SentUnderTheNewName     A change made before the correction, or on a  *)
(*                           phone that has not heard of it, reaches the   *)
(*                           server under the new name, unless the         *)
(*                           correction comes while it is on its way.      *)
(*   PhonesAgree             A phone with nothing left to send that has    *)
(*                           read the server since its last change shows   *)
(*                           the key and the name the server holds.        *)
(*                                                                         *)
(* It covers SavedState+CatalogKeys (ios/PraiseLineup/Sync) and what       *)
(* SyncEngine.flush and readChanges do with a catalog song's key. A        *)
(* person's own key goes the same way, with their devices for the phones.  *)
(*                                                                         *)
(* The server moves the date's key in the save that corrects the name. The *)
(* phone reads the two in two requests, the dates first.                   *)
(*                                                                         *)
(* A key is a number of half steps, and so is the song's name. A corrected *)
(* name is 10, 20 and so on, and a key a leader picks lies 1 to 9 above    *)
(* the name on their phone, so one key never looks like another. Left out  *)
(* for that reason: a leader who, while a change crosses the correction,   *)
(* picks under the new name the very key the other phone sent. Also left   *)
(* out: a key changed together with the chords, which moves no date, a     *)
(* person in two churches, the group's whole date list, which waits until  *)
(* the name was read after it, and a group that is not open. The orders in *)
(* proofs/cases/R6.txt play the last two on the app.                       *)
(*                                                                         *)
(* No phone can put two orders right, because a request does not say which *)
(* name its key counts from. In both, a key crossed a correction and its   *)
(* phone has not put it right yet, which takes that phone one round:       *)
(*   another leader's phone reads that key and its setlist, changed there, *)
(*   is sent whole after the key was put right; and                        *)
(*   the owner corrects the name once more.                                *)
(* PutRightFirst leaves both out; the today-* runs show each.              *)
(***************************************************************************)
EXTENDS Integers

CONSTANTS
    Phones,
    MaxNames,        \* how many times the owner corrects the name
    MaxPicks,        \* how many times a leader picks another key for the date
    MaxEdits,        \* how many times a leader changes the setlist otherwise, which is sent whole
    MaxDrops,        \* how many saves lose their answer
    ReadsFirst,      \* TRUE: a phone reads the name right before it sends a key (as built)
    ReadsAgain,      \* TRUE: it asks for both again when the name is another than it knew (as built)
    WaitingFollows,  \* TRUE: a key that waits takes the corrected name (as built)
    PutRightFirst,   \* TRUE: neither of the two orders above happens
    CrossedFollows   \* TRUE: so does one that comes back as it was sent (as built)

VARIABLES
    server,          \* [name, key, dateAt, now]: the last two count the server's changes
    names, picks, edits, drops,
    nameOn, keyOn,   \* per phone: its copy of the song's key name, and of the date's key
    waits,           \* per phone: its date's key is to be sent
    ready,           \* per phone: it read the name for the key that goes next
    unread,          \* per phone: it sent the date's key and has not read the date since
    since,           \* per phone: the server change its last read took in
    at,              \* per phone: idle, dates (it has those and asks for the name), again, sent or taken
    got, known,      \* per phone: the dates' answer, and the last name it read or held
    wire,            \* per phone: the key on its way
    passedOn,        \* per phone: the key it holds came from the server while it counted from an old name there
    late,            \* per phone: the name was corrected after the phone last asked for it
    wrong            \* TRUE once a key that no correction crossed reached the server under an old name

vars == <<server, names, picks, edits, drops, nameOn, keyOn, waits, ready, unread, since, at, got, known, wire, passedOn, late, wrong>>

\* Whether a key still counts from another name than `name`.
Old(key, name) == key - name \notin 0..picks

Init ==
    /\ server = [name |-> 0, key |-> 0, dateAt |-> 1, now |-> 1]
    /\ names = 0 /\ picks = 0 /\ edits = 0 /\ drops = 0
    /\ nameOn = [p \in Phones |-> 0] /\ keyOn = [p \in Phones |-> 0]
    /\ waits = [p \in Phones |-> FALSE] /\ ready = [p \in Phones |-> FALSE] /\ unread = [p \in Phones |-> FALSE]
    /\ since = [p \in Phones |-> 1] /\ at = [p \in Phones |-> "idle"]
    /\ got = [p \in Phones |-> [key |-> 0, date |-> FALSE, old |-> FALSE, now |-> 1]] /\ known = [p \in Phones |-> 0]
    /\ wire = [p \in Phones |-> 0] /\ passedOn = [p \in Phones |-> FALSE] /\ late = [p \in Phones |-> FALSE] /\ wrong = FALSE

Correct ==
    /\ names < MaxNames /\ (PutRightFirst => ~Old(server.key, server.name))
    /\ names' = names + 1
    /\ server' = [name |-> 10 * (names + 1), key |-> server.key + 10 * (names + 1) - server.name, dateAt |-> server.now + 1, now |-> server.now + 1]
    /\ late' = [p \in Phones |-> TRUE]
    /\ UNCHANGED <<picks, edits, drops, nameOn, keyOn, waits, ready, unread, since, at, got, known, wire, passedOn, wrong>>

Pick(p) ==
    /\ picks < MaxPicks
    /\ picks' = picks + 1
    /\ keyOn' = [keyOn EXCEPT ![p] = nameOn[p] + picks + 1]
    /\ waits' = [waits EXCEPT ![p] = TRUE] /\ passedOn' = [passedOn EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<server, names, edits, drops, nameOn, ready, unread, since, at, got, known, wire, late, wrong>>

Edit(p) ==
    /\ edits < MaxEdits /\ (PutRightFirst => ~passedOn[p])
    /\ edits' = edits + 1
    /\ waits' = [waits EXCEPT ![p] = TRUE]
    /\ UNCHANGED <<server, names, picks, drops, nameOn, keyOn, ready, unread, since, at, got, known, wire, passedOn, late, wrong>>

ReadDates(p) ==
    /\ \/ at[p] = "idle" /\ (IF waits[p] THEN ReadsFirst /\ ~ready[p] ELSE since[p] < server.now)
       \/ at[p] = "again"
    /\ got' = [got EXCEPT ![p] = [key |-> server.key, date |-> server.dateAt > since[p], old |-> Old(server.key, server.name), now |-> server.now]]
    /\ known' = IF at[p] = "again" THEN known ELSE [known EXCEPT ![p] = nameOn[p]]
    /\ at' = [at EXCEPT ![p] = "dates"]
    /\ UNCHANGED <<server, names, picks, edits, drops, nameOn, keyOn, waits, ready, unread, since, wire, passedOn, late, wrong>>

ReadName(p) ==
    LET moved == server.name - nameOn[p]
        crossed == CrossedFollows /\ unread[p] /\ got[p].date /\ got[p].key = keyOn[p] /\ moved # 0
        follows == crossed \/ (WaitingFollows /\ waits[p])
        toSend == waits[p] \/ crossed
    IN
    /\ at[p] = "dates"
    /\ late' = [late EXCEPT ![p] = FALSE]
    /\ IF ReadsAgain /\ server.name # known[p]
       THEN /\ known' = [known EXCEPT ![p] = server.name]
            /\ at' = [at EXCEPT ![p] = "again"]
            /\ UNCHANGED <<nameOn, keyOn, waits, ready, unread, since, passedOn>>
       ELSE /\ at' = [at EXCEPT ![p] = "idle"]
            /\ nameOn' = [nameOn EXCEPT ![p] = server.name]
            /\ keyOn' = [keyOn EXCEPT ![p] = IF follows THEN @ + moved ELSE IF got[p].date /\ ~waits[p] THEN got[p].key ELSE @]
            /\ passedOn' = [passedOn EXCEPT ![p] = IF got[p].date /\ ~toSend THEN got[p].old ELSE @]
            /\ ready' = [ready EXCEPT ![p] = waits[p]]
            /\ waits' = [waits EXCEPT ![p] = toSend]
            /\ since' = [since EXCEPT ![p] = IF got[p].date /\ waits[p] THEN @ ELSE got[p].now]
            /\ unread' = [unread EXCEPT ![p] = @ /\ (toSend \/ ~got[p].date)]
            /\ UNCHANGED known
    /\ UNCHANGED <<server, names, picks, edits, drops, got, wire, wrong>>

Send(p) ==
    /\ at[p] = "idle" /\ waits[p] /\ (ReadsFirst => ready[p])
    /\ wire' = [wire EXCEPT ![p] = keyOn[p]]
    /\ waits' = [waits EXCEPT ![p] = FALSE] /\ ready' = [ready EXCEPT ![p] = FALSE]
    /\ at' = [at EXCEPT ![p] = "sent"]
    /\ UNCHANGED <<server, names, picks, edits, drops, nameOn, keyOn, unread, since, got, known, passedOn, late, wrong>>

ServerTakes(p) ==
    /\ at[p] = "sent"
    /\ server' = [server EXCEPT !.key = wire[p], !.dateAt = server.now + 1, !.now = @ + 1]
    /\ wrong' = (wrong \/ (~(late[p] /\ ReadsFirst) /\ Old(wire[p], server.name)))
    /\ at' = [at EXCEPT ![p] = "taken"]
    /\ UNCHANGED <<names, picks, edits, drops, nameOn, keyOn, waits, ready, unread, since, got, known, wire, passedOn, late>>

Hear(p) ==
    /\ at[p] = "taken"
    /\ at' = [at EXCEPT ![p] = "idle"]
    /\ unread' = [unread EXCEPT ![p] = TRUE]
    /\ UNCHANGED <<server, names, picks, edits, drops, nameOn, keyOn, waits, ready, since, got, known, wire, passedOn, late, wrong>>

LoseAnswer(p) ==
    /\ at[p] \in {"sent", "taken"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ at' = [at EXCEPT ![p] = "idle"]
    /\ waits' = [waits EXCEPT ![p] = TRUE] /\ ready' = [ready EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<server, names, picks, edits, nameOn, keyOn, unread, since, got, known, wire, passedOn, late, wrong>>

Next == Correct \/ \E p \in Phones :
    Pick(p) \/ Edit(p) \/ ReadDates(p) \/ ReadName(p) \/ Send(p) \/ ServerTakes(p) \/ Hear(p) \/ LoseAnswer(p)

Spec == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
Quiet(p) == at[p] = "idle" /\ ~waits[p] /\ since[p] = server.now

CorrectionMovesNoChord == (\A p \in Phones : Quiet(p)) => ~Old(server.key, server.name)

SentUnderTheNewName == ~wrong

PhonesAgree == \A p \in Phones : Quiet(p) => nameOn[p] = server.name /\ keyOn[p] = server.key

\* The good outcome can happen: the name is corrected as often as it may be and a key picked, and every phone plays the key picked.
NotAllCorrected ==
    ~(/\ \A p \in Phones : Quiet(p)
      /\ names = MaxNames /\ picks = 1 /\ server.key = server.name + 1)
=============================================================================
