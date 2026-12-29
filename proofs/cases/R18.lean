import Rules.R18

def pieces (text : String) : List Nat := if text == "-" then [] else (text.splitOn ",").filterMap String.toNat?

def kindOf : String → Option Kind
  | "note" => some .note
  | "drawing" => some .drawing
  | _ => none

def move (text : String) : Option Move :=
  match (text.trimAscii.toString.splitOn " ") with
  | ["again"] => some .savedAgain
  | [verb, kind, place, rest] => do
    let kind ← kindOf kind
    let place ← place.toNat?
    match verb with
    | "write" => some (.write kind place (pieces rest))
    | "share" => some (.share kind place (rest == "on"))
    | "moved" => return .moved kind place (← rest.toNat?)
    | _ => none
  | _ => none

/-- Reads one case, moves with a semicolon between them, and prints the pieces others are shown. -/
def answer (line : String) : String :=
  match (line.trimAscii.toString.splitOn ";").mapM move with
  | none => "unreadable case"
  | some moves =>
    let seen := (run moves).seen.eraseDups.mergeSort
    if seen.isEmpty then "nothing" else ",".intercalate (seen.map toString)

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    IO.println (answer line)
