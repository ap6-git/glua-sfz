# Developing instruments for GLUA-SFZ

You can use the sampler without the reference piano. This guide covers loading an SFZ, playing notes, and binding an instrument to a networked entity. The examples target version 0.8.5.

## 1. Choose how the definition and samples are stored

### Ordinary addon or mounted content

```text
sound/
└── soundfonts/
    └── example_instrument/
        ├── instrument.sfz
        └── samples/
            ├── C4.mp3
            └── C5.mp3
```

Load it with:

```lua
local instrument, err = SFZ.LoadSoundfont("example_instrument", "instrument.sfz", {
    polyphony = 64,
    sampleExtension = ".mp3",
    volume = 1,
    masterGainDB = 0
})

if not instrument then
    ErrorNoHalt("[my-instrument] " .. tostring(err) .. "\n")
    return
end
```

`SFZ.LoadSoundfont(folder, sfzFile, options)` reads `sound/soundfonts/<folder>/<sfzFile>` through the `GAME` search path by default. The SFZ file may use sample paths relative to its directory, or `options.sampleRoot` may provide an explicit root.

### Workshop-compatible definition

```text
data_static/
└── ExampleInstrument.txt

sound/
└── soundfonts/
    └── example_instrument/
        ├── C4.mp3
        └── C5.mp3
```

Use `examples/ExampleInstrument.txt` as a tiny region-map template. Copy it to `data_static/ExampleInstrument.txt`, then provide the matching MP3 files in `sound/soundfonts/example_instrument/Samples/`. The template intentionally contains no sample audio.

Load it with:

```lua
local instrument, err = SFZ.LoadWorkshopSoundfont("ExampleInstrument.txt", "example_instrument", {
    polyphony = 64,
    sampleExtension = ".mp3"
})
```

`SFZ.LoadWorkshopSoundfont(definitionFile, folder, options)` expects the definition at the root of `data_static/`, with a `.txt` extension. Its default sample root is `sound/soundfonts/<folder>/`; its default sample extension is `.mp3`.

## 2. Play notes locally

```lua
instrument:NoteOn(60, 100, 0) -- MIDI note 60, velocity 100, channel 0
instrument:NoteOff(60, 0, 0)
instrument:ControlChange(64, 127, 0) -- sustain pedal down
instrument:ControlChange(64, 0, 0)   -- sustain pedal up
instrument:SetPitchBend(0, 0, 2)     -- center bend, channel 0, +/-2 semitones
```

`NoteOn` velocity must be greater than zero; velocity-zero Note On is treated as Note Off by MIDI dispatch. Channels are zero-based (`0`–`15`).

Use `examples/client_local_instrument.lua` as a manually installed sample client script. It provides console commands to load a soundfont, list available RtMidi ports, connect a port, trigger test notes, and unload the instrument.

## 3. Instrument lifecycle and public methods

| Method | Behavior |
|---|---|
| `IsValid()` | Returns whether the instrument is loaded. |
| `SetVolume(value)` | Sets engine volume, clamped to `0`–`15`. |
| `SetMasterGainDB(value)` | Sets additional gain in dB, clamped to `-60`–`36`. |
| `SetPolyphony(value)` | Sets the instrument voice limit. |
| `SetPosition(vectorOrEntityOrFunction)` | Sets the spatial audio source. A function is called with the instrument as its argument. |
| `GetPosition()` | Returns the resolved spatial position vector, or `nil`. |
| `NoteOn(note, velocity, channel)` | Starts matching regions. |
| `NoteOff(note, velocity, channel)` | Releases the most recent matching held note. Sustain may defer release. |
| `AllNotesOff()` | Releases held notes; sustain can retain their release until the pedal is lifted. |
| `ControlChange(controller, value, channel)` | Updates controller state and triggers supported CC behavior. |
| `SetPitchBend(value, channel, range)` | Applies pitch bend; `value` is `-8192` through `8191`. |
| `PolyAftertouch(note, pressure, channel)` | Stores polyphonic aftertouch data; it does not currently modulate sound. |
| `StopAll()` | Immediately stops active and pending voices and clears note/pedal playback state. |
| `Unload()` | Disconnects/unbinds and destroys the instrument's sample channels. |
| `ConnectMIDI(portIndex, options)` | Opens a zero-based RtMidi input port. Requires `gmcl_rtmidi`. |
| `DisconnectMIDI()` | Closes the instrument's active MIDI input connection. |
| `BindEntity(entity, options)` | Binds this local instrument to a networked entity for MIDI event receive/relay. |
| `UnbindEntity()` | Sends a reset unless requested internally, then removes the entity binding. |

### Loader options

The options table is optional. Defaults below come from the current implementation.

