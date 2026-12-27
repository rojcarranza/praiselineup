#!/bin/sh
# Replays R2's broken order on the app's own store and sync, on two phones and a pretend server (app/Sources/SongSyncCases): a leader saves
# again while their last save is on its way, by each way there is to save a song. The orders after it are the other ways the spec has for
# words to be lost: a teammate's newer version, a lost answer, no network, the app closed, and a song another leader deleted.
# The program holds the rule after every step.
exec sh "$(dirname "$0")/app/replay.sh" SongSyncCases <<'ORDERS'
A open ; A title Anna ; A save ; A open ; A title Annika ; A while saving save ; A sync ; B sync => server Annika 80 D,G,A | A Annika 80 D,G,A | B Annika 80 D,G,A
A teamtempo 90 ; A while saving teamtempo 95 ; A sync ; B sync => server Holy 95 D,G,A | A Holy 95 D,G,A | B Holy 95 D,G,A
A chart ; A chord Em ; A savechart ; A chord Bm ; A while saving savechart ; A sync ; B sync => server Holy 80 Bm,G,A | A Holy 80 Bm,G,A | B Holy 80 Bm,G,A
A teamtempo 90 ; A while saving order Chorus+Verse_1 ; A sync ; B sync => server Holy 90 D,G,A as Chorus+Verse_1 | A Holy 90 D,G,A as Chorus+Verse_1 | B Holy 90 D,G,A as Chorus+Verse_1
B teamtempo 120 ; B sync ; A open ; A title Anna ; A save ; A while saving teamtempo 95 ; A sync => server Holy 120 D,G,A | A Holy 120 D,G,A, asks Anna 95 D,G,A or Holy 120 D,G,A | B Holy 120 D,G,A
B teamtempo 120 ; B sync ; A open ; A title Anna ; A save ; A sync ; A mine ; A sync ; B sync => server Anna 80 D,G,A | A Anna 80 D,G,A | B Anna 80 D,G,A
B teamtempo 120 ; B sync ; A open ; A title Anna ; A save ; A sync ; A restart ; A theirs ; A sync => server Holy 120 D,G,A | A Holy 120 D,G,A | B Holy 120 D,G,A
A open ; A title Anna ; B teamtempo 120 ; B sync ; A sync ; A save ; A restart ; A sync => server Holy 120 D,G,A | A Holy 120 D,G,A, asks Anna 80 D,G,A or Holy 120 D,G,A | B Holy 120 D,G,A
A teamtempo 90 ; A loses answer ; A sync ; A teamtempo 95 ; A restart ; A sync ; B sync => server Holy 95 D,G,A | A Holy 95 D,G,A | B Holy 95 D,G,A
A offline ; A teamtempo 90 ; A sync ; A restart ; A sync ; A online ; A sync ; B sync => server Holy 90 D,G,A | A Holy 90 D,G,A | B Holy 90 D,G,A
A chart ; A chord Em ; A savechart ; server delete ; A sync => server no song | A no song | B Holy 80 D,G,A
ORDERS
