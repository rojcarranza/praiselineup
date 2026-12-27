"""Compares the speed measurements of a nightly run with their saved baseline (nightly_ui_tests.sh, stage "Speed").

  speed_baseline.py check [--journeys="<test> ..."] <xcresult> <baseline.json> <xcodebuild exit status> [<busy> [<log>...]]   prints one nightly row: name, status, passed, failed, skipped, detail
  speed_baseline.py save <xcresult>... <baseline.json>                                   writes the baseline from these results, one per run

<xcresult> may name several result bundles, separated by commas: the nightly run measures the tab switches in a Speed build of their own
(PLS-567), so the speed numbers come from two bundles. Each measurement is read from whichever bundle holds it.

The numbers are XCTest's own metrics from PerformanceUITests (five runs each), read with `xcresulttool get test-results metrics`; a
measurement is the median of its runs. The baseline keeps one median and one allowed slowdown (percent) per measurement. A measurement
fails when its median is more than that much above the baseline, or above its ceiling when it has one (a tab switch may never take longer
than a quarter of a second, whatever the baseline says); faster is never a failure. A measurement missing from the result, or
from the baseline, fails too, so a renamed test cannot go quiet. Only the first run of the saved baseline needs a person: `save`.

--journeys names the tests a run was limited to (issue #1294): the row holds only their measurements, and still fails when one is missing.

<busy> is why the Mac was still busy when a measurement started (mac_quiet.py): the row's detail opens with it, so a slower
reading on a loaded Mac reads as the load it may be. It changes no limit and no verdict.

The logs are those of the xcodebuild runs that measured: a test process that died in one fails the stage, as in every stage that
runs xcodebuild (nightly_summary.py, crashed_uncounted).
"""
import json
import os
import statistics
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from nightly_summary import UNCOUNTED_CRASH, crashed_uncounted  # noqa: E402

# test, metric identifier suffix, name shown, allowed slowdown in percent, and an absolute ceiling (None for no ceiling, else in the metric's
# unit). Memory is steadier than time, so it is held tighter. A tab switch is held to 0.25 s however slow the baseline was saved: at 400 church
# songs the switches took 0.6 to 1.1 s (PLS-567), and a baseline saved then would have allowed that for good.
TAB_CEILING = 0.25
# Library in a church of 2,000 and of 5,000 songs (PLS-743): the first open and one letter typed into the search, each at most as slow as the
# 400-song church was before the fix (0.3 s the first open, 25 ms a letter; the search is timed to its drawn frame, which reads 70 ms a letter at 5,000 songs now), with room for the Mac's own load.
LIBRARY_OPEN_CEILING = 0.5
LIBRARY_SEARCH_CEILING = 0.15
# Add from library and Just me's Build a setlist with the Songbook on (1,182 songs, PLS-1116): they took 4.9 s to open and 3.7 s a letter while
# every row was built; lazy rows read 0.16 s and 0.03 to 0.09 s in the lab. The ceilings are the same however slow the baseline was saved.
SHEET_OPEN_CEILING = 0.5
SHEET_SEARCH_CEILING = 0.15
# A key typed into the song editor on a long song (issue #1209), in its title and in its chart, timed as Library's search letter is: the editor
# took 0.22 s a key in the title and 0.26 s in the chart while each key rebuilt the whole page, and 0.054 s and 0.086 s once it drew only what
# the key changed. With the chart in a box that lays out only what it shows (PLS-1183), the ceiling is 0.1 s a key, however slow the
# baseline was saved.
EDITOR_KEY_CEILING = 0.10
TRACKED = [
    ("PerformanceUITests/testLaunchTime()", "ApplicationFirstFramePresentationResponsive.duration", "Launch time", 25, None),
    ("PerformanceUITests/testStageModeMemory()", ".physical_peak", "Peak memory in stage mode", 15, None),
    ("PerformanceUITests/testStageOpening()", "Clock.time.monotonic", "Stage opening", 30, None),
    ("PerformanceUITests/testTabSwitches()", "OSSignpost-ToLibrary.duration", "Tab switch to Library", 100, TAB_CEILING),
    ("PerformanceUITests/testTabSwitches()", "OSSignpost-ToTools.duration", "Tab switch to Tools", 100, TAB_CEILING),
    ("PerformanceUITests/testTabSwitches()", "OSSignpost-ToLineup.duration", "Tab switch to Lineup", 100, TAB_CEILING),
    ("PerformanceUITests/testLibraryAt2000Songs()", "OSSignpost-ToLibrary.duration", "Library first open at 2,000 songs", 100, LIBRARY_OPEN_CEILING),
    ("PerformanceUITests/testLibraryAt2000Songs()", "OSSignpost-Search.duration", "Library search per letter at 2,000 songs", 100, LIBRARY_SEARCH_CEILING),
    ("PerformanceUITests/testLibraryAt5000Songs()", "OSSignpost-ToLibrary.duration", "Library first open at 5,000 songs", 100, LIBRARY_OPEN_CEILING),
    ("PerformanceUITests/testLibraryAt5000Songs()", "OSSignpost-Search.duration", "Library search per letter at 5,000 songs", 100, LIBRARY_SEARCH_CEILING),
    ("PerformanceUITests/testAddFromLibrary()", "OSSignpost-AddFromLibraryOpen.duration", "Add from library first open with the Songbook", 100, SHEET_OPEN_CEILING),
    ("PerformanceUITests/testAddFromLibrary()", "OSSignpost-AddSearch.duration", "Add from library search per letter with the Songbook", 100, SHEET_SEARCH_CEILING),
    ("PerformanceUITests/testBuildASetlist()", "OSSignpost-SetlistOpen.duration", "Build a setlist first open with the Songbook", 100, SHEET_OPEN_CEILING),
    ("PerformanceUITests/testSongEditorChartTyping()", "OSSignpost-EditorChartKey.duration", "Song editor key in the chart of a long song", 100, EDITOR_KEY_CEILING),
    ("PerformanceUITests/testSongEditorTitleTyping()", "OSSignpost-EditorFieldKey.duration", "Song editor key in the title of a long song", 100, EDITOR_KEY_CEILING),
]


