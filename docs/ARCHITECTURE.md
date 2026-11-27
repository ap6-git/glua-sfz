# Runtime architecture

GLUA-SFZ separates the instrument engine from the piano entity that demonstrates it. The sampler deals with SFZ regions, sample channels, and MIDI events. The piano handles its own model, keys, bench, menu, and visual effects. Keeping those responsibilities separate is what lets another addon use the sampler without adopting the piano itself.

## Source layout

```text
lua/
├── autorun/
│   ├── glua_sfz.lua                 # server bootstrap and client file distribution
│   └── client/glua_sfz.lua          # client bootstrap
├── entities/sent_glua_sfz_piano/    # reference piano entity and visuals
└── glua_sfz/
    ├── cl_parser.lua                # SFZ parsing and sample path resolution
    ├── cl_instrument.lua            # public loaders and instrument setup
    ├── instrument/                  # instrument implementation
    │   ├── spatial.lua
    │   ├── voice_management.lua
    │   ├── sample_pool.lua
    │   ├── events.lua
    │   └── lifecycle.lua
    ├── cl_rtmidi.lua                 # optional native MIDI input
    ├── cl_network.lua                # client event handling and entity binding
    ├── cl_settings.lua               # client settings
    ├── cl_bloom.lua                  # bloom rendering
    ├── cl_piano_menu.lua             # piano menu and keyboard input
    ├── sv_midi_parser.lua            # Standard MIDI File parser (formats 0 and 1)
    ├── sv_network.lua                # performer checks and MIDI relay
    └── sv_autoplay.lua               # playlists and uploaded arrangements
```

For a file-by-file explanation, see the [codebase overview](CODEBASE.md).

## What happens when a note is played

1. The SFZ parser turns the definition into regions.
2. A note event is matched against each region's key, velocity, channel, random, and controller conditions.
3. Matching regions request sample channels from the instrument's sample pool.
4. The client starts the samples and manages their pitch, level, pan, envelope, and release behavior.
5. The local performer hears a centered mix. Other listeners hear the instrument at its world position, with the region's panning applied.
6. For a networked performance, the server checks who owns the instrument and whether the event is allowed, then relays the MIDI data to clients in range.
7. Each receiving client plays the corresponding samples from its own mounted soundfont.

The server never decodes the soundfont or sends sample audio. It handles performance ownership and MIDI event delivery; audio rendering stays on the clients.

## Why the piano is separate

The sampler does not know about piano key bones, an 88-note layout, a bench, or a waterfall display. Those belong to `sent_glua_sfz_piano`. A custom instrument should use the public sampler API and provide its own entity or controller layer for interaction and visuals.

## Server workload

The server parses MIDI files, schedules events, checks performer ownership, applies event limits, and relays messages. It does not mix audio or stream PCM data. Server load therefore depends on the event rate and the number of recipients. This source package does not include a CPU or bandwidth benchmark, so test your own server and player count before making performance claims.
