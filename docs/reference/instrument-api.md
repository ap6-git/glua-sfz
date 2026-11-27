# Instrument API

The API is clientside. A loader reads an SFZ definition and returns a local instrument object. You use that object to start and release notes, change controller state, manage voices, set its position, connect MIDI input, or bind it to a networked entity.

## Loading functions

### `SFZ.Load(path, options)`

Reads an SFZ file with `file.Read(path, options.pathID or "GAME")`, parses it, and returns an instrument object. If loading fails, the result is `nil, error`. Use this loader when you want to choose the file path and sample root yourself.

### `SFZ.LoadSoundfont(folder, sfzFile, options)`

Loads `sound/soundfonts/<folder>/<sfzFile>`. The `sfzFile` argument defaults to `instrument.sfz`. By default, the sample root is `sound/soundfonts/<folder>/` and the search path is `GAME`.

### `SFZ.LoadWorkshopSoundfont(definitionFile, folder, options)`

Loads a `.txt` SFZ definition from the root of `data_static/`, with samples beneath `sound/soundfonts/<folder>/`. The definition filename must end in `.txt` and cannot include a subdirectory. The sample extension defaults to `.mp3`.

### `SFZ.Parse(contents, sfzPath, options)` and `SFZ.ParseText(contents, sfzPath, options)`

Parse SFZ source text without creating an instrument. `SFZ.Parse` checks that `contents` is a string before passing it to `SFZ.ParseText`. The returned table contains `regions`, `global`, `controllers`, `curves`, `warnings`, and `regionCount`.

## Loading example

```lua
local instrument, err = SFZ.LoadSoundfont("example_instrument", "instrument.sfz", {
    name = "My Instrument",
    polyphony = 64,
    volume = 1,
    masterGainDB = 0,
    sampleExtension = ".mp3"
})

if not instrument then
    ErrorNoHalt("[my-instrument] " .. tostring(err) .. "\n")
    return
end
```

## Instrument methods

| Method | Description |
|---|---|
| `IsValid()` | Returns whether the instrument is loaded. |
| `SetVolume(value)` | Sets output volume, clamped to 0–15. |
| `SetMasterGainDB(value)` | Sets additional gain in dB, clamped to -60–36. |
| `SetPolyphony(value)` | Changes the maximum number of simultaneous voices. |
| `SetPosition(value)` | Sets the spatial source to a Vector, entity, or resolver function. |
| `GetPosition()` | Resolves and returns the spatial source Vector, or `nil`. |
| `NoteOn(note, velocity, channel)` | Starts matching attack regions. Velocity 0 is treated as Note Off. |
| `NoteOff(note, velocity, channel)` | Releases the most recent matching held note. Sustain may defer release. |
| `AllNotesOff()` | Releases held notes; sustain may keep them sounding until pedal-up. |
| `ControlChange(controller, value, channel)` | Updates controller state and supported CC behavior. |
| `SetPitchBend(value, channel, range)` | Applies bend; `value` is clamped to -8192 through 8191. |
| `PolyAftertouch(note, pressure, channel)` | Stores polyphonic aftertouch; it does not currently modulate sound. |
| `StopAll()` | Immediately stops active and pending voices and clears held-note/pedal playback state. |
| `Unload()` | Unbinds, disconnects MIDI, stops voices, and destroys sample channels. |
| `ConnectMIDI(portIndex, options)` | Opens a zero-based RtMidi input port. Requires `gmcl_rtmidi`. |
| `DisconnectMIDI()` | Closes the instrument's MIDI input connection. |
| `BindEntity(entity, options)` | Binds the local instrument to a networked entity. |
| `UnbindEntity()` | Sends a network reset and removes the entity binding. |

MIDI channels passed to these methods are zero-based (`0`–`15`). SFZ `lochan` and `hichan` opcodes are one-based (`1`–`16`).

## Loader options

The defaults in this table are taken from `cl_instrument.lua`. Some values are clamped while the instrument is created or updated.

| Option | Default | Notes |
|---|---:|---|
| `name` | Derived from SFZ path or folder | Display name in log messages. |
| `pathID` | `GAME` | Search path used by `SFZ.Load`. |
| `sampleRoot` | Derived from SFZ path/folder | Base directory for sample resolution. |
| `sampleExtension` | `nil` for `SFZ.Load`; `.mp3` for Workshop loader | Replaces the sample filename extension. |
| `volume` | `15` | Output volume, range 0–15. |
| `masterGainDB` | `0` | Additional gain, clamped to -60–36 dB. |
| `polyphony` | `96` | Global simultaneous voice limit. |
| `sampleChannelLimitPerSample` | Same as polyphony | Per-sample channel limit; explicit values are clamped to 1–polyphony. |
| `sampleChannelCacheLimit` | `48` | Maximum number of idle cached sample channels. |
| `sourceSampleRate` | `48000` | Reference sample rate used for pitch/playback calculations. |
| `pedalNoise` | `true` | Allows optional pedal sound playback when the required samples are available. |
| `pedalNoiseVolume` | `0.025` | Pedal volume, clamped to 0–1. |
| `sustainThreshold` | `64` or parsed `sustain_cc` | CC64 threshold for sustain-down state. |
| `noteRetriggerFade` | `0.06` seconds | Fade used during note retrigger/polyphony handling. |
| `voiceTimeCheckInterval` | `0.05` seconds | Sample-channel completion polling interval. |
| `releaseGain` | `0.20` | Release-tail gain factor. |
| `releaseMinimumGain` | `0.0005` | Minimum release-tail gain floor. |
| `releaseCurve` | `0.75` | Release fade curve exponent. |
| `maxReleaseTime` | `0.5` seconds | Maximum release duration, clamped to 0.005–8 seconds. |
| `spatialMinDistance` | `64` | Distance before spatial attenuation begins. |
| `spatialMaxDistance` | `800` | Distance at which attenuation reaches its far limit. |
| `spatialRolloff` | `2.0` | Attenuation curve, clamped to 0.1–4. |
| `spatialPanStrength` | `0.9` | Listener-relative pan strength, clamped to 0–1. |
| `position` | `nil` | Initial spatial source: Vector, entity, or function. |
| `controllers` | SFZ `<control>` defaults | Optional controller value overrides. |
| `printWarnings` | `true` | Prints parser warnings to the client console. |

## RtMidi connection options

`instrument:ConnectMIDI(portIndex, options)` accepts these options:

| Option | Default | Description |
|---|---:|---|
| `channel` | `nil` | Optional zero-based channel filter (`0`–`15`). |
| `pitchBendRange` | `2` | Pitch-bend range in semitones. |
| `maxMessagesPerTick` | `256` | Maximum messages drained per client `Think`. |
| `queueSize` | `1024` | Native RtMidi queue size when supported by the API constructor. |
| `clientName` | `glua-sfz` | Native input client name. |
| `api` | RtMidi unspecified API | Optional RtMidi API selector. |
| `onMessage` | `nil` | Callback receiving `(message, channel, connection)`. |

To list the available input ports, call `SFZ.MIDI.GetPorts(options)`. Each returned record contains a zero-based `index` and a `name`.
