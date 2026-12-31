--------------------------- MODULE AddSongIntake ---------------------------
(***************************************************************************)
(* Add song: how the app works out what a person brought, and what happens *)
(* to it.                                                                  *)
(*                                                                         *)
(* A person brings a THING through a DOOR.  A thing is what it is (chords  *)
(* in brackets, chords above the words, a PDF chord sheet, a picture ...)  *)
(* whatever door it comes through and whatever its file is called.  The    *)
(* DETECTOR picks the reader.  Two detectors are modelled:                 *)
(*                                                                         *)
(*   "today"    the six rows Add song used to have: the row picked the     *)
(*              reader for text, and the file's name picked it for files.  *)
(*   "planned"  one reader table by content, the same for every door.      *)
(*                                                                         *)
(* The rest of the flow is the same for both: one import run at a time,    *)
(* the Add to pick taken when the thing arrives, pictures shown on the     *)
(* check page before the review, and nothing saved before the person's     *)
(* Save.                                                                   *)
(*                                                                         *)
(* It states two rules of docs/ARCHITECTURE.md, "Rules to prove": R13 and  *)
(* R14, near the end.  Each has a constant that takes out the step keeping *)
(* it, for its R*.broken.cfg to show the rule break; proofs/cases replays  *)
(* that order on the app's own import code.                                *)
(*                                                                         *)
(* Left out: how a reader finds chords.  A reader says whether it read the *)
(* whole of a thing, and the spec takes its word.  Also left out: Edit on  *)
(* the check page and in the review, which opens a song of the run in the  *)
(* song editor, whose Save the person taps.                                *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS
    Detector,       \* "today" or "planned"
    ReadsLinks,     \* TRUE: a pasted web address is read as the share panel reads a page
    PlusWaits,      \* TRUE: the plus is off while an import run is going (as built)
    ClipWaits,      \* TRUE: a picture or PDF is pasted only while no import run is going
    SheetPaste,     \* TRUE: Paste sits in the sheet's Import menu, not in the editor
    WaitsForSave,   \* TRUE: a read that ends saves nothing; FALSE: it saves its songs at once
    LeavesOutPartly,\* TRUE: a file read only in part is named and left out; FALSE: what was read is a song
    MaxArrivals,    \* how many times something is brought in one behaviour
    MaxBatch        \* how many files one pick may hold

Targets == {"mine", "group"}

(***************************************************************************)
(* What a thing is.                                                        *)
(***************************************************************************)
ChordTexts == {"brackets", "above", "both"}      \* text that holds chords
TextKinds  == ChordTexts \cup {"words", "link"}  \* "words": no chords; "link": one web address
SheetKinds == {"pdfSheet", "pdfText", "pdfPictures", "picture", "wordOrRtf"}
\* What holds no song.  "other": a kind of file the app reads nothing from (a spreadsheet, a
\* sound file).  "unopenable": a file that is empty, damaged or locked.
NotSheets  == {"other", "unopenable"}

\* Typed or pasted into an editor.
Typed  == [is : TextKinds, as : {"typed"}, name : {"none"}]
\* A picture or a PDF on the clipboard.
Clips  == [is : {"picture", "pdfSheet", "pdfText", "pdfPictures"}, as : {"clip"}, name : {"none"}]
\* A file picked alone or found in a picked folder.  "known": its name ends in a way the
\* reader tables hold (.pdf, .txt, .cho, .png ...).  "unknown": it does not (.md, .webp, none).
\* A text file (ChordPro, OnSong, plain text) holds any text kind but a lone web address.
Files  == [is : (TextKinds \ {"link"}) \cup SheetKinds \cup {"unopenable"},
           as : {"file", "inFolder"}, name : {"known", "unknown"}]
              \cup [is : {"other"}, as : {"file", "inFolder"}, name : {"unknown"}]
Photos == [is : {"picture"}, as : {"photo"}, name : {"none"}]
\* The pages of one camera scan are one thing: one song.
Scans  == [is : {"picture"}, as : {"scan"}, name : {"none"}]

\* Text on the clipboard: a chord sheet copied from a web page or a message.
ClipTexts == [is : TextKinds, as : {"clipText"}, name : {"none"}]

\* Made from songs the library already holds.  Combine songs and Pick from the Songbook read
\* nothing from outside the app.
Combined == [is : {"sections"}, as : {"combined"}, name : {"none"}]
Picked   == [is : {"songbookSong"}, as : {"picked"}, name : {"none"}]

Things == Typed \cup Clips \cup ClipTexts \cup Files \cup Photos \cup Scans \cup Combined \cup Picked

(***************************************************************************)
(* The doors, and what each lets through.                                  *)
(***************************************************************************)
TextDoors   == IF Detector = "today" THEN {"pasteRow", "typeRow"} ELSE {"write"}
PickerDoors == {"files", "photos", "camera"}

Lets(door) ==
    CASE door \in {"pasteRow", "typeRow", "write"} -> Typed
      [] door = "files"  -> Files
      [] door = "photos" -> Photos
      [] door = "camera" -> Scans

\* What one pick may hold: one thing, or up to MaxBatch files.
Batches(door) ==
    IF door = "files" /\ MaxBatch >= 2
    THEN {{a, b} : a \in Files, b \in Files}
    ELSE {{a} : a \in Lets(door)}

(***************************************************************************)
(* The readers.                                                            *)
(***************************************************************************)
\* The planned table: by what the thing is, and nothing else.
ByContent(t) ==
    CASE t.is \in {"brackets", "above", "both", "words", "pdfText", "wordOrRtf"} -> "chordText"
      [] t.is = "link"                       -> IF ReadsLinks THEN "page" ELSE "notASheet"
      [] t.is = "pdfSheet"                   -> "byPosition"
      [] t.is \in {"pdfPictures", "picture"} -> "offPicture"
      [] t.is = "other"                      -> "notASheet"
      [] t.is = "unopenable"                 -> "cannotOpen"
      [] t.is \in {"sections", "songbookSong"} -> "library"

\* As it was: the row picks the reader for text, the name picks it for a file.
ByDoorAndName(door, t) ==
    CASE door = "typeRow"  -> "bracketsOnly"          \* Type ChordPro reads [G] marks only
      [] door = "pasteRow" -> "chordText"             \* Paste chords and lyrics reads both
      [] door = "files"    -> IF t.name = "unknown" THEN "notASheet" ELSE ByContent(t)
      [] door \in {"combine", "songbook"} -> "library"
      [] OTHER             -> "offPicture"            \* Photos and the camera

Reader(door, t) == IF Detector = "today" THEN ByDoorAndName(door, t) ELSE ByContent(t)

\* What a reader makes of a thing.  `clear` is whether a picture, a web page, every page of a PDF
\* or every picture in a document could be read.  "partly": some of it could not, up to all of it.
Result(reader, t, clear) ==
    CASE reader = "notASheet"    -> "notASheet"
      [] reader = "cannotOpen"   -> "unreadable"
      [] reader = "library"      -> "song"
      [] reader = "chordText"    -> CASE t.is \in {"words", "link"} -> "noChords"
                                      [] t.is \in {"pdfText", "wordOrRtf"} /\ ~clear -> "partly"
                                      [] OTHER                     -> "song"
      [] reader = "bracketsOnly" -> CASE t.is = "brackets"        -> "song"
                                      [] t.is \in {"above", "both"} -> "chordsAsWords"
                                      [] OTHER                     -> "noChords"
      [] reader \in {"byPosition", "offPicture"} -> IF clear THEN "song" ELSE "partly"
      [] reader = "page"         -> IF clear THEN "song" ELSE "unreadable"

(***************************************************************************)
(* The flow.                                                               *)
(***************************************************************************)
VARIABLES
    sheet,      \* the Add song sheet: "closed", "open" or "picking" (a picker or the camera is up)
    door,       \* the door of the picker that is up
    target,     \* the Add to pick as it stands now
    editor,     \* the song editor for a new song: [state, door, target, id]
    run,        \* the one import run: [state, ids, target]
    brought     \* every thing brought so far: id -> its record

vars == <<sheet, door, target, editor, run, brought>>

NoEditor == [state |-> "closed", door |-> "none", target |-> "mine", id |-> 0]
NoRun    == [state |-> "idle", ids |-> {}, target |-> "mine"]

Ids      == DOMAIN brought
NextId   == Cardinality(Ids) + 1
Arrivals == Cardinality({brought[i].arrival : i \in Ids})

Record(t, d, tg, arrival) ==
    [thing |-> t, door |-> d, target |-> tg, arrival |-> arrival,
     reader |-> "none", result |-> "none", fate |-> "pending", offered |-> FALSE, savedTo |-> "none",
     tapped |-> FALSE]   \* whether the person tapped Save on it

Init ==
    /\ sheet = "closed" /\ door = "none" /\ target = "mine"
    /\ editor = NoEditor /\ run = NoRun
    /\ brought = <<>>

\* The plus.  As built it is off while a run is reading or its review is held or open.
OpenSheet(t) ==
    /\ sheet = "closed"
    /\ PlusWaits => run.state = "idle"
    /\ sheet' = "open" /\ target' = t
    /\ UNCHANGED <<door, editor, run, brought>>

PickTarget(t) ==
    /\ sheet = "open" /\ target' = t
    /\ UNCHANGED <<sheet, door, editor, run, brought>>

CloseSheet ==
    /\ sheet = "open" /\ sheet' = "closed"
    /\ UNCHANGED <<door, target, editor, run, brought>>

\* A text row opens the editor, which takes the Add to pick as it stands.
OpenEditor(d) ==
    /\ sheet = "open" /\ d \in TextDoors /\ editor.state = "closed"
    /\ sheet' = "closed"
    /\ editor' = [state |-> "empty", door |-> d, target |-> target, id |-> 0]
    /\ UNCHANGED <<door, target, run, brought>>

OpenPicker(d) ==
    /\ sheet = "open" /\ d \in PickerDoors
    /\ sheet' = "picking" /\ door' = d
    /\ UNCHANGED <<target, editor, run, brought>>

CancelPicker ==
    /\ sheet = "picking" /\ sheet' = "open" /\ door' = "none"
    /\ UNCHANGED <<target, editor, run, brought>>

\* The picker hands its things over.  A run that is going refuses a second one (ImportRun).
\* A refused batch that nobody is told about has vanished.
Bring(batch) ==
    /\ sheet = "picking" /\ Arrivals < MaxArrivals
    /\ batch \in Batches(door)
    /\ LET n     == Cardinality(batch)
           order == CHOOSE f \in [1..n -> batch] : \A a, b \in 1..n : a # b => f[a] # f[b]
           fresh == [i \in (NextId)..(NextId + n - 1) |->
                        Record(order[i - NextId + 1], door, target, Arrivals + 1)]
           refused == [i \in DOMAIN fresh |-> [fresh[i] EXCEPT !.fate = "vanished"]]
       IN  IF run.state = "idle"
           THEN /\ brought' = brought @@ fresh
                /\ run' = [state |-> "reading", ids |-> DOMAIN fresh, target |-> target]
           ELSE /\ brought' = brought @@ refused
                /\ run' = run
    /\ sheet' = "closed" /\ door' = "none"
    /\ UNCHANGED <<target, editor>>

\* Text is typed or pasted into the empty editor, and the chart shows what the reader made of it.
Write(t, clear) ==
    /\ sheet = "closed" /\ editor.state = "empty" /\ editor.door # "combine" /\ Arrivals < MaxArrivals
    /\ t \in Typed
    /\ LET r   == Reader(editor.door, t)
           rec == [Record(t, editor.door, editor.target, Arrivals + 1)
                      EXCEPT !.reader = r, !.result = Result(r, t, clear)]
       IN  /\ brought' = brought @@ (NextId :> rec)
           /\ editor' = [editor EXCEPT !.state = "holding", !.id = NextId]
    /\ UNCHANGED <<sheet, door, target, run>>

\* Planned only: a picture or a PDF pasted into the empty editor is read as an import,
\* and only while no run is going.
PasteClip(t) ==
    /\ Detector = "planned" /\ ~SheetPaste
    /\ sheet = "closed" /\ editor.state = "empty" /\ editor.door # "combine" /\ Arrivals < MaxArrivals
    /\ ClipWaits => run.state = "idle"
    /\ t \in Clips
    /\ brought' = brought @@ (NextId :> Record(t, editor.door, editor.target, Arrivals + 1))
    /\ run' = [state |-> "reading", ids |-> {NextId}, target |-> editor.target]
    /\ editor' = NoEditor
    /\ UNCHANGED <<sheet, door, target>>

\* Planned, with Paste in the sheet's Import menu: the clipboard is one more place a sheet
\* can be.  Copied text opens in a new editor, already read.  A copied picture or PDF is read
\* as an import.  The sheet is open, so with the plus waiting no run is going.
PasteFromSheet(t, clear) ==
    /\ Detector = "planned" /\ SheetPaste
    /\ sheet = "open" /\ Arrivals < MaxArrivals
    /\ t \in Clips \cup ClipTexts
    /\ IF t \in ClipTexts
       THEN /\ editor.state = "closed"
            /\ LET r   == Reader("clipboard", t)
                   rec == [Record(t, "clipboard", target, Arrivals + 1)
                              EXCEPT !.reader = r, !.result = Result(r, t, clear)]
               IN  /\ brought' = brought @@ (NextId :> rec)
                   /\ editor' = [state |-> "holding", door |-> "clipboard", target |-> target, id |-> NextId]
            /\ run' = run
       ELSE /\ LET rec == Record(t, "clipboard", target, Arrivals + 1)
               IN  IF run.state = "idle"
                   THEN /\ brought' = brought @@ (NextId :> rec)
                        /\ run' = [state |-> "reading", ids |-> {NextId}, target |-> target]
                   ELSE /\ brought' = brought @@ (NextId :> [rec EXCEPT !.fate = "vanished"])
                        /\ run' = run
            /\ editor' = editor
    /\ sheet' = "closed"
    /\ UNCHANGED <<door, target>>

\* By hand: the person changes what they typed or pasted, and the chart is read again.
Retype(k, clear) ==
    /\ sheet = "closed" /\ editor.state = "holding" /\ editor.door # "combine"
    /\ k \in TextKinds /\ k # brought[editor.id].thing.is
    /\ LET old == brought[editor.id]
           t   == [old.thing EXCEPT !.is = k]
           r   == Reader(old.door, t)
       IN  brought' = [brought EXCEPT ![editor.id].thing = t, ![editor.id].reader = r,
                                      ![editor.id].result = Result(r, t, clear)]
    /\ UNCHANGED <<sheet, door, target, editor, run>>

\* Combine songs: its page takes the place an editor would take, and its draft is the
\* person's work as typed text is.
OpenCombine ==
    /\ sheet = "open" /\ editor.state = "closed"
    /\ sheet' = "closed"
    /\ editor' = [state |-> "empty", door |-> "combine", target |-> target, id |-> 0]
    /\ UNCHANGED <<door, target, run, brought>>

PickSections ==
    /\ sheet = "closed" /\ editor.state = "empty" /\ editor.door = "combine" /\ Arrivals < MaxArrivals
    /\ LET t   == CHOOSE c \in Combined : TRUE
           rec == [Record(t, "combine", editor.target, Arrivals + 1)
                      EXCEPT !.reader = Reader("combine", t), !.result = "song"]
       IN  /\ brought' = brought @@ (NextId :> rec)
           /\ editor' = [editor EXCEPT !.state = "holding", !.id = NextId]
    /\ UNCHANGED <<sheet, door, target, run>>

\* Pick from the Songbook: its picker opens over the sheet and saves to the pick the sheet shows.
PickFromSongbook ==
    /\ sheet = "open" /\ Arrivals < MaxArrivals
    /\ LET t   == CHOOSE c \in Picked : TRUE
           rec == [Record(t, "songbook", target, Arrivals + 1)
                      EXCEPT !.reader = Reader("songbook", t), !.result = "song",
                             !.fate = "saved", !.savedTo = target, !.tapped = TRUE]
       IN  brought' = brought @@ (NextId :> rec)
    /\ sheet' = "closed"
    /\ UNCHANGED <<door, target, editor, run>>

\* Save in the editor.  The editor lets a chart with lines be saved, chords or not.
\* As it was, the editor saves to the pick taken when it opened, and Combine songs saves to the
\* pick as it stands at Save (store.add).  Planned: Combine takes its pick when it opens too.
EditorSave ==
    /\ sheet = "closed" /\ editor.state = "holding"
    /\ brought[editor.id].result \in {"song", "chordsAsWords", "noChords"}
    /\ brought' = [brought EXCEPT ![editor.id].fate = "saved", ![editor.id].tapped = TRUE,
                     ![editor.id].savedTo = IF editor.door = "combine" /\ Detector = "today" THEN target ELSE editor.target]
    /\ editor' = NoEditor
    /\ UNCHANGED <<sheet, door, target, run>>

EditorDiscard ==
    /\ sheet = "closed" /\ editor.state \in {"empty", "holding"}
    /\ brought' = IF editor.state = "holding"
                  THEN [brought EXCEPT ![editor.id].fate = "discarded"] ELSE brought
    /\ editor' = NoEditor
    /\ UNCHANGED <<sheet, door, target, run>>

\* The run reads one thing.
ReadOne(i, clear) ==
    /\ run.state = "reading" /\ i \in run.ids /\ brought[i].reader = "none"
    /\ LET t == brought[i].thing
           r == Reader(brought[i].door, t)
       IN  /\ brought' = [brought EXCEPT ![i].reader = r, ![i].result = Result(r, t, clear)]
    /\ UNCHANGED <<sheet, door, target, editor, run>>

\* What a read thing that is no song becomes when the read ends.  As it was, a folder leaves
\* out a file whose name it does not know and says nothing.  Planned: it is counted.
IsSong(rec) == rec.result = "song" \/ (~LeavesOutPartly /\ rec.result = "partly")

Settled(i) ==
    LET rec == brought[i]
    IN  IF IsSong(rec) THEN rec
        ELSE IF rec.thing.as = "inFolder" /\ rec.result = "notASheet"
             THEN [rec EXCEPT !.fate = IF Detector = "today" THEN "vanished" ELSE "counted"]
             ELSE [rec EXCEPT !.fate = "named"]

Songs(ids)      == {i \in ids : IsSong(brought[i])}
OffPicture(ids) == {i \in Songs(ids) : brought[i].reader = "offPicture"}

\* What a read that ends does with its songs: nothing, or the fault R13 forbids.
SavedUnasked(rec) == [rec EXCEPT !.fate = "saved", !.savedTo = run.target]

\* The read ends.  A review never arrives on top of typed work: it waits behind Review.
FinishRead ==
    /\ run.state = "reading" /\ \A i \in run.ids : brought[i].reader # "none"
    /\ LET waits == editor.state = "holding"
           next  == IF waits THEN "reviewReady"
                    ELSE IF OffPicture(run.ids) # {} THEN "checking" ELSE "reviewing"
       IN  /\ run' = [run EXCEPT !.state = next]
           /\ brought' = [i \in Ids |->
                 IF i \notin run.ids THEN brought[i]
                 ELSE LET s == IF WaitsForSave \/ i \notin Songs(run.ids) THEN Settled(i) ELSE SavedUnasked(Settled(i))
                      IN  IF next = "checking" /\ i \in OffPicture(run.ids)
                          THEN [s EXCEPT !.offered = TRUE] ELSE s]
           \* The review takes the Library's place: an editor with nothing typed gives way.
           /\ editor' = IF waits THEN editor ELSE NoEditor
    /\ UNCHANGED <<sheet, door, target>>

CancelRun ==
    /\ run.state = "reading"
    /\ brought' = [i \in Ids |-> IF i \in run.ids THEN [brought[i] EXCEPT !.fate = "discarded"] ELSE brought[i]]
    /\ run' = NoRun
    /\ UNCHANGED <<sheet, door, target, editor>>

\* Review is tapped on the held bar.  Songs read off pictures open on the check page first.
OpenReview ==
    /\ run.state = "reviewReady" /\ editor.state # "holding"
    /\ LET next == IF OffPicture(run.ids) # {} THEN "checking" ELSE "reviewing"
       IN  /\ run' = [run EXCEPT !.state = next]
           /\ brought' = [i \in Ids |->
                 IF next = "checking" /\ i \in OffPicture(run.ids)
                 THEN [brought[i] EXCEPT !.offered = TRUE] ELSE brought[i]]
    /\ editor' = NoEditor
    /\ UNCHANGED <<sheet, door, target>>

