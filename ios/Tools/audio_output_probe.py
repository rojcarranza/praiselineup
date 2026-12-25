#!/usr/bin/env python3
"""Tells whether the Mac's audio output takes sound in: mac_output_takes_sound(), for package_tests.py; run by hand it prints the answer.

While the Mac is in a dark wake (display off, awake only for background work) its audio output takes in nothing. The live count-in test
(MetronomeSoundTests.testLiveCountInReachesTheOutputInFull) must open the output, so package_tests.py asks this before it runs the packages'
tests: it plays a one-second silent clip on the Mac and gives it LIMIT seconds. When the clip does not finish, package_tests.py sets
PL_MAC_OUTPUT_STALLED for the tests and the live test skips. macOS has no timeout command, so the limit is kept here.
"""
import os
import struct
import subprocess
import tempfile
import time
import wave

LIMIT = 4.0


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


def mac_output_takes_sound():
    with tempfile.TemporaryDirectory() as folder:
        try:
            return output_takes_sound(lambda: play_silent_clip(os.path.join(folder, "silent.wav")))
        except OSError:
            return True  # no afplay to ask: leave the live test to run rather than skip it unseen


if __name__ == "__main__":
    print("the Mac's audio output takes %s" % ("sound" if mac_output_takes_sound() else "nothing (dark wake?)"))
