import Rules.SongCases -- the check builds this file alone, and its cases need that one too

/-!
R17: A song in a group's library stays in that group: it is never copied to a person's own songs,
another group or the Songbook.

Whoever the person is, and in whatever order they do the actions of Rules/Songs.lean, a song with
words of a group's song is a song of that group. That file says what is no action there, such as a save
from the song editor, which does not keep the rule yet (docs/PRD.md section 6.6, rule 2).
The phone may start in any state where the rule holds, such as one the server filled. A mix saved
across groups before Combine songs kept them apart is no such state: nothing here finds it.
-/

open Songs

theorem R17 (p : Person) (start : Phone) (g : Nat) (kept : StaysIn (.group g) start)
    (actions : List Action) : StaysIn (.group g) (run p start actions) := by
  refine run_stays ⟨by simp, by simp, ?_⟩ p actions start kept
  intro place allowed
  exact (beq_iff_eq.mp allowed).symm
