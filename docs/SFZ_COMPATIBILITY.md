# SFZ support

GLUA-SFZ reads a useful subset of SFZ syntax, but the playback engine doesn't implement the full SFZ 2.x specification. This list reflects version 0.8.5. The parser may keep assignments the sampler doesn't use, so a successful parse doesn't guarantee that an opcode will change the sound.

## Scope headers

- `<control>` reads `set_ccN` initial controller values.
- `<global>`, `<master>`, `<group>`, and `<region>` assignments are merged into each region in that order.
- `<curve>` stores `curve_index` and `v0`–`v127` points for the supported CC modulation curves.

File includes, macros, conditional preprocessing, and full SFZ grammar validation aren't implemented.

## Opcodes used by the engine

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

The modulation targets are specific: velocity tracking uses CC99, pan uses CC10, and release modulation uses CC72 and CC64. Other targets aren't implied by those implementations.

## Not implemented or approximated

- `loop_mode`, `loop_start`, and `loop_end`: sample looping isn't supported.
- `rt_decay`: release-trigger decay isn't modeled.
- `ampeg_dynamic`: approximated, not sample-accurate.
- `fil_type` and `cutoff`: filters aren't implemented.
- `eq1_freq`: EQ isn't implemented.
- `width`: stereo-width processing isn't implemented.
- `ampeg_decay` and `ampeg_sustain`: these envelope stages aren't implemented.
- Unknown opcodes aren't guaranteed to produce a warning.

## Authoring tips

Use sample paths that exist in the mounted `sound/` tree. Explicit key and velocity ranges make region selection easier to reason about. Samples must be supported by Garry's Mod's `sound.PlayFile` backend; this project commonly uses MP3 files.

Test the actual bank's attack, note-off, sustain, release-trigger, and retrigger behavior. Don't assume a bank is compatible just because the parser accepts its SFZ text; check the opcodes it relies on against the list above.
