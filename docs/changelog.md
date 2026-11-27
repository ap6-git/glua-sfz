# Changelog

## 0.8.5

- Deferred loading the optional `gmcl_rtmidi` module until a player opens the MIDI-port list.
- Computer-keyboard and personal MIDI-file modes no longer trigger native MIDI module loading.

## 0.8.4

- Added key legends for computer-keyboard performance. Only the local performer sees them.
- Added a client option to hide waterfall notes and illuminated key overlays.
- RtMidi is now loaded only when a player chooses **MIDI Controller**.

## 0.8.3

- Added keyboard legends to the piano keys, including the shifted-note labels.

## 0.8.2

- Centered the performer's local stereo mix while keeping positional audio for everyone else.
- Applied the same monitoring behavior to sustain-pedal sounds.

## 0.8.1

- Added a per-arrangement option for MIDI channel 10 and a separate server playlist setting.
- Made waterfall traces follow the piano's current up vector.

## 0.8.0

- Added the instrument developer guide, compatibility notes, examples, and release checks.
- Moved development helpers out of the normal addon startup path.
- Split the sampler into smaller implementation modules without changing its public API.
- Added standalone SFZ, MIDI, and sampler tests.
- Updated the waterfall orientation and networked MIDI reset behavior.
- Added asset and licensing checklists for release preparation.
