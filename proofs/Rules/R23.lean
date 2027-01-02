/-!
# R23

Start over leaves none of the person's songs, choices or marks on the device (`docs/PRD.md`, 6.6 rule 9).

This is a design of one phone in Just me. The person adds songs and notes, fills their setlist, makes every choice the app keeps, in
its settings and in its store's file, picks recordings in Listen, saves songs in the share panel and signs in to Spotify, in any order and as often as they like. The app looks things up for them, and an answer can
come at any later time, or never. The app is closed and opened again, and its store's file can be found broken, which keeps that file aside.

What the phone keeps is a list of entries, each named by where it is kept. A setting is named by its key, letter by letter, because Start over
finds the keys that carry a song's or a date's id by how they begin.

The theorem says: whatever happened before Start over, and whatever answers, launches, returns to the app and lists written again come after
it, the phone keeps two things at most. One is the mark that an old tool's files were cleared, which says nothing of the person. The other is the list of calendar
events the app still has to take away, and only while the person keeps the app out of Calendar (`docs/TECH-SPEC.md`, section 7).

An answer still on its way at Start over is dropped, which is what `Lookup.wanted` is for: before, the title of a song the app was timing came
back on the phone after Start over. `Entry.erased` lists what Start over clears; songs waiting from the share panel and pages the system kept
were not on it.

Start over deletes the store's file and saves nothing, because a phone with no room refuses a new file and takes a delete. The lists the app writes for its widget and its share panel are the same: it writes them again from the emptied store,
which a phone with no room refuses, so the erase deletes them too.

Not in it: an app stopped in the middle of Start over, a pasted PDF that never finished importing, the pictures of a group's members, and what
earlier builds let web pages keep, with the mark that it was cleared
(`proofs/cases/app/Sources/NothingLeftReplay` plays those on the real code), whether a full phone refuses to write its settings, the song names kept for the practice reminder (a phone in Just me keeps none), when
iOS draws the widget again, what a view redraws after Start over, two songs timed at once (`proofs/tla/ChordTimingStays.tla` has the timer's
line), and what a new install then does by itself with the starter songs.
-/

abbrev Text := List Char

/-- One thing the phone keeps. A song or a date is named by its id. -/
inductive Entry where
  /-- A song in the store's file. -/
  | song (id : Text)
  | note (song : Text)
  /-- A song in the person's setlist, in the store's file. -/
  | setlist (song : Text)
  /-- A choice in the store's file, by the field that keeps it. -/
  | field (name : Text)
  /-- A song named in the list the app writes for its widget. -/
  | widget (song : Text)
  /-- A song named in the list the app writes for its share panel, which tells which songs are already in the library. -/
  | addTo (song : Text)
  /-- A store file the app could not read, kept aside with all it holds. -/
  | copy
  | setting (key : Text)
  /-- A setting the app shares with the share panel. -/
  | panel (key : Text)
  /-- A song saved in the share panel that the app has not picked up. -/
  | shared (song : Text)
  /-- The timing the phone worked out for a song. -/
  | timing (song : Text)
  | spotify
  /-- A web page the system kept a copy of. -/
  | web (page : Text)
deriving DecidableEq, Repr

inductive Choice where
  | part | appearance | stageLook | oldStageLook | theme | textSize | editScope | songOrder | clickSound | clickVolume | tuner | pitch | focus | mute
  | goal | reminder | reminderTime | shareTarget | owner | switches | announcement | counted | calendar | diagrams | tunerSound
  | plus | starterSongs | songbookPick | libraryName | libraryLook | hiddenGuide | parts
deriving DecidableEq, Repr

/-- A pick in Listen for one song. -/
inductive Pick where
  | link | spotify | apple | spotifySingAlong | appleSingAlong | singAlong
deriving DecidableEq, Repr

