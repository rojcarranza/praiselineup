--------------------------- MODULE TaskSimulators ---------------------------
(* The simulators that the tasks of two apps share on one Mac (ios/Tools/task_simulator.sh, of which each app has a copy), each
   in every order of the commands' steps.

   Rules:
   - RunHasItsSimulator: a simulator a run's program is using is never shut down.
   - AtMostTwo: no more than two task simulators run at once, of both apps together.
   - UpKeepsItsPlace: a simulator up booted stays booted until down.

   A step is what the script does under its lock, or one thing it does outside it. Commands of both apps wait their turn in one
   line to boot a simulator that is not running, and stay at its front until theirs has booted. A simulator a run left booted
   has an idle record; it may be shut down once it has waited ten minutes (Expire), or for room when two others run.
   With Broken = "appCount" an app counts only its own simulators, and with "appLine" each app has a line of its own, as before
   the limit was shared: either alone lets a third simulator run.
   Not modelled: how an app's copy knows the other app's simulators, programs run outside the script, a command killed
   outright, deleted simulators, sweep and the heavy-run line.
   Run it with python3 ios/Tools/check_specs.py TaskSimulators. *)
EXTENDS Naturals, Sequences, FiniteSets, TLC

CONSTANTS Tasks, Commands, TaskOf, Broken

VARIABLES on, idle, old, mark, pinned, pc, kind, seen, line

\* Two commands of one task, and one each of two others.
CONSTANTS ta, tb, tc, a1, a2, b1, z1
Assigned == a1 :> ta @@ a2 :> ta @@ b1 :> tb @@ z1 :> tc
\* One app's task, and two of the other's.
AppOf == ta :> "one" @@ tb :> "two" @@ tc :> "two"

vars == <<on, idle, old, mark, pinned, pc, kind, seen, line>>

Init ==
  /\ on = [t \in Tasks |-> FALSE]      \* the simulator is booted
  /\ idle = [t \in Tasks |-> FALSE]    \* the record that a run left it booted
  /\ old = [t \in Tasks |-> FALSE]     \* that record is ten minutes old
  /\ mark = [t \in Tasks |-> FALSE]    \* the record that up booted it
  /\ pinned = [t \in Tasks |-> FALSE]  \* what a person relies on: up has answered and no down came since
  /\ pc = [c \in Commands |-> "start"]
  /\ kind = [c \in Commands |-> "run"]
  /\ seen = [c \in Commands |-> FALSE] \* the command saw its simulator booted
  /\ line = <<>>

