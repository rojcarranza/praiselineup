#!/bin/sh
# Replays R12's broken orders and their neighbours on the app's own tuner and audio session (app/Sources/SoundReplay): the page is left
# before the tuner's start has run, and the app goes behind another one while the tuner asks, listens, plays a note, chimes for a
# finished string or waits out a call.
# Then every order of a few more steps after each place the tuner can be in. A tuner that kept its microphone closed for good would keep R12, so each
# order is also held to the spec's TunerComesBack: a tuner a call stopped listens again, and to
# ChimeFits: no chime without the microphone. Only the microphone, the speaker and iOS are stand-ins.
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
show; allow; note; call; note; note ends; end; allow => listening
show; allow; note; call; note; end; note ends; call; allow; end; allow => listening
show; allow; finish => listening, chiming
show; allow; finish; chime ends => listening
show; allow; finish; leave => not listening, off
show; allow; finish, leave => not listening, off
show; allow; finish; behind => not listening, off
show; allow; finish; call => not listening, suspended
show; allow; finish, call; end; allow; finish => listening, chiming
show; allow; finish; note => not listening, listening
show; allow; finish; retune => listening
show; allow; finish; headphones; finish => listening, chiming
show; allow; headphones; leave => not listening, off
every 3 after show; => every order keeps the rules
every 3 after show; allow; => every order keeps the rules
every 3 after show; allow; finish; => every order keeps the rules
every 3 after show; allow; note; => every order keeps the rules
every 3 after show; allow; call; => every order keeps the rules
every 3 after show; allow; behind; => every order keeps the rules
every 3 after show; allow; note; call; => every order keeps the rules
every 3 after show; allow; note; call; note; => every order keeps the rules
ORDERS
