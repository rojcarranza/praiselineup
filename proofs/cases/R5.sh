#!/bin/sh
# Replays R5's broken order on the app's own store and sync, on two phones and a pretend server (app/Sources/SongSyncCases): a leader saves
# a song another leader deleted, while their phone reads past the deletion, and the server refuses the save. The orders after it leave a
# phone with nothing to send in the other ways the spec has: an answered question, a lost answer, and a removed song: deleted,
# archived for a setlist, removed after a lost answer, and refused over a teammate's change the phone has or has not read past.
# The program holds the rule after every step.
exec sh "$(dirname "$0")/app/replay.sh" SongSyncCases <<'ORDERS'
server delete ; A open ; A title Anna ; A while reading save ; A sync ; A sync => server no song | A no song | B Holy 80 D,G,A
server delete ; A while reading teamtempo 90 ; A sync ; A sync => server no song | A no song | B Holy 80 D,G,A
server delete ; A chart ; A chord Em ; A while reading savechart ; A sync ; A sync => server no song | A no song | B Holy 80 D,G,A
server delete ; A while reading order Chorus+Verse_1 ; A sync ; A sync => server no song | A no song | B Holy 80 D,G,A
B teamtempo 120 ; B sync ; A teamtempo 90 ; A sync ; A theirs ; A sync ; B sync => server Holy 120 D,G,A | A Holy 120 D,G,A | B Holy 120 D,G,A
B teamtempo 120 ; B sync ; A teamtempo 90 ; A sync ; server delete ; A sync ; A theirs ; A sync ; B sync => server no song | A no song | B no song
A teamtempo 90 ; A loses answer ; A sync ; A sync ; B teamtempo 95 ; B sync ; B sync ; A sync => server Holy 90 D,G,A | A Holy 90 D,G,A | B Holy 90 D,G,A, asks Holy 95 D,G,A or Holy 90 D,G,A
A remove ; A sync ; B sync => server no song | A no song | B no song
B setlist Holy ; B sync ; A remove ; A sync ; B sync ; A sync => server no song, Holy | A no song, Holy | B no song, Holy
B setlist Holy ; B teamtempo 120 ; B sync ; A remove ; A sync ; A sync ; B sync => server Holy 120 D,G,A, Holy | A Holy 120 D,G,A, Holy | B Holy 120 D,G,A, Holy
B setlist Holy ; B teamtempo 120 ; B sync ; A while reading remove ; A sync ; A sync => server Holy 120 D,G,A, Holy | A Holy 120 D,G,A, Holy | B Holy 120 D,G,A, Holy
B setlist Holy ; B sync ; A teamtempo 90 ; A loses answer ; A sync ; A remove ; A sync ; B sync ; A sync => server no song, Holy | A no song, Holy | B no song, Holy
ORDERS
