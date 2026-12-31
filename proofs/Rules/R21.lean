/-!
# R21

A person's own key, capo, lyrics view or practice tempo never changes what the rest of the team sees or hears (`docs/PRD.md`, 6.6 rule 6).

This is a design of one song on one published date. A person's own settings, and where stage mode is on their phone, stand beside what the
team shares: the song's key, tempo and chart, the date's key and tempo, the page the leader's turns send the team to, and the list of every
change sent to the server for the team. A change to the date's key or tempo, or to the song's tempo or chart, reaches every phone before
the next one is made: changes that wait offline, or cross on their way, are not in it. A leader's page turn is followed only as far as the
server, so the page a teammate's stage mode then shows is not in it either. `proofs/cases/R21.sh` plays the same cases on the app's own store, sync and
stage code.

The theorem says two things of every person `p` and everyone else `q`:

1. In any state, a change `p` makes to their own settings leaves all the team shares as it was, sends the team nothing, and leaves what `q`
   sees as it was, to the last letter.
2. Over any history, `q` hears the same whether or not `p` ever touched their own settings, and reads the same chart, to the last letter, where
   each chord `p` picked for it is named as the song's own key names it. So a key, a tempo or a chord that `p` later saves for the team never
   carries `p`'s own key, capo or tempo with it.

How the song's own key names a chord is `Key.named`: a note of its scale by the scale, the root of a diminished chord as the note that leads up
to the next one (G♯dim), any other root counted from the tonic, and a bass note counted from its chord's root (E/G♯). A chord wanted under
another name, such as D/G♭ in G, keeps its sound and can come back as D/F♯, for a phone in F♯ shows both as C♯/F.

The second part leaves out a leader's page turn, which sends the page of their own layout: that is what leading does.

A drawing a leader shares is in neither part. It goes to the team with the leader's own key, capo and lyrics view, and a teammate sees it
only in that view, because the team is meant to see it in the key it was drawn in (`docs/PRD.md`, 6.1).
-/

/-! ## Notes and chords, as `ChordKit` moves them (`PitchSpelling.swift`, `Chord.swift`) -/

/-- A letter, C to B as 0 to 6, and an accidental: 1 is a sharp, -1 a flat. -/
structure Note where
  letter : Fin 7
  accidental : Int
deriving DecidableEq, Repr

def natural (letter : Fin 7) : Int :=
  match letter with
  | 0 => 0 | 1 => 2 | 2 => 4 | 3 => 5 | 4 => 7 | 5 => 9 | 6 => 11

def movedLetter (letter : Fin 7) (steps : Int) : Fin 7 := Fin.ofNat 7 ((letter.val + steps) % 7).toNat

/-- What sounds: 0 is C and 11 is B, in any octave. -/
def Note.pitch (n : Note) : Int := (natural n.letter + n.accidental) % 12

/-- The accidental that makes `letter` sound as `pitch`, from -6 to 5. -/
def accidentalFor (letter : Fin 7) (pitch : Int) : Int := (pitch - natural letter + 6) % 12 - 6

/-- The spelling charts use. Each step takes away at least one sharp or flat, so `steps` is a bound, never a limit that is met. -/
def Note.simplified (n : Note) : (steps : Nat) → Note
  | 0 => n
  | steps + 1 =>
    if n.accidental = 0 then n
    else if n.accidental = 1 ∧ (n.letter = 2 ∨ n.letter = 6) then ⟨movedLetter n.letter 1, 0⟩
    else if n.accidental = -1 ∧ (n.letter = 3 ∨ n.letter = 0) then ⟨movedLetter n.letter (-1), 0⟩
    else if n.accidental = 1 ∨ n.accidental = -1 then n
    else
      let next := movedLetter n.letter (if n.accidental > 0 then 1 else -1)
      Note.simplified ⟨next, accidentalFor next n.pitch⟩ steps

structure Transposition where
  letters : Int
  semitones : Int
deriving DecidableEq, Repr

def Transposition.between (a b : Note) : Transposition := ⟨((b.letter.val : Int) - a.letter.val) % 7, (b.pitch - a.pitch) % 12⟩
def Transposition.inverse (t : Transposition) : Transposition := ⟨(-t.letters) % 7, (-t.semitones) % 12⟩
/-- A note on the letter its step takes, with as many sharps or flats as that needs: F𝄪 for the third of D♯. -/
def Transposition.keep (t : Transposition) (n : Note) : Note :=
  let letter := movedLetter n.letter t.letters
  ⟨letter, accidentalFor letter ((n.pitch + t.semitones) % 12)⟩

/-- A note as a phone prints it, G for that F𝄪. -/
def Transposition.apply (t : Transposition) (n : Note) : Note := (t.keep n).simplified 12

/-- What stands over a word: a chord with an optional bass, a bass note alone ("/F♯"), or words that are no chord ("N.C."). -/
inductive Chord where
  | named (root : Note) (quality : String) (bass : Option Note)
  | bassOnly (bass : Note)
  | words (text : String)
deriving DecidableEq, Repr

def Chord.transposed (t : Transposition) : Chord → Chord
  | named root quality bass => named (t.apply root) quality (bass.map t.apply)
  | bassOnly bass => bassOnly (t.apply bass)
  | words text => words text

/-- A chord moved to the key a date plays, which a phone then moves again: its notes keep their letters (`Transposition(playing:in:)`). -/
def Chord.kept (t : Transposition) : Chord → Chord
  | named root quality bass => named (t.keep root) quality (bass.map t.keep)
  | bassOnly bass => bassOnly (t.keep bass)
  | words text => words text

/-- What a chord sounds as, whatever its notes are called. -/
def Chord.sound : Chord → Option Int × String × Option Int
  | named root quality bass => (some root.pitch, quality, bass.map Note.pitch)
  | bassOnly bass => (none, "", some bass.pitch)
  | words text => (none, text, none)

