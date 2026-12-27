#!/bin/sh
# Replays R11's broken order on the app's own store, sign-in and sync, with a pretend server (app/Sources/SessionGroupsReplay): a person who saved
# a group's song signs out, and somebody else of that group signs in on the phone. Each line does it with every request of one kind of work
# on its way in turn, and the phone may hold and show nothing of the first person's groups or settings from the next sign-in on. The lines
# that end in anna are the first person back again, who finds what is theirs.
exec sh "$(dirname "$0")/app/replay.sh" SessionGroupsReplay <<'ORDERS'
R11 sync answered keep ben => kept
R11 sync answered keep ben first => kept
R11 sync unanswered keep ben => kept
R11 sync answered ended ben => kept
R11 refresh answered keep ben => kept
R11 reopen answered keep ben => kept
R11 open answered keep ben => kept
R11 join answered keep ben => kept
R11 leave answered keep ben => kept
R11 sync answered erase ben => kept
R11 sync answered keep anna => kept
R11 sync answered ended anna => kept
ORDERS
