------------------------------ MODULE SongSync ------------------------------
(***************************************************************************)
(* One group song on several leaders' phones and on the server: edits,     *)
(* sends whose answer is lost, pulls, and "your version or theirs".        *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md section 6):                *)
(*                                                                         *)
(*   LastWordsStay       The last words a leader saved stay the song on    *)
(*                       their phone, waiting to go, or stand in the       *)
(*                       question, until the server has them, the leader   *)
(*                       lets them go, or the server refuses them and the  *)
(*                       app says so.  The phone's list of saved versions  *)
(*                       does not count: nothing sends a leader there.     *)
(*   AskHoldsLastWords   "Your version" in the question is the last thing   *)
(*                       the leader saved.                                 *)
(*   NoUnseenOverwrite   A save never replaces a teammate's version that   *)
(*                       the leader who saved was not shown.               *)
(*   AsksAboutOthers     "Your version or theirs" is asked only when       *)
(*                       somebody else saved theirs.                       *)
(*   PhonesAgree         A phone with nothing left to send or answer that  *)
(*                       has read the server since its last change shows   *)
(*                       the server's song.                                *)
(*   EditsSettle         With a network and an answered question, a saved  *)
(*                       edit does not wait for ever.                      *)
(*                                                                         *)
(* It covers Outbox.after, SongConflict.after, SyncEngine.sync and         *)
(* sendSong, SavedState.applySaved, takeOwnSave, recordConflict, resolve   *)
(* and applyChanges and Store.saveFromEditor (ios/PraiseLineup/Sync),      *)
(* Store.saveEdited and saveChart (ios/PraiseLineup/Store) and the song    *)
(* editor's Save (Screens/Library/SongEditorScreen.swift).                 *)
(*                                                                         *)
(* Left out: a song's first save, marks and ink, which other machines      *)
(* hold; a request that reaches the server after its phone already sent    *)
(* the next one; the song a "Bring mine back" makes, which is a new song.  *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Leaders,           \* the leaders' phones
    MaxEdits,          \* how many edits are saved in one behaviour, all phones together
    MaxDrops,          \* how many requests lose their answer (no network, or the app is closed)
    MayDelete,         \* TRUE: a leader may delete the song
    KeepsNewerEdit,    \* TRUE: an answer never replaces words saved while the send was on its way (as built)
    EditorAsks,        \* TRUE: the song editor's Save asks when the song changed since it opened (as built)
    KnowsOwnSave,      \* TRUE: a refusal that holds this phone's own earlier save is taken as saved (as built)
    RereadsAll         \* TRUE: after a refusal the next pull reads the whole group (as built)

Edits == 1..MaxEdits
Texts == 0..MaxEdits   \* 0: the words the song starts with

VARIABLES
    server,    \* [ver, text, gone, rev]: rev counts every change, a delete too
    edits,     \* how many edits were saved so far
    by,        \* who saved each edit ("nobody" before)
    drops,     \* how many answers were lost so far
    lib,       \* per phone: the words its library shows
    base,      \* per phone: the server version those words are a change on
    here,      \* per phone: whether the library holds the song
    since,     \* per phone: the server change its last pull read up to
    waiting,   \* per phone: a save of the song waits in the outbox
    wire,      \* per phone: the one request on its way, or its answer
    ask,       \* per phone: the question
    editor,    \* per phone: the open editor, with the words and version it opened on
    \* What only the rules read:
    last,      \* per phone: the last edit its leader saved that is not settled, 0 for none
    unheard,   \* per phone: the edits it sent without hearing an answer
    shown,     \* per edit: the texts it was built on, or was picked over
    unseen     \* TRUE once a save replaced a teammate's version its leader was not shown

vars == <<server, edits, by, drops, lib, base, here, since, waiting, wire, ask, editor,
          last, unheard, shown, unseen>>

\* ver is the version a save is built on, then the version its answer holds; theirs is a 409's copy.
Idle     == [is |-> "idle", text |-> 0, ver |-> 0, theirs |-> 0, gone |-> FALSE, rev |-> 0]
NoAsk    == [open |-> FALSE, mine |-> 0, theirs |-> 0, ver |-> 0, gone |-> FALSE]
NoEditor == [open |-> FALSE, text |-> 0, ver |-> 0]

Init ==
    /\ server = [ver |-> 1, text |-> 0, gone |-> FALSE, rev |-> 1]
    /\ edits = 0 /\ drops = 0
    /\ by = [e \in Edits |-> "nobody"]
    /\ lib = [p \in Leaders |-> 0]
    /\ base = [p \in Leaders |-> 1]
    /\ here = [p \in Leaders |-> TRUE]
    /\ since = [p \in Leaders |-> 1]
    /\ waiting = [p \in Leaders |-> FALSE]
    /\ wire = [p \in Leaders |-> Idle]
    /\ ask = [p \in Leaders |-> NoAsk]
    /\ editor = [p \in Leaders |-> NoEditor]
    /\ last = [p \in Leaders |-> 0]
    /\ unheard = [p \in Leaders |-> {}]
    /\ shown = [e \in Edits |-> {}]
    /\ unseen = FALSE

(***************************************************************************)
(* The person.  The question is an alert, so nothing is edited under it.   *)
(***************************************************************************)
OpenEditor(p) ==
    /\ here[p] /\ ~ask[p].open /\ ~editor[p].open /\ edits < MaxEdits
    /\ editor' = [editor EXCEPT ![p] = [open |-> TRUE, text |-> lib[p], ver |-> base[p]]]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, wire, ask,
                   last, unheard, shown, unseen>>

\* A text and every text it was built on.
Behind(t) == IF t = 0 THEN {0} ELSE {t} \cup shown[t]

\* Save.  A song removed meanwhile is saved as a new song (SongEditorSession), so that is no move here.
Save(p) ==
    LET e == edits + 1
        moved == lib[p] # editor[p].text
    IN  /\ editor[p].open /\ here[p] /\ ~ask[p].open /\ edits < MaxEdits
        /\ edits' = e
        /\ by' = [by EXCEPT ![e] = p]
        /\ last' = [last EXCEPT ![p] = e]
        /\ shown' = [shown EXCEPT ![e] = Behind(editor[p].text)]
        /\ editor' = [editor EXCEPT ![p] = NoEditor]
        /\ IF EditorAsks /\ moved
           THEN \* Store.askWhoseChart: the question a 409 asks, before anything is sent.
                /\ ask' = [ask EXCEPT ![p] = [open |-> TRUE, mine |-> e, theirs |-> lib[p],
                                              ver |-> base[p], gone |-> FALSE]]
                /\ UNCHANGED <<lib, waiting>>
           ELSE /\ lib' = [lib EXCEPT ![p] = e]
                /\ waiting' = [waiting EXCEPT ![p] = TRUE]
                /\ UNCHANGED ask
        /\ UNCHANGED <<server, drops, base, here, since, wire, unheard, unseen>>

UseMine(p) ==
    /\ ask[p].open
    /\ ask' = [ask EXCEPT ![p] = NoAsk]
    /\ IF ask[p].gone
       THEN \* Bring mine back: a new song, out of this spec.
            /\ last' = [last EXCEPT ![p] = 0]
            /\ UNCHANGED <<lib, base, waiting, shown>>
       ELSE /\ lib' = [lib EXCEPT ![p] = ask[p].mine]
            /\ base' = [base EXCEPT ![p] = ask[p].ver]
            /\ waiting' = [waiting EXCEPT ![p] = TRUE]
            /\ last' = [last EXCEPT ![p] = ask[p].mine]
            /\ shown' = [shown EXCEPT ![ask[p].mine] = @ \cup Behind(ask[p].theirs)]
    /\ UNCHANGED <<server, edits, by, drops, here, since, wire, editor, unheard, unseen>>

\* Keep theirs lets my version go.  Words saved after it, which the question does not hold, are not let go.
KeepTheirs(p) ==
    /\ ask[p].open
    /\ ask' = [ask EXCEPT ![p] = NoAsk]
    /\ last' = [last EXCEPT ![p] = IF @ = ask[p].mine THEN 0 ELSE @]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, wire, editor,
                   unheard, shown, unseen>>

\* A leader deletes the song on some other phone, at once.
Delete ==
    /\ MayDelete /\ ~server.gone
    /\ server' = [server EXCEPT !.gone = TRUE, !.rev = @ + 1]
    /\ UNCHANGED <<edits, by, drops, lib, base, here, since, waiting, wire, ask, editor,
                   last, unheard, shown, unseen>>

(***************************************************************************)
(* The outbox and its one request at a time.                               *)
(***************************************************************************)
Send(p) ==
    /\ waiting[p] /\ wire[p].is = "idle" /\ here[p]
    /\ waiting' = [waiting EXCEPT ![p] = FALSE]
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "put", !.text = lib[p], !.ver = base[p]]]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, ask, editor,
                   last, unheard, shown, unseen>>

\* What the server makes of a save: the version it was built on must be the one it holds.
Stores(p) == ~server.gone /\ wire[p].ver = server.ver

ServerAfter(p) ==
    IF Stores(p)
    THEN [server EXCEPT !.ver = @ + 1, !.rev = @ + 1, !.text = wire[p].text]
    ELSE server

\* A save replaces what its leader was not shown when the replaced words are a teammate's.
Replaces(p) ==
    /\ Stores(p)
    /\ server.text # 0 => by[server.text] # p
    /\ server.text # wire[p].text
    /\ wire[p].text = 0 \/ server.text \notin shown[wire[p].text]

Settle(p) ==
    IF Stores(p) THEN [last EXCEPT ![p] = IF @ = wire[p].text THEN 0 ELSE @] ELSE last

ServerTakes(p) ==
    /\ wire[p].is = "put"
    /\ server' = ServerAfter(p)
    /\ last' = Settle(p)
    /\ unseen' = (unseen \/ Replaces(p))
    /\ wire' = [wire EXCEPT ![p] =
         IF server.gone THEN [@ EXCEPT !.is = "missing"]
         ELSE IF Stores(p) THEN [@ EXCEPT !.is = "saved", !.ver = server.ver + 1]
         ELSE [@ EXCEPT !.is = "stale", !.ver = server.ver, !.theirs = server.text]]
    /\ UNCHANGED <<edits, by, drops, lib, base, here, since, waiting, ask, editor,
                   unheard, shown>>

\* The answer never comes: no network, or the app is closed.  The save goes back to the front of
\* the queue, whether the server took it (ServerTakes came first) or not.
LoseAnswer(p) ==
    /\ wire[p].is \in {"put", "saved", "stale", "missing"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ waiting' = [waiting EXCEPT ![p] = TRUE]
    /\ unheard' = [unheard EXCEPT ![p] = @ \cup {wire[p].text}]
    /\ \E closed \in BOOLEAN :
         editor' = IF closed THEN [editor EXCEPT ![p] = NoEditor] ELSE editor
    /\ UNCHANGED <<server, edits, by, lib, base, here, since, ask, last, shown, unseen>>

\* 200: the phone takes the server's copy, or only its version when a newer save waits (SavedState.applySaved).
HearSaved(p) ==
    /\ wire[p].is = "saved"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ base' = [base EXCEPT ![p] = wire[p].ver]
    /\ lib' = IF KeepsNewerEdit /\ waiting[p] THEN lib ELSE [lib EXCEPT ![p] = wire[p].text]
    /\ unheard' = [unheard EXCEPT ![p] = {}]
    /\ UNCHANGED <<server, edits, by, drops, here, since, waiting, ask, editor,
                   last, shown, unseen>>

\* 409: the question, with the server's copy in the answer (SavedState.recordConflict), unless that copy is this
\* phone's own save whose answer was lost (SavedState.takeOwnSave).
HearStale(p) ==
    /\ wire[p].is = "stale"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ base' = [base EXCEPT ![p] = wire[p].ver]
    /\ unheard' = [unheard EXCEPT ![p] = {}]
    /\ IF KnowsOwnSave /\ wire[p].theirs \in unheard[p]
       THEN \* The server holds what this phone sent before: words saved since go as a change on it.
            /\ waiting' = [waiting EXCEPT ![p] = lib[p] # wire[p].theirs]
            /\ last' = [last EXCEPT ![p] = IF @ = wire[p].theirs THEN 0 ELSE @]
            /\ UNCHANGED <<lib, ask>>
       ELSE LET mine == IF KeepsNewerEdit THEN lib[p] ELSE wire[p].text
            IN  /\ ask' = [ask EXCEPT ![p] = [open |-> TRUE, mine |-> mine, theirs |-> wire[p].theirs,
                                              ver |-> wire[p].ver, gone |-> FALSE]]
                /\ lib' = [lib EXCEPT ![p] = wire[p].theirs]
                /\ waiting' = IF KeepsNewerEdit THEN [waiting EXCEPT ![p] = FALSE] ELSE waiting
                /\ last' = last
    /\ UNCHANGED <<server, edits, by, drops, here, since, editor, shown, unseen>>

