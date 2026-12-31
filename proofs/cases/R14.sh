#!/bin/sh
# Replays the order that breaks R14 in the spec on the app's own import code (app/Sources/AddSongReplay): for every sheet of two pages, each
# text, a picture or blank; for a second page that is hard to read; for a song that goes on after its footer; and for files of two parts.
# Then it brings in every form of song as each kind of file, whole and cut short (app/Sources/SongFileCases): what a whole file says is in the
# song, and a file cut short is refused or keeps every word and chord left in it.
set -eu
sh "$(dirname "$0")/app/replay.sh" AddSongReplay <<'ORDERS'
paste text text; save => saved whole
paste text picture; save; rule only => the rule holds
paste text blank; save => saved whole
paste picture text; save; rule only => the rule holds
paste picture picture; save; rule only => the rule holds
paste picture blank; save; rule only => the rule holds
paste blank text; save; rule only => the rule holds
paste blank picture; save; rule only => the rule holds
paste blank blank; save; rule only => the rule holds
paste text dark; save; rule only => the rule holds
paste text pale; save; rule only => the rule holds
paste text blurred; save; rule only => the rule holds
paste text soft; save; rule only => the rule holds
paste text sideways; save; rule only => the rule holds
paste text turned; save; rule only => the rule holds
paste text shifted; save; rule only => the rule holds
paste text mixed; save; rule only => the rule holds
paste text searchable; save; rule only => the rule holds
paste picture dark; save; rule only => the rule holds
paste picture pale; save; rule only => the rule holds
paste picture blurred; save; rule only => the rule holds
paste picture soft; save; rule only => the rule holds
paste picture sideways; save; rule only => the rule holds
paste picture turned; save; rule only => the rule holds
paste picture shifted; save; rule only => the rule holds
paste picture mixed; save; rule only => the rule holds
paste picture searchable; save; rule only => the rule holds
paste text text footer; save; rule only => the rule holds
paste text picture footer; save; rule only => the rule holds
pick underTheFooter; save; rule only => the rule holds
pick onThePageAfterTheFooter; save; rule only => the rule holds
pick inAnotherKey; save; rule only => the rule holds
pick overAFooterOfItsOwn; save => saved whole
pick textWithAPicture; save; rule only => the rule holds
pick richTextWithAPicture; save; rule only => the rule holds
pick pictureOfTwoPages; save; rule only => the rule holds
pick richTextWithARawPicture; save; rule only => the rule holds
pick packageWithARawPicture; save; rule only => the rule holds
pick richTextGoingOnAfterARawPicture; save => saved whole
ORDERS
sh "$(dirname "$0")/app/replay.sh" SongFileCases <<'ORDERS'
chordPro 1 of 3 => nothing lost
sheet 1 of 3 => nothing lost
word 1 of 3 => nothing lost
rtf 1 of 3 => nothing lost
pdf 1 of 3 => nothing lost
chordPro 2 of 3 => nothing lost
sheet 2 of 3 => nothing lost
word 2 of 3 => nothing lost
rtf 2 of 3 => nothing lost
pdf 2 of 3 => nothing lost
chordPro 3 of 3 => nothing lost
sheet 3 of 3 => nothing lost
word 3 of 3 => nothing lost
rtf 3 of 3 => nothing lost
pdf 3 of 3 => nothing lost
ORDERS
