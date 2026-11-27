# Instrument API reference

The `SFZ` API is available on the client after GLUA-SFZ has loaded. Use the loader that matches where your definition lives, then keep the returned instrument object for as long as you need to play it.

## Loading and parsing

### `SFZ.Load(path, options)`

Reads an SFZ file from the requested path and builds an instrument from it. The function returns the instrument on success, or `nil, error` if loading fails.

```lua
local instrument, err = SFZ.Load("sound/soundfonts/example_instrument/instrument.sfz", {
    pathID = "GAME",
    sampleRoot = "sound/soundfonts/example_instrument/",
    sampleExtension = ".mp3"
})
```

Use this loader when you want to specify the definition path and sample root yourself.

### `SFZ.LoadSoundfont(folder, sfzFile, options)`

Looks for the definition at `sound/soundfonts/<folder>/<sfzFile>`. When `sfzFile` is omitted, it defaults to `instrument.sfz`. The default search path is `GAME`, and the sample root is the soundfont folder.

### `SFZ.LoadWorkshopSoundfont(definitionFile, folder, options)`

Loads a `.txt` SFZ definition from the root of `data_static/`, then resolves its samples beneath `sound/soundfonts/<folder>/`. Pass only a filename for `definitionFile`: subdirectories aren't accepted, and the filename must end in `.txt`. The sample extension defaults to `.mp3`.

### `SFZ.Parse(contents, sfzPath, options)` and `SFZ.ParseText(contents, sfzPath, options)`

These functions parse SFZ source without creating a playable instrument. The returned table includes the regions, global settings, controller defaults, curves, warnings, and region count. Use them when you need to inspect a definition or report parser warnings without creating sample channels.

## Instrument methods

All methods below operate on the clientside instrument object returned by a loader.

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

MIDI channel arguments use zero-based values (`0`–`15`). SFZ's `lochan` and `hichan` opcodes use the usual one-based channel numbers (`1`–`16`). Keep that distinction in mind when moving between an SFZ definition and Lua calls.

## Common loader options

The options table is optional. These are the defaults used by the current implementation.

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

`ConnectMIDI(portIndex, options)` accepts `channel`, `pitchBendRange`, `maxMessagesPerTick`, `queueSize`, `clientName`, `api`, and `onMessage`. The port index starts at zero. See [MIDI support](MIDI_COMPATIBILITY.md) for the messages handled by the addon, or [Creating an instrument](CREATE_INSTRUMENT.md) for a complete connection example.
