# Testing GLUA-SFZ

The repository includes standalone checks for code that can be tested without launching Garry's Mod. Those checks are useful, but they don't replace testing audio, networking, entities, VGUI, or rendering in the game itself.

## Run the automated checks

From the repository root:

```sh
python3 developer/scripts/check_release.py
```

The script checks the release layout, verifies that development tools are kept out of `lua/autorun/`, checks module includes and client distribution paths, runs the parser and sampler tests, and syntax-checks Lua files when a compatible interpreter is available. GLua's `continue` statement is normalized only in a temporary syntax-check copy; the files in the project are not changed.

The standalone tests cover SFZ parsing, MIDI format 0/1 parsing, PPQN timing, tempo changes, running status, and sampler module loading. They do not emulate Garry's Mod audio, networking, entities, VGUI, or rendering.

## In-game test pass

Before publishing, test on a server with at least two clients. The following cases catch problems that a parser test cannot:

| Try this | Check for |
|---|---|
| Load a soundfont with known samples | No missing-sample errors; the expected regions play. |
| Play at low, medium, and high velocities | Velocity layers and volume respond as expected. |
| Press and release sustain | Notes hold while CC64 is down and release when it comes up. |
| Use pitch bend | Pitch moves within the configured range and returns to center. |
| Disconnect MIDI while holding notes | Held notes and sustain are cleared. |
| Start a networked performance | Nearby clients play from their own sample banks. |
| Move a listener out of range, then stop a held note | The client still receives the reset and doesn't leave a voice hanging. |
| Stand up during a personal arrangement | Scheduled events stop and listeners clear active notes and controllers. |
| Let a personal arrangement finish | The performer sees the next-action menu. |
| Toggle drums in a personal MIDI file | Channel 10 is filtered or included while other channels continue. |
| Change the server drum filter during autoplay | The current track keeps its setting; the next track uses the new one. |
| Rotate or tilt the piano | Waterfall notes, particles, and contact effects follow the piano's local axes. |
| Turn off the optional visual setting | The waterfall and note overlays stop on that client. |
| Spawn several pianos and play dense arrangements | Watch client FPS, server Lua time, network traffic, and active sample channels. |

## Measuring MIDI-to-audio latency

Timing `NoteOn()` or `GetMessage()` with `SysTime()` tells you how long that call took. It does not measure the full delay from a physical key press to audible output.

For an end-to-end measurement, use a hardware loopback and record the MIDI trigger and audio output against the same clock. Run enough trials to report a median and a spread, and write down the MIDI device, audio buffer, frame rate, and other relevant hardware. Measure the local performer and a remote listener separately.

## Client-side details worth checking

A few behaviors are easy to overlook during a test pass:

- Stand near a piano as a non-performer. Keyboard labels should appear only for the client whose player is the confirmed performer and is using computer-keyboard mode.
- In **Utilities → User → Piano Visualizer**, turn off **Enable piano waterfall and note overlays**. The waterfall notes, particles, and illuminated key overlays should disappear on that client; playback should continue, and other players' visuals should be unaffected.
- Turn the visual setting back on. Notes struck after it is enabled should appear again.
- Sit down without choosing **MIDI Controller**. The client should not try to load RtMidi. Selecting that mode and opening the port list is what triggers the optional module load. Without the binary, computer-keyboard and personal MIDI modes should remain usable.
