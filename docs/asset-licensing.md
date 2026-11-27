# Third-party assets and permissions

The Lua code and the files it loads do not automatically share a license. This source archive does **not** include the piano models, crash sound, Moonlight SFZ definition, sample bank, or native RtMidi module.

Before putting any of those files in a GitHub or Workshop release, identify the source and check the terms for the exact asset and the kind of redistribution you plan to do. Fill in the table below as you verify each item.

| Asset | Expected path | Author or source | License | Attribution | Redistribution checked? |
|---|---|---|---|---|---|
| Piano model | `models/sfz_piano/sfz_piano.mdl` | To be confirmed | To be confirmed | To be confirmed | No |
| Bench model | `models/sfz_piano/piano_prop1_bench.mdl` | To be confirmed | To be confirmed | To be confirmed | No |
| Piano crash WAV | `sound/glua_sfz/pianocrash.wav` | To be confirmed | To be confirmed | To be confirmed | No |
| SFZ definition | `data_static/Moonlight-SalamanderGrandPiano.txt` | To be confirmed | To be confirmed | To be confirmed | No |
| Sample bank | `sound/soundfonts/moonlight/` | To be confirmed | To be confirmed | To be confirmed | No |
| RtMidi module | `garrysmod/lua/bin/gmcl_rtmidi_*` | Upstream project | Its own license | Check upstream | Not included |

Don't fill gaps with assumptions. Keep any required license text and attribution alongside the asset. If an asset can be used locally but cannot be redistributed, document it as an external dependency and leave it out of the release package.

The code's license status is a separate question; see [Software license status](license-status.md).
