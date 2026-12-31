#!/bin/sh
# The full run's stages that start no test runner, for nightly_ui_tests.sh, which reads this file: the release archive, the Mac smoke check,
# the random orders and the comparison of their pretend server with the real one. Each is one command whose log's `problem:` lines are the words of its row (nightly_summary.py, archive_row).
# It takes the run's folders and functions from that script.
# shellcheck disable=SC2154

# checked <row> <log> <command>...
checked() {
  row=$1 checked_log=$2
  shift 2
  log "$row"
  bounded "$checked_log" "$@"
  python3 -I "$here/nightly_summary.py" archive "$row" "$checked_log" "$status_of_last" >> "$rows"
  tail -n 1 "$rows" | cut -f1,2 | tr '\t' ' ' | while read -r line; do log "$line"; done
}

# What release.py upload would build, unsigned, and what it must hold.
if wanted archive; then
  checked "Release archive, unsigned" "$run/archive.log" python3 -I "$here/check_archive.py" build "$src" "$run/Release.xcarchive" "$run/DerivedDataArchive"
  rm -rf "$run/DerivedDataArchive" "$run/Release.xcarchive"
fi

# The iPad app on this Mac, every page and panel.
if wanted mac; then
  if [ -z "$only" ] && [ ! -f "$home_dir/mac-smoke-signing" ]; then
    log "Mac smoke check left out: no mac-smoke-signing file in $home_dir"
  else
    checked "Mac smoke check" "$run/mac-smoke.log" python3 -I "$src/ios/Tools/mac_smoke.py" --out "$run/mac-smoke"
    rm -rf "$run/mac-smoke/derived"
    # A passed run's pictures are some 500 MB that nothing reads; a failed run's show what was on screen.
    [ "$status_of_last" -ne 0 ] || rm -f "$run/mac-smoke"/*.png
  fi
fi

# Orders each push does not play: many more than its 500, from a seed no run had before. The log names the seed.
if wanted orders; then
  checked "Random orders" "$run/orders.log" env PL_ORDER_FAILURES=5 PL_ORDER_PARTS=6 sh "$src/proofs/cases/app/random-orders.sh" new 20000
  # Their pretend server against the newest real one, on a server and a database of this row's own.
  checked "Pretend server against the real one" "$run/same-answers.log" sh "$here/with_local_server.sh" sh "$src/proofs/cases/app/same-answers.sh" new 1000
fi
