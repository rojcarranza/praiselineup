/-!
# The design R31 is proved of

One song with its credits in both places the app keeps them, what happens to it, and how each step reads and writes them. Each definition names
the app's own function it stands for; `proofs/cases/R31.sh` runs the same cases through those functions.

Left out: the server's own code, which the cases stand in for by giving back what it was sent with the spaces around each field taken off; the
licensed catalog, which nobody in a group saves; the rest of the chart; letters of scripts whose small letters or digits Lean does not know; and
the capital G the app gives the word God.
-/

abbrev Text := List Char

/-! ## Lines and the names in them (`SongCredits.swift`) -/

def isSpace (c : Char) : Bool := c == ' ' || c == '\t'
def trim (t : Text) : Text := ((t.dropWhile isSpace).reverse.dropWhile isSpace).reverse

/-- What stands between two names of a line. -/
def isBreak (c : Char) : Bool := c == '·' || c == '|' || c == ','

def pieces : Text → List Text
  | [] => [[]]
  | c :: rest =>
    if isBreak c then [] :: pieces rest
    else match pieces rest with
      | [] => [[c]]
      | piece :: others => (c :: piece) :: others

def digits (t : Text) : Text := t.filter Char.isDigit
/-- What may stand among the digits of one number. -/
def inNumber (c : Char) : Bool := c.isDigit || c == ' ' || c == '-'
/-- The number a text gives (`CCLINumber.plain`): its first run of digits, however they are parted; `[]` when it holds none. -/
def firstNumber (t : Text) : Text := digits ((t.dropWhile (!·.isDigit)).takeWhile inNumber)

def numberTag : Text := "CCLI Song #".toList
def numberLine (number : Text) : Text := numberTag ++ number

/-- The digits of a line that is a song number and nothing more. -/
def numberIn (line : Text) : Option Text :=
  let rest := line.drop numberTag.length
  if numberTag.isPrefixOf line && rest.all inNumber && digits rest != [] then some (digits rest) else none

inductive Role where
  | music | words
deriving DecidableEq, Repr

structure Name where
  role : Option Role
  words : Text
deriving DecidableEq, Repr

def Name.read (t : Text) : Name :=
  let part (role : Role) (tag : Text) : Option Name :=
    if tag.isPrefixOf t && trim (t.drop tag.length) != [] then some ⟨some role, trim (t.drop tag.length)⟩ else none
  match numberIn t with
  | some number => ⟨none, numberLine number⟩
  | none => (part .music "Music:".toList <|> part .words "Words:".toList).getD ⟨none, t⟩

/-- The same words, and the same part when `other` has one. -/
def Name.says (n other : Name) : Bool := n.words == other.words && (other.role == none || n.role == other.role)

def names (line : Text) : List Name := (((pieces line).map trim).filter (· != [])).map Name.read
def namesOf (lines : List Text) : List Name := lines.flatMap names

def covers (said asked : List Name) : Bool := asked.all fun name => said.any (·.says name)

def add (kept : List Text) (line : Text) : List Text :=
  if covers (namesOf kept) (names line) then kept else (kept.filter fun k => !covers (names line) (names k)) ++ [line]

/-- The lines without the ones that add nothing to the others. -/
def tidied (lines : List Text) : List Text := lines.foldl add []

def joined (separator : Text) : List Text → Text
  | [] => []
  | [line] => line
  | line :: rest => line ++ separator ++ joined separator rest

/-! ## What a chart says (`ChordPro+Credits.swift`) -/

structure Chart where
  artist : Option Text := none
  composer : Option Text := none
  lyricist : Option Text := none
  copyright : Option Text := none
  number : Option Text := none
deriving DecidableEq, Repr

inductive Field where
  | artist | composer | lyricist | copyright | number
deriving DecidableEq, Repr

def Chart.get (c : Chart) : Field → Option Text
  | .artist => c.artist | .composer => c.composer | .lyricist => c.lyricist | .copyright => c.copyright | .number => c.number

def Chart.set (c : Chart) (value : Text) : Field → Chart
  | .artist => { c with artist := some value }
  | .composer => { c with composer := some value }
  | .lyricist => { c with lyricist := some value }
  | .copyright => { c with copyright := some value }
  | .number => { c with number := some value }

