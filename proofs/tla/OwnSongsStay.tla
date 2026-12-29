---------------------------- MODULE OwnSongsStay ----------------------------
(***************************************************************************)
(* One person's phone, the groups they lead, and the songs they add while  *)
(* groups are joined and left.                                             *)
(*                                                                         *)
(* The rule, in plain words (docs/PRD.md, section 6.6, rule 24):           *)
(*                                                                         *)
(*   R30   Leaving a group keeps every song of your own.                   *)
(*                                                                         *)
(* A song of your own is one saved with Mine picked: the pick is made when *)
(* Add song opens, and the groups may change before Save.  A leader of one *)
(* group who is not asked has picked that group.                           *)
(*                                                                         *)
(* It covers Store.addPick, which holds the pick, and Store.add and        *)
(* newSongIsMine, which decide where a new song goes, one the share panel  *)
(* handed over (SharedSongs) included; AccountModel.leaveChurch,           *)
(* Store.removeGroup and reconcileGroups, which take a group's rows off the*)
(* phone; endSession and a new sign-in, which hide and bring back the      *)
(* groups; and the saved file read again after a relaunch.                 *)
(*                                                                         *)
(* Left out: groups the person does not lead (a new song is then always    *)
(* their own); edits of a song; a phone nobody has signed in on yet; Start *)
(* over and an erasing sign-out, which the person asks to take everything; *)
(* and the own songs the server keeps for a signed-in person.              *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Groups,
    Songs,
    MaxMoves,         \* how many times groups are left, joined or hidden
    SavesToThePick    \* TRUE: a song goes where the person picked; FALSE: with one group
                      \* left it goes to that group, whatever was picked

VARIABLES
    member,    \* the groups this person is in
    signedIn,  \* FALSE from the server ending the sign-in, which hides the groups, to signing in
    editor,    \* the pick the open song editor holds, or "closed"
    place,     \* per song, where the phone holds it: "mine", a group, or "nowhere"
    own,       \* the songs saved with Mine picked and not deleted by the person
    moves

vars == <<member, signedIn, editor, place, own, moves>>

Init ==
    /\ member = Groups
    /\ signedIn = TRUE
    /\ editor = "closed"
    /\ place = [s \in Songs |-> "nowhere"]
    /\ own = {}
    /\ moves = 0

Visible == IF signedIn THEN member ELSE {}

\* Add song opens, on the person's own songs or on a group.
Open(pick) ==
    /\ editor = "closed"
    /\ pick \in Visible \cup {"mine"}
    /\ editor' = pick
    /\ UNCHANGED <<member, signedIn, place, own, moves>>

\* A group that was picked and has been left cannot take the song, so the person keeps it.
Goes(pick) ==
    IF ~SavesToThePick /\ Cardinality(Visible) = 1 THEN CHOOSE g \in Visible : TRUE
    ELSE IF pick \in Visible THEN pick ELSE "mine"

Save(s) ==
    /\ editor # "closed"
    /\ s \notin own /\ place[s] = "nowhere"
    /\ place' = [place EXCEPT ![s] = Goes(editor)]
    /\ own' = IF editor = "mine" THEN own \cup {s} ELSE own
    /\ editor' = "closed"
    /\ UNCHANGED <<member, signedIn, moves>>

Delete(s) ==
    /\ place[s] # "nowhere"
    /\ place' = [place EXCEPT ![s] = "nowhere"]
    /\ own' = own \ {s}
    /\ UNCHANGED <<member, signedIn, editor, moves>>

\* The person leaves, or the server no longer lists the group: its rows leave the phone.
Leave(g) ==
    /\ g \in Visible /\ moves < MaxMoves
    /\ member' = member \ {g}
    /\ place' = [s \in Songs |-> IF place[s] = g THEN "nowhere" ELSE place[s]]
    /\ moves' = moves + 1
    /\ UNCHANGED <<signedIn, editor, own>>

Join(g) ==
    /\ signedIn /\ g \notin member /\ moves < MaxMoves
    /\ member' = member \cup {g}
    /\ moves' = moves + 1
    /\ UNCHANGED <<signedIn, editor, place, own>>

\* The server ends the sign-in, or the person signs in again.
Hide ==
    /\ moves < MaxMoves
    /\ signedIn' = ~signedIn
    /\ moves' = moves + 1
    /\ UNCHANGED <<member, editor, place, own>>

\* A relaunch reads the saved file; the editor and what was typed in it are gone.
Relaunch ==
    /\ editor # "closed"
    /\ editor' = "closed"
    /\ UNCHANGED <<member, signedIn, place, own, moves>>

Next ==
    \/ \E pick \in Groups \cup {"mine"} : Open(pick)
    \/ \E s \in Songs : Save(s) \/ Delete(s)
    \/ \E g \in Groups : Leave(g) \/ Join(g)
    \/ Hide \/ Relaunch

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

R30 == \A s \in own : place[s] # "nowhere"

\* The good outcome happens: every group is left and a song of the person's own is still there.
NeverKept == ~(member = {} /\ \E s \in own : place[s] = "mine")

=============================================================================
