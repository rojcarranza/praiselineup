---------------------------- MODULE SetlistSync ----------------------------
(***************************************************************************)
(* One published date's setlist on two leaders' phones, a member's phone   *)
(* and the server: edits, tempos and keys saved for the team, Publish,     *)
(* ready marks and pulls.                                                  *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md section 6.1 D and                *)
(* docs/TECH-SPEC.md section 6):                                           *)
(*                                                                         *)
(*   TeamReadsPublished  The team never reads a setlist edit before a      *)
(*                       leader publishes it.  An edit made while the      *)
(*                       leader's phone still says Publishing goes with    *)
(*                       that publish.                                     *)
(*   TeamSaveKeepsEdits  Saving a tempo or a key for the team changes that *)
(*                       value and takes back nobody's edit to the setlist.*)
(*   PhonesAgree         A phone with nothing left to send that has read   *)
(*                       the server since its last change shows the        *)
(*                       setlist, the tempo, the key and the badge the     *)
(*                       server's date has for that person.                *)
(*   PublishSettles      With a network, Publishing does not stay for ever.*)
(*                                                                         *)
(* It covers SetlistPhase.after (ios/Packages/Domain, Schedule.swift),     *)
(* Store.saveLineup, Store.saveTeamTempo, Store.setLineupKey,             *)
(* SyncEngine.sendLineup and send,                                        *)
(* SavedState.applyChanges and hasPendingSunday, Outbox.after, and the     *)
(* server's side as TECH-SPEC section 6 states it.                         *)
(*                                                                         *)
(* Left out: what the documents do not settle, two leaders' edits to one   *)
(* setlist at once (the last save wins); a stale list the server refuses;  *)
(* a refused publish; the date, parts, script note and link.               *)
(***************************************************************************)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
    Leaders, Members,  \* the phones
    MaxEdits,          \* how many times a leader changes the songs
    MaxTempos,         \* how many times a leader saves a tempo for the team
    MaxKeys,           \* how many times a leader saves a key for the team
    MaxReady,          \* how many times a person taps Ready
    MaxDrops,          \* how many requests lose their answer
    TempoGoesAlone,    \* TRUE: a tempo a leader saves is sent as a tempo, not with the whole setlist (as built)
    KeyGoesAlone,      \* TRUE: a key a leader saves is sent as a key, not with the whole setlist (as built)
    SkipKeepsPlace,    \* TRUE: a pull that skipped the date is asked for again (as built)
    EditLeavesBadge    \* TRUE: an edit to a published setlist leaves it Edited (as built)

People == Leaders \cup Members

VARIABLES
    server,    \* [songs, tempo, key, is, team, rev]: is "published" or "edited"; team is what members read while an edit waits
    edits, tempos, keys, readies, drops,
    songsOn, tempoOn, keyOn, phase,  \* per phone: its copy of the date
    since,                 \* per phone: the server change its last pull read up to
    queue,                 \* per phone: the waiting changes, in order
    wire,                  \* per phone: the one request on its way, or its answer
    \* What only the rules read:
    changed,   \* per phone: its leader changed the songs or tapped Publish since it last sent the setlist
    published, \* the setlists a leader published
    undone     \* TRUE once a saved tempo or key took a teammate's edit back

vars == <<server, edits, tempos, keys, readies, drops, songsOn, tempoOn, keyOn, phase, since, queue, wire,
          changed, published, undone>>

Nothing == [songs |-> 0, tempo |-> 0, key |-> 0]
Idle    == [is |-> "idle", op |-> "none", songs |-> 0, tempo |-> 0, key |-> 0, keep |-> FALSE, alone |-> FALSE,
            pub |-> "published", rev |-> 0]

Rows(s) == [songs |-> s.songs, tempo |-> s.tempo, key |-> s.key]
TeamReads(s) == IF s.is = "published" THEN Rows(s) ELSE s.team

Init ==
    /\ server = [songs |-> 1, tempo |-> 0, key |-> 0, is |-> "published", team |-> Nothing, rev |-> 1]
    /\ edits = 1 /\ tempos = 0 /\ keys = 0 /\ readies = 0 /\ drops = 0
    /\ songsOn = [p \in People |-> 1] /\ tempoOn = [p \in People |-> 0]
    /\ keyOn = [p \in People |-> 0]
    /\ phase = [p \in People |-> "published"]
    /\ since = [p \in People |-> 1]
    /\ queue = [p \in People |-> <<>>] /\ wire = [p \in People |-> Idle]
    /\ changed = [p \in People |-> FALSE]
    /\ published = {1} /\ undone = FALSE

Waits(p, op) == \E i \in 1..Len(queue[p]) : queue[p][i] = op
\* The same change queued twice stays one entry, in its first place.
Add(q, op) == IF \E i \in 1..Len(q) : q[i] = op THEN q ELSE Append(q, op)

(***************************************************************************)
(* The people.                                                             *)
(***************************************************************************)
AfterEdit(ph) == IF ph = "published" /\ EditLeavesBadge THEN "editWaiting" ELSE ph
AfterPublish(ph) == IF ph = "editWaiting" THEN "publishingEdit" ELSE ph

Edit(p) ==
    /\ p \in Leaders /\ edits < MaxEdits
    /\ edits' = edits + 1
    /\ songsOn' = [songsOn EXCEPT ![p] = edits + 1]
    /\ phase' = [phase EXCEPT ![p] = AfterEdit(@)]
    /\ queue' = [queue EXCEPT ![p] = Add(@, "lineup")]
    /\ changed' = [changed EXCEPT ![p] = TRUE]
    /\ published' = IF phase[p] = "publishingEdit" THEN published \cup {edits + 1} ELSE published
    /\ UNCHANGED <<server, tempos, keys, readies, drops, tempoOn, keyOn, since, wire, undone>>

Publish(p) ==
    /\ p \in Leaders /\ phase[p] = "editWaiting"
    /\ phase' = [phase EXCEPT ![p] = AfterPublish(@)]
    /\ queue' = [queue EXCEPT ![p] = Add(Add(@, "lineup"), "publish")]
    /\ changed' = [changed EXCEPT ![p] = TRUE]   \* the whole setlist goes, as the leader sees it
    /\ UNCHANGED <<server, edits, tempos, keys, readies, drops, songsOn, tempoOn, keyOn, since, wire, published, undone>>

SaveTempo(p) ==
    /\ p \in Leaders /\ tempos < MaxTempos
    /\ tempos' = tempos + 1
    /\ tempoOn' = [tempoOn EXCEPT ![p] = tempos + 1]
    /\ queue' = [queue EXCEPT ![p] = Add(@, IF TempoGoesAlone THEN "tempo" ELSE "lineup")]
    /\ UNCHANGED <<server, edits, keys, readies, drops, songsOn, keyOn, phase, since, wire, changed, published, undone>>

SaveKey(p) ==
    /\ p \in Leaders /\ keys < MaxKeys
    /\ keys' = keys + 1
    /\ keyOn' = [keyOn EXCEPT ![p] = keys + 1]
    /\ queue' = [queue EXCEPT ![p] = Add(@, IF KeyGoesAlone THEN "key" ELSE "lineup")]
    /\ UNCHANGED <<server, edits, tempos, readies, drops, songsOn, tempoOn, phase, since, wire,
                   changed, published, undone>>

Ready(p) ==
    /\ readies < MaxReady
    /\ readies' = readies + 1
    /\ queue' = [queue EXCEPT ![p] = Add(@, "ready")]
    /\ UNCHANGED <<server, edits, tempos, keys, drops, songsOn, tempoOn, keyOn, phase, since, wire, changed, published, undone>>

(***************************************************************************)
(* The outbox.                                                             *)
(***************************************************************************)
Send(p) ==
    /\ queue[p] # <<>> /\ wire[p].is = "idle"
    /\ queue' = [queue EXCEPT ![p] = Tail(@)]
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "sent", !.op = Head(queue[p]), !.songs = songsOn[p],
                    !.tempo = tempoOn[p], !.key = keyOn[p], !.keep = (phase[p] = "published"), !.alone = ~changed[p]]]
    /\ changed' = IF Head(queue[p]) = "lineup" THEN [changed EXCEPT ![p] = FALSE] ELSE changed
    /\ UNCHANGED <<server, edits, tempos, keys, readies, drops, songsOn, tempoOn, keyOn, phase, since, published, undone>>

ServerTakes(p) ==
    LET w == wire[p]
        same == w.songs = server.songs /\ w.tempo = server.tempo /\ w.key = server.key
    IN  /\ w.is = "sent"
        /\ wire' = [wire EXCEPT ![p].is = "taken"]
        /\ CASE w.op = "lineup" ->
                  /\ server' = [server EXCEPT !.songs = w.songs, !.tempo = w.tempo, !.key = w.key, !.rev = @ + 1,
                         !.is = IF @ = "published" /\ ~same /\ ~w.keep THEN "edited" ELSE @,
                         !.team = IF server.is = "published" /\ ~same /\ ~w.keep THEN TeamReads(server) ELSE @]
                  /\ undone' = (undone \/ (w.alone /\ w.songs # server.songs))
                  /\ published' = published
             [] w.op = "publish" ->
                  /\ server' = [server EXCEPT !.is = "published", !.team = Nothing, !.rev = @ + 1]
                  /\ published' = published \cup {server.songs}
                  /\ undone' = undone
             [] w.op = "tempo" ->
                  \* The copy the team reads while an edit waits takes the tempo too.
                  /\ server' = [server EXCEPT !.tempo = w.tempo, !.rev = @ + 1,
                         !.team = IF server.is = "edited" THEN [@ EXCEPT !.tempo = w.tempo] ELSE @]
                  /\ UNCHANGED <<published, undone>>
             [] w.op = "key" ->
                  \* As the tempo does.
                  /\ server' = [server EXCEPT !.key = w.key, !.rev = @ + 1,
                         !.team = IF server.is = "edited" THEN [@ EXCEPT !.key = w.key] ELSE @]
                  /\ UNCHANGED <<published, undone>>
             \* A ready mark is a row of its own: the date does not count as changed.
             [] OTHER -> UNCHANGED <<server, published, undone>>
        /\ UNCHANGED <<edits, tempos, keys, readies, drops, songsOn, tempoOn, keyOn, phase, since, queue, changed>>

