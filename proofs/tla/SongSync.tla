------------------------------ MODULE SongSync ------------------------------
(***************************************************************************)
(* One group song on several leaders' phones and on the server: edits,     *)
(* sends whose answer is lost, pulls, and "your version or theirs".  Or,   *)
(* in the runs that say so, a page: a date, its setlist or an event, which *)
(* goes the same way but is taken as it comes.                             *)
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
(*   NoUnseenOverwrite   A save never replaces a teammate's version of a   *)
(*                       song that the leader who saved was not shown.     *)
(*   R3                  The same, and for a page the last save wins: the  *)
(*                       server holds the last save that reached it, and   *)
(*                       nobody is asked.  A save made without a network   *)
(*                       counts from when it reached the server, and one   *)
(*                       sent again after a lost answer from when it first *)
(*                       did.                                              *)
(*   AsksAboutOthers     "Your version or theirs" is asked only when       *)
(*                       somebody else saved theirs.                       *)
(*   SaysRemoved         The question a refused save asks says the song    *)
(*                       was removed, and offers Bring mine back, exactly  *)
(*                       when a teammate archived it and no date plays it, *)
(*                       as long as nothing changed on the server since    *)
(*                       that phone heard from it.                         *)
(*   PhonesAgree         A phone with nothing left to send or answer that  *)
(*                       has read the server since its last change shows   *)
(*                       the server's song.                                *)
(*   RemovedSongLeaves   A song a leader removes leaves the team's         *)
(*                       library, unless somebody else saved it since the  *)
(*                       version that leader last read.  A lost answer is  *)
(*                       no such save.                                     *)
(*   RemovalsSettle      With a network, a removal does not wait for ever. *)
(*   EditsSettle         With a network and an answered question, a saved  *)
(*                       edit does not wait for ever.                      *)
(*                                                                         *)
(* It covers Outbox.after, SongConflict.after, SyncEngine.sync and         *)
(* sendSong and sendRemoveSong, SavedState.applySaved, takeOwnSave,        *)
(* asksOnceDatesAreRead, recordConflict, resolve and applyChanges and      *)
(* Store.saveFromEditor (ios/PraiseLineup/Sync), Store.saveEdited, saveChart, saveTeamTempo,    *)
(* saveSongOrder and removeSong (ios/PraiseLineup/Store) and the song      *)
(* editor's Save (Screens/Library/SongEditorScreen.swift); for a page,     *)
(* SyncEngine.sendSunday, sendLineup and sendEvent, UnansweredSave.after   *)
(* and the server's side of a save that is sent again.                     *)
(*                                                                         *)
(* Left out: a song's first save, marks and ink, which other machines      *)
(* hold; a request that reaches the server after its phone already sent    *)
(* the next one; the song a "Bring mine back" makes, which is a new song;  *)
(* a removal on a phone that knows a date plays the song, which is an      *)
(* ordinary save that archives it; a removal tapped while a save of the    *)
(* song is on its way (SongEditDuringSaveTests has one such order); two    *)
(* leaders' removals at the same time; a Song order the app refuses to     *)
(* save, since a teammate changed the order after the sheet opened, which  *)
(* sends nothing; what a removal takes with it, since it sends no version  *)
(* and a teammate's newest words go with the song; for a page, one that is *)
(* removed, and its first save.                                            *)
(*                                                                         *)
(* A leader who is out of the group is a phone with no network here: what  *)
(* waits there keeps its key and goes once they are back.  The replays hold*)
(* it on the app (proofs/cases/R4.txt, proofs/cases/app/random-orders.txt).*)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Leaders,           \* the leaders' phones
    MaxEdits,          \* how many edits are saved in one behaviour, all phones together
    MaxDrops,          \* how many requests lose their answer (no network, or the app is closed)
    MayDelete,         \* TRUE: a leader may delete the song
    KeepsNewerEdit,    \* TRUE: an answer never replaces words saved while the send was on its way (as built)
    EditorAsks,        \* the answers a Save may give to "does it ask when the song changed since it was opened": {TRUE} for one that
                       \* always asks (as built, in the song editor and in Edit chart), {TRUE, FALSE} for one that misses some changes,
                       \* as Edit chart's did when a teammate changed only the tempo, {FALSE} for one that never asks
    KnowsOwnSave,      \* TRUE: a refusal that holds this phone's own earlier save is taken as saved (as built)
    MayRemove,         \* TRUE: a leader may remove the song on their phone, and a date none of the phones know may play it
    ArchivesOverOwn,   \* TRUE: a removal refused over this phone's own earlier save goes on, on the version that save made (as built)
    KeepsTheirs,       \* TRUE: a removal refused over a teammate's version leaves the phone holding their song (as built)
    RereadsAll,        \* TRUE: after a refusal the next pull reads the whole group (as built)
    Kinds,             \* what is saved: {"song"}, or {"song", "page"} for a page in some behaviours
    TakesPages,        \* TRUE: a page is saved whichever version it was edited on (as built); FALSE: it is checked as a song is
    AsksRemoved,       \* what a question says over a song a teammate archived: "once read" that it was removed when no date plays it, as the
                       \* phone reads right before it asks (as built); "at once" by the dates the phone knew, which here are none;
                       \* "never" that the song changed, until a later pull
    MayLetGo,          \* TRUE: the date that plays the song may let it go
    KnowsRepeat        \* TRUE: a page's save sent again changes nothing once the server took it, and is answered with the page it holds
                       \* (the app as built, on a server that reads its key); FALSE: it is taken as a new save

Edits == 1..MaxEdits
Texts == 0..MaxEdits   \* 0: the words the song starts with

VARIABLES
    server,    \* [kind, ver, text, who, gone, rev, arch, played, came, keys]: who saved this version; rev counts every change,
               \* a delete too; arch is out of the library; played is TRUE when a date plays the song, so a delete is refused;
               \* keys are the saves of a page that reached the server, each known by its text, since no two saves have the same;
               \* came, which only R3 reads, is the last of them to reach it for the first time, taken or not
    edits,     \* how many edits were saved so far
    by,        \* who saved each edit ("nobody" before)
    drops,     \* how many answers were lost so far
    lib,       \* per phone: the words its library shows
    base,      \* per phone: the server version those words are a change on
    here,      \* per phone: whether the library lists the song
    since,     \* per phone: the server change its last pull read up to
    waiting,   \* per phone: a save of the song waits in the outbox
    wire,      \* per phone: the one request on its way, or its answer
    removing,  \* per phone: a removal of the song waits in the outbox or is on its way
    ask,       \* per phone: the question
    editor,    \* per phone: the open editor, with the words and version it opened on
    \* What only the rules read:
    last,      \* per phone: the last edit its leader saved that is not settled, 0 for none
    unheard,   \* per phone: the saves it sent without hearing an answer, each [text, arch]
    shown,     \* per edit: the texts it was built on, or was picked over
    unseen,    \* TRUE once a save replaced a teammate's version its leader was not shown
    stayed     \* TRUE once a removal ended with the song in the library, as its own leader saved it

vars == <<server, edits, by, drops, lib, base, here, since, waiting, wire, ask, editor,
          last, unheard, shown, unseen, stayed, removing>>

\* ver is the version a save is built on, then the version its answer holds.  theirs is a 409's copy, who the leader
\* who saved it and out whether it is archived.  arch is whether a save archives the song, then whether a pulled copy
\* is archived.  rem marks a request of a removal.  played is whether a date plays the song, in what the phone read.
Idle     == [is |-> "idle", text |-> 0, ver |-> 0, theirs |-> 0, who |-> "nobody", gone |-> FALSE, rev |-> 0,
             arch |-> FALSE, out |-> FALSE, rem |-> FALSE, played |-> FALSE]
\* gone is whether the question says removed; rev, which only SaysRemoved reads, the server's change the phone had heard of when it asked.
NoAsk    == [open |-> FALSE, mine |-> 0, theirs |-> 0, who |-> "nobody", ver |-> 0, gone |-> FALSE, rev |-> 0]
NoEditor == [open |-> FALSE, text |-> 0, ver |-> 0]

Init ==
    /\ \E played \in IF MayRemove THEN BOOLEAN ELSE {FALSE}, kind \in Kinds :
         server = [kind |-> kind, ver |-> 1, text |-> 0, who |-> "nobody", gone |-> FALSE, rev |-> 1, arch |-> FALSE,
                   played |-> played, came |-> 0, keys |-> {}]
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
    /\ unseen = FALSE /\ stayed = FALSE
    /\ removing = [p \in Leaders |-> FALSE]

(***************************************************************************)
(* The person.  The question is an alert, so nothing is edited under it.   *)
(***************************************************************************)
OpenEditor(p) ==
    /\ here[p] /\ ~ask[p].open /\ ~editor[p].open /\ edits < MaxEdits
    /\ editor' = [editor EXCEPT ![p] = [open |-> TRUE, text |-> lib[p], ver |-> base[p]]]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, wire, ask,
                   last, unheard, shown, unseen, stayed, removing>>

\* A save made on an older version is refused, and a Save on a song that changed meanwhile asks.
Checked == server.kind = "song" \/ ~TakesPages

\* A text and every text it was built on.
Behind(t) == IF t = 0 THEN {0} ELSE {t} \cup shown[t]

\* Save, in the song editor or in Edit chart.  Over a song removed meanwhile neither changes it: the song editor saves a new song
\* (SongEditorSession), and Edit chart asks, where Bring mine back makes a new song too (Store.askWhoseChart).  So that is no move here.
Save(p) ==
    LET e == edits + 1
        moved == lib[p] # editor[p].text
    IN  /\ editor[p].open /\ here[p] /\ ~ask[p].open /\ edits < MaxEdits
        /\ edits' = e
        /\ by' = [by EXCEPT ![e] = p]
        /\ last' = [last EXCEPT ![p] = e]
        /\ shown' = [shown EXCEPT ![e] = Behind(editor[p].text)]
        /\ editor' = [editor EXCEPT ![p] = NoEditor]
        /\ \E asks \in EditorAsks :
           IF asks /\ moved /\ Checked
           THEN \* Store.askWhoseChart: the question a 409 asks, before anything is sent.
                /\ ask' = [ask EXCEPT ![p] = [open |-> TRUE, mine |-> e, theirs |-> lib[p],
                                              who |-> IF lib[p] = 0 THEN "nobody" ELSE by[lib[p]],
                                              ver |-> base[p], gone |-> FALSE, rev |-> since[p]]]
                /\ UNCHANGED <<lib, waiting>>
           ELSE /\ lib' = [lib EXCEPT ![p] = e]
                /\ waiting' = [waiting EXCEPT ![p] = TRUE]
                /\ UNCHANGED ask
        /\ UNCHANGED <<server, drops, base, here, since, wire, unheard, unseen, stayed, removing>>

UseMine(p) ==
    /\ ask[p].open
    /\ ask' = [ask EXCEPT ![p] = NoAsk]
    /\ IF ask[p].gone
       THEN \* Bring mine back: a new song, out of this spec.
            /\ last' = [last EXCEPT ![p] = 0]
            /\ UNCHANGED <<lib, base, here, waiting, shown>>
       ELSE /\ lib' = [lib EXCEPT ![p] = ask[p].mine]
            /\ base' = [base EXCEPT ![p] = ask[p].ver]
            /\ here' = [here EXCEPT ![p] = TRUE]
            /\ waiting' = [waiting EXCEPT ![p] = TRUE]
            /\ last' = [last EXCEPT ![p] = ask[p].mine]
            /\ shown' = [shown EXCEPT ![ask[p].mine] = @ \cup Behind(ask[p].theirs)]
    /\ UNCHANGED <<server, edits, by, drops, since, wire, editor, unheard, unseen, stayed, removing>>

\* Keep theirs lets my version go.  Words saved after it, which the question does not hold, are not let go.
KeepTheirs(p) ==
    /\ ask[p].open
    /\ ask' = [ask EXCEPT ![p] = NoAsk]
    /\ last' = [last EXCEPT ![p] = IF @ = ask[p].mine THEN 0 ELSE @]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, wire, editor,
                   unheard, shown, unseen, stayed, removing>>

\* Remove song.  Its waiting edits are dropped: the removal takes the song whole (Store.removeSong).
Remove(p) ==
    /\ MayRemove /\ server.kind = "song" /\ here[p] /\ ~removing[p] /\ ~ask[p].open /\ ~editor[p].open
    /\ wire[p].is \notin {"put", "saved", "stale", "read", "missing"}
    /\ \A q \in Leaders : ~removing[q]
    /\ removing' = [removing EXCEPT ![p] = TRUE]
    /\ here' = [here EXCEPT ![p] = FALSE]
    /\ waiting' = [waiting EXCEPT ![p] = FALSE]
    /\ last' = [last EXCEPT ![p] = 0]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, since, wire, ask, editor, unheard, shown,
                   unseen, stayed>>

\* A leader deletes the song on some other phone, at once.
Delete ==
    /\ MayDelete /\ server.kind = "song" /\ ~server.gone
    /\ server' = [server EXCEPT !.gone = TRUE, !.rev = @ + 1]
    /\ UNCHANGED <<edits, by, drops, lib, base, here, since, waiting, wire, ask, editor,
                   last, unheard, shown, unseen, stayed, removing>>

\* The date lets the song go: a leader takes it off the setlist, or removes the date.
LetGo ==
    /\ MayLetGo /\ server.played
    /\ server' = [server EXCEPT !.played = FALSE, !.rev = @ + 1]
    /\ UNCHANGED <<edits, by, drops, lib, base, here, since, waiting, wire, ask, editor,
                   last, unheard, shown, unseen, stayed, removing>>

(***************************************************************************)
(* The outbox and its one request at a time.                               *)
(***************************************************************************)
Send(p) ==
    /\ waiting[p] /\ wire[p].is = "idle" /\ (here[p] \/ removing[p])
    /\ waiting' = [waiting EXCEPT ![p] = FALSE]
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "put", !.text = lib[p], !.ver = base[p],
                                             !.arch = ~here[p]]]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, ask, editor,
                   last, unheard, shown, unseen, stayed, removing>>

\* The removal goes first as a delete, after any save of the song.
SendRemoval(p) ==
    /\ removing[p] /\ ~waiting[p] /\ wire[p].is = "idle"
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "delete", !.rem = TRUE]]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, ask, editor,
                   last, unheard, shown, unseen, stayed, removing>>

\* A song a date plays is not deleted.
ServerDeletes(p) ==
    /\ wire[p].is = "delete"
    /\ IF ~server.gone /\ server.played
       THEN /\ wire' = [wire EXCEPT ![p].is = "used"]
            /\ UNCHANGED server
       ELSE /\ wire' = [wire EXCEPT ![p].is = "removed"]
            /\ server' = IF server.gone THEN server ELSE [server EXCEPT !.gone = TRUE, !.rev = @ + 1]
    /\ UNCHANGED <<edits, by, drops, lib, base, here, since, waiting, ask, editor,
                   last, unheard, shown, unseen, stayed, removing>>

\* What the server makes of a save: the version a song's was built on must be the one it holds.
Stores(p) == ~server.gone /\ (Checked => wire[p].ver = server.ver)

\* The save reached the server before, and its answer was lost.
Again(p) == server.kind = "page" /\ wire[p].text \in server.keys
KnownAgain(p) == KnowsRepeat /\ Again(p)

ServerAfter(p) ==
    LET came == IF server.kind = "page" /\ ~Again(p) THEN wire[p].text ELSE server.came
        keys == IF server.kind = "page" THEN server.keys \cup {wire[p].text} ELSE {}
    IN  IF Stores(p) /\ ~KnownAgain(p)
        THEN [server EXCEPT !.ver = @ + 1, !.rev = @ + 1, !.text = wire[p].text, !.who = p, !.arch = wire[p].arch,
                            !.came = came, !.keys = keys]
        ELSE [server EXCEPT !.came = came, !.keys = keys]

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
    /\ unseen' = (unseen \/ (server.kind = "song" /\ Replaces(p)))
    /\ wire' = [wire EXCEPT ![p] =
         IF server.gone THEN [@ EXCEPT !.is = "missing"]
         ELSE IF KnownAgain(p) THEN [@ EXCEPT !.is = "saved", !.ver = server.ver, !.text = server.text]
         ELSE IF Stores(p) THEN [@ EXCEPT !.is = "saved", !.ver = server.ver + 1]
         ELSE [@ EXCEPT !.is = "stale", !.ver = server.ver, !.theirs = server.text, !.who = server.who,
                                 !.out = server.arch, !.rev = server.rev]]
    /\ UNCHANGED <<edits, by, drops, lib, base, here, since, waiting, ask, editor,
                   unheard, shown, stayed, removing>>

\* The answer never comes: no network, or the app is closed.  The save goes back to the front of
\* the queue, whether the server took it (ServerTakes came first) or not.
LoseAnswer(p) ==
    /\ wire[p].is \in {"put", "saved", "stale", "read", "missing", "delete", "used", "removed"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ waiting' = [waiting EXCEPT ![p] = @ \/ ~wire[p].rem]
    /\ unheard' = IF wire[p].rem THEN unheard
                  ELSE [unheard EXCEPT ![p] = @ \cup {[text |-> wire[p].text, arch |-> wire[p].arch]}]
    /\ \E closed \in BOOLEAN :
         editor' = IF closed THEN [editor EXCEPT ![p] = NoEditor] ELSE editor
    /\ UNCHANGED <<server, edits, by, lib, base, here, since, ask, last, shown, unseen, stayed, removing>>

\* 200: the phone takes the server's copy, or only its version when a newer save waits (SavedState.applySaved).
HearSaved(p) ==
    /\ wire[p].is = "saved"
    /\ removing' = [removing EXCEPT ![p] = @ /\ ~wire[p].rem]
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ base' = [base EXCEPT ![p] = wire[p].ver]
    /\ lib' = IF KeepsNewerEdit /\ waiting[p] THEN lib ELSE [lib EXCEPT ![p] = wire[p].text]
    /\ unheard' = [unheard EXCEPT ![p] = {}]
    /\ UNCHANGED <<server, edits, by, drops, here, since, waiting, ask, editor,
                   last, shown, unseen, stayed>>

\* A 409's copy is one of this phone's own saves whose answer was lost (SongBody.made).
Own(p) == [text |-> wire[p].theirs, arch |-> wire[p].out] \in unheard[p]

\* A teammate's copy in a 409 is out of the library: the phone reads the group before it asks (SyncEngine.sendSong), since a date it
\* does not know may play the song, and one it knows may have let it go.
ReadsFirst(p) == AsksRemoved = "once read" /\ wire[p].out /\ ~(KnowsOwnSave /\ Own(p))

ReadDates(p) ==
    /\ wire[p].is = "stale" /\ ~wire[p].rem /\ ReadsFirst(p)
    /\ wire' = [wire EXCEPT ![p].is = "read", ![p].played = server.played, ![p].rev = server.rev]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, ask, editor,
                   last, unheard, shown, unseen, stayed, removing>>

Removed(p) == wire[p].out /\ (AsksRemoved = "at once" \/ (AsksRemoved = "once read" /\ ~wire[p].played))

\* 409: the question, with the server's copy in the answer (SavedState.recordConflict), unless that copy is this
\* phone's own save whose answer was lost (SavedState.takeOwnSave).
HearStale(p) ==
    /\ wire[p].is = "read" \/ (wire[p].is = "stale" /\ ~wire[p].rem /\ ~ReadsFirst(p))
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ base' = [base EXCEPT ![p] = wire[p].ver]
    /\ unheard' = [unheard EXCEPT ![p] = {}]
    /\ IF KnowsOwnSave /\ Own(p)
       THEN \* The server holds what this phone sent before: words saved since go as a change on it.
            /\ waiting' = [waiting EXCEPT ![p] = ~removing[p] /\ lib[p] # wire[p].theirs]
            /\ last' = [last EXCEPT ![p] = IF @ = wire[p].theirs THEN 0 ELSE @]
            /\ UNCHANGED <<lib, here, ask>>
       ELSE LET mine == IF KeepsNewerEdit THEN lib[p] ELSE wire[p].text
            IN  /\ ask' = [ask EXCEPT ![p] = [open |-> TRUE, mine |-> mine, theirs |-> wire[p].theirs, who |-> wire[p].who,
                                              ver |-> wire[p].ver, gone |-> Removed(p), rev |-> wire[p].rev]]
                /\ lib' = [lib EXCEPT ![p] = wire[p].theirs]
                /\ here' = [here EXCEPT ![p] = ~wire[p].out]
                /\ waiting' = IF KeepsNewerEdit THEN [waiting EXCEPT ![p] = FALSE] ELSE waiting
                /\ last' = last
    /\ UNCHANGED <<server, edits, by, drops, since, editor, shown, unseen, stayed, removing>>

\* 404: the change is dropped, Settings says so, and the next pull reads the whole group.
HearMissing(p) ==
    /\ wire[p].is = "missing"
    /\ removing' = [removing EXCEPT ![p] = @ /\ ~wire[p].rem]
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ since' = IF RereadsAll THEN [since EXCEPT ![p] = 0] ELSE since
    /\ last' = [last EXCEPT ![p] = IF @ = wire[p].text THEN 0 ELSE @]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, waiting, ask, editor,
                   unheard, shown, unseen, stayed>>

\* The delete was refused: the song is archived instead, as this phone holds it, in the same step of the queue.
HearUsed(p) ==
    /\ wire[p].is = "used"
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "put", !.text = lib[p], !.ver = base[p],
                                             !.arch = TRUE, !.rem = TRUE]]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, ask, editor,
                   last, unheard, shown, unseen, stayed, removing>>

