# Installation

## Install the addon

For a local installation, place the addon folder here:

```text
garrysmod/
└── addons/
    └── glua-sfz/
        ├── lua/
        ├── developer/
        ├── docs/
        └── ...
```

You can also install a Workshop package once one is published. Restart Garry's Mod or change map so the server and clients load the addon. The client console should report a line similar to:

```text
[glua-sfz] Loaded v0.8.5 (clientside networking enabled)
```

The addon distributes its client Lua files from the server bootstrap. For multiplayer performances, every client that should hear an instrument needs the corresponding soundfont sample assets mounted locally.

## Reference piano assets

The included entity expects the following external content:

| File or directory | Location | Purpose |
|---|---|---|
| Piano model | `models/sfz_piano/sfz_piano.mdl` | Main piano model |
| Bench model | `models/sfz_piano/piano_prop1_bench.mdl` | Bench visual |
| Crash WAV | `sound/glua_sfz/pianocrash.wav` | Physics impact sound |
| SFZ definition | `data_static/Moonlight-SalamanderGrandPiano.txt` | Region map |
| Sample bank | `sound/soundfonts/moonlight/` | Piano samples |

Those assets are not included in this source archive. If one is missing, the Lua addon may load while the reference piano's model, sound effect, or instrument audio is unavailable.

The crash WAV is added to the resource download list when the server finds it at the expected path. The model and soundfont assets must be supplied through the relevant game/Workshop content package.

## Physical MIDI is optional

A player using a hardware MIDI controller needs a `gmcl_rtmidi` binary compatible with their Garry's Mod client, operating system, and architecture. The binary belongs in `garrysmod/lua/bin/`.

The native module is not bundled here. The computer-keyboard and personal MIDI-file modes do not require a MIDI input device. The native module is loaded only after a player chooses **MIDI Controller** and opens the port list; see the [MIDI compatibility page](MIDI_COMPATIBILITY.md) for details.

## Build the documentation site

From the project root, install the documentation dependencies and start the local server:

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-docs.txt
mkdocs serve
```

Open the local address printed by MkDocs. For a production build, run:

```sh
mkdocs build --strict
```

The generated site is written to `site/`. It is a build artifact; edit the Markdown files under `docs/` instead.
