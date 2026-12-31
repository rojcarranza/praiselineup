/-!
# R19

A person's progress marks, practice days and practice tempos are never shown to a band, a church or its leader; a ready mark is the only
practice signal a team shares (`docs/PRD.md`, 6.6 rule 4).

This is a design of one group's people, their phones and their server. A person signs in on a phone, marks how well they know a song, sets a
practice tempo for it, practises on a day, and marks a song ready for the group's date. Save for team gives the date's setlist, or for a leader
the group's own song, the tempo the panel shows. A leader also saves the date's setlist. Changes wait on the phone until it syncs, and what is
sent is read from the phone then. A person signs out, or the server ends their sign-in, and the same or another person signs in on that phone.

"Never shown" is measured by leaving things out. Take any history, and the same one without a person's marks, practice tempos and practice
days. The theorem says that nobody can tell the two apart:

1. Every phone another person is signed in on shows the same, on every page.
2. The group's side of the server holds the same, and was sent the same, change by change.

A ready mark is not left out, and `ready_is_shared` shows that it reaches the team. Neither is Save for team: its tempo is the number on the
panel the person tapped, theirs to give, so the event names it.

A phone therefore has to let go of the marks, tempos and days of the person before when somebody else signs in: `Handover.keeps` is the
other design, and `keeping_breaks` is a history where it breaks the rule. The app lets go of them.

Not in it: what a phone shows while nobody is signed in, the marks on a person's own songs, which they choose to leave on a phone with Keep my
songs, two leaders who save one song at once (R3), other groups, analytics (R22), and the server's own code, which must give a person's settings
to that person alone.
-/

inductive Mark where
  | learning | canPlay | byHeart
deriving DecidableEq, Repr

/-- Where a tempo is saved for the team: the date's setlist, or the group's own song. -/
inductive Place where
  | date | library
deriving DecidableEq, Repr

/-- What a person keeps on a song for themselves; no tempo plays the team's. -/
structure Own where
  mark : Option Mark := none
  tempo : Option Nat := none
deriving DecidableEq, Repr

/-- A change that waits on a phone. It names what changed, and the words are read when it is sent. -/
inductive Item (Song : Type) where
  /-- The person's mark on a song. Like their tempo, it goes only after a change here that changed it, so it undoes no other setting (R20). -/
  | mark (x : Song)
  | practice (x : Song)
  | ready (x : Song)
  | tempo (x : Song)
  | song (x : Song)
  | setlist
deriving DecidableEq

def Item.shared {Song : Type} : Item Song → Bool
  | .mark _ | .practice _ => false
  | _ => true

/-- A change as the group's server got it, where others can read it. -/
inductive Sent (Person Song : Type) where
  | ready (p : Person) (x : Song) (on : Bool)
  | tempo (x : Song) (bpm : Nat)
  | song (x : Song) (bpm : Nat)
  | setlist (bpm : Song → Nat)

structure Server (Person Song : Type) where
  /-- Each person's settings, which the server gives to that person's phones alone. -/
  own : Person → Song → Own
  ready : Person → Song → Bool
  tempo : Place → Song → Nat
  sent : List (Sent Person Song)

structure Phone (Person Song : Type) where
  person : Option Person
  /-- Who signed in here last. -/
  last : Option Person
  own : Song → Own
  days : List Nat
  ready : Song → Bool
  tempo : Place → Song → Nat
  /-- Everyone's ready marks, as last read. -/
  team : Person → Song → Bool
  waiting : List (Item Song)

structure State (Person Device Song : Type) where
  server : Server Person Song
  phone : Device → Phone Person Song

inductive Act (Person Song : Type) where
  | signsIn (p : Person)
  /-- `keeping` is Sign out, keep my songs here; the other choice erases the phone. -/
  | signsOut (keeping : Bool)
  /-- The server ends the sign-in. -/
  | expires
  | marks (x : Song) (m : Option Mark)
  | practises (x : Song) (at_ : Place) (bpm : Nat)
  | plays (day : Nat)
  | readies (x : Song) (on : Bool)
  /-- Save for team, with the tempo the panel shows. -/
  | saves (x : Song) (at_ : Place) (bpm : Nat)
  | savesSetlist
  | syncs