\* Store.finishRemovingSong: the song leaves the phone, and a question about it is about a song that is gone.
Finish(p) ==
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ removing' = [removing EXCEPT ![p] = FALSE]
    /\ unheard' = [unheard EXCEPT ![p] = {}]
    /\ ask' = [ask EXCEPT ![p].gone = @ \/ ask[p].open]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, editor,
                   last, shown, unseen>>

HearRemoved(p) == wire[p].is = "removed" /\ Finish(p) /\ UNCHANGED stayed

\* The archive is refused too.  Over this phone's own save it goes again on the version that save made.  Over a
\* teammate's the removal ends and the phone takes their copy from the answer, since a pull may have read past it
\* while the removal waited.  Their copy still in the library makes it a refused change like any other
\* (Store.refuseSending): the song shows again and the next pull reads the whole group.
HearRemovalStale(p) ==
    /\ wire[p].is = "stale" /\ wire[p].rem
    /\ IF ArchivesOverOwn /\ Own(p)
       THEN /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "put", !.text = lib[p], !.ver = wire[p].ver,
                                                     !.arch = TRUE, !.rem = TRUE]]
            /\ base' = [base EXCEPT ![p] = wire[p].ver]
            /\ unheard' = [unheard EXCEPT ![p] = {}]
            /\ UNCHANGED <<server, edits, by, drops, lib, here, since, waiting, ask, editor,
                           last, shown, unseen, stayed, removing>>
       ELSE /\ stayed' = (stayed \/ (~wire[p].out /\ wire[p].who = p))
            /\ IF KeepsTheirs
               THEN /\ wire' = [wire EXCEPT ![p] = Idle]
                    /\ removing' = [removing EXCEPT ![p] = FALSE]
                    /\ unheard' = [unheard EXCEPT ![p] = {}]
                    /\ lib' = [lib EXCEPT ![p] = wire[p].theirs]
                    /\ base' = [base EXCEPT ![p] = wire[p].ver]
                    /\ here' = [here EXCEPT ![p] = ~wire[p].out]
                    /\ since' = IF RereadsAll /\ ~wire[p].out THEN [since EXCEPT ![p] = 0] ELSE since
                    /\ UNCHANGED <<server, edits, by, drops, waiting, ask, editor, last, shown, unseen>>
               ELSE Finish(p)

