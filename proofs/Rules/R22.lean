/-!
# R22

Analytics are anonymous counts, sent only while signed in, and never carry a name, a group's song, post text or a note
(`docs/PRD.md`, 6.6 rule 8).

This is a design of one phone that people take turns on. A person signs in and out, the server ends their sign-in, and a player who is not
signed in starts over. The phone fills with words: people's and groups' names, songs, posts and notes. People open tabs, practise, start stage
mode and publish setlists, signed in or not, and the phone counts these with signals to an outside service. A signal is all that service gets.

The theorem says three things of every history:

1. A signal is sent only in a moment when a person is signed in.
2. A signal is a count of one of four things, with nothing beside it but words from the fixed list `fixedWords`, under a number the phone
   drew at random.
3. Take the same history with every word people wrote replaced by any other, and the people by any others in the same groups. The signals are
   the same, one by one, the numbers on them too. So nobody can read from them a name, a song, a post, a note, or who it was.

The number on a signal is one the phone drew at random, and erasing the phone draws a new one. It says that two signals came from one phone,
never whose it is: the next person who signs in there counts under the same number.

The design takes it that the phone knows at once when a sign-in is over. The app learns it as its screen next updates.

`Design` holds the three choices the rule rests on. `always_sending_breaks`, `song_titles_break` and `account_numbers_break` change one each,
and each has a history that breaks the rule.

Not in it: how many signals reach the service, a signal still on its way when the person signs out, what the service can tell from the
connection itself, crash reports, and counts the server makes.
-/

inductive GroupKind where
  | band | church
deriving DecidableEq, Repr

inductive Screen where
  | home | library | tools | groups | settings
deriving DecidableEq, Repr

inductive Tool where
  | songClick | backingBand | metronome | tuner | loop | ladder
deriving DecidableEq, Repr

/-- What a text on the phone is. -/
inductive Text where
  | personName | groupName | song | post | note
deriving DecidableEq, Repr

/-- The number a signal counts under. -/
inductive Number (Person : Type) where
  /-- The n-th number this phone drew at random. -/
  | drawn (n : Nat)
  /-- Made from the person's account. -/
  | account (p : Option Person)
deriving DecidableEq, Repr

structure Signal (Person : Type) where
  type : String
  payload : List (String × String)
  number : Number Person
  /-- The run of signals this one is in, a random number as well. -/
  session : Nat
deriving DecidableEq, Repr

structure Design where
  /-- Whether a count first asks if a person is signed in. -/
  asksSignedIn : Bool
  /-- Whether a practice start names the song last written on the phone. -/
  namesSong : Bool
  /-- Whether the number is made from the account and not drawn at random. -/
  numbersAccount : Bool
deriving DecidableEq, Repr

def shipped : Design := { asksSignedIn := true, namesSong := false, numbersAccount := false }

structure State (Person Group : Type) where
  /-- The person signed in. -/
  person : Option Person
  opened : Option Group
  /-- Every group's dates, as whole days from today. -/
  dates : Group → List Int
  texts : List (Text × String)
  screen : Screen
  /-- The screen counted last: one opened again is not a new count. -/
  counted : Option Screen
  drawn : Nat
  session : Nat
  /-- Every signal that left the phone, oldest first. -/
  sent : List (Signal Person)

inductive Event (Person Group : Type) where
  | signIn (p : Person) (name : String)
  | signOut (erase : Bool)
  /-- The server ends the sign-in. -/
  | ended
  /-- A player who is not signed in erases the phone. -/
  | startOver
  | opens (g : Group)
  | writes (kind : Text) (words : String)
  /-- The open group gets a date, this many days from today. -/
  | plans (days : Int)
  | tab (screen : Screen)
  | practises (tool : Tool)
  | stage
  | publishes
deriving DecidableEq, Repr

def Screen.word : Screen → String
  | .home => "sunday"
  | .library => "library"
  | .tools => "tools"
  | .groups => "team"
  | .settings => "settings"

