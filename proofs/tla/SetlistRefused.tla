-------------------------- MODULE SetlistRefused --------------------------
(***************************************************************************)
(* SetlistSync with one thing more: the server refuses a save.  A leader's *)
(* edit may take a song out, and a save that still names that song's place *)
(* in the setlist is refused whole; the server may also refuse the songs   *)
(* or the script note for a reason of its own.                             *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md section 6.6 rules 20 and 21, and *)
(* build plan rule R4), beside those of SetlistSync:                       *)
(*                                                                         *)
(*   EditReachesServer   A leader's edit to the songs reaches the server,  *)
(*                       also when another leader has just taken a song    *)
(*                       out.  Only a save the server refuses for a reason *)
(*                       of its own, or a second time running, is dropped, *)
(*                       and Settings says so.                             *)
(*   PublishCarriesEdits No publish goes on behind an edit the server      *)
(*                       refused, as if the team had it.                   *)
(*   PublishSettles      A publish taken back stops saying Publishing.     *)
(*                                                                         *)
(* It covers what SetlistSync covers, and SyncEngine.sendLineup,           *)
(* readPlaces and sendSunday, Store.refuseSending, dateRefused and         *)
(* holdPublish, SavedState.takeSongPlaces, and the server's refusal as     *)
(* docs/TECH-SPEC.md section 6 states it.                                  *)
(*                                                                         *)
(* The phone hears the refusal and reads the date in one step here.  What  *)
(* another leader does between the two comes before that step.             *)
(*                                                                         *)
(* Left out, beside what SetlistSync leaves out: which songs a setlist     *)
(* holds, so a leader who takes out the same song as another is refused    *)
(* here and not by the server; a song deleted from the library, which      *)
(* counts as a reason of the server's own; refused sets, tempos, keys and  *)
(* ready marks; and a note or a part on a removed song or person.          *)
(***************************************************************************)
EXTENDS SetlistSync

CONSTANTS
    MaxRefusals,     \* how many saves the server refuses for a reason of its own
    SendsAgain,      \* TRUE: a save refused over a removed song goes once more, with the places the server has (as built)
    HoldsPublish,    \* TRUE: a refused edit takes back the publish waiting behind it (as built)
    HeldSaysEdited   \* TRUE: a publish taken back leaves the setlist Edited (as built)

VARIABLES
    removals,  \* the changes to the songs, by number, that took one out
    gone,      \* the server's: the removals it has taken, whose places it no longer knows
    knows,     \* per phone: the removals its setlist has
    says,      \* per phone: the removals the setlist on its way has, there or back
    second,    \* per phone: the songs' next save is the second try
    refusals,  \* how many saves the server refused for a reason of its own
    unheard    \* per phone: its leader's last edit to the songs while the server has not taken it; 0 for none

refusing == <<removals, gone, knows, says, second, refusals, unheard>>
all == <<vars, refusing>>

InitRefused ==
    /\ Init
    /\ removals = {} /\ gone = {} /\ refusals = 0
    /\ knows = [p \in People |-> {}] /\ says = [p \in People |-> {}]
    /\ second = [p \in People |-> FALSE] /\ unheard = [p \in People |-> 0]

\* The server refuses no save it took before.
New(p) == ~(KnowsRepeat /\ wire[p].known)
SongsGo(p) == wire[p].is = "sent" /\ wire[p].op = "lineup"
NamesRemoved(p) == SongsGo(p) /\ New(p) /\ ~(gone \subseteq says[p])
Edited(p) == made'.songs # made.songs /\ copy'[p].songs = made'.songs
Taken(p) == SongsGo(p) /\ wire'[p].is = "taken"

\* A step of SetlistSync, with what it does to the places.  Read after the step itself, which says what is primed.
Places ==
    /\ \A p \in People : ~(NamesRemoved(p) /\ Taken(p))
    /\ removals' \in IF made'.songs = made.songs THEN {removals} ELSE {removals, removals \cup {made'.songs}}
    /\ gone' = gone \cup UNION {says[p] : p \in {q \in People : Taken(q) /\ New(q)}}
    /\ knows' = [p \in People |->
           IF Edited(p) THEN knows[p] \cup (removals' \ removals)
           ELSE IF wire[p].is = "pulled" /\ wire'[p].is = "idle" /\ queue[p] = <<>> THEN says[p]
           \* The answer to a setlist that went holds what the server does, unless an edit made since waits.
           ELSE IF wire[p].is = "taken" /\ wire'[p].is = "idle" /\ wire[p].op = "lineup" /\ made'.drop = made.drop /\ ~Waits(p, "lineup")
           THEN says[p] ELSE knows[p]]
    /\ says' = [p \in People |->
           IF Taken(p) THEN gone'
           ELSE IF wire[p].is # "idle" THEN says[p]
           ELSE CASE wire'[p].is = "sent" -> knows[p] [] wire'[p].is = "pulled" -> gone [] OTHER -> says[p]]
    /\ second' = [p \in People |->
           IF Taken(p) \/ (made'.drop # made.drop /\ wire'[p] # wire[p]) THEN FALSE ELSE second[p]]
    /\ unheard' = [p \in People |->
           IF Edited(p) THEN made'.songs ELSE IF Taken(p) /\ wire[p].copy.songs = unheard[p] THEN 0 ELSE unheard[p]]
    /\ UNCHANGED refusals

\* The phone reads the date and the setlist goes again as its leader has it: a song another leader took out goes back in, in a place of its own.
GoesAgain(p) ==
    /\ NamesRemoved(p) /\ SendsAgain /\ ~second[p]
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ queue' = [queue EXCEPT ![p] = <<"lineup">> \o Without(@, "lineup")]
    /\ changed' = [changed EXCEPT ![p] = @ \/ ~wire[p].alone]
    /\ knows' = [knows EXCEPT ![p] = @ \cup gone]
    /\ second' = [second EXCEPT ![p] = TRUE]
    /\ UNCHANGED <<server, made, copy, phase, unsent, behind, kept, published, undone, owed, removals, gone, says, refusals, unheard>>

\* The phone drops what the server refused, and takes back the publish that waited to show it, unless the leader edited it again since: that
\* edit still goes, and the publish behind it.
Drops(p) ==
    LET w == wire[p]
        newer == IF w.op = "lineup" THEN Waits(p, "lineup") ELSE copy[p].note # w.copy.note
        holds == HoldsPublish /\ ~newer /\ Waits(p, "publish")
    IN  /\ wire' = [wire EXCEPT ![p] = Idle]
        /\ queue' = [queue EXCEPT ![p] = IF holds THEN Without(@, "publish") ELSE @]
        /\ phase' = [phase EXCEPT ![p] = IF holds /\ HeldSaysEdited /\ @ = "publishingEdit" THEN "editWaiting" ELSE @]
        /\ unsent' = [unsent EXCEPT ![p] = {k \in @ : k \notin w.words \/ copy[p][k] # w.copy[k]}]
        \* After a refusal the next read asks for everything.
        /\ behind' = [behind EXCEPT ![p] = TRUE]
        \* The setlist waits as Edited, so nothing of it is promised to the team; sets the server took wait with it.
        /\ owed' = [owed EXCEPT ![p] = [k \in Kinds |->
               IF holds /\ (k \in {"songs", "note"} \/ (k = "sets" /\ server.has.sets = @.sets)) THEN 0 ELSE @[k]]]
        /\ second' = [second EXCEPT ![p] = FALSE]
        /\ UNCHANGED <<server, made, copy, kept, changed, published, undone, removals, gone, knows, says>>

\* Refused over a removed song with no try left.
Fails(p) ==
    /\ NamesRemoved(p) /\ (second[p] \/ ~SendsAgain)
    /\ Drops(p)
    /\ unheard' = [unheard EXCEPT ![p] = IF second[p] /\ @ = wire[p].copy.songs THEN 0 ELSE @]
    /\ UNCHANGED refusals

ServerRefuses(p) ==
    /\ refusals < MaxRefusals /\ refusals' = refusals + 1
    /\ New(p) /\ (SongsGo(p) \/ (wire[p].is = "sent" /\ "note" \in wire[p].words))
    /\ Drops(p)
    /\ unheard' = [unheard EXCEPT ![p] = IF SongsGo(p) /\ @ = wire[p].copy.songs THEN 0 ELSE @]

NextRefused == (Next /\ Places) \/ \E p \in People : GoesAgain(p) \/ Fails(p) \/ ServerRefuses(p)

FairnessRefused == \A p \in People :
    /\ WF_all(Send(p) /\ Places) /\ WF_all(ServerTakes(p) /\ Places) /\ WF_all(Hear(p) /\ Places) /\ WF_all(HearPull(p) /\ Places)
    /\ WF_all(GoesAgain(p)) /\ WF_all(Fails(p))

SpecRefused == InitRefused /\ [][NextRefused]_all /\ FairnessRefused

EditReachesServer == \A p \in Leaders : Quiet(p) => unheard[p] = 0

\* The good outcome can happen: a save refused over a removed song went again, and the team reads it with that leader's one publish.
NotPublishedOverRemoval ==
    ~(/\ gone # {} /\ gone = removals /\ made.songs = MaxEdits /\ refusals = 0 /\ MaxEdits \notin removals
      /\ server.is = "published" /\ server.has.songs = MaxEdits /\ server.has.note = MaxNotes
      /\ \A p \in People : Quiet(p) /\ ~behind[p] /\ phase[p] = "published" /\ copy[p] = server.has /\ knows[p] = gone)
=============================================================================
