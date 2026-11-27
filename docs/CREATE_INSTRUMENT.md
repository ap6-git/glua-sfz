# Creating an instrument

This guide builds a custom instrument on the GLUA-SFZ sampler without using the reference piano entity. It assumes the addon is installed and its client files have loaded.

## 1. Prepare the files

A convenient layout for a normal mounted addon is:

```text
my_instrument_addon/
├── lua/
│   └── autorun/client/my_instrument.lua
└── sound/
    └── soundfonts/
        └── example_instrument/
            ├── instrument.sfz
            └── Samples/
                ├── C4.mp3
                └── C5.mp3
```

The SFZ file maps MIDI note/velocity ranges to sample files. Sample paths are resolved relative to the SFZ file's sample root unless you supply `sampleRoot` yourself.

For a Workshop-compatible package, the project also supports a `.txt` definition at the root of `data_static/` and samples under `sound/soundfonts/<folder>/`:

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

Use [`examples/ExampleInstrument.txt`](../examples/ExampleInstrument.txt) as a minimal region-map template. It contains sample references, not audio. Supply the actual sample files yourself.

## 2. Write a small SFZ definition

A minimal two-region example looks like this:

```sfz
<region> sample=Samples/C4.mp3 key=60 lovel=1 hivel=127
<region> sample=Samples/C5.mp3 key=72 lovel=1 hivel=127
```

This is intentionally simple: MIDI note 60 uses the first sample and note 72 uses the second. For a playable range, add regions for the notes and velocity layers you have sampled. Read [SFZ compatibility](SFZ_COMPATIBILITY.md) before relying on opcodes outside the implemented subset.

Use MP3 samples for the Workshop loader. The engine has a sample-extension option so the definition can be authored with a different extension and resolved to `.mp3` at load time. The project warns about FLAC references and recommends converting those samples to 44.1 kHz MP3 for this backend.

## 3. Load the soundfont

For the `sound/soundfonts/` layout, call `SFZ.LoadSoundfont`:

```lua
local instrument, loadError = SFZ.LoadSoundfont("example_instrument", "instrument.sfz", {
    name = "Example Instrument",
    polyphony = 64,
    volume = 1,
    masterGainDB = 0,
    sampleExtension = ".mp3"
})

if not instrument then
    ErrorNoHalt("[example-instrument] " .. tostring(loadError) .. "\n")
    return
end
```

For the Workshop-compatible `data_static/` layout, call:

```lua
local instrument, loadError = SFZ.LoadWorkshopSoundfont("ExampleInstrument.txt", "example_instrument", {
    name = "Example Instrument",
    polyphony = 64,
    volume = 1,
    sampleExtension = ".mp3"
})
```

The first argument is the definition filename (not a path). The second is the folder under `sound/soundfonts/` that contains the samples.

## 4. Play a note

The instrument methods are clientside. MIDI channels passed to them are zero-based (`0` through `15`).

```lua
instrument:NoteOn(60, 100, 0) -- Middle C, velocity 100, channel 1
instrument:NoteOff(60, 0, 0)

instrument:ControlChange(64, 127, 0) -- Sustain down
instrument:ControlChange(64, 0, 0)   -- Sustain up

instrument:SetPitchBend(0, 0, 2) -- Center bend, channel 1, +/- 2 semitones
```

A velocity of zero on a MIDI Note On is treated as Note Off by MIDI dispatch. Use `StopAll()` when you need to stop voices immediately; `AllNotesOff()` follows release and sustain behavior.

## 5. Set the audio position

For a local instrument that should sound at the player's position:

```lua
instrument:SetPosition(function()
    local player = LocalPlayer()
    return IsValid(player) and player:GetPos() or nil
end)
```

`SetPosition` accepts a Vector, an entity, or a function that resolves to a Vector. Spatial attenuation and panning are calculated clientside. See [Networking](networking.md) if the instrument should be associated with an entity and heard by other players.

## 6. Connect a physical MIDI controller (optional)

Physical MIDI input requires the optional `gmcl_rtmidi` binary on the client. It is not included in this source package. The binary must match the player's Garry's Mod client, OS, and architecture.

```lua
local ports, portError = SFZ.MIDI.GetPorts()
if not ports then
    print("MIDI ports unavailable: " .. tostring(portError))
    return
end

for _, port in ipairs(ports) do
    print(port.index, port.name) -- index is zero-based
end

local connection, connectError = instrument:ConnectMIDI(ports[1].index, {
    pitchBendRange = 2,
    maxMessagesPerTick = 256,
    queueSize = 1024
})

if not connection then
    print("MIDI connection failed: " .. tostring(connectError))
end
```

The example file [`examples/client_local_instrument.lua`](../examples/client_local_instrument.lua) provides console commands for loading, listing ports, connecting, testing notes, and unloading. Copy it to `garrysmod/lua/autorun/client/` to use it locally.

## 7. Clean up

When the entity or script that owns the instrument is removed, disconnect MIDI and unload the instrument:

```lua
instrument:DisconnectMIDI()
instrument:StopAll()
instrument:Unload()
instrument = nil
```

`Unload()` also handles disconnection and sample-channel cleanup, but explicitly stopping first can make the intended shutdown sequence easier to follow.

## 8. Make it a multiplayer instrument

Each client must load the same soundfont locally. Bind the instrument to a networked entity using `instrument:BindEntity(entity, options)` and use the project's network path to relay performance events. See [Networking](networking.md) for the event flow and constraints.

The included piano's model bones, seating, 88-key mapping, and waterfall are not part of the sampler API. A custom instrument can use a different entity, model, note range, or visual presentation.
