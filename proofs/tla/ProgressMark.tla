---------------------------- MODULE ProgressMark ----------------------------
(***************************************************************************)
(* One person's progress mark on one song, on their phones and on the      *)
(* server: picks, other changes of the song's settings, saves whose        *)
(* answer is lost, refusals and pulls, in every order.                     *)
(*                                                                         *)
(* The rule, in plain words (docs/ARCHITECTURE.md, R20):                   *)
(*                                                                         *)
(*   R20   The app never lowers a person's progress mark.                  *)
(*         A mark goes lower only by the person's own pick: on a phone     *)
(*         when they tap it there or when the server's mark, which they    *)
(*         picked on another phone, arrives and nothing they picked here   *)
(*         still waits; on the server only when a phone sends the mark     *)
(*         they last picked on it and it has not heard an answer yet.      *)
(*                                                                         *)
(* It covers Store.update and setProgress, SongPrefs.noteChanges and       *)
(* settled, SavedState.prefBody, applyPref and applyChanges, the .prefs    *)
(* step of SyncEngine.send, sendStarterPrefs and starterPrefSettled        *)
(* (ios/PraiseLineup, ios/Packages/Domain).  A group's song and a starter  *)
(* song run through the same steps.                                        *)
(*                                                                         *)
(* The last save to arrive wins, as for every small field (TECH-SPEC       *)
(* section 6), so a pick made offline can arrive after a later pick from   *)
(* another phone and lower it: that is the person's own pick, late.        *)
(*                                                                         *)
(* Left out: another person signing in on the phone; a song that gets its  *)
(* server id at its first save; a request that reaches the server after    *)
(* its phone already sent the next one; progress marks left waiting by a   *)
(* version of the app from before this rule; and a mark picked on a        *)
(* starter song as Just me or after the person signed out by choice.  That *)
(* last one breaks the rule today: the phone does not mark it as waiting   *)
(* to go, so the first pull after sign-in replaces it with the server's,   *)
(* also a lower one.  A sign-in that ended by itself keeps marking it.     *)
(***************************************************************************)
EXTENDS Integers, FiniteSets

CONSTANTS
    Phones,          \* the person's phones
    MaxPicks,        \* how many picks they make, all phones together
    MaxOthers,       \* how many changes of another setting, such as the capo
    MaxStops,        \* how many saves lose their request or answer, or are refused
    LeavesOut,       \* TRUE: a save leaves the mark out unless it was picked here and is not answered (as built)
    CountsPicks,     \* TRUE: a pick made while a save is on its way stays unsent when that save is answered (as built)
    ForgetsRefused   \* TRUE: a refused mark is no longer unsent (as built)

NoMark == 0          \* cleared, or never picked
Marks == 0..2        \* no mark, a lower one and a higher one
Out == -1            \* no mark in the save, no pick, or a server that was never sent one

VARIABLES
    server,    \* the server's mark, Out before any save carried one
    mark,      \* per phone: the mark it shows
    unsent,    \* per phone: how many picks since the last answer, 0 for none
    waiting,   \* per phone: a change of the song's settings waits to go
    wire,      \* per phone: the one save on its way, or its answer
    left,      \* what is left of each bound
    \* What only the rule reads:
    own        \* per phone: the last pick the person made there that no answer settled, by its number and its mark

vars == <<server, mark, unsent, waiting, wire, left, own>>

NoPick == [n |-> 0, mark |-> Out]
OwnPicks == [n : 0..MaxPicks, mark : Marks \cup {Out}]

Idle == [at |-> "idle", mark |-> Out, count |-> 0, own |-> NoPick]

TypeOK ==
    /\ server \in Marks \cup {Out}
    /\ mark \in [Phones -> Marks]
    /\ unsent \in [Phones -> 0..MaxPicks]
    /\ waiting \in [Phones -> BOOLEAN]
    /\ wire \in [Phones -> [at : {"idle", "going", "taken", "refused"}, mark : Marks \cup {Out}, count : 0..MaxPicks, own : OwnPicks]]
    /\ left \in [picks : 0..MaxPicks, others : 0..MaxOthers, stops : 0..MaxStops]
    /\ own \in [Phones -> OwnPicks]

Init ==
    /\ server = Out
    /\ mark = [p \in Phones |-> NoMark]
    /\ unsent = [p \in Phones |-> 0]
    /\ waiting = [p \in Phones |-> FALSE]
    /\ wire = [p \in Phones |-> Idle]
    /\ left = [picks |-> MaxPicks, others |-> MaxOthers, stops |-> MaxStops]
    /\ own = [p \in Phones |-> NoPick]

\* The person taps a mark, or taps the chosen one to clear it.
Pick(p, m) ==
    /\ left.picks > 0
    /\ m # mark[p]
    /\ mark' = [mark EXCEPT ![p] = m]
    /\ unsent' = [unsent EXCEPT ![p] = IF CountsPicks THEN @ + 1 ELSE 1]
    /\ waiting' = [waiting EXCEPT ![p] = TRUE]
    /\ own' = [own EXCEPT ![p] = [n |-> MaxPicks - left.picks + 1, mark |-> m]]
    /\ left' = [left EXCEPT !.picks = @ - 1]
    /\ UNCHANGED <<server, wire>>

\* They change the capo, the key or another setting of the song.
ChangeOther(p) ==
    /\ left.others > 0
    /\ waiting' = [waiting EXCEPT ![p] = TRUE]
    /\ left' = [left EXCEPT !.others = @ - 1]
    /\ UNCHANGED <<server, mark, unsent, wire, own>>

\* The phone builds the save from the settings it holds now.
Send(p) ==
    /\ waiting[p] /\ wire[p].at = "idle"
    /\ wire' = [wire EXCEPT ![p] =
         [at |-> "going", mark |-> IF unsent[p] > 0 \/ ~LeavesOut THEN mark[p] ELSE Out, count |-> unsent[p], own |-> own[p]]]
    /\ waiting' = [waiting EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<server, mark, unsent, left, own>>

\* The server keeps its own mark when the save has none.
Arrive(p) ==
    /\ wire[p].at = "going"
    /\ server' = IF wire[p].mark = Out THEN server ELSE wire[p].mark
    /\ wire' = [wire EXCEPT ![p].at = "taken"]
    /\ UNCHANGED <<mark, unsent, waiting, left, own>>

Refuse(p) ==
    /\ wire[p].at = "going" /\ left.stops > 0
    /\ wire' = [wire EXCEPT ![p].at = "refused"]
    /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, mark, unsent, waiting, own>>

\* The request or its answer is lost: the change waits again.
Lose(p) ==
    /\ wire[p].at \in {"going", "taken"} /\ left.stops > 0
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ waiting' = [waiting EXCEPT ![p] = TRUE]
    /\ left' = [left EXCEPT !.stops = @ - 1]
    /\ UNCHANGED <<server, mark, unsent, own>>

Answer(p) ==
    /\ wire[p].at \in {"taken", "refused"}
    /\ LET settles == wire[p].count > 0 /\ (wire[p].at = "taken" \/ ForgetsRefused) /\ (wire[p].count = unsent[p] \/ ~CountsPicks)
       IN unsent' = [unsent EXCEPT ![p] = IF settles THEN 0 ELSE @]
    /\ own' = [own EXCEPT ![p] = IF @ = wire[p].own /\ wire[p].mark # Out THEN NoPick ELSE @]
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ UNCHANGED <<server, mark, waiting, left>>

\* A pull leaves the song alone while a change of it waits or is on its way.
Pull(p) ==
    /\ ~waiting[p] /\ wire[p].at = "idle" /\ server # Out
    /\ mark' = [mark EXCEPT ![p] = server]
    /\ unsent' = [unsent EXCEPT ![p] = 0]
    /\ UNCHANGED <<server, waiting, wire, left, own>>

Next ==
    \E p \in Phones :
        \/ \E m \in Marks : Pick(p, m)
        \/ ChangeOther(p) \/ Send(p) \/ Arrive(p) \/ Refuse(p) \/ Lose(p) \/ Answer(p) \/ Pull(p)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

\* A save on its way that carries the person's own last pick on that phone.
CarriesTheirPick(p) == wire[p].at = "going" /\ wire[p].own # NoPick /\ wire[p].mark = wire[p].own.mark

R20 == [][
    /\ server' < server => \E p \in Phones : CarriesTheirPick(p) /\ wire'[p].at = "taken"
    /\ \A p \in Phones : mark'[p] < mark[p] => \/ own'[p] # own[p] /\ own'[p].mark = mark'[p]
                                               \/ own[p] = NoPick /\ mark'[p] = server
    ]_vars

\* The good outcome, written as what never happens, so the reach run must break it: the server first holds the higher mark, a phone that
\* never read it saves another setting, and every phone still ends on the higher mark with nothing left to send.
NeverKeepsTheMark ==
    ~(/\ left.others < MaxOthers /\ left.stops = 0 /\ server = 2
      /\ \A p \in Phones : mark[p] = 2 /\ ~waiting[p] /\ wire[p].at = "idle" /\ unsent[p] = 0)
=============================================================================
