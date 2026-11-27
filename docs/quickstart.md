# Your first instrument

The quickest way to try GLUA-SFZ is to load the small example soundfont on your client and trigger a few notes from the console. This does not require the reference piano or the optional RtMidi module.

## 1. Install the definition and samples

The example uses the Workshop-style loader. It expects a `.txt` definition directly inside `data_static/` and the samples beneath `sound/soundfonts/<folder>/`:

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

Start with [`ExampleInstrument.txt`](examples/ExampleInstrument.txt). It maps MIDI notes 60–72 to individual sample files. The filenames in the definition are references only; provide your own MP3 files at those paths.

## 2. Install the example client script

Copy [`client_local_instrument.lua`](examples/client_local_instrument.lua) to:

```text
garrysmod/lua/autorun/client/sfz_example.lua
```

This is a manual development helper, not part of the addon's normal autorun. It registers console commands to load the example, list MIDI ports, connect a controller, play test notes, and unload the instrument.

## 3. Load the instrument

Open the client console and run:

```text
sfz_example_load
```

The helper loads the soundfont with these options:

```lua
local instrument, err = SFZ.LoadWorkshopSoundfont("ExampleInstrument.txt", "example_instrument", {
    name = "example_instrument",
    polyphony = 64,
    volume = 1,
    masterGainDB = 0,
    sampleExtension = ".mp3"
})
```

If the loader can't find the definition or samples, the command prints the returned error. When loading succeeds, the script places the local instrument at the player's position.

## 4. Play a test note

Run:

```text
sfz_example_note_on 60 100
sfz_example_note_off 60
```

The first command starts MIDI note 60 at velocity 100. The second releases it. Try notes 60 through 72 to check each region in the example map.

## 5. Connect a MIDI controller (optional)

To see the input ports exposed by RtMidi, run:

```text
sfz_example_ports
```

Connect to a port using its zero-based index:

```text
sfz_example_connect 0
```

The example requests a two-semitone pitch-bend range, a 256-message-per-tick limit, and an input queue size of 1024. The port number depends on the devices visible to the local RtMidi module. Physical MIDI input requires the optional `gmcl_rtmidi` binary; the rest of this walkthrough does not.

## 6. Unload the instrument

When you're done, run:

```text
sfz_example_unload
```

The helper disconnects MIDI and unloads the instrument, which stops voices and releases its sample channels.

## Next steps

- Add more regions and velocity layers to your SFZ file.
- Look through the [instrument API](reference/instrument-api.md) for loader options and playback methods.
- Check [SFZ support](SFZ_COMPATIBILITY.md) before using opcodes beyond the basic example.
- Follow the [networking guide](networking.md) when you want other players to hear the instrument.
