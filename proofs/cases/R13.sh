#!/bin/sh
# Replays the order that breaks R13 in the spec, and its near neighbours, on the app's own import code (app/Sources/AddSongReplay).
exec sh "$(dirname "$0")/app/replay.sh" AddSongReplay <<'ORDERS'
paste text => nothing saved
paste text; save => saved whole
paste picture; rule only => the rule holds
paste picture; save; rule only => the rule holds
type; paste text; save => nothing saved
type; paste text; open => nothing saved
type; paste text; open; save => saved whole
paste text; leave; save => nothing saved
type; paste text; dismiss; save => nothing saved
paste text; away; save => nothing saved
paste text; away; open; save => saved whole
paste text; away; gone; open; save => nothing saved
write => nothing saved
write; save => saved whole
ORDERS
