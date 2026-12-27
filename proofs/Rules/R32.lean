/-!
# R32

A licensed catalog song is shown only to church groups and only while its licence runs, except on dates that already play it
(`docs/PRD.md`, 6.6 rule 29).

This is a design of one person's phone. The person is in any number of groups, churches and bands, with one of them open. The owner adds a
song to the catalog, changes or ends its licence, and switches the catalog on or off for a church; teammates change what a church's date plays;
time passes. The person comes back to the app, which then refreshes, opens another group, leaves the open one, or edits the open group's date.
Each group has one date, and every edit of it reaches the server before the next change.

A phone knows of a licence only what the server last told it, so "while its licence runs" is measured against what the owner had set when the
phone last refreshed. A phone that is offline for a month cannot know more; one that refreshed a moment ago must not show less than all of it.
So a refresh has to read the catalog of every church the person is in, not only the open one: `Reads.openOnly` is the other design, and
`open_only_breaks` is a history where it breaks the rule. Either way a refresh reads the dates of every group the person is in, which rule R28
asks for.

The theorem says four things of every history:

1. A song on a list, whichever group's, is one that the phone last heard is offered to a church the person is in, and its licence still runs.
2. A song the open group's setlist can take is offered to that very group, in the same sense, so a band's never can take one.
3. The phone shows a catalog song nowhere else but on a date of the open group that plays it.
4. An edit of a date on this phone puts a catalog song on it only while the song is offered to that group.

Not in it: a refresh that reaches one group and fails for another, a licence the server ends while the refresh is on its way, a band whose date
holds a catalog song (the server offers a band none), a chart that was open when its licence ended, and the server's own code.
-/

/-- What the owner agreed for a song; `none` runs until the owner ends it. -/
structure Licence where
  ends : Option Nat
deriving DecidableEq, Repr

def Licence.runs (l : Licence) (now : Nat) : Bool := match l.ends with
  | none => true
  | some t => decide (now < t)

/-- What the owner has set: the catalog's songs with their licences, and the groups the catalog is switched on for. -/
structure Owner (Group Song : Type) where
  licence : Song → Option Licence
  switch : Group → Bool

/-- What a phone holds of a catalog song for one group. -/
inductive Held where
  | nothing
  | offered (l : Licence)
  /-- Kept only so that a date goes on playing it: the server's `archived`. -/
  | forDate
deriving DecidableEq, Repr

structure State (Group Song : Type) where
  now : Nat
  owner : Owner Group Song
  /-- What each group's date plays, on the server. -/
  dates : Group → List Song
  /-- The groups the person is in, in the order the app opens them. -/
  groups : List Group
  opened : Option Group
  held : Group → Song → Held
  /-- What each group's date plays, as this phone holds it. -/
  setlist : Group → List Song
  /-- What the owner had set at the last refresh. The phone does not keep it; the rule is measured against it. -/
  heard : Owner Group Song

inductive Event (Group Song : Type) where
  | licence (x : Song) (l : Licence)
  | ends (x : Song)
  | switch (g : Group) (on : Bool)
  | teamAdds (g : Group) (x : Song)
  | teamDrops (g : Group) (x : Song)
  | tick
  | refresh
  | opens (g : Group)
  | leaves
  | adds (x : Song)
  | drops (x : Song)
deriving DecidableEq, Repr

/-- Whose catalog a refresh reads. -/
inductive Reads where
  | everyChurch
  | openOnly
deriving DecidableEq

section
variable {Group Song : Type} [DecidableEq Group] [DecidableEq Song]

-- Which groups are churches, fixed when a group is made; the others are bands.
variable (church : Group → Bool)

def Owner.offers (o : Owner Group Song) (now : Nat) (g : Group) (x : Song) : Bool :=
  church g && o.switch g && (match o.licence x with | some l => l.runs now | none => false)

namespace State

/-- What the phone holds of `x` for `g` once the server answered for that group: a song on offer, or one only the group's date still needs. -/
def answered (s : State Group Song) (setlist : List Song) (g : Group) (x : Song) : Held :=
  match s.owner.licence x with
  | some l =>
    if s.owner.offers church s.now g x then .offered l
    else if x ∈ setlist ∧ ((church g ∧ x ∈ s.dates g) ∨ s.held g x ≠ .nothing) then .forDate
    else .nothing
  | none => if x ∈ setlist ∧ s.held g x ≠ .nothing then .forDate else .nothing