def launchMark : Text := "playAlongLeftoversRemoved".toList
def calendarSwitch : Text := "calendarOn".toList
/-- The events the app wrote to the person's calendar. -/
def calendarEvents : Text := "calendarWritten".toList
def opened : Text := "recentlyOpenedCharts".toList
def shareTarget : Text := "share-last-pick".toList
def tempos : Text := "recordingTempo.v1".toList
def recordings : Text := "recordingFinder.v1".toList
def playlistPrefix : Text := "appleMusicPlaylist.".toList

/-- The keys each choice is kept under. -/
def Choice.keys : Choice → List String
  | .part => ["myPart", "myPartPlays", "myPartLeaderHolds", "diagramInstrument"]
  | .appearance => ["appearance"]
  | .stageLook => ["stageLook"]
  | .oldStageLook => ["stageAppearance"]
  | .theme => ["lightTheme"]
  | .textSize => ["smallestTextSize"]
  | .editScope => ["lastEditScope"]
  | .songOrder => ["songOrder"]
  | .clickSound => ["metronomeSound"]
  | .clickVolume => ["metronomeVolume"]
  | .tuner => ["tunerKind", "tunerTuning"]
  | .pitch => ["tunerReferenceA"]
  | .focus => ["stageFocus", "stageFocusOnTime"]
  | .mute => ["mutedNotificationKinds"]
  | .goal => ["practiceWeeklyGoal"]
  | .reminder => ["practiceReminderOn"]
  | .reminderTime => ["practiceReminderMinutes"]
  | .owner => ["plAppOwnerAccount"]
  | .switches => ["plLastKnownSwitches"]
  | .announcement => ["plDismissedAnnouncements"]
  | .counted => ["plAnalyticsInstall"]
  | .diagrams => ["diagramInstrument"]
  | .tunerSound => ["tunerSoundOn"]
  | .shareTarget | .calendar | .plus | .starterSongs | .songbookPick | .libraryName | .libraryLook | .hiddenGuide | .parts => []

/-- The fields of the store's file each choice is kept in. -/
def Choice.fields : Choice → List String
  | .plus => ["plus"]
  | .starterSongs => ["showStarterSongs"]
  | .songbookPick => ["songbookPicks"]
  | .libraryName => ["libraryName", "libraryNameHintSeen"]
  | .libraryLook => ["libraryLooks"]
  | .hiddenGuide => ["guide"]
  | .parts => ["localParts"]
  | _ => []

/-- What the first song says too: the person is in Just me. -/
def inJustMe : Entry := .field "justMe".toList

/-- The record of own songs the server has never held, which a new own song joins. -/
def songWaits : Entry := .field "unsent".toList

def Pick.prefix : Pick → Text
  | .link => "spotifyLink.".toList
  | .spotify => "spotifyTrack.".toList
  | .apple => "appleMusicTrack.".toList
  | .spotifySingAlong => "spotifySingAlong.".toList
  | .appleSingAlong => "appleMusicSingAlong.".toList
  | .singAlong => "listenMode.".toList

/-! ## What Start over clears -/

/-- The keys Start over clears by name, as the owner of each lists its own. -/
def erasedKeys : List Text :=
  [ -- DisplaySettings
    "appearance", "stageLook", "stageAppearance", "lightTheme", "smallestTextSize", "lastEditScope", "songOrder", "myPart", "myPartPlays",
    "myPartLeaderHolds", "diagramInstrument",
    -- MetronomeEngine, TunerChoice, TunerReference, TunerSound
    "metronomeSound", "metronomeVolume", "tunerKind", "tunerTuning", "tunerReferenceA", "tunerSoundOn",
    -- StageFocusState, NotificationSettings, PracticeModel, RecentlyOpened
    "stageFocus", "stageFocusOnTime", "mutedNotificationKinds", "practiceLog", "practiceWeeklyGoal", "practiceReminderOn",
    "practiceReminderMinutes", "recentlyOpenedCharts",
    -- AppStatusModel, Analytics
    "plAppOwnerAccount", "plDismissedAnnouncements", "plLastKnownSwitches", "plAnalyticsInstall",
    -- CalendarSync, DeviceKeys
    "calendarOn", "recordingTempo.v1", "recordingFinder.v1"].map String.toList

