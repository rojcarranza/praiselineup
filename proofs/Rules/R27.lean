/-!
# R27

A reminder from the app never arrives during stage mode or in the 3 hours before any date (`docs/PRD.md`, 6.6 rule 16).

This is a design of one person's phone and of the system that keeps its planned reminders. The phone hears of dates in any group, new, moved or
gone. The person switches the daily practice reminder, opens and closes stage mode, leaves the app and comes back, closes it, and travels. The
app hands the system a week of reminders whenever one of these reaches it while it is open, one reminder at a time, and the system brings each
at its time, whether or not the app is open. The server pushes a day-before reminder.

Times are whole minutes. A clock reads the time plus its zone's offset.

The theorem says of every history, and of every reminder that arrived in it:

1. It did not come in the 3 hours before a date the phone knew of then. One at the very start of a date is not before it.
2. It did not come while stage mode was on screen, and a practice reminder did not come while stage mode ran behind another app either.

"Any date" is any date the phone has heard of: a closed app cannot know that a leader has just moved one.

Three things make it hold, and `Design` can take each away: the `*_breaks` examples are histories where the rule then breaks. The app has none
of the three today (issues #1523, #1557 and #1558).

Not in it: a day-before reminder that comes while stage mode runs behind another app, which iOS shows without asking the app; what the server
knows of the person's dates (its code is in its own repository, and `push` takes its quiet hours as given); an app the system stops halfway
through handing over a plan; a clock change at the reminder's own hour; and a clock the person sets by hand.
-/

/-- A date in a group: when it starts, and whether the phone knows songs for it. -/
structure Gig where
  start : Int
  songs : Bool
deriving DecidableEq, Repr

structure Design where
  /-- A plan is handed over only once the one before it is done. Otherwise the two are handed over at once. -/
  waits : Bool
  /-- A reminder comes at the moment it was planned for. Otherwise it comes when the phone's clock reads the planned time, in whichever zone. -/
  keepsMoment : Bool
  /-- While stage mode runs nothing is planned. Otherwise only today's reminder is left out. -/
  stageHoldsAll : Bool
deriving DecidableEq, Repr

def Design.sound : Design := ⟨true, true, true⟩

structure Reminder where
  /-- What the clock reads when it comes. -/
  clock : Int
  /-- The zone's offset where it was planned. -/
  zone : Int
deriving DecidableEq, Repr

def Reminder.planned (r : Reminder) : Int := r.clock - r.zone

/-- When the system brings it, on a phone that is now in `zone`. -/
def Reminder.comes (how : Design) (zone : Int) (r : Reminder) : Int := if how.keepsMoment then r.planned else r.clock - zone

/-- A plan on its way to the system: `left` is what is still to add, none before the reminders planned earlier are taken away. -/
structure Handing where
  plan : List Reminder
  left : Option (List Reminder)

inductive Kind where
  | practice | dayBefore
deriving DecidableEq, Repr

structure Arrival where
  kind : Kind
  time : Int
  stage : Bool
  front : Bool
  dates : List Gig
deriving DecidableEq, Repr

/-- In the 3 hours before one of the dates. -/
def quiet (dates : List Gig) (t : Int) : Bool := dates.any fun g => decide (g.start - 180 ≤ t ∧ t < g.start)

def Arrival.allowed (a : Arrival) : Prop :=
  (∀ g ∈ a.dates, ¬(g.start - 180 ≤ a.time ∧ a.time < g.start)) ∧ (a.stage = true → a.kind = .dayBefore ∧ a.front = false)

inductive Event (Date : Type) where
  /-- The phone hears of a date, new or moved, or that it is gone. -/
  | hears (d : Date) (g : Option Gig)
  /-- The practice reminder is switched on for a minute of the day, or off. -/
  | reminds (minute : Option Int)
  | stage (on : Bool)
  /-- The person goes to another app or locks the phone. -/
  | behind
  /-- The app comes to the front, opened again if it was closed. -/
  | front
  | closes
  | travels (zone : Int)
  /-- The system takes the next step of a plan being handed over, the `n`-th of those on their way. -/
  | hands (n : Nat)
  | passes (until_ : Int)
  /-- The server's day-before reminder. -/
  | push

structure State (Date : Type) where
  now : Int
  zone : Int
  dates : List (Date × Gig) := []
  minute : Option Int := none
  stage : Bool := false
  front : Bool := true
  /-- What the system holds. -/
  held : List Reminder := []
  handing : List Handing := []
  arrived : List Arrival := []

namespace State
variable {Date : Type} [DecidableEq Date]

def gigs (s : State Date) : List Gig := s.dates.map (·.2)

/-- The day the phone's clock is in, counted from day 0. -/
def today (s : State Date) : Int := (s.now + s.zone) / 1440

/-- The songs come from the next date that has any, so there are none to name once it has begun. -/
def nothingToName (s : State Date) (t : Int) : Bool :=
  s.gigs.any fun g => g.songs && decide (s.today * 1440 - s.zone ≤ g.start ∧ g.start ≤ t)

def reminder (s : State Date) (minute : Int) (day : Nat) : Reminder := ⟨(s.today + day) * 1440 + minute, s.zone⟩

/-- The next 7 days' reminders. -/
def plan (how : Design) (s : State Date) : List Reminder :=
  match s.minute with
  | none => []
  | some minute =>
    if s.stage && how.stageHoldsAll then []
    else
      ((List.range 7).filter fun day =>
        let t := (s.reminder minute day).planned
        !(day == 0 && s.stage) && decide (s.now < t) && !quiet s.gigs t && !s.nothingToName t).map (s.reminder minute)

def planned (how : Design) (s : State Date) : State Date := { s with handing := s.handing ++ [⟨s.plan how, none⟩] }

/-- What the system holds once a plan is handed over whole. -/
def finish (held : List Reminder) (h : Handing) : List Reminder := match h.left with
  | none => h.plan
  | some left => held ++ left

/-- What the system holds once nothing is on its way. -/
def settled (s : State Date) : List Reminder := s.handing.foldl finish s.held

def step (s : State Date) (n : Nat) : State Date := match s.handing[n]? with
  | none => s
  | some ⟨p, none⟩ => { s with held := [], handing := s.handing.set n ⟨p, some p⟩ }
  | some ⟨p, some (r :: left)⟩ => { s with held := s.held ++ [r], handing := s.handing.set n ⟨p, some left⟩ }
  | some ⟨_, some []⟩ => { s with handing := s.handing.eraseIdx n }

/-- A notification is shown, unless the app is in front in stage mode, which keeps it quiet. -/
def arrive (s : State Date) (kind : Kind) (time : Int) : List Arrival :=
  if s.stage && s.front then [] else [⟨kind, time, s.stage, s.front, s.gigs⟩]

/-- A plan takes a moment to hand over, so it is done before time moves on. -/
def pass (how : Design) (s : State Date) (t : Int) : State Date :=
  let comes := Reminder.comes how s.zone
  { s with
    now := max s.now t, handing := [], held := s.settled.filter fun r => decide (t < comes r)
    arrived := s.arrived ++ (s.settled.filter fun r => decide (s.now < comes r ∧ comes r ≤ t)).flatMap fun r => s.arrive .practice (comes r) }

def after (how : Design) (s : State Date) : Event Date → State Date
  | .hears d g =>
    if s.front then
      planned how { s with dates := s.dates.filter (fun p => p.1 ≠ d) ++ (g.map fun g => (d, g)).toList }
    else s
  | .reminds minute => if s.front then planned how { s with minute } else s
  | .stage on => if s.front then planned how { s with stage := on } else s
  | .behind => if s.front then planned how { s with front := false } else s
  | .front => if s.front then s else planned how { s with front := true }
  | .closes => { s with front := false, stage := false, held := s.settled, handing := [] }
  | .travels zone => { s with zone }
  | .hands n => if how.waits && n != 0 then s else s.step n
  | .passes t => s.pass how t
  | .push => if quiet s.gigs s.now then s else { s with arrived := s.arrived ++ s.arrive .dayBefore s.now }

def run (how : Design) (s : State Date) (es : List (Event Date)) : State Date := es.foldl (after how) s

/-! ## The proof -/

/-- What must hold of a reminder the system holds. -/
def Safe (s : State Date) (r : Reminder) : Prop := s.stage = false ∧ quiet s.gigs r.planned = false

structure Good (s : State Date) : Prop where
  held : ∀ r ∈ s.settled, s.Safe r
  arrived : ∀ a ∈ s.arrived, a.allowed

omit [DecidableEq Date] in
theorem plan_safe (s : State Date) : ∀ r ∈ s.plan .sound, s.Safe r := by
  intro r hr
  unfold plan at hr
  split at hr
  · simp at hr
  · split at hr
    · simp at hr
    · rename_i stage
      simp only [List.mem_map, List.mem_filter, Bool.and_eq_true, Bool.not_eq_true'] at hr
      obtain ⟨day, ⟨_, ⟨_, h⟩, _⟩, rfl⟩ := hr
      exact ⟨by simpa [Design.sound] using stage, h⟩

omit [DecidableEq Date] in
theorem settled_planned (how : Design) (s : State Date) : (s.planned how).settled = s.plan how := by
  simp [settled, planned, List.foldl_append, finish]

omit [DecidableEq Date] in
theorem planned_good (s : State Date) (h : ∀ a ∈ s.arrived, a.allowed) : Good (s.planned .sound) :=
  ⟨by rw [settled_planned]; exact plan_safe s, h⟩

omit [DecidableEq Date] in
/-- The first plan's next step does not change where the handing over ends. -/
theorem settled_step (s : State Date) : (s.step 0).settled = s.settled := by
  unfold step settled
  cases h : s.handing with
  | nil => simp [h]
  | cons job rest =>
    obtain ⟨p, left⟩ := job
    match left with
    | none => simp [finish]
    | some [] => simp [finish]
    | some (r :: left) => simp [finish]

omit [DecidableEq Date] in
theorem step_same (s : State Date) (n : Nat) :
    (s.step n).stage = s.stage ∧ (s.step n).dates = s.dates ∧ (s.step n).arrived = s.arrived := by
  unfold step
  split <;> simp

theorem quiet_false {dates : List Gig} {t : Int} (h : quiet dates t = false) :
    ∀ g ∈ dates, ¬(g.start - 180 ≤ t ∧ t < g.start) := by
  intro g hg both
  have := List.any_eq_false.mp h g hg
  simp [both] at this

theorem after_good (s : State Date) (e : Event Date) (good : Good s) : Good (s.after .sound e) := by
  cases e with
  | hears d g => simp only [after]; split <;> first | exact planned_good _ good.arrived | exact good
  | reminds m => simp only [after]; split <;> first | exact planned_good _ good.arrived | exact good
  | stage on => simp only [after]; split <;> first | exact planned_good _ good.arrived | exact good
  | behind => simp only [after]; split <;> first | exact planned_good _ good.arrived | exact good
  | front => simp only [after]; split <;> first | exact planned_good _ good.arrived | exact good
  | closes => exact ⟨fun r hr => ⟨rfl, (good.held r hr).2⟩, good.arrived⟩
  | travels z => exact ⟨good.held, good.arrived⟩
  | hands n =>
    simp only [after]
    split
    · exact good
    · rename_i h
      have h : n = 0 := by simpa [Design.sound] using h
      subst h
      obtain ⟨stage, dates, arrived⟩ := s.step_same 0
      refine ⟨fun r hr => ?_, by rw [arrived]; exact good.arrived⟩
      rw [settled_step] at hr
      have := good.held r hr
      simpa [Safe, gigs, stage, dates] using this
  | passes t =>
    constructor
    · intro r hr
      have hr : r ∈ s.settled := by
        have : r ∈ s.settled.filter _ := hr
        exact (List.mem_filter.mp this).1
      exact good.held r hr
    · intro a ha
      simp only [after, pass, List.mem_append, List.mem_flatMap] at ha
      rcases ha with ha | ⟨r, hr, ha⟩
      · exact good.arrived a ha
      · obtain ⟨stage, calm⟩ := good.held r (List.mem_filter.mp hr).1
        simp only [arrive, stage, Bool.false_and, Bool.false_eq_true, ite_false, List.mem_singleton] at ha
        subst ha
        exact ⟨quiet_false (by simpa [Reminder.comes, Design.sound] using calm), by simp⟩
  | push =>
    simp only [after]
    split
    · exact good
    · rename_i calm
      refine ⟨good.held, fun a ha => ?_⟩
      simp only [List.mem_append] at ha
      rcases ha with ha | ha
      · exact good.arrived a ha
      · unfold arrive at ha
        split at ha
        · simp at ha
        · rename_i shown
          simp only [List.mem_singleton] at ha
          subst ha
          exact ⟨quiet_false (by simpa using calm), fun stage => ⟨rfl, by simpa [show s.stage = true from stage] using shown⟩⟩

theorem run_good (es : List (Event Date)) (s : State Date) (good : Good s) : Good (s.run .sound es) := by
  induction es generalizing s with
  | nil => exact good
  | cons e es ih => exact ih _ (after_good s e good)

end State

theorem R27 {Date : Type} [DecidableEq Date] (now zone : Int) (es : List (Event Date)) :
    ∀ a ∈ (State.run .sound { now, zone } es).arrived, a.allowed :=
  (State.run_good es _ ⟨by simp [State.settled], by simp⟩).arrived

/-! ## Histories -/

/-- The reminders that arrived, on a phone that starts on day 0 at 00:00 in zone 0. -/
def arrivals (how : Design) (es : List (Event Nat)) : List Arrival := (State.run how { now := 0, zone := 0 } es).arrived

def breaks (how : Design) (es : List (Event Nat)) : Bool :=
  (arrivals how es).any fun a => quiet a.dates a.time || a.stage && (a.kind == .practice || a.front)

/-- With a date at 20:00, a reminder at 16:00 comes, and one at 18:00 comes on the other days only. -/
example : (arrivals .sound [.hears 0 (some ⟨1200, false⟩), .reminds (some 960), .passes 1439]).map (·.time) = [960] := by decide
example : (arrivals .sound [.hears 0 (some ⟨1200, false⟩), .reminds (some 1080), .passes 2880]).map (·.time) = [1440 + 1080] := by decide

/-- A date is heard of while the plan before it is still being handed over: that plan's 18:00 comes 2 hours before the date. -/
def overtaken : List (Event Nat) := [.reminds (some 1080), .hands 0, .hears 0 (some ⟨1200, false⟩), .hands 1, .passes 1439]
example : breaks { Design.sound with waits := false } overtaken = true := by decide

/-- Planned for 18:00, 4 hours before a date at 22:00, on a phone that goes 2 hours west: its clock reads 18:00 at 20:00. -/
def travelled : List (Event Nat) := [.hears 0 (some ⟨1320, false⟩), .reminds (some 1080), .closes, .travels (-120), .passes 1439]
example : breaks { Design.sound with keepsMoment := false } travelled = true := by decide

/-- A set that runs past midnight, with the app behind another, and a reminder at 00:30. -/
def pastMidnight : List (Event Nat) := [.reminds (some 30), .passes 1380, .stage true, .behind, .passes 1500]
example : breaks { Design.sound with stageHoldsAll := false } pastMidnight = true := by decide

example : [overtaken, travelled, pastMidnight].map (breaks .sound) = [false, false, false] := by decide
