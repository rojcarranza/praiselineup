#!/bin/sh
# Replays R10's broken orders on the app's own store, sign-in and push registration, on one phone and a pretend server
# (app/Sources/PushReplay): an unregister that is lost once or answered with an error, and a sign-out in an app that was just opened
# again. The orders around them lose other answers, change who is signed in, hold a request on its way and mute a kind. Where an order
# leaves pushes coming after a sign-out, the rule allows it: the phone still owes the unregister, or was closed while it did. The program
# holds the rule after every step.
exec sh "$(dirname "$0")/app/replay.sh" PushReplay <<'ORDERS'
token ; in anna ; out => pushes to nobody
token ; in anna ; erase => pushes to nobody
token ; in anna ; mute rota ; out => pushes to nobody
in anna ; out => pushes to nobody
token ; in anna ; lose unregister ; out => pushes to anna, still accepts an old sign-in of anna
token ; in anna ; lose unregister ; out ; active => pushes to nobody
token ; in anna ; lose unregister ; out ; lose unregister ; active ; active => pushes to nobody
token ; in anna ; lose unregister ; erase ; active => pushes to nobody
token ; in anna ; fail unregister ; out ; active => pushes to nobody
token ; in anna ; unheard unregister ; out ; active => pushes to nobody
token ; in anna ; lose unregister ; out ; in ben => pushes to ben
token ; in anna ; lose unregister ; out ; in anna ; out => pushes to nobody
token ; in anna ; offline ; out ; online ; active => pushes to nobody
token ; in anna ; offline ; out ; reopen ; online ; token => pushes to anna, still accepts an old sign-in of anna
token ; in anna ; offline ; out ; reopen ; online ; token ; in ben ; out => pushes to nobody, still accepts an old sign-in of anna
token ; in anna ; reopen => pushes to anna
token ; in anna ; reopen ; out => pushes to nobody
token ; in anna ; reopen ; reopen ; out => pushes to nobody
token ; in anna ; reopen ; out ; token => pushes to nobody
token ; in anna ; reopen ; lose unregister ; out ; active => pushes to nobody
token ; in anna ; reopen ; offline ; out ; online ; token ; active => pushes to nobody
token ; in anna ; reopen ; token ; out => pushes to nobody
token ; in anna ; out ; reopen ; in ben ; out => pushes to nobody
token ; hold register ; in anna ; out ; go => pushes to nobody
token ; hold register ; in anna ; out ; in ben ; go => pushes to ben
token ; hold register ; in anna ; out ; in ben ; out ; go => pushes to nobody
token ; unheard register ; in anna ; out => pushes to nobody
token ; in anna ; hold unregister ; out ; in ben ; go => pushes to ben
token ; in anna ; hold unregister ; out ; in ben ; mute rota ; out ; go => pushes to nobody
token ; in anna ; offline ; out ; online ; in ben ; out => pushes to nobody
token ; in anna ; offline ; out ; online ; lose register ; in ben => pushes to anna, still accepts an old sign-in of anna
token ; in anna ; offline ; out ; online ; lose register ; in ben ; out => pushes to nobody
token ; in anna ; offline ; out ; online ; lose register ; in ben ; mute rota => pushes to ben without rota
token ; in anna ; offline ; out ; online ; lose register ; in anna ; out => pushes to nobody
ORDERS