def refreshed (reads : Reads) (s : State Group Song) : State Group Song :=
  match s.opened with
  | none => { s with heard := s.owner }
  | some o =>
    let setlist := fun g => if g ∈ s.groups then s.dates g else s.setlist g
    { s with
      setlist
      held := fun g x =>
        if g ∈ s.groups ∧ (reads = .everyChurch ∨ g = o) then s.answered church (setlist g) g x
        else if g ∈ s.groups then s.held g x else .nothing
      heard := s.owner }

/-- The songs a list of the open group's own offers, and so its setlist can take: Add from library. -/
def pickable (s : State Group Song) (g : Group) (x : Song) : Bool := match s.held g x with
  | .offered l => l.runs s.now
  | _ => false

/-- Library lists every group's catalog songs together. -/
def lists (s : State Group Song) (x : Song) : Bool := s.groups.any fun g => s.pickable g x

/-- The page of the open group's date plays the songs it has that the phone holds. -/
def plays (s : State Group Song) (g : Group) (x : Song) : Bool :=
  decide (s.opened = some g) && decide (x ∈ s.setlist g) && decide (s.held g x ≠ .nothing)

/-- The edited date goes to the server whole, and the last save wins (`docs/PRD.md`, 6.6 rule 21). -/
def saved (s : State Group Song) (g : Group) (songs : List Song) : State Group Song :=
  { s with
    setlist := fun h => if h = g then songs else s.setlist h
    dates := fun h => if h = g then songs else s.dates h }

def after (reads : Reads) (s : State Group Song) : Event Group Song → State Group Song
  | .licence x l => { s with owner.licence := fun y => if y = x then some l else s.owner.licence y }
  | .ends x => { s with owner.licence := fun y => if y = x then (s.owner.licence y).map fun _ => ⟨some s.now⟩ else s.owner.licence y }
  | .switch g on => { s with owner.switch := fun h => if h = g then on else s.owner.switch h }
  | .teamAdds g x =>
    if church g ∧ x ∉ s.dates g then { s with dates := fun h => if h = g then s.dates h ++ [x] else s.dates h } else s
  | .teamDrops g x => { s with dates := fun h => if h = g then (s.dates h).filter (· ≠ x) else s.dates h }
  | .tick => { s with now := s.now + 1 }
  | .refresh => s.refreshed church reads
  | .opens g => if g ∈ s.groups then { s with opened := some g } else s
  | .leaves => match s.opened with
    | none => s
    | some o =>
      let rest := s.groups.filter (· ≠ o)
      { s with
        groups := rest, opened := rest.head?
        held := fun g x => if g = o then .nothing else s.held g x
        setlist := fun g => if g = o then [] else s.setlist g }
  | .adds x => match s.opened with
    | some o => if s.pickable o x ∧ x ∉ s.setlist o then s.saved o (s.setlist o ++ [x]) else s
    | none => s
  | .drops x => match s.opened with
    | some o => if x ∈ s.setlist o then s.saved o ((s.setlist o).filter (· ≠ x)) else s
    | none => s

/-- A phone the person just signed in on, before it read any catalog. -/
def start (groups : List Group) : State Group Song :=
  { now := 0, owner := ⟨fun _ => none, fun _ => false⟩, dates := fun _ => [], groups, opened := groups.head?, held := fun _ _ => .nothing
    setlist := fun _ => [], heard := ⟨fun _ => none, fun _ => false⟩ }

def run (reads : Reads) (groups : List Group) (history : List (Event Group Song)) : State Group Song :=
  history.foldl (·.after church reads) (start groups)

end State

/-- Where the phone can show a song. -/
inductive Place (Group : Type) where
  | library
  | picker (g : Group)
  | date (g : Group)

def State.shows (s : State Group Song) (x : Song) : Place Group → Bool
  | .library => s.lists x
  | .picker g => decide (s.opened = some g) && s.pickable g x
  | .date g => s.plays g x

/-! ## The proof -/

/-- A song held as on offer is offered to that group as the phone last heard it, and the phone holds the licence it heard. -/
private def Sound (s : State Group Song) : Prop :=
  ∀ g x l, s.held g x = .offered l → church g = true ∧ s.heard.switch g = true ∧ s.heard.licence x = some l