/-! ## Keys (`KeyNames`) -/

structure Key where
  tonic : Fin 12
  minor : Bool
deriving DecidableEq, Repr

/-- The tonic as the app names the key: C D♭ D E♭ E F F♯ G A♭ A B♭ B, and C♯ and G♯ for the two minor keys. -/
def Key.note (k : Key) : Note :=
  match k.tonic with
  | 0 => ⟨0, 0⟩
  | 1 => if k.minor then ⟨0, 1⟩ else ⟨1, -1⟩
  | 2 => ⟨1, 0⟩ | 3 => ⟨2, -1⟩ | 4 => ⟨2, 0⟩ | 5 => ⟨3, 0⟩ | 6 => ⟨3, 1⟩ | 7 => ⟨4, 0⟩
  | 8 => if k.minor then ⟨4, 1⟩ else ⟨5, -1⟩
  | 9 => ⟨5, 0⟩ | 10 => ⟨6, -1⟩ | 11 => ⟨6, 0⟩

/-- `k` as a chart in `song` plays it: a chosen key moves the tonic and keeps the song major or minor. -/
def Key.inMode (k song : Key) : Key := ⟨k.tonic, song.minor⟩
def Key.down (k : Key) (semitones : Nat) : Key := ⟨Fin.ofNat 12 (((k.tonic.val : Int) - semitones) % 12).toNat, k.minor⟩

/-! ## How a song's own key names a chord (`SongKey` in `PitchSpelling.swift`) -/

/-- The name of `pitch` counted up from `n`: the letter its step takes, with the black notes as ♭2 ♭3 ♯4 ♭6 ♭7. -/
def Note.counted (n : Note) (pitch : Int) : Note :=
  let step := (pitch - n.pitch) % 12
  let letters : Int := match step.toNat with
    | 0 => 0 | 1 | 2 => 1 | 3 | 4 => 2 | 5 | 6 => 3 | 7 => 4 | 8 | 9 => 5 | _ => 6
  Transposition.apply ⟨letters, step⟩ n

/-- `pitch` is in the key's scale, the natural minor one for a minor key. -/
def Key.holds (k : Key) (pitch : Int) : Bool :=
  let step := ((pitch - k.note.pitch) % 12).toNat
  if k.minor then [0, 2, 3, 5, 7, 8, 10].contains step else [0, 2, 4, 5, 7, 9, 11].contains step

/-- A chord with a minor third and a flat fifth. The app reads that from the quality's notes (`ChordQuality`), so it also knows ø and the like. -/
def diminished (quality : String) : Bool := ["dim", "dim7", "m7b5"].contains quality

/-- A root outside the scale: a diminished one leads up to the note a half step above, so it takes the letter below that note's. -/
def Key.rootOutside (k : Key) (dim : Bool) (pitch : Int) : Note :=
  if dim then Transposition.apply ⟨6, 11⟩ (k.note.counted (pitch + 1)) else k.note.counted pitch

def Key.root (k : Key) (dim : Bool) (pitch : Int) : Note := if k.holds pitch then k.note.counted pitch else k.rootOutside dim pitch
def Key.bass (k : Key) (root : Note) (pitch : Int) : Note := if k.holds pitch then k.note.counted pitch else root.counted pitch

/-- The chord by its sound alone, under the name a song in `k` gives it. -/
def Key.named (k : Key) : Chord → Chord
  | .named root quality bass =>
    let root := k.root (diminished quality) root.pitch
    .named root quality (bass.map fun b => k.bass root b.pitch)
  | .bassOnly bass => .bassOnly (k.root false bass.pitch)
  | .words text => .words text

/-- One note on the way back from a phone: `shown` there, `outside` its name when it is outside the scale and the letters are of no help. They
are when the phone shows a plain note for a black one, as F for E♯: its letter is gone, and the way back would give G♭ for F♯. -/
def Key.back (k : Key) (t : Transposition) (outside : Int → Note) (shown : Note) : Note :=
  let moved := t.inverse.apply shown
  if k.holds moved.pitch then k.note.counted moved.pitch
  else if moved.accidental = 0 ∨ shown.accidental ≠ 0 then moved
  else outside moved.pitch

/-- A chord picked as a phone shows it, back in the song's own key (`Transposition.inverse`). Where the phone shows that key itself, the name
stays as it was typed. -/
def Key.writes (k : Key) (t : Transposition) (shown : Chord) : Chord :=
  if t = ⟨0, 0⟩ then shown.transposed t.inverse
  else match shown with
    | .named root quality bass =>
      let root := k.back t (k.rootOutside (diminished quality)) root
      .named root quality (bass.map (k.back t root.counted))
    | .bassOnly bass => .bassOnly (k.back t (k.rootOutside false) bass)
    | .words text => .words text

/-! ## What the team shares, and what is a person's own -/

/-- A change that leaves a phone for everyone. -/
inductive Sent where
  | dateKey | dateTempo | song | live
deriving DecidableEq, Repr

structure Team where
  songKey : Key
  songTempo : Nat
  chart : List Chord
  /-- The date's own key and tempo; none plays the song's. -/
  dateKey : Option Key
  dateTempo : Option Nat
  /-- The page the leader's turns sent the team to. -/
  live : Nat
  sent : List Sent
deriving DecidableEq, Repr

/-- A person's own settings for the song (`SongPrefs`). -/
structure Prefs where
  key : Option Key := none
  capo : Nat := 0
  lyricsOnly : Bool := false
  practice : Option Nat := none
deriving DecidableEq, Repr

/-- Where stage mode is on one phone (`StageSession`). -/
structure Stage where
  page : Nat := 0
  pages : Nat := 1
  tempo : Option Nat := none
