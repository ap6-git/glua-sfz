# Codebase overview

GLUA-SFZ is a clientside sample playback engine with optional server-mediated MIDI event networking. The server does not decode or stream instrument audio. Each client loads its own sample bank and renders the MIDI events it receives.

## Runtime layout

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

## Client and server responsibilities

### Client

- Parses SFZ definitions and resolves sample paths.
- Creates and reuses sample channels.
- Selects regions and manages voices, release tails, sustain, pitch bend, and volume.
- Optionally reads physical MIDI input through `gmcl_rtmidi`.
- Plays samples locally when it receives MIDI events.
- Draws the reference piano's keys, waterfall, particles, lighting, and other visual effects.

### Server

- Owns piano performer state and seating rules.
- Validates and relays live MIDI performance events.
- Parses MIDI files for server playlists and personal uploads.
- Schedules MIDI events and broadcasts them to relevant clients.
- Enforces upload limits, event limits, and performer ownership.

The server sends note/controller data, not MP3/WAV sample data. Clients need the same compatible soundfont assets mounted locally to hear a performance.

## Important public namespaces

| Namespace | Purpose |
|---|---|
| `SFZ.Load`, `SFZ.LoadSoundfont`, `SFZ.LoadWorkshopSoundfont` | Load an instrument from an SFZ definition. |
| `SFZ.Parse`, `SFZ.ParseText` | Parse SFZ text without creating a playable instrument. |
| `SFZ.MIDI` | Optional RtMidi input, port enumeration, and MIDI dispatch helpers. |
| `SFZ.Network` | Client/server performance event transport. |
| `SFZ.MIDIFile` | Server-side Standard MIDI File parser and channel-10 filtering helpers. |
| `SFZ.Autoplay` | Server playlist, personal MIDI playback, and autoplay controls. |
| `SFZ.Instrument` | Instrument implementation namespace. |

Not every internal helper is a stable public API. Prefer the documented loader functions and instrument methods over reaching into `_InstrumentInternal` or other underscored tables.

## Startup sequence

The server autorun file distributes client files and includes the server MIDI parser, network handler, and autoplay manager. The client autorun file includes the SFZ parser, instrument engine, RtMidi wrapper, network receiver, visual settings, bloom, and piano menu.

Including `cl_rtmidi.lua` registers the optional MIDI API. The native `require("rtmidi")` call is deferred until the player requests the MIDI port list. Physical MIDI is therefore optional; the piano keyboard and MIDI-file playback do not need the native module.

## Where to make changes

- General sample playback, SFZ loading, voices, and controllers: `lua/glua_sfz/`.
- MIDI device support: `lua/glua_sfz/cl_rtmidi.lua`.
- Network event format and routing: `lua/glua_sfz/cl_network.lua` and `lua/glua_sfz/sv_network.lua`.
- MIDI file parsing and scheduling: `lua/glua_sfz/sv_midi_parser.lua` and `lua/glua_sfz/sv_autoplay.lua`.
- Piano-specific model, key animation, and waterfall: `lua/entities/sent_glua_sfz_piano/`.
- Piano interaction UI and client preferences: `lua/glua_sfz/cl_piano_menu.lua` and `cl_settings.lua`.

When adding a new shared client file, remember to add it to the server's `AddCSLuaFile` list in `lua/autorun/glua_sfz.lua` and include it from `lua/autorun/client/glua_sfz.lua` in dependency order.
