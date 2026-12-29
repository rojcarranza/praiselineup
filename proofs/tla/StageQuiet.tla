----------------------------- MODULE StageQuiet -----------------------------
(***************************************************************************)
(* One phone in stage mode, and everything of the app's own that could     *)
(* show or sound over the chart: a push, a practice reminder, the question *)
(* "your version or theirs", and a sound a page left on.                   *)
(*                                                                         *)
(* The rules, in plain words (docs/ARCHITECTURE.md, "Rules to prove", and  *)
(* docs/PRD.md 6.6, rule 15):                                              *)
(*                                                                         *)
(*   R26                  The app never shows a notification, pop-up or    *)
(*                        sound of its own in stage mode: while a set      *)
(*                        plays with the app in front, no banner, no alert *)
(*                        and no sound the person did not ask for there.   *)
(*                        A set plays until the person ends it, so an      *)
(*                        alert that closes it breaks the rule too.        *)
(*   AskedAfterwards      The question a set held back is asked once the   *)
(*                        set is over: R26 is not kept by dropping it.     *)
(*                                                                         *)
(* It covers PushModel.present (ios/PraiseLineup/Notifications),           *)
(* PracticeReminder.plan (the same folder), SongConflictAlert              *)
(* (ios/PraiseLineup/Sync), StageRunHost (ios/PraiseLineup/App) and what   *)
(* StageView quiets as it opens (ios/PraiseLineup/Screens/Stage).          *)
(*                                                                         *)
(* A sound the person starts there, the click, the pad or a recording, is  *)
(* theirs and not the app's own.                                           *)
(*                                                                         *)
(* Left out: the app behind another one during a set, where the system     *)
(* shows a push without asking the app; what the system or another app     *)
(* shows; and the pages under a set, whose own alerts come only from a tap *)
(* on them.                                                                *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS
    MaxPushes,      \* how many pushes arrive
    MaxConflicts,   \* how many times a save meets a teammate's newer version
    MaxSets,        \* how many sets are played
    HoldsPushes,    \* TRUE: a push shows nothing while a set plays (as built)
    HoldsQuestion,  \* TRUE: the question waits until the set is over (as built); FALSE: it closes the set and shows in its place
    AsksAgain,      \* TRUE: a question that a starting set put away is asked again after it (as built); FALSE: it is not
    PlansAround,    \* TRUE: today's reminder is not planned while a set plays (as built)
    QuietsPage      \* TRUE: a set that starts stops the click and the recording a page left on (as built)

VARIABLES
    stage,      \* "closed", "playing", or "taken": the app closed a set the person had not ended
    question,   \* a save waits for "your version or theirs"
    asks,       \* the alert with the question is on the screen
    putAway,    \* a set that started took the question off the screen
    unsent,     \* a save of a song a teammate changed waits to be sent
    banner,     \* "none", "push" or "reminder": what the app let show last, until it goes
    planned,    \* the reminders the system holds: "today" and "tomorrow"
    midnight,   \* the day turned
    sound,      \* "none", "page" (a page left it on) or "asked" (tapped in stage mode)
    pushes, conflicts, sets

vars == <<stage, question, asks, putAway, unsent, banner, planned, midnight, sound, pushes, conflicts, sets>>

Init ==
    /\ stage = "closed" /\ question = FALSE /\ asks = FALSE /\ putAway = FALSE /\ unsent = FALSE
    /\ banner = "none" /\ planned = {"today", "tomorrow"} /\ midnight = FALSE /\ sound = "none"
    /\ pushes = 0 /\ conflicts = 0 /\ sets = 0

Playing == stage = "playing"

\* A tap, Siri or a widget starts a set, so it can start over a question that shows, which iOS then takes off the screen.
StartSet ==
    /\ ~Playing /\ sets < MaxSets
    /\ stage' = "playing" /\ sets' = sets + 1
    /\ asks' = FALSE /\ putAway' = (putAway \/ asks)
    /\ planned' = IF PlansAround THEN planned \ {"today"} ELSE planned
    /\ sound' = IF QuietsPage THEN "none" ELSE sound
    \* A banner that shows as the set starts was not shown in stage mode, and goes by itself.
    /\ banner' = "none"
    /\ UNCHANGED <<question, unsent, midnight, pushes, conflicts>>

EndSet ==
    /\ Playing /\ stage' = "closed"
    \* The day's reminder is planned again when its time has not passed.
    /\ planned' = IF midnight THEN planned ELSE planned \cup {"today"}
    /\ sound' = "none"
    /\ UNCHANGED <<question, asks, putAway, unsent, banner, midnight, pushes, conflicts, sets>>

Show(what) == banner' = IF Playing /\ HoldsPushes THEN "none" ELSE what

PushArrives ==
    /\ pushes < MaxPushes /\ pushes' = pushes + 1
    /\ Show("push")
    /\ UNCHANGED <<stage, question, asks, putAway, unsent, planned, midnight, sound, conflicts, sets>>

ReminderComes(day) ==
    /\ day \in planned /\ (day = "tomorrow") = midnight
    /\ planned' = planned \ {day}
    /\ Show("reminder")
    /\ UNCHANGED <<stage, question, asks, putAway, unsent, midnight, sound, pushes, conflicts, sets>>

BannerGoes ==
    /\ banner # "none" /\ banner' = "none"
    /\ UNCHANGED <<stage, question, asks, putAway, unsent, planned, midnight, sound, pushes, conflicts, sets>>

DayTurns ==
    /\ ~midnight /\ midnight' = TRUE /\ planned' = planned \ {"today"}
    /\ UNCHANGED <<stage, question, asks, putAway, unsent, banner, sound, pushes, conflicts, sets>>

\* The person saves a song with no connection; a teammate saves the same song.
SavesSong ==
    /\ ~Playing /\ ~asks /\ ~unsent /\ ~question /\ conflicts < MaxConflicts
    /\ unsent' = TRUE /\ conflicts' = conflicts + 1
    /\ UNCHANGED <<stage, question, asks, putAway, banner, planned, midnight, sound, pushes, sets>>

\* A round sends the save, also during a set, and the server answers with the teammate's version.
RoundSends ==
    /\ unsent /\ unsent' = FALSE /\ question' = TRUE
    /\ UNCHANGED <<stage, asks, putAway, banner, planned, midnight, sound, pushes, conflicts, sets>>

QuestionShows ==
    /\ question /\ ~asks /\ ~(Playing /\ HoldsQuestion) /\ (putAway => AsksAgain)
    /\ asks' = TRUE /\ putAway' = FALSE
    \* The screen has room for the set or the alert, never both, and iOS lets the alert win.
    /\ stage' = IF Playing THEN "taken" ELSE stage
    /\ sound' = IF Playing THEN "none" ELSE sound
    /\ planned' = IF Playing /\ ~midnight THEN planned \cup {"today"} ELSE planned
    /\ UNCHANGED <<question, unsent, banner, midnight, pushes, conflicts, sets>>

PersonAnswers ==
    /\ asks /\ asks' = FALSE /\ question' = FALSE
    /\ stage' = "closed"
    /\ UNCHANGED <<putAway, unsent, banner, planned, midnight, sound, pushes, conflicts, sets>>

\* The click of Tools or a song page, or a recording there.
PageSounds ==
    /\ ~Playing /\ sound = "none" /\ sound' = "page"
    /\ UNCHANGED <<stage, question, asks, putAway, unsent, banner, planned, midnight, pushes, conflicts, sets>>

TapsSound ==
    /\ Playing /\ sound' = IF sound = "asked" THEN "none" ELSE "asked"
    /\ UNCHANGED <<stage, question, asks, putAway, unsent, banner, planned, midnight, pushes, conflicts, sets>>

Next ==
    \/ StartSet \/ EndSet \/ PushArrives \/ BannerGoes \/ DayTurns \/ SavesSong \/ RoundSends
    \/ QuestionShows \/ PersonAnswers \/ PageSounds \/ TapsSound
    \/ \E day \in {"today", "tomorrow"} : ReminderComes(day)

Spec == Init /\ [][Next]_vars /\ WF_vars(EndSet) /\ WF_vars(QuestionShows)

(***************************************************************************)
(* The rules.                                                              *)
(***************************************************************************)
R26 == stage # "taken" /\ (Playing => banner = "none" /\ ~asks /\ sound # "page")

AskedAfterwards == question ~> (asks \/ ~question)

\* Not a rule: a set does play with a push, a question and a sound of the person's own behind it.
NotAQuietSet == ~(Playing /\ pushes = MaxPushes /\ question /\ sound = "asked" /\ midnight)
=============================================================================
