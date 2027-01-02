/-!
What a person can do with the songs on their phone, and who owns each song.
`R17` and `R33` (docs/PRD.md section 6.6, rules 2 and 30) are proved of these definitions.

Left out:
- what the server and its catalog change by themselves;
- a change of the person's groups or role, which stay as they are from the first action to the last,
  but for the leader who no longer leads the group for the length of one `saveAgain`;
- a save from the song editor or Edit chart, other than the editor's Save as a new song.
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

/-- Where a new song goes when Add to stands on `target`, `none` being Mine: a group takes one only from
its leader, and a pick of Mine stays Mine for the leader of one group too. -/
def home (p : Person) (target : Option Nat) : Library :=
  match target with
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
  /-- Type a song or bring one in. -/
  | write (target : Option Nat)
  /-- Save in Combine songs. -/
  | combine (first second : Nat) (target : Option Nat)
  /-- Add to a group, on a song of one's own. -/
  | copyToGroup (song g : Nat)
  /-- Pick a Songbook song for a group. -/
  | copySongbook (song g : Nat)
  | change (song : Nat)
  | delete (song : Nat)
  /-- Save as a new song in the song editor, once another leader removed the song it was opened on.
  `leads` is whether the person still leads the song's group at that moment. -/
  | saveAgain (song : Nat) (leads : Bool)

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

/-- The phone without a song, if this person may delete it. -/
def Phone.without (p : Person) (phone : Phone) (song : Nat) : Phone :=
  { phone with songs := phone.songs.filter fun s =>
      !(s.id = song ∧ mayChange p phone s.library) }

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
  | .delete song => phone.without p song
  | .saveAgain song leads =>
    match phone.song song with
    | some s =>
      -- The editor opens on no other song.
      if mayChange p phone s.library then
        let left := phone.without p song
        match s.library with
        | .group g => if leads then left.saved p [s] (some g) else left
        | _ => left.saved p [s] none
      else phone
    | none => phone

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

theorem StaysIn.without {l : Library} {phone : Phone} (kept : StaysIn l phone) (p : Person)
    (song : Nat) : StaysIn l (phone.without p song) :=
  fun s member => kept s (List.mem_filter.mp member).1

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
  | delete song => exact kept.without p song
  | saveAgain song leads =>
    simp only [step]
    split
    · rename_i s found
      split
      · rename_i may
        split
        · rename_i g group
          split
          · refine saved_stays (kept.without p song) ?_
            intro s' among words
            obtain rfl := List.mem_singleton.mp among
            have led : g ∈ p.leads := by
              simp only [group, mayChange, Bool.and_eq_true, List.contains_iff_mem] at may
              exact may.2
            rw [← kept _ (Phone.song_mem found) words, group]
            simp [home, led]
          · exact kept.without p song
        · rename_i notGroup
          refine saved_stays (kept.without p song) ?_
          intro s' among words
          obtain rfl := List.mem_singleton.mp among
          have here := kept _ (Phone.song_mem found) words
          cases l with
          | mine => exact absurd rfl notMine
          | songbook => exact absurd rfl notSongbook
          | catalog => simp [here, mayChange] at may
          | group g => exact absurd here (notGroup g)
      · exact kept
    · exact kept

theorem run_stays {l : Library} (closed : Kept l) (p : Person) (actions : List Action) :
    ∀ phone, StaysIn l phone → StaysIn l (run p phone actions) := by
  induction actions with
  | nil => exact fun _ kept => kept
  | cons action rest later => exact fun phone kept => later _ (step_stays closed p phone kept action)

end Songs