/-- The acts that leave a practice mark, tempo or day. -/
def Act.isPractice {Person Song : Type} : Act Person Song → Bool
  | .marks .. | .practises .. | .plays .. => true
  | _ => false

/-- What a phone does with the marks, tempos and days of the person before when another person signs in. -/
inductive Handover where
  | clears | keeps
deriving DecidableEq

section
variable {Person Device Song : Type} [DecidableEq Person] [DecidableEq Device] [DecidableEq Song]

def put {A B : Type} [DecidableEq A] (f : A → B) (a : A) (b : B) : A → B := fun c => if c = a then b else f c

/-- A change that already waits is not queued twice. -/
def enqueue (i : Item Song) (q : List (Item Song)) : List (Item Song) := if i ∈ q then q else q ++ [i]

namespace Phone

def panel (ph : Phone Person Song) (x : Song) (at_ : Place) : Nat := (ph.own x).tempo.getD (ph.tempo at_ x)

def entered (how : Handover) (ph : Phone Person Song) (p : Person) : Phone Person Song :=
  if ph.last = some p then { ph with person := some p }
  else
    { ph with
      person := some p, last := some p, ready := fun _ => false, waiting := []
      own := if how = .keeps then ph.own else fun _ => {}
      days := if how = .keeps then ph.days else [] }

def left (how : Handover) (keeping : Bool) (ph : Phone Person Song) : Phone Person Song :=
  { ph with
    person := none, last := if keeping then ph.last else none, ready := fun _ => false, waiting := []
    own := if keeping ∧ how = .keeps then ph.own else fun _ => {}
    days := if keeping then ph.days else [] }

def pulled (ph : Phone Person Song) (sv : Server Person Song) (p : Person) : Phone Person Song :=
  { ph with own := sv.own p, ready := sv.ready p, tempo := sv.tempo, team := sv.ready, waiting := [] }

/-- The person's own tempo for a song becomes `bpm`. -/
def practising (ph : Phone Person Song) (x : Song) (bpm : Option Nat) : Phone Person Song :=
  { ph with
    own := put ph.own x { ph.own x with tempo := bpm }
    waiting := if (ph.own x).tempo = bpm then ph.waiting else enqueue (.practice x) ph.waiting }

/-- What the person signed in on the phone does there, but for a sync. -/
def did (leads : Person → Bool) (ph : Phone Person Song) (p : Person) : Act Person Song → Phone Person Song
  | .marks x m =>
    { ph with
      own := put ph.own x { ph.own x with mark := m }
      waiting := if (ph.own x).mark = m then ph.waiting else enqueue (.mark x) ph.waiting }
  | .practises x a n => ph.practising x (if n = ph.tempo a x then none else some n)
  | .plays day => { ph with days := if day ∈ ph.days then ph.days else ph.days ++ [day] }
  | .readies x on => { ph with ready := put ph.ready x on, waiting := enqueue (.ready x) ph.waiting }
  | .saves x a n =>
    if a = .library ∧ leads p = false then ph
    else
      let own := ph.practising x none
      { own with
        tempo := put ph.tempo a (put (ph.tempo a) x n)
        waiting := enqueue (if a = .date then .tempo x else .song x) own.waiting }
  | .savesSetlist => if leads p then { ph with waiting := enqueue .setlist ph.waiting } else ph
  | _ => ph

end Phone

