#!/usr/bin/env python3
"""Tests for audio_output_probe.py: the two answers the live count-in test's skip depends on.

Intent (PLS-826, the captain's choice "a silent check every run, and the real-player check while the Mac's sound works"): in a dark wake the
Mac's output never finishes a clip (a one-second silent clip never ended in 12 s, 6 s or 4 s on 28 November 2026) and the live count-in test
is aborted 9 s after it opens the output; with the Mac awake the clip ends at once. Each test runs output_takes_sound() against a real
subprocess standing in for afplay and a clock of its own, so nothing waits long.
Run with: python3 ios/Tools/test_audio_output_probe.py
"""
import os
import subprocess
import sys
import tempfile
import unittest
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import audio_output_probe


class Clock:
    def __init__(self):
        self.now = 0.0

    def __call__(self):
        return self.now

    def nap(self, seconds):
        self.now += seconds


class OutputTakesSound(unittest.TestCase):
    def test_a_clip_that_ends_in_time_means_the_output_takes_sound(self):
        clock = Clock()
        self.assertTrue(audio_output_probe.output_takes_sound(lambda: subprocess.Popen(["true"]), clock=clock, nap=lambda s: (clock.nap(0.01), __import__("time").sleep(0.01))))

    def test_a_clip_that_never_ends_is_stopped_at_the_limit_and_means_the_output_takes_nothing(self):
        clock = Clock()
        process = subprocess.Popen(["sleep", "60"])
        self.assertFalse(audio_output_probe.output_takes_sound(lambda: process, limit=4.0, clock=clock, nap=clock.nap))
        self.assertIsNotNone(process.poll(), "the stuck clip is killed")
        self.assertGreaterEqual(clock.now, 4.0)
        self.assertLess(clock.now, 4.2)

    def test_a_clip_that_fails_means_the_output_takes_nothing(self):
        self.assertFalse(audio_output_probe.output_takes_sound(lambda: subprocess.Popen(["false"])))


class SilentClip(unittest.TestCase):
    def test_the_clip_is_one_second_of_silence(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "silent.wav")
            audio_output_probe.silent_clip(path)
            with wave.open(path) as clip:
                self.assertEqual(clip.getnframes() / clip.getframerate(), 1.0)
                self.assertEqual(set(clip.readframes(clip.getnframes())), {0})


if __name__ == "__main__":
    unittest.main()
