# Changelog

This file records the changes called out for each documented release. Older entries are left in place so that the version history remains useful when comparing builds.

## 0.8.5

- The optional `gmcl_rtmidi` module is now loaded only when a player opens the MIDI-port list.
- Computer-keyboard performance and personal MIDI-file playback no longer trigger native MIDI module loading.

## 0.8.4

- Added key legends for computer-keyboard performance. They are shown only to the local performer.
- Added a client setting to hide waterfall notes and illuminated key overlays.
- Restricted RtMidi loading to the **MIDI Controller** performance mode.

## 0.8.3

- Added keyboard legends to the piano keys, including labels for shifted notes.

## 0.8.2

- Centered the local performer's stereo mix while keeping positional audio for other players.
- Applied the same monitoring behavior to sustain-pedal sounds.

## 0.8.1

- Added a per-arrangement option for MIDI channel 10 and a separate server playlist setting.
- Updated waterfall traces so they follow the piano's current up vector.

## 0.8.0

- Added the instrument development guide, compatibility notes, examples, and release checks.
- Moved development helpers out of the normal addon startup path.
- Split the sampler into smaller implementation modules without changing its public API.
- Added standalone SFZ, MIDI, and sampler tests.
- Updated waterfall orientation and networked MIDI reset behavior.
- Added asset and licensing checklists for release preparation.
