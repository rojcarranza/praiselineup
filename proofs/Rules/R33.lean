-- The check builds this file alone, and its cases need Rules/SongCases.lean too.
import Rules.SongCases

/-!
R33: Nobody in a group can change, delete or copy a licensed catalog song.

Whoever the person is, and in whatever order they do the actions of Rules/Songs.lean, the catalog's
songs stay as they were, none fewer and none changed, and no other song has their words. That file says
what is no action there.
-/

open Songs

def catalogOf (phone : Phone) : List Song := phone.songs.filter (·.library = .catalog)

theorem home_not_catalog (p : Person) (target : Option Nat) : home p target ≠ .catalog := by
  unfold home
  cases target with
  | none => simp
  | some g => by_cases led : g ∈ p.leads <;> simp [led]

theorem saved_catalog (p : Person) (phone : Phone) (sources : List Song) (target : Option Nat) :
    catalogOf (phone.saved p sources target) = catalogOf phone := by
  simp [catalogOf, Phone.saved, List.filter_append, home_not_catalog]

theorem catalog_fixed (p : Person) (phone : Phone) : mayChange p phone .catalog = false := rfl

theorem without_catalog (p : Person) (phone : Phone) (song : Nat) :
    catalogOf (phone.without p song) = catalogOf phone := by
  simp only [Phone.without, catalogOf, List.filter_filter]
  apply List.filter_congr
  intro s _
  by_cases c : s.library = .catalog <;> simp [c, catalog_fixed]

theorem step_catalog (p : Person) (phone : Phone) (action : Action) :
    catalogOf (step p phone action) = catalogOf phone := by
  cases action with
  | openGroup g => simp [step, catalogOf, Phone.opened_songs]
  | write target => exact saved_catalog p phone [] target
  | combine first second target =>
    simp only [step]
    split
    · split
      · exact saved_catalog ..
      · rfl
    · rfl
  | copyToGroup song g =>
    simp only [step]
    split
    · split
      · exact saved_catalog ..
      · rfl
    · rfl
  | copySongbook song g =>
    simp only [step]
    split
    · split
      · exact saved_catalog ..
      · rfl
    · rfl
  | change song =>
    simp only [step, catalogOf]
    induction phone.songs with
    | nil => rfl
    | cons s rest later =>
      by_cases c : s.library = .catalog
      · simp [c, catalog_fixed, later]
      · by_cases h : s.id = song ∧ mayChange p phone s.library <;> simp [c, h, later]
  | delete song => exact without_catalog p phone song
  | saveAgain song leads =>
    simp only [step]
    split
    · split
      · split
        · split
          · exact (saved_catalog ..).trans (without_catalog ..)
          · exact without_catalog ..
        · exact (saved_catalog ..).trans (without_catalog ..)
      · rfl
    · rfl

theorem run_catalog (p : Person) (actions : List Action) :
    ∀ phone, catalogOf (run p phone actions) = catalogOf phone := by
  induction actions with
  | nil => exact fun _ => rfl
  | cons action rest later => exact fun phone => (later _).trans (step_catalog p phone action)

theorem R33 (p : Person) (start : Phone) (kept : StaysIn .catalog start) (actions : List Action) :
    catalogOf (run p start actions) = catalogOf start ∧ StaysIn .catalog (run p start actions) :=
  ⟨run_catalog p actions start,
    run_stays ⟨by simp, by simp, by simp [mayCopy]⟩ p actions start kept⟩
