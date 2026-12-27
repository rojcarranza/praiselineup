--------------------------- MODULE SoundSession ---------------------------
(***************************************************************************)
(* The click, the pad and the tuner's microphone on the phone's one audio  *)
(* session, as screens open and close, the app goes behind another one     *)
(* and calls come and go.                                                  *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md section 6.6 rule 12, and         *)
(* docs/TECH-SPEC.md, the click and the pad share the audio session):      *)
(*                                                                         *)
(*   R12               The tuner's microphone is open only while its page  *)
(*                     shows, and never during a call.  The page does not  *)
(*                     show while stage mode covers it or the app is       *)
(*                     behind another one or the lock screen.              *)
(*   SessionFits       The session is held for playing while a sound       *)
(*                     plays and for recording while the microphone is     *)
(*                     open, and is let go only when the last is done.     *)
(*   CarriesOnIfAsked  A sound a call stopped carries on by itself only    *)
(*                     when iOS offers it.                                 *)
(*   TunerComesBack    A tuner whose microphone a call closed listens      *)
(*                     again when the call ends, if its page still shows.  *)
(*                                                                         *)
(* It covers PlaybackSession, AudioRun, ListenPhase, ClickState, and what  *)
(* MetronomeEngine, PadEngine, Tuner, ToolsScreen and StageView do with    *)
(* them.  proofs/cases/R12.sh plays R12's broken orders on the app's own   *)
(* tuner and audio session.                                                *)
(*                                                                         *)
(* It takes from iOS that no microphone opens during a call.               *)
(*                                                                         *)
(* Left out: a note played while a call has the audio, the key finder, a   *)
(* streamed recording, a route change; and the microphone refused by the   *)
(* person or opened during a call, which reads No microphone until its     *)
(* page is left and shown again (docs/TECH-SPEC.md says so).               *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    MaxTaps, MaxCalls, MaxPages,
    LetsGoLast,    \* TRUE: the session goes only when nobody holds it (as built)
    AsksOffer,     \* TRUE: a stopped sound carries on only on iOS's offer (as built)
    HearsLeave,    \* TRUE: leaving the page during the microphone question ends the listen (as built)
    WantsAtOnce,   \* TRUE: the tuner is asking from the moment its page shows (as built); FALSE: from when a waiting task runs
    ClosesBehind   \* TRUE: the microphone closes when the app goes behind another one (as built)

VARIABLES
    page,       \* what shows: "metronome" and "tuner" in Tools, "stage" over either
    front,      \* the app is in front, not behind another one or the lock screen
    waiting,    \* a start of the tuner waits for its task to run; only with WantsAtOnce off
    under,      \* the Tools page under stage mode
    click,      \* AudioRun of the click: "stopped", "running", "suspended" or "failed"
    owner,      \* who started the click
    pad,        \* AudioRun of the pad
    mic,        \* ListenPhase of the tuner: "off", "asking", "listening", "note" (closed while
                \* Hear the note plays), "suspended" or "unavailable"
    holders, listeners,
    session,    \* what the phone's session is set to: "none", "playing" or "recording"
    call,       \* iOS holds the audio
    taps, calls, pages,
    unasked     \* only a rule reads it: a suspended sound started again with no offer and no tap

vars == <<page, front, waiting, under, click, owner, pad, mic, holders, listeners, session, call, taps, calls, pages, unasked>>

Init ==
    /\ page = "metronome" /\ under = "metronome" /\ front = TRUE /\ waiting = FALSE
    /\ click = "stopped" /\ owner = "none" /\ pad = "stopped" /\ mic = "off"
    /\ holders = {} /\ listeners = {} /\ session = "none" /\ call = FALSE
    /\ taps = 0 /\ calls = 0 /\ pages = 0 /\ unasked = FALSE

\* What the session is once these hold it.  With LetsGoLast off, the first to finish lets it go.
Fit(h, l) ==
    IF ~LetsGoLast /\ (Cardinality(h) < Cardinality(holders) \/ Cardinality(l) < Cardinality(listeners)) THEN "none"
    ELSE IF l # {} THEN "recording" ELSE IF h # {} THEN "playing" ELSE "none"

Set(h, l) == holders' = h /\ listeners' = l /\ session' = Fit(h, l)

Tuner == {"tuner"}

(***************************************************************************)
(* Taps and pages.                                                         *)
(***************************************************************************)
ClickOn == click \in {"running", "suspended"}

\* A start during a call fails, and the session is given back.
TapClick ==
    /\ front /\ page # "tuner" /\ taps < MaxTaps /\ taps' = taps + 1
    /\ IF click = "running" THEN click' = "stopped" /\ owner' = "none" /\ Set(holders \ {"click"}, listeners)
       ELSE IF call THEN click' = "failed" /\ owner' = "none" /\ Set(holders \ {"click"}, listeners)
       ELSE click' = "running" /\ owner' = page /\ Set(holders \cup {"click"}, listeners)
    /\ UNCHANGED <<page, front, waiting, under, pad, mic, call, calls, pages, unasked>>

TapPad ==
    /\ front /\ page = "stage" /\ taps < MaxTaps /\ taps' = taps + 1
    /\ IF pad \in {"running", "suspended"} THEN pad' = "stopped" /\ Set(holders \ {"pad"}, listeners)
       ELSE IF call THEN pad' = "failed" /\ Set(holders \ {"pad"}, listeners)
       ELSE pad' = "running" /\ Set(holders \cup {"pad"}, listeners)
    /\ UNCHANGED <<page, front, waiting, under, click, owner, mic, call, calls, pages, unasked>>

\* The next song: a pad a call stopped comes back with it, once iOS lets the engine start.
NextSong ==
    /\ front /\ page = "stage" /\ taps < MaxTaps /\ taps' = taps + 1
    /\ pad' = IF pad = "suspended" /\ ~call THEN "running" ELSE pad
    /\ UNCHANGED <<page, front, waiting, under, click, owner, mic, holders, listeners, session, call, calls, pages, unasked>>

\* The tuner's page shows: the microphone is asked for, at once or when the waiting task runs.
Want == IF WantsAtOnce THEN mic' = "asking" /\ waiting' = FALSE ELSE mic' = "off" /\ waiting' = TRUE

Unwant == mic' = IF mic = "asking" /\ ~HearsLeave THEN mic ELSE "off"

\* The tuner opens, and any click stops.
ShowTuner ==
    /\ front /\ page = "metronome" /\ pages < MaxPages /\ pages' = pages + 1
    /\ page' = "tuner" /\ click' = "stopped" /\ owner' = "none" /\ Want
    /\ Set(holders \ {"click"}, listeners)
    /\ UNCHANGED <<front, under, pad, call, taps, calls, unasked>>

LeaveTuner ==
    /\ front /\ page = "tuner" /\ pages < MaxPages /\ pages' = pages + 1
    /\ page' = "metronome" /\ Unwant
    /\ Set(holders \ Tuner, listeners \ Tuner)
    /\ UNCHANGED <<front, waiting, under, click, owner, pad, call, taps, calls, unasked>>

\* Stage mode covers Tools: the tuner's page no longer shows, and a click another screen started stops.
OpenStage ==
    /\ front /\ page # "stage" /\ pages < MaxPages /\ pages' = pages + 1
    /\ page' = "stage" /\ under' = page /\ Unwant
    /\ IF ClickOn /\ owner # "stage" THEN click' = "stopped" /\ owner' = "none" ELSE UNCHANGED <<click, owner>>
    /\ Set((IF ClickOn /\ owner # "stage" THEN holders \ {"click"} ELSE holders) \ Tuner, listeners \ Tuner)
    /\ UNCHANGED <<front, waiting, pad, call, taps, calls, unasked>>

CloseStage ==
    /\ front /\ page = "stage" /\ pages < MaxPages /\ pages' = pages + 1
    /\ page' = under /\ pad' = "stopped" /\ click' = "stopped" /\ owner' = "none"
    /\ IF under = "tuner" THEN Want ELSE UNCHANGED <<mic, waiting>>
    /\ Set(holders \ {"click", "pad"}, listeners)
    /\ UNCHANGED <<front, under, call, taps, calls, unasked>>

\* The waiting task runs, whatever page shows by then.
StartRuns ==
    /\ waiting /\ waiting' = FALSE
    /\ mic' = IF mic \in {"off", "suspended", "unavailable"} THEN "asking" ELSE mic
    /\ UNCHANGED <<page, front, under, click, owner, pad, holders, listeners, session, call, taps, calls, pages, unasked>>

\* The app goes behind another one or the lock screen and keeps running, since it may play sound there.  A tuner a call stopped has closed
\* its microphone already, and goes on waiting for iOS.
GoesBehind ==
    /\ front /\ pages < MaxPages /\ pages' = pages + 1 /\ front' = FALSE
    /\ IF ClosesBehind /\ mic # "suspended" THEN mic' = "off" /\ Set(holders \ Tuner, listeners \ Tuner)
       ELSE UNCHANGED <<mic, holders, listeners, session>>
    /\ UNCHANGED <<page, waiting, under, click, owner, pad, call, taps, calls, unasked>>

ComesInFront ==
    /\ ~front /\ front' = TRUE
    /\ mic' = IF ClosesBehind /\ page = "tuner" /\ mic = "off" THEN "asking" ELSE mic
    /\ UNCHANGED <<page, waiting, under, click, owner, pad, holders, listeners, session, call, taps, calls, pages, unasked>>

\* Hear the note: the microphone is closed while it sounds and opens again when it ends.
PlayNote ==
    /\ front /\ page = "tuner" /\ mic = "listening" /\ taps < MaxTaps /\ taps' = taps + 1
    /\ mic' = "note" /\ Set(holders \cup Tuner, listeners \ Tuner)
    /\ UNCHANGED <<page, front, waiting, under, click, owner, pad, call, calls, pages, unasked>>

NoteEnds ==
    /\ mic = "note" /\ mic' = "listening" /\ Set(holders \ Tuner, listeners \cup Tuner)
    /\ UNCHANGED <<page, front, waiting, under, click, owner, pad, call, taps, calls, pages, unasked>>

\* The microphone question is answered yes, at once after the first time.
Granted ==
    /\ mic = "asking"
    /\ IF call THEN mic' = "unavailable" /\ Set(holders \ Tuner, listeners \ Tuner)
       ELSE mic' = "listening" /\ Set(holders \ Tuner, listeners \cup Tuner)
    /\ UNCHANGED <<page, front, waiting, under, click, owner, pad, call, taps, calls, pages, unasked>>

(***************************************************************************)
(* iOS.  Only a sound or a microphone that holds the session is told.      *)
(***************************************************************************)
CallBegins ==
    /\ ~call /\ calls < MaxCalls /\ calls' = calls + 1 /\ call' = TRUE
    /\ click' = IF click = "running" THEN "suspended" ELSE click
    /\ pad' = IF pad = "running" THEN "suspended" ELSE pad
    \* A microphone that is opening again after a call still hears the next one.
    /\ mic' = IF mic \in {"listening", "note"} \/ (mic = "asking" /\ "tuner" \in listeners \cup holders) THEN "suspended" ELSE mic
    /\ UNCHANGED <<page, front, waiting, under, owner, holders, listeners, session, taps, pages, unasked>>

CallEnds(offer) ==
    /\ call /\ call' = FALSE
    /\ LET on == offer \/ ~AsksOffer
           sounds == IF click = "suspended" /\ ~on THEN holders \ {"click"} ELSE holders
           \* Behind another app the tuner lets the session go, and asks again when the app comes back.
           letsGo == mic = "suspended" /\ ClosesBehind /\ ~front
       IN
       /\ click' = IF click = "suspended" THEN (IF on THEN "running" ELSE "stopped") ELSE click
       /\ owner' = IF click = "suspended" /\ ~on THEN "none" ELSE owner
       /\ pad' = IF pad = "suspended" /\ on THEN "running" ELSE pad
       /\ unasked' = (unasked \/ (~offer /\ on /\ (click = "suspended" \/ pad = "suspended")))
       /\ mic' = IF letsGo THEN "off" ELSE IF mic = "suspended" THEN "asking" ELSE mic
       /\ IF letsGo THEN Set(sounds \ Tuner, listeners \ Tuner) ELSE Set(sounds, listeners)
    /\ UNCHANGED <<page, front, waiting, under, taps, calls, pages>>

Next ==
    \/ TapClick \/ TapPad \/ NextSong \/ ShowTuner \/ LeaveTuner \/ OpenStage \/ CloseStage \/ StartRuns \/ Granted
    \/ GoesBehind \/ ComesInFront \/ PlayNote \/ NoteEnds
    \/ CallBegins \/ \E offer \in BOOLEAN : CallEnds(offer)

Fair == WF_vars(Granted) /\ WF_vars(\E offer \in BOOLEAN : CallEnds(offer))

Spec == Init /\ [][Next]_vars /\ Fair

SpecNoEnd == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK == holders \subseteq {"click", "pad", "tuner"} /\ listeners \subseteq Tuner /\ session \in {"none", "playing", "recording"}

SessionFits ==
    /\ click = "running" \/ pad = "running" \/ mic = "note" => session = "playing"
    /\ mic = "listening" => session = "recording"
    /\ click \in {"stopped", "failed"} /\ pad \in {"stopped", "failed"} /\ mic \in {"off", "asking", "unavailable"} /\ ~call
           => session = IF listeners # {} THEN "recording" ELSE IF "tuner" \in holders THEN "playing" ELSE "none"
    /\ click \in {"stopped", "failed"} /\ pad \in {"stopped", "failed"} /\ mic \in {"off", "unavailable"} => session = "none"

CarriesOnIfAsked == ~unasked

R12 == mic = "listening" => page = "tuner" /\ front /\ ~call

TunerComesBack == [](mic = "suspended" => <>(mic = "listening" \/ page # "tuner" \/ ~front))

(***************************************************************************)
(* The good outcome can happen: the click and the pad carry on after a     *)
(* call, and the tuner listens again once the app is back in front.        *)
(***************************************************************************)
NotBackInFront == ~(pages = 2 /\ page = "tuner" /\ front /\ mic = "listening")

NotAllBack == ~(calls = 1 /\ ~call /\ click = "running" /\ pad = "running" /\ taps = 2)
=============================================================================