def Field.named (name : Text) : Option Field :=
  let name := name.map Char.toLower
  if name = "artist".toList then some .artist
  else if name = "composer".toList then some .composer
  else if name = "lyricist".toList then some .lyricist
  else if name = "copyright".toList then some .copyright
  else if name = "ccli".toList then some .number
  else none

/-- The credit a chart's line gives: `{artist: Jane Writer}` or `{meta: artist Jane Writer}`. -/
def directive (raw : Text) : Option (Field × Text) :=
  let line := trim raw
  if line.head? = some '{' ∧ line.getLast? = some '}' ∧ line.length > 1 then
    let inside := line.tail.dropLast
    let name := trim (inside.takeWhile (· ≠ ':'))
    let value := trim ((inside.dropWhile (· ≠ ':')).drop 1)
    if name.map Char.toLower = "meta".toList then
      (Field.named (value.takeWhile (· ≠ ' '))).map (·, trim (value.dropWhile (· ≠ ' ')))
    else (Field.named name).map (·, value)
  else none

/-- What stands between two values of one field; a number is only ever one. -/
def Field.separator : Field → Option Text
  | .artist | .composer | .lyricist => some ", ".toList
  | .copyright => some " | ".toList
  | .number => none

/-- Whether `value` stands in `text` as one of its values. -/
def Entry (separator text value : Text) : Prop := (separator ++ value ++ separator) <:+: (separator ++ text ++ separator)

instance (separator text value : Text) : Decidable (Entry separator text value) := by unfold Entry; infer_instance

def Chart.take (c : Chart) (field : Field) (value : Text) : Chart :=
  if value = [] then c
  else match field.separator, c.get field with
    | some separator, some held => if Entry separator held value then c else c.set (held ++ separator ++ value) field
    | _, _ => c.set value field

/-- The chart with one more of its lines read. -/
def Chart.with (c : Chart) (line : Text) : Chart := match directive line with | some (field, value) => c.take field value | none => c

def Chart.read (lines : List Text) : Chart := lines.foldl Chart.with {}

def Field.tag : Field → Text
  | .artist => "artist".toList | .composer => "composer".toList | .lyricist => "lyricist".toList
  | .copyright => "copyright".toList | .number => "ccli".toList

/-- The credit lines that say a chart, as they are written into its text. -/
def Chart.written (c : Chart) : List Text :=
  [Field.artist, .composer, .lyricist, .copyright, .number].filterMap fun field =>
    (c.get field).map fun value => "{".toList ++ field.tag ++ ": ".toList ++ value ++ "}".toList

/-- The writers a chart names, as they are printed. -/
def Chart.writerLines (c : Chart) : List Text :=
  tidied ((c.composer.map ("Music: ".toList ++ ·)).toList ++ (c.lyricist.map ("Words: ".toList ++ ·)).toList ++ c.artist.toList)

/-- The writers on one line; a lone composer or lyricist is only the name. -/
def Chart.writersLine (c : Chart) : Option Text :=
  if c.writerLines.length > 1 then some (joined " · ".toList c.writerLines) else c.composer <|> c.lyricist <|> c.artist

/-- The number as digits alone, however the file wrote it. -/
def Chart.plain (c : Chart) : Chart := { c with number := (c.number.map firstNumber).filter (· != []) }

inductive Credit where
  | writers | copyright | number
deriving DecidableEq, Repr

def Chart.names (c : Chart) : Credit → List Name
  | .writers => namesOf c.writerLines
  | .copyright => namesOf c.copyright.toList
  | .number => namesOf (c.number.map numberLine).toList

/-! ## The two places made to agree (`SongCredits.swift`) -/

/-- The server's words for a song sent with no credit at all. -/
def notStated : Text := "Copyright not stated".toList
/-- How the church's own licence line starts, which is not the song's. -/
def churchTag : Text := "CCLI Lic".toList
/-- How the line starts that says which songs a song was combined from. -/
def combinedTag : Text := "Combined from ".toList

def lower (t : Text) : Text := t.map Char.toLower

/-- What follows the first `part` in a text; `none` when it is not there. -/
def after (part : Text) : Text → Option Text
  | [] => if part = [] then some [] else none
  | c :: rest => if part.isPrefixOf (c :: rest) then some ((c :: rest).drop part.length) else after part rest

def holds (t part : Text) : Bool := (after part t).isSome

