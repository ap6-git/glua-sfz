# Your first instrument

This walkthrough uses the example files included with the repository. It loads an instrument locally on one client, then uses console commands to test notes or connect a MIDI input.

## 1. Put the definition and samples in place

The Workshop-style loader expects a `.txt` definition directly in `data_static/` and samples beneath `sound/soundfonts/<folder>/`:

```text
garrysmod/
├── data_static/
│   └── ExampleInstrument.txt
└── sound/
    └── soundfonts/
        └── example_instrument/
            └── Samples/
                ├── C4.mp3
                ├── Cs4.mp3
                └── ...
```

Start with [`ExampleInstrument.txt`](examples/ExampleInstrument.txt). It maps MIDI notes 60–72 to individual samples. The referenced MP3 files are placeholders: you need to provide your own samples at those paths.

## 2. Install the example client script

Copy [`client_local_instrument.lua`](examples/client_local_instrument.lua) to:

```text
garrysmod/lua/autorun/client/sfz_example.lua
```

This is a development example, not part of the normal addon autorun. It registers a small set of console commands for loading, testing, connecting, and unloading the example instrument.

## 3. Load the instrument

Open the client console and run:

```text
sfz_example_load
```

The example calls:

```lua
local instrument, err = SFZ.LoadWorkshopSoundfont("ExampleInstrument.txt", "example_instrument", {
    name = "example_instrument",
    polyphony = 64,
    volume = 1,
    masterGainDB = 0,
    sampleExtension = ".mp3"
})
```

If loading fails, the command prints the returned error. If it succeeds, the script positions the local instrument at the player's position.

## 4. Test notes

```text
sfz_example_note_on 60 100
sfz_example_note_off 60
```

The first command starts MIDI note 60 at velocity 100. The second releases it. Try notes 60 through 72 to exercise the sample map.

## 5. Connect a physical MIDI input (optional)

List ports:

```text
sfz_example_ports
```

Connect by zero-based port index:

```text
sfz_example_connect 0
```

The example passes a two-semitone pitch-bend range, a 256-message per-tick limit, and an input queue size of 1024. The selected port index depends on the devices exposed by the local RtMidi module.

## 6. Unload the example

```text
sfz_example_unload
```

The script disconnects MIDI and unloads the instrument, stopping voices and releasing its sample channels.

## What to try next

- Add more regions and velocity layers to the SFZ file.
- Try the options in the [instrument API](reference/instrument-api.md).
- Review the [SFZ compatibility table](SFZ_COMPATIBILITY.md) before using advanced opcodes.
- Follow the [networking guide](networking.md) when you want other players to hear the instrument.
