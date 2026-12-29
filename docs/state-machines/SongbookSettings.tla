------------------------- MODULE SongbookSettings -------------------------
(***************************************************************************)
(* One Songbook song's settings (key, capo, text size and the rest) on one *)
(* phone and on the server, while the people who use the phone sign in,    *)
(* open a group, leave their last one, sign out or have their sign-in      *)
(* ended by the server.                                                    *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md section 6, and issue       *)
(* #1554):                                                                 *)
(*                                                                         *)
(*   Kept       What a person sets stays on the phone until the server has *)
(*              it, they set it again, or somebody else signs in there.    *)
(*              It does not matter whether a group of theirs was open.     *)
(*   Reaches    Once a sync ends with nothing set since, the server has    *)
(*              what they set.                                             *)
(*   OnlyOwn    The server never holds for a person what somebody else     *)
(*              set, and never takes settings nobody set.                  *)
(*                                                                         *)
(* It covers Store.update, startSession, endSession and dropGroups,        *)
(* SavedState.markStarterPrefsUnsent, starterPrefsToSend,                  *)
(* starterPrefSettled and applyChanges, and the order of SyncEngine's      *)
(* round: it sends what is marked and only then pulls.                     *)
(*                                                                         *)
(* One value stands for all the settings of the song, because the app      *)
(* sends and takes them together.                                          *)
(*                                                                         *)
(* Somebody with no sign-in, or who signed out themselves, is nobody the   *)
(* phone knows: what they set is under no name, the rules leave it out,    *)
(* and the server's copy replaces it at the next sign-in.                  *)
(*                                                                         *)
(* Left out: a server that refuses the settings (the change is dropped and *)
(* Settings says why) or has no route for them; older values of other      *)
(* settings that go along with the one a person changed; two songs at      *)
(* once. SessionGroups (R11) holds what the next person sees.              *)
(***************************************************************************)
EXTENDS Integers, FiniteSets

CONSTANTS
    People,
    MaxChanges,       \* how often the song's settings are set on this phone
    MaxElsewhere,     \* how often a person sets them on another device
    MaxSignIns,
    MaxStops,         \* how many requests or answers are lost, a relaunch of the app included
    MarksWithNoGroup, \* TRUE: a change is marked unsent whether or not a group is open (as built)
    DropsOthersMark   \* TRUE: a mark leaves as somebody else signs in, with what the phone holds for the song (as built); FALSE: it stays

Nobody == "nobody"
None == 0             \* no settings: the app's own, or no row on the server
Changes == 1..(MaxChanges + MaxElsewhere)

VARIABLES
    server,    \* per person: the change the server holds
    here,      \* the change the phone shows
    mark,      \* the person the song is marked unsent for, or Nobody
    session,   \* "out", "ended", "no group" (signed in, none open or not read yet) or "in group"
    who,       \* the person signed in, or whose sign-in the server ended
    holds,     \* whose settings the phone holds: the last person to sign in, also after they signed out
    signIn,    \* the phone's sign-in, by its number
    wire,      \* the one request of the sync that runs
    left,      \* what is left of each bound
    \* What only the rules read:
    made,      \* per change: who set it and in which session
    count,     \* how many changes there are
    last,      \* the last change on this phone by a person it knows, until somebody else signs in
    taken,     \* the changes the server took
    synced     \* a sync ended and nothing happened since

vars == <<server, here, mark, session, who, holds, signIn, wire, left, made, count, last, taken, synced>>

Idle == [is |-> "none", by |-> Nobody, signIn |-> 0, change |-> None]
Sessions == {"out", "ended", "no group", "in group"}
SignedIn == session \in {"no group", "in group"}

TypeOK ==
    /\ server \in [People -> Changes \cup {None}] /\ here \in Changes \cup {None}
    /\ mark \in People \cup {Nobody} /\ session \in Sessions
    /\ who \in People \cup {Nobody} /\ (who = Nobody <=> session = "out")
    /\ holds \in People \cup {Nobody} /\ (who # Nobody => holds = who)
    /\ signIn \in 0..MaxSignIns
    /\ wire \in [is : {"none", "put going", "put taken", "pull going", "pull read"}, by : People \cup {Nobody}, signIn : 0..MaxSignIns,
                 change : Changes \cup {None}]
    /\ made \in [Changes -> [by : People \cup {Nobody}, in : Sessions \cup {"elsewhere", "not yet"}]]
    /\ count \in 0..(MaxChanges + MaxElsewhere) /\ last \in Changes \cup {None} /\ taken \subseteq Changes \cup {None} /\ synced \in BOOLEAN

Init ==
    /\ server = [p \in People |-> None] /\ here = None /\ mark = Nobody
    /\ session = "out" /\ who = Nobody /\ holds = Nobody /\ signIn = 0 /\ wire = Idle
    /\ left = [changes |-> MaxChanges, elsewhere |-> MaxElsewhere, stops |-> MaxStops]
    /\ made = [n \in Changes |-> [by |-> Nobody, in |-> "not yet"]] /\ count = 0 /\ last = None /\ taken = {} /\ synced = FALSE

\* The person sets the capo, the key or another setting on the song's page.
Change ==
    /\ left.changes > 0 /\ left' = [left EXCEPT !.changes = @ - 1]
    /\ count' = count + 1 /\ here' = count + 1
    /\ made' = [made EXCEPT ![count + 1] = [by |-> who, in |-> session]]
    /\ mark' = IF who # Nobody /\ (session = "in group" \/ MarksWithNoGroup) THEN who ELSE mark
    /\ last' = IF who # Nobody THEN count + 1 ELSE None
    /\ synced' = FALSE
    /\ UNCHANGED <<server, session, who, holds, signIn, wire, taken>>

\* They set it on another device of theirs, which sends it.
Elsewhere(p) ==
    /\ left.elsewhere > 0 /\ left' = [left EXCEPT !.elsewhere = @ - 1]
    /\ count' = count + 1 /\ server' = [server EXCEPT ![p] = count + 1]
    /\ made' = [made EXCEPT ![count + 1] = [by |-> p, in |-> "elsewhere"]]
    /\ UNCHANGED <<here, mark, session, who, holds, signIn, wire, last, taken, synced>>

SignIn(p) ==
    /\ ~SignedIn /\ signIn < MaxSignIns
    /\ session' = "no group" /\ who' = p /\ holds' = p /\ signIn' = signIn + 1
    /\ here' = IF holds \in {p, Nobody} THEN here ELSE None
    /\ mark' = IF DropsOthersMark /\ mark # p THEN Nobody ELSE mark
    /\ last' = IF last # None /\ made[last].by # p THEN None ELSE last
    /\ synced' = FALSE
    /\ UNCHANGED <<server, wire, left, made, count, taken>>

\* Their groups are read and one opens, or they join one.
OpenGroup ==
    /\ session = "no group" /\ session' = "in group"
    /\ UNCHANGED <<server, here, mark, who, holds, signIn, wire, left, made, count, last, taken, synced>>

LeaveLastGroup ==
    /\ session = "in group" /\ session' = "no group"
    /\ UNCHANGED <<server, here, mark, who, holds, signIn, wire, left, made, count, last, taken, synced>>

\* A request the server has not read yet is refused with the sign-in.
ServerEndsSignIn ==
    /\ SignedIn /\ session' = "ended"
    /\ wire' = IF wire.is \in {"put going", "pull going"} /\ wire.signIn = signIn THEN Idle ELSE wire
    /\ UNCHANGED <<server, here, mark, who, holds, signIn, left, made, count, last, taken, synced>>

\* They sign out themselves and keep their songs.
SignOut ==
    /\ SignedIn /\ session' = "out" /\ who' = Nobody
    /\ UNCHANGED <<server, here, mark, holds, signIn, wire, left, made, count, last, taken, synced>>

Ask(is, change) == wire' = [is |-> is, by |-> who, signIn |-> signIn, change |-> change]

Send ==
    /\ session = "in group" /\ wire.is = "none" /\ mark = who
    /\ Ask("put going", here)
    /\ UNCHANGED <<server, here, mark, session, who, holds, signIn, left, made, count, last, taken, synced>>

PutArrives ==
    /\ wire.is = "put going"
    /\ server' = [server EXCEPT ![wire.by] = wire.change] /\ taken' = taken \cup {wire.change}
    /\ wire' = [wire EXCEPT !.is = "put taken"]
    /\ UNCHANGED <<here, mark, session, who, holds, signIn, left, made, count, last, synced>>

\* An answer to a sign-in the phone no longer holds is dropped, and a change made meanwhile stays marked.
PutAnswered ==
    /\ wire.is = "put taken" /\ wire' = Idle
    /\ mark' = IF SignedIn /\ wire.signIn = signIn /\ mark = who /\ here = wire.change THEN Nobody ELSE mark
    /\ UNCHANGED <<server, here, session, who, holds, signIn, left, made, count, last, taken, synced>>

\* A sync that could not send what is marked ends there, so a pull is asked only with nothing marked for the person.
Pull ==
    /\ session = "in group" /\ wire.is = "none" /\ mark # who
    /\ Ask("pull going", None)
    /\ UNCHANGED <<server, here, mark, session, who, holds, signIn, left, made, count, last, taken, synced>>

PullRead ==
    /\ wire.is = "pull going"
    /\ wire' = [wire EXCEPT !.is = "pull read", !.change = server[wire.by]]
    /\ UNCHANGED <<server, here, mark, session, who, holds, signIn, left, made, count, last, taken, synced>>

\* The pull leaves a marked song alone, and a server with no row for it brings nothing.
PullApplied ==
    /\ wire.is = "pull read" /\ wire' = Idle
    /\ LET theirs == SignedIn /\ wire.signIn = signIn
       IN /\ here' = IF theirs /\ mark # who /\ wire.change # None THEN wire.change ELSE here
          /\ synced' = (theirs /\ mark # who)
    /\ UNCHANGED <<server, mark, session, who, holds, signIn, left, made, count, last, taken>>

Lose ==
    /\ wire.is # "none" /\ left.stops > 0
    /\ wire' = Idle /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, here, mark, session, who, holds, signIn, made, count, last, taken, synced>>

Next ==
    \/ Change \/ OpenGroup \/ LeaveLastGroup \/ ServerEndsSignIn \/ SignOut
    \/ Send \/ PutArrives \/ PutAnswered \/ Pull \/ PullRead \/ PullApplied \/ Lose
    \/ \E p \in People : Elsewhere(p) \/ SignIn(p)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

Kept == last # None => here = last \/ last \in taken

Reaches == synced /\ last # None => last \in taken

OnlyOwn == None \notin taken /\ \A p \in People : server[p] # None => made[server[p]].by \in {p, Nobody}

\* The good outcome, written as what never happens, so the reach run must break it: what a person set after the server ended their sign-in,
\* over settings the server already held for them, is on the server, and the phone shows it after a sync.
NeverArrives ==
    ~(synced /\ SignedIn /\ here # None /\ made[here].in = "ended" /\ server[who] = here /\ \E n \in taken : n # here /\ made[n].by = who)
=============================================================================