\* Not now on the held bar: the read songs are dropped by the person.
DismissReview ==
    /\ run.state = "reviewReady"
    /\ brought' = [i \in Ids |->
          IF i \in run.ids /\ brought[i].fate = "pending" THEN [brought[i] EXCEPT !.fate = "discarded"] ELSE brought[i]]
    /\ run' = NoRun
    /\ UNCHANGED <<sheet, door, target, editor>>

\* The check page: Looks right on the last song, or Skip to review.
CheckDone ==
    /\ run.state = "checking" /\ run' = [run EXCEPT !.state = "reviewing"]
    /\ UNCHANGED <<sheet, door, target, editor, brought>>

\* Save on the review: every song of the run goes where the person picked when it arrived.
ReviewSave ==
    /\ run.state = "reviewing"
    /\ brought' = [i \in Ids |->
          IF i \in Songs(run.ids) /\ brought[i].fate = "pending"
          THEN [brought[i] EXCEPT !.fate = "saved", !.savedTo = run.target, !.tapped = TRUE] ELSE brought[i]]
    /\ run' = NoRun
    /\ UNCHANGED <<sheet, door, target, editor>>

\* The review's page goes with songs unsaved: Back, or the server ended the sign-in.  The songs
\* wait again behind Review.  With nothing left to save the run is over.
ReviewBack ==
    /\ run.state \in {"checking", "reviewing"}
    /\ run' = IF \E i \in run.ids : brought[i].fate = "pending" THEN [run EXCEPT !.state = "reviewReady"] ELSE NoRun
    /\ UNCHANGED <<sheet, door, target, editor, brought>>