def Server.got (sv : Server Person Song) (p : Person) (ph : Phone Person Song) : Item Song → Server Person Song
  | .mark x => { sv with own := put sv.own p (put (sv.own p) x { sv.own p x with mark := (ph.own x).mark }) }
  | .practice x => { sv with own := put sv.own p (put (sv.own p) x { sv.own p x with tempo := (ph.own x).tempo }) }
  | .ready x => { sv with ready := put sv.ready p (put (sv.ready p) x (ph.ready x)), sent := sv.sent ++ [.ready p x (ph.ready x)] }
  | .tempo x => { sv with tempo := put sv.tempo .date (put (sv.tempo .date) x (ph.tempo .date x)), sent := sv.sent ++ [.tempo x (ph.tempo .date x)] }
  | .song x =>
    { sv with tempo := put sv.tempo .library (put (sv.tempo .library) x (ph.tempo .library x)), sent := sv.sent ++ [.song x (ph.tempo .library x)] }
  | .setlist => { sv with tempo := put sv.tempo .date (ph.tempo .date), sent := sv.sent ++ [.setlist (ph.tempo .date)] }

def Server.gotAll (sv : Server Person Song) (p : Person) (ph : Phone Person Song) (q : List (Item Song)) : Server Person Song :=
  q.foldl (fun sv i => sv.got p ph i) sv

namespace State

def synced (s : State Person Device Song) (d : Device) (p : Person) (ph : Phone Person Song) : State Person Device Song :=
  let sv := s.server.gotAll p ph ph.waiting
  { server := sv, phone := put s.phone d (ph.pulled sv p) }

def after (leads : Person → Bool) (how : Handover) (s : State Person Device Song) (d : Device) (act : Act Person Song) :
    State Person Device Song :=
  match (s.phone d).person, act with
  | none, .signsIn p => s.synced d p ((s.phone d).entered how p)
  | none, _ => s
  | some _, .signsIn _ => s
  | some _, .signsOut keeping => { s with phone := put s.phone d ((s.phone d).left how keeping) }
  | some _, .expires => { s with phone := put s.phone d { s.phone d with person := none } }
  | some p, .syncs => s.synced d p (s.phone d)
  | some p, act => { s with phone := put s.phone d ((s.phone d).did leads p act) }

def run (leads : Person → Bool) (how : Handover) (s : State Person Device Song) (acts : List (Device × Act Person Song)) :
    State Person Device Song :=
  acts.foldl (fun s (d, act) => s.after leads how d act) s

/-- The history without `p`'s practice. -/
def without (leads : Person → Bool) (how : Handover) (p : Person) :
    State Person Device Song → List (Device × Act Person Song) → List (Device × Act Person Song)
  | _, [] => []
  | s, (d, act) :: rest =>
    if (s.phone d).person = some p ∧ act.isPractice then without leads how p (s.after leads how d act) rest
    else (d, act) :: without leads how p (s.after leads how d act) rest

/-- A group with its tempos, before anybody signs in. -/
def start (tempo : Place → Song → Nat) : State Person Device Song :=
  { server := { own := fun _ _ => {}, ready := fun _ _ => false, tempo, sent := [] }
    phone := fun _ =>
      { person := none, last := none, own := fun _ => {}, days := [], ready := fun _ => false, tempo, team := fun _ _ => false, waiting := [] } }

end State

/-- All a phone can show the person signed in there. -/
structure Screen (Person Song : Type) where
  own : Song → Own
  days : List Nat
  ready : Song → Bool
  tempo : Place → Song → Nat
  team : Person → Song → Bool

def Phone.shows (ph : Phone Person Song) : Screen Person Song := ⟨ph.own, ph.days, ph.ready, ph.tempo, ph.team⟩

/-- All the server holds that it may give to anyone in the group, and every change it got there. -/
structure Shared (Person Song : Type) where
  ready : Person → Song → Bool
  tempo : Place → Song → Nat
  sent : List (Sent Person Song)

def Server.shares (sv : Server Person Song) : Shared Person Song := ⟨sv.ready, sv.tempo, sv.sent⟩

/-! ## The proof: two states that only `p` can tell apart stay so. -/

def Server.Alike (p : Person) (a b : Server Person Song) : Prop := a.shares = b.shares ∧ ∀ q, q ≠ p → a.own q = b.own q