Hear(p) ==
    /\ wire[p].is = "taken"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ phase' = IF wire[p].op = "publish" THEN [phase EXCEPT ![p] = "published"] ELSE phase
    /\ UNCHANGED <<server, edits, tempos, keys, readies, drops, songsOn, tempoOn, keyOn, since, queue, changed, published, undone>>

LoseAnswer(p) ==
    /\ wire[p].is \in {"sent", "taken"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ queue' = [queue EXCEPT ![p] = <<wire[p].op>> \o SelectSeq(@, LAMBDA op : op # wire[p].op)]
    /\ changed' = [changed EXCEPT ![p] = @ \/ (wire[p].op = "lineup" /\ ~wire[p].alone)]
    /\ UNCHANGED <<server, edits, tempos, keys, readies, songsOn, tempoOn, keyOn, phase, since, published, undone>>

(***************************************************************************)
(* A pull: the date as it reads for that person, skipped while a change to *)
(* it still waits.                                                         *)
(***************************************************************************)
Reads(p) == IF p \in Members THEN TeamReads(server) ELSE Rows(server)

Pull(p) ==
    /\ wire[p].is = "idle" /\ queue[p] = <<>> /\ since[p] < server.rev
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "pulled", !.songs = Reads(p).songs, !.tempo = Reads(p).tempo, !.key = Reads(p).key,
                    !.pub = IF p \in Members THEN "published" ELSE server.is, !.rev = server.rev]]
    /\ UNCHANGED <<server, edits, tempos, keys, readies, drops, songsOn, tempoOn, keyOn, phase, since, queue, changed, published, undone>>

