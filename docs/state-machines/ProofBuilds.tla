----------------------------- MODULE ProofBuilds -----------------------------
(* The build folders that proof checks keep on one computer (proofs/cases/app/build.sh and folder.py), in every order of the
   steps of checks that run at the same time.

   Rules, for checks that run:
   - NoneShared: two checks never build in the same kept folder.
   - OnePlace: a check builds in one place from its first script to its end: one kept folder, or its own checkout when every
     folder was in use.
   - BuildsOnce: no other check makes a check build the app again.
   - Untouched: what a check built in its folder stays there until the check ends.
   - WaitsForItsOwn: a check waits for no program but its own at a folder's lock.
   - AtMostKept: no more than Most folders are kept.

   A check runs some scripts at the same time, one for each rule, and each script asks for the check's folder. A step is what is
   done under a lock: to claim a folder (Claim), to begin a build in it once its own lock is free (Lock), to end that (Unlock).
   A check that has asked for nothing yet is one that starts later. It may end, or be killed at any moment (Kill), and its scripts then go on alone for a while. One that has no folder yet
   then asks for itself. A folder is free when the one it is noted for has ended and nobody holds its lock.

   With Broken = "script" a folder is noted for the script and not for its check, as when a lock alone kept checks apart. With
   "inUse" a claim takes any folder, with "lock" it takes one whose lock is held, with "again" a script does not look whether
   the folder is still its own once it has the lock, with "most" folders are never too many, and with "note" a check that found
   every folder in use asks again at its next script.

   Not modelled: which free folder a check takes, a build that fails, a folder that may not be written, and a check whose
   processes cannot be read, which builds in its checkout.
   Run it with python3 ios/Tools/check_specs.py ProofBuilds. *)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS Checks, Scripts, Folders, Most, Broken, None

VARIABLES phase, noted, lock, holds, pc, at, sent, places, builds

vars == <<phase, noted, lock, holds, pc, at, sent, places, builds>>