def Tool.word : Tool → String
  | .songClick => "songClick"
  | .backingBand => "backingBand"
  | .metronome => "metronome"
  | .tuner => "tuner"
  | .loop => "loop"
  | .ladder => "ladder"

/-- How far away the next date is, in five words. -/
def daysWord : Option Int → String
  | none => "none"
  | some d => if d ≤ 0 then "0" else if d = 1 then "1" else if d ≤ 3 then "2-3" else "4+"

def signalTypes : List String :=
  ["PraiseLineup.screenOpened", "PraiseLineup.practiceStarted", "PraiseLineup.stageModeUsed", "PraiseLineup.setlistPublished"]

/-- All that may stand beside a count. -/
def fixedWords : List (String × String) :=
  [("screen", "sunday"), ("screen", "library"), ("screen", "tools"), ("screen", "team"), ("screen", "settings"),
   ("tool", "songClick"), ("tool", "backingBand"), ("tool", "metronome"), ("tool", "tuner"), ("tool", "loop"), ("tool", "ladder"),
   ("group", "justMe"), ("group", "band"), ("group", "church"),
   ("nextDate", "none"), ("nextDate", "0"), ("nextDate", "1"), ("nextDate", "2-3"), ("nextDate", "4+")]

section
variable {Person Group : Type} [DecidableEq Group]

-- The groups each person is in, in the order the app opens them, and what each group is.
variable (member : Person → List Group) (kind : Group → GroupKind)

namespace State

def count (d : Design) (s : State Person Group) (type : String) (payload : List (String × String)) : State Person Group :=
  if d.asksSignedIn ∧ s.person.isNone then s
  else { s with sent := s.sent ++ [⟨type, payload, if d.numbersAccount then .account s.person else .drawn s.drawn, s.session⟩] }

def countScreen (d : Design) (s : State Person Group) : State Person Group :=
  if s.counted = some s.screen ∨ (d.asksSignedIn ∧ s.person.isNone) then s
  else { s.count d "PraiseLineup.screenOpened" [("screen", s.screen.word)] with counted := some s.screen }

/-- Days until the person's next date in any group; a date before today is none. -/
def nextDate (s : State Person Group) : Option Int :=
  (((s.person.map member).getD []).flatMap s.dates).filter (0 ≤ ·) |>.min?

def groupWord (s : State Person Group) : String := match s.opened.map kind with
  | none => "justMe"
  | some .band => "band"
  | some .church => "church"

def practice (d : Design) (s : State Person Group) (tool : Tool) : List (String × String) :=
  [("tool", tool.word), ("group", s.groupWord kind), ("nextDate", daysWord (s.nextDate member))]
    ++ if d.namesSong then (s.texts.reverse.find? (·.1 = .song)).toList.map (("song", ·.2)) else []

def enters (s : State Person Group) (p : Person) (name : String) : State Person Group :=
  { s with person := some p, opened := (member p).head?, texts := s.texts ++ [(.personName, name)] }

/-- The app goes back to Home, with no person signed in. -/
def leaves (s : State Person Group) : State Person Group := { s with person := none, opened := none, screen := .home }

def erased (s : State Person Group) : State Person Group :=
  { s.leaves with texts := [], counted := none, drawn := s.drawn + 1, session := s.session + 1 }

