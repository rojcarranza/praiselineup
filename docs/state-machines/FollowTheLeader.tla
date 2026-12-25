-------------------------- MODULE FollowTheLeader --------------------------
(***************************************************************************)
(* Which of two leaders in stage mode on one date leads the team: opening, *)
(* turning pages, Lead the team, lost answers and leaving.                 *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md section 11, Follow the     *)
(* leader, and the owner's answer who_leads in build-plan.md):             *)
(*                                                                         *)
(*   LeadStaysTaken       A leader who tapped Lead the team keeps the lead *)
(*                        until another leader taps it later or they       *)
(*                        leave: neither the page turns of the leader they *)
(*                        took it from nor an earlier tap that arrives     *)
(*                        late takes it back.                              *)
(*   EndsOnlyTheirOwn     A leader's exit does not end another leader's    *)
(*                        set.                                             *)
(*   OneLeader            Once both phones heard from the server after the *)
(*                        last change, at most one says it leads the team. *)
(*   OpeningTakesNothing  Opening stage mode sends nothing until the       *)
(*                        server said that nobody leads.                   *)
(*                                                                         *)
(* It covers FollowState.handle and LeaderFollow                           *)
(* (ios/PraiseLineup/Screens/Stage), the queued end (OutboxOp.liveEnd) and *)
(* the server's one position per date, which keeps who leads and when they *)
(* took the lead (the backend's live route).                               *)
(*                                                                         *)
(* Left out: a teammate who only follows; stepping out to another song; a  *)
(* first ask that fails, after which the leader's next turn takes the lead *)
(* by design; a position over four hours old.  Two leaders who open in the *)
(* same moment both hear that nobody leads, and the later one gets the     *)
(* lead: no rule speaks of it.                                             *)
(***************************************************************************)
EXTENDS Naturals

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
    AsksFirst          \* TRUE: a leader who opens asks who leads before sending anything (as built)

Pages == 1..2
Nobody == "nobody"
Other(page) == 3 - page

VARIABLES
    live,      \* the server's position: [by, page, stamp, taken, tapped]; only a server that knows reads by and
               \* taken (when its holder took the lead), and only a rule reads tapped: when its holder tapped
    clock,     \* one order over taps and the server's writes; the server's stamps come from it
    phase,     \* per phone: FollowState.Phase, "closed" when no run is open
    page,      \* per phone: the page it shows
    sent,      \* per phone: the last position it put on the server: [page, stamp], stamp 0 until read back
    latest,    \* per phone: the newest page to send, 0 for none waiting
    putting,   \* per phone: the send on its way: [is, page, take]
    asking,    \* per phone: the ask's answer on its way: [is, by, page, stamp]
    mixed,     \* per phone: a send landed since the ask on its way left
    ending,    \* per phone: the queued end: "none", "waiting", "sent" or "done"
    taps, turns, opens, drops,
    \* What only the rules read:
    claim,     \* per phone: when it tapped Lead the team, while the server has not accepted it, else 0
    cleared,   \* per phone: since it opened, the server said nobody leads, or the person tapped or turned
    heard,     \* per phone: the server's stamp when the last answer it took left
    changes,   \* counts every change of the server's position
    stolen, endedOther, openedOver

vars == <<live, clock, phase, page, sent, latest, putting, asking, mixed, ending, taps, turns, opens, drops,
          claim, cleared, heard, changes, stolen, endedOther, openedOver>>

NoLive  == [by |-> Nobody, page |-> 0, stamp |-> 0, taken |-> 0, tapped |-> 0]
NoPut   == [is |-> "none", page |-> 0, take |-> 0]
NoAsk   == [is |-> "none", by |-> Nobody, page |-> 0, stamp |-> 0, at |-> 0]
NotSent == [page |-> 0, stamp |-> 0]

Init ==
    /\ live = NoLive /\ clock = 0 /\ changes = 0
    /\ phase = [p \in Leaders |-> "closed"] /\ page = [p \in Leaders |-> 1]
    /\ sent = [p \in Leaders |-> NotSent] /\ latest = [p \in Leaders |-> 0]
    /\ putting = [p \in Leaders |-> NoPut] /\ asking = [p \in Leaders |-> NoAsk]
    /\ mixed = [p \in Leaders |-> FALSE] /\ ending = [p \in Leaders |-> "none"]
    /\ taps = 0 /\ turns = 0 /\ opens = 0 /\ drops = 0
    /\ claim = [p \in Leaders |-> 0] /\ cleared = [p \in Leaders |-> FALSE] /\ heard = [p \in Leaders |-> 0]
    /\ stolen = FALSE /\ endedOther = FALSE /\ openedOver = FALSE

IsLeading(p) == phase[p] \in {"leading", "leadingOffline"}

(***************************************************************************)
(* The people.                                                             *)
(***************************************************************************)
\* A leader who reopens before their own end was sent takes it back and carries on.
Open(p) ==
    /\ phase[p] = "closed" /\ opens < MaxOpens /\ putting[p].is = "none"
    /\ opens' = opens + 1
    /\ IF ending[p] = "waiting"
       THEN /\ ending' = [ending EXCEPT ![p] = "none"]
            /\ phase' = [phase EXCEPT ![p] = "leadingOffline"] /\ latest' = latest
            /\ cleared' = [cleared EXCEPT ![p] = TRUE]
       ELSE /\ ending' = ending
            /\ phase' = [phase EXCEPT ![p] = IF AsksFirst THEN "listening" ELSE "leadingOffline"]
            /\ latest' = IF AsksFirst THEN latest ELSE [latest EXCEPT ![p] = page[p]]
            /\ cleared' = [cleared EXCEPT ![p] = FALSE]
    /\ sent' = [sent EXCEPT ![p] = NotSent] /\ asking' = [asking EXCEPT ![p] = NoAsk]
    /\ UNCHANGED <<live, clock, page, putting, mixed, taps, turns, drops, claim, heard, changes,
                   stolen, endedOther, openedOver>>

Turn(p) ==
    /\ phase[p] # "closed" /\ turns < MaxTurns
    /\ turns' = turns + 1
    /\ page' = [page EXCEPT ![p] = Other(@)]
    /\ latest' = IF IsLeading(p) \/ phase[p] = "leaderGone" THEN [latest EXCEPT ![p] = Other(page[p])] ELSE latest
    /\ IF phase[p] = "leaderGone"
       THEN /\ phase' = [phase EXCEPT ![p] = "leadingOffline"]
            /\ sent' = [sent EXCEPT ![p] = NotSent]
       ELSE UNCHANGED <<phase, sent>>
    /\ UNCHANGED <<live, clock, putting, asking, mixed, ending, taps, opens, drops, claim, cleared, heard, changes,
                   stolen, endedOther, openedOver>>

TakeLead(p) ==
    /\ phase[p] \in {"following", "leaderGone"} /\ taps < MaxTaps
    /\ taps' = taps + 1
    /\ phase' = [phase EXCEPT ![p] = "leadingOffline"]
    /\ sent' = [sent EXCEPT ![p] = NotSent]
    /\ latest' = [latest EXCEPT ![p] = page[p]]
    /\ clock' = clock + 1 /\ claim' = [claim EXCEPT ![p] = clock + 1]
    /\ cleared' = [cleared EXCEPT ![p] = TRUE]
    /\ UNCHANGED <<live, page, putting, asking, mixed, ending, turns, opens, drops, heard, changes,
                   stolen, endedOther, openedOver>>

\* The hold that leaves stage mode.  A leader who leads queues the end, after a send on its way.
Leave(p) ==
    /\ phase[p] # "closed"
    /\ ending' = IF IsLeading(p) THEN [ending EXCEPT ![p] = "waiting"] ELSE ending
    /\ phase' = [phase EXCEPT ![p] = "closed"] /\ latest' = [latest EXCEPT ![p] = 0]
    /\ asking' = [asking EXCEPT ![p] = NoAsk] /\ claim' = [claim EXCEPT ![p] = 0]
    /\ UNCHANGED <<live, clock, page, sent, putting, mixed, taps, turns, opens, drops, cleared, heard, changes,
                   stolen, endedOther, openedOver>>

(***************************************************************************)
(* Sending: the newest page only, one send at a time, again after a lost   *)
(* answer.                                                                 *)
(***************************************************************************)
Put(p) ==
    /\ latest[p] # 0 /\ putting[p].is = "none"
    /\ putting' = [putting EXCEPT ![p] = [is |-> "sent", page |-> latest[p], take |-> claim[p]]]
    /\ openedOver' = (openedOver \/ ~cleared[p])
    /\ UNCHANGED <<live, clock, phase, page, sent, latest, asking, mixed, ending, taps, turns, opens, drops,
                   claim, cleared, heard, changes, stolen, endedOther>>

Refused(p) ==
    /\ ServerKnowsLeader /\ live.by \notin {Nobody, p}
    /\ \/ putting[p].take = 0
       \/ ServerOrdersTaps /\ live.taken > putting[p].take

ServerPut(p) ==
    /\ putting[p].is = "sent"
    /\ IF Refused(p)
       THEN /\ putting' = [putting EXCEPT ![p].is = "refused"]
            /\ UNCHANGED <<live, clock, changes, stolen>>
       ELSE LET take == putting[p].take IN
            /\ putting' = [putting EXCEPT ![p].is = "taken"]
            /\ clock' = clock + 1 /\ changes' = changes + 1
            /\ live' = [by |-> p, page |-> putting[p].page, stamp |-> clock + 1,
                        taken |-> IF take # 0 THEN take ELSE IF live.by = p THEN live.taken ELSE clock + 1,
                        tapped |-> IF take # 0 THEN take ELSE IF live.by = p THEN live.tapped ELSE 0]
            /\ stolen' = (stolen \/ (live.by # p /\ live.tapped > take))
    /\ UNCHANGED <<phase, page, sent, latest, asking, mixed, ending, taps, turns, opens, drops, claim, cleared, heard,
                   endedOther, openedOver>>

HearPut(p) ==
    /\ putting[p].is = "taken"
    /\ putting' = [putting EXCEPT ![p] = NoPut]
    /\ latest' = [latest EXCEPT ![p] = IF @ = putting[p].page THEN 0 ELSE @]
    /\ sent' = [sent EXCEPT ![p] = [page |-> putting[p].page, stamp |-> 0]]
    /\ phase' = [phase EXCEPT ![p] = IF @ = "leadingOffline" THEN "leading" ELSE @]
    /\ mixed' = [mixed EXCEPT ![p] = TRUE] /\ claim' = [claim EXCEPT ![p] = 0]
    /\ UNCHANGED <<live, clock, page, asking, ending, taps, turns, opens, drops, cleared, heard, changes,
                   stolen, endedOther, openedOver>>

\* The server says somebody else leads: this phone follows them.  An end already waiting stays; the server ignores it.
HearRefused(p) ==
    /\ putting[p].is = "refused"
    /\ putting' = [putting EXCEPT ![p] = NoPut] /\ latest' = [latest EXCEPT ![p] = 0]
    /\ phase' = [phase EXCEPT ![p] = IF @ = "closed" THEN @ ELSE "following"]
    /\ claim' = [claim EXCEPT ![p] = 0]
    /\ UNCHANGED <<live, clock, page, sent, asking, mixed, ending, taps, turns, opens, drops, cleared, heard, changes,
                   stolen, endedOther, openedOver>>

\* No network: the page stays the newest to send, and goes again.
LosePut(p) ==
    /\ putting[p].is \in {"sent", "taken"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ putting' = [putting EXCEPT ![p] = NoPut]
    /\ phase' = [phase EXCEPT ![p] = IF @ = "leading" THEN "leadingOffline" ELSE @]
    /\ UNCHANGED <<live, clock, page, sent, latest, asking, mixed, ending, taps, turns, opens, claim, cleared, heard, changes,
                   stolen, endedOther, openedOver>>

(***************************************************************************)
(* Asking, every two seconds.                                              *)
(***************************************************************************)
Ask(p) ==
    /\ phase[p] # "closed" /\ asking[p].is = "none"
    /\ asking' = [asking EXCEPT ![p] = [is |-> "answered", by |-> live.by, page |-> live.page, stamp |-> live.stamp,
                                        at |-> changes]]
    /\ mixed' = [mixed EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<live, clock, phase, page, sent, latest, putting, ending, taps, turns, opens, drops, claim, cleared, heard,
                   changes, stolen, endedOther, openedOver>>

Mine(p) ==
    IF ServerKnowsLeader THEN asking[p].by = p
    ELSE asking[p].page = sent[p].page /\ (sent[p].stamp = 0 \/ sent[p].stamp = asking[p].stamp)

HearAsk(p) ==
    LET a == asking[p] IN
    /\ a.is = "answered"
    /\ asking' = [asking EXCEPT ![p] = NoAsk]
    /\ IF IsLeading(p) /\ (latest[p] # 0 \/ mixed[p])
       THEN UNCHANGED <<phase, page, sent, latest, cleared, heard>>  \* it may hold this phone's own older page
       ELSE /\ heard' = [heard EXCEPT ![p] = a.at]
            /\ IF a.by = Nobody
               THEN IF IsLeading(p) THEN UNCHANGED <<phase, page, sent, latest, cleared>>
                    ELSE IF phase[p] = "listening"
                    THEN /\ phase' = [phase EXCEPT ![p] = "leadingOffline"]
                         /\ latest' = [latest EXCEPT ![p] = page[p]] /\ cleared' = [cleared EXCEPT ![p] = TRUE]
                         /\ UNCHANGED <<page, sent>>
                    ELSE phase' = [phase EXCEPT ![p] = "leaderGone"] /\ cleared' = [cleared EXCEPT ![p] = TRUE]
                         /\ UNCHANGED <<page, sent, latest>>
               ELSE IF phase[p] = "leadingOffline" /\ (~ServerKnowsLeader \/ Mine(p))
               THEN UNCHANGED <<phase, page, sent, latest, cleared>>
               ELSE IF phase[p] = "leading" /\ Mine(p)
               THEN sent' = [sent EXCEPT ![p] = [page |-> a.page, stamp |-> a.stamp]]
                    /\ UNCHANGED <<phase, page, latest, cleared>>
               ELSE /\ phase' = [phase EXCEPT ![p] = "following"] /\ page' = [page EXCEPT ![p] = a.page]
                    /\ UNCHANGED <<sent, latest, cleared>>
    /\ UNCHANGED <<live, clock, putting, mixed, ending, taps, turns, opens, drops, claim, changes,
                   stolen, endedOther, openedOver>>

(***************************************************************************)
(* The end, from the outbox.                                               *)
(***************************************************************************)
SendEnd(p) ==
    /\ ending[p] = "waiting" /\ putting[p].is = "none"
    /\ ending' = [ending EXCEPT ![p] = "sent"]
    /\ UNCHANGED <<live, clock, phase, page, sent, latest, putting, asking, mixed, taps, turns, opens, drops, claim, cleared,
                   heard, changes, stolen, endedOther, openedOver>>

ServerEnds(p) ==
    /\ ending[p] = "sent"
    /\ ending' = [ending EXCEPT ![p] = "none"]
    /\ IF live.by = Nobody \/ (ServerKnowsLeader /\ live.by # p)
       THEN UNCHANGED <<live, changes, endedOther>>
       ELSE live' = NoLive /\ changes' = changes + 1 /\ endedOther' = (endedOther \/ live.by # p)
    /\ UNCHANGED <<clock, phase, page, sent, latest, putting, asking, mixed, taps, turns, opens, drops, claim, cleared,
                   heard, stolen, openedOver>>

Next == \E p \in Leaders :
    \/ Open(p) \/ Turn(p) \/ TakeLead(p) \/ Leave(p)
    \/ Put(p) \/ ServerPut(p) \/ HearPut(p) \/ HearRefused(p) \/ LosePut(p)
    \/ Ask(p) \/ HearAsk(p) \/ SendEnd(p) \/ ServerEnds(p)

Spec == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ live.by \in Leaders \cup {Nobody}
    /\ \A p \in Leaders : phase[p] \in {"closed", "listening", "following", "leaderGone", "leading", "leadingOffline"}

LeadStaysTaken == ~stolen

EndsOnlyTheirOwn == ~endedOther

Settled(p) == putting[p].is = "none" /\ latest[p] = 0 /\ heard[p] = changes

OneLeader ==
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
