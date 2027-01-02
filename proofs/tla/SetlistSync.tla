---------------------------- MODULE SetlistSync ----------------------------
(***************************************************************************)
(* One published date's setlist on two leaders' phones, a member's phone   *)
(* and the server: edits to the songs and to the script note, sets,        *)
(* tempos and keys saved for the team, Publish, ready marks and pulls.     *)
(* The link is saved and published just as the script note is.             *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md section 6.1 D and                *)
(* docs/TECH-SPEC.md section 6):                                           *)
(*                                                                         *)
(*   TeamReadsPublished  The team never reads a setlist edit before a      *)
(*                       leader publishes it.  An edit made while the      *)
(*                       leader's phone still says Publishing goes with    *)
(*                       that publish.                                     *)
(*   AtOnce              A tempo or a key saved for the team, and a change *)
(*                       to the sets of a published setlist, reach the     *)
(*                       team without a publish.                           *)
(*   PublishCarriesEdits An edit made while it says Publishing goes to the *)
(*                       team with that publish: no second tap is needed.  *)
(*   TeamSaveKeepsEdits  Saving a tempo, a key or the sets changes that    *)
(*                       value and takes back nobody's edit to the setlist.*)
(*                       A save sent again after a lost answer takes back  *)
(*                       nothing saved since.                              *)
(*   PhonesAgree         A phone with nothing left to send that has read   *)
(*                       the server since its last change shows the        *)
(*                       setlist, the tempo, the key and the badge the     *)
(*                       server's date has for that person.                *)
(*   PublishSettles      With a network, Publishing does not stay for ever.*)
(*                                                                         *)
(* It covers SetlistPhase.after (ios/Packages/Domain, Schedule.swift),     *)
(* Store.saveLineup, Store.updateDate, Store.saveTeamTempo,                *)
(* Store.setLineupKey, SyncEngine.sendLineup, sendSunday and send,         *)
(* SavedState.dateChange, applyChanges, takeSetlist and hasPendingSunday,  *)
(* Outbox.after, UnansweredSave.after, and the server's side as TECH-SPEC  *)
(* section 6 states it.                                                    *)
(*                                                                         *)
(* Two leaders' edits to one setlist at once: the last save wins (PRD 6.6  *)
(* rule 21), and a publish shows the team whatever the server holds then.  *)
(* A publish sent again is the one that went before, so an edit made since *)
(* waits for a publish of its own.                                         *)
(*                                                                         *)
(* Taking out the last song is an edit to the songs like any other: here   *)
(* the songs are the number of the change they come from, not a list.      *)
(*                                                                         *)
(* Left out: the date's own first save, which FirstSave has; a save the    *)
(* server refuses, which SetlistRefused has; a refused publish; a setlist  *)
(* never published; which set a song is in; the day, time, place and parts.*)
(*                                                                         *)
(* A leader who is out of the group is a phone with no network here: what  *)
(* waits there keeps its key and goes once they are back.  The replays hold*)
(* it on the app (proofs/cases/R4.txt, proofs/cases/app/random-orders.txt).*)
(***************************************************************************)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
    Leaders, Members,  \* the phones
    MaxEdits,          \* how many times a leader changes the songs
    MaxNotes,          \* how many times a leader changes the script note
    MaxSets,           \* how many times a leader changes the sets
    MaxTempos,         \* how many times a leader saves a tempo for the team
    MaxKeys,           \* how many times a leader saves a key for the team
    MaxReady,          \* how many times a person taps Ready
    MaxDrops,          \* how many requests lose their answer
    TempoGoesAlone,    \* TRUE: a tempo a leader saves is sent as a tempo, not with the whole setlist (as built)
    KeyGoesAlone,      \* TRUE: a key a leader saves is sent as a key, not with the whole setlist (as built)
    WordsGoAlone,      \* TRUE: a date's save carries only the words edited on that phone, the sets before the note (as built)
    PublishFollows,    \* TRUE: an edit made while Publishing asks for a publish behind itself (as built)
    SkipKeepsPlace,    \* TRUE: a pull that skipped the date is asked for again (as built)
    EditLeavesBadge,   \* TRUE: an edit to a published setlist leaves it Edited (as built)
    KnowsRepeat        \* TRUE: a save sent again changes nothing once the server took it, and is answered with the date it holds
                       \* (the app as built, on a server that reads its key); FALSE: it is taken as a new save

People == Leaders \cup Members

VARIABLES
    server,    \* [has, is, team]: is "published" or "edited"; team is what members read while an edit waits
    made,      \* how many changes of each kind were made, ready marks and lost answers among them
    copy,      \* per phone: the date it shows, each part as the number of the change it comes from
    phase,     \* per phone: its badge
    unsent,    \* per phone: the date's own words, the note and the sets, that were edited there and that the server has not taken
    behind,    \* per phone: TRUE when the server's date changed after its last pull read it
    queue,     \* per phone: the waiting changes, in order
    wire,      \* per phone: the one request on its way, or its answer
    kept,      \* per phone: the save whose answer was lost, which goes again as it was; first in the queue, so never a second one
    \* What only the rules read:
    changed,   \* per phone: its leader edited the setlist or tapped Publish since it last sent the songs
    published, \* [songs, note]: the versions a leader published
    undone,    \* TRUE once a saved tempo, key or sets took a teammate's edit back, or a save sent again changed the date
    owed       \* per phone: the changes made there that the team must read without another tap and does not yet; 0 for none

vars == <<server, made, copy, phase, unsent, behind, queue, wire, kept, changed, published, undone, owed>>

Kinds == {"songs", "note", "sets", "tempo", "key"}
Start == [k \in Kinds |-> 0]
\* known: the server took this save before its answer was lost.  theirs: of the tempo and key a setlist sent again carried, those the server
\* holds another of by now.
Idle  == [is |-> "idle", op |-> "none", words |-> {}, mine |-> {}, copy |-> Start, keep |-> FALSE, alone |-> FALSE,
          pub |-> "published", known |-> FALSE, theirs |-> {}]

\* A date with these words taken from another copy of it.
With(has, words, from) == [k \in Kinds |-> IF k \in words THEN from[k] ELSE has[k]]
TeamReads(s) == IF s.is = "published" THEN s.has ELSE s.team

Init ==
    /\ server = [has |-> Start, is |-> "published", team |-> Start]
    /\ made = [k \in Kinds \cup {"ready", "drop"} |-> 0]
    /\ copy = [p \in People |-> Start]
    /\ phase = [p \in People |-> "published"]
    /\ unsent = [p \in People |-> {}]
    /\ behind = [p \in People |-> FALSE]
    /\ queue = [p \in People |-> <<>>] /\ wire = [p \in People |-> Idle] /\ kept = [p \in People |-> Idle]
    /\ changed = [p \in People |-> FALSE]
    /\ published = [songs |-> {0}, note |-> {0}] /\ undone = FALSE
    /\ owed = [p \in People |-> Start]

Waits(p, op) == \E i \in 1..Len(queue[p]) : queue[p][i] = op
Without(q, op) == SelectSeq(q, LAMBDA other : other # op)
\* The same change queued twice stays one entry, in its first place.
Add(q, op) == IF \E i \in 1..Len(q) : q[i] = op THEN q ELSE Append(q, op)
\* A publish goes behind every other change, so one already waiting gives up its earlier place.
AddLast(q, op) == Append(Without(q, op), op)
\* The server has taken no publish the phone has not heard of, or one waits.
Publishing(p) == Waits(p, "publish") \/ wire[p].op = "publish"
\* A change queued again is a new save.  The queue names the date alone, so one of its own is new only once every word was edited again.
Asked(p, ops) == IF kept[p].op \in ops THEN [kept EXCEPT ![p] = Idle] ELSE kept
Unedited(request, now) == {k \in request.words : now[k] = request.copy[k]}

(***************************************************************************)
(* The people.                                                             *)
(***************************************************************************)
AfterEdit(ph) == IF ph = "published" /\ EditLeavesBadge THEN "editWaiting" ELSE ph
AfterPublish(ph) == IF ph = "editWaiting" THEN "publishingEdit" ELSE ph

Edit(p, kind, most) ==
    LET n == made[kind] + 1
        follows == PublishFollows /\ Publishing(p)
        q == Add(Add(queue[p], "date"), "lineup")
    IN  /\ p \in Leaders /\ n <= most
        /\ made' = [made EXCEPT ![kind] = n]
        /\ copy' = [copy EXCEPT ![p][kind] = n]
        /\ phase' = [phase EXCEPT ![p] = AfterEdit(@)]
        /\ unsent' = [unsent EXCEPT ![p] = IF kind = "note" THEN @ \cup {"note"} ELSE @]
        /\ queue' = [queue EXCEPT ![p] = IF follows THEN AddLast(q, "publish") ELSE q]
        /\ kept' = Asked(p, {"lineup"} \cup IF follows THEN {"publish"} ELSE {})
        /\ changed' = [changed EXCEPT ![p] = TRUE]
        /\ IF phase[p] = "publishingEdit"
           THEN /\ published' = [published EXCEPT ![kind] = @ \cup {n}]
                /\ owed' = [owed EXCEPT ![p][kind] = n]
           ELSE UNCHANGED <<published, owed>>
        /\ UNCHANGED <<server, behind, wire, undone>>

Publish(p) ==
    /\ p \in Leaders /\ phase[p] = "editWaiting"
    /\ phase' = [phase EXCEPT ![p] = AfterPublish(@)]
    /\ queue' = [queue EXCEPT ![p] = AddLast(Add(Add(@, "date"), "lineup"), "publish")]
    /\ kept' = Asked(p, {"lineup", "publish"})
    \* Every song goes, as the leader sees them; the note only when it was edited here, so another leader's newer one stays.
    /\ changed' = [changed EXCEPT ![p] = TRUE]
    /\ owed' = [owed EXCEPT ![p].songs = copy[p].songs,
                   ![p].note = IF "note" \in unsent[p] \/ server.has.note = copy[p].note THEN copy[p].note ELSE 0]
    /\ UNCHANGED <<server, made, copy, unsent, behind, wire, published, undone>>

\* A tempo or a key saved for the team.
Save(p, kind, most, alone) ==
    /\ p \in Leaders /\ made[kind] < most
    /\ made' = [made EXCEPT ![kind] = @ + 1]
    /\ copy' = [copy EXCEPT ![p][kind] = made[kind] + 1]
    /\ queue' = [queue EXCEPT ![p] = Add(@, IF alone THEN kind ELSE "lineup")]
    /\ kept' = Asked(p, {IF alone THEN kind ELSE "lineup"})
    /\ owed' = [owed EXCEPT ![p][kind] = made[kind] + 1]
    /\ UNCHANGED <<server, phase, unsent, behind, wire, changed, published, undone>>

SaveSets(p) ==
    /\ p \in Leaders /\ made.sets < MaxSets
    /\ made' = [made EXCEPT !.sets = @ + 1]
    /\ copy' = [copy EXCEPT ![p].sets = made.sets + 1]
    /\ unsent' = [unsent EXCEPT ![p] = @ \cup {"sets"}]
    /\ queue' = [queue EXCEPT ![p] = Add(@, "date")]
    /\ owed' = IF phase[p] = "editWaiting" /\ owed[p].sets = 0 THEN owed ELSE [owed EXCEPT ![p].sets = made.sets + 1]
    /\ UNCHANGED <<server, phase, behind, wire, kept, changed, published, undone>>

Ready(p) ==
    /\ made.ready < MaxReady
    /\ made' = [made EXCEPT !.ready = @ + 1]
    /\ queue' = [queue EXCEPT ![p] = Add(@, "ready")]
    /\ UNCHANGED <<server, copy, phase, unsent, behind, wire, kept, changed, published, undone, owed>>

(***************************************************************************)
(* The outbox.  The songs' save sends the date's sets first, when they     *)
(* were changed there, since a song may be in one the server has not heard *)
(* of.  A save whose answer was lost goes before either, as it was.        *)
(***************************************************************************)
SendNew(p) ==
    LET op == Head(queue[p])
        words == IF ~WordsGoAlone THEN IF op = "date" THEN {"note", "sets"} ELSE {}
                 ELSE IF op \notin {"date", "lineup"} THEN {}
                 ELSE IF "sets" \in unsent[p] THEN {"sets"}
                 ELSE IF op = "date" THEN unsent[p] ELSE {}
        sends == IF words # {} THEN "date" ELSE op
        carries == IF sends = "lineup" THEN {"songs", "tempo", "key"} ELSE words \cup ({sends} \cap Kinds)
        request == [Idle EXCEPT !.is = "sent", !.op = sends, !.words = words, !.mine = words \cap unsent[p], !.copy = With(Start, carries, copy[p]),
                       !.keep = (sends = "lineup" /\ phase[p] = "published"), !.alone = (sends = "lineup" /\ ~changed[p])]
        last == op # "date" \/ ~WordsGoAlone \/ unsent[p] \subseteq words
    IN  /\ queue' = [queue EXCEPT ![p] = IF words # {} /\ (op = "lineup" \/ ~last) THEN @ ELSE Tail(@)]
        \* A date with no word to send is done without a request.
        /\ wire' = IF op = "date" /\ words = {} THEN wire ELSE [wire EXCEPT ![p] = request]
        /\ changed' = IF sends = "lineup" THEN [changed EXCEPT ![p] = FALSE] ELSE changed

SendAgain(p) ==
    LET last == kept[p].op # "date" \/ unsent[p] \subseteq Unedited(kept[p], copy[p])
    IN  /\ queue' = [queue EXCEPT ![p] = IF last THEN Tail(@) ELSE @]
        /\ wire' = [wire EXCEPT ![p] = kept[p]]
        /\ changed' = IF kept[p].op = "lineup" THEN [changed EXCEPT ![p] = FALSE] ELSE changed

Send(p) ==
    /\ queue[p] # <<>> /\ wire[p].is = "idle"
    /\ IF kept[p].is = "idle" \/ (kept[p].op = "date" /\ Unedited(kept[p], copy[p]) = {}) THEN SendNew(p) ELSE SendAgain(p)
    /\ kept' = [kept EXCEPT ![p] = Idle]
    /\ UNCHANGED <<server, made, copy, phase, unsent, behind, published, undone, owed>>

\* The server with these parts of the date replaced.  An edit the team may not read yet leaves it the copy from before.
Takes(has, edit) ==
    LET waits == edit /\ has # server.has
    IN  [server EXCEPT !.has = has, !.is = IF waits THEN "edited" ELSE @,
            !.team = IF waits /\ server.is = "published" THEN server.has ELSE @]

\* What the team still has to read of phone q's changes once the server has taken this request of phone p's.
StillOwed(q, p, next) == [k \in Kinds |->
    LET n == owed[q][k] IN
    IF \/ TeamReads(next)[k] = n
       \* A later save of another leader's took its place.
       \/ q # p /\ server.has[k] = n /\ next.has[k] # n
       \* An edit of somebody's waits, and the sets wait with it.
       \/ q = p /\ k = "sets" /\ k \in wire[p].words /\ server.is = "edited" /\ phase[p] # "publishingEdit"
    THEN 0 ELSE n]

ServerTakes(p) ==
    LET w == wire[p]
        next ==
            CASE KnowsRepeat /\ w.known -> server
              [] w.op = "lineup" -> Takes(With(server.has, {"songs", "tempo", "key"}, w.copy), ~w.keep)
              [] w.op = "date" -> LET has == With(server.has, w.words, w.copy) IN Takes(has, has.note # server.has.note)
              [] w.op = "publish" -> [server EXCEPT !.is = "published", !.team = Start]
              \* The copy the team reads while an edit waits takes the tempo or the key too.
              [] w.op \in {"tempo", "key"} ->
                   [server EXCEPT !.has[w.op] = w.copy[w.op],
                       !.team = IF server.is = "edited" THEN [@ EXCEPT ![w.op] = w.copy[w.op]] ELSE @]
              \* A ready mark is a row of its own: the date does not count as changed.
              [] OTHER -> server
    IN  /\ w.is = "sent"
        \* A setlist sent again is answered with the songs the server holds by now.
        /\ wire' = [wire EXCEPT ![p].is = "taken", ![p].copy.songs = IF w.op = "lineup" THEN next.has.songs ELSE @,
                        ![p].theirs = IF w.op = "lineup" THEN {k \in {"tempo", "key"} : next.has[k] # w.copy[k]} ELSE {}]
        /\ server' = next
        /\ published' = IF w.op = "publish" /\ ~w.known THEN [k \in {"songs", "note"} |-> published[k] \cup {server.has[k]}] ELSE published
        /\ undone' = \/ undone
                     \/ w.op = "lineup" /\ w.alone /\ next.has.songs # server.has.songs
                     \/ \E k \in w.words \ w.mine : next.has[k] # server.has[k]
                     \/ w.known /\ next.has # server.has
        /\ owed' = [q \in People |-> StillOwed(q, p, next)]
        /\ behind' = IF w.op = "ready" \/ (KnowsRepeat /\ w.known) THEN behind ELSE [q \in People |-> TRUE]
        /\ UNCHANGED <<made, copy, phase, unsent, queue, kept, changed>>

Hear(p) ==
    LET w == wire[p] IN
    /\ w.is = "taken"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ phase' = IF w.op = "publish" THEN [phase EXCEPT ![p] = IF Waits(p, "publish") THEN "publishingEdit" ELSE "published"] ELSE phase
    \* A word edited again since it went is still to be sent.
    /\ unsent' = [unsent EXCEPT ![p] = @ \ Unedited(w, copy[p])]
    \* The songs another leader saved since are what the next change here is made on, and a tempo or key that waits to say once more what went
    \* with the songs gives way to theirs.
    /\ copy' = IF w.op = "lineup" /\ ~Waits(p, "lineup") THEN [copy EXCEPT ![p].songs = w.copy.songs] ELSE copy
    /\ queue' = IF Waits(p, "lineup") THEN queue
                ELSE [queue EXCEPT ![p] = SelectSeq(@, LAMBDA op : ~(op \in w.theirs /\ copy[p][op] = w.copy[op]))]
    /\ UNCHANGED <<server, made, behind, kept, changed, published, undone, owed>>

LoseAnswer(p) ==
    /\ wire[p].is \in {"sent", "taken"} /\ made.drop < MaxDrops
    /\ made' = [made EXCEPT !.drop = @ + 1]
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ queue' = [queue EXCEPT ![p] =
                    IF wire[p].op = "publish" /\ Waits(p, "publish") THEN @ ELSE <<wire[p].op>> \o Without(@, wire[p].op)]
    /\ changed' = [changed EXCEPT ![p] = @ \/ (wire[p].op = "lineup" /\ ~wire[p].alone)]
    \* Queued again while it was on its way, it is a new save.  A ready mark is the person's own, and goes as new.
    /\ kept' = IF wire[p].op = "ready" \/ (wire[p].op # "date" /\ Waits(p, wire[p].op)) THEN kept
               ELSE [kept EXCEPT ![p] = [wire[p] EXCEPT !.is = "sent", !.known = @ \/ wire[p].is = "taken"]]
    /\ UNCHANGED <<server, copy, phase, unsent, behind, published, undone, owed>>

(***************************************************************************)
(* A pull: the date as it reads for that person, skipped while a change to *)
(* it still waits.                                                         *)
(***************************************************************************)
Reads(p) == IF p \in Members THEN TeamReads(server) ELSE server.has

Pull(p) ==
    /\ wire[p].is = "idle" /\ queue[p] = <<>> /\ behind[p]
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "pulled", !.copy = Reads(p),
                    !.pub = IF p \in Members THEN "published" ELSE server.is]]
    /\ behind' = [behind EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<server, made, copy, phase, unsent, queue, kept, changed, published, undone, owed>>

HearPull(p) ==
    LET w == wire[p] IN
    /\ w.is = "pulled"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ IF queue[p] # <<>>
       THEN /\ behind' = [behind EXCEPT ![p] = @ \/ SkipKeepsPlace]
            /\ UNCHANGED <<copy, phase>>
       ELSE /\ behind' = behind
            /\ copy' = [copy EXCEPT ![p] = w.copy]
            /\ phase' = [phase EXCEPT ![p] = IF w.pub = "published" THEN "published"
                             ELSE IF @ = "publishingEdit" THEN @ ELSE "editWaiting"]
    /\ UNCHANGED <<server, made, unsent, queue, kept, changed, published, undone, owed>>

Next == \E p \in People :
    \/ Edit(p, "songs", MaxEdits) \/ Edit(p, "note", MaxNotes) \/ Publish(p) \/ SaveSets(p)
    \/ Save(p, "tempo", MaxTempos, TempoGoesAlone) \/ Save(p, "key", MaxKeys, KeyGoesAlone) \/ Ready(p)
    \/ Send(p) \/ ServerTakes(p) \/ Hear(p) \/ LoseAnswer(p) \/ Pull(p) \/ HearPull(p)

Fairness == \A p \in People :
    WF_vars(Send(p)) /\ WF_vars(ServerTakes(p)) /\ WF_vars(Hear(p)) /\ WF_vars(HearPull(p))

Spec == Init /\ [][Next]_vars /\ Fairness
\* For the break check of PublishSettles: nothing says the network ever answers.
SpecNoNetwork == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ server.is \in {"published", "edited"} /\ server.has \in [Kinds -> Nat]
    /\ \A p \in People :
        /\ phase[p] \in {"published", "editWaiting", "publishingEdit"} /\ Len(queue[p]) <= 6
        /\ unsent[p] \subseteq {"note", "sets"} /\ (unsent[p] # {} => Waits(p, "date") \/ wire[p].op = "date")
        /\ kept[p].is # "idle" => wire[p].is \in {"idle", "pulled"} /\ Head(queue[p]) = kept[p].op

TeamReadsPublished == \A k \in {"songs", "note"} : TeamReads(server)[k] \in published[k]

\* The change is still on its way, or the team reads it.
Going(p, op) == Waits(p, op) \/ (wire[p].is = "sent" /\ wire[p].op = op)
AtOnce == \A p \in Leaders :
    /\ \A k \in {"tempo", "key"} : owed[p][k] # 0 => Going(p, k)
    /\ owed[p].sets # 0 => Going(p, "date") \/ Going(p, "lineup") \/ Publishing(p)

Quiet(p) == queue[p] = <<>> /\ wire[p].is = "idle"

PublishCarriesEdits == \A p \in Leaders : Quiet(p) => owed[p].songs = 0 /\ owed[p].note = 0

\* Build plan rule R4 (docs/ARCHITECTURE.md, "Rules to prove").
R4 == TeamReadsPublished /\ AtOnce /\ PublishCarriesEdits

TeamSaveKeepsEdits == ~undone

PhonesAgree ==
    \A p \in People : Quiet(p) /\ ~behind[p] =>
        /\ copy[p] = Reads(p)
        /\ p \in Leaders => phase[p] = IF server.is = "published" THEN "published" ELSE "editWaiting"

PublishSettles == \A p \in Leaders : phase[p] = "publishingEdit" ~> phase[p] # "publishingEdit"

(***************************************************************************)
(* The good outcome can happen: everything the settings let change is      *)
(* changed and published, and every phone reads all of it.                 *)
(***************************************************************************)
NotAllUpToDate ==
    ~(/\ \A p \in People : Quiet(p) /\ ~behind[p] /\ phase[p] = "published" /\ copy[p] = server.has
      /\ server.has = [songs |-> MaxEdits, note |-> MaxNotes, sets |-> MaxSets, tempo |-> MaxTempos, key |-> MaxKeys]
      /\ made.ready = MaxReady)
=============================================================================