Dropped(ids) == [i \in Ids |->
    IF i \in ids /\ brought[i].fate = "pending" THEN [brought[i] EXCEPT !.fate = "discarded"] ELSE brought[i]]

\* Another page is asked for over the review, and the person answers Discard changes.
ReviewDiscard ==
    /\ run.state \in {"checking", "reviewing"}
    /\ brought' = Dropped(run.ids)
    /\ run' = NoRun
    /\ UNCHANGED <<sheet, door, target, editor>>

\* The person signs out or starts over, or somebody else signs in: nothing of theirs stays.
PersonLeaves ==
    /\ sheet' = "closed" /\ door' = "none"
    /\ brought' = Dropped(Ids)
    /\ editor' = NoEditor /\ run' = NoRun
    /\ UNCHANGED target

Next ==
    \/ \E t \in Targets : OpenSheet(t) \/ PickTarget(t)
    \/ CloseSheet \/ CancelPicker
    \/ \E d \in TextDoors : OpenEditor(d)
    \/ \E d \in PickerDoors : OpenPicker(d)
    \/ \E batch \in UNION {Batches(d) : d \in PickerDoors} : Bring(batch)
    \/ \E t \in Typed, clear \in BOOLEAN : Write(t, clear)
    \/ \E t \in Clips : PasteClip(t)
    \/ \E t \in Clips \cup ClipTexts, clear \in BOOLEAN : PasteFromSheet(t, clear)
    \/ \E k \in TextKinds, clear \in BOOLEAN : Retype(k, clear)
    \/ OpenCombine \/ PickSections \/ PickFromSongbook
    \/ EditorSave \/ EditorDiscard
    \/ \E i \in Ids, clear \in BOOLEAN : ReadOne(i, clear)
    \/ FinishRead \/ CancelRun \/ OpenReview \/ DismissReview \/ CheckDone \/ ReviewSave \/ ReviewBack
    \/ ReviewDiscard \/ PersonLeaves

