--------------------------- MODULE TaskSimulators ---------------------------
(* The simulators that the tasks of two apps share on one Mac (ios/Tools/task_simulator.sh, of which each app has a copy), each
   in every order of the commands' steps.

   Rules:
   - R15 (docs/ARCHITECTURE.md): no more than two task simulators run at once, of both apps together.
   - RunHasItsSimulator: a simulator a run's program is using is never shut down.
   - UpKeepsItsPlace: a simulator up booted stays booted until down.
   - KeepsItsPlace: no command boots a simulator ahead of one that joined the line before it, also when that one finds its place
     taken and waits again or its simulator does not boot, unless that one gave up its turn to a run that holds the Mac's memory
     (Yield) or to another task as its own has a simulator (GoBack), or gave up its boot (GiveUp). One that was stopped while it waited
     (Stop) has its place again once it runs again, but nobody waits for it meanwhile, nor for its return once a place was in sight.
   - KeepsOnePlace: a command never takes a place while its task has another simulator that is used or that up booted, and a command of
     another task waits in the line.
   - JoinsTheLine: a command whose simulator a run left booted joins the line, like any other, while a command of another task waits there.
   - WaitsWithATurn: a sized run whose simulator a run left booted stands in the Mac's line with a turn in this one, so that it does not
     go behind a later command when that simulator is shut down meanwhile. An older copy's run put inside that line by hand can still take
     the turn (Yield).
   - SomeoneElseCan: when a command goes back in the line for that, a command of another task is in it that has no simulator and so takes
     the place: tasks never go on letting each other pass.
   - NoStandstill: while a place is free, the commands never all wait for each other.
   - OneRunAtATime: a run boots, readies and uses a simulator only while no other run does, as it first removes the app the other
     would be testing. An up does not wait for a run, nor a run for an up.
   - NeverWaitsWithMemory: a command inside the Mac's line, put there by hand or started for the task's second simulator by a run that holds
     its memory, never waits for another command: it goes on to its boot or is refused.
   - RunsItsProgram: a sized run ends only once its program has run or its boot was given up, and runs it once, however often it
     had to wait again.

   A step is what the script does under its lock, or one thing it does outside it. Commands of both apps wait their turn in one
   line to boot a simulator that is not running, and stay at its front until theirs has booted. A simulator a run left booted
   has an idle record; it may be shut down once it has waited ten minutes (Expire), or for room when two others run.
   A run given sizes ("sized") also needs the Mac's line for heavy runs, here memory for one run at a time: with a place in sight it
   turns to that line and stays at the front of this one (keep_ticket); the run that line lets in takes the place, or gives the
   memory back when it is gone, and waits again where it stood. It says that the place is gone in a file ("gone"), which the
   command that joined the Mac's line reads once that run ended, as the run's status can be the program's own. A run put inside
   the Mac's line by hand ("inside") holds that memory until it ends, so it is refused where any other would wait (Refuse); with
   Broken = "insideWaits" it waits like any other, as before. One of an older copy of the script ("older") still waits, so a sized run
   ahead of it lets go of its turn (Yield), the one way to lose it.
   With Broken = "leaves" a sized run leaves this line when it turns to the Mac's line, as before it kept its turn, and with
   "noYield" it never lets go of it. With "oneFile" the sized runs for one simulator share the file, as before each had its own.
   With Broken = "appCount" an app counts only its own simulators, and with "appLine" each app has a line of its own, as before
   the limit was shared: either alone lets a third simulator run.
   A command that a run with that memory starts for its task's second simulator ("nested") is refused where any other would wait, as the
   memory is the run's until that command ends (Refuse). With Broken = "nestedWaits" it waits like any other, as before.
   A run that finds another on its simulator waits until that one ends ("wait") and gives up its turn here meanwhile; one the Mac's
   line let in gives the memory back first. With Broken = "together" it goes on beside the other, as before.
   A simulator that does not boot is booted again while its command keeps its turn, which moves nothing here, so a boot may fail any
   number of times before it works or is given up (GiveUp). The script gives up after boot_tries. With Broken = "bootLeaves" a command whose
   boot failed leaves the line and joins its end again.
   While another task waits a task keeps one place (OneIsEnough): its command goes back to the end of the line (GoBack), and one whose
   simulator only waits joins the line too. OwnerOf says whose a simulator is; a settings file gives one task two with TwoDevices.
   While a sized run waits in the Mac's line, every simulator that only waits is shut down, its own too (GiveMemory). With Broken =
   "noTicket" such a run joins this line only when another task waits, as before, and with "freesUsed" one in use is shut down too.
   With Broken = "keepsTwo" a command takes the place all the same, and with "skipsLine" one whose simulator is booted never joins, as before.
   A command stopped while it waits leaves its ticket, which nobody waits for, and its next run takes that ticket back (Place) unless the hour
   for it is over (Forget). So one can come back ahead of the command at the front of the line, which alone counts the free places and holds the
   turn for that: it gives the turn up only when it looks again (GiveTurn). MayStop says which commands are ever stopped, none unless a settings
   file names some; only then does the turn have steps of its own, as without a stop the front of the line is the first ticket.
   With Broken = "stopLoses" a stopped command's next run joins the end of the line, as before; with "noTurn" one that comes back does not wait
   for the turn, and with "keepsTurn" the command at the front never steps back for it.
   Not modelled: a command stopped while its simulator boots, how long a ticket is kept, and that one whose simulator was booted meanwhile
   leaves its ticket for its task's next wait (here it is gone). Nor a run started inside a run on the same simulator, which does not wait, a
   sized run put inside the Mac's line by hand, which is refused like any other there,
   how an app's copy knows the other app's simulators, programs run outside the script, sweep, and how long the script waits before it yields
   or shuts down what only waits. Nor deleted simulators: the script deletes only one it could shut down, and the next run makes it again.
   Run it with python3 ios/Tools/check_specs.py TaskSimulators. *)
