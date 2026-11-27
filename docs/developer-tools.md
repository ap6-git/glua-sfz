# Local development tools

The scripts in `developer/` are for debugging and testing. They are kept out of `lua/autorun/` on purpose: a normal addon install should not automatically load the Moonlight soundfont, register diagnostic hooks, or create test pianos.

## Install a helper

Copy only the scripts you need into your Garry's Mod Lua directory:

- `developer/tools/client/load_moonlight.lua` → `garrysmod/lua/autorun/client/load_moonlight.lua`
- `developer/tools/client/sfz_test_piano.lua` → `garrysmod/lua/autorun/client/sfz_test_piano.lua`
- `developer/tools/server/sfz_test_piano.lua` → `garrysmod/lua/autorun/server/sfz_test_piano.lua`

The server-side test-piano script sends its matching client file with `AddCSLuaFile`. Install both sides before using `sfz_spawn_piano`, then restart or reload Lua.

## Client console commands

Run these from the client console:

- `sfz_load` — loads the development Moonlight soundfont and connects MIDI port 1.
- `sfz_midi_diag` — reports RtMidi polling intervals and message-call duration.
- `sfz_frame_diag` — watches for frame-time spikes.
- `sfz_pipeline_diag` — inspects note processing, sample callbacks, voices, and channels.
- `sfz_callback_diag` — inspects sample-channel callback timing.
- `sfz_voltest1` and `sfz_voltest2` — run the volume tests.

These commands time individual pieces of the pipeline. They do not measure complete physical key-to-speaker latency; use a hardware loopback for that.

## Test-piano commands

- `sfz_spawn_piano` — spawns a marked test prop under the crosshair (admin only).
- `sfz_spawn_piano <player_entity_index> [model]` — server-console form.
- `sfz_remove_piano` — removes your marked test piano.
- `sfz_remove_piano <player_entity_index>` — server-console form.
- `sfz_test_piano_status` — reports client instrument bindings.

The test piano is configured for Moonlight. It's useful for diagnosing that particular setup, but don't treat it as a generic template for custom instruments.
