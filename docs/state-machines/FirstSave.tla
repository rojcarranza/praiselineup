----------------------------- MODULE FirstSave -----------------------------
(***************************************************************************)
(* A new song, date or church event made on a phone, from its first save   *)
(* to the server until it is saved, edited or deleted, across lost         *)
(* answers and the app being closed.                                       *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, Sync; the comments on     *)
(* FirstSave and Store.deleteGroupEvent):                                  *)
(*                                                                         *)
(*   MadeOnce         A new song, date or event is made once on the        *)
(*                    server, however often its first save is sent.        *)
(*   LastWordsReach   What the person typed last is what the phone shows   *)
(*                    and what the server holds once nothing waits.        *)
(*   DeleteReaches    One deleted on the phone is gone from the server     *)
(*                    once nothing waits.                                  *)
(*   OthersKept       A phone whose person typed nothing after the first   *)
(*                    save left never takes back what another leader       *)
(*                    changed.  A date holds this for each of its words    *)
(*                    apart: its note, link, time, kind, place and sets.   *)
(*   SavesSettle      With the network there, everything waiting is sent.  *)
(*                                                                         *)
(* It covers FirstSave and SyncState.firstSave, SyncEngine.sendSong,       *)
(* sendSunday and sendEvent, Store.updateGroupEvent, applyEventSaved,      *)
(* saveLineup, changeDate, applyDateSaved, deleteGroupEvent and            *)
(* removeService, and the server's key for a first save (clientID).        *)
(*                                                                         *)
(* The spec follows one of a date's words, such as its script note.  The   *)
(* app sends a date whole, so an edit to anything else on it (EditBeside)  *)
(* sends this word too.                                                    *)
(*                                                                         *)
(* Left out: a refusal; another leader changing a new song, whose version  *)
(* the server checks (SongSync); two leaders who change different words of *)
(* one event, which goes whole, so the last save wins; posts, which nobody *)
(* can edit.                                                               *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    MaxEdits, MaxDrops, MaxCloses,
    MaxOthers,     \* how often another leader changes what the server holds
    MaxBesides,    \* how often something else on the same date is edited here
    SendsKey,      \* TRUE: a first save carries a key, and the server answers a repeat with what it already has
    ChecksAnswer,  \* TRUE: an answer that differs from the words on the phone queues the phone's words again
    NotesEdit,     \* TRUE: only when they were edited here after the first save left.  As built this is TRUE for
                   \* church events and dates and FALSE for songs
    AdoptsAnswer,  \* TRUE: words not edited here since the first save left become the answer's.  As built this is TRUE
                   \* for dates only
    DeleteFollows  \* TRUE: a delete waits for a first save that may have reached the server

VARIABLES
    words,     \* the phone's copy: which words it holds, 0 once deleted or never made
    typed,     \* how many words were typed so far; the newest number is the last typed
    known,     \* the server copy the phone's thing goes by, 0 while it has only its own id
    started,   \* a first save left this phone and was not answered
    leaving,   \* the words kept for a first save that a delete waits for, 0 for none
    edited,    \* the phone's note that the words changed after a first save left
    beside,    \* the same note for something else on the date
    save, del, \* a save and a delete waiting in the queue
    req,       \* the request on its way: [is, kind, words, copy]
    copies,    \* the server's copies made so far, each the words it holds, 0 once deleted
    others,    \* how many changes another leader made; each holds words of its own, numbered after the phone's
    atFirst,   \* how many words were typed when a first save first left, 0 before
    besides,   \* how many edits something else on the date had
    told,      \* the words the answer to the first save held, 0 before
    tookBack,  \* the phone's words replaced another leader's, with nothing typed since the first save left
    made, drops, closes

phone == <<words, typed, known, started, leaving, edited, beside>>
queue == <<save, del>>
server == <<copies, made>>
history == <<others, atFirst, besides, told, tookBack>>
limits == <<drops, closes>>
vars == <<phone, queue, req, server, history, limits>>

MaxCopies == MaxDrops + MaxCloses + 1
NoReq == [is |-> "none", kind |-> "none", words |-> 0, copy |-> 0]
IsOthers(w) == w > MaxEdits + 1

Init ==
    /\ words = 0 /\ typed = 0 /\ known = 0 /\ started = FALSE /\ leaving = 0 /\ edited = FALSE /\ beside = FALSE
    /\ save = FALSE /\ del = FALSE /\ req = NoReq
    /\ copies = [c \in 1..MaxCopies |-> 0] /\ made = 0 /\ drops = 0 /\ closes = 0
    /\ others = 0 /\ atFirst = 0 /\ besides = 0 /\ told = 0 /\ tookBack = FALSE

Make ==
    /\ typed = 0
    /\ typed' = 1 /\ words' = 1 /\ save' = TRUE
    /\ UNCHANGED <<known, started, leaving, edited, beside, del, req, server, history, limits>>

Edit ==
    /\ words # 0 /\ typed <= MaxEdits
    /\ typed' = typed + 1 /\ words' = typed + 1 /\ save' = TRUE
    /\ edited' = (edited \/ (started /\ known = 0))
    /\ UNCHANGED <<known, started, leaving, beside, del, req, server, history, limits>>

\* Something else on the same date is edited here, and the date goes whole.
EditBeside ==
    /\ words # 0 /\ besides < MaxBesides
    /\ besides' = besides + 1 /\ save' = TRUE
    /\ beside' = (beside \/ (started /\ known = 0))
    /\ UNCHANGED <<words, typed, known, started, leaving, edited, del, req, server, others, atFirst, told, tookBack, limits>>

\* One the server never heard of is only dropped.
Delete ==
    /\ words # 0
    /\ words' = 0
    /\ IF known = 0 /\ ~(DeleteFollows /\ started)
       THEN save' = FALSE /\ UNCHANGED <<leaving, del>>
       ELSE /\ del' = TRUE
            /\ leaving' = IF known = 0 THEN words ELSE 0
            /\ save' = (known = 0 /\ (save \/ req.kind # "save"))
    /\ UNCHANGED <<typed, known, started, edited, beside, req, server, history, limits>>

\* Another leader has the new thing from the server, and changes it there.
OtherEdit ==
    /\ others < MaxOthers
    /\ \E c \in 1..MaxCopies : copies[c] # 0 /\ copies' = [copies EXCEPT ![c] = MaxEdits + 2 + others]
    /\ others' = others + 1
    /\ UNCHANGED <<phone, queue, req, made, atFirst, besides, told, tookBack, limits>>

(***************************************************************************)
(* The queue: one request at a time, a save before the delete behind it.   *)
(***************************************************************************)
SendSave ==
    /\ save /\ req.is = "none"
    /\ save' = FALSE /\ started' = (started \/ known = 0)
    /\ req' = [is |-> "sent", kind |-> "save", words |-> IF words # 0 THEN words ELSE leaving, copy |-> known]
    /\ atFirst' = IF atFirst = 0 THEN typed ELSE atFirst
    /\ UNCHANGED <<words, typed, known, leaving, edited, beside, del, server, others, besides, told, tookBack, limits>>

SendDelete ==
    /\ del /\ ~save /\ req.is = "none" /\ known # 0
    /\ del' = FALSE
    /\ req' = [is |-> "sent", kind |-> "delete", words |-> 0, copy |-> known]
    /\ UNCHANGED <<phone, save, server, history, limits>>

\* Another leader's change that comes after the answer meets an ordinary save of the date, where the last save wins, so with an edit
\* beside it only what the answer held counts as taken back.  A save with no words (0) is one waiting for a thing deleted meanwhile:
\* the app sends nothing for it, and the delete behind it is the person's own.
TakesBack(old) ==
    req.kind = "save" /\ IsOthers(old) /\ req.words \notin {0, old} /\ typed = atFirst /\ (besides = 0 \/ old = told)

ServerTakes ==
    /\ req.is = "sent"
    /\ IF req.copy # 0
       THEN /\ copies' = [copies EXCEPT ![req.copy] = req.words]
            /\ req' = [req EXCEPT !.is = "answered"] /\ UNCHANGED made
            /\ tookBack' = (tookBack \/ TakesBack(copies[req.copy]))
       ELSE IF SendsKey /\ made > 0
       THEN req' = [req EXCEPT !.is = "answered", !.copy = 1, !.words = copies[1]] /\ UNCHANGED <<server, tookBack>>
       ELSE /\ made' = made + 1 /\ copies' = [copies EXCEPT ![made + 1] = req.words]
            /\ req' = [req EXCEPT !.is = "answered", !.copy = made + 1] /\ UNCHANGED tookBack
    /\ UNCHANGED <<phone, queue, others, atFirst, besides, told, limits>>

Hear ==
    /\ req.is = "answered"
    /\ req' = NoReq
    /\ IF req.kind = "save" /\ known = 0
       THEN /\ known' = req.copy /\ started' = FALSE /\ leaving' = 0 /\ edited' = FALSE /\ beside' = FALSE
            /\ told' = req.words
            /\ words' = IF AdoptsAnswer /\ ~edited /\ words # 0 THEN req.words ELSE words
            /\ save' = (save \/ (words # 0 /\ (beside \/ (ChecksAnswer /\ (NotesEdit => edited) /\ words # req.words))))
       ELSE UNCHANGED <<words, known, started, leaving, edited, beside, told, save>>
    /\ UNCHANGED <<typed, del, server, others, atFirst, besides, tookBack, limits>>

\* No network, or the app is closed: the change goes back to the front of the queue.
Requeue ==
    /\ req' = NoReq
    /\ IF req.kind = "save" THEN save' = TRUE /\ UNCHANGED del ELSE del' = TRUE /\ UNCHANGED save
    /\ UNCHANGED <<phone, server, history>>

LoseAnswer == req.is # "none" /\ drops < MaxDrops /\ drops' = drops + 1 /\ UNCHANGED closes /\ Requeue

CloseApp == req.is # "none" /\ closes < MaxCloses /\ closes' = closes + 1 /\ UNCHANGED drops /\ Requeue

\* The pull after the queue: the server's copy stands where nothing of this phone waits.
Pull ==
    /\ known # 0 /\ words # 0 /\ ~save /\ ~del /\ req.is = "none" /\ words # copies[known]
    /\ words' = copies[known]
    /\ UNCHANGED <<typed, known, started, leaving, edited, beside, queue, req, server, history, limits>>

Next ==
    \/ Make \/ Edit \/ EditBeside \/ Delete \/ OtherEdit \/ SendSave \/ SendDelete \/ ServerTakes \/ Hear \/ LoseAnswer \/ CloseApp \/ Pull

Fair == WF_vars(SendSave) /\ WF_vars(SendDelete) /\ WF_vars(ServerTakes) /\ WF_vars(Hear)

Spec == Init /\ [][Next]_vars /\ Fair

SpecNoNetwork == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ typed \in 0..(MaxEdits + 1) /\ (words \in 0..typed \/ IsOthers(words))
    /\ known \in 0..MaxCopies /\ made \in 0..MaxCopies

Live == {c \in 1..MaxCopies : copies[c] # 0}

Nothing == ~save /\ ~del /\ req.is = "none"

MadeOnce == made <= 1

\* Two leaders who change one thing: the last save wins, so this rule is about a thing only this phone changed.
LastWordsReach == words # 0 /\ others = 0 => words = typed /\ (Nothing => \E c \in Live : copies[c] = typed)

DeleteReaches == typed # 0 /\ words = 0 /\ Nothing => Live = {}

OthersKept == ~tookBack

SavesSettle == []<>(typed # 0 => Nothing)

(***************************************************************************)
(* The good outcome can happen: made, edited after a lost answer, saved.   *)
(***************************************************************************)
NotSavedAfterLoss == ~(drops = 1 /\ typed = 2 /\ words = 2 /\ Nothing /\ known # 0 /\ copies[known] = 2)
=============================================================================
