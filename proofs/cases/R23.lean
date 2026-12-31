import Rules.R23

/-! Answers R23's cases from the definitions the theorem is about, one line each, in the words `app/Sources/R23Cases` uses.
A case's form is in `R23_cases.py`. -/

def choices : List (String × Choice) :=
  [("part", .part), ("appearance", .appearance), ("stage-look", .stageLook), ("old-stage-look", .oldStageLook), ("theme", .theme),
    ("text-size", .textSize), ("edit-scope", .editScope), ("song-order", .songOrder), ("click-sound", .clickSound), ("click-volume", .clickVolume),
    ("tuner", .tuner), ("pitch", .pitch), ("focus", .focus), ("mute", .mute), ("goal", .goal), ("reminder", .reminder),
    ("reminder-time", .reminderTime), ("share-target", .shareTarget), ("owner", .owner), ("switches", .switches), ("announcement", .announcement),
    ("counted", .counted), ("calendar", .calendar),
    ("diagrams", .diagrams), ("tuner-sound", .tunerSound), ("plus", .plus), ("starter-songs", .starterSongs), ("songbook-pick", .songbookPick),
    ("library-name", .libraryName), ("library-look", .libraryLook), ("hidden-guide", .hiddenGuide), ("parts", .parts)]

def picks : List (String × Pick) :=
  [("link", .link), ("spotify", .spotify), ("apple", .apple), ("spotify-sing-along", .spotifySingAlong), ("apple-sing-along", .appleSingAlong),
    ("sing-along", .singAlong)]

def named {α : Type} (names : List (String × α)) (name : String) : IO α := match names.lookup name with
  | some found => pure found
  | none => throw <| .userError s!"nothing is named {name}"

def readEvent : List String → IO Event
  | ["save", x] => return .save x.toList
  | ["note", x] => return .note x.toList
  | ["plan", x] => return .plan x.toList
  | ["publish"] => return .publish true
  | ["publish", "full"] => return .publish false
  | ["choose", c] => return .choose (← named choices c)
  | ["open", x] => return .opens x.toList
  | ["pick", p, x] => return .pick (← named picks p) x.toList
  | ["share", x] => return .share x.toList
  | ["read", x] => return .read x.toList
  | ["time", x] => return .time x.toList
  | ["playlist", d] => return .playlist d.toList
  | ["connect"] => return .connect
  | ["spotify"] => return .useSpotify
  | ["answer"] => return .answer
  | ["front"] => return .front
  | ["noaccess"] => return .noAccess
  | ["relaunch"] => return .relaunch
  | ["unreadable"] => return .unreadable
  -- A phone with no room makes no difference to the design: Start over only deletes.
  | ["erase"] | ["erase", "full"] => return .startOver
  | words => throw <| .userError s!"no step reads {words}"

def shown : Entry → String
  | .song x => s!"song/{String.ofList x}"
  | .note x => s!"note/{String.ofList x}"
  | .setlist x => s!"setlist/{String.ofList x}"
  | .field name => s!"store/{String.ofList name}"
  | .widget x => s!"widget/{String.ofList x}"
  | .addTo x => s!"add-to/{String.ofList x}"
  | .copy => "copy"
  | .setting key => s!"settings/{String.ofList key}"
  | .panel key => s!"panel/{String.ofList key}"
  | .shared x => s!"shared/{String.ofList x}"
  | .timing x => s!"timing/{String.ofList x}"
  | .spotify => "sign-in/spotify"
  | .web page => s!"web/{String.ofList page}"

def answer (line : String) : IO String := do
  let steps ← (line.splitOn ";").mapM fun step => readEvent ((step.splitOn " ").filter (· ≠ ""))
  let left := ((State.run steps).held.map shown).eraseDups
  return " ".intercalate (left.mergeSort (· ≤ ·))

partial def main : IO Unit := do
  let line := (← (← IO.getStdin).getLine).trimAscii.toString
  if line ≠ "" then
    IO.println (← answer line)
    main
