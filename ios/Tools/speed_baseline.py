"""Compares the speed measurements of a nightly run with their saved baseline (nightly_ui_tests.sh, stage "Speed").

  speed_baseline.py check <xcresult> <baseline.json> <xcodebuild exit status>   prints one nightly row: name, status, passed, failed, skipped, detail
  speed_baseline.py save <xcresult> <baseline.json>                              writes the baseline from this result

The numbers are XCTest's own metrics from PerformanceUITests (five runs each), read with `xcresulttool get test-results metrics`; a
measurement is the median of its runs. The baseline keeps one median and one allowed slowdown (percent) per measurement. A measurement
fails when its median is more than that much above the baseline; faster is never a failure. A measurement missing from the result, or
from the baseline, fails too, so a renamed test cannot go quiet. Only the first run of the saved baseline needs a person: `save`.
"""
import json
import statistics
import subprocess
import sys

# test, metric identifier suffix, name shown, allowed slowdown in percent. Memory is steadier than time, so it is held tighter.
TRACKED = [
    ("PerformanceUITests/testLaunchTime()", "ApplicationFirstFramePresentationResponsive.duration", "Launch time", 25),
    ("PerformanceUITests/testStageModeMemory()", ".physical_peak", "Peak memory in stage mode", 15),
    ("PerformanceUITests/testStageOpening()", "Clock.time.monotonic", "Stage opening", 30),
]


def measurements(path):
    """{name: median} of the tracked measurements the result holds, with each one's unit."""
    out = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "metrics", "--path", path, "--compact"], capture_output=True, text=True)
    if out.returncode != 0 or not out.stdout.strip():
        return {}
    found = {}
    for test in json.loads(out.stdout):
        for run in test.get("testRuns", []):
            for metric in run.get("metrics", []):
                for t, suffix, name, _ in TRACKED:
                    if test["testIdentifier"] == t and metric["identifier"].endswith(suffix) and metric.get("measurements"):
                        found[name] = {"median": statistics.median(metric["measurements"]), "unit": metric["unitOfMeasurement"],
                                       "runs": len(metric["measurements"])}
    return found


def save(result, baseline):
    found = measurements(result)
    missing = [n for _, _, n, _ in TRACKED if n not in found]
    if missing:
        sys.exit("no measurement for: " + ", ".join(missing))
    data = {n: {"median": round(found[n]["median"], 4), "unit": found[n]["unit"], "allowedSlowdownPercent": pct} for _, _, n, pct in TRACKED}
    with open(baseline, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")


def check(result, baseline, status):
    name = "Speed: launch, memory, stage opening"
    found = measurements(result)
    try:
        with open(baseline) as f:
            saved = json.load(f)
    except (OSError, ValueError):
        saved = {}
    if not saved:
        return [name, "failed", 0, 0, 0, f"no saved baseline ({baseline}); run nightly_ui_tests.sh --save-speed-baseline and commit it"]
    ok, bad, notes = 0, 0, []
    for _, _, n, _ in TRACKED:
        now, was = found.get(n), saved.get(n)
        if now is None or was is None:
            bad += 1
            notes.append(f"{n}: " + ("not measured" if now is None else "not in the baseline"))
            continue
        limit = was["median"] * (1 + was["allowedSlowdownPercent"] / 100)
        change = (now["median"] / was["median"] - 1) * 100 if was["median"] else 0
        line = f"{n} {now['median']:.3f} {now['unit']} against {was['median']:.3f} ({change:+.0f}%, allowed +{was['allowedSlowdownPercent']}%)"
        if now["median"] > limit:
            bad += 1
            notes.append("slower: " + line)
        else:
            ok += 1
            notes.append("ok: " + line)
    if int(status) != 0 and bad == 0:
        bad = 1
        notes.append(f"xcodebuild exit {status}")
    return [name, "passed" if bad == 0 else "failed", ok, bad, 0, " | ".join(notes)]


if __name__ == "__main__":
    if sys.argv[1] == "check":
        print("\t".join(str(c) for c in check(*sys.argv[2:5])))
    elif sys.argv[1] == "save":
        save(*sys.argv[2:4])