/-- The keys Start over clears by how they begin: `DeviceKeys`. -/
def erasedPrefixes : List Text :=
  ["spotifyLink.", "spotifyTrack.", "appleMusicTrack.", "spotifySingAlong.", "appleMusicSingAlong.", "listenMode.", "appleMusicPlaylist."].map
    String.toList

/-- Whether Start over clears an entry, with Calendar open to the app or not. -/
def Entry.erased (access : Bool) : Entry → Bool
  | .setting key => erasedKeys.contains key || erasedPrefixes.any (·.isPrefixOf key) || (access && key == calendarEvents)
  | .panel key => key == shareTarget
  | .song _ | .note _ | .setlist _ | .field _ | .widget _ | .addTo _ | .copy | .shared _ | .timing _ | .spotify | .web _ => true

/-! ## The phone -/

inductive Kind where
  | timing | playlist | connect | refresh
deriving DecidableEq, Repr

/-- Something the app asked a service. Each answer adds its entries, and the next question goes out until none is left. -/
structure Lookup where
  kind : Kind
  answers : List (List Entry)
  /-- False once the phone was erased since the app asked. -/
  wanted : Bool := true
deriving DecidableEq, Repr

structure State where
  held : List Entry
  /-- What is on its way, oldest question first. -/
  asked : List Lookup
  /-- Whether the person lets the app into Calendar. -/
  access : Bool

inductive Event where
  | save (song : Text)
  | note (song : Text)
  /-- The person adds a song and puts it in their setlist. -/
  | plan (song : Text)
  /-- The app writes the widget's and the share panel's lists from what it holds, on a phone that has room for them or not. -/
  | publish (room : Bool)
  | choose (c : Choice)
  | opens (song : Text)
  | pick (p : Pick) (song : Text)
  | share (song : Text)
  | read (page : Text)
  | time (song : Text)
  | playlist (date : Text)
  | connect
  /-- The app uses the Spotify sign-in, whose hour is up. -/
  | useSpotify
  | answer
  /-- The app comes to the front and picks up the songs the share panel saved. -/
  | front
  | noAccess
  | relaunch
  /-- The store's file is broken when the app is opened again. -/
  | unreadable
  | startOver
deriving DecidableEq, Repr

namespace State

def new : State := { held := [.setting launchMark], asked := [], access := true }

def keep (s : State) (entries : List Entry) : State := { s with held := entries ++ s.held }
def ask (s : State) (kind : Kind) (answers : List (List Entry)) : State := { s with asked := s.asked ++ [{ kind, answers }] }

/-- The oldest question is answered. An answer nobody wants any more adds nothing, and asks nothing more. -/
def answered (s : State) : State := match s.asked with
  | [] => s
  | look :: rest => match look.wanted, look.answers with
    | true, entries :: more => { s with held := entries ++ s.held, asked := if more = [] then rest else rest ++ [{ look with answers := more }] }
    | _, _ => { s with asked := rest }

def isShared : Entry → Bool
  | .shared _ => true
  | _ => false

def pickedUp : Entry → Entry
  | .shared x => .song x
  | e => e

def inStoreFile : Entry → Bool
  | .song _ | .note _ | .setlist _ | .field _ => true
  | _ => false

def isListed : Entry → Bool
  | .widget _ | .addTo _ => true
  | _ => false

/-- What the app's lists name because of an entry: the widget shows the setlist, and the share panel knows every song the library holds. -/
def listed : Entry → Option Entry
  | .setlist x => some (.widget x)
  | .song x => some (.addTo x)
  | _ => none

