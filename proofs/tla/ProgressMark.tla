---------------------------- MODULE ProgressMark ----------------------------
(***************************************************************************)
(* One person's settings for one song, on their phones and on the server:  *)
(* their progress mark and one other setting, such as the capo; changes,   *)
(* saves whose answer is lost, refusals and pulls, in every order.         *)
(*                                                                         *)
(* The rules, in plain words (docs/ARCHITECTURE.md, R20, and               *)
(* docs/TECH-SPEC.md, section 6):                                          *)
(*                                                                         *)
(*   R20           The app never lowers a person's progress mark.          *)
(*                 A mark goes lower only by the person's own pick: on a   *)
(*                 phone when they tap it there or when the server's mark, *)
(*                 which they picked on another phone, arrives and nothing *)
(*                 they picked here still waits; on the server only when a *)
(*                 phone sends the mark they last picked on it and it has  *)
(*                 not heard an answer yet.                                *)
(*   SettingsKept  Changing one setting of a song never changes another    *)
(*                 one the person set on another phone: each setting       *)
(*                 changes only as R20 says of the mark, up or down.       *)
(*                                                                         *)
(* It covers Store.update and setProgress, SongPrefs.noteChanges and       *)
(* settled, SavedState.prefBody, applyPref and applyChanges, the .prefs    *)
(* step of SyncEngine.send, sendStarterPrefs and starterPrefSettled        *)
(* (ios/PraiseLineup, ios/Packages/Domain).  A group's song and a starter  *)
(* song run through the same steps, and so does every setting: the app     *)
(* counts the changes of each apart (KeptSetting).                         *)
(*                                                                         *)
(* A save carries every setting and names the changed ones; the server     *)
(* writes only those.  A server from before that reads no names: it keeps  *)
(* its own mark when the save has none, and takes the rest whole           *)
(* (ReadsNames FALSE).                                                     *)
(*                                                                         *)
(* The last save to arrive wins, as for every small field (TECH-SPEC       *)
(* section 6), so a pick made offline can arrive after a later pick from   *)
(* another phone and lower it: that is the person's own pick, late.        *)
(*                                                                         *)
(* A phone can be signed out: as Just me from the start, or by the         *)
(* person's choice.  Then it sends and reads nothing, and what the person  *)
(* picks on a starter song waits until they sign in                        *)
(* (SavedState.markStarterPrefsUnsent and handStarterPrefs).  A group's    *)
(* song is not on the phone then.                                          *)
(*                                                                         *)
(* Left out: another person signing in on the phone, which the random      *)
(* orders of proofs/cases/app/random-orders.sh play; a song that gets its  *)
(* server id at its first save; a request that reaches the server after    *)
(* its phone already sent the next one; settings left waiting by a version *)
(* of the app from before these rules; and the chord marks and added       *)
(* chords that a changed chart moved (SongPrefs.match), which no person    *)
(* picked, so what another phone saved goes before them: the orders of     *)
(* ios/PraiseLineupTests/Sync/ChordsFollowTheChartTests.swift play those.  *)
(***************************************************************************)
EXTENDS Integers, FiniteSets, TLC

CONSTANTS
    Phones,          \* the person's phones
    MaxPicks,        \* how many picks they make, all phones together
    MaxOthers,       \* how many changes of the other setting, such as the capo
    MaxStops,        \* how many saves lose their request or answer, or are refused
    LeavesOut,       \* TRUE: a save leaves the mark out unless it was picked here and is not answered (as built)
    ReadsNames,      \* TRUE: a save names the settings changed here and not answered, and the server writes only those (as built)
    CountsPicks,     \* TRUE: a pick made while a save is on its way stays unsent when that save is answered (as built)
    ForgetsRefused,  \* TRUE: a refused setting is no longer unsent (as built)
    MaxOuts,         \* how many phones begin signed out or sign out later
    MarksSignedOut   \* TRUE: a change made while signed out waits to go too (as built)

Settings == {"mark", "other"}
None == 0            \* cleared, or never picked: the default
Values == 0..2       \* none, a lower one and a higher one
\* The other setting has no lower or higher, so one value beside the default shows whether a phone put an old one back.
ValuesOf(s) == IF s = "mark" THEN Values ELSE 0..1
Out == -1            \* not in the save, no pick, or a server that was never sent one
MaxChanges == MaxPicks + MaxOthers

VARIABLES
    server,    \* per setting: the server's value, Out before any save
    shown,     \* per phone and setting: the value it shows
    unsent,    \* per phone and setting: how many changes since the last answer, 0 for none
    waiting,   \* per phone: a change of the song's settings waits to go
    wire,      \* per phone: the one save on its way, or its answer
    signedOut, \* the phones with nobody signed in
    left,      \* what is left of each bound
    \* What only the rules read:
    own        \* per phone and setting: the last change the person made there that no answer settled, by its number and its value

vars == <<server, shown, unsent, waiting, wire, signedOut, left, own>>

NoPick == [n |-> 0, value |-> Out]
OwnPicks == [n : 0..MaxChanges, value : Values \cup {Out}]
NoOwn == [s \in Settings |-> NoPick]
Counts == [Settings -> 0..MaxChanges]

Idle == [at |-> "idle", values |-> [s \in Settings |-> Out], count |-> [s \in Settings |-> 0], own |-> NoOwn]

TypeOK ==
    /\ server \in [Settings -> Values \cup {Out}]
    /\ shown \in [Phones -> [Settings -> Values]]
    /\ unsent \in [Phones -> Counts]
    /\ waiting \in [Phones -> BOOLEAN]
    /\ wire \in [Phones -> [at : {"idle", "going", "taken", "refused"}, values : [Settings -> Values \cup {Out}], count : Counts, own : [Settings -> OwnPicks]]]
    /\ signedOut \in SUBSET Phones
    /\ left \in [mark : 0..MaxPicks, other : 0..MaxOthers, stops : 0..MaxStops, outs : 0..MaxOuts]
    /\ own \in [Phones -> [Settings -> OwnPicks]]

Init ==
    /\ server = [s \in Settings |-> Out]
    /\ shown = [p \in Phones |-> [s \in Settings |-> None]]
    /\ unsent = [p \in Phones |-> [s \in Settings |-> 0]]
    /\ waiting = [p \in Phones |-> FALSE]
    /\ wire = [p \in Phones |-> Idle]
    /\ signedOut \in {out \in SUBSET Phones : Cardinality(out) <= MaxOuts}
    /\ left = [mark |-> MaxPicks, other |-> MaxOthers, stops |-> MaxStops, outs |-> MaxOuts - Cardinality(signedOut)]
    /\ own = [p \in Phones |-> NoOwn]

\* The person taps a mark or another setting, or clears it.
Change(p, s, v) ==
    /\ left[s] > 0
    /\ v # shown[p][s]
    /\ shown' = [shown EXCEPT ![p][s] = v]
    /\ unsent' = [unsent EXCEPT ![p][s] = IF CountsPicks THEN @ + 1 ELSE 1]
    /\ waiting' = [waiting EXCEPT ![p] = @ \/ p \notin signedOut \/ MarksSignedOut]
    /\ own' = [own EXCEPT ![p][s] = [n |-> MaxChanges - left.mark - left.other + 1, value |-> v]]
    /\ left' = [left EXCEPT ![s] = @ - 1]
    /\ UNCHANGED <<server, wire, signedOut>>

\* What a save makes the server write: the settings it names, and without names every one but a mark nobody picked here.
Written(p) == [s \in Settings |->
    IF unsent[p][s] > 0 \/ (IF s = "mark" THEN ~LeavesOut ELSE ~ReadsNames) THEN shown[p][s] ELSE Out]

\* The phone builds the save from the settings it holds now.
Send(p) ==
    /\ waiting[p] /\ wire[p].at = "idle" /\ p \notin signedOut
    /\ wire' = [wire EXCEPT ![p] = [at |-> "going", values |-> Written(p), count |-> unsent[p], own |-> own[p]]]
    /\ waiting' = [waiting EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<server, shown, unsent, signedOut, left, own>>

\* The first save makes the server's row, whose other settings are the defaults.
Arrive(p) ==
    /\ wire[p].at = "going"
    /\ server' = [s \in Settings |->
         IF wire[p].values[s] # Out THEN wire[p].values[s] ELSE IF server[s] = Out THEN None ELSE server[s]]
    /\ wire' = [wire EXCEPT ![p].at = "taken"]
    /\ UNCHANGED <<shown, unsent, waiting, signedOut, left, own>>

Refuse(p) ==
    /\ wire[p].at = "going" /\ left.stops > 0
    /\ wire' = [wire EXCEPT ![p].at = "refused"]
    /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, shown, unsent, waiting, signedOut, own>>

\* The request or its answer is lost: the change waits again.
Lose(p) ==
    /\ wire[p].at \in {"going", "taken"} /\ left.stops > 0
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ waiting' = [waiting EXCEPT ![p] = TRUE]
    /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, shown, unsent, signedOut, own>>

Settles(p, s) ==
    /\ wire[p].count[s] > 0
    /\ wire[p].at = "taken" \/ ForgetsRefused
    /\ wire[p].count[s] = unsent[p][s] \/ ~CountsPicks

Answer(p) ==
    /\ wire[p].at \in {"taken", "refused"}
    /\ unsent' = [unsent EXCEPT ![p] = [s \in Settings |-> IF Settles(p, s) THEN 0 ELSE @[s]]]
    /\ own' = [own EXCEPT ![p] = [s \in Settings |-> IF @[s] = wire[p].own[s] /\ wire[p].values[s] # Out THEN NoPick ELSE @[s]]]
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ UNCHANGED <<server, shown, waiting, signedOut, left>>

\* A pull leaves the song alone while a change of it waits or is on its way.
Pull(p) ==
    /\ ~waiting[p] /\ wire[p].at = "idle" /\ p \notin signedOut /\ server["mark"] # Out
    /\ shown' = [shown EXCEPT ![p] = server]
    /\ unsent' = [unsent EXCEPT ![p] = [s \in Settings |-> 0]]
    /\ UNCHANGED <<server, waiting, wire, signedOut, left, own>>

\* A save on its way when they sign out is one whose answer is lost.
SignOut(p) ==
    /\ p \notin signedOut /\ wire[p].at = "idle" /\ left.outs > 0
    /\ signedOut' = signedOut \cup {p}
    /\ left' = [left EXCEPT !.outs = @ - 1]
    /\ UNCHANGED <<server, shown, unsent, waiting, wire, own>>

SignIn(p) ==
    /\ p \in signedOut
    /\ signedOut' = signedOut \ {p}
    /\ UNCHANGED <<server, shown, unsent, waiting, wire, left, own>>

Next ==
    \E p \in Phones :
        \/ \E s \in Settings : \E v \in ValuesOf(s) : Change(p, s, v)
        \/ Send(p) \/ Arrive(p) \/ Refuse(p) \/ Lose(p) \/ Answer(p) \/ Pull(p) \/ SignOut(p) \/ SignIn(p)

Spec == Init /\ [][Next]_vars

\* Swapping the two phones changes no rule, so a settings file may check one of each such pair of states.
Swapped == Permutations(Phones)

-----------------------------------------------------------------------------

\* A save on its way that carries the person's own last change of the setting on that phone.
CarriesTheirs(p, s) == wire[p].at = "going" /\ wire[p].own[s] # NoPick /\ wire[p].values[s] = wire[p].own[s].value

\* The server holds no value and the default as one: the first save of any setting makes the row.
Held(value) == IF value = Out THEN None ELSE value

SettingMoves(s, moved(_, _)) ==
    /\ moved(Held(server[s]), Held(server'[s])) => \E p \in Phones : CarriesTheirs(p, s) /\ wire'[p].at = "taken"
    /\ \A p \in Phones : moved(shown[p][s], shown'[p][s]) =>
         \/ own'[p][s] # own[p][s] /\ own'[p][s].value = shown'[p][s]
         \/ own[p][s] = NoPick /\ shown'[p][s] = server[s]

Lowered(old, new) == new < old
Changed(old, new) == new # old

R20 == [][SettingMoves("mark", Lowered)]_vars

SettingsKept == [][\A s \in Settings : SettingMoves(s, Changed)]_vars

\* The good outcome, written as what never happens, so the reach run must break it: each phone changes one setting without having read the
\* other's, and both end on both changes with nothing left to send.
NeverKeepsBoth ==
    ~(/\ left.other < MaxOthers /\ left.stops = 0 /\ left.outs = 0 /\ signedOut = {} /\ server = [mark |-> 2, other |-> 1]
      /\ \A p \in Phones : shown[p] = server /\ ~waiting[p] /\ wire[p].at = "idle" /\ \A s \in Settings : unsent[p][s] = 0)
=============================================================================