(***************************************************************************)
(* A pull reads what changed since the last one.  It runs in the same      *)
(* round as the sends, so never beside one.                                *)
(***************************************************************************)
Pull(p) ==
    /\ wire[p].is = "idle" /\ since[p] < server.rev
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "pulled", !.text = server.text, !.ver = server.ver,
                                             !.gone = server.gone, !.rev = server.rev, !.arch = server.arch,
                                             !.played = server.played]]
    /\ UNCHANGED <<server, edits, by, drops, lib, base, here, since, waiting, ask, editor,
                   last, unheard, shown, unseen, stayed, removing>>

HearPull(p) ==
    /\ wire[p].is = "pulled"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ since' = [since EXCEPT ![p] = wire[p].rev]
    /\ unheard' = IF waiting[p] \/ removing[p] THEN unheard ELSE [unheard EXCEPT ![p] = {}]
    /\ IF waiting[p] \/ removing[p]
       THEN UNCHANGED <<lib, base, here, ask>>   \* a change still waiting wins
       ELSE IF wire[p].gone
       THEN /\ here' = [here EXCEPT ![p] = FALSE]
            /\ ask' = [ask EXCEPT ![p].gone = @ \/ ask[p].open]
            /\ UNCHANGED <<lib, base>>
       ELSE /\ lib' = [lib EXCEPT ![p] = wire[p].text]
            /\ base' = [base EXCEPT ![p] = wire[p].ver]
            /\ here' = [here EXCEPT ![p] = ~wire[p].arch]
            /\ ask' = [ask EXCEPT ![p].gone = @ \/ (ask[p].open /\ wire[p].arch /\ ~wire[p].played)]
    /\ UNCHANGED <<server, edits, by, drops, waiting, editor, last, shown, unseen, stayed, removing>>

