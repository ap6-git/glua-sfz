# Testing GLUA-SFZ

## Automated checks

Run this from the repository root:

```sh
python3 developer/scripts/check_release.py
```

The script checks the release files, keeps development tools out of `lua/autorun/`, verifies module includes and distribution paths, runs the parser and sampler tests, and syntax-checks the Lua files when a compatible interpreter is available. GLua's `continue` is normalized only in the temporary syntax-check copy; shipped files are left alone.

The standalone tests cover SFZ text parsing, MIDI format 0/1 parsing, PPQN timing, tempo changes, running status, and sampler module loading. They don't emulate Garry's Mod audio, networking, entities, VGUI, or rendering.

## In-game checks

Before publishing a build, run through the following on a server with at least two clients:

| Try this | Check for |
|---|---|
| Load a soundfont with known samples | No missing-sample errors and the expected regions play. |
| Play at low, medium, and high velocities | Velocity layers and volume respond as expected. |
| Press and release sustain | Notes hold while CC64 is down and release when it comes up. |
| Use pitch bend | Pitch changes within the configured range and returns to center. |
| Disconnect MIDI while holding notes | Held notes and sustain are cleared. |
| Start a networked performance | Nearby clients play from their own sample banks. |
| Move a listener out of range, then stop a held note | That client still receives the reset and doesn't leave a voice hanging. |
| Stand up during a personal arrangement | Scheduled events stop and listeners clear active notes and controllers. |
| Let a personal arrangement finish | The performer gets the next-action menu. |
| Toggle drums in a personal MIDI file | Channel 10 is filtered or included; other channels continue to play. |
| Change the server drum filter during autoplay | The current track finishes under its existing setting; the next track uses the new one. |
| Rotate or tilt the piano | Waterfall notes, particles, and contact effects follow the piano's local axes. |
| Turn off the optional visual setting | The waterfall and note overlays stop on that client. |
| Spawn several pianos and play dense arrangements | Watch client FPS, server Lua time, network traffic, and active sample channels. |

## Measuring latency

Timing `NoteOn()` or `GetMessage()` with `SysTime()` only measures that call. It isn't an end-to-end latency result. To measure physical MIDI-to-audio delay, use a hardware loopback and record the MIDI trigger and audio output against the same clock. Run enough trials to report a median and spread, and note the MIDI device, audio buffer, frame rate, and hardware. Measure the local performer and remote listener separately.

## Client-side options

A few checks are easy to miss when testing the piano:

- Stand near a piano as a non-performer. Keyboard labels should only appear on the client whose player is confirmed as the performer and is using computer-keyboard mode.
- In **Utilities → User → Piano Visualizer**, turn off **Enable piano waterfall and note overlays**. Waterfall notes, particles, and illuminated key overlays should stop on that client. Audio and other players' visuals should continue.
- Turn the setting back on. Only notes struck after it is enabled should appear.
- Sit down without choosing **MIDI Controller**. The client shouldn't try to load RtMidi. Choose that mode to trigger the optional module load and port scan. Without the binary, computer keyboard and personal MIDI should still work.
