# Troubleshooting

## The piano appears but makes no sound

Check the external assets first. The source archive does not include the Moonlight definition or its sample bank. Verify that the definition is at the expected `data_static/` path and the sample files exist under `sound/soundfonts/moonlight/` (or use a different soundfont through the public loader API).

Open the client console and look for `[glua-sfz]` parser warnings or sample-loading errors. A parsed region can still point to a missing or unsupported sample file.

## A custom instrument loads but some notes are silent

Check the region's `sample`, `key`/`lokey`/`hikey`, velocity range, MIDI channel range, controller conditions, and trigger. Review [SFZ compatibility](SFZ_COMPATIBILITY.md); the parser accepts some assignments that the playback engine does not use.

## Physical MIDI input is unavailable

The native `gmcl_rtmidi` binary is not bundled. Confirm that a build matching the Garry's Mod client, operating system, and architecture is installed in `garrysmod/lua/bin/`. Then check that the expected MIDI input port is visible.

The addon registers its MIDI API at client startup, but does not require the native module at that point. The `require("rtmidi")` attempt happens only after selecting **MIDI Controller** and opening the port list. If that fails, keyboard performance and personal MIDI-file playback remain available.

## Other players hear nothing

Each listening client plays samples locally. Confirm that those clients have the matching soundfont files mounted. The network layer sends MIDI events, not audio samples.

Also confirm that the performer has been assigned on the server and that the client instrument is bound to the same entity. The relay is limited to supported MIDI channel-voice messages and nearby recipients.

## Personal MIDI file does not appear or upload

Check that it is in `garrysmod/data/glua_sfz/midi/`, has a `.mid`, `.midi`, or `.dat` extension, and is no larger than 1 MiB. The file must be Standard MIDI File format 0 or 1 and use PPQN timing. Files containing only channel 10 won't play when **Enable drum channel** is off.

## Server playlist does not start

Check `data_static/glua_sfz/midi/` and confirm that it contains files with accepted extensions. The server parser skips files it cannot parse. The playlist also requires server autoplay to be enabled for the piano (or an administrator to start it manually).

## Notes remain held after a performance ends

The network reset path clears tracked notes, sustain, controllers, and active voices. If a custom entity integration bypasses the provided cleanup, call `SFZ.Network.ClearPerformer(entity, ply)` on the server or send a reset/unbind the client instrument when the performance ends.

## A piano model, bench, or crash sound is missing

These are external assets, not Lua dependencies supplied in this archive. Check `ASSET-LICENSES.md` for the expected paths and record the source and redistribution terms before distributing them.
