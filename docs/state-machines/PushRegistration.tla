-------------------------- MODULE PushRegistration --------------------------
(***************************************************************************)
(* One phone's push registration while people sign out and in on it, mutes *)
(* change and answers are lost.                                            *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, "As built (piece 7,       *)
(* ios/PraiseLineup/Notifications)"):                                      *)
(*                                                                         *)
(*   PushesFollowPerson   Once nothing is on its way and the last register *)
(*                        got through, the server pushes to the person     *)
(*                        signed in on the phone, with the kinds they      *)
(*                        muted.                                           *)
(*   SignOutStops         Once nothing is on its way or waits after a      *)
(*                        sign-out, the server pushes to nobody on the     *)
(*                        phone.                                           *)
(*   RegisterSettles      With a network and the app in use, a signed-in   *)
(*                        person's phone is registered in the end.         *)
(*                                                                         *)
(* It covers PushDevice.after and PushModel.handle                         *)
(* (ios/PraiseLineup/Notifications) and the server's side as it is built:  *)
(* a token belongs to whoever registered it last, and an unregister only   *)
(* takes its own person's row.                                             *)
(*                                                                         *)
(* Left out: a session the server ended (the phone has nothing left to     *)
(* unregister with); an app closed while an unregister waits, which is     *)
(* kept in memory only, on purpose; a new token from Apple.  The app       *)
(* tells sign-ins apart, not people: the same person signing in again      *)
(* registers again and may be owed one unregister per session.             *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS
    People,
    MaxSignIns,    \* how many times somebody signs in
    MaxMutes,      \* how many times the muted kinds change
    MaxDrops,      \* how many requests lose their answer
    KnowsWhose,    \* TRUE: a register's answer counts only for the person it was sent for, and
                   \* everybody who signed out stays owed an unregister until one lands or a later
                   \* register takes the token over
    WaitsItsTurn   \* TRUE: an unregister never goes beside a register (as built)

Nobody == "nobody"

VARIABLES
    phase,    \* "unsent", "sending", "sent", "failed" or "removing" (there is a token throughout)
    who,      \* the person signed in, or Nobody
    muted,    \* a number for the list of muted kinds
    removal,  \* the unregister a sign-out leaves: [for, inFlight]
    put,      \* the register on its way: [is, who, muted]
    del,      \* per person, the unregister on its way with their session: "none", "sent" or "done"
    row,      \* what the server holds for the token: [who, muted]
    signIns, drops

vars == <<phase, who, muted, removal, put, del, row, signIns, drops>>

NoCall    == [is |-> "none", who |-> Nobody, muted |-> 0]
NoRemoval == [for |-> {}, inFlight |-> FALSE]
NoRow     == [who |-> Nobody, muted |-> 0]

Init ==
    /\ phase = "unsent" /\ who = Nobody /\ muted = 0
    /\ removal = NoRemoval /\ put = NoCall /\ del = [p \in People |-> "none"]
    /\ row = NoRow /\ signIns = 0 /\ drops = 0

(***************************************************************************)
(* PushDevice.settle: the next call from the facts: never a register       *)
(* beside another register, or beside an unregister.  pt and dl are the    *)
(* calls still on their way.                                               *)
(***************************************************************************)
Settle(ph, w, m, rem, pt, dl) ==
    LET free == IF ph = "removing" THEN "unsent" ELSE ph IN
    IF ph = "sending" /\ (WaitsItsTurn \/ w # Nobody \/ rem.for = {})
    THEN phase' = ph /\ removal' = rem /\ put' = pt /\ del' = dl
    ELSE IF rem.for # {} /\ rem.inFlight
    THEN phase' = "removing" /\ removal' = rem /\ put' = pt /\ del' = dl
    ELSE IF rem.for # {} /\ w = Nobody
    THEN \E p \in rem.for :
           /\ phase' = "removing" /\ removal' = [rem EXCEPT !.inFlight = TRUE]
           /\ put' = pt /\ del' = [dl EXCEPT ![p] = "sent"]
    ELSE \* A new sign-in registers the token for the new person, which replaces the old row.
         /\ removal' = IF KnowsWhose /\ free # "sent" THEN rem ELSE NoRemoval
         /\ del' = dl
         /\ IF w = Nobody THEN phase' = "unsent" /\ put' = pt
            ELSE IF free \in {"sent", "failed"} THEN phase' = free /\ put' = pt
            ELSE phase' = "sending" /\ put' = [is |-> "sent", who |-> w, muted |-> m]

Changed(ph) == IF ph \in {"sent", "failed"} THEN "unsent" ELSE ph

SignIn(p) ==
    /\ who = Nobody /\ signIns < MaxSignIns
    /\ who' = p /\ signIns' = signIns + 1
    /\ Settle(Changed(phase), p, muted, removal, put, del)
    /\ UNCHANGED <<muted, row, drops>>

SignOut ==
    /\ who # Nobody
    /\ who' = Nobody
    /\ Settle(phase, Nobody, muted,
              IF KnowsWhose THEN [removal EXCEPT !.for = @ \cup {who}] ELSE [for |-> {who}, inFlight |-> FALSE],
              put, del)
    /\ UNCHANGED <<muted, row, signIns, drops>>

Mute ==
    /\ muted < MaxMutes
    /\ muted' = muted + 1
    /\ Settle(Changed(phase), who, muted + 1, removal, put, del)
    /\ UNCHANGED <<who, row, signIns, drops>>

AppActive ==
    /\ phase = "failed" \/ (who = Nobody /\ removal.for # {} /\ ~removal.inFlight /\ phase # "sending")
    /\ Settle(IF phase = "failed" THEN "unsent" ELSE phase, who, muted, removal, put, del)
    /\ UNCHANGED <<who, muted, row, signIns, drops>>

(***************************************************************************)
(* The server.                                                             *)
(***************************************************************************)
ServerPut ==
    /\ put.is = "sent"
    /\ row' = [who |-> put.who, muted |-> put.muted]
    /\ put' = [put EXCEPT !.is = "done"]
    /\ UNCHANGED <<phase, who, muted, removal, del, signIns, drops>>

ServerDelete(p) ==
    /\ del[p] = "sent"
    /\ row' = IF row.who = p THEN NoRow ELSE row
    /\ del' = [del EXCEPT ![p] = "done"]
    /\ UNCHANGED <<phase, who, muted, removal, put, signIns, drops>>

(***************************************************************************)
(* The answers, or their loss.                                             *)
(***************************************************************************)
Current == put.muted = muted /\ (KnowsWhose => put.who = who)

HearPut ==
    /\ put.is = "done"
    /\ Settle(IF Current THEN "sent" ELSE "unsent", who, muted,
              \* The token is the register's person's now: nobody else is owed an unregister.
              IF KnowsWhose THEN [removal EXCEPT !.for = @ \cap ({put.who} \ {who})] ELSE removal,
              NoCall, del)
    /\ UNCHANGED <<who, muted, row, signIns, drops>>

LosePut ==
    /\ put.is \in {"sent", "done"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ Settle(IF Current THEN "failed" ELSE "unsent", who, muted, removal, NoCall, del)
    /\ UNCHANGED <<who, muted, row, signIns>>

HearDelete(p) ==
    /\ del[p] = "done"
    /\ LET dl == [del EXCEPT ![p] = "none"] IN
       IF removal.inFlight
       THEN Settle(IF phase = "removing" THEN "unsent" ELSE phase, who, muted,
                   IF KnowsWhose THEN [for |-> removal.for \ {p}, inFlight |-> FALSE] ELSE NoRemoval, put, dl)
       ELSE del' = dl /\ UNCHANGED <<phase, removal, put>>
    /\ UNCHANGED <<who, muted, row, signIns, drops>>

\* Not reached: it is queued again, unless somebody signed in meanwhile, whose register goes instead.
LoseDelete(p) ==
    /\ del[p] \in {"sent", "done"} /\ drops < MaxDrops
    /\ drops' = drops + 1
    /\ LET dl == [del EXCEPT ![p] = "none"] IN
       IF ~removal.inFlight THEN del' = dl /\ UNCHANGED <<phase, removal, put>>
       ELSE IF who = Nobody
       THEN removal' = [removal EXCEPT !.inFlight = FALSE] /\ del' = dl /\ UNCHANGED <<phase, put>>
       ELSE Settle(IF phase = "removing" THEN "unsent" ELSE phase, who, muted,
                   IF KnowsWhose THEN [removal EXCEPT !.inFlight = FALSE] ELSE NoRemoval, put, dl)
    /\ UNCHANGED <<who, muted, row, signIns>>

Next ==
    \/ SignOut \/ Mute \/ AppActive \/ ServerPut \/ HearPut \/ LosePut
    \/ \E p \in People : SignIn(p) \/ ServerDelete(p) \/ HearDelete(p) \/ LoseDelete(p)

Fairness ==
    /\ WF_vars(AppActive) /\ WF_vars(ServerPut) /\ WF_vars(HearPut)
    /\ \A p \in People : WF_vars(ServerDelete(p)) /\ WF_vars(HearDelete(p))

Spec == Init /\ [][Next]_vars /\ Fairness
\* For the break check of RegisterSettles: the app never comes back after a failure.
SpecNeverActive == Init /\ [][Next]_vars /\ WF_vars(ServerPut) /\ WF_vars(HearPut)

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK ==
    /\ phase \in {"unsent", "sending", "sent", "failed", "removing"}
    /\ who \in People \cup {Nobody} /\ row.who \in People \cup {Nobody}
    /\ removal.for \subseteq People

Still == put.is = "none" /\ \A p \in People : del[p] = "none"

PushesFollowPerson == Still /\ who # Nobody /\ phase = "sent" => row = [who |-> who, muted |-> muted]

SignOutStops == Still /\ who = Nobody /\ removal.for = {} => row.who = Nobody

RegisterSettles == (who # Nobody) ~> (who = Nobody \/ row = [who |-> who, muted |-> muted])

(***************************************************************************)
(* The good outcome can happen: the phone changed hands, with an answer    *)
(* lost on the way, and the second person gets their pushes.               *)
(***************************************************************************)
NotHandedOver == ~(Still /\ signIns = 2 /\ drops = 1 /\ phase = "sent" /\ row.who = who /\ who = "ben" /\ muted = 1)
=============================================================================
