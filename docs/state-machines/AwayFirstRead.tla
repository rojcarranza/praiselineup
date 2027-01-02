--------------------------- MODULE AwayFirstRead ---------------------------
(***************************************************************************)
(* One person's away days on a phone they just signed in on, from before   *)
(* that phone has read the days the server holds, while they change the    *)
(* days on another phone too, and requests are lost or the app restarts.   *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, "Away dates", and         *)
(* issues #1592 and #1678):                                                *)
(*                                                                         *)
(*   NeverReplaces  An away day added on a phone that has not read the     *)
(*                  person's days yet joins the days the server holds, and *)
(*                  never replaces them.  A phone takes a day off the      *)
(*                  server only when the person took it off there, also a  *)
(*                  day marked on another phone since this one last read.  *)
(*   Reaches        A day the person added is on the server once the phone *)
(*                  has nothing waiting.                                   *)
(*   Goes           A day the person took off here last is gone here once  *)
(*                  nothing waits, also one marked on another phone too.   *)
(*                  One the server gets there after this phone read or     *)
(*                  sent a list without it is newer, and shows.            *)
(*   Shown          A day that waits stays on the phone.                   *)
(*                                                                         *)
(* It covers MyAway, UnsentChanges (the mark, and the list a change is     *)
(* counted from), Store.setMyAway, awayUnsent, joinMyAway, awaySent,       *)
(* adoptMyAway, ListMerge and SyncEngine's sendAway and pullAway.  A phone *)
(* sends its days whole, joined with the ones it reads right before, and   *)
(* the server here keeps them as sent, as one that does not know `from`    *)
(* does.  AwayDates has what happens to the list once it was read.         *)
(*                                                                         *)
(* Left out, and what the list sent last still takes off or puts back: a   *)
(* day put on another phone in the moment between that read and the send,  *)
(* and a day taken off there after the answer to a send was lost.  Also a  *)
(* list the server refuses; days that have ended; a                        *)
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
    ReadJoins,      \* TRUE: the first read joins the days that wait (as built); FALSE: it takes their place
    CountsLast,     \* TRUE: what was done last here with a day counts (as built); FALSE: a day added and taken off again is no change
    SendJoins       \* TRUE: a list is joined with the server's right before it goes (as built); FALSE: it goes as it is

Days == 1..MaxDay

VARIABLES
    server,    \* the days the server holds
    here,      \* the days the phone shows
    heard,     \* the days that the changes here are counted from: the server's, with a day taken off here in them and one added here not
    mark,      \* what the phone knows of its days: "never read", "waits to be read", "unsent" or "in step"
    open,      \* a group is open, so rounds run
    wire,      \* the one request of the round that runs
    left,      \* what is left of each bound
    \* What only the rules read:
    got,       \* the phone took an answer to a read since the sign-in
    snap,      \* the days of the last answer it took
    off,       \* the days taken off here that no list the server answered lacks
    offSent,   \* those of them when the list on its way was made
    late,      \* the days put on another phone since the server's days were read for the list on its way
    owed,      \* the days added here that no list the server took or sent since held
    early,     \* the days added here before any answer
    gone,      \* the days taken off here last, but not one the server got since, or since a list without it
    replaced   \* a list this phone sent took a day off the server that nobody took off

vars == <<server, here, heard, mark, open, wire, left, got, snap, off, offSent, late, owed, early, gone, replaced>>

Idle == [is |-> "none", list |-> {}]

TypeOK ==
    /\ server \subseteq Days /\ here \subseteq Days /\ heard \subseteq Days /\ late \subseteq Days /\ open \in BOOLEAN
    /\ mark \in {"never read", "waits to be read", "unsent", "in step"}
    /\ wire \in [is : {"none", "ask going", "ask read", "put going", "put taken", "get going", "get read"}, list : SUBSET Days]
    /\ got \in BOOLEAN /\ replaced \in BOOLEAN
    /\ snap \subseteq Days /\ off \subseteq Days /\ offSent \subseteq Days /\ owed \subseteq Days /\ early \subseteq Days
    /\ gone \subseteq Days

Init ==
    /\ server \in SUBSET Days /\ here = {} /\ heard = {} /\ late = {} /\ mark = "never read" /\ open \in BOOLEAN /\ wire = Idle
    /\ left = [changes |-> MaxChanges, elsewhere |-> MaxElsewhere, stops |-> MaxStops, signOuts |-> MaxSignOuts]
    /\ got = FALSE /\ snap = {} /\ off = {} /\ offSent = {} /\ owed = {} /\ early = {} /\ gone = {} /\ replaced = FALSE

Unread == mark \in {"never read", "waits to be read"}

\* Without the wait, the app before issue #1592 marked a list it never read as changed here.
Marked == IF Unread /\ WaitsForRead THEN "waits to be read" ELSE "unsent"

\* The days a change is made on: in step, those shown.
Base == IF mark = "in step" THEN here ELSE heard

Add(d) ==
    /\ left.changes > 0 /\ d \notin here
    /\ left' = [left EXCEPT !.changes = @ - 1]
    /\ here' = here \cup {d} /\ mark' = Marked
    /\ heard' = IF CountsLast THEN Base \ {d} ELSE Base
    /\ gone' = gone \ {d}
    /\ off' = off \ {d} /\ owed' = (IF d \in Base /\ ~CountsLast THEN owed ELSE owed \cup {d}) /\ early' = IF got THEN early ELSE early \cup {d}
    /\ UNCHANGED <<server, open, wire, got, snap, offSent, late, replaced>>

TakeOff(d) ==
    /\ left.changes > 0 /\ d \in here
    /\ left' = [left EXCEPT !.changes = @ - 1]
    /\ here' = here \ {d} /\ mark' = Marked
    /\ heard' = IF CountsLast THEN Base \cup {d} ELSE Base
    /\ gone' = gone \cup {d}
    /\ off' = off \cup {d} /\ owed' = owed \ {d} /\ early' = early \ {d}
    /\ UNCHANGED <<server, open, wire, got, snap, offSent, late, replaced>>

Elsewhere(d) ==
    /\ left.elsewhere > 0 /\ left' = [left EXCEPT !.elsewhere = @ - 1]
    /\ server' = IF d \in server THEN server \ {d} ELSE server \cup {d}
    /\ late' = IF d \notin server /\ wire.is \in {"ask read", "put going"} THEN late \cup {d} ELSE late
    /\ gone' = IF d \in server THEN gone ELSE gone \ {d}
    /\ UNCHANGED <<here, heard, mark, open, wire, got, snap, off, offSent, owed, early, replaced>>

\* A group opens, or the open one goes. A request that runs then still ends.
GroupMoves ==
    /\ open' = ~open
    /\ UNCHANGED <<server, here, heard, mark, wire, left, got, snap, off, offSent, late, owed, early, gone, replaced>>

\* Settings and the question before it count what waits, so the person knows it goes. The same person may sign in again.
SignOut ==
    /\ left.signOuts > 0 /\ left' = [left EXCEPT !.signOuts = @ - 1]
    /\ here' = {} /\ heard' = {} /\ late' = {} /\ mark' = "never read" /\ open' \in BOOLEAN /\ wire' = Idle
    /\ got' = FALSE /\ snap' = {} /\ off' = {} /\ offSent' = {} /\ owed' = {} /\ early' = {} /\ gone' = {}
    /\ UNCHANGED <<server, replaced>>

\* A list that waits: the server's days are asked for first.
Ask ==
    /\ SendJoins /\ open /\ wire.is = "none" /\ mark = "unsent"
    /\ wire' = [is |-> "ask going", list |-> {}] /\ late' = {}
    /\ UNCHANGED <<server, here, heard, mark, open, left, got, snap, off, offSent, owed, early, gone, replaced>>

AskArrives ==
    /\ wire.is = "ask going" /\ wire' = [is |-> "ask read", list |-> server]
    /\ UNCHANGED <<server, here, heard, mark, open, left, got, snap, off, offSent, late, owed, early, gone, replaced>>

\* The days read, with what changed here (ListMerge).
Joined == (wire.list \ (heard \ here)) \cup (here \ heard)

\* Each day as the one who changed it left it. The same list as the server's needs no sending.
Join ==
    /\ wire.is = "ask read"
    /\ LET joined == Joined
       IN /\ here' = joined /\ heard' = wire.list /\ got' = TRUE /\ snap' = wire.list
          /\ owed' = owed \ wire.list /\ gone' = gone \cap wire.list
          /\ IF joined = wire.list
             THEN mark' = "in step" /\ wire' = Idle /\ off' = {} /\ UNCHANGED offSent
             ELSE \* A day that came back with the server's days is not taken off any more.
                  wire' = [is |-> "put going", list |-> joined] /\ UNCHANGED mark
                  /\ off' = (off \cap wire.list) \ joined /\ offSent' = (off \cap wire.list) \ joined
    /\ UNCHANGED <<server, open, left, late, early, replaced>>

SendAsItIs ==
    /\ ~SendJoins /\ open /\ wire.is = "none" /\ mark = "unsent"
    /\ wire' = [is |-> "put going", list |-> here] /\ offSent' = off /\ late' = {}
    /\ UNCHANGED <<server, here, heard, mark, open, left, got, snap, off, owed, early, gone, replaced>>

PutArrives ==
    /\ wire.is = "put going" /\ wire' = [wire EXCEPT !.is = "put taken"]
    /\ server' = wire.list /\ owed' = owed \ wire.list
    /\ replaced' = (replaced \/ \E d \in server \ wire.list : ~got \/ (d \notin offSent /\ d \notin late))
    /\ UNCHANGED <<here, heard, mark, open, left, got, snap, off, offSent, late, early, gone>>

\* A change made while the list was on its way stays marked, and was made on that list.
PutAnswered ==
    /\ wire.is = "put taken" /\ wire' = Idle
    /\ mark' = IF here = wire.list THEN "in step" ELSE mark
    /\ heard' = wire.list /\ off' = off \ offSent /\ gone' = gone \cap wire.list
    /\ owed' = IF here = wire.list THEN {} ELSE owed
    /\ UNCHANGED <<server, here, open, left, got, snap, offSent, late, early, replaced>>

\* A full round reads the server's days unless a list waits to be sent.
Read ==
    /\ open /\ wire.is = "none" /\ mark # "unsent"
    /\ wire' = [is |-> "get going", list |-> {}]
    /\ UNCHANGED <<server, here, heard, mark, open, left, got, snap, off, offSent, late, owed, early, gone, replaced>>

GetArrives ==
    /\ wire.is = "get going" /\ wire' = [is |-> "get read", list |-> server]
    /\ UNCHANGED <<server, here, heard, mark, open, left, got, snap, off, offSent, late, owed, early, gone, replaced>>

GetAnswered ==
    /\ wire.is = "get read" /\ wire' = Idle
    /\ IF mark = "unsent"
       THEN UNCHANGED <<here, heard, mark, got, snap, off, owed, gone>>
       ELSE LET joined == IF Unread /\ ReadJoins THEN Joined ELSE wire.list
            IN /\ here' = joined /\ heard' = wire.list
               /\ mark' = IF joined = wire.list THEN "in step" ELSE "unsent"
               /\ got' = TRUE /\ snap' = wire.list /\ off' = (off \cap wire.list) \ joined
               /\ owed' = owed \ wire.list /\ gone' = gone \cap wire.list
    /\ UNCHANGED <<server, open, left, offSent, late, early, replaced>>

Lose ==
    /\ wire.is # "none" /\ left.stops > 0
    /\ wire' = Idle /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, here, heard, mark, open, got, snap, off, offSent, late, owed, early, gone, replaced>>

Next ==
    \/ GroupMoves \/ SignOut \/ Ask \/ AskArrives \/ Join \/ SendAsItIs \/ PutArrives \/ PutAnswered \/ Read \/ GetArrives \/ GetAnswered \/ Lose
    \/ \E d \in Days : Add(d) \/ TakeOff(d) \/ Elsewhere(d)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

NeverReplaces == ~replaced

Reaches == mark = "in step" => owed = {}

Shown == owed \subseteq here

Goes == mark = "in step" => gone \cap here = {}

\* The good outcome, written as what never happens, so the reach run must break it: a day added before the first read and one marked on
\* another phone are both on the server and on this phone, with nothing waiting.
NeverJoined == ~(mark = "in step" /\ early # {} /\ snap \ early # {} /\ early \cup snap = here /\ server = here)
=============================================================================
