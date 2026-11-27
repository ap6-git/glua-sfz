# How GLUA-SFZ is put together

## Runtime layout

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

## From key press to sound

1. The parser turns the SFZ file into regions.
2. A note selects the regions that match its key, velocity, channel, random range, and controller values.
3. Each selected region requests a channel from the sample pool.
4. The client plays the sample and handles its envelope, release, volume, pitch, and pan.
5. The performer hears a centered mix. Other clients hear the piano positioned in the world, with SFZ region panning applied.
6. For networked performances, the server checks performer ownership and event rate, then relays the MIDI event to nearby listeners.
7. Each listener plays the matching samples from its own mounted soundfont files.

## Where instrument-specific code belongs

The sampler is shared. The reference piano is not: its key bones, 88-note range, seat, and waterfall are tied to one model. A different instrument should use the public sampler API and provide its own entity or controller layer rather than copying the piano renderer.

## What the server does

The server doesn't decode samples, mix audio, or send PCM data. It does validate performer ownership, parse and schedule MIDI arrangements, enforce rate limits, and relay events. Its workload depends on how many events are sent and how many clients receive them; this package doesn't include a server CPU or bandwidth benchmark.
