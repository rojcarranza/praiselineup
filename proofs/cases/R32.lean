import Rules.R32

/-! Answers R32's cases from the definitions the theorem is about, one line each, in the words `app/Sources/R32Cases` uses.
A case's form is in `R32_cases.py`. -/

inductive Group where
  | G | H | V
deriving DecidableEq, Repr

inductive Song where
  | A | B
deriving DecidableEq, Repr

def isChurch : Group → Bool
  | .V => false
  | _ => true

def readGroup : String → IO Group
  | "G" => pure .G
  | "H" => pure .H
  | "V" => pure .V
  | text => throw <| .userError s!"no group is named {text}"

def readSong : String → IO Song
  | "A" => pure .A
  | "B" => pure .B
  | text => throw <| .userError s!"no song is named {text}"

def readEvent : List String → IO (Event Group Song)
  | ["licence", x, "-"] => return .licence (← readSong x) ⟨none⟩
  | ["licence", x, t] => match t.toNat? with
    | some n => return .licence (← readSong x) ⟨some n⟩
    | none => throw <| .userError s!"{t} is no time"
  | ["end", x] => return .ends (← readSong x)
  | ["on", g] => return .switch (← readGroup g) true
  | ["off", g] => return .switch (← readGroup g) false
  | ["team", g, x] => return .teamAdds (← readGroup g) (← readSong x)
  | ["undo", g, x] => return .teamDrops (← readGroup g) (← readSong x)
  | ["tick"] => return .tick
  | ["refresh"] => return .refresh
  | ["open", g] => return .opens (← readGroup g)
  | ["leave"] => return .leaves
  | ["add", x] => return .adds (← readSong x)
  | ["drop", x] => return .drops (← readSong x)
  | words => throw <| .userError s!"no step reads {words}"

def shows (s : State Group Song) : String :=
  let songs (p : Song → Bool) : String :=
    match ([(Song.A, "A"), (.B, "B")].filter fun (x, _) => p x).map (·.2) with
    | [] => "-"
    | found => ",".intercalate found
  let inOpen (place : Group → Place Group) (x : Song) : Bool := s.opened.any fun g => s.shows x (place g)
  -- Add from library leaves out what the setlist already has.
  let add x := inOpen .picker x && !s.opened.any fun g => decide (x ∈ s.setlist g)
  s!"library {songs (s.shows · .library)} | add {songs add} | date {songs (inOpen .date)}"

def answer (line : String) : IO String := do
  let steps ← (line.splitOn ";").mapM fun step => readEvent ((step.splitOn " ").filter (· ≠ ""))
  let mut s : State Group Song := .start [.G, .H, .V]
  let mut shown := [shows s]
  for step in steps do
    s := s.after isChurch .everyChurch step
    if shown.head? ≠ some (shows s) then shown := shows s :: shown
  return " > ".intercalate shown.reverse

partial def main : IO Unit := do
  let line := (← (← IO.getStdin).getLine).trimAscii.toString
  if line ≠ "" then
    IO.println (← answer line)
    main
