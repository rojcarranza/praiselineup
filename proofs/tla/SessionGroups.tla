--------------------------- MODULE SessionGroups ---------------------------
(***************************************************************************)
(* One phone, the people who sign in on it one after the other, and the    *)
(* answers of a background sync that are still on their way when a person  *)
(* signs out, signs in, joins a group or leaves one.                       *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, Accounts and Groups:      *)
(* signing out takes every group's songs, dates and feed off the phone;    *)
(* and the comments on Store.startSession and AccountModel.restore):       *)
(*                                                                         *)
(*   OnlyTheirOwn    The phone shows a person only the groups and rows     *)
(*                   that were read with that person's own sign-in.        *)
(*   R9              Signing out takes every group's songs, dates and feed *)
(*                   off the phone (docs/PRD.md, 6.6, rule 10), and every  *)
(*                   copy the phone made of them.                          *)
(*   R11             A phone shows a person only the groups and data read  *)
(*                   with their own sign-in (docs/PRD.md, 6.6, rule 11):   *)
(*                   OnlyTheirOwn, and the same for the copies.            *)
(*   OwnStays        A person's settings for the starter songs stay when   *)
(*                   they sign out, and their copies of a group's songs    *)
(*                   stay when the server ends the sign-in: until somebody *)
(*                   else signs in, or for the copies until they sign out. *)
(*   SignInStays     A sign-in ends only when that person signs out or the *)
(*                   server refuses a sign-in of theirs, never because of  *)
(*                   somebody else's.                                      *)
(*   JoinedStays     A group a person joined stays on the phone for as     *)
(*                   long as the server has them in it.                    *)
(*   LeftStaysAway   A group a person left on this phone stays off it      *)
(*                   until they are in it again.                           *)
(*   NewerListStays  When two reads of the list of groups are on their way *)
(*                   at once, the phone keeps what the one that left later *)
(*                   says, whichever answer comes last.                    *)
(*   GroupsSettle    With the network there, the phone's groups become the *)
(*                   server's groups for that person.                      *)
(*                                                                         *)
(* It covers AccountModel.refreshGroups, refreshGroupList, listGroups and  *)
(* signOut, ReadOrder, Store.reconcileGroups, SyncEngine.round and pull,   *)
(* GroupScope, and the sign-in check in APIClient.                         *)
(*                                                                         *)
(* A copy is what the phone keeps of a group's songs beside the rows: the  *)
(* saved versions of a song and the person's own settings, drawings and    *)
(* notes for it. When the server ends a sign-in the phone hides that       *)
(* person's data for their return, so R9 speaks only of a person who       *)
(* signed out. The settings for the starter songs, which the app carries   *)
(* itself, are the person's own and no group's, so they are a copy of      *)
(* Starters: R9 says nothing of them, and R11 does.                        *)
(*                                                                         *)
(* A join is one step here, and so is a leave. On the phone each counts as *)
(* the server's answer comes, never as the request leaves: a list asked    *)
(* for in between can still be from before it (JoinDuringSyncTests plays   *)
(* that order for both). An answer to a leave that comes after the person  *)
(* was taken out and is in the group again is played there too, and in     *)
(* every order of moves by LateAnswerGroupTests.                           *)
(*                                                                         *)
(* A round of sync, a launch or a return to the app, and a sign-in each    *)
(* read the list, so two of those reads can be on their way at once        *)
(* (Lists; OverlappingReadsTests plays them, and the reads of one group's  *)
(* rows, which this spec has one of at a time). The app gives each read a  *)
(* number as it leaves; here a list knows which others left after it.      *)
(*                                                                         *)
(* Left out: AccountModel.refresh, read and the rest of restore, which     *)
(* already drop an answer asked with another sign-in; which group is open; *)
(* a blocked group; an account deleted on another phone.                   *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    People, Groups,
    First,            \* the groups each person is in at the start
    MaxSignIns, MaxJoins, MaxLeaves, MaxRemovals,
    MaxLists,         \* how many reads of the list can be on their way at once
    ChecksSignIn,     \* TRUE: an answer is used only while the sign-in it was asked with is still the phone's
    ChecksJoins,      \* TRUE: a list asked for before a join is dropped, and the next round asks again
    ChecksLeaves,     \* TRUE: the same for a list asked for before a leave
    ChecksOrder,      \* TRUE: a list is dropped when one that left later was already kept
    DropsCopies       \* TRUE: the copies leave as their person signs out, or as somebody else signs in

Nobody == "nobody"
Starters == "starter songs"

\* Two people of one church; Ben is in a second group too.
FirstGroups == [p \in People |-> IF p = "anna" THEN {"grace"} ELSE {"grace", "hope"}]

VARIABLES
    members,   \* server: the groups each person is in
    alive,     \* server: the sign-ins it still accepts
    owner,     \* server: whose each sign-in is
    who,       \* the person signed in on the phone, or Nobody
    token,     \* the phone's sign-in, 0 for none
    ending,    \* sign-ins the phone is telling the server to end
    held,      \* the groups on the phone: [group, by], by the sign-in that brought it
    rows,      \* per group on the phone: the sign-in its songs and dates were read with, 0 for not read
    lists,     \* the asks for the list of groups: [is, by, groups, joins, leaves, later, overtaken, gone]
    pull,      \* the ask for one group's changes: [is, by, group]
    joins, leaves, removals, signIns,
    copies,    \* what the phone keeps of songs beside the rows: [group, by], by the sign-in it was read with; Starters is no group
    \* What only the rules read:
    left,      \* the groups each person left on the phone and has not joined again
    endedOther, lostJoined, leftCameBack, goneCameBack,
    signedOut  \* the last sign-in ended because the person signed out

vars == <<members, alive, owner, who, token, ending, held, rows, lists, pull, joins, leaves, removals, signIns,
          endedOther, left, lostJoined, leftCameBack, goneCameBack, copies, signedOut>>

Beside == <<copies, signedOut>>

Lists == 1..MaxLists

\* later: the lists on their way that left after this one; overtaken: one of those was kept; gone: the groups it took off the phone.
NoList == [is |-> "none", by |-> 0, groups |-> {}, joins |-> 0, leaves |-> 0, later |-> {}, overtaken |-> FALSE, gone |-> {}]
NoPull == [is |-> "none", by |-> 0, group |-> "none"]
SignIns == 1..MaxSignIns
OnPhone == {h.group : h \in held}

Init ==
    /\ members = First /\ alive = {} /\ owner = [t \in SignIns |-> Nobody]
    /\ who = Nobody /\ token = 0 /\ ending = {}
    /\ held = {} /\ rows = [g \in Groups |-> 0]
    /\ lists = [l \in Lists |-> NoList] /\ pull = NoPull
    /\ joins = 0 /\ leaves = 0 /\ removals = 0 /\ signIns = 0
    /\ left = [p \in People |-> {}]
    /\ endedOther = FALSE /\ lostJoined = FALSE /\ leftCameBack = FALSE /\ goneCameBack = FALSE
    /\ copies = {} /\ signedOut = FALSE

\* Signing in reads the person's groups before anything else shows, in one guarded read.
SignIn(p) ==
    /\ who = Nobody /\ signIns < MaxSignIns
    /\ signIns' = signIns + 1 /\ token' = signIns + 1 /\ who' = p
    /\ alive' = alive \cup {signIns + 1} /\ owner' = [owner EXCEPT ![signIns + 1] = p]
    /\ held' = {[group |-> g, by |-> signIns + 1] : g \in members[p]}
    /\ rows' = [g \in Groups |-> 0]
    /\ copies' = IF DropsCopies THEN {c \in copies : owner[c.by] = p} ELSE copies
    /\ signedOut' = FALSE
    /\ UNCHANGED <<members, ending, lists, pull, joins, leaves, removals, endedOther, left, lostJoined, leftCameBack, goneCameBack>>

Gone ==
    /\ who' = Nobody /\ token' = 0 /\ held' = {} /\ rows' = [g \in Groups |-> 0]

\* The phone forgets the sign-in at once and tells the server after that.
SignOut ==
    /\ who # Nobody /\ Gone /\ ending' = ending \cup {token}
    /\ copies' = (IF DropsCopies THEN {c \in copies : c.group = Starters} ELSE copies) /\ signedOut' = TRUE
    /\ UNCHANGED <<members, alive, owner, lists, pull, joins, leaves, removals, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack>>

ServerEndsSignIn(t) ==
    /\ t \in ending
    /\ ending' = ending \ {t} /\ alive' = alive \ {t}
    /\ UNCHANGED Beside
    /\ UNCHANGED <<members, owner, who, token, held, rows, lists, pull, joins, leaves, removals, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack>>

Join(g) ==
    /\ who # Nobody /\ token \in alive /\ g \notin members[who] /\ joins < MaxJoins
    /\ joins' = joins + 1 /\ left' = [left EXCEPT ![who] = @ \ {g}]
    /\ members' = [members EXCEPT ![who] = @ \cup {g}]
    /\ held' = {h \in held : h.group # g} \cup {[group |-> g, by |-> token]}
    /\ rows' = [rows EXCEPT ![g] = 0]
    /\ UNCHANGED Beside
    /\ UNCHANGED <<alive, owner, who, token, ending, lists, pull, leaves, removals, signIns,
                   endedOther, lostJoined, leftCameBack, goneCameBack>>

Leave(g) ==
    /\ who # Nobody /\ token \in alive /\ g \in OnPhone \cap members[who] /\ leaves < MaxLeaves
    /\ leaves' = leaves + 1 /\ left' = [left EXCEPT ![who] = @ \cup {g}]
    /\ members' = [members EXCEPT ![who] = @ \ {g}]
    /\ held' = {h \in held : h.group # g}
    /\ rows' = [rows EXCEPT ![g] = 0]
    /\ UNCHANGED Beside
    /\ UNCHANGED <<alive, owner, who, token, ending, lists, pull, joins, removals, signIns,
                   endedOther, lostJoined, leftCameBack, goneCameBack>>

\* A leader takes a person out of a group, on another phone.
TakeOut(p, g) ==
    /\ g \in members[p] /\ removals < MaxRemovals
    /\ removals' = removals + 1
    /\ members' = [members EXCEPT ![p] = @ \ {g}]
    /\ UNCHANGED Beside
    /\ UNCHANGED <<alive, owner, who, token, ending, held, rows, lists, pull, joins, leaves, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack>>

(***************************************************************************)
(* A round of sync: the list of groups, and one group's changes.           *)
(***************************************************************************)
AskList(l) ==
    /\ who # Nobody /\ lists[l].is = "none"
    /\ lists' = [m \in Lists |->
                   IF m = l THEN [NoList EXCEPT !.is = "asked", !.by = token, !.joins = joins, !.leaves = leaves]
                   ELSE IF lists[m].is = "none" THEN NoList ELSE [lists[m] EXCEPT !.later = @ \cup {l}]]
    /\ UNCHANGED Beside
    /\ UNCHANGED <<members, alive, owner, who, token, ending, held, rows, pull, joins, leaves, removals, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack>>

ServerList(l) ==
    /\ lists[l].is = "asked"
    /\ lists' = IF lists[l].by \in alive
                THEN [lists EXCEPT ![l].is = "answered", ![l].groups = members[owner[lists[l].by]]]
                ELSE [lists EXCEPT ![l].is = "refused"]
    /\ UNCHANGED Beside
    /\ UNCHANGED <<members, alive, owner, who, token, ending, held, rows, pull, joins, leaves, removals, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack>>

AskPull(g) ==
    /\ who # Nobody /\ pull.is = "none" /\ g \in OnPhone
    /\ pull' = [is |-> "asked", by |-> token, group |-> g]
    /\ UNCHANGED Beside
    /\ UNCHANGED <<members, alive, owner, who, token, ending, held, rows, lists, joins, leaves, removals, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack>>

\* A person who is no longer in the group gets a 403 and nothing is written.
ServerPull ==
    /\ pull.is = "asked"
    /\ pull' = IF pull.by \notin alive THEN [pull EXCEPT !.is = "refused"]
               ELSE IF pull.group \in members[owner[pull.by]] THEN [pull EXCEPT !.is = "answered"] ELSE NoPull
    /\ UNCHANGED Beside
    /\ UNCHANGED <<members, alive, owner, who, token, ending, held, rows, lists, joins, leaves, removals, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack>>

\* A 401 ends the sign-in on the phone.
Refuse(by) ==
    IF token = 0 \/ (ChecksSignIn /\ by # token) THEN UNCHANGED <<who, token, held, rows, endedOther>>
    ELSE Gone /\ endedOther' = (endedOther \/ owner[by] # who)

\* A list is off its way: the ones it overtook know it when it was kept.
Heard(l, kept) ==
    lists' = [m \in Lists |->
                IF m = l THEN NoList
                ELSE IF l \notin lists[m].later THEN lists[m]
                ELSE [lists[m] EXCEPT !.later = @ \ {l}, !.overtaken = @ \/ kept,
                                      !.gone = IF kept THEN @ \cup (OnPhone \ lists[l].groups) ELSE @]]

HearList(l) ==
    LET list == lists[l]
        kept == /\ list.is = "answered" /\ who # Nobody
                /\ ChecksSignIn => list.by = token
                /\ ChecksJoins => list.joins = joins
                /\ ChecksLeaves => list.leaves = leaves
                /\ ChecksOrder => ~list.overtaken
    IN
    /\ list.is \in {"answered", "refused"}
    /\ Heard(l, kept)
    /\ IF list.is = "refused" THEN Refuse(list.by) /\ UNCHANGED <<lostJoined, leftCameBack, goneCameBack>>
       ELSE IF ~kept THEN UNCHANGED <<who, token, held, rows, endedOther, lostJoined, leftCameBack, goneCameBack>>
       ELSE /\ held' = {h \in held : h.group \in list.groups}
                       \cup {[group |-> g, by |-> list.by] : g \in list.groups \ OnPhone}
            /\ rows' = [g \in Groups |-> IF g \in OnPhone \cap list.groups THEN rows[g] ELSE 0]
            /\ lostJoined' = (lostJoined \/ (list.by = token /\ \E g \in OnPhone \ list.groups : g \in members[who]))
            /\ leftCameBack' = (leftCameBack \/ (list.groups \ OnPhone) \cap left[who] # {})
            /\ goneCameBack' = (goneCameBack \/ (list.groups \ OnPhone) \cap list.gone # {})
            /\ UNCHANGED <<who, token, endedOther>>
    /\ UNCHANGED Beside
    /\ UNCHANGED <<members, alive, owner, ending, pull, joins, leaves, removals, signIns, left>>

HearPull ==
    /\ pull.is \in {"answered", "refused"}
    /\ pull' = NoPull
    /\ IF pull.is = "refused" THEN Refuse(pull.by)
       ELSE /\ rows' = IF pull.group \in OnPhone /\ (~ChecksSignIn \/ pull.by = token)
                       THEN [rows EXCEPT ![pull.group] = pull.by] ELSE rows
            /\ UNCHANGED <<who, token, held, endedOther>>
    /\ UNCHANGED Beside
    /\ UNCHANGED <<members, alive, owner, ending, lists, joins, leaves, removals, signIns, left, lostJoined, leftCameBack, goneCameBack>>

\* The person saves a song of a group they read, or the read brings their settings for it.
Copy(g) ==
    /\ who # Nobody /\ rows[g] # 0 /\ [group |-> g, by |-> rows[g]] \notin copies
    /\ copies' = copies \cup {[group |-> g, by |-> rows[g]]}
    /\ UNCHANGED <<members, alive, owner, who, token, ending, held, rows, lists, pull, joins, leaves, removals, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack, signedOut>>

\* The person sets a key or a capo on a starter song, or a read brings what they set on another device.
SetStarter ==
    /\ who # Nobody /\ [group |-> Starters, by |-> token] \notin copies
    /\ copies' = copies \cup {[group |-> Starters, by |-> token]}
    /\ UNCHANGED <<members, alive, owner, who, token, ending, held, rows, lists, pull, joins, leaves, removals, signIns,
                   endedOther, left, lostJoined, leftCameBack, goneCameBack, signedOut>>

Next ==
    \/ \E p \in People : SignIn(p) \/ \E g \in Groups : TakeOut(p, g)
    \/ SignOut \/ \E t \in SignIns : ServerEndsSignIn(t)
    \/ \E g \in Groups : Join(g) \/ Leave(g) \/ AskPull(g) \/ Copy(g)
    \/ \E l \in Lists : AskList(l) \/ ServerList(l) \/ HearList(l)
    \/ ServerPull \/ HearPull \/ SetStarter

Fair == \A l \in Lists : WF_vars(AskList(l)) /\ WF_vars(ServerList(l)) /\ WF_vars(HearList(l))

Spec == Init /\ [][Next]_vars /\ Fair

SpecNoNetwork == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ who \in People \cup {Nobody} /\ token \in 0..MaxSignIns /\ (who = Nobody <=> token = 0)
    /\ Cardinality(held) = Cardinality(OnPhone)

By(t) == t # 0 /\ owner[t] = who

OnlyTheirOwn == (\A h \in held : By(h.by)) /\ (\A g \in Groups : rows[g] = 0 \/ By(rows[g]))

R9 == signedOut => held = {} /\ (\A g \in Groups : rows[g] = 0) /\ (\A c \in copies : c.group = Starters)

R11 == OnlyTheirOwn /\ (who # Nobody => \A c \in copies : By(c.by))

OwnStays ==
    [][\A c \in copies \ copies' : who' \notin {Nobody, owner[c.by]} \/ (signedOut' /\ c.group # Starters)]_vars

SignInStays == ~endedOther

JoinedStays == ~lostJoined

LeftStaysAway == ~leftCameBack

NewerListStays == ~goneCameBack

GroupsSettle == <>[](who # Nobody => OnPhone = members[who])

(***************************************************************************)
(* The good outcome can happen: the second person signed in, joined a      *)
(* group while an answer was on its way, and the phone holds their groups. *)
(***************************************************************************)
NotSettledForSecond ==
    ~(token = 2 /\ joins = 1 /\ (\A l \in Lists : lists[l].is = "none") /\ pull.is = "none" /\ ending = {}
      /\ OnPhone = members[who] /\ \A g \in OnPhone : rows[g] = token)

\* The order the check is for happens: an older list is answered after a newer one took a group off the phone.
NeverOvertaken == ~\E l \in Lists : lists[l].is = "answered" /\ lists[l].gone # {} /\ lists[l].groups # OnPhone
=============================================================================