\* The app's own steps are fair: a read that started goes on until it ends or is cancelled.
Fairness ==
    /\ WF_vars(\E i \in Ids, clear \in BOOLEAN : ReadOne(i, clear))
    /\ WF_vars(FinishRead)

Spec == Init /\ [][Next]_vars /\ Fairness

(***************************************************************************)
(* What must always hold.                                                  *)
(***************************************************************************)
TypeOK ==
    /\ sheet \in {"closed", "open", "picking"}
    /\ door \in PickerDoors \cup {"none"}
    /\ target \in Targets
    /\ editor.state \in {"closed", "empty", "holding"}
    /\ run.state \in {"idle", "reading", "reviewReady", "checking", "reviewing"}
    /\ \A i \in Ids : brought[i].fate \in {"pending", "saved", "named", "counted", "discarded", "vanished"}

\* 1. The same thing is read the same way, whichever door it came through and whatever it is called.
Read(i) == brought[i].reader # "none"
SameThingSameReading ==
    \A i, j \in Ids : (Read(i) /\ Read(j) /\ brought[i].thing.is = brought[j].thing.is)
                          => brought[i].reader = brought[j].reader

\* 2. A song is never saved with its chords read as words.
NoChordsLost ==
    \A i \in Ids : brought[i].fate = "saved" => brought[i].result # "chordsAsWords"

