# Creating an instrument

You don't need to use the included piano entity to use GLUA-SFZ. The sampler can sit behind your own entity, menu, or controller. The steps below create a small clientside instrument, load its samples, and play a few notes.

## 1. Put the definition and samples somewhere mounted

For a regular addon, a layout like this works:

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

The SFZ file maps notes and velocity ranges to audio files. Sample paths are resolved relative to the sample root. You can override that root with the `sampleRoot` loader option.

There is also a Workshop-style layout. Put the definition directly inside `data_static/` and keep the sample files under `sound/soundfonts/<folder>/`:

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

The file [`examples/ExampleInstrument.txt`](examples/ExampleInstrument.txt) is a small region map you can copy and edit. It refers to sample files; it does not include the audio itself.

## 2. Map a couple of notes

Start with a definition that's easy to check:

```sfz
<region> sample=Samples/C4.mp3 key=60 lovel=1 hivel=127
<region> sample=Samples/C5.mp3 key=72 lovel=1 hivel=127
```

MIDI note 60 will use `C4.mp3`, and MIDI note 72 will use `C5.mp3`. Add regions for the rest of the range you want to cover, then add velocity layers if you have samples recorded at different playing strengths. The [SFZ support reference](SFZ_COMPATIBILITY.md) lists the opcodes this engine actually uses; parsing an opcode doesn't necessarily mean it affects playback.

The Workshop loader defaults to `.mp3` samples. You can set `sampleExtension` to change how sample extensions are resolved. This project warns about FLAC references and recommends converting those files to 44.1 kHz MP3 for the current playback backend.

## 3. Load the definition

For a definition stored beneath `sound/soundfonts/`, use `SFZ.LoadSoundfont`:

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

For the `data_static/` definition layout, use `SFZ.LoadWorkshopSoundfont`:

```lua
local instrument, loadError = SFZ.LoadWorkshopSoundfont("ExampleInstrument.txt", "example_instrument", {
    name = "Example Instrument",
    polyphony = 64,
    volume = 1,
    sampleExtension = ".mp3"
})
```

The first argument is the definition's filename, not a path. The second argument names the folder under `sound/soundfonts/` that contains the samples.

## 4. Trigger notes and controllers

The instrument methods are clientside. Their MIDI channel argument is zero-based, so channel 1 is passed as `0`:

```lua
instrument:NoteOn(60, 100, 0) -- Middle C, velocity 100, channel 1
instrument:NoteOff(60, 0, 0)

instrument:ControlChange(64, 127, 0) -- Sustain down
instrument:ControlChange(64, 0, 0)   -- Sustain up

instrument:SetPitchBend(0, 0, 2) -- Center bend, channel 1, +/- 2 semitones
```

A MIDI Note On with velocity zero is treated as Note Off by MIDI dispatch. `AllNotesOff()` releases held notes and follows the normal sustain/release behavior. Use `StopAll()` when you need to cut active voices immediately.

## 5. Give the instrument a position

A local instrument can play from the player's current position:

```lua
instrument:SetPosition(function()
    local player = LocalPlayer()
    return IsValid(player) and player:GetPos() or nil
end)
```

`SetPosition` accepts a Vector, an entity, or a function that returns a Vector. The sampler uses that position for clientside attenuation and panning. For an instrument attached to a networked entity, see [Networking custom instruments](networking.md).

## 6. Add a physical MIDI controller (optional)

Hardware MIDI input needs the optional `gmcl_rtmidi` binary on the client. It is not part of this source package, and it must match the player's Garry's Mod client, operating system, and architecture.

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

The example [`examples/client_local_instrument.lua`](examples/client_local_instrument.lua) provides console commands for loading the soundfont, listing ports, connecting a controller, testing notes, and unloading. Copy it to `garrysmod/lua/autorun/client/` to try it in-game.

## 7. Unload when you're finished

When the script or entity that owns the instrument is removed, close the connection and release the instrument:

```lua
instrument:DisconnectMIDI()
instrument:StopAll()
instrument:Unload()
instrument = nil
```

`Unload()` also disconnects MIDI and clears the sample channels, so the explicit `DisconnectMIDI()` and `StopAll()` calls are not strictly required. Keeping them in the example makes the shutdown sequence clear.

## 8. Let other players hear it

Each client that should hear the instrument needs the same compatible soundfont mounted locally. Bind the local instrument to a networked entity with `instrument:BindEntity(entity, options)`, then use the networking helpers to relay performance events. The [networking guide](networking.md) explains the server and client responsibilities.

The reference piano's bones, bench, 88-key mapping, and waterfall are all specific to that entity. Your instrument can use another model, a different note range, or no visual keyboard at all.
