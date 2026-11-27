# MIDI support and compatibility

GLUA-SFZ handles the MIDI messages needed for ordinary instrument performance. It doesn't implement the entire MIDI 1.0 message set, so a MIDI file or controller may contain events that the sampler simply ignores.

## Messages used for live input and networking

The live-input and network layers handle these channel-voice message types:

| Message | Status | Behavior |
|---|---:|---|
| Note Off | `0x80` | Releases a tracked note. |
| Note On | `0x90` | Starts a note. Velocity zero is treated as Note Off. |
| Polyphonic key pressure | `0xA0` | Stored, but not currently used to change the sound. |
| Control Change | `0xB0` | Updates controller state. CC64 sustain, CC120 All Sound Off, CC121 Reset All Controllers, and CC123 All Notes Off have special handling. |
| Pitch Bend | `0xE0` | Converts the 14-bit value to a bend in semitones. |

Program Change (`0xC0`), Channel Pressure (`0xD0`), SysEx, and system messages are not sent to the instrument as playback commands. Polyphonic aftertouch is recorded, but it doesn't currently modulate the sound.

Other Control Change messages can still affect a region when the SFZ definition uses a controller opcode that GLUA-SFZ supports. See [SFZ support](SFZ_COMPATIBILITY.md) for the implemented controller targets.

## Standard MIDI Files

The server parser accepts Standard MIDI Files in format 0 or 1 with PPQN timing. It handles tempo events and running status, along with the channel-voice messages listed above.

Format 2 and SMPTE time division are not supported. SysEx data is skipped. Program Change and Channel Pressure events can be parsed, but they are not queued for playback.

The parser enforces these limits:

| Limit | Server playlist | Personal upload |
|---|---:|---:|
| File size | 32 MiB | 1 MiB |
| Events | 50,000 | 50,000 |
| Arrangement length | 30 minutes | 30 minutes |
| Upload chunk | — | 48 KiB |

Server playlists are read from `data_static/glua_sfz/midi/`. Personal MIDI files are selected from the client's `data/glua_sfz/midi/` folder and uploaded for validation and scheduling. Personal uploads are not saved as server playlist files.

## Networking and timing

The server checks who owns the instrument, applies an event-rate limit, and relays events to clients in the entity's potentially audible set. It doesn't send sample audio. Each listener needs the matching soundfont mounted locally.

RtMidi input is polled from a client `Think` hook, so the polling rate depends on frame rate. Sample channels may also finish loading asynchronously. Timing `NoteOn()`, a Lua callback, or a native polling call on its own does not measure the delay between pressing a physical key and hearing the result. For meaningful latency testing, record the complete setup and measurement method. The [testing guide](TESTING.md) describes a hardware-loopback approach.

## Channel 10 and drums

MIDI channel 10 is represented by channel nibble `9` in the status byte. For example, a Note On on channel 10 uses status byte `0x99`.

Personal arrangements have an **Enable drum channel** option, which is off by default. When disabled, channel-10 events are removed before the arrangement is scheduled.

Server playlists use a separate saved admin setting under **Utilities → Server → GLUA / SFZ Piano**. **Automatically disable MIDI channel 10 (drums) in server playlists** is enabled by default. Changing it affects the next track; it doesn't override the preference used for a player's personal arrangement.

## Optional RtMidi module

Physical MIDI input depends on the native `gmcl_rtmidi` module. The binary is not included in this source archive and must match the player's Garry's Mod client, operating system, and architecture.

The client bootstrap includes `cl_rtmidi.lua` to register the Lua API, but that file does not load the native module. The `require("rtmidi")` call happens only when the player chooses **MIDI Controller** and opens the port list. Computer-keyboard performance and personal MIDI-file playback never need to load it. If the module is missing or incompatible, the port list reports the error, but the other performance modes remain available.
