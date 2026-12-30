import Rules.Songs

/-!
Reads the cases of R17 and R33 and answers each from the definitions in Rules/Songs.lean.
proofs/cases/app/Sources/SongCases/main.swift answers the same lines with the app's own store.

A case is a person, then what they do in order, such as
`church:leader,band:member combine zion kindle church; change zion`.
The answer is every song left, each with its library, how often it was changed, the groups or the
catalog whose words it has, and whether this person may change it now.
-/

namespace Songs

def church := 0
def band := 1

def readGroup : String → Option Nat
  | "church" => some church
  | "band" => some band
  | _ => none

/-- `none` is no place at all, `some none` is Mine. -/
def readTarget : String → Option (Option Nat)
  | "mine" => some none
  | word => (readGroup word).map some

/-- The songs a phone starts with are numbered by their place in this list, and the ones made later
follow. -/
def names := ["kindle", "abide", "cornerstone", "zion", "aaron"]

def readSong (phone : Phone) (word : String) : Option Nat :=
  match names.idxOf? word with
  | some i => some i
  | none => if word = "gone" then some phone.next else
      (word.dropPrefix? "new").bind fun n => n.toNat?.map (names.length + · - 1)

def nameOf (id : Nat) : String :=
  names[id]?.getD s!"new{id - names.length + 1}"

def readPerson (word : String) : Option Person :=
  if word = "alone" then some ⟨[], []⟩ else
    (word.splitOn ",").foldlM (init := ⟨[], []⟩) fun p part =>
      match part.splitOn ":" with
      | [group, role] => (readGroup group).bind fun g =>
          if role = "leader" then some ⟨p.groups ++ [g], p.leads ++ [g]⟩
          else if role = "member" then some ⟨p.groups ++ [g], p.leads⟩
          else none
      | _ => none

/-- A song of the person's own and one of the Songbook, and for each group of theirs one of its songs,
the church's with one of its catalog. -/
def start (p : Person) : Phone :=
  let song (id : Nat) (library : Library) : Song := ⟨id, library, [library], 0⟩
  let churchSongs := if church ∈ p.groups then [song 2 .catalog, song 3 (.group church)] else []
  let bandSongs := if band ∈ p.groups then [song 4 (.group band)] else []
  { openGroup := p.groups.head?
    songs := [song 0 .mine, song 1 .songbook] ++ churchSongs ++ bandSongs
    next := names.length }

def readAction (phone : Phone) (words : List String) : Option Action :=
  match words with
  | ["open", g] => (readGroup g).map .openGroup
  | ["write", to] => (readTarget to).map .write
  | ["combine", a, b, to] => do
    return .combine (← readSong phone a) (← readSong phone b) (← readTarget to)
  | ["share", s, g] => do return .copyToGroup (← readSong phone s) (← readGroup g)
  | ["pick", s, g] => do return .copySongbook (← readSong phone s) (← readGroup g)
  | ["change", s] => (readSong phone s).map .change
  | ["delete", s] => (readSong phone s).map .delete
  | ["again", s] => (readSong phone s).map (.saveAgain · true)
  | ["again", s, "demoted"] => (readSong phone s).map (.saveAgain · false)
  | _ => none

def Song.row (p : Person) (phone : Phone) (s : Song) : String :=
  let library := match s.library with
    | .mine => "mine"
    | .songbook => "songbook"
    | .catalog => "catalog"
    | .group g => if g = church then "church" else "band"
  let held := [(Library.group church, "church"), (.group band, "band"), (.catalog, "catalog")].filterMap
    fun (l, name) => if l ∈ s.words then some name else none
  let words := if held.isEmpty then "-" else "+".intercalate held
  s!"{nameOf s.id}={library}/{s.version}/{words}/{if mayChange p phone s.library then "may" else "no"}"

def answer (line : String) : String :=
  let words := (line.splitOn " ").filter (· ≠ "")
  let result := do
    let p ← readPerson (← words.head?)
    let actions := (" ".intercalate words.tail).splitOn ";"
    let phone ← actions.foldlM (init := start p) fun phone (action : String) => do
      return step p phone (← readAction phone ((action.splitOn " ").filter (· ≠ "")))
    return " ".intercalate (phone.songs.map (Song.row p phone))
  result.getD "unreadable case"

def answerAll : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    IO.println (answer line.trimAscii.toString)

end Songs
