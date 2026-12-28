--------------------------- MODULE AwayFirstRead ---------------------------
(***************************************************************************)
(* One person's away days on a phone they just signed in on, from before   *)
(* that phone has read the days the server holds, while they change the    *)
(* days on another phone too, and requests are lost or the app restarts.   *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, "Away dates", and issue   *)
(* #1592):                                                                 *)
(*                                                                         *)
(*   NeverReplaces  An away day added on a phone that has not read the     *)
(*                  person's days yet joins the days the server holds, and *)
(*                  never replaces them.  Once read, a phone takes a day   *)
(*                  off the server only when the person took it off there. *)
(*   Reaches        A day the person added is on the server once the phone *)
(*                  has nothing waiting.                                   *)
(*   Shown          A day that waits stays on the phone.                   *)
(*                                                                         *)
(* It covers MyAway, Store.setMyAway, awayUnsent, awaySent, adoptMyAway    *)
(* and SyncEngine's sendAway and pullAway.  A phone sends its days whole,  *)
(* and the server keeps them as sent.  AwayDates has what happens to the   *)
(* list once it was read.                                                  *)
(*                                                                         *)
(* Left out: a day put on another phone between this phone's read and its  *)
(* send, which the list sent last still takes off (the design of           *)
(* TECH-SPEC.md); a list the server refuses; days that have ended; a       *)
(* sign-in the server ended, which keeps the days as they are until the    *)
(* same person signs in again (AwayDates).  A late answer to the person    *)
(* who signed out is dropped (SessionGroups).                              *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS
    MaxDay,         \* the days there are to mark
    MaxChanges,     \* how often a day is added or taken off on this phone
    MaxElsewhere,   \* how often on another phone, which reads and sends at once
    MaxStops,       \* how many requests or answers are lost, a restart of the app included
    MaxSignOuts,
    WaitsForRead,   \* TRUE: days added before the first read wait for it (as built)
    ReadJoins       \* TRUE: the first read joins the days that wait (as built); FALSE: it takes their place

Days == 1..MaxDay

VARIABLES
    server,    \* the days the server holds
    here,      \* the days the phone shows
    mark,      \* what the phone knows of its days: "never read", "waits to be read", "unsent" or "in step"
    open,      \* a group is open, so rounds run
    wire,      \* the one request of the round that runs
    left,      \* what is left of each bound
    \* What only the rules read:
    got,       \* the phone took an answer to a read since the sign-in
    snap,      \* the days of the last answer it took
    off,       \* the days taken off here since
    offSent,   \* those of them when the list on its way was made
    owed,      \* the days added here that no list the server took or sent since held
    early,     \* the days added here before any answer
    replaced   \* a list this phone sent took a day off the server that nobody took off

vars == <<server, here, mark, open, wire, left, got, snap, off, offSent, owed, early, replaced>>

Idle == [is |-> "none", list |-> {}]

TypeOK ==
    /\ server \subseteq Days /\ here \subseteq Days /\ open \in BOOLEAN
    /\ mark \in {"never read", "waits to be read", "unsent", "in step"}
    /\ wire \in [is : {"none", "put going", "put taken", "get going", "get read"}, list : SUBSET Days]
    /\ got \in BOOLEAN /\ replaced \in BOOLEAN
    /\ snap \subseteq Days /\ off \subseteq Days /\ offSent \subseteq Days /\ owed \subseteq Days /\ early \subseteq Days

Init ==
    /\ server \in SUBSET Days /\ here = {} /\ mark = "never read" /\ open \in BOOLEAN /\ wire = Idle
    /\ left = [changes |-> MaxChanges, elsewhere |-> MaxElsewhere, stops |-> MaxStops, signOuts |-> MaxSignOuts]
    /\ got = FALSE /\ snap = {} /\ off = {} /\ offSent = {} /\ owed = {} /\ early = {} /\ replaced = FALSE

Unread == mark \in {"never read", "waits to be read"}

\* Without the wait, the app before issue #1592 marked a list it never read as changed here.
Marked == IF Unread /\ WaitsForRead THEN "waits to be read" ELSE "unsent"

Add(d) ==
    /\ left.changes > 0 /\ d \notin here
    /\ left' = [left EXCEPT !.changes = @ - 1]
    /\ here' = here \cup {d} /\ mark' = Marked
    /\ off' = off \ {d} /\ owed' = owed \cup {d} /\ early' = IF got THEN early ELSE early \cup {d}
    /\ UNCHANGED <<server, open, wire, got, snap, offSent, replaced>>

TakeOff(d) ==
    /\ left.changes > 0 /\ d \in here
    /\ left' = [left EXCEPT !.changes = @ - 1]
    /\ here' = here \ {d} /\ mark' = Marked
    /\ off' = off \cup {d} /\ owed' = owed \ {d} /\ early' = early \ {d}
    /\ UNCHANGED <<server, open, wire, got, snap, offSent, replaced>>

Elsewhere(d) ==
    /\ left.elsewhere > 0 /\ left' = [left EXCEPT !.elsewhere = @ - 1]
    /\ server' = IF d \in server THEN server \ {d} ELSE server \cup {d}
    /\ UNCHANGED <<here, mark, open, wire, got, snap, off, offSent, owed, early, replaced>>

\* A group opens, or the open one goes. A request that runs then still ends.
GroupMoves ==
    /\ open' = ~open
    /\ UNCHANGED <<server, here, mark, wire, left, got, snap, off, offSent, owed, early, replaced>>

\* Settings and the question before it count what waits, so the person knows it goes. The same person may sign in again.
SignOut ==
    /\ left.signOuts > 0 /\ left' = [left EXCEPT !.signOuts = @ - 1]
    /\ here' = {} /\ mark' = "never read" /\ open' \in BOOLEAN /\ wire' = Idle
    /\ got' = FALSE /\ snap' = {} /\ off' = {} /\ offSent' = {} /\ owed' = {} /\ early' = {}
    /\ UNCHANGED <<server, replaced>>

Send ==
    /\ open /\ wire.is = "none" /\ mark = "unsent"
    /\ wire' = [is |-> "put going", list |-> here] /\ offSent' = off
    /\ UNCHANGED <<server, here, mark, open, left, got, snap, off, owed, early, replaced>>

PutArrives ==
    /\ wire.is = "put going" /\ wire' = [wire EXCEPT !.is = "put taken"]
    /\ server' = wire.list /\ owed' = owed \ wire.list
    /\ replaced' = (replaced \/ \E d \in server \ wire.list : ~got \/ (d \in snap /\ d \notin offSent))
    /\ UNCHANGED <<here, mark, open, left, got, snap, off, offSent, early>>

\* A change made while the list was on its way stays marked.
PutAnswered ==
    /\ wire.is = "put taken" /\ wire' = Idle
    /\ mark' = IF here = wire.list THEN "in step" ELSE mark
    /\ owed' = IF here = wire.list THEN {} ELSE owed
    /\ UNCHANGED <<server, here, open, left, got, snap, off, offSent, early, replaced>>

\* A full round reads the server's days unless a list waits to be sent.
Read ==
    /\ open /\ wire.is = "none" /\ mark # "unsent"
    /\ wire' = [is |-> "get going", list |-> {}]
    /\ UNCHANGED <<server, here, mark, open, left, got, snap, off, offSent, owed, early, replaced>>

GetArrives ==
    /\ wire.is = "get going" /\ wire' = [is |-> "get read", list |-> server]
    /\ UNCHANGED <<server, here, mark, open, left, got, snap, off, offSent, owed, early, replaced>>

GetAnswered ==
    /\ wire.is = "get read" /\ wire' = Idle
    /\ IF mark = "unsent"
       THEN UNCHANGED <<here, mark, got, snap, off, offSent, owed>>
       ELSE LET added == IF Unread /\ ReadJoins THEN here \ wire.list ELSE {}
            IN /\ here' = wire.list \cup added
               /\ mark' = IF added = {} THEN "in step" ELSE "unsent"
               /\ got' = TRUE /\ snap' = wire.list /\ off' = {} /\ owed' = owed \ wire.list
    /\ UNCHANGED <<server, open, left, offSent, early, replaced>>

Lose ==
    /\ wire.is # "none" /\ left.stops > 0
    /\ wire' = Idle /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, here, mark, open, got, snap, off, offSent, owed, early, replaced>>

Next ==
    \/ GroupMoves \/ SignOut \/ Send \/ PutArrives \/ PutAnswered \/ Read \/ GetArrives \/ GetAnswered \/ Lose
    \/ \E d \in Days : Add(d) \/ TakeOff(d) \/ Elsewhere(d)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

NeverReplaces == ~replaced

Reaches == mark = "in step" => owed = {}

Shown == owed \subseteq here

\* The good outcome, written as what never happens, so the reach run must break it: a day added before the first read and one marked on
\* another phone are both on the server and on this phone, with nothing waiting.
NeverJoined == ~(mark = "in step" /\ early # {} /\ snap \ early # {} /\ early \cup snap = here /\ server = here)
=============================================================================