\* 3. Nothing a person brings vanishes: it is saved, named, counted or dropped by the person's own tap.
NothingVanishes ==
    \A i \in Ids : brought[i].fate # "vanished"

\* 4. With everything at rest, nothing is still waiting.
AtRest == sheet = "closed" /\ run.state = "idle" /\ editor.state = "closed"
NothingLeftWaiting ==
    AtRest => \A i \in Ids : brought[i].fate # "pending"

\* 5. A song read off a picture is saved only after its check page was offered.
PicturesCheckedFirst ==
    \A i \in Ids : (brought[i].fate = "saved" /\ brought[i].reader = "offPicture") => brought[i].offered

\* 6. A song goes where Add to stood when its thing arrived, whatever is picked afterwards.
GoesWherePicked ==
    \A i \in Ids : brought[i].fate = "saved" => brought[i].savedTo = brought[i].target

\* 7. Typed work is never taken away by the app: what the editor holds leaves it only by
\*    the person's own Save or Discard, or with the person, so a finished import waits behind Review.
TypedWorkIsKept ==
    \A i \in Ids : (brought[i].thing.as \in {"typed", "clipText", "combined"} /\ brought[i].fate = "pending")
                        => (editor.state = "holding" /\ editor.id = i)

\* A guard on the table of kinds: what holds no song is never saved as one, and a file, photo
\* or scan is saved only as a song with its chords.
OnlySheetsBecomeSongs ==
    \A i \in Ids : brought[i].fate = "saved" =>
        /\ brought[i].thing.is \notin NotSheets
        /\ brought[i].result \in {"song", "chordsAsWords", "noChords"}
        /\ brought[i].thing.as \notin {"typed", "clipText"} => brought[i].result = "song"

\* R13. Nothing a person brings to Add song is saved before they tap Save.
R13 ==
    \A i \in Ids : brought[i].fate = "saved" => brought[i].tapped

\* R14. A file the app could not read fully is never saved with chords missing.  A photo, a scan
\* and a pasted picture or PDF are read as files are.
R14 ==
    \A i \in Ids :
        (brought[i].thing.as \in {"file", "inFolder", "photo", "scan", "clip"} /\ brought[i].fate = "saved")
            => brought[i].result = "song"

(***************************************************************************)
(* What must come to pass.                                                 *)
(***************************************************************************)
\* A read that started ends: in a review, a check, a held review, or the person's cancel.
ReadingEnds == (run.state = "reading") ~> (run.state # "reading")

=============================================================================