structure Phone.Alike (p : Person) (a b : Phone Person Song) : Prop where
  person : a.person = b.person
  last : a.last = b.last
  ready : a.ready = b.ready
  tempo : a.tempo = b.tempo
  team : a.team = b.team
  waiting : a.waiting.filter Item.shared = b.waiting.filter Item.shared
  others : a.last ≠ some p → a.own = b.own ∧ a.days = b.days ∧ a.waiting = b.waiting
  known : ∀ q, a.person = some q → a.last = some q

structure State.Alike (p : Person) (s t : State Person Device Song) : Prop where
  server : s.server.Alike p t.server
  phone : ∀ d, (s.phone d).Alike p (t.phone d)

theorem filter_enqueue (i : Item Song) (q : List (Item Song)) :
    (enqueue i q).filter Item.shared = if i.shared then enqueue i (q.filter Item.shared) else q.filter Item.shared := by
  unfold enqueue
  by_cases m : i ∈ q <;> by_cases h : i.shared <;> simp [m, h, List.mem_filter]

theorem got_mark (p : Person) (ph : Phone Person Song) (x : Song) (sv : Server Person Song) : (sv.got p ph (.mark x)).Alike p sv :=
  ⟨rfl, fun q h => by simp [Server.got, put, h]⟩

theorem got_practice (p : Person) (ph : Phone Person Song) (x : Song) (sv : Server Person Song) : (sv.got p ph (.practice x)).Alike p sv :=
  ⟨rfl, fun q h => by simp [Server.got, put, h]⟩

omit [DecidableEq Person] [DecidableEq Song] in
theorem Server.Alike.trans {p : Person} {a b c : Server Person Song} (h : a.Alike p b) (k : b.Alike p c) : a.Alike p c :=
  ⟨h.1.trans k.1, fun q n => (h.2 q n).trans (k.2 q n)⟩

omit [DecidableEq Person] [DecidableEq Song] in
theorem Server.Alike.symm {p : Person} {a b : Server Person Song} (h : a.Alike p b) : b.Alike p a :=
  ⟨h.1.symm, fun q n => (h.2 q n).symm⟩

theorem got_alike {p q : Person} {a b : Phone Person Song} {s t : Server Person Song} (h : s.Alike p t) (ready : a.ready = b.ready)
    (tempo : a.tempo = b.tempo) (own : q ≠ p → a.own = b.own) (i : Item Song) : (s.got q a i).Alike p (t.got q b i) := by
  obtain ⟨shared, others⟩ := h
  simp only [Server.shares, Shared.mk.injEq] at shared
  obtain ⟨r, m, n⟩ := shared
  cases i with
  | mark x | practice x =>
    refine ⟨by simp [Server.got, Server.shares, r, m, n], fun o ne => ?_⟩
    by_cases e : o = q
    · subst e; simp [Server.got, put, others o ne, own ne]
    · simp [Server.got, put, e, others o ne]
  | _ => exact ⟨by simp [Server.got, Server.shares, r, m, n, ready, tempo], fun o ne => by simpa [Server.got] using others o ne⟩

theorem gotAll_alike {p q : Person} {a b : Phone Person Song} (ready : a.ready = b.ready) (tempo : a.tempo = b.tempo)
    (own : q ≠ p → a.own = b.own) (l : List (Item Song)) :
    ∀ {s t : Server Person Song}, s.Alike p t → (s.gotAll q a l).Alike p (t.gotAll q b l) := by
  induction l with
  | nil => exact fun h => h
  | cons i l ih => exact fun h => ih (got_alike h ready tempo own i)

/-- What `p`'s phone sends of their own settings changes nothing for anyone else. -/
theorem gotAll_shared (p : Person) (ph : Phone Person Song) (l : List (Item Song)) :
    ∀ sv : Server Person Song, (sv.gotAll p ph l).Alike p (sv.gotAll p ph (l.filter Item.shared)) := by
  induction l with
  | nil => exact fun sv => ⟨rfl, fun _ _ => rfl⟩
  | cons i l ih =>
    intro sv
    cases i with
    | mark x =>
      exact (ih _).trans (gotAll_alike rfl rfl (fun _ => rfl) _ (got_mark p ph x sv))
    | practice x =>
      exact (ih _).trans (gotAll_alike rfl rfl (fun _ => rfl) _ (got_practice p ph x sv))
    | _ => exact ih _

