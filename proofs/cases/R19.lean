import Rules.R19

/-! Answers R19's cases from the definitions the theorem is about, one line each, in the words `app/Sources/R19Cases` uses.
A case's form is in `R19_cases.py`. -/

inductive Person where
  | A | B
deriving DecidableEq, Repr

inductive Song where
  | S | H
deriving DecidableEq, Repr

/-- What the setlist and the songs play before anybody changes them; H is a starter song, on no date. -/
def tempos : Place → Song → Nat
  | .date, .S => 72
  | .library, .S => 80
  | _, .H => 90

def leads : Person → Bool := (· = .A)

def one {α : Type} (what : String) (names : List (String × α)) (text : String) : IO α :=
  match names.lookup text with
  | some found => pure found
  | none => throw <| .userError s!"no {what} is named {text}"

def readPerson := one "person" [("A", Person.A), ("B", .B)]
def readSong := one "song" [("S", Song.S), ("H", .H)]
def readPlace := one "place" [("date", Place.date), ("library", .library)]
def marks := [("learning", Mark.learning), ("can-play", .canPlay), ("by-heart", .byHeart)]
def readMark := one "mark" (("none", none) :: marks.map fun (name, m) => (name, some m))

def readNumber (text : String) : IO Nat := match text.toNat? with
  | some n => pure n
  | none => throw <| .userError s!"{text} is no number"

def readAct (ph : Phone Person Song) : List String → IO (Act Person Song)
  | ["in", p] => return .signsIn (← readPerson p)
  | ["out", "keep"] => return .signsOut true
  | ["out", "erase"] => return .signsOut false
  | ["end"] => return .expires
  | ["mark", x, m] => return .marks (← readSong x) (← readMark m)
  | ["practise", x, a, n] | ["ladder", x, a, n] => return .practises (← readSong x) (← readPlace a) (← readNumber n)
  | ["day", n] => return .plays (← readNumber n)
  | ["ready", x, on] => return .readies (← readSong x) (on = "on")
  | ["save", x, a] => do
    let x ← readSong x
    let a ← readPlace a
    return .saves x a (ph.panel x a)
  | ["setlist"] => return .savesSetlist
  | ["sync"] => return .syncs
  | words => throw <| .userError s!"no step reads {words}"

def text (all : List String) : String := if all.isEmpty then "-" else ",".intercalate all

def shows (ph : Phone Person Song) : String := match ph.person with
  | none => "nobody"
  | some p =>
    let screen := ph.shows
    let own (x : Song) : String :=
      let mark := match (screen.own x).mark with
        | some m => ((marks.map Prod.swap).lookup m).getD ""
        | none => "-"
      s!"{mark} {((screen.own x).tempo.map toString).getD "-"}"
    let days := (List.range 10).filter (· ∈ screen.days) |>.map toString
    let team := [Person.A, .B].filter (screen.team · .S) |>.map fun | .A => "A" | .B => "B"
    s!"{match p with | .A => "A" | .B => "B"}: S {screen.tempo .date .S} {screen.tempo .library .S} {own .S}, H {screen.tempo .library .H} {own .H}, days {text days}, {if screen.ready .S then "ready" else "-"}, team {text team}"

def sent : Sent Person Song → String
  | .ready p _ on => s!"{match p with | .A => "A" | .B => "B"} {if on then "ready" else "not ready"}"
  | .tempo _ n => s!"tempo {n}"
  | .song _ n => s!"song {n}"
  | .setlist n => s!"setlist {n .S}"

def answer (line : String) : IO String := do
  let mut s : State Person Bool Song := .start tempos
  for step in line.splitOn ";" do
    match (step.splitOn " ").filter (· ≠ "") with
    | device :: words =>
      let d ← one "phone" [("1", true), ("2", false)] device
      s := s.after leads .clears d (← readAct (s.phone d) words)
    | [] => throw <| .userError "a step is empty"
  let changes := s.server.shares.sent.map sent
  return s!"1 {shows (s.phone true)} | 2 {shows (s.phone false)} | sent {if changes.isEmpty then "-" else ", ".intercalate changes}"

partial def main : IO Unit := do
  let line := (← (← IO.getStdin).getLine).trimAscii.toString
  if line ≠ "" then
    IO.println (← answer line)
    main
