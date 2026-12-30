#!/bin/sh
# Replays R3's broken order on the app's own store and sync, on two phones and a pretend server (app/Sources/SongSyncCases): a teammate saves
# a new tempo while Edit chart is open, and its Save asks "your version or theirs" instead of putting the old tempo back. The orders after it
# are the other ways to save a song, each over the changes a teammate can make under it, and a leader's own saves, which ask nothing. When the
# teammate removed the song under Edit chart, Save asks too, and only Bring mine back makes a new song of it. The program holds the rule for
# the song after every step.
# The last orders are two leaders' saves of a date, its setlist and an event: the last one the server gets is what both phones show, also when
# it was made without a network or while the one before it was on its way.
# A save that lost its answer goes again as the save it was: it takes back nothing another leader saved since, and the next one the leader makes
# is a new save. The same holds for who has a part on a date and for the group's own roles.
exec sh "$(dirname "$0")/app/replay.sh" SongSyncCases <<'ORDERS'
A chart ; A chord Em ; B teamtempo 120 ; B sync ; A sync ; A savechart ; A sync ; B sync => server Holy 120 D,G,A | A Holy 120 D,G,A, asks Holy 80 Em,G,A or Holy 120 D,G,A | B Holy 120 D,G,A
A chart ; A chord Em ; B teamtempo 120 ; B sync ; A savechart ; A sync ; B sync => server Holy 120 D,G,A | A Holy 120 D,G,A, asks Holy 80 Em,G,A or Holy 120 D,G,A | B Holy 120 D,G,A
A chart ; A chord Em ; B teamtempo 120 ; B sync ; A sync ; A savechart ; A mine ; A sync ; B sync => server Holy 80 Em,G,A | A Holy 80 Em,G,A | B Holy 80 Em,G,A
A chart ; A chord Em ; B teamtempo 120 ; B sync ; A sync ; A savechart ; A theirs ; A sync ; B sync => server Holy 120 D,G,A | A Holy 120 D,G,A | B Holy 120 D,G,A
A chart ; A chord Em ; B teamtempo 120 ; B sync ; A sync ; A savechart ; B teamtempo 125 ; B sync ; A mine ; A sync => server Holy 125 D,G,A | A Holy 125 D,G,A, asks Holy 80 Em,G,A or Holy 125 D,G,A | B Holy 125 D,G,A
A chart ; A chord Em ; B open ; B title Berta ; B save ; B sync ; A sync ; A savechart ; A sync ; B sync => server Berta 80 D,G,A | A Berta 80 D,G,A, asks Holy 80 Em,G,A or Berta 80 D,G,A | B Berta 80 D,G,A
A chart ; A chord Em ; B chart ; B chord Bm ; B savechart ; B sync ; A sync ; A savechart ; A sync ; B sync => server Holy 80 Bm,G,A | A Holy 80 Bm,G,A, asks Holy 80 Em,G,A or Holy 80 Bm,G,A | B Holy 80 Bm,G,A
A chart ; A chord Em ; B order Chorus+Verse_1 ; B sync ; A sync ; A savechart ; A sync ; B sync => server Holy 80 D,G,A as Chorus+Verse_1 | A Holy 80 D,G,A as Chorus+Verse_1, asks Holy 80 Em,G,A or Holy 80 D,G,A as Chorus+Verse_1 | B Holy 80 D,G,A as Chorus+Verse_1
A chart ; A chord Em ; A savechart ; A sync ; B sync ; B teamtempo 120 ; B sync ; A sync ; A chord Bm ; A savechart ; A sync => server Holy 120 Em,G,A | A Holy 120 Em,G,A, asks Holy 80 Bm,G,A or Holy 120 Em,G,A | B Holy 120 Em,G,A
A chart ; A chord Em ; A savechart ; A sync ; A chord Bm ; A savechart ; A sync ; B sync => server Holy 80 Bm,G,A | A Holy 80 Bm,G,A | B Holy 80 Bm,G,A
A chart ; A chord Em ; B remove ; B sync ; A sync ; A savechart ; A sync ; B sync => server no song | A no song, asks Holy 80 Em,G,A or gone | B no song
A chart ; A chord Em ; server delete ; A sync ; A savechart ; A mine ; A sync ; B sync => server no song, new Holy 80 Em,G,A | A no song, new Holy 80 Em,G,A | B no song, new Holy 80 Em,G,A
A chart ; A chord Em ; server delete ; A sync ; A savechart ; A theirs ; A sync ; B sync => server no song | A no song | B no song
A teamtempo 90 ; A chart ; A chord Em ; A sync ; A savechart ; A sync ; B sync => server Holy 90 Em,G,A | A Holy 90 Em,G,A | B Holy 90 Em,G,A
A open ; A title Anna ; B teamtempo 120 ; B sync ; A sync ; A save ; A sync ; B sync => server Holy 120 D,G,A | A Holy 120 D,G,A, asks Anna 80 D,G,A or Holy 120 D,G,A | B Holy 120 D,G,A
A open ; A title Anna ; B chart ; B chord Bm ; B savechart ; B sync ; A sync ; A save ; A sync ; B sync => server Holy 80 Bm,G,A | A Holy 80 Bm,G,A, asks Anna 80 D,G,A or Holy 80 Bm,G,A | B Holy 80 Bm,G,A
A ordersheet ; B order Chorus+Verse_1 ; B sync ; A sync ; A saveorder Verse_1+Chorus+Verse_1 ; A sync ; B sync => server Holy 80 D,G,A as Chorus+Verse_1 | A Holy 80 D,G,A as Chorus+Verse_1 | B Holy 80 D,G,A as Chorus+Verse_1
A ordersheet ; B order Chorus+Verse_1 ; B sync ; A saveorder Verse_1+Chorus+Verse_1 ; A sync ; B sync => server Holy 80 D,G,A as Chorus+Verse_1 | A Holy 80 D,G,A as Chorus+Verse_1, asks Holy 80 D,G,A as Verse_1+Chorus+Verse_1 or Holy 80 D,G,A as Chorus+Verse_1 | B Holy 80 D,G,A as Chorus+Verse_1
A ordersheet ; B teamtempo 120 ; B sync ; A sync ; A saveorder Chorus+Verse_1 ; A sync ; B sync => server Holy 120 D,G,A as Chorus+Verse_1 | A Holy 120 D,G,A as Chorus+Verse_1 | B Holy 120 D,G,A as Chorus+Verse_1
A teamtempo 90 ; B teamtempo 120 ; B sync ; A sync ; B sync => server Holy 120 D,G,A | A Holy 120 D,G,A, asks Holy 90 D,G,A or Holy 120 D,G,A | B Holy 120 D,G,A
B setlist Holy ; B sync ; A sync ; B teamtempo 120 ; B sync ; A remove ; A sync ; B sync => server Holy 120 D,G,A, Holy | A Holy 120 D,G,A, Holy, asks Holy 80 D,G,A or Holy 120 D,G,A | B Holy 120 D,G,A, Holy
A place Hall ; B place Barn ; B sync ; A sync ; B sync => server Holy 80 D,G,A, Hall | A Holy 80 D,G,A, Hall | B Holy 80 D,G,A, Hall
A place Hall ; B place Barn ; A sync ; B sync ; A sync => server Holy 80 D,G,A, Barn | A Holy 80 D,G,A, Barn | B Holy 80 D,G,A, Barn
A offline ; A place Hall ; A sync ; B place Barn ; B sync ; A online ; A sync ; B sync => server Holy 80 D,G,A, Hall | A Holy 80 D,G,A, Hall | B Holy 80 D,G,A, Hall
A place Hall ; A while saving place Barn ; A sync ; B sync => server Holy 80 D,G,A, Barn | A Holy 80 D,G,A, Barn | B Holy 80 D,G,A, Barn
A setlist Holy ; B setlist Grace ; B sync ; A sync ; B sync => server Holy 80 D,G,A, Holy | A Holy 80 D,G,A, Holy | B Holy 80 D,G,A, Holy
A setlist Holy ; B setlist Grace ; A sync ; B sync ; A sync => server Holy 80 D,G,A, Grace | A Holy 80 D,G,A, Grace | B Holy 80 D,G,A, Grace
A setlist Holy ; A while saving setlist Holy+Grace ; A sync ; B sync => server Holy 80 D,G,A, Holy+Grace | A Holy 80 D,G,A, Holy+Grace | B Holy 80 D,G,A, Holy+Grace
A event Lunch ; B event Dinner ; B sync ; A sync ; B sync => server Holy 80 D,G,A, Lunch | A Holy 80 D,G,A, Lunch | B Holy 80 D,G,A, Lunch
A event Lunch ; B event Dinner ; A sync ; B sync ; A sync => server Holy 80 D,G,A, Dinner | A Holy 80 D,G,A, Dinner | B Holy 80 D,G,A, Dinner
A event Lunch ; A while saving event Dinner ; A sync ; B sync => server Holy 80 D,G,A, Dinner | A Holy 80 D,G,A, Dinner | B Holy 80 D,G,A, Dinner
A loses answer ; A place Hall ; A sync ; B sync ; B place Barn ; B sync ; A sync ; B sync => server Holy 80 D,G,A, Barn | A Holy 80 D,G,A, Barn | B Holy 80 D,G,A, Barn
A loses answer ; A time 10 ; A sync ; B sync ; B time 11 ; B sync ; A sync ; B sync => server Holy 80 D,G,A, at 11 | A Holy 80 D,G,A, at 11 | B Holy 80 D,G,A, at 11
A loses answer ; A place Hall ; A sync ; B sync ; B place Barn ; B sync ; A time 10 ; A sync ; B sync => server Holy 80 D,G,A, Barn, at 10 | A Holy 80 D,G,A, Barn, at 10 | B Holy 80 D,G,A, Barn, at 10
A loses answer ; A place Hall ; A sync ; B sync ; B place Barn ; B sync ; A place Attic ; A place Hall ; A sync ; B sync => server Holy 80 D,G,A, Hall | A Holy 80 D,G,A, Hall | B Holy 80 D,G,A, Hall
A loses answer ; A setlist Holy ; A sync ; B sync ; B setlist Grace ; B sync ; A sync ; B sync => server Holy 80 D,G,A, Grace | A Holy 80 D,G,A, Grace | B Holy 80 D,G,A, Grace
A loses answer ; A event Lunch ; A sync ; B sync ; B event Dinner ; B sync ; A sync ; B sync => server Holy 80 D,G,A, Dinner | A Holy 80 D,G,A, Dinner | B Holy 80 D,G,A, Dinner
A loses answer ; A event Lunch ; A sync ; B sync ; B event Dinner ; B sync ; A event Tea ; A sync ; B sync => server Holy 80 D,G,A, Tea | A Holy 80 D,G,A, Tea | B Holy 80 D,G,A, Tea
A loses answer ; A role Keys>A ; A sync ; B sync ; B role Keys>B ; B sync ; A sync ; B sync => server Holy 80 D,G,A, Keys>B | A Holy 80 D,G,A, Keys>B | B Holy 80 D,G,A, Keys>B
A loses answer ; A roles Keys+Bass ; A sync ; B sync ; B roles Keys+Flute ; B sync ; A sync ; B sync => server Holy 80 D,G,A, roles Keys+Flute | A Holy 80 D,G,A, roles Keys+Flute | B Holy 80 D,G,A, roles Keys+Flute
A loses answer ; A place Hall ; A sync ; B sync ; B place Barn ; B sync ; A restart ; A sync ; B sync => server Holy 80 D,G,A, Barn | A Holy 80 D,G,A, Barn | B Holy 80 D,G,A, Barn
ORDERS
