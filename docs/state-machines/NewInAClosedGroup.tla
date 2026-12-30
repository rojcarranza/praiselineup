-------------------------- MODULE NewInAClosedGroup --------------------------
(***************************************************************************)
(* A new song or church event a leader adds to a group on their phone,     *)
(* and what the phone lists for that group while it opens another one and  *)
(* reads the groups that are not open.                                     *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, Sync):                    *)
(*                                                                         *)
(*   StandsOnce       A new song or event stands once in its group on the  *)
(*                    phone that made it, until somebody removes it.       *)
(*   RefusedStays     One the server refused stays in its group on the     *)
(*                    phone that made it, also while another group is open,*)
(*                    until it is sent again or deleted.                   *)
(*   RemovedStaysAway One removed on that phone is not listed there again. *)
(*   AllShown         Once the network stays, the phone comes to list what *)
(*                    the server holds, other leaders' things included.    *)
(*                                                                         *)
(* It covers SyncState.takeable, Store.applyParkedSongs and                *)
(* applyParkedEvents, SavedState.renameSong and renameEvent,               *)
(* Store.refuseSending, removeSong and deleteGroupEvent, and the order of  *)
(* SyncEngine.round: the open group sends and then reads, and a group that *)
(* is not open is read and then sent. After a refusal in a group that is   *)
(* not open the round reads that group once more (SyncEngine.flushOthers): *)
(* here that is a next round, which begins with the read.                  *)
(*                                                                         *)
(* The server answers a first save sent again with the thing it made       *)
(* (FirstSave, MadeOnce), also after a refusal, since the phone keeps the  *)
(* save's key then. Its lists do not say which key made a row.             *)
(*                                                                         *)
(* A save can be refused after the server made the thing: the answer was   *)
(* lost, and the person lost the role that adds it. The phone cannot tell  *)
(* then which listed row is its own, so the thing made here and the        *)
(* server's copy both stand until it is sent again or deleted. StandsOnce  *)
(* leaves that case out, and RemovedStaysAway the server's copy in it: a   *)
(* removal the server would not take shows the thing again.                *)
(*                                                                         *)
(* Left out: words and edits (FirstSave, SongSync); a refused removal;     *)
(* another leader removing the new thing; a read of the groups that runs   *)
(* beside a round; dates, which SavedState.applyDateList holds to the same *)
(* rule (DatesAndFeed).                                                    *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS
    MaxFails,      \* requests or answers that are lost, a closed app among them
    MaxSwitches,   \* times the person opens this group or another
    MaxRefusals,   \* saves the server refuses for good
    KeepsRefused,  \* TRUE: a read of the closed group keeps the thing made here that no save waits for and no list holds (as built)
    HoldsBack,     \* TRUE: while a first save is not answered, a read of the closed group takes no row the phone does not know (as built)
    TakesPlace,    \* TRUE: the answer drops a row that already has the server's id (as built)
    KeepsPlace,    \* TRUE: that read leaves the open group's own cursor where it was (as built)
    OldTwin        \* TRUE: starts as a phone an earlier version left with the server's copy beside the new thing

VARIABLES
    open,      \* the group is the one open on the phone
    row,       \* the phone's own row: "none", "local" with an id of its own, "named" with the server's id
    removed,   \* it was removed here: the row is hidden until the removal is answered
    twin,      \* the server's copy stands on the phone as a row of its own
    other,     \* another leader's thing stands on the phone
    save, del, \* the first save and the removal waiting in the queue
    started,   \* a first save left this phone and was not answered
    refused,   \* the server refused the thing here, and nobody sent it again or deleted it since
    server,    \* the server's copy: "none", "there" or "gone"
    theirs,    \* another leader added a thing
    unseen,    \* what changed on the server since the cursor of the open group's reads
    round,     \* "none", or the round's step: "read" (the closed group), "send" or "pull" (the open group)
    req,       \* the send on its way: "none", "save", "saved", "delete" or "deleted"
    list,      \* the read on its way: [is, mine, theirs]
    spent

phone == <<open, row, removed, twin, other>>
queue == <<save, del, started, refused>>
srv == <<server, theirs, unseen>>
net == <<round, req, list>>
vars == <<phone, queue, srv, net, spent>>

NoList == [is |-> FALSE, mine |-> FALSE, theirs |-> FALSE]
Shown == (IF row # "none" /\ ~removed THEN 1 ELSE 0) + (IF twin THEN 1 ELSE 0)
Waits == save \/ del

TypeOK ==
    /\ {open, removed, twin, other, save, del, started, refused, theirs} \subseteq BOOLEAN
    /\ row \in {"none", "local", "named"} /\ server \in {"none", "there", "gone"}
    /\ unseen \subseteq {"mine", "theirs"} /\ round \in {"none", "read", "send", "pull"}
    /\ req \in {"none", "save", "saved", "refused", "delete", "deleted"}
    /\ list \in [is : BOOLEAN, mine : BOOLEAN, theirs : BOOLEAN]
    /\ spent \in [fails : 0..MaxFails, switches : 0..MaxSwitches, refusals : 0..MaxRefusals]

Init ==
    /\ theirs = FALSE /\ other = FALSE /\ removed = FALSE /\ del = FALSE /\ refused = FALSE
    /\ round = "none" /\ req = "none" /\ list = NoList /\ spent = [fails |-> 0, switches |-> 0, refusals |-> 0]
    /\ IF OldTwin
         THEN open = FALSE /\ row = "local" /\ twin = TRUE /\ save = TRUE /\ started = TRUE /\ server = "there" /\ unseen = {"mine"}
         ELSE open = TRUE /\ row = "none" /\ twin = FALSE /\ save = FALSE /\ started = FALSE /\ server = "none" /\ unseen = {}

\* ---- People ----

Add ==
    /\ open /\ row = "none" /\ ~removed /\ server = "none"
    /\ row' = "local" /\ save' = TRUE
    /\ UNCHANGED <<open, removed, twin, other, del, started, refused, srv, net, spent>>

\* Edit and save, or a setlist that plays the song.
SendAgain ==
    /\ open /\ refused /\ refused' = FALSE /\ save' = TRUE
    /\ UNCHANGED <<phone, del, started, srv, net, spent>>

\* One the server never heard of only leaves the phone; after a first save started, the removal follows it.
Remove ==
    /\ open /\ row # "none" /\ ~removed /\ removed' = TRUE /\ refused' = FALSE
    /\ IF row = "local" /\ ~started
         THEN row' = "none" /\ save' = FALSE /\ UNCHANGED del
         ELSE del' = TRUE /\ UNCHANGED <<row, save>>
    /\ UNCHANGED <<open, twin, other, started, srv, net, spent>>

TheyAdd ==
    /\ ~theirs /\ theirs' = TRUE /\ unseen' = unseen \cup {"theirs"}
    /\ UNCHANGED <<phone, queue, server, net, spent>>

Switch ==
    /\ spent.switches < MaxSwitches /\ spent' = [spent EXCEPT !.switches = @ + 1]
    /\ open' = ~open
    /\ UNCHANGED <<row, removed, twin, other, queue, srv, net>>

\* ---- A round ----

\* A light round leaves the closed groups' read out.
Start ==
    /\ round = "none"
    /\ round' \in IF open THEN {"send"} ELSE {"read", "send"}
    /\ UNCHANGED <<phone, queue, srv, req, list, spent>>

Ask ==
    /\ round \in {"read", "pull"} /\ ~list.is
    /\ list' = IF round = "read" THEN [is |-> TRUE, mine |-> server = "there", theirs |-> theirs]
               ELSE [is |-> TRUE, mine |-> "mine" \in unseen /\ server = "there", theirs |-> "theirs" \in unseen]
    /\ unseen' = IF round = "pull" \/ ~KeepsPlace THEN {} ELSE unseen
    /\ UNCHANGED <<phone, queue, server, theirs, round, req, spent>>

\* The list for the closed group replaces its rows. A row a change here waits for stays as the person left it, and a group opened
\* meanwhile keeps its own rows.
TakeRead ==
    /\ round = "read" /\ list.is /\ list' = NoList /\ round' = "send"
    /\ IF open THEN UNCHANGED phone
       ELSE LET holds == HoldsBack /\ started /\ Waits
            IN  /\ other' = (list.theirs /\ (holds => other))
                /\ twin' = (row # "named" /\ list.mine /\ (holds => twin))
                /\ row' = IF ~Waits /\ ((row = "named" /\ ~list.mine) \/ (row = "local" /\ ~KeepsRefused)) THEN "none" ELSE row
                /\ UNCHANGED <<open, removed>>
    /\ UNCHANGED <<queue, srv, req, spent>>

\* The open group's answer adds and changes rows, by id.
TakePull ==
    /\ round = "pull" /\ list.is /\ list' = NoList /\ round' = "none"
    /\ other' = (other \/ list.theirs)
    /\ twin' = (twin \/ (list.mine /\ row # "named"))
    /\ UNCHANGED <<open, row, removed, queue, srv, req, spent>>

\* The phone notes a first save before it leaves.
SendSave ==
    /\ round = "send" /\ req = "none" /\ save /\ req' = "save" /\ started' = TRUE
    /\ UNCHANGED <<phone, save, del, refused, srv, round, list, spent>>
SendDelete ==
    /\ round = "send" /\ req = "none" /\ del /\ ~save /\ row = "named" /\ req' = "delete"
    /\ UNCHANGED <<phone, queue, srv, round, list, spent>>
\* The save the removal waited behind was refused: there is no id to ask the server with, so the row only leaves the phone.
DropRemoved ==
    /\ round = "send" /\ req = "none" /\ del /\ ~save /\ row = "local" /\ row' = "none" /\ del' = FALSE
    /\ UNCHANGED <<open, removed, twin, other, save, started, refused, srv, net, spent>>

Arrive ==
    \/ /\ req = "save" /\ req' = "saved"
       /\ IF server = "none" THEN server' = "there" /\ unseen' = unseen \cup {"mine"} ELSE UNCHANGED <<server, unseen>>
       /\ UNCHANGED <<phone, queue, theirs, round, list, spent>>
    \/ /\ req = "save" /\ req' = "refused" /\ spent.refusals < MaxRefusals /\ spent' = [spent EXCEPT !.refusals = @ + 1]
       /\ UNCHANGED <<phone, queue, srv, round, list>>
    \/ /\ req = "delete" /\ req' = "deleted" /\ server' = "gone" /\ unseen' = unseen \cup {"mine"}
       /\ UNCHANGED <<phone, queue, theirs, round, list, spent>>

HearSaved ==
    /\ req = "saved" /\ req' = "none" /\ row' = "named" /\ save' = FALSE /\ started' = FALSE
    /\ twin' = (twin /\ ~TakesPlace)
    /\ UNCHANGED <<open, removed, other, del, refused, srv, round, list, spent>>
\* The save leaves the queue, and the next pull reads the whole group.
HearRefused ==
    /\ req = "refused" /\ req' = "none" /\ save' = FALSE /\ started' = FALSE /\ refused' = ~removed
    /\ unseen' = unseen \cup (IF server = "there" THEN {"mine"} ELSE {}) \cup (IF theirs THEN {"theirs"} ELSE {})
    /\ UNCHANGED <<phone, del, server, theirs, round, list, spent>>
HearDeleted ==
    /\ req = "deleted" /\ req' = "none" /\ row' = "none" /\ del' = FALSE
    /\ UNCHANGED <<open, removed, twin, other, save, started, refused, srv, round, list, spent>>

\* Everything is sent. The group whose round this is was open when it started.
Sent ==
    /\ round = "send" /\ req = "none" /\ ~Waits
    /\ round' = IF open THEN "pull" ELSE "none"
    /\ UNCHANGED <<phone, queue, srv, req, list, spent>>

\* The network goes, the server is down or the app is closed: the round ends, and what waits stays. The server may have it already.
Lose ==
    /\ round # "none" /\ spent.fails < MaxFails /\ spent' = [spent EXCEPT !.fails = @ + 1]
    /\ round' = "none" /\ req' = "none" /\ list' = NoList
    /\ unseen' = IF round = "pull" /\ list.is THEN {"mine", "theirs"} \cap (unseen \cup {"mine"} \cup (IF theirs THEN {"theirs"} ELSE {})) ELSE unseen
    /\ UNCHANGED <<phone, queue, server, theirs>>

Round == Ask \/ TakeRead \/ TakePull \/ SendSave \/ SendDelete \/ DropRemoved \/ Arrive \/ HearSaved \/ HearRefused \/ HearDeleted \/ Sent
Next == Add \/ SendAgain \/ Remove \/ TheyAdd \/ Switch \/ Start \/ Round \/ Lose
\* Rounds go on, and those that read the closed groups among them.
FullRound == Start /\ round' = (IF open THEN "send" ELSE "read")
Spec == Init /\ [][Next]_vars /\ WF_vars(Round) /\ SF_vars(FullRound)

\* ---- The rules ----

\* The server made the thing and then refused the save sent again: the phone cannot tell that a listed row is its own.
Unknowable == spent.refusals > 0 /\ server = "there" /\ row # "named"

\* A phone that starts with both rows holds them until the answer comes.
StandsOnce == (OldTwin /\ started) \/ Unknowable \/ (Shown <= 1 /\ (row # "none" /\ ~removed => Shown = 1))
RefusedStays == refused => row = "local" /\ ~removed
RemovedStaysAway == (removed /\ ~OldTwin /\ ~Unknowable) => Shown = 0
AllShown == <>[](other = theirs /\ Shown = (IF server = "there" THEN 1 ELSE 0) + (IF refused THEN 1 ELSE 0))

\* Reached on purpose: the answer was lost, the closed group was read while the save waited, another leader added a thing, and the phone lists both once.
NotBothOnce == ~(spent.fails > 0 /\ spent.switches > 0 /\ ~open /\ row = "named" /\ Shown = 1 /\ other /\ round = "none")

\* Reached on purpose: the server refused it, another group was open while its own was read, and sent again it stands once.
NotSentAgain == ~(spent.refusals > 0 /\ spent.switches > 1 /\ row = "named" /\ ~removed /\ Shown = 1 /\ other /\ round = "none")
=============================================================================