def after (d : Design) (s : State Person Group) : Event Person Group → State Person Group
  | .signIn p name => match s.person with
    | some _ => s
    | none => (s.enters member p name).countScreen d
  | .signOut erase => match s.person with
    | some _ => if erase then s.erased.countScreen d else s.leaves.countScreen d
    | none => s
  | .ended => match s.person with
    | some _ => s.leaves.countScreen d
    | none => s
  | .startOver => match s.person with
    | some _ => s
    | none => s.erased.countScreen d
  | .opens g => match s.person with
    | some p => if g ∈ member p then { s with opened := some g } else s
    | none => s
  | .writes kind words => { s with texts := s.texts ++ [(kind, words)] }
  | .plans days => match s.opened with
    | some o => { s with dates := fun g => if g = o then s.dates g ++ [days] else s.dates g }
    | none => s
  | .tab screen => { s with screen }.countScreen d
  | .practises tool => s.count d "PraiseLineup.practiceStarted" (s.practice member kind d tool)
  | .stage => s.count d "PraiseLineup.stageModeUsed" []
  | .publishes => s.count d "PraiseLineup.setlistPublished" []

/-- A new install, on Home. -/
def start : State Person Group :=
  { person := none, opened := none, dates := fun _ => [], texts := [], screen := .home, counted := none, drawn := 0, session := 0, sent := [] }

def run (d : Design) (history : List (Event Person Group)) : State Person Group := history.foldl (·.after member kind d) start

end State

/-- Other people and other words in place of the ones in a history. -/
structure Disguise (Person : Type) where
  person : Person → Person
  words : Text → String → String

def Disguise.event (c : Disguise Person) : Event Person Group → Event Person Group
  | .signIn p name => .signIn (c.person p) (c.words Text.personName name)
  | .writes kind words => .writes kind (c.words kind words)
  | e => e

/-- One of the four counts, with fixed words beside it, under a number drawn at random. -/
def Anonymous (x : Signal Person) : Prop :=
  x.type ∈ signalTypes ∧ (∀ w ∈ x.payload, w ∈ fixedWords) ∧ ∃ n, x.number = .drawn n

/-! ## The proof -/

private def Disguise.state (c : Disguise Person) (s : State Person Group) : State Person Group :=
  { s with person := s.person.map c.person, texts := s.texts.map fun t => (t.1, c.words t.1 t.2) }

omit [DecidableEq Group] in
private theorem disguised_count (c : Disguise Person) (s : State Person Group) (type : String) (payload : List (String × String)) :
    (c.state s).count shipped type payload = c.state (s.count shipped type payload) := by
  cases h : s.person <;> simp [State.count, Disguise.state, shipped, h]

