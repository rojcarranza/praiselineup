-------------------------- MODULE SongbookSwitch --------------------------
(***************************************************************************)
(* The Songbook switch of Settings on one phone and on the server, while   *)
(* the people who use the phone turn it, sign in, sign out or have their   *)
(* sign-in ended by the server.                                            *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md section 6, and issue       *)
(* #1650):                                                                 *)
(*                                                                         *)
(*   OnlyOwn    An account never gets what somebody else chose. What a     *)
(*              Just me player chose with nobody signed in is that of the  *)
(*              first account they sign in to.                             *)
(*   Shown      Signed in, a person is never shown somebody else's choice. *)
(*   Reaches    What a person chose on this phone reaches their account,   *)
(*              also after they signed out or the server ended their       *)
(*              sign-in, unless somebody else signed in there first.       *)
(*   SentOnce   A choice the phone knows the server has is not sent again, *)
(*              so it never undoes a newer one of another phone.           *)
(*                                                                         *)
(* It covers Store.setShowStarterSongs, adoptStarterSongs, startSession    *)
(* (handStarterSongs), endSession, dropGroups and starterSongsSent, and    *)
(* AccountModel.followStarterSongs, sendStarterSongs and restore.          *)
(*                                                                         *)
(* A choice is a number here, so two flips to the same value are two       *)
(* choices; the app compares values, where the same value sent once is     *)
(* enough. A sign-in and a launch read the account in one step.            *)
(*                                                                         *)
(* Left out: a server that refuses the change for a reason of its own; an  *)
(* older answer to GET me that comes after a newer one (ReadOrder); a      *)
(* store an older version of the app saved after a sign-out, which does    *)
(* not say whose the switch is; the songs somebody picked from the         *)
(* Songbook, which stay on the phone. SongbookSettings holds the settings  *)
(* of one Songbook song.                                                   *)
(***************************************************************************)
EXTENDS Integers, FiniteSets

CONSTANTS
    People,
    MaxChanges,     \* how often the switch is turned on this phone
    MaxElsewhere,   \* how often a person turns it on another device
    MaxSignIns,
    MaxStops,       \* how many requests are lost, a relaunch of the app included
    JustMe,         \* TRUE: the phone was in use as Just me before anybody signed in, so Settings is there with nobody signed in
    NamesTheChoice, \* TRUE: the phone knows whose choice it holds (as built)
    KeepsSending    \* TRUE: a send whose sign-in has gone goes on for whoever is signed in by then (as built); FALSE: it stops

Nobody == "nobody"
None == 0           \* the switch was never turned, or no value on the account
Choices == 1..(MaxChanges + MaxElsewhere)

VARIABLES
    server,    \* per person: the choice their account holds
    here,      \* the choice the phone shows
    unsent,    \* the phone's mark that the server has not heard it
    owner,     \* who signed out with this choice on the phone, or Nobody
    session,   \* "out", "ended" or "in"
    who,       \* the person signed in, or whose sign-in the server ended
    signIn,    \* the phone's sign-in, by its number
    wire,      \* the one request that carries the switch
    asks,      \* the app is about to send the switch
    left,      \* what is left of each bound
    \* What only the rules read:
    made,      \* per choice: whose it is, and in which sign-in they made it
    count,     \* how many choices there are
    last,      \* the last choice on this phone, until somebody it does not belong to signs in
    taken,     \* per choice: the sign-in of the request that brought it to the server, 0 for none
    heard,     \* the choices the phone heard the server has
    lost       \* a request of this sign-in was lost, and nothing has started a new one since

vars == <<server, here, unsent, owner, session, who, signIn, wire, asks, left, made, count, last, taken, heard, lost>>

Idle == [is |-> "none", by |-> Nobody, signIn |-> 0, choice |-> None]
SignedIn == session = "in"
Theirs == SignedIn /\ wire.signIn = signIn

TypeOK ==
    /\ server \in [People -> Choices \cup {None}] /\ here \in Choices \cup {None} /\ unsent \in BOOLEAN
    /\ session \in {"out", "ended", "in"} /\ who \in People \cup {Nobody} /\ (who = Nobody <=> session = "out")
    /\ owner \in People \cup {Nobody} /\ (owner # Nobody => session = "out")
    /\ (NamesTheChoice /\ session = "out" /\ unsent => owner # Nobody)
    /\ signIn \in 0..MaxSignIns /\ asks \in BOOLEAN /\ lost \in BOOLEAN
    /\ wire \in [is : {"none", "going", "taken", "refused"}, by : People \cup {Nobody}, signIn : 0..MaxSignIns, choice : Choices \cup {None}]
    /\ made \in [Choices -> [by : People \cup {Nobody}, at : 0..MaxSignIns]]
    /\ count \in 0..(MaxChanges + MaxElsewhere) /\ last \in Choices \cup {None}
    /\ taken \in [Choices -> 0..MaxSignIns] /\ heard \subseteq Choices

Init ==
    /\ server = [p \in People |-> None] /\ here = None /\ unsent = FALSE /\ owner = Nobody
    /\ session = "out" /\ who = Nobody /\ signIn = 0 /\ wire = Idle /\ asks = FALSE
    /\ left = [changes |-> MaxChanges, elsewhere |-> MaxElsewhere, stops |-> MaxStops]
    /\ made = [n \in Choices |-> [by |-> Nobody, at |-> 0]] /\ count = 0 /\ last = None
    /\ taken = [n \in Choices |-> 0] /\ heard = {} /\ lost = FALSE

\* The switch is turned in Settings. While a send runs, that send takes the new choice too, so none starts beside it.
Turn ==
    /\ SignedIn \/ JustMe
    /\ left.changes > 0 /\ left' = [left EXCEPT !.changes = @ - 1]
    /\ count' = count + 1 /\ here' = count + 1 /\ last' = count + 1
    /\ made' = [made EXCEPT ![count + 1] = [by |-> who, at |-> signIn]]
    /\ unsent' = IF NamesTheChoice THEN who # Nobody ELSE SignedIn
    /\ owner' = Nobody
    /\ asks' = (asks \/ (SignedIn /\ wire.is = "none")) /\ lost' = (lost /\ wire.is # "none")
    /\ UNCHANGED <<server, session, who, signIn, wire, taken, heard>>

\* They turn it on another device of theirs, which sends it.
Elsewhere(p) ==
    /\ left.elsewhere > 0 /\ left' = [left EXCEPT !.elsewhere = @ - 1]
    /\ count' = count + 1 /\ server' = [server EXCEPT ![p] = count + 1]
    /\ made' = [made EXCEPT ![count + 1] = [by |-> p, at |-> 0]]
    /\ UNCHANGED <<here, unsent, owner, session, who, signIn, wire, asks, last, taken, heard, lost>>

\* The account's own choice shows, unless one of this phone still has to go.
Follow(p, choice, waits) ==
    /\ unsent' = waits
    /\ here' = IF ~waits /\ server[p] # None THEN server[p] ELSE choice
    /\ asks' = (waits /\ wire.is = "none")

SignIn(p) ==
    /\ ~SignedIn /\ signIn < MaxSignIns
    /\ LET before == IF session = "ended" THEN who ELSE owner
       IN IF ~NamesTheChoice THEN Follow(p, here, unsent \/ (JustMe /\ here # None))
          ELSE IF before = p THEN Follow(p, here, unsent)
          ELSE IF before = Nobody THEN Follow(p, here, JustMe /\ here # None)
          ELSE Follow(p, None, FALSE)
    /\ session' = "in" /\ who' = p /\ signIn' = signIn + 1 /\ owner' = Nobody /\ lost' = FALSE
    \* A choice made with nobody signed in is this person's from here on.
    /\ made' = IF last # None /\ made[last].by = Nobody THEN [made EXCEPT ![last].by = p] ELSE made
    /\ last' = IF last # None /\ made[last].by \in {p, Nobody} THEN last ELSE None
    /\ UNCHANGED <<server, wire, left, count, taken, heard>>

\* They sign out themselves and keep their songs.
SignOut ==
    /\ SignedIn /\ session' = "out" /\ who' = Nobody /\ asks' = FALSE
    /\ owner' = IF NamesTheChoice /\ here # None THEN who ELSE Nobody
    /\ UNCHANGED <<server, here, unsent, signIn, wire, left, made, count, last, taken, heard, lost>>

\* A request the server has not read yet is refused with the sign-in.
ServerEndsSignIn ==
    /\ SignedIn /\ session' = "ended" /\ asks' = FALSE
    /\ wire' = IF wire.is = "going" /\ wire.signIn = signIn THEN [wire EXCEPT !.is = "refused"] ELSE wire
    /\ UNCHANGED <<server, here, unsent, owner, who, signIn, left, made, count, last, taken, heard, lost>>

\* The app opens again and asks who this is.
Relaunch ==
    /\ left.stops > 0 /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ wire' = Idle
    /\ IF SignedIn
       THEN /\ here' = IF ~unsent /\ server[who] # None THEN server[who] ELSE here
            /\ asks' = unsent /\ lost' = FALSE
       ELSE UNCHANGED <<here, asks, lost>>
    /\ UNCHANGED <<server, unsent, owner, session, who, signIn, made, count, last, taken, heard>>

Send ==
    /\ asks /\ wire.is = "none" /\ asks' = FALSE
    /\ wire' = [is |-> "going", by |-> who, signIn |-> signIn, choice |-> here]
    /\ UNCHANGED <<server, here, unsent, owner, session, who, signIn, left, made, count, last, taken, heard, lost>>

Arrives ==
    /\ wire.is = "going" /\ wire' = [wire EXCEPT !.is = "taken"]
    /\ server' = [server EXCEPT ![wire.by] = wire.choice] /\ taken' = [taken EXCEPT ![wire.choice] = wire.signIn]
    /\ UNCHANGED <<here, unsent, owner, session, who, signIn, asks, left, made, count, last, heard, lost>>

\* An answer to a sign-in the phone no longer holds says nothing to it; the send then goes on for whoever is signed in by now, or stops.
GoesOn == KeepsSending /\ SignedIn /\ unsent

Answered ==
    /\ wire.is \in {"taken", "refused"} /\ wire' = Idle
    /\ LET waits == unsent /\ ~(Theirs /\ here = wire.choice)
       IN unsent' = waits /\ asks' = IF Theirs THEN waits ELSE GoesOn
    /\ heard' = IF Theirs THEN heard \cup {wire.choice} ELSE heard
    /\ UNCHANGED <<server, here, owner, session, who, signIn, left, made, count, last, taken, lost>>

\* The connection drops: the choice waits for the next launch, sign-in or turn of the switch.
Lose ==
    /\ wire.is # "none" /\ left.stops > 0
    /\ wire' = Idle /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ asks' = (~Theirs /\ GoesOn) /\ lost' = (lost \/ Theirs)
    /\ UNCHANGED <<server, here, unsent, owner, session, who, signIn, made, count, last, taken, heard>>

Next ==
    \/ Turn \/ SignOut \/ ServerEndsSignIn \/ Relaunch \/ Send \/ Arrives \/ Answered \/ Lose
    \/ \E p \in People : Elsewhere(p) \/ SignIn(p)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

OnlyOwn == \A p \in People : server[p] # None => made[server[p]].by = p

Shown == SignedIn /\ here # None => made[here].by = who

\* Nothing is on its way or about to go, and no request of this sign-in was lost.
Quiet == SignedIn /\ wire.is = "none" /\ ~asks /\ ~lost

Reaches == Quiet /\ last # None => taken[last] # 0

SentOnce == wire.is = "going" => wire.choice \notin heard

\* The good outcome, written as what never happens, so the reach run must break it: what a person chose before their sign-in ended is brought to
\* their account by a later sign-in, and shows there.
NeverArrives == ~(Quiet /\ here # None /\ server[who] = here /\ taken[here] = signIn /\ made[here].at \in 1..(signIn - 1))
=============================================================================
