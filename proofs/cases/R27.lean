import Rules.R27

/-! Answers R27's cases from the definitions the theorem is about, one line each, in the words `app/Sources/R27Cases` uses.
A case's form is in `R27_cases.py`. -/

def number (text : String) : IO Int := match text.toNat? with
  | some n => return n
  | none => throw <| .userError s!"{text} is no number"

def readMinute (text : String) : IO Int := do match text.splitOn ":" with
  | [h, m] => return (← number h) * 60 + (← number m)
  | _ => throw <| .userError s!"{text} is no time of day"

/-- "3-20:30": 20:30 UTC on day 3. -/
def readMoment (text : String) : IO Int := do match text.splitOn "-" with
  | [day, time] => return (← number day) * 1440 + (← readMinute time)
  | _ => throw <| .userError s!"{text} is no moment"

/-- The zones' offsets in the days a case can reach. -/
def zones : List (String × Int) := [("amsterdam", 60), ("london", 0), ("newyork", -300), ("kolkata", 330), ("tokyo", 540)]

/-- `slow` and `added` hold up the system, not what a phone that waits for it ends with, so no event stands for them. -/
def readEvent : List String → IO (Option (Event String))
  | ["date", d, t] => return some (.hears d (some ⟨← readMoment t, false⟩))
  | ["date", d, t, "songs"] => return some (.hears d (some ⟨← readMoment t, true⟩))
  | ["drop", d] => return some (.hears d none)
  | ["remind", "off"] => return some (.reminds none)
  | ["remind", t] => return some (.reminds (some (← readMinute t)))
  | ["stage"] => return some (.stage true)
  | ["exit"] => return some (.stage false)
  | ["behind"] => return some .behind
  | ["front"] => return some .front
  | ["close"] => return some .closes
  | ["zone", z] => match zones.lookup z with
    | some offset => return some (.travels offset)
    | none => throw <| .userError s!"no zone is named {z}"
  | ["until", t] => return some (.passes (← readMoment t))
  | ["push"] => return some .push
  | ["slow", _] | ["added"] => return none
  | words => throw <| .userError s!"no step reads {words}"

def two (n : Int) : String := if n < 10 then s!"0{n}" else s!"{n}"

def shown (a : Arrival) : String :=
  let kind := match a.kind with
    | .practice => "p"
    | .dayBefore => "d"
  s!"{kind} {a.time / 1440}-{two (a.time % 1440 / 60)}:{two (a.time % 60)}"

def answer (line : String) : IO String := do
  let events ← (line.splitOn ";").mapM fun step => readEvent ((step.splitOn " ").filter (· ≠ ""))
  match (State.run .sound { now := 480, zone := 60 } (events.filterMap id)).arrived with
  | [] => return "-"
  | arrived => return ", ".intercalate (arrived.map shown)

partial def main : IO Unit := do
  let line := (← (← IO.getStdin).getLine).trimAscii.toString
  if line ≠ "" then
    IO.println (← answer line)
    main
