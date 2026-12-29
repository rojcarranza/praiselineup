/-!
What a person can do with the songs on their phone, and who owns each song.
`R17` and `R33` (docs/PRD.md section 6.6, rules 2 and 30) are proved of these definitions.

Left out:
- what the server and its catalog change by themselves;
- a change of the person's groups or role, which stay as they are from the first action to the last;
- a save from the song editor or Edit chart. The editor does not keep R17 yet: rule 2 in the PRD says
  when.

The proofs hold for one song in both slots of Combine songs, but no case tries it on the app.
-/

namespace Songs

/-- Whose song it is. Groups are told apart by a number. -/
inductive Library where
  | mine
  | songbook
  | catalog
  | group (id : Nat)
deriving DecidableEq

structure Song where
  id : Nat
  library : Library
  /-- Each library whose song some of its words were taken from, and its own. -/
  words : List Library
  /-- Goes up with every change to the song. -/
  version : Nat
deriving DecidableEq

structure Person where
  /-- The groups they are in. -/
  groups : List Nat
  leads : List Nat

structure Phone where
  openGroup : Option Nat
  songs : List Song
  /-- The id the next new song gets. -/
  next : Nat

/-- The group a new song is meant for when Add to stands on `target`, `none` being Mine. A person with
one group or none is not asked. -/
def meant (p : Person) (target : Option Nat) : Option Nat :=
  match p.groups with
  | [] => none
  | [only] => some only
  | _ => target

/-- Where a new song goes: a group takes one only from its leader. -/
def home (p : Person) (target : Option Nat) : Library :=
  match meant p target with
  | some g => if g ∈ p.leads then .group g else .mine
  | none => .mine

/-- Whether a new song in `place` may hold words of a song of `source`. -/
def mayCopy (source place : Library) : Bool :=
  match source with
  | .mine | .songbook => true
  | .catalog => false
  | .group _ => source == place

/-- Whether this person may change or delete a song of `library`: their own, and as its leader a
song of the open group. -/
def mayChange (p : Person) (phone : Phone) (library : Library) : Bool :=
  match library with
  | .mine => true
  | .songbook | .catalog => false
  | .group g => phone.openGroup == some g && p.leads.contains g

inductive Action where
  | openGroup (g : Nat)
  /-- Type or import a song. -/
  | write (target : Option Nat)
  /-- Save in Combine songs. -/
  | combine (first second : Nat) (target : Option Nat)
  /-- Add to a group, on a song of one's own. -/
  | copyToGroup (song g : Nat)
  /-- Pick a Songbook song for a group. -/
  | copySongbook (song g : Nat)
  | change (song : Nat)
  | delete (song : Nat)

def Phone.song (phone : Phone) (id : Nat) : Option Song :=
  phone.songs.find? (·.id == id)

def Phone.opened (p : Person) (phone : Phone) (target : Option Nat) : Phone :=
  match target with
  | some g => if g ∈ p.groups then { phone with openGroup := some g } else phone
  | none => phone

/-- A new song made from `sources`, saved where `home` says. -/
def Phone.saved (p : Person) (phone : Phone) (sources : List Song) (target : Option Nat) : Phone :=
  let place := home p target
  let new := { id := phone.next, library := place, words := place :: sources.flatMap (·.words), version := 0 }
  { phone.opened p target with songs := phone.songs ++ [new], next := phone.next + 1 }

/-- The phone after an action. A refused one leaves it as it was. -/
def step (p : Person) (phone : Phone) : Action → Phone
  | .openGroup g => phone.opened p (some g)
  | .write target => phone.saved p [] target
  | .combine first second target =>
    match phone.song first, phone.song second with
    | some a, some b =>
      if mayCopy a.library (home p target) && mayCopy b.library (home p target) then
        phone.saved p [a, b] target
      else phone
    | _, _ => phone
  | .copyToGroup song g =>
    match phone.song song with
    | some s => if s.library = .mine then phone.saved p [s] (some g) else phone
    | none => phone
  | .copySongbook song g =>
    match phone.song song with
    | some s => if s.library = .songbook then phone.saved p [s] (some g) else phone
    | none => phone
  | .change song =>
    { phone with songs := phone.songs.map fun s =>
        if s.id = song ∧ mayChange p phone s.library then { s with version := s.version + 1 } else s }
  | .delete song =>
    { phone with songs := phone.songs.filter fun s =>
        !(s.id = song ∧ mayChange p phone s.library) }

