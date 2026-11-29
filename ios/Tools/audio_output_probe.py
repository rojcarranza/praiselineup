#!/usr/bin/env python3
"""Tells a simulator whether the Mac's audio output takes sound in: audio_output_probe.py <udid>

While the Mac is in a dark wake (display off, awake only for background work) its audio output takes in nothing, and a simulator app that
starts the output is aborted 9 seconds later by the simulator's audio client. The live count-in test
(MetronomeSoundTests.testLiveCountInReachesTheOutputInFull) must open the output, so the scheme's test pre-action runs this first: it plays a
one-second silent clip on the Mac and gives it LIMIT seconds. A clip that does not finish sets plMacOutputStalled in the simulator's global
settings and the test skips; one that finishes clears it. macOS has no timeout command, so the limit is kept here.
"""
import os
import struct
import subprocess
import sys
import tempfile
import time
import wave

LIMIT = 4.0
FLAG = "plMacOutputStalled"


def silent_clip(path, seconds=1, rate=8000):
    with wave.open(path, "wb") as clip:
        clip.setnchannels(1)
        clip.setsampwidth(2)
        clip.setframerate(rate)
        clip.writeframes(struct.pack("<h", 0) * (rate * seconds))


def output_takes_sound(start=None, limit=LIMIT, clock=time.monotonic, nap=time.sleep):
    """True when the clip started by start() ends within limit seconds; the clip is stopped if it does not."""
    process = start()
    deadline = clock() + limit
    while process.poll() is None:
        if clock() >= deadline:
            process.kill()
            process.wait()
            return False
        nap(0.05)
    return process.returncode == 0


def play_silent_clip(path):
    silent_clip(path)
    return subprocess.Popen(["afplay", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main(udid):
    with tempfile.TemporaryDirectory() as folder:
        try:
            works = output_takes_sound(lambda: play_silent_clip(os.path.join(folder, "silent.wav")))
        except OSError:
            works = True  # no afplay to ask: leave the live test to run rather than skip it unseen
    subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], stdout=subprocess.DEVNULL, check=True)
    subprocess.run(["xcrun", "simctl", "spawn", udid, "defaults", "write", "-g", FLAG, "-bool", "NO" if works else "YES"], check=True)
    print("Mac audio output %s" % ("takes sound" if works else "takes nothing (dark wake?): the live count-in test will skip"))


if __name__ == "__main__":
    main(sys.argv[1])