def measurements(paths):
    """{name: median} of the tracked measurements the results hold, with each one's unit. `paths` is one or several bundles, comma separated."""
    found = {}
    for path in paths.split(","):
        out = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "metrics", "--path", path, "--compact"], capture_output=True, text=True)
        if out.returncode != 0 or not out.stdout.strip():
            continue
        for test in json.loads(out.stdout):
            for run in test.get("testRuns", []):
                for metric in run.get("metrics", []):
                    for t, suffix, name, _, _ in TRACKED:
                        if test["testIdentifier"] == t and metric["identifier"].endswith(suffix) and metric.get("measurements"):
                            found[name] = {"median": statistics.median(metric["measurements"]), "unit": metric["unitOfMeasurement"],
                                           "runs": len(metric["measurements"])}
    return found


def save(results, baseline):
    """Writes the baseline from the results of one or several runs: each measurement is the median of its runs' medians. A speed read on a quiet
    Mac is lower than the nightly run reads on a Mac with other work going (launch time was 4.078 s on one quiet run and 5.3 to 5.7 s in three
    trials), so the baseline comes from several runs under the Mac's ordinary load."""
    runs = [measurements(r) for r in results]
    found = {}
    for _, _, n, _, _ in TRACKED:
        seen = [run[n] for run in runs if n in run]
        if seen:
            found[n] = {"median": statistics.median(m["median"] for m in seen), "unit": seen[0]["unit"]}
    missing = [n for _, _, n, _, _ in TRACKED if n not in found]
    if missing:
        sys.exit("no measurement for: " + ", ".join(missing))
    data = {n: {"median": round(found[n]["median"], 4), "unit": found[n]["unit"], "allowedSlowdownPercent": pct} for _, _, n, pct, _ in TRACKED}
    with open(baseline, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")


def check(result, baseline, status, busy="", *logs, journeys=()):
    name = f"Speed: only {', '.join(journeys)}" if journeys else "Speed: launch, memory, stage opening, tab switches, Library at 2,000 and 5,000 songs, Add from library and Build a setlist with the Songbook, typing in the song editor"
    found = measurements(result)
    try:
        with open(baseline) as f:
            saved = json.load(f)
    except (OSError, ValueError):
        saved = {}
    if not saved:
        return [name, "failed", 0, 0, 0, f"no saved baseline ({baseline}); run nightly_ui_tests.sh --save-speed-baseline and commit it"]
    ok, bad = 0, 0
    notes = [f"measured while the Mac was busy ({busy})"] if busy else []
    tested = {test: test.split("/")[1].removesuffix("()") for test, *_ in TRACKED}
    for j in journeys:
        if j not in tested.values():
            bad += 1
            notes.append(f"{j}: no measurement is held for it")
    for test, _, n, _, ceiling in TRACKED:
        if journeys and tested[test] not in journeys:
            continue
        now, was = found.get(n), saved.get(n)
        if now is None or was is None:
            bad += 1
            notes.append(f"{n}: " + ("not measured" if now is None else "not in the baseline"))
            continue
        limit = was["median"] * (1 + was["allowedSlowdownPercent"] / 100)
        if ceiling is not None:
            limit = min(limit, ceiling)
        change = (now["median"] / was["median"] - 1) * 100 if was["median"] else 0
        line = f"{n} {now['median']:.3f} {now['unit']} against {was['median']:.3f} ({change:+.0f}%, allowed +{was['allowedSlowdownPercent']}%" + (f", at most {ceiling:g} {now['unit']}" if ceiling is not None else "") + ")"
        if now["median"] > limit:
            bad += 1
            notes.append("slower: " + line)
        else:
            ok += 1
            notes.append("ok: " + line)
    # First in the detail: failures.tsv keeps only its start.
    if crashed_uncounted(*logs):
        bad += 1
        notes.insert(0, UNCOUNTED_CRASH)
    elif int(status) != 0 and bad == 0:
        bad = 1
        notes.append(f"xcodebuild exit {status}")
    return [name, "passed" if bad == 0 else "failed", ok, bad, 0, " | ".join(notes)]


if __name__ == "__main__":
    if sys.argv[1] == "check":
        args = sys.argv[2:]
        only = args.pop(0).partition("=")[2].split() if args[0].startswith("--journeys=") else ()
        print("\t".join(str(c) for c in check(*args, journeys=only)))
    elif sys.argv[1] == "save":
        save(sys.argv[2:-1], sys.argv[-1])
