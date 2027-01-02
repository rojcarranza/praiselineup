----------------------------- MODULE AwayDates -----------------------------
(***************************************************************************)
(* The away days kept on one phone and on the server, while the groups of  *)
(* the person open and go, the list of their groups fails to load, the     *)
(* phone loses requests or restarts, the server ends their sign-in and     *)
(* they, or somebody else, sign in on the phone, and each of them changes  *)
(* their days on another phone too.                                        *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, "Away dates", and issues  *)
(* #1588, #1544, #1678 and #1691):                                         *)
(*                                                                         *)
(*   Kept       What a person sets stays on the phone until the server has *)
(*              it, they set it again or somebody else signs in there. It  *)
(*              does not matter whether a group of theirs was open, or     *)
(*              whether the server ended their sign-in before or after.    *)
(*   Reaches    Once a full round ends with nothing set since, the server  *)
(*              has taken what they set. It does not matter whether the    *)
(*              owner blocked the open group.                              *)
(*   TheirOwn   A phone puts a day on a person's list, or takes one off,   *)
(*              only when that same person did so on it.                   *)
(*                                                                         *)
(* It covers Store.setMyAway, UnsentChanges (the mark and `heard`),        *)
(* awayUnsent, joinMyAway, awaySent,                                       *)
(* adoptMyAway, SavedState.ownAway, what endSession and startSession leave *)
(* of the list, and SyncEngine's sendAway and pullAway: a round reads the  *)
(* server's list right before it sends one that waits and joins the two    *)
(* (ListMerge), and reads the server's again once nothing waits.           *)
(*                                                                         *)
(* The first person's phone has read their list before the first change    *)
(* here. AwayFirstRead has more of a phone that has not, and of a day that *)
(* is changed on two phones: what of it stays, goes and shows.             *)
(*                                                                         *)
(* Left out: signing out, which clears the list; a day changed on another  *)
(* phone in the moment between the read and the send (`late`); a list the  *)
(* server refuses (its copy comes back and Settings says why) or has no    *)
(* route for; ranges that have ended, which leave the list at the next     *)
(* change.                                                                 *)
(***************************************************************************)
EXTENDS Integers

CONSTANTS
    MaxDay,           \* the days there are to mark
    MaxChanges,       \* how often a day is marked or taken off on this phone
    MaxElsewhere,     \* how often on another phone, which reads and sends at once
    MaxGroupMoves,    \* how often a group opens or the open one goes
    MaxStops,         \* how many requests or answers are lost, a relaunch of the app included
    MaxEnds,          \* how often the server ends the sign-in
    MarksWithNoGroup, \* TRUE: a change is marked unsent whether or not a group is open (as built)
    ChangesOnceEnded, \* FALSE: once the server ended the sign-in, nothing changes the list until they sign in again (as built)
    SyncsWhileBlocked, \* TRUE: a round sends and reads the list also while the owner blocks the open group (as built)
    CountsTheirOwn    \* TRUE: the list that changes are counted from is the signed-in person's own (as built); FALSE: whoever's is kept

Days == 1..MaxDay
People == {"anna", "daniel"}

VARIABLES
    server,    \* each person's days on the server
    list,      \* the list kept on the phone: whose it is, its days, the days its changes are counted from while it waits, and its mark
    who,       \* who is signed in, or was last
    session,   \* "loading groups" (signed in, the list of groups not read), "no groups", "in group" or "ended" (by the server)
    wire,      \* the one request of the round that runs, and whose it is
    left,      \* what is left of each bound
    \* What only the rules read:
    want,      \* what `who` did last with each day on this phone and the server has not had since: "on", "off" or "nothing"
    made,      \* the session their last change was made in, or "before an end": it still waited as the sign-in ended
    putOn,     \* the days each person ever marked on this phone
    tookOff,   \* and took off
    late,      \* the days changed on another phone since the server's list was read for the one on its way
    foreign,   \* a list this phone sent changed a day that its person had not changed here
    synced     \* a full round ended and nothing was set here since

vars == <<server, list, who, session, wire, left, want, made, putOn, tookOff, late, foreign, synced>>

Idle == [is |-> "none", of |-> "nobody", days |-> {}]
SignedIn == {"loading groups", "no groups", "in group"}
Sessions == SignedIn \cup {"ended"}
Nothing == [d \in Days |-> "nothing"]

TypeOK ==
    /\ server \in [People -> SUBSET Days] /\ who \in People /\ session \in Sessions
    /\ list \in [of : People \cup {"nobody"}, days : SUBSET Days, heard : SUBSET Days, mark : {"in step", "unsent", "unread"}]
    /\ wire \in [is : {"none", "ask going", "ask read", "put going", "put taken", "get going", "get read"},
                 of : People \cup {"nobody"}, days : SUBSET Days]
    /\ want \in [Days -> {"on", "off", "nothing"}] /\ made \in Sessions \cup {"not yet", "before an end"}
    /\ putOn \in [People -> SUBSET Days] /\ tookOff \in [People -> SUBSET Days] /\ late \subseteq Days
    /\ foreign \in BOOLEAN /\ synced \in BOOLEAN

Init ==
    /\ server \in [People -> SUBSET Days] /\ who = "anna" /\ session \in SignedIn /\ wire = Idle
    /\ list = [of |-> "anna", days |-> server["anna"], heard |-> {}, mark |-> "in step"]
    /\ left = [changes |-> MaxChanges, elsewhere |-> MaxElsewhere, groups |-> MaxGroupMoves, stops |-> MaxStops, ends |-> MaxEnds]
    /\ want = Nothing /\ made = "not yet" /\ putOn = [p \in People |-> {}] /\ tookOff = [p \in People |-> {}]
    /\ late = {} /\ foreign = FALSE /\ synced = FALSE

\* The list as the app reads it for the person signed in: somebody else's is none, and was never read.
Own == IF list.of = who THEN list ELSE [of |-> who, days |-> {}, heard |-> IF CountsTheirOwn THEN {} ELSE list.heard, mark |-> "unread"]

\* A day marked or taken off. A change with no group open clears the mark in the app before issue #1588. Once the server ended the sign-in, a
\* change is refused; in the app before issue #1544 it took the kept list's place and was filed under nobody, with no mark.
Change(d) ==
    /\ session # "ended" \/ ChangesOnceEnded
    /\ left.changes > 0 /\ left' = [left EXCEPT !.changes = @ - 1]
    /\ LET shown == IF session = "ended" THEN {} ELSE Own.days
           base == IF Own.mark = "in step" THEN shown ELSE Own.heard
           isOn == d \notin shown
           now == IF isOn THEN shown \cup {d} ELSE shown \ {d}
           waits == IF Own.mark = "unread" THEN "unread"
                    ELSE IF session = "in group" \/ MarksWithNoGroup THEN "unsent" ELSE "in step"
       IN /\ list' = IF session = "ended" THEN [of |-> "nobody", days |-> now, heard |-> {}, mark |-> "in step"]
                     ELSE [of |-> who, days |-> now, mark |-> waits,
                           heard |-> IF waits = "in step" THEN {} ELSE IF isOn THEN base \ {d} ELSE base \cup {d}]
          /\ want' = [want EXCEPT ![d] = IF isOn THEN "on" ELSE "off"]
          /\ putOn' = IF isOn THEN [putOn EXCEPT ![who] = @ \cup {d}] ELSE putOn
          /\ tookOff' = IF isOn THEN tookOff ELSE [tookOff EXCEPT ![who] = @ \cup {d}]
    /\ made' = session /\ synced' = FALSE
    /\ UNCHANGED <<server, who, session, wire, late, foreign>>

Elsewhere(p, d) ==
    /\ left.elsewhere > 0 /\ left' = [left EXCEPT !.elsewhere = @ - 1]
    /\ server' = [server EXCEPT ![p] = IF d \in @ THEN @ \ {d} ELSE @ \cup {d}]
    /\ late' = IF p = wire.of /\ wire.is \in {"ask read", "put going"} THEN late \cup {d} ELSE late
    /\ UNCHANGED <<list, who, session, wire, want, made, putOn, tookOff, foreign, synced>>

\* The list of their groups is read and one opens, or they join one; the open one goes; or a relaunch or a new sign-in cannot read the list.
GroupMoves(to) ==
    /\ session # "ended" /\ left.groups > 0 /\ to # session /\ left' = [left EXCEPT !.groups = @ - 1]
    /\ session' = to
    /\ UNCHANGED <<server, list, who, wire, want, made, putOn, tookOff, late, foreign, synced>>

\* The server refuses a request of theirs: the list stays as it is, hidden. A request on its way can still arrive and be answered.
Ends ==
    /\ session # "ended" /\ left.ends > 0 /\ left' = [left EXCEPT !.ends = @ - 1]
    /\ session' = "ended" /\ made' = IF Own.mark = "unsent" /\ want # Nothing THEN "before an end" ELSE made
    /\ UNCHANGED <<server, list, who, wire, want, putOn, tookOff, late, foreign, synced>>

\* The same person signs in again, or somebody else, whose list this phone has not read. The kept list stays until theirs takes its place.
SignsIn(p) ==
    /\ session = "ended" /\ session' = "loading groups" /\ who' = p
    /\ IF p = who THEN UNCHANGED <<want, made, synced>> ELSE want' = Nothing /\ made' = "not yet" /\ synced' = FALSE
    /\ UNCHANGED <<server, list, wire, left, putOn, tookOff, late, foreign>>

\* A list that waits: the server's is asked for first.
Ask ==
    /\ session = "in group" /\ wire.is = "none" /\ Own.mark = "unsent"
    /\ wire' = [is |-> "ask going", of |-> who, days |-> {}] /\ late' = {}
    /\ UNCHANGED <<server, list, who, session, left, want, made, putOn, tookOff, foreign, synced>>

AskArrives ==
    /\ wire.is = "ask going" /\ wire' = [wire EXCEPT !.is = "ask read", !.days = server[wire.of]]
    /\ UNCHANGED <<server, list, who, session, left, want, made, putOn, tookOff, late, foreign, synced>>

\* The answer is for the person who asked, while they are signed in.
IsTheirs == wire.of = who /\ session # "ended"

Joined == (wire.days \ (Own.heard \ Own.days)) \cup (Own.days \ Own.heard)

\* The kept list once it is joined with the server's. The same list as the server's needs no sending.
JoinedList ==
    IF Joined = wire.days THEN [of |-> who, days |-> wire.days, heard |-> {}, mark |-> "in step"]
    ELSE [of |-> who, days |-> Joined, heard |-> wire.days, mark |-> "unsent"]

\* What they wanted and a list of the server's has.
Had(days) == [d \in Days |-> IF (want[d] = "on" /\ d \in days) \/ (want[d] = "off" /\ d \notin days) THEN "nothing" ELSE want[d]]

Join ==
    /\ wire.is = "ask read"
    /\ IF IsTheirs /\ Own.mark # "in step"
       THEN /\ list' = JoinedList /\ want' = Had(wire.days)
            /\ wire' = IF Joined = wire.days THEN Idle ELSE [wire EXCEPT !.is = "put going", !.days = Joined]
       ELSE wire' = Idle /\ UNCHANGED <<list, want>>
    /\ UNCHANGED <<server, who, session, left, made, putOn, tookOff, late, foreign, synced>>

PutArrives ==
    /\ wire.is = "put going" /\ wire' = [wire EXCEPT !.is = "put taken"]
    /\ server' = [server EXCEPT ![wire.of] = wire.days]
    /\ foreign' = (foreign \/ \E d \in Days \ late :
                      \/ d \in server[wire.of] \ wire.days /\ d \notin tookOff[wire.of]
                      \/ d \in wire.days \ server[wire.of] /\ d \notin putOn[wire.of])
    /\ want' = IF wire.of = who THEN Had(wire.days) ELSE want
    /\ UNCHANGED <<list, who, session, left, made, putOn, tookOff, late, synced>>

\* A change made while the list was on its way stays marked, and was made on that list.
PutAnswered ==
    /\ wire.is = "put taken" /\ wire' = Idle
    /\ list' = IF ~IsTheirs \/ Own.mark # "unsent" THEN list
               ELSE IF list.days = wire.days THEN [list EXCEPT !.heard = {}, !.mark = "in step"] ELSE [list EXCEPT !.heard = wire.days]
    \* A day taken off and marked again meanwhile is as the server took it.
    /\ want' = IF wire.of = who THEN Had(wire.days) ELSE want
    /\ UNCHANGED <<server, who, session, left, made, putOn, tookOff, late, foreign, synced>>

\* A round that could not send a marked list ends there, so the server's is asked for only with nothing marked.
Read ==
    /\ session = "in group" /\ wire.is = "none" /\ Own.mark # "unsent"
    /\ wire' = [is |-> "get going", of |-> who, days |-> {}]
    /\ UNCHANGED <<server, list, who, session, left, want, made, putOn, tookOff, late, foreign, synced>>

GetArrives ==
    /\ wire.is = "get going" /\ wire' = [wire EXCEPT !.is = "get read", !.days = server[wire.of]]
    /\ UNCHANGED <<server, list, who, session, left, want, made, putOn, tookOff, late, foreign, synced>>

\* The answer leaves a list that waits alone. Days marked before the first read join it.
GetAnswered ==
    /\ wire.is = "get read" /\ wire' = Idle
    /\ IF ~IsTheirs \/ Own.mark = "unsent" THEN UNCHANGED <<list, want, synced>>
       ELSE /\ list' = IF Own.mark = "unread" THEN JoinedList ELSE [of |-> who, days |-> wire.days, heard |-> {}, mark |-> "in step"]
            /\ want' = IF Own.mark = "unread" THEN Had(wire.days) ELSE want
            /\ synced' = (list'.mark = "in step")
    /\ UNCHANGED <<server, who, session, left, made, putOn, tookOff, late, foreign>>

\* "in group" is also a group the owner blocked, where a round sends and reads the list as in any other. In the app before issue #1691 it
\* ended there and did neither.
BlockedRound ==
    /\ ~SyncsWhileBlocked /\ session = "in group" /\ wire.is = "none" /\ synced' = TRUE
    /\ UNCHANGED <<server, list, who, session, wire, left, want, made, putOn, tookOff, late, foreign>>

Lose ==
    /\ wire.is # "none" /\ left.stops > 0
    /\ wire' = Idle /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, list, who, session, want, made, putOn, tookOff, late, foreign, synced>>

Next ==
    \/ Ask \/ AskArrives \/ Join \/ PutArrives \/ PutAnswered \/ Read \/ GetArrives \/ GetAnswered \/ BlockedRound \/ Lose \/ Ends
    \/ \E d \in Days : Change(d) \/ \E p \in People : Elsewhere(p, d)
    \/ \E p \in People : SignsIn(p)
    \/ \E to \in SignedIn : GroupMoves(to)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

Kept == session # "ended" => \A d \in Days : (want[d] = "on" => d \in Own.days) /\ (want[d] = "off" => d \notin Own.days)

Reaches == synced => want = Nothing

TheirOwn == ~foreign

\* The good outcome, written as what never happens, so the reach run must break it: a change made with no group open is on the server, and
\* the phone shows it after a full round.
NeverArrives == ~(synced /\ made \in {"loading groups", "no groups"} /\ putOn[who] # {} /\ server[who] = putOn[who] /\ list.days = putOn[who])

\* The same for a change that still waited as the server ended the sign-in.
NeverArrivesAfterAnEnd == ~(synced /\ made = "before an end" /\ putOn[who] # {} /\ server[who] = putOn[who] /\ list.days = putOn[who])

\* The same for a day the second person marks, beside days they had, on a phone that keeps a change of the first one.
NeverForTheNext ==
    ~(synced /\ who = "daniel" /\ putOn["anna"] # {} /\ putOn["daniel"] # {} /\ server["daniel"] \ putOn["daniel"] # {}
      /\ putOn["daniel"] \subseteq server["daniel"] /\ list.days = server["daniel"])
=============================================================================
