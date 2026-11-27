# Troubleshooting

When an instrument loads but doesn't behave as expected, check the soundfont files first, then the MIDI path, and finally the network binding. The console usually gives you a better clue than the piano model does.

## The piano appears, but there is no sound

The source archive does not include the Moonlight definition or sample bank. Check that the definition is at the expected `data_static/` path and that its samples exist under `sound/soundfonts/moonlight/`. You can also load another soundfont through the public API.

Open the client console and look for `[glua-sfz]` parser warnings or sample-loading errors. A definition can parse successfully while still referring to a missing sample or an opcode the playback engine doesn't use.

## Some notes in a custom instrument are silent

Check the affected region's `sample` path, `key`/`lokey`/`hikey`, velocity range, MIDI channel range, controller conditions, and trigger. Then compare the opcodes in that region with [SFZ support](SFZ_COMPATIBILITY.md). The parser accepts some assignments that don't have playback behavior.

## Physical MIDI input is unavailable

The native `gmcl_rtmidi` binary isn't included in this source package. Make sure a build matching the Garry's Mod client, operating system, and architecture is installed under `garrysmod/lua/bin/`. Then check whether the expected input port appears.

The addon registers its Lua-side MIDI API at client startup, but it doesn't load the native module at that point. The `require("rtmidi")` attempt happens after you choose **MIDI Controller** and open the port list. Computer-keyboard performance and personal MIDI-file playback remain available when the native module is missing.

## Other players can't hear the instrument

Each client renders the samples locally. The other players need the same compatible soundfont files mounted; the server sends MIDI events, not audio samples.

Also check that the server has assigned the performer and that each client instrument is bound to the same networked entity. The relay accepts supported MIDI channel-voice messages and sends them to the entity's potentially audible recipients.

## A personal MIDI file doesn't appear or upload

Check the client folder `garrysmod/data/glua_sfz/midi/`, use a `.mid`, `.midi`, or `.dat` extension, and keep the file at or below 1 MiB. It must be Standard MIDI File format 0 or 1 and use PPQN timing. A file containing only channel-10 events won't produce notes when **Enable drum channel** is off.

## The server playlist doesn't start

Make sure the server has files under `data_static/glua_sfz/midi/` and that they use an accepted extension. The parser skips files it can't read and reports them in the server console. Also check that playlist autoplay is enabled for the piano, or have an administrator start the playlist manually.

## Notes stay held after a performance ends

The normal network reset clears tracked notes, sustain, controllers, and active voices. If a custom entity skips that cleanup path, clear its server performer assignment with `SFZ.Network.ClearPerformer(entity, ply)` or send a reset and unbind the client instrument when the performance ends.

## A model, bench, or crash sound is missing

Those are external assets; they aren't Lua dependencies included in this archive. Check `ASSET-LICENSES.md` for the expected file paths, and confirm the source and redistribution terms before including them in a release.
