# Networking custom instruments

GLUA-SFZ sends MIDI events through the server; it does not send the instrument's audio samples. Each client loads the soundfont locally and plays the events it receives. That keeps audio rendering on the clients, but it also means every listener needs the same compatible sample assets mounted.

## Who does what?

| Side | Responsibility |
|---|---|
| Server entity or gamemode | Decides who may perform and when that ownership ends. |
| Performing client | Loads and binds its local instrument, then sends supported MIDI messages. |
| Listener clients | Keep a local instrument bound to the same entity and play the received events. |
| GLUA-SFZ server network layer | Checks performer ownership and event values, applies rate limits, and relays events to the entity's potentially audible set. |

This is event networking, not an audio stream or sample-accurate shared clock. Network jitter, frame scheduling, local sample availability, and asynchronous sample-channel creation can all affect how closely clients line up.

## Server: assign the performer

Call `SetPerformer` after your own interaction and permission checks have passed:

```lua
local ok, err = SFZ.Network.SetPerformer(entity, ply)
if not ok then
    ErrorNoHalt("Could not assign performer: " .. tostring(err) .. "\n")
    return
end
```

When the player stops performing, leaves the instrument, dies, disconnects, or the entity is removed, clear the assignment:

```lua
SFZ.Network.ClearPerformer(entity, ply)
```

The optional player argument protects against one player's cleanup path clearing a different player's active assignment. Clearing the performer also broadcasts a reset so listeners can release notes they received earlier.

## Client: load and bind the local instrument

Every client that should hear the entity needs its own loaded instrument. Load the matching soundfont and bind it to the networked entity:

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

`BindEntity` associates the instrument with the networked entity and uses that entity as the spatial source. It does not download or mount the soundfont for the client; those files must already be available through the relevant addon or Workshop content.

## Client: send a MIDI event

A custom input system can use the network helper directly. It expects a three-byte channel-voice message:

```lua
SFZ.Network.SendMIDI(instrument, {144, 60, 100}, 2) -- Note On, note 60, velocity 100
SFZ.Network.SendMIDI(instrument, {128, 60, 0}, 2)   -- Note Off
```

The channel is stored in the status byte's low nibble, and the Lua API uses zero-based channel numbers. The supported status families are Note Off (`0x80`), Note On (`0x90`), Polyphonic Key Pressure (`0xA0`), Control Change (`0xB0`), and Pitch Bend (`0xE0`).

Call `SFZ.Network.SendReset(instrument)` when the performance needs to be cleared. `instrument:UnbindEntity()` also sends a reset before it removes the binding.

## Server-managed playlist playback

The included piano has its own playlist implementation. It reads MIDI files from `data_static/glua_sfz/midi/`, schedules their events on the server, and relays those events to nearby clients. That playlist and its admin controls belong to the reference piano; a custom instrument does not need them to use `SFZ.Network`.

## Clean up both sides

Don't leave a networked instrument attached to an entity or player that no longer exists. Unbind and unload the local instrument when the entity is removed. On the server, clear performer ownership whenever a performance ends. A reset is important: without it, listeners may keep sustain or held voices active after the performer has stopped.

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

`BroadcastServerMIDI` is intended for server-managed playback, such as the reference piano's playlist. Set server playback visuals before sending events and clear them when playback ends. By default, server playlist events aren't broadcast while a player is assigned as performer. `allowPerformer` is an explicit override used by personal arrangements.
