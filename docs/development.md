# Development tools

The `developer/` directory contains tools that are deliberately kept outside the addon runtime. They are not loaded by a normal install.

## Local release checks

From the repository root:

```sh
python3 developer/scripts/check_release.py
```

The check script validates the release layout and runs the standalone parser and instrument-module tests when a compatible Lua interpreter is available. It also syntax-checks Lua sources when possible. The checks do not emulate Garry's Mod audio, VGUI, entity behavior, networking, or rendering.

See [Testing](TESTING.md) for in-game test cases and latency measurement guidance.

## Development helpers

See [Development tools guide](developer-tools.md) for instructions to install the optional client/server helper scripts. The helper set includes:

- a Moonlight soundfont loader;
- client MIDI, frame, pipeline, callback, and volume diagnostics;
- a server/client test-piano command set.

These scripts use a Moonlight-specific setup and are meant for local debugging. They are not generic instrument templates.
