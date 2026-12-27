------------------------- MODULE SetlistSongChange -------------------------
(***************************************************************************)
(* SetlistSync with one thing more: a leader changes the song's own tempo  *)
(* and key in the library, while the date that plays it is on every phone. *)
(*                                                                         *)
(* The rules, in plain words (docs/PRD.md section 6.1 D and section 6.6    *)
(* rule 23):                                                               *)
(*                                                                         *)
(*   R6                  A phone with nothing left to send that has read   *)
(*                       the server since its last change shows the        *)
(*                       setlists the server holds.                        *)
(*   DateKeepsPlan       A planned date plays the tempo and key a leader   *)
(*                       planned it with, on every phone and on the        *)
(*                       server, and never the song's new ones.            *)
(*                                                                         *)
(* It covers what SetlistSync covers, and LineupEntry.planned              *)
(* (ios/Packages/Domain, Lineup.swift), Store.lineupSong and               *)
(* SavedState.apply, which keeps a date's tempo and key as the server      *)
(* has them.                                                               *)
(*                                                                         *)
(* The song's save and its reading come at any moment here, where the app  *)
(* sends and reads them in one line with the date's.                       *)
(*                                                                         *)
(* Left out, beside what SetlistSync leaves out: a save of the song that a *)
(* newer version stands against, which is SongSync's; and the song's time  *)
(* signature, which goes as its tempo and key do.                          *)
(***************************************************************************)
EXTENDS SetlistSync

CONSTANTS
    MaxOwn,           \* how many times a leader changes the song's own tempo and key
    DateKeepsValues   \* TRUE: a phone keeps the date's tempo and key also where they are the song's own (as built)

VARIABLES
    own,       \* the server's: the song's own tempo and key, one number for both; 0 is also what the date starts with
    owns,      \* how many times it changed
    ownOn,     \* per phone: its copy of it
    ownWaits,  \* per phone: its leader's change is not sent yet
    follows    \* per phone: its copy of the date holds no tempo or no key, and plays the song's own

song == <<own, owns, ownOn, ownWaits, follows>>

\* A phone's copy of the date, and whether that is all the server has. Nothing else here names how SetlistSync keeps the two.
DateTempo(p) == copy[p].tempo
DateKey(p) == copy[p].key
UpToDate(p) == ~behind[p]

TakesDate(p) == wire[p].is = "pulled" /\ wire'[p].is = "idle" /\ queue[p] = <<>>

FollowsSong(value, p) == ~DateKeepsValues /\ value = ownOn[p]

InitSong ==
    /\ Init
    /\ own = 0 /\ owns = 0
    /\ ownOn = [p \in People |-> 0]
    /\ ownWaits = [p \in People |-> FALSE]
    /\ follows = [p \in People |-> [tempo |-> FollowsSong(0, p), key |-> FollowsSong(0, p)]]

\* A pull that takes the date writes both values anew; a save writes its own.
DateStep ==
    /\ Next
    /\ follows' = [p \in People |-> [
           tempo |-> IF TakesDate(p) \/ DateTempo(p)' # DateTempo(p) THEN FollowsSong(DateTempo(p)', p) ELSE follows[p].tempo,
           key   |-> IF TakesDate(p) \/ DateKey(p)' # DateKey(p) THEN FollowsSong(DateKey(p)', p) ELSE follows[p].key]]
    /\ UNCHANGED <<own, owns, ownOn, ownWaits>>

\* 11 and up, so no tempo or key saved for the date is the song's own by chance.
SaveSong(p) ==
    /\ p \in Leaders /\ owns < MaxOwn
    /\ owns' = owns + 1
    /\ ownOn' = [ownOn EXCEPT ![p] = 11 + owns]
    /\ ownWaits' = [ownWaits EXCEPT ![p] = TRUE]
    /\ UNCHANGED <<own, follows, vars>>

SendSong(p) ==
    /\ ownWaits[p]
    /\ own' = ownOn[p]
    /\ ownWaits' = [ownWaits EXCEPT ![p] = FALSE]
    /\ UNCHANGED <<owns, ownOn, follows, vars>>

ReadSong(p) ==
    /\ ~ownWaits[p] /\ ownOn[p] # own
    /\ ownOn' = [ownOn EXCEPT ![p] = own]
    /\ UNCHANGED <<own, owns, ownWaits, follows, vars>>

NextSong == DateStep \/ \E p \in People : SaveSong(p) \/ SendSong(p) \/ ReadSong(p)

SpecSong == InitSong /\ [][NextSong]_<<vars, song>>

TempoPlayed(p) == IF follows[p].tempo THEN ownOn[p] ELSE DateTempo(p)
KeyPlayed(p) == IF follows[p].key THEN ownOn[p] ELSE DateKey(p)

\* Build plan rule R6.
R6 ==
    /\ PhonesAgree
    /\ \A p \in People : Quiet(p) /\ UpToDate(p) /\ ~ownWaits[p] /\ ownOn[p] = own =>
        TempoPlayed(p) = Reads(p).tempo /\ KeyPlayed(p) = Reads(p).key

\* Nobody saves 11 or more for the date.
DateKeepsPlan ==
    \A p \in People : TempoPlayed(p) < 11 /\ KeyPlayed(p) < 11 /\ Reads(p).tempo < 11 /\ Reads(p).key < 11

\* The good outcome can happen: the song has a new tempo and key on every phone, and every phone reads the date's own.
NotAllUpToDateWithNewSong ==
    ~\A p \in People : Quiet(p) /\ UpToDate(p) /\ ownOn[p] = 11 /\ own = 11 /\ TempoPlayed(p) = 1 /\ KeyPlayed(p) = 1
=============================================================================
