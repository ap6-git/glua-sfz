# Networking custom instruments

GLUA-SFZ sends MIDI events through the server. It does not send the audio samples themselves. Each client loads the instrument locally and renders the same note events using its own mounted sample files.

## Responsibilities

| Side | Responsibility |
|---|---|
| Server entity or gamemode | Decide who may perform and when that ownership ends. |
| Performing client | Load/bind its local instrument and send supported MIDI messages. |
| Listener clients | Keep a local instrument bound to the same entity and play received events. |
| GLUA-SFZ server network layer | Validate performer ownership and event values, apply rate limits, and relay events to the entity's potentially audible set. |

The relay is not an audio stream or a sample-accurate shared clock. Network jitter, frame scheduling, local sample availability, and asynchronous sample-channel creation can affect alignment between clients.

## Server: assign performer ownership

Call `SetPerformer` only after your own interaction and permission checks have succeeded:

```lua
local ok, err = SFZ.Network.SetPerformer(entity, ply)
if not ok then
    ErrorNoHalt("Could not assign performer: " .. tostring(err) .. "\n")
    return
end
```

When the player stops, leaves the instrument, dies, disconnects, or the entity is removed, clear ownership:

```lua
SFZ.Network.ClearPerformer(entity, ply)
```

The optional player argument prevents one player's cleanup path from clearing a different current performer. The server also broadcasts a reset when ownership is cleared, so listeners can release notes they received earlier.

## Client: load and bind a local instrument

Each client that should hear the entity needs to load the matching soundfont and bind it:

```lua
local instrument, err = SFZ.LoadWorkshopSoundfont("ExampleInstrument.txt", "example_instrument", {
    polyphony = 64
})
if not instrument then
    ErrorNoHalt(tostring(err) .. "\n")
    return
end

local bound, bindError = instrument:BindEntity(entity, {pitchBendRange = 2})
if not bound then
    instrument:Unload()
    ErrorNoHalt(tostring(bindError) .. "\n")
    return
end
```

`BindEntity` associates the local instrument with the networked entity and uses that entity as the spatial source. It does not load soundfont assets for the client; those must already be mounted.

## Client: send a MIDI event

For a custom input system, the client network helper accepts a three-byte channel-voice message:

```lua
SFZ.Network.SendMIDI(instrument, {144, 60, 100}, 2) -- Note On, note 60, velocity 100
SFZ.Network.SendMIDI(instrument, {128, 60, 0}, 2)   -- Note Off
```

The status byte contains the channel in its low nibble. MIDI channel numbers are zero-based in this API. Supported status families are Note Off (`0x80`), Note On (`0x90`), Polyphonic Key Pressure (`0xA0`), Control Change (`0xB0`), and Pitch Bend (`0xE0`).

`SFZ.Network.SendReset(instrument)` asks the server to reset the instrument's active network playback state. `instrument:UnbindEntity()` also sends a reset before removing the binding.

## Server-side playlist playback

The included piano has a separate server playlist path. MIDI files are read from `data_static/glua_sfz/midi/`. The server parses and schedules events, then relays them to nearby clients. The playlist implementation and its admin controls are specific to the reference piano; they are not required for a custom instrument to use `SFZ.Network`.

## Cleanup matters

A networked instrument should not outlive the entity or its owner. Unbind/unload the local instrument when its entity is removed, and clear performer ownership on the server when a performance ends. In particular, send a reset when stopping so sustain and held voices do not remain active for listeners.

## Network helper reference

| Function | Side | Purpose |
|---|---|---|
| `SFZ.Network.SetPerformer(entity, ply)` | Server | Assign the current performer. Pass a valid player. |
| `SFZ.Network.ClearPerformer(entity, ply)` | Server | Clear ownership; the optional `ply` must match the current performer. Sends a reset and allows piano autoplay to resume. |
| `SFZ.Network.GetPerformer(entity)` | Server/client | Read the current performer when known to that realm. |
| `SFZ.Network.IsPerformer(entity, ply)` | Server/client | Check whether a given player is the confirmed performer. |
| `SFZ.Network.SendMIDI(instrument, message, pitchBendRange)` | Client | Send a supported three-byte MIDI event for a bound instrument. |
| `SFZ.Network.SendReset(instrument)` | Client | Ask the server to reset the bound entity's MIDI playback. |
| `SFZ.Network.SetServerPlaybackVisual(entity, enabled)` | Server | Mark or clear server-driven playback state and update nearby clients. |
| `SFZ.Network.BroadcastServerMIDI(entity, status, data1, data2, pitchBendRange, allowPerformer)` | Server | Relay one MIDI event to the entity's potentially audible set while server playback is enabled. |

`BroadcastServerMIDI` is intended for server-managed playback such as the reference piano playlist. Call `SetServerPlaybackVisual(entity, true)` before broadcasting events and clear it when playback ends. By default, server playlist events are not broadcast while a player is assigned as performer; `allowPerformer` is an explicit override used by personal arrangements.