\* A run holds its simulator from its claim to its end, and up from its claim until it answers.
Held(t) == \E c \in Commands : TaskOf[c] = t /\ pc[c] \in {"boot", "answer", "running"}
InUse(t) == Broken # "inUse" /\ Held(t)
Running == {t \in Tasks : on[t]}
InLine(c) == \E i \in 1..Len(line) : line[i] = c
Leave(c) == SelectSeq(line, LAMBDA d : d # c)
SameApp(t, u) == AppOf[t] = AppOf[u]
\* c is at the front of the line; the others that run and take a place, as c's copy of the script counts them.
AtFront(c) == Head(SelectSeq(line, LAMBDA d : Broken # "appLine" \/ SameApp(TaskOf[d], TaskOf[c]))) = c
OthersCounted(t) == {u \in Running \ {t} : Broken # "appCount" \/ SameApp(u, t)}

Start(c) ==
  /\ pc[c] = "start"
  /\ \E k \in {"run", "up"} : kind' = [kind EXCEPT ![c] = k]
  /\ pc' = [pc EXCEPT ![c] = "place"]
  /\ seen' = [seen EXCEPT ![c] = FALSE]
  /\ UNCHANGED <<on, idle, old, mark, pinned, line>>

\* A booted simulator needs no turn in the line; any other command joins its end.
Place(c) ==
  /\ pc[c] = "place"
  /\ IF on[TaskOf[c]]
       THEN /\ seen' = [seen EXCEPT ![c] = TRUE]
            /\ pc' = [pc EXCEPT ![c] = "claim"]
            /\ UNCHANGED line
       ELSE /\ line' = IF InLine(c) THEN line ELSE Append(line, c)
            /\ pc' = [pc EXCEPT ![c] = "look"]
            /\ UNCHANGED seen
  /\ UNCHANGED <<on, idle, old, mark, pinned, kind>>

Look(c) ==
  /\ pc[c] = "look" /\ AtFront(c)
  /\ LET t == TaskOf[c] IN
     IF on[t]
       THEN /\ seen' = [seen EXCEPT ![c] = TRUE]
            /\ pc' = [pc EXCEPT ![c] = "claim"]
            /\ UNCHANGED <<on, idle>>
       ELSE IF Broken = "cap" \/ Cardinality(OthersCounted(t)) < 2
         THEN /\ pc' = [pc EXCEPT ![c] = "claim"]
              /\ UNCHANGED <<on, idle, seen>>
         ELSE \E w \in Tasks :   \* make room; the script takes the longest waiting, any waiting one here
              /\ idle[w] /\ on[w] /\ ~InUse(w)
              /\ on' = [on EXCEPT ![w] = FALSE]
              /\ idle' = [idle EXCEPT ![w] = FALSE]
              /\ UNCHANGED <<pc, seen>>
  /\ UNCHANGED <<old, mark, pinned, kind, line>>

Claim(c) ==
  /\ pc[c] = "claim"
  /\ LET t == TaskOf[c] IN
     IF seen[c] /\ ~on[t]      \* shut down since the look: it needs a place like any other
       THEN /\ pc' = [pc EXCEPT ![c] = "place"]
            /\ seen' = [seen EXCEPT ![c] = FALSE]
            /\ UNCHANGED <<idle, mark>>
       ELSE /\ idle' = [idle EXCEPT ![t] = FALSE]
            /\ mark' = [mark EXCEPT ![t] = IF kind[c] = "up" THEN TRUE ELSE (mark[t] /\ on[t])]
            /\ pc' = [pc EXCEPT ![c] = "boot"]
            /\ UNCHANGED seen
  /\ UNCHANGED <<on, old, pinned, kind, line>>

Boot(c) ==
  /\ pc[c] = "boot"
  /\ on' = [on EXCEPT ![TaskOf[c]] = TRUE]
  /\ line' = Leave(c)
  /\ pc' = [pc EXCEPT ![c] = IF kind[c] = "up" THEN "answer" ELSE "running"]
  /\ UNCHANGED <<idle, old, mark, pinned, kind, seen>>

\* up marks the simulator again once it booted, as a down may have come meanwhile, forgets that a run which ended meanwhile
\* left it waiting, and prints its id.
Answer(c) ==
  /\ pc[c] = "answer"
  /\ mark' = [mark EXCEPT ![TaskOf[c]] = TRUE]
  /\ pinned' = [pinned EXCEPT ![TaskOf[c]] = on[TaskOf[c]]]
  /\ idle' = [idle EXCEPT ![TaskOf[c]] = FALSE]
  /\ pc' = [pc EXCEPT ![c] = "start"]
  /\ UNCHANGED <<on, old, kind, seen, line>>

\* A run ends: it records that it left the simulator booted, unless up booted it.
Finish(c) ==
  /\ pc[c] = "running"
  /\ LET t == TaskOf[c] IN
     IF mark[t] /\ Broken # "up"
       THEN UNCHANGED <<idle, old>>
       ELSE /\ idle' = [idle EXCEPT ![t] = TRUE]
            /\ old' = [old EXCEPT ![t] = FALSE]
  /\ pc' = [pc EXCEPT ![c] = "start"]
  /\ UNCHANGED <<on, mark, pinned, kind, seen, line>>

Down(t) ==
  /\ mark' = [mark EXCEPT ![t] = FALSE]
  /\ pinned' = [pinned EXCEPT ![t] = FALSE]
  /\ IF InUse(t)
       THEN UNCHANGED <<on, idle>>
       ELSE /\ on' = [on EXCEPT ![t] = FALSE]
            /\ idle' = [idle EXCEPT ![t] = FALSE]
  /\ UNCHANGED <<old, pc, kind, seen, line>>

TenMinutesPass(t) ==
  /\ idle[t] /\ ~old[t]
  /\ old' = [old EXCEPT ![t] = TRUE]
  /\ UNCHANGED <<on, idle, mark, pinned, pc, kind, seen, line>>

\* Another command, the full run's look at the Mac among them, shuts down a simulator that waited ten minutes.
Expire(t) ==
  /\ idle[t] /\ old[t] /\ on[t] /\ ~InUse(t)
  /\ on' = [on EXCEPT ![t] = FALSE]
  /\ idle' = [idle EXCEPT ![t] = FALSE]
  /\ UNCHANGED <<old, mark, pinned, pc, kind, seen, line>>

Next ==
  \/ \E c \in Commands : Start(c) \/ Place(c) \/ Look(c) \/ Claim(c) \/ Boot(c) \/ Answer(c) \/ Finish(c)
  \/ \E t \in Tasks : Down(t) \/ TenMinutesPass(t) \/ Expire(t)

Spec == Init /\ [][Next]_vars

RunHasItsSimulator == \A c \in Commands : pc[c] = "running" => on[TaskOf[c]]
AtMostTwo == Cardinality(Running) <= 2
UpKeepsItsPlace == \A t \in Tasks : pinned[t] => on[t]

\* Expected to fail: shows that two runs do get to run at once after a third simulator was shut down for one of them.
NothingHappens ==
  ~ \E c, d \in Commands : /\ TaskOf[c] # TaskOf[d] /\ pc[c] = "running" /\ pc[d] = "running"
                           /\ \E t \in Tasks : ~on[t] /\ old[t]
=============================================================================
