# Tuner fixtures

27 notes of acoustic guitars from the NSynth test set (Engel et al., 2017, "Neural Audio Synthesis of Musical Notes with WaveNet Autoencoders"), kept
unchanged as 16 kHz mono WAV files, licensed CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Source: the `guitar_acoustic_*` files of the test split,
as published at https://huggingface.co/datasets/vvolhejn/nsynth (original dataset: https://magenta.tensorflow.org/datasets/nsynth).

A file is named `guitar_acoustic_<instrument>-<MIDI pitch>-<velocity>`. The pitches are the open strings of a guitar in standard tuning (E2, A2, D3, G3, B3, E4).
The instrument 030 notes at pitch 059 and 064 are left out: their labels sit an octave off.
`TunerFixtureTests` plays them through the tuner as a microphone would hear them.
