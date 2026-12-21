# Tuner fixtures

27 notes of acoustic guitars from the NSynth test set (Engel et al., 2017, "Neural Audio Synthesis of Musical Notes with WaveNet Autoencoders"), kept
unchanged as 16 kHz mono WAV files, licensed CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).
Source: the `guitar_acoustic_*` files of the test split,
as published at https://huggingface.co/datasets/vvolhejn/nsynth (original dataset: https://magenta.tensorflow.org/datasets/nsynth).

A file is named `guitar_acoustic_<instrument>-<MIDI pitch>-<velocity>`.
The pitches are the open strings of a guitar in standard tuning (E2, A2, D3, G3, B3, E4).
The instrument 030 notes at pitch 059 and 064 are left out: their labels sit an octave off.
`TunerFixtureTests` plays them through the tuner as a microphone would hear them.

`Tunings/` holds the notes the other tunings need, from the same NSynth set (CC BY 4.0): `guitar_acoustic` at the pitches of the catalog's guitar strings and of the ukulele's, and `bass_electronic` at the bass strings' pitches.
These are stand-ins: no public recording of single open ukulele or bass-guitar strings was found, so the ukulele strings are read from plucked acoustic guitar notes of the same pitch, and the bass from a sample library's electric bass, not a bass guitar in a room.
The guitar D2, F-sharp 3 and C4 there are from the NSynth validation split, chosen because they hold one pitch for the whole ring (the test split's notes at those pitches glide or are broad), so every string is held to 6 cents.

`Rooms/` holds a room with nothing played, not a note: `demand-ohallway-first60s.wav` is the first 60 seconds of microphone 1 of the office hallway recording (OHALLWAY) of the DEMAND corpus (Thiemann, Ito and Vincent, 2013, CC BY 4.0, https://zenodo.org/records/1227121), unchanged 16 kHz mono samples.
Its low hum sits at 51 to 76 Hz, under the guitar's lowest string, and `testNothingPlayedInARoomShowsNoReadingForLong` plays it through the tuner.
