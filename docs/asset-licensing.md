# Asset sources and permissions

The code and the assets it loads have separate licenses. This source archive doesn't include the piano models, crash sound, Moonlight SFZ definition, sample bank, or native RtMidi module.

Fill in this table before shipping any of these files with a GitHub or Workshop release. Check the terms for the exact files and the kind of redistribution you plan to do.

| Asset | Expected path | Author or source | License | Attribution | Redistribution checked? |
|---|---|---|---|---|---|
| Piano model | `models/sfz_piano/sfz_piano.mdl` | To be confirmed | To be confirmed | To be confirmed | No |
| Bench model | `models/sfz_piano/piano_prop1_bench.mdl` | To be confirmed | To be confirmed | To be confirmed | No |
| Piano crash WAV | `sound/glua_sfz/pianocrash.wav` | To be confirmed | To be confirmed | To be confirmed | No |
| SFZ definition | `data_static/Moonlight-SalamanderGrandPiano.txt` | To be confirmed | To be confirmed | To be confirmed | No |
| Sample bank | `sound/soundfonts/moonlight/` | To be confirmed | To be confirmed | To be confirmed | No |
| RtMidi module | `garrysmod/lua/bin/gmcl_rtmidi_*` | Upstream project | Its own license | Check upstream | Not included |

Don't guess at missing details. Keep any required license files and attribution with the asset. If local use is allowed but redistribution isn't, list the asset as an external dependency instead of bundling it.


See also: [software license status](license-status.md).
