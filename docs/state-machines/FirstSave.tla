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
(*   SavesSettle      With the network there, everything waiting is sent.  *)
(*                                                                         *)
(* It covers FirstSave and SyncState.firstSave, SyncEngine.sendSong,       *)
(* sendSunday and sendEvent, Store.deleteGroupEvent and removeService, and *)
(* the server's key for a first save (clientID).                           *)
(*                                                                         *)
(* Left out: a refusal; another phone changing the same thing, which       *)
(* SongSync and SetlistSync cover; posts, which nobody can edit.           *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    MaxEdits, MaxDrops, MaxCloses,
    SendsKey,      \* TRUE: a first save carries a key, and the server answers a repeat with what it already has
    ChecksAnswer,  \* TRUE: an answer older than the words on the phone queues the phone's words again.  As built this
                   \* is TRUE for songs and dates and FALSE for church events
    DeleteFollows  \* TRUE: a delete waits for a first save that may have reached the server

VARIABLES
    words,     \* the phone's copy: which words it holds, 0 once deleted or never made
    typed,     \* how many words were typed so far; the newest number is the last typed
    known,     \* the server copy the phone's thing goes by, 0 while it has only its own id
    started,   \* a first save left this phone and was not answered
    leaving,   \* the words kept for a first save that a delete waits for, 0 for none
    save, del, \* a save and a delete waiting in the queue
    req,       \* the request on its way: [is, kind, words, copy]
    copies,    \* the server's copies made so far, each the words it holds, 0 once deleted
    made, drops, closes

vars == <<words, typed, known, started, leaving, save, del, req, copies, made, drops, closes>>

MaxCopies == MaxDrops + MaxCloses + 1
NoReq == [is |-> "none", kind |-> "none", words |-> 0, copy |-> 0]

Init ==
    /\ words = 0 /\ typed = 0 /\ known = 0 /\ started = FALSE /\ leaving = 0
    /\ save = FALSE /\ del = FALSE /\ req = NoReq
    /\ copies = [c \in 1..MaxCopies |-> 0] /\ made = 0 /\ drops = 0 /\ closes = 0

Make ==
    /\ typed = 0
    /\ typed' = 1 /\ words' = 1 /\ save' = TRUE
    /\ UNCHANGED <<known, started, leaving, del, req, copies, made, drops, closes>>

Edit ==
    /\ words # 0 /\ typed <= MaxEdits
    /\ typed' = typed + 1 /\ words' = typed + 1 /\ save' = TRUE
    /\ UNCHANGED <<known, started, leaving, del, req, copies, made, drops, closes>>

\* One the server never heard of is only dropped.
Delete ==
    /\ words # 0
    /\ words' = 0
    /\ IF known = 0 /\ ~(DeleteFollows /\ started)
       THEN save' = FALSE /\ UNCHANGED <<leaving, del>>
       ELSE /\ del' = TRUE
            /\ leaving' = IF known = 0 THEN words ELSE 0
            /\ save' = (known = 0 /\ (save \/ req.kind # "save"))
    /\ UNCHANGED <<typed, known, started, req, copies, made, drops, closes>>

(***************************************************************************)
(* The queue: one request at a time, a save before the delete behind it.   *)
(***************************************************************************)
SendSave ==
    /\ save /\ req.is = "none"
    /\ save' = FALSE /\ started' = (started \/ known = 0)
    /\ req' = [is |-> "sent", kind |-> "save", words |-> IF words # 0 THEN words ELSE leaving, copy |-> known]
    /\ UNCHANGED <<words, typed, known, leaving, del, copies, made, drops, closes>>

SendDelete ==
    /\ del /\ ~save /\ req.is = "none" /\ known # 0
    /\ del' = FALSE
    /\ req' = [is |-> "sent", kind |-> "delete", words |-> 0, copy |-> known]
    /\ UNCHANGED <<words, typed, known, started, leaving, save, copies, made, drops, closes>>

ServerTakes ==
    /\ req.is = "sent"
    /\ IF req.copy # 0
       THEN /\ copies' = [copies EXCEPT ![req.copy] = req.words]
            /\ req' = [req EXCEPT !.is = "answered"] /\ UNCHANGED made
       ELSE IF SendsKey /\ made > 0
       THEN req' = [req EXCEPT !.is = "answered", !.copy = 1, !.words = copies[1]] /\ UNCHANGED <<copies, made>>
       ELSE /\ made' = made + 1 /\ copies' = [copies EXCEPT ![made + 1] = req.words]
            /\ req' = [req EXCEPT !.is = "answered", !.copy = made + 1]
    /\ UNCHANGED <<words, typed, known, started, leaving, save, del, drops, closes>>

Hear ==
    /\ req.is = "answered"
    /\ req' = NoReq
    /\ IF req.kind = "save" /\ known = 0
       THEN /\ known' = req.copy /\ started' = FALSE /\ leaving' = 0
            /\ save' = (save \/ (ChecksAnswer /\ words # 0 /\ words # req.words))
       ELSE UNCHANGED <<known, started, leaving, save>>
    /\ UNCHANGED <<words, typed, del, copies, made, drops, closes>>

\* No network, or the app is closed: the change goes back to the front of the queue.
Requeue ==
    /\ req' = NoReq
    /\ IF req.kind = "save" THEN save' = TRUE /\ UNCHANGED del ELSE del' = TRUE /\ UNCHANGED save
    /\ UNCHANGED <<words, typed, known, started, leaving, copies, made>>

LoseAnswer == req.is # "none" /\ drops < MaxDrops /\ drops' = drops + 1 /\ UNCHANGED closes /\ Requeue

CloseApp == req.is # "none" /\ closes < MaxCloses /\ closes' = closes + 1 /\ UNCHANGED drops /\ Requeue

\* The pull after the queue: the server's copy stands where nothing of this phone waits.
Pull ==
    /\ known # 0 /\ words # 0 /\ ~save /\ ~del /\ req.is = "none" /\ words # copies[known]
    /\ words' = copies[known]
    /\ UNCHANGED <<typed, known, started, leaving, save, del, req, copies, made, drops, closes>>

Next == Make \/ Edit \/ Delete \/ SendSave \/ SendDelete \/ ServerTakes \/ Hear \/ LoseAnswer \/ CloseApp \/ Pull

Fair == WF_vars(SendSave) /\ WF_vars(SendDelete) /\ WF_vars(ServerTakes) /\ WF_vars(Hear)

Spec == Init /\ [][Next]_vars /\ Fair

SpecNoNetwork == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK == words \in 0..typed /\ known \in 0..MaxCopies /\ made \in 0..MaxCopies /\ typed \in 0..(MaxEdits + 1)

Live == {c \in 1..MaxCopies : copies[c] # 0}

Nothing == ~save /\ ~del /\ req.is = "none"

MadeOnce == made <= 1

LastWordsReach == words # 0 => words = typed /\ (Nothing => \E c \in Live : copies[c] = typed)

DeleteReaches == typed # 0 /\ words = 0 /\ Nothing => Live = {}

SavesSettle == []<>(typed # 0 => Nothing)

(***************************************************************************)
(* The good outcome can happen: made, edited after a lost answer, saved.   *)
(***************************************************************************)
NotSavedAfterLoss == ~(drops = 1 /\ typed = 2 /\ words = 2 /\ Nothing /\ known # 0 /\ copies[known] = 2)
=============================================================================