/-- Whether the name stands in the text as whole words; `last` is what stands before the text. -/
def holdsWords (name : Text) (last : Option Char) : Text → Bool
  | [] => false
  | c :: rest =>
    (name.isPrefixOf (c :: rest) && !last.any inWord && !((c :: rest).drop name.length).head?.any inWord) || holdsWords name (some c) rest
where
  /-- A letter or a digit, or a hyphen or an apostrophe, which join two parts of one name. -/
  inWord (c : Char) : Bool :=
    c.isAlphanum || c == '-' || c == '\'' || c == '’' || (0xC0 ≤ c.toNat && c.toNat ≤ 0x24F && c != '×' && c != '÷')

/-- A line that starts as a number line and says more goes with the copyright lines, so nothing in it is lost. -/
def aboutRights (line : Text) : Bool :=
  let words := lower line
  "copyright".toList.isPrefixOf words || numberTag.isPrefixOf line
    || ["©", "(c)", "public domain", "all rights", "creativecommons.org/"].any (fun mark => holds words mark.toList)
    || "· Songbook".toList.isSuffixOf line

inductive Kind where
  | nothing | church | number (digits : Text) | notStated | combined | writer | rights
deriving DecidableEq, Repr

/-- An empty line, or a number line with no number in it. -/
def saysNothing (line : Text) : Bool := line == [] || (numberTag.isPrefixOf line && digits (line.drop numberTag.length) == [])

/-- What one printed line is about. In a Songbook song every line after the first is about its rights or its text. -/
def kindOf (said : Chart) (songbook : Bool) (line : Text) (index : Nat) : Kind :=
  if saysNothing line then .nothing
  else if churchTag.isPrefixOf line then .church
  else match numberIn line with
    | some number => .number number
    | none =>
      if line = notStated then .notStated
      else if combinedTag.isPrefixOf line then .combined
      else if covers (namesOf said.writerLines) (names line) then .writer
      else if covers (namesOf said.copyright.toList) (names line) || (if songbook then decide (index > 0) else aboutRights line) then .rights
      else .writer

def sorted (said : Chart) (songbook : Bool) (lines : List Text) : List (Text × Kind) :=
  (lines.map trim).zipIdx.map fun (line, index) => (line, kindOf said songbook line index)

def linesOf (kind : Kind) (lines : List (Text × Kind)) : List Text := (lines.filter (·.2 = kind)).map (·.1)
def numbersOf (lines : List (Text × Kind)) : List Text :=
  lines.filterMap fun line => match line.2 with | .number digits => some digits | _ => none

/-- The lines that name all both do, and whether the chart said it all already. -/
def settle (printed chart : List Text) : List Text × Bool :=
  let lines := tidied printed
  if covers (namesOf chart) (namesOf lines) then (if covers (namesOf lines) (namesOf chart) then lines else chart, true)
  else (tidied (lines ++ chart), false)

structure Credits where
  printed : List Text
  chart : Chart
deriving DecidableEq, Repr

def Credits.settled (lines : List Text) (chart : Chart) (songbook : Bool) : Credits :=
  let said := chart.plain
  let lines := sorted said songbook lines
  let number := said.number <|> (numbersOf lines).head?
  let otherNumbers := ((numbersOf lines).filter (some · ≠ number)).map numberLine
  let writers := settle (linesOf .writer lines) said.writerLines
  let rights := settle (linesOf .rights lines ++ otherNumbers) said.copyright.toList
  { chart := {
      artist := if writers.2 then said.artist else some (joined " · ".toList writers.1)
      composer := if writers.2 then said.composer else none
      lyricist := if writers.2 then said.lyricist else none
      copyright := if rights.2 then said.copyright else some (joined " | ".toList rights.1)
      number := number }
    printed :=
      linesOf .combined lines ++ writers.1 ++ rights.1.filter (numberIn · = none) ++ (if rights.1 = [] then (linesOf .notStated lines).take 1 else [])
        ++ (number.map numberLine).toList
        ++ rights.1.filter (numberIn · ≠ none) ++ linesOf .church lines }

/-! ## A song and what happens to it -/

structure Song where
  title : Text
  /-- The short name lists show. -/
  artist : Text
  printed : List Text
  chart : Chart
  songbook : Bool := false
deriving DecidableEq, Repr

/-- `Song.init`: every import, typed song, Songbook song and song read from the server or the phone's file is made here. -/
def Song.made (title artist : Text) (lines : List Text) (chart : Chart) (songbook : Bool := false) : Song :=
  let credits := Credits.settled lines chart songbook
  ⟨title, artist, credits.printed, credits.chart, songbook⟩

