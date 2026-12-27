# shellcheck shell=sh disable=SC2034,SC2154 # the script reads the first and sets the second
# The journeys of the full run's speed stage (PerformanceUITests), and the ones a run is limited to with --speed-journeys (issue #1294).
# nightly_ui_tests.sh sources it once it has read its arguments: journeys holds the list as given, or nothing for all of them.
#
# After it, debug_tests and speed_tests hold the xcodebuild arguments of the two builds' runs, each empty when the list leaves it out.

# By the build each one's saved values were measured on: a value from the other build would not compare.
debug_journeys="testLaunchTime testStageModeMemory testStageOpening"
speed_journeys="testTabSwitches testLibraryAt2000Songs testLibraryAt5000Songs testAddFromLibrary testBuildASetlist testSongEditorChartTyping testSongEditorTitleTyping"

# journey_args <option> "<journey> ...": that xcodebuild option for each of these journeys the run measures.
journey_args() {
  for j in $2; do
    case " ${journeys:-$j} " in *" $j "*) printf ' %s:PraiseLineupUITests/PerformanceUITests/%s' "$1" "$j" ;; esac
  done
}

if [ -n "$journeys" ]; then
  journeys=$(printf '%s' "$journeys" | tr -s ', ' ' ')
  # A baseline is saved only from all of them.
  if [ "$journeys" = " " ] || [ -n "$save_baseline" ]; then echo "$usage" >&2; exit 2; fi
  for j in $journeys; do
    case " $debug_journeys $speed_journeys " in
      *" $j "*) ;;
      *) echo "no speed journey is called $j; there are $debug_journeys $speed_journeys" >&2; exit 2 ;;
    esac
  done
  debug_tests=$(journey_args -only-testing "$debug_journeys")
else
  # The whole class without the others, so a journey added to it is never left out.
  debug_tests="-only-testing:PraiseLineupUITests/PerformanceUITests$(journey_args -skip-testing "$speed_journeys")"
fi
speed_tests=$(journey_args -only-testing "$speed_journeys")