deriving DecidableEq, Repr

structure State (Person : Type) where
  team : Team
  prefs : Person → Prefs
  stage : Person → Stage
  /-- Who may change the song and the date for the team. -/
  leads : Person → Bool
  /-- Whose page turns move the team in stage mode, if anyone's. -/
  front : Option Person

def Team.key (t : Team) : Key := ((t.dateKey.map (·.inMode t.songKey)).getD t.songKey)
def Team.tempo (t : Team) : Nat := t.dateTempo.getD t.songTempo

/-- The date's chart: the song's, moved to the date's key when that is another (`Store.lineupSong`). -/
def Team.played (t : Team) : List Chord :=
  if t.key = t.songKey then t.chart else t.chart.map (Chord.kept (.between t.songKey.note t.key.note))

def Prefs.chartKey (p : Prefs) (team : Key) : Key := (p.key.map (·.inMode team)).getD team

/-- How a chart written in `written` is shown to a person (`ChordDisplay`): in the key they play in, less their capo. -/
def Prefs.display (p : Prefs) (written team : Key) : Transposition := .between written.note ((p.chartKey team).down p.capo).note

/-! ## What happens -/

/-- A change to a person's own settings, or to what only their phone shows. `pages` is the chart fitted again, as a capo or the lyrics view
makes it. -/
inductive Own where
  | key (k : Key) | capo (fret : Nat) | lyricsOnly (on : Bool) | practice (tempo : Nat) | stageTempo (tempo : Nat) | pages (count : Nat)
deriving DecidableEq, Repr

/-- What a person does for the team. `chord` is Edit chart for everyone: the chord wanted at a place, named here as the song's own key
writes it; the person picks it as their own phone shows it. -/
inductive Shared where
  | dateKey (k : Key) | dateTempo (tempo : Nat) | songTempo (tempo : Nat) | chord (place : Nat) (wanted : Chord) | turn | turnBack
deriving DecidableEq, Repr

inductive Event where
  | own (change : Own) | shared (change : Shared)
deriving DecidableEq, Repr

variable {Person : Type} [DecidableEq Person]

def setAt {α : Type} (f : Person → α) (p : Person) (a : α) : Person → α := fun q => if q = p then a else f q

def State.own (s : State Person) (p : Person) : Own → State Person
  | .key k =>
    let k := k.inMode s.team.key
    { s with prefs := setAt s.prefs p { s.prefs p with key := if k = s.team.key then none else some k } }
  | .capo fret => { s with prefs := setAt s.prefs p { s.prefs p with capo := fret } }
  | .lyricsOnly on => { s with prefs := setAt s.prefs p { s.prefs p with lyricsOnly := on } }
  | .practice t => { s with prefs := setAt s.prefs p { s.prefs p with practice := if t = s.team.tempo then none else some t } }
  | .stageTempo t => { s with stage := setAt s.stage p { s.stage p with tempo := if t = s.team.tempo then none else some t } }
  | .pages n => { s with stage := setAt s.stage p { s.stage p with pages := n, page := min (s.stage p).page (n - 1) } }

/-- The chord as it is written into the song: what the person's phone shows, moved back (`SongPageSheets.picked`). -/
def State.written (s : State Person) (p : Person) (wanted : Chord) : Chord :=
  let shows := (s.prefs p).display s.team.songKey s.team.key
  s.team.songKey.writes shows (wanted.transposed shows)

def State.turnTo (s : State Person) (p : Person) (page : Nat) : State Person :=
  { s with
    stage := setAt s.stage p { s.stage p with page := page }
    team := if s.front = some p then { s.team with live := page, sent := s.team.sent ++ [.live] } else s.team }

def State.shared (s : State Person) (p : Person) : Shared → State Person
  | .dateKey k =>
    if s.leads p then
      let k := k.inMode s.team.songKey
      { s with
        team := { s.team with dateKey := if k = s.team.songKey then none else some k, sent := s.team.sent ++ [.dateKey] }
        prefs := setAt s.prefs p { s.prefs p with key := none } }
    else s
  | .dateTempo t =>
    { s with
      team := { s.team with dateTempo := some t, sent := s.team.sent ++ [.dateTempo] }
      prefs := setAt s.prefs p { s.prefs p with practice := none } }
  | .songTempo t =>
    if s.leads p then
      { s with
        team := { s.team with songTempo := t, sent := s.team.sent ++ [.song] }
        prefs := setAt s.prefs p { s.prefs p with practice := none } }
    else s
  | .chord place wanted =>
    let chart := s.team.chart.set place (s.written p wanted)
    if s.leads p ∧ chart ≠ s.team.chart then { s with team := { s.team with chart := chart, sent := s.team.sent ++ [.song] } } else s
  | .turn => if (s.stage p).page + 1 < (s.stage p).pages then s.turnTo p ((s.stage p).page + 1) else s
  | .turnBack => if 0 < (s.stage p).page then s.turnTo p ((s.stage p).page - 1) else s

def State.after (s : State Person) : Person × Event → State Person
  | (p, .own c) => s.own p c
  | (p, .shared c) => s.shared p c

def State.run (s : State Person) (history : List (Person × Event)) : State Person := history.foldl State.after s

/-! ## What a person sees and hears -/

/-- One person's song page and stage mode. -/
structure Seen where
  key : Key
  capo : Nat
  lyricsOnly : Bool
  tempo : Nat
  stageTempo : Nat
  chords : List Chord
deriving DecidableEq, Repr

def State.sees (s : State Person) (q : Person) : Seen where
  key := (s.prefs q).chartKey s.team.key
  capo := (s.prefs q).capo
  lyricsOnly := (s.prefs q).lyricsOnly
  tempo := (s.prefs q).practice.getD s.team.tempo
  stageTempo := (s.stage q).tempo.getD s.team.tempo
  chords := s.team.played.map (Chord.transposed ((s.prefs q).display s.team.key s.team.key))