omit [DecidableEq Group] [DecidableEq Song] in
private theorem Sound.picks {s : State Group Song} (h : Sound church s) {g : Group} {x : Song} (p : s.pickable g x = true) :
    s.heard.offers church s.now g x = true := by
  unfold State.pickable at p
  split at p
  · rename_i l held
    obtain ⟨c, w, e⟩ := h g x l held
    simp [Owner.offers, c, w, e, p]
  · cases p

omit [DecidableEq Group] in
private theorem answered_offered {s : State Group Song} {setlist : List Song} {g : Group} {x : Song} {l : Licence}
    (h : s.answered church setlist g x = .offered l) : church g = true ∧ s.owner.switch g = true ∧ s.owner.licence x = some l := by
  unfold State.answered at h
  split at h
  · rename_i k e
    split at h
    · rename_i o
      simp only [Owner.offers, Bool.and_eq_true] at o
      cases h
      exact ⟨o.1.1, o.1.2, e⟩
    · split at h <;> cases h
  · split at h <;> cases h

private theorem sound_after {s : State Group Song} (h : Sound church s) (nobody : s.opened = none → s.groups = [])
    (alone : ∀ g x, g ∉ s.groups → s.held g x = .nothing) (e : Event Group Song) : Sound church (s.after church .everyChurch e) := by
  cases e with
  | refresh =>
    intro g x l held
    simp only [State.after, State.refreshed] at held ⊢
    split at held
    · rename_i none_open
      have := alone g x (by simp [nobody none_open])
      simp [this] at held
    · simp only [true_or, and_true] at held
      split at held
      · exact answered_offered church held
      · cases held
  | leaves =>
    intro g x l held
    simp only [State.after] at held ⊢
    split at held
    · exact h g x l held
    · rename_i o eq
      simp only at held
      split at held
      · cases held
      · exact h g x l held
  | _ =>
    intro g x l held
    simp only [State.after, State.saved] at held ⊢
    repeat' split at held
    all_goals (repeat' split) <;> first | exact h g x l held | simp_all

/-- What every state keeps beside `Sound`: a phone with no group open is in none, and it holds nothing of a group it is not in. -/
private def Tidy (s : State Group Song) : Prop :=
  (s.opened = none → s.groups = []) ∧ ∀ g x, g ∉ s.groups → s.held g x = .nothing

private theorem tidy_after {s : State Group Song} (h : Tidy s) (e : Event Group Song) : Tidy (s.after church .everyChurch e) := by
  obtain ⟨nobody, alone⟩ := h
  cases e with
  | refresh =>
    simp only [State.after, State.refreshed]
    split
    · exact ⟨nobody, alone⟩
    · refine ⟨nobody, fun g x out => ?_⟩
      simp only at out
      simp [out]
  | leaves =>
    simp only [State.after]
    split
    · exact ⟨nobody, alone⟩
    · rename_i o eq
      refine ⟨by simp, fun g x out => ?_⟩
      simp only [List.mem_filter, decide_eq_true_eq, not_and, ne_eq, Decidable.not_not] at out
      simp only
      split
      · rfl
      · rename_i other
        exact alone g x fun mem => other (out mem)
  | _ =>
    simp only [State.after, State.saved]
    repeat' split
    all_goals first | exact ⟨nobody, alone⟩ | exact ⟨by simp, alone⟩

private theorem run_keeps (groups : List Group) (history : List (Event Group Song)) :
    let s := State.run church .everyChurch groups history
    Sound church s ∧ Tidy s := by
  have go : ∀ (es : List (Event Group Song)) (s : State Group Song), Sound church s ∧ Tidy s →
      Sound church (es.foldl (·.after church .everyChurch) s) ∧ Tidy (es.foldl (·.after church .everyChurch) s) := by
    intro es
    induction es with
    | nil => exact fun _ h => h
    | cons e es ih => exact fun s h => ih _ ⟨sound_after church h.1 h.2.1 h.2.2 e, tidy_after church h.2 e⟩
  refine go history _ ⟨fun g x l held => (by simp [State.start] at held), fun none_open => ?_, fun _ _ _ => rfl⟩
  simpa [State.start] using none_open

/-- An edit of a date on this phone, as against one a teammate made that a refresh brings. -/
def Event.isOwnEdit : Event Group Song → Bool
  | .adds _ | .drops _ => true
  | _ => false

theorem R32 (groups : List Group) (history : List (Event Group Song)) (x : Song) :
    let s := State.run church .everyChurch groups history
    -- 1. On a list: offered to a church the person is in.
    (s.shows x .library → ∃ g ∈ s.groups, s.heard.offers church s.now g x) ∧
    -- 2. In the setlist's picker: offered to that very group.
    (∀ g, s.shows x (.picker g) → s.heard.offers church s.now g x) ∧
    -- 3. Anywhere the song is not on offer to a church of the person's, the place is a date of the open group that plays it.
    (∀ place, s.shows x place → (∃ g ∈ s.groups, s.heard.offers church s.now g x) ∨
      ∃ g, place = .date g ∧ s.opened = some g ∧ x ∈ s.setlist g) ∧
    -- 4. An edit here puts the song on a date only while it is offered to that date's group.
    (∀ (e : Event Group Song) g, e.isOwnEdit → x ∈ (s.after church .everyChurch e).setlist g → x ∉ s.setlist g →
      s.heard.offers church s.now g x) := by
  intro s
  obtain ⟨sound, _, alone⟩ := run_keeps church groups history
  have picks : ∀ g, s.pickable g x = true → g ∈ s.groups ∧ s.heard.offers church s.now g x = true := fun g p => by
    refine ⟨Decidable.byContradiction fun out => ?_, sound.picks church p⟩
    have none_held : s.held g x = .nothing := alone g x out
    simp [State.pickable, none_held] at p
  have listed : s.shows x .library → ∃ g ∈ s.groups, s.heard.offers church s.now g x := fun h => by
    simp only [State.shows, State.lists, List.any_eq_true] at h
    obtain ⟨g, mem, p⟩ := h
    exact ⟨g, mem, (picks g p).2⟩
  refine ⟨listed, fun g h => ?_, fun place h => ?_, fun e g own now_in not_in => ?_⟩
  · simp only [State.shows, Bool.and_eq_true] at h
    exact (picks g h.2).2
  · cases place with
    | library => exact .inl (listed h)
    | picker g =>
      simp only [State.shows, Bool.and_eq_true] at h
      exact .inl ⟨g, picks g h.2⟩
    | date g =>
      simp only [State.shows, State.plays, Bool.and_eq_true, decide_eq_true_eq] at h
      exact .inr ⟨g, rfl, h.1.1, h.1.2⟩
  · cases e with
    | adds y =>
      simp only [State.after] at now_in
      split at now_in
      · rename_i o _
        split at now_in
        · rename_i may
          simp only [State.saved] at now_in
          split at now_in
          · rename_i same
            subst same
            simp only [List.mem_append, List.mem_singleton] at now_in
            rcases now_in with old | rfl
            · exact absurd old not_in
            · exact (picks g may.1).2
          · exact absurd now_in not_in
        · exact absurd now_in not_in
      · exact absurd now_in not_in
    | drops y =>
      simp only [State.after] at now_in
      split at now_in
      · split at now_in
        · simp only [State.saved] at now_in
          split at now_in
          · rename_i same
            subst same
            exact absurd (List.mem_filter.mp now_in).1 not_in
          · exact absurd now_in not_in
        · exact absurd now_in not_in
      · exact absurd now_in not_in
    | _ => cases own

end

/-! ## The statement says something -/

/-- Two churches and a band, by number: 0 and 1 are the churches. -/
private abbrev twoChurches : Nat → Bool := (· < 2)
private abbrev offered : List (Event Nat Nat) := [.licence 7 ⟨none⟩, .switch 0 true, .switch 1 true, .refresh, .opens 1, .refresh, .opens 0]

/-- A song on offer is listed, a setlist can take it, and the date goes on playing it after the licence ended, on no list. -/
example :
    let s := State.run twoChurches .everyChurch [0, 1, 2] offered
    let ended := State.run twoChurches .everyChurch [0, 1, 2] (offered ++ [.adds 7, .ends 7, .refresh])
    s.lists 7 ∧ s.shows 7 (.picker 0) ∧ ended.shows 7 (.date 0) ∧ ¬ ended.lists 7 := by decide

/-- A refresh that reads only the open church's catalog leaves an ended song on the list, through the church that is not open. -/
theorem open_only_breaks :
    let s := State.run twoChurches .openOnly [0, 1, 2] (offered ++ [.ends 7, .refresh])
    s.lists 7 ∧ ¬ ∃ g ∈ s.groups, s.heard.offers twoChurches s.now g 7 := by decide