def after (s : State) : Event → State
  | .save x => s.keep [.song x, inJustMe, songWaits]
  | .note x => s.keep [.note x]
  | .plan x => s.keep [.song x, .setlist x, inJustMe, songWaits]
  | .publish room => if room then { s with held := s.held.filterMap listed ++ s.held.filter (!isListed ·) } else s
  | .choose .shareTarget => s.keep [.panel _root_.shareTarget]
  | .choose .calendar => if s.access then s.keep [.setting calendarSwitch, .setting calendarEvents] else s
  | .choose c => s.keep (c.keys.map (fun key => .setting key.toList) ++ c.fields.map (fun name => .field name.toList))
  | .opens _ => s.keep [.setting opened]
  | .pick p x => s.keep [.setting (p.prefix ++ x)]
  | .share x => s.keep [.shared x]
  | .read page => s.keep [.web page]
  -- Its recording, its lyrics, a track of it, and that track's tempo. One song is timed at a time, on a phone that keeps no recording it found
  -- before.
  | .time x =>
    if s.asked.any (·.kind == .timing) || s.held.contains (.setting recordings) then s
    else s.ask .timing [[.setting recordings], [], [], [.setting tempos, .timing x]]
  | .playlist date => s.ask .playlist [[.setting (playlistPrefix ++ date)]]
  | .connect => if s.asked.any (·.kind == .connect) then s else s.ask .connect [[], [.spotify]]
  | .useSpotify => if s.held.contains .spotify then s.ask .refresh [[.spotify]] else s
  | .answer => s.answered
  | .front => { s with held := (if s.held.any isShared then [songWaits] else []) ++ s.held.map pickedUp }
  | .noAccess => { s with access := false }
  | .relaunch => { s with asked := [], held := .setting launchMark :: s.held }
  | .unreadable => { s with asked := [], held := .copy :: s.held.filter (!inStoreFile ·) }
  | .startOver => { s with held := s.held.filter (!·.erased s.access), asked := s.asked.map ({ · with wanted := false }) }

def run (history : List Event) : State := history.foldl after new

end State

/-- What can still happen to a phone nobody uses after Start over: late answers, launches and returns to the app, the lists written again, with
room for them or not, and Calendar taken away. -/
def Event.byItself : Event → Bool
  | .answer | .front | .relaunch | .publish _ | .noAccess => true
  | _ => false

/-! ## The proof -/

/-- The entries an event can ever write that Start over does not clear. -/
private def Kept (access : Bool) (e : Entry) : Prop := e = .setting launchMark ∨ (e = .setting calendarEvents ∧ access = false)

/-- Everything a phone holds or waits for is something Start over clears, or one of the two things it leaves. -/
private def Known (e : Entry) : Prop := ∀ access, e.erased access = true ∨ Kept access e

private theorem known_prefixed {p : Text} (h : p ∈ erasedPrefixes) (id : Text) : Known (.setting (p ++ id)) := fun access => by
  left
  simp only [Entry.erased, Bool.or_eq_true, List.any_eq_true, List.isPrefixOf_iff_prefix]
  exact .inl (.inr ⟨p, h, List.prefix_append p id⟩)

private theorem known_calendar : Known (.setting calendarEvents) := fun access => by
  cases access
  · exact .inr (.inr ⟨rfl, rfl⟩)
  · exact .inl (by decide)

private theorem known_choice (c : Choice) : ∀ key ∈ c.keys, Known (.setting key.toList) := by
  have : ∀ key ∈ c.keys, erasedKeys.contains key.toList = true := by cases c <;> decide
  exact fun key mem access => .inl (by simp only [Entry.erased, this key mem, Bool.true_or])

private def Sound (s : State) : Prop := (∀ e ∈ s.held, Known e) ∧ ∀ look ∈ s.asked, ∀ entries ∈ look.answers, ∀ e ∈ entries, Known e

private theorem Sound.keep {s : State} (h : Sound s) {entries : List Entry} (new : ∀ e ∈ entries, Known e) : Sound (s.keep entries) :=
  ⟨fun e mem => (List.mem_append.mp mem).elim (new e) (h.1 e), h.2⟩

private theorem Sound.ask {s : State} (h : Sound s) {kind : Kind} {answers : List (List Entry)}
    (new : ∀ entries ∈ answers, ∀ e ∈ entries, Known e) : Sound (s.ask kind answers) := by
  refine ⟨h.1, fun look mem => ?_⟩
  rcases List.mem_append.mp mem with old | added
  · exact h.2 look old
  · rw [List.mem_singleton.mp added]
    exact new

