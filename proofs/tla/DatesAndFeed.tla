---------------------------- MODULE DatesAndFeed ----------------------------
(***************************************************************************)
(* One phone, the server's copy of one group's dates, church events and    *)
(* feed, and everybody else who changes them.                              *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md, 6.6, rule 23):                  *)
(*                                                                         *)
(*   R28  A phone with nothing left to send that has read the server since *)
(*        its last change shows the dates and church events the server     *)
(*        holds.                                                           *)
(*   R29  A phone with nothing left to send that has read the server since *)
(*        its last change shows the feed the server holds.                 *)
(*                                                                         *)
(* And one the change that waits needs (docs/TECH-SPEC.md, Sync):          *)
(*                                                                         *)
(*   MineStays  A date this person changed, whose change waits or is on    *)
(*              its way, is shown as they left it, also while another      *)
(*              group is open.                                             *)
(*                                                                         *)
(* What the words mean here:                                               *)
(*                                                                         *)
(*   Left to send  A change waits or is on its way, or was refused and     *)
(*                 stands on the phone marked Not sent.                    *)
(*   Has read      The phone asked for that kind of row after anybody      *)
(*                 last changed one on the server, and after the server    *)
(*                 answered this phone's own last change. A light round    *)
(*                 reads the dates; only a full round reads who is in the  *)
(*                 group, this person's role and the feed. For R28 the     *)
(*                 phone has read the members and the role since their     *)
(*                 last change too, as they decide which dates the server  *)
(*                 gives this person.                                      *)
(*   Holds         What the server gives this person: a date never         *)
(*                 published only reaches leaders. A post the person       *)
(*                 reported, or by somebody they blocked, is hidden on     *)
(*                 purpose and left out.                                   *)
(*                                                                         *)
(* It covers SyncEngine.round, flush and pull, Store.refuseSending,        *)
(* SavedState.applyChanges, applyDateList, applyEvents and applyFeed,      *)
(* Store.remove, Store.open(group:) and AccountModel.refreshGroups.        *)
(*                                                                         *)
(* The app keeps in `DateList` whether the whole date list is due, apart   *)
(* from the count the next read asks from. Here both are `since`: 0 is due.*)
(*                                                                         *)
(* A date made here has an id of the phone's own until the server answers  *)
(* its first save. When that answer was lost, a read can bring the         *)
(* server's copy of it, which the phone shows beside its own (`beside`).   *)
(*                                                                         *)
(* A row of `Dates` is a date or a church event: the two are sent, refused *)
(* and read the same way, but an event has no part and no draft.           *)
(*                                                                         *)
(* Left out: two groups at once (the group here is the open one or it is   *)
(* not), a group opened while a round runs, setlists, a change made        *)
(* between the two requests of one read (what changed, then the whole      *)
(* date list), a post the server refuses, an update the app needs, and     *)
(* signing out (SessionGroups).                                            *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    MaxTheirs,        \* changes other people make to dates, members and roles
    MaxTheirPosts,    \* changes other people make to the feed
    MaxMine,          \* changes this person makes to dates
    MaxMyPosts,       \* and to the feed
    MaxFails,         \* requests or answers that are lost
    MaxSwitches,      \* times the person opens this group or another
    ReadsWhole,       \* TRUE: once the members and the role are read, every date is read again, and one the server does not give this person leaves
    MarksRefused,     \* TRUE: a new date the server refused is marked Not sent
    ShowsPostAgain,   \* TRUE: a post whose removal was refused shows again
    KeepsHomesRead,   \* TRUE: what Home read of a group that is not open is what opening it shows
    AsksAgain,        \* TRUE: a date left out of a read because a change of it waits is asked for again
    RereadsRefused    \* TRUE: after a refusal the next read asks for everything

Dates == {"old", "new"}      \* "new" is on nobody's phone at the start
Posts == {"theirs", "mine"}
Nobody == "nobody"
Newcomer == "newcomer"
NoRow == [is |-> "none", words |-> 0, part |-> Nobody]
NoSend == [is |-> "none", row |-> "none", heard |-> "none"]
NoAnswer == [is |-> "none", rows |-> [d \in Dates |-> NoRow], whole |-> FALSE, at |-> 0]

VARIABLES
    clock,      \* server: counts every change
    dates,      \* server: [is, words, part, draft, at] of each date
    group,      \* server: [joined, leads, at]: whether the newcomer is in the group, and this person's role
    posts,      \* server: "none", "there" or "gone"
    postsAt,    \* server: the feed's last change
    rows,       \* phone: [is, words, part]; "local" has never been answered by the server, "marked" was refused
    tried,      \* phone: the words a new date's first save went with, 0 for not tried or once it was answered
    beside,     \* phone: the server's copy of a date the phone does not know to be its own
    home,       \* phone: Home's own list of this group's dates while another group is open
    feed,       \* phone: "none", "local" or "held" for each post
    removed,    \* phone: posts this person removed here
    queue,      \* phone: changes waiting, [is, row]
    sending,    \* phone: the change on its way and the server's word on it
    knows,      \* phone: [joined, leads] as it last read them
    since,      \* phone: the server's count its next read asks from, 0 for everything
    open,       \* phone: whether this group is the open one
    round,      \* phone: what its sync round does next
    full,       \* phone: whether that round is a full one
    answer,     \* the read's answer on its way
    leftOut,    \* phone: whether this round left a date out
    read,       \* the server's count at the phone's last read of the dates, the members and the feed; 0 once a change of its own was answered
    words,      \* counts edits, so each has words of its own
    spent       \* how often each bounded thing happened

vars == <<clock, dates, group, posts, postsAt, rows, tried, beside, home, feed, removed, queue, sending, knows, since, open, round, full, answer,
          leftOut, read, words, spent>>
server == <<clock, dates, group, posts, postsAt>>

Init ==
    /\ clock = 1
    /\ dates = [d \in Dates |-> IF d = "old" THEN [is |-> "there", words |-> 1, part |-> Nobody, draft |-> FALSE, at |-> 1]
                                ELSE [is |-> "none", words |-> 0, part |-> Nobody, draft |-> FALSE, at |-> 0]]
    /\ group = [joined |-> FALSE, leads |-> TRUE, at |-> 1]
    /\ posts = [p \in Posts |-> IF p = "theirs" THEN "there" ELSE "none"]
    /\ postsAt = 1
    /\ rows = [d \in Dates |-> IF d = "old" THEN [is |-> "held", words |-> 1, part |-> Nobody] ELSE NoRow]
    /\ tried = [d \in Dates |-> 0]
    /\ beside = [d \in Dates |-> NoRow]
    /\ home = [d \in Dates |-> NoRow]
    /\ feed = [p \in Posts |-> IF p = "theirs" THEN "held" ELSE "none"]
    /\ removed = {}
    /\ queue = {}
    /\ sending = NoSend
    /\ knows = [joined |-> FALSE, leads |-> TRUE]
    /\ since = 1
    /\ open = TRUE
    /\ round = "none"
    /\ full = FALSE
    /\ answer = NoAnswer
    /\ leftOut = FALSE
    /\ read = [dates |-> 1, group |-> 1, feed |-> 1]
    /\ words = 1
    /\ spent = [theirs |-> 0, theirPosts |-> 0, mine |-> 0, myPosts |-> 0, fails |-> 0, switches |-> 0]

May(what, max) == spent[what] < max
Spend(what) == spent' = [spent EXCEPT ![what] = @ + 1]

-----------------------------------------------------------------------------
(* What the server gives this person, and what the phone shows them.       *)

Gives(d) == dates[d].is = "there" /\ (dates[d].draft => group.leads)
AsRow(d) == [is |-> "held", words |-> dates[d].words, part |-> dates[d].part]
Held(d) == IF Gives(d) THEN AsRow(d) ELSE NoRow
Seen(row) == IF row.is = "none" THEN NoRow ELSE [row EXCEPT !.is = "held"]
Shown(d) == Seen(IF open THEN rows[d] ELSE home[d])

ShownPosts == {p \in Posts : feed[p] /= "none" /\ p \notin removed}
HeldPosts == {p \in Posts : posts[p] = "there"}

Ops(row) == {op \in queue \cup {sending} : op.row = row}
\* The date goes by the phone's own id: its first save was not answered, and it may be deleted here meanwhile.
Own(d) == rows[d].is \in {"local", "marked"} \/ (rows[d].is = "none" /\ tried[d] /= 0)
SaveWaits(d) == \E op \in queue : op.row = d /\ op.is = "save"
LeftToSend == queue /= {} \/ sending /= NoSend
LastDate == CHOOSE at \in {dates[d].at : d \in Dates} : \A d \in Dates : dates[d].at <= at

TypeOK ==
    /\ \A d \in Dates : /\ dates[d].is \in {"none", "there", "gone"} /\ rows[d].is \in {"none", "local", "held", "marked"}
                          /\ home[d].is \in {"none", "local", "held", "marked"} /\ {dates[d].part, rows[d].part} \subseteq {Nobody, Newcomer}
                          /\ (rows[d].is = "marked" => Ops(d) = {}) /\ (beside[d] /= NoRow => Own(d))
    /\ \A p \in Posts : posts[p] \in {"none", "there", "gone"} /\ feed[p] \in {"none", "local", "held"}
    /\ removed \subseteq Posts
    /\ since \in 0..clock
    /\ round \in {"none", "home", "send", "group", "ask", "feed", "takeFeed"}

R28 ==
    (~LeftToSend /\ (\A d \in Dates : rows[d].is /= "marked") /\ read.dates >= LastDate /\ read.dates >= group.at /\ read.group >= group.at)
        => \A d \in Dates : Shown(d) = Held(d)

MineStays == \A d \in Dates : Ops(d) /= {} => Shown(d) = Seen(rows[d])

R29 ==
    (~LeftToSend /\ open /\ read.feed >= postsAt) => ShownPosts = HeldPosts

-----------------------------------------------------------------------------
(* Everybody else. *)

TheirDate(d, row) ==
    /\ May("theirs", MaxTheirs)
    /\ Spend("theirs")
    /\ clock' = clock + 1
    /\ dates' = [dates EXCEPT ![d] = [row EXCEPT !.at = clock + 1]]
    /\ UNCHANGED <<group, posts, postsAt, rows, tried, beside, home, feed, removed, queue, sending, knows, since, open, round, full, answer, leftOut, read>>

TheirEdit(d) == dates[d].is = "there" /\ words' = words + 1 /\ TheirDate(d, [dates[d] EXCEPT !.words = words + 1])
TheirAssign(d) == dates[d].is = "there" /\ group.joined /\ dates[d].part = Nobody /\ UNCHANGED words /\ TheirDate(d, [dates[d] EXCEPT !.part = Newcomer])
TheirRemove(d) == dates[d].is = "there" /\ UNCHANGED words /\ TheirDate(d, [dates[d] EXCEPT !.is = "gone"])
\* Another leader plans a date and has not published it; it is the "new" one when this phone made none.
TheirDraft == dates["new"].is = "none" /\ rows["new"].is = "none" /\ tried["new"] = 0 /\ Ops("new") = {}
              /\ words' = words + 1
              /\ TheirDate("new", [is |-> "there", words |-> words + 1, part |-> Nobody, draft |-> TRUE, at |-> 0])
TheirPublish(d) == dates[d].is = "there" /\ dates[d].draft /\ UNCHANGED words /\ TheirDate(d, [dates[d] EXCEPT !.draft = FALSE])

TheirGroup(now) ==
    /\ May("theirs", MaxTheirs)
    /\ Spend("theirs")
    /\ clock' = clock + 1
    /\ group' = [now EXCEPT !.at = clock + 1]
    /\ UNCHANGED <<dates, posts, postsAt, rows, tried, beside, home, feed, removed, queue, sending, knows, since, open, round, full, answer, leftOut, read, words>>
Join == ~group.joined /\ TheirGroup([group EXCEPT !.joined = TRUE])
NewRole == TheirGroup([group EXCEPT !.leads = ~group.leads])

TheirPost ==
    /\ May("theirPosts", MaxTheirPosts)
    /\ Spend("theirPosts")
    /\ \E p \in Posts : posts[p] = "there" /\ posts' = [posts EXCEPT ![p] = "gone"]
    /\ clock' = clock + 1
    /\ postsAt' = clock + 1
    /\ UNCHANGED <<dates, group, rows, tried, beside, home, feed, removed, queue, sending, knows, since, open, round, full, answer, leftOut, read, words>>

Theirs == (\E d \in Dates : TheirEdit(d) \/ TheirAssign(d) \/ TheirRemove(d) \/ TheirPublish(d)) \/ TheirDraft \/ Join \/ NewRole \/ TheirPost

-----------------------------------------------------------------------------
(* What the person does, also while a round runs. Only a leader's screens change dates.*)

MyDate == /\ open /\ knows.leads /\ May("mine", MaxMine) /\ Spend("mine")
          /\ UNCHANGED <<server, tried, beside, home, feed, removed, sending, knows, since, open, round, full, answer, leftOut, read>>

Plan == rows["new"].is = "none" /\ dates["new"].is = "none" /\ tried["new"] = 0 /\ Ops("new") = {}
        /\ rows' = [rows EXCEPT !["new"] = [is |-> "local", words |-> words + 1, part |-> Nobody]]
        /\ words' = words + 1 /\ queue' = queue \cup {[is |-> "save", row |-> "new", heard |-> "none"]} /\ MyDate
\* An edit of a marked date sends it again, with the key of its first save, and so does Save with nothing edited.
Edit(d) == rows[d].is /= "none"
        /\ rows' = [rows EXCEPT ![d].words = words + 1, ![d].is = IF @ = "marked" THEN "local" ELSE @]
        /\ words' = words + 1 /\ queue' = queue \cup {[is |-> "save", row |-> d, heard |-> "none"]} /\ MyDate
Resend(d) == rows[d].is = "marked"
        /\ rows' = [rows EXCEPT ![d].is = "local"]
        /\ UNCHANGED words /\ queue' = queue \cup {[is |-> "save", row |-> d, heard |-> "none"]} /\ MyDate
\* A new date whose first save never went is only dropped. One whose first save went may be on the server: the save goes on, then the removal.
Remove(d) == rows[d].is \in {"held", "local"}
        /\ rows' = [rows EXCEPT ![d] = NoRow]
        /\ LET waits == {op \in queue : op.row = d} IN
           queue' = (queue \ waits)
                    \cup (IF rows[d].is = "held" THEN {[is |-> "remove", row |-> d, heard |-> "none"]}
                          ELSE IF tried[d] = 0 THEN {}
                          ELSE {[is |-> "save", row |-> d, heard |-> "none"], [is |-> "remove", row |-> d, heard |-> "none"]})
        /\ UNCHANGED words /\ MyDate

\* Whoever made a marked date can delete it, also once they no longer lead. The server's copy of it, where a read brought one, stays.
Discard(d) == rows[d].is = "marked"
        /\ rows' = [rows EXCEPT ![d] = beside[d]] /\ beside' = [beside EXCEPT ![d] = NoRow] /\ tried' = [tried EXCEPT ![d] = 0]
        /\ open /\ May("mine", MaxMine) /\ Spend("mine")
        /\ UNCHANGED <<server, home, feed, removed, queue, sending, knows, since, open, round, full, answer, leftOut, read, words>>

\* A ready mark or a can't make it answer, which goes with a date and changes nothing of the date itself.
Mark(d) == rows[d].is = "held" /\ queue' = queue \cup {[is |-> "mark", row |-> d, heard |-> "none"]} /\ UNCHANGED <<rows, words>>
        /\ open /\ May("mine", MaxMine) /\ Spend("mine")
        /\ UNCHANGED <<server, tried, beside, home, feed, removed, sending, knows, since, open, round, full, answer, leftOut, read>>

MyPost == /\ open /\ May("myPosts", MaxMyPosts) /\ Spend("myPosts")
          /\ UNCHANGED <<server, rows, tried, beside, home, sending, knows, since, open, round, full, answer, leftOut, read, words>>
Write == feed["mine"] = "none" /\ posts["mine"] = "none" /\ Ops("mine") = {} /\ "mine" \notin removed
        /\ feed' = [feed EXCEPT !["mine"] = "local"] /\ queue' = queue \cup {[is |-> "post", row |-> "mine", heard |-> "none"]}
        /\ UNCHANGED removed /\ MyPost
\* Anybody removes their own post, a leader anyone's. A post that never went is only dropped.
Withdraw(p) == feed[p] /= "none" /\ p \notin removed /\ (p = "mine" \/ knows.leads)
        /\ (IF feed[p] = "local" /\ posts[p] = "none" /\ sending = NoSend
              THEN feed' = [feed EXCEPT ![p] = "none"] /\ queue' = queue \ Ops(p) /\ UNCHANGED removed
              ELSE removed' = removed \cup {p} /\ queue' = queue \cup {[is |-> "removePost", row |-> p, heard |-> "none"]} /\ UNCHANGED feed)
        /\ MyPost

Mine == Plan \/ (\E d \in Dates : Edit(d) \/ Resend(d) \/ Remove(d) \/ Discard(d) \/ Mark(d)) \/ Write \/ \E p \in Posts : Withdraw(p)

\* The person opens another group, or this one again. What Home lists of a group left is what the group showed.
Switch ==
    /\ round = "none" /\ May("switches", MaxSwitches) /\ Spend("switches")
    /\ open' = ~open
    /\ home' = [d \in Dates |-> IF open THEN rows[d] ELSE NoRow]
    /\ UNCHANGED <<server, rows, tried, beside, feed, removed, queue, sending, knows, since, round, full, answer, leftOut, read, words>>

-----------------------------------------------------------------------------
(* A sync round. *)

Start == round = "none" /\ full' \in BOOLEAN /\ round' = (IF ~open /\ full' THEN "home" ELSE "send") /\ leftOut' = FALSE
    /\ UNCHANGED <<server, rows, tried, beside, home, feed, removed, queue, sending, knows, since, open, answer, read, words, spent>>

\* The server takes a change or refuses it. A first save sent again is answered with the date it made. A removal of what is gone is done.
Send ==
    /\ round = "send" /\ sending = NoSend
    /\ \E op \in queue :
        /\ op.is \in {"remove", "removePost"} => ~\E first \in queue : first.row = op.row /\ first.is \in {"save", "post"}
        /\ queue' = queue \ {op}
        /\ LET d == op.row
               taken == CASE op.is = "save" -> group.leads /\ dates[d].is /= "gone"
                          [] op.is = "remove" -> group.leads
                          [] op.is = "mark" -> Gives(d)
                          [] op.is = "post" -> TRUE
                          [] op.is = "removePost" -> d = "mine" \/ group.leads
               first == op.is = "save" /\ (rows[d].is = "local" \/ rows[d].is = "none")
               sent == IF rows[d].is = "none" THEN tried[d] ELSE rows[d].words
               saves == op.is = "save" /\ taken /\ ~(first /\ dates[d].is = "there")
               deletes == op.is = "remove" /\ taken /\ dates[d].is = "there"
               postsIt == op.is = "post" /\ posts[d] = "none"
               takesIt == op.is = "removePost" /\ taken /\ posts[d] = "there"
           IN /\ sending' = [op EXCEPT !.heard = IF taken THEN "taken" ELSE "refused"]
              /\ tried' = IF first /\ tried[d] = 0 THEN [tried EXCEPT ![d] = sent] ELSE tried
              /\ clock' = IF saves \/ deletes \/ postsIt \/ takesIt THEN clock + 1 ELSE clock
              /\ dates' = IF saves THEN [dates EXCEPT ![d] = [@ EXCEPT !.is = "there", !.words = sent, !.at = clock + 1, !.draft = first \/ @]]
                          ELSE IF deletes THEN [dates EXCEPT ![d].is = "gone", ![d].at = clock + 1] ELSE dates
              /\ posts' = IF postsIt THEN [posts EXCEPT ![d] = "there"] ELSE IF takesIt THEN [posts EXCEPT ![d] = "gone"] ELSE posts
              /\ postsAt' = IF postsIt \/ takesIt THEN clock + 1 ELSE postsAt
    /\ UNCHANGED <<group, rows, beside, home, feed, removed, knows, since, open, round, full, answer, leftOut, read, words, spent>>

\* The answer to a save sent again can be a date somebody edited since: words edited here since the first save go again, others are taken.
\* Where a read brought the server's copy of it, that copy goes, and everything is read again: it can hold a newer part than the answer gave.
\* While another group is open, Home's list is made again from the rows, so it holds the date under the server's id too.
HearTaken ==
    /\ sending.heard = "taken"
    /\ LET d == sending.row
           first == sending.is = "save" /\ rows[d].is = "local"
           differs == first /\ rows[d].words /= dates[d].words
           editedHere == differs /\ rows[d].words /= tried[d]
       IN /\ rows' = IF first THEN [rows EXCEPT ![d] = [is |-> "held", words |-> IF differs /\ ~editedHere THEN dates[d].words ELSE @.words, part |-> @.part]]
                     ELSE rows
          /\ queue' = IF editedHere THEN queue \cup {[is |-> "save", row |-> d, heard |-> "none"]} ELSE queue
          /\ home' = IF ~open /\ sending.is = "save" /\ Own(d) THEN rows' ELSE home
          /\ feed' = IF sending.is = "post" /\ feed[d] = "local" THEN [feed EXCEPT ![d] = "held"] ELSE feed
          /\ IF sending.is = "save" /\ Own(d)
               THEN /\ tried' = [tried EXCEPT ![d] = 0]
                    /\ beside' = [beside EXCEPT ![d] = NoRow]
                    /\ since' = IF beside[d] /= NoRow THEN 0 ELSE since
               ELSE UNCHANGED <<tried, beside, since>>
    /\ UNCHANGED removed

\* A refused new date is marked, unless an edit made meanwhile sends it again. One deleted here meanwhile is gone, and the server's copy stays:
\* its removal has no server id to name, so nothing is sent for it.
HearRefused ==
    /\ sending.heard = "refused"
    /\ since' = IF RereadsRefused THEN 0 ELSE since
    /\ LET d == sending.row
           over == sending.is = "save" /\ Own(d) /\ ~SaveWaits(d)
           gone == over /\ rows[d].is = "none"
       IN /\ rows' = IF gone THEN [rows EXCEPT ![d] = beside[d]]
                     ELSE IF over /\ MarksRefused THEN [rows EXCEPT ![d].is = "marked"] ELSE rows
          /\ beside' = IF gone THEN [beside EXCEPT ![d] = NoRow] ELSE beside
          /\ tried' = IF gone THEN [tried EXCEPT ![d] = 0] ELSE tried
          /\ queue' = IF gone THEN {op \in queue : op.row /= d} ELSE queue
          /\ removed' = IF sending.is = "removePost" /\ ShowsPostAgain THEN removed \ {d} ELSE removed
    /\ UNCHANGED <<feed, home>>

Hear ==
    /\ sending /= NoSend
    /\ HearTaken \/ HearRefused
    /\ sending' = NoSend
    /\ read' = IF sending.is \in {"save", "remove", "mark"} THEN [read EXCEPT !.dates = 0] ELSE [read EXCEPT !.feed = 0]
    /\ UNCHANGED <<server, knows, open, round, full, answer, leftOut, words, spent>>

\* A request or its answer is lost, which ends the round: the change on its way waits again.
Lose ==
    /\ round /= "none" /\ May("fails", MaxFails) /\ Spend("fails")
    /\ round' = "none"
    /\ queue' = IF sending = NoSend THEN queue ELSE queue \cup {[sending EXCEPT !.heard = "none"]}
    /\ sending' = NoSend
    /\ answer' = NoAnswer
    /\ UNCHANGED <<server, rows, tried, beside, home, feed, removed, knows, since, open, full, leftOut, read, words>>

Sent ==
    /\ round = "send" /\ sending = NoSend /\ queue = {}
    /\ round' = (IF ~open THEN "none" ELSE IF full THEN "group" ELSE "ask")
    /\ UNCHANGED <<server, rows, tried, beside, home, feed, removed, queue, sending, knows, since, open, full, answer, leftOut, read, words, spent>>

\* The members and this person's role. The dates this round asks for next are the ones that count as read with them.
ReadGroup ==
    /\ round = "group"
    /\ knows' = [joined |-> group.joined, leads |-> group.leads]
    /\ read' = [read EXCEPT !.group = clock, !.dates = 0]
    /\ since' = IF ReadsWhole THEN 0 ELSE since
    /\ round' = "ask"
    /\ UNCHANGED <<server, rows, tried, beside, home, feed, removed, queue, sending, open, full, answer, leftOut, words, spent>>

\* What changed since the last read, or everything. A date gone is told as gone; a draft is not told to a member at all.
Ask ==
    /\ round = "ask" /\ answer = NoAnswer
    /\ LET tells(d) == dates[d].is /= "none" /\ dates[d].at > since /\ (dates[d].draft => group.leads)
       IN answer' = [is |-> "dates", whole |-> since = 0, at |-> clock,
                     rows |-> [d \in Dates |-> IF ~tells(d) THEN NoRow ELSE [is |-> IF dates[d].is = "gone" THEN "gone" ELSE "held",
                                                                            words |-> dates[d].words, part |-> dates[d].part]]]
    /\ UNCHANGED <<server, rows, tried, beside, home, feed, removed, queue, sending, knows, since, open, round, full, leftOut, read, words, spent>>

Named(part) == IF part = Newcomer /\ ~knows.joined THEN Nobody ELSE part

TakeDates ==
    /\ answer.is = "dates"
    /\ LET waits(d) == Ops(d) /= {} /\ ~Own(d)
           told(d) == answer.rows[d].is /= "none"
           drops(d) == answer.rows[d].is = "gone" \/ (~told(d) /\ answer.whole /\ ReadsWhole)
           out == \E d \in Dates : told(d) /\ waits(d)
           after(d, row) == IF drops(d) THEN NoRow
                            ELSE IF told(d) THEN [is |-> "held", words |-> answer.rows[d].words, part |-> Named(answer.rows[d].part)]
                            ELSE row
       IN /\ rows' = [d \in Dates |-> IF waits(d) \/ Own(d) THEN rows[d] ELSE after(d, rows[d])]
          /\ beside' = [d \in Dates |-> IF Own(d) THEN after(d, beside[d]) ELSE NoRow]
          /\ leftOut' = out
          \* A light round ends here.
          /\ since' = IF full \/ (out /\ AsksAgain) THEN since ELSE answer.at
    /\ read' = [read EXCEPT !.dates = answer.at]
    /\ round' = IF full THEN "feed" ELSE "none"
    /\ answer' = IF full THEN [NoAnswer EXCEPT !.at = answer.at] ELSE NoAnswer
    /\ UNCHANGED <<server, tried, home, feed, removed, queue, sending, knows, open, full, words, spent>>

\* The feed is read whole, and the round ends well: the next read asks from where this one began.
AskFeed ==
    /\ round = "feed" /\ answer.is = "none"
    /\ answer' = [answer EXCEPT !.is = "feed", !.rows = [d \in Dates |-> NoRow]]
    /\ round' = "takeFeed"
    /\ read' = [read EXCEPT !.feed = clock]
    /\ feed' = [p \in Posts |-> IF feed[p] = "local" /\ posts[p] = "none" THEN "local" ELSE IF posts[p] = "there" THEN "held" ELSE "none"]
    /\ UNCHANGED <<server, rows, tried, beside, home, removed, queue, sending, knows, since, open, full, leftOut, words, spent>>

EndRound ==
    /\ round = "takeFeed"
    /\ since' = IF leftOut /\ AsksAgain THEN since ELSE answer.at
    /\ round' = "none"
    /\ answer' = NoAnswer
    /\ UNCHANGED <<server, rows, tried, beside, home, feed, removed, queue, sending, knows, open, full, leftOut, read, words, spent>>

HomeTakes(d) == IF Ops(d) /= {} \/ Own(d) THEN home[d] ELSE Held(d)

\* A full round while another group is open reads this one's members and whole date list for Home.
ReadHome ==
    /\ round = "home"
    /\ LET stays(d) == Ops(d) /= {} \/ Own(d) IN
          /\ home' = [d \in Dates |-> HomeTakes(d)]
          /\ rows' = IF KeepsHomesRead THEN [d \in Dates |-> IF stays(d) THEN rows[d] ELSE Held(d)] ELSE rows
          /\ beside' = IF KeepsHomesRead THEN [d \in Dates |-> IF Own(d) THEN Held(d) ELSE NoRow] ELSE beside
    /\ knows' = [joined |-> group.joined, leads |-> group.leads]
    /\ read' = [read EXCEPT !.dates = clock, !.group = clock]
    /\ since' = IF ReadsWhole THEN 0 ELSE since
    /\ round' = "send"
    /\ UNCHANGED <<server, tried, feed, removed, queue, sending, open, full, answer, leftOut, words, spent>>

Round == Send \/ Hear \/ Sent \/ ReadGroup \/ Ask \/ TakeDates \/ AskFeed \/ EndRound \/ ReadHome

Next == Theirs \/ Mine \/ Switch \/ Start \/ Lose \/ Round
Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------
(* Reached on purpose, so a run that holds is known to go through them.    *)

\* Lost requests, other people's changes and this person's are all behind the phone, and it has caught up.
NotCaughtUp == ~(spent.fails > 0 /\ spent.theirs = MaxTheirs /\ spent.mine = MaxMine /\ ~LeftToSend /\ round = "none"
                 /\ read.dates >= LastDate /\ read.dates >= group.at /\ read.group >= group.at)
=============================================================================