HearPull(p) ==
    LET w == wire[p] IN
    /\ w.is = "pulled"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ IF queue[p] # <<>>
       THEN /\ since' = IF SkipKeepsPlace THEN since ELSE [since EXCEPT ![p] = w.rev]
            /\ UNCHANGED <<songsOn, tempoOn, keyOn, phase>>
       ELSE /\ since' = [since EXCEPT ![p] = w.rev]
            /\ songsOn' = [songsOn EXCEPT ![p] = w.songs]
            /\ tempoOn' = [tempoOn EXCEPT ![p] = w.tempo]
            /\ keyOn' = [keyOn EXCEPT ![p] = w.key]
            /\ phase' = [phase EXCEPT ![p] = IF w.pub = "published" THEN "published"
                             ELSE IF @ = "publishingEdit" THEN @ ELSE "editWaiting"]
    /\ UNCHANGED <<server, edits, tempos, keys, readies, drops, queue, changed, published, undone>>

Next == \E p \in People :
    \/ Edit(p) \/ Publish(p) \/ SaveTempo(p) \/ SaveKey(p) \/ Ready(p)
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
    /\ server.is \in {"published", "edited"} /\ server.songs \in 1..MaxEdits
    /\ \A p \in People : phase[p] \in {"published", "editWaiting", "publishingEdit"} /\ Len(queue[p]) <= 5

TeamReadsPublished == TeamReads(server).songs \in published

TeamSaveKeepsEdits == ~undone

Quiet(p) == queue[p] = <<>> /\ wire[p].is = "idle"

PhonesAgree ==
    \A p \in People : Quiet(p) /\ since[p] = server.rev =>
        /\ songsOn[p] = Reads(p).songs /\ tempoOn[p] = Reads(p).tempo /\ keyOn[p] = Reads(p).key
        /\ p \in Leaders => phase[p] = IF server.is = "published" THEN "published" ELSE "editWaiting"

PublishSettles == \A p \in Leaders : phase[p] = "publishingEdit" ~> phase[p] # "publishingEdit"

(***************************************************************************)
(* The good outcome can happen: one leader edits and publishes, the other  *)
(* saves a tempo and a key, and every phone reads all three.               *)
(***************************************************************************)
NotAllUpToDate ==
    ~(/\ \A p \in People : Quiet(p) /\ since[p] = server.rev /\ phase[p] = "published" /\ songsOn[p] = 2 /\ tempoOn[p] = 1 /\ keyOn[p] = 1
      /\ readies = 1)
=============================================================================
