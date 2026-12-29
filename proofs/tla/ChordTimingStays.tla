-------------------------- MODULE ChordTimingStays --------------------------
(***************************************************************************)
(* One song of a group on two phones.  Each phone works out the song's     *)
(* chord timing from a recording by itself, while the people edit the      *)
(* chart, save its play order and sync.                                    *)
(*                                                                         *)
(* The rule, in plain words (docs/PRD.md, section 6.6, rule 13):           *)
(*                                                                         *)
(*   R24   Chord timing a phone works out stays on that phone until a      *)
(*         member saves it to the group's chart.                           *)
(*                                                                         *)
(* A timing has two parts: the beats of the chords, and the order the      *)
(* recording plays the sections in.  The one way the app gives a person    *)
(* to save any of it is the Song order sheet, which opens on the           *)
(* recording's order; no screen offers to save the beats, so in this spec  *)
(* they never leave the phone at all.                                      *)
(*                                                                         *)
(* It covers ChordTimer and ChordTimingMachine (ios/PraiseLineup/Listen),  *)
(* ChordFitOutcome (ios/Packages/ChordKit), what the song page reads and   *)
(* saves (SongContext, SongPageHooks, SongPageSheets and SongChartPane in  *)
(* ios/PraiseLineup/Screens/Song) and Store.saveSongOrder, with the sync   *)
(* that carries a saved chart to the group.                                *)
(*                                                                         *)
(* Left out: which songs are timed first, a timing asked again after a     *)
(* day, and how a chart is fitted (none of them moves a timing); who may   *)
(* change a group's song; and what the server does with a chart.  A save   *)
(* here may always replace the server's chart, although the app asks       *)
(* first, and refuses a Song order when the order changed after the sheet  *)
(* opened: that gives a timing more ways out, not fewer.                   *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS
    Phones,
    MaxEdits,      \* how many times people change the chart's words or chords, both phones together
    MaxTimings,    \* how many timings each phone works out
    WritesACopy    \* TRUE: the page writes a timing into a copy of the chart, for its timeline
                   \* only (as built); FALSE: into the chart the phone's library holds

VARIABLES
    server,   \* the group's chart: [words, timing], timing being the parts written into it
    lib,      \* per phone, the chart its library holds
    unsent,   \* per phone, whether its library's chart waits to be sent
    run,      \* per phone, the chart being timed, or NoChart
    kept,     \* per phone, the timing it holds and the chart that is for
    sheet,    \* per phone, the order part its open Song order sheet shows
    saved,    \* every part a person saved to the group's chart
    edits, timings

vars == <<server, lib, unsent, run, kept, sheet, saved, edits, timings>>

\* A part of the n-th timing phone p worked out.
Part(p, n, is) == [from |-> p, n |-> n, is |-> is]
Beats(parts)   == {t \in parts : t.is = "beats"}

Untimed(words) == [words |-> words, timing |-> {}]
NoChart        == [words |-> MaxEdits + 1, timing |-> {}]
NothingKept    == [chart |-> NoChart, parts |-> {}]

Init ==
    /\ server = Untimed(0)
    /\ lib = [p \in Phones |-> Untimed(0)]
    /\ unsent = [p \in Phones |-> FALSE]
    /\ run = [p \in Phones |-> NoChart]
    /\ kept = [p \in Phones |-> NothingKept]
    /\ sheet = [p \in Phones |-> {}]
    /\ saved = {}
    /\ edits = 0
    /\ timings = [p \in Phones |-> 0]

\* The timing a page shows: only one made for the chart as the library holds it now.
Shown(p) == IF kept[p].chart = lib[p] THEN kept[p].parts ELSE {}

(***************************************************************************)
(* The song shows, or is on the next lineup, and the phone starts timing.  *)
(***************************************************************************)
Want(p) ==
    /\ run[p] = NoChart /\ kept[p].chart # lib[p] /\ timings[p] < MaxTimings
    /\ run' = [run EXCEPT ![p] = lib[p]]
    /\ timings' = [timings EXCEPT ![p] = @ + 1]
    /\ UNCHANGED <<server, lib, unsent, kept, sheet, saved, edits>>

(***************************************************************************)
(* The services answered.  The chart may have changed meanwhile.  A chart  *)
(* that has an order is played in it, so only the beats are worked out.    *)
(***************************************************************************)
Timed(p) ==
    /\ run[p] # NoChart
    /\ LET n == timings[p]
           parts == {Part(p, n, "beats")}
                    \cup (IF run[p].timing \ Beats(run[p].timing) = {} THEN {Part(p, n, "order")} ELSE {})
       IN  /\ kept' = [kept EXCEPT ![p] = [chart |-> run[p], parts |-> parts]]
           /\ lib' = IF WritesACopy \/ lib[p] # run[p] THEN lib
                     ELSE [lib EXCEPT ![p].timing = @ \cup parts]
    /\ run' = [run EXCEPT ![p] = NoChart]
    /\ UNCHANGED <<server, unsent, sheet, saved, edits, timings>>

\* No lyrics, no match or no connection: nothing is kept.
NotTimed(p) ==
    /\ run[p] # NoChart
    /\ run' = [run EXCEPT ![p] = NoChart]
    /\ UNCHANGED <<server, lib, unsent, kept, sheet, saved, edits, timings>>

(***************************************************************************)
(* The Song order sheet: it opens on the recording's order, stays open     *)
(* while anything else happens, and only its Save writes.                  *)
(***************************************************************************)
OpenOrder(p) ==
    /\ sheet[p] = {}
    /\ sheet' = [sheet EXCEPT ![p] = Shown(p) \ Beats(Shown(p))]
    /\ sheet' # sheet
    /\ UNCHANGED <<server, lib, unsent, run, kept, saved, edits, timings>>

CloseOrder(p) ==
    /\ sheet[p] # {}
    /\ sheet' = [sheet EXCEPT ![p] = {}]
    /\ UNCHANGED <<server, lib, unsent, run, kept, saved, edits, timings>>

\* The order replaces the one the chart had.
SaveOrder(p) ==
    /\ sheet[p] # {}
    /\ lib' = [lib EXCEPT ![p].timing = Beats(@) \cup sheet[p]]
    /\ saved' = saved \cup sheet[p]
    /\ unsent' = [unsent EXCEPT ![p] = TRUE]
    /\ sheet' = [sheet EXCEPT ![p] = {}]
    /\ UNCHANGED <<server, run, kept, edits, timings>>

\* Edit chart, Edit as text or a tempo for the team: the library's chart is saved with the change.
Edit(p) ==
    /\ edits < MaxEdits
    /\ edits' = edits + 1
    /\ lib' = [lib EXCEPT ![p].words = edits + 1]
    /\ unsent' = [unsent EXCEPT ![p] = TRUE]
    /\ UNCHANGED <<server, run, kept, sheet, saved, timings>>

(***************************************************************************)
(* Sync.                                                                   *)
(***************************************************************************)
Send(p) ==
    /\ unsent[p]
    /\ server' = lib[p]
    /\ unsent' = [unsent EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<lib, run, kept, sheet, saved, edits, timings>>

\* A phone with nothing to send reads the group's chart; one that was asked may also take theirs.
Read(p) ==
    /\ lib' = [lib EXCEPT ![p] = server]
    /\ unsent' = [unsent EXCEPT ![p] = FALSE]
    /\ lib' # lib \/ unsent' # unsent
    /\ UNCHANGED <<server, run, kept, sheet, saved, edits, timings>>

\* Start over, or a sign-out that erases, and signing in again.
Erase(p) ==
    /\ kept[p] # NothingKept \/ run[p] # NoChart
    /\ run' = [run EXCEPT ![p] = NoChart]
    /\ kept' = [kept EXCEPT ![p] = NothingKept]
    /\ sheet' = [sheet EXCEPT ![p] = {}]
    /\ lib' = [lib EXCEPT ![p] = server]
    /\ unsent' = [unsent EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<server, saved, edits, timings>>

Next == \E p \in Phones :
    \/ Want(p) \/ Timed(p) \/ NotTimed(p)
    \/ OpenOrder(p) \/ CloseOrder(p) \/ SaveOrder(p) \/ Edit(p)
    \/ Send(p) \/ Read(p) \/ Erase(p)

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------

\* What is on its way out of phone p, held by the group or on another phone.
Outside(p) ==
    server.timing
    \cup (IF unsent[p] THEN lib[p].timing ELSE {})
    \cup UNION {lib[q].timing \cup kept[q].parts : q \in Phones \ {p}}

R24 == \A p \in Phones : \A t \in Outside(p) : t.from = p => t \in saved

\* The good outcome happens: an order one phone worked out and a person saved is on another phone.
NeverShared == \A p \in Phones : \A t \in lib[p].timing : t.from = p

=============================================================================
