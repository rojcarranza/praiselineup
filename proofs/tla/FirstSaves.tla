----------------------------- MODULE FirstSaves -----------------------------
(***************************************************************************)
(* FirstSave for each kind of thing a phone makes, as each is built: a     *)
(* song, a date and a church event.  R1 is its rule MadeOnce for all       *)
(* three: "A new song, date or event is made once on the server, however   *)
(* often the phone sends it" (docs/ARCHITECTURE.md, Rules to prove).       *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS MaxEdits, MaxDrops, MaxCloses, MaxRefusals, MaxOthers, MaxBesides, SendsKey, KeepsKey

VARIABLES
    kind,
    words, typed, known, started, leaving, edited, beside, save, del, base, req, copies, others, atFirst, besides, told, ver, held, asked, removal,
    tookBack, made, drops, closes, key, refused, keyOf, refusals

all == <<words, typed, known, started, leaving, edited, beside, save, del, base, req, copies, others, atFirst, besides, told, ver, held, asked, removal,
         tookBack, made, drops, closes, key, refused, keyOf, refusals>>

\* Each has the guards its `today` runs show.
Song == INSTANCE FirstSave WITH SendsWhole <- FALSE, KeyIsID <- FALSE, ChecksAnswer <- TRUE, NotesEdit <- TRUE, AdoptsAnswer <- TRUE, ChecksVersion <- TRUE,
                                DeleteFollows <- TRUE, MayArchive <- TRUE, SeesRemoval <- TRUE
Date == INSTANCE FirstSave WITH SendsWhole <- FALSE, KeyIsID <- FALSE, ChecksAnswer <- TRUE, NotesEdit <- TRUE, AdoptsAnswer <- TRUE, ChecksVersion <- FALSE,
                                DeleteFollows <- TRUE, MayArchive <- FALSE, SeesRemoval <- TRUE
Event == INSTANCE FirstSave WITH SendsWhole <- FALSE, KeyIsID <- TRUE, ChecksAnswer <- TRUE, NotesEdit <- TRUE, AdoptsAnswer <- FALSE, ChecksVersion <- FALSE,
                                 DeleteFollows <- TRUE, MayArchive <- FALSE, SeesRemoval <- TRUE

Init == kind \in {"song", "date", "event"} /\ Song!Init

Next ==
    /\ UNCHANGED kind
    /\ CASE kind = "song" -> Song!Next
         [] kind = "date" -> Date!Next
         [] kind = "event" -> Event!Next

Spec == Init /\ [][Next]_<<kind, all>>

R1 == Song!MadeOnce

\* The good outcome can happen: a save the server took and refused when sent again, edited, ends as the one thing with the last words.  The answer
\* held the first words, and a send after a refusal carries later ones, so the server took the save before it refused it.
NotSavedAfterRefusal == ~(refusals = 1 /\ told = 1 /\ kind # "event" /\ typed = 2 /\ made = 1 /\ known # 0 /\ copies[known] = 2 /\ Song!Nothing)
=============================================================================