def run (p : Person) (phone : Phone) (actions : List Action) : Phone :=
  actions.foldl (step p) phone

/-- Every song with words of `l` is a song of `l`. -/
def StaysIn (l : Library) (phone : Phone) : Prop :=
  ∀ s ∈ phone.songs, l ∈ s.words → s.library = l

/-- What a group's library and the catalog have in common: a new song takes their words only in
their own place. -/
def Kept (l : Library) : Prop :=
  l ≠ .mine ∧ l ≠ .songbook ∧ ∀ place, mayCopy l place = true → place = l

theorem Phone.song_mem {phone : Phone} {id : Nat} {s : Song} (found : phone.song id = some s) :
    s ∈ phone.songs :=
  List.mem_of_find?_eq_some found

theorem Phone.opened_songs (p : Person) (phone : Phone) (target : Option Nat) :
    (phone.opened p target).songs = phone.songs := by
  unfold Phone.opened
  split
  · split <;> rfl
  · rfl

theorem saved_stays {l : Library} {p : Person} {phone : Phone} {sources : List Song}
    {target : Option Nat} (kept : StaysIn l phone)
    (allowed : ∀ s ∈ sources, l ∈ s.words → home p target = l) :
    StaysIn l (phone.saved p sources target) := by
  intro s member holds
  simp only [Phone.saved, List.mem_append, List.mem_singleton] at member
  rcases member with old | new
  · exact kept s old holds
  · subst new
    simp only [List.mem_cons, List.mem_flatMap] at holds
    rcases holds with own | ⟨source, among, words⟩
    · exact own.symm
    · exact allowed source among words

theorem step_stays {l : Library} (closed : Kept l) (p : Person) (phone : Phone)
    (kept : StaysIn l phone) (action : Action) : StaysIn l (step p phone action) := by
  obtain ⟨notMine, notSongbook, onlyHere⟩ := closed
  cases action with
  | openGroup g => simpa [step, StaysIn, Phone.opened_songs] using kept
  | write target => exact saved_stays kept (by simp)
  | combine first second target =>
    simp only [step]
    split
    · rename_i a b foundA foundB
      split
      · rename_i both
        simp only [Bool.and_eq_true] at both
        refine saved_stays kept ?_
        intro s among words
        simp only [List.mem_cons, List.not_mem_nil, or_false] at among
        rcases among with rfl | rfl
        · exact onlyHere _ (kept _ (Phone.song_mem foundA) words ▸ both.1)
        · exact onlyHere _ (kept _ (Phone.song_mem foundB) words ▸ both.2)
      · exact kept
    · exact kept
  | copyToGroup song g =>
    simp only [step]
    split
    · rename_i s found
      split
      · rename_i mine
        refine saved_stays kept ?_
        intro s' among words
        obtain rfl := List.mem_singleton.mp among
        exact absurd ((kept _ (Phone.song_mem found) words).symm.trans mine) notMine
      · exact kept
    · exact kept
  | copySongbook song g =>
    simp only [step]
    split
    · rename_i s found
      split
      · rename_i songbook
        refine saved_stays kept ?_
        intro s' among words
        obtain rfl := List.mem_singleton.mp among
        exact absurd ((kept _ (Phone.song_mem found) words).symm.trans songbook) notSongbook
      · exact kept
    · exact kept
  | change song =>
    intro s member holds
    simp only [step, List.mem_map] at member
    obtain ⟨old, among, rfl⟩ := member
    split at holds
    · rw [ite_eq_left (by assumption)]; exact kept old among holds
    · rw [ite_eq_right (by assumption)]; exact kept old among holds
  | delete song =>
    intro s member holds
    simp only [step, List.mem_filter] at member
    exact kept s member.1 holds

theorem run_stays {l : Library} (closed : Kept l) (p : Person) (actions : List Action) :
    ∀ phone, StaysIn l phone → StaysIn l (run p phone actions) := by
  induction actions with
  | nil => exact fun _ kept => kept
  | cons action rest later => exact fun phone kept => later _ (step_stays closed p phone kept action)

end Songs
