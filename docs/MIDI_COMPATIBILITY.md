# MIDI support

GLUA-SFZ implements the messages needed for common instrument performance. It does not implement the full MIDI 1.0 message set.

## Live input and network playback

The live input and network dispatch layers handle these channel-voice messages:

| Message | Status | Behavior |
|---|---:|---|
| Note Off | `0x80` | Releases a tracked note. |
| Note On | `0x90` | Starts a note. Velocity zero is treated as Note Off. |
| Polyphonic key pressure | `0xA0` | Stored, but not currently used to change the sound. |
| Control Change | `0xB0` | Updates controller state. CC64 sustain, CC120 All Sound Off, CC121 Reset All Controllers, and CC123 All Notes Off have special handling. |
| Pitch Bend | `0xE0` | Converts the 14-bit value to a bend in semitones. |

Program Change (`0xC0`), Channel Pressure (`0xD0`), SysEx, and system messages are not passed through as instrument commands. Polyphonic aftertouch is stored for future use but does not currently modulate playback.

Other Control Change messages can still affect regions when the corresponding supported SFZ controller opcodes are used.

## MIDI files

The server parser accepts Standard MIDI Files in format 0 or 1, using PPQN timing. It handles tempo events, running status, and the channel-voice messages listed above.

Format 2 and SMPTE time division are not supported. SysEx payloads are skipped. Program Change and Channel Pressure events can be parsed but aren't queued for playback.

The parser applies these limits:

| Limit | Server playlist | Personal upload |
|---|---:|---:|
| File size | 32 MiB | 1 MiB |
| Events | 50,000 | 50,000 |
| Arrangement length | 30 minutes | 30 minutes |
| Upload chunk | — | 48 KiB |

Server playlists are read from `data_static/glua_sfz/midi/`. Personal MIDI files are read from the client's `data/glua_sfz/midi/` folder and uploaded for validation and scheduling. The server doesn't save those uploads as playlist files.

## Networking and timing

The server checks performer ownership, applies an event-rate limit, and relays MIDI events to clients in the entity's potentially audible set. It does not send audio samples. Each listener needs compatible soundfont assets mounted locally.

RtMidi input is polled from a client `Think` hook, so polling depends on frame rate. Sample-channel loading can also complete asynchronously. Timing a Lua function or native polling call does not measure the delay from a physical key press to audible output. Record the test setup and measurement method when reporting latency.

## Drum channel

MIDI channel 10 is represented by channel nibble `9` in the status byte (for example, Note On `0x99`). Personal arrangements have an **Enable drum channel** option, off by default. When it's off, channel-10 events are removed before the arrangement is scheduled.

Server playlists have a separate saved admin setting under **Utilities → Server → GLUA / SFZ Piano**. **Automatically disable MIDI channel 10 (drums) in server playlists** is enabled by default. Changing it affects the next track; it doesn't change the setting chosen for a player's personal arrangement.

## Optional RtMidi module

Physical MIDI input uses the optional `gmcl_rtmidi` native module. The binary is not included in this source archive. It must match the player's Garry's Mod client, operating system, and architecture.

The client bootstrap includes `cl_rtmidi.lua` to register the MIDI API, but including that file does not load the native module. The native `require("rtmidi")` call happens when the player opens the MIDI-port list after choosing **MIDI Controller**. Computer-keyboard and personal MIDI-file playback never call the loader. If the native module is missing or incompatible, the port list reports the error and the other performance modes remain available.