Next ==
    \/ Delete \/ LetGo
    \/ \E p \in Leaders :
         \/ OpenEditor(p) \/ Save(p) \/ UseMine(p) \/ KeepTheirs(p) \/ Remove(p)
         \/ SendRemoval(p) \/ ServerDeletes(p) \/ HearUsed(p) \/ HearRemoved(p) \/ HearRemovalStale(p)
         \/ Send(p) \/ ServerTakes(p) \/ LoseAnswer(p)
         \/ HearSaved(p) \/ ReadDates(p) \/ HearStale(p) \/ HearMissing(p)
         \/ Pull(p) \/ HearPull(p)

\* The network answers in the end, the queue is sent in the end and the person answers the question.
Fairness ==
    \A p \in Leaders :
        /\ WF_vars(Send(p)) /\ WF_vars(ServerTakes(p) \/ ServerDeletes(p))
        /\ WF_vars(HearSaved(p) \/ ReadDates(p) \/ HearStale(p) \/ HearMissing(p) \/ HearPull(p)
                   \/ HearUsed(p) \/ HearRemoved(p) \/ HearRemovalStale(p))
        /\ WF_vars(SendRemoval(p))
        /\ WF_vars(UseMine(p) \/ KeepTheirs(p))
        /\ WF_vars(Pull(p))

