# Developing instruments

GLUA-SFZ is the sampler, not the piano. The included `sent_glua_sfz_piano` is one integration of it, with its own model, key bones, seat, and visuals. When building something different, use the sampler API for sound and keep the interaction and model-specific work in your own entity or addon.

The examples on this page target version 0.8.5.

## Pick a soundfont layout

### Mounted addon content

```text
sound/
└── soundfonts/
    └── example_instrument/
        ├── instrument.sfz
        └── samples/
            ├── C4.mp3
            └── C5.mp3
```

Load it with `SFZ.LoadSoundfont`:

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

By default, the loader reads `sound/soundfonts/<folder>/<sfzFile>` through the `GAME` search path. Sample paths are resolved relative to that soundfont folder unless you set `options.sampleRoot`.

### Workshop-style definition

```text
data_static/
└── ExampleInstrument.txt

sound/
└── soundfonts/
    └── example_instrument/
        └── Samples/
            ├── C4.mp3
            └── C5.mp3
```

The repository's `examples/ExampleInstrument.txt` is a small region map. Copy it to `data_static/ExampleInstrument.txt` and put the referenced audio files in `sound/soundfonts/example_instrument/Samples/`. The example definition contains no samples of its own.

Load the definition with:

```lua
local instrument, err = SFZ.LoadWorkshopSoundfont("ExampleInstrument.txt", "example_instrument", {
    polyphony = 64,
    sampleExtension = ".mp3"
})
```

The definition must be a `.txt` file directly inside `data_static/`. The loader's default sample root is `sound/soundfonts/<folder>/`, and its default sample extension is `.mp3`.

## Play notes locally

Once the loader returns an instrument, you can call its methods from clientside code:

```lua
instrument:NoteOn(60, 100, 0) -- MIDI note 60, velocity 100, channel 0
instrument:NoteOff(60, 0, 0)
instrument:ControlChange(64, 127, 0) -- sustain pedal down
instrument:ControlChange(64, 0, 0)   -- sustain pedal up
instrument:SetPitchBend(0, 0, 2)     -- center bend, channel 0, +/-2 semitones
```

Channels in the instrument API are zero-based (`0`–`15`). A Note On with velocity zero is interpreted as Note Off by MIDI dispatch. The [`examples/client_local_instrument.lua`](examples/client_local_instrument.lua) script is a useful starting point: it adds console commands for loading, testing, connecting, and unloading an instrument.

## Instrument methods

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

The options table is optional. Defaults below are from the current implementation.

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

`instrument:ConnectMIDI(portIndex, options)` takes a zero-based port index. These are the options exposed by the connection helper:

- `channel`: optional zero-based channel filter (`0`–`15`).
- `pitchBendRange`: bend range in semitones; default `2`.
- `maxMessagesPerTick`: maximum input messages drained per client `Think`; default `256`.
- `queueSize`: native RtMidi input queue size; default `1024` when the selected API supports the extended constructor.
- `clientName`: native input client name; default `glua-sfz`.
- `api`: optional RtMidi API selector.
- `onMessage`: optional callback receiving `(message, channel, connection)`.

## Make the instrument networked

A multiplayer instrument has two sides to its integration:

1. **Server:** your entity or gamemode decides who may perform. Once your own interaction checks pass, call `SFZ.Network.SetPerformer(entity, ply)`. Call `SFZ.Network.ClearPerformer(entity, ply)` when the performance ends. The server checks event ownership and relays supported MIDI data to nearby clients.
2. **Client:** every client that should hear the instrument loads its own soundfont and binds it to the same networked entity with `instrument:BindEntity(entity, options)`. Each client renders the samples locally.

A server-side ownership example:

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

A client-side binding example:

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

Load and bind the instrument on every client that should hear it. Only the performer needs the RtMidi module when using a physical controller; listeners still need the matching soundfont assets mounted locally.

This is MIDI-event networking, not an audio stream or a sample-accurate shared clock. Network jitter and differences in local sample loading can affect how tightly clients line up.

## Build your own entity

Keep the entity-specific parts in your own `ENT` files: spawning, cleanup, interaction, ownership, and any visuals for your model. Let GLUA-SFZ handle SFZ parsing, sample pools, voices, MIDI translation, and network event dispatch.

The reference piano's model bones, seat, 88-key range, UI, and waterfall are not generic requirements. Clear performer ownership when the player dies, disconnects, leaves the seat, or the entity is removed. Unload the local instrument when it is no longer needed.
