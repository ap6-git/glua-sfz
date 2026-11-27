# Development tools

These scripts are for local testing. They live outside `lua/autorun/` so a normal addon install won't load the Moonlight instrument, register diagnostic hooks, or spawn test pianos.

## Installing a helper

Copy the script you need into your Garry's Mod Lua directory:

- `developer/tools/client/load_moonlight.lua` → `garrysmod/lua/autorun/client/load_moonlight.lua`
- `developer/tools/client/sfz_test_piano.lua` → `garrysmod/lua/autorun/client/sfz_test_piano.lua`
- `developer/tools/server/sfz_test_piano.lua` → `garrysmod/lua/autorun/server/sfz_test_piano.lua`

The server test-piano script sends the matching client file with `AddCSLuaFile`. Install both when using `sfz_spawn_piano`, then restart or reload Lua.

## Client commands

Run these in the client console:

- `sfz_load` — load the development Moonlight soundfont and connect MIDI port 1.
- `sfz_midi_diag` — inspect RtMidi polling intervals and message-call duration.
- `sfz_frame_diag` — watch for frame-time spikes.
- `sfz_pipeline_diag` — inspect note processing, sample callbacks, voices, and channels.
- `sfz_callback_diag` — inspect sample-channel callback timing.
- `sfz_voltest1` and `sfz_voltest2` — run the volume tests.

These timings cover individual parts of the pipeline. They aren't measurements of physical key-to-speaker latency.

## Test-piano commands

- `sfz_spawn_piano` — spawn a marked test prop under the crosshair (admin only).
- `sfz_spawn_piano <player_entity_index> [model]` — server-console form.
- `sfz_remove_piano` — remove your marked test piano.
- `sfz_remove_piano <player_entity_index>` — server-console form.
- `sfz_test_piano_status` — inspect client instrument bindings.

The test piano uses Moonlight-specific settings. Use it as a debugging aid, not as a template for every instrument.
