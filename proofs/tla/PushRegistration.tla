-------------------------- MODULE PushRegistration --------------------------
(***************************************************************************)
(* One phone's push registration while people sign out and in on it, mutes *)
(* change, answers are lost and the app is closed and opened again.        *)
(*                                                                         *)
(* The rules, in plain words (docs/ARCHITECTURE.md, "Rules to prove", and  *)
(* docs/TECH-SPEC.md, "As built (piece 7,                                  *)
(* ios/PraiseLineup/Notifications)"):                                      *)
(*                                                                         *)
(*   R10                  Signing out stops pushes to that person on that  *)
(*                        phone; after a sign-out without a connection     *)
(*                        they stop once the server hears it, which it     *)
(*                        does not if the app is closed first.  So, with   *)
(*                        nothing on its way, the server pushes to nobody  *)
(*                        who signed out, unless the phone still owes      *)
(*                        their unregister and the server would take it.   *)
(*   PushesStop           With a network and the app in use, those pushes  *)
(*                        do stop in the end: R10's other half.            *)
(*   PushesFollowPerson   Once nothing is on its way and the last register *)
(*                        got through, the server pushes to the person     *)
(*                        signed in on the phone, with the kinds they      *)
(*                        muted.                                           *)
(*   RegisterSettles      With a network and the app in use, a signed-in   *)
(*                        person's phone is registered in the end.         *)
(*                                                                         *)
(* It covers PushDevice.after and PushModel.handle                         *)
(* (ios/PraiseLineup/Notifications), AccountModel.signOut                  *)
(* (ios/PraiseLineup/Account) and the server's side as it is built: a      *)
(* token belongs to whoever registered it last, an unregister only takes   *)
(* its own person's row and needs a sign-in the server still accepts, and  *)
(* ending a sign-in leaves the row.                                        *)
(*                                                                         *)
(* Left out: a sign-in the server ended itself (the phone has nothing left *)
(* to unregister with); a new token from Apple in place of the old one; an *)
(* app closed while a request is on its way; and a request the server      *)
(* takes in only after the phone gave up on it.                            *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    People,
    MaxSignIns,    \* how many times somebody signs in
    MaxMutes,      \* how many times the muted kinds change
    MaxDrops,      \* how many requests lose their answer
    MaxReopens,    \* how many times the app is closed and opened again
    KnowsWhose,    \* TRUE: a register's answer counts only for the sign-in it was sent for, and
                   \* every sign-out stays owed an unregister until one lands or a later
                   \* register takes the token over
    WaitsItsTurn,  \* TRUE: an unregister never goes beside a register (as built)
    EndsLast,      \* TRUE: the phone has the server end a sign-in only once no unregister is
                   \* owed for it (as built); FALSE: once the unregister has been tried
    KeepsToken     \* TRUE: an app opened again with somebody signed in still knows its token
                   \* (as built); FALSE: only once Apple gives it again

Nobody == "nobody"
SignIns == 1..MaxSignIns

VARIABLES
    phase,    \* "noToken", "unsent", "sending", "sent", "failed" or "removing"
    now,      \* the sign-in the phone holds, or 0
    owner,    \* whose each sign-in is
    muted,    \* a number for the list of muted kinds
    removal,  \* the unregisters owed, by sign-in: [for, inFlight]
    put,      \* the register on its way: [is, by, muted]
    del,      \* per sign-in, its unregister on the way: "none", "sent", "done" or "refused"
    row,      \* what the server holds for the token: [who, muted]
    alive,    \* the sign-ins the server accepts
    ending,   \* the sign-ins the phone still has to tell the server to end
    let,      \* TRUE: the row's person was owed an unregister when the app was closed
    drops, reopens

vars == <<phase, now, owner, muted, removal, put, del, row, alive, ending, let, drops, reopens>>

NoCall    == [is |-> "none", by |-> 0, muted |-> 0]
NoRemoval == [for |-> {}, inFlight |-> FALSE]
NoRow     == [who |-> Nobody, muted |-> 0]

Who == IF now = 0 THEN Nobody ELSE owner[now]
Count == Cardinality({s \in SignIns : owner[s] # Nobody})
Still == put.is = "none" /\ \A s \in SignIns : del[s] = "none"

Init ==
    /\ phase = "noToken" /\ now = 0 /\ owner = [s \in SignIns |-> Nobody] /\ muted = 0
    /\ removal = NoRemoval /\ put = NoCall /\ del = [s \in SignIns |-> "none"]
    /\ row = NoRow /\ alive = {} /\ ending = {} /\ let = FALSE /\ drops = 0 /\ reopens = 0

(***************************************************************************)
(* PushDevice.settle: the next call from the facts: never a register       *)
(* beside another register, or beside an unregister.  pt and dl are the    *)
(* calls still on their way.                                               *)
(***************************************************************************)
Settle(ph, s, m, rem, pt, dl) ==
    LET free == IF ph = "removing" THEN "unsent" ELSE ph IN
    IF ph = "noToken" \/ (ph = "sending" /\ (WaitsItsTurn \/ s # 0 \/ rem.for = {}))
    THEN phase' = ph /\ removal' = rem /\ put' = pt /\ del' = dl
    ELSE IF rem.for # {} /\ rem.inFlight
    THEN phase' = "removing" /\ removal' = rem /\ put' = pt /\ del' = dl
    ELSE IF rem.for # {} /\ s = 0
    THEN \* The newest sign-out goes first.
         LET last == CHOOSE x \in rem.for : \A y \in rem.for : y <= x IN
         /\ phase' = "removing" /\ removal' = [rem EXCEPT !.inFlight = TRUE]
         /\ put' = pt /\ del' = [dl EXCEPT ![last] = "sent"]
    ELSE \* A new sign-in registers the token for the new person, which replaces the old row.
         /\ removal' = IF KnowsWhose /\ free # "sent" THEN rem ELSE NoRemoval
         /\ del' = dl
         /\ IF s = 0 THEN phase' = "unsent" /\ put' = pt
            ELSE IF free \in {"sent", "failed"} THEN phase' = free /\ put' = pt
            ELSE phase' = "sending" /\ put' = [is |-> "sent", by |-> s, muted |-> m]

Changed(ph) == IF ph \in {"sent", "failed"} THEN "unsent" ELSE ph

TokenComes ==
    /\ phase = "noToken"
    /\ Settle("unsent", now, muted, removal, put, del)
    /\ UNCHANGED <<now, owner, muted, row, alive, ending, let, drops, reopens>>

SignIn(p) ==
    /\ now = 0 /\ Count < MaxSignIns
    /\ LET s == Count + 1 IN
       /\ now' = s /\ owner' = [owner EXCEPT ![s] = p] /\ alive' = alive \cup {s}
       /\ Settle(Changed(phase), s, muted, removal, put, del)
    /\ UNCHANGED <<muted, row, ending, let, drops, reopens>>

\* With no token there is nothing to unregister, so nothing is owed.
SignOut ==
    /\ now # 0
    /\ now' = 0 /\ ending' = ending \cup {now}
    /\ Settle(phase, 0, muted,
              IF phase = "noToken" THEN removal
              ELSE IF KnowsWhose THEN [removal EXCEPT !.for = @ \cup {now}] ELSE [for |-> {now}, inFlight |-> FALSE],
              put, del)
    /\ UNCHANGED <<owner, muted, row, alive, let, drops, reopens>>

Mute ==
    /\ muted < MaxMutes
    /\ muted' = muted + 1
    /\ Settle(Changed(phase), now, muted + 1, removal, put, del)
    /\ UNCHANGED <<now, owner, row, alive, ending, let, drops, reopens>>

AppActive ==
    /\ phase = "failed" \/ (now = 0 /\ removal.for # {} /\ ~removal.inFlight /\ phase \notin {"sending", "noToken"})
    /\ Settle(IF phase = "failed" THEN "unsent" ELSE phase, now, muted, removal, put, del)
    /\ UNCHANGED <<now, owner, muted, row, alive, ending, let, drops, reopens>>

\* The app is closed and opened again: the phone holds its sign-in, and the token with it, and forgets what was only in memory.
Reopen ==
    /\ Still /\ reopens < MaxReopens /\ phase # "noToken"
    /\ reopens' = reopens + 1 /\ ending' = {}
    /\ let' = (let \/ \E s \in removal.for \cap alive : owner[s] = row.who)
    /\ IF KeepsToken /\ now # 0 THEN Settle("unsent", now, muted, NoRemoval, NoCall, del)
       ELSE phase' = "noToken" /\ removal' = NoRemoval /\ put' = NoCall /\ del' = del
    /\ UNCHANGED <<now, owner, muted, row, alive, drops>>

(***************************************************************************)
(* The server.                                                             *)
(***************************************************************************)
\* A register asked with a sign-in that ended is refused; the phone ends none whose register is on its way.
ServerPut ==
    /\ put.is = "sent"
    /\ row' = [who |-> owner[put.by], muted |-> put.muted] /\ let' = FALSE
    /\ put' = [put EXCEPT !.is = "done"]
    /\ UNCHANGED <<phase, now, owner, muted, removal, del, alive, ending, drops, reopens>>

ServerDelete(s) ==
    /\ del[s] = "sent"
    /\ IF s \in alive
       THEN /\ row' = IF row.who = owner[s] THEN NoRow ELSE row
            /\ let' = (let /\ row.who # owner[s])
            /\ del' = [del EXCEPT ![s] = "done"]
       ELSE del' = [del EXCEPT ![s] = "refused"] /\ UNCHANGED <<row, let>>
    /\ UNCHANGED <<phase, now, owner, muted, removal, put, alive, ending, drops, reopens>>

\* The phone has the server end a sign-in, once, also while another person's register is on its way. That request may never get
\* there, so nothing says this step must happen.
ServerEnds(s) ==
    /\ s \in ending
    /\ IF EndsLast THEN s \notin removal.for /\ del[s] = "none" /\ put.by # s ELSE Still
    /\ alive' = alive \ {s} /\ ending' = ending \ {s}
    /\ UNCHANGED <<phase, now, owner, muted, removal, put, del, row, let, drops, reopens>>

(***************************************************************************)
(* The answers, or their loss.                                             *)
(***************************************************************************)
Current == put.muted = muted /\ (KnowsWhose => put.by = now)

HearPut ==
    /\ put.is = "done"
    /\ Settle(IF Current THEN "sent" ELSE "unsent", now, muted,
              \* The token is the register's person's now: nobody else is owed an unregister.
              IF KnowsWhose THEN [removal EXCEPT !.for = @ \cap {put.by}] ELSE removal,
              NoCall, del)
    /\ UNCHANGED <<now, owner, muted, row, alive, ending, let, drops, reopens>>

LosePut ==
    /\ put.is \in {"sent", "done"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ Settle(IF Current THEN "failed" ELSE "unsent", now, muted, removal, NoCall, del)
    /\ UNCHANGED <<now, owner, muted, row, alive, ending, let, reopens>>

\* A refusal ends the unregister as an answer does: sending it again cannot help.
HearDelete(s) ==
    /\ del[s] \in {"done", "refused"}
    /\ LET dl == [del EXCEPT ![s] = "none"] IN
       IF removal.inFlight
       THEN Settle(IF phase = "removing" THEN "unsent" ELSE phase, now, muted,
                   IF KnowsWhose THEN [for |-> removal.for \ {s}, inFlight |-> FALSE] ELSE NoRemoval, put, dl)
       ELSE del' = dl /\ UNCHANGED <<phase, removal, put>>
    /\ UNCHANGED <<now, owner, muted, row, alive, ending, let, drops, reopens>>

\* Not reached: it is queued again, unless somebody signed in meanwhile, whose register goes instead.
LoseDelete(s) ==
    /\ del[s] # "none" /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ LET dl == [del EXCEPT ![s] = "none"] IN
       IF ~removal.inFlight THEN del' = dl /\ UNCHANGED <<phase, removal, put>>
       ELSE IF now = 0
       THEN removal' = [removal EXCEPT !.inFlight = FALSE] /\ del' = dl /\ UNCHANGED <<phase, put>>
       ELSE Settle(IF phase = "removing" THEN "unsent" ELSE phase, now, muted,
                   IF KnowsWhose THEN [removal EXCEPT !.inFlight = FALSE] ELSE NoRemoval, put, dl)
    /\ UNCHANGED <<now, owner, muted, row, alive, ending, let, reopens>>

Next ==
    \/ TokenComes \/ SignOut \/ Mute \/ AppActive \/ Reopen \/ ServerPut \/ HearPut \/ LosePut
    \/ \E p \in People : SignIn(p)
    \/ \E s \in SignIns : ServerDelete(s) \/ ServerEnds(s) \/ HearDelete(s) \/ LoseDelete(s)

Fairness ==
    /\ WF_vars(TokenComes) /\ WF_vars(AppActive) /\ WF_vars(ServerPut) /\ WF_vars(HearPut)
    /\ \A s \in SignIns : WF_vars(ServerDelete(s)) /\ WF_vars(HearDelete(s))

Spec == Init /\ [][Next]_vars /\ Fairness
\* For the break check of RegisterSettles and PushesStop: the app never comes back after a failure.
SpecNeverActive ==
    /\ Init /\ [][Next]_vars /\ WF_vars(TokenComes) /\ WF_vars(ServerPut) /\ WF_vars(HearPut)
    /\ \A s \in SignIns : WF_vars(ServerDelete(s)) /\ WF_vars(HearDelete(s))

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ phase \in {"noToken", "unsent", "sending", "sent", "failed", "removing"}
    /\ now \in 0..MaxSignIns /\ row.who \in People \cup {Nobody}
    /\ removal.for \subseteq SignIns /\ alive \subseteq SignIns /\ ending \subseteq SignIns

R10 ==
    Still /\ row.who \notin {Nobody, Who} =>
        let \/ \E s \in removal.for \cap alive : owner[s] = row.who

PushesStop == (now = 0) ~> (now # 0 \/ row.who = Nobody \/ let)

PushesFollowPerson == Still /\ now # 0 /\ phase = "sent" => row = [who |-> Who, muted |-> muted]

RegisterSettles == (now # 0) ~> (now = 0 \/ row = [who |-> Who, muted |-> muted])

(***************************************************************************)
(* The good outcome can happen: the phone changed hands, with an answer    *)
(* lost on the way, and the second person gets their pushes.               *)
(***************************************************************************)
NotHandedOver == ~(Still /\ now = 2 /\ drops = 1 /\ phase = "sent" /\ row.who = Who /\ Who = "ben" /\ muted = 1)
\* An unregister was lost, and the first person's pushes stopped and their sign-in ended all the same.
NotStoppedLate == ~(Still /\ now = 0 /\ drops = 1 /\ reopens = 1 /\ row.who = Nobody /\ owner[1] = "anna" /\ 1 \notin alive /\ ~let)
=============================================================================
