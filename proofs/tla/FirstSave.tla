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
(*   AsksAboutEdits   A leader is asked which words of a new song to keep  *)
(*                    only when they changed the song after its first save  *)
(*                    left.                                                *)
(*   EditsReachOrAsk  The last words a leader typed on a new song reach    *)
(*                    the server or stand in that question.                *)
(*   RemovalReaches   A new song a setlist uses, removed on the phone, is   *)
(*                    out of the library on the phone and on the server    *)
(*                    once nothing waits, unless another leader changed it.*)
(*   SavesSettle      With the network there, everything waiting is sent.  *)
(*                                                                         *)
(* It covers FirstSave and SyncState.firstSave, SyncEngine.sendSong,       *)
(* sendSunday and sendEvent, Store.applySongSaved, updateGroupEvent,       *)
(* applyEventSaved, saveLineup, changeDate, applyDateSaved,                *)
(* deleteGroupEvent and removeService, and the server's key for a first    *)
(* save (clientID).                                                        *)
(*                                                                         *)
(* The spec follows one of a date's words, such as its script note.  Once  *)
(* the date is on the server the app sends only the words edited here, so  *)
(* an edit to anything else on it (EditBeside) leaves this word at home;   *)
(* an app that sent a date whole (SendsWhole) sent this word too.          *)
(*                                                                         *)
(* A song a setlist uses is archived, not deleted: it stays on the phone   *)
(* and the server, out of the library.  That is one more change to the     *)
(* song (Archive), the last one made on it here, and its words stay the    *)
(* ones before it.                                                         *)
(*                                                                         *)
(* A song goes with the version it is a change on, and the server refuses  *)
(* one on an older version (ChecksVersion).  The phone takes a refusal     *)
(* that holds its own earlier save as saved, and asks about any other.     *)
(*                                                                         *)
(* The server may refuse a first save for good (ServerRefuses), and so may *)
(* the phone itself, before it sends one (PhoneRefuses): a song's, when    *)
(* the person leads no more, and a date's, when the church has no team.    *)
(* The phone drops the save, and an edit sends the thing again.  Until     *)
(* then a delete drops only the thing on the phone, since the pull after   *)
(* the refusal lists the server's copy beside it.  Only MadeOnce is about  *)
(* a refusal; for the other rules the words refused stay on the phone, and *)
(* their runs have none.                                                   *)
(*                                                                         *)
(* Left out: the pick that answers the question, and a removal refused     *)
(* over another leader's change (SongSync); a song's words put back as     *)
(* they were, which the phone counts as an edit when any other words went  *)
(* out between (SongEditAfterTimeoutTests has that order); two leaders who *)
(* change different words of one event, which goes whole, so the last save *)
(* wins; posts, which nobody can edit; another leader who deletes the new  *)
(* thing before its first save is answered.                                *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    MaxEdits, MaxDrops, MaxCloses,
    MaxRefusals,   \* how often the server or the phone refuses a first save for good, the first send or one sent again
    MaxOthers,     \* how often another leader changes what the server holds
    MaxBesides,    \* how often something else on the same date is edited here
    SendsWhole,    \* TRUE: a change to a date carries this word also when only something else was edited.  As built this is FALSE
    SendsKey,      \* TRUE: a first save carries a key, and the server answers a repeat with what it already has
    KeyIsID,       \* TRUE: the key is the thing's own id on the phone.  As built this is TRUE for events only
    KeepsKey,      \* TRUE: a refusal leaves the key of a save sent before, since the server may have taken that send
    ChecksAnswer,  \* TRUE: an answer that differs from the words on the phone queues the phone's words again
    NotesEdit,     \* TRUE: only when they were edited here after the first save left (as built)
    AdoptsAnswer,  \* TRUE: words not edited here since the first save left become the answer's at once.  As built this
                   \* is TRUE for songs and dates; an event leaves them to the pull
    ChecksVersion, \* TRUE: the server refuses a change on an older version.  As built this is TRUE for songs only
    DeleteFollows, \* TRUE: a delete waits for a first save that may have reached the server
    MayArchive,    \* TRUE: a setlist may use the thing, so removing it archives it.  As built this is TRUE for songs only
    SeesRemoval    \* TRUE: an answer with the same words that is still in the library differs from a song archived here (as built)

VARIABLES
    words,     \* the phone's copy: which words it holds, 0 once deleted or never made
    typed,     \* how many words were typed so far; the newest number is the last typed
    known,     \* the server copy the phone's thing goes by, 0 while it has only its own id
    started,   \* a first save left this phone and was not answered
    leaving,   \* the words kept for a first save that a delete waits for, 0 for none
    edited,    \* the phone's note that the words changed after a first save left
    beside,    \* the same note for something else on the date
    save, del, \* a save and a delete waiting in the queue
    base,      \* the server version the phone's words are a change on, 0 where the server checks none
    req,       \* the request on its way: [is, kind, words, copy, ver]
    copies,    \* the server's copies made so far, each the words it holds, 0 once deleted
    others,    \* how many changes another leader made; each holds words of its own, numbered after the phone's
    atFirst,   \* how many words were typed when a first save first left, 0 before
    besides,   \* how many edits something else on the date had
    told,      \* the words the answer to the first save held, 0 before
    ver,       \* the version of the server's copy, 0 where the server checks none
    held,      \* the newest typed words the server ever held
    asked,     \* how many words were typed when the phone last asked whose to keep, 0 before
    removal,   \* the number of the change that archived the song here, 0 for none
    tookBack,  \* the phone's words replaced another leader's, with nothing typed since the first save left
    made, drops, closes,
    key,       \* which key a first save goes with now
    resent,    \* the first save was sent again, with no answer to the send before
    refused,   \* the last try was refused and only the key is kept: nothing of the save waits
    keyOf,     \* the key each of the server's copies was made with
    refusals

phone == <<words, typed, known, started, leaving, edited, beside, base>>
queue == <<save, del>>
server == <<copies, made, ver>>
history == <<others, atFirst, besides, told, held, asked, removal, tookBack>>
limits == <<drops, closes>>
keys == <<key, resent, refused, keyOf, refusals>>
vars == <<phone, queue, req, server, history, limits, keys>>

MaxCopies == MaxDrops + MaxCloses + 1
NoReq == [is |-> "none", kind |-> "none", words |-> 0, copy |-> 0, ver |-> 0, key |-> 0]
IsOthers(w) == w > MaxEdits + 1
Newer(v) == IF ChecksVersion THEN v + 1 ELSE 0
Holding(w) == IF IsOthers(w) \/ w < held THEN held ELSE w

Init ==
    /\ words = 0 /\ typed = 0 /\ known = 0 /\ started = FALSE /\ leaving = 0 /\ edited = FALSE /\ beside = FALSE /\ base = 0
    /\ save = FALSE /\ del = FALSE /\ req = NoReq
    /\ copies = [c \in 1..MaxCopies |-> 0] /\ made = 0 /\ drops = 0 /\ closes = 0
    /\ others = 0 /\ atFirst = 0 /\ besides = 0 /\ told = 0 /\ tookBack = FALSE
    /\ ver = 0 /\ held = 0 /\ asked = 0 /\ removal = 0
    /\ key = 1 /\ resent = FALSE /\ refused = FALSE /\ keyOf = [c \in 1..MaxCopies |-> 0] /\ refusals = 0

Make ==
    /\ typed = 0
    /\ typed' = 1 /\ words' = 1 /\ save' = TRUE
    /\ UNCHANGED <<known, started, leaving, edited, beside, base, del, req, server, history, limits, keys>>

\* An archived song is on no list to edit or remove it from.
Edit ==
    /\ words # 0 /\ removal = 0 /\ typed <= MaxEdits
    /\ typed' = typed + 1 /\ words' = typed + 1 /\ save' = TRUE
    /\ edited' = (edited \/ (started /\ known = 0))
    /\ UNCHANGED <<known, started, leaving, beside, base, del, req, server, history, limits, keys>>

\* The phone counts it as an edit of the song.
Archive ==
    /\ MayArchive /\ words # 0 /\ removal = 0 /\ typed <= MaxEdits
    /\ typed' = typed + 1 /\ words' = typed + 1 /\ removal' = typed + 1 /\ save' = TRUE
    /\ edited' = (edited \/ (started /\ known = 0))
    /\ UNCHANGED <<known, started, leaving, beside, base, del, req, server, others, atFirst, besides, told, held, asked, tookBack, limits, keys>>

\* Something else on the same date is edited here.
EditBeside ==
    /\ words # 0 /\ besides < MaxBesides
    /\ besides' = besides + 1 /\ save' = (save \/ SendsWhole)
    /\ beside' = (beside \/ (SendsWhole /\ started /\ known = 0))
    /\ UNCHANGED <<words, typed, known, started, leaving, edited, base, del, req, server, others, atFirst, told, held, asked, removal, tookBack, limits, keys>>

\* The first save is over, with no answer: the phone knows nothing of it, and the next one goes with a key of its own.
Forgets ==
    /\ started' = FALSE /\ leaving' = 0 /\ edited' = FALSE /\ beside' = FALSE /\ resent' = FALSE /\ refused' = FALSE
    /\ key' = IF KeyIsID THEN key ELSE key + 1

\* One the server never heard of is only dropped, and so is one it refused, with its key: a thing made later is a save of its own.
Delete ==
    /\ words # 0 /\ removal = 0
    /\ words' = 0
    /\ IF known = 0 /\ (refused \/ ~(DeleteFollows /\ started))
       THEN /\ save' = FALSE /\ UNCHANGED del
            /\ IF refused THEN Forgets ELSE UNCHANGED <<started, leaving, edited, beside, key, resent, refused>>
       ELSE /\ del' = TRUE
            /\ leaving' = IF known = 0 THEN words ELSE 0
            /\ save' = (known = 0 /\ (save \/ req.kind # "save"))
            /\ UNCHANGED <<started, edited, beside, key, resent, refused>>
    /\ UNCHANGED <<typed, known, base, req, server, history, limits, keyOf, refusals>>

\* Another leader has the new thing from the server, and changes it there.
OtherEdit ==
    /\ others < MaxOthers
    /\ \E c \in 1..MaxCopies : copies[c] # 0 /\ copies' = [copies EXCEPT ![c] = MaxEdits + 2 + others]
    /\ others' = others + 1 /\ ver' = Newer(ver)
    /\ UNCHANGED <<phone, queue, req, made, atFirst, besides, told, held, asked, removal, tookBack, limits, keys>>

(***************************************************************************)
(* The queue: one request at a time, a save before the delete behind it.   *)
(***************************************************************************)
SendSave ==
    /\ save /\ req.is = "none"
    /\ save' = FALSE /\ started' = (started \/ known = 0)
    /\ req' = [is |-> "sent", kind |-> "save", words |-> IF words # 0 THEN words ELSE leaving, copy |-> known, ver |-> base, key |-> key]
    /\ resent' = (resent \/ (started /\ known = 0)) /\ refused' = FALSE
    /\ atFirst' = IF atFirst = 0 THEN typed ELSE atFirst
    /\ UNCHANGED <<words, typed, known, leaving, edited, beside, base, del, server, others, besides, told, held, asked, removal, tookBack, limits, key, keyOf, refusals>>

SendDelete ==
    /\ del /\ ~save /\ req.is = "none" /\ known # 0
    /\ del' = FALSE
    /\ req' = [is |-> "sent", kind |-> "delete", words |-> 0, copy |-> known, ver |-> 0, key |-> 0]
    /\ UNCHANGED <<phone, save, server, history, limits, keys>>

\* Another leader's change that comes after the answer meets an ordinary save of the date, where the last save wins, so with an edit
\* beside it only what the answer held counts as taken back.  A save with no words (0) is one waiting for a thing deleted meanwhile:
\* the app sends nothing for it, and the delete behind it is the person's own.
TakesBack(old) ==
    req.kind = "save" /\ IsOthers(old) /\ req.words \notin {0, old} /\ typed = atFirst /\ (besides = 0 \/ old = told)

\* The copy an earlier send with this key made, 0 for none.
MadeWith(k) == IF SendsKey /\ \E c \in 1..made : keyOf[c] = k THEN CHOOSE c \in 1..made : keyOf[c] = k ELSE 0

ServerTakes ==
    /\ req.is = "sent"
    /\ IF req.copy # 0 /\ ChecksVersion /\ req.kind = "save" /\ req.ver # ver
       THEN req' = [req EXCEPT !.is = "refused", !.words = copies[req.copy], !.ver = ver] /\ UNCHANGED <<server, held, tookBack>>
       ELSE IF req.copy # 0
       THEN /\ copies' = [copies EXCEPT ![req.copy] = req.words]
            /\ ver' = Newer(ver) /\ held' = Holding(req.words)
            /\ req' = [req EXCEPT !.is = "answered", !.ver = Newer(ver)] /\ UNCHANGED made
            /\ tookBack' = (tookBack \/ TakesBack(copies[req.copy]))
       ELSE IF MadeWith(req.key) # 0
       THEN req' = [req EXCEPT !.is = "answered", !.copy = MadeWith(req.key), !.words = copies[MadeWith(req.key)], !.ver = ver] /\ UNCHANGED <<server, held, tookBack>>
       ELSE /\ made' = made + 1 /\ copies' = [copies EXCEPT ![made + 1] = req.words]
            /\ ver' = Newer(ver) /\ held' = Holding(req.words)
            /\ req' = [req EXCEPT !.is = "answered", !.copy = made + 1, !.ver = Newer(ver)] /\ UNCHANGED tookBack
    /\ keyOf' = IF made' = made THEN keyOf ELSE [keyOf EXCEPT ![made'] = req.key]
    /\ UNCHANGED <<phone, queue, others, atFirst, besides, told, asked, removal, limits, key, resent, refused, refusals>>

\* The server checks who asks, and a song's words, before it looks the key up, so it may refuse a save it already took.
ServerRefuses ==
    /\ req.is = "sent" /\ req.kind = "save" /\ req.copy = 0 /\ refusals < MaxRefusals
    /\ req' = [req EXCEPT !.is = "denied"] /\ refusals' = refusals + 1
    /\ UNCHANGED <<phone, queue, server, history, limits, key, resent, refused, keyOf>>

\* The answer holds the words of a song archived here and is still in the library.
OnlyRemoved == removal # 0 /\ words = removal /\ req.words = removal - 1

\* An edit the answer does not hold goes as a change on the version the first save made, never on a newer one of another leader's.
Hear ==
    /\ req.is = "answered"
    /\ req' = NoReq
    /\ IF req.kind = "save" /\ known = 0
       THEN LET overlooks == ~SeesRemoval /\ OnlyRemoved
                takes == words # 0 /\ (overlooks \/ (AdoptsAnswer /\ ~edited)) IN
            /\ known' = req.copy /\ started' = FALSE /\ leaving' = 0 /\ edited' = FALSE /\ beside' = FALSE
            /\ told' = req.words
            /\ words' = IF takes THEN req.words ELSE words
            /\ base' = IF takes \/ words = req.words THEN req.ver ELSE Newer(0)
            /\ save' = (save \/ (words # 0 /\ (beside \/ (ChecksAnswer /\ ~overlooks /\ (NotesEdit => edited) /\ words # req.words))))
       ELSE /\ base' = IF req.kind = "save" THEN req.ver ELSE base
            /\ UNCHANGED <<words, known, started, leaving, edited, beside, told, save>>
    /\ UNCHANGED <<typed, del, server, others, atFirst, besides, held, asked, removal, tookBack, limits, keys>>

\* The server holds a newer version.  One of this phone's own is its lost answer; about another leader's the phone asks, and shows theirs.
HearRefused ==
    /\ req.is = "refused"
    /\ req' = NoReq /\ base' = req.ver
    /\ IF words = 0
       THEN UNCHANGED <<words, save, asked>>
       ELSE IF IsOthers(req.words)
       THEN words' = req.words /\ save' = FALSE /\ asked' = typed
       ELSE save' = (save \/ words # req.words) /\ UNCHANGED <<words, asked>>
    /\ UNCHANGED <<typed, known, started, leaving, edited, beside, del, server, others, atFirst, besides, told, held, removal, tookBack, limits, keys>>

\* A refused save is dropped, and so is a delete that waits for it: neither has an id of the server's to go on.
HearDenied ==
    /\ req.is = "denied"
    /\ req' = NoReq /\ del' = FALSE
    /\ IF KeepsKey /\ resent /\ words # 0
       THEN refused' = TRUE /\ UNCHANGED <<started, leaving, edited, beside, key, resent>>
       ELSE Forgets
    /\ save' = (save /\ words # 0)
    /\ UNCHANGED <<words, typed, known, base, server, history, limits, keyOf, refusals>>

\* The phone refuses a first save itself and sends nothing, so one started before is from a send that left it.
PhoneRefuses ==
    /\ save /\ req.is = "none" /\ known = 0 /\ refusals < MaxRefusals
    /\ refusals' = refusals + 1 /\ save' = FALSE /\ del' = FALSE
    /\ IF ~started
       THEN UNCHANGED <<started, leaving, edited, beside, key, resent, refused>>
       ELSE IF KeepsKey /\ words # 0
       THEN refused' = TRUE /\ UNCHANGED <<started, leaving, edited, beside, key, resent>>
       ELSE Forgets
    /\ UNCHANGED <<words, typed, known, base, req, server, history, limits, keyOf>>

\* No network, or the app is closed: the change goes back to the front of the queue.
Requeue ==
    /\ req' = NoReq
    /\ IF req.kind = "save" THEN save' = TRUE /\ UNCHANGED del ELSE del' = TRUE /\ UNCHANGED save
    /\ UNCHANGED <<phone, server, history>>

LoseAnswer == req.is # "none" /\ drops < MaxDrops /\ drops' = drops + 1 /\ UNCHANGED <<closes, keys>> /\ Requeue

CloseApp == req.is # "none" /\ closes < MaxCloses /\ closes' = closes + 1 /\ UNCHANGED <<drops, keys>> /\ Requeue

\* The pull after the queue: the server's copy stands where nothing of this phone waits.
Pull ==
    /\ known # 0 /\ words # 0 /\ ~save /\ ~del /\ req.is = "none" /\ words # copies[known]
    /\ words' = copies[known] /\ base' = ver
    /\ UNCHANGED <<typed, known, started, leaving, edited, beside, queue, req, server, history, limits, keys>>

Next ==
    \/ Make \/ Edit \/ Archive \/ EditBeside \/ Delete \/ OtherEdit \/ SendSave \/ SendDelete \/ ServerTakes \/ ServerRefuses \/ PhoneRefuses \/ Hear \/ HearRefused \/ HearDenied \/ LoseAnswer \/ CloseApp \/ Pull

Fair == WF_vars(SendSave) /\ WF_vars(SendDelete) /\ WF_vars(ServerTakes) /\ WF_vars(Hear) /\ WF_vars(HearRefused) /\ WF_vars(HearDenied)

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

AsksAboutEdits == asked # 0 => asked > atFirst

EditsReachOrAsk == words # 0 /\ Nothing => held = typed \/ asked = typed

RemovalReaches == removal # 0 /\ others = 0 /\ Nothing => words = removal /\ known # 0 /\ copies[known] = removal

SavesSettle == []<>(typed # 0 => Nothing)

(***************************************************************************)
(* The good outcome can happen: made, edited after a lost answer, saved.   *)
(***************************************************************************)
NotSavedAfterLoss == ~(drops = 1 /\ typed = 2 /\ words = 2 /\ Nothing /\ known # 0 /\ copies[known] = 2)

\* Also possible: a leader edited the new song, another leader changed it too, and the phone asks.
NeverAsks == asked = 0

\* Also possible: a song removed after its first save lost its answer ends out of the library on the server.
NotRemovedAfterLoss == ~(drops = 1 /\ removal # 0 /\ atFirst = 1 /\ Nothing /\ known # 0 /\ copies[known] = removal)
=============================================================================
