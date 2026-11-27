# Development and release checks

The `developer/` directory contains tools for working on the project. It is deliberately separate from the addon runtime, so a regular install won't load development soundfonts, diagnostics, or test entities.

## Run the release checks

From the repository root:

```sh
python3 developer/scripts/check_release.py
```

The script checks the release layout and, when a compatible Lua interpreter is available, runs the standalone parser and instrument-module tests and syntax-checks the Lua source. These checks are useful for catching packaging and code problems, but they do not simulate Garry's Mod audio, VGUI, entity behavior, networking, or rendering.

For the in-game test pass and latency guidance, see [Testing GLUA-SFZ](TESTING.md).

## Optional debugging helpers

The helper scripts are documented in [Local development tools](developer-tools.md). They include a Moonlight soundfont loader, client-side MIDI/frame/pipeline/callback/volume diagnostics, and a server/client test-piano command set.

Those scripts are tied to the Moonlight test setup. Keep them out of the normal addon autorun path, and don't use them as generic instrument templates.
