import Rules.R21

/-! Answers R21's cases from the definitions the theorem is about, one line each, in the words `Sources/PraiseLineup/main.swift` uses.
A case's form is in `R21_cases.py`. -/

def readNote : List Char → Option (Note × List Char)
  | [] => none
  | c :: rest => do
    let letter ← ['C', 'D', 'E', 'F', 'G', 'A', 'B'].findFinIdx? (· == c)
    let sharps := rest.takeWhile (· == '#')
    let marks := if sharps.isEmpty then rest.takeWhile (· == 'b') else sharps
    let count : Int := marks.length
    some (⟨letter, if sharps.isEmpty then -count else count⟩, rest.drop marks.length)

def readChord (text : String) : Chord :=
  match text.toList with
  | '/' :: bass => match readNote bass with
    | some (n, []) => .bassOnly n
    | _ => .words text
  | chars => match readNote chars with
    | none => .words text
    | some (root, rest) =>
      let quality := rest.takeWhile (· != '/')
      match readNote (rest.drop (quality.length + 1)) with
      | some (bass, _) => .named root (String.ofList quality) (some bass)
      | none => .named root (String.ofList rest) none  -- What follows the slash is no note, as in "6/9".

def readKey (text : String) : IO Key :=
  match readNote text.toList with
  | some (n, rest) => pure ⟨Fin.ofNat 12 n.pitch.toNat, rest == ['m']⟩
  | none => throw <| .userError s!"no key is named {text}"

def nameOf (n : Note) : String :=
  #["C", "D", "E", "F", "G", "A", "B"][n.letter]! ++ "".pushn (if n.accidental > 0 then '♯' else '♭') n.accidental.natAbs

def Chord.shown : Chord → String
  | .named root quality bass => nameOf root ++ quality ++ (bass.map fun b => "/" ++ nameOf b).getD ""
  | .bassOnly bass => "/" ++ nameOf bass
  | .words text => text

def number (text : String) : IO Nat := match text.toNat? with
  | some n => pure n
  | none => throw <| .userError s!"{text} is no number"

def readEvent : List String → IO Event
  | ["key", k] => return .own (.key (← readKey k))
  | ["capo", n] => return .own (.capo (← number n))
  | ["lyrics", on] => return .own (.lyricsOnly (on == "on"))
  | ["practice", n] => return .own (.practice (← number n))
  | ["stagetempo", n] => return .own (.stageTempo (← number n))
  | ["pages", n] => return .own (.pages (← number n))
  | ["teamkey", k] => return .shared (.dateKey (← readKey k))
  | ["teamtempo", n] => return .shared (.dateTempo (← number n))
  | ["songtempo", n] => return .shared (.songTempo (← number n))
  | ["chord", place, wanted] => return .shared (.chord (← number place) (readChord wanted))
  | ["turn"] => return .shared .turn
  | ["turnback"] => return .shared .turnBack
  | words => throw <| .userError s!"no change reads {words}"

def words (text : String) : List String := (text.splitOn " ").filter (· ≠ "")

/-- `true` is the leader, L, whose turns move the team; `false` is the member, M. -/
def answer (line : String) : IO String := do
  let song :: steps := (line.splitOn ";").map words | throw <| .userError "an empty case"
  let [key, tempo, chart] := song | throw <| .userError s!"no song reads {song}"
  let mut s : State Bool := {
    team := {
      songKey := ← readKey key, songTempo := ← number tempo, chart := (chart.splitOn ",").map readChord, dateKey := none, dateTempo := none
      live := 0, sent := [] }
    prefs := fun _ => {}, stage := fun _ => {}, leads := id, front := some true }
  for step in steps do
    let who :: what := step | throw <| .userError "an empty change"
    s := s.after (who == "L", ← readEvent what)
  let sees (p : Bool) : String :=
    let seen := s.sees p
    let key := nameOf seen.key.note ++ if seen.key.minor then "m" else ""
    " ".intercalate [
      key, toString seen.capo, if seen.lyricsOnly then "lyrics" else "chords", toString seen.tempo, toString seen.stageTempo,
      ",".intercalate (seen.chords.map Chord.shown)]
  let sent := s.team.sent.map fun
    | .dateKey => "key" | .dateTempo => "tempo" | .song => "song" | .live => "live"
  return s!"L {sees true} | M {sees false} | page {s.team.live} | sent {",".intercalate sent}"

partial def main : IO Unit := do
  let line := (← (← IO.getStdin).getLine).trimAscii.toString
  if line ≠ "" then
    IO.println (← answer line)
    main
