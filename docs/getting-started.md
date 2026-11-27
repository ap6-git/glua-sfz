# Installation and setup

## Install the addon

For a local install, place the addon folder under Garry's Mod's `addons/` directory:

```text
garrysmod/
└── addons/
    └── glua-sfz/
        ├── lua/
        ├── developer/
        ├── docs/
        └── ...
```

A Workshop package can be used instead once one is published. Restart Garry's Mod or change map so the server and clients load the addon. On startup, the client console should show a message similar to:

```text
[glua-sfz] Loaded v0.8.5 (clientside networking enabled)
```

The server bootstrap distributes the addon's client Lua files. For a multiplayer performance, however, each client that should hear the instrument also needs the corresponding soundfont assets mounted locally.

## Assets used by the reference piano

The piano entity expects additional content that is not included in this source archive:

| File or directory | Location | Purpose |
|---|---|---|
| Piano model | `models/sfz_piano/sfz_piano.mdl` | Main piano model |
| Bench model | `models/sfz_piano/piano_prop1_bench.mdl` | Bench visual |
| Crash WAV | `sound/glua_sfz/pianocrash.wav` | Physics impact sound |
| SFZ definition | `data_static/Moonlight-SalamanderGrandPiano.txt` | Region map |
| Sample bank | `sound/soundfonts/moonlight/` | Piano samples |

The Lua addon can load even when one of these assets is missing. In that case, the piano model, impact sound, or instrument audio may be unavailable. The crash WAV is added to the resource download list when the server finds it at the expected path. The model and soundfont files need to come from the appropriate game or Workshop content package.

Check [Third-party assets and permissions](asset-licensing.md) before redistributing any of this content.

## Hardware MIDI is optional

A physical MIDI controller requires a `gmcl_rtmidi` binary that matches the player's Garry's Mod client, operating system, and architecture. Install it under `garrysmod/lua/bin/`.

The native module is not bundled with this project. You can still use computer-keyboard performance and personal MIDI files without it. GLUA-SFZ tries to load the module only after a player chooses **MIDI Controller** and opens the port list. More detail is in [MIDI support](MIDI_COMPATIBILITY.md).

## Build the MkDocs site

From the repository root, create a virtual environment, install the documentation requirements, and start the local preview:

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-docs.txt
mkdocs serve
```

MkDocs prints the local preview address in the terminal. To build the production site, run:

```sh
mkdocs build --strict
```

The output goes to `site/`. Edit the Markdown files under `docs/`; `site/` is generated output and should not be used as the source for documentation changes.