\* 404: the change is dropped, Settings says so, and the next pull reads the whole group.
HearMissing(p) ==
    /\ wire[p].is = "missing"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ since' = IF RereadsAll THEN [since EXCEPT ![p] = 0] ELSE since
    /\ last' = [last EXCEPT ![p] = IF @ = wire[p].text THEN 0 ELSE @]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, waiting, ask, editor,
                   unheard, shown, unseen>>

(***************************************************************************)
(* A pull reads what changed since the last one.  It runs in the same      *)
(* round as the sends, so never beside one.                                *)
(***************************************************************************)
Pull(p) ==
    /\ wire[p].is = "idle" /\ since[p] < server.rev
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "pulled", !.text = server.text, !.ver = server.ver,
                                             !.gone = server.gone, !.rev = server.rev]]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, ask, editor,
                   last, unheard, shown, unseen>>

HearPull(p) ==
    /\ wire[p].is = "pulled"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ since' = [since EXCEPT ![p] = wire[p].rev]
    /\ unheard' = IF waiting[p] THEN unheard ELSE [unheard EXCEPT ![p] = {}]
    /\ IF waiting[p]
       THEN UNCHANGED <<lib, base, here, ask>>   \* a change still waiting wins
       ELSE IF wire[p].gone
       THEN /\ here' = [here EXCEPT ![p] = FALSE]
            /\ ask' = [ask EXCEPT ![p].gone = @ \/ ask[p].open]
            /\ UNCHANGED <<lib, base>>
       ELSE /\ lib' = [lib EXCEPT ![p] = wire[p].text]
            /\ base' = [base EXCEPT ![p] = wire[p].ver]
            /\ UNCHANGED <<here, ask>>
    /\ UNCHANGED <<server, edits, by, drops, waiting, editor, last, shown, unseen>>

