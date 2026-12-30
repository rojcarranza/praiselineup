import Rules.R31

/-!
Answers each case of `R31.txt` with the design the proof is about, as `R31.sh` answers it with the app's own code (`app/Sources/R31Cases`).
A case is a song and the steps it goes through, parted by " -> "; the parts of each are parted by ";".
-/

def isDirective (item : String) : Bool := item.trimAscii.toString.startsWith "{"
def texts (items : List String) : List Text := items.map String.toList

/-- The values of the items that open with `name=`. -/
def values (name : String) (items : List String) : List Text :=
  items.filterMap fun item => (item.dropPrefix? (name ++ "=")).map (·.toString.toList)

def readSong : List String → IO Song
  | "new" :: title :: artist :: items => return made title artist items false
  | "songbook" :: title :: artist :: items => return made title artist items true
  | "file" :: title :: items => return .imported title.toList (texts items)
  | "sheet" :: title :: items =>
    return .sheet title.toList (values "writer" items) (values "copyright" items) (values "number" items).head? (values "licence" items).head?
  | words => throw <| .userError s!"no song reads {words}"
where
  made (title artist : String) (items : List String) (songbook : Bool) : Song :=
    .made title.toList artist.toList (texts (items.filter (!isDirective ·))) (Chart.read (texts (items.filter isDirective))) songbook

def step (s : Song) : List String → IO Song
  | ["save"] => return s.after .saved
  | ["reopen"] => return s.after .reopened
  | "edit" :: items =>
    let field name := (values name items).head?
    return s.after (.edited { title := field "title", writers := field "writers", copyright := field "copyright", number := field "number" })
  | ["again"] => return s.after (.edited {})
  | "chart" :: items => return s.after (.chart (texts items))
  | "mix" :: name :: other => return .combined name.toList s (← readSong other)
  | words => throw <| .userError s!"no step reads {words}"

def shown (lines : List Text) : String := ";".intercalate (lines.map String.ofList)

def answer (line : String) : IO String := do
  let song :: steps := (line.splitOn " -> ").map (·.splitOn ";") | throw <| .userError "an empty case"
  let s ← steps.foldlM step (← readSong song)
  return s!"{shown [s.title]} ;; {shown [s.artist]} ;; {shown s.printed} ;; {shown s.chart.written}"

partial def main : IO Unit := do
  let line := (← (← IO.getStdin).getLine).dropEndWhile (· == '\n') |>.toString
  if line ≠ "" then
    IO.println (← answer line)
    main
