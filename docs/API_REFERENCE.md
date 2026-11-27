# Instrument API reference

The public API is available clientside after GLUA-SFZ has loaded. These examples use the `SFZ` global.

## Loaders

### `SFZ.Load(path, options)`

Loads an SFZ file by path and returns `instrument` or `nil, error`.

```lua
local instrument, err = SFZ.Load("sound/soundfonts/example_instrument/instrument.sfz", {
    pathID = "GAME",
    sampleRoot = "sound/soundfonts/example_instrument/",
    sampleExtension = ".mp3"
})
```

Use this when you need to control the path and sample root directly.

### `SFZ.LoadSoundfont(folder, sfzFile, options)`

Loads `sound/soundfonts/<folder>/<sfzFile>`. The SFZ filename defaults to `instrument.sfz`; the default search path is `GAME`.

### `SFZ.LoadWorkshopSoundfont(definitionFile, folder, options)`

Loads a `.txt` SFZ definition from the root of `data_static/` and samples from `sound/soundfonts/<folder>/`. The definition filename must not contain a subdirectory and must end in `.txt`. The sample extension defaults to `.mp3`.

### `SFZ.Parse(contents, sfzPath, options)` and `SFZ.ParseText(contents, sfzPath, options)`

Parse SFZ text without creating a playable instrument. The parsed structure includes regions, global settings, controllers, curves, warnings, and a region count.

## Instrument methods

| Method | Description |
|---|---|
| `IsValid()` | Returns whether the instrument is loaded. |
| `SetVolume(value)` | Sets output volume (0–15). |
| `SetMasterGainDB(value)` | Sets additional gain in dB (-60–36). |
| `SetPolyphony(value)` | Changes the maximum simultaneous voice count. |
| `SetPosition(value)` | Sets the spatial source to a Vector, entity, or resolver function. |
| `GetPosition()` | Resolves the spatial source Vector, or returns `nil`. |
| `NoteOn(note, velocity, channel)` | Starts matching regions. Velocity zero is treated as Note Off by MIDI dispatch. |
| `NoteOff(note, velocity, channel)` | Releases the most recent matching held note. Sustain may defer release. |
| `AllNotesOff()` | Releases held notes; sustain may keep them sounding until pedal-up. |
| `ControlChange(controller, value, channel)` | Updates controller state and supported CC behavior. |
| `SetPitchBend(value, channel, range)` | Applies pitch bend; value is -8192 through 8191. |
| `PolyAftertouch(note, pressure, channel)` | Stores polyphonic aftertouch; it does not currently modulate sound. |
| `StopAll()` | Immediately stops active and pending voices and clears note/pedal playback state. |
| `Unload()` | Disconnects MIDI, unbinds, stops voices, and destroys sample channels. |
| `ConnectMIDI(portIndex, options)` | Opens a zero-based RtMidi input port. Requires `gmcl_rtmidi`. |
| `DisconnectMIDI()` | Closes the active MIDI input connection. |
| `BindEntity(entity, options)` | Binds the local instrument to a networked entity. |
| `UnbindEntity()` | Sends a network reset and removes the entity binding. |

MIDI channel arguments are zero-based (`0`–`15`). SFZ `lochan` and `hichan` opcodes use one-based channel numbers (`1`–`16`).

## Common loader options

| Option | Default | Description |
|---|---:|---|
| `name` | Derived from SFZ path/folder | Name used in log messages. |
| `pathID` | `GAME` | File search path used by `SFZ.Load`. |
| `sampleRoot` | Derived from SFZ path/folder | Base directory for sample resolution. |
| `sampleExtension` | `nil` for `SFZ.Load`; `.mp3` for Workshop loader | Sample extension override. |
| `volume` | `15` | Output volume, range 0–15. |
| `masterGainDB` | `0` | Additional gain, clamped to -60–36 dB. |
| `polyphony` | `96` | Maximum simultaneous voices. |
| `sampleChannelLimitPerSample` | Same as polyphony | Per-sample channel limit. |
| `sampleChannelCacheLimit` | `48` | Maximum idle cached channels. |
| `sourceSampleRate` | `48000` | Reference sample rate used for playback/pitch calculations. |
| `pedalNoise` | `true` | Enables optional pedal samples when present. |
| `pedalNoiseVolume` | `0.025` | Pedal sample volume, clamped to 0–1. |
| `sustainThreshold` | `64` | CC64 threshold for sustain-down state. |
| `noteRetriggerFade` | `0.06` seconds | Fade used during note retrigger/polyphony handling. |
| `voiceTimeCheckInterval` | `0.05` seconds | Sample-channel completion polling interval. |
| `releaseGain` | `0.20` | Release-tail gain factor. |
| `releaseMinimumGain` | `0.0005` | Minimum release-tail gain floor. |
| `releaseCurve` | `0.75` | Release fade curve exponent. |
| `maxReleaseTime` | `0.5` seconds | Maximum release duration (clamped to 0.005–8 seconds). |
| `spatialMinDistance` | `64` | Distance before spatial attenuation begins. |
| `spatialMaxDistance` | `800` | Distance at which attenuation reaches its far limit. |
| `spatialRolloff` | `2.0` | Attenuation curve. |
| `spatialPanStrength` | `0.9` | Listener-relative pan strength. |
| `position` | `nil` | Initial spatial source: Vector, entity, or function. |
| `controllers` | SFZ `<control>` defaults | Controller value overrides. |
| `printWarnings` | `true` | Prints parser warnings to the client console. |

## RtMidi connection options

`ConnectMIDI(portIndex, options)` accepts `channel`, `pitchBendRange`, `maxMessagesPerTick`, `queueSize`, `clientName`, `api`, and `onMessage`. The port index is zero-based. See [MIDI compatibility](MIDI_COMPATIBILITY.md) for the supported messages and [Create an instrument](CREATE_INSTRUMENT.md) for a connection example.
