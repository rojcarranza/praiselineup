-------------------------- MODULE FollowTheLeader --------------------------
(***************************************************************************)
(* Which of two leaders in stage mode on one date leads the team: opening, *)
(* turning pages, Lead the team, lost answers and leaving.                 *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md section 11, Follow the     *)
(* leader, and the owner's answer who_leads in build-plan.md):             *)
(*                                                                         *)
(*   R7                   When a leader tapped Lead the team, they keep    *)
(*                        the lead until another leader taps it later,     *)
(*                        they leave, or their phone sends nothing for     *)
(*                        four hours. A tap slowed on its way to the       *)
(*                        server counts as later by the time it was on its *)
(*                        way (docs/ARCHITECTURE.md, Rules to prove). In   *)
(*                        parts:                                           *)
(*     LeadStaysTaken     neither the page turns of the leader they took   *)
(*                        it from nor a tap the server counts as earlier   *)
(*                        takes it back;                                   *)
(*     EndsOnlyTheirOwn   another leader's exit does not end their set;    *)
(*     LeadIsKept         the server goes on holding them as leader: their *)
(*                        own late exit does not end the lead they tapped  *)
(*                        for since;                                       *)
(*     PhoneKeepsLeading  no answer that comes late makes their own phone  *)
(*                        follow somebody else.                            *)
(*   R8                   At most one phone says it leads the team, once   *)
(*                        both phones heard from the server after the last *)
(*                        change.                                          *)
(*   OpeningTakesNothing  Opening stage mode sends nothing until the       *)
(*                        server said that nobody leads.                   *)
(*                                                                         *)
(* It covers FollowState.handle and LeaderFollow                           *)
(* (ios/PraiseLineup/Screens/Stage), the queued end (OutboxOp.liveEnd) and *)
(* the server's one position per date, which keeps who leads and when they *)
(* took the lead (the backend's live route).                               *)
(*                                                                         *)
(* LaterTapWins orders taps by when each was made, and it does not hold:   *)
(* the phone measures a tap's age when it sends, so the server counts the  *)
(* time a tap spends on its way as if the tap were made later              *)
(* (FollowTheLeader-today-tap-on-its-way.cfg).  R7 orders them as the      *)
(* server counts them.                                                     *)
(*                                                                         *)
(* LeadIsKept needs the app and the server both: each position and exit    *)
(* names its run, and a server that does not read the name ends the set of *)
(* the next run too (FollowTheLeader-broken-own-late-exit.cfg, issue       *)
(* #1505).                                                                 *)
(*                                                                         *)
(* Left out: a teammate who only follows; stepping out to another song; a  *)
(* position over four hours old, which the server reads as nobody leading, *)
(* so that another leader's page turn takes the lead; an older app that    *)
(* does not say how it leads, which the server always believes; a phone    *)
(* that opens stage mode again while a send of its last run is still on    *)
(* its way.  Two leaders who open in the same moment both hear that nobody *)
(* leads, and the later one gets the lead: no rule speaks of it.           *)
(***************************************************************************)
EXTENDS Naturals, TLC

CONSTANTS
    Leaders,
    MaxTurns,          \* how many pages are turned in one behaviour, both phones together
    MaxTaps,           \* how many times Lead the team is tapped
    MaxOpens,          \* how many times stage mode is opened
    MaxDrops,          \* how many requests lose their answer
    ServerKnowsLeader, \* TRUE (as built): the server keeps who leads: it refuses another leader's
                       \* turn, clears only the leader's own set, and says whose position it holds
    ServerOrdersTaps,  \* TRUE (as built): it also refuses a tap on Lead the team made before the
                       \* holder took the lead
    AsksFirst,         \* TRUE: a leader who opens asks who leads before sending anything (as built)
    ExitNamesRun       \* TRUE: a position and an exit name their run of stage mode (as built), and the server (issue #1505)
                       \* ends a set only for an exit of the same run

\* Swapping the two leaders changes no rule, so a settings file may check one of each such pair of states.
Swapped == Permutations(Leaders)

Pages == 1..2
Nobody == "nobody"
Other(page) == 3 - page

VARIABLES
    live,      \* the server's position: [by, page, stamp, taken, tapped, run]; only a server that knows reads by and
               \* taken (when its holder took the lead), and only a rule reads tapped: when its holder tapped
    clock,     \* one order over taps and the server's writes; the server's stamps come from it
    phase,     \* per phone: FollowState.Phase, "closed" when no run is open
    page,      \* per phone: the page it shows
    sent,      \* per phone: the last position it put on the server: [page, stamp], stamp 0 until read back
    latest,    \* per phone: the newest page to send, 0 for none waiting
    putting,   \* per phone: the send on its way: [is, page, take, left], left when it left the phone
    asking,    \* per phone: the ask's answer on its way: [is, by, page, stamp]
    mixed,     \* per phone: a send was answered since the ask on its way left
    applied,   \* per phone: the leader's page it last moved to, 0 for none, so the same page does not move it twice
    ending,    \* per phone: the end of its set waits in the queue
    sentEnd,   \* per phone: the run whose end is on its way, 0 for none
    run,       \* per phone: how many runs of stage mode it began; one that takes back its waiting end goes on with the old run
    taps, turns, opens, drops,
    \* What only the rules read:
    claim,     \* per phone: when it tapped Lead the team, while the server has not accepted it, else 0
    cleared,   \* per phone: since it opened, the server said nobody leads, or the person tapped or turned
    heard,     \* per phone: the server's stamp when the last answer it took left
    changes,   \* counts every change of the server's position
    holds,     \* per phone: the server took this run's tap, and no other leader has the lead since
    stolen,    \* a turn, or a tap the server counts as earlier, took the lead from a leader who tapped
    earlier,   \* a tap made earlier did, as the people would tell it
    endedOther, openedOver

vars == <<live, clock, phase, page, sent, latest, putting, asking, mixed, applied, ending, sentEnd, run,
          taps, turns, opens, drops, claim, cleared, heard, changes, holds, stolen, earlier, endedOther, openedOver>>

NoLive  == [by |-> Nobody, page |-> 0, stamp |-> 0, taken |-> 0, tapped |-> 0, run |-> 0]
NoPut   == [is |-> "none", page |-> 0, take |-> 0, left |-> 0]
NoAsk   == [is |-> "none", by |-> Nobody, page |-> 0, stamp |-> 0, at |-> 0]
NotSent == [page |-> 0, stamp |-> 0]

Init ==
    /\ live = NoLive /\ clock = 0 /\ changes = 0
    /\ phase = [p \in Leaders |-> "closed"] /\ page = [p \in Leaders |-> 1]
    /\ sent = [p \in Leaders |-> NotSent] /\ latest = [p \in Leaders |-> 0]
    /\ putting = [p \in Leaders |-> NoPut] /\ asking = [p \in Leaders |-> NoAsk]
    /\ mixed = [p \in Leaders |-> FALSE] /\ applied = [p \in Leaders |-> 0]
    /\ ending = [p \in Leaders |-> FALSE] /\ sentEnd = [p \in Leaders |-> 0] /\ run = [p \in Leaders |-> 0]
    /\ taps = 0 /\ turns = 0 /\ opens = 0 /\ drops = 0
    /\ claim = [p \in Leaders |-> 0] /\ cleared = [p \in Leaders |-> FALSE] /\ heard = [p \in Leaders |-> 0]
    /\ holds = [p \in Leaders |-> FALSE]
    /\ stolen = FALSE /\ earlier = FALSE /\ endedOther = FALSE /\ openedOver = FALSE

IsLeading(p) == phase[p] \in {"leading", "leadingOffline"}

(***************************************************************************)
(* The people.                                                             *)
(***************************************************************************)
\* A leader who reopens before their own end was sent takes it back and carries on.
Open(p) ==
    /\ phase[p] = "closed" /\ opens < MaxOpens /\ putting[p].is = "none"
    /\ opens' = opens + 1
    /\ page' = [page EXCEPT ![p] = 1]
    /\ IF ending[p]
       THEN /\ ending' = [ending EXCEPT ![p] = FALSE]
            /\ phase' = [phase EXCEPT ![p] = "leadingOffline"] /\ latest' = latest /\ run' = run
            /\ cleared' = [cleared EXCEPT ![p] = TRUE]
       ELSE /\ ending' = ending /\ run' = [run EXCEPT ![p] = @ + 1]
            /\ phase' = [phase EXCEPT ![p] = IF AsksFirst THEN "listening" ELSE "leadingOffline"]
            /\ latest' = IF AsksFirst THEN latest ELSE [latest EXCEPT ![p] = page[p]]
            /\ cleared' = [cleared EXCEPT ![p] = FALSE]
    /\ sent' = [sent EXCEPT ![p] = NotSent] /\ asking' = [asking EXCEPT ![p] = NoAsk]
    /\ applied' = [applied EXCEPT ![p] = 0]
    /\ UNCHANGED <<live, clock, putting, mixed, sentEnd, taps, turns, drops, claim, heard, changes, holds, stolen,
                   earlier, endedOther, openedOver>>

Turn(p) ==
    /\ phase[p] # "closed" /\ turns < MaxTurns
    /\ turns' = turns + 1
    /\ page' = [page EXCEPT ![p] = Other(@)]
    /\ latest' = IF IsLeading(p) \/ phase[p] = "leaderGone" THEN [latest EXCEPT ![p] = Other(page[p])] ELSE latest
    /\ IF phase[p] = "leaderGone"
       THEN /\ phase' = [phase EXCEPT ![p] = "leadingOffline"]
            /\ sent' = [sent EXCEPT ![p] = NotSent]
       ELSE UNCHANGED <<phase, sent>>
    /\ cleared' = [cleared EXCEPT ![p] = @ \/ IsLeading(p)]
    /\ UNCHANGED <<live, clock, putting, asking, mixed, applied, ending, sentEnd, run, taps, opens, drops,
                   claim, heard, changes, holds, stolen, earlier, endedOther, openedOver>>

TakeLead(p) ==
    /\ phase[p] \in {"following", "leaderGone"} /\ taps < MaxTaps
    /\ taps' = taps + 1
    /\ phase' = [phase EXCEPT ![p] = "leadingOffline"]
    /\ sent' = [sent EXCEPT ![p] = NotSent]
    /\ latest' = [latest EXCEPT ![p] = page[p]]
    /\ clock' = clock + 1 /\ claim' = [claim EXCEPT ![p] = clock + 1]
    /\ cleared' = [cleared EXCEPT ![p] = TRUE] /\ applied' = [applied EXCEPT ![p] = 0]
    /\ UNCHANGED <<live, page, putting, asking, mixed, ending, sentEnd, run, turns, opens, drops, heard,
                   changes, holds, stolen, earlier, endedOther, openedOver>>

\* The hold that leaves stage mode.  A leader who leads queues the end; the phone gives up on a send on its way, which may still land.
Leave(p) ==
    /\ phase[p] # "closed"
    /\ ending' = [ending EXCEPT ![p] = @ \/ IsLeading(p)]
    /\ phase' = [phase EXCEPT ![p] = "closed"] /\ latest' = [latest EXCEPT ![p] = 0]
    /\ asking' = [asking EXCEPT ![p] = NoAsk] /\ claim' = [claim EXCEPT ![p] = 0]
    /\ holds' = [holds EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<live, clock, page, sent, putting, mixed, applied, sentEnd, run, taps, turns, opens, drops,
                   cleared, heard, changes, stolen, earlier, endedOther, openedOver>>

(***************************************************************************)
(* Sending: the newest page only, one send at a time, again after a lost   *)
(* answer.                                                                 *)
(***************************************************************************)
Put(p) ==
    /\ latest[p] # 0 /\ putting[p].is = "none"
    /\ putting' = [putting EXCEPT ![p] = [is |-> "sent", page |-> latest[p], take |-> claim[p], left |-> clock]]
    /\ openedOver' = (openedOver \/ ~cleared[p])
    /\ UNCHANGED <<live, clock, phase, page, sent, latest, asking, mixed, applied, ending, sentEnd, run, taps,
                   turns, opens, drops, claim, cleared, heard, changes, holds, stolen, earlier, endedOther>>

\* When the server counts the tap as made: its own time, less the seconds the tap had waited when it left the phone. The time a tap
\* spends on its way makes it look later than it was.
Counted(p) == IF putting[p].take = 0 THEN 0 ELSE putting[p].take + (clock + 1 - putting[p].left)

Refused(p) ==
    /\ ServerKnowsLeader /\ live.by \notin {Nobody, p}
    /\ \/ putting[p].take = 0
       \/ ServerOrdersTaps /\ live.taken > Counted(p)

ServerPut(p) ==
    /\ putting[p].is = "sent"
    /\ IF Refused(p)
       THEN /\ putting' = [putting EXCEPT ![p].is = "refused"]
            /\ UNCHANGED <<live, clock, changes, holds, stolen, earlier>>
       ELSE LET take == Counted(p) IN
            /\ putting' = [putting EXCEPT ![p].is = "taken"]
            /\ clock' = clock + 1 /\ changes' = changes + 1
            /\ live' = [by |-> p, page |-> putting[p].page, stamp |-> clock + 1,
                        taken |-> IF take # 0 THEN take ELSE IF live.by = p THEN live.taken ELSE clock + 1,
                        tapped |-> IF take # 0 THEN putting[p].take ELSE IF live.by = p THEN live.tapped ELSE 0,
                        run |-> run[p]]
            /\ holds' = [q \in Leaders |-> IF q = p THEN phase[p] # "closed" /\ (holds[p] \/ take # 0) ELSE FALSE]
            /\ stolen' = (stolen \/ (live.by # p /\ live.tapped # 0 /\ live.taken > take))
            /\ earlier' = (earlier \/ (live.by # p /\ live.tapped > putting[p].take))
    /\ UNCHANGED <<phase, page, sent, latest, asking, mixed, applied, ending, sentEnd, run, taps, turns, opens,
                   drops, claim, cleared, heard, endedOther, openedOver>>

HearPut(p) ==
    /\ putting[p].is = "taken"
    /\ putting' = [putting EXCEPT ![p] = NoPut]
    /\ latest' = [latest EXCEPT ![p] = IF @ = putting[p].page THEN 0 ELSE @]
    /\ sent' = [sent EXCEPT ![p] = [page |-> putting[p].page, stamp |-> 0]]
    /\ phase' = [phase EXCEPT ![p] = IF @ = "leadingOffline" THEN "leading" ELSE @]
    /\ mixed' = [mixed EXCEPT ![p] = TRUE] /\ claim' = [claim EXCEPT ![p] = 0]
    /\ UNCHANGED <<live, clock, page, asking, applied, ending, sentEnd, run, taps, turns, opens, drops, cleared,
                   heard, changes, holds, stolen, earlier, endedOther, openedOver>>

\* The server says somebody else leads: this phone follows them.  An end already waiting stays; the server ignores it.
HearRefused(p) ==
    /\ putting[p].is = "refused"
    /\ putting' = [putting EXCEPT ![p] = NoPut] /\ latest' = [latest EXCEPT ![p] = 0]
    /\ phase' = [phase EXCEPT ![p] = IF @ = "closed" THEN @ ELSE "following"]
    /\ claim' = [claim EXCEPT ![p] = 0] /\ mixed' = [mixed EXCEPT ![p] = TRUE]
    /\ applied' = [applied EXCEPT ![p] = 0]
    /\ UNCHANGED <<live, clock, page, sent, asking, ending, sentEnd, run, taps, turns, opens, drops, cleared,
                   heard, changes, holds, stolen, earlier, endedOther, openedOver>>

\* No network: the page stays the newest to send, and goes again.
LosePut(p) ==
    /\ putting[p].is \in {"sent", "taken"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ putting' = [putting EXCEPT ![p] = NoPut]
    /\ phase' = [phase EXCEPT ![p] = IF @ = "leading" THEN "leadingOffline" ELSE @]
    /\ UNCHANGED <<live, clock, page, sent, latest, asking, mixed, applied, ending, sentEnd, run, taps, turns,
                   opens, claim, cleared, heard, changes, holds, stolen, earlier, endedOther, openedOver>>

(***************************************************************************)
(* Asking, every two seconds.                                              *)
(***************************************************************************)
Ask(p) ==
    /\ phase[p] # "closed" /\ asking[p].is = "none"
    /\ asking' = [asking EXCEPT ![p] = [is |-> "answered", by |-> live.by, page |-> live.page, stamp |-> live.stamp,
                                        at |-> changes]]
    /\ mixed' = [mixed EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<live, clock, phase, page, sent, latest, putting, applied, ending, sentEnd, run, taps, turns,
                   opens, drops, claim, cleared, heard, changes, holds, stolen, earlier, endedOther,
                   openedOver>>

Mine(p) ==
    IF ServerKnowsLeader THEN asking[p].by = p
    ELSE asking[p].page = sent[p].page /\ (sent[p].stamp = 0 \/ sent[p].stamp = asking[p].stamp)

HearAsk(p) ==
    LET a == asking[p] IN
    /\ a.is = "answered"
    /\ asking' = [asking EXCEPT ![p] = NoAsk]
    /\ IF mixed[p] \/ (IsLeading(p) /\ latest[p] # 0)
       THEN UNCHANGED <<phase, page, sent, latest, applied, cleared, heard>>  \* it may be older than what the server told a send
       ELSE /\ heard' = [heard EXCEPT ![p] = a.at]
            /\ IF a.by = Nobody
               THEN IF IsLeading(p) THEN UNCHANGED <<phase, page, sent, latest, applied, cleared>>
                    ELSE IF phase[p] = "listening"
                    THEN /\ phase' = [phase EXCEPT ![p] = "leadingOffline"]
                         /\ latest' = [latest EXCEPT ![p] = page[p]] /\ cleared' = [cleared EXCEPT ![p] = TRUE]
                         /\ UNCHANGED <<page, sent, applied>>
                    ELSE phase' = [phase EXCEPT ![p] = "leaderGone"] /\ cleared' = [cleared EXCEPT ![p] = TRUE]
                         /\ applied' = [applied EXCEPT ![p] = 0]
                         /\ UNCHANGED <<page, sent, latest>>
               ELSE IF phase[p] = "leadingOffline" /\ (~ServerKnowsLeader \/ Mine(p))
               THEN UNCHANGED <<phase, page, sent, latest, applied, cleared>>
               ELSE IF phase[p] = "leading" /\ Mine(p)
               THEN sent' = [sent EXCEPT ![p] = [page |-> a.page, stamp |-> a.stamp]]
                    /\ UNCHANGED <<phase, page, latest, applied, cleared>>
               ELSE /\ phase' = [phase EXCEPT ![p] = "following"] /\ applied' = [applied EXCEPT ![p] = a.page]
                    \* A follower who turned a page of their own stays there until the leader moves.
                    /\ page' = [page EXCEPT ![p] = IF phase[p] = "following" /\ applied[p] = a.page THEN @ ELSE a.page]
                    /\ UNCHANGED <<sent, latest, cleared>>
    /\ UNCHANGED <<live, clock, putting, mixed, ending, sentEnd, run, taps, turns, opens, drops, claim, changes,
                   holds, stolen, earlier, endedOther, openedOver>>

\* The ask fails.  A leader whose first ask fails leads from their next turn, which the server refuses while somebody else leads.
LoseAsk(p) ==
    /\ asking[p].is = "answered" /\ drops < MaxDrops
    /\ drops' = drops + 1 /\ asking' = [asking EXCEPT ![p] = NoAsk]
    /\ phase' = [phase EXCEPT ![p] = IF @ = "listening" THEN "leadingOffline" ELSE @]
    /\ UNCHANGED <<live, clock, page, sent, latest, putting, mixed, applied, ending, sentEnd, run, taps, turns,
                   opens, claim, cleared, heard, changes, holds, stolen, earlier, endedOther, openedOver>>

(***************************************************************************)
(* The end, from the outbox.                                               *)
(***************************************************************************)
SendEnd(p) ==
    /\ ending[p] /\ sentEnd[p] = 0
    /\ ending' = [ending EXCEPT ![p] = FALSE] /\ sentEnd' = [sentEnd EXCEPT ![p] = run[p]]
    /\ UNCHANGED <<live, clock, phase, page, sent, latest, putting, asking, mixed, applied, run, taps, turns,
                   opens, drops, claim, cleared, heard, changes, holds, stolen, earlier, endedOther,
                   openedOver>>

ServerEnds(p) ==
    /\ sentEnd[p] # 0
    /\ sentEnd' = [sentEnd EXCEPT ![p] = 0]
    /\ IF live.by = Nobody \/ (ServerKnowsLeader /\ live.by # p) \/ (ExitNamesRun /\ live.run # sentEnd[p])
       THEN UNCHANGED <<live, changes, endedOther>>
       ELSE live' = NoLive /\ changes' = changes + 1 /\ endedOther' = (endedOther \/ live.by # p)
    /\ UNCHANGED <<clock, phase, page, sent, latest, putting, asking, mixed, applied, ending, run, taps, turns,
                   opens, drops, claim, cleared, heard, holds, stolen, earlier, openedOver>>

Next == \E p \in Leaders :
    \/ Open(p) \/ Turn(p) \/ TakeLead(p) \/ Leave(p)
    \/ Put(p) \/ ServerPut(p) \/ HearPut(p) \/ HearRefused(p) \/ LosePut(p)
    \/ Ask(p) \/ HearAsk(p) \/ LoseAsk(p) \/ SendEnd(p) \/ ServerEnds(p)

Spec == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ live.by \in Leaders \cup {Nobody}
    /\ \A p \in Leaders : phase[p] \in {"closed", "listening", "following", "leaderGone", "leading", "leadingOffline"}

LeadStaysTaken == ~stolen

LaterTapWins == ~earlier

EndsOnlyTheirOwn == ~endedOther

LeadIsKept == \A p \in Leaders : holds[p] => live.by = p

PhoneKeepsLeading == \A p \in Leaders : holds[p] => IsLeading(p)

R7 ==
    /\ LeadStaysTaken
    /\ EndsOnlyTheirOwn
    /\ LeadIsKept
    /\ PhoneKeepsLeading

Settled(p) == putting[p].is = "none" /\ latest[p] = 0 /\ heard[p] = changes

R8 ==
    (\A p \in Leaders : Settled(p)) => \A p, q \in Leaders : phase[p] = "leading" /\ phase[q] = "leading" => p = q

OpeningTakesNothing == ~openedOver

(***************************************************************************)
(* The good outcome can happen: the lead was taken over and both phones    *)
(* know it.                                                                *)
(***************************************************************************)
NotTakenOver ==
    ~(/\ \A p \in Leaders : Settled(p)
      /\ taps = 1 /\ turns = 1 /\ \E p, q \in Leaders : phase[p] = "leading" /\ phase[q] = "following" /\ live.by = p)
=============================================================================
