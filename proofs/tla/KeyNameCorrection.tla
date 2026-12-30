------------------------- MODULE KeyNameCorrection -------------------------
(***************************************************************************)
(* A leader corrects the name of a song's key in the song editor, which    *)
(* moves no chord, while a date that plays the song is on every phone.     *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md section 6.1 D and section 6.6    *)
(* rule 23):                                                               *)
(*                                                                         *)
(*   CorrectionMovesNoChord  Once every phone has sent and read all there  *)
(*                           is, a planned date plays chords a leader      *)
(*                           planned for it: a corrected key name moved    *)
(*                           none of them.                                 *)
(*   TeammatesKeyStays       A correction takes back no key another leader *)
(*                           saved for the date before the corrected name  *)
(*                           started on its way.                           *)
(*   PhonesAgree             A phone with nothing left to send that has    *)
(*                           read the server since its last change shows   *)
(*                           the key the server holds.                     *)
(*                                                                         *)
(* It covers KeyCorrection (ios/Packages/Domain), SavedState+KeyNames      *)
(* (ios/PraiseLineup/Sync), and what SyncEngine.flush, sendSong and        *)
(* sendLineup, SavedState.applyChanges and Store.applyParkedChanges do     *)
(* with a corrected name.                                                  *)
(*                                                                         *)
(* A key is a number of half steps, and so is the song's name. The chords  *)
(* a date plays are its key counted from the song's name, since the        *)
(* chart's own chords never move here. A corrected name is 10, 20 and so   *)
(* on, and a key a leader picks lies 1 to 9 above the name on their phone, *)
(* so a date whose chords a correction moved never looks like one a leader *)
(* picked.                                                                 *)
(*                                                                         *)
(* The name and the date's key go to the server in two saves, and a key    *)
(* another leader picked under the old name can arrive after the new one.  *)
(* Until the phone that owes the date's key sends it, the server's date    *)
(* goes by the name before. A leader's phone that reads in those seconds   *)
(* cannot tell: a setlist edit made on it before its next read sends the   *)
(* old key back (KeyNameCorrection-today-read-between). The runs that hold *)
(* and have ReadsBetween FALSE leave that reading out.                     *)
(*                                                                         *)
(* A phone also reads a group that is not open, at any time and with       *)
(* changes of the group still waiting. That read brings the whole group,   *)
(* and the phone goes on asking for what changed since the one before.     *)
(*                                                                         *)
(* A save of the date's key whose answer was lost goes again as it was,    *)
(* under the name it had, and the server takes it once (SetlistSync).      *)
(*                                                                         *)
(* Left out: a key changed together with the chords, which leaves the      *)
(* dates as they are (SetlistSongChange); a refused song; and a ready mark *)
(* or a tempo that waits for the same date.                                *)
(***************************************************************************)
EXTENDS Integers, Sequences, FiniteSets

CONSTANTS
    Leaders, Members,
    MaxNames,        \* how many times a leader corrects the name
    MaxPicks,        \* how many times a leader picks another key for the date
    MaxEdits,        \* how many times a leader changes the setlist otherwise, which is sent whole
    MaxWords,        \* how many times a leader changes the song's words
    MaxDrops,        \* how many requests lose their answer
    ReadsFirst,      \* TRUE: a phone reads the server right before it sends a corrected name, and right after a teammate's newer song (as built)
    SendsServerName, \* TRUE: until the server has the corrected name, a phone sends a date's key as the server names it (as built)
    WaitingFollows,  \* TRUE: a setlist that waits on a phone takes a teammate's corrected name (as built)
    SentFollows,     \* TRUE: so does one the phone sent before it read that name (as built)
    HeldFollows,     \* TRUE: a leader's phone that reads a corrected name corrects a date the server has not changed since (as built)
    ReadsBetween,    \* TRUE: a phone can read while the server's date still goes by the name before (as built)
    ReadsClosed,     \* TRUE: a phone reads the group while it is not open too (as built)
    ClosedFollows,   \* TRUE: the keys on a phone take a corrected name from that read too (as built)
    AgainFollows     \* TRUE: so does a key that went again under the name before, once that is answered (as built)

People == Leaders \cup Members
None == -1000

VARIABLES
    server,     \* [name, version, by, key, songAt, dateAt, now]: by made the version; the last three count the server's changes
    names, picks, edits, words, drops,
    nameOn, version, keyOn,  \* per phone: its copy of the song's key name and version, and of the date's key
    shift,      \* per phone: how far its name is from the one the server has, as this phone last heard it
    mine,       \* per phone: the name on the "your version" side of an open question, or None
    asked,      \* per phone: the version that question was asked on
    unheard,    \* per phone: a save of the song left, and its answer did not come
    queue, wire,
    kept,       \* per phone: the save of the date's key whose answer was lost
    refused,    \* per phone: the teammate's newer song its save was answered with, until the phone has read the dates and asks the person
    since,      \* per phone: the server change its last read took in
    unread,     \* per phone: it sent the date's key and has not read the date since
    fresh,      \* per phone: the last thing it did with the server was a read
    \* What only the rules read:
    picked,     \* per phone: its leader picked the date's key, and that is not sent yet
    between,    \* the phone whose next save names the server's date after its song again, or "" while both go by one name
    started,    \* per phone: the server change its corrected name started on its way at
    planned,    \* the chords of the last key a leader picked for the date, and the server change that brought it
    undone      \* TRUE once a correction took a teammate's key back

vars == <<server, names, picks, edits, words, drops, nameOn, version, keyOn, shift, mine, asked, unheard, queue, wire, kept, refused, since, unread, fresh,
          picked, between, started, planned, undone>>

NoPick == [chords |-> 0, at |-> 1000]
\* again: it went before.  known: the server took it then.  said: the key it named, where `key` is the one in the answer.
Idle == [is |-> "idle", op |-> "none", name |-> 0, version |-> 0, by |-> "", key |-> 0, chords |-> 0, own |-> FALSE,
         song |-> FALSE, date |-> FALSE, now |-> 0, closed |-> FALSE, again |-> FALSE, known |-> FALSE, said |-> 0]

Init ==
    /\ server = [name |-> 0, version |-> 1, by |-> "", key |-> 0, songAt |-> 1, dateAt |-> 1, now |-> 1]
    /\ names = 0 /\ picks = 0 /\ edits = 0 /\ words = 0 /\ drops = 0
    /\ nameOn = [p \in People |-> 0] /\ version = [p \in People |-> 1] /\ keyOn = [p \in People |-> 0]
    /\ shift = [p \in People |-> 0] /\ mine = [p \in People |-> None] /\ asked = [p \in People |-> 0]
    /\ unheard = [p \in People |-> FALSE]
    /\ queue = [p \in People |-> <<>>] /\ wire = [p \in People |-> Idle] /\ refused = [p \in People |-> Idle]
    /\ kept = [p \in People |-> Idle]
    /\ since = [p \in People |-> 1] /\ unread = [p \in People |-> FALSE] /\ fresh = [p \in People |-> FALSE]
    /\ picked = [p \in People |-> FALSE] /\ started = [p \in People |-> 0]
    /\ between = "" /\ planned = [chords |-> 0, at |-> 1] /\ undone = FALSE

Waits(p, op) == \E i \in 1..Len(queue[p]) : queue[p][i] = op
DateWaits(p) == Waits(p, "key") \/ Waits(p, "lineup")
Add(q, op) == IF \E i \in 1..Len(q) : q[i] = op THEN q ELSE Append(q, op)
Without(q, op) == SelectSeq(q, LAMBDA o : o # op)
\* A change queued again is a new save.
Asked(p, op) == IF kept[p].op = op THEN [kept EXCEPT ![p] = Idle] ELSE kept

(***************************************************************************)
(* The leaders.                                                            *)
(***************************************************************************)
\* The library's song on p takes another name, and the dates p holds keep their chords.
Rename(p, name) ==
    /\ nameOn' = [nameOn EXCEPT ![p] = name]
    /\ keyOn' = [keyOn EXCEPT ![p] = @ + name - nameOn[p]]
    /\ shift' = [shift EXCEPT ![p] = @ + name - nameOn[p]]
    /\ queue' = [queue EXCEPT ![p] = Add(@, "song")]

Correct(p) ==
    /\ p \in Leaders /\ names < MaxNames /\ mine[p] = None
    /\ names' = names + 1
    /\ Rename(p, 10 * (names + 1))
    /\ UNCHANGED <<server, kept, picks, edits, words, drops, version, mine, asked, unheard, wire, since, unread, fresh, picked, between, started, planned, undone, refused>>

SaveWords(p) ==
    /\ p \in Leaders /\ words < MaxWords /\ mine[p] = None
    /\ words' = words + 1
    /\ queue' = [queue EXCEPT ![p] = Add(@, "song")]
    /\ UNCHANGED <<server, kept, names, picks, edits, drops, nameOn, version, keyOn, shift, mine, asked, unheard, wire, since, unread, fresh,
                   picked, between, started, planned, undone, refused>>

Pick(p) ==
    /\ p \in Leaders /\ picks < MaxPicks
    /\ picks' = picks + 1
    /\ keyOn' = [keyOn EXCEPT ![p] = nameOn[p] + picks + 1]
    /\ queue' = [queue EXCEPT ![p] = Add(@, "key")]
    /\ picked' = [picked EXCEPT ![p] = TRUE] /\ kept' = Asked(p, "key")
    /\ UNCHANGED <<server, names, edits, words, drops, nameOn, version, shift, mine, asked, unheard, wire, since, unread, fresh, between, started, planned, undone, refused>>

EditSetlist(p) ==
    /\ p \in Leaders /\ edits < MaxEdits
    /\ edits' = edits + 1
    /\ queue' = [queue EXCEPT ![p] = Add(@, "lineup")] /\ kept' = Asked(p, "lineup")
    /\ UNCHANGED <<server, names, picks, words, drops, nameOn, version, keyOn, shift, mine, asked, unheard, wire, since, unread, fresh,
                   picked, between, started, planned, undone, refused>>

\* "Your version or theirs"
ChooseMine(p) ==
    /\ mine[p] # None
    /\ Rename(p, mine[p])
    /\ version' = [version EXCEPT ![p] = asked[p]]
    /\ mine' = [mine EXCEPT ![p] = None]
    /\ UNCHANGED <<server, kept, names, picks, edits, words, drops, asked, unheard, wire, since, unread, fresh, picked, between, started, planned, undone, refused>>

ChooseTheirs(p) ==
    /\ mine[p] # None
    /\ mine' = [mine EXCEPT ![p] = None]
    /\ UNCHANGED <<server, kept, names, picks, edits, words, drops, nameOn, version, keyOn, shift, asked, unheard, queue, wire, since, unread, fresh,
                   picked, between, started, planned, undone, refused>>

(***************************************************************************)
(* Sending.                                                                *)
(***************************************************************************)
NameGoesNext(p) == queue[p] # <<>> /\ Head(queue[p]) = "song" /\ shift[p] # 0

Send(p) ==
    /\ queue[p] # <<>> /\ wire[p].is = "idle" /\ refused[p].is = "idle"
    /\ ReadsFirst /\ NameGoesNext(p) => fresh[p]
    /\ LET op == Head(queue[p])
           again == kept[p].is # "idle"
           key == keyOn[p] - (IF SendsServerName THEN shift[p] ELSE 0)
       IN
        /\ queue' = [queue EXCEPT ![p] = Tail(@)]
        /\ wire' = [wire EXCEPT ![p] = IF again THEN [kept[p] EXCEPT !.again = TRUE]
                        ELSE [Idle EXCEPT !.is = "sent", !.op = op, !.name = nameOn[p], !.version = version[p],
                        !.key = key, !.said = key, !.chords = keyOn[p] - nameOn[p], !.own = picked[p]]]
        /\ kept' = [kept EXCEPT ![p] = Idle]
        /\ unheard' = IF op = "song" THEN [unheard EXCEPT ![p] = TRUE] ELSE unheard
        \* A key picked since a setlist went is not in that setlist when it goes again.
        /\ picked' = IF op = "song" THEN picked ELSE [picked EXCEPT ![p] = again /\ op = "lineup" /\ @ /\ Waits(p, "key")]
        /\ started' = IF op = "song" /\ ~ReadsFirst THEN [started EXCEPT ![p] = server.now] ELSE started
        /\ fresh' = [fresh EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<server, names, picks, edits, words, drops, nameOn, version, keyOn, shift, mine, asked, since, unread, between, planned, undone, refused>>

ServerTakes(p) ==
    LET w == wire[p] IN
    /\ w.is = "sent"
    /\ IF w.op = "song"
       THEN IF w.version = server.version
            THEN /\ server' = [server EXCEPT !.name = w.name, !.version = @ + 1, !.by = p, !.now = @ + 1, !.songAt = server.now + 1]
                 /\ wire' = [wire EXCEPT ![p].is = "taken", ![p].version = server.version + 1, ![p].by = p]
                 /\ between' = IF w.name # server.name THEN p ELSE between
                 /\ UNCHANGED <<planned, undone>>
            ELSE /\ wire' = [wire EXCEPT ![p].is = "newer", ![p].name = server.name, ![p].version = server.version, ![p].by = server.by]
                 /\ UNCHANGED <<server, between, planned, undone, refused>>
       ELSE IF w.known
       THEN /\ wire' = [wire EXCEPT ![p].is = "taken", ![p].key = server.key, ![p].now = server.now]
            /\ UNCHANGED <<server, between, planned, undone>>
       ELSE /\ server' = [server EXCEPT !.key = w.key, !.now = @ + 1, !.dateAt = server.now + 1]
            /\ wire' = [wire EXCEPT ![p].is = "taken", ![p].now = server.now + 1]
            /\ between' = IF w.key - w.chords = server.name THEN "" ELSE p
            \* A setlist goes whole and the last save wins, so after one no picked key is left to keep; nor after a correction that was on
            \* its way when the key came.
            /\ LET takesBack == w.op = "key" /\ ~w.own /\ w.chords # planned.chords IN
                /\ planned' = IF w.own /\ w.op = "key" THEN [chords |-> w.chords, at |-> server.now + 1]
                              ELSE IF w.op = "lineup" \/ takesBack THEN NoPick ELSE planned
                /\ undone' = (undone \/ (takesBack /\ planned.at <= started[p]))
    /\ UNCHANGED <<names, picks, edits, words, drops, nameOn, version, keyOn, shift, mine, asked, unheard, queue, kept, since, unread, fresh, picked, started, refused>>

Hear(p) ==
    LET w == wire[p]
        says == keyOn[p] - shift[p]
        \* The server has the key under the name it had when it went, and this phone read the corrected one since.
        old == AgainFollows /\ w.again /\ w.key = w.said /\ says # w.said
        \* A key that waits to say once more what went with the setlist gives way to the one a teammate saved since.
        yields == w.again /\ w.op = "lineup" /\ w.key # w.said /\ says = w.said
        edited == w.op = "lineup" /\ Waits(p, "lineup")
    IN
    /\ w.is \in {"taken", "newer"}
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ picked' = [picked EXCEPT ![p] = @ /\ ~(w.op # "song" /\ yields /\ ~edited)]
    /\ started' = [started EXCEPT ![p] = IF w.op # "song" /\ old /\ ~edited THEN w.now ELSE @]
    /\ CASE w.op # "song" -> /\ unread' = [unread EXCEPT ![p] = TRUE]
                             /\ queue' = [queue EXCEPT ![p] = IF edited THEN @ ELSE IF old THEN Add(@, "key")
                                                              ELSE IF yields THEN Without(@, "key") ELSE @]
                             /\ UNCHANGED <<version, shift, unheard, fresh, refused>>
         \* The server's name is this phone's, or an earlier save of it. When that is news to this phone, the dates' keys go too.
         [] w.op = "song" /\ (w.is = "taken" \/ (unheard[p] /\ w.by = p)) ->
                             /\ version' = [version EXCEPT ![p] = w.version]
                             /\ unheard' = [unheard EXCEPT ![p] = FALSE]
                             /\ shift' = [shift EXCEPT ![p] = nameOn[p] - w.name]
                             /\ queue' = [queue EXCEPT ![p] = IF shift[p] = nameOn[p] - w.name THEN @ ELSE Add(@, "key")]
                             /\ UNCHANGED <<unread, fresh, refused>>
         [] OTHER ->         /\ refused' = [refused EXCEPT ![p] = w]
                             /\ fresh' = [fresh EXCEPT ![p] = FALSE]
                             /\ UNCHANGED <<version, shift, unheard, queue, unread>>
    /\ UNCHANGED <<server, kept, names, picks, edits, words, drops, nameOn, keyOn, mine, asked, since, between, planned, undone>>

\* Theirs is the library's until the person picks, and the dates here take its name.
Ask(p) ==
    LET w == refused[p] IN
    /\ w.is = "newer" /\ wire[p].is = "idle" /\ (ReadsFirst => fresh[p])
    /\ refused' = [refused EXCEPT ![p] = Idle]
    /\ nameOn' = [nameOn EXCEPT ![p] = w.name]
    /\ keyOn' = [keyOn EXCEPT ![p] = @ + w.name - nameOn[p]]
    /\ shift' = [shift EXCEPT ![p] = 0]
    /\ mine' = [mine EXCEPT ![p] = nameOn[p]]
    /\ asked' = [asked EXCEPT ![p] = w.version]
    /\ version' = [version EXCEPT ![p] = w.version]
    /\ unheard' = [unheard EXCEPT ![p] = FALSE]
    /\ LET left == Without(queue[p], "song") IN queue' = [queue EXCEPT ![p] = IF shift[p] = nameOn[p] - w.name THEN left ELSE Add(left, "key")]
    /\ UNCHANGED <<server, kept, names, picks, edits, words, drops, wire, since, unread, fresh, picked, between, started, planned, undone>>

LoseAnswer(p) ==
    /\ wire[p].is \in {"sent", "taken", "newer"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ queue' = [queue EXCEPT ![p] = <<wire[p].op>> \o Without(@, wire[p].op)]
    /\ picked' = [picked EXCEPT ![p] = @ \/ wire[p].own]
    \* Queued again while it was on its way, it is a new save.
    /\ kept' = IF wire[p].op = "song" \/ Waits(p, wire[p].op) THEN kept
               ELSE [kept EXCEPT ![p] = [wire[p] EXCEPT !.is = "sent", !.key = wire[p].said, !.known = @ \/ wire[p].is = "taken"]]
    /\ UNCHANGED <<server, names, picks, edits, words, nameOn, version, keyOn, shift, mine, asked, unheard, since, unread, fresh,
                   between, started, planned, undone, refused>>

(***************************************************************************)
(* Reading: after the queue is sent, right before a corrected name, and    *)
(* while the group is not open.                                            *)
(***************************************************************************)
Read(p) ==
    /\ wire[p].is = "idle"
    /\ ReadsBetween \/ between \in {"", p}
    /\ \/ queue[p] = <<>> /\ refused[p].is = "idle" /\ since[p] < server.now
       \/ ReadsFirst /\ (NameGoesNext(p) \/ refused[p].is = "newer") /\ ~fresh[p]
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "read", !.name = server.name, !.version = server.version, !.by = server.by,
                    !.key = server.key, !.song = server.songAt > since[p], !.date = server.dateAt > since[p], !.now = server.now]]
    /\ started' = IF NameGoesNext(p) \/ refused[p].is = "newer" THEN [started EXCEPT ![p] = server.now] ELSE started
    /\ UNCHANGED <<server, kept, names, picks, edits, words, drops, nameOn, version, keyOn, shift, mine, asked, unheard, queue, since, unread, fresh,
                   picked, between, planned, undone, refused>>

\* The group is not open. Songs come whole, and a date counts as changed when the server changed it since the read before.
ReadClosed(p) ==
    /\ ReadsClosed /\ wire[p].is = "idle" /\ refused[p].is = "idle"
    /\ ReadsBetween \/ between \in {"", p}
    /\ since[p] < server.now
    /\ wire' = [wire EXCEPT ![p] = [Idle EXCEPT !.is = "read", !.name = server.name, !.version = server.version, !.by = server.by,
                    !.key = server.key, !.song = TRUE, !.date = server.dateAt > since[p], !.now = server.now, !.closed = TRUE]]
    /\ UNCHANGED <<server, kept, names, picks, edits, words, drops, nameOn, version, keyOn, shift, mine, asked, unheard, queue, since, unread, fresh,
                   picked, between, started, planned, undone, refused>>

HearRead(p) ==
    LET w == wire[p]
        songWaits == Waits(p, "song") \/ refused[p].is = "newer"
        \* How far the server's name moved under this phone, and how far this phone's own is from it now.
        moved == IF ~w.song \/ (w.closed /\ ~ClosedFollows) THEN 0 ELSE IF songWaits THEN shift[p] - (nameOn[p] - w.name) ELSE w.name - nameOn[p]
        left == IF songWaits /\ w.song /\ (ClosedFollows \/ ~w.closed) THEN nameOn[p] - w.name ELSE shift[p]
        held == IF songWaits \/ ~DateWaits(p) \/ ~WaitingFollows THEN keyOn[p] ELSE keyOn[p] + moved
        \* The date still has the key this phone sent before it knew the new name.
        stale == SentFollows /\ unread[p] /\ moved # 0 /\ w.key = keyOn[p] - shift[p]
        \* The server's date still goes by the name before, whoever corrected it.
        behind == HeldFollows /\ p \in Leaders /\ moved # 0 /\ ~DateWaits(p)
        follows == IF w.date THEN stale ELSE behind
        \* The date comes with its key: it changed, or the whole list came and no change of it waits here now.
        listed == w.date \/ (w.closed /\ ~DateWaits(p) /\ ~follows)
    IN
    /\ w.is = "read"
    /\ wire' = [wire EXCEPT ![p] = Idle]
    /\ fresh' = [fresh EXCEPT ![p] = @ \/ ~w.closed]
    /\ shift' = [shift EXCEPT ![p] = left]
    /\ nameOn' = [nameOn EXCEPT ![p] = IF w.song /\ ~songWaits THEN w.name ELSE @]
    /\ version' = [version EXCEPT ![p] = IF w.song /\ ~songWaits THEN w.version ELSE @]
    /\ IF w.date /\ DateWaits(p)
       THEN /\ keyOn' = [keyOn EXCEPT ![p] = held]
            /\ UNCHANGED <<since, unread, queue, started>>
       ELSE /\ since' = [since EXCEPT ![p] = IF w.closed THEN @ ELSE w.now]
            \* A read of the group while it is not open looks at the dates' keys only when a name moved.
            /\ unread' = [unread EXCEPT ![p] = @ /\ ~(w.date /\ (w.closed => moved # 0 \/ shift[p] # 0))]
            /\ keyOn' = [keyOn EXCEPT ![p] = IF listed THEN w.key + left + (IF stale THEN moved ELSE 0)
                                                       ELSE held + (IF behind /\ ~songWaits THEN moved ELSE 0)]
            /\ queue' = [queue EXCEPT ![p] = IF follows THEN Add(@, "key") ELSE @]
            /\ started' = [started EXCEPT ![p] = IF follows THEN w.now ELSE @]
    /\ UNCHANGED <<server, kept, names, picks, edits, words, drops, mine, asked, unheard, picked, between, planned, undone, refused>>

Next == \E p \in People :
    \/ Correct(p) \/ SaveWords(p) \/ Pick(p) \/ EditSetlist(p) \/ ChooseMine(p) \/ ChooseTheirs(p)
    \/ Send(p) \/ ServerTakes(p) \/ Hear(p) \/ Ask(p) \/ LoseAnswer(p) \/ Read(p) \/ ReadClosed(p) \/ HearRead(p)

Spec == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
Quiet(p) == queue[p] = <<>> /\ wire[p].is = "idle" /\ refused[p].is = "idle" /\ since[p] = server.now

CorrectionMovesNoChord == (\A p \in People : Quiet(p)) => server.key - server.name \in 0..picks

TeammatesKeyStays == ~undone

PhonesAgree == \A p \in People : Quiet(p) => nameOn[p] = server.name /\ keyOn[p] = server.key

\* The good outcome can happen: the name is corrected twice and a key picked, and every phone plays the key picked.
NotAllCorrected ==
    ~(/\ \A p \in People : Quiet(p) /\ mine[p] = None
      /\ server.name = 10 * MaxNames /\ picks = 1 /\ server.key = server.name + 1)
=============================================================================