/-- The number in the printed lines (`CCLINumber.find`). -/
def foundNumber (lines : List Text) : Option Text :=
  lines.findSome? numberIn <|> lines.findSome? fun line => ((after numberTag line).map (·.takeWhile Char.isDigit)).filter (· != [])

/-- What a save leaves on the server: `SavedState.songBody`, with the spaces around each field taken off. -/
structure Server where
  title : Text
  artist : Text
  writers : Text
  copyright : Text
  number : Option Text
  chart : Chart

def Song.sent (s : Song) : Server :=
  let lines := s.printed.filter (!churchTag.isPrefixOf ·)
  let saysRights (line : Text) : Bool :=
    holds line "©".toList || holds (lower line) "public domain".toList || "copyright".toList.isPrefixOf (lower line)
  { title := trim s.title
    artist := trim s.artist
    writers := trim ((s.chart.lyricist <|> s.chart.artist <|> s.chart.composer).getD s.artist)
    copyright := trim ((s.chart.copyright <|> lines.find? saysRights <|> lines.getLast?).getD notStated)
    number := s.chart.number <|> foundNumber s.printed
    chart := s.chart }

/-- `SavedState.song(from:)`. -/
def Server.song (d : Server) : Song :=
  Song.made d.title (if d.artist = [] then d.writers else d.artist)
    ([d.writers, d.copyright].filter (· ≠ []) ++ (d.number.map numberLine).toList) d.chart

/-- What the person types in the editor; `none` is a field they leave alone. -/
structure Change where
  title : Option Text := none
  writers : Option Text := none
  copyright : Option Text := none
  number : Option Text := none
deriving Repr

def typed (t : Text) : Option Text := if trim t = [] then none else some (trim t)

def Song.writersField (s : Song) : Text := s.chart.writersLine.getD s.artist
def Song.copyrightField (s : Song) : Text := s.chart.copyright.getD []
def Song.numberField (s : Song) : Text := (s.chart.number <|> foundNumber s.printed).getD []

/-- `SongEditorDraft.song`: the fields as the chart's lines. Writers left alone keep the lines the chart had. -/
def Song.edited (s : Song) (change : Change) : Song :=
  let writers := change.writers.getD s.writersField
  let copyright := change.copyright.getD s.copyrightField
  let number := change.number.getD s.numberField
  let sameWriters := writers = s.writersField
  let sameCopyright := copyright = s.copyrightField
  let sameNumber := number = s.numberField
  let named : Chart := if sameWriters ∧ s.chart.writersLine.isSome then { s.chart with number := none } else { artist := typed writers }
  let chart : Chart := {
    named with
    copyright := if sameCopyright then s.chart.copyright else typed copyright
    number := if sameNumber then s.chart.number <|> foundNumber s.printed else typed number }
  let church := s.printed.filter (churchTag.isPrefixOf ·)
  let lines :=
    if sameWriters ∧ sameCopyright ∧ sameNumber then s.printed
    else if church = [] ∧ number ≠ [] then ["CCLI Licence 1234567".toList] else church
  let artist :=
    if s.artist = [] then writers
    else if sameWriters ∨ (s.writersField ≠ s.artist ∧ holdsWords s.artist none writers) then s.artist else writers
  Song.made (trim (change.title.getD s.title)) artist lines chart

def Chart.namesWriters (c : Chart) : Bool := c.artist.isSome || c.composer.isSome || c.lyricist.isSome

/-- An older version put back, or any other chart set on the song: what it names is the song's, and what it does not name stays. -/
def Song.withChart (s : Song) (new : Chart) : Song :=
  let old := s.chart.plain
  let writers := if new.namesWriters then new else old
  let said : Chart := {
    artist := writers.artist, composer := writers.composer, lyricist := writers.lyricist
    copyright := new.copyright <|> old.copyright, number := new.plain.number <|> old.number }
  if said = old then { s with chart := old }
  else
    let lines := sorted old false s.printed
    let credits := Credits.settled (linesOf .combined lines ++ (linesOf .notStated lines).take 1 ++ linesOf .church lines) said false
    { s with printed := credits.printed, chart := credits.chart }

