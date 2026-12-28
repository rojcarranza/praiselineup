------------------------------- MODULE orders -------------------------------
(***************************************************************************)
(* Follows FollowTheLeader along named orders of its steps, so replay.py   *)
(* can hold what the spec says after each step beside what the app shows.  *)
(* replay.py writes the module chosen, which holds Orders.                 *)
(***************************************************************************)
EXTENDS FollowTheLeader, Sequences, TLC, chosen

VARIABLES which, done, did

Step(name, p) ==
    \/ name = "Open" /\ Open(p)
    \/ name = "Turn" /\ Turn(p)
    \/ name = "TakeLead" /\ TakeLead(p)
    \/ name = "Leave" /\ Leave(p)
    \/ name = "Put" /\ Put(p)
    \/ name = "ServerPut" /\ ServerPut(p)
    \/ name = "HearPut" /\ HearPut(p)
    \/ name = "HearRefused" /\ HearRefused(p)
    \/ name = "LosePut" /\ LosePut(p)
    \/ name = "Ask" /\ Ask(p)
    \/ name = "HearAsk" /\ HearAsk(p)
    \/ name = "LoseAsk" /\ LoseAsk(p)
    \/ name = "SendEnd" /\ SendEnd(p)
    \/ name = "ServerEnds" /\ ServerEnds(p)

Names == {"Open", "Turn", "TakeLead", "Leave", "Put", "ServerPut", "HearPut", "HearRefused", "LosePut", "Ask", "HearAsk", "LoseAsk",
          "SendEnd", "ServerEnds"}

\* The app sends as soon as it has something to send, so nothing happens before it does.
Owes(p) == latest[p] # 0 /\ putting[p].is = "none"
SendsAtOnce(name, p) == (\E q \in Leaders : Owes(q)) => name = "Put" /\ Owes(p)

StartOrder == Init /\ which \in 1..Len(Orders) /\ done = 0 /\ did = <<>>

NextInOrder ==
    /\ done < Len(Orders[which])
    /\ done' = done + 1 /\ which' = which /\ did' = Orders[which][done + 1]
    /\ SendsAtOnce(did'[1], did'[2])
    /\ Step(did'[1], did'[2])

StartRandom == Init /\ which = 0 /\ done = 0 /\ did = <<>>

NextAtRandom ==
    /\ done' = done + 1 /\ which' = which
    /\ \E name \in Names, p \in Leaders : SendsAtOnce(name, p) /\ Step(name, p) /\ did' = <<name, p>>

Shows(p) ==
    IF phase[p] = "closed" THEN "closed" ELSE phase[p] \o " " \o ToString(page[p])

Says ==
    "anna " \o Shows("anna") \o ", ben " \o Shows("ben")
    \o ", leads " \o (IF live.by = Nobody THEN Nobody ELSE live.by \o " " \o ToString(live.page))
    \o ", ends " \o (IF ending["anna"] THEN "waits" ELSE "none") \o " " \o (IF ending["ben"] THEN "waits" ELSE "none")

\* Prints each state once: with one worker, TLC looks at each state's invariants when it first finds it.
Printed == done = 0 \/ PrintT(<<"says", which, done, Says>>)
=============================================================================