| Option | Default | Description |
|---|---:|---|
| `name` | SFZ filename/folder | Display name for log messages. |
| `pathID` | `GAME` | Garry's Mod file search path used by `SFZ.Load`. |
| `sampleRoot` | Derived from SFZ path | Root used to resolve sample paths. |
| `sampleExtension` | `nil` in `SFZ.Load`; `.mp3` in Workshop loader | Replace the sample file extension. |
| `volume` | `15` | Instrument output volume, range `0`–`15`. |
| `masterGainDB` | `0` | Additional output gain in dB, clamped to `-60`–`36`. |
| `polyphony` | `96` | Maximum simultaneous voices. |
| `sampleChannelLimitPerSample` | Automatic = polyphony | Per-sample channel limit. |
| `sampleChannelCacheLimit` | `48` | Maximum cached idle sample channels. |
| `sourceSampleRate` | `48000` | Reference rate used by sample playback/pitch calculations. |
| `pedalNoise` | `true` | Enables optional sustain pedal sample sounds when present. |
| `pedalNoiseVolume` | `0.025` | Pedal sound volume, clamped to `0`–`1`. |
| `sustainThreshold` | `64` | CC64 value at which sustain is considered down. May be read from global `sustain_cc`. |
| `noteRetriggerFade` | `0.06` seconds | Fade used by note-retrigger/polyphony handling. |
| `voiceTimeCheckInterval` | `0.05` seconds | Interval for checking sample-channel playback completion. |
| `releaseGain` | `0.20` | Release-tail gain factor. |
| `releaseMinimumGain` | `0.0005` | Minimum release-tail gain floor. |
| `releaseCurve` | `0.75` | Release fade curve exponent. |
| `maxReleaseTime` | `0.5` seconds | Maximum release time, clamped to `0.005`–`8` seconds. |
| `spatialMinDistance` | `64` | Distance before spatial attenuation begins. |
| `spatialMaxDistance` | `800` | Distance at which spatial attenuation reaches its far limit. |
| `spatialRolloff` | `2.0` | Spatial attenuation curve, clamped to `0.1`–`4`. |
| `spatialPanStrength` | `0.9` | Strength of listener-relative stereo panning. |
| `position` | `nil` | Initial spatial source: vector, entity, or resolver function. |
| `controllers` | Parsed `<control>` defaults | Optional numeric controller overrides. |
| `printWarnings` | `true` | Prints parser warnings to the client console. |

### RtMidi connection options

`instrument:ConnectMIDI(portIndex, options)` takes a zero-based port index. Relevant options are:

- `channel`: optional zero-based channel filter (`0`–`15`).
- `pitchBendRange`: bend range in semitones; default `2`.
- `maxMessagesPerTick`: maximum input messages drained per client `Think`; default `256`.
- `queueSize`: native RtMidi input queue size; default `1024` when the selected RtMidi API supports the extended constructor.
- `clientName`: native input client name; default `glua-sfz`.
- `api`: optional RtMidi API selector.
- `onMessage`: optional callback receiving `(message, channel, connection)`.

## 4. Networked custom instruments

The multiplayer model has two parts:

1. **Server:** your entity or gamemode decides who owns the instrument. Call `SFZ.Network.SetPerformer(entity, player)` when the player is allowed to perform, and `SFZ.Network.ClearPerformer(entity, player)` when they stop. The server verifies ownership and relays supported MIDI event data to nearby clients.
2. **Each client:** load its own local copy of the instrument's soundfont and bind it to that same networked entity with `instrument:BindEntity(entity, {pitchBendRange = 2})`. Every listener renders the sample audio locally.

A server-side ownership sketch:

```lua
-- Server-side, after validating your own interaction/seat rules:
local ok, err = SFZ.Network.SetPerformer(self, ply)
if not ok then
    ErrorNoHalt("Could not assign performer: " .. tostring(err) .. "\n")
    return
end

-- When the performance ends:
SFZ.Network.ClearPerformer(self, ply)
```

A client-side binding sketch:

```lua
local instrument, err = SFZ.LoadWorkshopSoundfont("ExampleInstrument.txt", "example_instrument", {
    polyphony = 64
})
if not instrument then return end

local bound, bindError = instrument:BindEntity(entity, {pitchBendRange = 2})
if not bound then
    instrument:Unload()
    ErrorNoHalt(tostring(bindError) .. "\n")
    return
end
```

Load/bind the local instrument on every client that should hear the entity. Only the performer needs the RtMidi module when using a physical controller. Networked listeners still need the corresponding sample assets installed/mounted locally.

The relay is MIDI-event networking, not an audio-streaming system. It is not a synchronized multi-client audio clock; network jitter and client sample-loading differences can affect perceived alignment.

## 5. Building a custom entity

The reference piano's bone names, 88-key range, seat, UI, and waterfall visuals are specific to that model. A custom entity can use the sampler without copying those assumptions. Keep your entity-specific behavior in your own `ENT` files, and use the instrument API for sample playback and network binding.

Recommended responsibilities:

- **Your entity:** spawn/cleanup, interaction, performer ownership, and any visuals specific to its model.
- **Your client integration:** load one local instrument per networked entity, bind it, and connect MIDI only for the current performer.
- **GLUA-SFZ:** SFZ parsing, sample pools, note/voice handling, MIDI translation, and network event dispatch.

Always call `Unload()` when your entity's local instrument is no longer needed, and clear server performer ownership on death, disconnect, seat exit, or entity removal.