/-- `Store.combined`. -/
def Song.combined (name : Text) (a b : Song) : Song :=
  Song.made name (a.artist ++ " / ".toList ++ b.artist)
    ((combinedTag ++ a.title ++ " and ".toList ++ b.title) :: a.printed ++ b.printed.filter (· ∉ a.printed)) {}

inductive Step where
  /-- Saved to the server and read back, on this phone or another. -/
  | saved
  /-- Written to the phone's own file and opened again. -/
  | reopened
  | edited (change : Change)
  /-- An older version put back, or a chart changed in Edit chart, by its credit lines. -/
  | chart (directives : List Text)
deriving Repr

def Song.after (s : Song) : Step → Song
  | .saved => s.sent.song
  | .reopened => Song.made s.title s.artist s.printed s.chart s.songbook
  | .edited change => s.edited change
  | .chart directives => s.withChart (Chart.read directives)

def Change.of (change : Change) : Credit → Option Text
  | .writers => change.writers | .copyright => change.copyright | .number => change.number

/-- What the editor's field shows. -/
def Song.field (s : Song) : Credit → Text
  | .writers => s.writersField | .copyright => s.copyrightField | .number => s.numberField

/-- What typed words name. -/
def saying (typed : Text) : Credit → List Name
  | .number => if firstNumber typed = [] then [] else names (numberLine (firstNumber typed))
  | _ => names typed

/-- Whether a step gives the song this credit; one that does not must leave it alone. -/
def Step.changes : Step → Credit → Bool
  | .edited change, credit => (change.of credit).isSome
  | .chart directives, .writers => (Chart.read directives).namesWriters
  | .chart directives, .copyright => (Chart.read directives).copyright.isSome
  | .chart directives, .number => (Chart.read directives).plain.number.isSome
  | _, _ => false

def Step.renames : Step → Bool
  | .edited change => change.title.isSome
  | _ => false

/-! ## Where songs come from -/

/-- `SongImport.chartCandidate`: a ChordPro file, a Word document or a text sheet, by the credit lines read in it. -/
def Song.imported (title : Text) (directives : List Text) : Song :=
  let chart := Chart.read directives
  let parts := (chart.composer.map ("Music: ".toList ++ ·)).toList ++ (chart.lyricist.map ("Words: ".toList ++ ·)).toList
  .made (trim title) ((chart.artist <|> chart.composer <|> chart.lyricist).getD [])
    ((if parts = [] then chart.artist.toList else parts) ++ chart.copyright.toList ++ (chart.plain.number.map numberLine).toList) chart

/-- `SongImport.song(from:)`: a SongSelect sheet, by what is printed on it. -/
def Song.sheet (title : Text) (writers copyright : List Text) (number licence : Option Text) : Song :=
  let chart : Chart := {
    artist := if writers = [] then none else some (joined ", ".toList writers)
    copyright := if copyright = [] then none else some (joined " | ".toList copyright), number := number }
  .made title (joined ", ".toList writers)
    ((if writers = [] then [] else [joined " | ".toList writers]) ++ copyright ++ (number.map numberLine).toList ++ licence.toList)
    (Chart.read chart.written)

/-- The songs a library can hold: made from any printed lines and any chart, as every import, typed song and Songbook song is, and whatever the
steps and combining make of them. -/
inductive InLibrary : Song → Prop where
  | made (title artist : Text) (lines directives : List Text) (songbook : Bool) :
    InLibrary (.made title artist lines (Chart.read directives) songbook)
  | after {s : Song} (step : Step) : InLibrary s → InLibrary (s.after step)
  | combined {a b : Song} (name : Text) : InLibrary a → InLibrary b → InLibrary (.combined name a b)

theorem InLibrary.imported (title : Text) (directives : List Text) : InLibrary (.imported title directives) := .made ..
theorem InLibrary.sheet (title : Text) (writers copyright : List Text) (number licence : Option Text) :
    InLibrary (.sheet title writers copyright number licence) := .made ..

/-- A line that names a credit of the song: not the church's own licence, the words for a missing copyright line, what the song was combined
from, or nothing at all. -/
def isCredit (line : Text) : Bool :=
  let line := trim line
  !(churchTag.isPrefixOf line || line == notStated || combinedTag.isPrefixOf line || saysNothing line)

/-- Everything `asked` is in the lines printed under the song's chart. -/
def Song.prints (s : Song) (asked : List Name) : Prop := covers (namesOf s.printed) asked = true