Next ==
    \/ Delete
    \/ \E p \in Leaders :
         \/ OpenEditor(p) \/ Save(p) \/ UseMine(p) \/ KeepTheirs(p)
         \/ Send(p) \/ ServerTakes(p) \/ LoseAnswer(p)
         \/ HearSaved(p) \/ HearStale(p) \/ HearMissing(p)
         \/ Pull(p) \/ HearPull(p)

\* The network answers in the end, the queue is sent in the end and the person answers the question.
Fairness ==
    \A p \in Leaders :
        /\ WF_vars(Send(p)) /\ WF_vars(ServerTakes(p))
        /\ WF_vars(HearSaved(p) \/ HearStale(p) \/ HearMissing(p) \/ HearPull(p))
        /\ WF_vars(UseMine(p) \/ KeepTheirs(p))
        /\ WF_vars(Pull(p))

Spec == Init /\ [][Next]_vars /\ Fairness

\* For the break check of EditsSettle: nothing says the network ever answers.
SpecNoNetwork == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ server.ver \in 1..(MaxEdits * 3 + 1) /\ server.text \in Texts
    /\ \A p \in Leaders :
         /\ lib[p] \in Texts /\ last[p] \in Texts
         /\ wire[p].is \in {"idle", "put", "saved", "stale", "missing", "pulled"}

