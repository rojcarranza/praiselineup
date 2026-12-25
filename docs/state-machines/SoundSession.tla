--------------------------- MODULE SoundSession ---------------------------
(***************************************************************************)
(* The click, the pad and the tuner's microphone on the phone's one audio  *)
(* session, as screens open and close and calls come and go.               *)
(*                                                                         *)
(* The rules, in plain words (docs/TECH-SPEC.md, the click and the pad     *)
(* share the audio session):                                               *)
(*                                                                         *)
(*   SessionFits       The session is held for playing while a sound       *)
(*                     plays and for recording while the microphone is     *)
(*                     open, and is let go only when the last is done.     *)
(*   CarriesOnIfAsked  A sound a call stopped carries on by itself only    *)
(*                     when iOS offers it.                                 *)
(*   MicrophoneOnPage  The tuner's microphone is open only while its page  *)
(*                     shows, and never during a call.                     *)
(*   TunerComesBack    A tuner whose microphone a call closed listens      *)
(*                     again when the call ends, if its page still shows.  *)
(*                                                                         *)
(* It covers PlaybackSession, AudioRun, ListenPhase, ClickState, and what  *)
(* MetronomeEngine, PadEngine, Tuner, ToolsScreen and StageView do with    *)
(* them.                                                                   *)
(*                                                                         *)
(* Left out: the tuner's played note, the key finder, a streamed           *)
(* recording, a route change; and the microphone refused by the person or  *)
(* opened during a call, which reads No microphone until its page is left  *)
(* and shown again (docs/TECH-SPEC.md says so).                            *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    MaxTaps, MaxCalls, MaxPages,
    LetsGoLast,    \* TRUE: the session goes only when nobody holds it (as built)
    AsksOffer,     \* TRUE: a stopped sound carries on only on iOS's offer (as built)
    HearsLeave     \* TRUE: leaving the page during the microphone question ends the listen (as built)

VARIABLES
    page,       \* what shows: "metronome" and "tuner" in Tools, "stage" over either
    under,      \* the Tools page under stage mode
    click,      \* AudioRun of the click: "stopped", "running", "suspended" or "failed"
    owner,      \* who started the click
    pad,        \* AudioRun of the pad
    mic,        \* ListenPhase of the tuner: "off", "asking", "listening", "suspended" or "unavailable"
    holders, listeners,
    session,    \* what the phone's session is set to: "none", "playing" or "recording"
    call,       \* iOS holds the audio
    taps, calls, pages,
    unasked     \* only a rule reads it: a suspended sound started again with no offer and no tap

vars == <<page, under, click, owner, pad, mic, holders, listeners, session, call, taps, calls, pages, unasked>>

Init ==
    /\ page = "metronome" /\ under = "metronome"
    /\ click = "stopped" /\ owner = "none" /\ pad = "stopped" /\ mic = "off"
    /\ holders = {} /\ listeners = {} /\ session = "none" /\ call = FALSE
    /\ taps = 0 /\ calls = 0 /\ pages = 0 /\ unasked = FALSE

\* What the session is once these hold it.  With LetsGoLast off, the first to finish lets it go.
Fit(h, l) ==
    IF ~LetsGoLast /\ (Cardinality(h) < Cardinality(holders) \/ Cardinality(l) < Cardinality(listeners)) THEN "none"
    ELSE IF l # {} THEN "recording" ELSE IF h # {} THEN "playing" ELSE "none"

Set(h, l) == holders' = h /\ listeners' = l /\ session' = Fit(h, l)

(***************************************************************************)
(* Taps and pages.                                                         *)
(***************************************************************************)
ClickOn == click \in {"running", "suspended"}

\* A start during a call fails, and the session is given back.
TapClick ==
    /\ page # "tuner" /\ taps < MaxTaps /\ taps' = taps + 1
    /\ IF click = "running" THEN click' = "stopped" /\ owner' = "none" /\ Set(holders \ {"click"}, listeners)
       ELSE IF call THEN click' = "failed" /\ owner' = "none" /\ Set(holders \ {"click"}, listeners)
       ELSE click' = "running" /\ owner' = page /\ Set(holders \cup {"click"}, listeners)
    /\ UNCHANGED <<page, under, pad, mic, call, calls, pages, unasked>>

TapPad ==
    /\ page = "stage" /\ taps < MaxTaps /\ taps' = taps + 1
    /\ IF pad \in {"running", "suspended"} THEN pad' = "stopped" /\ Set(holders \ {"pad"}, listeners)
       ELSE IF call THEN pad' = "failed" /\ Set(holders \ {"pad"}, listeners)
       ELSE pad' = "running" /\ Set(holders \cup {"pad"}, listeners)
    /\ UNCHANGED <<page, under, click, owner, mic, call, calls, pages, unasked>>

\* The next song: a pad a call stopped comes back with it, once iOS lets the engine start.
NextSong ==
    /\ page = "stage" /\ taps < MaxTaps /\ taps' = taps + 1
    /\ pad' = IF pad = "suspended" /\ ~call THEN "running" ELSE pad
    /\ UNCHANGED <<page, under, click, owner, mic, holders, listeners, session, call, calls, pages, unasked>>

\* The tuner opens: any click stops, and the microphone is asked for.
ShowTuner ==
    /\ page = "metronome" /\ pages < MaxPages /\ pages' = pages + 1
    /\ page' = "tuner" /\ click' = "stopped" /\ owner' = "none" /\ mic' = "asking"
    /\ Set(holders \ {"click"}, listeners)
    /\ UNCHANGED <<under, pad, call, taps, calls, unasked>>

LeaveTuner ==
    /\ page = "tuner" /\ pages < MaxPages /\ pages' = pages + 1
    /\ page' = "metronome" /\ mic' = IF mic = "asking" /\ ~HearsLeave THEN mic ELSE "off"
    /\ Set(holders, listeners \ {"tuner"})
    /\ UNCHANGED <<under, click, owner, pad, call, taps, calls, unasked>>

\* Stage mode covers Tools: the tuner's page no longer shows, and a click another screen started stops.
OpenStage ==
    /\ page # "stage" /\ pages < MaxPages /\ pages' = pages + 1
    /\ page' = "stage" /\ under' = page /\ mic' = IF mic = "asking" /\ ~HearsLeave THEN mic ELSE "off"
    /\ IF ClickOn /\ owner # "stage" THEN click' = "stopped" /\ owner' = "none" ELSE UNCHANGED <<click, owner>>
    /\ Set(IF ClickOn /\ owner # "stage" THEN holders \ {"click"} ELSE holders, listeners \ {"tuner"})
    /\ UNCHANGED <<pad, call, taps, calls, unasked>>

CloseStage ==
    /\ page = "stage" /\ pages < MaxPages /\ pages' = pages + 1
    /\ page' = under /\ pad' = "stopped" /\ click' = "stopped" /\ owner' = "none"
    /\ mic' = IF under = "tuner" THEN "asking" ELSE mic
    /\ Set(holders \ {"click", "pad"}, listeners)
    /\ UNCHANGED <<under, call, taps, calls, unasked>>

\* The microphone question is answered yes, at once after the first time.
Granted ==
    /\ mic = "asking"
    /\ IF call THEN mic' = "unavailable" /\ Set(holders, listeners \ {"tuner"})
       ELSE mic' = "listening" /\ Set(holders, listeners \cup {"tuner"})
    /\ UNCHANGED <<page, under, click, owner, pad, call, taps, calls, pages, unasked>>

(***************************************************************************)
(* iOS.  Only a sound or a microphone that holds the session is told.      *)
(***************************************************************************)
CallBegins ==
    /\ ~call /\ calls < MaxCalls /\ calls' = calls + 1 /\ call' = TRUE
    /\ click' = IF click = "running" THEN "suspended" ELSE click
    /\ pad' = IF pad = "running" THEN "suspended" ELSE pad
    \* A microphone that is opening again after a call still hears the next one.
    /\ mic' = IF mic = "listening" \/ (mic = "asking" /\ "tuner" \in listeners) THEN "suspended" ELSE mic
    /\ UNCHANGED <<page, under, owner, holders, listeners, session, taps, pages, unasked>>

CallEnds(offer) ==
    /\ call /\ call' = FALSE
    /\ LET on == offer \/ ~AsksOffer IN
       /\ click' = IF click = "suspended" THEN (IF on THEN "running" ELSE "stopped") ELSE click
       /\ owner' = IF click = "suspended" /\ ~on THEN "none" ELSE owner
       /\ pad' = IF pad = "suspended" /\ on THEN "running" ELSE pad
       /\ unasked' = (unasked \/ (~offer /\ on /\ (click = "suspended" \/ pad = "suspended")))
       /\ Set(IF click = "suspended" /\ ~on THEN holders \ {"click"} ELSE holders, listeners)
    /\ mic' = IF mic = "suspended" THEN "asking" ELSE mic
    /\ UNCHANGED <<page, under, taps, calls, pages>>

Next ==
    \/ TapClick \/ TapPad \/ NextSong \/ ShowTuner \/ LeaveTuner \/ OpenStage \/ CloseStage \/ Granted
    \/ CallBegins \/ \E offer \in BOOLEAN : CallEnds(offer)

Fair == WF_vars(Granted) /\ WF_vars(\E offer \in BOOLEAN : CallEnds(offer))

Spec == Init /\ [][Next]_vars /\ Fair

SpecNoEnd == Init /\ [][Next]_vars

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
TypeOK == holders \subseteq {"click", "pad"} /\ listeners \subseteq {"tuner"} /\ session \in {"none", "playing", "recording"}

SessionFits ==
    /\ click = "running" \/ pad = "running" => session = "playing"
    /\ mic = "listening" => session = "recording"
    /\ click \in {"stopped", "failed"} /\ pad \in {"stopped", "failed"} /\ mic \in {"off", "asking", "unavailable"} /\ ~call
           => session = IF listeners = {} THEN "none" ELSE "recording"

CarriesOnIfAsked == ~unasked

MicrophoneOnPage == mic = "listening" => page = "tuner" /\ ~call

TunerComesBack == [](mic = "suspended" => <>(mic = "listening" \/ page # "tuner"))

(***************************************************************************)
(* The good outcome can happen: the click and the pad carry on after a     *)
(* call, and the tuner listens after stage mode closed.                    *)
(***************************************************************************)
NotAllBack == ~(calls = 1 /\ ~call /\ click = "running" /\ pad = "running" /\ taps = 2)
=============================================================================
