/-!
R18: A private note, drawing or chord mark is shown to nobody else until its author shares it with
the group.

One author's items on one song. A piece is one thing a person wrote or drew, by number. An item
holds the pieces of one note or one drawing at one place: a line or a heading for a note, a key,
capo and view for a drawing. A chart edit can bring several items together at one place, and the
author's next change there makes them one item.

`shared` in `Song` is what the author chose to show others, kept apart from what the items' own
marks let others see: the pieces on the page when the author turned Share on, and the pieces added
to a page where every item was already shared. The rule holds the second to the first.

A song the group no longer has can be saved again as a new song. Its author's items go along, and
the new song starts with nothing shared, whatever was shared on the old one.

Not covered, by the theorem or its cases:
- Undo and Redo of a drawing (`Store+InkSteps.swift`), which can turn Share on again after a Clear;
- the note sheet's own save step (`SongPageSheets.swift`), which saves and then sets Share;
- notes and drawings arriving from the server, and what the server shows to others.
A chord mark is in the theorem, where no move shares one, but no case runs one through the app.
-/

inductive Kind where
  | note | drawing | chordMark
  deriving DecidableEq, Repr

structure Item where
  kind : Kind
  place : Nat
  pieces : List Nat
  shared : Bool
  /-- Deleted here, and waiting for the server to hear it. -/
  erased : Bool

structure Song where
  items : List Item
  shared : List Nat

inductive Move where
  /-- The page at a place now holds these pieces, as one item; none erases what was there. -/
  | write (kind : Kind) (place : Nat) (pieces : List Nat)
  /-- The Share switch for a place. -/
  | share (kind : Kind) (place : Nat) (on : Bool)
  /-- A chart edit took a place out, and its items show at another. -/
  | moved (kind : Kind) (from' to : Nat)
  /-- The group removed the song and the author saved it again as a new one: from here on, that one. -/
  | savedAgain

def Item.isAt (i : Item) (kind : Kind) (place : Nat) : Bool := i.kind == kind && i.place == place
def Item.showsAt (i : Item) (kind : Kind) (place : Nat) : Bool := i.isAt kind place && !i.erased

/-- The items the author sees at a place. -/
def Song.page (s : Song) (kind : Kind) (place : Nat) : List Item := s.items.filter (·.showsAt kind place)
def Song.elsewhere (s : Song) (kind : Kind) (place : Nat) : List Item := s.items.filter (!·.isAt kind place)

/-- Whether the one item made of these stays shared. -/
def staysShared (page : List Item) : Bool := !page.isEmpty && page.all (·.shared)

def step (s : Song) : Move → Song
  | .write kind place pieces =>
    let page := s.page kind place
    if pieces.isEmpty then
      { s with items := s.items.map fun i => if i.isAt kind place then { i with erased := true } else i }
    else
      { items := s.elsewhere kind place ++ [⟨kind, place, pieces, staysShared page, false⟩]
        shared := if page ≠ [] ∧ ∀ i ∈ page, i.shared = true then pieces ++ s.shared else s.shared }
  -- No screen shares a chord mark.
  | .share .chordMark _ _ => s
  | .share kind place on =>
    { items := s.items.map fun i => if i.showsAt kind place then { i with shared := on } else i
      shared := if on then (s.page kind place).flatMap (·.pieces) ++ s.shared else s.shared }
  | .moved kind from' to =>
    { s with items := s.items.map fun i => if i.isAt kind from' then { i with place := to } else i }
  | .savedAgain =>
    { items := (s.items.filter (!·.erased)).map fun i => { i with shared := false }, shared := [] }

/-- What others are shown. -/
def Song.seen (s : Song) : List Nat := (s.items.filter fun i => i.shared && !i.erased).flatMap (·.pieces)

def run (moves : List Move) : Song := moves.foldl step ⟨[], []⟩

def Holds (s : Song) : Prop := ∀ i ∈ s.items, i.shared = true → i.erased = false → ∀ p ∈ i.pieces, p ∈ s.shared

theorem holds_step (s : Song) (m : Move) (h : Holds s) : Holds (step s m) := by
  unfold Holds at *
  cases m with
  | write kind place pieces =>
    simp only [step]
    split
    · intro i hi hs he p hp
      simp only [List.mem_map] at hi
      obtain ⟨j, hj, rfl⟩ := hi
      grind
    · intro i hi hs he p hp
      simp only [List.mem_append, List.mem_singleton, Song.elsewhere, List.mem_filter] at hi
      rcases hi with ⟨hj, _⟩ | rfl
      · have := h i hj hs he p hp
        grind
      · simp only [staysShared, Bool.and_eq_true, List.all_eq_true, Bool.not_eq_true', List.isEmpty_eq_false_iff] at hs
        grind
  | share kind place on =>
    cases kind <;> simp only [step] <;> first
      | exact h
      | (intro i hi hs he p hp
         simp only [List.mem_map] at hi
         obtain ⟨j, hj, rfl⟩ := hi
         have := h j hj
         have hf : ∀ k q, j.showsAt k place = true → q ∈ j.pieces → q ∈ (s.page k place).flatMap (·.pieces) := by
           intro k q h1 h2
           exact List.mem_flatMap.2 ⟨j, List.mem_filter.2 ⟨hj, h1⟩, h2⟩
         grind)
  | moved kind from' to =>
    intro i hi hs he p hp
    simp only [step, List.mem_map] at hi
    obtain ⟨j, hj, rfl⟩ := hi
    have := h j hj
    simp only [step]
    grind
  | savedAgain =>
    intro i hi hs
    simp only [step, List.mem_map] at hi
    obtain ⟨j, _, rfl⟩ := hi
    exact absurd hs (by simp)

theorem holds_run (moves : List Move) (s : Song) (h : Holds s) : Holds (moves.foldl step s) := by
  induction moves generalizing s with
  | nil => exact h
  | cons m ms ih => exact ih _ (holds_step s m h)

theorem R18 (moves : List Move) : ∀ p ∈ (run moves).seen, p ∈ (run moves).shared := by
  intro p hp
  have h : Holds (run moves) := holds_run moves ⟨[], []⟩ (by simp [Holds])
  simp only [Song.seen, List.mem_flatMap, List.mem_filter] at hp
  obtain ⟨i, ⟨hi, hs⟩, hpi⟩ := hp
  simp only [Bool.and_eq_true, Bool.not_eq_true'] at hs
  exact h i hi hs.1 hs.2 p hpi

/-- A shared note is seen, and a private one that joins it takes the whole out of others' sight. -/
example : (run [.write .note 0 [1], .share .note 0 true]).seen = [1] := by decide
example : (run [.write .note 0 [1], .share .note 0 true, .write .note 5 [2], .moved .note 5 0,
  .write .note 0 [1, 2]]).seen = [] := by decide

/-- A shared note goes along to the song saved again, unseen until it is shared there too. -/
example : (run [.write .note 0 [1], .share .note 0 true, .savedAgain]).seen = [] := by decide
example : (run [.write .note 0 [1], .share .note 0 true, .savedAgain, .share .note 0 true]).seen = [1] := by decide