Spec == Init /\ [][Next]_vars /\ Fairness

\* For the break check of EditsSettle: nothing says the network ever answers.
SpecNoNetwork == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ server.ver \in 1..(MaxEdits * 3 + 4) /\ server.text \in Texts
    /\ \A p \in Leaders :
         /\ lib[p] \in Texts /\ last[p] \in Texts
         /\ wire[p].is \in {"idle", "put", "saved", "stale", "read", "missing", "pulled",
                            "delete", "used", "removed"}

\* Build plan rule R2 (docs/ARCHITECTURE.md, "Rules to prove").
R2 ==
    \A p \in Leaders : last[p] # 0 =>
        \/ lib[p] = last[p] /\ (waiting[p] \/ wire[p].is \in {"put", "saved", "stale", "read", "missing"})
        \/ ask[p].open /\ ask[p].mine = last[p]

LastWordsStay == R2

AskHoldsLastWords == \A p \in Leaders : ask[p].open => last[p] \in {0, ask[p].mine}

NoUnseenOverwrite == ~unseen

\* Build plan rule R3.
R3 ==
    /\ ~unseen
    /\ server.kind = "page" => server.text = server.came /\ \A p \in Leaders : ~ask[p].open

AsksAboutOthers ==
    \A p \in Leaders : ask[p].open => ask[p].who # p

