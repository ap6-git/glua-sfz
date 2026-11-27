# SFZ support

GLUA-SFZ reads a useful subset of SFZ, but it is not a full SFZ 2.x implementation. This page describes the behavior in version 0.8.5. One detail matters when testing a soundfont: the parser can retain an assignment even when the playback engine doesn't act on it. A file parsing without errors is not proof that every opcode is supported.

## Headers and inheritance

The parser handles these scope headers:

- `<control>` reads initial controller values from `set_ccN` assignments.
- `<global>`, `<master>`, `<group>`, and `<region>` assignments are merged into regions in that order.
- `<curve>` stores `curve_index` and `v0`–`v127` points for the supported CC modulation curves.

SFZ includes, macros, conditional preprocessing, and full grammar validation are not implemented.

## Opcodes used during playback

| Area | Supported opcodes or behavior |
|---|---|
| Sample | `sample` |
| Key range | `key`, `lokey`, `hikey` |
| Velocity range | `lovel`, `hivel` |
| MIDI channel range | `lochan`, `hichan` (SFZ channels 1–16) |
| Random range | `lorand`, `hirand` |
| Initial controllers | `<control> set_ccN` |
| Controller ranges | `loccN`, `hiccN` |
| Controller-triggered regions | `on_loccN`, `on_hiccN` |
| Volume | `volume`, `group_volume`, `amp_veltrack` |
| Velocity/controller volume | `amp_veltrack_oncc99`, `amp_veltrack_curvecc99`, `volume_onccN`, `volume_curveccN` |
| Amplitude controller | `amplitude_onccN`, `amplitude_curveccN` |
| Pan | `pan`, `pan_oncc10`, `pan_curvecc10` |
| Pitch | `pitch_keycenter`, `pitch_keytrack`, `tune`, `transpose` |
| Sample start | `offset` (integer sample offset; no arbitrary loop support) |
| Envelope and release | `ampeg_attack`, `ampeg_release`, `ampeg_release_oncc72`, `ampeg_release_curvecc72`, `ampeg_releasecc64`, `ampeg_release_curvecc64` |
| Sustain | global `sustain_cc` and MIDI CC64 |
| Triggers | `trigger=attack`, `first`, `legato`, `release`, `release_key` |
| Voice groups | `group`, `polyphony`, `note_polyphony`, `off_by`, `off_time` |

Some modulation targets are fixed by the implementation: velocity tracking uses CC99, panning uses CC10, and release modulation uses CC72 and CC64. Don't assume those assignments imply equivalent support for other controller numbers.

## Unsupported or approximate behavior

The following features are not implemented or are only approximated:

- `loop_mode`, `loop_start`, and `loop_end`: sample looping is not supported.
- `rt_decay`: release-trigger decay is not modeled.
- `ampeg_dynamic`: behavior is approximated rather than sample-accurate.
- `fil_type` and `cutoff`: filters are not implemented.
- `eq1_freq`: EQ is not implemented.
- `width`: stereo-width processing is not implemented.
- `ampeg_decay` and `ampeg_sustain`: those envelope stages are not implemented.
- Unknown opcodes are not guaranteed to produce a warning.

## Building a soundfont for this engine

Keep sample references pointed at files that are actually mounted under Garry's Mod's `sound/` tree. Explicit key and velocity ranges make it easier to see why a region is or isn't selected. Samples need to be supported by Garry's Mod's `sound.PlayFile` backend; this project commonly uses MP3.

Test the bank itself: play notes at different velocities, release them, use sustain, and check release-trigger and retrigger behavior. Don't judge compatibility by whether the parser accepts the text. Check the opcodes the soundfont relies on against the table above.