theorem synced_alike {p q : Person} {s t : State Person Device Song} (h : s.Alike p t) (d : Device) {a b : Phone Person Song}
    (k : a.Alike p b) (signed : a.person = some q) : (s.synced d q a).Alike p (t.synced d q b) := by
  have last := k.known q signed
  have server : (s.server.gotAll q a a.waiting).Alike p (t.server.gotAll q b b.waiting) := by
    by_cases e : q = p
    · subst e
      have one := gotAll_shared q a a.waiting s.server
      have two := gotAll_shared q b b.waiting t.server
      rw [← k.waiting] at two
      exact (one.trans (gotAll_alike k.ready k.tempo (fun n => absurd rfl n) _ h.server)).trans two.symm
    · have same := k.others (by simp [last, e])
      rw [← same.2.2]
      exact gotAll_alike k.ready k.tempo (fun _ => same.1) _ h.server
  refine ⟨server, fun c => ?_⟩
  by_cases e : c = d
  · subst e
    have shared := server.1
    simp only [Server.shares, Shared.mk.injEq] at shared
    obtain ⟨r, m, -⟩ := shared
    simp only [State.synced, put, ite_true]
    exact
      { person := k.person, last := k.last, ready := by simp [Phone.pulled, r], tempo := by simp [Phone.pulled, m], team := by simp [Phone.pulled, r]
        waiting := rfl
        others := fun n => ⟨server.2 q fun e => n (by simp [Phone.pulled, last, e]), (k.others n).2.1, rfl⟩
        known := k.known }
  · simpa [State.synced, put, e] using h.phone c

omit [DecidableEq Person] [DecidableEq Song] in
theorem put_alike {p : Person} {s t : State Person Device Song} (h : s.Alike p t) (d : Device) {a b : Phone Person Song} (k : a.Alike p b) :
    State.Alike p { s with phone := put s.phone d a } { t with phone := put t.phone d b } :=
  ⟨h.server, fun c => by by_cases e : c = d <;> simp [put, e, k, h.phone c]⟩