EXTENDS Naturals, Sequences, FiniteSets, TLC

CONSTANTS Tasks, Commands, TaskOf, Kinds, Broken

VARIABLES on, idle, old, mark, pinned, pc, kind, seen, line, came, inner, gone, turn, away, late

\* Two commands of one task, and one each of two others.
CONSTANTS ta, tb, tc, a1, a2, b1, z1
Assigned == a1 :> ta @@ a2 :> ta @@ b1 :> tb @@ z1 :> tc
\* One app's task, and two of the other's.
AppOf == ta :> "one" @@ tb :> "two" @@ tc :> "two"

\* Each of Tasks is one simulator, of a task of its own; or ta and tb are two simulators of one task.
OwnerOf == [t \in Tasks |-> t]
TwoDevices == ta :> ta @@ tb :> ta @@ tc :> tc

MayStop == {}
OneCommand == {a1}
AnyCommand == Commands

stops == <<turn, away, late>>
vars == <<on, idle, old, mark, pinned, pc, kind, seen, line, came, inner, gone, turn, away, late>>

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
  /\ came = <<>>                       \* the commands that wait for a place, in the order they joined the line
  \* A sized run in the Mac's line: "no" until that line lets it in, then "kept" with the turn it kept in this line, "none"
  \* without one, or "own" with one it took itself.
  /\ inner = [c \in Commands |-> "no"]
  /\ gone = {}                         \* the files that say a run the Mac's line let in found no place
  /\ turn = "none"                     \* the command at the front of the line, or that was when it left
  /\ away = {}                         \* the stopped commands whose ticket is kept
  /\ late = {}                         \* those that came back once the command with the turn had a place in sight