\* A change on the server since then is heard with a later read.
SaysRemoved ==
    \A p \in Leaders : ask[p].open /\ ask[p].rev = server.rev => ask[p].gone = (server.gone \/ (server.arch /\ ~server.played))

RemovedSongLeaves == ~stayed

Quiet(p) == wire[p].is = "idle" /\ ~waiting[p] /\ ~removing[p] /\ ~ask[p].open

\* Build plan rule R5.
R5 ==
    \A p \in Leaders : Quiet(p) /\ since[p] = server.rev =>
        IF server.gone \/ server.arch THEN ~here[p] ELSE here[p] /\ lib[p] = server.text /\ base[p] = server.ver

PhonesAgree == R5

EditsSettle == \A p \in Leaders : waiting[p] ~> ~waiting[p]

RemovalsSettle == \A p \in Leaders : removing[p] ~> ~removing[p]

(***************************************************************************)
(* The good outcomes can happen: each run that names one of these expects  *)
(* the checker to reach it.                                                *)
(***************************************************************************)
\* Both leaders saved, one was asked and picked mine, and every phone shows it.
NotBothSettled ==
    ~(/\ \A p \in Leaders : Quiet(p) /\ since[p] = server.rev
      /\ server.text # 0 /\ Cardinality(shown[server.text]) = 2
      /\ \E e \in Edits : by[e] \notin {"nobody", by[server.text]})

\* A removal whose archive was refused over the leader's own save ended with the song out of the library, their words kept.
NotArchivedAfterLostAnswer ==
    ~(/\ server.arch /\ server.ver > 2 /\ drops > 0 /\ server.text # 0
      /\ \A p \in Leaders : Quiet(p) /\ since[p] = server.rev)
=============================================================================