private theorem known_cleared {e : Entry} (h : ∀ access, e.erased access = true) : Known e := fun access => .inl (h access)

private theorem Sound.answered {s : State} (h : Sound s) : Sound s.answered := by
  unfold State.answered
  split
  · exact h
  · rename_i look rest eq
    have older : ∀ l ∈ rest, ∀ entries ∈ l.answers, ∀ e ∈ entries, Known e := fun l mem => h.2 l (by simp [eq, mem])
    have first := h.2 look (by simp [eq])
    split
    · rename_i entries more _ answers
      rw [answers] at first
      refine ⟨fun e mem => (List.mem_append.mp mem).elim (first entries (by simp) e) (h.1 e), fun l mem => ?_⟩
      simp only at mem
      split at mem
      · exact older l mem
      · rcases List.mem_append.mp mem with old | added
        · exact older l old
        · rw [List.mem_singleton.mp added]
          exact fun entries' mem' => first entries' (List.mem_cons_of_mem _ mem')
    · exact ⟨h.1, older⟩

private theorem listed_erased {old new : Entry} (h : State.listed old = some new) (access : Bool) : new.erased access = true := by
  cases old <;> simp only [State.listed, Option.some.injEq, reduceCtorEq] at h <;> subst h <;> rfl

private theorem Sound.after {s : State} (h : Sound s) (e : Event) : Sound (s.after e) := by
  have one : ∀ {x : Entry}, Known x → ∀ e ∈ [x], Known e := fun k e mem => List.mem_singleton.mp mem ▸ k
  have mark : Known (.setting launchMark) := fun _ => .inr (.inl rfl)
  cases e with
  | save x =>
    refine h.keep fun e mem => known_cleared fun _ => ?_
    simp only [List.mem_cons, List.not_mem_nil, or_false] at mem
    rcases mem with rfl | rfl | rfl <;> rfl
  | note x => exact h.keep (one (known_cleared fun _ => rfl))
  | plan x =>
    refine h.keep fun e mem => known_cleared fun _ => ?_
    simp only [List.mem_cons, List.not_mem_nil, or_false] at mem
    rcases mem with rfl | rfl | rfl | rfl <;> rfl
  | publish room =>
    simp only [State.after]
    split
    · refine ⟨fun e mem => (List.mem_append.mp mem).elim (fun new => ?_) (fun old => h.1 e (List.mem_filter.mp old).1), h.2⟩
      obtain ⟨old, _, names⟩ := List.mem_filterMap.mp new
      exact known_cleared (listed_erased names)
    · exact h
  | opens x => exact h.keep (one (known_cleared fun access => by cases access <;> decide))
  | share x => exact h.keep (one (known_cleared fun _ => rfl))
  | read x => exact h.keep (one (known_cleared fun _ => rfl))
  | pick p x => exact h.keep (one (known_prefixed (by cases p <;> decide) x))
  | choose c =>
    have usual : Sound (s.keep (c.keys.map (fun key => .setting key.toList) ++ c.fields.map (fun name => .field name.toList))) :=
      h.keep fun e mem => by
        rcases List.mem_append.mp mem with mem | mem <;> obtain ⟨name, own, rfl⟩ := List.mem_map.mp mem
        · exact known_choice c name own
        · exact known_cleared fun _ => rfl
    cases c with
    | shareTarget => exact h.keep (one (known_cleared fun access => by cases access <;> decide))
    | calendar =>
      simp only [State.after]
      split
      · refine h.keep fun e mem => ?_
        rcases List.mem_cons.mp mem with rfl | mem
        · exact known_cleared fun access => by cases access <;> decide
        · exact List.mem_singleton.mp mem ▸ known_calendar
      · exact h
    | _ => exact usual
  | time x =>
    simp only [State.after]
    split
    · exact h
    · refine h.ask fun entries mem e mem' => known_cleared fun access => ?_
      simp only [List.mem_cons, List.not_mem_nil, or_false] at mem
      rcases mem with rfl | rfl | rfl | rfl <;> simp only [List.mem_cons, List.not_mem_nil, or_false] at mem'
      · subst mem'
        cases access <;> decide
      · rcases mem' with rfl | rfl
        · cases access <;> decide
        · rfl
  | playlist date =>
    refine h.ask fun entries mem e mem' => ?_
    rw [List.mem_singleton.mp mem] at mem'
    exact List.mem_singleton.mp mem' ▸ known_prefixed (by decide) date
  | connect =>
    simp only [State.after]
    split
    · exact h
    · refine h.ask fun entries mem e mem' => known_cleared fun _ => ?_
      simp only [List.mem_cons, List.not_mem_nil, or_false] at mem
      rcases mem with rfl | rfl
      · cases mem'
      · rw [List.mem_singleton.mp mem']
        rfl
  | useSpotify =>
    simp only [State.after]
    split
    · refine h.ask fun entries mem e mem' => ?_
      rw [List.mem_singleton.mp mem] at mem'
      exact List.mem_singleton.mp mem' ▸ known_cleared fun _ => rfl
    · exact h
  | answer => exact h.answered
  | front =>
    refine ⟨fun e mem => ?_, h.2⟩
    rcases List.mem_append.mp mem with mem | mem
    · split at mem
      · exact List.mem_singleton.mp mem ▸ known_cleared fun _ => rfl
      · cases mem
    obtain ⟨old, was, rfl⟩ := List.mem_map.mp mem
    cases old with
    | shared x => exact known_cleared fun _ => rfl
    | _ => exact h.1 _ was
  | noAccess => exact h
  | relaunch => exact ⟨fun e mem => (List.mem_cons.mp mem).elim (· ▸ mark) (h.1 e), by simp [State.after]⟩
  | unreadable =>
    refine ⟨fun e mem => ?_, by simp [State.after]⟩
    rcases List.mem_cons.mp mem with rfl | mem
    · exact known_cleared fun _ => rfl
    · exact h.1 e (List.mem_filter.mp mem).1
  | startOver =>
    refine ⟨fun e mem => h.1 e (List.mem_filter.mp mem).1, fun look mem => ?_⟩
    obtain ⟨old, was, rfl⟩ := List.mem_map.mp mem
    exact h.2 old was

private theorem sound_run (history : List Event) : Sound (State.run history) := by
  have go : ∀ (es : List Event) (s : State), Sound s → Sound (es.foldl State.after s) := by
    intro es
    induction es with
    | nil => exact fun _ h => h
    | cons e es ih => exact fun s h => ih _ (h.after e)
  refine go history _ ⟨fun e mem => ?_, by simp [State.new]⟩
  rw [List.mem_singleton.mp mem]
  exact fun _ => .inr (.inl rfl)

/-- A phone nobody has used since Start over: it holds what Start over leaves, and wants no answer. -/
private def Cleared (s : State) : Prop := (∀ e ∈ s.held, Kept s.access e) ∧ ∀ look ∈ s.asked, look.wanted = false

private theorem Cleared.after {s : State} (h : Cleared s) (e : Event) (alone : e.byItself = true) : Cleared (s.after e) := by
  cases e with
  | answer =>
    simp only [State.after, State.answered]
    split
    · exact h
    · rename_i look rest eq
      have unwanted := h.2 look (by simp [eq])
      split
      · rename_i wanted _
        simp [unwanted] at wanted
      · exact ⟨h.1, fun l mem => h.2 l (by simp [eq, mem])⟩
  | front =>
    have none : s.held.any State.isShared = false := List.any_eq_false.mpr fun e mem => by
      rcases h.1 e mem with rfl | ⟨rfl, _⟩ <;> simp [State.isShared]
    refine ⟨fun e mem => ?_, h.2⟩
    simp only [State.after, none, Bool.false_eq_true, if_false, List.nil_append] at mem
    obtain ⟨old, was, rfl⟩ := List.mem_map.mp mem
    rcases h.1 old was with rfl | ⟨rfl, off⟩
    · exact .inl rfl
    · exact .inr ⟨rfl, off⟩
  | publish room =>
    simp only [State.after]
    split
    · refine ⟨fun e mem => (List.mem_append.mp mem).elim (fun new => ?_) (fun old => h.1 e (List.mem_filter.mp old).1), h.2⟩
      obtain ⟨old, was, names⟩ := List.mem_filterMap.mp new
      rcases h.1 old was with rfl | ⟨rfl, _⟩ <;> cases names
    · exact h
  | noAccess => exact ⟨fun e mem => (h.1 e mem).elim .inl fun k => .inr ⟨k.1, rfl⟩, h.2⟩
  | relaunch => exact ⟨fun e mem => (List.mem_cons.mp mem).elim .inl (h.1 e), by simp [State.after]⟩
  | _ => cases alone

theorem R23 (before after : List Event) (alone : ∀ e ∈ after, e.byItself = true) (e : Entry) :
    let phone := State.run (before ++ .startOver :: after)
    e ∈ phone.held → e = .setting launchMark ∨ (e = .setting calendarEvents ∧ phone.access = false) := by
  have erased : Cleared ((State.run before).after .startOver) := by
    refine ⟨fun e mem => ?_, fun look mem => ?_⟩
    · obtain ⟨mem, stays⟩ := List.mem_filter.mp mem
      rcases (sound_run before).1 e mem (State.run before).access with cleared | kept
      · simp [cleared] at stays
      · exact kept
    · obtain ⟨old, _, rfl⟩ := List.mem_map.mp mem
      rfl
  have go : ∀ (es : List Event) (s : State), (∀ e ∈ es, e.byItself = true) → Cleared s → Cleared (es.foldl State.after s) := by
    intro es
    induction es with
    | nil => exact fun _ _ h => h
    | cons e es ih => exact fun s alone h => ih _ (fun e' mem => alone e' (by simp [mem])) (h.after e (alone e (by simp)))
  have last := go after _ alone erased
  intro phone mem
  have same : phone = after.foldl State.after ((State.run before).after .startOver) := by
    simp [phone, State.run, List.foldl_append]
  rw [same] at mem ⊢
  exact last.1 e mem

/-! ## The statement says something -/

private abbrev grace : Text := "Grace".toList

/-- Without Start over the phone keeps the song, its note, the pick and the timing. -/
example :
    let phone := State.run [.save grace, .note grace, .pick .spotify grace, .time grace, .answer, .answer, .answer, .answer]
    ∀ e ∈ [Entry.song grace, .note grace, .setting ("spotifyTrack.Grace".toList), .setting tempos, .timing grace], e ∈ phone.held := by decide

/-- What a phone would hold had Start over only saved an emptied store over the old file, which a phone with no room refuses. -/
private def savedOver (s : State) (room : Bool) : State := if room then { s with held := s.held.filter (!State.inStoreFile ·) } else s

/-- Why Start over deletes the store's file: on a phone with no room, saving over it would leave the song. -/
example :
    let phone := State.run [.save grace]
    Entry.song grace ∈ (savedOver phone false).held ∧ Entry.song grace ∉ (phone.after .startOver).held := by decide

/-- The widget and the share panel name the song, and a phone with no room keeps those lists when the app writes them again from an emptied store:
saving it alone would leave both. -/
example :
    let phone := State.run [.plan grace, .publish true]
    ∀ e ∈ [Entry.widget grace, .addTo grace],
      e ∈ ((savedOver phone true).after (.publish false)).held ∧ e ∉ (phone.after .startOver).held := by decide

/-- The next person's answers are kept: only those asked before Start over are dropped. -/
example : Entry.spotify ∈ (State.run [.connect, .startOver, .answer, .connect, .answer, .answer]).held := by decide

/-- The events owed to a calendar the app is kept out of are the one thing of the person's that stays, until they let it in again. -/
example : Entry.setting calendarEvents ∈ (State.run [.choose .calendar, .noAccess, .startOver]).held := by decide
