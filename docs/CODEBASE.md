# Codebase overview

The easiest way to think about GLUA-SFZ is that the client makes the sound and the server coordinates who is allowed to play. Every client loads its own copy of the soundfont and responds to the MIDI events it receives. The server does not decode or stream the samples.

## Runtime files

```text
lua/
├── autorun/
│   ├── glua_sfz.lua                  # Server bootstrap and AddCSLuaFile list
│   └── client/
│       └── glua_sfz.lua              # Client bootstrap
├── entities/
│   └── sent_glua_sfz_piano/
│       ├── shared.lua                # Entity definition and shared defaults
│       ├── init.lua                  # Server entity behavior and bench
│       └── cl_init.lua               # Client model, keys, waterfall and effects
└── glua_sfz/
    ├── cl_parser.lua                 # SFZ text parsing and region definitions
    ├── cl_instrument.lua             # SFZ.Load* API and instrument construction
    ├── cl_rtmidi.lua                 # Optional native MIDI input and message dispatch
    ├── cl_network.lua                # Client receive/send side of performance networking
    ├── cl_bloom.lua                  # Client bloom rendering
    ├── cl_settings.lua               # Client convars and visual settings
    ├── cl_piano_menu.lua             # Piano interaction and MIDI selection UI
    ├── sv_midi_parser.lua             # Standard MIDI File parsing and drum filtering
    ├── sv_network.lua                # Server-side performer and MIDI event networking
    ├── sv_autoplay.lua               # Server playlist and personal MIDI upload/playback
    └── instrument/
        ├── spatial.lua               # Spatial audio calculations
        ├── voice_management.lua      # Voice allocation and polyphony
        ├── sample_pool.lua           # Reusable sample channels
        ├── events.lua                # Note and controller event behavior
        └── lifecycle.lua             # Think/update and unload behavior
```

## Client responsibilities

The client parses SFZ definitions, resolves their sample paths, creates sample channels, and plays the audio. It also chooses matching regions, manages voices and release tails, tracks sustain and pitch bend, and applies volume and spatial settings. When `gmcl_rtmidi` is available, the client can also read input from a physical MIDI device.

The piano's key animation, waterfall, particles, lighting, and other model-specific effects are clientside as well. They are part of the reference entity, not requirements of the sampler.

## Server responsibilities

The server keeps track of piano performers and seating rules. It validates and relays live MIDI events, parses personal uploads and playlist files, schedules MIDI arrangements, and enforces ownership and upload limits.

Only MIDI note and controller data is sent over the network. MP3 and WAV samples are not transferred as part of a performance. A client without the matching soundfont assets cannot render the instrument correctly.

## Public namespaces

| Namespace | Purpose |
|---|---|
| `SFZ.Load`, `SFZ.LoadSoundfont`, `SFZ.LoadWorkshopSoundfont` | Load an instrument from an SFZ definition. |
| `SFZ.Parse`, `SFZ.ParseText` | Parse SFZ text without creating a playable instrument. |
| `SFZ.MIDI` | Optional RtMidi input, port enumeration, and MIDI dispatch helpers. |
| `SFZ.Network` | Client/server performance event transport. |
| `SFZ.MIDIFile` | Server-side Standard MIDI File parser and channel-10 filtering helpers. |
| `SFZ.Autoplay` | Server playlist, personal MIDI playback, and autoplay controls. |
| `SFZ.Instrument` | Instrument implementation namespace. |

Not every table or helper in the source is intended as a stable public API. Use the documented loader functions and instrument methods instead of reaching into `_InstrumentInternal` or other underscored tables.

## Startup order

The server autorun file sends the client files with `AddCSLuaFile` and loads the server MIDI parser, networking layer, and autoplay manager. The client autorun file then loads the SFZ parser, instrument engine, RtMidi wrapper, network receiver, visual settings, bloom effects, and piano menu.

Including `cl_rtmidi.lua` registers the Lua-side MIDI API; it does not immediately load the native module. `require("rtmidi")` is deferred until a player asks for the MIDI port list. As a result, the piano keyboard and MIDI-file playback work without the native module. Only live hardware input depends on it.

## Where to make a change

| Area | Files |
|---|---|
| SFZ parsing, sample loading, voices, and controllers | `lua/glua_sfz/` |
| Physical MIDI input | `lua/glua_sfz/cl_rtmidi.lua` |
| MIDI event transport | `lua/glua_sfz/cl_network.lua`, `lua/glua_sfz/sv_network.lua` |
| MIDI file parsing and scheduling | `lua/glua_sfz/sv_midi_parser.lua`, `lua/glua_sfz/sv_autoplay.lua` |
| Piano model, key animation, and waterfall | `lua/entities/sent_glua_sfz_piano/` |
| Piano menu and client preferences | `lua/glua_sfz/cl_piano_menu.lua`, `lua/glua_sfz/cl_settings.lua` |

When you add a client file, add it to the server's `AddCSLuaFile` list in `lua/autorun/glua_sfz.lua` and include it from `lua/autorun/client/glua_sfz.lua`. Keep the include order consistent with the file's dependencies.
