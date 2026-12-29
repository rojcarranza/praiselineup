#!/bin/sh
# Replays the order that breaks R14 in the spec on the app's own import code (app/Sources/AddSongReplay): for every sheet of two pages, each
# text, a picture or blank; for a second page that is hard to read; for a song that goes on after its footer; and for files of two parts.
exec sh "$(dirname "$0")/app/replay.sh" AddSongReplay <<'ORDERS'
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
