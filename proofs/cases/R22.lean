import Rules.R22

/-! Answers R22's cases from the definitions the theorem is about, one line each, in the words `app/Sources/R22Cases` uses.
A case's form is in `R22_cases.py`. -/

/-- Ruth and Tom are in both groups, Sam in the band only, and Noa in none. -/
inductive Person where
  | R | T | S | N
deriving DecidableEq, Repr

/-- G is a church and V a band. -/
inductive Group where
  | G | V
deriving DecidableEq, Repr

def member : Person → List Group
  | .R | .T => [.G, .V]
  | .S => [.V]
  | .N => []

def kind : Group → GroupKind
  | .G => .church
  | .V => .band

def readScreen (word : String) : IO Screen :=
  match [Screen.home, .library, .tools, .groups, .settings].find? (·.word = word) with
  | some screen => pure screen
  | none => throw <| .userError s!"no screen is named {word}"

def readTool (word : String) : IO Tool :=
  match [Tool.songClick, .backingBand, .metronome, .tuner, .loop, .ladder].find? (·.word = word) with
  | some tool => pure tool
  | none => throw <| .userError s!"no tool is named {word}"

def readEvent : List String → IO (Event Person Group)
  | "in" :: who :: name => do
    let person ← match who with
      | "R" => pure Person.R
      | "T" => pure .T
      | "S" => pure .S
      | "N" => pure .N
      | _ => throw <| .userError s!"no person is named {who}"
    return .signIn person (" ".intercalate name)
  | ["out", "keep"] => return .signOut false
  | ["out", "erase"] => return .signOut true
  | ["end"] => return .ended
  | ["startover"] => return .startOver
  | ["open", "G"] => return .opens .G
  | ["open", "V"] => return .opens .V
  | "group" :: words => return .writes .groupName (" ".intercalate words)
  | "song" :: words => return .writes .song (" ".intercalate words)
  | "post" :: words => return .writes .post (" ".intercalate words)
  | "note" :: words => return .writes .note (" ".intercalate words)
  | ["date", days] => match days.toInt? with
    | some n => return .plans n
    | none => throw <| .userError s!"{days} is no number of days"
  | ["tab", screen] => return .tab (← readScreen screen)
  | ["play", tool] => return .practises (← readTool tool)
  | ["stage"] => return .stage
  | ["publish"] => return .publishes
  | words => throw <| .userError s!"no step reads {words}"

/-- Each new number and session gets the next place in the line, since the app's own are random. -/
def answer (line : String) : IO String := do
  let steps ← (line.splitOn ";").mapM fun step => readEvent ((step.splitOn " ").filter (· ≠ ""))
  let mut numbers : List (Number Person) := []
  let mut sessions : List Nat := []
  let mut said : List String := []
  for x in (State.run member kind shipped steps).sent do
    unless numbers.contains x.number do numbers := numbers ++ [x.number]
    unless sessions.contains x.session do sessions := sessions ++ [x.session]
    let beside := (x.payload.mergeSort fun a b => a.1 ≤ b.1).map fun w => s!" {w.1}={w.2}"
    said := said ++ [s!"{numbers.idxOf x.number}.{sessions.idxOf x.session} {x.type}{"".intercalate beside}"]
  return if said.isEmpty then "nothing" else " > ".intercalate said

partial def main : IO Unit := do
  let line := (← (← IO.getStdin).getLine).trimAscii.toString
  if line ≠ "" then
    IO.println (← answer line)
    main
