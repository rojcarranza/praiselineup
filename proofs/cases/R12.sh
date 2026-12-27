#!/bin/sh
# Replays R12's broken orders and their neighbours on the app's own tuner and audio session (app/Sources/SoundReplay): the page is left
# before the tuner's start has run, and the app goes behind another one while the tuner asks, listens, plays a note or waits out a call.
# Then every order of a few more steps after each place the tuner can be in. Only the microphone, the speaker and iOS are stand-ins.
set -eu
exec sh "$(dirname "$0")/app/replay.sh" SoundReplay <<'ORDERS'
show; allow => listening
show, leave; allow => not listening, off
show; leave; allow => not listening, off
show, leave, show; allow => listening
show; allow; leave; show; allow => listening
show; refuse; leave; show; allow => listening
show; behind; allow => not listening, off
show; allow; behind => not listening, off
show; allow; behind; front; allow => listening
show; allow; behind; leave; front => not listening, off
show; allow; call; end; allow => listening
show; allow; call; end without offer; allow => listening
show; allow; call; end, leave; allow => not listening, off
show; allow; call; end, call; allow; end; allow => listening
show; allow; call; leave; end => not listening, off
show; allow; call, behind; end; allow => not listening, off
show; allow; call, behind; end; front; allow => listening
show; allow; call, behind; front; end; allow => listening
show; call; allow => not listening, unavailable
show; allow; note; note ends => listening
show; allow; note; behind; note ends => not listening, off
show; allow; note; leave; note ends => not listening, off
show; allow; note; call; end; allow => listening
show; allow; note; call; behind; end; note ends => not listening, off
every 3 after show; => every order keeps R12
every 3 after show; allow; => every order keeps R12
every 3 after show; allow; note; => every order keeps R12
every 3 after show; allow; call; => every order keeps R12
every 3 after show; allow; behind; => every order keeps R12
every 3 after show; allow; note; call; => every order keeps R12
ORDERS