omit [DecidableEq Group] in
private theorem disguised_screen (c : Disguise Person) (s : State Person Group) :
    (c.state s).countScreen shipped = c.state (s.countScreen shipped) := by
  cases h : s.person <;> simp only [State.countScreen, State.count, Disguise.state, shipped, h] <;> (repeat' split) <;> simp_all

private theorem disguised_after (c : Disguise Person) (same : ∀ p, member (c.person p) = member p) (s : State Person Group)
    (e : Event Person Group) : (c.state s).after member kind shipped (c.event e) = c.state (s.after member kind shipped e) := by
  have next : (c.state s).nextDate member = s.nextDate member := by
    cases h : s.person <;> simp [State.nextDate, Disguise.state, h, same]
  cases e with
  | practises tool =>
    have beside : (c.state s).practice member kind shipped tool = s.practice member kind shipped tool := by
      rw [State.practice, State.practice, next]
      rfl
    simp only [Disguise.event, State.after, beside, disguised_count]
  | stage | publishes => simp only [Disguise.event, State.after, disguised_count]
  | tab screen =>
    simp only [Disguise.event, State.after, ← disguised_screen]
    rfl
  | writes kind words => simp [Disguise.event, State.after, Disguise.state]
  | plans days => cases h : s.opened <;> simp [Disguise.event, State.after, Disguise.state, h]
  | opens g =>
    cases h : s.person <;> simp only [Disguise.event, State.after, Disguise.state, h, Option.map, same]
    split <;> simp [h]
  | signIn p name =>
    cases h : s.person with
    | none =>
      have signed : (c.state s).person = none := by simp only [Disguise.state, h, Option.map]
      have entered : (c.state s).enters member (c.person p) (c.words .personName name) = c.state (s.enters member p name) := by
        simp [State.enters, Disguise.state, same]
      simp only [Disguise.event, State.after, h, signed, entered, disguised_screen]
    | some q => simp [Disguise.event, State.after, Disguise.state, h]
  | signOut erase =>
    cases h : s.person with
    | none => simp [Disguise.event, State.after, Disguise.state, h]
    | some p =>
      have signed : (c.state s).person = some (c.person p) := by simp only [Disguise.state, h, Option.map]
      have left : (c.state s).leaves = c.state s.leaves := rfl
      have gone : (c.state s).erased = c.state s.erased := rfl
      simp only [Disguise.event, State.after, h, signed, left, gone, disguised_screen]
      split <;> rfl
  | ended =>
    cases h : s.person with
    | none => simp [Disguise.event, State.after, Disguise.state, h]
    | some p =>
      have signed : (c.state s).person = some (c.person p) := by simp only [Disguise.state, h, Option.map]
      have left : (c.state s).leaves = c.state s.leaves := rfl
      simp only [Disguise.event, State.after, h, signed, left, disguised_screen]
  | startOver =>
    cases h : s.person with
    | none =>
      have signed : (c.state s).person = none := by simp only [Disguise.state, h, Option.map]
      have gone : (c.state s).erased = c.state s.erased := rfl
      simp only [Disguise.event, State.after, h, signed, gone, disguised_screen]
    | some p => simp [Disguise.event, State.after, Disguise.state, h]

/-- What one event adds to the signals: nothing, or one count made while a person is signed in, with fixed words. -/
private def Adds (s t : State Person Group) : Prop :=
  t.sent = s.sent ∨ (t.person.isSome ∧ ∃ x, t.sent = s.sent ++ [x] ∧ Anonymous x)

omit [DecidableEq Group] in
private theorem count_adds (s : State Person Group) {type : String} {payload : List (String × String)} (t : type ∈ signalTypes)
    (w : ∀ x ∈ payload, x ∈ fixedWords) : Adds s (s.count shipped type payload) := by
  cases h : s.person with
  | none => left; simp [State.count, shipped, h]
  | some p => right; simp [State.count, shipped, h, t, Anonymous]; simpa using w

omit [DecidableEq Group] in
private theorem screen_adds (s : State Person Group) : Adds s (s.countScreen shipped) := by
  have fixed : ∀ x ∈ [("screen", s.screen.word)], x ∈ fixedWords := by cases s.screen <;> decide
  have one := count_adds s (type := "PraiseLineup.screenOpened") (by decide) fixed
  unfold State.countScreen
  split
  · exact .inl rfl
  · exact one

omit [DecidableEq Group] in
private theorem practice_fixed (s : State Person Group) (tool : Tool) : ∀ x ∈ s.practice member kind shipped tool, x ∈ fixedWords := by
  have t : ("tool", tool.word) ∈ fixedWords := by cases tool <;> decide
  have g : ("group", s.groupWord kind) ∈ fixedWords := by unfold State.groupWord; split <;> decide
  have n : ("nextDate", daysWord (s.nextDate member)) ∈ fixedWords := by
    unfold daysWord
    (repeat' split) <;> decide
  simp [State.practice, shipped, t, g, n]

private theorem after_adds (s : State Person Group) (e : Event Person Group) : Adds s (s.after member kind shipped e) := by
  cases e with
  | practises tool => exact count_adds s (by decide) (practice_fixed member kind s tool)
  | stage | publishes => exact count_adds s (by decide) (by simp)
  | tab screen => exact screen_adds { s with screen }
  | writes | plans | opens =>
    simp only [State.after]
    (repeat' split) <;> exact .inl rfl
  | _ =>
    simp only [State.after]
    (repeat' split) <;> first | exact .inl rfl | exact screen_adds _

theorem R22 (history : List (Event Person Group)) :
    let s := State.run member kind shipped history
    -- 1. Whatever comes next, a signal leaves only while a person is signed in.
    (∀ e, (s.after member kind shipped e).sent ≠ s.sent → (s.after member kind shipped e).person.isSome) ∧
    -- 2. Every signal is one of the four counts, with fixed words beside it and a random number.
    (∀ x ∈ s.sent, Anonymous x) ∧
    -- 3. Other words, and other people in the same groups, send the very same signals.
    (∀ c : Disguise Person, (∀ p, member (c.person p) = member p) →
      (State.run member kind shipped (history.map c.event)).sent = s.sent) := by
  refine ⟨fun e changed => ?_, ?_, fun c same => ?_⟩
  · rcases after_adds member kind _ e with same | ⟨signedIn, _⟩
    · exact absurd same changed
    · exact signedIn
  · have go : ∀ (es : List (Event Person Group)) (s : State Person Group),
        (∀ x ∈ s.sent, Anonymous x) →
        ∀ x ∈ (es.foldl (·.after member kind shipped) s).sent, Anonymous x := by
      intro es
      induction es with
      | nil => exact fun _ h => h
      | cons e es ih =>
        refine fun s h => ih _ fun x mem => ?_
        rcases after_adds member kind s e with same | ⟨_, y, more, fixed⟩
        · exact h x (same ▸ mem)
        · rw [more, List.mem_append, List.mem_singleton] at mem
          rcases mem with old | rfl
          · exact h x old
          · exact fixed
    exact go history _ (by simp [State.start])
  · have go : ∀ (es : List (Event Person Group)) (s : State Person Group),
        (es.map c.event).foldl (·.after member kind shipped) (c.state s) = c.state (es.foldl (·.after member kind shipped) s) := by
      intro es
      induction es with
      | nil => exact fun _ => rfl
      | cons e es ih => exact fun s => by simp only [List.map_cons, List.foldl_cons, disguised_after member kind c same, ih]
    exact (congrArg State.sent (go history State.start) :)

end

/-! ## The statement says something -/

/-- Two people of one church, by number. -/
private abbrev oneChurch : Nat → List Nat := fun _ => [0]
private abbrev counts (d : Design) (history : List (Event Nat Nat)) : List (Signal Nat) := (State.run oneChurch (fun _ => .church) d history).sent

/-- A signed-in person's screens and practice are counted, a signed-out person's are not, and the next person has the same number. -/
example :
    counts shipped [.practises .tuner, .signIn 1 "Ruth", .plans 2, .practises .tuner, .signOut false, .stage, .signIn 2 "Sam", .stage] =
      [⟨"PraiseLineup.screenOpened", [("screen", "sunday")], .drawn 0, 0⟩,
       ⟨"PraiseLineup.practiceStarted", [("tool", "tuner"), ("group", "church"), ("nextDate", "2-3")], .drawn 0, 0⟩,
       ⟨"PraiseLineup.stageModeUsed", [], .drawn 0, 0⟩] := by decide

/-- Without the question whether a person is signed in, a player with no account is counted. -/
theorem always_sending_breaks :
    let s := State.run oneChurch (fun _ => .church) { shipped with asksSignedIn := false } [.practises .tuner]
    s.sent ≠ [] ∧ s.person = none := by decide

/-- With the song's title beside a practice start, another title gives another signal. -/
theorem song_titles_break :
    let d := { shipped with namesSong := true }
    counts d [.signIn 1 "Ruth", .writes .song "Holy", .practises .loop] ≠ counts d [.signIn 1 "Ruth", .writes .song "Amen", .practises .loop] := by
  decide +kernel

/-- With a number made from the account, another person of the same church gives another signal. -/
theorem account_numbers_break :
    let d := { shipped with numbersAccount := true }
    counts d [.signIn 1 "Ruth"] ≠ counts d [.signIn 2 "Ruth"] := by decide