omit [DecidableEq Song] in
theorem entered_alike {p q : Person} {a b : Phone Person Song} (k : a.Alike p b) : (a.entered .clears q).Alike p (b.entered .clears q) := by
  have last := k.last
  by_cases e : a.last = some q
  · have e' : b.last = some q := last ▸ e
    simp only [Phone.entered, e, e', ite_true]
    exact { person := rfl, last := rfl, ready := k.ready, tempo := k.tempo, team := k.team, waiting := k.waiting
            others := fun n => k.others fun l => n (e.symm.trans l)
            known := fun r h => h }
  · have e' : b.last ≠ some q := last ▸ e
    simp only [Phone.entered, e, e', ite_false]
    exact { person := rfl, last := rfl, ready := rfl, tempo := k.tempo, team := k.team, waiting := rfl, others := fun _ => by simp
            known := fun r h => h }

omit [DecidableEq Person] in
/-- A change of a person's own tempo waits as nothing the group can tell. -/
theorem practising_shared (ph : Phone Person Song) (x : Song) (bpm : Option Nat) :
    (ph.practising x bpm).waiting.filter Item.shared = ph.waiting.filter Item.shared := by
  simp only [Phone.practising]
  split <;> simp [filter_enqueue, Item.shared]

omit [DecidableEq Person] in
theorem did_alike {p q : Person} (leads : Person → Bool) {a b : Phone Person Song} (k : a.Alike p b) (act : Act Person Song) :
    (a.did leads q act).Alike p (b.did leads q act) := by
  obtain ⟨person, last, ready, tempo, team, waiting, others, known⟩ := k
  cases act with
  | saves x at_ n =>
    simp only [Phone.did]
    split
    · exact ⟨person, last, ready, tempo, team, waiting, others, known⟩
    · refine ⟨person, last, ready, by simp [tempo], team, by simp only [filter_enqueue, practising_shared, waiting], fun ne => ?_, known⟩
      obtain ⟨o, d, w⟩ := others ne
      simp [Phone.practising, o, d, w]
  | savesSetlist =>
    simp only [Phone.did]
    split
    · refine ⟨person, last, ready, tempo, team, by simp only [filter_enqueue, waiting], fun ne => ?_, known⟩
      obtain ⟨o, d, w⟩ := others ne
      simp [o, d, w]
    · exact ⟨person, last, ready, tempo, team, waiting, others, known⟩
  | marks x m =>
    refine ⟨person, last, ready, tempo, team, ?_, fun ne => ?_, known⟩
    · simp only [Phone.did]
      split <;> split <;> simp [filter_enqueue, Item.shared, waiting]
    · obtain ⟨o, d, w⟩ := others ne
      simp [Phone.did, o, d, w]
  | practises x at_ n =>
    refine ⟨person, last, ready, tempo, team, by simp only [Phone.did, practising_shared, waiting], fun ne => ?_, known⟩
    obtain ⟨o, d, w⟩ := others ne
    simp [Phone.did, Phone.practising, o, d, w, tempo]
  | _ =>
    refine ⟨person, last, by simp [Phone.did, ready], by simp [Phone.did, tempo], team, by simp only [Phone.did, filter_enqueue, waiting], fun ne => ?_, known⟩
    obtain ⟨o, d, w⟩ := others ne
    simp [Phone.did, o, d, w, tempo, ready]

theorem after_alike (leads : Person → Bool) {p : Person} {s t : State Person Device Song} (h : s.Alike p t) (d : Device) (act : Act Person Song) :
    (s.after leads .clears d act).Alike p (t.after leads .clears d act) := by
  have k := h.phone d
  have same := k.person
  unfold State.after
  rw [← same]
  cases e : (s.phone d).person with
  | none =>
    cases act with
    | signsIn q => exact synced_alike h d (entered_alike k) (by unfold Phone.entered; split <;> rfl)
    | _ => exact h
  | some q =>
    cases act with
    | signsIn => exact h
    | signsOut keeping =>
      refine put_alike h d
        { person := rfl, last := by simp [Phone.left, k.last], ready := rfl, tempo := k.tempo, team := k.team, waiting := rfl
          others := fun n => ⟨by simp [Phone.left], ?_, rfl⟩, known := fun r h => by simp [Phone.left] at h }
      cases keeping with
      | true => exact (k.others n).2.1
      | false => rfl
    | expires => exact put_alike h d { k with person := rfl, known := fun r h => by simp at h }
    | syncs => exact synced_alike h d k e
    | _ => exact put_alike h d (did_alike leads k _)

/-- `p`'s practice, on a phone they are signed in on, changes nothing anyone else can tell. -/
theorem practice_alike (leads : Person → Bool) (how : Handover) {p : Person} {s t : State Person Device Song} (h : s.Alike p t) (d : Device)
    (act : Act Person Song) (signed : (s.phone d).person = some p) (practice : act.isPractice) : (s.after leads how d act).Alike p t := by
  have k := h.phone d
  have last := k.known p signed
  have only : ∀ a : Phone Person Song, a.Alike p (t.phone d) → State.Alike p { s with phone := put s.phone d a } t := fun a j =>
    ⟨h.server, fun c => by by_cases e : c = d <;> simp [put, e, j, h.phone c]⟩
  unfold State.after
  rw [signed]
  cases act with
  | marks =>
    refine only _ ?_
    refine { k with waiting := ?_, others := fun n => absurd last n }
    simp only [Phone.did]
    split <;> simp [filter_enqueue, Item.shared, k.waiting]
  | practises =>
    refine only _ ?_
    exact { k with waiting := by simp only [Phone.did, practising_shared, k.waiting], others := fun n => absurd last n }
  | plays => exact only _ { k with others := fun n => absurd last n }
  | _ => simp [Act.isPractice] at practice

theorem run_alike (leads : Person → Bool) (p : Person) (acts : List (Device × Act Person Song)) :
    ∀ {s t : State Person Device Song}, s.Alike p t →
      (s.run leads .clears acts).Alike p (t.run leads .clears (s.without leads .clears p acts)) := by
  induction acts with
  | nil => exact fun h => h
  | cons one rest ih =>
    obtain ⟨d, act⟩ := one
    intro s t h
    unfold State.without
    split
    · next own => exact ih (practice_alike leads .clears h d act own.1 own.2)
    · exact ih (after_alike leads h d act)

/-- R19. Whatever happened, everyone but `p` sees what they would see had `p` marked no song, set no practice tempo and practised on no day,
and so does the group's side of the server. -/
theorem R19 (leads : Person → Bool) (tempo : Place → Song → Nat) (acts : List (Device × Act Person Song)) (p : Person) :
    let start : State Person Device Song := .start tempo
    let real := start.run leads .clears acts
    let silent := start.run leads .clears (start.without leads .clears p acts)
    (∀ d q, q ≠ p → (real.phone d).person = some q → (silent.phone d).person = some q ∧ (real.phone d).shows = (silent.phone d).shows) ∧
      real.server.shares = silent.server.shares := by
  intro start real silent
  have h : real.Alike p silent := run_alike leads p acts
    ⟨⟨rfl, fun _ _ => rfl⟩, fun _ => ⟨rfl, rfl, rfl, rfl, rfl, rfl, fun _ => ⟨rfl, rfl, rfl⟩, fun _ e => by cases e⟩⟩
  refine ⟨fun d q ne signed => ?_, h.server.1⟩
  have k := h.phone d
  have same := k.others (by simp [k.known q signed, ne])
  exact ⟨k.person ▸ signed, by simp [Phone.shows, same.1, same.2.1, k.ready, k.tempo, k.team]⟩

end

/-! ## The rule says something -/

/-- Person `true` leads; there is one song. -/
def told (how : Handover) (acts : List (Bool × Act Bool Unit)) : State Bool Bool Unit := State.run id how (.start fun _ _ => 72) acts

/-- A ready mark does reach the leader. -/
theorem ready_is_shared :
    ((told .clears [(true, .signsIn true), (false, .signsIn false), (false, .readies () true), (false, .syncs), (true, .syncs)]).phone true).team
      false () = true := by decide

/-- A person's own mark does reach their other phone. -/
theorem mark_is_kept :
    (((told .clears [(false, .signsIn false), (false, .marks () (some .canPlay)), (false, .syncs), (true, .signsIn false)]).phone true).own ()).mark
      = some .canPlay := by decide

/-- Another change on a phone that has not read the newer mark leaves that mark as it is. -/
theorem newer_mark_stays :
    let acts := [(true, .signsIn false), (false, .signsIn false), (false, .marks () (some .canPlay)), (false, .syncs),
      (true, .practises () .date 60), (true, .syncs)]
    (((told .clears acts).phone true).own ()) = { mark := some .canPlay, tempo := some 60 } := by decide

/-- So does the newer tempo, also when the other change is Save for team there, which lets go of a tempo of its own alone. -/
theorem newer_tempo_stays :
    let acts := [(true, .signsIn true), (false, .signsIn true), (false, .practises () .date 60), (false, .syncs),
      (true, .marks () (some .canPlay)), (true, .saves () .library 72), (true, .syncs)]
    (((told .clears acts).phone true).own ()) = { mark := some .canPlay, tempo := some 60 } := by decide

/-- A phone that keeps what the person before marked shows it to the leader who signs in next. -/
theorem keeping_breaks :
    let real := told .keeps [(true, .signsIn false), (true, .plays 1), (true, .signsOut true), (true, .signsIn true)]
    let silent := told .keeps [(true, .signsIn false), (true, .signsOut true), (true, .signsIn true)]
    (real.phone true).person = some true ∧ (real.phone true).days ≠ (silent.phone true).days := by decide