Jobs == Checks \X Scripts
Checkout == "checkout"
Kept == {f \in Folders : noted[f] # None}

Init ==
  /\ phase = [c \in Checks |-> "running"]
  /\ noted = [f \in Folders |-> None]       \* whom the folder is noted for; None: there is no such folder yet
  /\ lock = [f \in Folders |-> None]
  /\ holds = [f \in Folders |-> None]       \* the check whose source was built there last
  /\ pc = [j \in Jobs |-> "idle"]
  /\ at = [j \in Jobs |-> None]             \* the place the script was given
  /\ sent = [c \in Checks |-> FALSE]        \* the note that the check builds in its checkout
  /\ places = [c \in Checks |-> {}]         \* where the check has built while it ran
  /\ builds = [c \in Checks |-> 0]          \* how many builds it made in kept folders while it ran

Running(c) == phase[c] = "running"
\* A script of a check that was killed is on its own.
Asks(j) == IF Running(j[1]) /\ Broken # "script" THEN <<j[1]>> ELSE j
Alive(who) == IF who \in Jobs THEN pc[who] \notin {"idle", "done"} ELSE who # None /\ Running(who[1])
Free(f) == /\ f \in Kept
           /\ ~Alive(noted[f]) \/ Broken = "inUse"
           /\ lock[f] = None \/ Broken = "lock"
RoomForOne == Cardinality(Kept) < Most \/ Broken = "most"

Began(j) ==
  /\ pc[j] = "idle" /\ Running(j[1])
  /\ pc' = [pc EXCEPT ![j] = "claim"]
  /\ UNCHANGED <<phase, noted, lock, holds, at, sent, places, builds>>

Goes(j, place) ==
  /\ at' = [at EXCEPT ![j] = place]
  /\ pc' = [pc EXCEPT ![j] = IF place = Checkout THEN "done" ELSE "wait"]
  /\ places' = IF place = Checkout /\ Running(j[1]) THEN [places EXCEPT ![j[1]] = @ \cup {Checkout}] ELSE places

Claim(j) ==
  /\ pc[j] = "claim"
  /\ LET mine == {f \in Kept : noted[f] = Asks(j)}
         free == {f \in Kept : Free(f)}
         new == Folders \ Kept
         told == sent[j[1]] /\ Running(j[1]) /\ Broken # "note"
     IN CASE mine # {} -> \E f \in mine : Goes(j, f) /\ UNCHANGED <<noted, sent>>
          [] mine = {} /\ told -> Goes(j, Checkout) /\ UNCHANGED <<noted, sent>>
          [] mine = {} /\ ~told /\ free # {} ->
               \E f \in free : Goes(j, f) /\ noted' = [noted EXCEPT ![f] = Asks(j)] /\ UNCHANGED sent
          [] mine = {} /\ ~told /\ free = {} /\ new # {} /\ RoomForOne ->
               \E f \in new : Goes(j, f) /\ noted' = [noted EXCEPT ![f] = Asks(j)] /\ UNCHANGED sent
          [] OTHER -> Goes(j, Checkout) /\ sent' = [sent EXCEPT ![j[1]] = Running(j[1])] /\ UNCHANGED noted
  /\ UNCHANGED <<phase, lock, holds, builds>>

\* The script has the folder's lock: it builds unless what is there is its check's already.
Lock(j) ==
  /\ pc[j] = "wait" /\ lock[at[j]] = None
  /\ LET f == at[j] IN
     IF noted[f] \in {<<j[1]>>, j} \/ Broken = "again"
       THEN /\ lock' = [lock EXCEPT ![f] = j]
            /\ holds' = [holds EXCEPT ![f] = j[1]]
            /\ pc' = [pc EXCEPT ![j] = "build"]
            /\ places' = IF Running(j[1]) THEN [places EXCEPT ![j[1]] = @ \cup {f}] ELSE places
            /\ builds' = IF Running(j[1]) /\ holds[f] # j[1] THEN [builds EXCEPT ![j[1]] = @ + 1] ELSE builds
       ELSE pc' = [pc EXCEPT ![j] = "done"] /\ UNCHANGED <<lock, holds, places, builds>>
  /\ UNCHANGED <<phase, noted, at, sent>>

Unlock(j) ==
  /\ pc[j] = "build"
  /\ lock' = [lock EXCEPT ![at[j]] = None]
  /\ pc' = [pc EXCEPT ![j] = "done"]
  /\ UNCHANGED <<phase, noted, holds, at, sent, places, builds>>

End(c) ==
  /\ Running(c) /\ \A s \in Scripts : pc[<<c, s>>] = "done"
  /\ phase' = [phase EXCEPT ![c] = "ended"]
  /\ UNCHANGED <<noted, lock, holds, pc, at, sent, places, builds>>

Kill(c) ==
  /\ Running(c)
  /\ phase' = [phase EXCEPT ![c] = "ended"]
  /\ UNCHANGED <<noted, lock, holds, pc, at, sent, places, builds>>

Next ==
  \/ \E c \in Checks : End(c) \/ Kill(c)
  \/ \E j \in Jobs : Began(j) \/ Claim(j) \/ Lock(j) \/ Unlock(j)

Spec == Init /\ [][Next]_vars

NoneShared == \A c, d \in Checks : c # d /\ Running(c) /\ Running(d) => places[c] \cap places[d] \cap Folders = {}
OnePlace == \A c \in Checks : Running(c) => Cardinality(places[c]) <= 1
BuildsOnce == \A c \in Checks : builds[c] <= 1
Untouched == \A c \in Checks, f \in Folders : Running(c) /\ f \in places[c] => holds[f] = c
WaitsForItsOwn == \A j \in Jobs : Running(j[1]) /\ pc[j] = "wait" /\ lock[at[j]] # None => lock[at[j]][1] = j[1]
AtMostKept == Cardinality(Kept) <= Most

\* Which check, script or folder is which makes no difference.
Alike == Permutations(Checks) \cup Permutations(Scripts) \cup Permutations(Folders)

\* The good outcomes, said as if they never happened.
NeverTogether == Cardinality({c \in Checks : Running(c) /\ places[c] \cap Folders # {}}) < Most
NeverUsedAgain == ~\E c, d \in Checks : c # d /\ phase[c] = "ended" /\ phase[d] = "ended" /\ places[c] \cap places[d] \cap Folders # {}
=============================================================================