/-- The same, with each chord as its sound rather than its name. -/
structure Heard where
  key : Key
  capo : Nat
  lyricsOnly : Bool
  tempo : Nat
  stageTempo : Nat
  chords : List (Option Int × String × Option Int)
deriving DecidableEq, Repr

def State.hears (s : State Person) (q : Person) : Heard :=
  let seen := s.sees q
  { key := seen.key, capo := seen.capo, lyricsOnly := seen.lyricsOnly, tempo := seen.tempo, stageTempo := seen.stageTempo
    chords := seen.chords.map Chord.sound }

/-- `history` as it would have been had `p` never touched their own settings. -/
def withoutOwn (p : Person) (history : List (Person × Event)) : List (Person × Event) :=
  history.filter fun
    | (r, .own _) => r ≠ p
    | (_, .shared _) => true

/-- Every chord `p` picked for the team's chart in `history` is one the song's own key names so. -/
def PicksNamedBy (k : Key) (p : Person) (history : List (Person × Event)) : Prop :=
  ∀ place wanted, (p, .shared (.chord place wanted)) ∈ history → k.named wanted = wanted

/-! ## A pick keeps its sound -/

private theorem pitch_accidentalFor (l : Fin 7) (p : Int) : Note.pitch ⟨l, accidentalFor l p⟩ = p % 12 := by
  simp only [Note.pitch, accidentalFor]; omega

private theorem pitch_simplified (steps : Nat) (n : Note) : (n.simplified steps).pitch = n.pitch := by
  induction steps generalizing n with
  | zero => rfl
  | succ steps ih =>
    obtain ⟨l, a⟩ := n
    unfold Note.simplified
    split
    · rfl
    split
    · rename_i h; obtain ⟨rfl, rfl | rfl⟩ := h <;> decide
    split
    · rename_i h; obtain ⟨rfl, rfl | rfl⟩ := h <;> decide
    split
    · rfl
    · rw [ih, pitch_accidentalFor]; simp only [Note.pitch]; omega

private theorem pitch_apply (t : Transposition) (n : Note) : (t.apply n).pitch = (n.pitch + t.semitones) % 12 := by
  simp only [Transposition.apply, Transposition.keep, pitch_simplified, pitch_accidentalFor]; omega

private theorem pitch_keep (t : Transposition) (n : Note) : (t.keep n).pitch = (n.pitch + t.semitones) % 12 := by
  simp only [Transposition.keep, pitch_accidentalFor]; omega

private theorem pitch_back (t : Transposition) (n : Note) : (t.inverse.apply (t.apply n)).pitch = n.pitch := by
  rw [pitch_apply, pitch_apply]; simp only [Transposition.inverse, Note.pitch]; omega

private theorem pitch_range (n : Note) : 0 ≤ n.pitch ∧ n.pitch < 12 := by simp only [Note.pitch]; omega

private theorem pitch_counted (n : Note) (p : Int) : (n.counted p).pitch = p % 12 := by
  simp only [Note.counted, pitch_apply]; omega

private theorem pitch_rootOutside (k : Key) (dim : Bool) (p : Int) : (k.rootOutside dim p).pitch = p % 12 := by
  unfold Key.rootOutside
  split
  · simp only [pitch_apply, pitch_counted]; omega
  · exact pitch_counted _ _

private theorem pitch_takenBack (k : Key) (t : Transposition) (outside : Int → Note) (h : ∀ p, (outside p).pitch = p % 12) (n : Note) :
    (k.back t outside (t.apply n)).pitch = n.pitch := by
  have := pitch_range n
  unfold Key.back
  simp only [pitch_back]
  split
  · rw [pitch_counted]; omega
  split
  · exact pitch_back t n
  · rw [h]; omega

private theorem sound_back (k : Key) (t : Transposition) (c : Chord) : (k.writes t (c.transposed t)).sound = c.sound := by
  unfold Key.writes
  split
  · cases c with
    | named root quality bass => cases bass <;> simp [Chord.transposed, Chord.sound, pitch_back]
    | bassOnly bass => simp [Chord.transposed, Chord.sound, pitch_back]
    | words => rfl
  · cases c with
    | named root quality bass =>
      cases bass <;> simp [Chord.transposed, Chord.sound, pitch_takenBack _ _ _ (pitch_rootOutside _ _), pitch_takenBack _ _ _ (pitch_counted _)]
    | bassOnly bass => simp [Chord.transposed, Chord.sound, pitch_takenBack _ _ _ (pitch_rootOutside _ _)]
    | words => rfl

/-! ## A pick keeps its name -/

/-- How charts write a note: no E♯, B♯, F♭ or C♭, and one sharp or flat at most. -/
private def Note.plain (n : Note) : Prop := n.simplified 12 = n ∧ -1 ≤ n.accidental ∧ n.accidental ≤ 1

private theorem plain_apply (t : Transposition) (n : Note) : (t.apply n).plain := by
  have all : ∀ l : Fin 7, ∀ a : Fin 12, (Note.simplified ⟨l, (a.val : Int) - 6⟩ 12).plain := by unfold Note.plain; decide
  unfold Transposition.apply Transposition.keep
  generalize movedLetter n.letter t.letters = l
  have h := all l (Fin.ofNat 12 (accidentalFor l ((n.pitch + t.semitones) % 12) + 6).toNat)
  have e : ((Fin.ofNat 12 (accidentalFor l ((n.pitch + t.semitones) % 12) + 6).toNat).val : Int) - 6
      = accidentalFor l ((n.pitch + t.semitones) % 12) := by simp only [Fin.ofNat, accidentalFor]; omega
  rwa [e] at h

