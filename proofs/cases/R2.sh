#!/bin/sh
# Replays R2's broken order on the app's own store and sync, on two phones and a pretend server (app/Sources/SongSyncCases): a leader saves
# again while their last save is on its way, by each way there is to save a song. The orders after it are the other ways the spec has for
# words to be lost: a teammate's newer version, a lost answer, no network, the app closed, and a song another leader deleted. The orders with
# hope save two songs of one sheet, which has one id, for two libraries, or for one library when a page of it is shared there while the import
# review is open: neither may replace the other or keep it from being sent. In the last orders the server ends the sign-in while a page of the
# song is open, and the page saves before the same person signs in again.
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
server hope ; A joins ; A import D>church ; A saveimport ; A opens hope ; A import E>hope ; A opens church ; A saveimport ; A sync ; A opens hope ; A sync => server Holy 80 D,G,A, new Evening 80 D,G, hope Evening 80 E,G | A church Evening 80 D,G, hope Evening 80 E,G, mine nothing new | B Holy 80 D,G,A
server hope ; A joins ; A import D>church ; A saveimport ; A opens hope ; A import E>mine ; A opens church ; A saveimport ; A sync => server Holy 80 D,G,A, new Evening 80 D,G, hope nothing new | A church Evening 80 D,G, hope nothing new, mine Evening 80 E,G | B Holy 80 D,G,A
server hope ; A joins ; A opens hope ; A import E>church ; A share D>church ; A saveimport ; A sync ; A restart ; A sync => server Holy 80 D,G,A, new Evening 80 D,G, new Evening 80 E,G, hope nothing new | A church Evening 80 D,G + Evening 80 E,G, hope nothing new, mine nothing new | B Holy 80 D,G,A
server hope ; A joins ; A type D>church ; A opens hope ; A type E>hope ; A signedout ; A type C>mine ; A signsin ; A opens church ; A sync ; A opens hope ; A sync => server Holy 80 D,G,A, new Evening 80 D,G, hope Evening 80 E,G | A church Evening 80 D,G, hope Evening 80 E,G, mine Evening 80 C,G | B Holy 80 D,G,A
A chart ; A chord Em ; A signedout ; A savechart ; A signsin ; A sync ; B sync => server Holy 80 Em,G,A | A Holy 80 Em,G,A | B Holy 80 Em,G,A
A chart ; A chord Em ; A signedout ; A savechart ; A restart ; A signsin ; A sync ; B sync => server Holy 80 Em,G,A | A Holy 80 Em,G,A | B Holy 80 Em,G,A
A chart ; A chord Em ; B teamtempo 120 ; B sync ; A signedout ; A savechart ; A signsin ; A sync => server Holy 120 D,G,A | A Holy 120 D,G,A, asks Holy 80 Em,G,A or Holy 120 D,G,A | B Holy 120 D,G,A
A chart ; A chord Em ; B teamtempo 120 ; B sync ; A sync ; A signedout ; A savechart ; A restart ; A signsin ; A sync => server Holy 120 D,G,A | A Holy 120 D,G,A, asks Holy 80 Em,G,A or Holy 120 D,G,A | B Holy 120 D,G,A
A chart ; A chord Em ; server delete ; A sync ; A signedout ; A savechart ; A signsin ; A sync => server no song | A no song, asks Holy 80 Em,G,A or gone | B Holy 80 D,G,A
A open ; A words Em ; A signedout ; A save ; A signsin ; A sync ; B sync => server Holy 80 Em,G,A | A Holy 80 Em,G,A | B Holy 80 Em,G,A
A open ; A words Em ; server delete ; A sync ; A signedout ; A save ; A signsin ; A sync ; B sync => server no song, new Holy 80 Em,G,A | A no song, new Holy 80 Em,G,A | B no song, new Holy 80 Em,G,A
A signedout ; A teamtempo 90 ; A signsin ; A sync ; B sync => server Holy 90 D,G,A | A Holy 90 D,G,A | B Holy 90 D,G,A
ORDERS
