----------------------------- MODULE AwayDates -----------------------------
(***************************************************************************)
(* One person's away dates on one phone and on the server, while their     *)
(* groups open and go, the list of their groups fails to load, the phone   *)
(* loses requests or restarts, and they change the list on another phone.  *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, "Away dates", and issue   *)
(* #1588):                                                                 *)
(*                                                                         *)
(*   Kept       What a signed-in person sets stays on the phone until the  *)
(*              server has it or they set it again. It does not matter     *)
(*              whether a group of theirs was open.                        *)
(*   Reaches    Once a full round ends with nothing set since, the server  *)
(*              has taken what they set.                                   *)
(*                                                                         *)
(* It covers Store.setMyAway, awayUnsent, awaySent and adoptMyAway, and    *)
(* the order of SyncEngine's round: it sends a marked list and only then   *)
(* reads the server's.                                                     *)
(*                                                                         *)
(* One value stands for the whole list, because the app sends and takes it *)
(* whole: the last list sent wins over one made on another phone.          *)
(*                                                                         *)
(* The phone has read the list before the first change here; AwayFirstRead  *)
(* covers one that has not.                                                *)
(*                                                                         *)
(* Left out: a sign-in the server ended and a change made after it (issue  *)
(* #1544); signing out, which clears the list, and a second person on the  *)
(* phone; a list the server refuses (its copy comes back and Settings says *)
(* why) or has no route for; ranges that have ended, which leave the list  *)
(* at the next change.                                                     *)
(***************************************************************************)
EXTENDS Integers

CONSTANTS
    MaxChanges,       \* how often the list is changed on this phone
    MaxElsewhere,     \* how often it is changed on another phone, which sends it
    MaxGroupMoves,    \* how often a group opens or the open one goes
    MaxStops,         \* how many requests or answers are lost, a relaunch of the app included
    MarksWithNoGroup  \* TRUE: a change is marked unsent whether or not a group is open (as built)

None == 0             \* the empty list the phone and the server start with
Changes == 1..(MaxChanges + MaxElsewhere)

VARIABLES
    server,    \* the list the server holds, by the change that made it
    here,      \* the list the phone shows
    unsent,    \* the phone's mark: changed here and not yet taken
    session,   \* "loading groups" (signed in, the list of groups not read), "no groups" or "in group"
    wire,      \* the one request of the round that runs
    left,      \* what is left of each bound
    \* What only the rules read:
    count,     \* how many changes there are
    last,      \* the last change on this phone
    made,      \* the session the last change on this phone was made in
    taken,     \* the changes the server took
    synced     \* a full round ended and nothing was set here since

vars == <<server, here, unsent, session, wire, left, count, last, made, taken, synced>>

Idle == [is |-> "none", list |-> None]
Sessions == {"loading groups", "no groups", "in group"}

TypeOK ==
    /\ server \in Changes \cup {None} /\ here \in Changes \cup {None} /\ unsent \in BOOLEAN
    /\ session \in Sessions
    /\ wire \in [is : {"none", "put going", "put taken", "get going", "get read"}, list : Changes \cup {None}]
    /\ count \in 0..(MaxChanges + MaxElsewhere) /\ last \in Changes \cup {None} /\ made \in Sessions \cup {"not yet"}
    /\ taken \subseteq Changes /\ synced \in BOOLEAN

Init ==
    /\ server = None /\ here = None /\ unsent = FALSE /\ session \in Sessions /\ wire = Idle
    /\ left = [changes |-> MaxChanges, elsewhere |-> MaxElsewhere, groups |-> MaxGroupMoves, stops |-> MaxStops]
    /\ count = 0 /\ last = None /\ made = "not yet" /\ taken = {} /\ synced = FALSE

\* They add a range, take one off, or both. A change with no group open clears the mark in the app before issue #1588.
Change ==
    /\ left.changes > 0 /\ left' = [left EXCEPT !.changes = @ - 1]
    /\ count' = count + 1 /\ here' = count + 1 /\ last' = count + 1 /\ made' = session
    /\ unsent' = (session = "in group" \/ MarksWithNoGroup)
    /\ synced' = FALSE
    /\ UNCHANGED <<server, session, wire, taken>>

Elsewhere ==
    /\ left.elsewhere > 0 /\ left' = [left EXCEPT !.elsewhere = @ - 1]
    /\ count' = count + 1 /\ server' = count + 1
    /\ UNCHANGED <<here, unsent, session, wire, last, made, taken, synced>>

\* The list of their groups is read and one opens, or they join one; the open one goes; or a relaunch or a new sign-in cannot read the list.
GroupMoves(to) ==
    /\ left.groups > 0 /\ to # session /\ left' = [left EXCEPT !.groups = @ - 1]
    /\ session' = to
    /\ UNCHANGED <<server, here, unsent, wire, count, last, made, taken, synced>>

Send ==
    /\ session = "in group" /\ wire.is = "none" /\ unsent
    /\ wire' = [is |-> "put going", list |-> here]
    /\ UNCHANGED <<server, here, unsent, session, left, count, last, made, taken, synced>>

PutArrives ==
    /\ wire.is = "put going" /\ wire' = [wire EXCEPT !.is = "put taken"]
    /\ server' = wire.list /\ taken' = taken \cup {wire.list}
    /\ UNCHANGED <<here, unsent, session, left, count, last, made, synced>>

\* A change made while the list was on its way stays marked.
PutAnswered ==
    /\ wire.is = "put taken" /\ wire' = Idle
    /\ unsent' = (unsent /\ here # wire.list)
    /\ UNCHANGED <<server, here, session, left, count, last, made, taken, synced>>

\* A round that could not send a marked list ends there, so the server's is asked for only with nothing marked.
Read ==
    /\ session = "in group" /\ wire.is = "none" /\ ~unsent
    /\ wire' = [is |-> "get going", list |-> None]
    /\ UNCHANGED <<server, here, unsent, session, left, count, last, made, taken, synced>>

GetArrives ==
    /\ wire.is = "get going" /\ wire' = [is |-> "get read", list |-> server]
    /\ UNCHANGED <<server, here, unsent, session, left, count, last, made, taken, synced>>

\* The answer leaves a marked list alone.
GetAnswered ==
    /\ wire.is = "get read" /\ wire' = Idle
    /\ here' = IF unsent THEN here ELSE wire.list
    /\ synced' = ~unsent
    /\ UNCHANGED <<server, unsent, session, left, count, last, made, taken>>

Lose ==
    /\ wire.is # "none" /\ left.stops > 0
    /\ wire' = Idle /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, here, unsent, session, count, last, made, taken, synced>>

Next ==
    \/ Change \/ Elsewhere \/ Send \/ PutArrives \/ PutAnswered \/ Read \/ GetArrives \/ GetAnswered \/ Lose
    \/ \E to \in Sessions : GroupMoves(to)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

Kept == last # None => here = last \/ last \in taken

Reaches == synced /\ last # None => last \in taken

\* The good outcome, written as what never happens, so the reach run must break it: a change made with no group open is on the server, and
\* the phone shows it after a full round.
NeverArrives == ~(synced /\ last # None /\ made # "in group" /\ here = last /\ server = last)
=============================================================================