private theorem plain_root (k : Key) (dim : Bool) (p : Int) : (k.root dim p).plain := by
  unfold Key.root Key.rootOutside; split <;> (try split) <;> exact plain_apply _ _
private theorem plain_bass (k : Key) (r : Note) (p : Int) : (k.bass r p).plain := by
  unfold Key.bass; split <;> exact plain_apply _ _

/-- Every key a song can be in, every key of its mode a phone can show it in, and every note charts write: where the letters are used they give
the note back. -/
private theorem letters_back (k : Key) (shown : Fin 12) (n : Note) (hn : n.plain) :
    let t := Transposition.between k.note (Key.note ⟨shown, k.minor⟩)
    ¬ k.holds n.pitch → (t.inverse.apply (t.apply n)).accidental = 0 ∨ (t.apply n).accidental ≠ 0 → t.inverse.apply (t.apply n) = n := by
  have all : ∀ minor : Bool, ∀ tonic shown : Fin 12, ∀ l : Fin 7, ∀ a : Fin 3, let n : Note := ⟨l, (a.val : Int) - 1⟩
      n.simplified 12 = n →
      let k : Key := ⟨tonic, minor⟩
      let t := Transposition.between k.note (Key.note ⟨shown, minor⟩)
      ¬ k.holds n.pitch → (t.inverse.apply (t.apply n)).accidental = 0 ∨ (t.apply n).accidental ≠ 0 → t.inverse.apply (t.apply n) = n := by
    decide +kernel
  obtain ⟨l, a⟩ := n
  obtain ⟨hs, lo, hi⟩ := hn
  have e : (((Fin.ofNat 3 (a + 1).toNat).val : Int) - 1) = a := by simp only [Fin.ofNat] at *; omega
  have h := all k.minor k.tonic shown l (Fin.ofNat 3 (a + 1).toNat)
  rw [e] at h
  exact h hs

private theorem note_back (k : Key) (shown : Fin 12) (outside : Int → Note) (n : Note) (hn : n.plain)
    (name : n = if k.holds n.pitch then k.note.counted n.pitch else outside n.pitch) :
    let t := Transposition.between k.note (Key.note ⟨shown, k.minor⟩)
    k.back t outside (t.apply n) = n := by
  intro t
  unfold Key.back
  simp only [pitch_back]
  split
  · rename_i h; simp only [h, ite_true] at name; exact name.symm
  · rename_i h
    simp only [h] at name
    split
    · rename_i settled; exact letters_back k shown n hn (by simpa using h) settled
    · exact name.symm

private theorem same_key {n : Note} (hn : n.plain) : Transposition.apply ⟨0, 0⟩ (Transposition.apply ⟨0, 0⟩ n) = n := by
  have all : ∀ l : Fin 7, ∀ a : Fin 3, let n : Note := ⟨l, (a.val : Int) - 1⟩
      n.simplified 12 = n → Transposition.apply ⟨0, 0⟩ (Transposition.apply ⟨0, 0⟩ n) = n := by decide
  obtain ⟨l, a⟩ := n
  obtain ⟨hs, lo, hi⟩ := hn
  have e : (((Fin.ofNat 3 (a + 1).toNat).val : Int) - 1) = a := by simp only [Fin.ofNat] at *; omega
  have h := all l (Fin.ofNat 3 (a + 1).toNat)
  rw [e] at h
  exact h hs

private theorem name_back (k : Key) (shown : Fin 12) (c : Chord) (named : k.named c = c) :
    let t := Transposition.between k.note (Key.note ⟨shown, k.minor⟩)
    k.writes t (c.transposed t) = c := by
  intro t
  cases c with
  | words => simp only [Key.writes, Chord.transposed]; split <;> rfl
  | bassOnly bass =>
    simp only [Key.named, Chord.bassOnly.injEq] at named
    have hb : bass.plain := named ▸ plain_root _ _ _
    simp only [Key.writes]
    split
    · rename_i h; simp only [h, Chord.transposed, Transposition.inverse]; exact congrArg _ (same_key hb)
    · exact congrArg _ (note_back k shown _ bass hb named.symm)
  | named root quality bass =>
    simp only [Key.named, Chord.named.injEq, true_and] at named
    obtain ⟨hr, hbass⟩ := named
    have pr : root.plain := hr ▸ plain_root _ _ _
    rw [hr] at hbass
    have back := note_back k shown (k.rootOutside (diminished quality)) root pr hr.symm
    simp only [Key.writes]
    split
    · rename_i h
      simp only [h, Chord.transposed, Transposition.inverse]
      cases bass with
      | none => simpa using same_key pr
      | some b =>
        simp only [Option.map_some, Option.some.injEq] at hbass
        have pb : b.plain := hbass ▸ plain_bass _ _ _
        simpa using ⟨same_key pr, same_key pb⟩
    · simp only [Chord.transposed]
      rw [back]
      cases bass with
      | none => rfl
      | some b =>
        simp only [Option.map_some, Option.some.injEq] at hbass ⊢
        have pb : b.plain := hbass ▸ plain_bass _ _ _
        rw [note_back k shown root.counted b pb hbass.symm]

private theorem sound_transposed (t : Transposition) {c d : Chord} (h : c.sound = d.sound) :
    (c.transposed t).sound = (d.transposed t).sound := by
  cases c <;> cases d <;> simp_all [Chord.transposed, Chord.sound, pitch_apply]
  rename_i b _ _ b'
  cases b <;> cases b' <;> simp_all [pitch_apply]

private theorem sound_kept (t : Transposition) (c : Chord) : (c.kept t).sound = (c.transposed t).sound := by
  cases c with
  | named root quality bass => cases bass <;> simp [Chord.kept, Chord.transposed, Chord.sound, pitch_apply, pitch_keep]
  | bassOnly bass => simp [Chord.kept, Chord.transposed, Chord.sound, pitch_apply, pitch_keep]
  | words => rfl