LastWordsStay ==
    \A p \in Leaders : last[p] # 0 =>
        \/ lib[p] = last[p] /\ (waiting[p] \/ wire[p].is \in {"put", "saved", "stale", "missing"})
        \/ ask[p].open /\ ask[p].mine = last[p]

AskHoldsLastWords == \A p \in Leaders : ask[p].open => last[p] \in {0, ask[p].mine}

NoUnseenOverwrite == ~unseen

AsksAboutOthers ==
    \A p \in Leaders : ask[p].open => ask[p].theirs = 0 \/ by[ask[p].theirs] # p

Quiet(p) == wire[p].is = "idle" /\ ~waiting[p] /\ ~ask[p].open

PhonesAgree ==
    \A p \in Leaders : Quiet(p) /\ since[p] = server.rev =>
        IF server.gone THEN ~here[p] ELSE lib[p] = server.text /\ base[p] = server.ver

EditsSettle == \A p \in Leaders : waiting[p] ~> ~waiting[p]

(***************************************************************************)
(* The good outcomes can happen: each run that names one of these expects  *)
(* the checker to reach it.                                                *)
(***************************************************************************)
\* Both leaders saved, one was asked and picked mine, and every phone shows it.
NotBothSettled ==
    ~(/\ \A p \in Leaders : Quiet(p) /\ since[p] = server.rev
      /\ server.text # 0 /\ Cardinality(shown[server.text]) = 2
      /\ \E e \in Edits : by[e] \notin {"nobody", by[server.text]})
=============================================================================
