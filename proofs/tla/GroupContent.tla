---------------------------- MODULE GroupContent ----------------------------
(***************************************************************************)
(* One person's phone, the groups they are in, and every place the phone   *)
(* shows a group's songs, dates and feed outside the app's own pages: the  *)
(* widget, the share panel's list, the song names a day-before reminder is *)
(* given, the calendar, the practice reminders the system holds, stage     *)
(* mode and its Lock Screen activity.                                      *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md, 6.6, rule 1):                   *)
(*                                                                         *)
(*   R16             A group's songs, dates and feed are shown to nobody   *)
(*                   outside the group. A person is outside a group for    *)
(*                   their phone once it heard so: its list of groups came *)
(*                   without the group, they left the group on it, or      *)
(*                   their sign-in ended. The rule is read when the app    *)
(*                   has caught up with what it heard: everything drawn    *)
(*                   again and no plan of reminders on its way.            *)
(*   CatchesUp       The app does catch up, whatever it was doing.         *)
(*                                                                         *)
(* It covers Store.reconcileGroups, removeGroup, dropGroups and endSession, *)
(* GroupScope, WidgetSnapshot, SharedSongsSnapshot, ReminderSongsFile,     *)
(* CalendarSync.refresh, PracticeReminder.replace, StageRun and            *)
(* StageActivity.                                                          *)
(*                                                                         *)
(* The app draws a place again when what it shows changes, in one step for *)
(* all of them (RootView's views). The four that are written at once are   *)
(* one value here, `files`. A plan of reminders is handed to the system    *)
(* one day at a time: the app asks what is planned, removes it, and adds   *)
(* each day, and each of the three waits for the system.                   *)
(*                                                                         *)
(* Left out: a calendar date that has passed, which stays as the person's  *)
(* own record; a notification already shown; a calendar or a shared folder *)
(* the app cannot write to; a blocked group; a second person on the phone  *)
(* (SessionGroups, R11); a song's saved versions after a sign-out          *)
(* (SessionGroups, R9); and what the server answers or pushes to a person  *)
(* outside a group, which is in its own repository.                        *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets, Sequences

CONSTANTS
    Groups,
    Days,             \* how many days of reminders one plan holds
    MaxLeaves, MaxRemovals, MaxJoins, MaxSignOuts, MaxStages, MaxRestarts, MaxSwitches,
    ChecksHeld,       \* TRUE: a read of a group is written only while the phone holds that group
    PlansInTurn,      \* TRUE: a plan of reminders starts once the one before it has ended
    LockFollowsSet    \* TRUE: the Lock Screen activity ends when the running set has no song left

None == "none"

VARIABLES
    members,   \* server: the groups the person is in
    signedIn,
    held,      \* the groups on the phone, with their rows
    outside,   \* the groups the phone heard the person is outside of
    list,      \* the ask for the list of groups: [is, groups, changes]
    pull,      \* the group whose changes are on their way, or None
    changes,   \* the joins and leaves on this phone, which make an older list worthless
    due,       \* something changed that the app has not drawn again
    files,     \* the groups the widget, share panel, reminder names and calendar show
    planned,   \* the reminders the system holds: day -> the group whose songs it names, or None
    plans,     \* the plans on their way, oldest first: [group, step, old, day]
    playing,   \* the group whose set stage mode plays, or None
    lock,      \* the group whose song the Lock Screen shows, or None
    remind,    \* the daily practice reminder is on
    left       \* what may still happen: each kind of event, counted down

vars == <<members, signedIn, held, outside, list, pull, changes, due, files, planned, plans, playing, lock, remind, left>>

Server == <<members>>
Asked == <<list, pull>>
Shown == <<files, planned, plans, lock>>

NoList == [is |-> "none", groups |-> {}, changes |-> 0]
DayOf == 1..Days

Init ==
    /\ members = Groups /\ signedIn = TRUE /\ held = Groups /\ outside = {}
    /\ list = NoList /\ pull = None /\ changes = 0
    /\ due = FALSE /\ files = Groups /\ planned = [d \in DayOf |-> None] /\ plans = <<>>
    /\ playing = None /\ lock = None /\ remind = FALSE
    /\ left = [leaves |-> MaxLeaves, removals |-> MaxRemovals, joins |-> MaxJoins, signOuts |-> MaxSignOuts, stages |-> MaxStages,
               restarts |-> MaxRestarts, switches |-> MaxSwitches]

Uses(event) == left[event] > 0 /\ left' = [left EXCEPT ![event] = @ - 1]

(***************************************************************************)
(* Who is in a group.                                                      *)
(***************************************************************************)

\* A leader takes the person out, on another phone, or the person leaves on another phone.
TakeOut(g) ==
    /\ g \in members /\ Uses("removals") /\ members' = members \ {g}
    /\ UNCHANGED <<signedIn, held, outside, changes, due, playing, remind>> /\ UNCHANGED Asked /\ UNCHANGED Shown

Leave(g) ==
    /\ signedIn /\ g \in held \cap members /\ Uses("leaves")
    /\ members' = members \ {g} /\ held' = held \ {g} /\ outside' = outside \cup {g}
    /\ changes' = changes + 1 /\ due' = TRUE
    /\ UNCHANGED <<signedIn, playing, remind>> /\ UNCHANGED Asked /\ UNCHANGED Shown

Join(g) ==
    /\ signedIn /\ g \notin members /\ Uses("joins")
    /\ members' = members \cup {g} /\ held' = held \cup {g} /\ outside' = outside \ {g}
    /\ changes' = changes + 1 /\ due' = TRUE
    /\ UNCHANGED <<signedIn, playing, remind>> /\ UNCHANGED Asked /\ UNCHANGED Shown

\* The person signs out, or the server refuses the phone's sign-in. An answer on its way is then nobody's.
SignOut ==
    /\ signedIn /\ Uses("signOuts")
    /\ signedIn' = FALSE /\ held' = {} /\ outside' = Groups /\ list' = NoList /\ due' = TRUE
    /\ UNCHANGED <<pull, changes, playing, remind>> /\ UNCHANGED Server /\ UNCHANGED Shown

(***************************************************************************)
(* A round of sync.                                                        *)
(***************************************************************************)
AskList ==
    /\ signedIn /\ list.is = "none"
    /\ list' = [is |-> "asked", groups |-> {}, changes |-> changes]
    /\ UNCHANGED <<members, signedIn, held, outside, pull, changes, due, playing, remind, left>> /\ UNCHANGED Shown

ServerList ==
    /\ list.is = "asked" /\ list' = [list EXCEPT !.is = "answered", !.groups = members]
    /\ UNCHANGED <<members, signedIn, held, outside, pull, changes, due, playing, remind, left>> /\ UNCHANGED Shown

HearList ==
    /\ list.is = "answered" /\ list' = NoList
    /\ IF list.changes # changes THEN UNCHANGED <<held, outside, due>>
       ELSE held' = list.groups /\ outside' = Groups \ list.groups /\ due' = (due \/ held # list.groups)
    /\ UNCHANGED <<members, signedIn, pull, changes, playing, remind, left>> /\ UNCHANGED Shown

\* The server answers a member only; the answer may reach the phone long after. The rows are not told apart, so a read of a group the phone
\* holds changes nothing here.
AskPull(g) ==
    /\ signedIn /\ pull = None /\ g \in held \cap members /\ pull' = g
    /\ UNCHANGED <<members, signedIn, held, outside, list, changes, due, playing, remind, left>> /\ UNCHANGED Shown

HearPull ==
    /\ pull # None /\ pull' = None
    /\ IF ChecksHeld \/ pull \in held THEN UNCHANGED <<held, due>> ELSE held' = held \cup {pull} /\ due' = TRUE
    /\ UNCHANGED <<members, signedIn, outside, list, changes, playing, remind, left>> /\ UNCHANGED Shown

(***************************************************************************)
(* What the phone shows.                                                   *)
(***************************************************************************)
Switch ==
    /\ Uses("switches") /\ remind' = ~remind /\ due' = TRUE
    /\ UNCHANGED <<signedIn, held, outside, changes, playing>> /\ UNCHANGED Server /\ UNCHANGED Asked /\ UNCHANGED Shown

StartStage(g) ==
    /\ playing = None /\ g \in held /\ Uses("stages")
    /\ playing' = g /\ lock' = g /\ due' = TRUE
    /\ UNCHANGED <<signedIn, held, outside, changes, remind, files, planned, plans>> /\ UNCHANGED Server /\ UNCHANGED Asked

ExitStage ==
    /\ playing # None /\ playing' = None /\ lock' = None /\ due' = TRUE
    /\ UNCHANGED <<signedIn, held, outside, changes, remind, files, planned, plans, left>> /\ UNCHANGED Server /\ UNCHANGED Asked

\* The songs come from one group the phone holds: the one with the next date. With none left, the plan is empty.
Plan(g) == [group |-> g, step |-> "asks", old |-> {}, day |-> 1]
Draw ==
    /\ due /\ due' = FALSE /\ files' = held
    /\ \E g \in (IF remind /\ held # {} THEN held ELSE {None}) : plans' = Append(plans, Plan(g))
    /\ lock' = IF playing \in held \/ (playing # None /\ ~LockFollowsSet) THEN lock ELSE None
    /\ UNCHANGED <<signedIn, held, outside, changes, playing, remind, planned, left>> /\ UNCHANGED Server /\ UNCHANGED Asked

Drop(i) == [k \in 1..(Len(plans) - 1) |-> IF k < i THEN plans[k] ELSE plans[k + 1]]

\* One call of one plan to the system.
PlanStep(i) ==
    /\ i \in 1..Len(plans) /\ (PlansInTurn => i = 1)
    /\ LET p == plans[i] IN
       CASE p.step = "asks" ->
              /\ plans' = [plans EXCEPT ![i].step = "removes", ![i].old = {d \in DayOf : planned[d] # None}]
              /\ UNCHANGED planned
         [] p.step = "removes" ->
              /\ planned' = [d \in DayOf |-> IF d \in p.old THEN None ELSE planned[d]]
              /\ plans' = IF p.group = None THEN Drop(i) ELSE [plans EXCEPT ![i].step = "adds", ![i].old = {}]
         [] p.step = "adds" ->
              /\ planned' = [planned EXCEPT ![p.day] = p.group]
              /\ plans' = IF p.day = Days THEN Drop(i) ELSE [plans EXCEPT ![i].day = @ + 1]
    /\ UNCHANGED <<signedIn, held, outside, changes, due, playing, remind, files, lock, left>> /\ UNCHANGED Server /\ UNCHANGED Asked

\* The app is closed at any moment and opened again. The system keeps the reminders it has; a launch ends a Lock Screen activity left behind.
Restart ==
    /\ Uses("restarts")
    /\ plans' = <<>> /\ playing' = None /\ lock' = None /\ due' = TRUE /\ list' = NoList /\ pull' = None
    /\ UNCHANGED <<signedIn, held, outside, changes, remind, files, planned>> /\ UNCHANGED Server

Next ==
    \/ \E g \in Groups : TakeOut(g) \/ Leave(g) \/ Join(g) \/ AskPull(g) \/ StartStage(g)
    \/ SignOut \/ AskList \/ ServerList \/ HearList \/ HearPull
    \/ Switch \/ ExitStage \/ Draw \/ Restart
    \/ \E i \in 1..Len(plans) : PlanStep(i)

Spec == Init /\ [][Next]_vars /\ WF_vars(Draw) /\ WF_vars(PlanStep(1))

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ members \subseteq Groups /\ held \subseteq Groups /\ outside \subseteq Groups /\ files \subseteq Groups
    /\ playing \in Groups \cup {None} /\ lock \in Groups \cup {None} /\ \A d \in DayOf : planned[d] \in Groups \cup {None}
    /\ (~signedIn => outside = Groups)

CaughtUp == ~due /\ plans = <<>>

\* Stage mode draws a song only while the phone holds its group (StageRun.songs).
OnStage == {playing} \cap held

R16 == CaughtUp =>
    outside \cap (held \cup files \cup {planned[d] : d \in DayOf} \cup OnStage \cup {lock}) = {}

CatchesUp == []<>CaughtUp

(***************************************************************************)
(* The good outcome can happen: the phone heard of a removal while a set   *)
(* of another group plays, and its reminders and Lock Screen show that     *)
(* other group.                                                            *)
(***************************************************************************)
NotCaughtUpAfterRemoval ==
    ~(CaughtUp /\ signedIn /\ outside # {} /\ left.removals < MaxRemovals /\ held # {} /\ lock \in held /\ remind /\ \A d \in DayOf : planned[d] \in held)
=============================================================================