\* A run holds its simulator from its claim to its end, and up from its claim until it answers.
Held(t) == \E c \in Commands : TaskOf[c] = t /\ pc[c] \in {"boot", "answer", "running"}
InUse(t) == Broken # "inUse" /\ Held(t)
Running == {t \in Tasks : on[t]}
InLine(c) == \E i \in 1..Len(line) : line[i] = c
Live(c) == InLine(c) /\ c \notin away
Without(q, c) == SelectSeq(q, LAMBDA d : d # c)
Outer(c) == kind[c] = "sized" /\ inner[c] = "no"
HoldsMemory(c) == inner[c] # "no" \/ (kind[c] \in {"inside", "older"} /\ pc[c] # "start")
\* Another run uses c's simulator.
OtherRun(c) ==
  /\ Broken # "together" /\ kind[c] # "up"
  /\ \E d \in Commands \ {c} : TaskOf[d] = TaskOf[c] /\ kind[d] # "up" /\ pc[d] \in {"boot", "running"}
\* The simulator runs only because a run left it booted, so it gives its place to whoever needs one.
OnlyWaits(t) == idle[t] /\ on[t] /\ ~InUse(t)
SameTask(t, u) == OwnerOf[t] = OwnerOf[u]
HasAnother(c) == \E t \in Tasks \ {TaskOf[c]} : SameTask(t, TaskOf[c]) /\ on[t] /\ ~OnlyWaits(t)
AnotherWaits(c) == \E i \in 1..Len(line) : Live(line[i]) /\ ~SameTask(TaskOf[line[i]], TaskOf[c])
OneIsEnough(c) == HasAnother(c) /\ AnotherWaits(c)
\* d is the run that c was started in.
StartedIn(c, d) ==
  /\ kind[d] \in {"sized", "inside", "older"} /\ pc[d] = "running"
  /\ TaskOf[d] # TaskOf[c] /\ SameTask(TaskOf[d], TaskOf[c])
\* c ends where any other command would wait.
Refused(c) == (kind[c] = "nested" /\ Broken # "nestedWaits") \/ (kind[c] = "inside" /\ Broken # "insideWaits")
MemoryFree == \A c \in Commands : ~HoldsMemory(c)
SameApp(t, u) == AppOf[t] = AppOf[u]
\* The file of c's own that says so.
FileOf(c) == IF Broken = "oneFile" THEN TaskOf[c] ELSE c
\* c is at the front of the line; the others that run and take a place, as c's copy of the script counts them.
AtFront(c) == Head(SelectSeq(line, LAMBDA d : Broken # "appLine" \/ SameApp(TaskOf[d], TaskOf[c]))) = c
Stopping == MayStop # {}
LiveAhead(c) == \E i, j \in 1..Len(line) : i < j /\ line[j] = c /\ Live(line[i])
TurnFree(c) == turn \in {"none", c} \/ ~Live(turn) \/ Broken = "noTurn"
Behind(c) == IF InLine(c) THEN LiveAhead(c) \/ ~TurnFree(c) ELSE \E d \in Commands : Live(d)
\* c looks for a place now.
Looks(c) == IF Stopping THEN pc[c] = "turn" ELSE pc[c] = "look" /\ AtFront(c)
\* c goes on to its boot without asking again who is ahead, unless it finds no place.
PlaceInSight(c) == pc[c] \in {"turn", "heavy", "claim", "boot"} \/ (pc[c] = "place" /\ inner[c] # "no")
OthersCounted(t) == {u \in Running \ {t} : Broken # "appCount" \/ SameApp(u, t)}

Start(c) ==
  /\ pc[c] = "start"
  /\ \E k \in Kinds : (k \in {"inside", "older"} => MemoryFree) /\ (k = "nested" => \E d \in Commands : StartedIn(c, d)) /\ kind' = [kind EXCEPT ![c] = k]
  /\ pc' = [pc EXCEPT ![c] = "place"]
  /\ seen' = [seen EXCEPT ![c] = FALSE]
  /\ UNCHANGED <<on, idle, old, mark, pinned, line, came, inner, gone>>

\* c turns to the Mac's line, keeping its turn in this one if it has one.
ToMacsLine(c) ==
  /\ pc' = [pc EXCEPT ![c] = "heavy"]
  /\ line' = IF Broken = "leaves" THEN Without(line, c) ELSE line
  /\ gone' = gone \ {FileOf(c)}
  /\ UNCHANGED <<on, idle, seen, came, inner>>

\* c waits for the other run on its simulator, and gives up its turn in the line.
WaitForRun(c) ==
  /\ pc' = [pc EXCEPT ![c] = "wait"]
  /\ line' = Without(line, c)
  /\ came' = Without(came, c)
  /\ UNCHANGED <<on, idle, seen, inner, gone>>

\* A sized run's command turns to the Mac's line only while no other run uses its simulator.
LeaveOuter(c) == IF OtherRun(c) THEN WaitForRun(c) ELSE ToMacsLine(c)

RunEnded(c) ==
  /\ pc[c] = "wait" /\ ~OtherRun(c)
  /\ pc' = [pc EXCEPT ![c] = "place"]
  /\ seen' = [seen EXCEPT ![c] = FALSE]
  /\ UNCHANGED <<on, idle, old, mark, pinned, kind, line, came, inner, gone>>

\* The run the Mac's line let in found no place, or another run on its simulator: it gives the memory back, and a turn it took itself only a moment ago.
GiveBack(c) ==
  /\ pc' = [pc EXCEPT ![c] = "ended"]
  /\ gone' = gone \cup {FileOf(c)}
  /\ inner' = [inner EXCEPT ![c] = "no"]
  /\ IF inner[c] = "own"
       THEN line' = Without(line, c) /\ came' = Without(came, c)
       ELSE UNCHANGED <<line, came>>
  /\ UNCHANGED <<on, idle, seen>>

\* c would have to wait, and the Mac's memory would stay taken meanwhile: it ends with nothing started.
Refuse(c) ==
  /\ pc' = [pc EXCEPT ![c] = "start"]
  /\ line' = Without(line, c)
  /\ came' = Without(came, c)
  /\ UNCHANGED <<on, idle, seen, inner, gone>>

\* The command that joined the Mac's line reads the file and waits again; without it, it takes the status as its program's.
WaitAgain(c) ==
  /\ pc[c] = "ended"
  /\ pc' = [pc EXCEPT ![c] = IF FileOf(c) \in gone THEN "place" ELSE "never ran"]
  /\ gone' = gone \ {FileOf(c)}
  /\ seen' = [seen EXCEPT ![c] = FALSE]
  /\ UNCHANGED <<on, idle, old, mark, pinned, kind, line, came, inner>>

\* A booted simulator needs no turn in the line, unless it only waits and another task does too, or its run is to wait in the Mac's line.
\* Any other command joins its end, or takes back the ticket it kept when it was stopped. A run in the Mac's line that kept no turn waits
\* behind nobody here, as it holds memory.
Place(c) ==
  /\ pc[c] = "place"
  /\ IF on[TaskOf[c]] /\ (Broken = "skipsLine" \/ (~Live(c) /\ (~OnlyWaits(TaskOf[c]) \/ ~(AnotherWaits(c) \/ (Outer(c) /\ Broken # "noTicket")))))
       THEN /\ IF c \in away
                 THEN line' = Without(line, c) /\ came' = Without(came, c) /\ away' = away \ {c}
                 ELSE UNCHANGED <<line, came, away>>
            /\ IF Outer(c)
                 THEN IF OtherRun(c)
                   THEN pc' = [pc EXCEPT ![c] = "wait"] /\ UNCHANGED gone
                   ELSE pc' = [pc EXCEPT ![c] = "heavy"] /\ gone' = gone \ {FileOf(c)}
                 ELSE pc' = [pc EXCEPT ![c] = "claim"] /\ UNCHANGED gone
            /\ seen' = [seen EXCEPT ![c] = IF Outer(c) THEN @ ELSE TRUE]
            /\ UNCHANGED <<on, idle, inner, turn, late>>
       ELSE IF inner[c] = "none" /\ \E d \in Commands : Live(d)
         THEN GiveBack(c) /\ UNCHANGED stops
       ELSE IF Refused(c) /\ Behind(c)
         THEN Refuse(c) /\ away' = away \ {c} /\ UNCHANGED <<turn, late>>
         ELSE /\ line' = IF InLine(c) THEN line ELSE Append(line, c)
              /\ came' = IF \E i \in 1..Len(came) : came[i] = c THEN came ELSE Append(came, c)
              /\ inner' = [inner EXCEPT ![c] = IF @ = "none" THEN "own" ELSE @]
              /\ away' = away \ {c}
              /\ late' = IF c \in away /\ turn \in Commands \ {c} /\ Live(turn) /\ PlaceInSight(turn) THEN late \cup {c} ELSE late
              \* A run the Mac's line let in has the turn already, or is alone in the line.
              /\ turn' = IF Stopping /\ inner[c] # "no" THEN c ELSE IF turn = c /\ ~Live(c) THEN "none" ELSE turn
              /\ pc' = [pc EXCEPT ![c] = IF Stopping /\ inner[c] # "no" THEN "turn" ELSE "look"]
              /\ UNCHANGED <<on, idle, seen, gone>>
  /\ UNCHANGED <<old, mark, pinned, kind>>

TakeTurn(c) ==
  /\ Stopping /\ pc[c] = "look" /\ TurnFree(c)
  /\ ~LiveAhead(c) \/ (Broken = "keepsTurn" /\ turn = c)
  /\ pc' = [pc EXCEPT ![c] = "turn"]
  /\ turn' = c
  /\ late' = {}
  /\ UNCHANGED <<on, idle, old, mark, pinned, kind, seen, line, came, inner, gone, away>>

GiveTurn(c) ==
  /\ Broken # "keepsTurn"
  /\ pc[c] = "look" /\ turn = c /\ LiveAhead(c)
  /\ turn' = "none"
  /\ UNCHANGED <<on, idle, old, mark, pinned, pc, kind, seen, line, came, inner, gone, away, late>>

\* A stopped command came back ahead of c before c took its turn.
RefuseBehind(c) ==
  /\ pc[c] = "look" /\ Refused(c) /\ Behind(c)
  /\ Refuse(c)
  /\ UNCHANGED <<old, mark, pinned, kind, turn, away, late>>

\* A time limit or a kill ends the command while it waits, here or in the Mac's line.
Stop(c) ==
  /\ c \in MayStop /\ Live(c) /\ pc[c] \in {"look", "turn", "heavy", "claim"}
  /\ pc' = [pc EXCEPT ![c] = "start"]
  /\ inner' = [inner EXCEPT ![c] = "no"]
  /\ away' = away \cup {c}
  /\ line' = IF Broken = "stopLoses" THEN Without(line, c) ELSE line
  /\ UNCHANGED <<on, idle, old, mark, pinned, kind, seen, came, gone, turn, late>>

Forget(c) ==
  /\ c \in away /\ pc[c] = "start"
  /\ away' = away \ {c}
  /\ line' = Without(line, c)
  /\ came' = Without(came, c)
  /\ UNCHANGED <<on, idle, old, mark, pinned, pc, kind, seen, inner, gone, turn, late>>

\* A place is there, but this task has one and another task waits. A run the Mac's line let in gives the memory back first.
GoBack(c) ==
  IF inner[c] # "no"
    THEN GiveBack(c) /\ UNCHANGED turn
    ELSE /\ line' = Append(Without(line, c), c)
         /\ came' = Append(Without(came, c), c)
         /\ turn' = "none"
         /\ pc' = [pc EXCEPT ![c] = "look"]
         /\ UNCHANGED <<on, idle, seen, inner, gone>>

\* c could take a place now. Its own simulator in use, or booted by up, has its place already.
PlaceThere(c) ==
  LET t == TaskOf[c] IN
  IF on[t] THEN OnlyWaits(t) ELSE Cardinality(OthersCounted(t)) < 2 \/ \E w \in Tasks : OnlyWaits(w)
GoesBack(c) == Looks(c) /\ PlaceThere(c) /\ OneIsEnough(c)

\* No place is there: c looks again later, and asks first who is ahead.
LookAgain(c) == Stopping /\ pc' = [pc EXCEPT ![c] = "look"] /\ UNCHANGED <<on, idle, seen, line, came, inner, gone>>

Look(c) ==
  /\ Looks(c)
  /\ LET t == TaskOf[c]
         place == Broken = "cap" \/ Cardinality(OthersCounted(t)) < 2
         waiting == {w \in Tasks : OnlyWaits(w)}
     IN
     IF GoesBack(c) /\ Broken # "keepsTwo"
       THEN IF Refused(c) THEN Refuse(c) /\ UNCHANGED turn ELSE GoBack(c)
     ELSE /\ UNCHANGED turn
          /\ IF Outer(c)
               THEN IF on[t] \/ place \/ waiting # {} THEN LeaveOuter(c) ELSE LookAgain(c)
             ELSE IF on[t]
               THEN /\ seen' = [seen EXCEPT ![c] = TRUE]
                    /\ pc' = [pc EXCEPT ![c] = "claim"]
                    /\ UNCHANGED <<on, idle, line, came, inner, gone>>
             ELSE IF place
               THEN /\ pc' = [pc EXCEPT ![c] = "claim"]
                    /\ UNCHANGED <<on, idle, seen, line, came, inner, gone>>
             ELSE IF waiting = {}
               THEN IF inner[c] # "no" THEN GiveBack(c) ELSE IF Refused(c) THEN Refuse(c) ELSE LookAgain(c)
             ELSE \E w \in waiting :   \* make room; the script takes the longest waiting, any waiting one here
                    /\ on' = [on EXCEPT ![w] = FALSE]
                    /\ idle' = [idle EXCEPT ![w] = FALSE]
                    /\ pc' = [pc EXCEPT ![c] = IF inner[c] = "no" THEN "look" ELSE @]
                    /\ UNCHANGED <<seen, line, came, inner, gone>>
  /\ UNCHANGED <<old, mark, pinned, kind, away, late>>

\* The Mac's line lets the run in, which then looks for its place itself.
Admit(c) ==
  /\ pc[c] = "heavy" /\ MemoryFree
  /\ pc' = [pc EXCEPT ![c] = "place"]
  /\ inner' = [inner EXCEPT ![c] = IF InLine(c) THEN "kept" ELSE "none"]
  /\ UNCHANGED <<on, idle, old, mark, pinned, kind, seen, line, came, gone>>

Yield(c) ==
  /\ Broken # "noYield"
  /\ pc[c] = "heavy" /\ InLine(c)
  /\ \E d \in Commands : Live(d) /\ kind[d] = "older"
  /\ line' = Without(line, c)
  /\ came' = Without(came, c)
  /\ UNCHANGED <<on, idle, old, mark, pinned, pc, kind, seen, inner, gone>>

Claim(c) ==
  /\ pc[c] = "claim"
  /\ LET t == TaskOf[c] IN
     IF seen[c] /\ ~on[t]      \* shut down since the look: it needs a place like any other
       THEN /\ pc' = [pc EXCEPT ![c] = "place"]
            /\ seen' = [seen EXCEPT ![c] = FALSE]
            /\ UNCHANGED <<on, idle, mark, line, came, inner, gone>>
     ELSE IF OtherRun(c)
       THEN /\ IF inner[c] # "no" THEN GiveBack(c) ELSE IF Refused(c) THEN Refuse(c) ELSE WaitForRun(c)
            /\ UNCHANGED mark
       ELSE /\ idle' = [idle EXCEPT ![t] = FALSE]
            /\ mark' = [mark EXCEPT ![t] = IF kind[c] = "up" THEN TRUE ELSE (mark[t] /\ on[t])]
            /\ pc' = [pc EXCEPT ![c] = "boot"]
            /\ UNCHANGED <<on, seen, line, came, inner, gone>>
  /\ UNCHANGED <<old, pinned, kind>>

Boot(c) ==
  /\ pc[c] = "boot"
  /\ on' = [on EXCEPT ![TaskOf[c]] = TRUE]
  /\ line' = Without(line, c)
  /\ came' = Without(came, c)
  /\ pc' = [pc EXCEPT ![c] = IF kind[c] = "up" THEN "answer" ELSE "running"]
  /\ UNCHANGED <<idle, old, mark, pinned, kind, seen, inner, gone>>

\* The simulator did not boot in the last try either. The command ends with no program started and gives up its turn. The idle record
\* a run then leaves is not here: the script takes no simulator that does not run as waiting, and the next claim removes the record.
GiveUp(c) ==
  /\ pc[c] = "boot" /\ ~on[TaskOf[c]]
  /\ line' = Without(line, c)
  /\ came' = Without(came, c)
  /\ pc' = [pc EXCEPT ![c] = "start"]
  /\ inner' = [inner EXCEPT ![c] = "no"]
  /\ UNCHANGED <<on, idle, old, mark, pinned, kind, seen, gone>>

BootLeaves(c) ==
  /\ Broken = "bootLeaves"
  /\ pc[c] = "boot" /\ ~on[TaskOf[c]]
  /\ line' = Without(line, c)
  /\ pc' = [pc EXCEPT ![c] = "place"]
  /\ seen' = [seen EXCEPT ![c] = FALSE]
  /\ UNCHANGED <<on, idle, old, mark, pinned, kind, came, inner, gone>>

\* up marks the simulator again once it booted, as a down may have come meanwhile, forgets that a run which ended meanwhile
\* left it waiting, and prints its id.
Answer(c) ==
  /\ pc[c] = "answer"
  /\ mark' = [mark EXCEPT ![TaskOf[c]] = TRUE]
  /\ pinned' = [pinned EXCEPT ![TaskOf[c]] = on[TaskOf[c]]]
  /\ idle' = [idle EXCEPT ![TaskOf[c]] = FALSE]
  /\ pc' = [pc EXCEPT ![c] = "start"]
  /\ UNCHANGED <<on, old, kind, seen, line, came, inner, gone>>

\* A run ends: it records that it left the simulator booted, unless up booted it. A sized one that finds the file there takes it
\* that its program has yet to run. Its program ends after the command it started.
Finish(c) ==
  /\ pc[c] = "running"
  /\ ~\E d \in Commands : kind[d] = "nested" /\ pc[d] # "start" /\ StartedIn(d, c)
  /\ LET t == TaskOf[c] IN
     IF mark[t] /\ Broken # "up"
       THEN UNCHANGED <<idle, old>>
       ELSE /\ idle' = [idle EXCEPT ![t] = TRUE]
            /\ old' = [old EXCEPT ![t] = FALSE]
  /\ pc' = [pc EXCEPT ![c] = IF inner[c] # "no" /\ FileOf(c) \in gone THEN "runs twice" ELSE "start"]
  /\ inner' = [inner EXCEPT ![c] = "no"]
  /\ UNCHANGED <<on, mark, pinned, kind, seen, line, came, gone>>

Down(t) ==
  /\ mark' = [mark EXCEPT ![t] = FALSE]
  /\ pinned' = [pinned EXCEPT ![t] = FALSE]
  /\ IF InUse(t)
       THEN UNCHANGED <<on, idle>>
       ELSE /\ on' = [on EXCEPT ![t] = FALSE]
            /\ idle' = [idle EXCEPT ![t] = FALSE]
  /\ UNCHANGED <<old, pc, kind, seen, line, came, inner, gone>>

TenMinutesPass(t) ==
  /\ idle[t] /\ ~old[t]
  /\ old' = [old EXCEPT ![t] = TRUE]
  /\ UNCHANGED <<on, idle, mark, pinned, pc, kind, seen, line, came, inner, gone>>

\* Another command, the full run's look at the Mac among them, shuts down a simulator that waited ten minutes.
Expire(t) ==
  /\ idle[t] /\ old[t] /\ on[t] /\ ~InUse(t)
  /\ on' = [on EXCEPT ![t] = FALSE]
  /\ idle' = [idle EXCEPT ![t] = FALSE]
  /\ UNCHANGED <<old, mark, pinned, pc, kind, seen, line, came, inner, gone>>

\* While a sized run stands in the Mac's line, a simulator that only waits gives its memory back.
GiveMemory(t) ==
  /\ \E c \in Commands : pc[c] = "heavy"
  /\ OnlyWaits(t) \/ (Broken = "freesUsed" /\ on[t])
  /\ on' = [on EXCEPT ![t] = FALSE]
  /\ idle' = [idle EXCEPT ![t] = FALSE]
  /\ UNCHANGED <<old, mark, pinned, pc, kind, seen, line, came, inner, gone>>

\* The next step of a command that has started.
Step(c) ==
  \/ Place(c) \/ TakeTurn(c) \/ GiveTurn(c) \/ RefuseBehind(c) \/ Look(c)
  \/ /\ UNCHANGED stops
     /\ \/ Admit(c) \/ WaitAgain(c) \/ RunEnded(c) \/ Yield(c) \/ Claim(c) \/ Boot(c) \/ GiveUp(c) \/ BootLeaves(c) \/ Answer(c) \/ Finish(c)

Next ==
  \/ \E c \in Commands : (Start(c) /\ UNCHANGED stops) \/ Step(c) \/ Stop(c) \/ Forget(c)
  \/ \E t \in Tasks : (Down(t) \/ TenMinutesPass(t) \/ Expire(t) \/ GiveMemory(t)) /\ UNCHANGED stops

Spec == Init /\ [][Next]_vars

\* For VIEW, so that TLC takes two states that differ only in what no later step reads as one: Start sets kind again, a new idle
\* record sets old, only Claim reads seen, and a turn counts while its command is in the line. came, pinned and late are read by rules
\* alone, so a setup that checks one of those takes WithHistory.
ReadLater == <<on, idle, [t \in Tasks |-> idle[t] /\ old[t]], mark, pc, [c \in Commands |-> IF pc[c] = "start" THEN "none" ELSE kind[c]],
               [c \in Commands |-> pc[c] = "claim" /\ seen[c]], line, inner, gone,
               IF turn \in Commands /\ Live(turn) THEN turn ELSE "none", away>>
WithHistory == <<ReadLater, came, pinned, late>>

R15 == Cardinality(Running) <= 2

RunHasItsSimulator == \A c \in Commands : pc[c] = "running" => on[TaskOf[c]]
UpKeepsItsPlace == \A t \in Tasks : pinned[t] => on[t]
KeepsItsPlace ==
  \A c \in Commands : pc[c] = "boot" /\ ~on[TaskOf[c]] =>
    \E i \in 1..Len(came) : came[i] = c /\ \A j \in 1..(i - 1) : came[j] \in away \cup late
\* A step in which c takes a place, or keeps the one a run left it: a sized run's command only turns to the Mac's line here.
Takes(c) == pc[c] \in {"place", "look", "turn"} /\ pc'[c] \in {"claim", "heavy"}
KeepsOnePlace ==
  [][\A c \in Commands : Takes(c) /\ OneIsEnough(c) => on[TaskOf[c]] /\ ~OnlyWaits(TaskOf[c])]_vars
JoinsTheLine == [][\A c \in Commands : Takes(c) /\ OnlyWaits(TaskOf[c]) /\ AnotherWaits(c) => InLine(c)]_vars
\* A step in which a sized run's command turns to the Mac's line.
WaitsWithATurn == [][\A c \in Commands : pc[c] # "heavy" /\ pc'[c] = "heavy" /\ OnlyWaits(TaskOf[c]) => InLine(c)']_vars
SomeoneElseCan ==
  \A c \in Commands : GoesBack(c) => \E d \in Commands : Live(d) /\ ~SameTask(TaskOf[d], TaskOf[c]) /\ ~HasAnother(d)
NoStandstill ==
  Cardinality(Running) < 2 /\ (\E c \in Commands : pc[c] # "start") => \E c \in Commands : ENABLED Step(c)

OneRunAtATime ==
  \A c, d \in Commands : c # d /\ TaskOf[c] = TaskOf[d] /\ kind[c] # "up" /\ kind[d] # "up" =>
    ~(pc[c] \in {"boot", "running"} /\ pc[d] \in {"boot", "running"})

NeverWaitsWithMemory == \A c \in Commands : kind[c] \in {"inside", "nested"} /\ pc[c] \notin {"start", "running"} => ENABLED Step(c)

RunsItsProgram == \A c \in Commands : pc[c] \notin {"never ran", "runs twice"}

\* Expected to fail: shows that two runs do get to run at once after a third simulator was shut down for one of them.
NothingHappens ==
  ~ \E c, d \in Commands : /\ TaskOf[c] # TaskOf[d] /\ pc[c] = "running" /\ pc[d] = "running"
                           /\ \E t \in Tasks : ~on[t] /\ old[t]
\* Expected to fail: shows that a task still gets to use two simulators at once.
OneTaskNeverUsesTwo ==
  ~ \E c, d \in Commands : TaskOf[c] # TaskOf[d] /\ SameTask(TaskOf[c], TaskOf[d]) /\ pc[c] = "running" /\ pc[d] = "running"
\* Expected to fail: shows that a stopped command comes back to the line ahead of one that waited on.
StoppedNeverFirst ==
  [][\A c \in away : ~(Live(c)' /\ \E i, j \in 1..Len(line) : i < j /\ line'[i] = c /\ Live(line[j]))]_vars
\* Expected to fail: shows that a command started inside a run gets its second simulator when a place is free.
NestedNeverRuns == ~ \E c \in Commands : kind[c] = "nested" /\ pc[c] = "running"
\* Expected to fail: shows that a sized run gets to run in the place whose turn it kept.
SizedNeverRuns == ~ \E c \in Commands : inner[c] = "kept" /\ pc[c] = "running"
=============================================================================
