---------------------------- MODULE StageOffline ----------------------------
(***************************************************************************)
(* One person's phone, its connection and the dates of their groups: what  *)
(* Home lists, whose setlists the phone holds, and what a tap on Start     *)
(* stage mode answers.                                                     *)
(*                                                                         *)
(* The rules, in plain words (docs/ARCHITECTURE.md, "Rules to prove", and  *)
(* docs/PRD.md 6.6, rule 14):                                              *)
(*                                                                         *)
(*   R25                  Stage mode works without a connection, and a     *)
(*                        missing connection never blocks it.  So, with no *)
(*                        connection, stage mode opens for every date with *)
(*                        songs the app offers it for, with the songs the  *)
(*                        phone last read, and a set that plays goes on.   *)
(*   ListsComeIn          With a connection and the app in use, Home does  *)
(*                        list a group's new date in the end: R25 is not   *)
(*                        kept by offering less.                           *)
(*                                                                         *)
(* It covers Store.open(group:), Store.builtLineupDates,                   *)
(* Store.stageSongs and Store.applyDates (ios/PraiseLineup/Store),         *)
(* SyncEngine's round (ios/PraiseLineup/Sync), StageRun                    *)
(* (ios/PraiseLineup/Screens/Stage), AccountModel.refreshGroups and        *)
(* .restore (ios/PraiseLineup/Account) and RootView.startStage             *)
(* (ios/PraiseLineup/App).                                                 *)
(*                                                                         *)
(* Every date here has songs: a date without any has nothing to play.      *)
(*                                                                         *)
(* Left out: which songs a date holds and a change to them (R5 and R6); a  *)
(* new time for a date (R28); being removed from a group while a set of it *)
(* plays, which needs a connection; the leader's place (R7 and R8); and    *)
(* recordings, which play through another app.                             *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Groups,
    MaxDates,         \* how many dates a group plans
    MaxDrops,         \* how many times the connection goes
    MaxReopens,       \* how many times the app is closed and opened again
    KeepsSetlists,    \* TRUE: a round keeps the setlist of every date it lists (as built); FALSE: of the open group's dates only (#1542)
    ListsWhatItHolds, \* TRUE: a date is listed once its setlist is on the phone (as built); FALSE: as soon as it is read
    AsksFirst,        \* TRUE: stage mode asks the server before it opens; FALSE: as built
    KeepsOffline,     \* TRUE: a launch the server does not answer keeps the groups (as built)
    StopsOffline      \* TRUE: a set ends when the connection goes; FALSE: as built

NoDate == <<"none", 0>>

VARIABLES
    net,       \* the phone has a connection
    planned,   \* per group, how many dates the server holds
    listed,    \* per group, the dates Home lists
    held,      \* per group, the dates whose setlist the phone holds
    open,      \* the group open on the phone
    reading,   \* the group whose setlists the round reads next, or "none"
    toRead,    \* the groups the round has not read yet
    stage,     \* "closed" or "playing"
    set,       \* the date that plays
    ended,     \* who ended the last set: "none", "person" or "app"
    blocked,   \* a start was turned down with no connection
    drops, reopens

vars == <<net, planned, listed, held, open, reading, toRead, stage, set, ended, blocked, drops, reopens>>

Dates(g) == 1..planned[g]

Init ==
    /\ net = TRUE
    /\ planned = [g \in Groups |-> 1]
    /\ listed = [g \in Groups |-> {}] /\ held = [g \in Groups |-> {}]
    /\ open \in Groups
    /\ reading = "none" /\ toRead = {}
    /\ stage = "closed" /\ set = NoDate /\ ended = "none" /\ blocked = FALSE
    /\ drops = 0 /\ reopens = 0

\* Another leader publishes a date with songs.
Plan(g) ==
    /\ planned[g] < MaxDates
    /\ planned' = [planned EXCEPT ![g] = @ + 1]
    /\ UNCHANGED <<net, listed, held, open, reading, toRead, stage, set, ended, blocked, drops, reopens>>

Offline ==
    /\ net /\ drops < MaxDrops
    /\ net' = FALSE /\ drops' = drops + 1
    \* The round on its way ends there, with what it has read.
    /\ reading' = "none" /\ toRead' = {}
    /\ IF StopsOffline /\ stage = "playing"
       THEN stage' = "closed" /\ set' = NoDate /\ ended' = "app"
       ELSE UNCHANGED <<stage, set, ended>>
    /\ UNCHANGED <<planned, listed, held, open, blocked, reopens>>

Online ==
    /\ ~net /\ net' = TRUE
    /\ UNCHANGED <<planned, listed, held, open, reading, toRead, stage, set, ended, blocked, drops, reopens>>

(***************************************************************************)
(* A sync round: group by group, the dates, then their setlists.  The      *)
(* open group's /changes answers both at once.                             *)
(***************************************************************************)
RoundStarts ==
    /\ net /\ reading = "none" /\ toRead = {}
    /\ toRead' = Groups
    /\ UNCHANGED <<net, planned, listed, held, open, reading, stage, set, ended, blocked, drops, reopens>>

ReadGroup(g) ==
    /\ net /\ reading = "none" /\ g \in toRead
    /\ toRead' = toRead \ {g}
    /\ IF g = open
       THEN /\ listed' = [listed EXCEPT ![g] = Dates(g)] /\ held' = [held EXCEPT ![g] = Dates(g)]
            /\ reading' = reading
       ELSE /\ listed' = [listed EXCEPT ![g] = IF ListsWhatItHolds THEN @ ELSE Dates(g)]
            /\ held' = held
            /\ reading' = IF KeepsSetlists THEN g ELSE "none"
    /\ UNCHANGED <<net, planned, open, stage, set, ended, blocked, drops, reopens>>

ReadSetlists ==
    /\ net /\ reading # "none"
    /\ listed' = [listed EXCEPT ![reading] = Dates(reading)]
    /\ held' = [held EXCEPT ![reading] = Dates(reading)]
    /\ reading' = "none"
    /\ UNCHANGED <<net, planned, open, toRead, stage, set, ended, blocked, drops, reopens>>

\* Groups, then another group: the phone needs no connection for it.
Open(g) ==
    /\ stage = "closed" /\ g # open /\ open' = g
    /\ UNCHANGED <<net, planned, listed, held, reading, toRead, stage, set, ended, blocked, drops, reopens>>

(***************************************************************************)
(* Start stage mode on a date Home, the schedule or the date's page lists. *)
(* Its group opens with the tap.                                           *)
(***************************************************************************)
Start(g, d) ==
    /\ stage = "closed" /\ d \in listed[g]
    /\ open' = g
    /\ IF d \in held[g] /\ (net \/ ~AsksFirst)
       THEN stage' = "playing" /\ set' = <<g, d>> /\ ended' = "none" /\ blocked' = blocked
       ELSE stage' = stage /\ set' = set /\ ended' = ended /\ blocked' = (blocked \/ ~net)
    /\ UNCHANGED <<net, planned, listed, held, reading, toRead, drops, reopens>>

\* The person holds "Hold to exit".
Exit ==
    /\ stage = "playing"
    /\ stage' = "closed" /\ set' = NoDate /\ ended' = "person"
    /\ UNCHANGED <<net, planned, listed, held, open, reading, toRead, blocked, drops, reopens>>

\* The app is closed and opened again, on what it saved.
Reopen ==
    /\ reopens < MaxReopens /\ reopens' = reopens + 1
    /\ stage' = "closed" /\ set' = NoDate /\ ended' = "none"
    /\ reading' = "none" /\ toRead' = {}
    /\ IF net \/ KeepsOffline THEN UNCHANGED <<listed, held>>
       ELSE held' = [g \in Groups |-> {}] /\ listed' = listed
    /\ UNCHANGED <<net, planned, open, blocked, drops>>

Next ==
    \/ \E g \in Groups : Plan(g) \/ ReadGroup(g) \/ Open(g) \/ \E d \in 1..MaxDates : Start(g, d)
    \/ Offline \/ Online \/ RoundStarts \/ ReadSetlists \/ Exit \/ Reopen

Spec ==
    /\ Init /\ [][Next]_vars
    /\ WF_vars(Online) /\ WF_vars(RoundStarts) /\ WF_vars(ReadSetlists)
    /\ \A g \in Groups : WF_vars(ReadGroup(g))

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
R25 ==
    /\ ~blocked
    /\ ended # "app"
    /\ stage = "playing" => set[2] \in held[set[1]]

ListsComeIn == \A g \in Groups : \A d \in 1..MaxDates : (planned[g] >= d) ~> (d \in listed[g])

\* Not rules: a set does start with no connection, in a group that was not open before.
NotOnStageOffline == ~(~net /\ stage = "playing" /\ planned[set[1]] = MaxDates /\ set[2] = MaxDates)
=============================================================================