/-- A phone shows a song in a key of the song's own mode, whatever the date, the person and the capo choose. -/
private theorem shown_in_mode (prefs : Prefs) (team : Team) :
    ∃ tonic, prefs.display team.songKey team.key = .between team.songKey.note (Key.note ⟨tonic, team.songKey.minor⟩) := by
  have ht : team.key.minor = team.songKey.minor := by unfold Team.key; cases team.dateKey <;> rfl
  have hp : (prefs.chartKey team.key).minor = team.songKey.minor := by unfold Prefs.chartKey; cases prefs.key <;> exact ht
  exact ⟨((prefs.chartKey team.key).down prefs.capo).tonic, by simp only [Prefs.display, Key.down, hp]⟩

omit [DecidableEq Person] in
private theorem written_sound (s : State Person) (p : Person) (c : Chord) : (s.written p c).sound = c.sound := sound_back _ _ c

omit [DecidableEq Person] in
private theorem written_name (s : State Person) (p : Person) (c : Chord) (named : s.team.songKey.named c = c) : s.written p c = c := by
  obtain ⟨tonic, h⟩ := shown_in_mode (s.prefs p) s.team
  simp only [State.written, h]
  exact name_back _ tonic c named

/-! ## Two runs side by side -/

/-- `s` and `s'` differ at most in what is `p`'s own, and their charts agree chord by chord as `look` reads them. -/
private structure Alike {α : Type} (look : Chord → α) (p : Person) (s s' : State Person) : Prop where
  songKey : s.team.songKey = s'.team.songKey
  songTempo : s.team.songTempo = s'.team.songTempo
  dateKey : s.team.dateKey = s'.team.dateKey
  dateTempo : s.team.dateTempo = s'.team.dateTempo
  chart : s.team.chart.map look = s'.team.chart.map look
  prefs : ∀ q, q ≠ p → s.prefs q = s'.prefs q
  stage : ∀ q, q ≠ p → s.stage q = s'.stage q
  leads : s.leads = s'.leads

section
variable {α : Type} {look : Chord → α} {p : Person} {s s' : State Person}

omit [DecidableEq Person] in
private theorem Alike.key (h : Alike look p s s') : s.team.key = s'.team.key := by simp only [Team.key, h.songKey, h.dateKey]
omit [DecidableEq Person] in
private theorem Alike.tempo (h : Alike look p s s') : s.team.tempo = s'.team.tempo := by simp only [Team.tempo, h.songTempo, h.dateTempo]

private theorem Alike.ownLeft (h : Alike look p s s') (c : Own) : Alike look p (s.own p c) s' := by
  have hp : ∀ x q, q ≠ p → setAt s.prefs p x q = s'.prefs q := fun x q hq => by simp [setAt, hq, h.prefs q hq]
  have hs : ∀ x q, q ≠ p → setAt s.stage p x q = s'.stage q := fun x q hq => by simp [setAt, hq, h.stage q hq]
  cases c <;> exact { h with prefs := by first | exact hp _ | exact h.prefs, stage := by first | exact hs _ | exact h.stage }

private theorem Alike.setPrefs (h : Alike look p s s') (r : Person) (f : Prefs → Prefs) (q : Person) (hq : q ≠ p) :
    setAt s.prefs r (f (s.prefs r)) q = setAt s'.prefs r (f (s'.prefs r)) q := by
  by_cases e : q = r
  · subst e; simp [setAt, h.prefs q hq]
  · simp [setAt, e, h.prefs q hq]

private theorem Alike.setStage (h : Alike look p s s') (r : Person) (f : Stage → Stage) (q : Person) (hq : q ≠ p) :
    setAt s.stage r (f (s.stage r)) q = setAt s'.stage r (f (s'.stage r)) q := by
  by_cases e : q = r
  · subst e; simp [setAt, h.stage q hq]
  · simp [setAt, e, h.stage q hq]

private theorem Alike.ownBoth (h : Alike look p s s') (r : Person) (c : Own) : Alike look p (s.own r c) (s'.own r c) := by
  have hk := h.key
  have ht := h.tempo
  cases c with
  | key k => exact { h with prefs := by simp only [State.own, hk]; exact h.setPrefs r fun x => { x with key := _ } }
  | capo f => exact { h with prefs := h.setPrefs r fun x => { x with capo := f } }
  | lyricsOnly on => exact { h with prefs := h.setPrefs r fun x => { x with lyricsOnly := on } }
  | practice t => exact { h with prefs := by simp only [State.own, ht]; exact h.setPrefs r fun x => { x with practice := _ } }
  | stageTempo t => exact { h with stage := by simp only [State.own, ht]; exact h.setStage r fun x => { x with tempo := _ } }
  | pages n => exact { h with stage := h.setStage r fun x => { x with pages := n, page := min x.page (n - 1) } }

/-- A turn moves pages alone; the page the team is sent to is no part of `Alike`. -/
private theorem Alike.turnLeft (h : Alike look p s s') (page : Nat) : Alike look p (s.turnTo p page) s' := by
  have hs : ∀ x q, q ≠ p → setAt s.stage p x q = s'.stage q := fun x q hq => by simp [setAt, hq, h.stage q hq]
  dsimp only [State.turnTo]
  split <;> exact { h with stage := hs _ }

omit [DecidableEq Person] in
private theorem Alike.symm (h : Alike look p s s') : Alike look p s' s where
  songKey := h.songKey.symm
  songTempo := h.songTempo.symm
  dateKey := h.dateKey.symm
  dateTempo := h.dateTempo.symm
  chart := h.chart.symm
  prefs q hq := (h.prefs q hq).symm
  stage q hq := (h.stage q hq).symm
  leads := h.leads.symm

private theorem Alike.turnBoth (h : Alike look p s s') (r : Person) (page : Nat) :
    Alike look p (s.turnTo r page) (s'.turnTo r page) := by
  have hs := h.setStage r fun x => { x with page := page }
  dsimp only [State.turnTo]
  split <;> split <;> exact { h with stage := hs }

/-- `keeps` is what a chord pick needs: in any state of a song in this key, `p`'s own is written as `look` reads what they wanted. -/
private theorem Alike.sharedBoth (h : Alike look p s s') (r : Person) (c : Shared)
    (keeps : ∀ place wanted, c = .chord place wanted → r = p → ∀ x : State Person, x.team.songKey = s.team.songKey →
      look (x.written p wanted) = look wanted) :
    Alike look p (s.shared r c) (s'.shared r c) := by
  have hl : s.leads r = s'.leads r := by rw [h.leads]
  have hsk := h.songKey
  cases c with
  | dateKey k =>
    simp only [State.shared, hl]
    split
    · exact { h with dateKey := by simp only [hsk], prefs := h.setPrefs r fun x => { x with key := none } }
    · exact h
  | dateTempo t => exact { h with dateTempo := rfl, prefs := h.setPrefs r fun x => { x with practice := none } }
  | songTempo t =>
    simp only [State.shared, hl]
    split
    · exact { h with songTempo := rfl, prefs := h.setPrefs r fun x => { x with practice := none } }
    · exact h
  | chord place wanted =>
    have hw : look (s.written r wanted) = look (s'.written r wanted) := by
      by_cases e : r = p
      · subst e; rw [keeps place wanted rfl rfl s rfl, keeps place wanted rfl rfl s' hsk.symm]
      · simp only [State.written, h.prefs r e, hsk, h.key]
    have hc : (s.team.chart.set place (s.written r wanted)).map look = (s'.team.chart.set place (s'.written r wanted)).map look := by
      simp only [List.map_set, h.chart, hw]
    simp only [State.shared, hl]
    split <;> split
    · exact { h with chart := hc }
    · rename_i a b
      have : s'.team.chart.set place (s'.written r wanted) = s'.team.chart := Classical.byContradiction fun n => b ⟨a.1, n⟩
      exact { h with chart := by rw [this] at hc; exact hc }
    · rename_i a b
      have : s.team.chart.set place (s.written r wanted) = s.team.chart := Classical.byContradiction fun n => a ⟨b.1, n⟩
      exact { h with chart := by rw [this] at hc; exact hc }
    · exact h
  | turn =>
    by_cases e : r = p
    · subst e
      simp only [State.shared]
      split <;> split
      · exact (h.turnLeft _).symm.turnLeft _ |>.symm
      · exact h.turnLeft _
      · exact (h.symm.turnLeft _).symm
      · exact h
    · simp only [State.shared, h.stage r e]
      split
      · exact h.turnBoth r _
      · exact h
  | turnBack =>
    by_cases e : r = p
    · subst e
      simp only [State.shared]
      split <;> split
      · exact (h.turnLeft _).symm.turnLeft _ |>.symm
      · exact h.turnLeft _
      · exact (h.symm.turnLeft _).symm
      · exact h
    · simp only [State.shared, h.stage r e]
      split
      · exact h.turnBoth r _
      · exact h

private theorem songKey_after (s : State Person) (e : Person × Event) : (s.after e).team.songKey = s.team.songKey := by
  obtain ⟨r, c | c⟩ := e
  · cases c <;> rfl
  · cases c <;> simp only [State.after, State.shared, State.turnTo] <;> (repeat' split) <;> rfl

private theorem Alike.run (history : List (Person × Event)) (h : Alike look p s s')
    (keeps : ∀ place wanted, (p, .shared (.chord place wanted)) ∈ history → ∀ x : State Person, x.team.songKey = s.team.songKey →
      look (x.written p wanted) = look wanted) :
    Alike look p (s.run history) (s'.run (withoutOwn p history)) := by
  induction history generalizing s s' with
  | nil => exact h
  | cons e rest ih =>
    have later : ∀ place wanted, (p, .shared (.chord place wanted)) ∈ rest → ∀ x : State Person,
        x.team.songKey = (s.after e).team.songKey → look (x.written p wanted) = look wanted :=
      fun place wanted m x hx => keeps place wanted (List.mem_cons_of_mem e m) x (hx.trans (songKey_after s e))
    obtain ⟨r, c | c⟩ := e
    · by_cases hr : r = p
      · subst hr
        have : withoutOwn r ((r, .own c) :: rest) = withoutOwn r rest := by simp [withoutOwn]
        rw [this]
        exact ih (h.ownLeft c) later
      · have : withoutOwn p ((r, .own c) :: rest) = (r, .own c) :: withoutOwn p rest := by simp [withoutOwn, hr]
        rw [this]
        exact ih (h.ownBoth r c) later
    · have : withoutOwn p ((r, .shared c) :: rest) = (r, .shared c) :: withoutOwn p rest := by simp [withoutOwn]
      rw [this]
      refine ih (h.sharedBoth r c ?_) later
      intro place wanted hc hr
      subst hc hr
      exact keeps place wanted List.mem_cons_self

omit [DecidableEq Person] in
private theorem Alike.refl (look : Chord → α) (p : Person) (s : State Person) : Alike look p s s :=
  ⟨rfl, rfl, rfl, rfl, rfl, fun _ _ => rfl, fun _ _ => rfl, rfl⟩

end

private theorem map_sound_transposed (t : Transposition) {a b : List Chord} (h : a.map Chord.sound = b.map Chord.sound) :
    (a.map (Chord.transposed t)).map Chord.sound = (b.map (Chord.transposed t)).map Chord.sound := by
  induction a generalizing b with
  | nil => cases b <;> simp_all
  | cons x a ih =>
    cases b with
    | nil => simp at h
    | cons y b =>
      simp only [List.map_cons, List.cons.injEq] at h ⊢
      exact ⟨sound_transposed t h.1, ih h.2⟩

private theorem played_sound {t t' : Team} (hs : t.songKey = t'.songKey) (hk : t.key = t'.key)
    (h : t.chart.map Chord.sound = t'.chart.map Chord.sound) : t.played.map Chord.sound = t'.played.map Chord.sound := by
  simp only [Team.played, hs, hk]
  split
  · exact h
  · simpa only [List.map_map, Function.comp_def, sound_kept] using map_sound_transposed (.between t'.songKey.note t'.key.note) h

/-! ## The rule -/

/-- A person's own key, capo, lyrics view or practice tempo never changes what the rest of the team sees or hears. -/
theorem R21 {Person : Type} [DecidableEq Person] (p q : Person) (other : q ≠ p) :
    (∀ (s : State Person) (change : Own), (s.own p change).team = s.team ∧ (s.own p change).sees q = s.sees q) ∧
    (∀ (s : State Person) (history : List (Person × Event)),
      (s.run history).hears q = (s.run (withoutOwn p history)).hears q ∧
      (PicksNamedBy s.team.songKey p history → (s.run history).sees q = (s.run (withoutOwn p history)).sees q)) := by
  refine ⟨fun s change => ?_, fun s history => ⟨?_, fun named => ?_⟩⟩
  · cases change <;> simp [State.own, State.sees, setAt, other]
  · have h := (Alike.refl Chord.sound p s).run history fun _ wanted _ x _ => written_sound x p wanted
    simp only [State.hears, State.sees, h.prefs q other, h.stage q other, h.key, h.tempo,
      map_sound_transposed _ (played_sound h.songKey h.key h.chart)]
  · have h := (Alike.refl id p s).run history fun place wanted m x hx =>
      written_name x p wanted (by rw [hx]; exact named place wanted m)
    have hc : (s.run history).team.chart = (s.run (withoutOwn p history)).team.chart := by simpa using h.chart
    have hp : (s.run history).team.played = (s.run (withoutOwn p history)).team.played := by
      simp only [Team.played, h.songKey, h.key, hc]
    simp only [State.sees, h.prefs q other, h.stage q other, h.key, h.tempo, hp]

/-! ## The rule is not empty: own settings change what their owner sees, and a team change reaches everyone -/

private def start : State Bool where
  team := { songKey := ⟨7, false⟩, songTempo := 96, chart := [.named ⟨4, 0⟩ "" none], dateKey := none, dateTempo := none, live := 0, sent := [] }
  prefs := fun _ => {}
  stage := fun _ => {}
  leads := id
  front := some true

example : (start.own true (.capo 2)).sees true ≠ start.sees true := by decide
example : (start.own true (.practice 60)).sees true ≠ start.sees true := by decide
example : (start.shared true (.dateKey ⟨9, false⟩)).sees false ≠ start.sees false := by decide
example : (start.shared false (.dateTempo 80)).sees true ≠ start.sees true := by decide
example : (start.shared true (.chord 0 (.named ⟨0, 0⟩ "" none))).hears false ≠ start.hears false := by decide

/-! The names the theorem asks for are the ones charts use, in G and in G minor. -/

private def dOverFSharp : Chord := .named ⟨1, 0⟩ "" (some ⟨3, 1⟩)
private def gSharpDim : Chord := .named ⟨4, 1⟩ "dim" none

example : ∀ c ∈ [dOverFSharp, gSharpDim, .named ⟨2, 0⟩ "" (some ⟨4, 1⟩), .named ⟨6, -1⟩ "" none, .bassOnly ⟨3, 1⟩], Key.named ⟨7, false⟩ c = c := by decide
example : ∀ c ∈ [.named ⟨2, -1⟩ "" none, .named ⟨1, 0⟩ "7" (some ⟨3, 1⟩)], Key.named ⟨7, true⟩ c = c := by decide
/-- Letters alone do not give the name back: D/F♯, picked in F♯, would come back as D/G♭. -/
example : let t := Transposition.between (Key.note ⟨7, false⟩) (Key.note ⟨6, false⟩)
    (dOverFSharp.transposed t).transposed t.inverse = .named ⟨1, 0⟩ "" (some ⟨4, -1⟩) ∧ Key.writes ⟨7, false⟩ t (dOverFSharp.transposed t) = dOverFSharp := by decide

/-- E/G♯ of a song in G, on a date in F♯, reads F♯/A♯ in A: through D♯/G, as F♯ prints it, it would read F♯/B♭. -/
example : let chord : Chord := .named ⟨2, 0⟩ "" (some ⟨4, 1⟩)
    let toDate := Transposition.between (Key.note ⟨7, false⟩) (Key.note ⟨6, false⟩)
    let toReader := Transposition.between (Key.note ⟨6, false⟩) (Key.note ⟨9, false⟩)
    (chord.kept toDate).transposed toReader = .named ⟨3, 1⟩ "" (some ⟨5, 1⟩)
      ∧ (chord.transposed toDate).transposed toReader = .named ⟨3, 1⟩ "" (some ⟨6, -1⟩) := by decide

/-- Every accidental a chart or a move can hold is spelled out well within the steps given: none, one sharp or one flat is left. -/
example : ∀ l : Fin 7, ∀ a : Fin 13, let n := Note.simplified ⟨l, (a.val : Int) - 6⟩ 12
    n.accidental = 0 ∨ n.accidental = 1 ∨ n.accidental = -1 := by decide
